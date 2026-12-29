"use client";

import { csvCell, LoadError } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import { useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Plus, Download, Loader2 } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import { toast } from "sonner";
import { Avatar, AvatarFallback, AvatarImage } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@alumni/ui";
import { SearchModal } from "@alumni/ui";
import { formatCurrency, formatDate } from "@alumni/ui";
import { getContributions, getCampaigns, recordManualContribution, paymentMethodLabel, type DuesPlan } from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import { TableSkeleton } from "@alumni/ui";
import { useFeatureEnabled } from "@/hooks/use-institution-features";
import type { ContributionStatus } from "@/types";

const statusVariant: Record<ContributionStatus, "success" | "warning" | "destructive"> = {
  Successful: "success",
  Pending: "warning",
  Rejected: "destructive",
};

export default function AdminContributionsPage() {
  const manualPaymentsEnabled = useFeatureEnabled("ManualPayments");
  const [showManualForm, setShowManualForm] = useState(false);
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState("");
  const [form, setForm] = useState({ campaignId: "", memberNumber: "", memberName: "", memberEmail: "", amount: "", paymentMethod: "Manual", transactionRef: "", notes: "", confirmed: true, paidAt: new Date().toISOString().slice(0, 16), duesPlan: "Yearly" as DuesPlan, duesMonths: "1" });
  const [page, setPage] = useState(1);
  const pageSize = 20;
  const qc = useQueryClient();

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["admin-contributions", search, statusFilter, page],
    queryFn: () => getContributions({ page, pageSize, status: statusFilter || undefined, search: search || undefined }),
    placeholderData: (prev) => prev,
  });

  const { data: campaignsData } = useQuery({
    queryKey: ["admin-campaigns-list"],
    queryFn: () => getCampaigns(1, 100),
  });

  const chosenDues = (campaignsData?.results ?? []).find((c) => c.id === form.campaignId && c.isMembershipCampaign);
  // The standard price fills the amount in. It stays editable: pensioners and special cases pay something else.
  const duesAmount = (plan: DuesPlan, months: string) => {
    const price = plan === "Monthly" ? (chosenDues?.monthlyAmount ?? 0) * Number(months) : plan === "Lifetime" ? chosenDues?.lifetimeAmount : chosenDues?.amountPerMember;
    return price ? String(price) : "";
  };

  const recordMut = useMutation({
    mutationFn: () => recordManualContribution({
      campaignId: form.campaignId,
      memberNumber: form.memberNumber,
      memberName: form.memberName || undefined,
      memberEmail: form.memberEmail || undefined,
      amount: Number(form.amount),
      paymentMethod: form.paymentMethod,
      transactionRef: form.transactionRef || undefined,
      notes: form.notes || undefined,
      paidAt: form.paidAt || undefined,
      confirmed: form.confirmed,
      duesPlan: chosenDues ? form.duesPlan : undefined,
      duesMonthCount: chosenDues && form.duesPlan === "Monthly" ? Number(form.duesMonths) : undefined,
    }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["admin-contributions"] });
      setShowManualForm(false);
      setForm({
        campaignId: "",
        memberNumber: "",
        memberName: "",
        memberEmail: "",
        amount: "",
        paymentMethod: "Manual",
        transactionRef: "",
        notes: "",
        confirmed: true,
        paidAt: new Date().toISOString().slice(0, 16),
        duesPlan: "Yearly",
        duesMonths: "1",
      });
      toast.success("Payment recorded");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });


  const items = data?.results ?? [];
  const totalPages = data?.totalPages ?? 1;
  const densityCellClass = "py-2.5";
  const densityRowClass = "h-[52px]";

  const [exportLoading, setExportLoading] = useState(false);

  const handleExportCsv = async () => {
    setExportLoading(true);
    try {
      const res = await getContributions({ page: 1, pageSize: 5000, status: statusFilter || undefined, search: search || undefined });
      const rows = res.results ?? [];
      if (!rows.length) { toast.error("No data to export."); return; }
      const headers = ["id", "memberName", "memberNumber", "memberEmail", "campaignTitle", "duesPeriod", "amount", "status", "paymentMethod", "transactionRef", "paidAt", "createdAt"];
      const csv = [headers.join(","), ...rows.map((r) => headers.map((h) => csvCell((r as unknown as Record<string, unknown>)[h])).join(","))].join("\n");
      const url = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
      const a = document.createElement("a");
      a.href = url; a.download = "contributions.csv"; a.click();
      URL.revokeObjectURL(url);
    } catch (e) { toast.error(handleApiError(e)); } finally { setExportLoading(false); }
  };

  return (
    <div className="p-4 sm:p-[26px] max-w-[1250px] mx-auto space-y-4">
      <div className="flex items-end justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Contributions</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">A complete ledger for fundraiser and membership dues payments.</p>
          <p className="text-muted-foreground text-[12px] mt-1">Online payments are processed securely; your institution receives the full amount members pay.</p>
        </div>
        <div className="flex flex-wrap justify-end gap-2">
          {manualPaymentsEnabled && (
            <Button variant="outline" onClick={() => setShowManualForm(!showManualForm)}><Plus size={14} />Record payment</Button>
          )}
          <Button variant="outline" disabled={exportLoading} onClick={handleExportCsv}>
            {exportLoading ? <><Loader2 size={14} className="animate-spin" />Exporting…</> : <><Download size={14} />Export</>}
          </Button>
        </div>
      </div>

      {manualPaymentsEnabled && showManualForm && (
        <Card>
          <CardHeader><CardTitle className="text-base">Record a manual payment</CardTitle></CardHeader>
          <CardContent>
            <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); recordMut.mutate(); }}>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-2">
                  <Label>Fundraiser / dues</Label>
                  <FormSelect placeholder="Select fundraiser or dues" value={form.campaignId} onValueChange={(v) => setForm({ ...form, campaignId: v, duesPlan: "Yearly", duesMonths: "1" })} options={(campaignsData?.results ?? []).filter((c) => c.status === "Active").map((c) => ({ value: c.id, label: c.title }))} />
                </div>
                {chosenDues && (chosenDues.monthlyAmount != null || chosenDues.lifetimeAmount != null) && (
                  <div className="space-y-2">
                    <Label>Paying for</Label>
                    <FormSelect
                      value={form.duesPlan}
                      onValueChange={(v) => setForm({ ...form, duesPlan: v as DuesPlan, amount: duesAmount(v as DuesPlan, form.duesMonths) })}
                      options={[
                        { value: "Yearly", label: "The full year" },
                        ...(chosenDues.monthlyAmount != null ? [{ value: "Monthly", label: "Some months" }] : []),
                        ...(chosenDues.lifetimeAmount != null ? [{ value: "Lifetime", label: "Lifetime" }] : []),
                      ]}
                    />
                  </div>
                )}
                {chosenDues && form.duesPlan === "Monthly" && (
                  <div className="space-y-2">
                    <Label htmlFor="record-months">Number of months</Label>
                    <Input id="record-months" type="number" min={1} max={12} step={1} value={form.duesMonths} onChange={(e) => setForm({ ...form, duesMonths: e.target.value, amount: duesAmount("Monthly", e.target.value) })} required />
                    <p className="text-[12px] text-muted-foreground">Covers the member&apos;s oldest unpaid months first.</p>
                  </div>
                )}
                <div className="space-y-2">
                  <Label>Member Number</Label>
                  <Input placeholder="GREENFIELD-2021-0001" value={form.memberNumber} onChange={(e) => setForm({ ...form, memberNumber: e.target.value })} required />
                </div>
                <div className="space-y-2">
                  <Label>Member Name (optional)</Label>
                  <Input placeholder="John Doe" value={form.memberName} onChange={(e) => setForm({ ...form, memberName: e.target.value })} />
                </div>
                <div className="space-y-2">
                  <Label>Member Email (optional)</Label>
                  <Input type="email" placeholder="john@example.com" value={form.memberEmail} onChange={(e) => setForm({ ...form, memberEmail: e.target.value })} />
                </div>
                <div className="space-y-2">
                  <Label>Amount (GHS)</Label>
                  <Input type="number" placeholder="200" value={form.amount} onChange={(e) => setForm({ ...form, amount: e.target.value })} required />
                </div>
                <div className="space-y-2">
                  <Label>Payment Method</Label>
                  <FormSelect value={form.paymentMethod} onValueChange={(v) => setForm({ ...form, paymentMethod: v })} options={[
                    { value: "Manual", label: "Manual" },
                    { value: "BankTransfer", label: "Bank Transfer" },
                    { value: "MobileMoney", label: "Mobile Money" },
                  ]} />
                </div>
                <div className="space-y-2">
                  <Label>Transaction Ref (optional)</Label>
                  <Input placeholder="e.g. TXN123456" value={form.transactionRef} onChange={(e) => setForm({ ...form, transactionRef: e.target.value })} />
                </div>
                <div className="space-y-2">
                  <Label>Notes (optional)</Label>
                  <Input placeholder="Any notes..." value={form.notes} onChange={(e) => setForm({ ...form, notes: e.target.value })} />
                </div>
                <div className="space-y-2">
                  <Label className="flex items-center gap-2">
                    <input
                      type="checkbox"
                      checked={form.confirmed}
                      onChange={(e) => setForm({ ...form, confirmed: e.target.checked })}
                      className="h-4 w-4 rounded border border-muted-foreground"
                    />
                    Mark as confirmed
                  </Label>
                  {form.confirmed && (
                    <Input
                      type="datetime-local"
                      value={form.paidAt}
                      onChange={(e) => setForm({ ...form, paidAt: e.target.value })}
                      placeholder="Paid at"
                    />
                  )}
                </div>
              </div>
              <div className="flex gap-3">
                <Button type="submit" size="sm" isLoading={recordMut.isPending} loadingText="Saving">Record Payment</Button>
                <Button type="button" size="sm" variant="outline" onClick={() => setShowManualForm(false)}>Cancel</Button>
              </div>
            </form>
          </CardContent>
        </Card>
      )}

      <Card>
        <CardContent className="p-3 sm:p-4 flex flex-col sm:flex-row gap-2.5">
          <div className="flex-1 min-w-0">
            <SearchModal
              title="Search contributions"
              value={search}
              onChange={(value) => { setSearch(value); setPage(1); }}
              placeholder="Search by member number, ref, or notes..."
            >
              {isLoading ? (
                <p className="text-sm text-muted-foreground">Loading results…</p>
              ) : items.length === 0 ? (
                <p className="text-sm text-muted-foreground">No contributions match your search.</p>
              ) : (
                <div className="space-y-2 max-h-72 overflow-y-auto">
                  {items.slice(0, 5).map((c) => (
                    <div key={c.id} className="flex items-center justify-between gap-3 rounded-lg border border-border/40 bg-muted/30 px-3 py-2">
                      <div className="min-w-0">
                        <p className="text-sm font-semibold truncate">
                          {c.memberName ?? "Unknown"}
                        </p>
                        <p className="text-xs text-muted-foreground truncate">
                          {c.transactionRef ?? "No ref"} • {formatCurrency(c.amount)}
                        </p>
                      </div>
                      <Badge variant={statusVariant[c.status]} className="text-[12px] font-bold">
                        {c.status}
                      </Badge>
                    </div>
                  ))}
                  {items.length > 5 && (
                    <p className="text-xs text-muted-foreground">Showing {Math.min(5, items.length)} of {items.length} results. Close to view the full list.</p>
                  )}
                </div>
              )}
            </SearchModal>
          </div>
          <FormSelect value={statusFilter || "__all__"} onValueChange={(v) => { setStatusFilter(v === "__all__" ? "" : v); setPage(1); }} placeholder="All statuses" options={[
            { value: "__all__", label: "All statuses" },
            { value: "Pending", label: "Pending" },
            { value: "Successful", label: "Successful" },
            { value: "Rejected", label: "Rejected" },
          ]} />
        </CardContent>
      </Card>

      <Card>
        <CardContent className="p-0">
          <Table stackOnMobile className="min-w-[820px] md:min-w-[1080px]">
            <TableHeader>
              <TableRow>
                <TableHead>Member</TableHead>
                <TableHead>Fundraiser / Dues</TableHead>
                <TableHead>Amount</TableHead>
                <TableHead>Ref</TableHead>
                <TableHead>Method</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Date</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {isError ? (
                <TableRow><TableCell colSpan={7}><LoadError className="py-8" onRetry={() => refetch()} /></TableCell></TableRow>
              ) : isLoading ? (
                <TableSkeleton rows={4} cols={7} />
              ) : items.length === 0 ? (
                <TableRow><TableCell colSpan={7}><EmptyState className="py-8" title="Every payment from members is listed here" description="Nothing matches yet. Once members pay a fundraiser or their dues, each payment appears here with its status. Try clearing your filters if you expected to see some." /></TableCell></TableRow>
              ) : items.map((c) => (
                <TableRow key={c.id} className={densityRowClass}>
                  <TableCell className={densityCellClass}>
                    <div className="flex items-center gap-3 max-w-[260px]">
                      <Avatar className="h-8 w-8">
                        {c.memberProfilePictureUrl ? (
                          <AvatarImage src={c.memberProfilePictureUrl} alt={c.memberName ?? "Member"} />
                        ) : (
                          <AvatarFallback>{(c.memberName ?? "?").slice(0, 1).toUpperCase()}</AvatarFallback>
                        )}
                      </Avatar>
                      <div className="min-w-0">
                        <p className="font-medium text-sm leading-tight truncate">{c.memberName ?? "Unknown"}</p>
                        <p className="text-xs text-muted-foreground truncate">{c.memberEmail ?? c.memberNumber ?? "Unknown"}</p>
                      </div>
                    </div>
                  </TableCell>
                  <TableCell className={`text-sm max-w-[220px] ${densityCellClass}`}><p className="truncate">{c.campaignTitle ?? "Unknown"}</p>{c.duesPeriod && <p className="truncate text-xs text-muted-foreground">{c.duesPeriod}</p>}</TableCell>
                  <TableCell className={`font-medium whitespace-nowrap ${densityCellClass}`}>{formatCurrency(c.amount)}</TableCell>
                  <TableCell className={`text-xs text-muted-foreground max-w-[170px] ${densityCellClass}`}><p className="truncate">{c.transactionRef ?? "—"}</p></TableCell>
                  <TableCell className={`whitespace-nowrap ${densityCellClass}`}><Badge variant={c.paymentMethod === "Paystack" ? "info" : "secondary"}>{paymentMethodLabel(c.paymentMethod)}</Badge></TableCell>
                  <TableCell className={`whitespace-nowrap ${densityCellClass}`}><Badge variant={statusVariant[c.status]}>{c.status}</Badge></TableCell>
                  <TableCell className={`text-sm text-muted-foreground whitespace-nowrap ${densityCellClass}`}>{c.confirmedAt ? formatDate(c.confirmedAt) : formatDate(c.createdAt)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
    </div>
  );
}
