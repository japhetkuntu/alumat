import Link from "next/link";
import { ArrowLeft, ArrowRight, Check } from "@alumni/ui";
import { MarketingFooter } from "../_marketing/footer";
import { FoundingForm } from "./founding-form";
import { StickyApply } from "./sticky-apply";

const WHAT_YOU_GET = [
  { title: "Your own digital community", body: "Branded around your institution." },
  { title: "Know your members", body: "Build a structured, continuously growing community directory." },
  { title: "Connect generations", body: "Bring year groups, chapters and generations into one network." },
  { title: "Mobilize your community", body: "Events, announcements, fundraising and dues." },
  { title: "Create opportunities", body: "Jobs, mentorship, professional networking and member opportunities." },
  { title: "Grow from scratch", body: "Use cohort ambassadors to rebuild communities even when no central member database exists." },
];

const BENEFITS = [
  "Free institutional setup",
  "Custom institution branding",
  "Member-data migration assistance",
  "Admin onboarding",
  "Year-group and chapter configuration",
  "Community-growth consultation",
  "Fundraising and dues configuration",
  "Priority onboarding support",
  "Direct access to the AlumUnion team",
  "Founding Institution recognition",
];

const STEPS = ["Express interest", "A 20-minute discovery call and demo", "We confirm your place", "Setup, done with you", "Launch to your members"];

/** Places already taken by live Founding institutions. Raise this as each one launches. */
const FILLED_PLACES = 0;

const heading = "text-[clamp(27px,3.2vw,40px)] font-bold leading-tight tracking-tight text-balance";

