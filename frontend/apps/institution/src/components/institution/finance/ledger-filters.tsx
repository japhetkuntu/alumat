"use client";

import { useEffect, useState } from "react";
import { FormSelect, Input, Label, SegmentedControl, Search, X } from "@alumni/ui";
import { activeFilterCount, EMPTY_FILTERS, PERIOD_LABELS, type LedgerFilters, type PeriodPreset } from "@/lib/ledger-format";
import { useLedger } from "./finance-shell";
import { FilterPopover, OptionList, type PickItem } from "./filter-popover";

const PERIODS = (Object.keys(PERIOD_LABELS) as PeriodPreset[]);
const SORT_OPTIONS = [
  { value: "date", label: "Newest first" }, { value: "date_asc", label: "Oldest first" },
  { value: "amount_desc", label: "Largest first" }, { value: "amount_asc", label: "Smallest first" },
];
const DIRECTIONS = [{ value: "All", label: "All" }, { value: "Income", label: "Income" }, { value: "Expense", label: "Expenses" }] as const;

interface Props {
  filters: LedgerFilters; onChange: (next: LedgerFilters) => void; searchRef: React.RefObject<HTMLInputElement | null>;
  /** Buttons that sit at the end of the sort row (saved views, table options, export). */
  actions?: React.ReactNode;
}

/** "Venue and hosting", or "Venue and hosting +2" when more than one is chosen. */
function summarise(names: (string | undefined)[]) {
  const named = names.filter(Boolean) as string[];
  if (named.length === 0) return "";
  return named.length === 1 ? named[0] : `${named[0]} +${named.length - 1}`;
}

/**
 * The bar above the ledger. Search and income or expenses come first; below them, one button for each way of narrowing the list (when, activity,
 * category, how it was paid, amount, and the rest). Each shows what it is set to and changes the list as it is changed, so there is no
 * "apply" step and the figures update while a panel is open.
 */
