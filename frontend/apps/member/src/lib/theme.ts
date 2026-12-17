import { logApiFailure } from "@/lib/api-log";
import { cache } from "react";
import { cookies, headers } from "next/headers";
import { generateBrandPalette, type TonalScale } from "@alumni/ui";

export interface InstitutionTheme {
  slug: string;
  portalName: string;
  displayName: string;
  primaryColorHex: string;
  secondaryColorHex: string | null;
  logoUrl: string | null;
  tagline: string | null;
  iconUrl: string | null;
  portalTitle: string | null;
  authHeadline: string | null;
  authSubtext: string | null;
  requireStudentId: boolean;
  /** Whether registration shows the member or student ID field at all. */
  collectMemberId?: boolean;
  /** The community's own extra registration questions, in the order they are asked. */
  registrationFields?: { id: string; label: string; type: "text" | "select"; required: boolean; options: string[] }[];
  /** "Alumni" or "Community" — see InstitutionManagementService. Distinguishes an
   *  EducationalOrganization (alumni) from a plain Organization (community) in
   *  the homepage's JSON-LD, since a community group is not an educational one. */
  organizationType?: string | null;
  /** Platform keys (facebook, twitter, instagram, linkedin, youtube, tiktok) — see
   *  landing-page.tsx's SOCIAL_ORDER for the full set and its own footer rendering
   *  of these. Surfaced here too so the homepage's Organization/EducationalOrganization
   *  JSON-LD can list them as `sameAs`, which is how entity SEO ties a site to its
   *  known social profiles for Knowledge Graph disambiguation. */
  socialLinks?: Record<string, string> | null;
  // Landing-page-only fields — present in the same API response, just unused
  // by the <html>/metadata plumbing this type otherwise serves. Kept here
  // (rather than a second fetch) so the root page can pass this single
  // server-side result straight into LandingPage as SSR-resolved initial
  // data, instead of it re-fetching client-side and flashing generic
  // placeholder branding first.
  disabledFeatures?: string[] | null;
  landingPageStories?: { icon: string; eyebrow: string; scenario: string; description: string; imageUrl?: string | null }[] | null;
  newsBanner?: { enabled: boolean; text: string; linkText?: string | null; linkUrl?: string | null } | null;
  heroImageUrls?: string[] | null;
  heroHeadline?: string | null;
  /** Contact details and leaders the institution chose to show on its landing page. */
  publicProfile?: { contactEmail?: string | null; contactPhone?: string | null; address?: string | null; leaders?: { name: string; role: string; photoUrl?: string | null; email?: string | null; phone?: string | null }[] | null } | null;
}

// Server-side only (never sent to the browser, unlike api-client.ts's
// same-origin relative URL): this fetch runs inside the Next.js server
// process, which has no implicit "current origin" to resolve a relative URL
// against, so it needs a real address for member-api. On the server that's
// the API's loopback port (set by MEMBER_API_INTERNAL_URL); in local `pnpm dev`
// it's the API's local dev port. Either way we still forward the browser's
// original Host header below, so TenantResolutionMiddleware resolves the
// correct tenant regardless of which URL was used to reach the service.
const API_URL = process.env.MEMBER_API_INTERNAL_URL || "http://localhost:5200/api/v1";

export type TenantThemeStatus = "ok" | "not-found" | "error";

// Shared by getInstitutionTheme() (used throughout <html>/metadata plumbing,
// which only ever wants "give me a theme or null") and
// getInstitutionThemeStatus() (used once, by the root page, to tell "no
// institution resolved for this host" apart from a transient backend error —
// only the former should ever render the platform marketing site; the latter
// must keep degrading to the existing generic-fallback landing page, exactly
// as it already does today, so an outage never misclassifies a real
// institution visitor as a marketing-site visitor).
// cache(): the layout, its metadata and its viewport each ask for the theme during one page render; one API call answers all of them.
const fetchTheme = cache(async (): Promise<{ status: TenantThemeStatus; theme: InstitutionTheme | null }> => {
  try {
    const requestHeaders = await headers();
    const host = requestHeaders.get("host") ?? "";
    // Dev-only tenant override — see TenantResolutionMiddleware. This SSR fetch
    // has no access to localStorage (that's client-only), so the workspace
    // slug is read from a cookie instead, mirrored there by the login/register
    // pages. Ignored by the backend outside Development.
    const workspaceSlug = (await cookies()).get("institution_slug")?.value;
    const fetchHeaders: Record<string, string> = {};
    // Node's fetch() silently ignores a caller-supplied "Host" header (always
    // uses the request URL's own host instead), so the browser's real
    // subdomain has to be forwarded under a different name — see
    // TenantResolutionMiddleware's X-Internal-Tenant-Host handling, which
    // only trusts this from loopback-originated requests (this one always is).
    if (host) fetchHeaders["X-Internal-Tenant-Host"] = host;
    if (workspaceSlug) fetchHeaders["X-Institution-Slug"] = workspaceSlug;
    const res = await fetch(`${API_URL}/public/institution/theme`, {
      headers: Object.keys(fetchHeaders).length ? fetchHeaders : undefined,
      cache: "no-store",
      // A slow API must not hold the page blank: past this, the home page shows its loader and keeps checking from the browser.
      signal: AbortSignal.timeout(5000),
    });
    if (res.status === 404) {
      return { status: "not-found", theme: null };
    }
    if (!res.ok) {
      console.error(`[theme] ${API_URL}/public/institution/theme -> ${res.status} for Host="${host}"`);
      return { status: "error", theme: null };
    }
    const body = await res.json();
    return { status: "ok", theme: body?.data ?? null };
  } catch (err) {
    logApiFailure(`[theme] fetch to ${API_URL}/public/institution/theme failed:`, err);
    return { status: "error", theme: null };
  }
});