export default function Founding20Page() {
  return (
    <div className="min-h-screen bg-background text-foreground">
      <header className="border-b border-border">
        <div className="section__inner flex h-16 items-center justify-between gap-4">
          <Link href="/" className="flex shrink-0 items-center">
            <img src="/alumunion-logo-horizontal.svg" alt="AlumUnion" width={1490} height={405} className="h-11 w-auto object-contain dark:rounded-sm dark:bg-white dark:px-2" />
          </Link>
          <Link href="/" className="flex items-center gap-1.5 text-[15px] font-medium text-muted-foreground hover:text-foreground">
            <ArrowLeft size={14} /> Back to home
          </Link>
        </div>
      </header>

      <main>
        <section id="f20-hero" className="border-b border-border">
          <div className="section__inner--wide grid gap-8 pb-8 pt-9 sm:gap-12 sm:pb-10 sm:pt-20 lg:grid-cols-[1.35fr_1fr] lg:items-center lg:gap-20 lg:pb-14 lg:pt-28">
            <div className="text-center sm:text-left">
              <h1 className="text-[clamp(31px,5.6vw,76px)] font-bold leading-[1.04] tracking-[-0.03em] text-balance">
                Become one of AlumUnion&apos;s Founding 20 Institutions
              </h1>
              <p className="mx-auto mt-5 max-w-[52ch] text-[16px] leading-relaxed sm:mx-0 sm:mt-7 text-muted-foreground sm:text-[21px]">
                We&apos;re partnering with 20 institutions and organized communities in Ghana to build stronger, more connected digital communities.
              </p>
              <a href="#apply" className="mt-7 inline-flex min-h-12 sm:mt-10 w-full items-center justify-center gap-2.5 rounded-full bg-primary px-8 text-[16px] font-semibold text-primary-foreground hover:opacity-90 sm:w-auto">
                Apply for Founding 20 <ArrowRight size={17} />
              </a>
            </div>

            {/* One cell per place. Fill them in (FILLED_PLACES) as institutions go live. */}
            <figure aria-label={`${FILLED_PLACES} of 20 Founding places taken`} className="mx-auto w-full max-w-[460px] lg:max-w-none">
              <ol className="grid grid-cols-5 gap-2 sm:gap-3">
                {Array.from({ length: 20 }, (_, i) => (
                  <li
                    key={i}
                    style={{ animationDelay: `${i * 55}ms` }}
                    className={`f20-cell rounded-[12px] sm:rounded-[16px] flex aspect-square flex-col justify-between p-1.5 text-[11px] tabular-nums sm:p-2.5 sm:text-[13px] ${i < FILLED_PLACES ? "bg-primary text-primary-foreground" : i === FILLED_PLACES ? "f20-next border border-primary text-primary" : "border border-foreground/25 text-muted-foreground"}`}
                  >
                    <span className="font-semibold leading-tight">{i === FILLED_PLACES ? "You?" : ""}</span>
                    {String(i + 1).padStart(2, "0")}
                  </li>
                ))}
              </ol>
              <figcaption className="mt-4 text-[14px] text-muted-foreground sm:text-[15px]">
                <span className="font-semibold text-foreground">{20 - FILLED_PLACES} of 20</span> places open
              </figcaption>
            </figure>
          </div>

          <div className="section__inner--wide pb-10 lg:pb-12">
            <dl className="grid grid-cols-1 border-t border-border sm:grid-cols-3">
              {[["20 institutions", "A small first group, selected by us"], ["No setup cost", "We set it up with you"], ["Applications close", "30 October 2026"]].map(([t, d], i) => (
                <div key={t} className={`flex items-baseline justify-between gap-4 py-3.5 sm:block sm:py-6 ${i > 0 ? "border-t border-border sm:border-l sm:border-t-0 sm:pl-8" : ""} ${i < 2 ? "sm:pr-8" : ""}`}>
                  <dt className="shrink-0 text-[16px] font-semibold tracking-tight sm:text-[22px]">{t}</dt>
                  <dd className="text-right text-[14px] text-muted-foreground sm:mt-1 sm:text-left sm:text-[15px]">{d}</dd>
                </div>
              ))}
            </dl>
          </div>
        </section>

        <section className="border-b border-border bg-muted/40">
          <div className="section__inner py-11 sm:py-20">
            <h2 className="max-w-[24ch] text-[clamp(27px,3.4vw,44px)] font-bold leading-tight tracking-tight text-balance">
              Your community already exists. It just isn&apos;t connected.
            </h2>
            <p className="mt-4 max-w-[62ch] text-[16px] leading-relaxed sm:mt-6 sm:text-lg text-muted-foreground">
              Members are spread across WhatsApp groups, spreadsheets, year groups, chapters and personal networks. AlumUnion brings that community together.
            </p>
          </div>
        </section>

        <section className="border-b border-border">
          <div className="section__inner py-11 sm:py-20">
            <h2 className={heading}>What your community gets</h2>
            <dl className="-mx-5 mt-6 flex snap-x snap-mandatory scroll-px-5 gap-3 overflow-x-auto px-5 pb-2 [scrollbar-width:none] sm:mx-0 sm:mt-10 sm:grid sm:grid-cols-2 sm:gap-4 sm:overflow-visible sm:px-0 sm:pb-0 lg:grid-cols-3">
              {WHAT_YOU_GET.map((x) => (
                <div key={x.title} className="w-[74%] shrink-0 snap-start rounded-[22px] border border-border bg-muted/40 p-5 sm:w-auto sm:p-6">
                  <dt className="text-[18px] font-semibold leading-snug sm:text-xl">{x.title}</dt>
                  <dd className="mt-2 text-[15px] leading-relaxed text-muted-foreground sm:text-[17px]">{x.body}</dd>
                </div>
              ))}
            </dl>
          </div>
        </section>

        <section className="border-b border-border bg-muted/40">
          <div className="section__inner grid gap-6 py-11 sm:gap-10 sm:py-20 lg:grid-cols-[1fr_1.2fr] lg:gap-16">
            <div>
              <h2 className="text-[clamp(28px,3.2vw,40px)] font-bold leading-tight tracking-tight text-balance">Hands-on, from the people who built it.</h2>
              <p className="mt-4 max-w-[44ch] text-[16px] leading-relaxed sm:mt-5 sm:text-[17px] text-muted-foreground">
                Founding 20 institutions will also have an opportunity to influence AlumUnion&apos;s institutional roadmap through direct feedback.
              </p>
            </div>
            <ul className="grid gap-x-8 gap-y-3 rounded-[22px] border border-border bg-background p-5 sm:grid-cols-2 sm:gap-y-4 sm:p-7">
              {BENEFITS.map((b) => (
                <li key={b} className="flex items-start gap-3 text-[15.5px] font-medium leading-snug sm:text-[17px]"><Check size={17} aria-hidden className="mt-0.5 shrink-0 text-primary" />{b}</li>
              ))}
            </ul>
          </div>
        </section>

        <section className="border-b border-border">
          <div className="section__inner py-11 sm:py-20">
            <h2 className={heading}>How it works</h2>
            <ol className="mt-7 sm:mt-10 grid gap-0 sm:grid-cols-2 lg:grid-cols-5">
              {STEPS.map((s, i) => (
                <li key={s} className="relative flex gap-4 pb-8 last:pb-0 lg:block lg:pb-0 lg:pr-6">
                  <span aria-hidden className="absolute left-[15px] top-9 bottom-0 w-px bg-border lg:hidden last:hidden" />
                  <span aria-hidden className="absolute left-9 right-3 top-[15px] hidden h-px bg-border lg:block last:hidden" />
                  <span className="relative z-10 flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-primary text-primary-foreground text-[13px] font-semibold tabular-nums">{i + 1}</span>
                  <p className="pt-1 text-[17px] font-semibold leading-snug lg:mt-4 lg:pt-0">{s}</p>
                </li>
              ))}
            </ol>
          </div>
        </section>

        <section id="apply" className="scroll-mt-8 bg-muted/40">
          <div className="section__inner grid gap-7 py-11 sm:gap-10 sm:py-24 lg:grid-cols-[1fr_1.3fr] lg:gap-16">
            <div>
              <h2 className="text-[clamp(28px,3.2vw,40px)] font-bold leading-tight tracking-tight text-balance">A few details, then we&apos;ll talk.</h2>
              <p className="mt-4 max-w-[40ch] text-[16px] leading-relaxed sm:mt-5 sm:text-[17px] text-muted-foreground">
                It takes about two minutes. Once you apply, a member of our team will contact you personally. Applications close October 30, 2026.
              </p>
            </div>
            <FoundingForm />
          </div>
        </section>
      </main>
      <style>{`
        @media (prefers-reduced-motion: no-preference) {
          .f20-cell { animation: f20-in .5s cubic-bezier(.22,1,.36,1) both; }
          .f20-cell.f20-next { animation: f20-in .5s cubic-bezier(.22,1,.36,1) both, f20-next 2.4s ease-in-out 1.6s infinite; }
          @keyframes f20-in { from { opacity: 0; transform: scale(.8); } }
          @keyframes f20-next { 50% { background: color-mix(in srgb, var(--primary) 16%, transparent); } }
        }
      `}</style>
      <MarketingFooter />
      <StickyApply />
    </div>
  );
}
