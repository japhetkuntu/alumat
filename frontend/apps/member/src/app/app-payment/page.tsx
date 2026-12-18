import { Check } from "@alumni/ui";

export const metadata = { title: "Back to the app", robots: { index: false } };

/** Where Paystack sends a member who paid in Safari from the iPhone app. They are not signed in here. */
export default function AppPaymentPage() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center px-6 text-center" style={{ background: "var(--background)", color: "var(--foreground)" }}>
      <span className="flex h-16 w-16 items-center justify-center rounded-full" style={{ background: "var(--primary)", color: "var(--primary-foreground)" }}>
        <Check size={32} aria-hidden />
      </span>
      <h1 className="mt-6 text-[26px] font-bold">Now go back to the app</h1>
      <p className="mt-3 max-w-[34ch] text-[16px] leading-relaxed" style={{ color: "var(--muted-foreground)" }}>
        Open AlumUnion again to see your payment confirmed. You can close this page.
      </p>
    </main>
  );
}
