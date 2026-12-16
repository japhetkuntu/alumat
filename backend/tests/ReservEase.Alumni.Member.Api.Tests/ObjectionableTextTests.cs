using System.Reflection;
using Microsoft.AspNetCore.Mvc;
using ReservEase.Alumni.Member.Api.Controllers;
using ReservEase.Alumni.Member.Api.Moderation;

namespace ReservEase.Alumni.Member.Api.Tests;

public class ObjectionableTextTests
{
    [Theory]
    [InlineData("fuck you")]
    [InlineData("You are a FUCKING joke")]
    [InlineData("fuuuuck this")]
    [InlineData("f u c k off")]
    [InlineData("f.u.c.k")]
    [InlineData("sh1t, what an assh0le")]
    [InlineData("you b1tch")]
    [InlineData("<p>such a <b>cunt</b></p>")]
    [InlineData("just kill yourself")]
    [InlineData("I'm going to kill you")]
    [InlineData("send nudes")]
    [InlineData("wo maame twɛ")]
    public void Catches(string text) => Assert.True(ObjectionableText.Contains(text));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("I work in Niger and Nigeria")]
    [InlineData("Born in Scunthorpe, now in Tarkwa")]
    [InlineData("Class of 2015. Assistant manager at Goldfields.")]
    [InlineData("Dickson and I assessed the classic pass marks")]
    [InlineData("This project will kill it at the demo. You killed it!")]
    [InlineData("Flame retardant materials in underground mines")]
    [InlineData("Don't go and diet before homecoming")]
    [InlineData("Raising GHS 5,000 by 2027. Call 0244 123 456")]
    [InlineData("See https://example.com/porn-laws-review for the policy")]
    [InlineData("I am a B I C graduate")]
    public void Lets_ordinary_writing_through(string? text) => Assert.False(ObjectionableText.Contains(text));

    /// <summary>Every place a member writes for other members is checked, and the field names match the request it takes (a typo would check nothing).</summary>
    [Theory]
    [InlineData(typeof(IntroductionsController), "AskForIntroduction")]
    [InlineData(typeof(IntroductionsController), "Send")]
    [InlineData(typeof(ForumController), "CreateThread")]
    [InlineData(typeof(ForumController), "Reply")]
    [InlineData(typeof(ClassNotesController), "CreateClassNote")]
    [InlineData(typeof(SpotlightsController), "SubmitSpotlight")]
    [InlineData(typeof(BusinessDirectoryController), "SubmitListing")]
    [InlineData(typeof(BusinessDirectoryController), "UpdateMyListing")]
    [InlineData(typeof(JobsController), "Suggest")]
    [InlineData(typeof(MentorshipController), "RegisterAsMentor")]
    [InlineData(typeof(MentorshipController), "RequestMentorship")]
    [InlineData(typeof(MembersController), "UpdateProfile")]
    [InlineData(typeof(ManageController), "Message")]
    [InlineData(typeof(ManageController), "CreateEvent")]
    [InlineData(typeof(ManageController), "UpdateEvent")]
    [InlineData(typeof(ManageController), "CreateNews")]
    [InlineData(typeof(ManageController), "UpdateNews")]
    [InlineData(typeof(ManageController), "CreateJob")]
    [InlineData(typeof(ManageController), "UpdateJob")]
    [InlineData(typeof(ManageController), "CreateResource")]
    [InlineData(typeof(ManageController), "UpdateResource")]
    [InlineData(typeof(ManageController), "CreateCampaign")]
    [InlineData(typeof(ManageController), "UpdateCampaign")]
    public void Endpoint_is_checked_on_fields_that_exist(Type controller, string action)
    {
        var method = controller.GetMethod(action)!;
        var check = method.GetCustomAttribute<CheckLanguageAttribute>();
        Assert.NotNull(check);
        var body = method.GetParameters()
            .Single(p => p.GetCustomAttribute<FromBodyAttribute>() is not null || p.GetCustomAttribute<FromFormAttribute>() is not null)
            .ParameterType;
        Assert.All(check.Fields, f => Assert.NotNull(body.GetProperty(f)));
    }
}
