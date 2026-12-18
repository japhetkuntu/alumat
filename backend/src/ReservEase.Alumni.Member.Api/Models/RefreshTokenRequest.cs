using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record RefreshTokenRequest([Required] string RefreshToken, [Required] string AccessToken);
