using ReservEase.Alumni.Storage.Sdk.Services;

namespace ReservEase.Alumni.Storage.Tests;

/// <summary>A public file must never open as a page that can run script, whatever the uploader claimed it was.</summary>
public class PublicContentTypeTests
{
    [Theory]
    [InlineData("a.html", "image/png")]
    [InlineData("a.js", "image/jpeg")]
    [InlineData("a.xml", "text/xml")]
    [InlineData("a", "text/html")]
    public void Anything_a_browser_might_run_downloads_as_plain_bytes(string name, string claimed)
    {
        var (type, download) = S3StorageService.PublicContentFor(name, claimed);
        Assert.Equal("application/octet-stream", type);
        Assert.True(download);
    }

    [Fact]
    public void Svg_still_shows_as_an_image_but_downloads_when_opened() =>
        Assert.Equal(("image/svg+xml", true), S3StorageService.PublicContentFor("logo.SVG", "image/svg+xml"));

    [Theory]
    [InlineData("a.jpg", "text/html", "image/jpeg")]
    [InlineData("a.pdf", null, "application/pdf")]
    [InlineData("photo", "image/png", "image/png")]
    public void Pictures_and_documents_open_in_place_with_the_type_of_their_name(string name, string? claimed, string expected) =>
        Assert.Equal((expected, false), S3StorageService.PublicContentFor(name, claimed));
}
