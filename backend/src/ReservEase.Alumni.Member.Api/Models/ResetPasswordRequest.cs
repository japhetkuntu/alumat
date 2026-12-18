using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record ResetPasswordRequest([Required] string Token, [Required] string Email, [Required] string NewPassword);
