using Microsoft.Extensions.Logging;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.Notifications.Sdk.Workflows;
using ReservEase.Alumni.Operations.Worker.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using Temporalio.Workflows;

namespace ReservEase.Alumni.Operations.Worker.Workflows.Notifications;

/// <summary>
/// Durable processing of exactly one notification — a short-lived, request-scoped
/// workflow execution (a fresh, uniquely-IDed run per call, see
/// NotificationClientExtensions.EnqueueNotificationAsync), the same shape as every other
/// workflow in this codebase (ProcessContributionCallbackWorkflow and friends). This
/// replaces an earlier version that ran as one perpetual global queue instance — that
/// design meant any change to this class's own branching logic broke Temporal's replay
/// of whatever execution happened to still be open at deploy time (TMPRL1100
/// nondeterminism errors). A short-lived execution never stays open long enough for that
/// to matter, at the cost of no longer guaranteeing strict global ordering across every
/// notification platform-wide — nothing in this domain relies on that.
/// </summary>
[Workflow("NotificationDispatch")]
public class NotificationDispatchWorkflow : INotificationDispatchWorkflow
{
    /// <summary>Fast rollback lever for the whole Web Push channel.</summary>
    private const bool WebPushEnabled = true;

    /// <summary>Fast rollback lever for push to the member app (FCM). It also stays silent while no Firebase key is configured.</summary>
    private const bool AppPushEnabled = true;

    [WorkflowRun]
    public Task RunAsync(NotificationRequest request) => ProcessOneAsync(request);

    private Task ProcessOneAsync(NotificationRequest request) => request.Kind switch
    {
        NotificationKind.JobAlert => ProcessJobAlertAsync(request),
        NotificationKind.CampaignAlert => ProcessCampaignAlertAsync(request),
        NotificationKind.EventReminder => ProcessEventReminderAsync(request),
        NotificationKind.SpotlightAlert => ProcessSpotlightAlertAsync(request),
        NotificationKind.PaymentReceivedToAdmins => ProcessPaymentReceivedToAdminsAsync(request),
        NotificationKind.ContributionConfirmed => ProcessContributionConfirmedAsync(request),
        NotificationKind.ContributionRejected => ProcessContributionRejectedAsync(request),
        NotificationKind.MentorProfileDecision => ProcessMentorProfileDecisionAsync(request),
        NotificationKind.StoreDeliveryStatusUpdated => ProcessStoreDeliveryStatusUpdatedAsync(request),
        NotificationKind.ServiceRequestUpdated => ProcessServiceRequestUpdatedAsync(request),
        NotificationKind.Broadcast => ProcessBroadcastAsync(request),
        NotificationKind.ClassNoteAlert => ProcessClassNoteAlertAsync(request),
        NotificationKind.MentorshipRequestReceived => ProcessMentorshipRequestReceivedAsync(request),
        NotificationKind.MentorshipRequestDecision => ProcessMentorshipRequestDecisionAsync(request),
        NotificationKind.ForumReply => ProcessForumReplyAsync(request),
        NotificationKind.MemberStatusChanged => ProcessMemberStatusChangedAsync(request),
        NotificationKind.NewMemberPendingApproval => ProcessNewMemberPendingApprovalAsync(request),
        NotificationKind.RequestAwaitingReview => ProcessRequestAwaitingReviewAsync(request),
        NotificationKind.ReferralRegistered => ProcessReferralRegisteredAsync(request),
        NotificationKind.EventRsvpConfirmed => ProcessEventRsvpConfirmedAsync(request),
        NotificationKind.SpotlightDecision => ProcessSpotlightDecisionAsync(request),
        NotificationKind.BirthdayShoutout => ProcessBirthdayShoutoutAsync(request),
        NotificationKind.Email => ProcessEmailAsync(request),
        NotificationKind.EventCancelled or NotificationKind.EventDetailsChanged or
        NotificationKind.EventRsvpCancelled
            => ProcessMemberLifecycleAsync(request),
        NotificationKind.EventUpdatePosted => ProcessEventUpdatePostedAsync(request),
        NotificationKind.IntroductionUpdate => ProcessIntroductionUpdateAsync(request),
        _ => LogUnhandledKindAsync(request),
    };

    private Task LogUnhandledKindAsync(NotificationRequest request)
    {
        Workflow.Logger.LogWarning("Unhandled notification kind {Kind}", request.Kind);
        return Task.CompletedTask;
    }

    /// <summary>One character outside the basic SMS alphabet (an em dash, a curly quote) makes the phone
    /// network switch the whole message to a 70-character-per-part encoding, so a 150-character alert is
    /// billed and delivered as three messages. Swap the usual offenders for plain equivalents.</summary>
    private static string ToSmsSafe(string message) => message
        .Replace("\u2014", "-").Replace("\u2013", "-")
        .Replace("\u2018", "'").Replace("\u2019", "'")
        .Replace("\u201C", "\"").Replace("\u201D", "\"")
        .Replace("\u2026", "...").Replace("\u20B5", "GHS ");

