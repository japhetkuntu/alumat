"use client";

import Link from "next/link";
import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Badge, Button, LoadError, Pencil, Plus, Skeleton } from "@alumni/ui";
import { Figures } from "./figures";
import { getLedgerActivity, getLedgerEntries, type LedgerDirection } from "@/lib/ledger-api";
import { formatDay } from "@/lib/ledger-format";
import { ActivitySheet } from "./activities";
import { BudgetPanel } from "./budget-panel";
import { EntryDetail } from "./entry-detail";
import { EntrySheet } from "./entry-sheet";
import { useLedger } from "./finance-shell";
import { Row } from "./ledger-view";

export function ActivityDetail({ id }: { id: string }) {
  const { money, signed } = useLedger();
  const [adding, setAdding] = useState<LedgerDirection | null>(null);
  const [editing, setEditing] = useState(false);
  const [openId, setOpenId] = useState<string | null>(null);

  const { data: activity, isLoading, isError, refetch } = useQuery({ queryKey: ["ledger", "activity", id], queryFn: () => getLedgerActivity(id) });
  const { data: recent, isLoading: loadingEntries } = useQuery({
    queryKey: ["ledger", "entries", "activity-recent", id],
    queryFn: ({ signal }) => getLedgerEntries({ activityIds: [id] }, undefined, signal, 15),
  });

  if (isError) return <div className="mx-auto max-w-[1100px] p-4 sm:p-[26px]"><LoadError onRetry={() => refetch()} /></div>;
  if (isLoading || !activity) return <div className="mx-auto max-w-[1100px] space-y-4 p-4 sm:p-[26px]" aria-busy="true"><Skeleton className="h-9 w-72" /><Skeleton className="h-24 w-full" /><Skeleton className="h-64 w-full" /></div>;

  const open = activity.status === "Open";
  return (
    <div className="mx-auto max-w-[1100px] space-y-6 p-4 sm:p-[26px]">
      <div>
        <Link href="/finance/activities" className="text-[13px] font-semibold text-primary hover:underline">All activities</Link>
        <div className="mt-2 flex flex-wrap items-start justify-between gap-3">
          <div className="min-w-0">
            <h1 className="flex flex-wrap items-center gap-2 text-[20px] font-bold leading-tight sm:text-[25px]">{activity.name}{!open && <Badge variant="neutral">Closed</Badge>}</h1>
            {activity.description && <p className="mt-1 text-[14px] text-muted-foreground">{activity.description}</p>}
            {(activity.startDate || activity.endDate) && <p className="mt-1 text-[13px] text-muted-foreground">{activity.startDate ? formatDay(activity.startDate) : ""}{activity.startDate && activity.endDate ? " to " : ""}{activity.endDate ? formatDay(activity.endDate) : ""}</p>}
          </div>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" size="sm" onClick={() => setEditing(true)}><Pencil size={13} />Edit</Button>
            {open && <Button variant="outline" size="sm" onClick={() => setAdding("Income")}><Plus size={13} />Income</Button>}
            {open && <Button size="sm" onClick={() => setAdding("Expense")}><Plus size={13} />Expense</Button>}
          </div>
        </div>
      </div>

      <Figures items={[{ label: "Received", value: money(activity.income) }, { label: "Spent", value: money(activity.expense) }, { label: "Balance", value: signed(activity.balance), strong: true }]} />

      <BudgetPanel activity={activity} />

      <section aria-label="Entries">
        <div className="mb-2 flex items-baseline justify-between">
          <h2 className="text-[15px] font-bold">Recent entries</h2>
          {activity.entryCount > 0 && <Link href={`/finance/ledger?a=${activity.id}`} className="text-[13px] font-semibold text-primary hover:underline">All {activity.entryCount.toLocaleString()} in the ledger</Link>}
        </div>
        {loadingEntries ? <Skeleton className="h-48 w-full" /> : !recent?.items.length ? (
          <p className="border border-border bg-card p-6 text-[14px] text-muted-foreground">Nothing recorded for this activity yet.</p>
        ) : (
          <ul className="border-t border-border sm:border sm:border-t-0">{recent.items.map((e) => <Row key={e.id} e={e} selected={false} onOpen={() => setOpenId(e.id)} />)}</ul>
        )}
      </section>

      <EntrySheet open={adding !== null} onClose={() => setAdding(null)} direction={adding ?? "Expense"} activityId={activity.id} />
      <ActivitySheet open={editing} onClose={() => setEditing(false)} activity={activity} />
      <EntryDetail id={openId} onClose={() => setOpenId(null)} onOpenOther={setOpenId} />
    </div>
  );
}
