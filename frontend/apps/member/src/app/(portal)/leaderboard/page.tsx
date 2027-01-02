"use client";

import { EmptyState, LoadingState } from "@/components/member/states";
import { useQuery } from "@tanstack/react-query";
import { Badge, LoadError, Medal, PageHeader, Trophy, cn, formatCurrency } from "@alumni/ui";
import { getLeaderboard } from "@/lib/member-api";
import { climbTip, ordinal } from "@/lib/leaderboard";
import { useAuth } from "@/hooks/use-auth";
import { useCohortLabels } from "@/components/member/member-layout";
import type { YearGroupLeaderboardEntry } from "@/types";

/** A year group's giving, or a dash where so few have given that the total would be one person's. */
function given(total: number | null) {
  return total == null ? "—" : formatCurrency(total);
}

function percent(entry: YearGroupLeaderboardEntry) {
  return `${Math.round(entry.membershipRate)}%`;
}

function paidOf(entry: YearGroupLeaderboardEntry) {
  return `${entry.membershipPaidCount} of ${entry.totalMembers} paid dues`;
}

/** The member's own year group. Mixed into the card colour, since a see-through tint turns grey on the page background. */
const YOURS_TINT = "color-mix(in srgb, var(--primary) 7%, var(--card))";

interface PlaceProps {
  entry: YearGroupLeaderboardEntry;
  place: number;
  name: string;
  /** "Your year group", on the member's own one only. */
  yours?: string;
}

/** One of the top three. First is in the institution's colour, and the widest. */
function TopCard({ entry, place, name, yours }: PlaceProps) {
  const first = place === 1;
  const Icon = first ? Trophy : Medal;
  const quiet = first ? "opacity-85" : "text-muted-foreground";

  return (
    <li
      className={cn(
        "flex min-w-0 flex-col border p-4 sm:p-5",
        first
          ? "col-span-2 border-primary bg-primary text-primary-foreground sm:col-span-1"
          : "border-border bg-card text-foreground",
        !first && yours && "border-primary/40",
      )}
      style={!first && yours ? { background: YOURS_TINT } : undefined}
    >
      <div className="flex items-center gap-2">
        <Icon
          size={first ? 22 : 18}
          aria-hidden
          style={first ? undefined : { color: place === 2 ? "#64748b" : "#92400e" }}
        />
        <span className="text-[14px] font-semibold">{ordinal(place)}</span>
      </div>

      <h2
        className={cn("mt-3 break-words font-bold leading-snug", first ? "text-[18px]" : "text-[15px]")}
        style={{ marginBottom: 0, color: "inherit" }}
      >
        {name}
      </h2>
      {yours && (
        <p className={cn("text-[12.5px] font-semibold", !first && "text-primary")}>{yours}</p>
      )}

      <p className={cn("mt-2 font-bold tabular-nums", first ? "text-[40px]" : "text-[28px]")} style={{ lineHeight: 1.1 }}>
        {percent(entry)}
      </p>
      <p className={cn("mt-1 text-[12.5px]", quiet)}>{paidOf(entry)}</p>

      <dl
        className="mt-3 flex flex-wrap gap-x-6 gap-y-2 border-t pt-3 text-[12.5px]"
        style={{ borderColor: first ? "color-mix(in srgb, currentColor 35%, transparent)" : "var(--border)" }}
      >
        <div>
          <dt className={quiet}>Contributed</dt>
          <dd className="text-[14px] font-semibold tabular-nums">{given(entry.totalContributed)}</dd>
        </div>
        <div>
          <dt className={quiet}>RSVPs</dt>
          <dd className="text-[14px] font-semibold tabular-nums">{entry.eventAttendanceCount}</dd>
        </div>
      </dl>
    </li>
  );
}

