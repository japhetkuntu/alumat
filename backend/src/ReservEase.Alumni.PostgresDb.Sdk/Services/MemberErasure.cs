using Microsoft.Extensions.Logging;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>
/// Closes a member's account and removes their personal data. Shared by the member deleting their own account and by platform staff
/// deleting one, so the two can never drift apart on what is erased and what is kept.
/// <para>
/// Removed outright: notifications, preferences, devices, badges, group memberships, RSVPs, pledges, listings, spotlights, mentoring
/// and private conversations. Kept for the institution's books and for other members, with the name and contact details replaced by
/// "Former member": payments, orders, service requests, forum posts and class notes, referrals. The member row stays as a shell that
/// can no longer sign in.
/// </para>
/// </summary>
public class MemberErasure(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Notification> notificationRepo,
    IAlumniPgRepository<NotificationPreference> preferenceRepo,
    IAlumniPgRepository<PushSubscription> pushRepo,
    IAlumniPgRepository<DeviceToken> deviceTokenRepo,
    IAlumniPgRepository<MentorProfile> mentorRepo,
    IAlumniPgRepository<MentorshipRequest> mentorshipRequestRepo,
    IAlumniPgRepository<BusinessListing> listingRepo,
    IAlumniPgRepository<Spotlight> spotlightRepo,
    IAlumniPgRepository<CommunityMembership> communityMembershipRepo,
    IAlumniPgRepository<EventRsvp> rsvpRepo,
    IAlumniPgRepository<MemberBadge> badgeRepo,
    IAlumniPgRepository<RecurringContribution> recurringRepo,
    IAlumniPgRepository<Pledge> pledgeRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<PaymentTransaction> transactionRepo,
    IAlumniPgRepository<StoreOrder> storeOrderRepo,
    IAlumniPgRepository<ServiceRequest> serviceRequestRepo,
    IAlumniPgRepository<ForumThread> forumThreadRepo,
    IAlumniPgRepository<ForumPost> forumPostRepo,
    IAlumniPgRepository<ClassNote> classNoteRepo,
    IAlumniPgRepository<ClassNoteLike> classNoteLikeRepo,
    IAlumniPgRepository<Referral> referralRepo,
    IAlumniPgRepository<Introduction> introductionRepo,
    IAlumniPgRepository<IntroductionMessage> introductionMessageRepo,
    IAlumniPgRepository<MemberBlock> memberBlockRepo,
    ILogger<MemberErasure> logger,
    ReservEase.Alumni.PostgresDb.Sdk.Integrations.IntegrationStatusCache? integrationCache = null,
    MemberSessionGuard? sessionGuard = null)
{
    /// <summary>
    /// Erases the member. <paramref name="anyInstitution"/> is for platform staff, who work across every institution and so read
    /// without the usual single-institution filter. Every lookup here is by the member's own id, so that never widens what is touched.
    /// </summary>
    public async Task EraseAsync(MemberEntity member, string actorId, bool anyInstitution = false)
    {
        var id = member.Id;

        // ── Personal content and preferences: removed outright ─────────────────────────────
        foreach (var n in await notificationRepo.GetAllAsync(n => n.RecipientId == id && n.RecipientType == "Member", ignoreQueryFilters: anyInstitution)) await notificationRepo.RemoveAsync(n);
        foreach (var p in await preferenceRepo.GetAllAsync(p => p.MemberId == id, ignoreQueryFilters: anyInstitution)) await preferenceRepo.RemoveAsync(p);
        foreach (var s in await pushRepo.GetAllAsync(s => s.OwnerId == id && s.OwnerType == PushSubscriptionOwnerTypes.Member, ignoreQueryFilters: anyInstitution)) await pushRepo.RemoveAsync(s);
        foreach (var d in await deviceTokenRepo.GetAllAsync(d => d.MemberId == id, ignoreQueryFilters: anyInstitution)) await deviceTokenRepo.RemoveAsync(d);
        foreach (var b in await badgeRepo.GetAllAsync(b => b.MemberId == id, ignoreQueryFilters: anyInstitution)) await badgeRepo.RemoveAsync(b);
        foreach (var m in await communityMembershipRepo.GetAllAsync(m => m.MemberId == id, ignoreQueryFilters: anyInstitution)) await communityMembershipRepo.RemoveAsync(m);
        foreach (var r in await rsvpRepo.GetAllAsync(r => r.MemberId == id, ignoreQueryFilters: anyInstitution)) await rsvpRepo.RemoveAsync(r);
        foreach (var p in await pledgeRepo.GetAllAsync(p => p.MemberId == id, ignoreQueryFilters: anyInstitution)) await pledgeRepo.RemoveAsync(p);
        foreach (var l in await listingRepo.GetAllAsync(l => l.MemberId == id, ignoreQueryFilters: anyInstitution)) await listingRepo.RemoveAsync(l);
        foreach (var s in await spotlightRepo.GetAllAsync(s => s.MemberId == id, ignoreQueryFilters: anyInstitution)) await spotlightRepo.RemoveAsync(s);

        // Mentoring: the profile, requests made to it, and requests this member made as a mentee.
        var mentorProfiles = (await mentorRepo.GetAllAsync(p => p.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        var profileIds = mentorProfiles.Select(p => p.Id).ToList();
        foreach (var req in await mentorshipRequestRepo.GetAllAsync(r => r.MenteeId == id || profileIds.Contains(r.MentorProfileId), ignoreQueryFilters: anyInstitution))
            await mentorshipRequestRepo.RemoveAsync(req);
        foreach (var p in mentorProfiles) await mentorRepo.RemoveAsync(p);

        // Introductions: private conversations go with the account (the other member loses the chat, as with any deleted account), and so do blocks.
        var intros = (await introductionRepo.GetAllAsync(i => i.RequesterId == id || i.RecipientId == id, ignoreQueryFilters: anyInstitution)).ToList();
        var introIds = intros.Select(i => i.Id).ToList();
        if (introIds.Count > 0)
            foreach (var m in await introductionMessageRepo.GetAllAsync(m => introIds.Contains(m.IntroductionId), ignoreQueryFilters: anyInstitution)) await introductionMessageRepo.RemoveAsync(m);
        foreach (var i in intros) await introductionRepo.RemoveAsync(i);
        foreach (var bl in await memberBlockRepo.GetAllAsync(x => x.BlockerId == id || x.BlockedId == id, ignoreQueryFilters: anyInstitution)) await memberBlockRepo.RemoveAsync(bl);

        // A monthly gift must stop with the account.
        var recurring = (await recurringRepo.GetAllAsync(r => r.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var r in recurring) { r.Status = "Cancelled"; r.Member = Former(r.Member); }
        if (recurring.Count > 0) await recurringRepo.UpdateRangeAsync(recurring);

        // ── Money and order records: kept for the institution's books, identity removed ─────
        var contributions = (await contributionRepo.GetAllAsync(c => c.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var c in contributions) c.Member = Former(c.Member);
        if (contributions.Count > 0) await contributionRepo.UpdateRangeAsync(contributions);

        var transactions = (await transactionRepo.GetAllAsync(t => t.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var t in transactions) t.Member = Former(t.Member);
        if (transactions.Count > 0) await transactionRepo.UpdateRangeAsync(transactions);

        var orders = (await storeOrderRepo.GetAllAsync(o => o.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var o in orders) o.Member = Former(o.Member);
        if (orders.Count > 0) await storeOrderRepo.UpdateRangeAsync(orders);

        var requests = (await serviceRequestRepo.GetAllAsync(r => r.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var r in requests) r.Member = Former(r.Member);
        if (requests.Count > 0) await serviceRequestRepo.UpdateRangeAsync(requests);

        // ── Things the member wrote or took part in: kept for everyone else, identity removed ──
        // Forum threads and posts and class notes stay (other people's replies depend on them) but show "Former member".
        var threads = (await forumThreadRepo.GetAllAsync(t => t.AuthorId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var t in threads) t.Author = Former(t.Author);
        if (threads.Count > 0) await forumThreadRepo.UpdateRangeAsync(threads);

        var posts = (await forumPostRepo.GetAllAsync(p => p.AuthorId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var p in posts) p.Author = Former(p.Author);
        if (posts.Count > 0) await forumPostRepo.UpdateRangeAsync(posts);

        var notes = (await classNoteRepo.GetAllAsync(n => n.AuthorId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var n in notes) n.Author = Former(n.Author);
        if (notes.Count > 0) await classNoteRepo.UpdateRangeAsync(notes);

        // Likes this member gave are personal activity: removed, and the notes' counts brought back down.
        var likes = (await classNoteLikeRepo.GetAllAsync(l => l.MemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        if (likes.Count > 0)
        {
            var likedNoteIds = likes.Select(l => l.ClassNoteId).Distinct().ToList();
            var likedNotes = (await classNoteRepo.GetAllAsync(n => likedNoteIds.Contains(n.Id), ignoreQueryFilters: anyInstitution)).ToList();
            foreach (var note in likedNotes)
                note.LikeCount = Math.Max(0, note.LikeCount - likes.Count(l => l.ClassNoteId == note.Id));
            if (likedNotes.Count > 0) await classNoteRepo.UpdateRangeAsync(likedNotes);
            foreach (var like in likes) await classNoteLikeRepo.RemoveAsync(like);
        }

        // Referrals: as the referrer the member's name goes (the invited person's own address belongs to them and stays);
        // as the referred person the member's email and name go.
        var referrals = (await referralRepo.GetAllAsync(r => r.ReferrerId == id || r.ReferredMemberId == id, ignoreQueryFilters: anyInstitution)).ToList();
        foreach (var r in referrals)
        {
            if (r.ReferrerId == id) r.Referrer = Former(r.Referrer);
            if (r.ReferredMemberId == id)
            {
                r.ReferredEmail = $"deleted-{id}@removed.invalid";
                r.ReferredMember = Former(r.ReferredMember);
            }
        }
        if (referrals.Count > 0) await referralRepo.UpdateRangeAsync(referrals);

        // ── The member row itself: personal fields cleared, sign-in made impossible ─────────
        member.FirstName = "Former";
        member.LastName = "member";
        member.Email = $"deleted-{id}@removed.invalid";
        member.Phone = null;
        member.Password = BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N"));
        // A partner asking about this student ID must no longer be told it belongs to a member.
        if (integrationCache is not null) await integrationCache.ForgetAsync(member.InstitutionId, member.StudentId);
        member.StudentId = null;
        member.DateOfBirth = null;
        member.Program = null;
        member.Company = null;
        member.JobTitle = null;
        member.Location = null;
        member.ShowOnAlumniMap = false;
        member.MapLatitude = null;
        member.MapLongitude = null;
        member.LinkedInUrl = null;
        member.Bio = null;
        member.ProfilePictureUrl = null;
        member.EmailVerificationToken = null;
        member.BanReason = null;
        member.YearOfEntry = null;
        member.House = null;
        member.StudentStatus = null;
        member.PrefectStatus = null;
        member.ClubsAndSocieties = null;
        member.LeadershipRoles = null;
        member.Achievements = null;
        member.Skills = null;
        member.Interests = null;
        member.ReferralCode = null;
        member.IsMembershipActive = false;
        member.Status = "Deleted";
        member.UpdatedBy = actorId;
        await memberRepo.UpdateAsync(member);

        // A deleted account must not keep working on a session that is already open.
        if (sessionGuard is not null) await sessionGuard.BlockAsync(id);

        logger.LogInformation("Member {MemberId} erased by {ActorId}", id, actorId);
    }

    /// <summary>Keeps the member's id and number (so a receipt still ties to a record) but drops name, email and photo.</summary>
    private static MemberSnapshot? Former(MemberSnapshot? snapshot) => snapshot is null ? null : new MemberSnapshot
    {
        Id = snapshot.Id,
        FirstName = "Former",
        LastName = "member",
        Email = string.Empty,
        ProfilePictureUrl = null,
        MemberNumber = snapshot.MemberNumber,
    };
}
