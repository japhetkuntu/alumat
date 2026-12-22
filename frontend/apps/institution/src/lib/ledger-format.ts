import type { LedgerDirection, LedgerEntryQuery } from "./ledger-api";

// ── Money ───────────────────────────────────────────────────────────────────

const formatters = new Map<string, Intl.NumberFormat>();

function formatter(currency: string, decimals: number) {
  const key = `${currency}:${decimals}`;
  let f = formatters.get(key);
  if (!f) {
    f = new Intl.NumberFormat("en-GH", { style: "currency", currency, minimumFractionDigits: decimals, maximumFractionDigits: decimals });
    formatters.set(key, f);
  }
  return f;
}

/** An amount in the ledger's currency, with that currency's own symbol and number of decimals. */
export function formatMoney(amount: number, currency: string, decimals: number) {
  try { return formatter(currency, decimals).format(amount); }
  catch { return `${currency} ${amount.toFixed(decimals)}`; }
}

/** The same with a leading + or − so a figure never relies on colour alone to say which way the money moved. */
export function formatSigned(amount: number, currency: string, decimals: number) {
  if (amount === 0) return formatMoney(0, currency, decimals);
  return `${amount > 0 ? "+" : "−"}${formatMoney(Math.abs(amount), currency, decimals)}`;
}

/** A short form for a chart axis: "12K", "1.4M". */
export function formatCompact(amount: number) {
  return new Intl.NumberFormat("en-GH", { notation: "compact", maximumFractionDigits: 1 }).format(amount);
}

/** Reads what someone typed into an amount box: spaces and thousands commas are fine, anything else is not a number. */
export function parseAmount(text: string): number | null {
  const cleaned = text.replace(/[\s,]/g, "");
  if (!/^\d+(\.\d+)?$/.test(cleaned)) return null;
  const n = Number(cleaned);
  return Number.isFinite(n) ? n : null;
}

export function decimalPlaces(text: string): number {
  const cleaned = text.replace(/[\s,]/g, "");
  const i = cleaned.indexOf(".");
  return i === -1 ? 0 : cleaned.length - i - 1;
}

// ── Dates ───────────────────────────────────────────────────────────────────
// Ledger dates are calendar days ("2026-12-10"), not moments, so they are read and written without a timezone.

export function isoDate(d: Date) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}
/** An ISO date (yyyy-mm-dd) moved by a number of days, as an ISO date. */
export function addDays(iso: string, days: number) {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}
export const nextDay = (iso: string) => addDays(iso, 1);
export function parseIsoDate(s: string) {
  const [y, m, d] = s.split("-").map(Number);
  return new Date(y, m - 1, d);
}
const dayFmt = new Intl.DateTimeFormat("en-GH", { day: "numeric", month: "short", year: "numeric" });
const dayShortFmt = new Intl.DateTimeFormat("en-GH", { day: "numeric", month: "short" });
const monthFmt = new Intl.DateTimeFormat("en-GH", { month: "short", year: "2-digit" });
const monthLongFmt = new Intl.DateTimeFormat("en-GH", { month: "long" });
export function formatDay(s: string) { return dayFmt.format(parseIsoDate(s)); }
export function formatDayShort(s: string) { return dayShortFmt.format(parseIsoDate(s)); }
export function formatMonth(s: string) { return monthFmt.format(parseIsoDate(s)); }
export function monthName(month: number) { return monthLongFmt.format(new Date(2000, month - 1, 1)); }
const timeFmt = new Intl.DateTimeFormat("en-GH", { hour: "numeric", minute: "2-digit" });
/**
 * What goes under an entry's date. An entry holds the day the money moved and the moment it was recorded, so the time shown is when it was
 * recorded. An entry made on its own day shows just that time; one entered later for an earlier day adds the day it was entered.
 */
export function recordedLine(entryDate: string, recordedAt: string): { text: string; sameDay: boolean; full: string } {
  const at = new Date(recordedAt);
  const sameDay = isoDate(at) === entryDate;
  return { text: sameDay ? timeFmt.format(at) : `${timeFmt.format(at)}, ${dayShortFmt.format(at)}`, sameDay, full: `Recorded ${formatMoment(recordedAt)}` };
}
export function formatMoment(iso: string) {
  return new Intl.DateTimeFormat("en-GH", { day: "numeric", month: "short", year: "numeric", hour: "numeric", minute: "2-digit" }).format(new Date(iso));
}

