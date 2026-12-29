import { institutionClient } from "./api-client";
import { saveBlob, type ReportCenterApi, type ReportDefinitionItem, type ReportJobItem } from "@alumni/ui";
import type {
  AfterDeadlineRule,
  ApiResponse,
  PagedResult,
  Member,
  Campaign,
  CampaignPublicPage,
  Contribution,
  PaystackDisbursementSummary,
  ReportSummary,
  Job,
  AlumniEvent,
  EventRegistration,
  EventUpdate,
  EventUpdateBlockType,
  NewsPost,
  ForumCategory,
  ForumThread,
  MentorProfile,
  MentorshipRequest,
  Resource,
  InstitutionStaffUser,
  CreateInstitutionStaffRequest,
  UpdateInstitutionStaffRequest,
  Spotlight,
  NotificationItem,
  StoreProduct,
  StoreOrder,
  StoreProductTemplate,
  StoreTemplateKind,
  VariantOptionSet,
  StoreDetailItem,
  ServiceType,
  ServiceRequest,
  ServiceFieldDefinition,
} from "@/types";

/**
 * Human-facing label for a contribution's payment method. The backend still
 * stores/returns the literal processor name (e.g. "Paystack") since that's
 * how the payment was actually routed, but end users shouldn't see the
 * processor's brand — just that it was an online payment.
 */
export function paymentMethodLabel(method: string): string {
  switch (method) {
    case "Paystack":
      return "Online payment";
    case "MobileMoney":
      return "Mobile Money";
    case "BankTransfer":
      return "Bank Transfer";
    case "Manual":
      return "Manual";
    default:
      return method;
  }
}

function toFormData(data: object): FormData {
  const fd = new FormData();
  for (const [key, value] of Object.entries(data)) {
    if (value === undefined || value === null) continue;
    if (value instanceof File) {
      fd.append(key, value);
    } else if (Array.isArray(value)) {
      value.forEach((item: unknown) => {
        if (item instanceof File) fd.append(key, item);
        else fd.append(key, String(item));
      });
    } else {
      fd.append(key, String(value));
    }
  }
  return fd;
}

// ─── Auth / Profile ───────────────────────────────────────────────────────────

export interface StaffProfileResponse {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  role: string;
  yearGroups?: number[];
  communityIds?: string[];
}

export async function getStaffProfile(): Promise<StaffProfileResponse> {
  const res = await institutionClient.get<ApiResponse<StaffProfileResponse>>("/auth/me");
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Admin profile response missing data");
  }
  return profile;
}

export async function changeStaffPassword(body: { currentPassword: string; newPassword: string }) {
  const res = await institutionClient.put("/auth/changepassword", body);
  return res.data;
}

// ─── Institution profile / branding (mostly read-only — platform staff manage this) ─

export interface LandingPageStory {
  icon: string;
  eyebrow: string;
  scenario: string;
  description: string;
  imageUrl?: string | null;
}

export interface NewsBanner {
  enabled: boolean;
  text: string;
  linkText?: string | null;
  linkUrl?: string | null;
}

export const STORY_ICON_OPTIONS = [
  "Briefcase", "Users", "CreditCard", "BookOpen", "Globe", "Heart", "Trophy",
  "Bell", "GraduationCap", "Shield", "MapPin", "Zap", "Star", "Award",
] as const;

export interface PublicLeader { name: string; role: string; photoUrl?: string | null; email?: string | null; phone?: string | null }
export interface PublicProfile { contactEmail?: string | null; contactPhone?: string | null; address?: string | null; leaders: PublicLeader[] }

export interface InstitutionProfileResponse {
  id: string;
  name: string;
  slug: string;
  customDomain?: string | null;
  portalName: string;
  tagline?: string | null;
  contactEmail: string;
  supportEmail?: string | null;
  logoUrl?: string | null;
  iconUrl?: string | null;
  primaryColorHex: string;
  secondaryColorHex?: string | null;
  institutionPortalTitle?: string | null;
  institutionAuthHeadline?: string | null;
  institutionAuthSubtext?: string | null;
  memberPortalTitle?: string | null;
  memberAuthHeadline?: string | null;
  memberAuthSubtext?: string | null;
  requireStudentId: boolean;
  collectMemberId?: boolean;
  registrationFields?: RegistrationField[];
  /** Off by default. When on, registration shows a program-of-study dropdown built from programsOfStudy, with a "not listed" custom text fallback. */
  programOfStudyEnabled: boolean;
  programsOfStudy: string[];
  /** Social media profile URLs shown as icon links in the Member Portal's footer, keyed by platform slug (facebook, twitter, instagram, linkedin, youtube, tiktok). Missing/empty key = that icon doesn't show. */
  socialLinks: Record<string, string>;
  /** "DuesRequired" (default) — active only once dues are paid. "ApprovedOnly" — any approved member is active regardless of dues. */
  memberActivePolicy: "DuesRequired" | "ApprovedOnly";
  /** Off by default — a self-registered member lands in "Pending" and an admin must approve them. On: they're created "Active" immediately, no approval step. */
  autoApproveMembers: boolean;
  /** Off by default. When on, people can find this institution by name in the mobile app and ask to join. */
  listedInApp?: boolean;
  /** Platform-controlled feature gates, plus the two self-service ones below (see updateSelfServiceFeatures) — a key's presence here means that feature is OFF. */
  disabledFeatures: string[];
  /** Whether a just-registered member sees an "Activate your membership" payment prompt on the registration success screen. Opt-in, defaults to false. */
  promptMembershipActivationAtSignup: boolean;
  /** Whether this institution sends outbound notification email (digest, referral invites). Never affects auth/signup email (OTP, verification, password reset), which always sends. Defaults to true. */
  emailNotificationsEnabled: boolean;
  /** Whether this institution sends outbound SMS (member alerts, broadcasts). A real per-message cost via Arkesel. Defaults to true. */
  smsNotificationsEnabled: boolean;
  landingPageStories: LandingPageStory[];
  newsBanner: NewsBanner | null;
  /** Overrides the Member Portal landing page's hero photo(s), shown as a carousel — falls back to generic stock art when empty. */
  heroImageUrls: string[];
  /** Overrides the short headline overlaid on the hero photo. */
  heroHeadline?: string | null;
  /** Shareable Member Portal URL for this institution — null if the backend has no MemberPortalBaseDomain configured. */
  memberPortalUrl?: string | null;
  /** Contact details and leaders shown on the public landing page. Null until set. */
  publicProfile?: PublicProfile | null;
  /** None (never submitted) — Pending (awaiting platform review) — Approved (settlement fields below are live) — Rejected. */
  payoutStatus: "None" | "Pending" | "Approved" | "Rejected";
  settlementBankName?: string | null;
  settlementAccountNumber?: string | null;
  settlementAccountName?: string | null;
  /** "Alumni" (default) — year-based cohorts via Batches. "Community" — no graduation years; members organize via Communities instead. */
  organizationType: "Alumni" | "Community";
  /** What this community calls a year group (for example "Class" or "Set"). Null falls back to "Cohort". */
  cohortLabel?: string | null;
  /** Plural form of cohortLabel (for example "Classes"). Null falls back to "Cohorts". */
  cohortLabelPlural?: string | null;
  /** Whether graduation years are used at all. Off for clubs, congregations and the like. */
  graduationYearMode?: GraduationYearMode;
}

export type GraduationYearMode = "Off" | "Optional" | "Required";

export interface InstitutionActivationCriterion {
  key: "branding" | "payouts" | "members" | "payments" | "staff";
  label: string;
  met: boolean;
  detail: string;
}

/** This institution's progress against the platform's activation criteria (same rules the platform tracks). */
export interface InstitutionActivation {
  criteria: InstitutionActivationCriterion[];
  nextStepKey?: string | null;
  nextStep?: string | null;
  activatedAt?: string | null;
  daysLive: number;
  minMembers: number;
}

export async function getInstitutionActivation(): Promise<InstitutionActivation> {
  const res = await institutionClient.get<ApiResponse<InstitutionActivation>>("/institution/me/activation");
  return res.data.data!;
}

export async function getInstitutionProfile(): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.get<ApiResponse<InstitutionProfileResponse>>("/institution/me");
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** The one piece of content institution admins can edit themselves — everything else is platform-staff-only. */
export async function updateLandingContent(
  landingPageStories: LandingPageStory[],
  newsBanner: NewsBanner | null,
  heroImageUrls: string[],
  heroHeadline?: string | null,
): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/landing-content", { landingPageStories, newsBanner, heroImageUrls, heroHeadline });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** The contact details and leaders shown on the public landing page. SuperAdmin only. Only what is typed here is ever shown. */
export async function updatePublicProfile(profile: PublicProfile): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/public-profile", profile);
  return res.data.data!;
}

/** This institution's own branding: display name, tagline, support email, colors, logo/icon, and both portals' auth copy. SuperAdmin only, takes effect immediately. */
export async function updateInstitutionBranding(branding: {
  portalName: string;
  tagline?: string | null;
  supportEmail?: string | null;
  logoUrl?: string | null;
  iconUrl?: string | null;
  primaryColorHex: string;
  secondaryColorHex?: string | null;
  institutionPortalTitle?: string | null;
  institutionAuthHeadline?: string | null;
  institutionAuthSubtext?: string | null;
  memberPortalTitle?: string | null;
  memberAuthHeadline?: string | null;
  memberAuthSubtext?: string | null;
}): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/branding", branding);
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** How "active member" status is determined, and whether a student ID is required at registration — this institution's own operational choices. */
export async function updateMemberActivePolicy(memberActivePolicy: "DuesRequired" | "ApprovedOnly", requireStudentId: boolean, collectMemberId?: boolean): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/member-policy", { memberActivePolicy, requireStudentId, collectMemberId });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** Whether self-registered members are approved automatically instead of waiting for an admin — this institution's own operational choice. */
export async function updateListedInApp(listedInApp: boolean): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/listed-in-app", { listedInApp });
  return res.data.data!;
}

export async function updateAutoApproveMembers(autoApproveMembers: boolean): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/auto-approve-members", { autoApproveMembers });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** Program/Course of Study collection at registration — off by default. programsOfStudy is this institution's own dropdown list; members can still type a custom value when their program isn't listed. */
export async function updateProgramOfStudy(programOfStudyEnabled: boolean, programsOfStudy: string[]): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/program-of-study", { programOfStudyEnabled, programsOfStudy });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** Alumni-vs-Community organization type + Alumni-only cohort label wording. A structural setting, SuperAdmin only. */
export async function updateOrganizationType(organizationType: "Alumni" | "Community", cohortLabel?: string | null, cohortLabelPlural?: string | null): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/organization-type", { organizationType, cohortLabel, cohortLabelPlural });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** How a community uses graduation years, and what it calls a year group. A structural setting, SuperAdmin only. */
export async function updateGraduationYears(graduationYearMode: GraduationYearMode, cohortLabel?: string | null, cohortLabelPlural?: string | null): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/organization-type", { graduationYearMode, cohortLabel, cohortLabelPlural });
  return res.data.data!;
}

export interface RegistrationField {
  id: string;
  label: string;
  type: "text" | "select";
  required: boolean;
  options: string[];
}

export async function updateMemberCustomFields(memberId: string, answers: Record<string, string>): Promise<void> {
  await institutionClient.put(`/members/${memberId}/custom-fields`, { answers });
}

/** Move a member to another year group (graduation year). 0 or empty clears it where the community treats the year as optional. */
export async function updateMemberYearGroup(memberId: string, graduationYear: number | null): Promise<void> {
  await institutionClient.put(`/members/${memberId}/year-group`, { graduationYear });
}

// ─── Automatic messages ──────────────────────────────────────────────────────

export interface AutomationSettings {
  duesReminders: boolean;
  duesReminderEveryDays: number;
  duesChaseAfterDays: number;
  eventReminders: boolean;
  pledgeReminders: boolean;
  reengageQuietMembers: boolean;
  quietDays: number;
}

export async function getAutomations(): Promise<AutomationSettings> {
  const res = await institutionClient.get<ApiResponse<AutomationSettings>>("/institution/me/automations");
  return res.data.data!;
}

export async function saveAutomations(body: AutomationSettings): Promise<AutomationSettings> {
  const res = await institutionClient.put<ApiResponse<AutomationSettings>>("/institution/me/automations", body);
  return res.data.data!;
}

// ─── Saved segments ──────────────────────────────────────────────────────────

