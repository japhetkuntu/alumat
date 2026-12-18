/**
 * Guards a post-auth `?redirect=` destination against open-redirect abuse.
 * `path.startsWith("/")` alone isn't enough: "//evil.com" also starts with "/" but browsers treat a
 * leading "//" as protocol-relative (an absolute cross-origin URL), and a leading backslash is
 * normalised to "/" before parsing ("/\evil.com" -> "//evil.com"). Only a genuine same-origin path is safe.
 */
export function isSafeRedirectPath(path: string | null | undefined): path is string {
  // Browsers drop tabs and line breaks from an address and read "\" as "/", so "/<tab>/evil.example" leaves the site.
  return !!path && path.startsWith("/") && path[1] !== "/" && !/[\\\u0000-\u001f]/.test(path);
}

/** Appends `redirect` (when safe) to an auth-page link so the intended destination survives login <-> register. */
export function withRedirect(href: string, redirect: string | null | undefined): string {
  if (!isSafeRedirectPath(redirect)) return href;
  return `${href}${href.includes("?") ? "&" : "?"}redirect=${encodeURIComponent(redirect)}`;
}

/** Where sign-in remembers a destination across a trip that drops the address's query, such as the Google sign-in bridge. */
export const REMEMBERED_REDIRECT_KEY = "auth_redirect_after_login";

/** Before leaving for Google: keep this page's `?redirect=` so the member still lands where they were headed. */
export function rememberRedirect(): void {
  const wanted = new URLSearchParams(window.location.search).get("redirect");
  if (isSafeRedirectPath(wanted)) localStorage.setItem(REMEMBERED_REDIRECT_KEY, wanted);
}

/** The destination for someone who has just signed in: the address's `?redirect=`, else one remembered before a Google trip. */
export function pendingRedirect(): string | null {
  if (typeof window === "undefined") return null;
  const wanted = new URLSearchParams(window.location.search).get("redirect") || localStorage.getItem(REMEMBERED_REDIRECT_KEY);
  return isSafeRedirectPath(wanted) ? wanted : null;
}
