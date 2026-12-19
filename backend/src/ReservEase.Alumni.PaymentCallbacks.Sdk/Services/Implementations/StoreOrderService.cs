using Microsoft.EntityFrameworkCore;
using Newtonsoft.Json.Linq;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Extensions;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Models;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Services.Interfaces;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Workflows;
using ReservEase.Alumni.Paystack.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Options;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using Institution = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.PaymentCallbacks.Sdk.Services.Implementations;

/// <summary>
/// Store checkout — deliberately its own self-contained flow rather than
/// reused Contribution/PaymentTransaction plumbing (that pair exists for
/// Campaign-specific concerns like guest payments and repeated per-campaign
/// giving that Store doesn't have). Same Zero-Deduction fee mechanics as
/// ContributionService.BuildZeroDeductionCharge, and the same Paystack
/// webhook route dispatches here via IStoreOrderService.OwnsReferenceAsync
/// (see PaystackCallbackActor) — but StoreOrder itself is both the pending
/// AND the confirmed record, so there's no separate transaction table.
/// </summary>
public class StoreOrderService(
    IAlumniPgRepository<StoreOrder> orderRepo,
    IAlumniPgRepository<StoreProduct> productRepo,
    IAlumniPgRepository<StoreProductVariant> variantRepo,
    IAlumniPgRepository<Institution> institutionRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    ICurrentTenantService currentTenant,
    IPaystackService paystackService,
    PaystackConfig paystackConfig,
    ITemporalClientProvider temporalProvider,
    IStorageService storageService,
    IConfiguration configuration,
    ILogger<StoreOrderService> logger) : IStoreOrderService
{
    private readonly string _paystackCallbackUrl = BuildCallbackUrl(configuration);

    private static string BuildCallbackUrl(IConfiguration configuration)
    {
        var callbackUrl = configuration["PaystackConfig:CallbackUrl"] ?? string.Empty;
        if (!string.IsNullOrEmpty(callbackUrl) && !callbackUrl.EndsWith("/callback", StringComparison.OrdinalIgnoreCase))
            callbackUrl = callbackUrl.TrimEnd('/') + "/callback";
        return callbackUrl;
    }

    private async Task<Institution?> GetCurrentInstitutionAsync() =>
        string.IsNullOrEmpty(currentTenant.InstitutionId) ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);

    /// <summary>Mirrors ContributionService.BuildZeroDeductionCharge — the institution nets 100% of totalAmount, our fee is collected from the payer's grossed-up charge.</summary>
    private (long amountSubunit, long? transactionCharge, string? bearer, decimal platformFee, decimal gatewayFee, decimal transactionChargeAmount, decimal grossCharge)
        BuildZeroDeductionCharge(decimal totalAmount, Institution? institution)
    {
        var totalSubunit = (long)Math.Round(totalAmount * 100m, MidpointRounding.AwayFromZero);

        if (institution is null || string.IsNullOrEmpty(institution.PaystackSubaccountCode))
            return (totalSubunit, null, null, 0m, 0m, 0m, totalAmount);

        var charge = PaystackFeeCalculator.CalculateZeroDeductionCharge(
            totalSubunit,
            institution.PlatformFeePercentage,
            paystackConfig.GatewayFeePercentage,
            paystackConfig.GatewayFixedFeeSubunit,
            paystackConfig.GatewayFeeCapSubunit,
            paystackConfig.GatewayFeeSafetyBufferSubunit,
            institution.PlatformFeeFlatThreshold.HasValue ? (long)Math.Round(institution.PlatformFeeFlatThreshold.Value * 100m, MidpointRounding.AwayFromZero) : null,
            institution.PlatformFeeFlatAmount.HasValue ? (long)Math.Round(institution.PlatformFeeFlatAmount.Value * 100m, MidpointRounding.AwayFromZero) : null);

        return (
            charge.ChargeAmountSubunit,
            charge.TransactionChargeSubunit,
            "account",
            charge.PlatformFeeSubunit / 100m,
            charge.GatewayFeeSubunit / 100m,
            charge.TransactionChargeSubunit / 100m,
            charge.ChargeAmountSubunit / 100m);
    }

    public async Task<IApiResponse<PgPagedResult<StoreProductDto>>> GetProductsAsync(StoreProductFilter filter)
    {
        try
        {
            var search = filter.Search?.ToLower();
            var result = await productRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "CreatedAt", filter.SortDir ?? "desc",
                p => p.Status == "Active"
                  && TextSearch.Matches(search, p.Name));

            var productIds = result.Results.Select(p => p.Id).ToList();
            var variantsByProduct = (await variantRepo.GetAllAsync(v => productIds.Contains(v.ProductId)))
                .GroupBy(v => v.ProductId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var dtoResult = new PgPagedResult<StoreProductDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(p => p.ToDto(variantsByProduct.GetValueOrDefault(p.Id))).ToList(),
            };
            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving store products — filter: {Filter}", filter.Serialize());
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<StoreProductDto>>("Failed to retrieve products");
        }
    }

    public async Task<IApiResponse<StoreProductDto>> GetProductByIdAsync(string productId)
    {
        try
        {
            var product = await productRepo.GetByIdAsync(productId);
            if (product is null || product.Status != "Active")
                return ApiResponseExtensions.ToNotFoundApiResponse<StoreProductDto>("Product not found");

            var variants = (await variantRepo.GetAllAsync(v => v.ProductId == productId)).ToList();
            return product.ToDto(variants).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving store product {ProductId}", productId);
            return ApiResponseExtensions.ToServerErrorApiResponse<StoreProductDto>("Failed to retrieve product");
        }
    }

    /// <summary>
    /// Checks a buyer's answers to one product's order and delivery questions and turns them into the
    /// labelled answers saved on the order item. Files are uploaded here, after every answer has been
    /// checked, so a rejected form never leaves stray uploads behind.
    /// </summary>
    private async Task<(List<StoreOrderItemAnswer>? Answers, string? Error)> CollectAnswersAsync(
        StoreProduct product, CheckoutItemRequest line, int lineIndex, IReadOnlyDictionary<string, IFormFile>? files)
    {
        var collected = new List<StoreOrderItemAnswer>();
        var pendingUploads = new List<(StoreOrderItemAnswer Answer, IFormFile File)>();

        string? Check(IEnumerable<ServiceFieldDefinition> fields, Dictionary<string, string>? given, string section)
        {
            foreach (var field in fields)
            {
                var answer = new StoreOrderItemAnswer { Section = section, Key = field.Key, Label = field.Label, Type = field.Type };
                if (field.Type == "File")
                {
                    var fileKey = $"{lineIndex}:{section.ToLowerInvariant()}:{field.Key}";
                    if (files is not null && files.TryGetValue(fileKey, out var file) && file.Length > 0)
                        pendingUploads.Add((answer, file));
                    else if (field.Required)
                        return $"Please attach \"{field.Label}\" for \"{product.Name}\".";
                    else
                        continue;
                }
                else
                {
                    var value = given is not null && given.TryGetValue(field.Key, out var v) ? v?.Trim() ?? "" : "";
                    if (value.Length == 0)
                    {
                        if (field.Required) return $"Please fill in \"{field.Label}\" for \"{product.Name}\".";
                        continue;
                    }
                    if (field.Type == "Select" && field.Options is { Count: > 0 } && !field.Options.Contains(value))
                        return $"\"{value}\" is not a valid choice for \"{field.Label}\".";
                    if (field.Type == "Number" && !decimal.TryParse(value, System.Globalization.NumberStyles.Number, System.Globalization.CultureInfo.InvariantCulture, out _))
                        return $"\"{field.Label}\" must be a number.";
                    if (field.Type == "Date" && !DateTime.TryParse(value, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out _))
                        return $"\"{field.Label}\" must be a valid date.";
                    answer.Value = value;
                }
                collected.Add(answer);
            }
            return null;
        }

        var error = Check(product.Fields, line.Answers, "Details") ?? Check(product.DeliveryFields, line.DeliveryAnswers, "Delivery");
        if (error is not null) return (null, error);

        foreach (var (answer, file) in pendingUploads)
        {
            var objectName = $"{Guid.NewGuid():N}{Path.GetExtension(file.FileName)}";
            answer.Value = await storageService.UploadFileAsync(file, objectName, "alumni", currentTenant.InstitutionSlug ?? "");
        }
        return (collected, null);
    }

    public async Task<IApiResponse<StoreCheckoutResponse>> InitiateCheckoutAsync(CheckoutRequest request, AuthData member, IReadOnlyDictionary<string, IFormFile>? files = null)
    {
        try
        {
            logger.LogInformation("InitiateCheckout request by member {MemberId}", member.Id);

            if (request.Items is not { Count: > 0 })
                return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>("Your cart is empty.");

            // Stock is checked against everything the cart asks for of each item, so the same item split
            // across several lines can't buy more than there is (stock stops at zero once paid, so an
            // oversold order would be paid for and unfillable).
            var wanted = request.Items
                .GroupBy(l => (l.ProductId, VariantId: string.IsNullOrWhiteSpace(l.VariantId) ? null : l.VariantId))
                .ToDictionary(g => g.Key, g => g.Sum(l => Math.Max(0, l.Quantity)));

            var items = new List<StoreOrderItem>();
            decimal total = 0m;
            for (var lineIndex = 0; lineIndex < request.Items.Count; lineIndex++)
            {
                var line = request.Items[lineIndex];
                if (line.Quantity <= 0)
                    return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>("Quantity must be greater than zero.");

                var product = await productRepo.GetByIdAsync(line.ProductId);
                if (product is null || product.Status != "Active")
                    return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>($"A product in your cart is no longer available.");

                var (answers, answerError) = await CollectAnswersAsync(product, line, lineIndex, files);
                if (answerError is not null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>(answerError);

                if (product.VariantOptionTypes is { Count: > 0 })
                {
                    // Variant product — the line must name a specific variant, and stock/price come from that variant, not the product roll-up.
                    if (string.IsNullOrWhiteSpace(line.VariantId))
                        return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>($"Please choose an option for \"{product.Name}\".");

                    var variant = await variantRepo.GetByIdAsync(line.VariantId);
                    if (variant is null || variant.ProductId != product.Id)
                        return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>($"The selected option for \"{product.Name}\" is no longer available.");
                    if (product.TrackStock && variant.QuantityAvailable < wanted[(line.ProductId, line.VariantId)])
                        return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>($"Only {variant.QuantityAvailable} of \"{product.Name}\" left in stock.");

                    var variantPrice = product.Price + variant.PriceAdjustment;
                    items.Add(new StoreOrderItem
                    {
                        ProductId = product.Id,
                        ProductName = product.Name,
                        ProductImageUrl = variant.ImageUrl ?? product.ImageUrls?.FirstOrDefault(),
                        UnitPrice = variantPrice,
                        Quantity = line.Quantity,
                        DeliveryInfo = product.DeliveryInfo,
                        VariantId = variant.Id,
                        VariantOptions = variant.Options,
                        Sku = variant.Sku,
                        Answers = answers!,
                        Stages = [.. product.Stages],
                        CurrentStage = product.Stages.FirstOrDefault(),
                    });
                    total += variantPrice * line.Quantity;
                }
                else
                {
                    if (product.TrackStock && product.QuantityAvailable < wanted[(line.ProductId, string.IsNullOrWhiteSpace(line.VariantId) ? null : line.VariantId)])
                        return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>($"Only {product.QuantityAvailable} of \"{product.Name}\" left in stock.");

                    items.Add(new StoreOrderItem
                    {
                        ProductId = product.Id,
                        ProductName = product.Name,
                        ProductImageUrl = product.ImageUrls?.FirstOrDefault(),
                        UnitPrice = product.Price,
                        Quantity = line.Quantity,
                        DeliveryInfo = product.DeliveryInfo,
                        Answers = answers!,
                        Stages = [.. product.Stages],
                        CurrentStage = product.Stages.FirstOrDefault(),
                    });
                    total += product.Price * line.Quantity;
                }
            }

            var currentInstitution = await GetCurrentInstitutionAsync();
            var charge = BuildZeroDeductionCharge(total, currentInstitution);

            logger.LogInformation(
                "Zero-Deduction charge for store checkout by member {MemberId}, institution {InstitutionId}: total={Total}, platformFee={PlatformFee}, gatewayFee={GatewayFee}, chargeAmount={ChargeAmount}, transactionCharge={TransactionCharge}",
                member.Id, currentInstitution?.Id, total, charge.platformFee, charge.gatewayFee, charge.grossCharge, charge.transactionCharge);

            // Generate our reference and persist the Pending order BEFORE ever
            // telling Paystack about it, so any callback Paystack could possibly
            // send for this reference already has a matching row.
            var reference = PaystackReferencePrefix.NewReference(PaystackReferencePrefix.StoreOrder);

            var order = new StoreOrder
            {
                OrderNumber = Guid.NewGuid().ToString("N")[..8].ToUpperInvariant(),
                MemberId = member.Id,
                Member = new MemberSnapshot
                {
                    Id = member.Id,
                    FirstName = member.FirstName,
                    LastName = member.LastName,
                    Email = member.Email,
                    ProfilePictureUrl = member.ProfilePictureUrl,
                },
                Items = items,
                TotalAmount = total,
                Status = "Pending",
                PaymentMethod = "Paystack",
                TransactionRef = reference,
                PlatformFeeAmount = charge.platformFee,
                GatewayFeeAmount = charge.gatewayFee,
                TransactionChargeAmount = charge.transactionChargeAmount,
                GrossChargeAmount = charge.grossCharge,
                CreatedBy = member.Id,
            };

            await orderRepo.AddAsync(order);

            var response = await paystackService.InitializePaymentAsync(new InitializePaymentRequest
            {
                Reference = reference,
                Email = member.Email,
                Amount = charge.amountSubunit,
                CallbackUrl = !string.IsNullOrWhiteSpace(request.CallbackUrl) ? request.CallbackUrl : _paystackCallbackUrl,
                Metadata = new Dictionary<string, string> { { "memberId", member.Id }, { "storeOrder", "true" } },
                Subaccount = currentInstitution?.PaystackSubaccountCode,
                TransactionCharge = charge.transactionCharge,
                Bearer = charge.bearer,
            });

            if (!response.Status)
            {
                // Paystack never accepted this reference, so it will never send a
                // callback for it either — mark it Failed rather than leaving a
                // phantom Pending row nothing will ever resolve.
                order.Status = "Failed";
                order.FailureMessage = response.Message;
                await orderRepo.UpdateAsync(order);
                return ApiResponseExtensions.ToBadRequestApiResponse<StoreCheckoutResponse>(response.Message);
            }

            logger.LogInformation("Store checkout initiated for member {MemberId}, order {OrderId}, reference {Reference}", member.Id, order.Id, reference);

            return new StoreCheckoutResponse { AuthorizationUrl = response.Data?.AuthorizationUrl, Reference = reference }
                .ToOkApiResponse("Checkout initiated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error initiating store checkout for member {MemberId}", member.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<StoreCheckoutResponse>("Failed to initiate checkout");
        }
    }

    public async Task<bool> OwnsReferenceAsync(string reference)
    {
        return await orderRepo.GetOneAsync(o => o.TransactionRef == reference, ignoreQueryFilters: true) is not null;
    }


    public async Task<IApiResponse<StoreOrderStatusResponse>> GetOrderStatusAsync(string reference, AuthData member)
    {
        try
        {
            var order = await orderRepo.GetOneAsync(o => o.TransactionRef == reference);
            if (order is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<StoreOrderStatusResponse>("Order not found");
            if (order.MemberId != member.Id)
                return ApiResponseExtensions.ToBadRequestApiResponse<StoreOrderStatusResponse>("Reference does not belong to the current member");

            if (order.Status == "Pending" && temporalProvider.IsAvailable)
            {
                // Fallback in case the webhook hasn't landed yet.
                var handle = await temporalProvider.Client!.StartOrAttachAsync<IProcessStoreOrderCallbackWorkflow, PaymentCallbackResult>(
                    wf => wf.RunAsync(new ProcessPaymentCallbackRequest("Paystack", reference, null!)),
                    $"payment-callback-storeorder-{reference}", OperationsTaskQueues.PaymentCallbackProcessing);
                await handle.GetResultAsync();
                order = await orderRepo.GetOneAsync(o => o.TransactionRef == reference) ?? order;
            }

            return new StoreOrderStatusResponse
            {
                Reference = reference,
                Status = order.Status,
                Amount = order.TotalAmount,
                Message = order.Status switch
                {
                    "Successful" => "Payment confirmed",
                    "Pending" => "We are still waiting for confirmation. Please do not pay again if money has left your account.",
                    _ => order.FailureMessage ?? "Payment failed",
                },
            }.ToOkApiResponse("Order status retrieved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving store order status for reference {Reference}", reference);
            return ApiResponseExtensions.ToServerErrorApiResponse<StoreOrderStatusResponse>("Failed to retrieve order status");
        }
    }

    public async Task<IApiResponse<PgPagedResult<StoreOrderDto>>> GetMyOrdersAsync(StoreOrderFilter filter, string memberId)
    {
        try
        {
            var result = await orderRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "CreatedAt", filter.SortDir ?? "desc",
                o => o.MemberId == memberId);

            var dtoResult = new PgPagedResult<StoreOrderDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(o => o.ToDto()).ToList(),
            };

            // ToDto() reads name/email from the MemberSnapshot frozen on the order at
            // creation time — always the same one member (the caller), so a single
            // lookup, not a batch.
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is not null)
            {
                foreach (var dto in dtoResult.Results)
                {
                    dto.MemberName = $"{member.FirstName} {member.LastName}";
                    dto.MemberEmail = member.Email;
                }
            }

            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving store orders for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<StoreOrderDto>>("Failed to retrieve orders");
        }
    }
}
