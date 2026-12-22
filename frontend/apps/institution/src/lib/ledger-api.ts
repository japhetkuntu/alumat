import { institutionClient } from "./api-client";
import type { ApiResponse } from "@/types";

export type LedgerDirection = "Income" | "Expense";
export type ProofRule = "ExpensesAlways" | "ExpensesAboveThreshold" | "Never";

export interface LedgerSettings {
  isSetUp: boolean;
  currencyCode?: string;
  currencyDecimals: number;
  financialYearStartMonth: number;
  proofRule: ProofRule;
  proofThreshold?: number;
  currencyLocked: boolean;
  setupCompletedAt?: string;
  /** Nothing dated on or before this day can be recorded, voided or corrected. */
  closedThrough?: string;
}
export interface LedgerCategory { id: string; name: string; direction: LedgerDirection; isRetired: boolean; sortOrder: number }
export interface LedgerMethod { id: string; name: string; isRetired: boolean; sortOrder: number }
export interface LedgerActivityOption { id: string; name: string; status: "Open" | "Closed" }
export interface LedgerLookups { settings: LedgerSettings; categories: LedgerCategory[]; methods: LedgerMethod[]; activities: LedgerActivityOption[] }
export interface LedgerCurrency { code: string; name: string; decimals: number }

export interface LedgerActivity {
  id: string; name: string; description?: string; status: "Open" | "Closed"; startDate?: string; endDate?: string;
  yearGroup?: number; communityId?: string; communityName?: string;
  income: number; expense: number; balance: number; entryCount: number; createdAt: string;
}

export interface LedgerEntry {
  id: string; kind: "Normal" | "Opening"; direction: LedgerDirection;
  activityId?: string; categoryId?: string; methodId?: string;
  amount: number; entryDate: string; counterparty?: string; description?: string; reference?: string; proofUrl?: string;
  campaignId?: string; campaignTitle?: string;
  status: "Active" | "Voided"; voidReason?: string; voidedAt?: string; correctsEntryId?: string; replacedByEntryId?: string;
  recordedById: string; recordedByName?: string; recordedAt: string;
  /** What the institution held just after this entry. Only sent when the list is the whole ledger, sorted by date. */
  runningBalance?: number;
}
export interface LedgerTotals { income: number; expense: number; balance: number; count: number }
export interface LedgerEntryPage { items: LedgerEntry[]; nextCursor?: string; hasMore: boolean; totals?: LedgerTotals }

export interface LedgerSummary {
  currencyCode: string; openingBalance: number; openingDate?: string; balance: number; allTimeIncome: number; allTimeExpense: number;
  from: string; to: string; income: number; expense: number;
  months: { month: string; income: number; expense: number }[];
  activities: { activityId: string; name: string; status: string; income: number; expense: number; balance: number; entryCount: number }[];
  categories: { categoryId: string; name: string; direction: LedgerDirection; total: number; entryCount: number }[];
}

/** What the ledger list is narrowed by. Lists are sent as repeated keys. */
export interface LedgerEntryQuery {
  search?: string; direction?: LedgerDirection;
  activityIds?: string[]; categoryIds?: string[]; methodIds?: string[];
  from?: string; to?: string; minAmount?: number; maxAmount?: number;
  proof?: "With" | "Without"; includeVoided?: boolean; recordedBy?: string; linkedToFundraiser?: boolean;
  sort?: "date" | "date_asc" | "amount_desc" | "amount_asc";
}

export interface SaveLedgerEntry {
  direction: LedgerDirection; activityId: string; categoryId: string; methodId?: string;
  amount: number; entryDate: string; counterparty?: string; description?: string; reference?: string; proofUrl?: string;
  campaignId?: string; allowDuplicate?: boolean;
}

const base = "/ledger";

