"use client";

import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Badge, Button, ChoiceOption, ConfirmModal, FormSection, FormSelect, Input, Label, Lock, Plus, SearchableSelect } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import {
  closeLedgerPeriod, createLedgerCategory, createLedgerMethod, getLedgerCurrencies, getLedgerPeriods, reopenLedgerPeriod, getLedgerSummary, reconcileLedger, saveLedgerOpeningBalance, saveLedgerSettings,
  updateLedgerCategory, updateLedgerMethod, type LedgerCategory, type LedgerDirection, type LedgerMethod, type ProofRule,
} from "@/lib/ledger-api";
import { addDays, decimalPlaces, formatDay, formatMoment, isoDate, monthName, nextDay, parseAmount } from "@/lib/ledger-format";
import { useRefreshLedger } from "./entry-sheet";
import { useLedger } from "./finance-shell";

function Panel({ title, hint, children }: { title: string; hint?: string; children: React.ReactNode }) {
  return (
    <section className="border border-border bg-card p-4 sm:p-6">
      <FormSection title={title} hint={hint}>{children}</FormSection>
    </section>
  );
}

function GeneralSettings() {
  const { lookups, refreshLookups, money } = useLedger();
  const s = lookups.settings;
  const [currency, setCurrency] = useState(s.currencyCode ?? "");
  const [fy, setFy] = useState(s.financialYearStartMonth);
  const [rule, setRule] = useState<ProofRule>(s.proofRule);
  const [threshold, setThreshold] = useState(s.proofThreshold != null ? String(s.proofThreshold) : "");
  const { data: currencies } = useQuery({ queryKey: ["ledger", "currencies"], queryFn: getLedgerCurrencies, staleTime: Infinity });
  const decimals = currencies?.find((c) => c.code === currency)?.decimals ?? s.currencyDecimals;
  const t = parseAmount(threshold);
  const thresholdOk = rule !== "ExpensesAboveThreshold" || (t !== null && t > 0 && decimalPlaces(threshold) <= decimals);


  const save = useMutation({
    mutationFn: () => saveLedgerSettings({ currencyCode: currency, financialYearStartMonth: fy, proofRule: rule, proofThreshold: rule === "ExpensesAboveThreshold" ? t ?? undefined : undefined }),
    onSuccess: async () => { toast.success("Settings saved"); await refreshLookups(); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  return (
    <Panel title="General" hint="How the ledger is kept.">
      <div className="space-y-2">
        <Label htmlFor="set-currency">Currency</Label>
        {s.currencyLocked ? (
          <p className="flex items-center gap-2 border border-border bg-muted/30 px-3 py-2.5 text-[14px]"><Lock size={13} className="text-muted-foreground" /><span className="font-semibold">{s.currencyCode}</span><span className="text-muted-foreground">Fixed now that entries exist, so every figure stays comparable.</span></p>
        ) : (
          <SearchableSelect id="set-currency" value={currency} onValueChange={setCurrency} options={(currencies ?? []).map((c) => ({ value: c.code, label: `${c.code}  ·  ${c.name}` }))} searchPlaceholder="Search by code or name" />
        )}
      </div>
      <div className="space-y-2">
        <Label htmlFor="set-fy">Financial year starts in</Label>
        <FormSelect id="set-fy" fullWidth value={String(fy)} onValueChange={(v) => setFy(Number(v))} options={Array.from({ length: 12 }, (_, i) => ({ value: String(i + 1), label: monthName(i + 1) }))} />
      </div>
      <fieldset className="space-y-2">
        <legend className="mb-1 text-[13px] font-semibold">When is a receipt required?</legend>
        <ChoiceOption id="set-proof-always" name="set-proof" checked={rule === "ExpensesAlways"} onChange={() => setRule("ExpensesAlways")} label="For every expense" />
        <ChoiceOption id="set-proof-above" name="set-proof" checked={rule === "ExpensesAboveThreshold"} onChange={() => setRule("ExpensesAboveThreshold")} label="Only for larger expenses" />
        <ChoiceOption id="set-proof-never" name="set-proof" checked={rule === "Never"} onChange={() => setRule("Never")} label="Never required" />
      </fieldset>
      {rule === "ExpensesAboveThreshold" && (
        <div className="space-y-2">
          <Label htmlFor="set-threshold">Require a receipt from</Label>
          <Input id="set-threshold" className="tabular-nums" inputMode="decimal" value={threshold} onChange={(e) => setThreshold(e.target.value)} error={threshold !== "" && !thresholdOk} placeholder={money(200)} />
        </div>
      )}
      <Button onClick={() => save.mutate()} disabled={save.isPending || !thresholdOk || !currency}>{save.isPending ? "Saving" : "Save settings"}</Button>
    </Panel>
  );
}

function OpeningBalance() {
  const { currency, decimals, money } = useLedger();
  const refresh = useRefreshLedger();
  const { data } = useQuery({ queryKey: ["ledger", "summary", "opening"], queryFn: () => getLedgerSummary() });
  const [amount, setAmount] = useState(""); const [date, setDate] = useState(isoDate(new Date()));
  const negative = amount.trim().startsWith("-");
  const value = parseAmount(amount.replace(/^-/, ""));
  const ok = value !== null && value > 0 && decimalPlaces(amount) <= decimals && !!date;
  const save = useMutation({
    mutationFn: () => saveLedgerOpeningBalance({ amount: negative ? -value! : value!, asOfDate: date }),
    onSuccess: async () => { toast.success("Opening balance saved"); setAmount(""); await refresh(); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  return (
    <Panel title="Opening balance" hint="What the institution held before the ledger began, so you don't have to enter your history.">
      <p className="text-[14px]">{data?.openingDate ? <>Currently <span className="font-bold tabular-nums">{money(data.openingBalance)}</span> as of {formatDay(data.openingDate)}.</> : "Not set yet."}</p>
      <div className="grid gap-3 sm:grid-cols-[1fr_1fr_auto] sm:items-end">
        <div className="space-y-2"><Label htmlFor="ob-amount">{data?.openingDate ? "Change to" : "Amount held"}</Label>
          <div className="relative"><span className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[13px] font-semibold text-muted-foreground">{currency}</span>
            <Input id="ob-amount" className="pl-14 tabular-nums" inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} error={amount !== "" && !ok} /></div></div>
        <div className="space-y-2"><Label htmlFor="ob-date">As of</Label><Input id="ob-date" type="date" max={isoDate(new Date())} value={date} onChange={(e) => setDate(e.target.value)} /></div>
        <Button onClick={() => save.mutate()} disabled={!ok || save.isPending}>{save.isPending ? "Saving" : "Save"}</Button>
      </div>
    </Panel>
  );
}

function NameRow({ name, retired, onRename, onToggle }: { name: string; retired: boolean; onRename: (n: string) => void; onToggle: () => void }) {
  const [value, setValue] = useState(name);
  const changed = value.trim() !== name && value.trim().length >= 2;
  return (
    <li className="flex flex-wrap items-center gap-2 py-2">
      <Input aria-label={`Name of ${name}`} className={`h-10 min-w-0 flex-1 ${retired ? "text-muted-foreground" : ""}`} value={value} maxLength={80} onChange={(e) => setValue(e.target.value)}
        onKeyDown={(e) => { if (e.key === "Enter" && changed) onRename(value.trim()); }} />
      {retired && <Badge variant="neutral">Retired</Badge>}
      {changed && <Button size="sm" onClick={() => onRename(value.trim())}>Save</Button>}
      <Button size="sm" variant="ghost" onClick={onToggle}>{retired ? "Restore" : "Retire"}</Button>
    </li>
  );
}

function CategoryList({ direction }: { direction: LedgerDirection }) {
  const { lookups, refreshLookups } = useLedger();
  const [name, setName] = useState("");
  const items = lookups.categories.filter((c) => c.direction === direction);
  const wrap = { onSuccess: () => refreshLookups(), onError: (e: unknown) => toast.error(handleApiError(e)) };
  const add = useMutation({ mutationFn: () => createLedgerCategory({ name: name.trim(), direction }), ...wrap, onSuccess: async () => { setName(""); await refreshLookups(); } });
  const update = useMutation({ mutationFn: (v: { c: LedgerCategory; name?: string; retired?: boolean }) => updateLedgerCategory(v.c.id, { name: v.name ?? v.c.name, direction, isRetired: v.retired ?? v.c.isRetired }), ...wrap });
  return (
    <Panel title={direction === "Income" ? "Income categories" : "Expense categories"} hint="Retiring a category hides it from new entries. Past entries keep it.">
      {items.length === 0 && <p className="text-[13px] text-muted-foreground">None yet. Add the first one below, or while you record an entry or plan a budget.</p>}
      <ul className="divide-y divide-border">{items.map((c) => <NameRow key={`${c.id}:${c.name}`} name={c.name} retired={c.isRetired} onRename={(n) => update.mutate({ c, name: n })} onToggle={() => update.mutate({ c, retired: !c.isRetired })} />)}</ul>
      <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); if (name.trim().length >= 2) add.mutate(); }}>
        <Input aria-label={`New ${direction.toLowerCase()} category`} className="h-10" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} placeholder="Add a category" />
        <Button type="submit" variant="outline" disabled={name.trim().length < 2 || add.isPending}><Plus size={14} />Add</Button>
      </form>
    </Panel>
  );
}

function MethodList() {
  const { lookups, refreshLookups } = useLedger();
  const [name, setName] = useState("");
  const wrap = { onError: (e: unknown) => toast.error(handleApiError(e)) };
  const add = useMutation({ mutationFn: () => createLedgerMethod({ name: name.trim() }), ...wrap, onSuccess: async () => { setName(""); await refreshLookups(); } });
  const update = useMutation({ mutationFn: (v: { m: LedgerMethod; name?: string; retired?: boolean }) => updateLedgerMethod(v.m.id, { name: v.name ?? v.m.name, isRetired: v.retired ?? v.m.isRetired }), ...wrap, onSuccess: () => refreshLookups() });
  return (
    <Panel title="Payment methods" hint="How money moved: cash, mobile money, a bank transfer.">
      <ul className="divide-y divide-border">{lookups.methods.map((m) => <NameRow key={`${m.id}:${m.name}`} name={m.name} retired={m.isRetired} onRename={(n) => update.mutate({ m, name: n })} onToggle={() => update.mutate({ m, retired: !m.isRetired })} />)}</ul>
      <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); if (name.trim().length >= 2) add.mutate(); }}>
        <Input aria-label="New payment method" className="h-10" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} placeholder="Add a method" />
        <Button type="submit" variant="outline" disabled={name.trim().length < 2 || add.isPending}><Plus size={14} />Add</Button>
      </form>
    </Panel>
  );
}