export interface SegmentCriteria {
  status?: string | null;
  groupIds: string[];
  groupKinds: string[];
  graduationYearFrom?: number | null;
  graduationYearTo?: number | null;
  departmentId?: string | null;
  duesStatus?: "Paid" | "Unpaid" | null;
  answerContains?: string | null;
  dormantOnly: boolean;
  joinedWithinDays?: number | null;
}

export interface Segment { id: string; name: string; description?: string | null; criteria: SegmentCriteria; createdAt: string; }
export interface SegmentPreview { count: number; sample: { id: string; name: string; email: string }[]; }
export const emptySegmentCriteria = (): SegmentCriteria => ({ groupIds: [], groupKinds: [], dormantOnly: false, status: "Active" });

export async function getSegments(): Promise<Segment[]> {
  const res = await institutionClient.get<ApiResponse<Segment[]>>("/segments");
  return res.data.data ?? [];
}
export async function saveSegment(id: string | null, body: { name: string; description?: string; criteria: SegmentCriteria }): Promise<Segment> {
  const res = id
    ? await institutionClient.put<ApiResponse<Segment>>(`/segments/${id}`, body)
    : await institutionClient.post<ApiResponse<Segment>>("/segments", body);
  return res.data.data!;
}
export async function deleteSegment(id: string): Promise<void> {
  await institutionClient.delete(`/segments/${id}`);
}
export async function previewSegment(criteria: SegmentCriteria): Promise<SegmentPreview> {
  const res = await institutionClient.post<ApiResponse<SegmentPreview>>("/segments/preview", criteria);
  return res.data.data!;
}

export interface SampleContentStatus { present: boolean; newsPosts: number; events: number; }

export async function getSampleContent(): Promise<SampleContentStatus> {
  const res = await institutionClient.get<ApiResponse<SampleContentStatus>>("/institution/me/sample-content");
  return res.data.data!;
}

export async function addSampleContent(): Promise<SampleContentStatus> {
  const res = await institutionClient.post<ApiResponse<SampleContentStatus>>("/institution/me/sample-content");
  return res.data.data!;
}

export async function removeSampleContent(): Promise<SampleContentStatus> {
  const res = await institutionClient.delete<ApiResponse<SampleContentStatus>>("/institution/me/sample-content");
  return res.data.data!;
}

export async function updateRegistrationFields(fields: RegistrationField[]): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.put<ApiResponse<InstitutionProfileResponse>>("/institution/me/registration-fields", { fields });
  return res.data.data!;
}

export interface InstitutionTemplate {
  id: string;
  name: string;
  description: string;
  graduationYearMode: GraduationYearMode;
  cohortLabel?: string | null;
  cohortLabelPlural?: string | null;
}

/** The starting points on offer. They only pre-fill settings; nothing is locked. */
export async function getInstitutionTemplates(): Promise<InstitutionTemplate[]> {
  const res = await institutionClient.get<ApiResponse<InstitutionTemplate[]>>("/institution/templates");
  return res.data.data ?? [];
}

export async function applyInstitutionTemplate(templateId: string): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.post<ApiResponse<InstitutionProfileResponse>>("/institution/me/template", { templateId });
  return res.data.data!;
}

/** Social media links shown in the Member Portal's footer. Send the full set each edit — an empty/missing value for a platform clears its icon. */
export async function updateSocialLinks(socialLinks: Record<string, string>): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/social-links", { socialLinks });
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

export interface IntroductionCounts { requestsLast30Days: number; acceptedLast30Days: number; activeConversations: number; openReports: number }

/** How much members use introductions: counts only, never who or what was said. */
export async function getIntroductionCounts() {
  const res = await institutionClient.get<ApiResponse<IntroductionCounts>>("/introductions/counts");
  return res.data.data!;
}

/** The self-service toggles institution admins can flip themselves — the re-engagement digest, recurring (monthly) giving, the signup activation prompt, and outbound email/SMS notifications. Everything else in disabledFeatures is platform-staff-only. */
export async function updateSelfServiceFeatures(features: {
  digestEnabled: boolean;
  recurringGivingEnabled: boolean;
  promptMembershipActivationAtSignup: boolean;
  emailNotificationsEnabled: boolean;
  smsNotificationsEnabled: boolean;
  birthdaySpotlightEnabled: boolean;
  introductionsEnabled: boolean;
}): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.patch<ApiResponse<InstitutionProfileResponse>>("/institution/me/self-service-features", features);
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

/** Submit (or resubmit) this institution's own settlement details for platform review — SuperAdmin only, never takes effect immediately. Banks/account-resolve reuse the same Paystack proxy as batch payout setup (see getBatchPayoutBanks/resolveBatchPayoutAccount below). */
export async function submitInstitutionPayoutSetup(body: {
  settlementBankCode: string;
  settlementBankName: string;
  settlementAccountNumber: string;
  settlementAccountName: string;
}): Promise<InstitutionProfileResponse> {
  const res = await institutionClient.post<ApiResponse<InstitutionProfileResponse>>("/institution/me/payout-setup", body);
  const profile = res.data.data;
  if (!profile) {
    throw new Error("Institution profile response missing data");
  }
  return profile;
}

// ─── Batches (graduating-class year groups) ────────────────────────────────

export interface Batch {
  id: string;
  name: string;
  year: number;
  isActive: boolean;
  payoutStatus: "None" | "Pending" | "Approved" | "Rejected";
  useInstitutionAccount: boolean;
  settlementBankName?: string | null;
  settlementAccountNumber?: string | null;
  settlementAccountName?: string | null;
}

export async function getBatches(): Promise<Batch[]> {
  const res = await institutionClient.get<ApiResponse<Batch[]>>("/batches");
  return res.data.data ?? [];
}

export async function createBatch(body: { name: string; year: number }): Promise<Batch> {
  const res = await institutionClient.post<ApiResponse<Batch>>("/batches", body);
  return res.data.data!;
}

/** Adds a year group for every year from `fromYear` to `toYear` that does not have one yet; existing ones are left as they are. */
export async function createBatchRange(body: { fromYear: number; toYear: number; namePattern: string }): Promise<{ created: number; skippedYears: number[] }> {
  const res = await institutionClient.post<ApiResponse<{ created: number; skippedYears: number[] }>>("/batches/range", body);
  return res.data.data!;
}

export async function updateBatch(id: string, body: { name: string; year: number; isActive: boolean }): Promise<Batch> {
  const res = await institutionClient.put<ApiResponse<Batch>>(`/batches/${id}`, body);
  return res.data.data!;
}

export async function deleteBatch(id: string): Promise<void> {
  await institutionClient.delete(`/batches/${id}`);
}

export async function submitBatchPayoutSetup(id: string, body: {
  useInstitutionAccount: boolean;
  settlementBankCode?: string;
  settlementBankName?: string;
  settlementAccountNumber?: string;
  settlementAccountName?: string;
}): Promise<Batch> {
  const res = await institutionClient.post<ApiResponse<Batch>>(`/batches/${id}/payout-setup`, body);
  return res.data.data!;
}

export async function getBatchPayoutBanks(type: "ghipss" | "mobile_money"): Promise<{ name: string; code: string }[]> {
  const res = await institutionClient.get<ApiResponse<{ name: string; code: string }[]>>("/batches/payout-setup/banks", { params: { type } });
  return res.data.data ?? [];
}

export async function resolveBatchPayoutAccount(accountNumber: string, bankCode: string): Promise<{ accountNumber: string; accountName: string }> {
  const res = await institutionClient.get<ApiResponse<{ accountNumber: string; accountName: string }>>("/batches/payout-setup/resolve-account", {
    params: { accountNumber, bankCode },
  });
  return res.data.data!;
}

// ─── Communities ─────────────────────────────────────────────────────────────

export interface CommunityListItem {
  id: string;
  name: string;
  description?: string | null;
  coverImageUrl?: string | null;
  isActive: boolean;
  approvedCount: number;
  pendingCount: number;
  leaderCount: number;
  createdAt: string;
  /** What this group is called here (Chapter, Committee…). Null reads as a plain group. */
  kind?: string | null;
  /** Shown on the public landing page. */
  isPublic?: boolean;
  /** Members who joined this community through a leader's invitation. */
  joinedViaInvites?: number;
  joinedLast30Days?: number;
  /** Where this group's own payments settle: None until set up, then Pending → Approved/Rejected by the platform. */
  payoutStatus: "None" | "Pending" | "Approved" | "Rejected";
  useInstitutionAccount: boolean;
  settlementBankName?: string | null;
  settlementAccountNumber?: string | null;
  settlementAccountName?: string | null;
}

/** Where a fundraiser's money goes. enabled: the platform allows fundraisers their own accounts. Pending*: what waits for approval. */
export interface CampaignPayoutAccount {
  enabled: boolean;
  canSubmit: boolean;
  payoutStatus: "None" | "Pending" | "Approved" | "Rejected";
  settlementBankName?: string | null;
  settlementAccountNumber?: string | null;
  settlementAccountName?: string | null;
  pendingBankName?: string | null;
  pendingAccountNumber?: string | null;
  pendingAccountName?: string | null;
  decisionNote?: string | null;
  decidedAt?: string | null;
}

export async function getCampaignPayoutAccount(campaignId: string): Promise<CampaignPayoutAccount> {
  const res = await institutionClient.get<ApiResponse<CampaignPayoutAccount>>(`/campaigns/${campaignId}/payout-account`);
  return res.data.data!;
}

/** Send a fundraiser's own account for platform review. SuperAdmin only; never takes effect at once. */
export async function submitCampaignPayoutAccount(campaignId: string, body: {
  settlementBankCode: string; settlementBankName: string; settlementAccountNumber: string; settlementAccountName: string;
}): Promise<CampaignPayoutAccount> {
  const res = await institutionClient.post<ApiResponse<CampaignPayoutAccount>>(`/campaigns/${campaignId}/payout-account`, body);
  return res.data.data!;
}

/** Submit a group's own settlement details for platform review. Banks/account-resolve reuse the batch Paystack proxy. */
export async function submitCommunityPayoutSetup(id: string, body: {
  useInstitutionAccount: boolean;
  settlementBankCode?: string;
  settlementBankName?: string;
  settlementAccountNumber?: string;
  settlementAccountName?: string;
}): Promise<CommunityListItem> {
  const res = await institutionClient.post<ApiResponse<CommunityListItem>>(`/communities/${id}/payout-setup`, body);
  return res.data.data!;
}

export interface CommunityGrowthSummary {
  totalViaInvites: number;
  last30Days: number;
  bySource: { source: string; count: number }[];
  byCommunity: { communityId: string; name: string; joined: number; last30Days: number }[];
}

export async function getCommunityGrowth(): Promise<CommunityGrowthSummary> {
  const res = await institutionClient.get<ApiResponse<CommunityGrowthSummary>>("/communities/growth");
  return res.data.data!;
}

export interface CommunityMemberItem {
  membershipId: string;
  memberId: string;
  memberName: string;
  memberEmail: string;
  role: "Member" | "Leader";
  status: "Pending" | "Approved" | "Rejected";
  requestedAt: string;
}

export async function getCommunities(): Promise<CommunityListItem[]> {
  const res = await institutionClient.get<ApiResponse<CommunityListItem[]>>("/communities");
  return res.data.data ?? [];
}

export async function createCommunity(body: { name: string; kind?: string; description?: string; coverImageUrl?: string; isPublic?: boolean }): Promise<CommunityListItem> {
  const res = await institutionClient.post<ApiResponse<CommunityListItem>>("/communities", body);
  return res.data.data!;
}

export async function updateCommunity(id: string, body: { name: string; kind?: string; description?: string; coverImageUrl?: string; isActive: boolean; isPublic?: boolean; externalChannels?: { type: string; displayName: string; inviteUrl?: string }[] }): Promise<CommunityListItem> {
  const res = await institutionClient.put<ApiResponse<CommunityListItem>>(`/communities/${id}`, body);
  return res.data.data!;
}

export async function getCommunityMembers(id: string): Promise<CommunityMemberItem[]> {
  const res = await institutionClient.get<ApiResponse<CommunityMemberItem[]>>(`/communities/${id}/members`);
  return res.data.data ?? [];
}

/** Lets a person into a group (also reverses a decline). They are told. */
export async function approveCommunityRequest(id: string, memberId: string): Promise<void> {
  await institutionClient.put(`/communities/${id}/members/${memberId}/approve`);
}

