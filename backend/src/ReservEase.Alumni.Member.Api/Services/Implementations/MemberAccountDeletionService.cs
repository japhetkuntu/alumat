using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>A member closing their own account. What is erased and what is kept is decided in <see cref="MemberErasure"/>, shared with platform staff.</summary>
public class MemberAccountDeletionService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    MemberErasure erasure,
    ILogger<MemberAccountDeletionService> logger) : IMemberAccountDeletionService
{
    public const string ConfirmationWord = "DELETE";

    public async Task<IApiResponse<object>> DeleteMyAccountAsync(AuthData auth, string confirmation)
    {
        try
        {
            if (!string.Equals(confirmation?.Trim(), ConfirmationWord, StringComparison.Ordinal))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>($"Type {ConfirmationWord} to confirm.");

            var member = await memberRepo.GetByIdAsync(auth.Id);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Account not found.");
            if (member.Status == "Deleted")
                return new object().ToOkApiResponse("Account already deleted.");

            await erasure.EraseAsync(member, actorId: member.Id);

            logger.LogInformation("Member {MemberId} deleted their account", member.Id);
            return new object().ToOkApiResponse("Your account has been deleted.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting account for member {MemberId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("We couldn't delete your account. Please try again or contact your institution.");
        }
    }
}