/** Fourth place and below. */
function StandingRow({ entry, place, name, yours }: PlaceProps) {
  return (
    <li className="flex items-center gap-3 p-4 sm:gap-4 sm:px-5" style={yours ? { background: YOURS_TINT } : undefined}>
      <span className="w-9 shrink-0 text-[15px] font-bold tabular-nums text-muted-foreground">{ordinal(place)}</span>

      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
          <span className="text-[15px] font-semibold text-foreground">{name}</span>
          {yours && <Badge variant="info" className="text-[12px] font-semibold">{yours}</Badge>}
        </div>
        <p className="mt-0.5 text-[12.5px] text-muted-foreground">{paidOf(entry)}</p>
        <p className="flex flex-wrap gap-x-3 text-[12.5px] text-muted-foreground sm:hidden">
          {entry.totalContributed != null && <span>{given(entry.totalContributed)} given</span>}
          <span>{entry.eventAttendanceCount} {entry.eventAttendanceCount === 1 ? "RSVP" : "RSVPs"}</span>
        </p>
      </div>

      <div className="hidden w-32 shrink-0 text-right sm:block">
        <p className="text-[14px] font-semibold tabular-nums text-foreground">{given(entry.totalContributed)}</p>
        <p className="text-[12px] text-muted-foreground">Contributed</p>
      </div>
      <div className="hidden w-16 shrink-0 text-right sm:block">
        <p className="text-[14px] font-semibold tabular-nums text-foreground">{entry.eventAttendanceCount}</p>
        <p className="text-[12px] text-muted-foreground">RSVPs</p>
      </div>
      <div className="shrink-0 text-right sm:w-16">
        <p className="text-[17px] font-bold tabular-nums text-foreground">{percent(entry)}</p>
        <p className="hidden text-[12px] text-muted-foreground sm:block">Paid dues</p>
      </div>
    </li>
  );
}

export default function LeaderboardPage() {
  const { user } = useAuth();
  const label = useCohortLabels();
  const one = label.singular.toLowerCase();

  const { data: entries, isLoading, isError, refetch } = useQuery({
    queryKey: ["m-leaderboard"],
    queryFn:  getLeaderboard,
  });

  const nameOf = (entry: YearGroupLeaderboardEntry) => `${label.singular} ${entry.yearGroup}`;
  const placeProps = (entry: YearGroupLeaderboardEntry, index: number): PlaceProps => ({
    entry,
    place: index + 1,
    name: nameOf(entry),
    yours: user?.graduationYear === entry.yearGroup ? `Your ${one}` : undefined,
  });

  const mine = entries?.findIndex((e) => e.yearGroup === user?.graduationYear) ?? -1;
  const tip = entries && mine >= 0 ? climbTip(entries, mine, nameOf(entries[mine])) : null;
  const rest = entries?.slice(3) ?? [];

  return (
    <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto flex flex-col gap-5 sm:gap-6">

      <PageHeader
        title={`${label.singular} leaderboard`}
        description="Ranked by the share of members who have paid this year's dues. If two are level, the one that has given more goes first. Event RSVPs are shown, but don't affect the ranking."
      />

      {isLoading ? (<LoadingState kind="ranks" />) : isError || !entries ? (
        <LoadError onRetry={() => refetch()} />
      ) : !entries.length ? (
        <EmptyState
          scene="leaderboard" steps={["Pay this year's dues", "Ask others in your group to pay theirs", "Your group climbs as more of you pay"]}
          title={`No ${label.plural.toLowerCase()} to rank yet`}
          description={`Only members who gave a graduation year are counted. Rankings appear once there are some.`}
        />
      ) : (
        <>
          {mine >= 0 && (
            <div
              role="group"
              aria-label={`Your ${one}`}
              className="flex items-center gap-4 border border-primary/30 p-4 sm:px-5"
              style={{ background: YOURS_TINT }}
            >
              <p className="shrink-0 text-foreground">
                <span className="text-[24px] font-bold tabular-nums">{ordinal(mine + 1)}</span>
                <span className="text-[14px] text-muted-foreground"> of {entries.length}</span>
              </p>
              <div className="min-w-0 flex-1">
                <p className="text-[14px] font-semibold text-foreground">Your {one}: {entries[mine].yearGroup}</p>
                <p className="text-[13.5px] text-muted-foreground">{tip ?? paidOf(entries[mine])}</p>
              </div>
            </div>
          )}

          <ol
            className={cn(
              "m-0 grid list-none grid-cols-2 gap-3 p-0 sm:gap-4",
              entries.length === 2 && "sm:grid-cols-[1.4fr_1fr]",
              entries.length >= 3 && "sm:grid-cols-[1.4fr_1fr_1fr]",
            )}
          >
            {entries.slice(0, 3).map((entry, i) => <TopCard key={entry.yearGroup} {...placeProps(entry, i)} />)}
          </ol>

          {rest.length > 0 && (
            <ol start={4} className="card m-0 list-none divide-y divide-border p-0">
              {rest.map((entry, i) => <StandingRow key={entry.yearGroup} {...placeProps(entry, i + 3)} />)}
            </ol>
          )}

          <p className="text-[12.5px] text-muted-foreground">
            A {one}&apos;s total giving shows once at least three of its members have given, so no one&apos;s own giving is on show.
          </p>
        </>
      )}
    </div>
  );
}