export async function getLedgerCurrencies() {
  const res = await institutionClient.get<ApiResponse<LedgerCurrency[]>>(`${base}/currencies`);
  return res.data.data!;
}
export async function getLedgerLookups() {
  const res = await institutionClient.get<ApiResponse<LedgerLookups>>(`${base}/lookups`);
  return res.data.data!;
}
export async function saveLedgerSettings(body: { currencyCode: string; financialYearStartMonth: number; proofRule: ProofRule; proofThreshold?: number }) {
  const res = await institutionClient.put<ApiResponse<LedgerSettings>>(`${base}/settings`, body);
  return res.data.data!;
}
export async function createLedgerCategory(body: { name: string; direction: LedgerDirection }) {
  const res = await institutionClient.post<ApiResponse<LedgerCategory>>(`${base}/categories`, body);
  return res.data.data!;
}
export async function updateLedgerCategory(id: string, body: { name: string; direction: LedgerDirection; isRetired: boolean }) {
  const res = await institutionClient.put<ApiResponse<LedgerCategory>>(`${base}/categories/${id}`, body);
  return res.data.data!;
}
export async function createLedgerMethod(body: { name: string }) {
  const res = await institutionClient.post<ApiResponse<LedgerMethod>>(`${base}/methods`, body);
  return res.data.data!;
}
export async function updateLedgerMethod(id: string, body: { name: string; isRetired: boolean }) {
  const res = await institutionClient.put<ApiResponse<LedgerMethod>>(`${base}/methods/${id}`, body);
  return res.data.data!;
}

export interface SaveLedgerActivity { name: string; description?: string; startDate?: string; endDate?: string; yearGroup?: number; communityId?: string; status?: "Open" | "Closed" }
export async function getLedgerActivities(status?: "Open" | "Closed") {
  const res = await institutionClient.get<ApiResponse<LedgerActivity[]>>(`${base}/activities`, { params: { status } });
  return res.data.data!;
}
export async function getLedgerActivity(id: string) {
  const res = await institutionClient.get<ApiResponse<LedgerActivity>>(`${base}/activities/${id}`);
  return res.data.data!;
}
export async function createLedgerActivity(body: SaveLedgerActivity) {
  const res = await institutionClient.post<ApiResponse<LedgerActivity>>(`${base}/activities`, body);
  return res.data.data!;
}
export async function updateLedgerActivity(id: string, body: SaveLedgerActivity) {
  const res = await institutionClient.put<ApiResponse<LedgerActivity>>(`${base}/activities/${id}`, body);
  return res.data.data!;
}

export async function getLedgerEntries(query: LedgerEntryQuery, cursor?: string, signal?: AbortSignal, pageSize = 50) {
  const res = await institutionClient.get<ApiResponse<LedgerEntryPage>>(`${base}/entries`, {
    params: {
      search: query.search || undefined, direction: query.direction,
      activityId: query.activityIds?.length ? query.activityIds : undefined,
      categoryId: query.categoryIds?.length ? query.categoryIds : undefined,
      methodId: query.methodIds?.length ? query.methodIds : undefined,
      from: query.from, to: query.to, minAmount: query.minAmount, maxAmount: query.maxAmount,
      proof: query.proof, includeVoided: query.includeVoided || undefined, recordedBy: query.recordedBy,
      linkedToFundraiser: query.linkedToFundraiser, sort: query.sort && query.sort !== "date" ? query.sort : undefined,
      cursor, pageSize,
    },
    // activityId=a&activityId=b rather than activityId[]=a, which is what the API reads.
    paramsSerializer: { indexes: null },
    signal,
  });
  return res.data.data!;
}
export async function getLedgerEntry(id: string) {
  const res = await institutionClient.get<ApiResponse<LedgerEntry>>(`${base}/entries/${id}`);
  return res.data.data!;
}
export async function createLedgerEntry(body: SaveLedgerEntry) {
  const res = await institutionClient.post<ApiResponse<LedgerEntry>>(`${base}/entries`, body);
  return res.data.data!;
}
export async function voidLedgerEntry(id: string, body: { reason: string; replacement?: SaveLedgerEntry }) {
  const res = await institutionClient.post<ApiResponse<LedgerEntry>>(`${base}/entries/${id}/void`, body);
  return res.data.data!;
}
export async function saveLedgerOpeningBalance(body: { amount: number; asOfDate: string; description?: string }) {
  const res = await institutionClient.post<ApiResponse<LedgerEntry>>(`${base}/opening-balance`, body);
  return res.data.data!;
}
export async function getLedgerSummary(from?: string, to?: string, signal?: AbortSignal) {
  const res = await institutionClient.get<ApiResponse<LedgerSummary>>(`${base}/summary`, { params: { from, to }, signal });
  return res.data.data!;
}
export async function reconcileLedger() {
  const res = await institutionClient.post<ApiResponse<{ checked: number; repaired: number }>>(`${base}/reconcile`);
  return res.data.data!;
}

