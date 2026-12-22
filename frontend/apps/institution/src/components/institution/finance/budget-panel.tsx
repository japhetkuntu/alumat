"use client";

import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Button, FormSheet, Input, Label, Pencil, Plus, Skeleton } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { getLedgerBudget, saveLedgerBudget, type LedgerActivity, type LedgerBudget, type LedgerBudgetLine, type LedgerCategory, type LedgerDirection } from "@/lib/ledger-api";
import { decimalPlaces, parseAmount } from "@/lib/ledger-format";
import { Figures } from "./figures";
import { useLedger } from "./finance-shell";

/** What is left on a line, in words, so the meaning never depends on colour. */
function statusText(l: LedgerBudgetLine, money: (n: number) => string) {
  if (l.planned === 0) return "Not planned";
  if (l.direction === "Income") return l.remaining > 0 ? `${money(l.remaining)} still to raise` : l.remaining === 0 ? "Target met" : `${money(-l.remaining)} above plan`;
  return l.remaining > 0 ? `${money(l.remaining)} left` : l.remaining === 0 ? "Fully spent" : `Over by ${money(-l.remaining)}`;
}

function BudgetRow({ line, money }: { line: LedgerBudgetLine; money: (n: number) => string }) {
  const over = line.direction === "Expense" && line.remaining < 0;
  const pct = line.planned > 0 ? Math.min(100, Math.round((line.actual / line.planned) * 100)) : 0;
  return (
    <li className="px-3 py-3 sm:px-4">
      <div className="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-0.5">
        <p className="min-w-0 break-words text-[14px] font-semibold">{line.categoryName}</p>
        <p className="ml-auto shrink-0 text-[13.5px] tabular-nums"><span className="font-bold">{money(line.actual)}</span>{line.planned > 0 && <span className="text-muted-foreground"> of {money(line.planned)}</span>}</p>
      </div>
      {line.planned > 0 && (
        <div className="mt-2 h-1.5 w-full bg-muted" role="img" aria-label={`${pct}% of the planned ${line.direction === "Income" ? "income" : "spending"}`}>
          <div className={`h-full ${over ? "bg-destructive" : "bg-primary"}`} style={{ width: `${pct}%` }} />
        </div>
      )}
      <div className="mt-1.5 flex flex-wrap items-baseline justify-between gap-x-3 text-[12.5px] text-muted-foreground">
        <span className={over ? "font-semibold text-destructive" : ""}>{statusText(line, money)}</span>
        {line.note && <span className="min-w-0 truncate">{line.note}</span>}
      </div>
    </li>
  );
}

function Group({ title, planned, actual, actualLabel, lines, money }: { title: string; planned: number; actual: number; actualLabel: string; lines: LedgerBudgetLine[]; money: (n: number) => string }) {
  if (lines.length === 0) return null;
  return (
    <div>
      <div className="mb-1.5 flex flex-wrap items-baseline justify-between gap-x-3">
        <h3 className="text-[13px] font-bold">{title}</h3>
        <p className="text-[12.5px] text-muted-foreground tabular-nums">Planned {money(planned)} · {actualLabel} {money(actual)}</p>
      </div>
      <ul className="divide-y divide-border border border-border bg-card">{lines.map((l) => <BudgetRow key={l.categoryId} line={l} money={money} />)}</ul>
    </div>
  );
}

export function BudgetPanel({ activity }: { activity: LedgerActivity }) {
  const { money, signed } = useLedger();
  const [editing, setEditing] = useState(false);
  const { data: budget, isLoading, isError, refetch } = useQuery({ queryKey: ["ledger", "budget", activity.id], queryFn: () => getLedgerBudget(activity.id) });
  const open = activity.status === "Open";
  const planned = budget?.lines.some((l) => l.planned > 0) ?? false;

  return (
    <section aria-label="Budget">
      <div className="mb-2 flex items-center justify-between gap-3">
        <h2 className="text-[15px] font-bold">Budget</h2>
        {open && budget && <Button variant="outline" size="sm" onClick={() => setEditing(true)}>{planned ? <><Pencil size={13} />Edit budget</> : <><Plus size={13} />Set a budget</>}</Button>}
      </div>

      {isLoading ? <Skeleton className="h-40 w-full" /> : isError || !budget ? (
        <p className="border border-border bg-card p-4 text-[14px] text-muted-foreground">The budget couldn&apos;t be loaded. <button type="button" className="font-semibold text-primary underline-offset-2 hover:underline" onClick={() => refetch()}>Try again</button></p>
      ) : !planned ? (
        <div className="border border-border bg-card p-5 text-[14px]">
          <p className="font-semibold">No budget yet</p>
          <p className="mt-1 max-w-[56ch] text-muted-foreground">Plan what this activity should raise and spend in each category, and this page will show how the real figures compare as entries are recorded.{!open && " Reopen the activity to set one."}</p>
        </div>
      ) : (
        <div className="space-y-4">
          <Figures items={[
            { label: "Planned to raise", value: money(budget.plannedIncome) },
            { label: "Planned to spend", value: money(budget.plannedExpense) },
            { label: "Planned surplus", value: signed(budget.plannedIncome - budget.plannedExpense), strong: true },
          ]} />
          <Group title="To raise" planned={budget.plannedIncome} actual={budget.actualIncome} actualLabel="received" money={money} lines={budget.lines.filter((l) => l.direction === "Income")} />
          <Group title="To spend" planned={budget.plannedExpense} actual={budget.actualExpense} actualLabel="spent" money={money} lines={budget.lines.filter((l) => l.direction === "Expense")} />
        </div>
      )}

      {budget && <BudgetSheet open={editing} onClose={() => setEditing(false)} activity={activity} budget={budget} />}
    </section>
  );
}

