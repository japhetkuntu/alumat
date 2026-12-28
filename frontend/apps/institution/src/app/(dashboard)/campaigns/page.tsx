"use client";

import { CARD_GRID } from "@alumni/ui";
import { shareMessages } from "@alumni/ui";
import { useFilterCounts, withCount } from "@alumni/ui";
import { RichTextEditor } from "@alumni/ui";
import { LoadError } from "@alumni/ui";
import { ChipRow } from "@alumni/ui";
import { useState } from "react";
import { InfoTip } from "@alumni/ui";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Plus, Eye, Pencil, Archive, ArchiveRestore, Trash2 } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import Link from "next/link";
import { toast } from "sonner";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { FormSheet, FormSection, CheckOption, DropdownMenu, DropdownMenuTrigger, DropdownMenuContent, DropdownMenuItem, MoreHorizontal } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { formatCurrencyFit, formatDate, cn } from "@alumni/ui";
import { getCampaigns, createCampaign, updateCampaign, deleteCampaign, archiveCampaign, unarchiveCampaign, activateCampaign, getCommunities } from "@/lib/institution-api";
import { useAuth } from "@/hooks/use-auth";
import { useFeatureEnabled } from "@/hooks/use-institution-features";
import { handleApiError } from "@/lib/api-client";
import { CardSkeleton } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import { Progress } from "@alumni/ui";
import type { AfterDeadlineRule, Campaign, CampaignStatus } from "@/types";
import { GivingRulesFields, givingFlags, givingModeOf, type GivingMode } from "@/components/institution/giving-rules-fields";
import { ImageUpload } from "@alumni/ui";
import { YouTubePreview } from "@alumni/ui";
import { AudienceScopePicker, inferAudienceMode, type AudienceMode } from "@alumni/ui";
import { useInstitutionNavTheme } from "@/components/institution/institution-layout";
import { MemberShareButton } from "@/components/institution/member-share-button";

const statusVariant: Record<CampaignStatus, "success" | "info" | "secondary" | "warning"> = {
  Active: "success",
  Draft: "info",
  Closed: "secondary",
  Completed: "secondary",
  Archived: "warning",
};

interface FormState {
  title: string;
  description: string;
  targetAmount: string;
  /** A fundraiser with no target: it just keeps collecting. Sent as a target of 0. */
  noTarget: boolean;
  minContribution: string;
  deadline: string;
  audienceMode: AudienceMode;
  yearGroups: number[];
  bannerImage: File | null;
  existingBannerUrl: string;
  youtubeVideoUrl: string;
  allowManualPayments: boolean;
  givingMode: GivingMode;
  afterDeadline: AfterDeadlineRule;
  showOnWebsite: boolean;
  bankAccountNumber: string;
  bankAccountName: string;
  bankName: string;
  bankBranch: string;
  mobileMoneyNumber: string;
  mobileMoneyName: string;
  mobileMoneyProvider: string;
  communityId: string;
}
const emptyForm: FormState = {
  title: "", description: "", targetAmount: "", noTarget: false, minContribution: "", deadline: "",
  audienceMode: "everyone", yearGroups: [],
  bannerImage: null, existingBannerUrl: "", youtubeVideoUrl: "",
  allowManualPayments: false,
  givingMode: "give",
  afterDeadline: "Everyone",
  showOnWebsite: false,
  bankAccountNumber: "",
  bankAccountName: "",
  bankName: "",
  bankBranch: "",
  mobileMoneyNumber: "",
  mobileMoneyName: "",
  mobileMoneyProvider: "",
  communityId: "",
};

