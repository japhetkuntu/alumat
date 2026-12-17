"use client";

import { ChipRow } from "@alumni/ui";
import { useEffect, useState } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { InfoTip } from "@alumni/ui";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import {
  Lock, Bell, Shield, Eye, EyeOff, Loader2, CheckCircle2, AlertCircle, Globe, Building2, Megaphone, Plus, Trash2, Copy, Landmark,
  Facebook, Twitter, Instagram, Linkedin, Youtube, Tiktok,
} from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Textarea } from "@alumni/ui";
import { Card, CardContent } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Avatar, AvatarFallback } from "@alumni/ui";
import { FormError } from "@alumni/ui";
import { getInitials, cn } from "@alumni/ui";
import { BrandPreview } from "@alumni/ui";
import { ColorPicker } from "@alumni/ui";
import { MultiImageUpload } from "@alumni/ui";
import { PublicDetailsPanel } from "@/components/institution/public-details-panel";
import { LinkOrUpload } from "@alumni/ui";
import { CardSkeleton } from "@alumni/ui";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@alumni/ui";
import { SettlementAccountFields, type SettlementAccountValue } from "@alumni/ui";
import {
  getStaffProfile, changeStaffPassword, getInstitutionProfile, updateInstitutionBranding, updateLandingContent, updateMemberActivePolicy, updateAutoApproveMembers, updateListedInApp, updateRegistrationFields, type RegistrationField,
  updateSelfServiceFeatures, updateProgramOfStudy, updateSocialLinks, submitInstitutionPayoutSetup, updateGraduationYears, getInstitutionTemplates, applyInstitutionTemplate, getIntroductionCounts, type GraduationYearMode,
  getBatchPayoutBanks, resolveBatchPayoutAccount, type InstitutionProfileResponse,
  uploadImage, STORY_ICON_OPTIONS, type LandingPageStory, type NewsBanner,
  getAdminNotificationPreferences, updateAdminNotificationPreferences, type AdminNotificationPreferences,
} from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import { useAuth } from "@/hooks/use-auth";
import { usePushNotifications } from "@/hooks/use-push-notifications";
import { useHostname } from "@/hooks/use-hostname";
import { toast } from "sonner";

const SOCIAL_PLATFORMS: { key: string; label: string; icon: typeof Facebook; placeholder: string }[] = [
  { key: "facebook", label: "Facebook", icon: Facebook, placeholder: "https://facebook.com/yourpage" },
  { key: "twitter", label: "X (Twitter)", icon: Twitter, placeholder: "https://x.com/yourhandle" },
  { key: "instagram", label: "Instagram", icon: Instagram, placeholder: "https://instagram.com/yourhandle" },
  { key: "linkedin", label: "LinkedIn", icon: Linkedin, placeholder: "https://linkedin.com/company/yourorg" },
  { key: "youtube", label: "YouTube", icon: Youtube, placeholder: "https://youtube.com/@yourchannel" },
  { key: "tiktok", label: "TikTok", icon: Tiktok, placeholder: "https://tiktok.com/@yourhandle" },
];

const EMPTY_STORY: LandingPageStory = { icon: "Briefcase", eyebrow: "", scenario: "", description: "", imageUrl: "" };
const EMPTY_BANNER: NewsBanner = { enabled: false, text: "", linkText: "", linkUrl: "" };

const defaultNotifPrefs = {
  newMemberRegistrations: true,
  pendingApprovals: true,
  newContributions: false,
  systemAlerts: true,
};

type NotifPrefs = typeof defaultNotifPrefs;

function toNotifPrefs(dto: AdminNotificationPreferences): NotifPrefs {
  return {
    newMemberRegistrations: dto.newMemberRegistrationAlerts,
    pendingApprovals: dto.pendingApprovalAlerts,
    newContributions: dto.paymentReceivedAlerts,
    systemAlerts: dto.systemAlerts,
  };
}

function fromNotifPrefs(prefs: NotifPrefs) {
  return {
    newMemberRegistrationAlerts: prefs.newMemberRegistrations,
    pendingApprovalAlerts: prefs.pendingApprovals,
    paymentReceivedAlerts: prefs.newContributions,
    systemAlerts: prefs.systemAlerts,
  };
}

function Toggle({ checked, onChange, label, description, disabled, tip }: { checked: boolean; onChange: (v: boolean) => void; label: string; description?: string; disabled?: boolean; tip?: string }) {
  return (
    <div className="flex items-start justify-between gap-4 py-4">
      <div>
        <p className="text-sm font-semibold text-foreground">{label}{tip && <InfoTip text={tip} className="ml-1.5" />}</p>
        {description && <p className="text-[12px] text-muted-foreground mt-0.5">{description}</p>}
      </div>
      <button
        type="button"
        role="switch"
        aria-checked={checked}
        disabled={disabled}
        onClick={() => onChange(!checked)}
        className={cn(
          "relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-all duration-200 ease-[cubic-bezier(0.2,0,0,1)] active:scale-[0.96] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary",
          disabled ? "cursor-not-allowed opacity-50" : "cursor-pointer",
          checked ? "bg-primary" : "bg-muted"
        )}
      >
        <span
          className={cn(
            "pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform duration-200 ease-[cubic-bezier(0.2,0,0,1)]",
            checked ? "translate-x-5" : "translate-x-0"
          )}
        />
      </button>
    </div>
  );
}

const payoutStatusVariant: Record<InstitutionProfileResponse["payoutStatus"], "neutral" | "warning" | "success" | "destructive"> = {
  None: "neutral",
  Pending: "warning",
  Approved: "success",
  Rejected: "destructive",
};

/**
 * Submit (or resubmit) this institution's own settlement details for platform
 * review — never takes effect immediately, mirroring the Batch payout setup
 * flow exactly (see BatchesController.SubmitPayoutSetup / the "Payout setup"
 * modal on the Batches page). SuperAdmin only.
 */
function PayoutSetupCard({ institution }: { institution: InstitutionProfileResponse | undefined }) {
  const [open, setOpen] = useState(false);
  const [value, setValue] = useState<SettlementAccountValue>({
    settlementBankCode: "",
    settlementBankName: "",
    settlementAccountNumber: "",
    settlementAccountName: "",
  });
  const qc = useQueryClient();

  const [formError, setFormError] = useState<string | null>(null);
  const submitMut = useMutation({
    onMutate: () => setFormError(null),
    mutationFn: () => submitInstitutionPayoutSetup(value),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["institution-profile"] });
      toast.success("Submitted for platform review");
      setOpen(false);
    },
    onError: (e) => { const message = handleApiError(e); setFormError(message); toast.error(message); },
  });

  const payoutStatus = institution?.payoutStatus ?? "None";

  return (
    <Card className="border-border/40 lg:col-span-2">
      <CardContent className="p-6">
        <div className="flex items-center gap-2 mb-1">
          <Landmark size={16} className="text-primary" />
          <p className="font-semibold text-[15px]">Payments</p>
          <Badge variant={payoutStatusVariant[payoutStatus]} className="ml-1">
            {payoutStatus === "None" ? "Not set up" : payoutStatus}
          </Badge>
        </div>
        <p className="text-[12.5px] text-muted-foreground -mt-1 mb-3">
          Where your dues and campaign contributions settle. Submitting sends your details to the platform for review; nothing changes until they're approved.
        </p>

        {payoutStatus === "Approved" && institution?.settlementBankName && (
          <p className="text-[13px] mb-3">
            Currently settling to <span className="font-semibold">{institution.settlementBankName} · {institution.settlementAccountNumber} · {institution.settlementAccountName}</span>
          </p>
        )}
        {payoutStatus === "Pending" && (
          <p className="text-[13px] text-muted-foreground mb-3">Your submitted details are awaiting platform review.</p>
        )}
        {payoutStatus === "Rejected" && (
          <p className="text-[13px] text-muted-foreground mb-3">Your last submission was declined by the platform. You can submit again below.</p>
        )}

        <Button variant="outline" onClick={() => setOpen(true)}>
          {payoutStatus === "None" ? "Set up payments" : "Update settlement details"}
        </Button>

        <Dialog open={open} onOpenChange={setOpen}>
          <DialogContent className="max-w-lg">
            <DialogHeader>
              <DialogTitle>Payout setup</DialogTitle>
            </DialogHeader>
            <div className="space-y-4">
              <p className="text-[13px] text-muted-foreground">
                This needs platform approval before it takes effect. Until then, your current settlement details (if any) are unchanged.
              </p>
              <SettlementAccountFields
                value={value}
                onChange={setValue}
                getBanks={getBatchPayoutBanks}
                resolveAccount={resolveBatchPayoutAccount}
              />
            </div>
            <FormError message={formError} className="mt-3" />
            <DialogFooter>
              <Button variant="outline" onClick={() => setOpen(false)}>Cancel</Button>
              <Button
                disabled={!value.settlementBankCode || !value.settlementAccountNumber || !value.settlementAccountName}
                isLoading={submitMut.isPending}
                onClick={() => submitMut.mutate()}
              >
                Submit for review
              </Button>
            </DialogFooter>
          </DialogContent>
        </Dialog>
      </CardContent>
    </Card>
  );
}

