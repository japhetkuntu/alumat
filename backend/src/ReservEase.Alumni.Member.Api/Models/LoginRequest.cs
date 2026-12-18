using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Member.Api.Models;

public record LoginRequest([Required] string Email, [Required] string Password);
