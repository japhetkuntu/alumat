using System.Reflection;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>
/// Every endpoint of this API needs a sign-in unless it is named here. A new anonymous endpoint fails this test until
/// someone decides, on purpose, that the whole internet may call it.
/// </summary>
public class EndpointAuthorizationTests
{
    private static readonly string[] Anonymous =
    [
        "AppCommunitiesController.Search",
        "AppSignInController.Apple",
        "AppSignInController.Google",
        "AppSignInController.RequestCode",
        "AppSignInController.Select",
        "AppSignInController.Verify",
        "AppVersionController.Get",
        "BatchesController.GetBatches",
        "CampaignsController.GetCampaign",
        "CampaignsController.GetCurrentMembershipCampaign",
        "CampaignsController.GetPublicFundraiser",
        "CampaignsController.GetUpdates",
        "CampaignsController.GetWallOfSupport",
        "ContributionsController.GetActivationStatus",
        "ContributionsController.GetPaymentStatus",
        "ContributionsController.InitiatePaymentGuest",
        "ContributionsController.VerifyPayment",
        "DepartmentsController.GetDepartments",
        "EmailChangeController.Undo",
        "MemberCardController.Verify",
        "MembersController.AppleRegister",
        "MembersController.ExchangeSwitch",
        "MembersController.ForgotPassword",
        "MembersController.GoogleLogin",
        "MembersController.GoogleRegister",
        "MembersController.Login",
        "MembersController.RefreshToken",
        "MembersController.Register",
        "MembersController.ResendOtp",
        "MembersController.ResetPassword",
        "MembersController.SendEmailVerification",
        "MembersController.VerifyEmail",
        "MembersController.VerifyOtp",
        "PaystackCallbackController.PaystackCallback",
        "PortalAddressesController.Check",
        "PublicController.CreateFoundingApplication",
        "PublicController.CreateOnboardingLead",
        "PublicController.CreateWalkthrough",
        "PublicController.GetInstitutionTheme",
        "PublicController.GetOnboardingLink",
        "PublicController.GetPublicBusinesses",
        "PublicController.GetPublicCommunities",
        "PublicController.GetPublicEvents",
        "PublicController.GetPublicNews",
        "PublicController.GetPublicPreview",
        "PublicController.GetPublicPulse",
        "PublicController.GetPublicSite",
        "PublicController.GetPublicSiteData",
        "PublicController.GetPublicSpotlights",
        "PublicController.GetReferralPreview",
        "PublicMarketingController.Get",
        "PublicMarketingController.Visit",
        "PushSubscriptionsController.GetVapidPublicKey",
        "ShowcaseController.Get",
    ];

    private static IEnumerable<(string Name, bool Open)> Actions() =>
        from controller in typeof(Member.Api.Controllers.MembersController).Assembly.GetTypes()
        where !controller.IsAbstract && typeof(ControllerBase).IsAssignableFrom(controller)
        from action in controller.GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly)
        where action.GetCustomAttributes<HttpMethodAttribute>(true).Any()
        let all = action.GetCustomAttributes(true).Concat(controller.GetCustomAttributes(true)).ToList()
        select ($"{controller.Name}.{action.Name}", all.OfType<IAllowAnonymous>().Any() || !all.OfType<IAuthorizeData>().Any());

    [Fact]
    public void Only_the_listed_endpoints_are_open_without_signing_in()
    {
        var open = Actions().Where(a => a.Open).Select(a => a.Name).Distinct().Order().ToList();
        Assert.True(open.SequenceEqual(Anonymous.Order()), "Open endpoints:\n" + string.Join("\n", open));
    }
}