function CampaignForm({ id, init, onSave, isSuperAdmin }: { id: string; init: FormState; onSave: (f: FormState) => void; isSuperAdmin: boolean }) {
  const [form, setForm] = useState(init);
  const f = <K extends keyof FormState>(k: K, v: FormState[K]) => setForm(prev => ({ ...prev, [k]: v }));
  const { data: communities = [] } = useQuery({ queryKey: ["communities"], queryFn: getCommunities });
  const manualPaymentsEnabled = useFeatureEnabled("ManualPayments");
  const { data: navTheme } = useInstitutionNavTheme();
  const isCommunity = navTheme?.organizationType === "Community";
  return (
    <form id={id} className="space-y-5" onSubmit={(e) => { e.preventDefault(); onSave(form); }}>
          <FormSection title="The fundraiser">
            <div className="space-y-2">
              <Label>Title</Label>
              <Input placeholder="e.g. Community Development Fund 2026" value={form.title} onChange={(e) => f("title", e.target.value)} required />
            </div>
            <div className="space-y-2">
              <Label>Description</Label>
              <RichTextEditor variant="compact" placeholder="What the money is for and what it will achieve." minHeight={140} value={form.description} onChange={(v) => f("description", v)} />
            </div>
          </FormSection>

          <FormSection title="The goal">
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <div className="space-y-2">
                <Label className="inline-flex items-center gap-1.5">Target amount (GHS)<InfoTip text="The total you aim to raise. Progress is measured against it. Leave it off if you would rather keep the fundraiser open." /></Label>
                {form.noTarget ? (
                  <p className="flex h-10 items-center rounded-md border border-dashed border-border px-3 text-[13px] text-muted-foreground">No target, keeps collecting</p>
                ) : (
                  <Input type="number" min={1} placeholder="100000" value={form.targetAmount} onChange={(e) => f("targetAmount", e.target.value)} required />
                )}
              </div>
              <div className="space-y-2">
                <Label className="inline-flex items-center gap-1.5">Smallest gift (GHS) <span className="font-normal text-muted-foreground">(optional)</span><InfoTip text="Members see this amount filled in and can't give less. Leave it blank and each member types the amount they want to give." /></Label>
                <Input type="number" min={1} step="0.01" placeholder="Members choose" value={form.minContribution} onChange={(e) => f("minContribution", e.target.value)} />
              </div>
            </div>
            <CheckOption
              id="no-target"
              checked={form.noTarget}
              onChange={(v) => f("noTarget", v)}
              label="No target, keep it open"
              hint="The fundraiser just keeps collecting. Members see what has been raised, with no goal or progress bar. You can add a target later."
            />
            <div className="space-y-2 sm:max-w-[calc(50%-0.5rem)]">
              <Label>Deadline</Label>
              <Input type="date" value={form.deadline} onChange={(e) => f("deadline", e.target.value)} required />
            </div>
          </FormSection>

          <FormSection title="Who can give">
            <AudienceScopePicker
              mode={form.audienceMode}
              onModeChange={(mode) => f("audienceMode", mode)}
              communityId={form.communityId}
              onCommunityChange={(v) => f("communityId", v)}
              communities={communities}
              yearGroups={form.yearGroups}
              onYearGroupsChange={(years) => f("yearGroups", years)}
              supportsCommunity
              hideYearGroups={isCommunity}
              restricted={!isSuperAdmin ? { reason: "Regular admins cannot choose an audience. This fundraiser will be restricted to your assigned year group or community." } : undefined}
            />
          </FormSection>

          <FormSection title="Banner and video" hint="Both optional.">
            <div className="space-y-2">
              <Label>Banner image</Label>
              <ImageUpload
                file={form.bannerImage}
                existingUrl={form.existingBannerUrl}
                onChange={(file) => setForm(prev => ({ ...prev, bannerImage: file }))}
                onClearExisting={() => setForm(prev => ({ ...prev, existingBannerUrl: "" }))}
                label="Upload banner image"
              />
            </div>
            <div className="space-y-2">
              <Label>YouTube video link</Label>
              <Input type="url" placeholder="https://youtube.com/…" value={form.youtubeVideoUrl} onChange={(e) => f("youtubeVideoUrl", e.target.value)} />
              {form.youtubeVideoUrl && <YouTubePreview url={form.youtubeVideoUrl} />}
            </div>
          </FormSection>

          {isSuperAdmin && (
            <FormSection title="On your website">
              <CheckOption
                id="show-on-website"
                checked={form.showOnWebsite && form.audienceMode !== "community"}
                disabled={form.audienceMode === "community"}
                onChange={(v) => f("showOnWebsite", v)}
                label="Show this fundraiser on your website"
                hint={form.audienceMode === "community"
                  ? "A community's own fundraiser stays private to that community."
                  : "It appears in your website's Fundraisers and dues section. Members sign in to give; anyone else can give without an account."}
              />
            </FormSection>
          )}

          <FormSection title="How members give">
            <GivingRulesFields
              idPrefix="campaign"
              mode={form.givingMode}
              afterDeadline={form.afterDeadline}
              onModeChange={(v) => f("givingMode", v)}
              onAfterDeadlineChange={(v) => f("afterDeadline", v)}
            />
            {manualPaymentsEnabled && (
              <CheckOption
                id="manual-pay"
                checked={form.allowManualPayments}
                onChange={(v) => f("allowManualPayments", v)}
                label="Accept bank and mobile money transfers"
                hint="Members can pay outside the card checkout and you confirm each payment."
              />
            )}
          {manualPaymentsEnabled && form.allowManualPayments && (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="p-4 border border-border rounded-lg space-y-2">
                  <h4 className="text-sm font-bold">Bank Account</h4>
                  <div className="space-y-1.5"><Label>Account number</Label><Input value={form.bankAccountNumber} onChange={(e) => f("bankAccountNumber", e.target.value)} /></div>
                  <div className="space-y-1.5"><Label>Account name</Label><Input value={form.bankAccountName} onChange={(e) => f("bankAccountName", e.target.value)} /></div>
                  <div className="space-y-1.5"><Label>Bank name</Label><Input value={form.bankName} onChange={(e) => f("bankName", e.target.value)} /></div>
                  <div className="space-y-1.5"><Label>Branch</Label><Input value={form.bankBranch} onChange={(e) => f("bankBranch", e.target.value)} /></div>
                </div>
                <div className="p-4 border border-border rounded-lg space-y-2">
                  <h4 className="text-sm font-bold">Mobile Money</h4>
                  <div className="space-y-1.5"><Label>Mobile money number</Label><Input type="tel" value={form.mobileMoneyNumber} onChange={(e) => f("mobileMoneyNumber", e.target.value)} /></div>
                  <div className="space-y-1.5"><Label>Account name</Label><Input value={form.mobileMoneyName} onChange={(e) => f("mobileMoneyName", e.target.value)} /></div>
                  <div className="space-y-1.5"><Label>Provider</Label><Input placeholder="MTN, Telecel or AT" value={form.mobileMoneyProvider} onChange={(e) => f("mobileMoneyProvider", e.target.value)} /></div>
                </div>
              </div>
            )}
          </FormSection>
          </form>
  );
}

