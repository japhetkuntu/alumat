"use client";

import { useMemo, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import axios from "axios";
import { toast } from "sonner";
import { Button, CheckOption, ConfirmModal, FormSelect, FormSheet, ImageUpload, Input, Label, Plus, SearchableSelect } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { getCampaigns, uploadFile, uploadImage } from "@/lib/institution-api";
import { createLedgerCategory, createLedgerEntry, voidLedgerEntry, type LedgerDirection, type LedgerEntry, type SaveLedgerEntry } from "@/lib/ledger-api";
import { decimalPlaces, formatDay, isoDate, nextDay, parseAmount } from "@/lib/ledger-format";
import { useLedger } from "./finance-shell";

/**
 * A category made while recording an entry. A new ledger has none, so the first entries are where an institution names what it raises and spends
 * on. It opens by itself while there are none to choose from, and otherwise sits behind a small link. Not a form: it lives inside the entry's form.
 */
function NewCategory({ direction, empty, onCreated }: { direction: LedgerDirection; empty: boolean; onCreated: (id: string) => void }) {
  const { refreshLookups } = useLedger();
  const [open, setOpen] = useState(false);
  const [name, setName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const create = useMutation({
    mutationFn: () => createLedgerCategory({ name: name.trim(), direction }),
    onSuccess: async (created) => { setName(""); setError(null); setOpen(false); await refreshLookups();
      // A tick later, once the select has taken the new option in: choosing it in the same pass makes the select clear itself.
      setTimeout(() => onCreated(created.id), 0);
    },
    onError: (e) => setError(handleApiError(e)),
  });
  const ready = name.trim().length >= 2 && !create.isPending;
  const submit = () => { if (ready) create.mutate(); };
  const kind = direction === "Income" ? "income" : "expense";
  if (!open && !empty) return <Button type="button" variant="ghost" size="sm" className="-ml-2 h-8 px-2 text-[13px]" onClick={() => setOpen(true)}><Plus size={13} />New category</Button>;
  return (
    <div className="space-y-1.5">
      {empty && <p className="text-[13px] text-muted-foreground">No {kind} categories yet. Name the first one, for example {direction === "Income" ? "Dues or Sponsorship" : "Venue or Catering"}.</p>}
      <div className="flex gap-2">
        <Input aria-label={`New ${kind} category`} value={name} maxLength={80} className="h-10" placeholder={`Name an ${kind} category`} autoFocus={!empty}
          onChange={(e) => { setName(e.target.value); setError(null); }} onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); submit(); } }} error={!!error} />
        <Button type="button" variant="outline" disabled={!ready} onClick={submit}><Plus size={14} />Add</Button>
      </div>
      {error && <p role="alert" className="text-[12.5px] text-destructive">{error}</p>}
    </div>
  );
}

const REMEMBER_KEY = "ledger:last-entry";

interface Remembered { activityId?: string; categoryId?: Record<string, string>; methodId?: string; date?: string }
function readRemembered(): Remembered {
  try { return JSON.parse(localStorage.getItem(REMEMBER_KEY) ?? "{}") as Remembered; } catch { return {}; }
}

/** What the form hands up when it is valid: the entry, a receipt still to upload, and what to do after saving. */
interface Submission { body: SaveLedgerEntry; file: File | null; reason: string; another: boolean }

export interface EntrySheetProps {
  open: boolean;
  onClose: () => void;
  direction: LedgerDirection;
  /** Pre-selects an activity, for the Add button on an activity's own page. */
  activityId?: string;
  /** Set to correct an entry: saving voids it (with the reason typed here) and records this one in its place. */
  correcting?: LedgerEntry | null;
  onSaved?: (entry: LedgerEntry) => void;
}

