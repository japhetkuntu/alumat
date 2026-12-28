"use client";

import { EmptyState, LoadingState } from "@/components/member/states";
import { useFilterCounts, withCount } from "@alumni/ui";

import { useState } from "react";
import { richTextToPlain } from "@alumni/ui";
import { ChipRow } from "@alumni/ui";
import { LoadError } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { NotifyMeButton } from "@/components/member/notify-me-button";
import { useQuery } from "@tanstack/react-query";
import { useSearchParams } from "next/navigation";
import { MapPin, X, Search } from "@alumni/ui";
import Link from "next/link";
import { Pagination } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { PageHeader } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { getJobs } from "@/lib/member-api";
import { cn } from "@alumni/ui";
import { SuggestOpportunity } from "@/components/member/suggest-opportunity";
import { SourceBadge } from "@/components/member/source-badge";
import { SourceFilterChips } from "@/components/member/source-filter-chips";

const JOB_TYPES = ["", "Full-time", "Part-time", "Contract", "Internship", "Scholarship", "Mentorship", "Volunteering", "Business", "Partnership"];

export default function MemberJobsPage() {
  const searchParams = useSearchParams();
  const [search,         setSearch]         = useState("");
  const [typeFilter,     setTypeFilter]      = useState("");
  const [locationFilter, setLocationFilter]  = useState("");
  const [communityId,    setCommunityId]     = useState<string | null>(() => searchParams.get("communityId"));
  const [page,           setPage]            = useState(1);
  const typeCounts = useFilterCounts(["m-jobs"], JOB_TYPES, async (t) => (await getJobs(1, 1, t || undefined, undefined, undefined, undefined, undefined, communityId || undefined)).totalCount, { scope: communityId });
  const pageSize = 18;

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey:        ["m-jobs", typeFilter, search, locationFilter, communityId, page],
    queryFn:         () => getJobs(page, pageSize, typeFilter || undefined, search || undefined, locationFilter || undefined, undefined, undefined, communityId || undefined),
    placeholderData: (prev) => prev,
  });

  const jobs       = data?.results ?? [];
  const totalPages = data?.totalPages ?? 1;
  const hasFilters = !!(search || locationFilter || typeFilter);

  function clearFilters() { setSearch(""); setLocationFilter(""); setTypeFilter(""); setPage(1); }

  return (
    <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto space-y-6 sm:space-y-8">

      <PageHeader title="Job board" description="Opportunities shared by the community." />
      <SuggestOpportunity initiallyOpen={searchParams.get("suggest") === "1"} />

      {/* ── Filters ── */}
      <div className="space-y-3">
        {/* Search + location */}
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 max-w-2xl">
          <div className="relative">
            <Search size={15} className="absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
              style={{ color: "var(--muted-foreground)" }} />
            <Input
              aria-label="Search jobs" placeholder="Search by title, company…"
              value={search}
              onChange={e => { setSearch(e.target.value); setPage(1); }}
              className="h-11 pl-9 text-[14px]"
            />
          </div>
          <div className="relative">
            <MapPin size={15} className="absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
              style={{ color: "var(--muted-foreground)" }} />
            <Input
              aria-label="Filter jobs by location" placeholder="Filter by location"
              value={locationFilter}
              onChange={e => { setLocationFilter(e.target.value); setPage(1); }}
              className="h-11 pl-9 text-[14px]"
            />
          </div>
        </div>

        {/* Type pills + clear */}
        <ChipRow label="Filter by job type" activeKey={typeFilter}>
          {JOB_TYPES.filter(t => t === "" || t === typeFilter || typeCounts[t] !== 0).map(t => (
            <button
              key={t}
              aria-pressed={typeFilter === t}
              onClick={() => { setTypeFilter(t); setPage(1); }}
              className={cn(
                "px-3.5 py-1.5 text-[12.5px] font-semibold border transition-colors",
                typeFilter === t
                  ? "text-white border-transparent"
                  : "border-border hover:border-primary/40",
              )}
              style={typeFilter === t
                ? { background: "var(--primary)", color: "white" }
                : { background: "var(--background)", color: "var(--muted-foreground)" }}
            >
              {withCount(t === "" ? "All" : t, typeCounts[t])}
            </button>
          ))}
          <SourceFilterChips value={communityId} onChange={(v) => { setCommunityId(v); setPage(1); }} />
          {hasFilters && (
            <button
              onClick={clearFilters}
              className="flex items-center gap-1.5 px-3.5 py-1.5 text-[12.5px] font-semibold border transition-colors"
              style={{ borderColor: "var(--destructive)", color: "var(--destructive)", background: "var(--background)" }}
            >
              <X size={12} /> Clear filters
            </button>
          )}
        </ChipRow>
      </div>

      {/* ── Grid ── */}
      {isLoading ? (<LoadingState kind="jobs" />) : isError || !data ? (
        <LoadError onRetry={() => refetch()} />
      ) : jobs.length === 0 ? (
        <EmptyState
          scene={hasFilters ? "search" : "jobs"}
          title={hasFilters ? "No jobs found" : "A job board from your own network"}
          description={hasFilters ? "Try adjusting your filters." : "Members and your institution post roles and referrals here, so leads come from people you trust. Nothing is open right now."}
          action={hasFilters ? <Button variant="outline" size="sm" className="font-semibold" onClick={clearFilters}>Clear filters</Button> : <NotifyMeButton />}
        />
      ) : (
        <ul className="divide-y divide-border border-y border-border">
          {jobs.map((j) => {
            const isExpired = j.deadline && new Date(j.deadline) < new Date();
            const daysLeft  = j.deadline ? Math.ceil((new Date(j.deadline).getTime() - Date.now()) / 86_400_000) : null;
            const closingSoon = daysLeft !== null && daysLeft >= 0 && daysLeft <= 8;
            return (
              <li key={j.id}>
                <Link href={`/jobs/${j.id}`} className="group block py-4 transition-colors hover:bg-muted/40 sm:-mx-4 sm:px-4">
                  <div className="flex flex-wrap items-baseline justify-between gap-x-6 gap-y-1">
                    <h3 className="text-[16px] font-semibold leading-snug group-hover:text-primary" style={{ marginBottom: 0 }}>{j.title}</h3>
                    {j.deadline && (
                      isExpired ? (
                        <Badge variant="destructive" size="sm">Closed</Badge>
                      ) : closingSoon ? (
                        <Badge variant="warning" size="sm">
                          {daysLeft === 0 ? "Closes today" : `Closes in ${daysLeft} day${daysLeft === 1 ? "" : "s"}`}
                        </Badge>
                      ) : (
                        <span className="text-[13px] text-muted-foreground">Apply by {formatDate(j.deadline)}</span>
                      )
                    )}
                  </div>
                  <p className="mt-1 text-[14px] text-muted-foreground">
                    <span className="font-medium text-foreground">{j.company}</span> · {j.location} · {j.type}
                  </p>
                  {j.description && (
                    <p className="mt-1.5 line-clamp-2 max-w-[75ch] text-[14px] leading-relaxed text-muted-foreground">{richTextToPlain(j.description)}</p>
                  )}
                  <SourceBadge communityId={j.communityId} communityName={j.communityName} yearGroups={j.yearGroups} className="mt-2" />
                </Link>
              </li>
            );
          })}
        </ul>
      )}

      <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
    </div>
  );
}