/** Declines a request to join. The reason, if given, is shown to the member. */
export async function rejectCommunityRequest(id: string, memberId: string, reason?: string): Promise<void> {
  await institutionClient.put(`/communities/${id}/members/${memberId}/reject`, { reason: reason?.trim() || null });
}

/** Takes an approved member out of a group. They are told, and may ask to join again. */
export async function removeCommunityMember(id: string, memberId: string, reason?: string): Promise<void> {
  await institutionClient.delete(`/communities/${id}/members/${memberId}`, { params: { reason: reason?.trim() || undefined } });
}

export async function setCommunityMemberRole(id: string, memberId: string, role: "Member" | "Leader"): Promise<void> {
  await institutionClient.put(`/communities/${id}/members/${memberId}/role`, { role });
}

// ─── Members ─────────────────────────────────────────────────────────────────

export interface MemberListParams {
  page?: number;
  pageSize?: number;
  status?: string;
  search?: string;
  graduationYearFrom?: number;
  graduationYearTo?: number;
  jobTitleContains?: string;
  locationContains?: string;
  /** Members whose answer to any of the community's own questions contains this text. */
  answerContains?: string;
  /** A grouping key from getGroupDimensions: the roster comes back in group order, each member carrying `groupKey`. */
  groupBy?: string;
  /** With groupBy: only this group. MEMBER_GROUP_NONE is members who did not give it, MEMBER_GROUP_OTHER the folded tail. */
  groupValue?: string;
}

export const MEMBER_GROUP_NONE = "__none";
export const MEMBER_GROUP_OTHER = "__other";

/** Something members can be grouped by: a profile field, or one of the community's own questions (isCustom). */
export interface MemberDimension {
  key: string;
  label: string;
  kind: "year" | "choice" | "text";
  isCustom: boolean;
}

export interface MemberGroup {
  key: string;
  label: string;
  count: number;
}

export interface MemberGroups {
  dimension: string;
  label: string;
  kind: MemberDimension["kind"];
  total: number;
  groups: MemberGroup[];
}

export async function getGroupDimensions() {
  const res = await institutionClient.get<ApiResponse<MemberDimension[]>>("/members/groups/dimensions");
  return res.data.data ?? [];
}

/** One count per group, worked out by the database. Takes the same filters as getMembers. */
export async function getMemberGroups(params: MemberListParams & { groupBy: string }) {
  const res = await institutionClient.get<ApiResponse<MemberGroups>>("/members/groups", { params });
  return res.data.data!;
}

/** Every member matching the filters, read 200 at a time (the most the API returns per page). For exports. */
export async function getAllMembers(params: Omit<MemberListParams, "page" | "pageSize"> = {}, onProgress?: (loaded: number, total: number) => void) {
  const all: Member[] = [];
  for (let page = 1; ; page++) {
    const result = await getMembers({ ...params, page, pageSize: 200 });
    all.push(...(result.results ?? []));
    onProgress?.(all.length, result.totalCount);
    if (page >= result.totalPages || (result.results ?? []).length === 0) break;
  }
  return all;
}

export async function getMembers(params: MemberListParams = {}) {
  const res = await institutionClient.get<ApiResponse<PagedResult<Member>>>("/members", {
    params: { page: 1, pageSize: 20, ...params },
  });
  return res.data.data!;
}

export async function getInstitutionStaff(page = 1, pageSize = 20, search?: string, role?: string, graduationYear?: number) {
  const res = await institutionClient.get<ApiResponse<PagedResult<InstitutionStaffUser>>>('/staff', {
    params: { page, pageSize, search, role, graduationYear },
  });
  return res.data.data!;
}

export async function createInstitutionStaff(body: CreateInstitutionStaffRequest) {
  const res = await institutionClient.post<ApiResponse<InstitutionStaffUser>>('/staff', body);
  return res.data.data!;
}

/** Emails a staff member who has not signed in yet a new link to choose their password. */
export async function resendStaffInvite(adminId: string) {
  const res = await institutionClient.post<ApiResponse<unknown>>(`/staff/${adminId}/resend-invite`);
  return res.data;
}

export async function updateInstitutionStaff(adminId: string, body: UpdateInstitutionStaffRequest) {
  const res = await institutionClient.put<ApiResponse<InstitutionStaffUser>>(`/staff/${adminId}`, body);
  return res.data.data!;
}

export async function approveMember(memberId: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/members/${memberId}/approve`);
  return res.data;
}

export async function rejectMember(memberId: string, reason?: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/members/${memberId}/reject`, { reason });
  return res.data;
}

export async function banMember(memberId: string, reason?: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/members/${memberId}/ban`, { memberId, reason });
  return res.data;
}

export async function unbanMember(memberId: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/members/${memberId}/unban`);
  return res.data;
}

export async function getMember(memberId: string) {
  const res = await institutionClient.get<ApiResponse<Member>>(`/members/${memberId}`);
  return res.data.data!;
}

// ─── Member Import & Membership Activation ───────────────────────────────────

export interface ImportMemberItem {
  firstName: string;
  lastName: string;
  email: string;
  phone?: string;
  studentId?: string;
  graduationYear?: number;
  departmentId?: string;
  paidMembershipYears?: number[];
  /** Answers to the community's own questions, keyed by question id. */
  customFields?: Record<string, string>;
}

export interface ImportMembersResult {
  imported: number;
  skipped: number;
  errors: string[];
}

export async function importMembers(members: ImportMemberItem[]) {
  const res = await institutionClient.post<ApiResponse<ImportMembersResult>>("/members/import", { members });
  return res.data.data!;
}

export async function activateMembership(memberId: string, membershipYears: number[]) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/members/${memberId}/activate-membership`, { membershipYears });
  return res.data;
}

// ─── Campaigns ───────────────────────────────────────────────────────────────

export async function getCampaigns(page = 1, pageSize = 50, status?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<Campaign>>>("/campaigns", {
    params: { page, pageSize, status },
  });
  return res.data.data!;
}

export async function getCampaign(id: string) {
  const res = await institutionClient.get<ApiResponse<Campaign>>(`/campaigns/${id}`);
  return res.data.data!;
}

export interface CreateCampaignBody {
  communityId?: string;
  title: string;
  description: string;
  targetAmount: number;
  amountPerMember: number;
  pensionerAmountPerMember?: number;
  /** Dues only: the price of one month and of a lifetime. Left out, that way of paying isn't offered. */
  monthlyAmount?: number;
  pensionerMonthlyAmount?: number;
  /** Dues only: the first month (1 to 12) owed when paying monthly. */
  monthlyFromMonth?: number;
  lifetimeAmount?: number;
  pensionerLifetimeAmount?: number;
  deadline: string;
  yearGroups?: number[];
  bannerImage?: File;
  youtubeVideoUrl?: string;
  allowManualPayments?: boolean;
  allowPledges?: boolean;
  /** Pledge first, then pay. Turns pledges on. */
  pledgeOnly?: boolean;
  afterDeadline?: AfterDeadlineRule;
  /** List it on the website. Honoured for a SuperAdmin only. */
  showOnWebsite?: boolean;
  bankAccountNumber?: string;
  bankAccountName?: string;
  bankName?: string;
  bankBranch?: string;
  mobileMoneyNumber?: string;
  mobileMoneyName?: string;
  mobileMoneyProvider?: string;
  isMembershipCampaign?: boolean;
  membershipYear?: number;
}

export async function createCampaign(body: CreateCampaignBody) {
  const res = await institutionClient.post<ApiResponse<Campaign>>("/campaigns", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export interface UpdateCampaignBody {
  communityId?: string;
  title?: string;
  description?: string;
  deadline?: string;
  status?: string;
  targetAmount?: number;
  amountPerMember?: number;
  pensionerAmountPerMember?: number;
  /** Dues only: the price of one month and of a lifetime. Left out, that way of paying isn't offered. */
  monthlyAmount?: number;
  pensionerMonthlyAmount?: number;
  /** Dues only: the first month (1 to 12) owed when paying monthly. */
  monthlyFromMonth?: number;
  lifetimeAmount?: number;
  pensionerLifetimeAmount?: number;
  yearGroups?: number[];
  bannerImage?: File;
  youtubeVideoUrl?: string;
  allowManualPayments?: boolean;
  allowPledges?: boolean;
  /** Pledge first, then pay. Turns pledges on. */
  pledgeOnly?: boolean;
  afterDeadline?: AfterDeadlineRule;
  /** List it on the website. Honoured for a SuperAdmin only. */
  showOnWebsite?: boolean;
  bankAccountNumber?: string;
  bankAccountName?: string;
  bankName?: string;
  bankBranch?: string;
  mobileMoneyNumber?: string;
  mobileMoneyName?: string;
  mobileMoneyProvider?: string;
  isMembershipCampaign?: boolean;
  membershipYear?: number;
}

export async function updateCampaign(id: string, body: UpdateCampaignBody) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteCampaign(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/campaigns/${id}`);
  return res.data;
}

export async function archiveCampaign(id: string) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}/archive`);
  return res.data.data!;
}

export async function unarchiveCampaign(id: string) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}/unarchive`);
  return res.data.data!;
}

export async function activateCampaign(id: string) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}/activate`);
  return res.data.data!;
}

/** SuperAdmin only. Lists the fundraiser or dues on the institution's website, or takes it off. */
export async function updateCampaignWebsite(id: string, showOnWebsite: boolean) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}/website`, { showOnWebsite });
  return res.data.data!;
}

export async function updateCampaignPublicPage(id: string, body: CampaignPublicPage) {
  const res = await institutionClient.put<ApiResponse<Campaign>>(`/campaigns/${id}/public-page`, body);
  return res.data.data!;
}

export interface CampaignUpdate {
  id: string;
  campaignId: string;
  body: string;
  imageUrl?: string | null;
  postedByName?: string | null;
  createdAt: string;
}

export async function getCampaignUpdates(campaignId: string) {
  const res = await institutionClient.get<ApiResponse<CampaignUpdate[]>>(`/campaigns/${campaignId}/updates`);
  return res.data.data ?? [];
}

export async function createCampaignUpdate(campaignId: string, body: { body: string; image?: File }) {
  const res = await institutionClient.post<ApiResponse<CampaignUpdate>>(`/campaigns/${campaignId}/updates`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteCampaignUpdate(campaignId: string, updateId: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/campaigns/${campaignId}/updates/${updateId}`);
  return res.data;
}

// ─── Contributions ───────────────────────────────────────────────────────────

export interface ContributionListParams {
  page?: number;
  pageSize?: number;
  campaignId?: string;
  memberId?: string;
  status?: string;
}

export async function getContributions(params: ContributionListParams & { search?: string } = {}) {
  const res = await institutionClient.get<ApiResponse<PagedResult<Contribution>>>("/contributions", {
    params: { page: 1, pageSize: 20, ...params },
  });
  return res.data.data!;
}

export interface RecordManualContributionBody {
  campaignId: string;
  memberNumber: string;
  memberName?: string;
  memberEmail?: string;
  amount: number;
  paymentMethod?: string;
  transactionRef?: string;
  notes?: string;
  paidAt?: string;
  confirmed?: boolean;
  duesPlan?: DuesPlan;
  /** For monthly dues: how many months, starting from the oldest unpaid one. */
  duesMonthCount?: number;
}

export type DuesPlan = "Monthly" | "Yearly" | "Lifetime";

export async function recordManualContribution(body: RecordManualContributionBody) {
  const res = await institutionClient.post<ApiResponse<Contribution>>("/contributions/manual", body);
  return res.data.data!;
}

export async function confirmContribution(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/contributions/${id}/confirm`);
  return res.data;
}

export async function rejectContribution(id: string, reason?: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/contributions/${id}/reject`, { reason });
  return res.data;
}

export async function getCampaignPaystackSummary(campaignId: string) {
  const res = await institutionClient.get<ApiResponse<PaystackDisbursementSummary>>(`/campaigns/${campaignId}/paystack-summary`);
  return res.data.data!;
}

export async function markCampaignPaystackDisbursed(campaignId: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/campaigns/${campaignId}/paystack-disburse`);
  return res.data;
}

export async function getReportSummary() {
  const res = await institutionClient.get<ApiResponse<ReportSummary>>('/reports/summary');
  return res.data.data!;
}

