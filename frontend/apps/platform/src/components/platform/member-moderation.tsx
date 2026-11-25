"use client";

import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import {
  Button, ConfirmModal, DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger, Input, Label, MoreHorizontal, Textarea,
} from "@alumni/ui";
import { banPlatformMember, deletePlatformMember, unbanPlatformMember } from "@/lib/platform-api";
import { handleApiError } from "@/lib/api-client";

export interface ModerationMember {
  id: string; firstName: string; lastName: string; email: string; status: string; institutionName: string;
}

type Action = "ban" | "unban" | "delete";

/**
 * Ban, reinstate and delete for one member, each behind its own confirmation. Deleting also needs the member's email typed back, so a
 * wrong row or a stray click cannot do it. Only SuperAdmins reach this (the API enforces it too); the caller decides whether to render it.
 * `menu` is a row's "more" menu; `buttons` sits in a page header. The dialogs live outside the menu so they survive it closing.
 */
export function MemberModeration({ member, layout }: { member: ModerationMember; layout: "menu" | "buttons" }) {
  const qc = useQueryClient();
  const [open, setOpen] = useState<Action | null>(null);
  const [reason, setReason] = useState("");
  const [typed, setTyped] = useState("");
  const name = `${member.firstName} ${member.lastName}`.trim();

  function close() { setOpen(null); setReason(""); setTyped(""); }
  function refresh() {
    qc.invalidateQueries({ queryKey: ["platform-members"] });
    qc.invalidateQueries({ queryKey: ["platform-member", member.id] });
  }

  const ban = useMutation({
    mutationFn: () => banPlatformMember(member.id, reason),
    onSuccess: () => { toast.success(`${name} is banned`, { description: "They can no longer sign in." }); refresh(); close(); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const unban = useMutation({
    mutationFn: () => unbanPlatformMember(member.id),
    onSuccess: () => { toast.success(`${name} is reinstated`); refresh(); close(); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const remove = useMutation({
    mutationFn: () => deletePlatformMember(member.id, typed),
    onSuccess: () => { toast.success("Member deleted", { description: "Their personal data has been removed." }); refresh(); close(); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  // A deleted account is a shell with nothing left to act on.
  if (member.status === "Deleted") return null;
  const banned = member.status === "Banned";
  const emailMatches = typed.trim().toLowerCase() === member.email.trim().toLowerCase();

  return (
    <>
      {layout === "menu" ? (
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button variant="ghost" size="sm" aria-label={`Actions for ${name}`} className="px-2"><MoreHorizontal size={16} /></Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="min-w-[170px]">
            {banned
              ? <DropdownMenuItem onSelect={() => setOpen("unban")}>Reinstate member</DropdownMenuItem>
              : <DropdownMenuItem destructive onSelect={() => setOpen("ban")}>Ban member</DropdownMenuItem>}
            <DropdownMenuItem destructive onSelect={() => setOpen("delete")}>Delete member</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      ) : (
        <div className="flex flex-wrap gap-2">
          {banned
            ? <Button variant="outline" onClick={() => setOpen("unban")}>Reinstate</Button>
            : <Button variant="outline" onClick={() => setOpen("ban")}>Ban</Button>}
          <Button variant="outline" className="text-destructive hover:text-destructive" onClick={() => setOpen("delete")}>Delete</Button>
        </div>
      )}

      <ConfirmModal
        open={open === "ban"}
        title={`Ban ${name}?`}
        message={`They will no longer be able to sign in to ${member.institutionName}. Nothing is deleted, and you can reinstate them later.`}
        confirmLabel="Ban member"
        isLoading={ban.isPending}
        onConfirm={() => ban.mutate()}
        onCancel={close}
      >
        <div className="space-y-1.5">
          <Label htmlFor="ban-reason" className="text-[13px] font-semibold">Reason <span className="font-normal text-muted-foreground">(optional)</span></Label>
          <Textarea id="ban-reason" rows={3} maxLength={500} value={reason} onChange={(e) => setReason(e.target.value)} placeholder="e.g. Fake sign-up" />
          <p className="text-[12px] text-muted-foreground">It is sent to the member, and {member.institutionName}&apos;s admins will see this ban in their audit log.</p>
        </div>
      </ConfirmModal>

      <ConfirmModal
        open={open === "unban"}
        title={`Reinstate ${name}?`}
        message={`They will be able to sign in to ${member.institutionName} again.`}
        confirmLabel="Reinstate"
        variant="default"
        isLoading={unban.isPending}
        onConfirm={() => unban.mutate()}
        onCancel={close}
      />

      <ConfirmModal
        open={open === "delete"}
        title={`Delete ${name}?`}
        message="This cannot be undone."
        confirmLabel="Delete member"
        isLoading={remove.isPending}
        confirmDisabled={!emailMatches}
        onConfirm={() => remove.mutate()}
        onCancel={close}
      >
        <div className="space-y-3 text-[13px]">
          <p>
            Their name, contact details, profile, messages and group memberships are removed and they can never sign in again. Payments and
            orders stay on {member.institutionName}&apos;s books as &ldquo;Former member&rdquo;.
          </p>
          <div className="space-y-1.5">
            <Label htmlFor="delete-confirm" className="text-[13px] font-semibold">Type <span className="break-all font-mono">{member.email}</span> to confirm</Label>
            <Input id="delete-confirm" autoComplete="off" spellCheck={false} value={typed} onChange={(e) => setTyped(e.target.value)} placeholder={member.email} />
          </div>
        </div>
      </ConfirmModal>
    </>
  );
}
