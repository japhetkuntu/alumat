using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <summary>Lets a member report something another member posted. Institution admins review it.</summary>
[Authorize]
public class ReportsController(
    IAlumniPgRepository<ContentReport> reportRepo,
    IAlumniPgRepository<ForumThread> threadRepo,
    IAlumniPgRepository<ForumPost> postRepo,
    IAlumniPgRepository<MentorProfile> mentorRepo,
    IAlumniPgRepository<Job> jobRepo,
    IAlumniPgRepository<BusinessListing> listingRepo,
    IAlumniPgRepository<Spotlight> spotlightRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    ITemporalClientProvider temporalProvider,
    ICurrentTenantService currentTenant,
    ILogger<ReportsController> logger) : DefaultController
{
    [HttpGet("reasons")]
    [SwaggerOperation(Summary = "List the reasons a member can pick when reporting")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<string[]>))]
    public IActionResult GetReasons() => ContentReportReasons.All.ToOkApiResponse().ToActionResult();

    [HttpPost]
    [SwaggerOperation(Summary = "Report content", Description = "Reports a member's profile, a forum thread or reply, mentor profile, job, business listing or spotlight to the institution's admins.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Create([FromBody] CreateContentReportRequest request)
    {
        var member = User.GetAccount();

        if (!ContentReportTypes.All.Contains(request.EntityType))
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("That kind of content can't be reported.").ToActionResult();
        if (!ContentReportReasons.All.Contains(request.Reason))
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please choose a reason.").ToActionResult();

        // A reply's title is written here from the reply itself: the admin needs to see what was said and where,
        // and the member's app can't be trusted to say it.
        string? title = null;
        if (request.EntityType == ContentReportTypes.ForumPost)
        {
            var post = await postRepo.GetByIdAsync(request.EntityId);
            if (post is null || post.IsDeleted)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("That item no longer exists.").ToActionResult();
            if (post.AuthorId == member.Id)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("You can't report your own reply.").ToActionResult();
            var threadTitle = post.Thread?.Title;
            if (string.IsNullOrWhiteSpace(threadTitle))
                threadTitle = (await threadRepo.GetByIdAsync(post.ThreadId))?.Title;
            title = ForumPostReportTitle(post, threadTitle);
        }

        if (request.EntityType == ContentReportTypes.Member)
        {
            if (request.EntityId == member.Id)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("You can't report your own profile.").ToActionResult();
            // The same rule as the directory: only a member who can be seen there can be reported from there.
            var person = await memberRepo.GetByIdAsync(request.EntityId);
            if (person is null || person.Status != "Active")
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("That member is no longer here.").ToActionResult();
            title = $"{person.FirstName} {person.LastName}".Trim();
        }

        var exists = title is not null || request.EntityType switch
        {
            ContentReportTypes.ForumThread => await threadRepo.GetByIdAsync(request.EntityId) is not null,
            ContentReportTypes.MentorProfile => await mentorRepo.GetByIdAsync(request.EntityId) is not null,
            ContentReportTypes.Job => await jobRepo.GetByIdAsync(request.EntityId) is not null,
            ContentReportTypes.BusinessListing => await listingRepo.GetByIdAsync(request.EntityId) is not null,
            ContentReportTypes.Spotlight => await spotlightRepo.GetByIdAsync(request.EntityId) is { Status: "Approved" },
            _ => false,
        };
        if (!exists)
            return ApiResponseExtensions.ToNotFoundApiResponse<object>("That item no longer exists.").ToActionResult();

        // Reporting the same thing twice while it is still open changes nothing, so it is accepted quietly.
        var already = await reportRepo.GetOneAsync(r =>
            r.ReporterMemberId == member.Id && r.EntityType == request.EntityType && r.EntityId == request.EntityId
            && r.Status == ContentReportStatuses.Open);
        if (already is null)
        {
            var report = new ContentReport
            {
                ReporterMemberId = member.Id,
                ReporterName = member.Name,
                EntityType = request.EntityType,
                EntityId = request.EntityId,
                EntityTitle = title ?? (request.EntityTitle ?? string.Empty).Trim(),
                Reason = request.Reason,
                Details = string.IsNullOrWhiteSpace(request.Details) ? null : request.Details.Trim(),
                CreatedBy = member.Id,
            };
            await reportRepo.AddAsync(report);
            await temporalProvider.EnqueueNotificationAsync(
                ReviewAlerts.ContentReported(currentTenant.InstitutionId!, report.Id, request.Reason, DateTime.UtcNow), logger);
            logger.LogInformation("Content report created by member {MemberId} for {Type} {EntityId}", member.Id, request.EntityType, request.EntityId);
        }

        return new object().ToOkApiResponse("Thank you. Your report has been sent to the administrators.").ToActionResult();
    }

    /// <summary>Who wrote it, in which thread, and what it said (shortened), e.g. <c>Ama Mensah in "Jobs in Accra": Text me on…</c>.</summary>
    public static string ForumPostReportTitle(ForumPost post, string? threadTitle)
    {
        var author = $"{post.Author?.FirstName} {post.Author?.LastName}".Trim();
        if (author.Length == 0) author = "A member";
        var text = string.Join(' ', post.Content.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
        if (text.Length > 280) text = text[..277].TrimEnd() + "…";
        return string.IsNullOrWhiteSpace(threadTitle)
            ? $"{author}: {text}"
            : $"{author} in \"{threadTitle.Trim()}\": {text}";
    }
}