export function LedgerFilterBar({ filters, onChange, searchRef, actions }: Props) {
  const { lookups, currency } = useLedger();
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

  const set = (patch: Partial<LedgerFilters>) => onChange({ ...filters, ...patch });
  const count = activeFilterCount(filters);

  const activities: PickItem[] = [...lookups.activities]
    .sort((a, b) => (a.status === b.status ? a.name.localeCompare(b.name) : a.status === "Open" ? -1 : 1))
    .map((a) => ({ id: a.id, label: a.name, hint: a.status === "Closed" ? "closed" : undefined }));
  // With income or expenses chosen above, only that side's categories are offered; otherwise both, each under its own heading.
  const categories: PickItem[] = lookups.categories
    .filter((c) => !filters.direction || c.direction === filters.direction)
    .map((c) => ({ id: c.id, label: c.isRetired ? `${c.name} (put away)` : c.name, group: filters.direction ? undefined : c.direction === "Income" ? "Income" : "Expenses" }));
  const methods: PickItem[] = lookups.methods.map((m) => ({ id: m.id, label: m.isRetired ? `${m.name} (put away)` : m.name }));
  const nameOf = (list: { id: string; name: string }[], ids: string[]) => ids.map((id) => list.find((x) => x.id === id)?.name);

  const moreCount = (filters.proof ? 1 : 0) + (filters.fundraiser ? 1 : 0) + (filters.includeVoided ? 1 : 0);
  const amountSummary = filters.minAmount && filters.maxAmount ? `${filters.minAmount} to ${filters.maxAmount}` : filters.minAmount ? `from ${filters.minAmount}` : filters.maxAmount ? `up to ${filters.maxAmount}` : "";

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
        <SegmentedControl label="Show" className="sm:flex-none" options={DIRECTIONS} value={filters.direction ?? "All"}
          onChange={(v) => set({ direction: v === "All" ? undefined : v })} />
      </div>

      <div role="group" aria-label="Filters" className="-mx-4 flex items-center gap-2 overflow-x-auto px-4 pb-1 [scrollbar-width:none] sm:mx-0 sm:flex-wrap sm:overflow-visible sm:px-0 sm:pb-0 [&::-webkit-scrollbar]:hidden">
        <FilterPopover label="When" summary={filters.period === "custom" ? `${filters.from ?? "…"} to ${filters.to ?? "…"}` : filters.period === "all" ? "" : PERIOD_LABELS[filters.period]} active={filters.period !== "all"}
          onClear={() => set({ period: "all", from: undefined, to: undefined })} width={300}>
          {(close) => <WhenPanel filters={filters} onChange={onChange} close={close} />}
        </FilterPopover>
        <FilterPopover label="Activity" summary={summarise(nameOf(lookups.activities, filters.activityIds))} active={filters.activityIds.length > 0} onClear={() => set({ activityIds: [] })}>
          {() => <OptionList items={activities} selected={filters.activityIds} onChange={(v) => set({ activityIds: v })} noun="activities" empty="No activities yet." />}
        </FilterPopover>
        <FilterPopover label="Category" summary={summarise(nameOf(lookups.categories, filters.categoryIds))} active={filters.categoryIds.length > 0} onClear={() => set({ categoryIds: [] })}>
          {() => <OptionList items={categories} selected={filters.categoryIds} onChange={(v) => set({ categoryIds: v })} noun="categories" empty="No categories yet. They appear as you add them." />}
        </FilterPopover>
        <FilterPopover label="Paid by" summary={summarise(nameOf(lookups.methods, filters.methodIds))} active={filters.methodIds.length > 0} onClear={() => set({ methodIds: [] })} width={260}>
          {() => <OptionList items={methods} selected={filters.methodIds} onChange={(v) => set({ methodIds: v })} noun="methods" empty="No payment methods." />}
        </FilterPopover>
        <FilterPopover label="Amount" summary={amountSummary} active={!!(filters.minAmount || filters.maxAmount)} onClear={() => set({ minAmount: undefined, maxAmount: undefined })} width={280}>
          {() => <AmountPanel filters={filters} onChange={onChange} currency={currency} />}
        </FilterPopover>
        <FilterPopover label="More" summary={moreCount ? `${moreCount}` : ""} active={moreCount > 0} onClear={() => set({ proof: undefined, fundraiser: undefined, includeVoided: false })} width={320}>
          {() => <MorePanel filters={filters} onChange={onChange} />}
        </FilterPopover>
        {count + (filters.search ? 1 : 0) > 0 && (
          <button type="button" onClick={() => onChange({ ...EMPTY_FILTERS, sort: filters.sort })} className="shrink-0 px-1 text-[13px] font-semibold text-primary underline-offset-2 hover:underline">Clear all</button>
        )}
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <FormSelect className="w-auto min-w-[150px]" value={filters.sort} onValueChange={(v) => set({ sort: v as LedgerFilters["sort"] })} options={SORT_OPTIONS} />
        {actions}
      </div>
    </div>
  );
}

function WhenPanel({ filters, onChange, close }: { filters: LedgerFilters; onChange: (f: LedgerFilters) => void; close: () => void }) {
  return (
    <div className="space-y-2">
      <div role="radiogroup" aria-label="Period">
        {PERIODS.map((p) => (
          <label key={p} className="flex min-h-10 cursor-pointer items-center gap-3 px-2 py-1.5 hover:bg-muted/50 has-[:checked]:bg-primary/5">
            <input type="radio" name="ledger-period" checked={filters.period === p} className="size-4 shrink-0 accent-[var(--primary)]"
              onChange={() => { onChange({ ...filters, period: p, ...(p === "custom" ? {} : { from: undefined, to: undefined }) }); if (p !== "custom") close(); }} />
            <span className="text-[14px]">{PERIOD_LABELS[p]}</span>
          </label>
        ))}
      </div>
      {filters.period === "custom" && (
        <div className="grid grid-cols-2 gap-3 border-t border-border pt-3">
          <div className="space-y-1.5"><Label htmlFor="f-from">From</Label><Input id="f-from" type="date" value={filters.from ?? ""} max={filters.to || undefined} onChange={(e) => onChange({ ...filters, from: e.target.value || undefined })} /></div>
          <div className="space-y-1.5"><Label htmlFor="f-to">To</Label><Input id="f-to" type="date" value={filters.to ?? ""} min={filters.from || undefined} onChange={(e) => onChange({ ...filters, to: e.target.value || undefined })} /></div>
        </div>
      )}
    </div>
  );
}

