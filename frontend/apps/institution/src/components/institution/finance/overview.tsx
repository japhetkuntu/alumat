"use client";

import Link from "next/link";
import dynamic from "next/dynamic";
import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Button, FormSelect, LoadError, Plus, Skeleton } from "@alumni/ui";
import { Figures } from "./figures";
import { getLedgerSummary, type LedgerDirection } from "@/lib/ledger-api";
import { formatCompact, formatDay, formatMonth, PERIOD_LABELS, resolvePeriod, type PeriodPreset } from "@/lib/ledger-format";
import { EntrySheet } from "./entry-sheet";
import { useLedger } from "./finance-shell";
import { FinanceGuide } from "./guide";

const TrendChart = dynamic(() => import("@alumni/ui").then((m) => m.TrendChart), { ssr: false, loading: () => <Skeleton className="h-[240px] w-full" /> });
const PRESETS: PeriodPreset[] = ["this-fy", "this-month", "last-month", "last-fy", "last-12"];

function Bars({ rows, money }: { rows: { id: string; name: string; value: number; sub?: string; href?: string }[]; money: (n: number) => string }) {
  const max = Math.max(1, ...rows.map((r) => r.value));
  return (
    <ul className="space-y-3">
      {rows.map((r) => (
        <li key={r.id}>
          <div className="flex items-baseline justify-between gap-3 text-[13.5px]">
            {r.href ? <Link href={r.href} className="min-w-0 truncate font-semibold hover:text-primary">{r.name}</Link> : <span className="min-w-0 truncate font-semibold">{r.name}</span>}
            <span className="shrink-0 tabular-nums">{money(r.value)}</span>
          </div>
          <div className="mt-1.5 h-1.5 bg-muted" role="presentation"><div className="h-full bg-primary" style={{ width: `${Math.max(2, (r.value / max) * 100)}%` }} /></div>
          {r.sub && <p className="mt-1 text-[12px] text-muted-foreground">{r.sub}</p>}
        </li>
      ))}
    </ul>
  );
}

