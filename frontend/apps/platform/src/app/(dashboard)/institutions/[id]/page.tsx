"use client";

import { compressImage } from "@alumni/ui";
import { useRef, useState } from "react";
import { EmptyState } from "@alumni/ui";
import Link from "next/link";
import { Plus, Trash2, Copy, ExternalLink, X, Pencil } from "@alumni/ui";
import { notFound, useParams, useRouter } from "next/navigation";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Card, CardContent, Skeleton, CardSkeleton } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Textarea } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import { FormError } from "@alumni/ui";
import { DropdownMenu, DropdownMenuTrigger, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator } from "@alumni/ui";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@alumni/ui";
import { BrandPreview } from "@alumni/ui";
import { ColorPicker } from "@alumni/ui";
import { formatCurrency, formatCurrencyFit } from "@alumni/ui";
import {
  getInstitution, updateInstitutionBranding, updateInstitutionStatus, updateInstitutionName, updateInstitutionSlug, deleteInstitution, updateInstitutionMemberPolicy,
  updateInstitutionAutoApproveMembers,
  updateInstitutionOrganizationType,
  updateInstitutionFeatures, getFeatureCatalog, updateBroadcastChannels, updatePaidEvents, updateFundraiserAccounts,
  updateInstitutionPayments, getInstitutionRevenue, getInstitutionPayments, type PlatformPayment,
  getPaymentDetail, type PaymentDetail,
  updateInstitutionLandingContent, STORY_ICON_OPTIONS, type LandingPageStory, type NewsBanner,
  uploadPlatformImage,
  getInstitutionStaff, inviteInstitutionStaff, setInstitutionStaffDisabled, deleteInstitutionStaff, type InstitutionStaffMember,
} from "@/lib/platform-api";
import { handleApiError } from "@/lib/api-client";
import { SettlementAccountFields } from "@alumni/ui";
import { getBanks, resolveAccount, getTeamAssignees, reassignWork } from "@/lib/platform-api";
import { useAuth } from "@/hooks/use-auth";
import { InstitutionActivationCard } from "@/components/platform/institution-activation-card";
import { InstitutionNotifyTab } from "@/components/platform/institution-notify-tab";
import { InstitutionDomainCard } from "@/components/platform/institution-domain-card";
import { InstitutionIntegrationsTab } from "@/components/platform/institution-integrations-tab";

const TABS = ["Overview", "Branding", "Features", "Content", "Admins", "Payments", "Notify", "Integrations"] as const;

const EMPTY_STORY: LandingPageStory = { icon: "Briefcase", eyebrow: "", scenario: "", description: "", imageUrl: "" };
const EMPTY_BANNER: NewsBanner = { enabled: false, text: "", linkText: "", linkUrl: "" };

const statusBadge: Record<string, { label: string; variant: "info" | "success" | "warning" | "destructive" }> = {
  Active: { label: "Active", variant: "success" },
  Suspended: { label: "Suspended", variant: "destructive" },
};

