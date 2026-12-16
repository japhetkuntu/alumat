using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace ReservEase.Alumni.Member.Api.Moderation;

/// <summary>
/// The first line against objectionable content: words and phrases that have no good reason to appear in what one member writes
/// for others (slurs, sexual abuse, the strongest profanity, threats and telling someone to end their life). Deliberately short and
/// matched on whole words, because a member stopped for writing something innocent is a real cost; everything subtler is what
/// reporting and the institution's admins are for.
/// </summary>
public static class ObjectionableText
{
    public const string Message = "This has words that aren't allowed here. Please reword it and try again.";

    private static readonly string[] Words =
    [
        // Profanity at the strong end only.
        "fuck", "fucks", "fucked", "fucker", "fuckers", "fucking", "fuckin", "fuckoff", "fuckyou", "motherfucker", "motherfuckers", "motherfucking",
        "cunt", "cunts", "asshole", "assholes", "arsehole", "arseholes", "bitch", "bitches", "whore", "whores", "slut", "sluts",
        // Slurs.
        "nigger", "niggers", "nigga", "niggas", "faggot", "faggots", "kike", "kikes", "spastic", "retard", "retards", "retarded", "tranny", "trannies",
        // Sexual content and solicitation.
        "porn", "porno", "pornography", "blowjob", "blowjobs", "handjob", "dickpic", "dickpics", "cocksucker", "cocksuckers", "rapist",
        // Telling someone to end their life.
        "kys",
    ];

    private static readonly string[] Phrases =
    [
        "kill yourself", "kill your self", "go and die", "i will kill you", "im going to kill you", "i am going to kill you",
        "i will rape you", "im going to rape you", "i am going to rape you", "dick pic", "dick pics", "send nudes",
        "wo maame twe", "wo ni twe", "wo tiri mu twe",
    ];

    // Each letter may be repeated ("fuuuck") but never dropped, so "Niger" does not match a word with a double letter.
    private static readonly Regex WordPattern = new(
        @"\b(?:" + string.Join('|', Words.Select(Stretch)) + @")\b", RegexOptions.Compiled);
    private static readonly Regex PhrasePattern = new(
        @"\b(?:" + string.Join('|', Phrases.Select(p => string.Join(' ', p.Split(' ').Select(Stretch)))) + @")\b", RegexOptions.Compiled);
    private static readonly Regex Tags = new("<[^>]+>", RegexOptions.Compiled);
    private static readonly Regex Links = new(@"https?://\S+|\S+@\S+\.\S+", RegexOptions.Compiled);
    private static readonly Regex SpacedLetters = new(@"\b(?:[a-z] ){2,}[a-z]\b", RegexOptions.Compiled);
    private static readonly Regex Disguised = new(@"(?<=[a-z])[0134578@$!](?=[a-z])|(?<=[a-z])[@$]|[@$](?=[a-z])", RegexOptions.Compiled);

    private static string Stretch(string word)
    {
        var sb = new StringBuilder();
        for (var i = 0; i < word.Length;)
        {
            var j = i;
            while (j < word.Length && word[j] == word[i]) j++;
            sb.Append(word[i]).Append(j - i == 1 ? "+" : $"{{{j - i},}}");
            i = j;
        }
        return sb.ToString();
    }

    public static bool Contains(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return false;
        var clean = Normalize(text);
        return WordPattern.IsMatch(clean) || PhrasePattern.IsMatch(clean);
    }

    private static string Normalize(string text)
    {
        var t = Links.Replace(Tags.Replace(text, " "), " ").ToLowerInvariant().Replace("'", "").Replace("’", "").Replace('ɛ', 'e').Replace('ɔ', 'o');

        // Accents come off ("fúck"), zero-width characters disappear.
        var sb = new StringBuilder(t.Length);
        foreach (var c in t.Normalize(NormalizationForm.FormKD))
        {
            var kind = CharUnicodeInfo.GetUnicodeCategory(c);
            if (kind is UnicodeCategory.NonSpacingMark or UnicodeCategory.Format) continue;
            sb.Append(c);
        }

        // Digits and symbols standing in for a letter, only inside a word so prices and years are untouched.
        t = Disguised.Replace(sb.ToString(), m => m.Value switch
        {
            "0" => "o", "1" or "!" => "i", "3" => "e", "4" or "@" => "a", "5" or "$" => "s", "7" => "t", "8" => "b", var other => other,
        });

        t = Regex.Replace(t, @"[^\p{L}\p{N}]+", " ").Trim();
        // "f u c k"
        return SpacedLetters.Replace(t, m => m.Value.Replace(" ", ""));
    }
}
