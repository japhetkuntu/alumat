namespace ReservEase.Alumni.Member.Api.Services.Interfaces;

/// <summary>
/// Decides whether a payment's return address, sent by the caller, may be passed to Paystack. Paystack sends the payer
/// to that address once they have paid, so an unchecked one would let anyone build a real checkout that ends on a site
/// of their choosing.
/// </summary>
public interface IPaymentReturnUrlPolicy
{
    /// <summary>The address if it is allowed, otherwise null so the configured default is used instead.</summary>
    string? Allowed(string? callbackUrl);
}
