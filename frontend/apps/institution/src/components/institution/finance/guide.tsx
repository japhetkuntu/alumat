"use client";

import { ArrowDown, ArrowRight, Ban, cn, Eye, FileText, Landmark, Lock, Receipt, Users } from "@alumni/ui";

/**
 * The plain-language introduction to Finance: what it records, what it doesn't, how the pieces fit and what keeps the figures
 * trustworthy. Shown before setup, on a ledger with nothing in it yet, and on demand from the Finance tabs.
 *
 * Every picture is built from the same made-up event, so the numbers can be followed from one section to the next.
 */

const EXAMPLE = [
  { date: "3 Mar", what: "Opening balance", activity: "", out: 0, in: 5000 },
  { date: "12 Mar", what: "Sponsorship from a local firm", activity: "Homecoming", out: 0, in: 3000 },
  { date: "20 Mar", what: "Ticket money collected", activity: "Homecoming", out: 0, in: 4500 },
  { date: "28 Mar", what: "Hall booking deposit", activity: "Homecoming", out: 2000, in: 0 },
  { date: "5 Apr", what: "Food and drinks", activity: "Homecoming", out: 3200, in: 0 },
];

const num = (n: number) => n.toLocaleString("en", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

function Section({ title, lead, children }: { title: string; lead?: string; children: React.ReactNode }) {
  return (
    <section className="space-y-4 border-t border-border pt-7">
      <div>
        <h2 className="text-[18px] font-bold leading-snug sm:text-[20px]">{title}</h2>
        {lead && <p className="mt-1.5 max-w-[68ch] text-[14px] leading-relaxed text-muted-foreground">{lead}</p>}
      </div>
      {children}
    </section>
  );
}

function ExampleTag() {
  return <span className="border border-border px-1.5 py-0.5 text-[11px] font-semibold text-muted-foreground">Example figures</span>;
}

/** The running balance, the one idea everything else hangs on. */
function Statement() {
  const rows = EXAMPLE.map((r, i) => ({ ...r, balance: EXAMPLE.slice(0, i + 1).reduce((sum, e) => sum + e.in - e.out, 0) }));
  return (
    <figure className="border border-border-emphasis bg-card">
      <figcaption className="flex items-center justify-between gap-3 border-b border-border px-4 py-2.5">
        <span className="text-[13px] font-bold">What your ledger looks like</span>
        <ExampleTag />
      </figcaption>
      <table className="w-full text-[12.5px] tabular-nums sm:text-[13.5px]">
        <thead>
          <tr className="border-b border-border text-left text-muted-foreground">
            <th className="hidden px-4 py-2 font-semibold sm:table-cell">Date</th>
            <th className="px-3 py-2 font-semibold sm:px-4">Entry</th>
            <th className="px-2 py-2 text-right font-semibold sm:px-4">Money out</th>
            <th className="px-2 py-2 text-right font-semibold sm:px-4">Money in</th>
            <th className="px-3 py-2 text-right font-semibold sm:px-4">Balance</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-border">
          {rows.map((r) => (
            <tr key={r.what}>
              <td className="hidden whitespace-nowrap px-4 py-2.5 text-muted-foreground sm:table-cell">{r.date}</td>
              <td className="px-3 py-2.5 sm:px-4"><span className="font-semibold">{r.what}</span>{r.activity && <span className="block text-[11.5px] text-muted-foreground">{r.activity}</span>}</td>
              <td className="px-2 py-2.5 text-right sm:px-4">{r.out ? `−${num(r.out)}` : ""}</td>
              <td className="px-2 py-2.5 text-right sm:px-4">{r.in ? `+${num(r.in)}` : ""}</td>
              <td className="px-3 py-2.5 text-right font-bold sm:px-4">{num(r.balance)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  );
}

/** Money in, filed under something, gives the balance; money out takes from it. */
function Flow() {
  const box = "flex-1 border bg-card p-4";
  const arrow = (
    <div className="flex items-center justify-center text-muted-foreground" aria-hidden="true">
      <span className="hidden sm:block"><ArrowRight size={18} /></span><span className="sm:hidden"><ArrowDown size={18} /></span>
    </div>
  );
  return (
    <div className="flex flex-col gap-2 sm:flex-row sm:items-stretch">
      <div className={cn(box, "border-border")}>
        <p className="text-[14px] font-bold">1. Money moves</p>
        <p className="mt-1 text-[13px] leading-relaxed text-muted-foreground">Dues are paid in cash, a sponsor sends a transfer, you pay for a hall. This happens outside the ledger.</p>
      </div>
      {arrow}
      <div className={cn(box, "border-border")}>
        <p className="text-[14px] font-bold">2. You record it</p>
        <p className="mt-1 text-[13px] leading-relaxed text-muted-foreground">A super admin enters the amount, date, what it was for and, where needed, a photo of the receipt.</p>
      </div>
      {arrow}
      <div className={cn(box, "border-primary")}>
        <p className="text-[14px] font-bold">3. The figures add up</p>
        <p className="mt-1 text-[13px] leading-relaxed text-muted-foreground">The balance, monthly totals, activity results and reports update straight away.</p>
      </div>
    </div>
  );
}

/** One activity pulled apart: what came in, what went out, what is left. */
function ActivityExample() {
  const bars = [
    { label: "Raised", value: 7500, className: "bg-primary", text: "+7,500.00" },
    { label: "Spent", value: 5200, className: "bg-[var(--chart-3,#f59e0b)]", text: "−5,200.00" },
    { label: "Left over", value: 2300, className: "bg-foreground", text: "+2,300.00" },
  ];
  return (
    <figure className="border border-border bg-card p-4 sm:p-5">
      <figcaption className="mb-4 flex items-center justify-between gap-3"><span className="text-[14px] font-bold">Activity: Homecoming</span><ExampleTag /></figcaption>
      <ul className="space-y-3">
        {bars.map((b) => (
          <li key={b.label} className="grid grid-cols-[72px_1fr_auto] items-center gap-3 text-[13px]">
            <span className="text-muted-foreground">{b.label}</span>
            <span className="h-3 bg-muted"><span className={cn("block h-full", b.className)} style={{ width: `${(b.value / 7500) * 100}%` }} /></span>
            <span className="min-w-[72px] text-right font-semibold tabular-nums">{b.text}</span>
          </li>
        ))}
      </ul>
    </figure>
  );
}

/** A mistake stays on the page, crossed out, next to what replaced it. */
function Correction() {
  return (
    <div className="border border-border bg-card text-[13px] tabular-nums">
      <div className="flex items-baseline justify-between gap-3 px-4 py-3 text-muted-foreground">
        <span><span className="line-through">Hall booking deposit</span><span className="block text-[12px]">Voided. Reason: typed the wrong amount</span></span>
        <span className="line-through">−200.00</span>
      </div>
      <div className="flex items-baseline justify-between gap-3 border-t border-border px-4 py-3">
        <span><span className="font-semibold">Hall booking deposit</span><span className="block text-[12px] text-muted-foreground">Replaces the entry above</span></span>
        <span className="font-bold">−2,000.00</span>
      </div>
    </div>
  );
}

/** Which months are locked and which still take entries. */
function ClosedBooks() {
  const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun"];
  return (
    <div className="border border-border bg-card p-4">
      <ol className="grid grid-cols-6 gap-1 text-center text-[12px]">
        {months.map((m, i) => (
          <li key={m} className={cn("flex h-14 flex-col items-center justify-center gap-1 border", i < 3 ? "border-border bg-muted text-muted-foreground" : "border-primary font-semibold")}>
            {m}{i < 3 && <Lock size={11} aria-label="closed" />}
          </li>
        ))}
      </ol>
      <p className="mt-3 text-[12.5px] text-muted-foreground">Closed through 31 March: January to March can no longer change. April onwards is still open.</p>
    </div>
  );
}

function Term({ icon, name, children }: { icon: React.ReactNode; name: string; children: React.ReactNode }) {
  return (
    <div className="flex gap-3 border-b border-border py-3.5 last:border-b-0">
      <span className="mt-0.5 shrink-0 text-muted-foreground" aria-hidden="true">{icon}</span>
      <div><dt className="text-[14px] font-bold">{name}</dt><dd className="mt-0.5 text-[13.5px] leading-relaxed text-muted-foreground">{children}</dd></div>
    </div>
  );
}

export function FinanceGuide({ actions, headingLevel = "h1" }: { actions?: React.ReactNode; headingLevel?: "h1" | "h2" }) {
  const Heading = headingLevel;
  return (
    <div className="space-y-8">
      <header className="space-y-4">
        <div>
          <Heading className="text-[24px] font-bold leading-tight sm:text-[30px]">Finance is your institution&apos;s book of accounts</Heading>
          <p className="mt-2.5 max-w-[68ch] text-[14.5px] leading-relaxed text-muted-foreground">
            Write down every amount your institution receives and spends, and always know how much you hold, where it came from and where it went. It replaces the notebook or spreadsheet a treasurer usually keeps.
          </p>
        </div>
        {actions && <div className="flex flex-wrap gap-2">{actions}</div>}
      </header>

      <Statement />

      <div className="grid gap-px border border-border bg-border sm:grid-cols-2">
        <div className="bg-background p-4 sm:p-5">
          <h2 className="text-[14.5px] font-bold">What it does</h2>
          <ul className="mt-2 list-disc space-y-1.5 pl-4 text-[13.5px] leading-relaxed text-muted-foreground">
            <li>Keeps one running balance for the whole institution</li>
            <li>Shows the result of each event or project on its own</li>
            <li>Keeps receipts beside the amounts they prove</li>
            <li>Produces Excel or CSV files for meetings and auditors</li>
          </ul>
        </div>
        <div className="bg-background p-4 sm:p-5">
          <h2 className="flex items-center gap-2 text-[14.5px] font-bold"><Ban size={15} aria-hidden="true" />What it doesn&apos;t do</h2>
          <ul className="mt-2 list-disc space-y-1.5 pl-4 text-[13.5px] leading-relaxed text-muted-foreground">
            <li><span className="font-semibold text-foreground">It doesn&apos;t move money.</span> Nothing is paid or collected from here.</li>
            <li><span className="font-semibold text-foreground">Online payments don&apos;t appear by themselves.</span> Fundraiser and dues payments are entered by you. An income entry can point to its fundraiser.</li>
            <li>It isn&apos;t connected to your bank or mobile money account.</li>
          </ul>
        </div>
      </div>

      <Section title="How money gets into the figures"><Flow /></Section>

      <Section title="The four things you will use" lead="Every entry is money in or money out, and you file it so it can be found and totalled later.">
        <dl className="border border-border bg-card px-4">
          <Term icon={<Users size={17} />} name="Activity">What the money is for: a reunion, a building project, or the year&apos;s running costs. Every entry belongs to one.</Term>
          <Term icon={<FileText size={17} />} name="Category">What kind of money it is, such as Dues, Sponsorship, Venue or Catering. You name your own, in your own words.</Term>
          <Term icon={<Landmark size={17} />} name="Payment method">How it moved: cash, mobile money, bank transfer.</Term>
          <Term icon={<Receipt size={17} />} name="Receipt">A photo or PDF attached to an entry as proof. You choose when one is required.</Term>
        </dl>
        <ActivityExample />
        <p className="max-w-[68ch] text-[13.5px] leading-relaxed text-muted-foreground">You can also give an activity a budget, and see planned against actual as entries come in.</p>
      </Section>

      <Section title="Why the figures can be trusted" lead="These rules apply to everyone, including super admins.">
        <div className="grid gap-5 md:grid-cols-2">
          <div className="space-y-2">
            <h3 className="text-[14px] font-bold">Nothing is edited or deleted</h3>
            <p className="text-[13.5px] leading-relaxed text-muted-foreground">To fix a mistake you void the entry, give a reason and record the right one. Both stay in the history.</p>
            <Correction />
          </div>
          <div className="space-y-2">
            <h3 className="text-[14px] font-bold">You can close the books</h3>
            <p className="text-[13.5px] leading-relaxed text-muted-foreground">After reporting a period, lock it so its figures stay as reported. Reopening needs a reason.</p>
            <ClosedBooks />
          </div>
        </div>
        <p className="flex items-start gap-2.5 border border-border bg-muted/40 p-4 text-[13.5px] leading-relaxed">
          <Eye size={16} className="mt-0.5 shrink-0" aria-hidden="true" />
          <span><span className="font-bold">Only super admins can see Finance.</span> Members, year group and community leaders and other admins cannot. Each action is recorded in the audit log.</span>
        </p>
      </Section>
    </div>
  );
}
