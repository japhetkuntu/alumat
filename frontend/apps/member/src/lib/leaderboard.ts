import type { YearGroupLeaderboardEntry } from "@/types";

/** 1st, 2nd, 3rd, 4th, 11th, 21st. */
export function ordinal(n: number) {
  const teen = n % 100 >= 11 && n % 100 <= 13;
  const suffix = teen ? "th" : (["th", "st", "nd", "rd"][n % 10] ?? "th");
  return `${n}${suffix}`;
}

/**
 * What it would take for the year group at `index` to move up, in a sentence, or null when there is nothing honest to
 * say: no dues paid anywhere yet, or paying dues alone would not do it. The mobile app's climbNudge says the same.
 */
export function climbTip(entries: YearGroupLeaderboardEntry[], index: number, name: string): string | null {
  if (entries.every((e) => e.membershipPaidCount === 0)) return null;
  if (index === 0) return entries.length > 1 ? `${name} is in the lead. Keep it there.` : null;

  const mine = entries[index];
  const above = entries[index - 1];
  for (let more = 1; more <= mine.totalMembers - mine.membershipPaidCount; more++) {
    // To one decimal place, as the server ranks. A tie is settled by giving, so only a clear pass counts.
    const rate = Math.round(((mine.membershipPaidCount + more) / mine.totalMembers) * 1000) / 10;
    if (rate <= above.membershipRate) continue;
    const ahead = entries.filter((e) => e !== mine && e.membershipRate >= rate).length;
    const who = more === 1 ? "1 more member pays their" : `${more} more members pay their`;
    return `If ${who} dues, ${name} moves up to ${ordinal(ahead + 1)}.`;
  }
  return null;
}