const TABS = ["Institution profile", "Landing content", "Domain", "Notifications", "Security"] as const;

/**
 * The community's own extra registration questions. Edited as a list and saved as a whole; existing questions keep their
 * id (so answers already given stay attached when one is renamed), new ones get theirs from the server.
 */
// A stable empty list: the editor re-syncs whenever its `fields` prop changes identity.
const NO_FIELDS: RegistrationField[] = [];

function RegistrationQuestionsEditor({ fields, saving, onSave }: {
  fields: RegistrationField[];
  saving: boolean;
  onSave: (fields: RegistrationField[]) => void;
}) {
  const [draft, setDraft] = useState<RegistrationField[]>(fields);
  const [dirty, setDirty] = useState(false);
  useEffect(() => { setDraft(fields); setDirty(false); }, [fields]);

  const change = (i: number, patch: Partial<RegistrationField>) => {
    setDraft((d) => d.map((f, idx) => (idx === i ? { ...f, ...patch } : f)));
    setDirty(true);
  };

  return (
    <div className="rounded-xl border border-border p-4 space-y-3">
      <div>
        <p className="text-[14px] font-semibold">Your own registration questions</p>
        <p className="text-[12.5px] text-muted-foreground">
          Ask new members anything you need to know, such as their chapter, profession or branch. Up to 8 questions.
        </p>
      </div>

      {draft.map((f, i) => (
        <div key={f.id || i} className="rounded-lg border border-border p-3 space-y-2.5">
          <div className="grid gap-2 sm:grid-cols-[1fr_auto]">
            <Input
              value={f.label}
              onChange={(e) => change(i, { label: e.target.value })}
              placeholder="Question, e.g. Which chapter are you in?"
              maxLength={60}
              aria-label="Question"
            />
            <select
              value={f.type}
              onChange={(e) => change(i, { type: e.target.value as "text" | "select", options: e.target.value === "select" && f.options.length < 2 ? ["", ""] : f.options })}
              className="h-10 rounded-md border border-input bg-background px-3 text-[13px]"
              aria-label="Answer type"
            >
              <option value="text">Short answer</option>
              <option value="select">Pick from a list</option>
            </select>
          </div>
          {f.type === "select" && (
            <Textarea
              rows={3}
              value={f.options.join("\n")}
              onChange={(e) => change(i, { options: e.target.value.split("\n") })}
              placeholder={"One choice per line\nAccra\nKumasi"}
              aria-label="Choices"
            />
          )}
          <div className="flex items-center justify-between gap-3">
            <label className="flex items-center gap-2 text-[13px]">
              <input type="checkbox" className="h-4 w-4" checked={f.required} onChange={(e) => change(i, { required: e.target.checked })} />
              Required
            </label>
            <Button type="button" variant="ghost" size="sm" onClick={() => { setDraft((d) => d.filter((_, idx) => idx !== i)); setDirty(true); }}>
              Remove
            </Button>
          </div>
        </div>
      ))}

      <div className="flex flex-wrap gap-2">
        {draft.length < 8 && (
          <Button type="button" variant="outline" size="sm"
            onClick={() => { setDraft((d) => [...d, { id: "", label: "", type: "text", required: false, options: [] }]); setDirty(true); }}>
            Add a question
          </Button>
        )}
        {dirty && (
          <Button type="button" size="sm" isLoading={saving} onClick={() => onSave(draft)}>
            Save questions
          </Button>
        )}
      </div>
    </div>
  );
}