    /// <summary>Fires an SMS for a recipient who opted in and has a phone on file. The gateway swallows
    /// its own exceptions and reports failure via its returned bool instead of throwing, so it is
    /// logged here rather than trusted as silent success.</summary>
    private static async Task SendExternalAlertsAsync(string? phone, bool smsAllowed, bool institutionSmsEnabled, string? institutionName, string message, string? link = null)
    {
        if (string.IsNullOrWhiteSpace(phone)) return;

        // A text with no way to open the thing it talks about sends people hunting. The link goes on the end so the
        // message reads first.
        var smsText = !string.IsNullOrWhiteSpace(link) && Workflow.Patched("sms-action-link") ? $"{message} {link}" : message;
        var prefixedMessage = ToSmsSafe(string.IsNullOrWhiteSpace(institutionName) ? smsText : $"{institutionName}: {smsText}");

        if (smsAllowed && institutionSmsEnabled)
        {
            var sent = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.SendSmsAsync(phone, prefixedMessage), NotificationActivityOptions.ExternalGateway);
            if (!sent) Workflow.Logger.LogWarning("SMS send reported failure for {Phone}", phone);
        }
    }

    /// <summary>Push has no separate opt-in preference — eligibility is simply "does this
    /// owner have an active browser subscription or app install," which SendWebPushAsync and
    /// SendAppPushAsync check by looking up PushSubscription and DeviceToken rows. Callers only
    /// need to gate this the same way they already gate the in-app/email version of the same
    /// notification kind.</summary>
    private static async Task SendPushIfEligibleAsync(string ownerId, string ownerType, string title, string body, string? actionUrl)
    {
        if (WebPushEnabled)
        {
            var sent = await Workflow.ExecuteActivityAsync(
                (NotificationDispatchActivities a) => a.SendWebPushAsync(ownerId, ownerType, title, body, actionUrl),
                NotificationActivityOptions.ExternalGateway);
            if (!sent) Workflow.Logger.LogWarning("Web push not sent (no active subscriptions or all failed) for {OwnerType} {OwnerId}", ownerType, ownerId);
        }

        // The same notice on the member app. Staff have no app, so they get web push only. The patch marker keeps
        // workflows already running when this shipped replaying as they were recorded.
        if (AppPushEnabled && ownerType == "Member" && Workflow.Patched("app-push-channel"))
        {
            await Workflow.ExecuteActivityAsync(
                (NotificationDispatchActivities a) => a.SendAppPushAsync(ownerId, title, body, actionUrl),
                NotificationActivityOptions.ExternalGateway);
        }
    }

    private async Task ProcessJobAlertAsync(NotificationRequest request)
    {
        var job = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadJobContentAsync(request.JobId!), NotificationActivityOptions.DatabaseRead);
        if (job is null) return;

        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveJobAlertRecipientsAsync(request.InstitutionId, job.YearGroups),
            NotificationActivityOptions.DatabaseRead);
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = MemberUrl(institution, $"/jobs/{request.JobId}");

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "New Job Posting",
            Body = $"{job.Title} at {job.Company} — {job.Location}",
            Type = "JobAlert",
            RelatedEntityId = request.JobId,
            RelatedEntityType = "Job",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var r in recipients)
            await SendPushIfEligibleAsync(r.MemberId, "Member", "New Job Posting", $"{job.Title} at {job.Company} — {job.Location}", actionUrl);
    }

    private async Task ProcessCampaignAlertAsync(NotificationRequest request)
    {
        var campaign = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadCampaignContentAsync(request.CampaignId!), NotificationActivityOptions.DatabaseRead);
        if (campaign is null) return;

        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveCampaignAlertRecipientsAsync(request.InstitutionId, campaign.YearGroups),
            NotificationActivityOptions.DatabaseRead);
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = MemberUrl(institution, "/contributions");

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "New Campaign Launched",
            Body = campaign.Title,
            Type = "CampaignAlert",
            RelatedEntityId = request.CampaignId,
            RelatedEntityType = "Campaign",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var r in recipients)
            await SendPushIfEligibleAsync(r.MemberId, "Member", "New Campaign Launched", campaign.Title, actionUrl);
    }

    private async Task ProcessEventReminderAsync(NotificationRequest request)
    {
        var ev = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadEventContentAsync(request.EventId!), NotificationActivityOptions.DatabaseRead);
        if (ev is null) return;

        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveEventReminderRecipientsAsync(request.InstitutionId, ev.YearGroups),
            NotificationActivityOptions.DatabaseRead);
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = MemberUrl(institution, $"/events/{request.EventId}");
        var dateStr = ev.StartDate.ToString("dddd, MMMM d yyyy");

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "Upcoming Event",
            Body = $"{ev.Title} — {dateStr} at {ev.Venue}",
            Type = "EventReminder",
            RelatedEntityId = request.EventId,
            RelatedEntityType = "Event",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var r in recipients)
            await SendPushIfEligibleAsync(r.MemberId, "Member", "Upcoming Event", $"{ev.Title} — {dateStr} at {ev.Venue}", actionUrl);
    }

    private async Task ProcessSpotlightAlertAsync(NotificationRequest request)
    {
        var spotlight = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadSpotlightContentAsync(request.SpotlightId!), NotificationActivityOptions.DatabaseRead);
        if (spotlight is null) return;

        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveSpotlightAlertRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = MemberUrl(institution, "/spotlights");
        var memberName = !string.IsNullOrWhiteSpace(spotlight.MemberFirstName) ? $"{spotlight.MemberFirstName} {spotlight.MemberLastName}" : "A member";

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "New Spotlight",
            Body = $"{memberName} — {spotlight.Title}",
            Type = "SpotlightUpdate",
            RelatedEntityId = request.SpotlightId,
            RelatedEntityType = "Spotlight",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var r in recipients)
            await SendPushIfEligibleAsync(r.MemberId, "Member", "New Spotlight", $"{memberName} — {spotlight.Title}", actionUrl);
    }

    private async Task ProcessPaymentReceivedToAdminsAsync(NotificationRequest request)
    {
        var adminIds = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolvePaymentReceivedAdminRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        if (adminIds.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = AdminUrl(institution, "/contributions");
        var body = $"{request.MemberName} ({request.MemberEmail}) submitted a payment of GHS {request.Amount:N2} for the campaign \"{request.CampaignTitle}\". Please review and confirm.";

        var notifications = adminIds.Select(id => new Notification
        {
            RecipientId = id,
            RecipientType = "Admin",
            Title = "Payment Submitted",
            Body = body,
            Type = "PaymentReceived",
            RelatedEntityId = request.ContributionId,
            RelatedEntityType = "Contribution",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var id in adminIds)
            await SendPushIfEligibleAsync(id, "InstitutionStaff", "Payment Submitted", body, actionUrl);
    }

    private async Task ProcessContributionConfirmedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var body = string.IsNullOrWhiteSpace(request.MemberFirstName)
            ? $"Your payment of GHS {request.Amount:N2} for \"{request.CampaignTitle}\" has been received. Thank you!"
            : $"Thank you, {request.MemberFirstName} — your payment of GHS {request.Amount:N2} for \"{request.CampaignTitle}\" has been received.";

        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = "Contribution Confirmed",
            Body = body,
            Type = "ContributionConfirmed",
            RelatedEntityId = request.ContributionId,
            RelatedEntityType = "Contribution",
            ActionUrl = MemberUrl(institution, "/contributions"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);

        await SendMemberExternalAlertsIfEligibleAsync(request.MemberId!, institution, body, notification.Title, notification.ActionUrl);
    }

    private async Task ProcessContributionRejectedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var body = string.IsNullOrWhiteSpace(request.Reason)
            ? $"Your contribution for \"{request.CampaignTitle}\" was not confirmed. Please contact support or resubmit."
            : $"Your contribution for \"{request.CampaignTitle}\" was not confirmed. Reason: {request.Reason}. Please resubmit or contact support.";

        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = "Contribution Not Confirmed",
            Body = body,
            Type = "ContributionRejected",
            RelatedEntityId = request.ContributionId,
            RelatedEntityType = "Contribution",
            ActionUrl = MemberUrl(institution, "/contributions"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);

        // Reconciled behavior: both retired dispatchers now agree contribution-rejected
        // also gets an external alert, matching contribution-confirmed's treatment
        // (only one of the two previously did this).
        await SendMemberExternalAlertsIfEligibleAsync(request.MemberId!, institution, body, notification.Title, notification.ActionUrl);
    }

    private async Task ProcessMentorProfileDecisionAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = request.Approved == true ? "Mentor Application Approved" : "Mentor Application Not Approved",
            Body = request.Approved == true
                ? "Congratulations — your mentor application has been approved. You can now receive mentorship requests."
                : "Your mentor application was not approved this time.",
            Type = "MentorProfileDecision",
            RelatedEntityId = request.ProfileId,
            RelatedEntityType = "MentorProfile",
            ActionUrl = MemberUrl(institution, "/mentorship"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessStoreDeliveryStatusUpdatedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = "Order Delivery Update",
            Body = $"Your order #{request.OrderNumber} is now \"{request.NewStatus}\".",
            Type = "StoreDeliveryStatusUpdated",
            RelatedEntityId = request.OrderId,
            RelatedEntityType = "StoreOrder",
            ActionUrl = MemberUrl(institution, "/store/orders"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessServiceRequestUpdatedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = "Service Request Update",
            Body = $"Your \"{request.ServiceTypeName}\" request #{request.RequestNumber} is now \"{request.NewStage}\".",
            Type = "ServiceRequestUpdated",
            RelatedEntityId = request.RequestId,
            RelatedEntityType = "ServiceRequest",
            ActionUrl = MemberUrl(institution, "/services/requests"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessBroadcastAsync(NotificationRequest request)
    {
        var recipients = request.Recipients ?? [];
        if (recipients.Count == 0) return;

        var channels = request.Channels ?? [];
        if (channels.Contains("InApp", StringComparer.OrdinalIgnoreCase))
        {
            var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
            var notifications = recipients.Select(r => new Notification
            {
                RecipientId = r.Id,
                RecipientType = "Member",
                Title = string.IsNullOrWhiteSpace(request.Title) ? "Announcement" : request.Title,
                Body = request.Message!,
                Type = "Broadcast",
                ActionUrl = MemberUrl(institution, "/notifications"),
                ImageUrl = request.ImageUrl,
                CreatedBy = "system",
            }).ToList();
            await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);
        }

        if (channels.Contains("Sms", StringComparer.OrdinalIgnoreCase))
        {
            var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
            if (institution?.SmsNotificationsEnabled != false)
            {
                var smsMessage = ToSmsSafe(string.IsNullOrWhiteSpace(institution?.Name) ? request.Message! : $"{institution.Name}: {request.Message}");
                // Broadcasts override each member's individual SMS opt-in by design — an
                // emergency/announcement notice reaches everyone with a phone on file,
                // unlike transactional notifications which respect NotificationPreference.SmsAlerts.
                foreach (var r in recipients.Where(r => !string.IsNullOrWhiteSpace(r.Phone)))
                {
                    var sent = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.SendSmsAsync(r.Phone!, smsMessage), NotificationActivityOptions.ExternalGateway);
                    if (!sent) Workflow.Logger.LogWarning("Broadcast SMS reported failure for {Phone}", r.Phone);
                }
            }
        }

        if (channels.Contains("Email", StringComparer.OrdinalIgnoreCase))
        {
            var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
            if (institution?.EmailNotificationsEnabled != false)
            {
                var actionUrl = MemberUrl(institution, "/notifications");
                var title = string.IsNullOrWhiteSpace(request.Title) ? "Announcement" : request.Title;
                var imageUrl = request.ImageUrl ?? string.Empty;
                // Expression-tree lambdas (what Workflow.ExecuteActivityAsync's overload below takes)
                // can't contain a collection expression or a null-propagating operator, so both are
                // resolved into plain local variables first rather than inlined into the call.
                var brandName = institution is null ? null : institution.PortalName;
                var brandColor = institution is null ? null : institution.PrimaryColorHex;
                var brandSecondaryColor = institution is null ? null : institution.SecondaryColorHex;
                var brandLogo = institution is null ? null : institution.LogoUrl;
                foreach (var r in recipients.Where(r => !string.IsNullOrWhiteSpace(r.Email)))
                {
                    var to = new List<EmailContact> { new() { Email = r.Email, Name = r.FirstName } };
                    var emailRequest = new SendEmailRequest
                    {
                        To = to,
                        TemplateId = "notification",
                        TemplateVariables = new
                        {
                            first_name = r.FirstName,
                            title,
                            body = request.Message!,
                            badge_label = "Announcement",
                            pref_label = "you are a member of this community",
                            action_url = actionUrl,
                            action_label = "Open notifications",
                            image_url = imageUrl,
                            brand_name = brandName,
                            brand_color = brandColor,
                            brand_secondary_color = brandSecondaryColor,
                            brand_logo = brandLogo,
                        },
                    };
                    var context = $"broadcast email to {r.Email}";
                    var sent = await Workflow.ExecuteActivityAsync(
                        (NotificationDispatchActivities a) => a.SendEmailAsync(emailRequest, context),
                        NotificationActivityOptions.ExternalGateway);
                    if (!sent) Workflow.Logger.LogWarning("Broadcast email reported failure for {Email}", r.Email);
                }
            }
        }

        // A phone or desktop alert, for the people who have set the app up for them. A channel of its own, so a broadcast that does not ask
        // for it behaves exactly as before; the patch keeps a workflow that started earlier replaying the way it ran.
        if (channels.Contains("Push", StringComparer.OrdinalIgnoreCase) && Workflow.Patched("broadcast-push-channel"))
        {
            var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
            var pushTitle = string.IsNullOrWhiteSpace(request.Title) ? "Announcement" : request.Title;
            var pushUrl = MemberUrl(institution, "/notifications");
            foreach (var r in recipients)
                await SendPushIfEligibleAsync(r.Id, "Member", pushTitle, request.Message!, pushUrl);
        }
    }

    private async Task ProcessClassNoteAlertAsync(NotificationRequest request)
    {
        var note = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadClassNoteContentAsync(request.NoteId!), NotificationActivityOptions.DatabaseRead);
        if (note is null) return;

        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveClassNoteAlertRecipientsAsync(request.InstitutionId, note.YearGroup, note.AuthorId),
            NotificationActivityOptions.DatabaseRead);
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var body = $"{request.AuthorName} posted a note to the Class of {note.YearGroup} wall.";

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "New Class Note",
            Body = body,
            Type = "ClassNoteAlert",
            RelatedEntityId = request.NoteId,
            RelatedEntityType = "ClassNote",
            ActionUrl = MemberUrl(institution, "/dashboard"),
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        var classNoteActionUrl = MemberUrl(institution, "/dashboard");
        foreach (var r in recipients)
        {
            await SendExternalAlertsAsync(r.Phone, r.SmsAlerts, institution?.SmsNotificationsEnabled != false, institution?.Name, body, classNoteActionUrl);
            await SendPushIfEligibleAsync(r.MemberId, "Member", "New Class Note", body, classNoteActionUrl);
        }
    }

    private async Task ProcessMentorshipRequestReceivedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MentorMemberId!,
            RecipientType = "Member",
            Title = "New Mentorship Request",
            Body = $"{request.MenteeName} has requested mentorship from you in {request.Area}.",
            Type = "MentorshipRequestReceived",
            RelatedEntityId = request.RequestId,
            RelatedEntityType = "MentorshipRequest",
            ActionUrl = MemberUrl(institution, "/mentorship"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
        if (Workflow.Patched("mentorship-request-push"))
            await SendPushIfEligibleAsync(notification.RecipientId, "Member", notification.Title, notification.Body, notification.ActionUrl);
    }

    private async Task ProcessMentorshipRequestDecisionAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MenteeId!,
            RecipientType = "Member",
            Title = request.Accepted == true ? "Mentorship Request Accepted" : "Mentorship Request Declined",
            Body = request.Accepted == true
                ? $"Your mentorship request in {request.Area} was accepted. You can now connect with your mentor."
                : $"Your mentorship request in {request.Area} was declined.",
            Type = "MentorshipRequestDecision",
            RelatedEntityId = request.RequestId,
            RelatedEntityType = "MentorshipRequest",
            ActionUrl = MemberUrl(institution, "/mentorship"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessIntroductionUpdateAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.NoticeRecipientId!,
            RecipientType = "Member",
            Title = request.NoticeTitle ?? "Introductions",
            Body = request.NoticeBody ?? string.Empty,
            Type = "IntroductionUpdate",
            RelatedEntityId = request.NoticeKey ?? request.RequestId,
            RelatedEntityType = "Introduction",
            ActionUrl = MemberUrl(institution, $"/connections/{request.RequestId}"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
        // For a member who is away from the app: a phone or desktop alert. Same words as the in-app notice, which never carry a message or a note.
        // (The page itself stays quiet when the member is looking at the app: see public/sw.js.)
        await SendPushIfEligibleAsync(request.NoticeRecipientId!, "Member", notification.Title, notification.Body, notification.ActionUrl);
        // Someone asking to connect is the one notice worth reaching a member who has stopped visiting: email, and a text if they opted in.
        if (request.NoticeExternal && Workflow.Patched("intro-external-alerts"))
            await SendIntroductionExternalAsync(request, institution, notification.Title, notification.Body, notification.ActionUrl);
    }

    private async Task SendIntroductionExternalAsync(NotificationRequest request, InstitutionContactInfo? institution, string title, string body, string actionUrl)
    {
        var member = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadMemberWithPreferenceAsync(request.NoticeRecipientId!), NotificationActivityOptions.DatabaseRead);
        if (member is null) return;

        await SendExternalAlertsAsync(member.Phone, member.SmsAlerts, institution?.SmsNotificationsEnabled != false, institution?.Name, body, actionUrl);

        if (string.IsNullOrWhiteSpace(member.Email) || institution?.EmailNotificationsEnabled == false) return;
        // Expression-tree lambdas cannot hold a collection expression or a null-propagating call, so these are resolved first.
        var brandName = institution is null ? null : institution.PortalName;
        var brandColor = institution is null ? null : institution.PrimaryColorHex;
        var brandSecondaryColor = institution is null ? null : institution.SecondaryColorHex;
        var brandLogo = institution is null ? null : institution.LogoUrl;
        var emailRequest = new SendEmailRequest
        {
            To = new List<EmailContact> { new() { Email = member.Email, Name = member.FirstName } },
            TemplateId = "notification",
            TemplateVariables = new
            {
                first_name = member.FirstName,
                title,
                body,
                badge_label = "Connection request",
                pref_label = "you are a member of this community",
                action_url = actionUrl,
                action_label = "See who it is",
                image_url = string.Empty,
                brand_name = brandName,
                brand_color = brandColor,
                brand_secondary_color = brandSecondaryColor,
                brand_logo = brandLogo,
            },
        };
        var context = $"introduction email to {member.Email}";
        var sent = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.SendEmailAsync(emailRequest, context), NotificationActivityOptions.ExternalGateway);
        if (!sent) Workflow.Logger.LogWarning("Introduction email reported failure for {Email}", member.Email);
    }

    private async Task ProcessForumReplyAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.ThreadAuthorId!,
            RecipientType = "Member",
            Title = "New Reply to Your Thread",
            Body = $"{request.ReplierName} replied to \"{request.ThreadTitle}\".",
            Type = "ForumReply",
            RelatedEntityId = request.ThreadId,
            RelatedEntityType = "ForumThread",
            ActionUrl = MemberUrl(institution, $"/forum/{request.ThreadId}"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
        if (Workflow.Patched("forum-reply-push"))
            await SendPushIfEligibleAsync(notification.RecipientId, "Member", notification.Title, notification.Body, notification.ActionUrl);
    }

    /// <summary>
    /// Only members whose new status is "Active"/"Reinstated" (approved, or
    /// unbanned) can actually log in to see an in-app row — everyone else
    /// (rejected/blocked/banned) is reached by SMS only here; the
    /// caller (MemberManagementService) separately sends an email for every
    /// transition, since email is the one channel that reaches a member
    /// regardless of whether they can currently sign in.
    ///
    /// "Reinstated" is a distinct NewStatus from "Active" purely for this
    /// switch's benefit — UnbanMemberAsync still persists Member.Status as
    /// "Active" in the DB, but tells the notification pipeline "Reinstated"
    /// so an unbanned member doesn't get told "You're Approved!" as if they
    /// were a brand-new registrant.
    /// </summary>
    private async Task ProcessMemberStatusChangedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var (title, body) = request.NewStatus switch
        {
            "Active" => ("Welcome — You're Approved!", string.IsNullOrWhiteSpace(request.MemberFirstName)
                ? "Your membership has been approved. Welcome aboard!"
                : $"Welcome, {request.MemberFirstName} — your membership has been approved. You now have full access to the portal."),
            "Reinstated" => ("Account Reinstated", string.IsNullOrWhiteSpace(request.MemberFirstName)
                ? "Your account has been reinstated. You can log back in now."
                : $"Good news, {request.MemberFirstName} — your account has been reinstated. You can log back in now."),
            "Suspended" => ("Registration Not Approved", string.IsNullOrWhiteSpace(request.Reason)
                ? "Your registration was not approved this time. You're welcome to register again."
                : $"Your registration was not approved. Reason: {request.Reason}. You're welcome to register again."),
            "Blocked" => ("Registration Blocked", "Your registration was not approved after multiple attempts, and this email address can no longer be used to register."),
            "Banned" => ("Account Suspended", string.IsNullOrWhiteSpace(request.Reason)
                ? "Your account has been suspended. Please contact your institution for details."
                : $"Your account has been suspended. Reason: {request.Reason}."),
            _ => ("Account Status Updated", "Your account status has been updated."),
        };

        var inAppBody = body;

        if (request.NewStatus is "Active" or "Reinstated")
        {
            var notification = new Notification
            {
                RecipientId = request.MemberId!,
                RecipientType = "Member",
                Title = title,
                Body = inAppBody,
                Type = "MemberStatusChanged",
                RelatedEntityId = request.MemberId,
                RelatedEntityType = "Member",
                ActionUrl = MemberUrl(institution, "/"),
                CreatedBy = "system",
            };
            await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
        }

        await SendMemberExternalAlertsIfEligibleAsync(request.MemberId!, institution, body, title, MemberUrl(institution, "/"));
    }

    private async Task ProcessNewMemberPendingApprovalAsync(NotificationRequest request)
    {
        var adminIds = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolvePendingApprovalAdminRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        if (adminIds.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = AdminUrl(institution, "/members");

        var notifications = adminIds.Select(id => new Notification
        {
            RecipientId = id,
            RecipientType = "Admin",
            Title = "New Member Awaiting Approval",
            Body = $"{request.MemberName} ({request.MemberEmail}) registered and is waiting for approval.",
            Type = "NewMemberPendingApproval",
            RelatedEntityId = request.MemberId,
            RelatedEntityType = "Member",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var id in adminIds)
            await SendPushIfEligibleAsync(id, "InstitutionStaff", "New Member Awaiting Approval", $"{request.MemberName} ({request.MemberEmail}) registered and is waiting for approval.", actionUrl);
    }

    private async Task SendReportEmailsAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveReportEmailRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);

        var brandName = institution is null ? null : institution.PortalName;
        var brandColor = institution is null ? null : institution.PrimaryColorHex;
        var brandSecondaryColor = institution is null ? null : institution.SecondaryColorHex;
        var brandLogo = institution is null ? null : institution.LogoUrl;
        var actionUrl = AdminUrl(institution, request.ActionPath ?? "/flagged-content");
        foreach (var admin in recipients)
        {
            // One message each, so no administrator sees the others' addresses.
            var emailRequest = new SendEmailRequest
            {
                To = new List<EmailContact> { admin },
                TemplateId = "notification",
                TemplateVariables = new
                {
                    first_name = admin.Name,
                    title = request.NotificationTitle,
                    body = request.NotificationMessage,
                    badge_label = "Report",
                    pref_label = "you are an administrator of this community",
                    action_url = actionUrl,
                    action_label = "Review the report",
                    image_url = string.Empty,
                    brand_name = brandName,
                    brand_color = brandColor,
                    brand_secondary_color = brandSecondaryColor,
                    brand_logo = brandLogo,
                },
            };
            var context = $"content report email to {admin.Email}";
            var sent = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.SendEmailAsync(emailRequest, context), NotificationActivityOptions.ExternalGateway);
            if (!sent) Workflow.Logger.LogWarning("Content report email reported failure for {Email}", admin.Email);
        }
    }

    private async Task ProcessRequestAwaitingReviewAsync(NotificationRequest request)
    {
        // Only requests of this type take this path, and none existed before it did, so running workflows replay unchanged.
        if (request.NotificationType == "ContentReported") await SendReportEmailsAsync(request);

        var adminIds = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveReviewRequestAdminRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        if (adminIds.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var title = request.NotificationTitle!;
        var body = request.NotificationMessage!;
        var actionUrl = AdminUrl(institution, request.ActionPath ?? "/dashboard");

        var notifications = adminIds.Select(id => new Notification
        {
            RecipientId = id,
            RecipientType = "Admin",
            Title = title,
            Body = body,
            Type = request.NotificationType!,
            RelatedEntityId = request.RequestId,
            RelatedEntityType = request.RelatedEntityType,
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);

        foreach (var id in adminIds)
            await SendPushIfEligibleAsync(id, "InstitutionStaff", title, body, actionUrl);
    }

    private async Task ProcessReferralRegisteredAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.ReferrerId!,
            RecipientType = "Member",
            Title = "Your Referral Joined!",
            Body = $"{request.ReferredName} signed up using your referral link.",
            Type = "ReferralRegistered",
            RelatedEntityType = "Referral",
            ActionUrl = MemberUrl(institution, "/referrals"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessEventRsvpConfirmedAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = "RSVP Confirmed",
            Body = $"You're confirmed for \"{request.EventTitle}\". See you there!",
            Type = "EventRsvpConfirmed",
            RelatedEntityId = request.EventId,
            RelatedEntityType = "Event",
            ActionUrl = MemberUrl(institution, $"/events/{request.EventId}"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessMemberLifecycleAsync(NotificationRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.MemberId)) return;
        var member = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.LoadMemberWithPreferenceAsync(request.MemberId!),
            NotificationActivityOptions.DatabaseRead);
        if (member is null) return;

        // Event and campaign lifecycle notifications use the same opt-out switch as
        // their ordinary alerts. Explicit opt-outs must never be bypassed by a
        // state-change notification.
        var eventKinds = request.Kind is NotificationKind.EventCancelled or NotificationKind.EventDetailsChanged
            or NotificationKind.EventRsvpCancelled;
        if (eventKinds && !member.EventReminders) return;

        var institution = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId,
            RecipientType = "Member",
            Title = request.NotificationTitle ?? "Update",
            Body = request.NotificationMessage ?? string.Empty,
            Type = request.NotificationType ?? request.Kind.ToString(),
            RelatedEntityId = request.EventId,
            RelatedEntityType = request.RelatedEntityType ?? "Event",
            ActionUrl = MemberUrl(institution, request.RelatedEntityType == "Campaign" ? "/contributions" : $"/events/{request.EventId}"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification),
            NotificationActivityOptions.DatabaseWrite);
        // A member who cancels their own RSVP just did it themselves. They get the in-app record, but no
        // SMS, push or email telling them what they already know. The patch marker keeps
        // workflows already running when this shipped replaying the old way.
        if (Workflow.Patched("rsvp-cancel-no-external-alerts") && request.Kind == NotificationKind.EventRsvpCancelled) return;
        await SendMemberExternalAlertsIfEligibleAsync(request.MemberId, institution, notification.Body, notification.Title, notification.ActionUrl);
    }

    /// <summary>
    /// The organiser posted an update to an event: an in-app notice and a push, nothing paid. SMS and email are
    /// left out on purpose, since an event can have a long list of attendees and every update would cost per message.
    /// Members who switched event reminders off are respected.
    /// </summary>
    private async Task ProcessEventUpdatePostedAsync(NotificationRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.MemberId)) return;
        var member = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.LoadMemberWithPreferenceAsync(request.MemberId!),
            NotificationActivityOptions.DatabaseRead);
        if (member is null || !member.EventReminders) return;

        var institution = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId,
            RecipientType = "Member",
            Title = request.NotificationTitle ?? "New event update",
            Body = request.NotificationMessage ?? string.Empty,
            Type = request.NotificationType ?? request.Kind.ToString(),
            RelatedEntityId = request.EventId,
            RelatedEntityType = "Event",
            ActionUrl = MemberUrl(institution, $"/events/{request.EventId}#updates"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification),
            NotificationActivityOptions.DatabaseWrite);
        await SendPushIfEligibleAsync(request.MemberId, "Member", notification.Title, notification.Body, notification.ActionUrl);
    }

    private async Task ProcessSpotlightDecisionAsync(NotificationRequest request)
    {
        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var notification = new Notification
        {
            RecipientId = request.MemberId!,
            RecipientType = "Member",
            Title = request.Approved == true ? "Your Spotlight Was Approved!" : "Spotlight Not Approved",
            Body = request.Approved == true
                ? "Congratulations — your spotlight submission is now live for everyone to see."
                : string.IsNullOrWhiteSpace(request.Reason)
                    ? "Your spotlight submission was not approved this time."
                    : $"Your spotlight submission was not approved. Reason: {request.Reason}.",
            Type = "SpotlightDecision",
            RelatedEntityId = request.SpotlightId,
            RelatedEntityType = "Spotlight",
            ActionUrl = MemberUrl(institution, "/spotlights"),
            CreatedBy = "system",
        };
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationAsync(request.InstitutionId, notification), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessBirthdayShoutoutAsync(NotificationRequest request)
    {
        var recipients = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.ResolveSpotlightAlertRecipientsAsync(request.InstitutionId),
            NotificationActivityOptions.DatabaseRead);
        recipients = recipients.Where(r => r.MemberId != request.MemberId).ToList();
        if (recipients.Count == 0) return;

        var institution = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadInstitutionAsync(request.InstitutionId), NotificationActivityOptions.DatabaseRead);
        var actionUrl = MemberUrl(institution, $"/forum/{request.ThreadId}");
        var body = $"It's {request.MemberName}'s birthday today! Drop by the forum and wish them well.";

        var notifications = recipients.Select(r => new Notification
        {
            RecipientId = r.MemberId,
            RecipientType = "Member",
            Title = "Birthday Shoutout",
            Body = body,
            Type = "BirthdayShoutout",
            RelatedEntityId = request.ThreadId,
            RelatedEntityType = "ForumThread",
            ActionUrl = actionUrl,
            CreatedBy = "system",
        }).ToList();
        await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.CreateNotificationsAsync(request.InstitutionId, notifications), NotificationActivityOptions.DatabaseWrite);
    }

    private async Task ProcessEmailAsync(NotificationRequest request)
    {
        var context = request.EmailContext ?? "notification-dispatch";

        var sent = await Workflow.ExecuteActivityAsync(
            (NotificationDispatchActivities a) => a.SendEmailAsync(request.EmailRequest!, context),
            NotificationActivityOptions.ExternalGateway);
        if (!sent) Workflow.Logger.LogWarning("Email send reported failure ({Context})", context);
    }

    private async Task SendMemberExternalAlertsIfEligibleAsync(string memberId, InstitutionContactInfo? institution, string message, string title = "Update", string? actionUrl = null)
    {
        var member = await Workflow.ExecuteActivityAsync((NotificationDispatchActivities a) => a.LoadMemberWithPreferenceAsync(memberId), NotificationActivityOptions.DatabaseRead);
        if (member is null) return;

        await SendExternalAlertsAsync(member.Phone, member.SmsAlerts, institution?.SmsNotificationsEnabled != false, institution?.Name, message, actionUrl);
        await SendPushIfEligibleAsync(memberId, "Member", title, message, actionUrl);
    }

    private static string MemberUrl(InstitutionContactInfo? institution, string path) =>
        string.IsNullOrEmpty(institution?.MemberPortalUrl) ? string.Empty : $"{institution.MemberPortalUrl}{path}";

    private static string AdminUrl(InstitutionContactInfo? institution, string path) =>
        string.IsNullOrEmpty(institution?.AdminPortalUrl) ? string.Empty : $"{institution.AdminPortalUrl}{path}";
}
