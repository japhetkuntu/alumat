"use client";

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Fragment } from "react";
import Link from "next/link";
import { toast } from "sonner";
import { InfoTip } from "@alumni/ui";
import { Card, CardContent, StatCard } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Table, TableBody, TableCell, TableEmpty, TableHead, TableHeader, TableRow } from "@alumni/ui";
import { Skeleton } from "@alumni/ui";
import { TrendChart, DonutChart } from "@alumni/ui";
import { formatCurrency, formatCurrencyFit, formatDate } from "@alumni/ui";
import { Landmark, Clock3 } from "@alumni/ui";
import {
  getInstitutions, getRevenueTrend, getPayoutForecast,
  getPendingBatchPayouts, approveBatchPayout, rejectBatchPayout,
  getPendingGroupPayouts, approveGroupPayout, rejectGroupPayout,
  getPendingFundraiserPayouts, approveFundraiserPayout, rejectFundraiserPayout,
  getPendingInstitutionPayouts, approveInstitutionPayout, rejectInstitutionPayout,
} from "@/lib/platform-api";
import { handleApiError } from "@/lib/api-client";
import { PageHeading } from "@/components/platform/page-heading";

const STATUS_COLORS: Record<string, string> = {
  Successful: "var(--success, #16a34a)",
  Pending: "var(--warning, #d97706)",
  Failed: "var(--destructive, #dc2626)",
  Rejected: "var(--destructive, #dc2626)",
};

