"use client";

import { EmptyState, LoadingState } from "@/components/member/states";
import { useFilterCounts, withCount } from "@alumni/ui";

import { useState } from "react";
import { richTextToPlain } from "@alumni/ui";
import { NotifyMeButton } from "@/components/member/notify-me-button";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useSearchParams } from "next/navigation";
import Link from "next/link";
import { Download, Link2, FileText, ExternalLink, X } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import { Button } from "@alumni/ui";

import { SearchModal } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { getResources, trackResourceDownload } from "@/lib/member-api";
import { PageHeader, ChipRow } from "@alumni/ui";
import { SourceBadge } from "@/components/member/source-badge";
import { SourceFilterChips } from "@/components/member/source-filter-chips";
import { FitImage } from "@alumni/ui";

const categories = ["All", "Career", "Professional", "Scholarship", "Technical", "General", "Other"];

export default function MemberResourcesPage() {
  const searchParams = useSearchParams();
  const [categoryFilter, setCategoryFilter] = useState("");
  const [typeFilter, setTypeFilter] = useState("");
  const [addedAfter, setAddedAfter] = useState("");
  const [showDates, setShowDates] = useState(false);
  const [addedBefore, setAddedBefore] = useState("");
  const [search, setSearch] = useState("");
  const [communityId, setCommunityId] = useState<string | null>(() => searchParams.get("communityId"));
  const [page, setPage] = useState(1);
  const categoryCounts = useFilterCounts(["m-resources"], categories.map((c) => (c === "All" ? "" : c)), async (c) => (await getResources(1, 1, c || undefined, undefined, undefined, undefined, undefined, communityId || undefined)).totalCount, { scope: communityId });
  const pageSize = 18;

  const { data, isLoading } = useQuery({
    queryKey: ["m-resources", categoryFilter, typeFilter, addedAfter, addedBefore, search, communityId, page],
    queryFn: () => getResources(
      page,
      pageSize,
      categoryFilter || undefined,
      search || undefined,
      typeFilter || undefined,
      addedAfter || undefined,
      addedBefore || undefined,
      communityId || undefined,
    ),
    placeholderData: (prev) => prev,
  });

  const resources = data?.results ?? [];
  const totalPages = data?.totalPages ?? 1;

  const queryClient = useQueryClient();
  const downloadMutation = useMutation({
    mutationFn: trackResourceDownload,
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ["m-resources"] }),
    // Download-count analytics ping only — the download itself already happened via direct link, so a failure here is silently ignored on purpose.
    onError: () => {},
  });

  const handleResourceDownload = async (resourceId: string, href: string) => {
    try {
      await downloadMutation.mutateAsync(resourceId);
    } catch {
      // ignore tracking errors
    }
    if (/^(https?:\/\/|\/)/i.test(href.trim())) window.open(href, "_blank", "noopener,noreferrer");
  };

  return (
    <div className="p-4 sm:p-6 lg:p-8 w-full max-w-[1400px] mx-auto space-y-6 sm:space-y-8 selection:bg-primary/20">
      <PageHeader
        title="Resources"
        description="Guides, articles and tools to help your career."
      />

      {/* Filter bar */}
      <div className="space-y-4 animate-in fade-in slide-in-from-bottom-4 duration-700 delay-100">
        <div className="relative max-w-sm">
          <SearchModal
            title="Search resources"
            value={search}
            onChange={(value) => { setSearch(value); setPage(1); }}
            placeholder="Search resources..."
          >
            {isLoading ? (
              <p className="text-sm text-muted-foreground">Searching...</p>
            ) : resources.length === 0 ? (
              <p className="text-sm text-muted-foreground">No results match your search.</p>
            ) : (
              <div className="space-y-2 max-h-72 overflow-y-auto">
                {resources.slice(0, 5).map((r) => (
                  <div key={r.id} className="flex items-center justify-between gap-3 rounded-lg border border-border/40 bg-muted/30 px-3 py-2">
                    <div className="min-w-0">
                      <p className="text-sm font-semibold truncate">{r.title}</p>
                      <p className="text-xs text-muted-foreground truncate">{r.category} · {r.type}</p>
                    </div>
                    <span className="text-[12px] font-bold text-muted-foreground">{formatDate(r.createdAt)}</span>
                  </div>
                ))}
                {resources.length > 5 && (
                  <p className="text-xs text-muted-foreground">Showing {Math.min(5, resources.length)} of {resources.length} results. Close to view the full list.</p>
                )}
              </div>
            )}
          </SearchModal>
        </div>

        <div className="grid grid-cols-2 md:grid-cols-3 gap-3 max-w-4xl">
          <div className="col-span-2 md:col-span-1"><FormSelect
            className="w-full"
            value={typeFilter || "__all__"}
            onValueChange={(v) => { setTypeFilter(v === "__all__" ? "" : v); setPage(1); }}
            options={[
              { value: "__all__", label: "All types" },
              { value: "PDF", label: "PDF" },
              { value: "Video", label: "Video" },
              { value: "Link", label: "Link" },
              { value: "Document", label: "Document" },
              { value: "Image", label: "Image" },
              { value: "File", label: "File" },
            ]}
          /></div>
          {showDates || addedAfter || addedBefore ? (
            <>
              <div className="min-w-0 space-y-1">
                <label className="text-[12px] font-semibold text-muted-foreground">Added after</label>
                <Input type="date" value={addedAfter} onChange={(e) => { setAddedAfter(e.target.value); setPage(1); }} />
              </div>
              <div className="min-w-0 space-y-1">
                <label className="text-[12px] font-semibold text-muted-foreground">Added before</label>
                <Input type="date" value={addedBefore} onChange={(e) => { setAddedBefore(e.target.value); setPage(1); }} />
              </div>
            </>
          ) : (
            <button type="button" onClick={() => setShowDates(true)} className="justify-self-start self-center text-[13px] font-semibold text-primary underline underline-offset-2">
              Filter by date
            </button>
          )}
        </div>

        <ChipRow label="Filter by category" activeKey={categoryFilter}>
          {categories.filter((c) => c === "All" || c === categoryFilter || categoryCounts[c] !== 0).map((c) => {
            const active = categoryFilter === (c === "All" ? "" : c);
            return (
              <button
                key={c}
                aria-pressed={active}
                onClick={() => setCategoryFilter(c === "All" ? "" : c)}
                className={`px-3.5 py-1.5 text-[12.5px] font-semibold transition-all duration-200 border ${
                  active
                    ? "bg-primary text-primary-foreground border-transparent"
                    : "bg-background text-muted-foreground border-border hover:border-primary/40"
                }`}
              >
                {withCount(c, categoryCounts[c === "All" ? "" : c])}
              </button>
            );
          })}
          {(search || categoryFilter || typeFilter || addedAfter || addedBefore) && (
            <button
              onClick={() => { setSearch(""); setCategoryFilter(""); setTypeFilter(""); setAddedAfter(""); setAddedBefore(""); setPage(1); }}
              className="ml-2 flex items-center gap-1 px-3 py-1.5 text-[12px] font-semibold border border-destructive/40 text-destructive hover:bg-destructive/10 transition-all"
            >
              <X size={11} /> Clear filters
            </button>
          )}
          <SourceFilterChips value={communityId} onChange={(v) => { setCommunityId(v); setPage(1); }} />
        </ChipRow>
      </div>

      {isLoading ? (<LoadingState kind="resources" />) : resources.length === 0 ? (
        (search || categoryFilter || typeFilter || addedAfter || addedBefore) ? (
          <EmptyState scene="search" title="No resources found" description="Try adjusting your search or filters." action={<Button variant="outline" size="sm" className="font-semibold" onClick={() => { setSearch(""); setCategoryFilter(""); setTypeFilter(""); setAddedAfter(""); setAddedBefore(""); setPage(1); }}>Clear filters</Button>} />
        ) : (
          <EmptyState scene="resources" title="A shared library for members" description="Your institution collects guides, templates, articles and useful links here. Open a link or download a file straight from the list. Nothing has been added yet." action={<NotifyMeButton />} />
        )
      ) : (
        <ul className="divide-y divide-border border-y border-border">
          {resources.map((r) => {
            const isFile = r.type === "File";
            const href = r.externalUrl ?? r.fileUrl;
            return (
              <li key={r.id} className="group flex items-start gap-4 py-4 sm:items-center">
                <Link href={`/resources/${r.id}`} className="flex min-w-0 flex-1 items-start gap-4 sm:items-center">
                  {r.bannerImageUrl ? (
                    <FitImage src={r.bannerImageUrl} alt="" className="h-14 w-20 shrink-0 sm:h-16 sm:w-24" />
                  ) : (
                    <span className="flex h-14 w-20 shrink-0 items-center justify-center bg-muted text-muted-foreground sm:h-16 sm:w-24">
                      {isFile ? <FileText size={20} /> : <Link2 size={20} />}
                    </span>
                  )}
                  <span className="min-w-0 flex-1">
                    <span className="block text-[15px] font-semibold leading-snug group-hover:text-primary">{r.title}</span>
                    {r.description && <span className="mt-0.5 line-clamp-2 text-[13.5px] text-muted-foreground sm:line-clamp-1">{richTextToPlain(r.description)}</span>}
                    <span className="mt-0.5 block text-[13px] text-muted-foreground">
                      {r.type} · {r.category} · Added {formatDate(r.createdAt)} · Opened {r.downloadCount ?? 0} {r.downloadCount === 1 ? "time" : "times"}
                    </span>
                    <SourceBadge communityId={r.communityId} communityName={r.communityName} className="mt-1.5" />
                  </span>
                </Link>
                {href ? (
                  <Button size="sm" variant="outline" className="h-10 shrink-0" aria-label={`${isFile ? "Download" : "Open"} ${r.title}`} onClick={() => handleResourceDownload(r.id, href)}>
                    {isFile ? <Download size={14} /> : <ExternalLink size={14} />}
                    <span className="hidden sm:inline">{isFile ? "Download" : "Open"}</span>
                  </Button>
                ) : (
                  <span className="shrink-0 text-[13px] text-muted-foreground">Unavailable</span>
                )}
              </li>
            );
          })}
        </ul>
      )}

      <div className="pt-4">
        <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
      </div>
    </div>
  );
}
