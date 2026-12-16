/// Keeps an email address or similar on one line: lines may otherwise break after its hyphens,
/// splitting `qa-app@example.com` across two lines. Follows each hyphen with a word joiner
/// (U+2060), which is invisible. Not the non-breaking hyphen (U+2011): the app's font has no glyph
/// for it, and Android draws it as something that reads as an underscore.
String unbreakable(String text) => text.replaceAll('-', '-⁠');