export default function BillingPage() {
  const { data } = useQuery({
    queryKey: ["institutions", { page: 1, pageSize: 200 }],
    queryFn: () => getInstitutions({ page: 1, pageSize: 200 }),
  });
  const institutions = data?.results ?? [];

  // Totalled on the server: the latest six months by source, plus payment counts by status.
  const { data: revenueTrend, isLoading: paymentsLoading } = useQuery({
    queryKey: ["platform-revenue-trend"],
    queryFn: () => getRevenueTrend(6),
    staleTime: 60 * 1000,
  });

  const { data: payoutForecast, isLoading: payoutsLoading } = useQuery({
    queryKey: ["platform-payout-forecast"],
    queryFn: getPayoutForecast,
    staleTime: 5 * 60 * 1000,
  });

  const qc = useQueryClient();
  const { data: pendingBatchPayouts = [], isLoading: pendingBatchPayoutsLoading } = useQuery({
    queryKey: ["platform-pending-batch-payouts"],
    queryFn: getPendingBatchPayouts,
    staleTime: 60 * 1000,
  });

  const approveMut = useMutation({
    mutationFn: (batchId: string) => approveBatchPayout(batchId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-batch-payouts"] }); toast.success("Batch payout approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const rejectMut = useMutation({
    mutationFn: (batchId: string) => rejectBatchPayout(batchId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-batch-payouts"] }); toast.success("Batch payout rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const { data: pendingGroupPayouts = [], isLoading: pendingGroupPayoutsLoading } = useQuery({
    queryKey: ["platform-pending-group-payouts"],
    queryFn: getPendingGroupPayouts,
    staleTime: 60 * 1000,
  });

  const approveGroupMut = useMutation({
    mutationFn: (communityId: string) => approveGroupPayout(communityId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-group-payouts"] }); toast.success("Group payout approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const rejectGroupMut = useMutation({
    mutationFn: (communityId: string) => rejectGroupPayout(communityId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-group-payouts"] }); toast.success("Group payout rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const { data: pendingFundraiserPayouts = [], isLoading: pendingFundraiserPayoutsLoading } = useQuery({
    queryKey: ["platform-pending-fundraiser-payouts"],
    queryFn: getPendingFundraiserPayouts,
    staleTime: 60 * 1000,
  });

  const approveFundraiserMut = useMutation({
    mutationFn: (campaignId: string) => approveFundraiserPayout(campaignId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-fundraiser-payouts"] }); toast.success("Fundraiser account approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const rejectFundraiserMut = useMutation({
    mutationFn: (campaignId: string) => rejectFundraiserPayout(campaignId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-fundraiser-payouts"] }); toast.success("Fundraiser account rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const { data: pendingInstitutionPayouts = [], isLoading: pendingInstitutionPayoutsLoading } = useQuery({
    queryKey: ["platform-pending-institution-payouts"],
    queryFn: getPendingInstitutionPayouts,
    staleTime: 60 * 1000,
  });

  const approveInstitutionMut = useMutation({
    mutationFn: (institutionId: string) => approveInstitutionPayout(institutionId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-institution-payouts"] }); toast.success("Institution payout approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const rejectInstitutionMut = useMutation({
    mutationFn: (institutionId: string) => rejectInstitutionPayout(institutionId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["platform-pending-institution-payouts"] }); toast.success("Institution payout rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const activeInstitutions = institutions.filter((i) => i.status === "Active");
  const suspendedCount = institutions.filter((i) => i.status === "Suspended").length;
  const totalRevenue = institutions.reduce((s, i) => s + i.revenue, 0);

  // Last 6 calendar months, successful payments only, split by source. Older history is in the payments list.
  const monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const trendMonths = (revenueTrend?.months ?? []).map((m) => ({
    month: monthNames[m.month - 1],
    Contributions: m.contributions,
    Store: m.store,
    Services: m.services,
  }));
  const statusCounts = revenueTrend?.statusCounts ?? {};
  const statusPieData = Object.entries(statusCounts).map(([status, count]) => ({
    label: status,
    value: count,
    color: STATUS_COLORS[status] ?? "var(--muted-foreground)",
  }));
  const totalPayments = statusPieData.reduce((sum, d) => sum + d.value, 0);

  return (
    <div className="p-4 sm:p-7 max-w-[1500px]">
      <PageHeading title="Payments & Revenue" description="Platform-wide revenue operations across every institution.">
        <Link href="/payout-accounts"><Button variant="outline" size="sm" className="gap-1.5"><Landmark size={14} />Payout accounts</Button></Link>
      </PageHeading>

      <div className="grid grid-cols-2 lg:grid-cols-3 gap-3 sm:gap-4 mb-5 max-sm:[&>*:nth-child(3)]:col-span-2">
        <Card><CardContent className="p-5"><p className="text-[12px] text-muted-foreground">Active institutions</p><p className="text-[24px] font-bold mt-1">{activeInstitutions.length}</p></CardContent></Card>
        <Card><CardContent className="p-5"><p className="text-[12px] text-muted-foreground">Suspended institutions</p><p className="text-[24px] font-bold mt-1">{suspendedCount}</p></CardContent></Card>
        <Card><CardContent className="p-5"><p className="text-[12px] text-muted-foreground">Total platform revenue</p><p className="text-[24px] font-bold mt-1">{formatCurrencyFit(totalRevenue, "GHS")}</p></CardContent></Card>
      </div>

      {/* Estimated from confirmed transactions, same formula/windows every
          institution's own SuperAdmins see on their side — never a Paystack-
          confirmed settlement figure, see the note below the table. */}
      <div className="mb-5">
        <p className="text-[14px] font-semibold mb-3">Expected payouts</p>
        {payoutsLoading ? (
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 mb-4">
            {Array.from({ length: 2 }).map((_, i) => <div key={i} className="card p-5 h-[128px] skeleton" />)}
          </div>
        ) : payoutForecast ? (
          <>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 mb-4">
              <StatCard
                icon={Landmark}
                variant="hero"
                label="Last payout, all institutions"
                value={formatCurrencyFit(payoutForecast.totals.lastPayout.amount + (payoutForecast.totals.lastOtherAccounts?.amount ?? 0), "GHS")}
                sub={`Settled ${formatDate(payoutForecast.totals.lastPayout.date)} · ${payoutForecast.totals.lastPayout.transactionCount + (payoutForecast.totals.lastOtherAccounts?.transactionCount ?? 0)} transactions${(payoutForecast.totals.lastOtherAccounts?.amount ?? 0) > 0 ? ` · ${formatCurrency(payoutForecast.totals.lastOtherAccounts!.amount, "GHS")} into group and year group accounts` : ""}`}
              />
              <StatCard
                icon={Clock3}
                tone="accent"
                label="Next payout, all institutions"
                value={formatCurrencyFit(payoutForecast.totals.nextPayout.amount + (payoutForecast.totals.nextOtherAccounts?.amount ?? 0), "GHS")}
                sub={`Expected ${formatDate(payoutForecast.totals.nextPayout.date)} morning · still accumulating${(payoutForecast.totals.nextOtherAccounts?.amount ?? 0) > 0 ? ` · ${formatCurrency(payoutForecast.totals.nextOtherAccounts!.amount, "GHS")} into group and year group accounts` : ""}`}
              />
            </div>
            <Card>
              <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Per institution</p></div>
              <Table stackOnMobile>
                <TableHeader>
                  <TableRow>
                    <TableHead>Institution</TableHead>
                    <TableHead>Last payout</TableHead>
                    <TableHead>Next payout<InfoTip text="What each account is expected to receive. An institution's own row is its main account; a group or year group paid into its own account is listed under it." /></TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {payoutForecast.institutions.length === 0 && <TableEmpty title="No institutions yet" colSpan={3} />}
                  {payoutForecast.institutions.map((f) => (
                    <Fragment key={f.institutionId}>
                      <TableRow>
                        <TableCell className="font-semibold">
                          {f.institutionName}
                          {!f.payoutsConfigured && <Badge variant="warning" className="ml-2">Not set up</Badge>}
                        </TableCell>
                        <TableCell className="tabular-nums">{formatCurrency(f.lastPayout.amount, "GHS")}</TableCell>
                        <TableCell className="tabular-nums">{formatCurrency(f.nextPayout.amount, "GHS")}</TableCell>
                      </TableRow>
                      {(f.accounts ?? []).map((a) => (
                        <TableRow key={`${f.institutionId}-${a.kind}-${a.name}`}>
                          <TableCell className="pl-8 text-muted-foreground">
                            {a.name}<span className="ml-2 text-[12px]">{a.kind === "Group" ? "group" : a.kind === "Fundraiser" ? "fundraiser" : "year group"} · own account</span>
                          </TableCell>
                          <TableCell className="tabular-nums text-muted-foreground">{formatCurrency(a.lastPayout.amount, "GHS")}</TableCell>
                          <TableCell className="tabular-nums text-muted-foreground">{formatCurrency(a.nextPayout.amount, "GHS")}</TableCell>
                        </TableRow>
                      ))}
                    </Fragment>
                  ))}
                </TableBody>
              </Table>
            </Card>
            <p className="text-[12px] text-muted-foreground mt-2">Estimated from confirmed transactions, not a figure confirmed by Paystack. Matches exactly what each institution's own SuperAdmins see on their dashboard.</p>
          </>
        ) : null}
      </div>

      <div className="mb-5">
        <p className="text-[14px] font-semibold mb-3">Batch payout approvals</p>
        <Card>
          <Table stackOnMobile>
            <TableHeader>
              <TableRow>
                <TableHead>Institution</TableHead>
                <TableHead>Batch</TableHead>
                <TableHead>Account</TableHead>
                <TableHead>Submitted</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {pendingBatchPayoutsLoading ? (
                <TableRow><TableCell colSpan={5}><Skeleton className="h-6 w-full" /></TableCell></TableRow>
              ) : pendingBatchPayouts.length === 0 ? (
                <TableEmpty title="No pending batch payout setups" colSpan={5} />
              ) : pendingBatchPayouts.map((p) => (
                <TableRow key={p.batchId}>
                  <TableCell className="font-semibold">{p.institutionName}</TableCell>
                  <TableCell>{p.batchName} ({p.year})</TableCell>
                  <TableCell>
                    {p.useInstitutionAccount ? (
                      <Badge variant="secondary">Institution's own account</Badge>
                    ) : (
                      <span className="text-[13px]">{p.settlementBankName} · {p.settlementAccountNumber} · {p.settlementAccountName}</span>
                    )}
                  </TableCell>
                  <TableCell className="text-[13px] text-muted-foreground">{formatDate(p.submittedAt)}</TableCell>
                  <TableCell>
                    <div className="flex items-center gap-2 justify-end">
                      <Button size="sm" variant="outline" isLoading={rejectMut.isPending && rejectMut.variables === p.batchId} onClick={() => rejectMut.mutate(p.batchId)}>Reject</Button>
                      <Button size="sm" isLoading={approveMut.isPending && approveMut.variables === p.batchId} onClick={() => approveMut.mutate(p.batchId)}>Approve</Button>
                    </div>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </Card>
        <p className="text-[12px] text-muted-foreground mt-2">Approving creates (or links) the Paystack subaccount and switches the batch over immediately, same platform fee percentage as its institution.</p>
      </div>

      <div className="mb-5">
        <p className="text-[14px] font-semibold mb-3">Group payout approvals</p>
        <Card>
          <Table stackOnMobile>
            <TableHeader>
              <TableRow>
                <TableHead>Institution</TableHead>
                <TableHead>Group</TableHead>
                <TableHead>Account</TableHead>
                <TableHead>Submitted</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {pendingGroupPayoutsLoading ? (
                <TableRow><TableCell colSpan={5}><Skeleton className="h-6 w-full" /></TableCell></TableRow>
              ) : pendingGroupPayouts.length === 0 ? (
                <TableEmpty title="No pending group payout setups" colSpan={5} />
              ) : pendingGroupPayouts.map((p) => (
                <TableRow key={p.communityId}>
                  <TableCell className="font-semibold">{p.institutionName}</TableCell>
                  <TableCell>{p.groupName}</TableCell>
                  <TableCell>
                    {p.useInstitutionAccount ? (
                      <Badge variant="secondary">Institution's own account</Badge>
                    ) : (
                      <span className="text-[13px]">{p.settlementBankName} · {p.settlementAccountNumber} · {p.settlementAccountName}</span>
                    )}
                  </TableCell>
                  <TableCell className="text-[13px] text-muted-foreground">{formatDate(p.submittedAt)}</TableCell>
                  <TableCell>
                    <div className="flex items-center gap-2 justify-end">
                      <Button size="sm" variant="outline" isLoading={rejectGroupMut.isPending && rejectGroupMut.variables === p.communityId} onClick={() => rejectGroupMut.mutate(p.communityId)}>Reject</Button>
                      <Button size="sm" isLoading={approveGroupMut.isPending && approveGroupMut.variables === p.communityId} onClick={() => approveGroupMut.mutate(p.communityId)}>Approve</Button>
                    </div>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </Card>
        <p className="text-[12px] text-muted-foreground mt-2">Approving creates (or links) the Paystack subaccount and switches the group over immediately. It covers the group's fundraisers and paid event tickets, same platform fee percentage as its institution.</p>
      </div>

      <div className="mb-5">
        <p className="text-[14px] font-semibold mb-3">Fundraiser account approvals</p>
        <Card>
          <Table stackOnMobile>
            <TableHeader>
              <TableRow>
                <TableHead>Institution</TableHead>
                <TableHead>Fundraiser</TableHead>
                <TableHead>Account</TableHead>
                <TableHead>Submitted</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {pendingFundraiserPayoutsLoading ? (
                <TableRow><TableCell colSpan={5}><Skeleton className="h-6 w-full" /></TableCell></TableRow>
              ) : pendingFundraiserPayouts.length === 0 ? (
                <TableEmpty title="No fundraiser accounts waiting" colSpan={5} />
              ) : pendingFundraiserPayouts.map((p) => (
                <TableRow key={p.campaignId}>
                  <TableCell className="font-semibold">{p.institutionName}</TableCell>
                  <TableCell>
                    {p.title}
                    {p.replacesLive && <span className="block text-[12px] text-muted-foreground">Replaces its current account</span>}
                  </TableCell>
                  <TableCell>
                    <span className="text-[13px]">{p.settlementBankName} · {p.settlementAccountNumber} · {p.settlementAccountName}</span>
                  </TableCell>
                  <TableCell className="text-[13px] text-muted-foreground">{formatDate(p.submittedAt)}</TableCell>
                  <TableCell>
                    <div className="flex items-center gap-2 justify-end">
                      <Button size="sm" variant="outline" isLoading={rejectFundraiserMut.isPending && rejectFundraiserMut.variables === p.campaignId} onClick={() => rejectFundraiserMut.mutate(p.campaignId)}>Reject</Button>
                      <Button size="sm" disabled={!p.institutionAllowsIt} title={p.institutionAllowsIt ? undefined : "This institution no longer allows fundraiser accounts"} isLoading={approveFundraiserMut.isPending && approveFundraiserMut.variables === p.campaignId} onClick={() => approveFundraiserMut.mutate(p.campaignId)}>Approve</Button>
                    </div>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </Card>
        <p className="text-[12px] text-muted-foreground mt-2">Approving creates (or updates) the Paystack subaccount, and that fundraiser's payments go into it straight away, ahead of its group's or year group's account. Same platform fee percentage as its institution. A change to an account already in use leaves the current one working until you decide.</p>
      </div>

      <div className="mb-5">
        <p className="text-[14px] font-semibold mb-3">Institution payout approvals</p>
        <Card>
          <Table stackOnMobile>
            <TableHeader>
              <TableRow>
                <TableHead>Institution</TableHead>
                <TableHead>Account</TableHead>
                <TableHead>Submitted</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {pendingInstitutionPayoutsLoading ? (
                <TableRow><TableCell colSpan={4}><Skeleton className="h-6 w-full" /></TableCell></TableRow>
              ) : pendingInstitutionPayouts.length === 0 ? (
                <TableEmpty title="No pending institution payout setups" colSpan={4} />
              ) : pendingInstitutionPayouts.map((p) => (
                <TableRow key={p.institutionId}>
                  <TableCell className="font-semibold">{p.institutionName}</TableCell>
                  <TableCell>
                    <span className="text-[13px]">{p.settlementBankName} · {p.settlementAccountNumber} · {p.settlementAccountName}</span>
                  </TableCell>
                  <TableCell className="text-[13px] text-muted-foreground">{formatDate(p.submittedAt)}</TableCell>
                  <TableCell>
                    <div className="flex items-center gap-2 justify-end">
                      <Button size="sm" variant="outline" isLoading={rejectInstitutionMut.isPending && rejectInstitutionMut.variables === p.institutionId} onClick={() => rejectInstitutionMut.mutate(p.institutionId)}>Reject</Button>
                      <Button size="sm" isLoading={approveInstitutionMut.isPending && approveInstitutionMut.variables === p.institutionId} onClick={() => approveInstitutionMut.mutate(p.institutionId)}>Approve</Button>
                    </div>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </Card>
        <p className="text-[12px] text-muted-foreground mt-2">Approving creates (or links) the institution's own Paystack subaccount, same platform fee percentage already on file.</p>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-[1.4fr_1fr] gap-4 mb-5 items-start">
        <Card>
          <div className="px-5 py-4 border-b border-border">
            <p className="text-[14px] font-semibold">Successful revenue trend</p>
            <p className="text-[12px] text-muted-foreground mt-0.5">Last 6 months, by source, every institution combined.</p>
          </div>
          <CardContent className="p-5">
            <TrendChart
              data={trendMonths}
              xKey="month"
              series={[
                { key: "Contributions", label: "Contributions", color: "var(--brand-primary-500, var(--primary))" },
                { key: "Store", label: "Store", color: "var(--brand-accent-500, var(--brand-accent))" },
                { key: "Services", label: "Services", color: "var(--chart-3, #f59e0b)" },
              ]}
              variant="bar"
              stacked
              height={220}
              loading={paymentsLoading}
              emptyMessage="No successful payments recorded yet this period"
              valueFormatter={(v) => formatCurrency(v, "GHS")}
            />
          </CardContent>
        </Card>

        <Card>
          <div className="px-5 py-4 border-b border-border">
            <p className="text-[14px] font-semibold">Payment status mix</p>
            <p className="text-[12px] text-muted-foreground mt-0.5">Every payment, every institution.</p>
          </div>
          <CardContent className="p-5">
            <DonutChart
              data={statusPieData}
              centerValue={totalPayments || undefined}
              centerLabel="payments"
              height={220}
              loading={paymentsLoading}
              emptyMessage="No payments yet"
              valueFormatter={(v) => v.toLocaleString()}
            />
          </CardContent>
        </Card>
      </div>

      <Card>
        <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">All institutions</p></div>
        <Table stackOnMobile>
          <TableHeader>
            <TableRow>
              <TableHead>Institution</TableHead>
              <TableHead>Status</TableHead>
              <TableHead>Platform fee</TableHead>
              <TableHead>Revenue</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {institutions.length === 0 && <TableEmpty title="No institutions yet" colSpan={4} />}
            {institutions.map((inst) => (
              <TableRow key={inst.id}>
                <TableCell className="font-semibold">{inst.name}</TableCell>
                <TableCell>
                  <Badge variant={inst.status === "Suspended" ? "destructive" : "success"}>
                    {inst.status}
                  </Badge>
                </TableCell>
                <TableCell>{inst.platformFeePercentage}%</TableCell>
                <TableCell>{formatCurrency(inst.revenue, "GHS")}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </Card>
    </div>
  );
}
