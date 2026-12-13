/// Keeps an email address or similar on one line: lines may otherwise break after its hyphens,
/// splitting `qa-app@example.com` across two lines. Swaps in non-breaking hyphens (U+2011).
String unbreakable(String text) => text.replaceAll('-', '‑');
