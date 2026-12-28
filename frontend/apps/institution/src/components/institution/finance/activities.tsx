"use client";

import { CARD_GRID } from "@alumni/ui";
import Link from "next/link";
import { useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { toast } from "sonner";
import { Badge, Button, EmptyState, FormSelect, FormSheet, Input, Label, LoadError, Plus, SegmentedControl, Skeleton } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { createLedgerActivity, getLedgerActivities, updateLedgerActivity, type LedgerActivity, type SaveLedgerActivity } from "@/lib/ledger-api";
import { formatDay } from "@/lib/ledger-format";
import { useRefreshLedger } from "./entry-sheet";
import { useLedger } from "./finance-shell";

type StatusFilter = "Open" | "Closed" | "All";

export function ActivitySheet({ open, onClose, activity, onSaved }: { open: boolean; onClose: () => void; activity?: LedgerActivity | null; onSaved?: (a: LedgerActivity) => void }) {
  const refresh = useRefreshLedger();
  const [error, setError] = useState<string | null>(null);

  const save = useMutation({
    mutationFn: (body: SaveLedgerActivity) => (activity ? updateLedgerActivity(activity.id, body) : createLedgerActivity(body)),
    onSuccess: async (a) => { toast.success(activity ? "Activity updated" : "Activity added"); await refresh(); onSaved?.(a); close(); },
    onError: (e) => setError(handleApiError(e)),
  });
  const close = () => { setError(null); onClose(); };

  return (
    <FormSheet open={open} onClose={close} formId="ledger-activity-form" title={activity ? "Edit activity" : "Add an activity"}
      description="An activity is anything money is raised or spent for: a reunion, a project, or simply the year's running costs." submitLabel={activity ? "Save changes" : "Add activity"} saving={save.isPending} error={error}>
      <ActivityForm key={activity?.id ?? "new"} activity={activity ?? null} onSubmit={(body) => { setError(null); save.mutate(body); }} />
    </FormSheet>
  );
}

function ActivityForm({ activity, onSubmit }: { activity: LedgerActivity | null; onSubmit: (body: SaveLedgerActivity) => void }) {
  const [name, setName] = useState(activity?.name ?? ""); const [description, setDescription] = useState(activity?.description ?? "");
  const [start, setStart] = useState(activity?.startDate ?? ""); const [end, setEnd] = useState(activity?.endDate ?? "");
  const [status, setStatus] = useState<"Open" | "Closed">(activity?.status ?? "Open");
  const [touched, setTouched] = useState(false);

  const nameProblem = name.trim().length < 2 ? "Give the activity a name" : null;
  const dateProblem = start && end && end < start ? "The end can't be before the start" : null;

  return (
    <form id="ledger-activity-form" className="space-y-5" noValidate onSubmit={(e) => {
      e.preventDefault(); setTouched(true);
      if (nameProblem || dateProblem) return;
      onSubmit({ name: name.trim(), description: description.trim() || undefined, startDate: start || undefined, endDate: end || undefined, status });
    }}>
      <div className="space-y-2">
        <Label htmlFor="act-name">Name</Label>
        <Input id="act-name" value={name} maxLength={120} onChange={(e) => setName(e.target.value)} autoFocus placeholder="Homecoming 2027" error={touched && !!nameProblem} />
        {touched && nameProblem && <p role="alert" className="text-[12.5px] text-destructive">{nameProblem}</p>}
      </div>
      <div className="space-y-2">
        <Label htmlFor="act-desc">Description <span className="font-normal text-muted-foreground">(optional)</span></Label>
        <Input id="act-desc" value={description} maxLength={500} onChange={(e) => setDescription(e.target.value)} />
      </div>
      <div className="grid gap-4 sm:grid-cols-2">
        <div className="space-y-2"><Label htmlFor="act-start">Starts <span className="font-normal text-muted-foreground">(optional)</span></Label><Input id="act-start" type="date" value={start} onChange={(e) => setStart(e.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="act-end">Ends <span className="font-normal text-muted-foreground">(optional)</span></Label><Input id="act-end" type="date" value={end} onChange={(e) => setEnd(e.target.value)} error={touched && !!dateProblem} /></div>
      </div>
      {touched && dateProblem && <p role="alert" className="text-[12.5px] text-destructive">{dateProblem}</p>}
      {activity && (
        <div className="space-y-2">
          <Label htmlFor="act-status">Status</Label>
          <FormSelect id="act-status" fullWidth value={status} onValueChange={(v) => setStatus(v as "Open" | "Closed")} options={[{ value: "Open", label: "Open: entries can be added" }, { value: "Closed", label: "Closed: finished, no new entries" }]} />
        </div>
      )}
    </form>
  );
}

export function ActivitiesList() {
  const { money, signed } = useLedger();
  const [filter, setFilter] = useState<StatusFilter>("Open");
  const [adding, setAdding] = useState(false);
  const { data, isLoading, isError, refetch } = useQuery({ queryKey: ["ledger", "activities"], queryFn: () => getLedgerActivities() });
  const shown = (data ?? []).filter((a) => filter === "All" || a.status === filter);

  return (
    <div className="w-full space-y-5 p-4 sm:p-[26px]">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-[20px] font-bold sm:text-[25px]">Activities</h1>
          <p className="mt-0.5 text-[13px] text-muted-foreground">Each entry in the ledger belongs to one of these.</p>
        </div>
        <Button onClick={() => setAdding(true)}><Plus size={14} />Add activity</Button>
      </div>
      <SegmentedControl label="Status" options={[{ value: "Open", label: "Open" }, { value: "Closed", label: "Closed" }, { value: "All", label: "All" }]} value={filter} onChange={setFilter} />

      {isError ? <LoadError onRetry={() => refetch()} /> : isLoading ? (
        <div className="grid gap-3 sm:grid-cols-2" aria-busy="true">{Array.from({ length: 4 }).map((_, i) => <Skeleton key={i} className="h-32" />)}</div>
      ) : shown.length === 0 ? (
        <EmptyState title={(data ?? []).length === 0 ? "No activities yet" : `No ${filter.toLowerCase()} activities`} description="Add one, then record income and expenses against it."
          action={<Button size="sm" onClick={() => setAdding(true)}><Plus size={14} />Add activity</Button>} />
      ) : (
        <ul className={`grid gap-3 sm:grid-cols-2 ${CARD_GRID}`}>
          {shown.map((a) => (
            <li key={a.id}>
              <Link href={`/finance/activities/${a.id}`} className="flex h-full flex-col border border-border bg-card p-4 transition-colors hover:border-primary/40 sm:p-5">
                <div className="flex items-start justify-between gap-3">
                  <h2 className="min-w-0 text-[15.5px] font-bold leading-snug line-clamp-2">{a.name}</h2>
                  {a.status === "Closed" && <Badge variant="neutral">Closed</Badge>}
                </div>
                {(a.startDate || a.endDate) && <p className="mt-1 text-[12.5px] text-muted-foreground">{a.startDate ? formatDay(a.startDate) : ""}{a.startDate && a.endDate ? " to " : ""}{a.endDate ? formatDay(a.endDate) : ""}</p>}
                <p className="mt-auto pt-3 text-[22px] font-bold tabular-nums leading-none">{signed(a.balance)}</p>
                <p className="mt-2 text-[12.5px] tabular-nums text-muted-foreground">+{money(a.income)} in  ·  −{money(a.expense)} out  ·  {a.entryCount} {a.entryCount === 1 ? "entry" : "entries"}</p>
              </Link>
            </li>
          ))}
        </ul>
      )}
      <ActivitySheet open={adding} onClose={() => setAdding(false)} />
    </div>
  );
}