// ── Closing the books ───────────────────────────────────────────────────────

export interface LedgerPeriodEvent { id: string; action: "Close" | "Reopen"; closedThrough?: string; previousClosedThrough?: string; reason?: string; byName?: string; at: string }
export interface LedgerPeriods { closedThrough?: string; history: LedgerPeriodEvent[] }

export async function getLedgerPeriods() {
  const res = await institutionClient.get<ApiResponse<LedgerPeriods>>(`${base}/periods`);
  return res.data.data!;
}
export async function closeLedgerPeriod(body: { throughDate: string; note?: string }) {
  const res = await institutionClient.post<ApiResponse<LedgerPeriods>>(`${base}/periods/close`, body);
  return res.data.data!;
}
export async function reopenLedgerPeriod(body: { reason: string; closedThrough?: string }) {
  const res = await institutionClient.post<ApiResponse<LedgerPeriods>>(`${base}/periods/reopen`, body);
  return res.data.data!;
}

// ── Budgets ─────────────────────────────────────────────────────────────────

export interface LedgerBudgetLine {
  categoryId: string; categoryName: string; direction: LedgerDirection; categoryRetired: boolean;
  planned: number; actual: number; remaining: number; entryCount: number; note?: string;
}
export interface LedgerBudget { activityId: string; lines: LedgerBudgetLine[]; plannedIncome: number; plannedExpense: number; actualIncome: number; actualExpense: number }

export async function getLedgerBudget(activityId: string) {
  const res = await institutionClient.get<ApiResponse<LedgerBudget>>(`${base}/activities/${activityId}/budget`);
  return res.data.data!;
}
export async function saveLedgerBudget(activityId: string, lines: { categoryId: string; planned: number; note?: string }[]) {
  const res = await institutionClient.put<ApiResponse<LedgerBudget>>(`${base}/activities/${activityId}/budget`, { lines });
  return res.data.data!;
}

// ── Saved views ─────────────────────────────────────────────────────────────

/** A named set of the ledger page's filters, shared by the institution's super admins. `query` is the page's own URL query string. */
export interface LedgerSavedView { id: string; name: string; query: string; byName?: string; createdAt: string }

export async function getLedgerViews() {
  const res = await institutionClient.get<ApiResponse<LedgerSavedView[]>>(`${base}/views`);
  return res.data.data!;
}
export async function saveLedgerView(body: { name: string; query: string }) {
  const res = await institutionClient.post<ApiResponse<LedgerSavedView>>(`${base}/views`, body);
  return res.data.data!;
}
export async function updateLedgerView(id: string, body: { name: string; query: string }) {
  const res = await institutionClient.put<ApiResponse<LedgerSavedView>>(`${base}/views/${id}`, body);
  return res.data.data!;
}
export async function deleteLedgerView(id: string) {
  await institutionClient.delete(`${base}/views/${id}`);
}

// ── Export ──────────────────────────────────────────────────────────────────

/**
 * Asks for the ledger as a file. Nothing is built while the page waits: the request queues a background report, which then
 * appears on the Reports page ready to download, like every other report.
 */
export async function requestLedgerExport(format: "xlsx" | "csv", parameters: Record<string, string>) {
  const res = await institutionClient.post<ApiResponse<{ id: string; title: string }>>("/reports/jobs", { reportType: "ledger", format, parameters });
  return res.data.data!;
}
