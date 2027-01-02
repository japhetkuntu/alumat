import { headers } from "next/headers";

/**
 * The institution's platform address, when this visitor is on a phone, on the institution's own domain, and links to that address can
 * open the app on their kind of phone. The last part follows the same settings as /.well-known: unset, no link opens the app.
 */
export async function appAddressFor(slug: string | undefined): Promise<string | null> {
  const base = process.env.NEXT_PUBLIC_BASE_DOMAIN?.toLowerCase();
  if (!slug || !base) return null;
  const h = await headers();
  const host = (h.get("host") ?? "").split(":")[0].toLowerCase();
  if (!host || host === base || host.endsWith(`.${base}`)) return null;

  const agent = h.get("user-agent") ?? "";
  const opensApp = /iPhone|iPod/.test(agent) ? process.env.APPLE_TEAM_ID?.trim() : /Android/.test(agent) ? process.env.ANDROID_CERT_SHA256?.trim() : "";
  return opensApp ? `https://${slug}.${base}` : null;
}
