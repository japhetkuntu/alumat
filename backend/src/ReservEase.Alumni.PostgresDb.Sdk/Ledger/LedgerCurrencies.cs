namespace ReservEase.Alumni.PostgresDb.Sdk.Ledger;

public record LedgerCurrency(string Code, string Name, int Decimals);

/// <summary>
/// The currencies an institution can keep its books in: ISO 4217 code, name and how many decimal places the currency uses (JPY none, KWD three).
/// One list serves the setup screen and the checks on every amount, so they cannot disagree.
/// </summary>
public static class LedgerCurrencies
{
    public static readonly IReadOnlyList<LedgerCurrency> All =
    [
        // Africa
        new("GHS", "Ghanaian cedi", 2), new("NGN", "Nigerian naira", 2), new("KES", "Kenyan shilling", 2), new("ZAR", "South African rand", 2),
        new("UGX", "Ugandan shilling", 0), new("TZS", "Tanzanian shilling", 2), new("RWF", "Rwandan franc", 0), new("ETB", "Ethiopian birr", 2),
        new("XOF", "West African CFA franc", 0), new("XAF", "Central African CFA franc", 0), new("EGP", "Egyptian pound", 2), new("MAD", "Moroccan dirham", 2),
        new("TND", "Tunisian dinar", 3), new("DZD", "Algerian dinar", 2), new("LYD", "Libyan dinar", 3), new("ZMW", "Zambian kwacha", 2),
        new("BWP", "Botswana pula", 2), new("NAD", "Namibian dollar", 2), new("MZN", "Mozambican metical", 2), new("AOA", "Angolan kwanza", 2),
        new("MWK", "Malawian kwacha", 2), new("SLE", "Sierra Leonean leone", 2), new("LRD", "Liberian dollar", 2), new("GMD", "Gambian dalasi", 2),
        new("GNF", "Guinean franc", 0), new("CDF", "Congolese franc", 2), new("SDG", "Sudanese pound", 2), new("SOS", "Somali shilling", 2),
        new("MUR", "Mauritian rupee", 2), new("SCR", "Seychellois rupee", 2), new("LSL", "Lesotho loti", 2), new("SZL", "Swazi lilangeni", 2),
        // Americas
        new("USD", "US dollar", 2), new("CAD", "Canadian dollar", 2), new("MXN", "Mexican peso", 2), new("BRL", "Brazilian real", 2),
        new("ARS", "Argentine peso", 2), new("CLP", "Chilean peso", 0), new("COP", "Colombian peso", 2), new("PEN", "Peruvian sol", 2),
        new("JMD", "Jamaican dollar", 2), new("TTD", "Trinidad and Tobago dollar", 2), new("BBD", "Barbadian dollar", 2), new("XCD", "East Caribbean dollar", 2),
        // Europe
        new("EUR", "Euro", 2), new("GBP", "Pound sterling", 2), new("CHF", "Swiss franc", 2), new("SEK", "Swedish krona", 2),
        new("NOK", "Norwegian krone", 2), new("DKK", "Danish krone", 2), new("PLN", "Polish złoty", 2), new("CZK", "Czech koruna", 2),
        new("HUF", "Hungarian forint", 2), new("RON", "Romanian leu", 2), new("UAH", "Ukrainian hryvnia", 2), new("TRY", "Turkish lira", 2),
        // Middle East
        new("AED", "UAE dirham", 2), new("SAR", "Saudi riyal", 2), new("QAR", "Qatari riyal", 2), new("KWD", "Kuwaiti dinar", 3),
        new("BHD", "Bahraini dinar", 3), new("OMR", "Omani rial", 3), new("JOD", "Jordanian dinar", 3), new("ILS", "Israeli shekel", 2),
        // Asia and Pacific
        new("INR", "Indian rupee", 2), new("PKR", "Pakistani rupee", 2), new("BDT", "Bangladeshi taka", 2), new("LKR", "Sri Lankan rupee", 2),
        new("NPR", "Nepalese rupee", 2), new("CNY", "Chinese yuan", 2), new("JPY", "Japanese yen", 0), new("KRW", "South Korean won", 0),
        new("HKD", "Hong Kong dollar", 2), new("SGD", "Singapore dollar", 2), new("MYR", "Malaysian ringgit", 2), new("THB", "Thai baht", 2),
        new("IDR", "Indonesian rupiah", 2), new("PHP", "Philippine peso", 2), new("VND", "Vietnamese dong", 0), new("AUD", "Australian dollar", 2),
        new("NZD", "New Zealand dollar", 2),
    ];

    private static readonly Dictionary<string, LedgerCurrency> ByCode = All.ToDictionary(c => c.Code, StringComparer.OrdinalIgnoreCase);

    public static LedgerCurrency? Find(string? code) => code is not null && ByCode.TryGetValue(code.Trim(), out var c) ? c : null;
}
