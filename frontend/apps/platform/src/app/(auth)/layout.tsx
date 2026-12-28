import Link from "next/link";
import { RedirectIfAuthenticated } from "@/components/platform/redirect-if-authenticated";

export default function AuthLayout({ children }: { children: React.ReactNode }) {
  return (
    <div className="flex min-h-screen bg-background">
      {/* ── Left — branding panel ── */}
      <aside
        className="hidden md:flex md:w-[42%] lg:w-[46%] relative flex-col justify-center overflow-y-auto px-10 lg:px-14 py-10"
        style={{
          background: "color-mix(in oklch, #0f172a 85%, black)",
        }}
      >
        <div className="relative space-y-7 w-full">
          <Link href="/" className="flex flex-col items-start gap-3 xl:flex-row xl:items-center xl:gap-5 w-fit transition-opacity hover:opacity-80">
            <img src="/alumunion-logo-white.svg" alt="AlumUnion" width={1490} height={405} className="h-12 w-auto object-contain" />
            <span className="hidden xl:block h-7 w-px" style={{ background: "rgba(255,255,255,0.25)" }} aria-hidden="true" />
            <span className="text-[13px] font-semibold whitespace-nowrap" style={{ color: "rgba(255,255,255,0.75)" }}>
              Platform Portal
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
              Platform operations
            </h1>
            <p className="text-[18px] font-medium leading-relaxed max-w-[440px]" style={{ color: "rgba(255,255,255,0.7)" }}>
              Add institutions, follow payments and answer support cases.
            </p>
          </div>

          {/* Footer line — plain and honest for an internal tool, no fabricated testimonial */}
          <div className="border-t pt-6" style={{ borderColor: "rgba(255,255,255,0.15)" }}>
            <p className="text-[13px] font-medium" style={{ color: "rgba(255,255,255,0.7)" }}>
              Internal tool &middot; Platform staff access only
            </p>
          </div>
        </div>
      </aside>

      {/* ── Right — form panel ── */}
      <main className="flex-1 flex items-center justify-center p-6 sm:p-8 md:p-12 overflow-auto">
        <div className="w-full max-w-[420px]">
          {/* Mobile-only brand mark — the aside above is hidden below md, so
              small screens need their own compact header, matching member
              and institution's auth pages. */}
          <Link href="/" className="mb-8 md:hidden flex justify-center transition-opacity hover:opacity-80">
            <img src="/alumunion-logo-horizontal.svg" alt="AlumUnion" width={1490} height={405} className="h-14 w-auto object-contain" />
          </Link>
          <RedirectIfAuthenticated>{children}</RedirectIfAuthenticated>
        </div>
      </main>
    </div>
  );
}
