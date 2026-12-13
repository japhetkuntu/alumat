using Microsoft.OpenApi.Extensions;
using Microsoft.OpenApi;
using Swashbuckle.AspNetCore.Swagger;

namespace ReservEase.Alumni.Member.Api.Extensions;

/// <summary>
/// <c>--export-openapi &lt;file&gt;</c> writes the API's OpenAPI document to the file and exits, without starting the
/// server, touching the database or connecting to anything. CI uses it to publish the spec and to check the member app's
/// calls against it (docs/mobile-app-plan.md, B7). The document is the one Swagger UI serves.
/// </summary>
public static class OpenApiExport
{
    public const string Flag = "--export-openapi";

    public static bool Requested(string[] args, out string path)
    {
        var i = Array.IndexOf(args, Flag);
        path = i >= 0 && i + 1 < args.Length ? args[i + 1] : string.Empty;
        if (i >= 0 && path.Length == 0) throw new ArgumentException($"{Flag} needs a file path.");
        return i >= 0;
    }

    public static async Task WriteAsync(IServiceProvider services, string path)
    {
        var document = services.GetRequiredService<ISwaggerProvider>().GetSwagger("v1");
        var json = document.SerializeAsJson(OpenApiSpecVersion.OpenApi3_0);
        var directory = Path.GetDirectoryName(Path.GetFullPath(path));
        if (!string.IsNullOrEmpty(directory)) Directory.CreateDirectory(directory);
        await File.WriteAllTextAsync(path, json);
        Console.WriteLine($"Wrote the OpenAPI document ({document.Paths.Count} paths) to {path}");
    }
}
