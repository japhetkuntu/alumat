import { UsersRound, GraduationCap } from "@alumni/ui";
import { useCohortPhrase } from "@/components/member/member-layout";

/** "2020", "2020 & 2021", "2019, 2020 & 3 more" — never lets a long batch list blow out a one-line badge. */
function yearGroupsLabel(years: number[], phrase: { of: (y: number) => string; pluralOf: (ys: string) => string }): string {
  const sorted = [...years].sort((a, b) => a - b);
  if (sorted.length === 1) return phrase.of(sorted[0]);
  if (sorted.length === 2) return phrase.pluralOf(`${sorted[0]} & ${sorted[1]}`);
  const shown = sorted.slice(0, 2).join(", ");
  return phrase.pluralOf(`${shown} & ${sorted.length - 2} more`);
}

/**
 * Shows who a piece of content is actually for — the whole institution, one
 * specific Community, or one or more graduation-year batches — so a merged
 * feed stays legible about its real audience instead of every scoped item
 * reading as "for everyone" just because it has no community.
 */
export function SourceBadge({ communityId, communityName, yearGroups, className }: {
  communityId?: string | null;
  communityName?: string | null;
  yearGroups?: number[] | null;
  className?: string;
}) {
  const phrase = useCohortPhrase();
  if (communityId && communityName) {
    return (
      <span
        className={`inline-flex items-center gap-1 px-2 py-0.5 text-[12px] font-semibold bg-secondary text-secondary-foreground ${className ?? ""}`}
      >
        <UsersRound size={10} />
        {communityName}
      </span>
    );
  }

  if (yearGroups && yearGroups.length > 0) {
    return (
      <span
        className={`inline-flex items-center gap-1 px-2 py-0.5 text-[12px] font-semibold bg-secondary text-secondary-foreground ${className ?? ""}`}
      >
        <GraduationCap size={10} />
        {yearGroupsLabel(yearGroups, phrase)}
      </span>
    );
  }

  // Open to everyone is the normal case, so it needs no label.
  return null;
}
