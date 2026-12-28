"use client";

import { useState } from "react";
import { toast } from "sonner";
import { useMutation, useQuery, useQueryClient, type QueryClient } from "@tanstack/react-query";
import { ConfirmModal } from "@alumni/ui";
import { ReportButton } from "@/components/member/report-button";
import { useFeatures } from "@/components/member/member-layout";
import { useAuth } from "@/hooks/use-auth";
import { blockMember, getBlockedMembers, unblockMember } from "@/lib/member-api";
import { handleApiError } from "@/lib/api-client";

/** Everything that shows other members or what they wrote, so a block or unblock shows at once. */
export function refreshAfterBlockChange(qc: QueryClient) {
  for (const key of ["intro-blocked", "intro-state", "intros", "intro-summary", "m-forum-threads", "m-forum-thread", "m-home-feed", "event-attendees"])
    void qc.invalidateQueries({ queryKey: [key] });
}

const quiet = "min-h-11 text-[13px] font-medium text-muted-foreground underline-offset-2 hover:text-foreground hover:underline";

/** Report or block, at the foot of another member's profile. Nothing on your own. */
export function MemberSafetyActions({ memberId, name, onBlocked }: { memberId: string; name: string; onBlocked?: () => void }) {
  const { user } = useAuth();
  const qc = useQueryClient();
  const [confirming, setConfirming] = useState(false);
  const introductionsOn = useFeatures().enabled("Introductions");
  const other = !!user && user.id !== memberId;
  const { data: blocked } = useQuery({ queryKey: ["intro-blocked"], queryFn: getBlockedMembers, enabled: other, retry: false });
  const isBlocked = blocked?.some((p) => p.id === memberId) ?? false;

  const block = useMutation({
    mutationFn: () => blockMember(memberId, introductionsOn),
    onSuccess: () => { setConfirming(false); refreshAfterBlockChange(qc); toast.success(`${name} is blocked.`); onBlocked?.(); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const unblock = useMutation({
    mutationFn: () => unblockMember(memberId, introductionsOn),
    onSuccess: () => { refreshAfterBlockChange(qc); toast.success(`${name} is unblocked.`); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  if (!other) return null;
  const first = name.split(" ")[0] || "This member";
  return (
    <div className="flex flex-wrap items-center gap-x-6 border-t border-border pt-2">
      <ReportButton entityType="Member" entityId={memberId} entityTitle={name} label="Report profile" title="Report this profile" note={`${first} isn't told.`} className={quiet} />
      {/* With introductions on, the panel above already says they are blocked and offers to undo it. */}
      {isBlocked
        ? !introductionsOn && <button type="button" className={quiet} disabled={unblock.isPending} onClick={() => unblock.mutate()}>{unblock.isPending ? "Unblocking…" : "Unblock member"}</button>
        : <button type="button" className={quiet} onClick={() => setConfirming(true)}>Block member</button>}
      <ConfirmModal
        open={confirming}
        title={`Block ${name}?`}
        message={`You won't see each other's forum threads or replies, and neither of you can message or ask for an introduction. ${first} isn't told. You can unblock them from your profile page.`}
        confirmLabel="Block"
        isLoading={block.isPending}
        onConfirm={() => block.mutate()}
        onCancel={() => setConfirming(false)}
      />
    </div>
  );
}
