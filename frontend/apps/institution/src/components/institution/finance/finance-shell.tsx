"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { createContext, useCallback, useContext, useMemo, useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { cn, Dialog, DialogContent, DialogTitle, HelpCircle, LoadError, Lock, Skeleton } from "@alumni/ui";
import { useAuth } from "@/hooks/use-auth";
import { getLedgerLookups, type LedgerActivityOption, type LedgerCategory, type LedgerLookups, type LedgerMethod } from "@/lib/ledger-api";
import { formatDay, formatMoney, formatSigned } from "@/lib/ledger-format";
import { FinanceGuide } from "./guide";
import { SetupWizard } from "./setup-wizard";

export interface LedgerContextValue {
  lookups: LedgerLookups;
  currency: string;
  decimals: number;
  fyStartMonth: number;
  money: (amount: number) => string;
  signed: (amount: number) => string;
  categoryById: Map<string, LedgerCategory>;
  methodById: Map<string, LedgerMethod>;
  activityById: Map<string, LedgerActivityOption>;
  /** Re-reads settings, categories, methods and activities after any of them changed. */
  refreshLookups: () => Promise<unknown>;
}

const LedgerContext = createContext<LedgerContextValue | null>(null);

export function useLedger(): LedgerContextValue {
  const ctx = useContext(LedgerContext);
  if (!ctx) throw new Error("useLedger must be used inside the Finance section");
  return ctx;
}

const TABS = [
  { href: "/finance", label: "Overview", exact: true },
  { href: "/finance/ledger", label: "Ledger" },
  { href: "/finance/activities", label: "Activities" },
  { href: "/finance/settings", label: "Settings" },
];

/**
 * Everything under /finance: only super admins get in, the first visit goes through setup (the currency is chosen once), and every page then
 * shares one small lookups request (settings, categories, methods, activities) instead of each fetching its own.
 */
export function FinanceShell({ children }: { children: React.ReactNode }) {
  const { user } = useAuth();
  const pathname = usePathname();
  const qc = useQueryClient();
  const [guideOpen, setGuideOpen] = useState(false);
  const { data, isLoading, isError, refetch } = useQuery({ queryKey: ["ledger", "lookups"], queryFn: getLedgerLookups, staleTime: 60_000, enabled: user?.role === "SuperAdmin" });

  const refreshLookups = useCallback(() => qc.invalidateQueries({ queryKey: ["ledger", "lookups"] }), [qc]);

  const value = useMemo<LedgerContextValue | null>(() => {
    if (!data?.settings.isSetUp || !data.settings.currencyCode) return null;
    const currency = data.settings.currencyCode; const decimals = data.settings.currencyDecimals;
    return {
      lookups: data, currency, decimals, fyStartMonth: data.settings.financialYearStartMonth,
      money: (n) => formatMoney(n, currency, decimals), signed: (n) => formatSigned(n, currency, decimals),
      categoryById: new Map(data.categories.map((c) => [c.id, c])),
      methodById: new Map(data.methods.map((m) => [m.id, m])),
      activityById: new Map(data.activities.map((a) => [a.id, a])),
      refreshLookups,
    };
  }, [data, refreshLookups]);

  if (user && user.role !== "SuperAdmin") {
    return (
      <div className="mx-auto max-w-[640px] p-6 sm:p-10">
        <h1 className="text-[20px] font-bold">Finance is for super admins</h1>
        <p className="mt-2 text-[14px] text-muted-foreground">The institution&apos;s books are kept by its super admins. Ask one of them if you need a figure.</p>
      </div>
    );
  }

  if (isLoading || !user) {
    return (
      <div className="mx-auto max-w-[1100px] space-y-5 p-4 sm:p-[26px]" aria-busy="true">
        <Skeleton className="h-8 w-40" />
        <Skeleton className="h-10 w-full max-w-md" />
        <div className="grid gap-3 sm:grid-cols-3"><Skeleton className="h-24" /><Skeleton className="h-24" /><Skeleton className="h-24" /></div>
        <Skeleton className="h-64 w-full" />
      </div>
    );
  }
  if (isError || !data) return <div className="mx-auto max-w-[1100px] p-4 sm:p-[26px]"><LoadError onRetry={() => refetch()} /></div>;
  if (!value) return <SetupWizard onDone={() => { void refreshLookups(); }} />;

  return (
    <LedgerContext.Provider value={value}>
      <div className="border-b border-border bg-background">
        <div className="mx-auto flex max-w-[1100px] items-end justify-between gap-4 px-4 pt-4 sm:px-[26px] sm:pt-5">
          <nav aria-label="Finance" className="-mb-px flex gap-1 overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
            {TABS.map((t) => {
              const active = t.exact ? pathname === t.href : pathname === t.href || pathname.startsWith(t.href + "/");
              return (
                <Link key={t.href} href={t.href} aria-current={active ? "page" : undefined}
                  className={cn("shrink-0 border-b-2 px-3 pb-2.5 pt-1 text-[13.5px] font-semibold transition-colors sm:px-4",
                    active ? "border-primary text-foreground" : "border-transparent text-muted-foreground hover:text-foreground")}>
                  {t.label}
                </Link>
              );
            })}
          </nav>
          <div className="flex shrink-0 items-center gap-4 pb-2.5 text-[12.5px] text-muted-foreground">
            <p className="hidden sm:block">Kept in {value.lookups.settings.currencyCode}</p>
            <button type="button" onClick={() => setGuideOpen(true)} className="flex items-center gap-1.5 font-semibold text-primary underline-offset-2 hover:underline">
              <HelpCircle size={14} aria-hidden="true" /><span className="sr-only sm:not-sr-only">How Finance works</span>
            </button>
          </div>
        </div>
      </div>
      {value.lookups.settings.closedThrough && (
        <div className="border-b border-border bg-muted/40">
          <p className="mx-auto flex max-w-[1100px] flex-wrap items-center gap-x-2 gap-y-0.5 px-4 py-2 text-[12.5px] text-muted-foreground sm:px-[26px]">
            <Lock size={12} aria-hidden="true" />
            <span>Books closed through <span className="font-semibold text-foreground">{formatDay(value.lookups.settings.closedThrough)}</span>. Nothing on or before that day can be added or changed.</span>
            <Link href="/finance/settings#closing" className="font-semibold text-primary underline-offset-2 hover:underline">Manage</Link>
          </p>
        </div>
      )}
      {children}
      <Dialog open={guideOpen} onOpenChange={setGuideOpen}>
        <DialogContent className="max-h-[90dvh] overflow-y-auto p-4 sm:max-w-[860px] sm:p-7">
          <DialogTitle className="sr-only">How Finance works</DialogTitle>
          <FinanceGuide headingLevel="h2" />
        </DialogContent>
      </Dialog>
    </LedgerContext.Provider>
  );
}
