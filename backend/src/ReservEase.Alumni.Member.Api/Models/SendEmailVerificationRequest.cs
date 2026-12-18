using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record SendEmailVerificationRequest([Required] string Email);