function BudgetSheet({ open, onClose, activity, budget }: { open: boolean; onClose: () => void; activity: LedgerActivity; budget: LedgerBudget }) {
  const qc = useQueryClient();
  const [error, setError] = useState<string | null>(null);
  const close = () => { setError(null); onClose(); };
  const save = useMutation({
    mutationFn: (lines: { categoryId: string; planned: number; note?: string }[]) => saveLedgerBudget(activity.id, lines),
    onSuccess: async () => { toast.success("Budget saved"); await qc.invalidateQueries({ queryKey: ["ledger", "budget"] }); close(); },
    onError: (e) => setError(handleApiError(e)),
  });
  return (
    <FormSheet open={open} onClose={close} formId="ledger-budget-form" title={`Budget for ${activity.name}`}
      description="Plan an amount for each category you expect to use. Leave a category empty if you aren't planning for it." submitLabel="Save budget" saving={save.isPending} error={error}>
      <BudgetForm key={`${activity.id}:${open}`} budget={budget} onSubmit={(lines) => { setError(null); save.mutate(lines); }} />
    </FormSheet>
  );
}

type Draft = Record<string, { amount: string; note: string }>;

function BudgetForm({ budget, onSubmit }: { budget: LedgerBudget; onSubmit: (lines: { categoryId: string; planned: number; note?: string }[]) => void }) {
  const { lookups, currency, decimals, money } = useLedger();
  const existing = new Map(budget.lines.filter((l) => l.planned > 0).map((l) => [l.categoryId, l]));
  const [draft, setDraft] = useState<Draft>(() => Object.fromEntries([...existing].map(([id, l]) => [id, { amount: String(l.planned), note: l.note ?? "" }])));
  const [touched, setTouched] = useState(false);

  // A put-away category stays in the list only while this budget still uses it.
  const usable = (c: LedgerCategory) => !c.isRetired || existing.has(c.id);
  const groups: { direction: LedgerDirection; title: string; categories: LedgerCategory[] }[] = [
    { direction: "Income", title: "To raise", categories: lookups.categories.filter((c) => c.direction === "Income" && usable(c)) },
    { direction: "Expense", title: "To spend", categories: lookups.categories.filter((c) => c.direction === "Expense" && usable(c)) },
  ];

  const set = (id: string, patch: Partial<{ amount: string; note: string }>) => setDraft((d) => ({ ...d, [id]: { ...(d[id] ?? { amount: "", note: "" }), ...patch } }));
  const problem = (id: string) => {
    const raw = draft[id]?.amount.trim() ?? "";
    if (raw === "") return null;
    const v = parseAmount(raw);
    if (v === null || v < 0) return "Enter an amount";
    return decimalPlaces(raw) > decimals ? (decimals === 0 ? "No decimals" : `Up to ${decimals} decimals`) : null;
  };
  const value = (id: string) => { const raw = draft[id]?.amount.trim() ?? ""; return raw === "" ? 0 : (parseAmount(raw) ?? 0); };
  const total = (dir: LedgerDirection) => groups.find((g) => g.direction === dir)!.categories.reduce((sum, c) => sum + (problem(c.id) ? 0 : value(c.id)), 0);
  const anyProblem = groups.some((g) => g.categories.some((c) => problem(c.id)));

  return (
    <form id="ledger-budget-form" className="space-y-6" noValidate onSubmit={(e) => {
      e.preventDefault(); setTouched(true);
      if (anyProblem) return;
      onSubmit(groups.flatMap((g) => g.categories).filter((c) => value(c.id) > 0).map((c) => ({ categoryId: c.id, planned: value(c.id), note: draft[c.id]?.note.trim() || undefined })));
    }}>
      {groups.map((g) => (
        <fieldset key={g.direction} className="space-y-3">
          <legend className="mb-1 text-[13px] font-bold">{g.title} <span className="font-normal text-muted-foreground">in {currency}</span></legend>
          {g.categories.map((c) => {
            const p = touched ? problem(c.id) : null;
            const has = (draft[c.id]?.amount.trim() ?? "") !== "";
            return (
              <div key={c.id} className="space-y-2">
                <div className="flex items-center justify-between gap-3">
                  <Label htmlFor={`b-${c.id}`} className="min-w-0 truncate">{c.name}{c.isRetired && <span className="ml-1.5 font-normal text-muted-foreground">(put away)</span>}</Label>
                  <Input id={`b-${c.id}`} className="w-36 text-right tabular-nums" inputMode="decimal" value={draft[c.id]?.amount ?? ""} onChange={(e) => set(c.id, { amount: e.target.value })} placeholder={decimals ? `0.${"0".repeat(decimals)}` : "0"} error={!!p} aria-label={`Planned for ${c.name}`} />
                </div>
                {p && <p role="alert" className="text-right text-[12.5px] text-destructive">{p}</p>}
                {has && <Input value={draft[c.id]?.note ?? ""} maxLength={500} onChange={(e) => set(c.id, { note: e.target.value })} placeholder="A note about this line (optional)" aria-label={`Note for ${c.name}`} />}
              </div>
            );
          })}
        </fieldset>
      ))}
      <p className="border-t border-border pt-3 text-[13px] text-muted-foreground tabular-nums">Planned to raise <span className="font-bold text-foreground">{money(total("Income"))}</span> · to spend <span className="font-bold text-foreground">{money(total("Expense"))}</span></p>
      {touched && anyProblem && <p role="alert" className="text-[12.5px] text-destructive">Check the amounts marked in red.</p>}
    </form>
  );
}