export function FinanceOverview() {
  const { money, signed, currency, fyStartMonth } = useLedger();
  const [preset, setPreset] = useState<PeriodPreset>("this-fy");
  const [adding, setAdding] = useState<LedgerDirection | null>(null);
  const range = useMemo(() => resolvePeriod(preset, fyStartMonth), [preset, fyStartMonth]);

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["ledger", "summary", range.from, range.to],
    queryFn: ({ signal }) => getLedgerSummary(range.from, range.to, signal),
    placeholderData: (prev) => prev,
  });

  const months = useMemo(() => (data?.months ?? []).map((m) => ({ label: formatMonth(m.month), income: m.income, expense: m.expense })), [data]);
  const incomeCats = (data?.categories ?? []).filter((c) => c.direction === "Income").sort((a, b) => b.total - a.total).slice(0, 6);
  const expenseCats = (data?.categories ?? []).filter((c) => c.direction === "Expense").sort((a, b) => b.total - a.total).slice(0, 6);
  const activities = [...(data?.activities ?? [])].sort((a, b) => (b.income + b.expense) - (a.income + a.expense)).slice(0, 6);
  const empty = !!data && data.allTimeIncome === 0 && data.allTimeExpense === 0 && data.openingBalance === 0;

  return (
    <div className="mx-auto max-w-[1100px] space-y-6 p-4 sm:p-[26px]">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-[20px] font-bold sm:text-[25px]">Finance</h1>
          <p className="mt-0.5 text-[13px] text-muted-foreground">What the institution has received and spent.</p>
        </div>
        <div className="flex gap-2">
          <Button variant="outline" onClick={() => setAdding("Income")}><Plus size={14} />Income</Button>
          <Button onClick={() => setAdding("Expense")}><Plus size={14} />Expense</Button>
        </div>
      </div>

      {isError ? <LoadError onRetry={() => refetch()} /> : isLoading || !data ? (
        <div className="space-y-4" aria-busy="true"><Skeleton className="h-28 w-full" /><div className="grid gap-3 sm:grid-cols-2"><Skeleton className="h-20" /><Skeleton className="h-20" /></div><Skeleton className="h-[260px] w-full" /></div>
      ) : empty ? (
        <div className="space-y-8">
          <p className="border border-primary bg-card p-4 text-[14px] leading-relaxed sm:p-5">
            <span className="font-bold">Your books are set up and empty.</span> Start by adding an activity (a reunion, a project or this year&apos;s running costs), then record income and expenses against it.
          </p>
          <FinanceGuide headingLevel="h2" actions={<><Link href="/finance/activities"><Button>Add an activity</Button></Link><Button variant="outline" onClick={() => setAdding("Income")}>Record income</Button></>} />
        </div>
      ) : (
        <>
          <section aria-label="Balance" className="border border-border-emphasis bg-card p-5 sm:p-7">
            <p className="text-[12.5px] font-semibold uppercase tracking-[.08em] text-muted-foreground">Balance today</p>
            <p className="mt-2 text-[clamp(1.9rem,6vw,2.9rem)] font-bold leading-none tabular-nums">{money(data.balance)}</p>
            <p className="mt-3 text-[13px] text-muted-foreground">
              {data.openingDate ? `From an opening balance of ${money(data.openingBalance)} on ${formatDay(data.openingDate)}, plus ` : "Made up of "}
              {money(data.allTimeIncome)} received and {money(data.allTimeExpense)} spent since.
            </p>
          </section>

          <div className="flex flex-wrap items-center gap-3">
            <FormSelect className="w-auto min-w-[230px]" value={preset} onValueChange={(v) => setPreset(v as PeriodPreset)} options={PRESETS.map((p) => ({ value: p, label: PERIOD_LABELS[p] }))} aria-label="Period" />
            <p className="text-[13px] text-muted-foreground">{formatDay(data.from)} to {formatDay(data.to)}</p>
          </div>

          <Figures items={[{ label: "Received", value: money(data.income) }, { label: "Spent", value: money(data.expense) }, { label: "Net for the period", value: signed(data.income - data.expense), strong: true }]} />

          <section aria-label="Income and expenses by month" className="border border-border bg-card p-4 sm:p-5">
            <h2 className="mb-3 text-[15px] font-bold">Month by month</h2>
            <TrendChart data={months} xKey="label" variant="bar" height={240}
              series={[{ key: "income", label: "Received", color: "var(--brand-primary-500, var(--primary))" }, { key: "expense", label: "Spent", color: "var(--chart-3, #f59e0b)" }]}
              valueFormatter={(v) => formatCompact(v)} emptyMessage={`Nothing recorded in ${currency} for this period.`} />
          </section>

          <div className="grid gap-6 md:grid-cols-2">
            <section aria-label="Where money came from" className="border border-border bg-card p-4 sm:p-5">
              <h2 className="mb-4 text-[15px] font-bold">Where it came from</h2>
              {incomeCats.length ? <Bars money={money} rows={incomeCats.map((c) => ({ id: c.categoryId, name: c.name, value: c.total, sub: `${c.entryCount} ${c.entryCount === 1 ? "entry" : "entries"}` }))} /> : <p className="text-[13px] text-muted-foreground">No income in this period.</p>}
            </section>
            <section aria-label="Where money went" className="border border-border bg-card p-4 sm:p-5">
              <h2 className="mb-4 text-[15px] font-bold">Where it went</h2>
              {expenseCats.length ? <Bars money={money} rows={expenseCats.map((c) => ({ id: c.categoryId, name: c.name, value: c.total, sub: `${c.entryCount} ${c.entryCount === 1 ? "entry" : "entries"}` }))} /> : <p className="text-[13px] text-muted-foreground">No expenses in this period.</p>}
            </section>
          </div>

          <section aria-label="Activities" className="border border-border bg-card p-4 sm:p-5">
            <div className="mb-4 flex items-baseline justify-between"><h2 className="text-[15px] font-bold">Busiest activities</h2><Link href="/finance/activities" className="text-[13px] font-semibold text-primary hover:underline">All activities</Link></div>
            {activities.length ? (
              <ul className="divide-y divide-border">
                {activities.map((a) => (
                  <li key={a.activityId}>
                    <Link href={`/finance/activities/${a.activityId}`} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 py-3 hover:bg-muted/40 sm:px-2">
                      <span className="min-w-0 font-semibold">{a.name}</span>
                      <span className="flex gap-4 text-[13px] tabular-nums text-muted-foreground"><span>+{money(a.income)}</span><span>−{money(a.expense)}</span><span className="font-semibold text-foreground">{signed(a.balance)}</span></span>
                    </Link>
                  </li>
                ))}
              </ul>
            ) : <p className="text-[13px] text-muted-foreground">No activity in this period.</p>}
          </section>
        </>
      )}
      <EntrySheet open={adding !== null} onClose={() => setAdding(null)} direction={adding ?? "Expense"} />
    </div>
  );
}
