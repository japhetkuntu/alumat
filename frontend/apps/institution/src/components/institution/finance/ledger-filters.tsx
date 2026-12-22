"use client";

import { useEffect, useState } from "react";
import { Button, CheckOption, FormSelect, FormSheet, FormSection, Input, Label, SegmentedControl, Search, SlidersHorizontal, X } from "@alumni/ui";
import { activeFilterCount, EMPTY_FILTERS, PERIOD_LABELS, type LedgerFilters, type PeriodPreset } from "@/lib/ledger-format";
import { useLedger } from "./finance-shell";

const PERIOD_OPTIONS = (Object.keys(PERIOD_LABELS) as PeriodPreset[]).map((v) => ({ value: v, label: PERIOD_LABELS[v] }));
const SORT_OPTIONS = [
  { value: "date", label: "Newest first" }, { value: "date_asc", label: "Oldest first" },
  { value: "amount_desc", label: "Largest first" }, { value: "amount_asc", label: "Smallest first" },
];
const DIRECTIONS = [{ value: "All", label: "All" }, { value: "Income", label: "Income" }, { value: "Expense", label: "Expenses" }] as const;

interface Props {
  filters: LedgerFilters; onChange: (next: LedgerFilters) => void; searchRef: React.RefObject<HTMLInputElement | null>;
  /** Buttons that sit at the end of the period and sort row (saved views, table options, export). */
  actions?: React.ReactNode;
}

/** The row above the ledger: search, income or expenses, the period, and a button for everything else. */
export function LedgerFilterBar({ filters, onChange, searchRef, actions }: Props) {
  const [sheet, setSheet] = useState(false);
  // What is in the box can run ahead of the address bar while someone types. `pushed` is the last value this box sent, so a change
  // that came back from our own push is not mistaken for someone else changing the filters (the back button, "Clear all").
  const [text, setText] = useState(filters.search);
  const [pushed, setPushed] = useState(filters.search);
  const [seen, setSeen] = useState(filters.search);
  if (filters.search !== seen) {
    setSeen(filters.search);
    if (filters.search !== pushed) { setText(filters.search); setPushed(filters.search); }
  }

  // Typing is held back briefly so a fast typist sends one request, not one per letter.
  useEffect(() => {
    if (text === filters.search) return;
    const t = setTimeout(() => { setPushed(text); onChange({ ...filters, search: text }); }, 300);
    return () => clearTimeout(t);
  }, [text, filters, onChange]);

  const count = activeFilterCount(filters);
  return (
    <div className="space-y-3">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
        <div className="relative min-w-0 flex-1">
          <Search size={15} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
          <Input ref={searchRef} type="search" aria-label="Search the ledger" className="pl-9 pr-9 [&::-webkit-search-cancel-button]:hidden [&::-webkit-search-cancel-button]:appearance-none" value={text} onChange={(e) => setText(e.target.value)}
            placeholder="Search the ledger" />
          {text && (
            <button type="button" aria-label="Clear search" onClick={() => { setText(""); setPushed(""); onChange({ ...filters, search: "" }); }}
              className="absolute right-1 top-1/2 flex size-9 -translate-y-1/2 items-center justify-center text-muted-foreground hover:text-foreground"><X size={14} /></button>
          )}
        </div>
        <div className="flex gap-2">
          <SegmentedControl label="Show" className="flex-1 sm:flex-none" options={DIRECTIONS} value={filters.direction ?? "All"}
            onChange={(v) => onChange({ ...filters, direction: v === "All" ? undefined : v })} />
          <Button variant="outline" onClick={() => setSheet(true)} className="shrink-0"><SlidersHorizontal size={14} />Filters{count > 0 ? ` (${count})` : ""}</Button>
        </div>
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <FormSelect className="w-auto min-w-[210px]" value={filters.period} onValueChange={(v) => onChange({ ...filters, period: v as PeriodPreset })} options={PERIOD_OPTIONS} />
        <FormSelect className="w-auto min-w-[150px]" value={filters.sort} onValueChange={(v) => onChange({ ...filters, sort: v as LedgerFilters["sort"] })} options={SORT_OPTIONS} />
        <ActiveChips filters={filters} onChange={onChange} />
        {count + (filters.search ? 1 : 0) > 0 && (
          <button type="button" onClick={() => onChange({ ...EMPTY_FILTERS, sort: filters.sort })} className="px-1 text-[13px] font-semibold text-primary underline-offset-2 hover:underline">Clear all</button>
        )}
        {actions}
      </div>

      <FilterSheet open={sheet} onClose={() => setSheet(false)} filters={filters} onApply={(f) => { onChange(f); setSheet(false); }} />
    </div>
  );
}

