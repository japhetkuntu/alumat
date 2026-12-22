"use client";

import { Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { useInfiniteQuery } from "@tanstack/react-query";
import { Button, EmptyState, LoadError, Plus, Receipt, Skeleton, cn } from "@alumni/ui";
import { getLedgerEntries, type LedgerDirection, type LedgerEntry } from "@/lib/ledger-api";
import { DEFAULT_TABLE_PREFS, tableColumns, useLedgerTablePrefs, type LedgerTablePrefs } from "@/lib/ledger-table-prefs";
import { EMPTY_FILTERS, filtersFromParams, filtersToParams, filtersToQuery, formatDay, formatDayShort, type LedgerFilters } from "@/lib/ledger-format";
import { EntryDetail } from "./entry-detail";
import { EntrySheet } from "./entry-sheet";
import { useLedger } from "./finance-shell";
import { LedgerFilterBar } from "./ledger-filters";
import { ExportButton, SavedViews, ViewOptions } from "./ledger-tools";

/** What an entry is called in a list: what it was for, else who it was with, else its category. */
function titleOf(e: LedgerEntry, categoryName?: string) {
  if (e.kind === "Opening") return "Opening balance";
  return e.description || e.counterparty || categoryName || (e.direction === "Income" ? "Income" : "Expense");
}

function Amount({ entry, className }: { entry: LedgerEntry; className?: string }) {
  const { money } = useLedger();
  const income = entry.direction === "Income";
  return (
    <span className={cn("whitespace-nowrap font-semibold tabular-nums", income && entry.status === "Active" && "text-success", entry.status === "Voided" && "text-muted-foreground line-through", className)}>
      {income ? "+" : "−"}{money(entry.amount)}
    </span>
  );
}

export function Row({ e, selected, onOpen, layout = DEFAULT_TABLE_PREFS }: { e: LedgerEntry; selected: boolean; onOpen: () => void; layout?: LedgerTablePrefs }) {
  const { categoryById, activityById, methodById } = useLedger();
  const cat = e.categoryId ? categoryById.get(e.categoryId)?.name : undefined;
  const act = e.activityId ? activityById.get(e.activityId)?.name : undefined;
  const meta = [act, cat, e.methodId ? methodById.get(e.methodId)?.name : undefined].filter(Boolean).join("  ·  ");
  const compact = layout.density === "compact";
  // On a phone the date and details share one line under the title, so each is left out of it when switched off.
  const phoneLine = [layout.showDate ? formatDayShort(e.entryDate) : null, layout.showDetails ? meta : null].filter(Boolean).join("  ·  ");
  return (
    <li>
      <button type="button" onClick={onOpen} data-selected={selected || undefined}
        className={cn("grid w-full grid-cols-[1fr_auto] items-start gap-x-4 gap-y-1 border-b border-border px-4 text-left transition-colors hover:bg-muted/40 data-[selected]:bg-primary/5 data-[selected]:shadow-[inset_3px_0_0_var(--primary)] md:[grid-template-columns:var(--ledger-cols,96px_minmax(0,1.4fr)_minmax(0,1fr)_176px)] md:items-center md:px-5",
          compact ? "py-2 md:py-1.5" : "py-3.5 md:py-3")}>
        <span className={cn("order-2 col-span-2 text-[12.5px] text-muted-foreground md:order-none md:col-span-1 md:text-[13px]", !phoneLine && "hidden", !layout.showDate && "md:hidden")}>
          <span className="md:hidden">{phoneLine}</span>
          <span className="hidden md:inline">{formatDay(e.entryDate)}</span>
        </span>
        <span className="order-1 min-w-0 md:order-none">
          <span className={cn("block truncate text-[14px] font-semibold", e.status === "Voided" && "text-muted-foreground line-through")}>{titleOf(e, cat)}</span>
          {e.counterparty && e.description && !compact && <span className="mt-0.5 hidden truncate text-[12.5px] text-muted-foreground md:block">{e.counterparty}</span>}
        </span>
        {layout.showDetails && <span className="hidden min-w-0 truncate text-[13px] text-muted-foreground md:block">{meta}</span>}
        <span className="order-1 flex items-center justify-end gap-2.5 md:order-none">
          {e.status === "Voided" && <span className="border border-destructive/40 px-1.5 text-[10.5px] font-bold uppercase tracking-wider text-destructive">Void</span>}
          {e.proofUrl && <Receipt size={13} className="text-muted-foreground" aria-label="Has a receipt" />}
          <Amount entry={e} className="text-[14.5px]" />
        </span>
      </button>
    </li>
  );
}

function LedgerList() {
  const { fyStartMonth, money, signed } = useLedger();
  const layout = useLedgerTablePrefs();
  const router = useRouter(); const pathname = usePathname(); const params = useSearchParams();
  const filters = useMemo(() => filtersFromParams(new URLSearchParams(params.toString())), [params]);
  const setFilters = useCallback((next: LedgerFilters) => {
    const qs = filtersToParams(next).toString();
    router.replace(qs ? `${pathname}?${qs}` : pathname, { scroll: false });
  }, [router, pathname]);

  const query = useMemo(() => filtersToQuery(filters, fyStartMonth), [filters, fyStartMonth]);
  const { data, isLoading, isError, refetch, fetchNextPage, hasNextPage, isFetchingNextPage, isFetching } = useInfiniteQuery({
    queryKey: ["ledger", "entries", query],
    queryFn: ({ pageParam, signal }) => getLedgerEntries(query, pageParam, signal),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (last) => (last.hasMore ? last.nextCursor : undefined),
    placeholderData: (prev) => prev,
  });
  const rows = useMemo(() => data?.pages.flatMap((p) => p.items) ?? [], [data]);
  const totals = data?.pages[0]?.totals;

  const [adding, setAdding] = useState<LedgerDirection | null>(null);
  const [openId, setOpenId] = useState<string | null>(null);
  // The highlighted row belongs to one result set: a new search or filter starts again from the top.
  const [cursorState, setCursorState] = useState<{ query: unknown; index: number }>({ query, index: -1 });
  const cursor = cursorState.query === query ? cursorState.index : -1;
  const setCursor = useCallback((next: number | ((c: number) => number)) => {
    setCursorState((s) => { const cur = s.query === query ? s.index : -1; return { query, index: typeof next === "function" ? next(cur) : next }; });
  }, [query]);
  const searchRef = useRef<HTMLInputElement>(null);
  const sentinel = useRef<HTMLDivElement>(null);

  // The next page loads as the end of the list nears, so scrolling never stops at a "next page" button.
  useEffect(() => {
    const el = sentinel.current;
    if (!el || !hasNextPage) return;
    const io = new IntersectionObserver((entries) => { if (entries[0].isIntersecting && !isFetchingNextPage) void fetchNextPage(); }, { rootMargin: "600px" });
    io.observe(el);
    return () => io.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage, rows.length]);

  // Keyboard: / to search, i and e to record income or an expense, j and k to move down and up, Enter to open.
  useEffect(() => {
    const onKey = (ev: KeyboardEvent) => {
      const t = ev.target as HTMLElement | null;
      if (ev.metaKey || ev.ctrlKey || ev.altKey || t?.closest("input, textarea, select, [contenteditable], [role=dialog]")) return;
      if (ev.key === "/") { ev.preventDefault(); searchRef.current?.focus(); }
      else if (ev.key === "i") setAdding("Income");
      else if (ev.key === "e") setAdding("Expense");
      else if (ev.key === "j") setCursor((c) => Math.min(rows.length - 1, c + 1));
      else if (ev.key === "k") setCursor((c) => Math.max(0, c - 1));
      else if (ev.key === "Enter" && cursor >= 0 && rows[cursor]) setOpenId(rows[cursor].id);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [rows, cursor, setCursor]);

  const narrowed = filters.search !== "" || JSON.stringify({ ...filters, sort: "date", search: "" }) !== JSON.stringify({ ...EMPTY_FILTERS, sort: "date" });

  return (
    <div className="mx-auto max-w-[1100px] space-y-4 p-4 sm:p-[26px]">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-[20px] font-bold sm:text-[25px]">Ledger</h1>
          <p className="mt-0.5 hidden text-[13px] text-muted-foreground sm:block">Every entry the institution has recorded. Press <kbd className="border border-border px-1 text-[11px]">/</kbd> to search.</p>
        </div>
        <div className="flex gap-2">
          <Button variant="outline" onClick={() => setAdding("Income")}><Plus size={14} />Income</Button>
          <Button onClick={() => setAdding("Expense")}><Plus size={14} />Expense</Button>
        </div>
      </div>

      {/* Beside the period and sort: come back to a set of filters later, change how the table reads, or send what is listed to a spreadsheet. */}
      <LedgerFilterBar filters={filters} onChange={setFilters} searchRef={searchRef}
        actions={<div className="flex w-full gap-2 sm:ml-auto sm:w-auto"><SavedViews filters={filters} onApply={setFilters} /><ViewOptions /><ExportButton filters={filters} /></div>} />

      {/* The figures for exactly what is listed, so a filtered view always says what it adds up to. */}
      <div className="sticky top-0 z-10 -mx-4 border-y border-border bg-background/95 px-4 py-2.5 backdrop-blur sm:mx-0 sm:border sm:px-5" aria-live="polite">
        {totals ? (
          <dl className="flex flex-wrap items-baseline gap-x-6 gap-y-1 text-[13px]">
            <div className="flex items-baseline gap-1.5"><dt className="text-muted-foreground">In</dt><dd className="font-semibold tabular-nums text-success">+{money(totals.income)}</dd></div>
            <div className="flex items-baseline gap-1.5"><dt className="text-muted-foreground">Out</dt><dd className="font-semibold tabular-nums">−{money(totals.expense)}</dd></div>
            <div className="flex items-baseline gap-1.5"><dt className="text-muted-foreground">Net</dt><dd className="font-bold tabular-nums">{signed(totals.balance)}</dd></div>
            <div className="ml-auto flex items-baseline gap-1.5 text-muted-foreground"><dd className="tabular-nums">{totals.count.toLocaleString()} {totals.count === 1 ? "entry" : "entries"}</dd>{isFetching && !isFetchingNextPage && <span className="text-[12px]">updating</span>}</div>
          </dl>
        ) : <Skeleton className="h-5 w-72" />}
      </div>

      {isError ? <LoadError onRetry={() => refetch()} />
        : isLoading ? (
          <div className="border border-border" aria-busy="true">{Array.from({ length: 8 }).map((_, i) => <div key={i} className="flex items-center justify-between gap-4 border-b border-border px-5 py-4 last:border-b-0"><Skeleton className="h-4 w-1/2" /><Skeleton className="h-4 w-24" /></div>)}</div>
        ) : rows.length === 0 ? (
          narrowed ? (
            <EmptyState title="Nothing matches" description="Try a different word, or remove a filter." action={<Button variant="outline" size="sm" onClick={() => setFilters(EMPTY_FILTERS)}>Clear filters</Button>} />
          ) : (
            <EmptyState icon={<Receipt size={34} />} title="No entries yet" description="Record the first income or expense and it appears here, with running totals." action={<Button size="sm" onClick={() => setAdding("Income")}><Plus size={14} />Record income</Button>} />
          )
        ) : (
          <div style={{ "--ledger-cols": tableColumns(layout) } as React.CSSProperties}>
            <div className="hidden gap-x-4 border border-b-0 border-border bg-muted/40 px-5 py-2 text-[11.5px] font-bold uppercase tracking-[.08em] text-muted-foreground md:grid md:[grid-template-columns:var(--ledger-cols)]">
              {layout.showDate && <span>Date</span>}<span>Entry</span>{layout.showDetails && <span>Activity and category</span>}<span className="text-right">Amount</span>
            </div>
            <ul className="-mx-4 border-t border-border sm:mx-0 sm:border sm:border-t-0 md:border-t-0" aria-label="Ledger entries">
              {rows.map((e, i) => <Row key={e.id} e={e} layout={layout} selected={i === cursor} onOpen={() => { setCursor(i); setOpenId(e.id); }} />)}
            </ul>
            <div ref={sentinel} className="flex h-12 items-center justify-center text-[13px] text-muted-foreground">
              {isFetchingNextPage ? "Loading more" : hasNextPage ? <Button variant="ghost" size="sm" onClick={() => fetchNextPage()}>Load more</Button> : rows.length > 20 ? "That's everything" : null}
            </div>
          </div>
        )}

      <EntrySheet open={adding !== null} onClose={() => setAdding(null)} direction={adding ?? "Expense"} activityId={filters.activityIds.length === 1 ? filters.activityIds[0] : undefined} />
      <EntryDetail id={openId} onClose={() => setOpenId(null)} onOpenOther={setOpenId} />
    </div>
  );
}

export function LedgerView() {
  return <Suspense fallback={<div className="mx-auto max-w-[1100px] p-4 sm:p-[26px]"><Skeleton className="h-64 w-full" /></div>}><LedgerList /></Suspense>;
}
