"use client";

import { CARD_GRID } from "@alumni/ui";
import { EmptyState } from "@/components/member/states";
import { useState } from "react";
import { RichText, richTextToPlain } from "@alumni/ui";
import { useParams } from "next/navigation";
import Link from "next/link";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { ArrowLeft, FileText, Link2, Download, ExternalLink, Bookmark, BookmarkCheck, ChevronRight } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { ShareLinkButton } from "@alumni/ui";
import { Card, CardContent } from "@alumni/ui";
import { CardSkeleton } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { getResource, getResources, trackResourceDownload } from "@/lib/member-api";
import { SourceBadge } from "@/components/member/source-badge";
import { ResourcePreview, resourcePreviewKind, webSafeUrl } from "@alumni/ui";
import { ZoomableImage } from "@alumni/ui";
import { toast } from "sonner";

export default function MemberResourceDetailPage() {
  const { id } = useParams<{ id: string }>();
  const [, setSavedVersion] = useState(0);

  const { data: resource, isLoading } = useQuery({
    queryKey: ["m-resource", id],
    queryFn: () => getResource(id),
  });

  const { data: relatedData } = useQuery({
    queryKey: ["m-resource-related", id, resource?.category],
    queryFn: () => getResources(1, 6, resource?.category),
    enabled: !!resource?.category,
  });

  const href = resource?.externalUrl ?? resource?.fileUrl;
  const previewable = resourcePreviewKind(href) !== "none";
  const related = (relatedData?.results ?? []).filter((r) => r.id !== id).slice(0, 3);

  const queryClient = useQueryClient();
  const downloadMutation = useMutation({
    mutationFn: trackResourceDownload,
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ["m-resource", id] }),
    // Download-count analytics ping only — the download itself already happened via direct link, so a failure here is silently ignored on purpose.
    onError: () => {},
  });

  const handleResourceDownload = async (resourceId: string, href: string) => {
    try {
      await downloadMutation.mutateAsync(resourceId);
    } catch {
      // tracking errors should not block the link
    }
    if (/^(https?:\/\/|\/)/i.test(href.trim())) window.open(href, "_blank", "noopener,noreferrer");
  };

  const hostName = (() => {
    if (!resource?.externalUrl) return null;
    try {
      return new URL(resource.externalUrl).host;
    } catch {
      return null;
    }
  })();

  const saved = (() => {
    const savedIds = new Set<string>(JSON.parse(localStorage.getItem("memberSavedResources") ?? "[]"));
    return savedIds.has(id);
  })();

  if (isLoading) {
    return (
      <div className="p-8 lg:p-12 space-y-6 max-w-4xl mx-auto">
        <CardSkeleton />
        <CardSkeleton />
      </div>
    );
  }

  if (!resource) {
    return (
      <div className="p-8 lg:p-12 max-w-4xl mx-auto">
        <Link href="/resources">
          <Button variant="ghost" size="sm" className="mb-6"><ArrowLeft size={14} />Back to Resources</Button>
        </Link>
        <EmptyState scene="gone" title="Resource not found" description="This resource may have been removed or the link is incorrect." />
      </div>
    );
  }

  const isFile = resource.type === "File";

  const toggleSave = () => {
    const savedIds = new Set<string>(JSON.parse(localStorage.getItem("memberSavedResources") ?? "[]"));
    if (savedIds.has(id)) {
      savedIds.delete(id);
      toast.success("Removed from saved resources");
    } else {
      savedIds.add(id);
      toast.success("Saved to your resources");
    }
    localStorage.setItem("memberSavedResources", JSON.stringify(Array.from(savedIds)));
    setSavedVersion((value) => value + 1);
  };

  const shareUrl = typeof window !== "undefined" ? window.location.href : undefined;

  return (
    <div className="p-8 lg:p-12 max-w-4xl mx-auto space-y-8">
      {/* Breadcrumb */}
      <nav className="flex items-center gap-1.5 text-sm animate-in fade-in slide-in-from-top-4 duration-500">
        <Link href="/resources">
          <Button variant="ghost" size="sm" className="h-8 px-2 rounded-lg font-semibold group -ml-2">
            <ArrowLeft size={15} className="mr-1 group-hover:-translate-x-0.5 transition-transform" />
            Resources
          </Button>
        </Link>
        <ChevronRight size={14} className="text-muted-foreground/50" />
        <span className="text-[13px] font-semibold text-foreground/70 truncate max-w-[200px] sm:max-w-xs">{resource.title}</span>
      </nav>

      {/* Hero Banner */}
      {resource.bannerImageUrl ? (
        <div className="rounded-2xl overflow-hidden">
          <ZoomableImage
            src={resource.bannerImageUrl}
            alt={resource.title}
            className="w-full max-h-80 object-cover"
            loading="eager"
          />
        </div>
      ) : (
        <div className="h-28 flex items-center justify-center bg-muted text-muted-foreground">
          <div className="flex flex-col items-center gap-3">
            {isFile ? <FileText size={48} className="opacity-60" /> : <Link2 size={48} className="opacity-60" />}
            <span className="text-[12px] font-semibold opacity-60">{resource.type}</span>
          </div>
        </div>
      )}

      {/* Title + Meta */}
      <div className="space-y-3 animate-in fade-in slide-in-from-bottom-4 duration-700 delay-150">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="bg-secondary px-3 py-1 text-[12px] font-semibold text-secondary-foreground">
            {resource.category}
          </span>
          <Badge variant="secondary" className="text-[12px] font-semibold">{resource.type}</Badge>
        </div>
        <h1
          className="font-[family-name:var(--font-display)] leading-tight"
          style={{ fontSize: "clamp(1.5rem, 3vw, 2rem)", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)" }}
        >
          {resource.title}
        </h1>
        <SourceBadge communityId={resource.communityId} communityName={resource.communityName} yearGroups={resource.yearGroups} />
        <p className="text-muted-foreground text-sm font-medium">
          Added {formatDate(resource.createdAt)}
          {resource.downloadCount ? ` · ${resource.downloadCount} downloads` : ""}
        </p>
      </div>

      {/* Content Card */}
      <Card className="">
        <CardContent className="p-6 lg:p-8 space-y-6">
          <div className="flex items-center gap-2">
            <ShareLinkButton
              url={shareUrl}
              title={resource.title}
              variant="outline"
              size="sm"
              onSuccess={(result) => toast.success(result === "shared" ? "Share sheet opened" : "Resource link copied")}
              onError={(message) => toast.error(message)}
            />
            <Button type="button" size="sm" variant="outline" onClick={toggleSave}>
              {saved ? <BookmarkCheck size={14} /> : <Bookmark size={14} />}
              {saved ? "Saved" : "Save"}
            </Button>
          </div>

          {href && (
            <div className="space-y-2">
              <p className="text-[12px] font-semibold text-muted-foreground/50">Preview</p>
              {previewable ? (
                <ResourcePreview url={webSafeUrl(href)} title={resource.title} />
              ) : (
              <div className="rounded-xl border border-border/40 overflow-hidden bg-muted/20">
                {resource.externalUrl ? (
                  <div className="p-4 space-y-1">
                    <p className="text-sm font-semibold line-clamp-1">{resource.title}</p>
                    <p className="text-xs text-muted-foreground line-clamp-2">{richTextToPlain(resource.description) || "External resource link"}</p>
                    {hostName && <p className="text-[12px] text-primary font-semibold">{hostName}</p>}
                  </div>
                ) : (
                  <div className="p-4 text-sm text-muted-foreground">Preview unavailable for this resource type.</div>
                )}
              </div>
              )}
            </div>
          )}

          {resource.description && (
            <div>
              <p className="text-[12px] font-semibold text-muted-foreground/50 mb-3">About</p>
              <RichText className="text-[15px] text-foreground/90" content={resource.description} />
            </div>
          )}

          {/* Stats */}
          <div className="grid grid-cols-2 gap-4 py-4 border-y border-border/40">
            <div>
              <p className="text-[12px] font-semibold text-muted-foreground/50 mb-1">Downloads</p>
              <p className="text-2xl font-bold">{resource.downloadCount ?? 0}</p>
            </div>
            <div>
              <p className="text-[12px] font-semibold text-muted-foreground/50 mb-1">Published</p>
              <p className="text-sm font-semibold">{formatDate(resource.createdAt)}</p>
            </div>
          </div>

          {/* Primary CTA */}
          {href ? (
            <Button
              className="w-full h-12 text-base font-semibold"
              onClick={() => handleResourceDownload(resource.id, href)}
            >
              {isFile
                ? <><Download size={16} />Download Resource</>
                : <><ExternalLink size={16} />Open Resource Link</>}
            </Button>
          ) : (
            <Button className="w-full h-12 font-semibold" disabled>
              Resource unavailable
            </Button>
          )}
        </CardContent>
      </Card>

      {related.length > 0 && (
        <Card className="">
          <CardContent className="p-6 space-y-4">
            <p className="text-[12px] font-semibold text-muted-foreground/50">Related Resources</p>
            <div className={`grid grid-cols-1 md:grid-cols-3 gap-3 ${CARD_GRID}`}>
              {related.map((item) => (
                <Link key={item.id} href={`/resources/${item.id}`}>
                  <div className="h-full rounded-xl border border-border/40 p-3 hover:border-primary/30 transition-colors">
                    <p className="text-sm font-semibold line-clamp-2">{item.title}</p>
                    <p className="text-[12px] text-muted-foreground mt-1">{item.category} · {item.type}</p>
                  </div>
                </Link>
              ))}
            </div>
          </CardContent>
        </Card>
      )}
    </div>
  );
}
