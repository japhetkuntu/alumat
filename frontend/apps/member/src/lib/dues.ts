import { formatCurrency } from "@alumni/ui";
import type { DuesOptions, DuesPlan } from "@/lib/member-api";
import type { Campaign } from "@/types";

const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

/** "March", or "March to May". Months are always paid oldest first, so a list never has a gap worth naming. */
export function monthSpan(months: number[]): string {
  if (months.length === 0) return "";
  const first = MONTHS[months[0] - 1];
  return months.length === 1 ? first : `${first} to ${MONTHS[months[months.length - 1] - 1]}`;
}

/** Dues that can be paid some other way than the whole year at once. */
export const hasDuesChoice = (c: Campaign) => !!c.isMembershipCampaign && (c.monthlyAmount != null || c.lifetimeAmount != null);

/** "or GH₵10.00 a month, GH₵1,000.00 for life", at the member's own rate. Empty when only the year is offered. */
export function otherDuesPrices(c: Campaign, pensioner: boolean): string {
  const monthly = pensioner ? c.pensionerMonthlyAmount ?? c.monthlyAmount : c.monthlyAmount;
  const lifetime = pensioner ? c.pensionerLifetimeAmount ?? c.lifetimeAmount : c.lifetimeAmount;
  const parts = [monthly != null && `${formatCurrency(monthly)} a month`, lifetime != null && `${formatCurrency(lifetime)} for life`].filter(Boolean);
  return parts.length ? `or ${parts.join(", ")}` : "";
}

/**
 * What someone who has only just registered can pay. They have no account to ask the server with yet, so this follows the server's
 * rule: monthly dues are owed from the month they join.
 */
export function newMemberDuesOptions(c: Campaign, now: Date): DuesOptions {
  const joinedThisYear = c.membershipYear === now.getFullYear();
  const first = c.monthlyAmount == null ? 1 : Math.max(c.monthlyFromMonth ?? 1, joinedThisYear ? now.getMonth() + 1 : 1);
  const unpaidMonths = Array.from({ length: 13 - first }, (_, i) => first + i);
  const byMonth = c.monthlyAmount != null ? c.monthlyAmount * unpaidMonths.length : null;
  return {
    campaignId: c.id, year: c.membershipYear, isLifetime: false, isPaidUp: false, isPaidInFull: false, unpaidMonths,
    monthsDueNow: joinedThisYear ? unpaidMonths.filter((m) => m <= now.getMonth() + 1).length : 0,
    monthlyAmount: c.monthlyAmount,
    yearAmount: byMonth == null || unpaidMonths.length === 12 ? c.amountPerMember : Math.min(c.amountPerMember, byMonth),
    lifetimeAmount: c.lifetimeAmount, isPensionerRate: false,
  };
}

export interface DuesChoice { plan: DuesPlan; months: number; }

/** The plans on offer, in the order they are shown. */
export function duesPlansOffered(o: DuesOptions): DuesPlan[] {
  return [
    ...(o.yearAmount != null ? ["Yearly" as const] : []),
    ...(o.monthlyAmount != null ? ["Monthly" as const] : []),
    ...(o.lifetimeAmount != null ? ["Lifetime" as const] : []),
  ];
}

/** Someone already paying by month starts on what they owe now; everyone else starts on the full year. */
export function startingChoice(o: DuesOptions): DuesChoice {
  const months = Math.max(1, o.monthsDueNow);
  if (o.monthlyAmount != null && o.paidThrough) return { plan: "Monthly", months };
  return { plan: duesPlansOffered(o)[0] ?? "Yearly", months };
}

const monthsPrice = (o: DuesOptions, months: number) => Math.round((o.monthlyAmount ?? 0) * months * 100) / 100;

/** Months that cost as much as settling the year, or more: the server charges the year's price and settles the year. */
export const monthsReachYear = (o: DuesOptions, months: number) => o.yearAmount != null && monthsPrice(o, months) >= o.yearAmount;

export function duesAmount(o: DuesOptions, choice: DuesChoice): number {
  if (choice.plan === "Monthly" && !monthsReachYear(o, choice.months)) return monthsPrice(o, choice.months);
  return (choice.plan === "Lifetime" ? o.lifetimeAmount : o.yearAmount) ?? 0;
}
