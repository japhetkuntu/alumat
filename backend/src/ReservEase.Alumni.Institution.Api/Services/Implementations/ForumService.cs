using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

public class ForumService(
    IAlumniPgRepository<ForumCategory> categoryRepo,
    IAlumniPgRepository<ForumThread> threadRepo,
    IAlumniPgRepository<Member> memberRepo,
    IInstitutionAuditLogService auditLog,
    ILogger<ForumService> logger,
    IAlumniPgRepository<ForumPost>? postRepo = null) : IForumService
{
    public async Task<IApiResponse<PgPagedResult<ForumCategoryDto>>> GetCategoriesAsync(BaseFilter filter)
    {
        try
        {
            logger.LogInformation("GetCategories request — filter: {Filter}", filter.Serialize());
            var result = await categoryRepo.GetPagedAsync(filter.Page, filter.PageSize, filter.SortColumn ?? "SortOrder", filter.SortDir ?? "asc");
            var dtoResult = new PgPagedResult<ForumCategoryDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(c => c.ToDto()).ToList(),
            };
            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving forum categories");
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<ForumCategoryDto>>("Failed to retrieve categories");
        }
    }

    public async Task<IApiResponse<ForumCategoryDto>> CreateCategoryAsync(string name, string? description, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<ForumCategoryDto>("Scoped admins cannot manage forums");

            logger.LogInformation("CreateCategory request — name: {Name} by admin {AdminId}", name, admin.Id);

            name = name.Trim();
            if (string.IsNullOrWhiteSpace(name))
                return ApiResponseExtensions.ToBadRequestApiResponse<ForumCategoryDto>("Category name is required");

            var existing = await categoryRepo.GetOneAsync(c => c.Name == name);
            if (existing is not null)
                return ApiResponseExtensions.ToConflictApiResponse<ForumCategoryDto>("Category already exists");

            // New categories go to the end of the list, after the starter set.
            var nextOrder = (await categoryRepo.GetAllAsync()).Select(c => c.SortOrder).DefaultIfEmpty(0).Max() + 1;
            var category = new ForumCategory { Name = name, Description = description, SortOrder = nextOrder, CreatedBy = admin.Id };
            await categoryRepo.AddAsync(category);
            logger.LogInformation("ForumCategory {CategoryId} created by admin {AdminId}", category.Id, admin.Id);
            return category.ToDto().ToCreatedApiResponse("Category created");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating forum category '{Name}' by admin {AdminId}", name, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<ForumCategoryDto>("Failed to create category");
        }
    }

    public async Task<IApiResponse<ForumCategoryDto>> UpdateCategoryAsync(string categoryId, string name, string? description, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<ForumCategoryDto>("Scoped admins cannot manage forums");

            name = name.Trim();
            if (string.IsNullOrWhiteSpace(name))
                return ApiResponseExtensions.ToBadRequestApiResponse<ForumCategoryDto>("Category name is required");

            var category = await categoryRepo.GetByIdAsync(categoryId);
            if (category is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<ForumCategoryDto>("Category not found");

            var clash = await categoryRepo.GetOneAsync(c => c.Name == name && c.Id != categoryId);
            if (clash is not null)
                return ApiResponseExtensions.ToConflictApiResponse<ForumCategoryDto>("Another category already has that name");

            category.Name = name;
            category.Description = string.IsNullOrWhiteSpace(description) ? null : description.Trim();
            category.UpdatedBy = admin.Id;
            await categoryRepo.UpdateAsync(category);

            // Threads carry a copy of their category's name/description for display — keep those in step.
            var threads = (await threadRepo.GetAllAsync(t => t.CategoryId == categoryId)).ToList();
            if (threads.Count > 0)
            {
                foreach (var thread in threads)
                    thread.Category = new ForumCategorySnapshot { Id = category.Id, Name = category.Name, Description = category.Description, SortOrder = category.SortOrder };
                await threadRepo.UpdateRangeAsync(threads);
            }

            await auditLog.LogAsync(admin, "Forum Category Updated", category.Name);
            return category.ToDto().ToOkApiResponse("Category updated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating forum category {CategoryId} by admin {AdminId}", categoryId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<ForumCategoryDto>("Failed to update category");
        }
    }

    public async Task<IApiResponse<object>> DeleteCategoryAsync(string categoryId, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("Scoped admins cannot manage forums");

            var category = await categoryRepo.GetByIdAsync(categoryId);
            if (category is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Category not found");

            var threadCount = await threadRepo.CountAsync(t => t.CategoryId == categoryId);
            if (threadCount > 0)
                return ApiResponseExtensions.ToConflictApiResponse<object>(
                    $"This category has {threadCount:N0} thread{(threadCount == 1 ? "" : "s")}. Delete them first, or rename the category instead.");

            await categoryRepo.RemoveAsync(category);
            await auditLog.LogAsync(admin, "Forum Category Deleted", category.Name);
            return new object().ToOkApiResponse("Category deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting forum category {CategoryId} by admin {AdminId}", categoryId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete category");
        }
    }

    public async Task<IApiResponse<PgPagedResult<ForumThreadDto>>> GetThreadsAsync(ForumThreadFilter filter)
    {
        try
        {
            logger.LogInformation("GetThreads request — filter: {Filter}", filter.Serialize());
            var search = filter.Search?.ToLower();
            var result = await threadRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "CreatedAt", filter.SortDir ?? "desc",
                t => (string.IsNullOrEmpty(filter.CategoryId) || t.CategoryId == filter.CategoryId)
                  && TextSearch.Matches(search, t.Title)
                  && (string.IsNullOrEmpty(filter.Filter)
                      || (filter.Filter == "pinned" && t.IsPinned)
                      || (filter.Filter == "closed" && t.IsClosed)
                      || (filter.Filter == "recent")
                      || (filter.Filter == "all"))
            );
            var dtoResult = new PgPagedResult<ForumThreadDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(t => t.ToDto()).ToList(),
            };

            // ToDto() reads the author's name/photo from the MemberSnapshot frozen on
            // the ForumThread at creation time — refresh both from the live Member
            // records here (one batched lookup, not one query per row) so a later
            // name/photo change actually shows up. Falls back to the snapshot if the
            // author has since been deleted.
            var authorIds = dtoResult.Results.Select(d => d.AuthorId).Distinct().ToList();
            var authors = (await memberRepo.GetAllAsync(m => authorIds.Contains(m.Id))).ToDictionary(m => m.Id);
            foreach (var dto in dtoResult.Results)
            {
                if (authors.TryGetValue(dto.AuthorId, out var author))
                {
                    dto.AuthorName = $"{author.FirstName} {author.LastName}";
                    dto.AuthorProfilePictureUrl = author.ProfilePictureUrl;
                }
            }

            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving threads — filter: {Filter}", filter.Serialize());
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<ForumThreadDto>>("Failed to retrieve threads");
        }
    }

    public async Task<IApiResponse<object>> PinThreadAsync(string threadId, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("Scoped admins cannot manage forum threads");

            logger.LogInformation("PinThread request for threadId: {ThreadId} by admin {AdminId}", threadId, admin.Id);

            var thread = await threadRepo.GetByIdAsync(threadId);
            if (thread is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Thread not found");

            thread.IsPinned = !thread.IsPinned;
            thread.UpdatedAt = DateTime.UtcNow;
            await threadRepo.UpdateAsync(thread);

            logger.LogInformation("Thread {ThreadId} pin toggled to {IsPinned} by admin {AdminId}", threadId, thread.IsPinned, admin.Id);
            return new object().ToOkApiResponse(thread.IsPinned ? "Thread pinned" : "Thread unpinned");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error toggling pin for thread {ThreadId} by admin {AdminId}", threadId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to pin/unpin thread");
        }
    }

    public async Task<IApiResponse<object>> CloseThreadAsync(string threadId, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("Scoped admins cannot manage forum threads");

            logger.LogInformation("CloseThread request for threadId: {ThreadId} by admin {AdminId}", threadId, admin.Id);

            var thread = await threadRepo.GetByIdAsync(threadId);
            if (thread is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Thread not found");

            thread.IsClosed = !thread.IsClosed;
            thread.UpdatedAt = DateTime.UtcNow;
            await threadRepo.UpdateAsync(thread);

            logger.LogInformation("Thread {ThreadId} close toggled to {IsClosed} by admin {AdminId}", threadId, thread.IsClosed, admin.Id);
            return new object().ToOkApiResponse(thread.IsClosed ? "Thread closed" : "Thread reopened");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error toggling close for thread {ThreadId} by admin {AdminId}", threadId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to close/reopen thread");
        }
    }

    public async Task<IApiResponse<object>> DeleteThreadAsync(string threadId, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("Scoped admins cannot manage forum threads");

            logger.LogInformation("DeleteThread request for threadId: {ThreadId} by admin {AdminId}", threadId, admin.Id);

            var thread = await threadRepo.GetByIdAsync(threadId);
            if (thread is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Thread not found");

            await threadRepo.RemoveAsync(thread);
            await auditLog.LogAsync(admin, "Forum Thread Deleted", thread.Title);
            logger.LogInformation("Thread {ThreadId} deleted by admin {AdminId}", threadId, admin.Id);
            return new object().ToOkApiResponse("Thread deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting thread {ThreadId}", threadId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete thread");
        }
    }

    public async Task<IApiResponse<object>> RemoveReplyAsync(string postId, AuthData admin)
    {
        try
        {
            if (admin.Role == StaffRoles.ScopedAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("Scoped admins cannot manage forum threads");
            if (postRepo is null)
                return ApiResponseExtensions.ToServerErrorApiResponse<object>("Replies can't be removed right now");

            var post = await postRepo.GetByIdAsync(postId);
            if (post is null || post.IsDeleted)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("That reply has already been removed");

            // The first post is the thread itself; it goes with the thread, not on its own.
            var first = (await postRepo.GetQueryable(p => p.ThreadId == post.ThreadId)
                .OrderBy(p => p.CreatedAt).Select(p => p.Id).Take(1).ToListAsync()).FirstOrDefault();
            if (first == post.Id)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This post starts the thread. Delete the thread instead.");

            post.IsDeleted = true;
            post.UpdatedBy = admin.Id;
            await postRepo.UpdateAsync(post);

            var thread = await threadRepo.GetByIdAsync(post.ThreadId);
            if (thread is not null && thread.ReplyCount > 0)
            {
                thread.ReplyCount -= 1;
                thread.UpdatedBy = admin.Id;
                await threadRepo.UpdateAsync(thread);
            }

            var author = $"{post.Author?.FirstName} {post.Author?.LastName}".Trim();
            await auditLog.LogAsync(admin, "Forum Reply Removed",
                $"{(author.Length == 0 ? "A member" : author)} in {thread?.Title ?? post.Thread?.Title ?? "a thread"}");
            logger.LogInformation("Forum post {PostId} removed by admin {AdminId}", postId, admin.Id);
            return new object().ToOkApiResponse("Reply removed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error removing forum post {PostId}", postId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to remove the reply");
        }
    }
}
