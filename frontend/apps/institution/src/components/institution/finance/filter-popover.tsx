"use client";

import { useCallback, useEffect, useId, useRef, useState } from "react";
import { ChevronDown, Search, X, cn } from "@alumni/ui";

/**
 * One filter in the bar: a button that shows what it is set to, and opens a small panel to change it. On a desktop the panel hangs under the
 * button; on a phone it is a sheet from the bottom, so nothing is cut off the edge of the screen. Changes apply as they are made, so the figures
 * and list behind it update while it is open. Escape, or a tap outside, closes it.
 */
export function FilterPopover({ label, summary, active, onClear, width = 320, children }: {
  label: string;
  /** What it is set to, in a few words. Empty when it is not set. */
  summary?: string;
  active: boolean;
  onClear?: () => void;
  width?: number;
  children: (close: () => void) => React.ReactNode;
}) {
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const panelId = useId();
  const close = useCallback(() => setOpen(false), []);

  useEffect(() => {
    if (!open) return;
    const down = (e: PointerEvent) => { if (!root.current?.contains(e.target as Node)) setOpen(false); };
    const key = (e: KeyboardEvent) => { if (e.key === "Escape") { setOpen(false); trigger.current?.focus(); } };
    document.addEventListener("pointerdown", down);
    document.addEventListener("keydown", key);
    return () => { document.removeEventListener("pointerdown", down); document.removeEventListener("keydown", key); };
  }, [open]);

  return (
    <div ref={root} className="relative shrink-0">
      <div className={cn("inline-flex h-10 items-stretch border text-[13px] font-semibold transition-colors",
        active ? "border-primary/60 bg-primary/5 text-foreground" : "border-border bg-background text-muted-foreground hover:text-foreground")}>
        <button ref={trigger} type="button" aria-expanded={open} aria-controls={open ? panelId : undefined} onClick={() => setOpen((o) => !o)} className="flex items-center gap-1.5 px-3">
          <span>{label}</span>
          {summary && <span className="max-w-[150px] truncate font-bold text-foreground">{summary}</span>}
          <ChevronDown size={11} className={cn("text-muted-foreground transition-transform", open && "rotate-180")} />
        </button>
        {active && onClear && (
          <button type="button" aria-label={`Clear the ${label.toLowerCase()} filter`} onClick={onClear}
            className="flex w-9 items-center justify-center border-l border-primary/30 text-muted-foreground hover:text-foreground"><X size={11} /></button>
        )}
      </div>

      {open && (
        <>
          <div className="fixed inset-0 z-40 bg-black/30 sm:hidden" onClick={() => setOpen(false)} aria-hidden />
          <div id={panelId} role="dialog" aria-label={`Filter by ${label.toLowerCase()}`} style={{ "--panel-w": `${width}px` } as React.CSSProperties}
            className={cn("z-50 overflow-y-auto border-border bg-card shadow-lg",
              "fixed inset-x-0 bottom-0 max-h-[80vh] border-t p-4 pb-[calc(1rem+env(safe-area-inset-bottom))]",
              "sm:absolute sm:inset-x-auto sm:bottom-auto sm:left-0 sm:top-full sm:mt-1.5 sm:max-h-[min(70vh,520px)] sm:w-[var(--panel-w)] sm:border sm:pb-4")}>
            <div className="mb-3 flex items-center justify-between sm:hidden">
              <p className="text-[15px] font-bold">{label}</p>
              <button type="button" onClick={() => setOpen(false)} className="px-2 py-1 text-[13px] font-semibold text-primary">Done</button>
            </div>
            {children(close)}
          </div>
        </>
      )}
    </div>
  );
}

export interface PickItem { id: string; label: string; hint?: string; group?: string }

/**
 * A list of things to tick, with a search box once the list is long enough to need one. Enter ticks the first match, so a keyboard user can
 * type a few letters and go on. Groups keep their order of first appearance.
 */
export function OptionList({ items, selected, onChange, noun, empty }: {
  items: PickItem[];
  selected: string[];
  onChange: (next: string[]) => void;
  /** For the search box and the footer, e.g. "activities". */
  noun: string;
  empty: string;
}) {
  const [q, setQ] = useState("");
  // The search box takes focus on a desktop; on a phone that would raise the keyboard over the list.
  const fine = typeof window !== "undefined" && window.matchMedia("(pointer: fine)").matches;
  const needle = q.trim().toLowerCase();
  const visible = needle ? items.filter((i) => i.label.toLowerCase().includes(needle)) : items;
  const toggle = (id: string) => onChange(selected.includes(id) ? selected.filter((x) => x !== id) : [...selected, id]);
  const groups = [...new Set(visible.map((i) => i.group ?? ""))];

  if (items.length === 0) return <p className="py-2 text-[13px] text-muted-foreground">{empty}</p>;
  return (
    <div className="space-y-2">
      {items.length > 6 && (
        <div className="relative">
          <Search size={13} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
          <input type="search" aria-label={`Search ${noun}`} autoFocus={fine} value={q} placeholder={`Search ${noun}`} onChange={(e) => setQ(e.target.value)}
            onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); if (visible[0]) toggle(visible[0].id); } }}
            className="h-10 w-full border border-input bg-background pl-8 pr-3 text-[14px] outline-none focus:border-ring focus:ring-2 focus:ring-ring/20 [&::-webkit-search-cancel-button]:appearance-none" />
        </div>
      )}
      <div className="max-h-[40vh] overflow-y-auto sm:max-h-64">
        {visible.length === 0 && <p className="px-1 py-3 text-[13px] text-muted-foreground">Nothing called “{q.trim()}”.</p>}
        {groups.map((g) => (
          <div key={g}>
            {g && <p className="px-2 pb-1 pt-3 text-[11px] font-bold uppercase tracking-wider text-muted-foreground">{g}</p>}
            {visible.filter((i) => (i.group ?? "") === g).map((i) => (
              <label key={i.id} className="flex min-h-10 cursor-pointer items-center gap-3 px-2 py-1.5 hover:bg-muted/50 has-[:checked]:bg-primary/5">
                <input type="checkbox" checked={selected.includes(i.id)} onChange={() => toggle(i.id)} className="size-4 shrink-0 accent-[var(--primary)]" />
                <span className="min-w-0 flex-1 truncate text-[14px]">{i.label}</span>
                {i.hint && <span className="shrink-0 text-[12px] text-muted-foreground">{i.hint}</span>}
              </label>
            ))}
          </div>
        ))}
      </div>
      <div className="flex items-center justify-between border-t border-border pt-2 text-[12.5px] text-muted-foreground">
        <span>{selected.length ? `${selected.length} chosen` : `Any of the ${noun}`}</span>
        {selected.length > 0 && <button type="button" onClick={() => onChange([])} className="font-semibold text-primary hover:underline">Clear</button>}
      </div>
    </div>
  );
}