function Chip({ label, onRemove }: { label: string; onRemove: () => void }) {
  return (
    <span className="inline-flex h-8 items-center gap-1 border border-border bg-muted/40 pl-2.5 text-[12.5px] font-semibold">
      <span className="max-w-[180px] truncate">{label}</span>
      <button type="button" aria-label={`Remove filter: ${label}`} onClick={onRemove} className="flex size-8 items-center justify-center text-muted-foreground hover:text-foreground"><X size={12} /></button>
    </span>
  );
}

function ActiveChips({ filters, onChange }: Pick<Props, "filters" | "onChange">) {
  const { activityById, categoryById, methodById, currency } = useLedger();
  const chips: { key: string; label: string; clear: () => void }[] = [];
  const dropId = (list: string[], id: string) => list.filter((x) => x !== id);
  filters.activityIds.forEach((id) => chips.push({ key: `a${id}`, label: activityById.get(id)?.name ?? "Activity", clear: () => onChange({ ...filters, activityIds: dropId(filters.activityIds, id) }) }));
  filters.categoryIds.forEach((id) => chips.push({ key: `c${id}`, label: categoryById.get(id)?.name ?? "Category", clear: () => onChange({ ...filters, categoryIds: dropId(filters.categoryIds, id) }) }));
  filters.methodIds.forEach((id) => chips.push({ key: `m${id}`, label: methodById.get(id)?.name ?? "Method", clear: () => onChange({ ...filters, methodIds: dropId(filters.methodIds, id) }) }));
  if (filters.minAmount || filters.maxAmount) chips.push({ key: "amt", label: `${currency} ${filters.minAmount || "0"} to ${filters.maxAmount || "any"}`, clear: () => onChange({ ...filters, minAmount: undefined, maxAmount: undefined }) });
  if (filters.proof) chips.push({ key: "proof", label: filters.proof === "With" ? "Has a receipt" : "No receipt", clear: () => onChange({ ...filters, proof: undefined }) });
  if (filters.fundraiser) chips.push({ key: "fund", label: filters.fundraiser === "yes" ? "From a fundraiser" : "Not from a fundraiser", clear: () => onChange({ ...filters, fundraiser: undefined }) });
  if (filters.includeVoided) chips.push({ key: "void", label: "Including voided", clear: () => onChange({ ...filters, includeVoided: false }) });
  if (filters.period === "custom") chips.push({ key: "range", label: `${filters.from ?? "…"} to ${filters.to ?? "…"}`, clear: () => onChange({ ...filters, period: "all", from: undefined, to: undefined }) });
  return <>{chips.map((c) => <Chip key={c.key} label={c.label} onRemove={c.clear} />)}</>;
}

function Toggle({ list, id, onChange, label }: { list: string[]; id: string; onChange: (next: string[]) => void; label: string }) {
  return <CheckOption id={`f-${id}`} checked={list.includes(id)} onChange={(on) => onChange(on ? [...list, id] : list.filter((x) => x !== id))} label={label} />;
}

function FilterSheet({ open, onClose, filters, onApply }: { open: boolean; onClose: () => void; filters: LedgerFilters; onApply: (f: LedgerFilters) => void }) {
  return (
    <FormSheet open={open} onClose={onClose} formId="ledger-filters" title="Filters" description="Narrow the ledger down. Nothing changes until you apply." submitLabel="Show results" noDiscardPrompt size="lg">
      <FilterForm initial={filters} onApply={onApply} />
    </FormSheet>
  );
}