/** A URL text field with an "Upload" button beside it — uploads to S3-backed storage and fills the field, instead of requiring a hand-pasted hosted URL. */
function ImageUrlField({ label, hint, value, onChange, placeholder, institutionSlug }: {
  label: string; hint?: string; value: string; onChange: (url: string) => void; placeholder: string; institutionSlug?: string;
}) {
  const fileInputRef = useRef<HTMLInputElement>(null);
  const uploadMutation = useMutation({
    mutationFn: (file: File) => uploadPlatformImage(file, institutionSlug),
    onSuccess: (url) => { onChange(url); toast.success("Image uploaded"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  return (
    <div className="space-y-1.5">
      <Label>{label}</Label>
      {hint && <p className="text-[12px] text-muted-foreground -mt-0.5">{hint}</p>}
      <div className="flex items-center gap-2">
        {value && (
          <div className="shrink-0 h-9 w-9 rounded-lg overflow-hidden border border-border bg-muted/30">
            <img src={value} alt="" className="w-full h-full object-cover" />
          </div>
        )}
        <Input value={value} onChange={(e) => onChange(e.target.value)} placeholder={placeholder} />
        <input
          ref={fileInputRef}
          type="file"
          accept="image/*"
          className="hidden"
          onChange={(e) => {
            const file = e.target.files?.[0];
            if (file) void compressImage(file).then((smaller) => uploadMutation.mutate(smaller));
            e.target.value = "";
          }}
        />
        <Button type="button" variant="outline" size="sm" className="shrink-0" onClick={() => fileInputRef.current?.click()} disabled={uploadMutation.isPending}>
          {uploadMutation.isPending ? "Uploading…" : "Upload"}
        </Button>
      </div>
    </div>
  );
}

/** Like ImageUrlField, but for a list of hero photos shown as a carousel — upload adds a new item instead of replacing the one value. */
function HeroImagesField({ urls, onChange, institutionSlug }: {
  urls: string[]; onChange: (urls: string[]) => void; institutionSlug?: string;
}) {
  const fileInputRef = useRef<HTMLInputElement>(null);
  const uploadMutation = useMutation({
    mutationFn: (file: File) => uploadPlatformImage(file, institutionSlug),
    onSuccess: (url) => { onChange([...urls, url]); toast.success("Image uploaded"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  return (
    <div className="space-y-2">
      <input
        ref={fileInputRef}
        type="file"
        accept="image/*"
        className="hidden"
        onChange={(e) => {
          const file = e.target.files?.[0];
          if (file) void compressImage(file).then((smaller) => uploadMutation.mutate(smaller));
          e.target.value = "";
        }}
      />
      {urls.length > 0 && (
        <div className="grid grid-cols-3 sm:grid-cols-4 gap-2">
          {urls.map((url, i) => (
            <div key={i} className="relative group aspect-square rounded-lg overflow-hidden border border-border bg-muted/30">
              <img src={url} alt="" className="w-full h-full object-cover" />
              <button
                type="button"
                className="absolute top-1 right-1 h-5 w-5 rounded-full bg-black/60 text-white flex items-center justify-center opacity-0 group-hover:opacity-100 transition-opacity"
                onClick={() => onChange(urls.filter((_, idx) => idx !== i))}
                aria-label="Remove image"
              >
                <X size={11} />
              </button>
            </div>
          ))}
        </div>
      )}
      <Button type="button" variant="outline" size="sm" onClick={() => fileInputRef.current?.click()} disabled={uploadMutation.isPending}>
        {uploadMutation.isPending ? "Uploading…" : "Add photo"}
      </Button>
    </div>
  );
}

/**
 * Which broadcast channels this institution may spend on. SMS and email broadcasts cost money, so they are off until switched
 * on here; in-app broadcasts are free and always available. Platform staff with access to money decisions only.
 */
function BroadcastChannelsCard({ institutionId, email, sms }: { institutionId: string; email: boolean; sms: boolean }) {
  const qc = useQueryClient();
  const save = useMutation({
    mutationFn: (next: { email: boolean; sms: boolean }) => updateBroadcastChannels(institutionId, next),
    onSuccess: () => { toast.success("Broadcast channels updated"); qc.invalidateQueries({ queryKey: ["institution", institutionId] }); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const rows: { key: "email" | "sms"; label: string; hint: string; on: boolean }[] = [
    { key: "email", label: "Email", hint: "Costs per message. Needed for email broadcasts to members.", on: email },
    { key: "sms", label: "SMS", hint: "Costs per message and the most expensive channel. Sent to every member with a phone number.", on: sms },
  ];
  return (
    <Card className="max-w-[1100px] mb-5">
      <div className="px-5 py-4 border-b border-border">
        <p className="text-[14px] font-semibold">Broadcast channels</p>
        <p className="text-[12px] text-muted-foreground mt-0.5">
          In-app broadcasts are free and always available. Switch on the others only for institutions that should spend on them. Enforced on the server.
        </p>
      </div>
      <CardContent className="p-5 space-y-3">
        {rows.map((r) => (
          <label key={r.key} className="flex cursor-pointer items-start justify-between gap-4 border border-border px-4 py-3">
            <span className="min-w-0">
              <span className="block text-[13.5px] font-semibold">{r.label}</span>
              <span className="block text-[12.5px] text-muted-foreground">{r.hint}</span>
            </span>
            <input
              type="checkbox"
              checked={r.on}
              disabled={save.isPending}
              onChange={(e) => save.mutate({ email, sms, [r.key]: e.target.checked })}
              className="mt-1 size-4 shrink-0 accent-[var(--primary)]"
              aria-label={`Allow ${r.label} broadcasts`}
            />
          </label>
        ))}
        <p className="text-[12.5px] text-muted-foreground">In-app: always on.</p>
      </CardContent>
    </Card>
  );
}

/** Whether this institution may charge to RSVP to events. The money goes to the institution's payout account, so that has to exist first. */
/** Whether each fundraiser may be paid into an account of its own. Only a platform SuperAdmin can change it; Billing sees it. */
function FundraiserAccountsCard({ institutionId, enabled, canChange }: { institutionId: string; enabled: boolean; canChange: boolean }) {
  const qc = useQueryClient();
  const save = useMutation({
    mutationFn: (next: boolean) => updateFundraiserAccounts(institutionId, next),
    onSuccess: (_d, next) => { toast.success(next ? "Fundraiser accounts turned on" : "Fundraiser accounts turned off"); qc.invalidateQueries({ queryKey: ["institution", institutionId] }); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  return (
    <Card className="max-w-[1100px] mb-5">
      <div className="px-5 py-4 border-b border-border">
        <p className="text-[14px] font-semibold">Accounts for single fundraisers</p>
        <p className="text-[12px] text-muted-foreground mt-0.5">
          Lets this institution&apos;s super admins give a fundraiser its own bank or mobile money account. Each account still needs approving under Billing. Off by default.
        </p>
      </div>
      <CardContent className="p-5 space-y-3">
        <label className={`flex items-start justify-between gap-4 border border-border px-4 py-3 ${canChange ? "cursor-pointer" : ""}`}>
          <span className="min-w-0">
            <span className="block text-[13.5px] font-semibold">Allow a fundraiser its own account</span>
            <span className="block text-[12.5px] text-muted-foreground">
              Its payments go into that account instead of its group&apos;s, its year group&apos;s or the institution&apos;s. Membership dues never change account.
            </span>
          </span>
          <input
            type="checkbox"
            checked={enabled}
            disabled={!canChange || save.isPending}
            onChange={(e) => save.mutate(e.target.checked)}
            className="mt-1 size-4 shrink-0 accent-[var(--primary)]"
            aria-label="Allow a fundraiser its own account"
          />
        </label>
        {!canChange && <p className="text-[12.5px] text-muted-foreground">Only a platform super admin can change this.</p>}
        {enabled && (
          <p className="text-[12.5px] text-muted-foreground">
            Turning this off stops new accounts being sent or approved. Accounts already approved keep receiving their fundraiser&apos;s payments.
          </p>
        )}
      </CardContent>
    </Card>
  );
}

function PaidEventsCard({ institutionId, enabled, payoutReady }: { institutionId: string; enabled: boolean; payoutReady: boolean }) {
  const qc = useQueryClient();
  const save = useMutation({
    mutationFn: (next: boolean) => updatePaidEvents(institutionId, next),
    onSuccess: (_d, next) => { toast.success(next ? "Paid events turned on" : "Paid events turned off"); qc.invalidateQueries({ queryKey: ["institution", institutionId] }); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  return (
    <Card className="max-w-[1100px] mb-5">
      <div className="px-5 py-4 border-b border-border">
        <p className="text-[14px] font-semibold">Paid events</p>
        <p className="text-[12px] text-muted-foreground mt-0.5">
          Lets this institution charge members to RSVP to its events. Off by default; turn it on whenever you like. Enforced on the server.
        </p>
      </div>
      <CardContent className="p-5 space-y-3">
        <label className="flex cursor-pointer items-start justify-between gap-4 border border-border px-4 py-3">
          <span className="min-w-0">
            <span className="block text-[13.5px] font-semibold">Allow paid RSVPs</span>
            <span className="block text-[12.5px] text-muted-foreground">
              Members pay online when they RSVP. Paid RSVPs are final: no cancelling and no refunds, and the institution cannot cancel a paid event.
            </span>
          </span>
          <input
            type="checkbox"
            checked={enabled}
            disabled={save.isPending}
            onChange={(e) => save.mutate(e.target.checked)}
            className="mt-1 size-4 shrink-0 accent-[var(--primary)]"
            aria-label="Allow paid RSVPs"
          />
        </label>
        {!payoutReady && (
          <p className="text-[12.5px] text-muted-foreground">
            You can turn this on now. The institution can&apos;t create a paid event until its payout account is set up on the Payments tab, so the money never goes to the platform account.
          </p>
        )}
        {!enabled ? null : (
          <p className="text-[12.5px] text-muted-foreground">
            Turning this off stops new paid events and new paid RSVPs. RSVPs already paid stay valid.
          </p>
        )}
      </CardContent>
    </Card>
  );
}

/** Who is responsible for this institution's growth, and a way to hand it to someone else on the team. */
function OwnerRow({ institutionId, ownerStaffId, ownerName }: { institutionId: string; ownerStaffId: string | null; ownerName: string | null }) {
  const qc = useQueryClient();
  const [changing, setChanging] = useState(false);
  const assignees = useQuery({ queryKey: ["team-assignees"], queryFn: getTeamAssignees, enabled: changing });
  const move = useMutation({
    mutationFn: (toStaffId: string) => reassignWork({ toStaffId, institutionIds: [institutionId] }),
    onSuccess: (r) => {
      if (r.institutions === 0) { toast.error("That institution could not be reassigned."); return; }
      toast.success("Owner updated");
      setChanging(false);
      qc.invalidateQueries({ queryKey: ["institution", institutionId] });
      qc.invalidateQueries({ queryKey: ["institutions"] });
      qc.invalidateQueries({ queryKey: ["team"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  return (
    <div className="border-t border-border pt-3">
      <div className="flex items-center justify-between gap-4">
        <div>
          <span className="text-muted-foreground">Owner</span>
          <p className="mt-1 font-semibold">{ownerName ?? "No owner yet"}</p>
        </div>
        <Button type="button" variant="outline" size="sm" onClick={() => setChanging((v) => !v)}>{ownerStaffId ? "Change" : "Assign"}</Button>
      </div>
      {changing && (
        <select
          aria-label="New owner"
          defaultValue=""
          disabled={move.isPending || assignees.isLoading}
          onChange={(e) => e.target.value && move.mutate(e.target.value)}
          className="mt-2.5 h-9 w-full rounded-md border border-border bg-background px-3 text-[13px]"
        >
          <option value="" disabled>{assignees.isLoading ? "Loading…" : "Choose who takes this over"}</option>
          {(assignees.data ?? []).map((a) => <option key={a.id} value={a.id}>{a.name} ({a.role})</option>)}
        </select>
      )}
    </div>
  );
}

export default function InstitutionDetailPage() {
  const { isSuperAdmin, user: signedIn } = useAuth();
  // A representative follows an institution's growth. Branding, features, payments and the rest belong to the team.
  const isRepresentative = signedIn?.role === "Representative";
  const visibleTabs = isRepresentative ? TABS.filter((t) => t === "Overview") : TABS.filter((t) => t !== "Integrations" || isSuperAdmin);
  const { id } = useParams<{ id: string }>();
  const router = useRouter();
  const queryClient = useQueryClient();
  const [tab, setTab] = useState<(typeof TABS)[number]>("Overview");

  const { data: inst, isLoading, isError } = useQuery({
    queryKey: ["institution", id],
    queryFn: () => getInstitution(id),
    retry: false,
  });
  const { data: featureCatalog = [] } = useQuery({ queryKey: ["feature-catalog"], queryFn: getFeatureCatalog });
  const { data: revenue } = useQuery({
    queryKey: ["institution-revenue", id],
    queryFn: () => getInstitutionRevenue(id),
    enabled: tab === "Payments",
  });
  const [paymentsPage, setPaymentsPage] = useState(1);
  const [paymentsSource, setPaymentsSource] = useState("");
  const [paymentsStatus, setPaymentsStatus] = useState("");
  const { data: paymentsList, isLoading: paymentsListLoading } = useQuery({
    queryKey: ["institution-payments", id, paymentsPage, paymentsSource, paymentsStatus],
    queryFn: () => getInstitutionPayments(id, paymentsPage, 20, paymentsStatus || undefined, paymentsSource || undefined),
    enabled: tab === "Payments",
  });
  const [selectedPayment, setSelectedPayment] = useState<{ id: string; source: string } | null>(null);
  const { data: paymentDetail, isLoading: paymentDetailLoading } = useQuery({
    queryKey: ["payment-detail", id, selectedPayment?.id, selectedPayment?.source],
    queryFn: () => getPaymentDetail(id, selectedPayment!.id, selectedPayment!.source),
    enabled: !!selectedPayment,
  });
  const { data: staff = [], isLoading: staffLoading } = useQuery({
    queryKey: ["institution-staff", id],
    queryFn: () => getInstitutionStaff(id),
    enabled: tab === "Admins",
  });

  const invalidate = () => {
    queryClient.invalidateQueries({ queryKey: ["institution", id] });
    queryClient.invalidateQueries({ queryKey: ["institutions"] });
  };

  const statusMutation = useMutation({
    mutationFn: (status: string) => updateInstitutionStatus(id, status),
    onSuccess: (updated) => {
      toast.success(`Institution status set to ${updated.status}`);
      invalidate();
      // The platform dashboard's summary counts (active/suspended, etc.)
      // read a separate query keyed off dashboard-summary.
      queryClient.invalidateQueries({ queryKey: ["dashboard-summary"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [renameOpen, setRenameOpen] = useState(false);
  const [nameDraft, setNameDraft] = useState("");
  const nameMutation = useMutation({
    mutationFn: (name: string) => updateInstitutionName(id, name),
    onSuccess: () => {
      toast.success("Institution renamed");
      invalidate();
      setRenameOpen(false);
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [slugOpen, setSlugOpen] = useState(false);
  const [slugDraft, setSlugDraft] = useState("");
  const [deleteOpen, setDeleteOpen] = useState(false);
  const [deleteConfirmation, setDeleteConfirmation] = useState("");
  const slugMutation = useMutation({
    mutationFn: (slug: string) => updateInstitutionSlug(id, slug),
    onSuccess: () => {
      toast.success("Institution URL updated");
      invalidate();
      setSlugOpen(false);
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const deleteMutation = useMutation({
    mutationFn: () => deleteInstitution(id),
    onSuccess: () => {
      toast.success("Institution deleted");
      queryClient.invalidateQueries({ queryKey: ["institutions"] });
      router.push("/institutions");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const memberPolicyMutation = useMutation({
    mutationFn: (policy: "ApprovedOnly" | "DuesRequired") => updateInstitutionMemberPolicy(id, policy),
    onSuccess: (updated) => {
      toast.success(updated.memberActivePolicy === "DuesRequired" ? "Dues payment now required for active status" : "Dues payment no longer required for active status");
      invalidate();
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const autoApproveMutation = useMutation({
    mutationFn: (autoApproveMembers: boolean) => updateInstitutionAutoApproveMembers(id, autoApproveMembers),
    onSuccess: (updated) => {
      toast.success(updated.autoApproveMembers ? "New members will now be auto-approved" : "New members will now require admin approval");
      invalidate();
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [cohortLabel, setCohortLabel] = useState<string | null>(null);
  const [cohortLabelPlural, setCohortLabelPlural] = useState<string | null>(null);
  const organizationTypeMutation = useMutation({
    mutationFn: ({ mode, label, labelPlural }: { mode: "Off" | "Optional" | "Required"; label?: string | null; labelPlural?: string | null }) =>
      updateInstitutionOrganizationType(id, mode, label, labelPlural),
    onSuccess: () => {
      toast.success("Organization type updated");
      invalidate();
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [inviteOpen, setInviteOpen] = useState(false);
  const [inviteForm, setInviteForm] = useState({ firstName: "", lastName: "", email: "", role: "SuperAdmin" });
  const [inviteError, setInviteError] = useState<string | null>(null);
  const inviteMutation = useMutation({
    mutationFn: () => inviteInstitutionStaff(id, inviteForm),
    onSuccess: (created) => {
      toast.success(`Invited ${created.email}. They'll get an email to set their password.`);
      queryClient.invalidateQueries({ queryKey: ["institution-staff", id] });
      setInviteOpen(false);
      setInviteForm({ firstName: "", lastName: "", email: "", role: "SuperAdmin" });
      setInviteError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setInviteError(msg);
      toast.error(msg);
    },
  });

  const toggleStaffMutation = useMutation({
    mutationFn: ({ staffId, isDisabled }: { staffId: string; isDisabled: boolean }) =>
      setInstitutionStaffDisabled(id, staffId, isDisabled),
    onSuccess: (updated) => {
      toast.success(updated.isDisabled ? `${updated.email} disabled` : `${updated.email} re-enabled`);
      queryClient.invalidateQueries({ queryKey: ["institution-staff", id] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [removeStaff, setRemoveStaff] = useState<InstitutionStaffMember | null>(null);
  const removeStaffMutation = useMutation({
    mutationFn: (staffId: string) => deleteInstitutionStaff(id, staffId),
    onSuccess: () => {
      toast.success(`${removeStaff?.email ?? "Admin"} removed`);
      setRemoveStaff(null);
      queryClient.invalidateQueries({ queryKey: ["institution-staff", id] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [branding, setBranding] = useState<{
    portalName: string; tagline: string; contactEmail: string; supportEmail: string;
    logoUrl: string; iconUrl: string; primaryColorHex: string; secondaryColorHex: string;
    institutionPortalTitle: string; institutionAuthHeadline: string; institutionAuthSubtext: string;
    memberPortalTitle: string; memberAuthHeadline: string; memberAuthSubtext: string;
    requireStudentId: boolean;
  } | null>(null);
  const [brandingError, setBrandingError] = useState<string | null>(null);
  const brandingMutation = useMutation({
    mutationFn: () =>
      updateInstitutionBranding(id, {
        portalName: branding!.portalName,
        tagline: branding!.tagline || undefined,
        contactEmail: branding!.contactEmail,
        supportEmail: branding!.supportEmail || undefined,
        logoUrl: branding!.logoUrl || undefined,
        iconUrl: branding!.iconUrl || undefined,
        primaryColorHex: branding!.primaryColorHex,
        secondaryColorHex: branding!.secondaryColorHex || undefined,
        institutionPortalTitle: branding!.institutionPortalTitle || undefined,
        institutionAuthHeadline: branding!.institutionAuthHeadline || undefined,
        institutionAuthSubtext: branding!.institutionAuthSubtext || undefined,
        memberPortalTitle: branding!.memberPortalTitle || undefined,
        memberAuthHeadline: branding!.memberAuthHeadline || undefined,
        memberAuthSubtext: branding!.memberAuthSubtext || undefined,
        requireStudentId: branding!.requireStudentId,
      }),
    onSuccess: () => {
      toast.success("Branding updated");
      invalidate();
      setBrandingError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setBrandingError(msg);
      toast.error(msg);
    },
  });

  const [disabledFeatures, setDisabledFeatures] = useState<Set<string> | null>(null);
  const [featuresError, setFeaturesError] = useState<string | null>(null);
  const featuresMutation = useMutation({
    mutationFn: () => updateInstitutionFeatures(id, Array.from(disabledFeatures!)),
    onSuccess: () => {
      toast.success("Features updated");
      invalidate();
      setFeaturesError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setFeaturesError(msg);
      toast.error(msg);
    },
  });

  const [payments, setPayments] = useState<{
    platformFeePercentage: string; platformFeeFlatThreshold: string; platformFeeFlatAmount: string;
    settlementBankCode: string; settlementBankName: string;
    settlementAccountNumber: string; settlementAccountName: string;
  } | null>(null);
  const [paymentsError, setPaymentsError] = useState<string | null>(null);
  const paymentsMutation = useMutation({
    mutationFn: () =>
      updateInstitutionPayments(id, {
        platformFeePercentage: Number(payments!.platformFeePercentage) || 0,
        platformFeeFlatThreshold: payments!.platformFeeFlatThreshold ? Number(payments!.platformFeeFlatThreshold) : undefined,
        platformFeeFlatAmount: payments!.platformFeeFlatAmount ? Number(payments!.platformFeeFlatAmount) : undefined,
        settlementBankCode: payments!.settlementBankCode,
        settlementBankName: payments!.settlementBankName,
        settlementAccountNumber: payments!.settlementAccountNumber,
        settlementAccountName: payments!.settlementAccountName,
      }),
    onSuccess: () => {
      toast.success("Payments settings updated");
      invalidate();
      queryClient.invalidateQueries({ queryKey: ["institution-revenue", id] });
      setPaymentsError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setPaymentsError(msg);
      toast.error(msg);
    },
  });

  const [stories, setStories] = useState<LandingPageStory[] | null>(null);
  const [banner, setBanner] = useState<NewsBanner | null>(null);
  const [heroImageUrls, setHeroImageUrls] = useState<string[] | null>(null);
  const [heroHeadline, setHeroHeadline] = useState<string | null>(null);
  const [contentError, setContentError] = useState<string | null>(null);
  const contentMutation = useMutation({
    mutationFn: () => updateInstitutionLandingContent(id, stories ?? [], banner?.enabled ? banner : null, heroImageUrls ?? [], heroHeadline || undefined),
    onSuccess: () => {
      toast.success("Landing content updated");
      invalidate();
      setContentError(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setContentError(msg);
      toast.error(msg);
    },
  });

  if (isError) notFound();
  if (isLoading || !inst) {
    return (
      <div className="p-4 sm:p-7 max-w-[1500px]">
        <Skeleton className="h-3 w-40 mb-3" variant="text" />
        <Card className="mb-5">
          <CardContent className="p-5 flex items-center gap-4">
            <Skeleton className="h-14 w-14" variant="circular" />
            <div className="space-y-2">
              <Skeleton className="h-5 w-48" variant="text" />
              <Skeleton className="h-3 w-64" variant="text" />
            </div>
          </CardContent>
        </Card>
        <div className="flex gap-6 border-b border-border mb-5">
          {TABS.map((t) => <Skeleton key={t} className="h-4 w-20 mb-3" variant="text" />)}
        </div>
        <CardSkeleton className="rounded-none" />
      </div>
    );
  }

  if (branding === null) {
    setBranding({
      portalName: inst.portalName,
      tagline: inst.tagline ?? "",
      contactEmail: inst.contactEmail,
      supportEmail: inst.supportEmail ?? "",
      logoUrl: inst.logoUrl ?? "",
      iconUrl: inst.iconUrl ?? "",
      primaryColorHex: inst.primaryColorHex,
      secondaryColorHex: inst.secondaryColorHex ?? "",
      institutionPortalTitle: inst.institutionPortalTitle ?? "",
      institutionAuthHeadline: inst.institutionAuthHeadline ?? "",
      institutionAuthSubtext: inst.institutionAuthSubtext ?? "",
      memberPortalTitle: inst.memberPortalTitle ?? "",
      memberAuthHeadline: inst.memberAuthHeadline ?? "",
      memberAuthSubtext: inst.memberAuthSubtext ?? "",
      requireStudentId: inst.requireStudentId,
    });
  }

  if (disabledFeatures === null) {
    setDisabledFeatures(new Set(inst.disabledFeatures));
  }

  if (payments === null) {
    setPayments({
      platformFeePercentage: String(inst.platformFeePercentage ?? 0),
      platformFeeFlatThreshold: inst.platformFeeFlatThreshold != null ? String(inst.platformFeeFlatThreshold) : "",
      platformFeeFlatAmount: inst.platformFeeFlatAmount != null ? String(inst.platformFeeFlatAmount) : "",
      settlementBankCode: inst.settlementBankCode ?? "",
      settlementBankName: inst.settlementBankName ?? "",
      settlementAccountNumber: inst.settlementAccountNumber ?? "",
      settlementAccountName: inst.settlementAccountName ?? "",
    });
  }

  if (stories === null) {
    setStories(inst.landingPageStories.length ? inst.landingPageStories : []);
  }
  if (banner === null) {
    setBanner(inst.newsBanner ?? EMPTY_BANNER);
  }
  if (heroImageUrls === null) {
    setHeroImageUrls(inst.heroImageUrls ?? []);
  }
  if (heroHeadline === null) {
    setHeroHeadline(inst.heroHeadline ?? "");
  }

  const badge = statusBadge[inst.status] ?? statusBadge.Active;

  return (
    <div className="p-4 sm:p-7 max-w-[1500px]">
      <p className="text-[12px] text-muted-foreground mb-3">
        <Link href="/institutions" className="hover:underline">Institutions</Link> / {inst.name}
      </p>

      <Card className="mb-5">
        <CardContent className="p-4 sm:p-5 flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex min-w-0 items-center gap-4">
            <UserAvatar src={inst.logoUrl} name={inst.name} size="lg" />
            <div className="min-w-0">
              <div className="flex flex-wrap items-center gap-x-2.5 gap-y-1.5">
                <h1 className="text-[20px] font-bold leading-tight">{inst.name}</h1>
                <button
                  type="button"
                  aria-label="Rename institution"
                  className="flex h-8 w-8 items-center justify-center text-muted-foreground hover:text-foreground transition-colors"
                  onClick={() => { setNameDraft(inst.name); setRenameOpen(true); }}
                >
                  <Pencil size={14} />
                </button>
                <Badge variant={badge.variant}>{badge.label}</Badge>
              </div>
              <p className="text-[13px] text-muted-foreground font-mono mt-1.5 break-all">
                {inst.customDomain ?? inst.memberPortalUrl.replace(/^https?:\/\//, "")} &middot; {inst.memberCount.toLocaleString()} members
              </p>
            </div>
          </div>
          <div className="flex gap-2 max-sm:[&_button]:w-full max-sm:[&>*]:flex-1">
            <DropdownMenu>
              <DropdownMenuTrigger asChild>
                <Button variant="outline" disabled={statusMutation.isPending}>More actions</Button>
              </DropdownMenuTrigger>
              <DropdownMenuContent align="end">
                {inst.status !== "Active" && (
                  <DropdownMenuItem onClick={() => statusMutation.mutate("Active")}>Reactivate</DropdownMenuItem>
                )}
                {inst.status !== "Suspended" && (
                  <DropdownMenuItem onClick={() => statusMutation.mutate("Suspended")} className="text-destructive">
                    Suspend — locks out all staff and member logins
                  </DropdownMenuItem>
                )}
                <DropdownMenuSeparator />
                <DropdownMenuItem
                  disabled={inst.memberCount > 0 || deleteMutation.isPending}
                  onClick={() => { setDeleteConfirmation(""); setDeleteOpen(true); }}
                  className="text-destructive"
                >
                  {inst.memberCount > 0 ? "Can’t delete: institution has members" : "Delete institution"}
                </DropdownMenuItem>
              </DropdownMenuContent>
            </DropdownMenu>
          </div>
        </CardContent>
      </Card>

      <div className="-mx-4 flex gap-6 overflow-x-auto border-b border-border px-4 mb-5 sm:mx-0 sm:px-0 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
        {visibleTabs.map((t) => (
          <button
            key={t}
            onClick={() => setTab(t)}
            className={`pb-3 text-[13.5px] font-medium whitespace-nowrap border-b-2 -mb-px transition-colors ${
              tab === t ? "text-accent border-accent font-semibold" : "text-muted-foreground border-transparent hover:text-foreground"
            }`}
          >
            {t}
          </button>
        ))}
      </div>

      {tab === "Overview" && (
        <div className="grid grid-cols-1 lg:grid-cols-[1.5fr_1fr] gap-4">
          <InstitutionActivationCard institutionId={id} />
          <Card>
            <CardContent className="p-5 space-y-3 text-[13.5px]">
              <div className="flex justify-between border-b border-border pb-3"><span className="text-muted-foreground">Primary contact</span><span className="font-semibold">{inst.contactName}</span></div>
              <div className="flex justify-between border-b border-border pb-3"><span className="text-muted-foreground">Contact email</span><span className="font-semibold">{inst.contactEmail}</span></div>
              <div className="flex justify-between"><span className="text-muted-foreground">Onboarded</span><span className="font-semibold">{formatDate(inst.onboardedAt)}</span></div>
              <OwnerRow institutionId={id} ownerStaffId={inst.ownerStaffId ?? null} ownerName={inst.ownerName ?? null} />
              <div className="flex items-center justify-between gap-4 border-t border-border pt-3">
                <div>
                  <span className="text-muted-foreground">Portal slug</span>
                  <p className="font-mono text-[12px] mt-1">{inst.slug}</p>
                </div>
                <Button type="button" variant="outline" size="sm" onClick={() => { setSlugDraft(inst.slug); setSlugOpen(true); }}>Change slug</Button>
              </div>
            </CardContent>
          </Card>
          <Card>
            <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Recent audit</p></div>
            <CardContent className="p-5">
              <p className="text-[13px] text-muted-foreground">
                See the <Link href="/audit-log" className="text-primary hover:underline">platform audit log</Link> for actions taken on this institution.
              </p>
            </CardContent>
          </Card>
          <Card className="lg:col-span-2">
            <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Active member policy</p></div>
            <CardContent className="p-5">
              <div className="flex items-center justify-between gap-4">
                <div>
                  <p className="text-[13px] font-semibold">Require dues payment for active status</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">
                    Off (default): any approved member is active regardless of dues paid. On: a member is only active once current and past dues are paid. Normally the institution's own choice, editable from their own settings too.
                  </p>
                </div>
                <button
                  type="button"
                  role="switch"
                  aria-checked={inst.memberActivePolicy === "DuesRequired"}
                  disabled={memberPolicyMutation.isPending}
                  onClick={() => memberPolicyMutation.mutate(inst.memberActivePolicy === "DuesRequired" ? "ApprovedOnly" : "DuesRequired")}
                  className={`relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors disabled:opacity-60 ${inst.memberActivePolicy === "DuesRequired" ? "bg-primary" : "bg-muted"}`}
                >
                  <span className={`pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform ${inst.memberActivePolicy === "DuesRequired" ? "translate-x-5" : "translate-x-0"}`} />
                </button>
              </div>
              <div className="flex items-center justify-between gap-4 pt-4 mt-4 border-t border-border">
                <div>
                  <p className="text-[13px] font-semibold">Auto-approve new members</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">
                    Off (default): a self-registered member lands in Pending status until an admin approves them. On: they&apos;re active immediately, no approval step. Normally the institution&apos;s own choice, editable from their own settings too.
                  </p>
                </div>
                <button
                  type="button"
                  role="switch"
                  aria-checked={inst.autoApproveMembers}
                  disabled={autoApproveMutation.isPending}
                  onClick={() => autoApproveMutation.mutate(!inst.autoApproveMembers)}
                  className={`relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors disabled:opacity-60 ${inst.autoApproveMembers ? "bg-primary" : "bg-muted"}`}
                >
                  <span className={`pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform ${inst.autoApproveMembers ? "translate-x-5" : "translate-x-0"}`} />
                </button>
              </div>
            </CardContent>
          </Card>
          {(inst.registrationFields?.length ?? 0) > 0 && (
            <Card className="lg:col-span-2">
              <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Registration questions</p></div>
              <CardContent className="p-5">
                <p className="mb-3 text-[12px] text-muted-foreground">The extra questions this community asks new members. The community manages these from its own settings.</p>
                <ul className="space-y-2">
                  {inst.registrationFields!.map((q) => (
                    <li key={q.id} className="flex flex-wrap items-baseline justify-between gap-2 text-[13px]">
                      <span className="font-medium">{q.label}</span>
                      <span className="text-muted-foreground">
                        {q.type === "select" ? `Pick one of ${q.options.length}` : "Short answer"} · {q.required ? "Required" : "Optional"}
                      </span>
                    </li>
                  ))}
                </ul>
              </CardContent>
            </Card>
          )}
          <Card className="lg:col-span-2">
            <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Graduation years</p></div>
            <CardContent className="p-5 space-y-4">
              <p className="text-[12px] text-muted-foreground">
                Whether members of this community have a graduation year. When not used, nobody is asked for one and dues run from the year each member joined.
              </p>
              <div className="flex flex-wrap gap-2">
                {(["Off", "Optional", "Required"] as const).map((m) => (
                  <Button
                    key={m}
                    type="button"
                    size="sm"
                    variant={(inst.graduationYearMode ?? (inst.organizationType === "Community" ? "Off" : "Required")) === m ? "default" : "outline"}
                    disabled={organizationTypeMutation.isPending}
                    onClick={() => organizationTypeMutation.mutate({ mode: m, label: cohortLabel ?? inst.cohortLabel, labelPlural: cohortLabelPlural ?? inst.cohortLabelPlural })}
                  >
                    {m === "Off" ? "Not used" : m}
                  </Button>
                ))}
              </div>
              {inst.organizationType === "Alumni" && (
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div className="space-y-1.5">
                    <Label>Year group label</Label>
                    <Input value={cohortLabel ?? inst.cohortLabel ?? ""} onChange={(e) => setCohortLabel(e.target.value)} placeholder="Cohort" maxLength={50} />
                  </div>
                  <div className="space-y-1.5">
                    <Label>Year group label (plural)</Label>
                    <Input value={cohortLabelPlural ?? inst.cohortLabelPlural ?? ""} onChange={(e) => setCohortLabelPlural(e.target.value)} placeholder="Cohorts" maxLength={50} />
                  </div>
                  <div className="sm:col-span-2">
                    <Button
                      type="button"
                      size="sm"
                      isLoading={organizationTypeMutation.isPending}
                      onClick={() => organizationTypeMutation.mutate({ mode: inst.graduationYearMode ?? "Required", label: cohortLabel ?? inst.cohortLabel, labelPlural: cohortLabelPlural ?? inst.cohortLabelPlural })}
                    >
                      Save wording
                    </Button>
                  </div>
                </div>
              )}
            </CardContent>
          </Card>
        </div>
      )}

      {tab === "Branding" && branding && (
        <div className="space-y-4">
          <Card>
            <div className="px-5 py-4 border-b border-border"><p className="text-[14px] font-semibold">Identity</p></div>
            <CardContent className="p-5 space-y-4">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <Label>Display name</Label>
                  <Input value={branding.portalName} onChange={(e) => setBranding((b) => ({ ...b!, portalName: e.target.value }))} />
                </div>
                <div className="space-y-1.5">
                  <Label>Tagline</Label>
                  <Input value={branding.tagline} onChange={(e) => setBranding((b) => ({ ...b!, tagline: e.target.value }))} />
                </div>
                <div className="space-y-1.5">
                  <Label>Contact email</Label>
                  <Input type="email" value={branding.contactEmail} onChange={(e) => setBranding((b) => ({ ...b!, contactEmail: e.target.value }))} />
                </div>
                <div className="space-y-1.5">
                  <Label>Support email</Label>
                  <Input type="email" value={branding.supportEmail} onChange={(e) => setBranding((b) => ({ ...b!, supportEmail: e.target.value }))} />
                </div>
              </div>
              <div className="space-y-2.5">
                <div>
                  <p className="text-[12px] font-semibold text-muted-foreground mb-1">Member portal</p>
                  <div className="text-[14px] font-mono flex items-center gap-2">
                    {inst.memberPortalUrl.replace(/^https?:\/\//, "")}
                    <Badge variant="success">Live</Badge>
                    <button
                      type="button"
                      className="text-muted-foreground hover:text-foreground"
                      onClick={async () => { await navigator.clipboard.writeText(inst.memberPortalUrl); toast.success("Member portal link copied"); }}
                      title="Copy link"
                    >
                      <Copy size={13} />
                    </button>
                    <a href={inst.memberPortalUrl} target="_blank" rel="noreferrer" className="text-muted-foreground hover:text-foreground" title="Open">
                      <ExternalLink size={13} />
                    </a>
                  </div>
                </div>
                <div>
                  <p className="text-[12px] font-semibold text-muted-foreground mb-1">Institution portal</p>
                  <div className="text-[14px] font-mono flex items-center gap-2">
                    {inst.institutionPortalUrl.replace(/^https?:\/\//, "")}
                    <Badge variant="success">Live</Badge>
                    <button
                      type="button"
                      className="text-muted-foreground hover:text-foreground"
                      onClick={async () => { await navigator.clipboard.writeText(inst.institutionPortalUrl); toast.success("Institution portal link copied"); }}
                      title="Copy link"
                    >
                      <Copy size={13} />
                    </button>
                    <a href={inst.institutionPortalUrl} target="_blank" rel="noreferrer" className="text-muted-foreground hover:text-foreground" title="Open">
                      <ExternalLink size={13} />
                    </a>
                  </div>
                </div>
              </div>
              {!isSuperAdmin && (
                <div>
                  <p className="text-[12px] font-semibold text-muted-foreground mb-1">Custom domain</p>
                  <p className="text-[14px] font-mono">{inst.customDomain ?? "Not configured"}</p>
                </div>
              )}
              <div className="grid grid-cols-2 gap-4">
                <ColorPicker
                  label="Primary color"
                  value={branding.primaryColorHex}
                  onChange={(hex) => setBranding((b) => ({ ...b!, primaryColorHex: hex }))}
                />
                <ColorPicker
                  label="Secondary color"
                  value={branding.secondaryColorHex}
                  onChange={(hex) => setBranding((b) => ({ ...b!, secondaryColorHex: hex }))}
                  helperText="Optional"
                />
              </div>
              <div className="space-y-1.5 pt-1">
                <Label>Preview</Label>
                <BrandPreview color={branding.primaryColorHex} secondaryColor={branding.secondaryColorHex || undefined} name={branding.portalName || inst.name} className="pt-1" />
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <ImageUrlField
                  label="Logo URL"
                  value={branding.logoUrl}
                  onChange={(url) => setBranding((b) => ({ ...b!, logoUrl: url }))}
                  placeholder="https://…/logo.svg"
                  institutionSlug={inst.slug}
                />
                <ImageUrlField
                  label="Icon URL"
                  hint="Small square icon, used for the browser tab and app icon, separate from the logo."
                  value={branding.iconUrl}
                  onChange={(url) => setBranding((b) => ({ ...b!, iconUrl: url }))}
                  placeholder="https://…/icon.png"
                  institutionSlug={inst.slug}
                />
              </div>
            </CardContent>
          </Card>

          {isSuperAdmin && <InstitutionDomainCard institutionId={id} platformAddress={`${inst.slug}.${process.env.NEXT_PUBLIC_BASE_DOMAIN ?? "alumunion.com"}`} />}

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
            <Card>
              <div className="px-5 py-4 border-b border-border">
                <p className="text-[14px] font-semibold">Institution Portal content</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Shown to this institution&apos;s own staff, on their sign-in page.</p>
              </div>
              <CardContent className="p-5 space-y-4">
                <div className="space-y-1.5">
                  <Label>Browser tab title</Label>
                  <Input value={branding.institutionPortalTitle} onChange={(e) => setBranding((b) => ({ ...b!, institutionPortalTitle: e.target.value }))} placeholder={branding.portalName || "Institution Portal"} />
                </div>
                <div className="space-y-1.5">
                  <Label>Sign-in headline</Label>
                  <Input value={branding.institutionAuthHeadline} onChange={(e) => setBranding((b) => ({ ...b!, institutionAuthHeadline: e.target.value }))} placeholder="Run your community with a clear view of what matters." />
                </div>
                <div className="space-y-1.5">
                  <Label>Sign-in subtext</Label>
                  <Textarea rows={3} value={branding.institutionAuthSubtext} onChange={(e) => setBranding((b) => ({ ...b!, institutionAuthSubtext: e.target.value }))} placeholder="A short supporting sentence shown under the headline." />
                </div>
              </CardContent>
            </Card>

            <Card>
              <div className="px-5 py-4 border-b border-border">
                <p className="text-[14px] font-semibold">Member Portal content</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Shown to this institution&apos;s members, on their sign-in and registration pages.</p>
              </div>
              <CardContent className="p-5 space-y-4">
                <div className="space-y-1.5">
                  <Label>Browser tab title</Label>
                  <Input value={branding.memberPortalTitle} onChange={(e) => setBranding((b) => ({ ...b!, memberPortalTitle: e.target.value }))} placeholder={branding.portalName || "Member Portal"} />
                </div>
                <div className="space-y-1.5">
                  <Label>Sign-in quote</Label>
                  <Textarea rows={3} value={branding.memberAuthHeadline} onChange={(e) => setBranding((b) => ({ ...b!, memberAuthHeadline: e.target.value }))} placeholder="A short testimonial-style quote shown on the sign-in page." />
                </div>
                <div className="space-y-1.5">
                  <Label>Quote attribution</Label>
                  <Input value={branding.memberAuthSubtext} onChange={(e) => setBranding((b) => ({ ...b!, memberAuthSubtext: e.target.value }))} placeholder="Member · Cohort 2018" />
                </div>
                <div className="flex items-center justify-between border-t border-border pt-4">
                  <div>
                    <p className="text-[13px] font-semibold">Require Student ID at registration</p>
                    <p className="text-[12px] text-muted-foreground mt-0.5">Off makes the field optional for this institution&apos;s members.</p>
                  </div>
                  <button
                    type="button"
                    role="switch"
                    aria-checked={branding.requireStudentId}
                    onClick={() => setBranding((b) => ({ ...b!, requireStudentId: !b!.requireStudentId }))}
                    className={`relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors ${branding.requireStudentId ? "bg-primary" : "bg-muted"}`}
                  >
                    <span className={`pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform ${branding.requireStudentId ? "translate-x-5" : "translate-x-0"}`} />
                  </button>
                </div>
              </CardContent>
            </Card>
          </div>

          <FormError message={brandingError} />
          <Button onClick={() => brandingMutation.mutate()} disabled={brandingMutation.isPending}>
            {brandingMutation.isPending ? "Saving…" : "Save branding"}
          </Button>
        </div>
      )}

      {tab === "Integrations" && isSuperAdmin && <InstitutionIntegrationsTab institutionId={id} apiBaseUrl={inst.institutionPortalUrl || undefined} />}

      {tab === "Features" && disabledFeatures && (
        <>
        {(isSuperAdmin || signedIn?.role === "Billing") && (
          <BroadcastChannelsCard
            institutionId={id}
            email={!!inst.broadcastEmailAllowed}
            sms={!!inst.broadcastSmsAllowed}
          />
        )}
        {(isSuperAdmin || signedIn?.role === "Billing") && (
          <PaidEventsCard institutionId={id} enabled={!!inst.paidEventsEnabled} payoutReady={!!inst.paystackSubaccountCode} />
        )}
        {(isSuperAdmin || signedIn?.role === "Billing") && (
          <FundraiserAccountsCard institutionId={id} enabled={!!inst.fundraiserAccountsEnabled} canChange={isSuperAdmin} />
        )}
        <Card className="max-w-[1100px]">
          <div className="px-5 py-4 border-b border-border">
            <p className="text-[14px] font-semibold">Feature access</p>
            <p className="text-[12px] text-muted-foreground mt-0.5">
              All features are enabled by default. Turning one off removes it from both this institution&apos;s staff and member portals; enforced on the backend too, not just hidden.
            </p>
          </div>
          <CardContent className="p-5">
            <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
              {featureCatalog.map((f) => {
                const enabled = !disabledFeatures.has(f.key);
                return (
                  <div key={f.key} className="flex items-center justify-between gap-3 px-4 py-3.5 border border-border rounded-lg">
                    <div>
                      <p className="text-[13px] font-semibold">{f.label}</p>
                      {f.description && (
                        <p className="text-[12px] text-muted-foreground mt-0.5">{f.description}</p>
                      )}
                    </div>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={enabled}
                      onClick={() =>
                        setDisabledFeatures((prev) => {
                          const next = new Set(prev);
                          if (enabled) next.add(f.key);
                          else next.delete(f.key);
                          return next;
                        })
                      }
                      className={`relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors ${enabled ? "bg-primary" : "bg-muted"}`}
                    >
                      <span className={`pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform ${enabled ? "translate-x-5" : "translate-x-0"}`} />
                    </button>
                  </div>
                );
              })}
            </div>
          </CardContent>
          <div className="p-5 border-t border-border space-y-3">
            <FormError message={featuresError} />
            <Button onClick={() => featuresMutation.mutate()} disabled={featuresMutation.isPending}>
              {featuresMutation.isPending ? "Saving…" : "Save features"}
            </Button>
          </div>
        </Card>
        </>
      )}

      {tab === "Content" && stories && banner && (
        <div className="space-y-4">
          <Card>
            <div className="px-5 py-4 border-b border-border">
              <p className="text-[14px] font-semibold">Hero photo</p>
              <p className="text-[12px] text-muted-foreground mt-0.5">The photo(s) and headline at the top of the Member Portal landing page. Add more than one to show a carousel. This institution&apos;s own admins can also edit this.</p>
            </div>
            <CardContent className="p-5 space-y-4">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <Label>Hero photos</Label>
                  <HeroImagesField
                    urls={heroImageUrls ?? []}
                    onChange={setHeroImageUrls}
                    institutionSlug={inst.slug}
                  />
                </div>
                <div className="space-y-1.5">
                  <Label>Headline</Label>
                  <Textarea rows={3} value={heroHeadline ?? ""} onChange={(e) => setHeroHeadline(e.target.value)} placeholder="One community. Every member, wherever they are." />
                </div>
              </div>
            </CardContent>
          </Card>

          <div className="grid grid-cols-1 lg:grid-cols-[380px_1fr] gap-4 items-start">
            <Card>
              <div className="px-5 py-4 border-b border-border">
                <p className="text-[14px] font-semibold">News banner</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">The dismissible strip at the top of the Member Portal landing page. This institution&apos;s own admins can also edit this.</p>
              </div>
              <CardContent className="p-5 space-y-4">
                <div className="flex items-center justify-between">
                  <p className="text-[13px] font-semibold">Show banner</p>
                  <button
                    type="button"
                    role="switch"
                    aria-checked={banner.enabled}
                    onClick={() => setBanner((b) => ({ ...b!, enabled: !b!.enabled }))}
                    className={`relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors ${banner.enabled ? "bg-primary" : "bg-muted"}`}
                  >
                    <span className={`pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform ${banner.enabled ? "translate-x-5" : "translate-x-0"}`} />
                  </button>
                </div>
                <div className="space-y-1.5">
                  <Label>Banner text</Label>
                  <Textarea rows={2} value={banner.text} onChange={(e) => setBanner((b) => ({ ...b!, text: e.target.value }))} placeholder="A new Vice Chancellor has been appointed, effective this year." />
                </div>
                <div className="space-y-3">
                  <div className="space-y-1.5">
                    <Label>Link text</Label>
                    <Input value={banner.linkText ?? ""} onChange={(e) => setBanner((b) => ({ ...b!, linkText: e.target.value }))} placeholder="See the spotlight" />
                  </div>
                  <div className="space-y-1.5">
                    <Label>Link URL</Label>
                    <Input value={banner.linkUrl ?? ""} onChange={(e) => setBanner((b) => ({ ...b!, linkUrl: e.target.value }))} placeholder="#spotlight or https://…" />
                  </div>
                </div>
              </CardContent>
            </Card>

            <Card>
              <div className="px-5 py-4 border-b border-border flex items-center justify-between">
                <div>
                  <p className="text-[14px] font-semibold">Stories</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">The &quot;why members join&quot; cards on the landing page. Leave empty to use generic default copy.</p>
                </div>
                <Button variant="outline" size="sm" onClick={() => setStories((s) => [...(s ?? []), { ...EMPTY_STORY }])}>
                  <Plus size={14} className="mr-1.5" /> Add story
                </Button>
              </div>
              <CardContent className="p-5">
                {stories.length === 0 && (
                  <p className="text-[13px] text-muted-foreground">No custom stories: the landing page falls back to built-in default copy.</p>
                )}
                <div className="grid grid-cols-1 xl:grid-cols-2 gap-5">
                  {stories.map((story, i) => (
                    <div key={i} className="space-y-3 pb-5 border-b border-border xl:border-b-0 xl:border xl:rounded-lg xl:p-4 last:border-b-0 last:pb-0">
                      <div className="flex items-center justify-between">
                        <p className="text-[12px] font-bold text-muted-foreground">Story {i + 1}</p>
                        <button type="button" onClick={() => setStories((s) => s!.filter((_, idx) => idx !== i))} className="text-destructive hover:opacity-70">
                          <Trash2 size={14} />
                        </button>
                      </div>
                      <div className="grid grid-cols-2 gap-3">
                        <div className="space-y-1.5">
                          <Label>Icon</Label>
                          <select
                            className="w-full h-9 rounded-md border border-border bg-background px-3 text-[13px]"
                            value={story.icon}
                            onChange={(e) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, icon: e.target.value } : it)))}
                          >
                            {STORY_ICON_OPTIONS.map((opt) => <option key={opt} value={opt}>{opt}</option>)}
                          </select>
                        </div>
                        <div className="space-y-1.5">
                          <Label>Eyebrow</Label>
                          <Input value={story.eyebrow} onChange={(e) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, eyebrow: e.target.value } : it)))} placeholder="Career" />
                        </div>
                      </div>
                      <div className="space-y-1.5">
                        <Label>Title</Label>
                        <Input value={story.scenario} onChange={(e) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, scenario: e.target.value } : it)))} placeholder="The job that never reached a public board" />
                      </div>
                      <div className="space-y-1.5">
                        <Label>Description</Label>
                        <Textarea rows={2} value={story.description} onChange={(e) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, description: e.target.value } : it)))} />
                      </div>
                      <ImageUrlField
                        label="Image URL"
                        value={story.imageUrl ?? ""}
                        onChange={(url) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, imageUrl: url } : it)))}
                        placeholder="https://…"
                        institutionSlug={inst.slug}
                      />
                    </div>
                  ))}
                </div>
              </CardContent>
            </Card>
          </div>

          <FormError message={contentError} />
          <Button onClick={() => contentMutation.mutate()} disabled={contentMutation.isPending}>
            {contentMutation.isPending ? "Saving…" : "Save content"}
          </Button>
        </div>
      )}

      {tab === "Admins" && (
        <Card>
          <div className="px-5 py-4 border-b border-border flex items-center justify-between">
            <div>
              <p className="text-[14px] font-semibold">Institution admins</p>
              <p className="text-[12px] text-muted-foreground mt-0.5">Staff who can sign in to this institution&apos;s own admin portal.</p>
            </div>
            <Button size="sm" onClick={() => setInviteOpen(true)}>
              <Plus size={14} className="mr-1.5" />
              Invite admin
            </Button>
          </div>
          <CardContent className="p-0">
            {staffLoading ? (
              <p className="px-5 py-6 text-[13px] text-muted-foreground">Loading…</p>
            ) : staff.length === 0 ? (
              <EmptyState
                className="py-10"
                title="No admins yet"
                description="This institution can't sign in until it has at least one admin."
                action={<Button size="sm" className="font-semibold" onClick={() => setInviteOpen(true)}>Invite an admin</Button>}
              />
            ) : (
              staff.map((s) => (
                <div key={s.id} className="flex items-center justify-between px-5 py-3.5 border-b border-border last:border-b-0">
                  <div className="flex items-center gap-3 min-w-0">
                    <UserAvatar name={`${s.firstName} ${s.lastName}`} size="sm" />
                    <div className="min-w-0">
                      <p className="text-[13.5px] font-semibold truncate">{s.firstName} {s.lastName}</p>
                      <p className="text-[12px] text-muted-foreground truncate">{s.role} &middot; {s.email}</p>
                    </div>
                  </div>
                  <div className="flex items-center gap-3 shrink-0">
                    <Badge variant={s.isDisabled ? "destructive" : "success"}>{s.isDisabled ? "Disabled" : "Active"}</Badge>
                    <Button
                      variant="outline"
                      size="sm"
                      disabled={toggleStaffMutation.isPending}
                      onClick={() => toggleStaffMutation.mutate({ staffId: s.id, isDisabled: !s.isDisabled })}
                    >
                      {s.isDisabled ? "Re-enable" : "Disable"}
                    </Button>
                    {isSuperAdmin && (
                      <Button
                        variant="ghost"
                        size="sm"
                        className="text-destructive hover:text-destructive"
                        aria-label={`Remove ${s.firstName} ${s.lastName}`}
                        onClick={() => setRemoveStaff(s)}
                      >
                        <Trash2 size={14} />
                      </Button>
                    )}
                  </div>
                </div>
              ))
            )}
          </CardContent>
        </Card>
      )}

      {tab === "Payments" && payments && (
        <div className="space-y-4">
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
            <Card>
              <div className="px-5 py-4 border-b border-border">
                <p className="text-[14px] font-semibold">Revenue</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Real figures from this institution&apos;s successful payments.</p>
              </div>
              <CardContent className="p-5">
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
                  <div>
                    <p className="text-[12px] text-muted-foreground">Gross collected</p>
                    <p className="text-[20px] font-bold mt-1">{formatCurrencyFit(revenue?.grossCollected ?? 0, "GHS")}</p>
                  </div>
                  <div>
                    <p className="text-[12px] text-muted-foreground">Platform fee</p>
                    <p className="text-[20px] font-bold mt-1">{formatCurrencyFit(revenue?.platformFeeTotal ?? 0, "GHS")}</p>
                  </div>
                  <div>
                    <p className="text-[12px] text-muted-foreground">Net to institution</p>
                    <p className="text-[20px] font-bold mt-1">{formatCurrencyFit(revenue?.netToInstitution ?? 0, "GHS")}</p>
                  </div>
                </div>
                <p className="text-[12px] text-muted-foreground mt-3">{(revenue?.confirmedPaymentCount ?? 0).toLocaleString()} successful payments</p>
                {/* Where the money was paid into. Group and year group accounts are part of the totals above, listed here so none of it is invisible. */}
                {revenue?.byAccount && revenue.byAccount.length > 0 && (
                  <div className="mt-4 border-t border-border pt-4">
                    <p className="text-[12px] font-semibold text-muted-foreground">Paid into</p>
                    <ul className="mt-2 divide-y divide-border">
                      {revenue.byAccount.map((a) => (
                        <li key={a.name} className="flex items-center justify-between gap-4 py-2 text-[13px]">
                          <span className="min-w-0 truncate">{a.name}{!a.isMain && <span className="text-muted-foreground"> · own account</span>}</span>
                          <span className="shrink-0 text-right">
                            <span className="font-semibold tabular-nums">{formatCurrency(a.amount, "GHS")}</span>
                            <span className="ml-2 text-[12px] text-muted-foreground">{a.count.toLocaleString()} {a.count === 1 ? "payment" : "payments"}</span>
                          </span>
                        </li>
                      ))}
                    </ul>
                  </div>
                )}
              </CardContent>
            </Card>

            <Card>
              <div className="px-5 py-4 border-b border-border">
                <p className="text-[14px] font-semibold">Fee &amp; settlement</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">
                  The platform&apos;s cut of each successful payment, and the bank account this institution&apos;s share settles to.
                </p>
              </div>
              <CardContent className="p-5 space-y-4">
                <div className="space-y-1.5">
                  <Label>Platform fee</Label>
                  <div className="flex items-center gap-2">
                    <Input
                      type="number"
                      min={0}
                      max={100}
                      step="any"
                      value={payments.platformFeePercentage}
                      onChange={(e) => setPayments((p) => ({ ...p!, platformFeePercentage: e.target.value }))}
                      className="w-[120px]"
                    />
                    <span className="text-[13px] text-muted-foreground">% of each successful payment</span>
                  </div>
                </div>
                <div className="space-y-1.5 pt-1 border-t border-border/60">
                  <Label>Flat fee above a threshold (optional)</Label>
                  <p className="text-[12px] text-muted-foreground">
                    Above the threshold, this flat fee replaces the percentage entirely. Set both, or leave both blank for pure percentage pricing.
                  </p>
                  <div className="flex items-center gap-2 flex-wrap">
                    <span className="text-[13px] text-muted-foreground">Above</span>
                    <span className="text-[13px] text-muted-foreground">GH₵</span>
                    <Input
                      type="number"
                      min={0}
                      step="any"
                      placeholder="200"
                      value={payments.platformFeeFlatThreshold}
                      onChange={(e) => setPayments((p) => ({ ...p!, platformFeeFlatThreshold: e.target.value }))}
                      className="w-[100px]"
                    />
                    <span className="text-[13px] text-muted-foreground">charge a flat</span>
                    <span className="text-[13px] text-muted-foreground">GH₵</span>
                    <Input
                      type="number"
                      min={0}
                      step="any"
                      placeholder="15"
                      value={payments.platformFeeFlatAmount}
                      onChange={(e) => setPayments((p) => ({ ...p!, platformFeeFlatAmount: e.target.value }))}
                      className="w-[100px]"
                    />
                  </div>
                </div>
                <SettlementAccountFields value={payments} onChange={(next) => setPayments((p) => ({ ...p!, ...next }))} getBanks={getBanks} resolveAccount={resolveAccount} />
                {inst.paystackSubaccountCode && (
                  <p className="text-[12px] text-muted-foreground">Payment subaccount ID: <span className="font-mono">{inst.paystackSubaccountCode}</span></p>
                )}
              </CardContent>
            </Card>
          </div>

          <FormError message={paymentsError} />
          <Button
            onClick={() => {
              if (!!payments?.platformFeeFlatThreshold !== !!payments?.platformFeeFlatAmount) {
                toast.error("Enter both a flat-fee threshold and amount, or leave both blank");
                return;
              }
              paymentsMutation.mutate();
            }}
            disabled={paymentsMutation.isPending}
          >
            {paymentsMutation.isPending ? "Saving…" : "Save payments"}
          </Button>

          <Card>
            <div className="px-5 py-4 border-b border-border flex items-center justify-between gap-3 flex-wrap">
              <div>
                <p className="text-[14px] font-semibold">All payments</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Every Contribution, Store order, and Service request this institution has collected, every status, for troubleshooting.</p>
              </div>
              <div className="flex items-center gap-2">
                <FormSelect
                  value={paymentsSource || "All"}
                  onValueChange={(v) => { setPaymentsSource(v === "All" ? "" : v); setPaymentsPage(1); }}
                  options={[
                    { value: "All", label: "All sources" },
                    { value: "Contribution", label: "Contributions" },
                    { value: "StoreOrder", label: "Store orders" },
                    { value: "ServiceRequest", label: "Service requests" },
                    { value: "EventTicket", label: "Event RSVPs" },
                  ]}
                  className="w-[150px]"
                />
                <FormSelect
                  value={paymentsStatus || "All"}
                  onValueChange={(v) => { setPaymentsStatus(v === "All" ? "" : v); setPaymentsPage(1); }}
                  options={[
                    { value: "All", label: "All statuses" },
                    { value: "Successful", label: "Successful" },
                    { value: "Pending", label: "Pending" },
                    { value: "Failed", label: "Failed" },
                    { value: "Rejected", label: "Rejected" },
                  ]}
                  className="w-[140px]"
                />
              </div>
            </div>
            <CardContent className="p-0">
              {paymentsListLoading ? (
                <div className="p-5 text-[13px] text-muted-foreground">Loading…</div>
              ) : !paymentsList || paymentsList.results.length === 0 ? (
                <div className="p-5 text-[13px] text-muted-foreground">No payments match this filter.</div>
              ) : (
                <div className="overflow-x-auto">
                  <table className="w-full text-[13px]">
                    <thead>
                      <tr className="border-b border-border text-left text-[12px] text-muted-foreground">
                        <th className="px-5 py-2.5 font-semibold">Payer</th>
                        <th className="px-5 py-2.5 font-semibold">Description</th>
                        <th className="px-5 py-2.5 font-semibold">Source</th>
                        <th className="px-5 py-2.5 font-semibold">Paid into</th>
                        <th className="px-5 py-2.5 font-semibold">Amount</th>
                        <th className="px-5 py-2.5 font-semibold">Platform earned</th>
                        <th className="px-5 py-2.5 font-semibold">Provider fee</th>
                        <th className="px-5 py-2.5 font-semibold">Status</th>
                        <th className="px-5 py-2.5 font-semibold">Date</th>
                      </tr>
                    </thead>
                    <tbody>
                      {paymentsList.results.map((p: PlatformPayment) => (
                        <tr
                          key={p.id}
                          className="border-b border-border/60 last:border-0 cursor-pointer hover:bg-muted/40"
                          onClick={() => setSelectedPayment({ id: p.id, source: p.source })}
                        >
                          <td className="px-5 py-3">
                            <p className="font-medium">{p.payerName ?? "—"}</p>
                            <p className="text-[12px] text-muted-foreground">{p.payerEmail}</p>
                          </td>
                          <td className="px-5 py-3">{p.description}</td>
                          <td className="px-5 py-3 text-muted-foreground">{p.source === "Contribution" ? "Contribution" : p.source === "StoreOrder" ? "Store order" : p.source === "EventTicket" ? "Event ticket" : "Service request"}</td>
                          <td className="px-5 py-3 text-muted-foreground">{p.accountName ?? "Main account"}</td>
                          <td className="px-5 py-3 font-semibold">{formatCurrency(p.amount, "GHS")}</td>
                          <td className="px-5 py-3 text-muted-foreground">{formatCurrency(p.platformEarnedAmount, "GHS")}</td>
                          <td className="px-5 py-3 text-muted-foreground">{formatCurrency(p.gatewayFeeAmount, "GHS")}</td>
                          <td className="px-5 py-3">
                            <Badge variant={p.status === "Successful" ? "success" : p.status === "Pending" ? "warning" : "destructive"} size="sm">{p.status}</Badge>
                          </td>
                          <td className="px-5 py-3 text-muted-foreground">{formatDate(p.createdAt)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </CardContent>
            {paymentsList && paymentsList.totalPages > 1 && (
              <div className="p-4 border-t border-border">
                <Pagination page={paymentsPage} totalPages={paymentsList.totalPages} onPageChange={setPaymentsPage} />
              </div>
            )}
          </Card>
        </div>
      )}

      {tab === "Notify" && inst && (
        <InstitutionNotifyTab
          institutionId={id}
          institutionSlug={inst.slug}
          isCommunity={inst.organizationType === "Community"}
        />
      )}

      <Dialog open={renameOpen} onOpenChange={setRenameOpen}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Rename institution</DialogTitle>
          </DialogHeader>
          <div className="space-y-4 mt-2">
            <div className="space-y-1.5">
              <Label>Institution name</Label>
              <Input value={nameDraft} onChange={(e) => setNameDraft(e.target.value)} maxLength={200} />
              <p className="text-[12px] text-muted-foreground">
                This is separate from the portal display name under Branding — it&apos;s what shows here and in the audit log.
              </p>
            </div>
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setRenameOpen(false)}>Cancel</Button>
            <Button
              onClick={() => nameMutation.mutate(nameDraft.trim())}
              disabled={nameMutation.isPending || !nameDraft.trim()}
            >
              {nameMutation.isPending ? "Saving…" : "Save"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={slugOpen} onOpenChange={setSlugOpen}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Change portal slug</DialogTitle>
          </DialogHeader>
          <div className="space-y-1.5 mt-2">
            <Label htmlFor="institution-slug">Portal slug</Label>
            <Input
              id="institution-slug"
              value={slugDraft}
              onChange={(e) => setSlugDraft(e.target.value.toLowerCase().replace(/[^a-z0-9-]/g, "-"))}
              maxLength={63}
              placeholder="your-community"
            />
            <p className="text-[12px] text-muted-foreground">
              Lowercase letters, numbers, and hyphens only. This changes both member and institution portal URLs.
            </p>
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setSlugOpen(false)}>Cancel</Button>
            <Button
              onClick={() => slugMutation.mutate(slugDraft.trim())}
              disabled={slugMutation.isPending || !/^[a-z0-9-]+$/.test(slugDraft.trim())}
            >
              {slugMutation.isPending ? "Saving…" : "Save slug"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={deleteOpen} onOpenChange={setDeleteOpen}>
        <DialogContent>
          <DialogHeader><DialogTitle>Delete institution</DialogTitle></DialogHeader>
          <div className="space-y-3">
            <p className="text-[13px] text-muted-foreground">
              This permanently removes <strong>{inst.name}</strong>. Type the institution name to confirm.
            </p>
            <Input
              aria-label="Type institution name to confirm deletion"
              value={deleteConfirmation}
              onChange={(e) => setDeleteConfirmation(e.target.value)}
              placeholder={inst.name}
              autoComplete="off"
            />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setDeleteOpen(false)}>Cancel</Button>
            <Button
              variant="destructive"
              disabled={deleteMutation.isPending || deleteConfirmation.trim() !== inst.name}
              onClick={() => deleteMutation.mutate()}
            >
              {deleteMutation.isPending ? "Deleting…" : "Delete permanently"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={removeStaff !== null} onOpenChange={(o) => { if (!o) setRemoveStaff(null); }}>
        <DialogContent>
          <DialogHeader><DialogTitle>Remove admin</DialogTitle></DialogHeader>
          {removeStaff && (
            <p className="text-[13px] text-muted-foreground">
              <strong className="text-foreground">{removeStaff.firstName} {removeStaff.lastName}</strong> ({removeStaff.email}) will no longer be able to sign in to {inst.name}&apos;s admin portal. This can&apos;t be undone; to give them access again, invite them as a new admin.
              {!removeStaff.isDisabled && " To block them for now and keep the account, disable them instead."}
            </p>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setRemoveStaff(null)}>Cancel</Button>
            <Button
              variant="destructive"
              disabled={removeStaffMutation.isPending}
              onClick={() => removeStaff && removeStaffMutation.mutate(removeStaff.id)}
            >
              {removeStaffMutation.isPending ? "Removing…" : "Remove admin"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={inviteOpen} onOpenChange={(o) => { setInviteOpen(o); if (!o) setInviteError(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Invite admin</DialogTitle>
          </DialogHeader>
          <div className="space-y-4 mt-2">
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label>First name</Label>
                <Input value={inviteForm.firstName} onChange={(e) => setInviteForm((f) => ({ ...f, firstName: e.target.value }))} />
              </div>
              <div className="space-y-1.5">
                <Label>Last name</Label>
                <Input value={inviteForm.lastName} onChange={(e) => setInviteForm((f) => ({ ...f, lastName: e.target.value }))} />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label>Email</Label>
              <Input type="email" value={inviteForm.email} onChange={(e) => setInviteForm((f) => ({ ...f, email: e.target.value }))} />
            </div>
            <p className="text-[12px] text-muted-foreground">
              They&apos;ll be a SuperAdmin of this institution and can add their own team from their portal. They&apos;ll get an email with a link to set their own password, no temp password to relay.
            </p>
            <FormError message={inviteError} />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setInviteOpen(false)}>Cancel</Button>
            <Button
              onClick={() => inviteMutation.mutate()}
              disabled={inviteMutation.isPending || !inviteForm.firstName || !inviteForm.lastName || !inviteForm.email}
            >
              {inviteMutation.isPending ? "Inviting…" : "Send invite"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={!!selectedPayment} onOpenChange={(o) => { if (!o) setSelectedPayment(null); }}>
        <DialogContent size="lg">
          <DialogHeader>
            <DialogTitle>Payment detail</DialogTitle>
          </DialogHeader>
          {paymentDetailLoading || !paymentDetail ? (
            <div className="p-5 text-[13px] text-muted-foreground">Loading…</div>
          ) : (
            <div className="space-y-5 mt-2">
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <p className="text-[12px] text-muted-foreground">Payer</p>
                  <p className="text-[13px] font-medium mt-0.5">{paymentDetail.payerName ?? "—"}</p>
                  <p className="text-[12px] text-muted-foreground">{paymentDetail.payerEmail ?? "—"}</p>
                  {paymentDetail.memberNumber && (
                    <p className="text-[12px] text-muted-foreground">Member #{paymentDetail.memberNumber}</p>
                  )}
                </div>
                <div>
                  <p className="text-[12px] text-muted-foreground">Status</p>
                  <div className="mt-0.5">
                    <Badge variant={paymentDetail.status === "Successful" ? "success" : paymentDetail.status === "Pending" ? "warning" : "destructive"} size="sm">
                      {paymentDetail.status}
                    </Badge>
                  </div>
                  <p className="text-[12px] text-muted-foreground mt-1">Created {formatDate(paymentDetail.createdAt)}</p>
                  {paymentDetail.confirmedAt && (
                    <p className="text-[12px] text-muted-foreground">Confirmed {formatDate(paymentDetail.confirmedAt)}</p>
                  )}
                </div>
              </div>

              {paymentDetail.campaignTitle && (
                <div>
                  <p className="text-[12px] text-muted-foreground">Campaign</p>
                  <p className="text-[13px] font-medium mt-0.5">{paymentDetail.campaignTitle}</p>
                </div>
              )}

              {paymentDetail.items && paymentDetail.items.length > 0 && (
                <div>
                  <p className="text-[12px] text-muted-foreground mb-1.5">Items</p>
                  <div className="border border-border rounded-lg divide-y divide-border">
                    {paymentDetail.items.map((item, idx) => (
                      <div key={idx} className="px-3 py-2 flex items-center justify-between gap-3">
                        <div>
                          <p className="text-[13px] font-medium">{item.productName}</p>
                          {item.variantOptions && Object.keys(item.variantOptions).length > 0 && (
                            <p className="text-[12px] text-muted-foreground">
                              {Object.entries(item.variantOptions).map(([k, v]) => `${k}: ${v}`).join(", ")}
                            </p>
                          )}
                        </div>
                        <div className="text-right text-[12.5px] text-muted-foreground shrink-0">
                          <p>{item.quantity} × {formatCurrency(item.unitPrice, "GHS")}</p>
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              )}

              <div>
                <p className="text-[12px] text-muted-foreground mb-1.5">Fee breakdown</p>
                <div className="border border-border rounded-lg divide-y divide-border text-[13px]">
                  <div className="px-3 py-2 flex items-center justify-between">
                    <span className="text-muted-foreground">Amount institution receives</span>
                    <span className="font-semibold">{formatCurrency(paymentDetail.amount, "GHS")}</span>
                  </div>
                  <div className="px-3 py-2 flex items-center justify-between">
                    <span className="text-muted-foreground">Platform fee quoted to payer</span>
                    <span>{formatCurrency(paymentDetail.platformFeeAmount, "GHS")}</span>
                  </div>
                  <div className="px-3 py-2 flex items-center justify-between">
                    <span className="text-muted-foreground">Payment provider fee</span>
                    <span>{formatCurrency(paymentDetail.gatewayFeeAmount, "GHS")}</span>
                  </div>
                  <div className="px-3 py-2 flex items-center justify-between">
                    <span className="text-muted-foreground">Transaction charge</span>
                    <span>{formatCurrency(paymentDetail.transactionChargeAmount, "GHS")}</span>
                  </div>
                  <div className="px-3 py-2 flex items-center justify-between">
                    <span className="font-medium">Gross amount charged to payer</span>
                    <span className="font-semibold">{formatCurrency(paymentDetail.grossChargeAmount, "GHS")}</span>
                  </div>
                  <div className="px-3 py-2 flex items-center justify-between bg-muted/40">
                    <span className="font-medium">Platform earned (what the totals add up)</span>
                    <span className="font-semibold">{formatCurrency(paymentDetail.platformEarnedAmount, "GHS")}</span>
                  </div>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-4">
                <div>
                  <p className="text-[12px] text-muted-foreground">Payment method</p>
                  <p className="text-[13px] mt-0.5">{paymentDetail.paymentMethod}{paymentDetail.channel ? ` · ${paymentDetail.channel}` : ""}</p>
                </div>
                <div>
                  <p className="text-[12px] text-muted-foreground">Transaction ref</p>
                  <p className="text-[13px] mt-0.5 font-mono">{paymentDetail.transactionRef ?? "—"}</p>
                </div>
              </div>

              {paymentDetail.gatewayResponse && (
                <div>
                  <p className="text-[12px] text-muted-foreground">Gateway response</p>
                  <p className="text-[13px] mt-0.5">{paymentDetail.gatewayResponse}</p>
                </div>
              )}
            </div>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setSelectedPayment(null)}>Close</Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
