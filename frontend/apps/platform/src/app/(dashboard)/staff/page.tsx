"use client";

import { LoadError } from "@alumni/ui";
import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Card } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { Table, TableBody, TableCell, TableEmpty, TableHead, TableHeader, TableRow, TableSkeleton } from "@alumni/ui";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@alumni/ui";
import { FormError } from "@alumni/ui";
import { createPlatformStaff, getPlatformStaff, resetStaffMfa, updatePlatformStaff, type PlatformStaffItem } from "@/lib/platform-api";
import { handleApiError } from "@/lib/api-client";
import { useAuth } from "@/hooks/use-auth";
import { PageHeading } from "@/components/platform/page-heading";

export default function PlatformStaffPage() {
  const { isSuperAdmin, user } = useAuth();
  const queryClient = useQueryClient();
  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["platform-staff"],
    queryFn: () => getPlatformStaff({ pageSize: 100 }),
  });
  const staff = data?.results ?? [];

  const [inviteOpen, setInviteOpen] = useState(false);
  const [inviteForm, setInviteForm] = useState({ name: "", email: "", password: "", role: "Support", team: "", reportsToStaffId: "" });
  const [inviteError, setInviteError] = useState<string | null>(null);

  const [manageTarget, setManageTarget] = useState<PlatformStaffItem | null>(null);
  const [confirmReset, setConfirmReset] = useState(false);

  const createMutation = useMutation({
    mutationFn: () => createPlatformStaff({ ...inviteForm, reportsToStaffId: inviteForm.role === "Representative" ? inviteForm.reportsToStaffId || undefined : undefined }),
    onSuccess: () => {
      toast.success("Staff member invited");
      queryClient.invalidateQueries({ queryKey: ["platform-staff"] });
      setInviteOpen(false);
      setInviteForm({ name: "", email: "", password: "", role: "Support", team: "", reportsToStaffId: "" });
      setInviteError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setInviteError(msg);
      toast.error(msg);
    },
  });

  const updateMutation = useMutation({
    mutationFn: (vars: { id: string; isDisabled: boolean }) =>
      updatePlatformStaff(vars.id, {
        name: manageTarget!.name,
        role: manageTarget!.role,
        team: manageTarget!.team ?? undefined,
        isDisabled: vars.isDisabled,
        // Sent back as it is, so turning access on or off never changes who someone reports to.
        reportsToStaffId: manageTarget!.reportsToStaffId ?? undefined,
      }),
    onSuccess: () => {
      toast.success("Staff member updated");
      queryClient.invalidateQueries({ queryKey: ["platform-staff"] });
      setManageTarget(null);
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const resetMfaMutation = useMutation({
    mutationFn: (id: string) => resetStaffMfa(id),
    onSuccess: () => {
      toast.success("Two-step sign-in reset", { description: "They are signed out and set it up again next time they sign in." });
      queryClient.invalidateQueries({ queryKey: ["platform-staff"] });
      setManageTarget(null);
      setConfirmReset(false);
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const activeCount = staff.filter((s) => !s.isDisabled).length;
  const disabledCount = staff.filter((s) => s.isDisabled).length;

  if (!isSuperAdmin) {
    return (
      <div className="p-4 sm:p-8 lg:p-12">
        <h1 className="text-2xl font-bold">Unauthorized</h1>
        <p className="text-muted-foreground mt-2">Only SuperAdmin users can access platform staff management.</p>
      </div>
    );
  }

  return (
    <div className="p-4 sm:p-7 max-w-[1500px]">
      <PageHeading title="Platform staff" description="Manage internal access, roles, and accountability.">
        <Button onClick={() => setInviteOpen(true)}>Invite staff member</Button>
      </PageHeading>

      <Card>
        <div className="px-5 py-4 border-b border-border">
          <p className="text-[14px] font-semibold">Staff access</p>
          <p className="text-[12px] text-muted-foreground">
            {isLoading ? "Loading…" : <>{activeCount} active &middot; {disabledCount} disabled</>}
          </p>
        </div>
        <Table stackOnMobile>
          <TableHeader>
            <TableRow>
              <TableHead>Staff member</TableHead>
              <TableHead>Team</TableHead>
              <TableHead>Role</TableHead>
              <TableHead>Status</TableHead>
              <TableHead>MFA</TableHead>
              <TableHead>Last active</TableHead>
              <TableHead />
            </TableRow>
          </TableHeader>
          <TableBody>
            {isLoading && <TableSkeleton rows={6} cols={7} />}
            {isError && <tr><td colSpan={7}><LoadError className="py-10" onRetry={() => refetch()} /></td></tr>}
            {!isLoading && !isError && staff.length === 0 && <TableEmpty title="No platform staff yet" colSpan={7} />}
            {staff.map((s) => (
              <TableRow key={s.id}>
                <TableCell>
                  <div className="flex items-center gap-3">
                    <UserAvatar name={s.name} size="sm" />
                    <div>
                      <p className="font-semibold">{s.name}</p>
                      <p className="text-[12px] text-muted-foreground">{s.email}</p>
                    </div>
                  </div>
                </TableCell>
                <TableCell>{s.team ?? "—"}</TableCell>
                <TableCell>{s.role}</TableCell>
                <TableCell><Badge variant={s.isDisabled ? "neutral" : "success"}>{s.isDisabled ? "Disabled" : "Active"}</Badge></TableCell>
                <TableCell>{s.mfa ? "On" : "Not set up"}</TableCell>
                <TableCell>{s.lastActiveAt ? new Date(s.lastActiveAt).toLocaleString() : "Never"}</TableCell>
                <TableCell>
                  <Button size="sm" variant="outline" onClick={() => setManageTarget(s)}>Manage</Button>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </Card>

      <Dialog open={inviteOpen} onOpenChange={(open) => { setInviteOpen(open); if (!open) setInviteError(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Invite staff member</DialogTitle>
          </DialogHeader>
          <div className="space-y-4 mt-2">
            <div className="space-y-1.5">
              <Label>Name</Label>
              <Input value={inviteForm.name} onChange={(e) => setInviteForm((f) => ({ ...f, name: e.target.value }))} />
            </div>
            <div className="space-y-1.5">
              <Label>Email</Label>
              <Input type="email" value={inviteForm.email} onChange={(e) => setInviteForm((f) => ({ ...f, email: e.target.value }))} />
            </div>
            <div className="space-y-1.5">
              <Label>Temporary password</Label>
              <Input type="password" value={inviteForm.password} onChange={(e) => setInviteForm((f) => ({ ...f, password: e.target.value }))} />
            </div>
            <div className="space-y-1.5">
              <Label>Role</Label>
              <select
                className="w-full h-9 rounded-md border border-border bg-background px-3 text-[13px]"
                value={inviteForm.role}
                onChange={(e) => setInviteForm((f) => ({ ...f, role: e.target.value }))}
              >
                <option value="SuperAdmin">SuperAdmin</option>
                <option value="Representative">Representative</option>
                <option value="Support">Support</option>
                <option value="Billing">Billing</option>
                <option value="Sales">Sales</option>
              </select>
            </div>
            {inviteForm.role === "Representative" && (
              <div className="space-y-1.5">
                <Label>Reports to</Label>
                <select
                  className="w-full h-9 rounded-md border border-border bg-background px-3 text-[13px]"
                  value={inviteForm.reportsToStaffId}
                  onChange={(e) => setInviteForm((f) => ({ ...f, reportsToStaffId: e.target.value }))}
                >
                  <option value="">Choose a SuperAdmin or representative</option>
                  {staff.filter((s) => !s.isDisabled && (s.role === "SuperAdmin" || s.role === "Representative")).map((s) => (
                    <option key={s.id} value={s.id}>{s.name} ({s.role})</option>
                  ))}
                </select>
                <p className="text-[12px] text-muted-foreground">They see the institutions and leads owned by themselves and anyone under them.</p>
              </div>
            )}
            <div className="space-y-1.5">
              <Label>Team</Label>
              <Input value={inviteForm.team} onChange={(e) => setInviteForm((f) => ({ ...f, team: e.target.value }))} />
            </div>
            <FormError message={inviteError} />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setInviteOpen(false)}>Cancel</Button>
            <Button
              onClick={() => createMutation.mutate()}
              disabled={createMutation.isPending || !inviteForm.name || !inviteForm.email || inviteForm.password.length < 8 || (inviteForm.role === "Representative" && !inviteForm.reportsToStaffId)}
            >
              {createMutation.isPending ? "Inviting…" : "Invite"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={!!manageTarget} onOpenChange={(open) => { if (!open) { setManageTarget(null); setConfirmReset(false); } }}>
        <DialogContent>
          {manageTarget && (
            <>
              <DialogHeader>
                <DialogTitle>{manageTarget.name}</DialogTitle>
              </DialogHeader>
              <p className="text-[13px] text-muted-foreground mt-2">{manageTarget.email} &middot; {manageTarget.role}</p>
              {manageTarget.mfa && (
                <div className="mt-4 rounded-md border border-border p-3">
                  <p className="text-[13px] font-semibold">Two-step sign-in is on</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">
                    If they lost their phone and their recovery codes, reset it. They are signed out and set it up again next time they sign in.
                  </p>
                  {confirmReset ? (
                    <div className="mt-2.5 flex flex-wrap items-center gap-2">
                      <Button
                        size="sm"
                        variant="destructive"
                        disabled={resetMfaMutation.isPending}
                        onClick={() => resetMfaMutation.mutate(manageTarget.id)}
                      >
                        {resetMfaMutation.isPending ? "Resetting…" : `Yes, reset for ${manageTarget.name}`}
                      </Button>
                      <Button size="sm" variant="ghost" disabled={resetMfaMutation.isPending} onClick={() => setConfirmReset(false)}>Cancel</Button>
                    </div>
                  ) : (
                    <Button
                      size="sm"
                      variant="outline"
                      className="mt-2.5"
                      disabled={manageTarget.id === user?.id}
                      onClick={() => setConfirmReset(true)}
                    >
                      Reset two-step sign-in
                    </Button>
                  )}
                  {manageTarget.id === user?.id && (
                    <p className="text-[12px] text-muted-foreground mt-1.5">Ask another SuperAdmin to reset your own.</p>
                  )}
                </div>
              )}
              <DialogFooter>
                <Button
                  variant={manageTarget.isDisabled ? "default" : "destructive"}
                  onClick={() => updateMutation.mutate({ id: manageTarget.id, isDisabled: !manageTarget.isDisabled })}
                  disabled={updateMutation.isPending}
                >
                  {manageTarget.isDisabled ? "Re-enable access" : "Disable access"}
                </Button>
              </DialogFooter>
            </>
          )}
        </DialogContent>
      </Dialog>
    </div>
  );
}
