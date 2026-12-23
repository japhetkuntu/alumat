"use client";

import { useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { toast } from "sonner";
import { Button, ChoiceOption, FormSelect, Input, Label, SearchableSelect, Skeleton } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { getLedgerCurrencies, saveLedgerOpeningBalance, saveLedgerSettings, type ProofRule } from "@/lib/ledger-api";
import { decimalPlaces, formatMoney, isoDate, monthName, parseAmount } from "@/lib/ledger-format";
import { FinanceGuide } from "./guide";

const STEPS = ["Currency", "Rules", "Opening balance"] as const;

/**
 * First use of the ledger. Three short steps, because the currency is fixed once the first entry exists and so is worth choosing on
 * purpose, and because most groups already hold some money, which the opening balance records without back-entering their history.
 */
export function SetupWizard({ onDone }: { onDone: () => void }) {
  const [started, setStarted] = useState(false);
  const [step, setStep] = useState(0);
  const [currency, setCurrency] = useState("GHS");
  const [fyStart, setFyStart] = useState(1);
  const [proofRule, setProofRule] = useState<ProofRule>("ExpensesAlways");
  const [threshold, setThreshold] = useState("");
  const [opening, setOpening] = useState("");
  const [openingDate, setOpeningDate] = useState(isoDate(new Date()));
  const [error, setError] = useState<string | null>(null);

  const { data: currencies, isLoading } = useQuery({ queryKey: ["ledger", "currencies"], queryFn: getLedgerCurrencies, staleTime: Infinity });
  const chosen = currencies?.find((c) => c.code === currency);
  const options = useMemo(() => (currencies ?? []).map((c) => ({ value: c.code, label: `${c.code}  ·  ${c.name}` })), [currencies]);
  const decimals = chosen?.decimals ?? 2;

  const thresholdValue = parseAmount(threshold);
  const openingValue = opening.trim() === "" ? null : parseAmount(opening.replace(/^-/, ""));
  const openingNegative = opening.trim().startsWith("-");
  const rulesOk = proofRule !== "ExpensesAboveThreshold" || (thresholdValue !== null && thresholdValue > 0 && decimalPlaces(threshold) <= decimals);
  const openingOk = opening.trim() === "" || (openingValue !== null && openingValue > 0 && decimalPlaces(opening) <= decimals && openingDate !== "");

  const finish = useMutation({
    mutationFn: async () => {
      await saveLedgerSettings({ currencyCode: currency, financialYearStartMonth: fyStart, proofRule, proofThreshold: proofRule === "ExpensesAboveThreshold" ? thresholdValue ?? undefined : undefined });
      if (opening.trim() !== "" && openingValue) {
        try { await saveLedgerOpeningBalance({ amount: openingNegative ? -openingValue : openingValue, asOfDate: openingDate }); }
        catch (e) { toast.error(`The ledger is ready, but the opening balance wasn't saved: ${handleApiError(e)}. You can add it in Settings.`); }
      }
    },
    onSuccess: () => { toast.success("The ledger is ready"); onDone(); },
    onError: (e) => setError(handleApiError(e)),
  });

  const start = () => { setStarted(true); window.scrollTo({ top: 0 }); document.querySelector("main")?.scrollTo({ top: 0 }); };

  if (!started) {
    return (
      <div className="mx-auto max-w-[860px] space-y-8 p-4 sm:p-10">
        <FinanceGuide actions={<Button onClick={start}>Set up the books</Button>} />
        <section className="border-t border-border pt-7">
          <h2 className="text-[18px] font-bold sm:text-[20px]">Before you start</h2>
          <p className="mt-1.5 text-[14px] text-muted-foreground">Setup takes three short steps. Have these ready.</p>
          <ol className="mt-4 grid gap-px border border-border bg-border sm:grid-cols-3">
            {[
              ["1. Your currency", "The one you keep accounts in. It can't change after the first entry."],
              ["2. Your rules", "The month your financial year starts, and when a receipt is required."],
              ["3. What you hold today", "Cash, mobile money and bank together. You can skip this and add it later."],
            ].map(([title, body]) => (
              <li key={title} className="bg-card p-4"><p className="text-[14px] font-bold">{title}</p><p className="mt-1 text-[13px] leading-relaxed text-muted-foreground">{body}</p></li>
            ))}
          </ol>
          <Button className="mt-5" onClick={start}>Set up the books</Button>
        </section>
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-[620px] space-y-6 p-4 sm:p-10">
      <div>
        <p className="text-[12.5px] font-semibold text-muted-foreground">Step {step + 1} of {STEPS.length}: {STEPS[step]}</p>
        <h1 className="mt-1 text-[22px] font-bold leading-tight sm:text-[26px]">
          {step === 0 ? "Set up your institution's books" : step === 1 ? "How should it work for you?" : "What do you already hold?"}
        </h1>
        <p className="mt-2 text-[14px] leading-relaxed text-muted-foreground">
          {step === 0 && "Choose the currency your institution keeps its accounts in. Every amount is recorded in it, so it can't be changed once the first entry is made."}
          {step === 1 && "These can be changed later in Settings."}
          {step === 2 && "If your institution already has money from before today, record it here once instead of entering your history. You can skip this and add it later."}
        </p>
      </div>

      <div className="border border-border bg-card p-4 sm:p-6">
        {step === 0 && (
          <div className="space-y-3">
            <Label htmlFor="ledger-currency">Currency</Label>
            {isLoading ? <Skeleton className="h-11 w-full" /> : (
              <SearchableSelect id="ledger-currency" value={currency} onValueChange={setCurrency} options={options} placeholder="Choose a currency" searchPlaceholder="Search by code or name" />
            )}
            {chosen && (
              <p className="text-[13px] text-muted-foreground">
                An amount will look like <span className="font-semibold tabular-nums text-foreground">{formatMoney(1234.5, chosen.code, chosen.decimals)}</span>
                {chosen.decimals === 0 ? ", with no decimals." : `, with ${chosen.decimals} decimal places.`}
              </p>
            )}
          </div>
        )}

        {step === 1 && (
          <div className="space-y-6">
            <div className="space-y-2">
              <Label htmlFor="ledger-fy">Your financial year starts in</Label>
              <FormSelect id="ledger-fy" fullWidth value={String(fyStart)} onValueChange={(v) => setFyStart(Number(v))}
                options={Array.from({ length: 12 }, (_, i) => ({ value: String(i + 1), label: monthName(i + 1) }))} />
              <p className="text-[13px] text-muted-foreground">It sets what &ldquo;this financial year&rdquo; means when you filter and report.</p>
            </div>
            <fieldset className="space-y-2">
              <legend className="mb-1 text-[13px] font-semibold">When is a receipt required?</legend>
              <ChoiceOption id="proof-always" name="proof" checked={proofRule === "ExpensesAlways"} onChange={() => setProofRule("ExpensesAlways")} label="For every expense" hint="Nothing is spent without something to show for it. Recommended." />
              <ChoiceOption id="proof-above" name="proof" checked={proofRule === "ExpensesAboveThreshold"} onChange={() => setProofRule("ExpensesAboveThreshold")} label="Only for larger expenses" hint="Small everyday costs can be recorded without a receipt." />
              <ChoiceOption id="proof-never" name="proof" checked={proofRule === "Never"} onChange={() => setProofRule("Never")} label="Never required" hint="Receipts can still be attached." />
            </fieldset>
            {proofRule === "ExpensesAboveThreshold" && (
              <div className="space-y-2">
                <Label htmlFor="proof-threshold">Require a receipt from</Label>
                <div className="relative">
                  <span className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[13px] font-semibold text-muted-foreground">{currency}</span>
                  <Input id="proof-threshold" className="pl-14 tabular-nums" inputMode="decimal" value={threshold} onChange={(e) => setThreshold(e.target.value)} placeholder="200" error={threshold !== "" && !rulesOk} />
                </div>
              </div>
            )}
          </div>
        )}

        {step === 2 && (
          <div className="space-y-5">
            <div className="grid gap-4 sm:grid-cols-2">
              <div className="space-y-2">
                <Label htmlFor="opening-amount">Amount held</Label>
                <div className="relative">
                  <span className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[13px] font-semibold text-muted-foreground">{currency}</span>
                  <Input id="opening-amount" className="pl-14 tabular-nums" inputMode="decimal" value={opening} onChange={(e) => setOpening(e.target.value)} placeholder="0.00" error={opening !== "" && !openingOk} />
                </div>
              </div>
              <div className="space-y-2">
                <Label htmlFor="opening-date">As of</Label>
                <Input id="opening-date" type="date" max={isoDate(new Date())} value={openingDate} onChange={(e) => setOpeningDate(e.target.value)} />
              </div>
            </div>
            <p className="text-[13px] text-muted-foreground">Enter a minus sign first if the institution owed more than it held.</p>
          </div>
        )}
      </div>

      {error && <p role="alert" className="border border-destructive/40 bg-destructive/5 px-3 py-2 text-[13px] text-destructive">{error}</p>}

      <div className="flex flex-wrap items-center justify-between gap-3">
        <Button variant="outline" onClick={() => { setError(null); if (step > 0) setStep(step - 1); else setStarted(false); }} disabled={finish.isPending}>Back</Button>
        {step < STEPS.length - 1 ? (
          <Button onClick={() => setStep(step + 1)} disabled={!chosen || (step === 1 && !rulesOk)}>Continue</Button>
        ) : (
          <div className="flex items-center gap-2">
            {opening.trim() !== "" && <Button variant="ghost" onClick={() => setOpening("")} disabled={finish.isPending}>Skip this</Button>}
            <Button onClick={() => { setError(null); finish.mutate(); }} disabled={finish.isPending || !openingOk}>{finish.isPending ? "Setting up" : "Finish setup"}</Button>
          </div>
        )}
      </div>
    </div>
  );
}