// ── Periods ─────────────────────────────────────────────────────────────────

export type PeriodPreset = "this-month" | "last-month" | "this-fy" | "last-fy" | "last-12" | "all" | "custom";

export const PERIOD_LABELS: Record<PeriodPreset, string> = {
  "this-month": "This month",
  "last-month": "Last month",
  "this-fy": "This financial year",
  "last-fy": "Last financial year",
  "last-12": "Last 12 months",
  all: "All time",
  custom: "Custom range",
};

/** The first day of the financial year that contains `today`, given the month the year starts in (1 to 12). */
function financialYearStart(today: Date, startMonth: number) {
  const year = today.getMonth() + 1 >= startMonth ? today.getFullYear() : today.getFullYear() - 1;
  return new Date(year, startMonth - 1, 1);
}

/** The dates a preset stands for, as the API takes them. "All time" and "custom" leave them to the caller. */
export function resolvePeriod(preset: PeriodPreset, fyStartMonth: number, today = new Date()): { from?: string; to?: string } {
  const startOfMonth = new Date(today.getFullYear(), today.getMonth(), 1);
  switch (preset) {
    case "this-month": return { from: isoDate(startOfMonth), to: isoDate(new Date(today.getFullYear(), today.getMonth() + 1, 0)) };
    case "last-month": return { from: isoDate(new Date(today.getFullYear(), today.getMonth() - 1, 1)), to: isoDate(new Date(today.getFullYear(), today.getMonth(), 0)) };
    case "this-fy": {
      const start = financialYearStart(today, fyStartMonth);
      return { from: isoDate(start), to: isoDate(new Date(start.getFullYear() + 1, start.getMonth(), 0)) };
    }
    case "last-fy": {
      const start = financialYearStart(today, fyStartMonth);
      const last = new Date(start.getFullYear() - 1, start.getMonth(), 1);
      return { from: isoDate(last), to: isoDate(new Date(start.getFullYear(), start.getMonth(), 0)) };
    }
    case "last-12": return { from: isoDate(new Date(today.getFullYear(), today.getMonth() - 11, 1)), to: isoDate(today) };
    default: return {};
  }
}

// ── Filters in the address bar ──────────────────────────────────────────────
// Every filter lives in the URL, so a filtered view can be bookmarked or sent to another super admin, and the back button undoes it.

export interface LedgerFilters {
  search: string;
  direction?: LedgerDirection;
  activityIds: string[];
  categoryIds: string[];
  methodIds: string[];
  period: PeriodPreset;
  from?: string;
  to?: string;
  minAmount?: string;
  maxAmount?: string;
  proof?: "With" | "Without";
  includeVoided: boolean;
  recordedBy?: string;
  fundraiser?: "yes" | "no";
  sort: "date" | "date_asc" | "amount_desc" | "amount_asc";
}

export const EMPTY_FILTERS: LedgerFilters = { search: "", activityIds: [], categoryIds: [], methodIds: [], period: "all", includeVoided: false, sort: "date" };

const PRESETS = new Set<string>(Object.keys(PERIOD_LABELS));

export function filtersFromParams(p: URLSearchParams): LedgerFilters {
  const period = p.get("period") ?? "all";
  const sort = p.get("sort");
  return {
    search: p.get("q") ?? "",
    direction: p.get("dir") === "Income" || p.get("dir") === "Expense" ? (p.get("dir") as LedgerDirection) : undefined,
    activityIds: p.getAll("a"), categoryIds: p.getAll("c"), methodIds: p.getAll("m"),
    period: (PRESETS.has(period) ? period : "all") as PeriodPreset,
    from: p.get("from") ?? undefined, to: p.get("to") ?? undefined,
    minAmount: p.get("min") ?? undefined, maxAmount: p.get("max") ?? undefined,
    proof: p.get("proof") === "With" || p.get("proof") === "Without" ? (p.get("proof") as "With" | "Without") : undefined,
    includeVoided: p.get("voided") === "1",
    recordedBy: p.get("by") ?? undefined,
    fundraiser: p.get("fund") === "yes" || p.get("fund") === "no" ? (p.get("fund") as "yes" | "no") : undefined,
    sort: sort === "date_asc" || sort === "amount_desc" || sort === "amount_asc" ? sort : "date",
  };
}