/** Everything that changes after an entry is saved: the list, the totals, the summary and the activity figures. */
export function useRefreshLedger() {
  const qc = useQueryClient();
  return () => Promise.all([
    qc.invalidateQueries({ queryKey: ["ledger", "entries"] }),
    qc.invalidateQueries({ queryKey: ["ledger", "summary"] }),
    qc.invalidateQueries({ queryKey: ["ledger", "activities"] }),
    qc.invalidateQueries({ queryKey: ["ledger", "activity"] }),
    qc.invalidateQueries({ queryKey: ["ledger", "budget"] }),
    qc.invalidateQueries({ queryKey: ["ledger", "lookups"] }),
  ]);
}

/**
 * The sheet around the form: it owns saving, the server's error and the duplicate warning. The fields live in {@link EntryForm},
 * which mounts fresh every time the sheet opens (or after "add another"), so there is never leftover text from the last entry.
 */
export function EntrySheet({ open, onClose, direction, activityId, correcting, onSaved }: EntrySheetProps) {
  const { lookups, money } = useLedger();
  const refresh = useRefreshLedger();
  const [error, setError] = useState<string | null>(null);
  const [duplicate, setDuplicate] = useState<{ message: string; submission: Submission } | null>(null);
  const [round, setRound] = useState(0);
  const isIncome = direction === "Income";

  const save = useMutation({
    mutationFn: async (s: Submission & { allowDuplicate: boolean }) => {
      // Uploaded once: if the duplicate warning sends the same entry back, the receipt is already stored.
      if (s.file) {
        s.body.proofUrl = (s.file.type.startsWith("image/") ? await uploadImage(s.file) : await uploadFile(s.file)).url;
        s.file = null;
      }
      const body = { ...s.body, allowDuplicate: s.allowDuplicate };
      return correcting ? voidLedgerEntry(correcting.id, { reason: s.reason, replacement: body }) : createLedgerEntry(body);
    },
    onSuccess: async (entry, s) => {
      localStorage.setItem(REMEMBER_KEY, JSON.stringify({
        activityId: s.body.activityId, methodId: s.body.methodId, date: s.body.entryDate,
        categoryId: { ...readRemembered().categoryId, [direction]: s.body.categoryId },
      } satisfies Remembered));
      await refresh();
      onSaved?.(entry);
      if (s.another && !correcting) {
        toast.success(`${isIncome ? "Income" : "Expense"} of ${money(s.body.amount)} recorded`);
        setError(null); setRound((r) => r + 1);
      } else {
        toast.success(correcting ? "Entry corrected" : `${isIncome ? "Income" : "Expense"} of ${money(s.body.amount)} recorded`);
        close();
      }
    },
    onError: (e, s) => {
      if (axios.isAxiosError(e) && e.response?.status === 409) setDuplicate({ message: handleApiError(e), submission: s });
      else setError(handleApiError(e));
    },
  });

  const close = () => { setError(null); setDuplicate(null); onClose(); };
  const noActivities = !lookups.activities.some((a) => a.status === "Open");

  return (
    <>
      <FormSheet
        open={open} onClose={close} formId="ledger-entry-form" size="lg"
        title={correcting ? "Correct this entry" : isIncome ? "Record income" : "Record an expense"}
        description={correcting ? "The original is voided and kept in the history, and this one is recorded in its place." : isIncome ? "Money your institution received." : "Money your institution spent."}
        submitLabel={correcting ? "Void and replace" : "Save"} savingLabel="Saving" saving={save.isPending} error={error} submitDisabled={noActivities}
      >
        <EntryForm key={`${correcting?.id ?? "new"}:${direction}:${round}`} direction={direction} activityId={activityId} correcting={correcting ?? null}
          onSubmit={(s) => { setError(null); save.mutate({ ...s, allowDuplicate: false }); }} />
      </FormSheet>

      <ConfirmModal
        open={duplicate !== null} variant="default" title="This looks like an entry you already have"
        message={duplicate?.message ?? ""} confirmLabel="Record it anyway" cancelLabel="Go back" isLoading={save.isPending}
        onConfirm={() => { const d = duplicate; setDuplicate(null); if (d) save.mutate({ ...d.submission, allowDuplicate: true }); }} onCancel={() => setDuplicate(null)}
      />
    </>
  );
}

