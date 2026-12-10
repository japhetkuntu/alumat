"use client";

import { useState } from "react";
import { toast } from "sonner";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Badge, Button, FormError, Landmark } from "@alumni/ui";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@alumni/ui";
import { SettlementAccountFields, type SettlementAccountValue } from "@alumni/ui";
import {
  getCampaignPayoutAccount, submitCampaignPayoutAccount, getBatchPayoutBanks, resolveBatchPayoutAccount,
  type CampaignPayoutAccount,
} from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import type { Campaign } from "@/types";

const tail = (n?: string | null) => (n ? `····${n.slice(-4)}` : null);

/**
 * Where this fundraiser's money goes when it has an account of its own. Shown only once the platform has allowed it for the
 * institution, or when one is already set up. Only a super admin can send one, and the platform approves it before it is used.
 */
export function FundraiserAccountPanel({ campaign }: { campaign: Campaign }) {
  const { data } = useQuery({
    queryKey: ["campaign-payout-account", campaign.id],
    queryFn: () => getCampaignPayoutAccount(campaign.id),
    enabled: !campaign.isMembershipCampaign,
  });
  const [open, setOpen] = useState(false);

  if (campaign.isMembershipCampaign || !data) return null;
  if (!data.enabled && data.payoutStatus === "None") return null;

  const live = data.payoutStatus === "Approved" && !!data.settlementAccountNumber;
  const waiting = !!data.pendingAccountNumber;
  const badge = live ? <Badge variant="success">Own account</Badge>
    : waiting ? <Badge variant="warning">Waiting for approval</Badge>
    : data.payoutStatus === "Rejected" ? <Badge variant="destructive">Needs changes</Badge>
    : <Badge variant="neutral">Usual account</Badge>;

  return (
    <div className="flex items-start gap-3 border border-border bg-card p-4 sm:p-5">
      <Landmark size={18} className="mt-0.5 shrink-0 text-muted-foreground" aria-hidden="true" />
      <div className="min-w-0 flex-1 space-y-2">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <p className="text-sm font-semibold">Where the money goes</p>
          <div className="flex items-center gap-2">
            {badge}
            {data.canSubmit && (
              <button type="button" onClick={() => setOpen(true)} className="whitespace-nowrap text-[12.5px] font-semibold text-accent hover:underline">
                {live || waiting ? "Change" : "Set up its own account"}
              </button>
            )}
          </div>
        </div>
        {live ? (
          <p className="text-[13px]">
            <span className="font-medium">{data.settlementAccountName}</span>
            <span className="text-muted-foreground"> · {[data.settlementBankName, tail(data.settlementAccountNumber)].filter(Boolean).join(" ")}</span>
          </p>
        ) : (
          <p className="text-[13px] text-muted-foreground">
            Payments go into the usual account: its group&apos;s or year group&apos;s when it has one, otherwise the institution&apos;s.
          </p>
        )}
        {waiting && (
          <p className="text-[12.5px] text-muted-foreground">
            Sent for approval: {data.pendingAccountName} · {[data.pendingBankName, tail(data.pendingAccountNumber)].filter(Boolean).join(" ")}.
            {live ? " The current account keeps receiving payments until then." : " Until then, payments use the usual account."}
          </p>
        )}
        {!waiting && data.payoutStatus === "Rejected" && (
          <p className="text-[12.5px] text-muted-foreground">Not approved{data.decisionNote ? `: ${data.decisionNote}` : ""}. Check the details and send them again.</p>
        )}
        {!data.enabled && (
          <p className="text-[12.5px] text-muted-foreground">Accounts for single fundraisers have been turned off for your institution, so this can&apos;t change. An approved account keeps working.</p>
        )}
        {data.enabled && !data.canSubmit && campaign.status === "Active" && (
          <p className="text-[12.5px] text-muted-foreground">Only a super admin can set up or change this account.</p>
        )}
      </div>
      {open && <FundraiserAccountDialog campaign={campaign} current={data} onClose={() => setOpen(false)} />}
    </div>
  );
}

function FundraiserAccountDialog({ campaign, current, onClose }: { campaign: Campaign; current: CampaignPayoutAccount; onClose: () => void }) {
  const [value, setValue] = useState<SettlementAccountValue>({
    settlementBankCode: "",
    settlementBankName: current.pendingBankName ?? current.settlementBankName ?? "",
    settlementAccountNumber: current.pendingAccountNumber ?? current.settlementAccountNumber ?? "",
    settlementAccountName: current.pendingAccountName ?? current.settlementAccountName ?? "",
  });
  const [formError, setFormError] = useState<string | null>(null);
  const qc = useQueryClient();
  const mut = useMutation({
    onMutate: () => setFormError(null),
    mutationFn: () => submitCampaignPayoutAccount(campaign.id, value),
    onSuccess: (updated) => {
      qc.setQueryData(["campaign-payout-account", campaign.id], updated);
      toast.success("Sent to the platform for approval");
      onClose();
    },
    onError: (e) => { const message = handleApiError(e); setFormError(message); toast.error(message); },
  });

  return (
    <Dialog open onOpenChange={(v) => !v && onClose()}>
      <DialogContent className="max-w-lg">
        <DialogHeader><DialogTitle>Own account: {campaign.title}</DialogTitle></DialogHeader>
        <p className="text-[13px] text-muted-foreground">
          Payments to this fundraiser will go into this account instead of the usual one. The platform checks it first, and nothing changes until it is approved.
        </p>
        <SettlementAccountFields value={value} onChange={setValue} getBanks={getBatchPayoutBanks} resolveAccount={resolveBatchPayoutAccount} />
        <FormError message={formError} className="mt-3" />
        <DialogFooter>
          <Button variant="outline" onClick={onClose}>Cancel</Button>
          <Button
            disabled={!value.settlementBankCode || !value.settlementAccountNumber || !value.settlementAccountName}
            isLoading={mut.isPending}
            onClick={() => mut.mutate()}
          >
            Send for approval
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