export function filtersToParams(f: LedgerFilters): URLSearchParams {
  const p = new URLSearchParams();
  if (f.search.trim()) p.set("q", f.search.trim());
  if (f.direction) p.set("dir", f.direction);
  f.activityIds.forEach((v) => p.append("a", v));
  f.categoryIds.forEach((v) => p.append("c", v));
  f.methodIds.forEach((v) => p.append("m", v));
  if (f.period !== "all") p.set("period", f.period);
  if (f.period === "custom") { if (f.from) p.set("from", f.from); if (f.to) p.set("to", f.to); }
  if (f.minAmount) p.set("min", f.minAmount);
  if (f.maxAmount) p.set("max", f.maxAmount);
  if (f.proof) p.set("proof", f.proof);
  if (f.includeVoided) p.set("voided", "1");
  if (f.recordedBy) p.set("by", f.recordedBy);
  if (f.fundraiser) p.set("fund", f.fundraiser);
  if (f.sort !== "date") p.set("sort", f.sort);
  return p;
}

/** What the API is asked, once a period preset has been turned into dates. */
export function filtersToQuery(f: LedgerFilters, fyStartMonth: number): LedgerEntryQuery {
  const period = f.period === "custom" ? { from: f.from, to: f.to } : resolvePeriod(f.period, fyStartMonth);
  const min = f.minAmount ? parseAmount(f.minAmount) : null;
  const max = f.maxAmount ? parseAmount(f.maxAmount) : null;
  return {
    search: f.search.trim() || undefined, direction: f.direction,
    activityIds: f.activityIds, categoryIds: f.categoryIds, methodIds: f.methodIds,
    from: period.from, to: period.to, minAmount: min ?? undefined, maxAmount: max ?? undefined,
    proof: f.proof, includeVoided: f.includeVoided, recordedBy: f.recordedBy,
    linkedToFundraiser: f.fundraiser === "yes" ? true : f.fundraiser === "no" ? false : undefined,
    sort: f.sort,
  };
}

/** How many separate narrowing choices are active, for the "Filters (3)" button. Search and sort are not counted: they have their own boxes. */
export function activeFilterCount(f: LedgerFilters): number {
  return (f.direction ? 1 : 0) + (f.activityIds.length ? 1 : 0) + (f.categoryIds.length ? 1 : 0) + (f.methodIds.length ? 1 : 0)
    + (f.period !== "all" ? 1 : 0) + (f.minAmount || f.maxAmount ? 1 : 0) + (f.proof ? 1 : 0) + (f.includeVoided ? 1 : 0)
    + (f.recordedBy ? 1 : 0) + (f.fundraiser ? 1 : 0);
}

/**
 * The same narrowing, as the parameters of the ledger report, so the file holds exactly the rows the page was showing. Only filters that are
 * set are sent. Amounts go as plain numbers (the report reads them without a locale).
 */
export function filtersToReportParams(f: LedgerFilters, fyStartMonth: number): Record<string, string> {
  const q = filtersToQuery(f, fyStartMonth);
  const out: Record<string, string> = {};
  const put = (key: string, value: string | number | undefined | null) => { if (value !== undefined && value !== null && value !== "") out[key] = String(value); };
  put("q", q.search); put("direction", q.direction);
  put("activity", q.activityIds?.join(",")); put("category", q.categoryIds?.join(",")); put("method", q.methodIds?.join(","));
  put("from", q.from); put("to", q.to); put("minAmount", q.minAmount); put("maxAmount", q.maxAmount);
  put("proof", q.proof); put("recordedBy", q.recordedBy);
  if (q.includeVoided) out.includeVoided = "true";
  if (q.linkedToFundraiser !== undefined) out.linked = q.linkedToFundraiser ? "yes" : "no";
  return out;
}