/** One month's money by source. Tickets are paid event tickets, whichever account they were paid into. */
export interface RevenueTrendMonth { year: number; month: number; contributions: number; store: number; services: number; tickets?: number }
export interface RevenueTrend {
  /** The latest calendar months, oldest first, current month last. Empty months are included as zeros. */
  months: RevenueTrendMonth[];
  /** How many payments (all time, within this admin's scope) sit in each status. */
  statusCounts: Record<string, number>;
}

/** Paid revenue by month and source, worked out on the server so it is exact however many payments exist. Full history lives on the Reports page. */
export async function getRevenueTrend(months = 6): Promise<RevenueTrend> {
  const res = await institutionClient.get<ApiResponse<RevenueTrend>>('/reports/revenue-trend', { params: { months } });
  return res.data.data!;
}

export interface AnalyticsMonthCount { year: number; month: number; count: number; total: number }
export interface AnalyticsSlice { label: string; count: number }
export interface AnalyticsChange { last30Days: number; previous30Days: number }
/** Everything the Analytics page shows, cut to the signed-in admin's scope. `dues` and `money` are null when there is nothing to say about them. */
export interface InstitutionAnalytics {
  members: { total: number; approved: number; pending: number; signedInEver: number; signedInLast30Days: number };
  growth: AnalyticsMonthCount[];
  dues: { year: number; eligible: number; paid: number; collected: number; byYearGroup: { yearGroup: number; eligible: number; paid: number }[] } | null;
  money: { thisYear: number; lastYearToDate: number; payersThisYear: number; months: RevenueTrendMonth[] } | null;
  composition: { byYearGroup: AnalyticsSlice[]; byDepartment: AnalyticsSlice[]; byLocation: AnalyticsSlice[]; withoutLocation: number };
  activity: { newMembers: AnalyticsChange; payments: AnalyticsChange; eventSignUps: AnalyticsChange; forumPosts: AnalyticsChange };
}

export async function getAnalytics(): Promise<InstitutionAnalytics> {
  const res = await institutionClient.get<ApiResponse<InstitutionAnalytics>>('/reports/analytics');
  return res.data.data!;
}

/**
 * Downloadable reports. Nothing here builds a file while the page waits: requesting one queues it,
 * Operations.Worker prepares it (GenerateReportWorkflow), and it is downloaded from the list once ready.
 */
export const reportCenterApi: ReportCenterApi = {
  getCatalog: async () => (await institutionClient.get<ApiResponse<ReportDefinitionItem[]>>('/reports/catalog')).data.data!,
  getJobs: async () => (await institutionClient.get<ApiResponse<PagedResult<ReportJobItem>>>('/reports/jobs', { params: { pageSize: 30 } })).data.data!.results,
  request: async (body) => (await institutionClient.post<ApiResponse<ReportJobItem>>('/reports/jobs', body)).data.data!,
  getSegments: async () => (await getSegments()).map((s) => ({ id: s.id, name: s.name })),
  getFundraisers: async () => (await getCampaigns(1, 200)).results
    .filter((c) => !c.isMembershipCampaign)
    .map((c) => ({ id: c.id, title: c.title })),
  download: async (job) => {
    const res = await institutionClient.get(`/reports/jobs/${job.id}/download`, { responseType: "blob" });
    saveBlob(res.data as Blob, res.headers["content-disposition"] as string | undefined, job.fileName ?? `report.${job.format}`);
  },
};

// ─── Jobs ─────────────────────────────────────────────────────────────────────

export interface CreateJobBody {
  communityId?: string;
  title: string;
  company: string;
  location: string;
  type: string;
  description?: string;
  applyUrl?: string;
  deadline?: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  bannerImage?: File;
}

export interface UpdateJobBody {
  communityId?: string;
  title: string;
  company: string;
  location: string;
  type: string;
  description?: string;
  applyUrl?: string;
  deadline?: string;
  status: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  bannerImage?: File;
}

export async function getJobs(
  page = 1,
  pageSize = 20,
  search?: string,
  status?: string,
  type?: string,
  location?: string,
  postedAfter?: string,
  postedBefore?: string,
) {
  const res = await institutionClient.get<ApiResponse<PagedResult<Job>>>("/jobs", {
    params: { page, pageSize, search, status: status || undefined, type, location, postedAfter, postedBefore },
  });
  return res.data.data!;
}

export async function getJob(id: string) {
  const res = await institutionClient.get<ApiResponse<Job>>(`/jobs/${id}`);
  return res.data.data!;
}

export async function createJob(body: CreateJobBody) {
  const res = await institutionClient.post<ApiResponse<Job>>("/jobs", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function updateJob(id: string, body: UpdateJobBody) {
  const res = await institutionClient.put<ApiResponse<Job>>(`/jobs/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteJob(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/jobs/${id}`);
  return res.data;
}

export async function closeJob(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/jobs/${id}/close`);
  return res.data;
}

/** Reviewing an opportunity a member suggested: approving makes it live and tells them; declining closes it and tells them. */
export async function approveJob(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/jobs/${id}/approve`);
  return res.data;
}
export async function declineJob(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/jobs/${id}/decline`);
  return res.data;
}

// ─── Events ──────────────────────────────────────────────────────────────────

export interface CreateEventBody {
  communityId?: string;
  title: string;
  description?: string;
  startDate: string;
  endDate?: string;
  venue: string;
  capacity?: number;
  isTicketed: boolean;
  ticketPrice?: number;
  /** The RSVP prices as JSON: [{ id?, name, description?, price, isActive }]. Sent this way because the form also carries files. */
  priceOptionsJson?: string;
  googleLocationUrl?: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  bannerImage?: File;
  images?: File[];
  youtubeVideoUrls?: string[];
  /** Making this event as a copy of another: the original's photos are reused by address instead of uploaded again. */
  copyFromEventId?: string;
  keepBanner?: boolean;
  keepImageUrls?: string[];
}

export interface UpdateEventBody {
  communityId?: string;
  title: string;
  description?: string;
  startDate: string;
  endDate?: string;
  venue: string;
  capacity?: number;
  isTicketed: boolean;
  ticketPrice?: number;
  priceOptionsJson?: string;
  googleLocationUrl?: string;
  status: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  bannerImage?: File;
  images?: File[];
  existingImageUrls?: string[];
  youtubeVideoUrls?: string[];
}

// ── Event updates ────────────────────────────────────────────────────────────

/** A part being edited. New photos and files carry the File; ones already saved carry their url. */
export interface EventUpdateDraftItem { key: string; name: string; sizeBytes: number; url?: string; contentType?: string; file?: File; /** Local preview of a new photo. */ previewUrl?: string }
export interface EventUpdateDraftBlock {
  id: string;
  type: EventUpdateBlockType;
  heading: string;
  text: string;
  url: string;
  label: string;
  items: EventUpdateDraftItem[];
}
export interface EventUpdateDraft { title: string; category: string; blocks: EventUpdateDraftBlock[] }

/** The usual kinds of update. An organiser may type their own instead. */
export const EVENT_UPDATE_CATEGORIES = ["Announcement", "Schedule", "Reminder", "Photos & video", "Materials", "Recap"] as const;

function toUpdateFormData(draft: EventUpdateDraft): FormData {
  const fd = new FormData();
  fd.append("title", draft.title.trim());
  fd.append("category", draft.category.trim());
  // The parts go as JSON; new files go beside them, each named with the id of the part it belongs to.
  fd.append("blocksJson", JSON.stringify(draft.blocks.map((b) => ({
    id: b.id, type: b.type,
    heading: b.heading.trim() || undefined, text: b.text.trim() || undefined,
    url: b.url.trim() || undefined, label: b.label.trim() || undefined,
    items: b.items.filter((i) => !i.file).map((i) => ({ url: i.url, name: i.name, sizeBytes: i.sizeBytes, contentType: i.contentType })),
  }))));
  for (const b of draft.blocks) for (const i of b.items) if (i.file) fd.append(b.id, i.file);
  return fd;
}

export async function getEventUpdates(eventId: string): Promise<EventUpdate[]> {
  const res = await institutionClient.get<ApiResponse<EventUpdate[]>>(`/events/${eventId}/updates`);
  return res.data.data ?? [];
}

/** Posts an update. Pass copyFromUpdateId when it is a copy, so the files the original holds can be reused instead of uploaded again. */
export async function createEventUpdate(eventId: string, draft: EventUpdateDraft, copyFromUpdateId?: string): Promise<EventUpdate> {
  const body = toUpdateFormData(draft);
  if (copyFromUpdateId) body.append("copyFromUpdateId", copyFromUpdateId);
  const res = await institutionClient.post<ApiResponse<EventUpdate>>(`/events/${eventId}/updates`, body, { headers: { "Content-Type": "multipart/form-data" }, timeout: 0 });
  return res.data.data!;
}

export async function updateEventUpdate(eventId: string, updateId: string, draft: EventUpdateDraft): Promise<EventUpdate> {
  const res = await institutionClient.put<ApiResponse<EventUpdate>>(`/events/${eventId}/updates/${updateId}`, toUpdateFormData(draft), { headers: { "Content-Type": "multipart/form-data" }, timeout: 0 });
  return res.data.data!;
}

export async function pinEventUpdate(eventId: string, updateId: string, pinned: boolean): Promise<EventUpdate> {
  const res = await institutionClient.put<ApiResponse<EventUpdate>>(`/events/${eventId}/updates/${updateId}/pin`, null, { params: { pinned } });
  return res.data.data!;
}

/** Saves the order the organiser arranged an event's updates in (first to last). */
export async function reorderEventUpdates(eventId: string, ids: string[]): Promise<EventUpdate[]> {
  const res = await institutionClient.put<ApiResponse<EventUpdate[]>>(`/events/${eventId}/updates/order`, { ids });
  return res.data.data!;
}

export async function deleteEventUpdate(eventId: string, updateId: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/events/${eventId}/updates/${updateId}`);
  return res.data;
}

export interface EventTicketing { paidEventsEnabled: boolean; payoutReady: boolean }

/** Whether this community may charge for event tickets (the platform decides), and whether its payout account is ready. */
export async function getEventTicketing(): Promise<EventTicketing> {
  const res = await institutionClient.get<ApiResponse<EventTicketing>>("/events/ticketing");
  return res.data.data!;
}

/** Stop or resume taking new RSVPs and ticket sales. Seats already taken stay; the event is not cancelled. */
export async function setEventRegistrationClosed(id: string, closed: boolean) {
  const res = await institutionClient.put<ApiResponse<AlumniEvent>>(`/events/${id}/registration`, null, { params: { closed } });
  return res.data.data!;
}

export async function getEvent(id: string) {
  const res = await institutionClient.get<ApiResponse<AlumniEvent>>(`/events/${id}`);
  return res.data.data!;
}

export async function getEvents(page = 1, pageSize = 20) {
  const res = await institutionClient.get<ApiResponse<PagedResult<AlumniEvent>>>("/events", {
    params: { page, pageSize },
  });
  return res.data.data!;
}