export async function getInstitutionTheme(): Promise<InstitutionTheme | null> {
  return (await fetchTheme()).theme;
}

/** Distinguishes "no institution resolved for this host" (404 — the bare/main
 * domain) from a transient error, so the root page can route between the
 * platform marketing site and the normal institution landing page. */
export async function getInstitutionThemeStatus() {
  return fetchTheme();
}

// In :root (light mode), --primary/--success/--info/--chart-1/--sidebar-primary/
// --accent-emerald all reference var(--brand-primary), so overriding that one
// custom property alone used to update those automatically. But .dark
// redefines every one of those same names with hardcoded green oklch
// literals of its own — a fixed color completely independent of
// --brand-primary — so dark mode never reflected the institution's color at
// all, light or dark. Several light-mode tokens are also literal hex/rgba
// values, not var() references — --brand-primary-light/-dark,
// --color-background-info, --color-text-info, --color-border-info, --border,
// --ring, --sidebar-ring. Deriving the full palette from one seed color (see
// generateBrandPalette) and overriding every one of those — plus the tokens
// .dark breaks the var() chain for — as an inline style keeps the whole UI
// internally consistent in both light and dark mode, since an inline style
// always wins over any class selector's declaration for the same property.
/** Flattens a TonalScale into `${prefix}-50` .. `${prefix}-900` CSS var entries. */
function scaleVars(prefix: string, scale: TonalScale): Record<string, string> {
  const out: Record<string, string> = {};
  for (const step of [50, 100, 200, 300, 400, 500, 600, 700, 800, 900] as const) {
    out[`${prefix}-${step}`] = scale[step];
  }
  return out;
}

export function themeStyleVars(theme: InstitutionTheme | null): Record<string, string> {
  if (!theme?.primaryColorHex) return {};
  const palette = generateBrandPalette(theme.primaryColorHex, theme.secondaryColorHex ?? undefined);
  const vars: Record<string, string> = {
    "--brand-primary": palette.primary,
    "--brand-primary-mid": palette.primary,
    "--brand-primary-light": palette.primaryLight,
    "--brand-primary-dark": palette.primaryDark,
    ...scaleVars("--brand-primary", palette.scale),
    "--border": palette.ring(0.15),
    "--ring": palette.ring(0.4),
    "--sidebar-ring": palette.ring(0.25),
    // Overrides what .dark otherwise hardcodes to a fixed green, independent
    // of --brand-primary (--accent/--accent-foreground/--sidebar-accent* are
    // the separate accent-color system — overridden below only when the
    // institution has a real secondary color; otherwise left at their
    // existing generic-amber default, unchanged from before).
    //
    // Deliberately NOT overridden here: --success/--warning/--info and
    // --color-background-info/--color-text-info/--color-border-info. Those
    // are semantic meanings, not brand identity — every institution must
    // show the same success-green/warning-amber/info-blue regardless of its
    // primary/secondary color, so they stay whatever globals.css's fixed
    // :root/.dark values already say. Tenant branding must never be able to
    // shift what "success" or "warning" looks like.
    "--primary": palette.primary,
    "--primary-foreground": palette.textOnPrimary,
    "--accent-emerald": palette.primary,
    "--chart-1": palette.primary,
    "--sidebar-primary": palette.primary,
    "--sidebar-primary-foreground": palette.textOnPrimary,
  };

  if (palette.accent) {
    vars["--brand-accent"] = palette.accent.color;
    vars["--brand-accent-mid"] = palette.accent.color;
    vars["--brand-accent-light"] = palette.accent.light;
    vars["--brand-accent-dark"] = palette.accent.dark;
    Object.assign(vars, scaleVars("--brand-accent", palette.accent.scale));
    vars["--accent"] = palette.accent.color;
    vars["--accent-foreground"] = palette.accent.textOnAccent;
    vars["--accent-gold"] = palette.accent.color;
    vars["--chart-2"] = palette.accent.color;
    vars["--sidebar-accent"] = palette.accent.light;
    vars["--sidebar-accent-foreground"] = palette.accent.dark;
  }

  return vars;
}
