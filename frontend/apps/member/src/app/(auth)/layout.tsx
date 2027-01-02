import type { Metadata } from "next";
import Link from "next/link";
import { getInstitutionTheme } from "@/lib/theme";
import { appAddressFor } from "@/lib/app-link";
import { AppAddressProvider } from "@/components/member/open-in-app";
import { RedirectIfAuthenticated } from "@/components/member/redirect-if-authenticated";

// Login/register/password flows: no content value to a search result, and
// indexing them just sends searchers straight to a form instead of a page
// that answers what they searched for.
export const metadata: Metadata = { robots: { index: false, follow: false } };

export default async function AuthLayout({ children }: { children: React.ReactNode }) {
  const theme = await getInstitutionTheme();
  // Only a real institution name can be dropped into a full sentence like
  // "Welcome to the X community." — the generic fallback reads better as a
  // plain community phrase, so branch instead of interpolating blindly.
  const institutionName = theme?.displayName;
  const displayName = institutionName || "your community";
  const headline = theme?.authHeadline || "Member portal";
  const subtext = theme?.authSubtext || "Sign in to pay your dues, see upcoming events and find other members.";
  const appAddress = await appAddressFor(theme?.slug);
  const markImage = theme?.iconUrl || theme?.logoUrl;

  return (
    <div className="flex min-h-screen bg-background selection:bg-primary/10">

      {/* ── Left — branding panel ── */}
      <aside
        className="hidden md:flex md:w-[42%] lg:w-[46%] relative flex-col justify-center overflow-y-auto px-10 lg:px-14 py-10"
        style={{
          // Flat solid fill, no gradient — blending two brand colors into
          // each other risks exactly the low-contrast, muddy look a hard
          // gradient produces for an unpredictable pair. Secondary shows up
          // instead as a small solid-fill badge below, never mixed into a
          // background or behind text.
          background: "var(--brand-primary-dark, var(--primary))",
        }}
      >
        <div className="relative space-y-7 w-full">
          {/* Logo mark — the institution's own icon, or the AlumUnion mark as fallback */}
          <Link href="/" className="flex items-center gap-3 w-fit transition-opacity hover:opacity-80">
            <img src={markImage || "/alumunion-mark.svg"} alt={displayName} className="h-9 w-9 rounded-lg object-cover" />
            <span className="text-[15px] font-semibold" style={{ color: "rgba(255,255,255,0.75)" }}>
              {theme?.displayName || "AlumUnion"}
            </span>
          </Link>

          {/* Headline + body — spans most of the panel's width instead of a
              narrow fixed column, so it fills the section instead of hugging
              the left edge with dead space beside it. */}
          <div className="max-w-[92%] xl:max-w-[480px] space-y-5">
            <h1
              className="font-[family-name:var(--font-display)] leading-[1.12]"
              style={{ fontSize: "clamp(2rem, 3.2vw, 2.75rem)", fontWeight: 700, letterSpacing: "-0.02em", color: "#fff" }}
            >
              {headline}
            </h1>
            <p
              className="text-[18px] font-medium leading-relaxed max-w-[440px]"
              style={{ color: "rgba(255,255,255,0.8)" }}
            >
              {subtext}
            </p>
          </div>

          {/* Footer line */}
          <div className="border-t pt-6" style={{ borderColor: "rgba(255,255,255,0.15)" }}>
            <p className="text-[13px] font-medium" style={{ color: "rgba(255,255,255,0.7)" }}>
              {institutionName ? `${institutionName} community` : "Built for every community"}
            </p>
          </div>
        </div>
      </aside>

      {/* ── Right — form panel ── */}
      <main className="flex-1 flex items-center justify-center p-6 sm:p-10 md:p-14 overflow-auto">
        <div className="w-full max-w-[480px]">
          <AppAddressProvider value={appAddress}>
            <RedirectIfAuthenticated>{children}</RedirectIfAuthenticated>
          </AppAddressProvider>
        </div>
      </main>

    </div>
  );
}