export async function createEvent(body: CreateEventBody) {
  const res = await institutionClient.post<ApiResponse<AlumniEvent>>("/events", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function updateEvent(id: string, body: UpdateEventBody) {
  const res = await institutionClient.put<ApiResponse<AlumniEvent>>(`/events/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteEvent(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/events/${id}`);
  return res.data;
}

export async function cancelEvent(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/events/${id}/cancel`);
  return res.data;
}

export async function getEventRsvps(id: string, page = 1, pageSize = 50, status: string = "Confirmed") {
  const res = await institutionClient.get<ApiResponse<PagedResult<EventRegistration>>>(`/events/${id}/rsvps`, {
    params: { page, pageSize, status },
  });
  return res.data.data!;
}

export async function reopenRsvp(eventId: string, rsvpId: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/events/${eventId}/rsvps/${rsvpId}/reopen`);
  return res.data;
}

// ─── News ─────────────────────────────────────────────────────────────────────

export interface CreateNewsPostBody {
  communityId?: string;
  title: string;
  content: string;
  category: string;
  isPinned: boolean;
  status: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  images?: File[];
  youtubeVideoUrls?: string[];
}

export interface UpdateNewsPostBody {
  communityId?: string;
  title: string;
  content: string;
  category: string;
  isPinned: boolean;
  status: string;
  yearGroups?: number[];
  /** Show it in full to people who are not signed in (institution-wide items only). */
  isPublic?: boolean;
  images?: File[];
  existingImageUrls?: string[];
  youtubeVideoUrls?: string[];
}

export async function getNewsPosts(page = 1, pageSize = 20, search?: string, status?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<NewsPost>>>("/news", {
    params: { page, pageSize, search, status: status || undefined },
  });
  return res.data.data!;
}

export async function getNewsPost(id: string) {
  const res = await institutionClient.get<ApiResponse<NewsPost>>(`/news/${id}`);
  return res.data.data!;
}

export async function createNewsPost(body: CreateNewsPostBody) {
  const res = await institutionClient.post<ApiResponse<NewsPost>>("/news", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function publishNewsPost(id: string) {
  const res = await institutionClient.put<ApiResponse<NewsPost>>(`/news/${id}/publish`);
  return res.data.data!;
}

export async function deleteNewsPost(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/news/${id}`);
  return res.data;
}

export async function updateNewsPost(id: string, body: UpdateNewsPostBody) {
  const res = await institutionClient.put<ApiResponse<NewsPost>>(`/news/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

// ─── Forum ────────────────────────────────────────────────────────────────────

export async function getForumCategories(page = 1, pageSize = 50) {
  const res = await institutionClient.get<ApiResponse<PagedResult<ForumCategory>>>("/forum/categories", {
    params: { page, pageSize },
  });
  return res.data.data!;
}

export async function createForumCategory(name: string, description?: string) {
  const res = await institutionClient.post<ApiResponse<ForumCategory>>("/forum/categories", { name, description });
  return res.data.data!;
}

export async function updateForumCategory(id: string, name: string, description?: string) {
  const res = await institutionClient.put<ApiResponse<ForumCategory>>(`/forum/categories/${id}`, { name, description });
  return res.data.data!;
}

export async function deleteForumCategory(id: string) {
  await institutionClient.delete(`/forum/categories/${id}`);
}

export async function getForumThreads(page = 1, pageSize = 20, categoryId?: string, search?: string, filter?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<ForumThread>>>("/forum/threads", {
    params: { page, pageSize, categoryId, search, filter },
  });
  return res.data.data!;
}

export async function pinThread(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/forum/threads/${id}/pin`);
  return res.data;
}

export async function closeThread(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/forum/threads/${id}/close`);
  return res.data;
}

export async function deleteThread(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/forum/threads/${id}`);
  return res.data;
}

/** Takes one reply out of a thread; the thread itself stays. */
export async function removeForumReply(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/forum/posts/${id}`);
  return res.data;
}

// ─── Mentorship ───────────────────────────────────────────────────────────────

export async function getMentorProfiles(page = 1, pageSize = 20, status?: string, search?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<MentorProfile>>>("/mentorship/profiles", {
    params: { page, pageSize, status, search },
  });
  return res.data.data!;
}

export async function approveMentor(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/mentorship/profiles/${id}/approve`);
  return res.data;
}

export async function rejectMentor(id: string) {
  const res = await institutionClient.put<ApiResponse<unknown>>(`/mentorship/profiles/${id}/reject`);
  return res.data;
}

export async function getMentorshipRequests(page = 1, pageSize = 20) {
  const res = await institutionClient.get<ApiResponse<PagedResult<MentorshipRequest>>>("/mentorship/requests", {
    params: { page, pageSize },
  });
  return res.data.data!;
}

// ─── Resources ────────────────────────────────────────────────────────────────

export interface CreateResourceBody {
  communityId?: string;
  title: string;
  description?: string;
  category: string;
  type: string;
  yearGroups?: number[];
  externalUrl?: string;
  file?: File;
  bannerImage?: File;
}

export interface UpdateResourceBody {
  communityId?: string;
  title: string;
  description?: string;
  category: string;
  type: string;
  yearGroups?: number[];
  externalUrl?: string;
  file?: File;
  bannerImage?: File;
}

export async function getResources(
  page = 1,
  pageSize = 20,
  category?: string,
  search?: string,
  type?: string,
  addedAfter?: string,
  addedBefore?: string,
) {
  const res = await institutionClient.get<ApiResponse<PagedResult<Resource>>>("/resources", {
    params: { page, pageSize, category, search, type, addedAfter, addedBefore },
  });
  return res.data.data!;
}

export async function getResource(id: string) {
  const res = await institutionClient.get<ApiResponse<Resource>>(`/resources/${id}`);
  return res.data.data!;
}

export async function createResource(body: CreateResourceBody) {
  const res = await institutionClient.post<ApiResponse<Resource>>("/resources", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteResource(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/resources/${id}`);
  return res.data;
}

export async function updateResource(id: string, body: UpdateResourceBody) {
  const res = await institutionClient.put<ApiResponse<Resource>>(`/resources/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

// ─── Store (SuperAdmin only) ────────────────────────────────────────────────

export interface StoreVariantBody {
  options: Record<string, string>;
  sku?: string;
  /** Added to the product's base price; 0 or omitted = the base price. */
  priceAdjustment?: number;
  quantityAvailable: number;
}

export interface CreateStoreProductBody {
  name: string;
  description?: string;
  price: number;
  quantityAvailable: number;
  deliveryInfo?: string;
  status: string;
  images?: File[];
  /** Empty/omitted means a simple product with no variants. */
  variantOptionTypes?: string[];
  variants?: StoreVariantBody[];
  config?: StoreProductConfigBody;
}

/** What to show, what to ask and how to fulfil one product (or a saved setup). */
export interface StoreProductConfigBody {
  priceLabel?: string;
  trackStock: boolean;
  showOnWebsite?: boolean;
  details: StoreDetailItem[];
  fields: ServiceFieldDefinitionBody[];
  deliveryFields: ServiceFieldDefinitionBody[];
  stages: string[];
}

export interface UpdateStoreProductBody {
  name: string;
  description?: string;
  price: number;
  quantityAvailable: number;
  deliveryInfo?: string;
  status: string;
  images?: File[];
  existingImageUrls?: string[];
  /** Empty/omitted means a simple product with no variants. */
  variantOptionTypes?: string[];
  variants?: StoreVariantBody[];
  config?: StoreProductConfigBody;
}

// ASP.NET Core model binds List<T> from form fields using indexed/bracket key
// names — appended manually since these are nested complex objects that the
// generic toFormData() (scalars + flat arrays) can't express. Options is sent
// as a single JSON string field rather than bracket-keyed entries
// (`options[Size]=Medium`) — ASP.NET Core's Dictionary<string,string> form
// binder was observed lowercasing the option-type keys on the way in (e.g.
// "Size" -> "size"), which silently broke matching against
// variantOptionTypes on the frontend. A JSON string sidesteps that binder
// entirely and is parsed explicitly server-side, preserving casing exactly.
function appendStoreVariantFields(fd: FormData, variantOptionTypes?: string[], variants?: StoreVariantBody[]) {
  (variantOptionTypes ?? []).forEach((type, i) => fd.append(`variantOptionTypes[${i}]`, type));
  (variants ?? []).forEach((v, i) => {
    fd.append(`variants[${i}].optionsJson`, JSON.stringify(v.options));
    if (v.sku) fd.append(`variants[${i}].sku`, v.sku);
    fd.append(`variants[${i}].priceAdjustment`, String(v.priceAdjustment ?? 0));
    fd.append(`variants[${i}].quantityAvailable`, String(v.quantityAvailable));
  });
}

// The configuration lists go up as JSON strings for the same reason as variant options: the endpoint
// is multipart (images), and ASP.NET Core's form binder mangles nested lists of objects.
function appendStoreConfigFields(fd: FormData, config?: StoreProductConfigBody) {
  if (!config) return;
  if (config.priceLabel) fd.append("priceLabel", config.priceLabel);
  fd.append("trackStock", String(config.trackStock));
  fd.append("showOnWebsite", String(!!config.showOnWebsite));
  fd.append("detailsJson", JSON.stringify(config.details));
  fd.append("fieldsJson", JSON.stringify(config.fields));
  fd.append("deliveryFieldsJson", JSON.stringify(config.deliveryFields));
  fd.append("stagesJson", JSON.stringify(config.stages));
}

export async function getStoreProducts(page = 1, pageSize = 20, status?: string, search?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<StoreProduct>>>("/store/products", {
    params: { page, pageSize, status: status || undefined, search: search || undefined },
  });
  return res.data.data!;
}

export async function getStoreProduct(id: string) {
  const res = await institutionClient.get<ApiResponse<StoreProduct>>(`/store/products/${id}`);
  return res.data.data!;
}

export async function createStoreProduct(body: CreateStoreProductBody) {
  const { variantOptionTypes, variants, config, ...rest } = body;
  const fd = toFormData(rest);
  appendStoreVariantFields(fd, variantOptionTypes, variants);
  appendStoreConfigFields(fd, config);
  const res = await institutionClient.post<ApiResponse<StoreProduct>>("/store/products", fd, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function updateStoreProduct(id: string, body: UpdateStoreProductBody) {
  const { variantOptionTypes, variants, config, ...rest } = body;
  const fd = toFormData(rest);
  appendStoreVariantFields(fd, variantOptionTypes, variants);
  appendStoreConfigFields(fd, config);
  const res = await institutionClient.put<ApiResponse<StoreProduct>>(`/store/products/${id}`, fd, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function getStoreTemplates() {
  const res = await institutionClient.get<ApiResponse<StoreProductTemplate[]>>("/store/templates");
  return res.data.data ?? [];
}

/** What is saved for a reusable set. The server keeps only what the kind is about, so the whole configuration can be sent. */
export type StoreTemplateBody = StoreProductConfigBody & {
  kind: StoreTemplateKind; name: string; description?: string; deliveryInfo?: string; variantOptions?: VariantOptionSet[];
};

export async function createStoreTemplate(body: StoreTemplateBody) {
  const res = await institutionClient.post<ApiResponse<StoreProductTemplate>>("/store/templates", body);
  return res.data.data!;
}

export async function updateStoreTemplate(id: string, body: StoreTemplateBody) {
  const res = await institutionClient.put<ApiResponse<StoreProductTemplate>>(`/store/templates/${id}`, body);
  return res.data.data!;
}

export async function deleteStoreTemplate(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/store/templates/${id}`);
  return res.data;
}

/** Moves one ordered item to a stage and/or adds a note (and optionally a file handed back to the buyer). */
export async function updateStoreOrderItem(orderId: string, itemIndex: number, body: { stage?: string; note?: string; attachment?: File }) {
  const fd = new FormData();
  if (body.stage) fd.append("stage", body.stage);
  if (body.note) fd.append("note", body.note);
  if (body.attachment) fd.append("attachment", body.attachment);
  const res = await institutionClient.post<ApiResponse<StoreOrder>>(`/store/orders/${orderId}/items/${itemIndex}/update`, fd, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteStoreProduct(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/store/products/${id}`);
  return res.data;
}

export async function getStoreOrders(page = 1, pageSize = 20, status?: string, deliveryStatus?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<StoreOrder>>>("/store/orders", {
    params: { page, pageSize, status: status || undefined, deliveryStatus: deliveryStatus || undefined },
  });
  return res.data.data!;
}

export async function updateStoreOrderDeliveryStatus(orderId: string, deliveryStatus: string | null) {
  const res = await institutionClient.patch<ApiResponse<StoreOrder>>(`/store/orders/${orderId}/delivery-status`, { deliveryStatus });
  return res.data.data!;
}

export interface StoreSettings {
  defaultDeliveryInfo?: string | null;
  deliveryStages: string[];
}

export async function getStoreSettings() {
  const res = await institutionClient.get<ApiResponse<StoreSettings>>("/store/settings");
  return res.data.data!;
}

export async function updateStoreSettings(body: { defaultDeliveryInfo?: string; deliveryStages?: string[] }) {
  const res = await institutionClient.patch<ApiResponse<StoreSettings>>("/store/settings", body);
  return res.data.data!;
}

// ─── Alumni Services (SuperAdmin only) ─────────────────────────────────────

export interface ServiceFieldDefinitionBody {
  key?: string;
  label: string;
  type: ServiceFieldDefinition["type"];
  required: boolean;
  options?: string[];
  helpText?: string;
}

export interface ServiceTypeBody {
  name: string;
  description?: string;
  price: number;
  status: ServiceType["status"];
  fields: ServiceFieldDefinitionBody[];
  stages: string[];
  communityId?: string;
  settlementTarget?: string;
  showOnWebsite?: boolean;
  imageUrl?: string;
}

export async function getServiceTypes(page = 1, pageSize = 50, status?: string, search?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<ServiceType>>>("/services/types", {
    params: { page, pageSize, status, search },
  });
  return res.data.data!;
}

export async function getServiceType(id: string) {
  const res = await institutionClient.get<ApiResponse<ServiceType>>(`/services/types/${id}`);
  return res.data.data!;
}

export async function createServiceType(body: ServiceTypeBody) {
  const res = await institutionClient.post<ApiResponse<ServiceType>>("/services/types", body);
  return res.data.data!;
}

export async function updateServiceType(id: string, body: ServiceTypeBody) {
  const res = await institutionClient.put<ApiResponse<ServiceType>>(`/services/types/${id}`, body);
  return res.data.data!;
}

export async function deleteServiceType(id: string) {
  const res = await institutionClient.delete<ApiResponse<unknown>>(`/services/types/${id}`);
  return res.data;
}

export async function getServiceRequests(page = 1, pageSize = 20, opts?: { serviceTypeId?: string; stage?: string; paymentStatus?: string }) {
  const res = await institutionClient.get<ApiResponse<PagedResult<ServiceRequest>>>("/services/requests", {
    params: { page, pageSize, ...opts },
  });
  return res.data.data!;
}

export async function getServiceRequest(id: string) {
  const res = await institutionClient.get<ApiResponse<ServiceRequest>>(`/services/requests/${id}`);
  return res.data.data!;
}

export async function updateServiceRequest(id: string, body: { stage?: string; note?: string; attachment?: File | null }) {
  const fd = new FormData();
  if (body.stage) fd.append("stage", body.stage);
  if (body.note) fd.append("note", body.note);
  if (body.attachment) fd.append("attachment", body.attachment);
  const res = await institutionClient.patch<ApiResponse<ServiceRequest>>(`/services/requests/${id}`, fd, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}


// ─── Notification Preferences ──────────────────────────────────────────────

export interface AdminNotificationPreferences {
  id: string;
  paymentReceivedAlerts: boolean;
  newMemberRegistrationAlerts: boolean;
  pendingApprovalAlerts: boolean;
  systemAlerts: boolean;
}

export async function getAdminNotificationPreferences() {
  // No explicit [Route] override on NotificationPreferencesController, so the
  // [controller] token resolves to the class name as-is (lowercased) — no
  // hyphen — matching the identical convention already used by Member.Api's
  // own notification-preferences endpoint (/notificationpreferences).
  const res = await institutionClient.get<ApiResponse<AdminNotificationPreferences>>("/notificationpreferences");
  return res.data.data!;
}

export async function updateAdminNotificationPreferences(body: {
  paymentReceivedAlerts: boolean;
  newMemberRegistrationAlerts: boolean;
  pendingApprovalAlerts: boolean;
  systemAlerts: boolean;
}) {
  const res = await institutionClient.put<ApiResponse<AdminNotificationPreferences>>("/notificationpreferences", body);
  return res.data.data!;
}

// ─── File Uploads ─────────────────────────────────────────────────────────────

export async function uploadImage(file: File) {
  const formData = new FormData();
  formData.append("file", file);
  const res = await institutionClient.post<ApiResponse<{ url: string }>>("/uploads/image", formData, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function uploadFile(file: File) {
  const formData = new FormData();
  formData.append("file", file);
  const res = await institutionClient.post<ApiResponse<{ url: string }>>("/uploads/file", formData, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

// ── Spotlights ───────────────────────────────────────────────────────────────

export async function getSpotlights(page = 1, pageSize = 10, status?: string): Promise<PagedResult<Spotlight>> {
  const res = await institutionClient.get<ApiResponse<PagedResult<Spotlight>>>("/spotlights", {
    params: { page, pageSize, status: status || undefined },
  });
  return res.data.data!;
}

export async function createSpotlight(data: { memberId: string; title: string; story: string; imageUrl?: string }): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>("/spotlights", data);
  return res.data.data!;
}

export async function updateSpotlight(spotlightId: string, data: { title: string; story: string; imageUrl?: string }): Promise<Spotlight> {
  const res = await institutionClient.put<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}`, data);
  return res.data.data!;
}

export async function approveSpotlight(spotlightId: string): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}/approve`);
  return res.data.data!;
}

export async function rejectSpotlight(spotlightId: string, reason?: string): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}/reject`, { reason });
  return res.data.data!;
}

