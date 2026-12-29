"use client";

import { useState } from "react";
import { Minus, Plus, cn, formatCurrency } from "@alumni/ui";
import type { DuesOptions, DuesPlan } from "@/lib/member-api";
import { duesAmount, duesPlansOffered, monthSpan, monthsReachYear, startingChoice, type DuesChoice } from "@/lib/dues";

/** The member's choice of how to pay, with its price. Starts on the choice that suits them once the options arrive. */
export function useDuesChoice(options: DuesOptions | undefined) {
  const [picked, setPicked] = useState<DuesChoice | null>(null);
  const start = options ? startingChoice(options) : { plan: "Yearly" as DuesPlan, months: 1 };
  // A choice made before a payment went through may no longer be on offer.
  const stillOffered = !!picked && !!options && duesPlansOffered(options).includes(picked.plan);
  const chosen = stillOffered ? picked : start;
  const choice = { ...chosen, months: Math.min(chosen.months, Math.max(1, options?.unpaidMonths.length ?? 1)) };
  return { choice, setChoice: setPicked, amount: options ? duesAmount(options, choice) : 0 };
}

export function DuesPlanPicker({ options: o, choice, onChange }: { options: DuesOptions; choice: DuesChoice; onChange: (c: DuesChoice) => void }) {
  const plans = duesPlansOffered(o);
  if (plans.length < 2 && plans[0] !== "Lifetime") return null;
  const partOfYear = o.unpaidMonths.length < 12;
  const most = o.unpaidMonths.length;
  const settlesYear = monthsReachYear(o, choice.months);
  // Worth saying only when it saves them something: the last few months at their own price are just those months.
  const cheaper = settlesYear && ((o.monthlyAmount ?? 0) * choice.months > (o.yearAmount ?? 0) || choice.months < most);

  const about: Record<DuesPlan, { title: string; price: string; note: string }> = {
    Yearly: {
      title: partOfYear ? "Rest of the year" : "Full year",
      price: formatCurrency(o.yearAmount ?? 0),
      note: partOfYear ? `Covers ${monthSpan(o.unpaidMonths)}${o.year ? ` ${o.year}` : ""}.` : `Covers all of ${o.year ?? "the year"}.`,
    },
    Monthly: { title: "By month", price: `${formatCurrency(o.monthlyAmount ?? 0)} a month`, note: "Pay one month or several. You renew when they run out." },
    Lifetime: { title: "Once for life", price: formatCurrency(o.lifetimeAmount ?? 0), note: "Settles every year of dues. You never pay again." },
  };

  return (
    <fieldset className="min-w-0">
      <legend className="mb-2 text-[13px] font-semibold text-foreground">How would you like to pay?</legend>
      <div className="divide-y divide-border overflow-hidden rounded-xl border border-border">
        {plans.map((plan) => {
          const selected = choice.plan === plan;
          return (
            <div key={plan} className={cn("transition-colors", selected && "bg-secondary")}>
              <label className="flex cursor-pointer items-start gap-3 px-4 py-3.5">
                <input
                  type="radio" name="dues-plan" value={plan} checked={selected}
                  onChange={() => onChange({ ...choice, plan })}
                  className="mt-0.5 h-[18px] w-[18px] shrink-0 accent-[var(--primary)]"
                />
                <span className="min-w-0 flex-1">
                  <span className="flex flex-wrap items-baseline justify-between gap-x-3">
                    <span className="text-[14.5px] font-semibold text-foreground">{about[plan].title}</span>
                    <span className="text-[14px] font-semibold tabular-nums text-foreground">{about[plan].price}</span>
                  </span>
                  <span className="mt-0.5 block text-[12.5px] text-muted-foreground text-pretty">{about[plan].note}</span>
                </span>
              </label>
              {plan === "Monthly" && selected && (
                <div className="flex flex-wrap items-center justify-between gap-3 px-4 pb-4 pl-[46px]">
                  <div className="flex items-center border border-border bg-background" role="group" aria-label="Number of months">
                    <button type="button" aria-label="One month fewer" disabled={choice.months <= 1} onClick={() => onChange({ ...choice, months: choice.months - 1 })} className="flex h-11 w-11 items-center justify-center disabled:opacity-35"><Minus size={16} /></button>
                    <span className="min-w-[5.5rem] text-center text-[14px] font-semibold tabular-nums" aria-live="polite">{choice.months} {choice.months === 1 ? "month" : "months"}</span>
                    <button type="button" aria-label="One month more" disabled={choice.months >= most || settlesYear} onClick={() => onChange({ ...choice, months: choice.months + 1 })} className="flex h-11 w-11 items-center justify-center disabled:opacity-35"><Plus size={16} /></button>
                  </div>
                  <p className="text-[13px] text-muted-foreground">{cheaper ? `Settles ${monthSpan(o.unpaidMonths)} at the year's price` : monthSpan(o.unpaidMonths.slice(0, choice.months))}</p>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </fieldset>
  );
}

/** Where the member stands on these dues, in one or two lines. Nothing is shown to someone who simply hasn't paid yet. */
export function duesStandingText(o: DuesOptions): { good: boolean; title: string; note?: string } | null {
  if (o.isLifetime) return { good: true, title: "Your dues are paid for life", note: "There is nothing more to pay, this year or any other." };
  if (o.isPaidInFull) return { good: true, title: `Your ${o.year ?? ""} dues are paid. Thank you!`.replace("  ", " ") };
  if (o.monthlyAmount == null) return null;
  const owed = o.unpaidMonths.slice(0, o.monthsDueNow);
  if (o.isPaidUp && o.paidThrough) return { good: true, title: "You are paid up", note: `Your next payment is for ${monthSpan(o.unpaidMonths.slice(0, 1))}.` };
  if (o.paidThrough && owed.length > 0) return { good: false, title: `Dues for ${monthSpan(owed)} are due` };
  return null;
}
