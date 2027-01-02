using System.Reflection;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>
/// Every endpoint of this API needs a sign-in unless it is named here. A new anonymous endpoint fails this test until
/// someone decides, on purpose, that the whole internet may call it.
/// </summary>
public class EndpointAuthorizationTests
{
    private static readonly string[] Anonymous =
    [
        "AuthController.BeginChallengeSetup",
        "AuthController.EnableChallengeSetup",
        "AuthController.ForgotPassword",
        "AuthController.GoogleLogin",
        "AuthController.Login",
        "AuthController.RefreshToken",
        "AuthController.ResetPassword",
        "AuthController.VerifyMfa",
        // Guarded by the server job's own key (DomainAgentKeyAttribute), not a staff sign-in.
        "DomainAgentController.Plan",
        "DomainAgentController.Report",
        "PublicController.CreateLead",
    ];

    private static IEnumerable<(string Name, bool Open)> Actions() =>
        from controller in typeof(Platform.Api.Controllers.AuthController).Assembly.GetTypes()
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