export default function AdminCampaignsPage() {
  const { user } = useAuth();
  const isSuperAdmin = user?.role === "SuperAdmin";

  const [showCreate, setShowCreate] = useState(false);
  const [editCampaign, setEditCampaign] = useState<Campaign | null>(null);
  const [closeTarget, setCloseTarget] = useState<Campaign | null>(null);
  const [archiveTarget, setArchiveTarget] = useState<Campaign | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<Campaign | null>(null);
  const [unarchiveTarget, setUnarchiveTarget] = useState<Campaign | null>(null);
  const [statusFilter, setStatusFilter] = useState("");

  const statusCounts = useFilterCounts(["admin-campaigns"], ["", "Active", "Closed", "Completed", "Archived"], async (s) => (await getCampaigns(1, 1, s || undefined)).totalCount);
  const [page, setPage] = useState(1);
  const pageSize = 20;
  const qc = useQueryClient();

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["admin-campaigns", statusFilter, page],
    queryFn: () => getCampaigns(page, pageSize, statusFilter || undefined),
    placeholderData: (prev) => prev,
  });
  const { data: communities = [] } = useQuery({ queryKey: ["communities"], queryFn: getCommunities });

  const createMut = useMutation({
    mutationFn: (f: FormState) => createCampaign({
      communityId: isSuperAdmin && f.audienceMode === "community" ? f.communityId || undefined : undefined,
      title: f.title, description: f.description,
      targetAmount: f.noTarget ? 0 : Number(f.targetAmount), amountPerMember: Number(f.minContribution) || 0,
      deadline: f.deadline,
      yearGroups: isSuperAdmin && f.audienceMode === "yearGroups" ? f.yearGroups : undefined,
      bannerImage: f.bannerImage || undefined,
      youtubeVideoUrl: f.youtubeVideoUrl || undefined,
      allowManualPayments: f.allowManualPayments,
      ...givingFlags(f.givingMode),
      afterDeadline: f.afterDeadline,
      showOnWebsite: isSuperAdmin ? f.showOnWebsite && f.audienceMode !== "community" : undefined,
      bankAccountNumber: f.bankAccountNumber || undefined,
      bankAccountName: f.bankAccountName || undefined,
      bankName: f.bankName || undefined,
      bankBranch: f.bankBranch || undefined,
      mobileMoneyNumber: f.mobileMoneyNumber || undefined,
      mobileMoneyName: f.mobileMoneyName || undefined,
      mobileMoneyProvider: f.mobileMoneyProvider || undefined,
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setShowCreate(false); toast.success("Fundraiser created"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const updateMut = useMutation({
    mutationFn: ({ id, f, status }: { id: string; f: FormState; status: string }) => updateCampaign(id, {
      communityId: isSuperAdmin && f.audienceMode === "community" ? f.communityId || undefined : undefined,
      title: f.title, description: f.description || undefined, deadline: f.deadline, status,
      targetAmount: f.noTarget ? 0 : Number(f.targetAmount), amountPerMember: Number(f.minContribution) || 0,
      yearGroups: isSuperAdmin && f.audienceMode === "yearGroups" ? f.yearGroups : undefined,
      bannerImage: f.bannerImage || undefined, youtubeVideoUrl: f.youtubeVideoUrl || undefined,
      allowManualPayments: f.allowManualPayments,
      ...givingFlags(f.givingMode),
      afterDeadline: f.afterDeadline,
      showOnWebsite: isSuperAdmin ? f.showOnWebsite && f.audienceMode !== "community" : undefined,
      bankAccountNumber: f.bankAccountNumber || undefined,
      bankAccountName: f.bankAccountName || undefined,
      bankName: f.bankName || undefined,
      bankBranch: f.bankBranch || undefined,
      mobileMoneyNumber: f.mobileMoneyNumber || undefined,
      mobileMoneyName: f.mobileMoneyName || undefined,
      mobileMoneyProvider: f.mobileMoneyProvider || undefined,
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setEditCampaign(null); toast.success("Fundraiser updated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const closeMut = useMutation({
    mutationFn: (id: string) => updateCampaign(id, { status: "Closed" }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setCloseTarget(null); toast.success("Fundraiser closed"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const archiveMut = useMutation({
    mutationFn: (id: string) => archiveCampaign(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setArchiveTarget(null); toast.success("Fundraiser archived"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const deleteMut = useMutation({
    mutationFn: (id: string) => deleteCampaign(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setDeleteTarget(null); toast.success("Fundraiser deleted"); },
    onError: (e) => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setDeleteTarget(null); toast.error(handleApiError(e)); },
  });

  const unarchiveMut = useMutation({
    mutationFn: (id: string) => unarchiveCampaign(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); setUnarchiveTarget(null); toast.success("Fundraiser restored"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const activateMut = useMutation({
    mutationFn: (id: string) => activateCampaign(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-campaigns"] }); toast.success("Fundraiser activated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const campaigns = (data?.results ?? []).filter((c) => !c.isMembershipCampaign);
  const totalPages = data?.totalPages ?? 1;

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-4">
      <header className="flex items-end justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Fundraisers</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">Initiatives outside standard membership dues.</p>
        </div>
        <Button onClick={() => setShowCreate(true)}>
          <Plus size={16} />Create fundraiser
        </Button>
      </header>

      <FormSheet
        open={showCreate || editCampaign !== null}
        onClose={() => { setShowCreate(false); setEditCampaign(null); }}
        title={editCampaign ? "Edit fundraiser" : "Create fundraiser"}
        description={editCampaign ? editCampaign.title : "Set a deadline, and a target if you want one. Members pay online and you follow progress here."}
        formId="campaign-form"
        submitLabel={editCampaign ? "Save changes" : "Create fundraiser"}
        saving={createMut.isPending || updateMut.isPending}
        size="lg"
      >
        {editCampaign ? (
          <CampaignForm
            key={editCampaign.id}
            id="campaign-form"
            init={{
            title: editCampaign.title,
            description: editCampaign.description ?? "",
            targetAmount: editCampaign.targetAmount > 0 ? String(editCampaign.targetAmount) : "",
            noTarget: editCampaign.targetAmount <= 0 && !editCampaign.isMembershipCampaign,
            minContribution: editCampaign.amountPerMember > 0 ? String(editCampaign.amountPerMember) : "",
            deadline: editCampaign.deadline.split("T")[0],
            audienceMode: inferAudienceMode(editCampaign.communityId, editCampaign.yearGroups),
            yearGroups: editCampaign.yearGroups ?? [],
            bannerImage: null,
            existingBannerUrl: editCampaign.bannerImageUrl ?? "",
            youtubeVideoUrl: editCampaign.youtubeVideoUrl ?? "",
            allowManualPayments: editCampaign.allowManualPayments,
            givingMode: givingModeOf(editCampaign.allowPledges, editCampaign.pledgeOnly),
            afterDeadline: editCampaign.afterDeadline ?? "Everyone",
            showOnWebsite: editCampaign.showOnWebsite ?? false,
            bankAccountNumber: editCampaign.bankAccount?.accountNumber ?? "",
            bankAccountName: editCampaign.bankAccount?.accountName ?? "",
            bankName: editCampaign.bankAccount?.bankName ?? "",
            bankBranch: editCampaign.bankAccount?.branch ?? "",
            mobileMoneyNumber: editCampaign.mobileMoneyAccount?.mobileMoneyNumber ?? "",
            mobileMoneyName: editCampaign.mobileMoneyAccount?.name ?? "",
            mobileMoneyProvider: editCampaign.mobileMoneyAccount?.provider ?? "",
            communityId: editCampaign.communityId ?? "",
          }}
            isSuperAdmin={isSuperAdmin}
            onSave={(f) => updateMut.mutate({ id: editCampaign.id, f, status: editCampaign.status })}
          />
        ) : showCreate ? (
          <CampaignForm id="campaign-form" init={emptyForm} isSuperAdmin={isSuperAdmin} onSave={(f) => createMut.mutate(f)} />
        ) : null}
      </FormSheet>

      {/* Status Filter — flat pill row matching the design */}
      <ChipRow label="Filter" activeKey={String(statusFilter)}>
        {["", "Active", "Closed", "Completed", "Archived"].map((s) => (
          <button
            key={s}
            aria-pressed={statusFilter === s}
            onClick={() => { setStatusFilter(s); setPage(1); }}
            className={cn(
              "px-3 py-1.5 border text-[12.5px] font-semibold transition-colors",
              statusFilter === s ? "bg-primary/10 text-primary border-blue-300" : "bg-white text-foreground border-border hover:bg-muted"
            )}
          >
            {withCount(s === "" ? "All" : s, statusCounts[s])}
          </button>
        ))}
      </ChipRow>

      {isError || (!isLoading && !data) ? (
        <LoadError onRetry={() => refetch()} />
      ) : isLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
          {Array.from({ length: 3 }).map((_, i) => <CardSkeleton key={i} />)}
        </div>
      ) : campaigns.length === 0 ? (
        <EmptyState icon={<Plus size={40} />} title="Fundraisers collect money from members" description="A fundraiser has a deadline, an amount per member and, if you want one, a target. Members pay online and you follow progress here. Membership dues are set up the same way." action={<Button onClick={() => setShowCreate(true)}><Plus size={14} />Create fundraiser</Button>} />
      ) : (
        <div className={`grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 ${CARD_GRID}`}>
          {campaigns.map((c) => {
            const targetMembers = c.isMembershipCampaign ? Math.max(1, Math.round(c.targetAmount / c.amountPerMember)) : null;
            const pct = c.isMembershipCampaign
              ? Math.round((c.paidCount / (targetMembers ?? 1)) * 100)
              : c.targetAmount > 0
                ? Math.round((c.collectedAmount / c.targetAmount) * 100)
                : 0;
            const openEnded = !c.isMembershipCampaign && c.targetAmount <= 0;
            return (
              <Card key={c.id} className="flex flex-col">
                <CardContent className="p-[18px] flex flex-col flex-1 gap-3">
                  <div className="flex items-start justify-between gap-2">
                    <Badge variant={statusVariant[c.status]}>{c.status}</Badge>
                  </div>
                  <div>
                    <h3 className="font-semibold text-[14px] leading-snug line-clamp-2">{c.title}</h3>
                    <p className="text-[12.5px] text-muted-foreground mt-1">
                      {c.yearGroups && c.yearGroups.length > 0
                        ? (c.yearGroups.length === 1 ? `Cohort ${c.yearGroups[0]}` : `Cohorts ${c.yearGroups.slice(0, 2).join(", ")}${c.yearGroups.length > 2 ? "…" : ""}`)
                        : c.communityId
                          ? (communities.find((cm) => cm.id === c.communityId)?.name ?? "Community")
                          : "All members"}
                      {" · "}
                      {c.allowManualPayments ? "Online + manual payments" : "Online payments"}
                    </p>
                  </div>

                  {!openEnded && <Progress value={Math.min(pct, 100)} className="h-2" />}
                  <div className="flex items-center justify-between text-[13px] tabular-nums">
                    <b>{c.isMembershipCampaign ? `${c.paidCount} paid` : `${formatCurrencyFit(c.collectedAmount)} collected`}</b>
                    <span className="text-muted-foreground">{c.isMembershipCampaign ? `${targetMembers} target` : openEnded ? "No target" : `${formatCurrencyFit(c.targetAmount)} target`}</span>
                  </div>

                  <p className="text-[12px] text-muted-foreground border-t border-border pt-3 mt-1">
                    Deadline {formatDate(c.deadline)} &middot; {c.paidCount} contributors
                  </p>

                  <div className="mt-auto space-y-2">
                    <div className="flex gap-2">
                      <Link href={`/campaigns/${c.id}`} className="flex-1">
                        <Button variant="outline" size="sm" className="w-full">
                          <Eye size={13} />View details
                        </Button>
                      </Link>
                      <DropdownMenu>
                        <DropdownMenuTrigger asChild>
                          <Button variant="outline" size="sm" aria-label={`More actions for ${c.title}`} className="px-3">
                            <MoreHorizontal size={15} />
                          </Button>
                        </DropdownMenuTrigger>
                        <DropdownMenuContent align="end" className="min-w-[180px]">
                          {c.status === "Active" && (
                            <DropdownMenuItem onSelect={() => setEditCampaign(c)}><Pencil size={14} />Edit</DropdownMenuItem>
                          )}
                          {c.status === "Active" && (
                            <DropdownMenuItem destructive onSelect={() => setCloseTarget(c)}>Close fundraiser</DropdownMenuItem>
                          )}
                          {c.status === "Completed" && (
                            <DropdownMenuItem onSelect={() => activateMut.mutate(c.id)}><Plus size={14} />Re-open</DropdownMenuItem>
                          )}
                          {c.status !== "Active" && c.status !== "Archived" && (
                            <DropdownMenuItem onSelect={() => setArchiveTarget(c)}><Archive size={14} />Archive</DropdownMenuItem>
                          )}
                          {c.status === "Archived" && (
                            <DropdownMenuItem onSelect={() => setUnarchiveTarget(c)}><ArchiveRestore size={14} />Restore</DropdownMenuItem>
                          )}
                          {c.canDelete && (
                            <DropdownMenuItem destructive onSelect={() => setDeleteTarget(c)}><Trash2 size={14} />Delete</DropdownMenuItem>
                          )}
                        </DropdownMenuContent>
                      </DropdownMenu>
                    </div>
                    {c.status === "Active" && (
                      <MemberShareButton fill memberPath={c.isMembershipCampaign ? `/contributions/${c.id}` : `/give/${c.id}`} title={c.title} message={c.isMembershipCampaign ? shareMessages.dues({ title: c.title, amount: c.amountPerMember, deadline: c.deadline }) : shareMessages.fundraiser({ title: c.title, target: c.targetAmount, raised: c.collectedAmount, contributors: c.paidCount, description: c.description })} />
                    )}
                  </div>
                </CardContent>
              </Card>
            );
          })}
        </div>
      )}

      <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />

      <ConfirmModal
        open={!!closeTarget}
        title="Close Fundraiser"
        message={`Close "${closeTarget?.title}"? This is irreversible: once closed, the fundraiser cannot be reopened. Please confirm that you want to finalize and disburse online payment contributions now.`}
        confirmLabel="Close Fundraiser"
        variant="destructive"
        isLoading={closeMut.isPending}
        onConfirm={() => closeTarget && closeMut.mutate(closeTarget.id)}
        onCancel={() => setCloseTarget(null)}
      />
      <ConfirmModal
        open={!!archiveTarget}
        title="Archive Fundraiser"
        message={`Archive "${archiveTarget?.title}"? It will be hidden from members but can be restored later.`}
        confirmLabel="Archive"
        variant="default"
        isLoading={archiveMut.isPending}
        onConfirm={() => archiveTarget && archiveMut.mutate(archiveTarget.id)}
        onCancel={() => setArchiveTarget(null)}
      />
      <ConfirmModal
        open={!!deleteTarget}
        title="Delete Fundraiser"
        message={`Delete "${deleteTarget?.title}"? Nobody has paid or pledged yet, so nothing is lost, but its page, updates and share links stop working. This can't be undone.`}
        confirmLabel="Delete"
        variant="destructive"
        isLoading={deleteMut.isPending}
        onConfirm={() => deleteTarget && deleteMut.mutate(deleteTarget.id)}
        onCancel={() => setDeleteTarget(null)}
      />
      <ConfirmModal
        open={!!unarchiveTarget}
        title="Restore Fundraiser"
        message={`Restore "${unarchiveTarget?.title}" from archive? It will be set back to Closed.`}
        confirmLabel="Restore"
        variant="default"
        isLoading={unarchiveMut.isPending}
        onConfirm={() => unarchiveTarget && unarchiveMut.mutate(unarchiveTarget.id)}
        onCancel={() => setUnarchiveTarget(null)}
      />
    </div>
  );
}