function FilterForm({ initial, onApply }: { initial: LedgerFilters; onApply: (f: LedgerFilters) => void }) {
  const { lookups } = useLedger();
  const [draft, setDraft] = useState(initial);
  const set = <K extends keyof LedgerFilters>(k: K, v: LedgerFilters[K]) => setDraft((d) => ({ ...d, [k]: v }));

  return (
    <form id="ledger-filters" className="space-y-6" onSubmit={(e) => { e.preventDefault(); onApply(draft); }}>
        <FormSection title="When">
          <FormSelect fullWidth value={draft.period} onValueChange={(v) => set("period", v as PeriodPreset)} options={PERIOD_OPTIONS} />
          {draft.period === "custom" && (
            <div className="grid gap-3 sm:grid-cols-2">
              <div className="space-y-2"><Label htmlFor="f-from">From</Label><Input id="f-from" type="date" value={draft.from ?? ""} max={draft.to || undefined} onChange={(e) => set("from", e.target.value || undefined)} /></div>
              <div className="space-y-2"><Label htmlFor="f-to">To</Label><Input id="f-to" type="date" value={draft.to ?? ""} min={draft.from || undefined} onChange={(e) => set("to", e.target.value || undefined)} /></div>
            </div>
          )}
        </FormSection>

        <FormSection title="Activity" hint={draft.activityIds.length ? `${draft.activityIds.length} chosen` : "Any activity"}>
          <div className="max-h-56 space-y-2 overflow-y-auto pr-1">
            {lookups.activities.map((a) => <Toggle key={a.id} list={draft.activityIds} id={a.id} label={a.status === "Closed" ? `${a.name} (closed)` : a.name} onChange={(v) => set("activityIds", v)} />)}
            {lookups.activities.length === 0 && <p className="text-[13px] text-muted-foreground">No activities yet.</p>}
          </div>
        </FormSection>

        <FormSection title="Category" hint={draft.categoryIds.length ? `${draft.categoryIds.length} chosen` : "Any category"}>
          <div className="max-h-56 space-y-2 overflow-y-auto pr-1">
            {lookups.categories.map((c) => <Toggle key={c.id} list={draft.categoryIds} id={c.id} label={`${c.name}${c.direction === "Income" ? "  ·  income" : "  ·  expense"}`} onChange={(v) => set("categoryIds", v)} />)}
          </div>
        </FormSection>

        <FormSection title="How it was paid" hint={draft.methodIds.length ? `${draft.methodIds.length} chosen` : "Any method"}>
          <div className="space-y-2">{lookups.methods.map((m) => <Toggle key={m.id} list={draft.methodIds} id={m.id} label={m.name} onChange={(v) => set("methodIds", v)} />)}</div>
        </FormSection>

        <FormSection title="Amount">
          <div className="grid gap-3 sm:grid-cols-2">
            <div className="space-y-2"><Label htmlFor="f-min">At least</Label><Input id="f-min" inputMode="decimal" className="tabular-nums" value={draft.minAmount ?? ""} onChange={(e) => set("minAmount", e.target.value || undefined)} /></div>
            <div className="space-y-2"><Label htmlFor="f-max">At most</Label><Input id="f-max" inputMode="decimal" className="tabular-nums" value={draft.maxAmount ?? ""} onChange={(e) => set("maxAmount", e.target.value || undefined)} /></div>
          </div>
        </FormSection>

        <FormSection title="Receipt and source">
          <div className="grid gap-3 sm:grid-cols-2">
            <div className="space-y-2"><Label htmlFor="f-proof">Receipt</Label>
              <FormSelect id="f-proof" fullWidth value={draft.proof ?? "any"} onValueChange={(v) => set("proof", v === "any" ? undefined : (v as "With" | "Without"))}
                options={[{ value: "any", label: "Either" }, { value: "With", label: "Has a receipt" }, { value: "Without", label: "No receipt" }]} /></div>
            <div className="space-y-2"><Label htmlFor="f-fund">Fundraiser</Label>
              <FormSelect id="f-fund" fullWidth value={draft.fundraiser ?? "any"} onValueChange={(v) => set("fundraiser", v === "any" ? undefined : (v as "yes" | "no"))}
                options={[{ value: "any", label: "Either" }, { value: "yes", label: "From a fundraiser" }, { value: "no", label: "Not from a fundraiser" }]} /></div>
          </div>
          <CheckOption id="f-voided" checked={draft.includeVoided} onChange={(v) => set("includeVoided", v)} label="Include voided entries" hint="They are shown struck through and never counted in the totals." />
        </FormSection>
    </form>
  );
}