/** The last day of the previous month, and of the previous financial year, as ISO dates. */
function closingPresets(fyStartMonth: number) {
  const t = new Date();
  const lastMonth = isoDate(new Date(t.getFullYear(), t.getMonth(), 0));
  const startYear = t.getMonth() >= fyStartMonth - 1 ? t.getFullYear() : t.getFullYear() - 1;
  const lastYear = isoDate(new Date(startYear, fyStartMonth - 1, 0));
  return [{ label: "End of last month", date: lastMonth }, { label: "End of last financial year", date: lastYear }];
}

function ClosingBooks() {
  const { lookups, refreshLookups, fyStartMonth } = useLedger();
  const qc = useQueryClient();
  const closed = lookups.settings.closedThrough;
  const today = isoDate(new Date());
  const { data: periods } = useQuery({ queryKey: ["ledger", "periods"], queryFn: getLedgerPeriods });

  const [date, setDate] = useState(""); const [note, setNote] = useState("");
  const [confirmingClose, setConfirmingClose] = useState(false);
  const [reopening, setReopening] = useState(false);
  const [reason, setReason] = useState(""); const [keepThrough, setKeepThrough] = useState("");

  const settled = async () => { await Promise.all([refreshLookups(), qc.invalidateQueries({ queryKey: ["ledger", "periods"] })]); };
  const close = useMutation({
    mutationFn: () => closeLedgerPeriod({ throughDate: date, note: note.trim() || undefined }),
    onSuccess: async () => { toast.success(`Books closed through ${formatDay(date)}`); setConfirmingClose(false); setDate(""); setNote(""); await settled(); },
    onError: (e) => { setConfirmingClose(false); toast.error(handleApiError(e)); },
  });
  const reopen = useMutation({
    mutationFn: () => reopenLedgerPeriod({ reason: reason.trim(), closedThrough: keepThrough || undefined }),
    onSuccess: async () => { toast.success(keepThrough ? `Books now closed through ${formatDay(keepThrough)}` : "Books reopened"); setReopening(false); setReason(""); setKeepThrough(""); await settled(); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const presets = closingPresets(fyStartMonth).filter((p) => p.date <= today && (!closed || p.date > closed));
  const dateOk = !!date && date <= today && (!closed || date > closed);
  const keepOk = !keepThrough || (!!closed && keepThrough < closed);

  return (
    <div id="closing" className="scroll-mt-4">
      <Panel title="Close the books" hint="Closing locks everything up to a day, so figures you have already reported can't change. Nothing dated on or before it can be added, voided or corrected until you reopen it. Reopening needs a reason, and every closing and reopening is kept below.">
        <p className="flex items-center gap-2 border border-border bg-muted/30 px-3 py-2.5 text-[14px]">
          <Lock size={13} className="text-muted-foreground" aria-hidden="true" />
          {closed ? <span>Closed through <span className="font-bold">{formatDay(closed)}</span>.</span> : <span className="text-muted-foreground">Nothing is closed yet. Every day is open.</span>}
        </p>

        <div className="space-y-3">
          {presets.length > 0 && (
            <div className="flex flex-wrap gap-2" role="group" aria-label="Quick choices">
              {presets.map((p) => <button key={p.label} type="button" onClick={() => setDate(p.date)} aria-pressed={date === p.date}
                className="border border-border px-3 py-1.5 text-[13px] font-semibold transition-colors hover:bg-muted aria-pressed:border-primary aria-pressed:bg-primary/5">{p.label}<span className="ml-1.5 font-normal text-muted-foreground">{formatDay(p.date)}</span></button>)}
            </div>
          )}
          <div className="grid gap-3 sm:grid-cols-[1fr_2fr_auto] sm:items-end">
            <div className="space-y-2"><Label htmlFor="close-date">Close through</Label><Input id="close-date" type="date" min={closed ? nextDay(closed) : undefined} max={today} value={date} onChange={(e) => setDate(e.target.value)} /></div>
            <div className="space-y-2"><Label htmlFor="close-note">Note <span className="font-normal text-muted-foreground">(optional)</span></Label><Input id="close-note" value={note} maxLength={500} onChange={(e) => setNote(e.target.value)} placeholder="For example: 2026 accounts signed off" /></div>
            <Button onClick={() => setConfirmingClose(true)} disabled={!dateOk}>Close the books</Button>
          </div>
        </div>

        {closed && <div><Button variant="outline" size="sm" onClick={() => setReopening(true)}>Reopen the books</Button></div>}

        {periods && periods.history.length > 0 && (
          <div>
            <h3 className="mb-2 text-[13px] font-bold">History</h3>
            <ul className="divide-y divide-border border border-border">
              {periods.history.map((h) => (
                <li key={h.id} className="px-3 py-2.5 text-[13.5px]">
                  <p className="flex flex-wrap items-center gap-x-2"><Badge variant={h.action === "Close" ? "info" : "warning"}>{h.action === "Close" ? "Closed" : "Reopened"}</Badge>
                    <span className="font-semibold">{h.closedThrough ? `Closed through ${formatDay(h.closedThrough)}` : "Everything open"}</span></p>
                  {h.reason && <p className="mt-1 text-muted-foreground">{h.action === "Reopen" ? "Reason: " : ""}{h.reason}</p>}
                  <p className="mt-0.5 text-[12.5px] text-muted-foreground">{h.byName ?? "A super admin"} · {formatMoment(h.at)}</p>
                </li>
              ))}
            </ul>
          </div>
        )}
      </Panel>

      <ConfirmModal open={confirmingClose} variant="default" title={`Close the books through ${date ? formatDay(date) : ""}?`} confirmLabel="Close the books" isLoading={close.isPending}
        message="Nothing dated on or before that day can then be added, voided or corrected. You can reopen the books later, with a reason, and it will be recorded."
        onConfirm={() => close.mutate()} onCancel={() => setConfirmingClose(false)} />

      <ConfirmModal open={reopening} title="Reopen the books?" variant="destructive" confirmLabel="Reopen" isLoading={reopen.isPending}
        message="Closed days become open to changes again. Your reason and the time are kept in the history."
        confirmDisabled={reason.trim().length < 3 || !keepOk} onConfirm={() => reopen.mutate()} onCancel={() => { setReopening(false); setReason(""); setKeepThrough(""); }}>
        <div className="space-y-4">
          <div className="space-y-2"><Label htmlFor="reopen-reason">Reason</Label><Input id="reopen-reason" value={reason} maxLength={500} onChange={(e) => setReason(e.target.value)} placeholder="For example: late invoice for September" autoFocus /></div>
          <div className="space-y-2"><Label htmlFor="reopen-keep">Keep closed through <span className="font-normal text-muted-foreground">(leave empty to reopen everything)</span></Label>
            <Input id="reopen-keep" type="date" max={closed ? addDays(closed, -1) : undefined} value={keepThrough} onChange={(e) => setKeepThrough(e.target.value)} error={!keepOk} /></div>
        </div>
      </ConfirmModal>
    </div>
  );
}

function Maintenance() {
  const [result, setResult] = useState<string | null>(null);
  const run = useMutation({
    mutationFn: reconcileLedger,
    onSuccess: (r) => setResult(r.repaired === 0 ? `Checked ${r.checked.toLocaleString()} totals. Everything adds up.` : `Checked ${r.checked.toLocaleString()} totals and corrected ${r.repaired}.`),
    onError: (e) => toast.error(handleApiError(e)),
  });
  return (
    <Panel title="Check the totals" hint="Totals are kept up to date as entries are recorded. This recounts them from the entries themselves and corrects any that differ.">
      <div className="flex flex-wrap items-center gap-3"><Button variant="outline" onClick={() => run.mutate()} disabled={run.isPending}>{run.isPending ? "Checking" : "Recount totals"}</Button>{result && <p role="status" className="text-[13.5px]">{result}</p>}</div>
    </Panel>
  );
}

export function FinanceSettings() {
  return (
    <div className="mx-auto max-w-[760px] space-y-5 p-4 sm:p-[26px]">
      <div><h1 className="text-[20px] font-bold sm:text-[25px]">Finance settings</h1><p className="mt-0.5 text-[13px] text-muted-foreground">Changes apply to new entries. Nothing already recorded is altered.</p></div>
      <GeneralSettings />
      <OpeningBalance />
      <ClosingBooks />
      <CategoryList direction="Income" />
      <CategoryList direction="Expense" />
      <MethodList />
      <Maintenance />
    </div>
  );
}
