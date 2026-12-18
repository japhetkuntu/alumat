using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record VerifyOtpRequest([Required] string Email, [Required] string Otp);
