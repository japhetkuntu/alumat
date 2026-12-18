/**
 * The hand-off between the shared Google sign-in page and the portal that asked for it. Only Google's ID token travels
 * back (in the URL fragment), and the portal signs in with it itself, so no session ever appears in an address.
 * The relay value ties the answer to the tab that asked, so a link sent by someone else cannot sign a visitor in as them.
 */
const KEY = "google_relay";

export function googleRelayValue(): string {
  let value = sessionStorage.getItem(KEY);
  if (!value) {
    value = crypto.randomUUID();
    sessionStorage.setItem(KEY, value);
  }
  return value;
}

/** Reads the ID token from the address once, removes it from the address bar, and ignores one this tab did not ask for. */
export function takeGoogleRelay(): string | null {
  if (!window.location.hash.startsWith("#google=")) return null;
  const raw = window.location.hash.slice("#google=".length);
  history.replaceState(null, "", window.location.pathname + window.location.search);
  try {
    const { idToken, relay } = JSON.parse(atob(decodeURIComponent(raw))) as { idToken?: string; relay?: string };
    const expected = sessionStorage.getItem(KEY);
    sessionStorage.removeItem(KEY);
    return idToken && expected && relay === expected ? idToken : null;
  } catch {
    return null;
  }
}

/**
 * Whether the Google sign-in page may send a credential to this address: it must be one of our own sites, over HTTPS.
 * `domains` are bare host names; their subdomains are ours too.
 */
export function isTrustedReturnUrl(returnUrl: string, domains: (string | undefined)[]): boolean {
  let url: URL;
  try {
    url = new URL(returnUrl);
  } catch {
    return false;
  }
  if (url.origin !== returnUrl) return false;
  const host = url.hostname;
  if (host === "localhost" || host.endsWith(".localhost")) {
    return domains.some((d) => d?.split(":")[0] === "localhost");
  }
  return url.protocol === "https:" && domains.some((d) => {
    const domain = d?.trim().split(":")[0].toLowerCase();
    return !!domain && domain !== "localhost" && (host === domain || host.endsWith(`.${domain}`));
  });
}
