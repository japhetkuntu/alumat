using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record ForgotPasswordRequest([Required] string Email);