export default function BrandingSettingsPage() {
  const router = useRouter();
  const { user, logout, isScopedAdmin } = useAuth();
  const searchParams = useSearchParams();
  const [chosenTab, setTab] = useState<(typeof TABS)[number]>(() => {
    // ?tab=landing, ?tab=domain ... (a tab's name, case-insensitive; "landing" is short for Landing content).
    const wanted = (searchParams.get("tab") ?? "").toLowerCase();
    if (wanted === "landing") return "Landing content";
    return TABS.find((t) => t.toLowerCase() === wanted) ?? "Institution profile";
  });
  const queryClient = useQueryClient();
  const tab = chosenTab;

  const [pwForm, setPwForm] = useState({ currentPassword: "", newPassword: "", confirm: "" });
  const [showPw, setShowPw] = useState(false);
  const [notifSaved, setNotifSaved] = useState(false);

  const { data: profile } = useQuery({
    queryKey: ["admin-profile"],
    queryFn: getStaffProfile,
  });

  const { data: institution, isLoading: institutionLoading } = useQuery({
    queryKey: ["institution-profile"],
    queryFn: getInstitutionProfile,
  });

  const [brandingForm, setBrandingForm] = useState<null | {
    portalName: string; tagline: string; supportEmail: string;
    logoUrl: string; iconUrl: string; primaryColorHex: string; secondaryColorHex: string;
    institutionPortalTitle: string; institutionAuthHeadline: string; institutionAuthSubtext: string;
    memberPortalTitle: string; memberAuthHeadline: string; memberAuthSubtext: string;
  }>(null);
  const [logoFile, setLogoFile] = useState<File | null>(null);
  const [iconFile, setIconFile] = useState<File | null>(null);
  const [brandingError, setBrandingError] = useState<string | null>(null);
  if (institution && brandingForm === null) {
    setBrandingForm({
      portalName: institution.portalName ?? "",
      tagline: institution.tagline ?? "",
      supportEmail: institution.supportEmail ?? "",
      logoUrl: institution.logoUrl ?? "",
      iconUrl: institution.iconUrl ?? "",
      primaryColorHex: institution.primaryColorHex || "#2563EB",
      secondaryColorHex: institution.secondaryColorHex ?? "",
      institutionPortalTitle: institution.institutionPortalTitle ?? "",
      institutionAuthHeadline: institution.institutionAuthHeadline ?? "",
      institutionAuthSubtext: institution.institutionAuthSubtext ?? "",
      memberPortalTitle: institution.memberPortalTitle ?? "",
      memberAuthHeadline: institution.memberAuthHeadline ?? "",
      memberAuthSubtext: institution.memberAuthSubtext ?? "",
    });
  }

  const brandingMutation = useMutation({
    mutationFn: async () => {
      const logoUrl = logoFile ? (await uploadImage(logoFile)).url : brandingForm!.logoUrl;
      const iconUrl = iconFile ? (await uploadImage(iconFile)).url : brandingForm!.iconUrl;
      return updateInstitutionBranding({
        portalName: brandingForm!.portalName,
        tagline: brandingForm!.tagline || null,
        supportEmail: brandingForm!.supportEmail || null,
        logoUrl: logoUrl || null,
        iconUrl: iconUrl || null,
        primaryColorHex: brandingForm!.primaryColorHex,
        secondaryColorHex: brandingForm!.secondaryColorHex || null,
        institutionPortalTitle: brandingForm!.institutionPortalTitle || null,
        institutionAuthHeadline: brandingForm!.institutionAuthHeadline || null,
        institutionAuthSubtext: brandingForm!.institutionAuthSubtext || null,
        memberPortalTitle: brandingForm!.memberPortalTitle || null,
        memberAuthHeadline: brandingForm!.memberAuthHeadline || null,
        memberAuthSubtext: brandingForm!.memberAuthSubtext || null,
      });
    },
    onSuccess: (updated) => {
      toast.success("Branding updated");
      queryClient.setQueryData(["institution-profile"], updated);
      // The sidebar/nav (and other spots that render the same public
      // institution theme, like the auth pages and the Google-sign-in
      // bridge) read a separate query keyed off /public/institution/theme —
      // invalidate those too so the logo/name/colors refresh everywhere,
      // not just on this settings page.
      queryClient.invalidateQueries({ queryKey: ["institution-nav-theme"] });
      queryClient.invalidateQueries({ queryKey: ["auth-brand-mark-theme"] });
      queryClient.invalidateQueries({ queryKey: ["google-bridge-theme"] });
      // Colours, page title and favicon are painted by the server layout, which only re-reads the theme when asked.
      router.refresh();
      setBrandingError(null);
      setLogoFile(null);
      setIconFile(null);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setBrandingError(msg);
      toast.error(msg);
    },
  });

  const [stories, setStories] = useState<LandingPageStory[] | null>(null);
  const [storyFiles, setStoryFiles] = useState<(File | null)[]>([]);
  const [banner, setBanner] = useState<NewsBanner | null>(null);
  const [heroHeadline, setHeroHeadline] = useState<string | null>(null);
  const [heroImageFiles, setHeroImageFiles] = useState<File[]>([]);
  const [heroExistingImageUrls, setHeroExistingImageUrls] = useState<string[] | null>(null);
  const [contentError, setContentError] = useState<string | null>(null);
  const contentMutation = useMutation({
    mutationFn: async () => {
      const uploaded = await Promise.all(heroImageFiles.map((f) => uploadImage(f)));
      const heroImageUrls = [...(heroExistingImageUrls ?? []), ...uploaded.map((u) => u.url)];
      const resolvedStories = await Promise.all((stories ?? []).map(async (s, i) => {
        const pending = storyFiles[i];
        if (!pending) return s;
        const { url } = await uploadImage(pending);
        return { ...s, imageUrl: url };
      }));
      return updateLandingContent(resolvedStories, banner?.enabled ? banner : null, heroImageUrls, heroHeadline || undefined);
    },
    onSuccess: () => {
      toast.success("Landing content updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
      setContentError(null);
      setHeroImageFiles([]);
      setStoryFiles([]);
    },
    onError: (e) => {
      const msg = handleApiError(e);
      setContentError(msg);
      toast.error(msg);
    },
  });
  if (institution && stories === null) setStories(institution.landingPageStories);
  if (institution && banner === null) setBanner(institution.newsBanner ?? EMPTY_BANNER);
  if (institution && heroHeadline === null) setHeroHeadline(institution.heroHeadline ?? "");
  if (institution && heroExistingImageUrls === null) setHeroExistingImageUrls(institution.heroImageUrls ?? []);

  const policyMutation = useMutation({
    mutationFn: (policy: "DuesRequired" | "ApprovedOnly") => updateMemberActivePolicy(policy, !!institution?.requireStudentId),
    onSuccess: () => {
      toast.success("Active-member policy updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const requireStudentIdMutation = useMutation({
    mutationFn: (requireStudentId: boolean) =>
      updateMemberActivePolicy(institution?.memberActivePolicy ?? "DuesRequired", requireStudentId),
    onSuccess: () => {
      toast.success("Registration policy updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const collectMemberIdMutation = useMutation({
    mutationFn: (collect: boolean) =>
      updateMemberActivePolicy(institution?.memberActivePolicy ?? "DuesRequired", !!institution?.requireStudentId, collect),
    onSuccess: () => {
      toast.success("Registration form updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const registrationFieldsMutation = useMutation({
    mutationFn: (fields: RegistrationField[]) => updateRegistrationFields(fields),
    onSuccess: () => {
      toast.success("Registration questions saved");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const autoApproveMutation = useMutation({
    mutationFn: (autoApproveMembers: boolean) => updateAutoApproveMembers(autoApproveMembers),
    onSuccess: (updated) => {
      toast.success(updated.autoApproveMembers ? "New members will now be auto-approved" : "New members will now require admin approval");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const listedInAppMutation = useMutation({
    mutationFn: (listedInApp: boolean) => updateListedInApp(listedInApp),
    onSuccess: (updated) => {
      toast.success(updated.listedInApp ? "People can now find you in the app" : "You no longer appear in the app's search");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [cohortLabel, setCohortLabel] = useState<string | null>(null);
  const [cohortLabelPlural, setCohortLabelPlural] = useState<string | null>(null);
  if (institution && cohortLabel === null && institution.cohortLabel) setCohortLabel(institution.cohortLabel);
  if (institution && cohortLabelPlural === null && institution.cohortLabelPlural) setCohortLabelPlural(institution.cohortLabelPlural);

  const graduationYearsMutation = useMutation({
    mutationFn: ({ mode, label, labelPlural }: { mode: GraduationYearMode; label?: string | null; labelPlural?: string | null }) =>
      updateGraduationYears(mode, mode === "Off" ? null : label, mode === "Off" ? null : labelPlural),
    onSuccess: () => {
      toast.success("Saved");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
      queryClient.invalidateQueries({ queryKey: ["institution-nav-theme"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const { data: introCounts } = useQuery({ queryKey: ["introduction-counts"], queryFn: getIntroductionCounts, enabled: !isScopedAdmin, staleTime: 60_000, retry: false });
  const { data: templates } = useQuery({ queryKey: ["institution-templates"], queryFn: getInstitutionTemplates, staleTime: 30 * 60_000, enabled: !isScopedAdmin });
  const templateMutation = useMutation({
    mutationFn: (id: string) => applyInstitutionTemplate(id),
    onSuccess: (profile) => {
      toast.success("Template applied");
      setCohortLabel(profile.cohortLabel ?? null);
      setCohortLabelPlural(profile.cohortLabelPlural ?? null);
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
      queryClient.invalidateQueries({ queryKey: ["institution-nav-theme"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const [programs, setPrograms] = useState<string[] | null>(null);
  const [newProgram, setNewProgram] = useState("");
  const [programSearch, setProgramSearch] = useState("");
  const [programPage, setProgramPage] = useState(1);
  const PROGRAMS_PER_PAGE = 10;
  if (institution && programs === null) setPrograms(institution.programsOfStudy);

  const programsMutation = useMutation({
    mutationFn: ({ enabled, list }: { enabled: boolean; list: string[] }) => updateProgramOfStudy(enabled, list),
    onSuccess: () => {
      toast.success("Program of study settings updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  function addProgram() {
    const value = newProgram.trim();
    if (!value) return;
    if ((programs ?? []).some((p) => p.trim().toLowerCase() === value.toLowerCase())) {
      toast.error("That program is already in the list");
      return;
    }
    setPrograms((p) => [...(p ?? []), value]);
    setNewProgram("");
    setProgramSearch("");
    setProgramPage(Math.ceil(((programs ?? []).length + 1) / PROGRAMS_PER_PAGE));
  }

  const savedPrograms = institution?.programsOfStudy ?? [];
  const programsDirty =
    programs !== null &&
    (programs.length !== savedPrograms.length || programs.some((p, i) => p !== savedPrograms[i]));

  function saveProgramsList() {
    const cleaned = (programs ?? []).map((p) => p.trim()).filter(Boolean);
    const lower = cleaned.map((p) => p.toLowerCase());
    if (new Set(lower).size !== lower.length) {
      toast.error("Remove duplicate programs before saving");
      return;
    }
    setPrograms(cleaned);
    programsMutation.mutate({ enabled: !!institution?.programOfStudyEnabled, list: cleaned });
  }

  const [socialLinks, setSocialLinks] = useState<Record<string, string> | null>(null);
  if (institution && socialLinks === null) setSocialLinks(institution.socialLinks);

  const socialLinksMutation = useMutation({
    mutationFn: (links: Record<string, string>) => updateSocialLinks(links),
    onSuccess: () => {
      toast.success("Social links updated");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const savedSocialLinks = institution?.socialLinks ?? {};
  const socialLinksDirty =
    socialLinks !== null &&
    SOCIAL_PLATFORMS.some((p) => (socialLinks[p.key] ?? "") !== (savedSocialLinks[p.key] ?? ""));

  function saveSocialLinks() {
    const cleaned: Record<string, string> = {};
    for (const p of SOCIAL_PLATFORMS) {
      const value = (socialLinks?.[p.key] ?? "").trim();
      if (!value) continue;
      if (!/^https?:\/\//i.test(value)) {
        toast.error(`Enter a valid URL for ${p.label} (starting with http:// or https://)`);
        return;
      }
      cleaned[p.key] = value;
    }
    socialLinksMutation.mutate(cleaned);
  }

  const featuresMutation = useMutation({
    mutationFn: (features: Parameters<typeof updateSelfServiceFeatures>[0]) => updateSelfServiceFeatures(features),
    onSuccess: () => {
      toast.success("Saved");
      queryClient.invalidateQueries({ queryKey: ["institution-profile"] });
      // disabledFeatures also drives which nav items the sidebar shows.
      queryClient.invalidateQueries({ queryKey: ["institution-nav-theme"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  // Every self-service-features Toggle patches just its own field — this
  // fills in the others from the institution's current live state so no
  // call site has to repeat them all.
  function patchFeatures(patch: Partial<Parameters<typeof updateSelfServiceFeatures>[0]>) {
    featuresMutation.mutate({
      digestEnabled: !institution?.disabledFeatures?.includes("Digest"),
      recurringGivingEnabled: !institution?.disabledFeatures?.includes("RecurringGiving"),
      promptMembershipActivationAtSignup: !!institution?.promptMembershipActivationAtSignup,
      emailNotificationsEnabled: institution?.emailNotificationsEnabled ?? true,
      smsNotificationsEnabled: institution?.smsNotificationsEnabled ?? true,
      birthdaySpotlightEnabled: !institution?.disabledFeatures?.includes("BirthdaySpotlight"),
      introductionsEnabled: !institution?.disabledFeatures?.includes("Introductions"),
      ...patch,
    });
  }

  const pwMut = useMutation({
    mutationFn: () => changeStaffPassword({ currentPassword: pwForm.currentPassword, newPassword: pwForm.newPassword }),
    onSuccess: () => {
      setPwForm({ currentPassword: "", newPassword: "", confirm: "" });
      toast.success("Password updated successfully");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  function handlePwSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (pwForm.newPassword !== pwForm.confirm) {
      toast.error("Passwords don't match");
      return;
    }
    if (pwForm.newPassword.length < 8) {
      toast.error("New password must be at least 8 characters");
      return;
    }
    pwMut.mutate();
  }

  const { data: notifPrefsDto, isLoading: notifPrefsLoading } = useQuery({
    queryKey: ["admin-notification-preferences"],
    queryFn: getAdminNotificationPreferences,
  });

  const notifPrefs: NotifPrefs = notifPrefsDto ? toNotifPrefs(notifPrefsDto) : defaultNotifPrefs;

  const notifMutation = useMutation({
    mutationFn: (prefs: NotifPrefs) => updateAdminNotificationPreferences(fromNotifPrefs(prefs)),
    onSuccess: (dto) => {
      queryClient.setQueryData(["admin-notification-preferences"], dto);
      setNotifSaved(true);
      setTimeout(() => setNotifSaved(false), 2500);
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  function saveNotifPrefs(prefs: NotifPrefs) {
    notifMutation.mutate(prefs);
  }

  const pushNotifications = usePushNotifications();

  const fullName = profile
    ? `${profile.firstName} ${profile.lastName}`
    : (user?.name ?? "Administrator");

  const roleLabel = profile?.role ?? user?.role ?? "SuperAdmin";
  const tenantHost = useHostname();

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto">
      <header className="flex items-end justify-between gap-4 mb-6 flex-wrap animate-in fade-in slide-in-from-bottom-3 duration-700">
        <div className="space-y-1">
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Branding &amp; Settings</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">Manage the identity and operating preferences for this institution.</p>
        </div>
      </header>

      <ChipRow label="Settings sections" activeKey={tab} className="gap-6 border-b border-border mb-6 pb-0 sm:gap-6">
        {TABS.filter((t) => !(isScopedAdmin && t === "Landing content")).map((t) => (
          <button
            key={t}
            aria-pressed={tab === t}
            onClick={() => setTab(t)}
            className={cn(
              "pb-3 text-[13.5px] font-medium whitespace-nowrap border-b-2 -mb-px transition-colors",
              tab === t ? "text-accent border-accent font-semibold" : "text-muted-foreground border-transparent hover:text-foreground"
            )}
          >
            {t}
          </button>
        ))}
      </ChipRow>

      {tab === "Institution profile" && (institutionLoading || (!isScopedAdmin && !brandingForm)) ? (
        <div className="grid grid-cols-1 lg:grid-cols-[1.4fr_1fr] gap-4 items-start">
          <Card className="border-border/40"><CardContent className="p-6"><CardSkeleton /></CardContent></Card>
          <Card className="border-border/40 h-fit"><CardContent className="p-5"><CardSkeleton /></CardContent></Card>
        </div>
      ) : tab === "Institution profile" && isScopedAdmin && (
        <div className="grid grid-cols-1 lg:grid-cols-[1.4fr_1fr] gap-4 items-start">
          <Card className="border-border/40">
            <CardContent className="p-6 space-y-4">
              <div className="flex items-center gap-2 mb-1">
                <Building2 size={16} className="text-primary" />
                <p className="font-semibold text-[15px]">Institution profile</p>
                <Lock size={13} className="text-muted-foreground" aria-hidden="true" />
              </div>
              <p className="text-[12.5px] text-muted-foreground -mt-2">These details appear across your member-facing portals.</p>
              <div className="flex items-start gap-2 rounded-lg border border-border/60 bg-muted/50 px-3 py-2.5">
                <Lock size={14} className="text-muted-foreground shrink-0 mt-0.5" aria-hidden="true" />
                <p className="text-[12px] text-muted-foreground leading-relaxed">
                  These fields are locked to your SuperAdmin. Only a SuperAdmin can edit branding, portal titles, and login page content here.
                </p>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 pt-2">
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Display name</Label>
                  <Input value={institution?.name ?? ""} disabled />
                </div>
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Portal name</Label>
                  <Input value={institution?.portalName ?? ""} disabled />
                </div>
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Contact email</Label>
                  <Input type="email" value={institution?.contactEmail ?? ""} disabled />
                </div>
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Tagline</Label>
                  <Input value={institution?.tagline ?? ""} disabled />
                </div>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Primary color</Label>
                  <div className="flex items-center gap-2">
                    <span className="w-7 h-7 rounded-md border border-border shrink-0" style={{ backgroundColor: institution?.primaryColorHex ?? "#2563eb" }} />
                    <Input value={institution?.primaryColorHex ?? ""} disabled className="w-[140px]" />
                  </div>
                </div>
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Secondary color</Label>
                  <div className="flex items-center gap-2">
                    <span
                      className={cn("w-7 h-7 rounded-md shrink-0", institution?.secondaryColorHex ? "border border-border" : "border border-dashed border-muted-foreground/50")}
                      style={{ background: institution?.secondaryColorHex || "repeating-linear-gradient(45deg, transparent, transparent 4px, var(--muted) 4px, var(--muted) 8px)" }}
                    />
                    <Input value={institution?.secondaryColorHex || "Not set"} disabled className="w-[140px]" />
                  </div>
                </div>
              </div>
            </CardContent>
          </Card>

          <Card className="border-border/40 h-fit">
            <CardContent className="p-5">
              <p className="font-semibold text-[14px] mb-1">Brand preview</p>
              <p className="text-[12px] text-muted-foreground mb-3">How your primary and secondary colors read across the portal.</p>
              <BrandPreview color={institution?.primaryColorHex ?? "#2563eb"} secondaryColor={institution?.secondaryColorHex ?? undefined} name={institution?.portalName || institution?.name || "Institution"} />
            </CardContent>
          </Card>
        </div>
      )}

      {tab === "Institution profile" && !isScopedAdmin && brandingForm && (
        <div className="grid grid-cols-1 lg:grid-cols-[1.4fr_1fr] gap-4 items-start">
          <Card className="border-border/40">
            <CardContent className="p-6 space-y-4">
              <div className="flex items-center gap-2 mb-1">
                <Building2 size={16} className="text-primary" />
                <p className="font-semibold text-[15px]">Institution profile</p>
              </div>
              <p className="text-[12.5px] text-muted-foreground -mt-2">These details appear across your Institution Portal, your Member Portal, and outbound email. Changes take effect immediately.</p>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 pt-2">
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Display name</Label>
                  <Input value={brandingForm.portalName} onChange={(e) => setBrandingForm((f) => ({ ...f!, portalName: e.target.value }))} />
                  <p className="text-[12px] text-muted-foreground">Shown in the navigation bar, browser tab, and outbound email of both the Institution Portal and Member Portal.</p>
                </div>
                <div className="space-y-1.5">
                  <Label className="text-[13px] font-semibold">Tagline</Label>
                  <Input value={brandingForm.tagline} onChange={(e) => setBrandingForm((f) => ({ ...f!, tagline: e.target.value }))} placeholder="One community. One purpose." />
                  <p className="text-[12px] text-muted-foreground">Shown under your name on the Member Portal&apos;s landing and sign-in pages.</p>
                </div>
                <div className="space-y-1.5 sm:col-span-2">
                  <Label className="text-[13px] font-semibold">Support email</Label>
                  <Input type="email" value={brandingForm.supportEmail} onChange={(e) => setBrandingForm((f) => ({ ...f!, supportEmail: e.target.value }))} placeholder="support@yourinstitution.edu" />
                  <p className="text-[12px] text-muted-foreground">Where members are told to reach you for help — shown on support/contact links in both portals.</p>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <ColorPicker
                  label="Primary color"
                  value={brandingForm.primaryColorHex}
                  onChange={(hex) => setBrandingForm((f) => ({ ...f!, primaryColorHex: hex }))}
                  helperText="Buttons, links, and highlights across both portals and outbound email — see the live preview to the right."
                />
                <ColorPicker
                  label="Secondary color"
                  value={brandingForm.secondaryColorHex}
                  onChange={(hex) => setBrandingForm((f) => ({ ...f!, secondaryColorHex: hex }))}
                  helperText="Optional accent, used alongside the primary color where a second tone helps (badges, charts)."
                />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <LinkOrUpload
                  label="Logo"
                  url={brandingForm.logoUrl}
                  onUrlChange={(v) => setBrandingForm((f) => ({ ...f!, logoUrl: v }))}
                  file={logoFile}
                  onFileChange={setLogoFile}
                  accept="image/*"
                  helperText="Shown in both portals' navigation, sign-in screens, and outbound email header."
                />
                <LinkOrUpload
                  label="Icon"
                  url={brandingForm.iconUrl}
                  onUrlChange={(v) => setBrandingForm((f) => ({ ...f!, iconUrl: v }))}
                  file={iconFile}
                  onFileChange={setIconFile}
                  accept="image/*"
                  helperText="A square mark for tight spaces — browser tab icon and compact nav — where a full logo won't fit."
                />
              </div>

              <div className="pt-2 border-t border-border/40">
                <p className="text-[13px] font-semibold">Institution Portal content</p>
                <p className="text-[12px] text-muted-foreground mt-0.5 mb-3">
                  Seen only by your staff, at <span className="font-mono">{tenantHost ?? "your institution portal"}</span>.
                </p>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  <div className="space-y-1.5">
                    <Label className="text-[13px] font-semibold">Portal title</Label>
                    <Input value={brandingForm.institutionPortalTitle} onChange={(e) => setBrandingForm((f) => ({ ...f!, institutionPortalTitle: e.target.value }))} placeholder="Staff Portal" />
                    <p className="text-[12px] text-muted-foreground">Browser tab title staff see across every page of the Institution Portal.</p>
                  </div>
                  <div className="space-y-1.5">
                    <Label className="text-[13px] font-semibold">Sign-in headline</Label>
                    <Input value={brandingForm.institutionAuthHeadline} onChange={(e) => setBrandingForm((f) => ({ ...f!, institutionAuthHeadline: e.target.value }))} placeholder="Welcome back" />
                    <p className="text-[12px] text-muted-foreground">Large heading on the Institution Portal&apos;s sign-in page.</p>
                  </div>
                  <div className="space-y-1.5 sm:col-span-2">
                    <Label className="text-[13px] font-semibold">Sign-in subtext</Label>
                    <Textarea rows={2} value={brandingForm.institutionAuthSubtext} onChange={(e) => setBrandingForm((f) => ({ ...f!, institutionAuthSubtext: e.target.value }))} placeholder="Sign in to manage your community." />
                    <p className="text-[12px] text-muted-foreground">The supporting line right under that headline, same sign-in page.</p>
                  </div>
                </div>
              </div>

              <div className="pt-2 border-t border-border/40">
                <p className="text-[13px] font-semibold">Member Portal content</p>
                <p className="text-[12px] text-muted-foreground mt-0.5 mb-3">
                  Seen only by your {institution?.organizationType === "Community" ? "members" : "community members"}, at{" "}
                  <span className="font-mono">{institution?.memberPortalUrl?.replace(/^https?:\/\//, "") ?? "your member portal"}</span>.
                </p>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  <div className="space-y-1.5">
                    <Label className="text-[13px] font-semibold">Portal title</Label>
                    <Input value={brandingForm.memberPortalTitle} onChange={(e) => setBrandingForm((f) => ({ ...f!, memberPortalTitle: e.target.value }))} placeholder="Member Portal" />
                    <p className="text-[12px] text-muted-foreground">Browser tab title members see across every page of the Member Portal.</p>
                  </div>
                  <div className="space-y-1.5">
                    <Label className="text-[13px] font-semibold">Sign-in headline</Label>
                    <Input value={brandingForm.memberAuthHeadline} onChange={(e) => setBrandingForm((f) => ({ ...f!, memberAuthHeadline: e.target.value }))} placeholder="Welcome home" />
                    <p className="text-[12px] text-muted-foreground">Large heading on the Member Portal&apos;s sign-in and landing pages.</p>
                  </div>
                  <div className="space-y-1.5 sm:col-span-2">
                    <Label className="text-[13px] font-semibold">Sign-in subtext</Label>
                    <Textarea rows={2} value={brandingForm.memberAuthSubtext} onChange={(e) => setBrandingForm((f) => ({ ...f!, memberAuthSubtext: e.target.value }))} placeholder="Stay connected to your community and make an impact." />
                    <p className="text-[12px] text-muted-foreground">The supporting line right under that headline, same pages.</p>
                  </div>
                </div>
              </div>

              <FormError message={brandingError} />
              <Button onClick={() => brandingMutation.mutate()} disabled={brandingMutation.isPending || !brandingForm.portalName || !brandingForm.primaryColorHex}>
                {brandingMutation.isPending ? "Saving…" : "Save branding"}
              </Button>
            </CardContent>
          </Card>

          <Card className="border-border/40 h-fit">
            <CardContent className="p-5">
              <p className="font-semibold text-[14px] mb-1">Brand preview</p>
              <p className="text-[12px] text-muted-foreground mb-3">How your colors read across the portal, live as you edit.</p>
              <BrandPreview color={brandingForm.primaryColorHex} secondaryColor={brandingForm.secondaryColorHex || undefined} name={brandingForm.portalName || institution?.name || "Institution"} />
            </CardContent>
          </Card>

          {/* SuperAdmin-only cards below — hidden entirely for a ScopedAdmin
              rather than shown with a "you can't manage this" message, since
              they have no access to manage any of it. */}
          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="p-6">
                <div className="flex items-center gap-2 mb-1">
                  <Shield size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">Active member policy</p>
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-1">
                  Decide what makes a member &quot;active&quot; across both portals: this changes the messages and restrictions members see.
                </p>
                <Toggle
                  checked={institution?.memberActivePolicy === "DuesRequired"}
                  onChange={(checked) => policyMutation.mutate(checked ? "DuesRequired" : "ApprovedOnly")}
                  label="Require dues payment for active status"
                  tip="Members stay Pending until their dues are paid."
                  description={
                    institution?.memberActivePolicy === "ApprovedOnly"
                      ? "Off: any approved member is active regardless of dues paid."
                      : "On: a member is active only once current and past dues are paid."
                  }
                />
                <Toggle
                  checked={institution?.collectMemberId ?? true}
                  onChange={(checked) => collectMemberIdMutation.mutate(checked)}
                  label="Ask for a member or student ID at registration"
                  description="Off: the ID field is not shown on the registration form at all."
                />
                <Toggle
                  checked={!!institution?.requireStudentId}
                  onChange={(checked) => requireStudentIdMutation.mutate(checked)}
                  label="Require a member or student ID at registration"
                  description="On the Member Portal's registration form: on, the institution or membership ID field becomes required; off, it stays optional."
                />
                <RegistrationQuestionsEditor
                  fields={institution?.registrationFields ?? NO_FIELDS}
                  saving={registrationFieldsMutation.isPending}
                  onSave={(f) => registrationFieldsMutation.mutate(f)}
                />
                <Toggle
                  checked={!!institution?.autoApproveMembers}
                  onChange={(checked) => autoApproveMutation.mutate(checked)}
                  label="Auto-approve new members"
                  tip="New sign-ups skip the approval queue and become active."
                  description="Off (default): a self-registered member lands in Pending status until an admin approves them. On: they're active immediately, no approval step."
                />
                <Toggle
                  checked={!!institution?.listedInApp}
                  onChange={(checked) => listedInAppMutation.mutate(checked)}
                  label="Let people find us in the AlumUnion app"
                  tip="Your name and logo show up when someone searches in the mobile app."
                  description={
                    institution?.autoApproveMembers
                      ? "Anyone with the app can search for you and sign up. Auto-approve is on, so they will become members straight away, without anyone checking who they are."
                      : "Anyone with the app can search for you and ask to join. You still approve each person. Off: people need your sign-up link."
                  }
                />
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="space-y-5 p-6">
                <div>
                  <div className="mb-1 flex items-center gap-2">
                    <Building2 size={16} className="text-primary" />
                    <p className="text-[15px] font-semibold">How members are organised</p>
                  </div>
                  <p className="text-[12.5px] text-muted-foreground">
                    Your community is whatever you shape it into. Decide whether members have a graduation year, and what you call a year group if they do.
                    Groups, communities and chapters work either way.
                  </p>
                </div>

                <fieldset className="space-y-2">
                  <legend className="mb-1 text-[13px] font-semibold">Graduation year</legend>
                  {([
                    ["Off", "Not used", "Members have no year. Nothing about years appears in the portal or on sign-up."],
                    ["Optional", "Optional", "Members can give a year if they have one. Year groups exist for those who do."],
                    ["Required", "Required", "Everyone gives a year when they sign up, and year groups are how the community is organised."],
                  ] as const).map(([value, title, text]) => {
                    const current = institution?.graduationYearMode ?? (institution?.organizationType === "Community" ? "Off" : "Required");
                    return (
                      <label key={value} className={`flex min-h-12 cursor-pointer items-start gap-3 border p-3 ${current === value ? "border-primary bg-primary/5" : "border-border"}`}>
                        <input
                          type="radio" name="graduation-year-mode" className="mt-1 size-4 accent-[var(--primary)]"
                          checked={current === value}
                          disabled={graduationYearsMutation.isPending}
                          onChange={() => graduationYearsMutation.mutate({ mode: value, label: cohortLabel, labelPlural: cohortLabelPlural })}
                        />
                        <span><span className="block text-[14px] font-semibold">{title}</span><span className="block text-[12.5px] text-muted-foreground">{text}</span></span>
                      </label>
                    );
                  })}
                </fieldset>

                {(institution?.graduationYearMode ?? (institution?.organizationType === "Community" ? "Off" : "Required")) !== "Off" && (
                  <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                    <div className="space-y-1.5">
                      <Label className="inline-flex items-center gap-1.5">What you call a year group<InfoTip text="For example Class, Set, Year group or Cohort." /></Label>
                      <Input value={cohortLabel ?? ""} onChange={(e) => setCohortLabel(e.target.value)} placeholder="Cohort" maxLength={50} />
                    </div>
                    <div className="space-y-1.5">
                      <Label className="inline-flex items-center gap-1.5">In the plural<InfoTip text="Used in headings, such as Classes." /></Label>
                      <Input value={cohortLabelPlural ?? ""} onChange={(e) => setCohortLabelPlural(e.target.value)} placeholder="Cohorts" maxLength={50} />
                    </div>
                    <div className="sm:col-span-2">
                      <Button
                        type="button" size="sm"
                        onClick={() => graduationYearsMutation.mutate({ mode: (institution?.graduationYearMode ?? "Required") as "Optional" | "Required" | "Off", label: cohortLabel, labelPlural: cohortLabelPlural })}
                        isLoading={graduationYearsMutation.isPending}
                      >Save wording</Button>
                    </div>
                  </div>
                )}

                <details className="border-t border-border pt-4">
                  <summary className="cursor-pointer text-[13.5px] font-semibold">Start from a template</summary>
                  <p className="mt-1 text-[12.5px] text-muted-foreground">Fills in the settings above for you. Nothing is locked, and your members and groups are not touched.</p>
                  <ul className="mt-3 grid grid-cols-1 gap-2 sm:grid-cols-2">
                    {(templates ?? []).map((t) => (
                      <li key={t.id} className="flex flex-col justify-between gap-2 border border-border p-3">
                        <span><span className="block text-[14px] font-semibold">{t.name}</span><span className="block text-[12.5px] text-muted-foreground">{t.description}</span></span>
                        <Button size="sm" variant="outline" className="self-start" onClick={() => templateMutation.mutate(t.id)} isLoading={templateMutation.isPending && templateMutation.variables === t.id}>Use this</Button>
                      </li>
                    ))}
                  </ul>
                </details>
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="p-6">
                <div className="flex items-center gap-2 mb-1">
                  <Building2 size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">Program / course of study</p>
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-1">
                  Let members pick their program at registration, from a list you manage below. A member can still type in a program that isn&apos;t on the list.
                </p>
                <Toggle
                  checked={!!institution?.programOfStudyEnabled}
                  onChange={(checked) => programsMutation.mutate({ enabled: checked, list: programs ?? [] })}
                  label="Collect program of study at registration"
                  description="Off by default. Turning this on shows a program dropdown on the Member Portal's registration form."
                />

                <div className="mt-4 space-y-2.5">
                  <div className="flex items-center gap-2">
                    <Label className="inline-flex items-center gap-1.5">Programs<InfoTip text="The options members choose from when they register." /></Label>
                    {programsDirty && (
                      <Badge variant="outline" className="text-[12px] font-medium text-amber-600 border-amber-300 bg-amber-50">
                        Unsaved changes
                      </Badge>
                    )}
                  </div>
                  <div className="flex gap-2">
                    <Input
                      value={newProgram}
                      onChange={(e) => setNewProgram(e.target.value)}
                      onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); addProgram(); } }}
                      placeholder="e.g. BSc Mining Engineering"
                      maxLength={200}
                    />
                    <Button type="button" variant="outline" onClick={addProgram} disabled={!newProgram.trim()}>
                      <Plus size={14} className="mr-1.5" /> Add
                    </Button>
                  </div>

                  {(programs ?? []).length === 0 ? (
                    <p className="text-[12.5px] text-muted-foreground py-2">Programs are the courses your members studied. Add them so members can pick theirs when they register.</p>
                  ) : (() => {
                    // Keep each row's place in the full list, so editing or removing one while filtered changes the right program.
                    const all = (programs ?? []).map((program, index) => ({ program, index }));
                    const needle = programSearch.trim().toLowerCase();
                    const matches = needle ? all.filter((r) => r.program.toLowerCase().includes(needle)) : all;
                    const pages = Math.max(1, Math.ceil(matches.length / PROGRAMS_PER_PAGE));
                    const page = Math.min(programPage, pages);
                    const rows = matches.slice((page - 1) * PROGRAMS_PER_PAGE, page * PROGRAMS_PER_PAGE);
                    return (
                      <>
                        {all.length > PROGRAMS_PER_PAGE && (
                          <Input
                            value={programSearch}
                            onChange={(e) => { setProgramSearch(e.target.value); setProgramPage(1); }}
                            placeholder={`Search ${all.length} programs`}
                            aria-label="Search programs"
                            className="h-9"
                          />
                        )}
                        {rows.length === 0 ? (
                          <p className="py-2 text-[12.5px] text-muted-foreground">No program matches that.</p>
                        ) : (
                          <ul className="space-y-1.5">
                            {rows.map(({ program, index }) => (
                              <li key={index} className="flex items-center gap-2">
                                <Input
                                  value={program}
                                  onChange={(e) => setPrograms((p) => p!.map((it, idx) => (idx === index ? e.target.value : it)))}
                                  className="h-9"
                                  maxLength={200}
                                />
                                <button
                                  type="button"
                                  onClick={() => setPrograms((p) => p!.filter((_, idx) => idx !== index))}
                                  className="text-destructive hover:opacity-70 shrink-0"
                                  aria-label={`Remove ${program}`}
                                >
                                  <Trash2 size={15} />
                                </button>
                              </li>
                            ))}
                          </ul>
                        )}
                        {matches.length > PROGRAMS_PER_PAGE && (
                          <div className="flex items-center justify-between gap-3 pt-1 text-[12.5px] text-muted-foreground">
                            <span>
                              {(page - 1) * PROGRAMS_PER_PAGE + 1}-{Math.min(page * PROGRAMS_PER_PAGE, matches.length)} of {matches.length}{needle ? " matching" : ""}
                            </span>
                            <div className="flex gap-2">
                              <Button type="button" size="sm" variant="outline" disabled={page <= 1} onClick={() => setProgramPage(page - 1)}>Previous</Button>
                              <Button type="button" size="sm" variant="outline" disabled={page >= pages} onClick={() => setProgramPage(page + 1)}>Next</Button>
                            </div>
                          </div>
                        )}
                      </>
                    );
                  })()}

                  <div className="pt-1 flex items-center gap-3">
                    <Button
                      size="sm"
                      onClick={saveProgramsList}
                      disabled={programsMutation.isPending || !programsDirty}
                    >
                      {programsMutation.isPending ? "Saving…" : "Save programs"}
                    </Button>
                    {!programsDirty && (programs ?? []).length > 0 && (
                      <span className="text-[12px] text-muted-foreground">All changes saved</span>
                    )}
                  </div>
                </div>
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="p-6">
                <div className="flex items-center gap-2 mb-1">
                  <Globe size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">Social links</p>
                  {socialLinksDirty && (
                    <Badge variant="outline" className="text-[12px] font-medium text-amber-600 border-amber-300 bg-amber-50">
                      Unsaved changes
                    </Badge>
                  )}
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-1">
                  Shown as icon links in your Member Portal's footer. Leave a field blank to hide that icon.
                </p>

                <div className="mt-4 grid sm:grid-cols-2 gap-3">
                  {SOCIAL_PLATFORMS.map((p) => (
                    <div key={p.key} className="space-y-1.5">
                      <Label className="flex items-center gap-1.5"><p.icon size={13} /> {p.label}</Label>
                      <Input
                        value={socialLinks?.[p.key] ?? ""}
                        onChange={(e) => setSocialLinks((s) => ({ ...(s ?? {}), [p.key]: e.target.value }))}
                        placeholder={p.placeholder}
                      />
                    </div>
                  ))}
                </div>

                <div className="pt-4 flex items-center gap-3">
                  <Button
                    size="sm"
                    onClick={saveSocialLinks}
                    disabled={socialLinksMutation.isPending || !socialLinksDirty}
                  >
                    {socialLinksMutation.isPending ? "Saving…" : "Save social links"}
                  </Button>
                  {!socialLinksDirty && (
                    <span className="text-[12px] text-muted-foreground">All changes saved</span>
                  )}
                </div>
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="p-6">
                <div className="flex items-center gap-2 mb-1">
                  <Megaphone size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">Re-engagement &amp; giving</p>
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-1 mb-1">
                  Turn these on or off for your members. No platform involvement needed.
                </p>
                <Toggle
                  checked={!institution?.disabledFeatures?.includes("Digest")}
                  onChange={(checked) => patchFeatures({ digestEnabled: checked })}
                  label="Re-engagement digest"
                  tip="A periodic email that brings inactive members back."
                  description="A scheduled roundup — new jobs, an upcoming event, a spotlight, a campaign deadline — emailed straight to members' inboxes."
                />
                <Toggle
                  checked={!institution?.disabledFeatures?.includes("RecurringGiving")}
                  onChange={(checked) => patchFeatures({ recurringGivingEnabled: checked })}
                  label="Recurring giving"
                  tip="Members can choose to be charged automatically each month."
                  description="Adds a 'give monthly' option on the payment screen in the Member Portal, charged automatically each month."
                />
                <Toggle
                  checked={!!institution?.promptMembershipActivationAtSignup}
                  onChange={(checked) => patchFeatures({ promptMembershipActivationAtSignup: checked })}
                  label="Prompt membership activation at signup"
                  tip="Ask new members to pay dues on the signup success screen."
                  description="Show new members a payment ask (or a 'nothing due yet' notice) right on the registration success screen, before they're even approved. Off by default."
                />
                <Toggle
                  checked={!institution?.disabledFeatures?.includes("BirthdaySpotlight")}
                  onChange={(checked) => patchFeatures({ birthdaySpotlightEnabled: checked })}
                  label="Birthday spotlight"
                  description="Members who add their date of birth get an automatic entry on the Member Portal's Spotlights page on their birthday. Several birthdays on the same day are combined into one entry."
                />
                <Toggle
                  checked={!institution?.disabledFeatures?.includes("Introductions")}
                  onChange={(checked) => patchFeatures({ introductionsEnabled: checked })}
                  label="Introductions and private chat"
                  tip="Members ask each other for an introduction; the other member can accept or decline."
                  description="A member sends a short note asking to be introduced. If the other member accepts, the two can chat privately. Messages and notes are stored encrypted. Members can opt out, block and report. You see counts only, never notes or messages; a member can choose to report a conversation to you."
                />
                {!institution?.disabledFeatures?.includes("Introductions") && introCounts && (
                  <p className="-mt-1 mb-1 text-[12.5px] text-muted-foreground">
                    Last 30 days: {introCounts.requestsLast30Days} {introCounts.requestsLast30Days === 1 ? "request" : "requests"}, {introCounts.acceptedLast30Days} accepted, {introCounts.activeConversations} active {introCounts.activeConversations === 1 ? "conversation" : "conversations"}
                    {introCounts.openReports > 0 && <> · <a href="/flagged-content" className="font-semibold text-foreground underline underline-offset-4">{introCounts.openReports} reported {introCounts.openReports === 1 ? "conversation" : "conversations"} to review</a></>}
                  </p>
                )}
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && (
            <Card className="border-border/40 lg:col-span-2">
              <CardContent className="p-6">
                <div className="flex items-center gap-2 mb-1">
                  <Bell size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">Notifications &amp; costs</p>
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-1 mb-1">
                  Every notification still appears in-app for free. Email and SMS are optional add-ons on top of that, and SMS costs real money per message. Neither switch ever touches account emails (verification codes, password resets), those always go through.
                </p>
                <Toggle
                  checked={institution?.emailNotificationsEnabled ?? true}
                  onChange={(checked) => patchFeatures({ emailNotificationsEnabled: checked })}
                  label="Email notifications"
                  description="The re-engagement digest and referral invitations. Turning this off doesn't touch verification, password-reset, or invite emails."
                />
                <Toggle
                  checked={institution?.smsNotificationsEnabled ?? true}
                  onChange={(checked) => patchFeatures({ smsNotificationsEnabled: checked })}
                  label="SMS notifications"
                  tip="Texts are billed per message. Members still opt in themselves."
                  description="Per-member text alerts and admin broadcasts sent by SMS. Billed per message. Members can still opt into SMS individually, this is the institution-wide switch on top."
                />
              </CardContent>
            </Card>
          )}

          {!isScopedAdmin && <PayoutSetupCard institution={institution} />}
        </div>
      )}

      {tab === "Landing content" && isScopedAdmin && (
        <Card className="border-border/40">
          <CardContent className="p-6">
            <div className="flex items-center gap-2 mb-1">
              <Globe size={16} className="text-primary" />
              <p className="font-semibold text-[15px]">Landing content</p>
            </div>
            <p className="text-muted-foreground mt-2">Only Admin and SuperAdmin users can manage landing page content.</p>
          </CardContent>
        </Card>
      )}

      {tab === "Landing content" && !isScopedAdmin && (!stories || !banner) && (
        <div className="space-y-4">
          <Card className="border-border/40"><CardContent className="p-6"><CardSkeleton /></CardContent></Card>
          <Card className="border-border/40"><CardContent className="p-6"><CardSkeleton /></CardContent></Card>
        </div>
      )}

      {tab === "Landing content" && !isScopedAdmin && stories && banner && (
        <div className="space-y-4">
          <Card className="border-border/40">
            <CardContent className="p-6 space-y-4">
              <div className="flex items-center gap-2 mb-1">
                <Globe size={16} className="text-primary" />
                <p className="font-semibold text-[15px]">Hero photo</p>
              </div>
              <p className="text-[12.5px] text-muted-foreground -mt-2">The photo(s) and headline at the top of your Member Portal landing page. Add more than one to show a carousel. Without a photo, the page uses your brand colour.</p>
              <div className="border-l-2 border-primary/40 pl-3 text-[12.5px] leading-relaxed text-muted-foreground">
                <p className="font-semibold text-foreground">What makes a good hero photo</p>
                <p>A real photo of your own community: a reunion, an event, your venue or a meeting. Wide (landscape), at least 1600 pixels across, with the people or subject away from the bottom third, where the headline sits. Avoid stock photos and heavily filtered images. Visitors decide in a second whether this looks like a living community.</p>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-1.5">
                  <Label>Photos</Label>
                  <MultiImageUpload
                    files={heroImageFiles}
                    existingUrls={heroExistingImageUrls ?? []}
                    onAddFile={(f) => setHeroImageFiles((prev) => [...prev, f])}
                    onRemoveFile={(i) => setHeroImageFiles((prev) => prev.filter((_, idx) => idx !== i))}
                    onRemoveExisting={(i) => setHeroExistingImageUrls((prev) => (prev ?? []).filter((_, idx) => idx !== i))}
                    label="Upload hero photos"
                  />
                </div>
                <div className="space-y-1.5">
                  <Label>Headline</Label>
                  <Textarea
                    rows={3}
                    value={heroHeadline ?? ""}
                    onChange={(e) => setHeroHeadline(e.target.value)}
                    placeholder="One community. Every member, in one place."
                  />
                </div>
              </div>
            </CardContent>
          </Card>

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
            <Card className="border-border/40">
              <CardContent className="p-6 space-y-4">
                <div className="flex items-center gap-2 mb-1">
                  <Megaphone size={16} className="text-primary" />
                  <p className="font-semibold text-[15px]">News banner</p>
                </div>
                <p className="text-[12.5px] text-muted-foreground -mt-2">The dismissible strip at the top of your Member Portal landing page.</p>
                <div className="flex items-center justify-between pt-1">
                  <p className="text-[13px] font-semibold">Show banner</p>
                  <button
                    type="button"
                    role="switch"
                    aria-checked={banner.enabled}
                    onClick={() => setBanner((b) => ({ ...b!, enabled: !b!.enabled }))}
                    className={cn("relative inline-flex h-6 w-11 shrink-0 rounded-full border-2 border-transparent transition-colors", banner.enabled ? "bg-primary" : "bg-muted")}
                  >
                    <span className={cn("pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow-lg transition-transform", banner.enabled ? "translate-x-5" : "translate-x-0")} />
                  </button>
                </div>
                <div className="space-y-1.5">
                  <Label>Banner text</Label>
                  <Textarea rows={2} value={banner.text} onChange={(e) => setBanner((b) => ({ ...b!, text: e.target.value }))} placeholder="A new Vice Chancellor has been appointed, effective this year." />
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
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

            <Card className="border-border/40">
              <div className="px-6 pt-5 pb-1 flex items-center justify-between">
                <div>
                  <p className="font-semibold text-[15px]">Stories</p>
                  <p className="text-[12.5px] text-muted-foreground mt-0.5">The &quot;why members join&quot; cards on your landing page. Leave empty for generic default copy.</p>
                </div>
                <Button variant="outline" size="sm" onClick={() => { setStories((s) => [...(s ?? []), { ...EMPTY_STORY }]); setStoryFiles((f) => [...f, null]); }}>
                  <Plus size={14} className="mr-1.5" /> Add story
                </Button>
              </div>
              <CardContent className="p-6 space-y-5">
                {stories.length === 0 && (
                  <p className="text-[13px] text-muted-foreground">No custom stories: your landing page falls back to built-in default copy.</p>
                )}
                {stories.map((story, i) => (
                  <div key={i} className="space-y-3 pb-5 border-b border-border/40 last:border-0 last:pb-0">
                    <div className="flex items-center justify-between">
                      <p className="text-[12px] font-bold text-muted-foreground uppercase tracking-wide">Story {i + 1}</p>
                      <button type="button" onClick={() => { setStories((s) => s!.filter((_, idx) => idx !== i)); setStoryFiles((f) => f.filter((_, idx) => idx !== i)); }} className="text-destructive hover:opacity-70">
                        <Trash2 size={14} />
                      </button>
                    </div>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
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
                    <LinkOrUpload
                      label="Image"
                      url={story.imageUrl ?? ""}
                      onUrlChange={(v) => setStories((s) => s!.map((it, idx) => (idx === i ? { ...it, imageUrl: v } : it)))}
                      file={storyFiles[i] ?? null}
                      onFileChange={(f) => setStoryFiles((files) => { const next = [...files]; next[i] = f; return next; })}
                    />
                  </div>
                ))}
              </CardContent>
            </Card>
          </div>

          <FormError message={contentError} />
          <Button onClick={() => contentMutation.mutate()} disabled={contentMutation.isPending}>
            {contentMutation.isPending ? "Saving…" : "Save content"}
          </Button>

          <PublicDetailsPanel initial={institution?.publicProfile} />
        </div>
      )}

      {tab === "Domain" && institutionLoading ? (
        <Card className="border-border/40 max-w-2xl"><CardContent className="p-6"><CardSkeleton /></CardContent></Card>
      ) : tab === "Domain" && (
        <Card className="border-border/40 max-w-2xl">
          <CardContent className="p-6">
            <div className="flex items-center gap-2 mb-1">
              <Globe size={16} className="text-primary" />
              <p className="font-semibold text-[15px]">Domain</p>
            </div>
            <p className="text-[12.5px] text-muted-foreground mb-4">Where staff and members reach this workspace.</p>

            <div className="flex items-center justify-between border-t border-border py-3">
              <div>
                <p className="font-mono text-[13px] font-semibold">{tenantHost ?? "Loading…"}</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Institution staff portal &middot; this page &middot; always active, cannot be removed</p>
              </div>
              <Badge variant="success">Live</Badge>
            </div>

            <div className="flex items-center justify-between border-t border-border py-3 gap-3">
              <div className="min-w-0">
                <p className="font-mono text-[13px] font-semibold truncate">
                  {institution?.memberPortalUrl?.replace(/^https?:\/\//, "") ?? "Not configured"}
                </p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Member portal &middot; share this with your community</p>
              </div>
              <div className="flex items-center gap-2 shrink-0">
                {institution?.memberPortalUrl && (
                  <Button
                    variant="outline"
                    size="sm"
                    onClick={async () => {
                      await navigator.clipboard.writeText(institution.memberPortalUrl!);
                      toast.success("Member portal link copied");
                    }}
                  >
                    <Copy size={14} className="mr-1.5" />
                    Copy link
                  </Button>
                )}
                <Badge variant={institution?.memberPortalUrl ? "success" : "warning"}>
                  {institution?.memberPortalUrl ? "Live" : "Not configured"}
                </Badge>
              </div>
            </div>

          </CardContent>
        </Card>
      )}

      {tab === "Notifications" && notifPrefsLoading ? (
        <Card className="border-border/40 max-w-2xl"><CardContent className="p-6"><CardSkeleton /></CardContent></Card>
      ) : tab === "Notifications" && (
        <Card className="border-border/40 max-w-2xl">
          <CardContent className="p-6">
            <div className="flex items-center gap-2 mb-1">
              <Bell size={16} className="text-primary" />
              <p className="font-semibold text-[15px]">Notifications</p>
              {notifMutation.isPending && (
                <span className="ml-auto flex items-center gap-1 text-[12px] text-muted-foreground font-medium">
                  <Loader2 size={13} className="animate-spin" /> Saving…
                </span>
              )}
              {!notifMutation.isPending && notifSaved && (
                <span className="ml-auto flex items-center gap-1 text-[12px] text-success font-bold animate-in fade-in duration-300">
                  <CheckCircle2 size={13} /> Saved
                </span>
              )}
            </div>
            <p className="text-[12.5px] text-muted-foreground mb-2">Choose what platform events trigger alerts.</p>
            <div className={cn("divide-y divide-border/40", notifMutation.isPending && "opacity-60 pointer-events-none")}>
              <Toggle
                checked={notifPrefs.newMemberRegistrations}
                onChange={(v) => saveNotifPrefs({ ...notifPrefs, newMemberRegistrations: v })}
                label="New Registrations"
                description="Get notified when a new member registers on the platform"
              />
              <Toggle
                checked={notifPrefs.pendingApprovals}
                onChange={(v) => saveNotifPrefs({ ...notifPrefs, pendingApprovals: v })}
                label="Pending Approvals"
                description="Daily summary of members awaiting approval"
              />
              <Toggle
                checked={notifPrefs.newContributions}
                onChange={(v) => saveNotifPrefs({ ...notifPrefs, newContributions: v })}
                label="New Contributions"
                description="Notify when a contribution is confirmed"
              />
              <Toggle
                checked={notifPrefs.systemAlerts}
                onChange={(v) => saveNotifPrefs({ ...notifPrefs, systemAlerts: v })}
                label="System Alerts"
                description="Critical platform alerts and errors"
              />
              {pushNotifications.isSupported && (
                <Toggle
                  checked={pushNotifications.isSubscribed}
                  disabled={pushNotifications.isBusy || pushNotifications.permission === "denied"}
                  onChange={(v) => {
                    const action = v ? pushNotifications.subscribe() : pushNotifications.unsubscribe();
                    action.catch(() => toast.error("Couldn't update push notification settings"));
                  }}
                  label="Push Notifications"
                  description={
                    pushNotifications.permission === "denied"
                      ? "Notifications are blocked for this site in your browser settings"
                      : "Get browser notifications for the alerts above on this device"
                  }
                />
              )}
            </div>
          </CardContent>
        </Card>
      )}

      {tab === "Security" && (
        <div className="grid grid-cols-1 lg:grid-cols-[1fr_.8fr] gap-4">
          <Card className="border-border/40">
            <CardContent className="p-6">
              <div className="flex items-center gap-2 mb-4">
                <Lock size={16} className="text-primary" />
                <p className="font-semibold text-[15px]">Security</p>
              </div>
              <form onSubmit={handlePwSubmit} className="space-y-4 max-w-sm">
                <div className="space-y-1.5">
                  <Label htmlFor="currentPw" className="text-[13px] font-semibold">Current Password</Label>
                  <div className="relative">
                    <Input
                      id="currentPw"
                      type={showPw ? "text" : "password"}
                      autoComplete="current-password"
                      placeholder="••••••••"
                      value={pwForm.currentPassword}
                      onChange={(e) => setPwForm((f) => ({ ...f, currentPassword: e.target.value }))}
                      className="h-11 pr-11"
                      required
                    />
                    <button type="button" onClick={() => setShowPw(!showPw)}
                      className="absolute right-0 top-0 h-full w-11 flex items-center justify-center text-muted-foreground hover:text-foreground">
                      {showPw ? <EyeOff size={16} /> : <Eye size={16} />}
                    </button>
                  </div>
                </div>

                <div className="space-y-1.5">
                  <Label htmlFor="newPw" className="text-[13px] font-semibold">New Password</Label>
                  <Input
                    id="newPw"
                    type={showPw ? "text" : "password"}
                    placeholder="Min. 8 characters"
                    value={pwForm.newPassword}
                    onChange={(e) => setPwForm((f) => ({ ...f, newPassword: e.target.value }))}
                    className="h-11"
                    required
                    minLength={8}
                  />
                </div>

                <div className="space-y-1.5">
                  <Label htmlFor="confirmPw" className="text-[13px] font-semibold">Confirm New Password</Label>
                  <Input
                    id="confirmPw"
                    type={showPw ? "text" : "password"}
                    placeholder="Repeat new password"
                    value={pwForm.confirm}
                    onChange={(e) => setPwForm((f) => ({ ...f, confirm: e.target.value }))}
                    className={cn("h-11", pwForm.confirm && pwForm.confirm !== pwForm.newPassword && "border-destructive")}
                    required
                  />
                  {pwForm.confirm && pwForm.confirm !== pwForm.newPassword && (
                    <p className="text-[12px] text-destructive flex items-center gap-1 animate-in fade-in">
                      <AlertCircle size={12} /> Passwords do not match
                    </p>
                  )}
                </div>

                <Button
                  type="submit"
                  size="sm"
                  className="h-10"
                  disabled={pwMut.isPending || !pwForm.currentPassword || !pwForm.newPassword || !pwForm.confirm}
                >
                  {pwMut.isPending ? <Loader2 size={14} className="animate-spin mr-2" /> : null}
                  Update Password
                </Button>
              </form>
            </CardContent>
          </Card>

          <Card className="border-border/40 h-fit">
            <CardContent className="p-5 flex items-center gap-4">
              <Avatar size="lg" className="ring-2 ring-primary/20">
                <AvatarFallback name={fullName} className="text-[16px]">{getInitials(fullName)}</AvatarFallback>
              </Avatar>
              <div className="min-w-0">
                <p className="text-[15px] font-bold truncate">{fullName}</p>
                <p className="text-[12.5px] text-muted-foreground truncate">{profile?.email ?? user?.email ?? "—"}</p>
                <div className="flex items-center gap-2 mt-2">
                  <Badge variant="info" className="text-[12px]">{roleLabel}</Badge>
                  <Badge variant="secondary" className="text-[12px]">
                    <Shield size={10} className="mr-1" />
                    Institution Portal
                  </Badge>
                </div>
              </div>
            </CardContent>
          </Card>

          {/* Account-ending action — the one card here that shouldn't blend in
              with routine preference cards, so it gets its own tint. */}
          <Card className="h-fit" style={{ borderColor: "color-mix(in oklch, var(--destructive) 30%, transparent)", background: "color-mix(in oklch, var(--destructive) 4%, var(--card))" }}>
            <CardContent className="p-5 flex items-center justify-between gap-4">
              <div>
                <p className="text-[14px] font-semibold">Log out</p>
                <p className="text-[12.5px] text-muted-foreground mt-0.5">Sign out of your staff account on this device.</p>
              </div>
              <Button variant="outline" size="sm" className="shrink-0 text-destructive border-destructive/40 hover:bg-destructive/10 hover:text-destructive active:scale-[0.97]" onClick={logout}>
                Log out
              </Button>
            </CardContent>
          </Card>
        </div>
      )}
    </div>
  );
}
