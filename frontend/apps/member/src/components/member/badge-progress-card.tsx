"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@alumni/ui";
import { BADGES } from "@/lib/badges";
import { getBadgeProgress } from "@/lib/member-api";
import { useFeatures } from "@/components/member/member-layout";

const SHOWN = 4;

/** The badges closest to being earned, so there is always a next one in sight. */
export function BadgeProgressCard({ earned }: { earned: string[] }) {
  const features = useFeatures();
  const { data } = useQuery({ queryKey: ["m-badge-progress"], queryFn: getBadgeProgress, retry: false });

  const offered = (data ?? []).filter((p) => {
    const badge = BADGES[p.badgeType];
    return badge && (earned.includes(p.badgeType) || !badge.feature || features.enabled(badge.feature as Parameters<typeof features.enabled>[0]));
  });
  const next = offered
    .filter((p) => !earned.includes(p.badgeType))
    .sort((a, b) => b.current / b.target - a.current / a.target)
    .slice(0, SHOWN);
  if (next.length === 0) return null;

  return (
    <Card>
      <CardHeader>
        <CardTitle>Badges to earn next</CardTitle>
        <CardDescription>You have {earned.length} of {offered.length}.</CardDescription>
      </CardHeader>
      <CardContent className="space-y-4 pt-0">
        {next.map((p) => {
          const badge = BADGES[p.badgeType];
          return (
            <div key={p.badgeType}>
              <div className="flex items-baseline justify-between gap-3">
                <p className="text-[13.5px] font-semibold">{badge.title}</p>
                <p className="text-[12px] tabular-nums text-muted-foreground">{p.current} of {p.target}</p>
              </div>
              <p className="text-[12.5px] text-muted-foreground">
                {badge.how}
                {badge.href && <> <Link href={badge.href} className="font-semibold underline underline-offset-2">Start<span className="sr-only">: {badge.title}</span></Link></>}
              </p>
              <div
                className="mt-1.5 h-1.5 w-full bg-muted"
                role="progressbar" aria-label={badge.title} aria-valuemin={0} aria-valuemax={p.target} aria-valuenow={p.current}
              >
                <div className="h-full bg-primary" style={{ width: `${(100 * p.current) / p.target}%` }} />
              </div>
            </div>
          );
        })}
      </CardContent>
    </Card>
  );
}