export async function archiveSpotlight(spotlightId: string): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}/archive`);
  return res.data.data!;
}

export async function featureSpotlight(spotlightId: string): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}/feature`);
  return res.data.data!;
}

export async function unfeatureSpotlight(spotlightId: string): Promise<Spotlight> {
  const res = await institutionClient.post<ApiResponse<Spotlight>>(`/spotlights/${spotlightId}/unfeature`);
  return res.data.data!;
}

// ── Audit log (SuperAdmin only) ───────────────────────────────────────────────

export interface InstitutionAuditLogEntryItem {
  id: string;
  actor: string;
  action: string;
  target: string;
  timestamp: string;
}

export async function getInstitutionAuditLog(params: { page?: number; pageSize?: number; search?: string }) {
  const res = await institutionClient.get<ApiResponse<PagedResult<InstitutionAuditLogEntryItem>>>("/audit-log", { params });
  return res.data.data!;
}

// ── In-app Notifications ────────────────────────────────────────────────────

export async function getNotifications(page = 1, pageSize = 20): Promise<PagedResult<NotificationItem>> {
  const res = await institutionClient.get<ApiResponse<PagedResult<NotificationItem>>>("/notifications", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getUnreadNotificationCount(): Promise<number> {
  const res = await institutionClient.get<ApiResponse<number>>("/notifications/unread-count");
  return res.data.data ?? 0;
}

export async function markNotificationRead(id: string): Promise<void> {
  await institutionClient.put(`/notifications/${id}/read`);
}

export async function markAllNotificationsRead(): Promise<void> {
  await institutionClient.put("/notifications/read-all");
}

// ── Push Subscriptions ──────────────────────────────────────────────────────

export async function getVapidPublicKey(): Promise<string> {
  const res = await institutionClient.get<ApiResponse<{ publicKey: string }>>("/pushsubscriptions/vapid-public-key");
  return res.data.data?.publicKey ?? "";
}

export async function postPushSubscription(sub: PushSubscriptionJSON): Promise<void> {
  await institutionClient.post("/pushsubscriptions", {
    endpoint: sub.endpoint,
    keys: { p256dh: sub.keys?.p256dh, auth: sub.keys?.auth },
    userAgent: typeof navigator !== "undefined" ? navigator.userAgent : undefined,
  });
}

export async function deletePushSubscription(payload: { endpoint: string }): Promise<void> {
  await institutionClient.delete("/pushsubscriptions", { data: payload });
}

// ── Broadcasts ───────────────────────────────────────────────────────────────

// "Dormant" (no login in 60+ days), "NoContributionsEver" (never a single successful
// contribution), "NoContributionToActiveFundraiser" (hasn't given to any fundraiser that's
// currently open — empty result when none is open, not "everyone"). See BroadcastService
// on the backend for exactly how each is computed.
export type EngagementSegment = "" | "Dormant" | "NoContributionsEver" | "NoContributionToActiveFundraiser";

export interface BroadcastFilter {
  status?: string;
  departmentId?: string;
  graduationYearFrom?: number;
  graduationYearTo?: number;
  engagementSegment?: EngagementSegment;
  /** A saved audience; when set it replaces the other filters. */
  segmentId?: string;
}

export interface SendBroadcastBody extends BroadcastFilter {
  title?: string;
  message: string;
  channels: string[];
  image?: File;
}

export interface BroadcastResult {
  recipientCount: number;
  channels: string[];
}

export interface BroadcastChannels { inApp: boolean; email: boolean; sms: boolean }

/** Which broadcast channels the platform has switched on for this institution. In-app is always on. */
export async function getBroadcastChannels(): Promise<BroadcastChannels> {
  const res = await institutionClient.get<ApiResponse<BroadcastChannels>>("/broadcast/channels");
  return res.data.data!;
}

export async function getBroadcastRecipientCount(filter: BroadcastFilter): Promise<number> {
  const res = await institutionClient.get<ApiResponse<number>>("/broadcast/recipient-count", { params: filter });
  return res.data.data ?? 0;
}

export async function sendBroadcast(body: SendBroadcastBody): Promise<BroadcastResult> {
  const res = await institutionClient.post<ApiResponse<BroadcastResult>>("/broadcast", toFormData(body));
  return res.data.data!;
}

// ─── Photo Albums ────────────────────────────────────────────────────────

export interface PhotoAlbum {
  id: string;
  title: string;
  description?: string | null;
  coverImageUrl?: string | null;
  photoCount: number;
  communityId?: string | null;
  yearGroups?: number[] | null;
  createdAt: string;
}

export interface AlbumPhoto {
  id: string;
  url: string;
  caption?: string | null;
  createdAt: string;
}

export interface AddAlbumPhotosResult {
  album: PhotoAlbum;
  addedPhotos: AlbumPhoto[];
}

export async function getAlbums(page = 1, pageSize = 20): Promise<PagedResult<PhotoAlbum>> {
  const res = await institutionClient.get<ApiResponse<PagedResult<PhotoAlbum>>>("/albums", {
    params: { page, pageSize },
  });
  return res.data.data!;
}

export async function getAlbum(id: string): Promise<PhotoAlbum> {
  const res = await institutionClient.get<ApiResponse<PhotoAlbum>>(`/albums/${id}`);
  return res.data.data!;
}

export async function createAlbum(body: { title: string; description?: string; communityId?: string; yearGroups?: number[] }): Promise<PhotoAlbum> {
  const res = await institutionClient.post<ApiResponse<PhotoAlbum>>("/albums", body);
  return res.data.data!;
}

export async function updateAlbum(id: string, body: { title: string; description?: string; coverImageUrl?: string; communityId?: string; yearGroups?: number[] }): Promise<PhotoAlbum> {
  const res = await institutionClient.put<ApiResponse<PhotoAlbum>>(`/albums/${id}`, body);
  return res.data.data!;
}

export async function deleteAlbum(id: string): Promise<void> {
  await institutionClient.delete(`/albums/${id}`);
}

export async function getAlbumPhotos(id: string, page = 1, pageSize = 100): Promise<PagedResult<AlbumPhoto>> {
  const res = await institutionClient.get<ApiResponse<PagedResult<AlbumPhoto>>>(`/albums/${id}/photos`, {
    params: { page, pageSize },
  });
  return res.data.data!;
}

export async function addAlbumPhotos(id: string, files: File[]): Promise<AddAlbumPhotosResult> {
  const fd = toFormData({ Photos: files });
  const res = await institutionClient.post<ApiResponse<AddAlbumPhotosResult>>(`/albums/${id}/photos`, fd, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function deleteAlbumPhoto(albumId: string, photoId: string): Promise<void> {
  await institutionClient.delete(`/albums/${albumId}/photos/${photoId}`);
}

// ─── Business Directory ─────────────────────────────────────────────────

export type BusinessListingStatus = "Pending" | "Approved" | "Rejected" | "Blacklisted";

export interface BusinessListingPendingChanges {
  businessName?: string | null;
  description?: string | null;
  logoUrl?: string | null;
  bannerUrl?: string | null;
  location?: string | null;
  phoneNumber?: string | null;
  email?: string | null;
  websiteUrl?: string | null;
  externalLinkUrl?: string | null;
}

export interface BusinessListing {
  id: string;
  memberId?: string | null;
  memberName?: string | null;
  memberEmail?: string | null;
  businessName: string;
  description: string;
  logoUrl?: string | null;
  bannerUrl?: string | null;
  location: string;
  phoneNumber?: string | null;
  email?: string | null;
  websiteUrl?: string | null;
  externalLinkUrl?: string | null;
  status: BusinessListingStatus;
  adminNotes?: string | null;
  isHiddenByMember: boolean;
  hasPendingEdit: boolean;
  pendingChanges?: BusinessListingPendingChanges | null;
  createdAt: string;
}

export interface BusinessListingBody {
  businessName: string;
  description: string;
  location: string;
  phoneNumber?: string;
  email?: string;
  websiteUrl?: string;
  externalLinkUrl?: string;
  logo?: File;
  banner?: File;
}

export async function getBusinessListings(status?: string, page = 1, pageSize = 20): Promise<PagedResult<BusinessListing>> {
  const res = await institutionClient.get<ApiResponse<PagedResult<BusinessListing>>>("/business-directory", {
    params: { page, pageSize, status: status || undefined },
  });
  return res.data.data!;
}

export async function getBusinessListing(id: string): Promise<BusinessListing> {
  const res = await institutionClient.get<ApiResponse<BusinessListing>>(`/business-directory/${id}`);
  return res.data.data!;
}

export async function createBusinessListing(body: BusinessListingBody): Promise<BusinessListing> {
  const res = await institutionClient.post<ApiResponse<BusinessListing>>("/business-directory", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function updateBusinessListing(id: string, body: BusinessListingBody): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function approveBusinessListing(id: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/approve`);
  return res.data.data!;
}

export async function rejectBusinessListing(id: string, adminNotes?: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/reject`, { adminNotes });
  return res.data.data!;
}

export async function approveBusinessListingEdit(id: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/approve-edit`);
  return res.data.data!;
}

export async function rejectBusinessListingEdit(id: string, adminNotes?: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/reject-edit`, { adminNotes });
  return res.data.data!;
}

export async function blacklistBusinessListing(id: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/blacklist`);
  return res.data.data!;
}

export async function unblacklistBusinessListing(id: string): Promise<BusinessListing> {
  const res = await institutionClient.put<ApiResponse<BusinessListing>>(`/business-directory/${id}/unblacklist`);
  return res.data.data!;
}

export async function deleteBusinessListing(id: string): Promise<void> {
  await institutionClient.delete(`/business-directory/${id}`);
}

// ─── Support tickets ─────────────────────────────────────────────────────

export interface SupportTicket {
  id: string;
  subject: string;
  severity: string;
  status: string;
  message: string;
  internalNote: string | null;
  createdAt: string;
  updatedAt: string | null;
}

export async function getSupportTickets(): Promise<SupportTicket[]> {
  const res = await institutionClient.get<ApiResponse<SupportTicket[]>>("/support-tickets");
  return res.data.data ?? [];
}

export async function createSupportTicket(body: { subject: string; severity?: string; message: string }): Promise<SupportTicket> {
  const res = await institutionClient.post<ApiResponse<SupportTicket>>("/support-tickets", body);
  return res.data.data!;
}

/** One settlement window's figure — an estimate from confirmed transactions, not a Paystack-confirmed settlement. */
export interface PayoutWindow {
  date: string;
  amount: number;
  transactionCount: number;
}

export interface PayoutForecast {
  payoutsConfigured: boolean;
  lastPayout: PayoutWindow;
  nextPayout: PayoutWindow;
}

export interface PayoutSourceTotal { source: string; amount: number; count: number }
export interface PayoutAccount { key: string; name: string; detail?: string | null }
export interface PayoutAccountTotal { key: string; name: string; amount: number; count: number }
export interface PayoutDay { date: string; amount: number; transactionCount: number; sources: PayoutSourceTotal[]; accounts: PayoutAccountTotal[] }
export interface PayoutHistory {
  payoutsConfigured: boolean;
  /** The main account plus every year group with its own approved account. */
  accountOptions: PayoutAccount[];
  /** "all", or the key of the one account the list is narrowed to. */
  account: string;
  days: PayoutDay[];
  totalAmount: number;
  /** There are payments from before this range, so a longer range would show more. */
  hasOlder: boolean;
  from: string;
  to: string;
}
export interface PayoutItem { source: string; account: string; title: string; payerName?: string | null; amount: number; confirmedAt: string }
/** `totalCount` is every payment in the day; `items` is the newest of them (up to 500). */
export interface PayoutDayDetail { date: string; amount: number; items: PayoutItem[]; totalCount: number }

/** SuperAdmin-only: what was paid out on each past payout day (newest first), over the last `days` calendar days. */
export async function getPayoutHistory(days = 30, account?: string, to?: string): Promise<PayoutHistory> {
  const res = await institutionClient.get<ApiResponse<PayoutHistory>>("/payouts/history", { params: { days, to, account: account && account !== "all" ? account : undefined } });
  return res.data.data!;
}

/** SuperAdmin-only: the individual payments that made up one payout day. */
export async function getPayoutDay(date: string, account?: string): Promise<PayoutDayDetail> {
  const res = await institutionClient.get<ApiResponse<PayoutDayDetail>>(`/payouts/history/${date}`, { params: { account: account && account !== "all" ? account : undefined } });
  return res.data.data!;
}

/** SuperAdmin-only — what Paystack should have already settled this working day, and what's accumulating toward the next one. */
export async function getPayoutForecast(): Promise<PayoutForecast> {
  const res = await institutionClient.get<ApiResponse<PayoutForecast>>("/payouts/forecast");
  return res.data.data!;
}


// ─── Content reports ─────────────────────────────────────────────────────────

export interface ContentReport {
  id: string;
  entityType: "ForumThread" | "ForumPost" | "MentorProfile" | "Job" | "BusinessListing" | "Spotlight" | "Introduction" | "Member";
  entityId: string;
  entityTitle: string;
  reason: string;
  details?: string | null;
  reporterName: string;
  status: "Open" | "ActionTaken" | "Dismissed";
  createdAt: string;
  reviewedByName?: string | null;
  reviewedAt?: string | null;
  resolutionNote?: string | null;
}

export async function getContentReports(page = 1, pageSize = 20, status?: string) {
  const res = await institutionClient.get<ApiResponse<PagedResult<ContentReport>>>("/contentreports", {
    params: { page, pageSize, status: status || undefined },
  });
  return res.data.data!;
}

export async function getOpenContentReportCount() {
  const res = await institutionClient.get<ApiResponse<number>>("/contentreports/open-count");
  return res.data.data ?? 0;
}

export async function reviewContentReport(id: string, body: { status: ContentReport["status"]; note?: string }) {
  const res = await institutionClient.patch<ApiResponse<ContentReport>>(`/contentreports/${id}`, body);
  return res.data.data!;
}


// ─── Institution Agreement ───────────────────────────────────────────────────

export interface AgreementStatus {
  currentVersion: string;
  accepted: boolean;
  acceptedVersion?: string | null;
  acceptedAt?: string | null;
  acceptedByName?: string | null;
  acceptedByTitle?: string | null;
  requiresAcceptance: boolean;
}

export async function getAgreementStatus() {
  const res = await institutionClient.get<ApiResponse<AgreementStatus>>("/agreement");
  return res.data.data!;
}

export async function acceptAgreement(body: { version: string; title: string }) {
  const res = await institutionClient.post<ApiResponse<AgreementStatus>>("/agreement/accept", body);
  return res.data.data!;
}

// ── Pledges ─────────────────────────────────────────────────────────────────
// Pledges are non-binding promises to give. Only administrators ever see them; members never see anyone else's.
// "collected" is real money; "pledgedTotal" and "outstandingTotal" are promises, and are kept apart on purpose.

export type PledgeState = "Pledged" | "PartPaid" | "Fulfilled" | "Overdue" | "Cancelled" | "WrittenOff";

export interface AdminPledge {
  id: string;
  memberId: string;
  memberName: string;
  amount: number;
  paid: number;
  outstanding: number;
  dueDate: string;
  state: PledgeState;
  note?: string | null;
  createdAt: string;
}

export interface CampaignPledges {
  collected: number;
  pledgedTotal: number;
  outstandingTotal: number;
  overdueCount: number;
  pledges: AdminPledge[];
}

export async function getCampaignPledges(campaignId: string): Promise<CampaignPledges> {
  const res = await institutionClient.get(`/pledges/campaign/${campaignId}`);
  return res.data.data!;
}

export async function remindPledge(id: string): Promise<void> {
  await institutionClient.post(`/pledges/${id}/remind`);
}

export async function updatePledge(id: string, body: { dueDate?: string; amount?: number; status?: "Open" | "Cancelled" | "WrittenOff"; note?: string }): Promise<void> {
  await institutionClient.patch(`/pledges/${id}`, body);
}

/** The engagement workspace: community health, what to do next, and this week's checklist. */
export interface HealthFactor { key: string; label: string; configuredWeight: number; effectiveWeight: number; score?: number; detail: string }
export interface EngagementRecommendation {
  id: string; ruleId: string; title: string; explanation: string; priority: "High" | "Medium" | "Low"; actionLabel: string; actionUrl: string;
  status: string; createdAt: string; expiresAt?: string; snoozedUntil?: string; resolvedAt?: string; resolvedByName?: string; assignedToId?: string; assignedToName?: string;
}
export interface EngagementChecklistItem { key: string; title: string; detail: string; actionUrl: string; done: boolean; automaticallyDone: boolean }
export interface EngagementDashboard {
  periodDays: number; generatedAt: string;
  health: { score?: number; previousScore?: number; classification: string; summary: string; factors: HealthFactor[] };
  activeMembers: number; pendingMembers: number;
  newMembers: { current: number; previous: number };
  activated: number; signedInLast7Days: number; signedInLast30Days: number;
  participants: { current: number; previous: number };
  retentionPercent?: number; dormant: number;
  contributionVolume: number; previousContributionVolume: number; contributors: number;
  upcomingEvents: number; activeCampaigns: number;
  weekly: { weekStart: string; newMembers: number; meaningfulActions: number }[];
  recommendations: EngagementRecommendation[]; checklist: EngagementChecklistItem[]; weekStart: string;
}
export interface HealthSnapshot { date: string; score?: number; classification: string; activeMembers: number; factors: HealthFactor[] }

export interface PendingWorkItem { key: string; label: string; count: number; actionUrl: string }
export async function getPendingWork(): Promise<PendingWorkItem[]> {
  const res = await institutionClient.get<ApiResponse<PendingWorkItem[]>>('/pendingwork');
  return res.data.data ?? [];
}
export async function getEngagementDashboard(days: number): Promise<EngagementDashboard> {
  const res = await institutionClient.get<ApiResponse<EngagementDashboard>>('/engagement/dashboard', { params: { days } });
  return res.data.data!;
}
export async function getHealthHistory(days: number): Promise<HealthSnapshot[]> {
  const res = await institutionClient.get<ApiResponse<HealthSnapshot[]>>('/engagement/health/history', { params: { days, limit: 60 } });
  return res.data.data ?? [];
}
export async function resolveRecommendation(id: string, action: "complete" | "dismiss" | "snooze", snoozeDays?: number) {
  const res = await institutionClient.post<ApiResponse<EngagementRecommendation>>(`/engagement/recommendations/${id}/resolve`, { action, snoozeDays });
  return res.data.data!;
}
export async function assignRecommendation(id: string, staffId: string | null) {
  const res = await institutionClient.post<ApiResponse<EngagementRecommendation>>(`/engagement/recommendations/${id}/assign`, { staffId });
  return res.data.data!;
}
export async function setChecklistItem(itemKey: string, done: boolean) {
  await institutionClient.put(`/engagement/checklist/${itemKey}`, { done });
}

/** Year groups and the ambassadors (scoped administrators) who look after them. */
export interface AmbassadorRef { staffId: string; name: string; active: boolean }
export interface CohortRow {
  year: number; activeMembers: number; pendingMembers: number; newMembers: number; activated: number; participants: number;
  invitationsRegistered: number; incompleteProfiles: number; ambassadors: AmbassadorRef[];
}
export interface AmbassadorRow {
  staffId: string; name: string; yearGroups: number[]; lastActiveAt?: string; daysSinceActive: number; active: boolean;
  tasksOpen: number; tasksCompleted: number; membersInScope: number; newMembersInScope: number;
}
export interface CohortsData { periodDays: number; cohorts: CohortRow[]; ambassadors: AmbassadorRow[]; cohortsWithMembers: number; cohortsCovered: number }
export interface AmbassadorWorkspace {
  name: string; yearGroups: number[]; cohorts: CohortsData;
  recentlyJoined: { name: string; year: number; joinedAt: string; profileIncomplete: boolean }[];
  tasks: EngagementRecommendation[];
}

export async function getCohorts(days: number): Promise<CohortsData> {
  const res = await institutionClient.get<ApiResponse<CohortsData>>('/engagement/cohorts', { params: { days } });
  return res.data.data!;
}
export async function getAmbassadorWorkspace(days = 30): Promise<AmbassadorWorkspace> {
  const res = await institutionClient.get<ApiResponse<AmbassadorWorkspace>>('/ambassador/workspace', { params: { days } });
  return res.data.data!;
}
export async function updateMyTask(id: string, action: "complete" | "snooze") {
  const res = await institutionClient.post<ApiResponse<EngagementRecommendation>>(`/ambassador/tasks/${id}/${action}`);
  return res.data.data!;
}

/** One calendar month's engagement report. Activity (what was done) and outcomes (what members did) are kept apart. */
export interface MonthFigures {
  month: string; newMembers: number; participants: number; meaningfulActions: number;
  amountCollected: number; contributors: number;
  eventsHeld: number; eventSignUps: number; newsPublished: number; opportunitiesShared: number;
  suggestionsRaised: number; suggestionsCompleted: number; suggestionsDismissed: number;
  healthStart?: number; healthEnd?: number; healthReadings: number;
}
export interface MonthlyReport {
  month: string; isCurrentMonth: boolean; current: MonthFigures; previous: MonthFigures;
  healthNow: EngagementDashboard["health"]; needsAttention: HealthFactor[]; nextActions: EngagementRecommendation[];
  cohorts: CohortRow[]; ambassadors: AmbassadorRow[];
}
export async function getMonthlyReport(month?: string): Promise<MonthlyReport> {
  const res = await institutionClient.get<ApiResponse<MonthlyReport>>('/engagement/monthly', { params: { month } });
  return res.data.data!;
}


// ─── Structure ───────────────────────────────────────────────────────────

export interface StructureAdmin {
  id: string;
  firstName: string;
  lastName: string;
  name: string;
  email: string;
  phone?: string | null;
  role: "SuperAdmin" | "ScopedAdmin" | string;
  isDisabled: boolean;
  yearGroups: number[];
  communityIds: string[];
  lastLoginAt?: string | null;
}
export interface StructureCohort { id: string; name: string; year: number; isActive: boolean; memberCount: number }
export interface StructureCommunity {
  id: string; name: string; isActive: boolean; memberCount: number; pendingCount: number;
  leaders: { memberId: string; name: string }[];
}
export interface InstitutionStructure {
  institutionName: string;
  logoUrl?: string | null;
  organizationType: "Alumni" | "Community" | string;
  cohortLabel?: string | null;
  cohortLabelPlural?: string | null;
  admins: StructureAdmin[];
  cohorts: StructureCohort[];
  communities: StructureCommunity[];
  membersWithoutGroup: number;
  yearsWithoutGroup: number[];
  adminsWithoutScope: string[];
  unmanagedCohortIds: string[];
  unmanagedCommunityIds: string[];
}

/** The whole institution in one read: administrators, groups, communities and who looks after what. */
export async function getStructure(): Promise<InstitutionStructure> {
  const res = await institutionClient.get<ApiResponse<InstitutionStructure>>("/structure");
  return res.data.data!;
}

// ─── Other institutions (switching) ───────────────────────────────────────

export interface StaffInstitution {
  institutionId: string;
  slug: string;
  name: string;
  logoUrl?: string | null;
  /** That institution's portal sign-in, with this administrator's email already filled in. */
  loginUrl: string;
}

/** Other institutions where this email also has an administrator account. Empty for most people. */
export async function getMyInstitutions(): Promise<StaffInstitution[]> {
  const res = await institutionClient.get<ApiResponse<StaffInstitution[]>>("/auth/institutions");
  return res.data.data ?? [];
}


// ─── Polls and elections ─────────────────────────────────────────────────────

export type PollState = "Draft" | "Scheduled" | "Open" | "Closed";
export type PollResultsMode = "Live" | "AfterClose" | "Manual";

export interface PollAspirantInput { name: string; details?: string; photoUrl?: string; memberId?: string }
export interface PollPositionInput { title: string; description?: string; aspirants: PollAspirantInput[] }
export interface SavePollBody {
  title: string;
  description?: string;
  opensAt: string;
  closesAt: string;
  yearGroups?: number[];
  communityId?: string;
  resultsMode: PollResultsMode;
  /** Leave out to keep the ballot as it is. Required to be left out once voting has started. */
  positions?: PollPositionInput[];
}

export interface PollListItem {
  id: string; title: string; status: "Draft" | "Published"; state: PollState; opensAt: string; closesAt: string;
  yearGroups?: number[] | null; communityId?: string | null; communityName?: string | null;
  resultsMode: PollResultsMode; resultsPublishedAt?: string | null;
  positionCount: number; voted: number; eligible: number; isArchived: boolean; canDelete: boolean;
}

export interface PollDetail {
  id: string; title: string; description?: string | null; status: "Draft" | "Published"; state: PollState;
  opensAt: string; closesAt: string; yearGroups?: number[] | null; communityId?: string | null; communityName?: string | null;
  resultsMode: PollResultsMode; resultsPublishedAt?: string | null; publishedAt?: string | null; isArchived: boolean;
  voted: number; eligible: number; locked: boolean; canDelete: boolean;
  positions: { id: string; title: string; description?: string | null; isYesNo: boolean; aspirants: { id: string; name: string; details?: string | null; photoUrl?: string | null; memberId?: string | null }[] }[];
}

export interface PollResults {
  pollId: string; title: string; state: PollState; voted: number; eligible: number;
  figuresAvailable: boolean; shownToMembers: boolean; resultsMode: PollResultsMode; resultsPublishedAt?: string | null; canPublish: boolean;
  positions: { positionId: string; title: string; isYesNo: boolean; totalVotes: number; abstained: number; yes: number; no: number; passed?: boolean | null; tied: boolean;
    options: { aspirantId: string; name: string; photoUrl?: string | null; votes: number; percent: number; leads: boolean }[] }[];
}

export async function getPolls(archived = false): Promise<PollListItem[]> {
  const res = await institutionClient.get<ApiResponse<PollListItem[]>>("/polls", { params: { archived } });
  return res.data.data ?? [];
}
export async function getPoll(id: string): Promise<PollDetail> {
  const res = await institutionClient.get<ApiResponse<PollDetail>>(`/polls/${id}`);
  return res.data.data!;
}
export async function createPoll(body: SavePollBody): Promise<PollDetail> {
  const res = await institutionClient.post<ApiResponse<PollDetail>>("/polls", body);
  return res.data.data!;
}
export async function updatePoll(id: string, body: SavePollBody): Promise<PollDetail> {
  const res = await institutionClient.put<ApiResponse<PollDetail>>(`/polls/${id}`, body);
  return res.data.data!;
}
export async function publishPoll(id: string): Promise<PollDetail> {
  const res = await institutionClient.post<ApiResponse<PollDetail>>(`/polls/${id}/publish`);
  return res.data.data!;
}
export async function unpublishPoll(id: string): Promise<PollDetail> {
  const res = await institutionClient.post<ApiResponse<PollDetail>>(`/polls/${id}/unpublish`);
  return res.data.data!;
}
export async function deletePoll(id: string): Promise<void> { await institutionClient.delete(`/polls/${id}`); }
export async function archivePoll(id: string, archived: boolean): Promise<PollDetail> {
  const res = await institutionClient.post<ApiResponse<PollDetail>>(`/polls/${id}/${archived ? "archive" : "restore"}`);
  return res.data.data!;
}
export async function getPollResults(id: string): Promise<PollResults> {
  const res = await institutionClient.get<ApiResponse<PollResults>>(`/polls/${id}/results`);
  return res.data.data!;
}
export async function publishPollResults(id: string): Promise<PollResults> {
  const res = await institutionClient.post<ApiResponse<PollResults>>(`/polls/${id}/publish-results`);
  return res.data.data!;
}

// ── Website builder ──────────────────────────────────────────────────────────

export interface WebsiteStatus {
  isLive: boolean;
  publishedAt?: string | null;
  publishedBy?: string | null;
  draftRevision: number;
  publishedRevision: number;
  hasUnpublishedChanges: boolean;
}

export interface WebsiteBrand { name: string; tagline?: string | null; primaryColor: string; secondaryColor?: string | null; logoUrl?: string | null; slug: string }

export interface WebsiteEditorData {
  status: WebsiteStatus;
  /** The saved draft, or null until the institution first opens the builder. */
  draft: import("@alumni/site").SiteDocument | null;
  brand: WebsiteBrand;
  disabledFeatures: string[];
}

export interface WebsiteVersion { id: string; revision: number; publishedAt: string; publishedBy: string }

export async function getWebsite() {
  const res = await institutionClient.get<ApiResponse<WebsiteEditorData>>("/website");
  return res.data.data!;
}

export async function saveWebsiteDraft(document: import("@alumni/site").SiteDocument, baseRevision: number) {
  const res = await institutionClient.put<ApiResponse<WebsiteStatus>>("/website/draft", { document, baseRevision });
  return res.data.data!;
}

export async function publishWebsite(revision: number) {
  const res = await institutionClient.post<ApiResponse<WebsiteStatus>>("/website/publish", { revision });
  return res.data.data!;
}

export async function unpublishWebsite() {
  const res = await institutionClient.post<ApiResponse<WebsiteStatus>>("/website/unpublish");
  return res.data.data!;
}

export async function getWebsiteVersions() {
  const res = await institutionClient.get<ApiResponse<WebsiteVersion[]>>("/website/versions");
  return res.data.data ?? [];
}

export async function restoreWebsiteVersion(versionId: string) {
  const res = await institutionClient.post<ApiResponse<WebsiteStatus>>(`/website/versions/${versionId}/restore`);
  return res.data.data!;
}

/** The institution's own items as the website would show them (same rules as the public site). */
export async function getWebsiteContent() {
  const res = await institutionClient.get<ApiResponse<import("@alumni/site").RawSiteData>>("/website/content");
  return res.data.data!;
}

// ── Leadership roles and posts ───────────────────────────────────────────────

export type LeadershipScopeType = "Institution" | "Batch" | "Community";

/** One thing a role can be allowed to do. The list comes from the server, so the screen never hardcodes it. */
export interface LeadershipPrivilege {
  key: string;
  label: string;
  description: string;
}

export interface LeadershipRole {
  id: string;
  name: string;
  privileges: string[];
  holderCount: number;
}

export interface LeadershipPost {
  id: string;
  memberId: string;
  memberName: string;
  profilePictureUrl?: string | null;
  graduationYear: number;
  roleId: string;
  /** The role's name. */
  title: string;
  privileges: string[];
  scopeType: LeadershipScopeType;
  scopeId: string;
  scopeName: string;
  createdAt: string;
}

export async function getLeadershipPrivileges() {
  const res = await institutionClient.get<ApiResponse<LeadershipPrivilege[]>>("/leadership/privileges");
  return res.data.data ?? [];
}

export async function getLeadershipRoles() {
  const res = await institutionClient.get<ApiResponse<LeadershipRole[]>>("/leadership/roles");
  return res.data.data ?? [];
}

export async function createLeadershipRole(body: { name: string; privileges: string[] }) {
  const res = await institutionClient.post<ApiResponse<LeadershipRole>>("/leadership/roles", body);
  return res.data.data!;
}

export async function updateLeadershipRole(id: string, body: { name: string; privileges: string[] }) {
  const res = await institutionClient.put<ApiResponse<LeadershipRole>>(`/leadership/roles/${id}`, body);
  return res.data.data!;
}

export async function deleteLeadershipRole(id: string): Promise<void> {
  await institutionClient.delete(`/leadership/roles/${id}`);
}

export async function getLeadership(params: { scopeType?: LeadershipScopeType; scopeId?: string; memberId?: string } = {}) {
  const res = await institutionClient.get<ApiResponse<LeadershipPost[]>>("/leadership", { params });
  return res.data.data ?? [];
}

export interface LeadershipSettings {
  groupMessagesPerDay: number;
  maxGroupMessagesPerDay: number;
}

/** How many messages one leader may send to the same group in a day. */
export async function getLeadershipSettings() {
  const res = await institutionClient.get<ApiResponse<LeadershipSettings>>("/leadership/settings");
  return res.data.data!;
}

export async function updateLeadershipSettings(body: { groupMessagesPerDay: number }) {
  const res = await institutionClient.put<ApiResponse<LeadershipSettings>>("/leadership/settings", body);
  return res.data.data!;
}

export async function appointLeader(body: { memberId: string; roleId: string; scopeType: LeadershipScopeType; scopeId?: string }) {
  const res = await institutionClient.post<ApiResponse<LeadershipPost>>("/leadership", body);
  return res.data.data!;
}

/** Gives a leader a different role in the same place, keeping their appointment. */
export async function changeLeaderRole(id: string, roleId: string) {
  const res = await institutionClient.put<ApiResponse<LeadershipPost>>(`/leadership/${id}/role`, { roleId });
  return res.data.data!;
}

export async function removeLeader(id: string): Promise<void> {
  await institutionClient.delete(`/leadership/${id}`);
}
