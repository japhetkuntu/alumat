"use client";

import { useState } from "react";
import { toast } from "sonner";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { cn, Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, X } from "@alumni/ui";
import { Button, FormError, Input, Label, InstitutionAgreementBody, INSTITUTION_AGREEMENT_DATE } from "@alumni/ui";
import { acceptAgreement, getAgreementStatus } from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import { useAuth } from "@/hooks/use-auth";

/** Remembers that someone closed the "agreement has changed" notice, for this version only. */
const dismissKey = (version: string) => `agreement-notice-dismissed:${version}`;

/**
 * Asks the institution's Super Admin to read and accept the Institution Agreement. Other admins never see it.
 * An institution that has never accepted it gets a popup, and nothing else is usable until they accept or sign out.
 * One that accepted an earlier version only gets a notice at the top of the page, which can be closed.
 */
export function AgreementGate() {
  const { user, logout } = useAuth();
  const qc = useQueryClient();
  const [title, setTitle] = useState("");
  const [confirmed, setConfirmed] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [reading, setReading] = useState(false);
  const [dismissed, setDismissed] = useState<string | null>(null);

  const { data } = useQuery({
    queryKey: ["agreement-status"],
    queryFn: getAgreementStatus,
    enabled: user?.role === "SuperAdmin",
    staleTime: 5 * 60 * 1000,
    retry: 1,
  });

  const acceptMut = useMutation({
    mutationFn: () => acceptAgreement({ version: data!.currentVersion, title: title.trim() }),
    onSuccess: () => {
      toast.success("Thank you. The agreement has been recorded.");
      qc.invalidateQueries({ queryKey: ["agreement-status"] });
    },
    onError: (e) => setError(handleApiError(e)),
  });

  if (!data?.requiresAcceptance) return null;

  const updated = !!data.acceptedVersion;
  const version = data.currentVersion;

  if (updated && !reading) {
    if (dismissed === version || localStorage.getItem(dismissKey(version))) return null;
    return (
      <div role="status" className="flex items-center gap-3 border-b border-border bg-muted/40 px-4 py-2 sm:px-[26px]">
        <p className="min-w-0 flex-1 text-[13px] leading-snug">
          The Institution Agreement changed on {INSTITUTION_AGREEMENT_DATE}.{" "}
          <button type="button" onClick={() => setReading(true)} className="font-semibold text-primary underline-offset-2 hover:underline">See the new version</button>
        </p>
        <button type="button" aria-label="Close this notice" onClick={() => { localStorage.setItem(dismissKey(version), "1"); setDismissed(version); }}
          className="flex h-9 w-9 shrink-0 items-center justify-center text-muted-foreground hover:text-foreground">
          <X size={15} />
        </button>
      </div>
    );
  }

  // The first acceptance can't be skipped; a later one can be closed.
  const blockClose = (e: Event) => { if (!updated) e.preventDefault(); };

  return (
    <Dialog open onOpenChange={(open) => { if (!open && updated) setReading(false); }}>
      <DialogContent size="lg" className={cn("flex max-h-[90dvh] flex-col p-0", !updated && "[&>button:last-child]:hidden")} onEscapeKeyDown={blockClose} onPointerDownOutside={blockClose}>
        <div className="border-b p-5 sm:p-6" style={{ borderColor: "var(--border)" }}>
          <DialogHeader>
            <DialogTitle>Institution Agreement</DialogTitle>
            <DialogDescription>
              {updated ? "This has changed since your institution accepted it." : "Please read this and accept it on behalf of your institution."} Version dated {INSTITUTION_AGREEMENT_DATE}.
            </DialogDescription>
          </DialogHeader>
        </div>

        <div className="min-h-0 flex-1 overflow-y-auto p-5 sm:p-6">
          <InstitutionAgreementBody />
        </div>

        <div className="space-y-3 border-t p-5 sm:p-6" style={{ borderColor: "var(--border)" }}>
          <div className="space-y-1.5">
            <Label htmlFor="agreement-title" required>Your role at the institution</Label>
            <Input id="agreement-title" required placeholder="e.g. Chairperson, Secretary, Registrar" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={120} />
          </div>
          <label className="flex cursor-pointer items-start gap-2.5 text-[13px] leading-snug">
            <input type="checkbox" className="mt-0.5 h-4 w-4 shrink-0 accent-primary" checked={confirmed} onChange={(e) => setConfirmed(e.target.checked)} />
            <span>I am authorised to act for this institution, and I accept the Institution Agreement.</span>
          </label>
          <FormError message={error} />
          <div className="flex flex-wrap items-center justify-between gap-3">
            <button type="button" onClick={updated ? () => setReading(false) : logout} className="text-[12.5px] underline-offset-2 hover:underline" style={{ color: "var(--muted-foreground)" }}>{updated ? "Not now" : "Sign out instead"}</button>
            <Button disabled={!confirmed || !title.trim()} isLoading={acceptMut.isPending} loadingText="Saving…" onClick={() => { setError(null); acceptMut.mutate(); }}>
              Accept and continue
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
