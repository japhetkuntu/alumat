"use client";

import Link from "next/link";
import { useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { toast } from "sonner";
import { Badge, Button, ConfirmModal, FormSheet, Input, Label, Pencil, Receipt, Skeleton, Ban } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { getLedgerEntry, voidLedgerEntry, type LedgerEntry } from "@/lib/ledger-api";
import { formatDay, formatMoment } from "@/lib/ledger-format";
import { EntrySheet, useRefreshLedger } from "./entry-sheet";
import { useLedger } from "./finance-shell";

const IMAGE = /\.(png|jpe?g|gif|webp|svg)(\?.*)?$/i;

function Row({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="grid grid-cols-[110px_1fr] gap-3 border-b border-border/60 py-2.5 text-[14px] last:border-b-0 sm:grid-cols-[140px_1fr]">
      <dt className="text-muted-foreground">{label}</dt>
      <dd className="min-w-0 break-words">{children}</dd>
    </div>
  );
}

/** One entry in full: everything recorded about it, its receipt, and what happened to it since (voided, or corrected by another). */
export function EntryDetail({ id, onClose, onOpenOther }: { id: string | null; onClose: () => void; onOpenOther: (id: string) => void }) {
  const { money, activityById, categoryById, methodById, lookups } = useLedger();
  const refresh = useRefreshLedger();
  const [voiding, setVoiding] = useState(false);
  const [reason, setReason] = useState("");
  // The entry being corrected is held here, not read from the detail query, so the correction form outlives the detail drawer closing.
  const [correcting, setCorrecting] = useState<LedgerEntry | null>(null);

  const { data: entry, isLoading, isError } = useQuery({ queryKey: ["ledger", "entry", id], queryFn: () => getLedgerEntry(id!), enabled: !!id });

  const doVoid = useMutation({
    mutationFn: () => voidLedgerEntry(id!, { reason: reason.trim() }),
    onSuccess: async () => { toast.success("Entry voided"); setVoiding(false); setReason(""); await refresh(); onClose(); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const isActive = entry?.status === "Active" && entry.kind === "Normal";
  const closedThrough = lookups.settings.closedThrough;
  const locked = !!entry && !!closedThrough && entry.entryDate <= closedThrough;
  const income = entry?.direction === "Income";

  return (
    <>
      <FormSheet open={!!id && !correcting} onClose={() => { if (!correcting) onClose(); }} formId="entry-detail" hideSubmit noDiscardPrompt cancelLabel="Close" size="lg"
        title={entry ? `${income ? "Income" : "Expense"} · ${formatDay(entry.entryDate)}` : "Entry"}
        description={entry?.kind === "Opening" ? "The balance the ledger started from." : entry?.description ?? undefined}>
        {isLoading && <div className="space-y-3"><Skeleton className="h-12 w-48" /><Skeleton className="h-40 w-full" /></div>}
        {isError && <p className="text-[14px] text-destructive">This entry couldn&apos;t be loaded.</p>}
        {entry && (
          <div className="space-y-5">
            <div>
              <p className={`text-[28px] font-bold tabular-nums leading-none ${entry.status === "Voided" ? "text-muted-foreground line-through" : ""}`}>
                {income ? "+" : "−"}{money(entry.amount)}
              </p>
              <div className="mt-2 flex flex-wrap gap-2">
                {entry.status === "Voided" ? <Badge variant="destructive">Voided</Badge> : entry.kind === "Opening" ? <Badge variant="info">Opening balance</Badge> : <Badge variant="success">Recorded</Badge>}
                {entry.correctsEntryId && <Badge variant="neutral">Replaces an earlier entry</Badge>}
              </div>
            </div>

            {entry.status === "Voided" && (
              <div className="border border-destructive/30 bg-destructive/5 p-3 text-[13.5px]">
                <p className="font-semibold">Voided{entry.voidedAt ? ` on ${formatMoment(entry.voidedAt)}` : ""}</p>
                <p className="mt-1 text-muted-foreground">{entry.voidReason}</p>
                {entry.replacedByEntryId && <button type="button" className="mt-2 text-[13px] font-semibold text-primary underline-offset-2 hover:underline" onClick={() => onOpenOther(entry.replacedByEntryId!)}>See the entry that replaced it</button>}
              </div>
            )}
            {entry.correctsEntryId && (
              <button type="button" className="text-[13px] font-semibold text-primary underline-offset-2 hover:underline" onClick={() => onOpenOther(entry.correctsEntryId!)}>See the entry this one replaced</button>
            )}

            <dl>
              {entry.activityId && <Row label="Activity">{activityById.get(entry.activityId)?.name ?? "—"}</Row>}
              {entry.categoryId && <Row label="Category">{categoryById.get(entry.categoryId)?.name ?? "—"}</Row>}
              {entry.methodId && <Row label="Paid by">{methodById.get(entry.methodId)?.name ?? "—"}</Row>}
              {entry.counterparty && <Row label={income ? "Received from" : "Paid to"}>{entry.counterparty}</Row>}
              {entry.description && <Row label="What for">{entry.description}</Row>}
              {entry.reference && <Row label="Reference">{entry.reference}</Row>}
              {entry.campaignTitle && <Row label="Fundraiser">{entry.campaignTitle}</Row>}
              <Row label="Recorded by">{entry.recordedByName ?? "A super admin"}</Row>
              <Row label="Recorded on">{formatMoment(entry.recordedAt)}</Row>
            </dl>

            {entry.proofUrl && (
              <div className="space-y-2">
                <p className="flex items-center gap-1.5 text-[13px] font-semibold"><Receipt size={14} />Receipt</p>
                {IMAGE.test(entry.proofUrl) ? (
                  <a href={entry.proofUrl} target="_blank" rel="noopener noreferrer" className="block border border-border bg-muted/30">
                    <img src={entry.proofUrl} alt="Receipt for this entry" className="max-h-[360px] w-full object-contain" />
                  </a>
                ) : (
                  <a href={entry.proofUrl} target="_blank" rel="noopener noreferrer" className="inline-block text-[13.5px] font-semibold text-primary underline-offset-2 hover:underline">Open the attached file</a>
                )}
              </div>
            )}

            {isActive && locked && (
              <p className="border-t border-border pt-4 text-[12.5px] text-muted-foreground">This entry is dated inside the closed books (through {formatDay(closedThrough!)}), so it can&apos;t be corrected or voided. <Link href="/finance/settings#closing" className="font-semibold text-primary underline-offset-2 hover:underline">Reopen the books</Link> if it has to change.</p>
            )}
            {isActive && !locked && (
              <div className="flex flex-wrap gap-2 border-t border-border pt-4">
                <Button variant="outline" size="sm" onClick={() => setCorrecting(entry)}><Pencil size={13} />Correct</Button>
                <Button variant="outline" size="sm" onClick={() => setVoiding(true)}><Ban size={13} />Void</Button>
                <p className="w-full text-[12.5px] text-muted-foreground">Entries are never edited or deleted. A correction voids this one and records another, and both stay in the history.</p>
              </div>
            )}
            {entry.kind === "Opening" && <p className="border-t border-border pt-4 text-[12.5px] text-muted-foreground">The opening balance is set in Settings.</p>}
          </div>
        )}
      </FormSheet>

      <ConfirmModal open={voiding} title="Void this entry?" variant="destructive" confirmLabel="Void entry" isLoading={doVoid.isPending}
        message="It stays in the history marked as voided, and no longer counts toward any total. This can't be undone."
        confirmDisabled={reason.trim().length < 3} onConfirm={() => doVoid.mutate()} onCancel={() => { setVoiding(false); setReason(""); }}>
        <div className="mt-3 space-y-2">
          <Label htmlFor="void-reason">Reason</Label>
          <Input id="void-reason" value={reason} maxLength={500} onChange={(e) => setReason(e.target.value)} placeholder="For example: recorded twice" autoFocus />
        </div>
      </ConfirmModal>

      <EntrySheet open={correcting !== null} onClose={() => setCorrecting(null)} direction={correcting?.direction ?? "Expense"} correcting={correcting}
        onSaved={() => { setCorrecting(null); onClose(); }} />
    </>
  );
}
