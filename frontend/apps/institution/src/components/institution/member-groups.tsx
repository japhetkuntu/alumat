"use client";

import { useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { toast } from "sonner";
import {
  Badge, Button, Card, EmptyState, LoadError, Pagination, Skeleton,
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
  Table, TableBody, TableCell, TableHead, TableHeader, TableRow,
  Download, Eye, Loader2, Users, cn,
} from "@alumni/ui";
import { ViewableAvatar } from "@/components/institution/viewable-avatar";
import { getAllMembers, getMemberGroups, getMembers, MEMBER_GROUP_NONE, type MemberDimension } from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import type { Member, MemberStatus } from "@/types";

const PAGE_SIZE = 25;

const statusVariant: Record<MemberStatus, "success" | "warning" | "destructive" | "secondary"> = {
  Active: "success",
  Pending: "warning",
  Suspended: "destructive",
  Banned: "destructive",
  Blocked: "secondary",
};

interface Props {
  dimension: MemberDimension;
  /** The roster filters in force above; the groups and their members respect them. */
  filters: { search?: string; answerContains?: string; status?: string };
  /** The community's own questions, shown as columns so each member's answers are visible in the group. */
  questions: { id: string; label: string }[];
  isCommunity: boolean;
}

/**
 * The roster split into groups by one datapoint. The group list (with counts) comes from a single database query; the
 * members of the open group are read a page at a time, with their details and answers to the community's questions.
 */
export function MemberGroups({ dimension, filters, questions, isCommunity }: Props) {
  const [selected, setSelected] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const [exporting, setExporting] = useState<"group" | "all" | null>(null);

  const groupsQuery = useQuery({
    queryKey: ["admin-member-groups", dimension.key, filters],
    queryFn: () => getMemberGroups({ groupBy: dimension.key, ...filters }),
    staleTime: 60_000,
    placeholderData: (prev) => (prev?.dimension === dimension.key ? prev : undefined),
  });
  const groups = groupsQuery.data?.groups ?? [];
  const total = groupsQuery.data?.total ?? 0;
  const largest = groups.reduce((max, g) => Math.max(max, g.count), 0);

  // Open the first group, and fall back to it when a filter change makes the open one disappear.
  useEffect(() => {
    if (!groups.length) { setSelected(null); return; }
    if (!selected || !groups.some((g) => g.key === selected)) { setSelected(groups[0].key); setPage(1); }
  }, [groups, selected]);

  const current = groups.find((g) => g.key === selected) ?? null;

  const membersQuery = useQuery({
    queryKey: ["admin-members", "group", dimension.key, selected, filters, page],
    queryFn: () => getMembers({ ...filters, groupBy: dimension.key, groupValue: selected!, page, pageSize: PAGE_SIZE }),
    enabled: !!selected,
    placeholderData: (prev) => prev,
  });
  const members = membersQuery.data?.results ?? [];
  const totalPages = membersQuery.data?.totalPages ?? 1;

  // The open group's own question is already the heading, so it is not repeated as a column.
  const questionColumns = useMemo(
    () => questions.filter((q) => `q:${q.id}` !== dimension.key),
    [questions, dimension.key],
  );
  const labelFor = useMemo(() => new Map(groups.map((g) => [g.key, g.label])), [groups]);

  function choose(key: string) {
    setSelected(key);
    setPage(1);
  }

  async function exportCsv(scope: "group" | "all") {
    setExporting(scope);
    try {
      const rows = await getAllMembers({ ...filters, groupBy: dimension.key, groupValue: scope === "group" ? selected ?? undefined : undefined });
      if (!rows.length) { toast.error("No members to export"); return; }
      const headers = [
        dimension.label, "First name", "Last name", "Email", "Phone",
        ...(isCommunity ? [] : ["Year group"]),
        "Status", "Member number", "Location", "Job title", "Employer",
        ...questionColumns.map((q) => q.label),
      ];
      const quote = (v: unknown) => `"${String(v ?? "").replace(/"/g, '""')}"`;
      const lines = rows.map((m) => [
        groupLabel(m, labelFor), m.firstName, m.lastName, m.email, m.phone,
        ...(isCommunity ? [] : [m.graduationYear > 0 ? m.graduationYear : ""]),
        m.status, m.memberNumber, m.location, m.jobTitle, m.company,
        ...questionColumns.map((q) => m.customFields?.[q.id]),
      ].map(quote).join(","));
      const csv = [headers.map(quote).join(","), ...lines].join("\n");
      const name = scope === "group" && current ? `${dimension.label}-${current.label}` : `members-by-${dimension.label}`;
      const a = document.createElement("a");
      a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
      a.download = `${slug(name)}-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      toast.success(`Exported ${rows.length.toLocaleString()} member${rows.length === 1 ? "" : "s"}`);
    } catch (e) {
      toast.error(handleApiError(e));
    } finally {
      setExporting(null);
    }
  }

  if (groupsQuery.isError) {
    return <Card><LoadError className="py-10" onRetry={() => groupsQuery.refetch()} /></Card>;
  }

  return (
    <Card className="overflow-hidden">
      <div className="px-4 py-3.5 border-b border-border flex flex-wrap items-center justify-between gap-2">
        <p className="text-[13.5px] m-0">
          <b>By {dimension.label.toLowerCase()}</b>
          <span className="text-muted-foreground">
            {groupsQuery.isLoading ? "" : ` · ${total.toLocaleString()} member${total === 1 ? "" : "s"} in ${groups.length} group${groups.length === 1 ? "" : "s"}`}
          </span>
        </p>
        <Button variant="outline" size="sm" disabled={!!exporting || !total} onClick={() => exportCsv("all")}>
          {exporting === "all" ? <Loader2 size={14} className="animate-spin" /> : <Download size={14} />}
          Export all groups
        </Button>
      </div>

      {groupsQuery.isLoading ? (
        <div className="grid md:grid-cols-[260px_1fr]">
          <div className="p-3 space-y-2 border-b md:border-b-0 md:border-r border-border">
            {Array.from({ length: 6 }).map((_, i) => <Skeleton key={i} className="h-9 w-full" />)}
          </div>
          <div className="p-4 space-y-3">
            {Array.from({ length: 6 }).map((_, i) => <Skeleton key={i} className="h-12 w-full" />)}
          </div>
        </div>
      ) : groups.length === 0 ? (
        <EmptyState icon={<Users size={40} />} title="No members match" description="Nothing matches your search or status filter." />
      ) : (
        <div className="grid md:grid-cols-[260px_1fr] min-h-[420px]">
          {/* Groups. A select on phones, where a long list would push the members off screen. */}
          <div className="md:hidden p-3 border-b border-border">
            <Select value={selected ?? undefined} onValueChange={choose}>
              <SelectTrigger aria-label={`Choose a ${dimension.label.toLowerCase()}`} className="w-full">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                {groups.map((g) => (
                  <SelectItem key={g.key} value={g.key}>{g.label} · {g.count.toLocaleString()}</SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <nav aria-label={`Groups by ${dimension.label.toLowerCase()}`} className="hidden md:block border-r border-border max-h-[640px] overflow-y-auto">
            <ul className="m-0 p-0 list-none">
              {groups.map((g) => {
                const active = g.key === selected;
                return (
                  <li key={g.key}>
                    <button
                      type="button"
                      aria-current={active ? "true" : undefined}
                      onClick={() => choose(g.key)}
                      className={cn(
                        "w-full text-left px-4 py-2.5 border-b border-border/60 transition-colors",
                        active ? "bg-primary/10" : "hover:bg-muted/60",
                      )}
                    >
                      <span className="flex items-baseline justify-between gap-3">
                        <span className={cn("text-[13px] truncate", active ? "font-semibold text-primary" : "font-medium", g.key === MEMBER_GROUP_NONE && "italic text-muted-foreground")}>
                          {g.label}
                        </span>
                        <span className="text-[12px] tabular-nums text-muted-foreground shrink-0">{g.count.toLocaleString()}</span>
                      </span>
                      {/* Share of the largest group: lets an admin compare sizes at a glance without reading every number. */}
                      <span className="block h-[3px] mt-1.5 bg-muted" aria-hidden>
                        <span className={cn("block h-full", active ? "bg-primary" : "bg-foreground/25")} style={{ width: `${largest ? Math.max(2, (g.count / largest) * 100) : 0}%` }} />
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
          </nav>

          <section aria-label={current ? `Members in ${current.label}` : "Members"} className="min-w-0">
            {current && (
              <div className="px-4 py-3 border-b border-border flex flex-wrap items-center justify-between gap-2">
                <p className="m-0 text-[13.5px]">
                  <b>{current.label}</b>
                  <span className="text-muted-foreground"> · {current.count.toLocaleString()} member{current.count === 1 ? "" : "s"}{total ? ` · ${Math.round((current.count / total) * 100)}%` : ""}</span>
                </p>
                <Button variant="ghost" size="sm" disabled={!!exporting} onClick={() => exportCsv("group")}>
                  {exporting === "group" ? <Loader2 size={14} className="animate-spin" /> : <Download size={14} />}
                  Export this group
                </Button>
              </div>
            )}

            {membersQuery.isError ? (
              <LoadError className="py-10" onRetry={() => membersQuery.refetch()} />
            ) : membersQuery.isLoading ? (
              <div className="p-4 space-y-3">{Array.from({ length: 6 }).map((_, i) => <Skeleton key={i} className="h-12 w-full" />)}</div>
            ) : (
              <>
                <div className="hidden md:block overflow-x-auto">
                  <Table className="min-w-[760px]">
                    <TableHeader>
                      <TableRow>
                        <TableHead>Member</TableHead>
                        <TableHead>Phone</TableHead>
                        {!isCommunity && dimension.key !== "yearGroup" && <TableHead>Year group</TableHead>}
                        {dimension.key !== "status" && <TableHead>Status</TableHead>}
                        <TableHead>Work</TableHead>
                        {dimension.key !== "location" && <TableHead>Location</TableHead>}
                        {questionColumns.map((q) => <TableHead key={q.id}>{q.label}</TableHead>)}
                        <TableHead className="text-right"><span className="sr-only">Open</span></TableHead>
                      </TableRow>
                    </TableHeader>
                    <TableBody>
                      {members.map((m) => (
                        <TableRow key={m.id} className={cn("h-[52px]", membersQuery.isPlaceholderData && "opacity-60")}>
                          <TableCell className="py-2.5">
                            <div className="flex items-center gap-3">
                              <ViewableAvatar caption={m.email} src={m.profilePictureUrl} name={`${m.firstName} ${m.lastName}`} size="sm" />
                              <div className="min-w-0">
                                <p className="font-medium text-sm leading-tight truncate max-w-[200px]">{m.firstName} {m.lastName}</p>
                                <p className="text-xs text-muted-foreground truncate max-w-[200px]">{m.email}</p>
                              </div>
                            </div>
                          </TableCell>
                          <TableCell className="py-2.5 text-sm whitespace-nowrap">{m.phone || <Dash />}</TableCell>
                          {!isCommunity && dimension.key !== "yearGroup" && (
                            <TableCell className="py-2.5 text-sm">{m.graduationYear > 0 ? m.graduationYear : <Dash />}</TableCell>
                          )}
                          {dimension.key !== "status" && (
                            <TableCell className="py-2.5"><Badge variant={statusVariant[m.status]}>{m.status}</Badge></TableCell>
                          )}
                          <TableCell className="py-2.5 text-sm max-w-[220px]">
                            {m.jobTitle || m.company ? (
                              <span className="block truncate">{[m.jobTitle, m.company].filter(Boolean).join(" · ")}</span>
                            ) : <Dash />}
                          </TableCell>
                          {dimension.key !== "location" && (
                            <TableCell className="py-2.5 text-sm max-w-[160px]"><span className="block truncate">{m.location || <Dash />}</span></TableCell>
                          )}
                          {questionColumns.map((q) => (
                            <TableCell key={q.id} className="py-2.5 text-sm max-w-[180px]">
                              <span className="block truncate">{m.customFields?.[q.id] || <Dash />}</span>
                            </TableCell>
                          ))}
                          <TableCell className="py-2.5 text-right">
                            <Link href={`/members/${m.id}`}>
                              <Button size="icon" variant="ghost" className="h-8 w-8 rounded-md" title={`View ${m.firstName} ${m.lastName}`}>
                                <Eye size={15} />
                              </Button>
                            </Link>
                          </TableCell>
                        </TableRow>
                      ))}
                    </TableBody>
                  </Table>
                </div>

                <ul className="md:hidden m-0 p-0 list-none divide-y divide-border">
                  {members.map((m) => {
                    const details = [
                      !isCommunity && dimension.key !== "yearGroup" && m.graduationYear > 0 ? `Year group ${m.graduationYear}` : null,
                      [m.jobTitle, m.company].filter(Boolean).join(" · ") || null,
                      dimension.key !== "location" ? m.location : null,
                      m.phone,
                    ].filter(Boolean) as string[];
                    const answers = questionColumns.filter((q) => m.customFields?.[q.id]);
                    return (
                      <li key={m.id}>
                        <Link href={`/members/${m.id}`} className="flex gap-3 p-4 hover:bg-muted/40">
                          <ViewableAvatar src={m.profilePictureUrl} name={`${m.firstName} ${m.lastName}`} caption={m.email} size="sm" />
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between gap-2">
                              <p className="font-medium text-sm leading-tight truncate m-0">{m.firstName} {m.lastName}</p>
                              {dimension.key !== "status" && <Badge variant={statusVariant[m.status]}>{m.status}</Badge>}
                            </div>
                            <p className="text-xs text-muted-foreground truncate m-0 mt-0.5">{m.email}</p>
                            {details.length > 0 && <p className="text-xs text-muted-foreground m-0 mt-1.5">{details.join(" · ")}</p>}
                            {answers.length > 0 && (
                              <dl className="m-0 mt-1.5 text-xs grid grid-cols-[auto_1fr] gap-x-2 gap-y-0.5">
                                {answers.map((q) => (
                                  <div key={q.id} className="contents">
                                    <dt className="text-muted-foreground">{q.label}</dt>
                                    <dd className="m-0 truncate">{m.customFields?.[q.id]}</dd>
                                  </div>
                                ))}
                              </dl>
                            )}
                          </div>
                        </Link>
                      </li>
                    );
                  })}
                </ul>

                <div className="py-3">
                  <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
                </div>
              </>
            )}
          </section>
        </div>
      )}
    </Card>
  );
}

function Dash() {
  return <span className="text-muted-foreground">—</span>;
}

function groupLabel(m: Member, labels: Map<string, string>) {
  if (!m.groupKey || m.groupKey === MEMBER_GROUP_NONE) return "Not provided";
  return labels.get(m.groupKey) ?? m.groupKey;
}

function slug(text: string) {
  return text.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60) || "members";
}
