"use client";

import { CheckOption, FormSelect, Input, Label, formatCurrency } from "@alumni/ui";
import type { Campaign } from "@/types";

export const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

export interface DuesPrices {
  monthly: boolean;
  monthlyAmount: string;
  pensionerMonthlyAmount: string;
  monthlyFromMonth: string;
  lifetime: boolean;
  lifetimeAmount: string;
  pensionerLifetimeAmount: string;
}

export const NO_EXTRA_PRICES: DuesPrices = {
  monthly: false, monthlyAmount: "", pensionerMonthlyAmount: "", monthlyFromMonth: "1",
  lifetime: false, lifetimeAmount: "", pensionerLifetimeAmount: "",
};

export function duesPricesOf(c: Campaign): DuesPrices {
  return {
    monthly: c.monthlyAmount != null,
    monthlyAmount: String(c.monthlyAmount ?? ""),
    pensionerMonthlyAmount: String(c.pensionerMonthlyAmount ?? ""),
    monthlyFromMonth: String(c.monthlyFromMonth ?? 1),
    lifetime: c.lifetimeAmount != null,
    lifetimeAmount: String(c.lifetimeAmount ?? ""),
    pensionerLifetimeAmount: String(c.pensionerLifetimeAmount ?? ""),
  };
}

const amount = (on: boolean, value: string) => (on && value ? Number(value) : undefined);

/** The request fields. One left out takes that price away. */
export function duesPricesBody(p: DuesPrices) {
  return {
    monthlyAmount: amount(p.monthly, p.monthlyAmount),
    pensionerMonthlyAmount: amount(p.monthly, p.pensionerMonthlyAmount),
    monthlyFromMonth: p.monthly ? Number(p.monthlyFromMonth) : undefined,
    lifetimeAmount: amount(p.lifetime, p.lifetimeAmount),
    pensionerLifetimeAmount: amount(p.lifetime, p.pensionerLifetimeAmount),
  };
}

/** The monthly and lifetime prices members can choose besides the full year. */
export function DuesPricesFields({ idPrefix, value, onChange }: { idPrefix: string; value: DuesPrices; onChange: (v: DuesPrices) => void }) {
  const set = (patch: Partial<DuesPrices>) => onChange({ ...value, ...patch });
  const twelveMonths = Number(value.monthlyAmount) * 12;

  return (
    <div className="space-y-4">
      <CheckOption
        id={`${idPrefix}-monthly`}
        checked={value.monthly}
        onChange={(monthly) => set({ monthly })}
        label="Members can pay monthly"
        hint="They renew each month, pay several months at once, or pay off the rest of the year."
      />
      {value.monthly && (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor={`${idPrefix}-monthly-amount`}>Employed, per month (GHS)</Label>
            <Input id={`${idPrefix}-monthly-amount`} type="number" min={0.01} step="0.01" placeholder="e.g. 10" value={value.monthlyAmount} onChange={(e) => set({ monthlyAmount: e.target.value })} required />
            {twelveMonths > 0 && <p className="text-[12px] text-muted-foreground tabular-nums">12 months come to {formatCurrency(twelveMonths)}.</p>}
          </div>
          <div className="space-y-2">
            <Label htmlFor={`${idPrefix}-monthly-pensioner`}>Pensioners, per month (GHS)</Label>
            <Input id={`${idPrefix}-monthly-pensioner`} type="number" min={0.01} step="0.01" placeholder="Same as employed" value={value.pensionerMonthlyAmount} onChange={(e) => set({ pensionerMonthlyAmount: e.target.value })} />
          </div>
          <div className="space-y-2">
            <Label>First month owed</Label>
            <FormSelect value={value.monthlyFromMonth} onValueChange={(monthlyFromMonth) => set({ monthlyFromMonth })} options={MONTHS.map((m, i) => ({ value: String(i + 1), label: m }))} />
            <p className="text-[12px] text-muted-foreground">Anyone who joins later in the year owes from the month they join.</p>
          </div>
        </div>
      )}

      <CheckOption
        id={`${idPrefix}-lifetime`}
        checked={value.lifetime}
        onChange={(lifetime) => set({ lifetime })}
        label="Members can pay once for life"
        hint="One payment settles every year of dues, past and future."
      />
      {value.lifetime && (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor={`${idPrefix}-lifetime-amount`}>Employed, for life (GHS)</Label>
            <Input id={`${idPrefix}-lifetime-amount`} type="number" min={0.01} step="0.01" placeholder="e.g. 2000" value={value.lifetimeAmount} onChange={(e) => set({ lifetimeAmount: e.target.value })} required />
          </div>
          <div className="space-y-2">
            <Label htmlFor={`${idPrefix}-lifetime-pensioner`}>Pensioners, for life (GHS)</Label>
            <Input id={`${idPrefix}-lifetime-pensioner`} type="number" min={0.01} step="0.01" placeholder="Same as employed" value={value.pensionerLifetimeAmount} onChange={(e) => set({ pensionerLifetimeAmount: e.target.value })} />
          </div>
        </div>
      )}
    </div>
  );
}
