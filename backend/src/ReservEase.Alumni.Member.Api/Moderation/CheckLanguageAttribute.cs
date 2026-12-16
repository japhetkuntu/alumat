using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using ReservEase.Alumni.Common.Sdk.Models;

namespace ReservEase.Alumni.Member.Api.Moderation;

/// <summary>
/// Refuses the request, before anything is saved or uploaded, when one of the named properties of its body holds objectionable
/// words. Goes on every action where a member writes something other members will read.
/// </summary>
[AttributeUsage(AttributeTargets.Method)]
public sealed class CheckLanguageAttribute(params string[] fields) : ActionFilterAttribute
{
    public IReadOnlyList<string> Fields => fields;

    public override void OnActionExecuting(ActionExecutingContext context)
    {
        foreach (var argument in context.ActionArguments.Values)
        {
            if (argument is null) continue;
            foreach (var field in fields)
            {
                var value = argument.GetType().GetProperty(field)?.GetValue(argument);
                var texts = value switch
                {
                    string s => [s],
                    IEnumerable<string> many => many,
                    _ => Enumerable.Empty<string>(),
                };
                if (!texts.Any(ObjectionableText.Contains)) continue;

                context.Result = new BadRequestObjectResult(new ApiResponse<object> { Message = ObjectionableText.Message, Code = 400 });
                return;
            }
        }
    }
}