function EntryForm({ direction, activityId, correcting, onSubmit }: { direction: LedgerDirection; activityId?: string; correcting: LedgerEntry | null; onSubmit: (s: Submission) => void }) {
  const { lookups, currency, decimals } = useLedger();
  const closedThrough = lookups.settings.closedThrough;
  const settings = lookups.settings;
  const isIncome = direction === "Income";
  const today = isoDate(new Date());

  // The first values: the entry being corrected, or the last choices made (so the same activity, category, method and date carry over).
  const [init] = useState(() => {
    if (correcting) {
      return {
        activity: correcting.activityId ?? "", category: correcting.categoryId ?? "", method: correcting.methodId ?? "", amount: String(correcting.amount), date: correcting.entryDate,
        counterparty: correcting.counterparty ?? "", description: correcting.description ?? "", reference: correcting.reference ?? "", proofUrl: correcting.proofUrl ?? "", campaign: correcting.campaignId ?? "",
      };
    }
    const last = readRemembered();
    const remembered = activityId ?? last.activityId;
    const cat = last.categoryId?.[direction];
    return {
      activity: lookups.activities.some((a) => a.id === remembered && a.status === "Open") ? remembered! : "",
      category: lookups.categories.some((c) => c.id === cat && !c.isRetired && c.direction === direction) ? cat! : "",
      method: lookups.methods.some((m) => m.id === last.methodId && !m.isRetired) ? last.methodId! : "",
      amount: "", date: last.date && last.date <= today && !(closedThrough && last.date <= closedThrough) ? last.date : today,
      counterparty: "", description: "", reference: "", proofUrl: "", campaign: "",
    };
  });

  const [activity, setActivity] = useState(init.activity);
  const [category, setCategory] = useState(init.category);
  const [method, setMethod] = useState(init.method);
  const [amount, setAmount] = useState(init.amount);
  const [date, setDate] = useState(init.date);
  const [counterparty, setCounterparty] = useState(init.counterparty);
  const [description, setDescription] = useState(init.description);
  const [reference, setReference] = useState(init.reference);
  const [proofUrl, setProofUrl] = useState(init.proofUrl);
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [campaign, setCampaign] = useState(init.campaign);
  const [reason, setReason] = useState("");
  const [another, setAnother] = useState(false);
  const [touched, setTouched] = useState(false);

  const { data: campaigns } = useQuery({
    queryKey: ["ledger", "campaign-options"],
    queryFn: async () => (await getCampaigns(1, 100)).results,
    enabled: isIncome, staleTime: 5 * 60_000,
  });

  const activityOptions = useMemo(() => lookups.activities
    .filter((a) => a.status === "Open" || a.id === correcting?.activityId)
    .map((a) => ({ value: a.id, label: a.status === "Closed" ? `${a.name} (closed)` : a.name })), [lookups.activities, correcting?.activityId]);
  const categoryOptions = useMemo(() => lookups.categories
    .filter((c) => c.direction === direction && (!c.isRetired || c.id === correcting?.categoryId))
    .map((c) => ({ value: c.id, label: c.name })), [lookups.categories, direction, correcting?.categoryId]);
  const methodOptions = useMemo(() => [{ value: "none", label: "Not recorded" }, ...lookups.methods
    .filter((m) => !m.isRetired || m.id === correcting?.methodId).map((m) => ({ value: m.id, label: m.name }))], [lookups.methods, correcting?.methodId]);
  const campaignOptions = useMemo(() => [{ value: "", label: "Not from a fundraiser" }, ...(campaigns ?? []).map((c) => ({ value: c.id, label: c.title }))], [campaigns]);

  const amountValue = parseAmount(amount);
  const amountProblem = amount.trim() === "" ? "Enter the amount"
    : amountValue === null || amountValue <= 0 ? "Enter an amount greater than zero"
    : decimalPlaces(amount) > decimals ? (decimals === 0 ? `${currency} has no decimal places` : `${currency} has at most ${decimals} decimal places`) : null;
  const proofRequired = !isIncome && (settings.proofRule === "ExpensesAlways" || (settings.proofRule === "ExpensesAboveThreshold" && amountValue !== null && amountValue >= (settings.proofThreshold ?? Infinity)));
  const hasProof = !!proofFile || proofUrl.trim() !== "";
  const problems = {
    activity: activity ? null : "Choose the activity this belongs to",
    category: category ? null : "Choose a category",
    amount: amountProblem,
    date: !date ? "Choose a date" : date > today ? "The date can't be in the future" : closedThrough && date <= closedThrough ? `The books are closed through ${formatDay(closedThrough)}` : null,
    proof: proofRequired && !hasProof ? "Attach a receipt for this expense" : null,
    reason: correcting && reason.trim().length < 3 ? "Say why this entry is being corrected" : null,
  };
  const firstProblem = Object.values(problems).find(Boolean) ?? null;
  const show = (key: keyof typeof problems) => (touched ? problems[key] : null);
  const noActivities = !lookups.activities.some((a) => a.status === "Open");

  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    setTouched(true);
    if (firstProblem) return;
    onSubmit({
      file: proofFile, reason: reason.trim(), another,
      body: {
        direction, activityId: activity, categoryId: category, methodId: method && method !== "none" ? method : undefined,
        amount: amountValue!, entryDate: date, counterparty: counterparty.trim() || undefined, description: description.trim() || undefined,
        reference: reference.trim() || undefined, proofUrl: proofUrl.trim() || undefined, campaignId: isIncome && campaign ? campaign : undefined,
      },
    });
  };

  // A receipt copied from a phone or a screenshot can be pasted straight into the form.
  const onPaste = (e: React.ClipboardEvent) => {
    const file = Array.from(e.clipboardData.files).find((f) => f.type.startsWith("image/"));
    if (file) { e.preventDefault(); setProofFile(file); toast.success("Receipt added from the clipboard"); }
  };

  return (
    <form id="ledger-entry-form" onSubmit={submit} onPaste={onPaste} className="space-y-5" noValidate>
      {noActivities && (
        <p className="border border-warning/40 bg-warning/5 px-3 py-2 text-[13px]">Every entry belongs to an activity. Add one under Activities first, for example &ldquo;Homecoming 2027&rdquo; or &ldquo;Running costs&rdquo;.</p>
      )}

      <div className="grid gap-4 sm:grid-cols-2">
        <div className="space-y-2">
          <Label htmlFor="entry-amount">Amount</Label>
          <div className="relative">
            <span className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[13px] font-semibold text-muted-foreground">{currency}</span>
            <Input id="entry-amount" className="pl-14 text-right tabular-nums" inputMode="decimal" autoFocus value={amount} onChange={(e) => setAmount(e.target.value)} placeholder={decimals ? `0.${"0".repeat(decimals)}` : "0"} error={!!show("amount")} />
          </div>
          {show("amount") && <p role="alert" className="text-[12.5px] text-destructive">{show("amount")}</p>}
        </div>
        <div className="space-y-2">
          <Label htmlFor="entry-date">Date</Label>
          <Input id="entry-date" type="date" min={closedThrough ? nextDay(closedThrough) : undefined} max={today} value={date} onChange={(e) => setDate(e.target.value)} error={!!show("date")} />
          {show("date") ? <p role="alert" className="text-[12.5px] text-destructive">{show("date")}</p> : closedThrough ? <p className="text-[12.5px] text-muted-foreground">Books closed through {formatDay(closedThrough)}.</p> : null}
        </div>
      </div>

      <div className="space-y-2">
        <Label htmlFor="entry-activity">Activity</Label>
        <SearchableSelect id="entry-activity" value={activity} onValueChange={setActivity} options={activityOptions} placeholder="Which activity is this for?" searchPlaceholder="Search activities" error={!!show("activity")} />
        {show("activity") && <p role="alert" className="text-[12.5px] text-destructive">{show("activity")}</p>}
      </div>

      <div className="grid gap-4 sm:grid-cols-2">
        <div className="space-y-2">
          <Label htmlFor="entry-category">Category</Label>
          <FormSelect id="entry-category" fullWidth value={categoryOptions.some((o) => o.value === category) ? category : ""} onValueChange={setCategory} options={categoryOptions} placeholder="Choose" error={!!show("category")} />
          {show("category") && <p role="alert" className="text-[12.5px] text-destructive">{show("category")}</p>}
          <NewCategory direction={direction} empty={categoryOptions.length === 0} onCreated={setCategory} />
        </div>
        <div className="space-y-2">
          <Label htmlFor="entry-method">How it was paid</Label>
          <FormSelect id="entry-method" fullWidth value={method || "none"} onValueChange={setMethod} options={methodOptions} />
        </div>
      </div>

      <div className="space-y-2">
        <Label htmlFor="entry-counterparty">{isIncome ? "Received from" : "Paid to"} <span className="font-normal text-muted-foreground">(optional)</span></Label>
        <Input id="entry-counterparty" value={counterparty} maxLength={160} onChange={(e) => setCounterparty(e.target.value)} placeholder={isIncome ? "A person or organisation" : "A supplier or person"} />
      </div>

      <div className="space-y-2">
        <Label htmlFor="entry-description">What it was for <span className="font-normal text-muted-foreground">(optional)</span></Label>
        <Input id="entry-description" value={description} maxLength={500} onChange={(e) => setDescription(e.target.value)} />
      </div>

      <div className="space-y-2">
        <Label>Receipt or proof {proofRequired ? <span className="font-normal text-destructive">(required)</span> : <span className="font-normal text-muted-foreground">(optional)</span>}</Label>
        <ImageUpload file={proofFile} existingUrl={proofUrl || undefined} onChange={setProofFile} onClearExisting={() => setProofUrl("")} label="Add a photo or PDF, or paste one" accept="image/*,application/pdf" />
        {show("proof") && <p role="alert" className="text-[12.5px] text-destructive">{show("proof")}</p>}
      </div>

      <div className="grid gap-4 sm:grid-cols-2">
        <div className="space-y-2">
          <Label htmlFor="entry-reference">Reference <span className="font-normal text-muted-foreground">(optional)</span></Label>
          <Input id="entry-reference" value={reference} maxLength={120} onChange={(e) => setReference(e.target.value)} placeholder="Receipt or transaction number" />
        </div>
        {isIncome && (
          <div className="space-y-2">
            <Label htmlFor="entry-campaign">Fundraiser <span className="font-normal text-muted-foreground">(optional)</span></Label>
            <SearchableSelect id="entry-campaign" value={campaign} onValueChange={setCampaign} options={campaignOptions} placeholder="Not from a fundraiser" searchPlaceholder="Search fundraisers" />
          </div>
        )}
      </div>

      {correcting && (
        <div className="space-y-2 border-t border-border pt-5">
          <Label htmlFor="entry-reason">Why is it being corrected?</Label>
          <Input id="entry-reason" value={reason} maxLength={500} onChange={(e) => setReason(e.target.value)} placeholder="For example: amount mistyped" error={!!show("reason")} />
          {show("reason") && <p role="alert" className="text-[12.5px] text-destructive">{show("reason")}</p>}
        </div>
      )}

      {!correcting && <CheckOption id="entry-another" checked={another} onChange={setAnother} label="Add another after saving" hint="Keeps the activity, category, method and date, and clears the rest." />}
    </form>
  );
}