/** Amounts are held back a moment while typing, like the search box, so "1500" is one request and not four. */
function AmountPanel({ filters, onChange, currency }: { filters: LedgerFilters; onChange: (f: LedgerFilters) => void; currency: string }) {
  const [min, setMin] = useState(filters.minAmount ?? "");
  const [max, setMax] = useState(filters.maxAmount ?? "");
  const [pushed, setPushed] = useState({ min: filters.minAmount ?? "", max: filters.maxAmount ?? "" });
  const [seen, setSeen] = useState({ min: filters.minAmount ?? "", max: filters.maxAmount ?? "" });
  const outside = { min: filters.minAmount ?? "", max: filters.maxAmount ?? "" };
  if (outside.min !== seen.min || outside.max !== seen.max) {
    setSeen(outside);
    if (outside.min !== pushed.min || outside.max !== pushed.max) { setMin(outside.min); setMax(outside.max); setPushed(outside); }
  }
  useEffect(() => {
    if (min === (filters.minAmount ?? "") && max === (filters.maxAmount ?? "")) return;
    const t = setTimeout(() => { setPushed({ min, max }); onChange({ ...filters, minAmount: min || undefined, maxAmount: max || undefined }); }, 450);
    return () => clearTimeout(t);
  }, [min, max, filters, onChange]);
  const clean = (v: string) => v.replace(/[^0-9.]/g, "");
  return (
    <div className="space-y-3">
      <p className="text-[12.5px] text-muted-foreground">In {currency}. Leave one side empty for no limit.</p>
      <div className="grid grid-cols-2 gap-3">
        <div className="space-y-1.5"><Label htmlFor="f-min">At least</Label><Input id="f-min" inputMode="decimal" className="tabular-nums" autoComplete="off" value={min} onChange={(e) => setMin(clean(e.target.value))} /></div>
        <div className="space-y-1.5"><Label htmlFor="f-max">At most</Label><Input id="f-max" inputMode="decimal" className="tabular-nums" autoComplete="off" value={max} onChange={(e) => setMax(clean(e.target.value))} /></div>
      </div>
    </div>
  );
}

function MorePanel({ filters, onChange }: { filters: LedgerFilters; onChange: (f: LedgerFilters) => void }) {
  return (
    <div className="space-y-4">
      <div className="space-y-1.5">
        <p className="text-[13px] font-bold">Receipt</p>
        <SegmentedControl label="Receipt" className="w-full" options={[{ value: "any", label: "Either" }, { value: "With", label: "Has one" }, { value: "Without", label: "None" }] as const}
          value={filters.proof ?? "any"} onChange={(v) => onChange({ ...filters, proof: v === "any" ? undefined : v })} />
      </div>
      <div className="space-y-1.5">
        <p className="text-[13px] font-bold">Fundraiser</p>
        <SegmentedControl label="Fundraiser" className="w-full" options={[{ value: "any", label: "Either" }, { value: "yes", label: "From one" }, { value: "no", label: "Not from one" }] as const}
          value={filters.fundraiser ?? "any"} onChange={(v) => onChange({ ...filters, fundraiser: v === "any" ? undefined : v })} />
      </div>
      <label className="flex cursor-pointer items-start gap-3 border-t border-border pt-3">
        <input type="checkbox" checked={filters.includeVoided} onChange={(e) => onChange({ ...filters, includeVoided: e.target.checked })} className="mt-0.5 size-4 shrink-0 accent-[var(--primary)]" />
        <span className="min-w-0">
          <span className="block text-[14px] font-semibold">Include voided entries</span>
          <span className="mt-0.5 block text-[12.5px] text-muted-foreground">Shown struck through, and never counted in the totals.</span>
        </span>
      </label>
    </div>
  );
}
