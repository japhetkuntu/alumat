"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import {
  Bookmark, Button, Check, ConfirmModal, Download, DropdownMenu, DropdownMenuCheckboxItem, DropdownMenuContent, DropdownMenuItem, DropdownMenuLabel,
  DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuSeparator, DropdownMenuTrigger, FormSheet, Input, Label, List, Skeleton, Trash2,
} from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { deleteLedgerView, getLedgerViews, requestLedgerExport, saveLedgerView, updateLedgerView, type LedgerSavedView } from "@/lib/ledger-api";
import { activeFilterCount, filtersFromParams, filtersToParams, filtersToReportParams, type LedgerFilters } from "@/lib/ledger-format";
import { setLedgerTablePrefs, useLedgerTablePrefs } from "@/lib/ledger-table-prefs";
import { useLedger } from "./finance-shell";

/** Whether a search is typed in or any filter is set, so there is something worth saving or exporting narrowly. */
function isNarrowed(f: LedgerFilters) {
  return f.search.trim() !== "" || activeFilterCount(f) > 0;
}

// ── Export ──────────────────────────────────────────────────────────────────

/** Asks for the ledger, narrowed exactly as the page is, as a file. It is built in the background and lands on the Reports page. */
export function ExportButton({ filters }: { filters: LedgerFilters }) {
  const { fyStartMonth } = useLedger();
  const router = useRouter();
  const request = useMutation({
    mutationFn: (format: "xlsx" | "csv") => requestLedgerExport(format, filtersToReportParams(filters, fyStartMonth)),
    onSuccess: () => toast.success("Preparing your ledger file", {
      description: isNarrowed(filters) ? "It holds what is listed now. It will be ready on the Reports page shortly." : "It holds every entry. It will be ready on the Reports page shortly.",
      action: { label: "Open reports", onClick: () => router.push("/reports") },
    }),
    onError: (e) => toast.error(handleApiError(e)),
  });
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="outline" disabled={request.isPending}><Download size={14} />Export</Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="w-64">
        <DropdownMenuLabel className="text-[12px] font-normal text-muted-foreground">
          {isNarrowed(filters) ? "Exports the entries listed now, in date order." : "Exports every entry, in date order."}
        </DropdownMenuLabel>
        <DropdownMenuItem onSelect={() => request.mutate("xlsx")}>Excel (.xlsx)</DropdownMenuItem>
        <DropdownMenuItem onSelect={() => request.mutate("csv")}>CSV (.csv)</DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

// ── Saved views ─────────────────────────────────────────────────────────────

/** A view's filters in the page's own canonical order, so two spellings of the same filters compare equal. */
function canonical(query: string) {
  return filtersToParams(filtersFromParams(new URLSearchParams(query))).toString();
}

export function SavedViews({ filters, onApply }: { filters: LedgerFilters; onApply: (f: LedgerFilters) => void }) {
  const qc = useQueryClient();
  const views = useQuery({ queryKey: ["ledger", "views"], queryFn: getLedgerViews, staleTime: 60_000 });
  const [saving, setSaving] = useState(false);
  const [managing, setManaging] = useState(false);
  const current = filtersToParams(filters).toString();
  const list = views.data ?? [];
  const active = list.find((v) => canonical(v.query) === current);
  const refresh = () => qc.invalidateQueries({ queryKey: ["ledger", "views"] });

  return (
    <>
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <Button variant="outline" className="shrink-0"><Bookmark size={14} />{active ? active.name : "Views"}</Button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="start" className="w-72">
          {views.isLoading ? <div className="space-y-2 p-2"><Skeleton className="h-4 w-40" /><Skeleton className="h-4 w-28" /></div>
            : list.length === 0 ? <p className="px-2 py-2 text-[13px] text-muted-foreground">No saved views yet. Set some filters, then save them to come back in one click.</p>
            : list.map((v) => (
              <DropdownMenuItem key={v.id} onSelect={() => onApply(filtersFromParams(new URLSearchParams(v.query)))} className="justify-between gap-3">
                <span className="truncate">{v.name}</span>{v.id === active?.id && <Check size={13} className="shrink-0 text-primary" aria-label="Showing now" />}
              </DropdownMenuItem>
            ))}
          <DropdownMenuSeparator />
          <DropdownMenuItem disabled={!isNarrowed(filters)} onSelect={() => setSaving(true)}>Save the current filters…</DropdownMenuItem>
          <DropdownMenuItem disabled={list.length === 0} onSelect={() => setManaging(true)}>Manage views…</DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
      <SaveViewSheet open={saving} onClose={() => setSaving(false)} query={current} taken={list.map((v) => v.name.toLowerCase())} onSaved={() => { void refresh(); }} />
      <ManageViews open={managing} onClose={() => setManaging(false)} views={list} currentQuery={current} canReplace={isNarrowed(filters)} onChanged={() => { void refresh(); }} />
    </>
  );
}

function SaveViewSheet({ open, onClose, query, taken, onSaved }: { open: boolean; onClose: () => void; query: string; taken: string[]; onSaved: () => void }) {
  // The form mounts fresh each time the sheet opens, so there is nothing to reset.
  return (
    <FormSheet open={open} onClose={onClose} formId="ledger-save-view" title="Save these filters" description="Everyone who manages the ledger will see this view in the list." submitLabel="Save view" noDiscardPrompt>
      {open && <SaveViewForm query={query} taken={taken} onDone={() => { onSaved(); onClose(); }} />}
    </FormSheet>
  );
}

function SaveViewForm({ query, taken, onDone }: { query: string; taken: string[]; onDone: () => void }) {
  const [name, setName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const save = useMutation({
    mutationFn: () => saveLedgerView({ name: name.trim(), query }),
    onSuccess: () => { toast.success("View saved"); onDone(); },
    onError: (e) => setError(handleApiError(e)),
  });
  const duplicate = taken.includes(name.trim().toLowerCase());
  return (
    <form id="ledger-save-view" className="space-y-4" onSubmit={(e) => { e.preventDefault(); setError(null); if (name.trim().length >= 2 && !duplicate) save.mutate(); }}>
      <div className="space-y-1.5">
        <Label htmlFor="ledger-view-name">Name</Label>
        <Input id="ledger-view-name" autoFocus maxLength={60} value={name} onChange={(e) => setName(e.target.value)} placeholder="For example: Expenses without a receipt" />
        {duplicate && <p className="text-[12.5px] text-destructive">You already have a view with that name.</p>}
        {error && <p role="alert" className="text-[12.5px] text-destructive">{error}</p>}
      </div>
      <p className="text-[12.5px] text-muted-foreground">It remembers your search and filters, not the entries. Opening it later shows whatever matches then.</p>
    </form>
  );
}

function ManageViews({ open, onClose, views, currentQuery, canReplace, onChanged }: {
  open: boolean; onClose: () => void; views: LedgerSavedView[]; currentQuery: string; canReplace: boolean; onChanged: () => void;
}) {
  const [removing, setRemoving] = useState<LedgerSavedView | null>(null);
  const replace = useMutation({
    mutationFn: (v: LedgerSavedView) => updateLedgerView(v.id, { name: v.name, query: currentQuery }),
    onSuccess: (v) => { toast.success(`“${v.name}” now uses the current filters`); onChanged(); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const remove = useMutation({
    mutationFn: (v: LedgerSavedView) => deleteLedgerView(v.id),
    onSuccess: () => { toast.success("View deleted"); setRemoving(null); onChanged(); },
    onError: (e) => { toast.error(handleApiError(e)); setRemoving(null); },
  });
  return (
    <>
      <FormSheet open={open} onClose={onClose} formId="ledger-manage-views" title="Saved views" description="Deleting a view never touches any entries." hideSubmit cancelLabel="Close" noDiscardPrompt>
        <ul className="divide-y divide-border border border-border" id="ledger-manage-views">
          {views.map((v) => (
            <li key={v.id} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2 px-4 py-3">
              <div className="min-w-0">
                <p className="truncate text-[14px] font-semibold">{v.name}</p>
                {v.byName && <p className="text-[12.5px] text-muted-foreground">Saved by {v.byName}</p>}
              </div>
              <div className="flex gap-2">
                <Button size="sm" variant="outline" disabled={!canReplace || replace.isPending} onClick={() => replace.mutate(v)}>Use current filters</Button>
                <Button size="sm" variant="ghost" aria-label={`Delete ${v.name}`} onClick={() => setRemoving(v)}><Trash2 size={14} /></Button>
              </div>
            </li>
          ))}
        </ul>
        {!canReplace && <p className="mt-3 text-[12.5px] text-muted-foreground">To change what a view shows, set the filters you want on the ledger first, then come back here.</p>}
      </FormSheet>
      <ConfirmModal open={removing !== null} title="Delete this view?" message={removing ? `“${removing.name}” will be removed for everyone. No entries are affected.` : ""}
        confirmLabel="Delete view" isLoading={remove.isPending} onConfirm={() => removing && remove.mutate(removing)} onCancel={() => setRemoving(null)} />
    </>
  );
}

// ── Density and columns ─────────────────────────────────────────────────────

/** How the table looks: row height and which optional columns show. Remembered in this browser. */
export function ViewOptions() {
  const prefs = useLedgerTablePrefs();
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="outline" className="shrink-0"><List size={14} />Table</Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="w-56">
        <DropdownMenuLabel className="text-[12px] font-normal text-muted-foreground">Row height</DropdownMenuLabel>
        <DropdownMenuRadioGroup value={prefs.density} onValueChange={(v) => setLedgerTablePrefs({ density: v === "compact" ? "compact" : "comfortable" })}>
          <DropdownMenuRadioItem value="comfortable" onSelect={(e) => e.preventDefault()}>Comfortable</DropdownMenuRadioItem>
          <DropdownMenuRadioItem value="compact" onSelect={(e) => e.preventDefault()}>Compact</DropdownMenuRadioItem>
        </DropdownMenuRadioGroup>
        <DropdownMenuSeparator />
        <DropdownMenuLabel className="text-[12px] font-normal text-muted-foreground">Columns</DropdownMenuLabel>
        <DropdownMenuCheckboxItem checked={prefs.showDate} onCheckedChange={(v) => setLedgerTablePrefs({ showDate: v === true })} onSelect={(e) => e.preventDefault()}>Date</DropdownMenuCheckboxItem>
        <DropdownMenuCheckboxItem checked={prefs.showDetails} onCheckedChange={(v) => setLedgerTablePrefs({ showDetails: v === true })} onSelect={(e) => e.preventDefault()}>Activity and category</DropdownMenuCheckboxItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
