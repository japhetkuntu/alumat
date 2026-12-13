using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

public class MemberBlockService(
    IAlumniPgRepository<MemberBlock> blockRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    ILogger<MemberBlockService> logger) : IMemberBlockService
{
    public async Task<IApiResponse<List<BlockedMemberDto>>> ListAsync(AuthData me)
    {
        try
        {
            var ids = (await blockRepo.GetAllAsync(b => b.BlockerId == me.Id)).OrderByDescending(b => b.CreatedAt).Select(b => b.BlockedId).ToList();
            var people = (await memberRepo.GetQueryable(m => ids.Contains(m.Id))
                    .Select(m => new BlockedMemberDto(m.Id, (m.FirstName + " " + m.LastName).Trim(), m.ProfilePictureUrl, m.GraduationYear > 0 ? m.GraduationYear : (int?)null))
                    .ToListAsync())
                .ToDictionary(p => p.Id);
            return ids.Where(people.ContainsKey).Select(id => people[id]).ToList().ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error listing blocked members for {Me}", me.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<BlockedMemberDto>>("Something went wrong. Please try again.");
        }
    }

    public async Task<IApiResponse<object>> BlockAsync(string memberId, AuthData me)
    {
        try
        {
            if (string.IsNullOrWhiteSpace(memberId)) return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a member to block.");
            if (memberId == me.Id) return ApiResponseExtensions.ToBadRequestApiResponse<object>("You can't block yourself.");
            if (await memberRepo.GetByIdAsync(memberId) is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found.");
            if (await blockRepo.GetOneAsync(b => b.BlockerId == me.Id && b.BlockedId == memberId) is null)
                await blockRepo.AddAsync(new MemberBlock { BlockerId = me.Id, BlockedId = memberId, CreatedBy = me.Id });
            return new object().ToOkApiResponse("Blocked. You won't see each other's posts or messages.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error blocking {MemberId} by {Me}", memberId, me.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Something went wrong. Please try again.");
        }
    }

    public async Task<IApiResponse<object>> UnblockAsync(string memberId, AuthData me)
    {
        try
        {
            var block = await blockRepo.GetOneAsync(b => b.BlockerId == me.Id && b.BlockedId == memberId);
            if (block is not null) await blockRepo.RemoveAsync(block);
            return new object().ToOkApiResponse("Unblocked.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error unblocking {MemberId} by {Me}", memberId, me.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Something went wrong. Please try again.");
        }
    }
}
