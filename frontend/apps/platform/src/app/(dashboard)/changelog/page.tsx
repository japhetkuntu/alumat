"use client";

import { useMemo, useState } from "react";
import { SegmentedControl } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import { PageHeader } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { CHANGELOG_ENTRIES, type ChangelogEntry, type ChangelogScope } from "@/data/changelog";

const SCOPE_TABS: { value: ChangelogScope | "All"; label: string }[] = [
  { value: "All", label: "All" },
  { value: "Platform", label: "Platform" },
  { value: "Institution", label: "Institution" },
  { value: "Member", label: "Member" },
  { value: "Marketing", label: "Marketing" },
];

function EntryCard({ entry }: { entry: ChangelogEntry }) {
  return (
    <article className="py-5">
      <h2 className="text-[16px] font-semibold leading-snug" style={{ marginBottom: 4 }}>{entry.title}</h2>
      <p className="text-[13px] text-muted-foreground">
        {formatDate(entry.date)} · {entry.type} · {entry.scopes.join(", ")}
      </p>
      <p className="text-[14px] leading-relaxed mt-2.5 text-foreground/85">{entry.body}</p>
    </article>
  );
}

export default function ChangelogPage() {
  const [scopeTab, setScopeTab] = useState<ChangelogScope | "All">("All");

  const entries = useMemo(() => {
    // Sorted here rather than relying on insertion order in the data file — new entries can be
    // appended anywhere in CHANGELOG_ENTRIES without needing to keep the array itself in date order.
    const sorted = [...CHANGELOG_ENTRIES].sort((a, b) => b.date.localeCompare(a.date));
    return scopeTab === "All" ? sorted : sorted.filter((e) => e.scopes.includes(scopeTab));
  }, [scopeTab]);

  return (
    <div className="p-4 sm:p-[26px] max-w-[820px] mx-auto space-y-5">
      <PageHeader
        title="Changelog"
        description="What shipped and which portals it changed. Only platform staff can see this page."
      />

      <SegmentedControl options={SCOPE_TABS} value={scopeTab} onChange={setScopeTab} label="Filter by portal" />

      {entries.length === 0 ? (
        <EmptyState title={`Nothing logged for ${scopeTab} yet`} description="Check back once something ships that touches this portal." />
      ) : (
        <div className="divide-y divide-border border-y border-border">
          {entries.map((entry, i) => (
            <EntryCard key={`${entry.date}-${i}`} entry={entry} />
          ))}
        </div>
      )}
    </div>
  );
}
