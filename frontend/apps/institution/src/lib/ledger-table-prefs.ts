import { useSyncExternalStore } from "react";

/**
 * How someone likes the ledger table laid out. Kept in the browser (it is a habit of the person, not a fact about the books), and shared
 * between tabs. Only things that don't change what the numbers mean: row height, and which of the optional columns show. The entry's title
 * and its amount are never hidden.
 */
export interface LedgerTablePrefs {
  density: "comfortable" | "compact";
  showDate: boolean;
  showDetails: boolean;
}

export const DEFAULT_TABLE_PREFS: LedgerTablePrefs = { density: "comfortable", showDate: true, showDetails: true };

const KEY = "ledger.table.prefs";
const listeners = new Set<() => void>();
let cachedRaw: string | null = null;
let cached: LedgerTablePrefs = DEFAULT_TABLE_PREFS;

function read(): LedgerTablePrefs {
  if (typeof window === "undefined") return DEFAULT_TABLE_PREFS;
  let raw: string | null = null;
  try { raw = window.localStorage.getItem(KEY); } catch { /* storage blocked: the defaults will do */ }
  // The same object comes back until the stored text changes, which is what lets React see "nothing changed".
  if (raw === cachedRaw) return cached;
  cachedRaw = raw;
  try {
    const parsed = raw ? (JSON.parse(raw) as Partial<LedgerTablePrefs>) : {};
    cached = {
      density: parsed.density === "compact" ? "compact" : "comfortable",
      showDate: parsed.showDate !== false,
      showDetails: parsed.showDetails !== false,
    };
  } catch { cached = DEFAULT_TABLE_PREFS; }
  return cached;
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  const onStorage = (e: StorageEvent) => { if (e.key === KEY) listener(); };
  window.addEventListener("storage", onStorage);
  return () => { listeners.delete(listener); window.removeEventListener("storage", onStorage); };
}

export function setLedgerTablePrefs(patch: Partial<LedgerTablePrefs>) {
  const next = { ...read(), ...patch };
  try { window.localStorage.setItem(KEY, JSON.stringify(next)); } catch { /* not saved, but still applied below */ }
  cachedRaw = null; // re-read on the next look, so the stored value is what everyone sees
  listeners.forEach((l) => l());
}

export function useLedgerTablePrefs(): LedgerTablePrefs {
  return useSyncExternalStore(subscribe, read, () => DEFAULT_TABLE_PREFS);
}

/** The table's columns on a wide screen, for the header and every row to share. */
export function tableColumns(p: LedgerTablePrefs): string {
  return [p.showDate ? "96px" : null, "minmax(0,1.4fr)", p.showDetails ? "minmax(0,1fr)" : null, "176px"].filter(Boolean).join(" ");
}

/** The statement layout: date, description, activity and category, money out, money in, and the running balance when there is one. */
export function statementColumns(p: LedgerTablePrefs, hasBalance: boolean): string {
  return [p.showDate ? "128px" : null, "minmax(0,1.7fr)", p.showDetails ? "minmax(0,1fr) minmax(0,.9fr)" : null, "128px", "128px", hasBalance ? "140px" : null].filter(Boolean).join(" ");
}
