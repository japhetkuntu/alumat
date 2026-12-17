using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <summary>
/// Mobile app sign-in before an institution is chosen. Works the same on any address (it never uses the request's institution);
/// the app calls it on the platform's own domain. See <see cref="IAppSignInService"/>.
/// </summary>
[AllowAnonymous]
[Route("api/v{version:apiVersion}/app/sign-in")]
[EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
public class AppSignInController(IAppSignInService signIn) : DefaultController
{
    [HttpPost("code")]
    [SwaggerOperation(Summary = "Email a sign-in code", Description = "Emails a 6-digit code to this address. Answers the same whether or not the email has any account.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> RequestCode([FromBody] AppSignInCodeRequest request)
        => (await signIn.RequestCodeAsync(request)).ToActionResult();

    [HttpPost("verify")]
    [SwaggerOperation(Summary = "Check the code", Description = "Returns the email's accounts (one per institution) and a ticket for choosing one.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AppSignInAccountsResponse>))]
    public async Task<IActionResult> Verify([FromBody] AppSignInVerifyRequest request)
        => (await signIn.VerifyAsync(request)).ToActionResult();

    [HttpPost("google")]
    [SwaggerOperation(Summary = "Sign in with Google", Description = "Checks a Google ID token and returns its email's accounts (one per institution) and a ticket for choosing one, as verify does for an emailed code.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AppSignInAccountsResponse>))]
    public async Task<IActionResult> Google([FromBody] AppSignInGoogleRequest request)
        => (await signIn.VerifyGoogleAsync(request)).ToActionResult();

    [HttpPost("apple")]
    [SwaggerOperation(Summary = "Sign in with Apple", Description = "Checks an Apple ID token and returns its email's accounts (one per institution) and a ticket for choosing one, as verify does for an emailed code.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AppSignInAccountsResponse>))]
    public async Task<IActionResult> Apple([FromBody] AppSignInAppleRequest request)
        => (await signIn.VerifyAppleAsync(request)).ToActionResult();

    [HttpPost("select")]
    [SwaggerOperation(Summary = "Choose an account", Description = "For an active account, returns a one-time code to redeem at auth/switch/exchange on that institution's address.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AppSignInSelectResponse>))]
    public async Task<IActionResult> Select([FromBody] AppSignInSelectRequest request)
        => (await signIn.SelectAsync(request)).ToActionResult();
}
