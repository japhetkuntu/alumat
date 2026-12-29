import { memberClient, publicMemberClient } from "@/lib/api-client";
import { BADGES } from "@/lib/badges";
import type { PagedResult, Campaign, Contribution, AlumniEvent, EventRegistration, Job, NewsPost, EventUpdates, ForumCategory, ForumThread, ForumPost, MentorProfile, MentorshipRequest, Resource, Member, YearGroupLeaderboardEntry, MemberBadge, Spotlight, Referral, ReferralInfo, ReferralLeaderboardEntry, ClassNote, NotificationPreference, NotificationItem, StoreProduct, StoreOrder, ServiceType, ServiceRequest } from "@/types";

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

// ── Departments ─────────────────────────────────────────────────────────────

export interface Department {
  id: string;
  name: string;
}

export async function getDepartments(): Promise<Department[]> {
  const res = await memberClient.get("/departments");
  return res.data.data ?? [];
}

// ── Batches (graduating-class year groups) ──────────────────────────────────

export interface Batch {
  id: string;
  name: string;
  year: number;
}

export async function getBatches(): Promise<Batch[]> {
  const res = await memberClient.get("/batches");
  return res.data.data ?? [];
}

// ── Auth / Profile ──────────────────────────────────────────────────────────

export interface MemberProfileResponse {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  phone?: string;
  memberNumber?: string;
  graduationYear: number;
  departmentId: string;
  departmentName?: string;
  program?: string;
  company?: string;
  jobTitle?: string;
  location?: string;
  linkedInUrl?: string;
  bio?: string;
  profilePictureUrl?: string;
  status: string;
  employmentStatus?: string;
  isMembershipActive?: boolean;
  membershipExpiry?: string;
  membershipYearsPaid?: number;
  lastMembershipPaidAt?: string;
  showOnAlumniMap?: boolean;
  mapLatitude?: number;
  mapLongitude?: number;
  /** Only month/day are ever used (Birthday Spotlight) — ISO date string, e.g. "1998-04-12". */
  dateOfBirth?: string;
  yearOfEntry?: number;
  house?: string;
  /** "Day" or "Boarding" */
  studentStatus?: string;
  prefectStatus?: string;
  clubsAndSocieties?: string[];
  leadershipRoles?: string[];
  achievements?: string;
  connectionType?: string;
  skills?: string[];
  interests?: string[];
  showEmailOnDirectory?: boolean;
  showPhoneOnDirectory?: boolean;
  showCompanyOnDirectory?: boolean;
  showBioOnDirectory?: boolean;
  /** Whether other members may ask this member for an introduction. */
  allowIntroductions?: boolean;
  /** Answers to the community's own registration questions, keyed by question id. */
  customFields?: Record<string, string> | null;
  /** Set for a while after registering through a partner onboarding link: where to send them back to, and what to tell them. */
  integrationBanner?: { portalName: string; redirectUrl: string; message: string; expiresAt: string } | null;
}

export interface MembershipStatusResponse {
  isMembershipActive: boolean;
  membershipExpiry?: string;
  membershipYearsPaid: number;
  lastMembershipPaidAt?: string;
  isCurrentYearPaid: boolean;
  hasArrears: boolean;
  arrearsCount: number;
  arrearsYears: number[];
  /** "DuesRequired" (default) or "ApprovedOnly" — the institution's active-member policy. */
  activePolicy: "DuesRequired" | "ApprovedOnly";
  /** Dues are paid for good. */
  isLifetime?: boolean;
  /** This year's dues can be paid by month. */
  isMonthly?: boolean;
}

export async function getMyProfile(): Promise<MemberProfileResponse> {
  const res = await memberClient.get("/auth/me");
  return res.data.data!;
}

export interface UpdateProfileBody {
  /** Answers to the community's own questions, as a JSON object string (the request is multipart). */
  customFieldsJson?: string;
  program?: string;
  company?: string;
  jobTitle?: string;
  location?: string;
  linkedInUrl?: string;
  bio?: string;
  phone?: string;
  employmentStatus?: string;
  showOnAlumniMap?: boolean;
  mapLatitude?: number;
  mapLongitude?: number;
  profilePicture?: File;
  /** ISO date string, e.g. "1998-04-12" — only month/day are ever used. */
  dateOfBirth?: string;
  yearOfEntry?: number;
  house?: string;
  /** "Day" or "Boarding" */
  studentStatus?: string;
  prefectStatus?: string;
  clubsAndSocieties?: string[];
  leadershipRoles?: string[];
  achievements?: string;
  connectionType?: string;
  skills?: string[];
  interests?: string[];
  showEmailOnDirectory?: boolean;
  showPhoneOnDirectory?: boolean;
  showCompanyOnDirectory?: boolean;
  showBioOnDirectory?: boolean;
  allowIntroductions?: boolean;
}

export async function updateMyProfile(body: UpdateProfileBody) {
  const res = await memberClient.put("/auth/me", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data;
}

export interface AlumniMapMember {
  id: string;
  firstName: string;
  lastName: string;
  location?: string;
  latitude: number;
  longitude: number;
  graduationYear: number;
  profilePictureUrl?: string;
}

export async function getAlumniMap(): Promise<AlumniMapMember[]> {
  const res = await memberClient.get("/directory/map");
  return res.data.data ?? [];
}

export async function changePassword(currentPassword: string, newPassword: string) {
  const res = await memberClient.put("/auth/changepassword", { currentPassword, newPassword });
  return res.data;
}

// ── Change email ────────────────────────────────────────────────────────────

export interface EmailChangeStatus {
  /** "None" when no change is in progress; "Current" while waiting for the code sent to the present address; "New" for the one sent to the new address. */
  step: "None" | "Current" | "New";
  newEmail: string | null;
  currentEmailHint: string;
  newEmailHint: string | null;
}

export async function getEmailChange(): Promise<EmailChangeStatus> {
  const res = await memberClient.get("/auth/email-change");
  return res.data.data;
}
export async function startEmailChange(newEmail: string): Promise<EmailChangeStatus> {
  const res = await memberClient.post("/auth/email-change/start", { newEmail });
  return res.data.data;
}
export async function resendEmailChangeCode(): Promise<EmailChangeStatus> {
  const res = await memberClient.post("/auth/email-change/resend");
  return res.data.data;
}
export async function confirmEmailChangeCurrent(code: string): Promise<EmailChangeStatus> {
  const res = await memberClient.post("/auth/email-change/confirm-current", { code });
  return res.data.data;
}
export async function confirmEmailChangeNew(code: string): Promise<{
  email: string;
  session: { user: import("@/types").AuthData; tokens: import("@/types").AuthTokens };
}> {
  const res = await memberClient.post("/auth/email-change/confirm-new", { code });
  return res.data.data;
}
export async function cancelEmailChange() {
  await memberClient.delete("/auth/email-change");
}
export async function undoEmailChange(token: string): Promise<string> {
  const res = await memberClient.post("/auth/email-change/undo", { token });
  return res.data.message ?? "Your previous email address has been restored.";
}

// ── Campaigns ───────────────────────────────────────────────────────────────

export async function getMyCampaigns(page = 1, pageSize = 20, communityId?: string): Promise<PagedResult<Campaign>> {
  const res = await memberClient.get("/campaigns", { params: { page, pageSize, communityId: communityId || undefined } });
  return res.data.data!;
}

export async function getCampaignById(campaignId: string): Promise<Campaign> {
  const res = await memberClient.get(`/campaigns/${campaignId}`);
  return res.data.data!;
}

/** Public — no auth required. Returns the active membership campaign for the current year, or null if none. */
export async function getCurrentMembershipCampaign(): Promise<Campaign | null> {
  const res = await publicMemberClient.get("/campaigns/membership/current");
  return res.data.data ?? null;
}

export interface CampaignUpdate {
  id: string;
  campaignId: string;
  body: string;
  imageUrl?: string | null;
  postedByName?: string | null;
  createdAt: string;
}

/** Newest first — progress updates the institution has posted on this campaign. Public, no auth required. */
export async function getCampaignUpdates(campaignId: string): Promise<CampaignUpdate[]> {
  const res = await publicMemberClient.get(`/campaigns/${campaignId}/updates`);
  return res.data.data ?? [];
}

export interface WallOfSupportEntry {
  name: string;
  contributedAt: string;
}

/** Names only, opted in by the giver — never amounts. Public, no auth required. */
export async function getWallOfSupport(campaignId: string): Promise<WallOfSupportEntry[]> {
  const res = await publicMemberClient.get(`/campaigns/${campaignId}/wall-of-support`);
  return res.data.data ?? [];
}

export async function getMyMembershipStatus(): Promise<MembershipStatusResponse> {
  const res = await memberClient.get("/contributions/membership/status");
  return res.data.data!;
}

export async function getMyCurrentYearUnpaidMembershipCampaigns(): Promise<Campaign[]> {
  const res = await memberClient.get("/contributions/membership/current-unpaid");
  return res.data.data ?? [];
}

export type DuesPlan = "Monthly" | "Yearly" | "Lifetime";

/** Where the member stands on one year of dues and every way they can still pay it, at their own rate. */
export interface DuesOptions {
  campaignId: string;
  year?: number;
  isLifetime: boolean;
  /** Nothing is owed right now. */
  isPaidUp: boolean;
  /** The whole year is covered. */
  isPaidInFull: boolean;
  paidThrough?: string;
  /** Months (1 to 12) still to pay, oldest first. */
  unpaidMonths: number[];
  monthsDueNow: number;
  /** Prices are absent when that way of paying isn't on offer. */
  monthlyAmount?: number;
  yearAmount?: number;
  lifetimeAmount?: number;
  isPensionerRate: boolean;
}

export async function getDuesOptions(campaignId: string): Promise<DuesOptions> {
  const res = await memberClient.get(`/contributions/membership/options/${campaignId}`);
  return res.data.data!;
}

export async function renewMembership(campaignId: string, callbackUrl: string, choice: { plan: DuesPlan; months: number } = { plan: "Yearly", months: 1 }) {
  const res = await memberClient.post("/contributions/membership/renew", { campaignId, years: 1, paymentMethod: "online", callbackUrl, ...choice });
  return res.data.data;
}

// ── Contributions ────────────────────────────────────────────────────────────

export async function getMyContributions(params?: { page?: number; pageSize?: number; campaignId?: string }): Promise<PagedResult<Contribution>> {
  const res = await memberClient.get("/contributions", { params });
  return res.data.data!;
}

export interface MyContributionSummary { totalPaid: number; totalPaidThisYear: number; paidCampaignIds: string[]; }

/** Server-side totals of confirmed payments — the home screen uses this instead of downloading every contribution to add them up. */
export async function getMyContributionSummary(): Promise<MyContributionSummary> {
  const res = await memberClient.get("/contributions/summary");
  return res.data.data!;
}

export interface InitiatePaystackBody { campaignId: string; amount: number; callbackUrl?: string; showOnWallOfSupport?: boolean; setupRecurringGiving?: boolean; }
export interface InitiatePaystackGuestBody { campaignId: string; amount: number; email: string; callbackUrl?: string; sharedByMemberId?: string; showOnWallOfSupport?: boolean; duesPlan?: DuesPlan; duesMonths?: number; }

export async function initiatePaystackPayment(body: InitiatePaystackBody) {
  const res = await memberClient.post("/contributions/paystack/initiate", body);
  return res.data.data!;
}

export async function initiatePaystackPaymentGuest(body: InitiatePaystackGuestBody) {
  const res = await memberClient.post("/contributions/paystack/initiate/guest", body);
  return res.data.data!;
}

export interface RecurringContribution {
  id: string;
  campaignId: string;
  campaignTitle?: string;
  amount: number;
  status: "Active" | "Paused" | "Cancelled" | "Failed";
  cardLast4?: string;
  cardType?: string;
  cardBank?: string;
  nextChargeDate: string;
  lastChargeAt?: string;
  lastChargeStatus?: string;
  createdAt: string;
}

export async function getMyRecurringGiving(): Promise<RecurringContribution[]> {
  const res = await memberClient.get("/contributions/recurring");
  return res.data.data!;
}

export async function cancelRecurringGiving(id: string) {
  const res = await memberClient.post(`/contributions/recurring/${id}/cancel`);
  return res.data.data!;
}

export async function verifyPaystackPayment(reference: string) {
  const res = await memberClient.get(`/contributions/paystack/verify/${reference}`);
  return res.data.data!;
}

export interface ContributionStatusResponse {
  reference: string;
  status: string;
  amount?: number;
  paymentMethod?: string;
  message?: string;
}

export async function getPaystackPaymentStatus(reference: string) {
  const res = await memberClient.get(`/contributions/paystack/status/${reference}`);
  return res.data.data as ContributionStatusResponse;
}

export interface ActivationStatusResponse {
  status: string;
  email?: string;
  memberNumber?: string;
  message?: string;
}

/** Public read-only status check for the membership activation callback page. No auth required, no side effects. */
export async function getActivationStatus(reference: string): Promise<ActivationStatusResponse> {
  const res = await publicMemberClient.get(`/contributions/paystack/activation-status/${reference}`);
  return res.data.data as ActivationStatusResponse;
}

export interface UploadProofBody { campaignId: string; transactionRef: string; notes?: string; }

export async function uploadContributionProof(body: UploadProofBody) {
  const res = await memberClient.post("/contributions/proof", body);
  return res.data;
}

// ── Events ───────────────────────────────────────────────────────────────────

export async function getEvents(page = 1, pageSize = 20, status?: string, communityId?: string, sortDir?: "asc" | "desc"): Promise<PagedResult<AlumniEvent>> {
  const res = await memberClient.get("/events", { params: { page, pageSize, status, communityId, sortDir } });
  return res.data.data!;
}

export async function getEventById(eventId: string): Promise<AlumniEvent> {
  const res = await memberClient.get(`/events/${eventId}`);
  return res.data.data!;
}

export async function rsvpEvent(eventId: string) {
  const res = await memberClient.post("/events/rsvp", { eventId });
  return res.data;
}

export async function cancelRsvp(eventId: string) {
  const res = await memberClient.delete(`/events/${eventId}/rsvp`);
  return res.data;
}

export async function getEventUpdates(eventId: string): Promise<EventUpdates> {
  const res = await memberClient.get(`/events/${eventId}/updates`);
  return res.data.data!;
}

export interface EventTicketCheckout { authorizationUrl?: string | null; reference: string }
export interface EventTicketStatus { reference: string; eventId: string; eventTitle?: string; status: "Pending" | "Successful" | "Failed"; amount?: number; optionName?: string; message: string }

/** Start paying for a seat at a paid event. The caller sends the member to authorizationUrl. */
export async function buyEventTicket(eventId: string, callbackUrl?: string, optionId?: string): Promise<EventTicketCheckout> {
  const res = await memberClient.post(`/events/${eventId}/ticket`, { callbackUrl, optionId });
  return res.data.data!;
}

export async function getEventTicketStatus(reference: string): Promise<EventTicketStatus> {
  const res = await memberClient.get(`/events/tickets/${reference}/status`);
  return res.data.data!;
}

export interface EventAttendee { id: string; name: string; photoUrl?: string | null; graduationYear?: number | null }
/** Total counts every seat taken. People leaves out the member asking and anyone there is a block with, and is capped by the server. */
export interface EventAttendees { total: number; people: EventAttendee[] }
export async function getEventAttendees(eventId: string): Promise<EventAttendees> {
  const res = await memberClient.get(`/events/${eventId}/attendees`);
  return res.data.data!;
}

/** The signed code behind the QR on the member's card. The server makes it good for ten minutes. */
export async function getMemberCardToken(): Promise<string> {
  const res = await memberClient.get("/membercard/token");
  return res.data.data!.token;
}

export async function getMyRsvps(status: "Confirmed" | "Cancelled" | "All" = "Confirmed"): Promise<EventRegistration[]> {
  const res = await memberClient.get("/events/my-rsvps", { params: { status } });
  return res.data.data!;
}

// ── Home ─────────────────────────────────────────────────────────────────────

export type HomeFeedKind = "MemberJoined" | "Spotlight" | "Birthday" | "ForumThread" | "MentorJoined" | "BusinessListed";

export interface HomeFeedItem {
  kind: HomeFeedKind;
  /** The thing to open (a forum thread, a business listing). Null where the kind links to a list page. */
  entityId?: string | null;
  personId: string;
  personName: string;
  personPhotoUrl?: string | null;
  personGraduationYear?: number | null;
  sameYearGroup: boolean;
  sameDepartment: boolean;
  title?: string | null;
  occurredAt: string;
}

export interface HomeFeed {
  /** When the member last opened home, before this visit. Null on their first visit. */
  lastSeenAt?: string | null;
  items: HomeFeedItem[];
}

export interface HomeModules {
  /** Feature keys that are switched on but have nothing in them for this member yet. */
  empty: string[];
  hasStoreOrders: boolean;
  /** How much each switched-on module holds that this member can see, capped at 100. Events are the upcoming ones (key "Events:Upcoming"). */
  counts?: Record<string, number>;
}

export async function getHomeFeed(): Promise<HomeFeed> {
  const res = await memberClient.get("/home/feed");
  return res.data.data!;
}

export async function getHomeModules(): Promise<HomeModules> {
  const res = await memberClient.get("/home/modules");
  return res.data.data!;
}

export async function markHomeSeen(): Promise<void> {
  await memberClient.post("/home/seen");
}

// ── Jobs ─────────────────────────────────────────────────────────────────────

export async function getJobs(
  page = 1,
  pageSize = 20,
  type?: string,
  search?: string,
  location?: string,
  postedAfter?: string,
  postedBefore?: string,
  communityId?: string,
): Promise<PagedResult<Job>> {
  const res = await memberClient.get("/jobs", {
    params: {
      page,
      pageSize,
      type: type || undefined,
      search: search || undefined,
      location: location || undefined,
      postedAfter: postedAfter || undefined,
      postedBefore: postedBefore || undefined,
      communityId: communityId || undefined,
    },
  });
  return res.data.data!;
}

export async function getJobById(jobId: string): Promise<Job> {
  const res = await memberClient.get(`/jobs/${jobId}`);
  return res.data.data!;
}

// ── News ─────────────────────────────────────────────────────────────────────

export async function getNewsPosts(page = 1, pageSize = 20, category?: string, search?: string, communityId?: string): Promise<PagedResult<NewsPost>> {
  const res = await memberClient.get("/news", { params: { page, pageSize, category: category || undefined, search: search || undefined, communityId: communityId || undefined } });
  return res.data.data!;
}

export async function getNewsPost(postId: string): Promise<NewsPost> {
  const res = await memberClient.get(`/news/${postId}`);
  return res.data.data!;
}

// ── Communities ───────────────────────────────────────────────────────────────

export interface Community {
  id: string;
  name: string;
  description?: string | null;
  coverImageUrl?: string | null;
  memberCount: number;
  myStatus: "Pending" | "Approved" | "Rejected" | null;
  myRole: "Member" | "Leader" | null;
  /** What the administrators call this group (Chapter, Committee…). */
  kind?: string | null;
}

export interface CommunityInviteInfo {
  communityId: string;
  communityName: string;
  referralCode: string;
  approvedMembers: number;
  pendingRequests: number;
  joinedViaInvites: number;
  joinedLast30Days: number;
}

export interface CommunityMember {
  memberId: string;
  name: string;
  profilePictureUrl?: string | null;
  role: "Member" | "Leader";
}

export interface JoinRequest {
  membershipId: string;
  memberId: string;
  memberName: string;
  profilePictureUrl?: string | null;
  requestedAt: string;
}

export async function getCommunities(): Promise<Community[]> {
  const res = await memberClient.get("/communities");
  return res.data.data ?? [];
}

export async function getMyCommunities(): Promise<Community[]> {
  const res = await memberClient.get("/communities/mine");
  return res.data.data ?? [];
}

export async function getCommunity(id: string): Promise<Community> {
  const res = await memberClient.get(`/communities/${id}`);
  return res.data.data!;
}

/** A community leader's own invite code and how the community is growing. Leaders only. */
export async function getCommunityInvite(id: string): Promise<CommunityInviteInfo> {
  const res = await memberClient.get(`/communities/${id}/invite`);
  return res.data.data!;
}

export async function joinCommunity(id: string) {
  const res = await memberClient.post(`/communities/${id}/join`);
  return res.data;
}

export async function leaveCommunity(id: string) {
  const res = await memberClient.delete(`/communities/${id}/membership`);
  return res.data;
}

export async function getCommunityMembers(id: string): Promise<CommunityMember[]> {
  const res = await memberClient.get(`/communities/${id}/members`);
  return res.data.data ?? [];
}

export async function getCommunityJoinRequests(id: string): Promise<JoinRequest[]> {
  const res = await memberClient.get(`/communities/${id}/join-requests`);
  return res.data.data ?? [];
}

export async function approveJoinRequest(communityId: string, membershipId: string) {
  const res = await memberClient.post(`/communities/${communityId}/join-requests/${membershipId}/approve`);
  return res.data;
}

export async function rejectJoinRequest(communityId: string, membershipId: string) {
  const res = await memberClient.post(`/communities/${communityId}/join-requests/${membershipId}/reject`);
  return res.data;
}

export async function removeCommunityMember(communityId: string, memberId: string) {
  const res = await memberClient.delete(`/communities/${communityId}/members/${memberId}`);
  return res.data;
}

// ── Forum ─────────────────────────────────────────────────────────────────────

export async function getForumCategories(): Promise<PagedResult<ForumCategory>> {
  const res = await memberClient.get("/forum/categories");
  return res.data.data!;
}

export async function getForumThreads(
  page = 1,
  pageSize = 20,
  categoryId?: string,
  search?: string,
  filter?: string,
  communityId?: string,
): Promise<PagedResult<ForumThread>> {
  const res = await memberClient.get("/forum/threads", {
    params: { page, pageSize, categoryId: categoryId || undefined, search: search || undefined, filter: filter || undefined, communityId: communityId || undefined },
  });
  return res.data.data!;
}

export async function getThreadPosts(threadId: string, page = 1, pageSize = 30): Promise<PagedResult<ForumPost>> {
  const res = await memberClient.get(`/forum/threads/${threadId}/posts`, { params: { page, pageSize } });
  return res.data.data!;
}

export async function getForumThread(threadId: string): Promise<ForumThread> {
  const res = await memberClient.get(`/forum/threads/${threadId}`);
  return res.data.data ?? res.data;
}

export interface CreateThreadBody { categoryId?: string; title: string; content: string; communityId?: string; }

export async function createThread(body: CreateThreadBody) {
  const res = await memberClient.post("/forum/threads", body);
  return res.data.data!;
}

export async function replyToThread(threadId: string, content: string) {
  const res = await memberClient.post(`/forum/threads/${threadId}/reply`, { content });
  return res.data;
}

/** Mark someone else's reply helpful, or take the mark back. Nobody is notified. */
export async function toggleHelpful(postId: string): Promise<{ marked: boolean; helpfulCount: number }> {
  const res = await memberClient.post(`/forum/posts/${postId}/helpful`);
  return res.data.data;
}

// ── Mentorship ───────────────────────────────────────────────────────────────

export async function getMentors(page = 1, pageSize = 20, search?: string): Promise<PagedResult<MentorProfile>> {
  const res = await memberClient.get("/mentorship/mentors", { params: { page, pageSize, search } });
  return res.data.data!;
}

export interface RegisterAsMentorBody {
  area: string;
  bio?: string;
  maxMentees?: number;
  contactLinkedInUrl?: string;
  contactPhoneNumber?: string;
}

export async function registerAsMentor(body: RegisterAsMentorBody) {
  const res = await memberClient.post("/mentorship/mentor-profile", body);
  return res.data;
}

export interface RequestMentorshipBody { mentorProfileId: string; area: string; message?: string; }

export async function requestMentorship(body: RequestMentorshipBody) {
  const res = await memberClient.post("/mentorship/requests", body);
  return res.data;
}

export async function getMyMentorshipRequests(page = 1, pageSize = 20): Promise<PagedResult<MentorshipRequest>> {
  const res = await memberClient.get("/mentorship/requests/mine", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getMyMentorProfile(): Promise<MentorProfile> {
  const res = await memberClient.get("/mentorship/mentor-profile/mine");
  return res.data.data!;
}

export async function getIncomingMentorshipRequests(page = 1, pageSize = 20): Promise<PagedResult<MentorshipRequest>> {
  const res = await memberClient.get("/mentorship/requests/incoming", { params: { page, pageSize } });
  return res.data.data!;
}

export async function acceptMentorshipRequest(requestId: string) {
  const res = await memberClient.put(`/mentorship/requests/${requestId}/accept`);
  return res.data;
}

export async function rejectMentorshipRequest(requestId: string) {
  const res = await memberClient.put(`/mentorship/requests/${requestId}/reject`);
  return res.data;
}

// ── File Uploads ─────────────────────────────────────────────────────────────

export async function uploadImage(file: File) {
  const formData = new FormData();
  formData.append("file", file);
  const res = await memberClient.post("/uploads/image", formData, {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data! as { url: string };
}

// ── Directory ────────────────────────────────────────────────────────────────

export interface DirectorySuggestion { member: Member; reasons: string[] }

/** A few members the caller probably knows (same groups, program or year), each with why. */
export async function getDirectorySuggestions(): Promise<DirectorySuggestion[]> {
  const res = await memberClient.get("/directory/suggestions");
  return res.data.data ?? [];
}

export async function searchDirectory(params?: { page?: number; pageSize?: number; search?: string; departmentId?: string; graduationYear?: number }): Promise<PagedResult<Member>> {
  const res = await memberClient.get("/directory", { params });
  return res.data.data!;
}

// ── Resources ────────────────────────────────────────────────────────────────

export async function getResources(
  page = 1,
  pageSize = 20,
  category?: string,
  search?: string,
  type?: string,
  addedAfter?: string,
  addedBefore?: string,
  communityId?: string,
): Promise<PagedResult<Resource>> {
  const res = await memberClient.get("/resources", {
    params: {
      page,
      pageSize,
      category: category || undefined,
      search: search || undefined,
      type: type || undefined,
      addedAfter: addedAfter || undefined,
      addedBefore: addedBefore || undefined,
      communityId: communityId || undefined,
    },
  });
  return res.data.data!;
}

export async function getResource(id: string): Promise<Resource> {
  const res = await memberClient.get(`/resources/${id}`);
  return res.data.data!;
}

export async function trackResourceDownload(id: string): Promise<void> {
  await memberClient.post(`/resources/${id}/download`);
}

// ── Leaderboard ──────────────────────────────────────────────────────────────

export async function getLeaderboard(): Promise<YearGroupLeaderboardEntry[]> {
  const res = await memberClient.get("/leaderboard");
  return res.data.data!;
}

// ── Badges ───────────────────────────────────────────────────────────────────

export async function getMyBadges(): Promise<MemberBadge[]> {
  const res = await memberClient.get("/badges");
  return res.data.data!;
}

/** What a badge is called to the member. The stored type is a code, not a title. */
export function badgeTitle(type: string): string {
  return BADGES[type]?.title ?? type.replace(/([A-Z])/g, " $1").trim();
}

export async function getBadgeProgress(): Promise<{ badgeType: string; current: number; target: number }[]> {
  const res = await memberClient.get("/badges/progress");
  return res.data.data!;
}

export async function evaluateBadges(): Promise<MemberBadge[]> {
  const res = await memberClient.post("/badges/evaluate");
  return res.data.data!;
}

// ── Spotlights ───────────────────────────────────────────────────────────────

export async function getSpotlights(page = 1, pageSize = 10): Promise<PagedResult<Spotlight>> {
  const res = await memberClient.get("/spotlights", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getSpotlight(id: string): Promise<Spotlight> {
  const res = await memberClient.get(`/spotlights/${id}`);
  return res.data.data!;
}

export async function submitSpotlight(data: { title: string; story: string; imageUrl?: string }): Promise<Spotlight> {
  const res = await memberClient.post("/spotlights", data);
  return res.data.data!;
}

export async function getMySpotlights(): Promise<Spotlight[]> {
  const res = await memberClient.get("/spotlights/mine");
  return res.data.data!;
}

// ── Referrals ────────────────────────────────────────────────────────────────

export async function getReferralInfo(): Promise<ReferralInfo> {
  const res = await memberClient.get("/referrals");
  return res.data.data!;
}

/** The server's answer is the same whether or not the address is already a member's, so show it as it comes. */
export async function sendReferralInvite(email: string): Promise<string> {
  const res = await memberClient.post("/referrals/invite", { email });
  return res.data.message ?? "Invitation sent.";
}

export async function getMyReferrals(): Promise<Referral[]> {
  const res = await memberClient.get("/referrals/list");
  return res.data.data!;
}

export async function getReferralLeaderboard(): Promise<ReferralLeaderboardEntry[]> {
  const res = await memberClient.get("/referrals/leaderboard");
  return res.data.data!;
}

// ── Class Notes ──────────────────────────────────────────────────────────────

export async function getClassNotes(page = 1, pageSize = 20, communityId?: string): Promise<PagedResult<ClassNote>> {
  const res = await memberClient.get("/classnotes", { params: { page, pageSize, communityId: communityId || undefined } });
  return res.data.data!;
}

export async function createClassNote(data: { content: string; imageUrl?: string; communityId?: string }): Promise<ClassNote> {
  const res = await memberClient.post("/classnotes", data);
  return res.data.data!;
}

export async function toggleClassNoteLike(classNoteId: string): Promise<{ liked: boolean; likeCount: number }> {
  const res = await memberClient.post(`/classnotes/${classNoteId}/like`);
  return res.data.data!;
}

export async function deleteClassNote(classNoteId: string): Promise<void> {
  await memberClient.delete(`/classnotes/${classNoteId}`);
}

// ── Notification Preferences ─────────────────────────────────────────────────

export async function getNotificationPreferences(): Promise<NotificationPreference> {
  const res = await memberClient.get("/notificationpreferences");
  return res.data.data!;
}

export async function updateNotificationPreferences(data: Omit<NotificationPreference, "id">): Promise<NotificationPreference> {
  const res = await memberClient.put("/notificationpreferences", data);
  return res.data.data!;
}

// ── Other communities (switching) ───────────────────────────────────────────

export interface SwitchTarget {
  institutionId: string;
  slug: string;
  name: string;
  logoUrl?: string | null;
  /** The community's own member portal address. */
  portalUrl: string;
}

/** Other communities where this email has an active, verified account. Empty for most people. */
export async function getMyInstitutions(): Promise<SwitchTarget[]> {
  const res = await memberClient.get("/auth/institutions");
  return res.data.data ?? [];
}

/** The address to open (carrying a one-time code valid for a minute) to continue as this person in another community. */
export async function startInstitutionSwitch(institutionId: string): Promise<string> {
  const res = await memberClient.post("/auth/switch", { institutionId });
  return res.data.data.url as string;
}

// ── In-app Notifications ────────────────────────────────────────────────────

export async function getNotifications(page = 1, pageSize = 20): Promise<PagedResult<NotificationItem>> {
  const res = await memberClient.get("/notifications", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getUnreadNotificationCount(): Promise<number> {
  const res = await memberClient.get("/notifications/unread-count");
  return res.data.data ?? 0;
}

/** Unread counts bucketed by nav section, for jobs/events/forum badges in the bottom nav and sidebar. */
export async function getUnreadNotificationsByCategory(): Promise<{ jobs: number; events: number; forum: number }> {
  const res = await memberClient.get("/notifications/unread-by-category");
  return res.data.data ?? { jobs: 0, events: 0, forum: 0 };
}

export async function markNotificationRead(id: string): Promise<void> {
  await memberClient.put(`/notifications/${id}/read`);
}

export async function markAllNotificationsRead(): Promise<void> {
  await memberClient.put("/notifications/read-all");
}

// ── Push Subscriptions ──────────────────────────────────────────────────────

export async function getVapidPublicKey(): Promise<string> {
  const res = await publicMemberClient.get("/pushsubscriptions/vapid-public-key");
  return res.data.data?.publicKey ?? "";
}

export async function postPushSubscription(sub: PushSubscriptionJSON): Promise<void> {
  await memberClient.post("/pushsubscriptions", {
    endpoint: sub.endpoint,
    keys: { p256dh: sub.keys?.p256dh, auth: sub.keys?.auth },
    userAgent: typeof navigator !== "undefined" ? navigator.userAgent : undefined,
  });
}

export async function deletePushSubscription(payload: { endpoint: string }): Promise<void> {
  await memberClient.delete("/pushsubscriptions", { data: payload });
}

// ── Store ────────────────────────────────────────────────────────────────────

export interface CartItem {
  productId: string;
  quantity: number;
  /** Set only for products with variants; identifies the exact variant purchased. */
  variantId?: string;
  /** Answers to the product's buyer questions (non-File), keyed by question key. */
  answers?: Record<string, string>;
  /** Answers to the product's delivery questions (non-File), keyed by question key. */
  deliveryAnswers?: Record<string, string>;
}

export interface StoreCheckoutResponse {
  authorizationUrl?: string | null;
  reference: string;
}

export interface StoreOrderStatusResponse {
  reference: string;
  status: string;
  amount?: number;
  message: string;
}

export async function getStoreProducts(page = 1, pageSize = 20): Promise<PagedResult<StoreProduct>> {
  const res = await memberClient.get("/store/products", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getStoreProduct(id: string): Promise<StoreProduct> {
  const res = await memberClient.get(`/store/products/${id}`);
  return res.data.data!;
}

/**
 * files: keyed "{itemIndex}:{details|delivery}:{questionKey}". Sent as multipart (cart as a JSON string
 * plus one file part per key) only when there are files; otherwise a plain JSON body.
 */
export async function checkoutStoreCart(items: CartItem[], callbackUrl?: string, files: Record<string, File> = {}): Promise<StoreCheckoutResponse> {
  const entries = Object.entries(files);
  if (entries.length === 0) {
    const res = await memberClient.post("/store/checkout", { items, callbackUrl });
    return res.data.data!;
  }
  const fd = new FormData();
  fd.append("cartJson", JSON.stringify({ items, callbackUrl }));
  entries.forEach(([key, file]) => fd.append(key, file));
  const res = await memberClient.post("/store/checkout", fd, { headers: { "Content-Type": "multipart/form-data" } });
  return res.data.data!;
}

export async function getStoreOrderStatus(reference: string): Promise<StoreOrderStatusResponse> {
  const res = await memberClient.get(`/store/orders/${reference}/status`);
  return res.data.data!;
}

export async function getMyStoreOrders(page = 1, pageSize = 20): Promise<PagedResult<StoreOrder>> {
  const res = await memberClient.get("/store/orders", { params: { page, pageSize } });
  return res.data.data!;
}

// ── Alumni Services ──────────────────────────────────────────────────────────

export interface ServiceRequestCheckoutResponse {
  authorizationUrl?: string | null;
  requestId: string;
  reference?: string | null;
}

export interface ServiceRequestStatusResponse {
  reference: string;
  paymentStatus: string;
  amount?: number;
  message: string;
}

export async function getServiceTypes(page = 1, pageSize = 20): Promise<PagedResult<ServiceType>> {
  const res = await memberClient.get("/services/types", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getServiceType(id: string): Promise<ServiceType> {
  const res = await memberClient.get(`/services/types/${id}`);
  return res.data.data!;
}

/** answers: fieldKey -> value for every non-File field. files: fieldKey -> File for every File-type field. */
export async function createServiceRequest(serviceTypeId: string, answers: Record<string, string>, files: Record<string, File>, callbackUrl?: string): Promise<ServiceRequestCheckoutResponse> {
  const fd = new FormData();
  fd.append("serviceTypeId", serviceTypeId);
  fd.append("answersJson", JSON.stringify(answers));
  if (callbackUrl) fd.append("callbackUrl", callbackUrl);
  Object.entries(files).forEach(([key, file]) => fd.append(key, file));
  const res = await memberClient.post("/services/requests", fd, { headers: { "Content-Type": "multipart/form-data" } });
  return res.data.data!;
}

export async function getServiceRequestStatus(reference: string): Promise<ServiceRequestStatusResponse> {
  const res = await memberClient.get(`/services/requests/${reference}/status`);
  return res.data.data!;
}

export async function getMyServiceRequests(page = 1, pageSize = 20): Promise<PagedResult<ServiceRequest>> {
  const res = await memberClient.get("/services/requests", { params: { page, pageSize } });
  return res.data.data!;
}

// ── Photo Albums ─────────────────────────────────────────────────────────────

export interface PhotoAlbum {
  id: string;
  title: string;
  description?: string;
  coverImageUrl?: string;
  photoCount: number;
  createdAt: string;
}

export interface AlbumPhoto {
  id: string;
  url: string;
  caption?: string;
  createdAt: string;
}

export async function getAlbums(page = 1, pageSize = 20): Promise<PagedResult<PhotoAlbum>> {
  const res = await memberClient.get("/albums", { params: { page, pageSize } });
  return res.data.data!;
}

export async function getAlbum(id: string): Promise<PhotoAlbum> {
  const res = await memberClient.get(`/albums/${id}`);
  return res.data.data!;
}

export async function getAlbumPhotos(albumId: string, page = 1, pageSize = 30): Promise<PagedResult<AlbumPhoto>> {
  const res = await memberClient.get(`/albums/${albumId}/photos`, { params: { page, pageSize } });
  return res.data.data!;
}

// ── Business Directory ──────────────────────────────────────────────────────

export type BusinessListingStatus = "Pending" | "Approved" | "Rejected" | "Blacklisted";

export interface BusinessListingPendingChanges {
  businessName?: string;
  description?: string;
  logoUrl?: string;
  bannerUrl?: string;
  location?: string;
  phoneNumber?: string;
  email?: string;
  websiteUrl?: string;
  externalLinkUrl?: string;
}

export interface BusinessListing {
  id: string;
  /** Null when this listing was created directly by an admin. */
  memberId?: string;
  memberName?: string;
  memberEmail?: string;
  businessName: string;
  description: string;
  logoUrl?: string;
  bannerUrl?: string;
  location: string;
  phoneNumber?: string;
  email?: string;
  websiteUrl?: string;
  externalLinkUrl?: string;
  status: BusinessListingStatus;
  adminNotes?: string;
  isHiddenByMember: boolean;
  hasPendingEdit: boolean;
  /** Only populated when hasPendingEdit is true — the proposed values awaiting admin approval. */
  pendingChanges?: BusinessListingPendingChanges;
}

export async function getBusinessListings(page = 1, pageSize = 20, search?: string): Promise<PagedResult<BusinessListing>> {
  const res = await memberClient.get("/business-directory", { params: { page, pageSize, search: search || undefined } });
  return res.data.data!;
}

export async function getBusinessListing(id: string): Promise<BusinessListing> {
  const res = await memberClient.get(`/business-directory/${id}`);
  return res.data.data!;
}

/** A member has at most one listing. The backend's GET /mine returns a list (regardless of status/hidden-state) — this collapses it to the single listing, or null when the member has none. */
export async function getMyBusinessListing(): Promise<BusinessListing | null> {
  const res = await memberClient.get("/business-directory/mine");
  const listings = (res.data.data ?? []) as BusinessListing[];
  return listings[0] ?? null;
}

export interface SubmitBusinessListingBody {
  businessName: string;
  description: string;
  location: string;
  phoneNumber?: string;
  email?: string;
  websiteUrl?: string;
  externalLinkUrl?: string;
  logo?: File | null;
  banner?: File | null;
}

export async function submitBusinessListing(body: SubmitBusinessListingBody): Promise<BusinessListing> {
  const res = await memberClient.post("/business-directory", toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

/** If the listing is Approved, this creates a pending edit awaiting admin approval instead of going live immediately. Submitting again while an edit is already pending overwrites that proposal. Blocked (400) while Blacklisted. */
export async function updateMyBusinessListing(id: string, body: SubmitBusinessListingBody): Promise<BusinessListing> {
  const res = await memberClient.put(`/business-directory/${id}`, toFormData(body), {
    headers: { "Content-Type": "multipart/form-data" },
  });
  return res.data.data!;
}

export async function hideMyBusinessListing(id: string): Promise<BusinessListing> {
  const res = await memberClient.put(`/business-directory/${id}/hide`);
  return res.data.data!;
}

export async function unhideMyBusinessListing(id: string): Promise<BusinessListing> {
  const res = await memberClient.put(`/business-directory/${id}/unhide`);
  return res.data.data!;
}

/** Only allowed while Status is Pending. */
export async function deleteMyBusinessListing(id: string): Promise<void> {
  await memberClient.delete(`/business-directory/${id}`);
}


// ── Reporting ────────────────────────────────────────────────────────────────

export type ReportableType = "Member" | "ForumThread" | "MentorProfile" | "Job" | "BusinessListing" | "Spotlight";
export const REPORT_REASONS = ["Scam or fraud", "Harassment or abuse", "False or misleading", "Inappropriate content", "Other"] as const;

export async function reportContent(body: { entityType: ReportableType; entityId: string; entityTitle?: string; reason: string; details?: string }) {
  const res = await memberClient.post("/reports", body);
  return res.data;
}

export async function deleteMyAccount(confirmation: string) {
  const res = await memberClient.post("/auth/me/delete", { confirmation });
  return res.data;
}

// ── Pledges ─────────────────────────────────────────────────────────────────
// A pledge is a non-binding intention to give to a fundraiser by a date. It moves no money, and a member only
// ever sees their own pledges here — never anyone else's, and never a pledged total.

export type PledgeState = "Pledged" | "PartPaid" | "Fulfilled" | "Overdue" | "Cancelled" | "WrittenOff";

export interface MemberPledge {
  id: string;
  campaignId: string;
  campaignTitle: string;
  amount: number;
  paid: number;
  outstanding: number;
  dueDate: string;
  state: PledgeState;
  createdAt: string;
}

export async function getMyPledges(): Promise<MemberPledge[]> {
  const res = await memberClient.get("/pledges");
  return res.data.data ?? [];
}

export async function createPledge(data: { campaignId: string; amount: number; dueDate: string }): Promise<MemberPledge> {
  const res = await memberClient.post("/pledges", data);
  return res.data.data!;
}

export async function cancelPledge(id: string): Promise<void> {
  await memberClient.delete(`/pledges/${id}`);
}

export interface NextStep { key: string; title: string; detail: string; actionLabel: string; actionUrl: string }
export async function getNextSteps(): Promise<NextStep[]> {
  const res = await memberClient.get("/home/next-steps");
  return res.data.data ?? [];
}

export interface SuggestOpportunity { title: string; company: string; location: string; type: string; description?: string; applyUrl?: string; deadline?: string }
export async function suggestOpportunity(body: SuggestOpportunity) {
  const res = await memberClient.post("/jobs/suggest", { ...body, deadline: body.deadline || undefined, applyUrl: body.applyUrl || undefined });
  return res.data;
}

// ── Polls and elections ──────────────────────────────────────────────────────

export type MemberPollState = "Draft" | "Scheduled" | "Open" | "Closed";

export interface MemberPollListItem {
  id: string; title: string; description?: string | null; state: MemberPollState; opensAt: string; closesAt: string;
  audience: string; positionCount: number; hasVoted: boolean; resultsVisible: boolean;
}

export interface MemberPollAspirant { id: string; name: string; details?: string | null; photoUrl?: string | null; memberId?: string | null }
export interface MemberPollPosition { id: string; title: string; description?: string | null; isYesNo: boolean; aspirants: MemberPollAspirant[] }
export interface MemberPollDetail {
  id: string; title: string; description?: string | null; state: MemberPollState; opensAt: string; closesAt: string; audience: string;
  hasVoted: boolean; votedAt?: string | null; canVote: boolean; resultsVisible: boolean; positions: MemberPollPosition[];
}

export interface MemberPollResults {
  pollId: string; title: string; state: MemberPollState; voted: number; eligible: number;
  positions: { positionId: string; title: string; isYesNo: boolean; totalVotes: number; abstained: number; yes: number; no: number; passed?: boolean | null; tied: boolean;
    options: { aspirantId: string; name: string; photoUrl?: string | null; votes: number; percent: number; leads: boolean }[] }[];
}

export type BallotChoiceBody = { positionId: string; aspirantId?: string | null; choice: "Candidate" | "Yes" | "No" | "Abstain" };

export async function getMemberPolls(): Promise<MemberPollListItem[]> {
  const res = await memberClient.get("/polls");
  return res.data.data ?? [];
}
export async function getMemberPoll(id: string): Promise<MemberPollDetail> {
  const res = await memberClient.get(`/polls/${id}`);
  return res.data.data!;
}
export async function castBallot(id: string, choices: BallotChoiceBody[]): Promise<void> {
  await memberClient.post(`/polls/${id}/vote`, { choices });
}
export async function getMemberPollResults(id: string): Promise<MemberPollResults> {
  const res = await memberClient.get(`/polls/${id}/results`);
  return res.data.data!;
}


// ── Introductions: ask a member to be introduced, then chat privately once they accept ──────────────

export interface IntroPerson { id: string; name: string; photoUrl?: string | null; graduationYear?: number | null; /** Job title and company, only when the member shows their company. */ headline?: string | null }
/** "none" (can ask), "pending" (asked, no reply yet), "incoming" (they asked me), "connected", "unavailable" or "self". */
export interface IntroState {
  /** "resumable": a conversation I ended and can reopen. "blocked": I blocked them. "unavailable" never says why. */
  state: "none" | "pending" | "incoming" | "connected" | "resumable" | "reconnectable" | "blocked" | "unavailable" | "self";
  introductionId?: string | null;
  /** When my pending request was sent. */
  askedAt?: string | null;
}
/** How a conversation stands for me: "open", "ended", "blocked" (I blocked them) or "unavailable" (no reason shown). */
export type IntroCondition = "open" | "ended" | "blocked" | "unavailable";
export interface IntroItem {
  id: string; status: "Pending" | "Accepted" | "Declined" | "Withdrawn" | "Ended"; mine: boolean; other: IntroPerson;
  reason?: string | null; createdAt: string; lastMessagePreview?: string | null; lastMessageAt?: string | null; unread: boolean; lastMessageMine?: boolean; condition?: IntroCondition; endedByMe?: boolean;
  /** For a request: the earlier, ended conversation it would reopen (accepting brings that same chat back). */
  reopensIntroductionId?: string | null;
}
export interface IntroMessage { id: string; mine: boolean; body: string; createdAt: string }
export interface IntroDetail {
  item: IntroItem; canSend: boolean; messages: IntroMessage[];
  /** When the other member last opened the conversation. */ otherReadAt?: string | null;
  /** Older messages exist than the ones loaded (scroll up for them). */ hasMoreBefore?: boolean;
  /** More new messages exist than fit in this reply (ask again from the last one). */ hasMoreAfter?: boolean;
}
/** One page of a list, newest activity first. Pass `nextCursor` back for the page after; it is null on the last page. */
export interface IntroPage { items: IntroItem[]; nextCursor?: string | null }
export type IntroBox = "chats" | "archived" | "incoming" | "sent";
export interface IntroSummary { unreadChats: number; incomingRequests: number; archivedChats?: number }

export const INTRO_REASON_MIN = 10;
export const INTRO_REASON_MAX = 300;
export const INTRO_MESSAGE_MAX = 2000;

export async function getIntroState(memberId: string): Promise<IntroState> {
  const res = await memberClient.get(`/introductions/with/${memberId}`);
  return res.data.data!;
}
export async function requestIntroduction(memberId: string, reason: string): Promise<IntroState> {
  const res = await memberClient.post("/introductions", { memberId, reason });
  return res.data.data!;
}
export async function getIntroductions(box: IntroBox, opts: { cursor?: string | null; q?: string; limit?: number } = {}): Promise<IntroPage> {
  const res = await memberClient.get("/introductions", { params: { box, cursor: opts.cursor || undefined, q: opts.q || undefined, limit: opts.limit } });
  return res.data.data!;
}
/** Whether this member has ever asked anyone to connect, or been connected: three one-row reads. Used to decide who still needs to be shown how. */
export async function hasAnyIntroduction(): Promise<boolean> {
  const [chats, sent, archived] = await Promise.all([
    getIntroductions("chats", { limit: 1 }), getIntroductions("sent", { limit: 1 }), getIntroductions("archived", { limit: 1 }),
  ]);
  return chats.items.length + sent.items.length + archived.items.length > 0;
}
export async function getIntroSummary(): Promise<IntroSummary> {
  const res = await memberClient.get("/introductions/summary");
  return res.data.data!;
}
/** The newest page; or, with `before`, the page of older messages; or, with `after`, what is newer than that message. */
export async function getIntroduction(id: string, after?: string, before?: string, limit?: number): Promise<IntroDetail> {
  const res = await memberClient.get(`/introductions/${id}`, { params: { after, before, limit } });
  return res.data.data!;
}
export const answerIntroduction = (id: string, accept: boolean): Promise<{ data?: { introductionId?: string } }> => memberClient.post(`/introductions/${id}/${accept ? "accept" : "decline"}`).then((r) => r.data);
export const withdrawIntroduction = (id: string) => memberClient.post(`/introductions/${id}/withdraw`).then((r) => r.data);
export const endIntroduction = (id: string) => memberClient.post(`/introductions/${id}/end`).then((r) => r.data);
export const resumeIntroduction = (id: string) => memberClient.post(`/introductions/${id}/resume`).then((r) => r.data);
export async function sendIntroMessage(id: string, body: string): Promise<IntroMessage> {
  const res = await memberClient.post(`/introductions/${id}/messages`, { body });
  return res.data.data!;
}
export const reportIntroduction = (id: string, reason: string, details?: string) => memberClient.post(`/introductions/${id}/report`, { reason, details }).then((r) => r.data);
// With introductions on, blocking goes through them so open conversations on both sides refresh at once. That address is closed when
// the feature is off, and /blocks does the same block without the refresh.
const blocksPath = (introductionsOn: boolean) => (introductionsOn ? "/introductions/blocks" : "/blocks");
export const blockMember = (memberId: string, introductionsOn = true) => memberClient.post(blocksPath(introductionsOn), { memberId }).then((r) => r.data);
export const unblockMember = (memberId: string, introductionsOn = true) => memberClient.delete(`${blocksPath(introductionsOn)}/${memberId}`).then((r) => r.data);
export async function getBlockedMembers(): Promise<IntroPerson[]> {
  const res = await memberClient.get("/blocks");
  return res.data.data!;
}

// ── Leadership ──────────────────────────────────────────────────────────────

export interface LeadershipPost {
  id: string;
  memberId: string;
  memberName: string;
  profilePictureUrl?: string | null;
  jobTitle?: string | null;
  title: string;
  scopeType: "Institution" | "Batch" | "Community";
  scopeId: string;
  scopeName: string;
}

/** Who leads one year group or community. */
export async function getLeaders(scopeType: LeadershipPost["scopeType"], scopeId: string): Promise<LeadershipPost[]> {
  const res = await memberClient.get("/leadership", { params: { scopeType, scopeId } });
  return res.data.data ?? [];
}

/** The titles held by the given members, for labelling the people in a list. */
export async function getLeadershipOf(memberIds: string[]): Promise<LeadershipPost[]> {
  if (memberIds.length === 0) return [];
  const res = await memberClient.get("/leadership", { params: { memberIds: memberIds.join(",") } });
  return res.data.data ?? [];
}

export interface MyRole {
  postId: string;
  roleName: string;
  scopeType: "Institution" | "Batch" | "Community";
  scopeId: string;
  scopeName: string;
  privileges: { key: string; label: string; description: string }[];
}

/** The roles the member holds, with what each one lets them do. */
export async function getMyRoles(): Promise<MyRole[]> {
  const res = await memberClient.get("/leadership/mine");
  return res.data.data ?? [];
}

/** Pictures travel as files, so the leader's forms are sent as forms: text as text, files as files, lists as repeated fields. */
function toForm(data: object): FormData {
  const fd = new FormData();
  for (const [key, value] of Object.entries(data)) {
    if (value === undefined || value === null) continue;
    if (value instanceof File) fd.append(key, value);
    else if (Array.isArray(value)) value.forEach((v) => (v instanceof File ? fd.append(key, v) : fd.append(key, String(v))));
    else fd.append(key, String(value));
  }
  return fd;
}
const FORM = { headers: { "Content-Type": "multipart/form-data" }, timeout: 0 } as const;

/** The pictures and videos a leader can attach. Files are new uploads; the URLs are pictures an edited item already has and is keeping. */
export interface GroupMediaInput {
  bannerImage?: File | null;
  removeBanner?: boolean;
  images?: File[];
  existingImageUrls?: string[];
  youtubeVideoUrls?: string[];
}

// ── Managing a group as its leader ──────────────────────────────────────────

export interface ManageGroup {
  scopeType: "Batch" | "Community";
  scopeId: string;
  name: string;
  roleNames: string[];
  /** Keys: ManageMembers, MessageGroup, ManageEvents, PostNews, PostJobs, ShareResources, ManageFundraisers, ViewGiving, ViewReport. */
  privileges: string[];
  /** How many people are waiting for this leader to approve them. */
  pendingCount: number;
  /** Groups only, and only for a leader who approves members: whether anyone who asks to join is let in at once. Absent otherwise. */
  autoApproveMembers?: boolean | null;
}

export interface GroupSummary {
  name: string;
  totalMembers: number;
  newLast30Days: number;
  activeLast30Days: number;
  profileCompletionPercent: number;
  pendingRequests: number;
}

export interface GroupMember {
  memberId: string;
  name: string;
  profilePictureUrl?: string | null;
  jobTitle?: string | null;
  status: "Active" | "Pending";
  joinedAt: string;
  /** A waiting request can be approved. */
  canDecide: boolean;
  /** Only a community's request can be declined by its leader; a year group's registration is declined by administrators. */
  canDecline: boolean;
}

const groupPath = (g: Pick<ManageGroup, "scopeType" | "scopeId">) => `/manage/groups/${g.scopeType}/${encodeURIComponent(g.scopeId)}`;

export async function getManageGroups(): Promise<ManageGroup[]> {
  const res = await memberClient.get("/manage/groups");
  return res.data.data ?? [];
}

/** What each section of a group's management area holds, for the numbers on its tabs. A section the leader's roles don't include is null. */
export interface ManageCounts {
  members: number | null;
  waiting: number | null;
  events: number | null;
  news: number | null;
  jobs: number | null;
  links: number | null;
  fundraisers: number | null;
}

export async function getManageCounts(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<ManageCounts> {
  const res = await memberClient.get(`${groupPath(g)}/counts`);
  return res.data.data;
}

export async function getGroupSummary(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<GroupSummary> {
  const res = await memberClient.get(`${groupPath(g)}/summary`);
  return res.data.data;
}

export async function getGroupMembers(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<GroupMember[]> {
  const res = await memberClient.get(`${groupPath(g)}/members`);
  return res.data.data ?? [];
}

export async function decideJoinRequest(g: Pick<ManageGroup, "scopeType" | "scopeId">, memberId: string, approve: boolean): Promise<void> {
  await memberClient.post(`${groupPath(g)}/members/${memberId}/decision`, { approve });
}

export async function setGroupAutoApprove(g: Pick<ManageGroup, "scopeType" | "scopeId">, autoApproveMembers: boolean): Promise<void> {
  await memberClient.put(`${groupPath(g)}/auto-approve`, { autoApproveMembers });
}

export async function messageGroup(g: Pick<ManageGroup, "scopeType" | "scopeId">, text: string, channels: ("Email" | "Sms")[] = []): Promise<{ recipients: number }> {
  const res = await memberClient.post(`${groupPath(g)}/message`, { text, channels });
  return res.data.data;
}

/** Which extra ways of reaching the group the platform has switched on for this community. The notification and phone alert always go. */
export async function getMessageChannels(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<{ email: boolean; sms: boolean; recipients: number; leftToday: number; perDay: number }> {
  const res = await memberClient.get(`${groupPath(g)}/channels`);
  return res.data.data;
}

/** One message already sent to a group, by any leader who may message it. */
export interface GroupMessageHistoryItem {
  id: string;
  senderName: string;
  text: string;
  recipients: number;
  sentAt: string;
  isMine: boolean;
}

/** What has been sent to the group, newest first, so a leader doesn't repeat what was just said. */
export async function getMessageHistory(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<GroupMessageHistoryItem[]> {
  const res = await memberClient.get(`${groupPath(g)}/messages`);
  return res.data.data ?? [];
}

/** A leader gives up one of their own roles. They stay a member; the administrators can see it and appoint someone else. */
export async function stepDownFromRole(postId: string): Promise<void> {
  await memberClient.post(`/leadership/mine/${encodeURIComponent(postId)}/step-down`);
}

export interface GroupEvent {
  bannerImageUrl?: string | null;
  imageUrls?: string[] | null;
  youtubeVideoUrls?: string[] | null;
  googleLocationUrl?: string | null;
  id: string;
  title: string;
  description?: string | null;
  venue: string;
  startDate: string;
  endDate?: string | null;
  capacity?: number | null;
  rsvpCount: number;
  status: string;
  canEdit: boolean;
}

export interface SaveGroupEvent extends GroupMediaInput {
  googleLocationUrl?: string;
  title: string;
  description?: string;
  venue: string;
  startDate: string;
  endDate?: string | null;
  capacity?: number | null;
}

export async function getGroupEvents(g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<GroupEvent[]> {
  const res = await memberClient.get(`${groupPath(g)}/events`);
  return res.data.data ?? [];
}

export async function createGroupEvent(g: Pick<ManageGroup, "scopeType" | "scopeId">, body: SaveGroupEvent): Promise<GroupEvent> {
  const res = await memberClient.post(`${groupPath(g)}/events`, toForm(body), FORM);
  return res.data.data;
}

export async function updateGroupEvent(g: Pick<ManageGroup, "scopeType" | "scopeId">, id: string, body: SaveGroupEvent): Promise<GroupEvent> {
  const res = await memberClient.put(`${groupPath(g)}/events/${id}`, toForm(body), FORM);
  return res.data.data;
}

export async function cancelGroupEvent(g: Pick<ManageGroup, "scopeType" | "scopeId">, id: string): Promise<void> {
  await memberClient.post(`${groupPath(g)}/events/${id}/cancel`);
}

export interface GroupNews { id: string; title: string; content: string; category: string; publishedAt?: string | null; canEdit: boolean; imageUrls?: string[] | null; youtubeVideoUrls?: string[] | null }
export interface SaveGroupNews extends GroupMediaInput { title: string; content: string; category?: string }
export interface GroupJob { id: string; title: string; company: string; location: string; type: string; description?: string | null; applyUrl?: string | null; deadline?: string | null; status: string; canEdit: boolean; bannerImageUrl?: string | null }
export interface SaveGroupJob extends GroupMediaInput { title: string; company: string; location: string; type: string; description?: string; applyUrl?: string; deadline?: string | null }
export interface GroupResource { id: string; title: string; description?: string | null; category: string; externalUrl: string; canEdit: boolean; bannerImageUrl?: string | null }
export interface SaveGroupResource extends GroupMediaInput { title: string; description?: string; category?: string; externalUrl: string }

type Scope = Pick<ManageGroup, "scopeType" | "scopeId">;

export const getGroupNews = async (g: Scope): Promise<GroupNews[]> => (await memberClient.get(`${groupPath(g)}/news`)).data.data ?? [];
export const createGroupNews = async (g: Scope, b: SaveGroupNews): Promise<GroupNews> => (await memberClient.post(`${groupPath(g)}/news`, toForm(b), FORM)).data.data;
export const updateGroupNews = async (g: Scope, id: string, b: SaveGroupNews): Promise<GroupNews> => (await memberClient.put(`${groupPath(g)}/news/${id}`, toForm(b), FORM)).data.data;
export const deleteGroupNews = async (g: Scope, id: string): Promise<void> => { await memberClient.delete(`${groupPath(g)}/news/${id}`); };

export const getGroupJobs = async (g: Scope): Promise<GroupJob[]> => (await memberClient.get(`${groupPath(g)}/jobs`)).data.data ?? [];
export const createGroupJob = async (g: Scope, b: SaveGroupJob): Promise<GroupJob> => (await memberClient.post(`${groupPath(g)}/jobs`, toForm(b), FORM)).data.data;
export const updateGroupJob = async (g: Scope, id: string, b: SaveGroupJob): Promise<GroupJob> => (await memberClient.put(`${groupPath(g)}/jobs/${id}`, toForm(b), FORM)).data.data;
export const closeGroupJob = async (g: Scope, id: string): Promise<void> => { await memberClient.post(`${groupPath(g)}/jobs/${id}/close`); };

export const getGroupResources = async (g: Scope): Promise<GroupResource[]> => (await memberClient.get(`${groupPath(g)}/resources`)).data.data ?? [];
export const createGroupResource = async (g: Scope, b: SaveGroupResource): Promise<GroupResource> => (await memberClient.post(`${groupPath(g)}/resources`, toForm(b), FORM)).data.data;
export const updateGroupResource = async (g: Scope, id: string, b: SaveGroupResource): Promise<GroupResource> => (await memberClient.put(`${groupPath(g)}/resources/${id}`, toForm(b), FORM)).data.data;
export const deleteGroupResource = async (g: Scope, id: string): Promise<void> => { await memberClient.delete(`${groupPath(g)}/resources/${id}`); };

export interface GroupCampaign {
  id: string; title: string; description?: string | null; targetAmount: number; amountPerMember: number; deadline: string; status: string;
  collectedAmount: number; paidCount: number; canEdit: boolean; canSeeGiving: boolean; bannerImageUrl?: string | null; youtubeVideoUrl?: string | null;
}
export interface SaveGroupCampaign extends GroupMediaInput { title: string; description?: string; targetAmount: number; amountPerMember: number; deadline: string }
export interface GroupGift { giverName: string; giverPhotoUrl?: string | null; amount: number; status: string; method: string; givenAt: string }

export const getGroupCampaigns = async (g: Pick<ManageGroup, "scopeType" | "scopeId">): Promise<GroupCampaign[]> => (await memberClient.get(`${groupPath(g)}/campaigns`)).data.data ?? [];
export const createGroupCampaign = async (g: Pick<ManageGroup, "scopeType" | "scopeId">, b: SaveGroupCampaign): Promise<GroupCampaign> => (await memberClient.post(`${groupPath(g)}/campaigns`, toForm(b), FORM)).data.data;
export const updateGroupCampaign = async (g: Pick<ManageGroup, "scopeType" | "scopeId">, id: string, b: SaveGroupCampaign): Promise<GroupCampaign> => (await memberClient.put(`${groupPath(g)}/campaigns/${id}`, toForm(b), FORM)).data.data;
export const closeGroupCampaign = async (g: Pick<ManageGroup, "scopeType" | "scopeId">, id: string): Promise<void> => { await memberClient.post(`${groupPath(g)}/campaigns/${id}/close`); };
export const getGroupGifts = async (g: Pick<ManageGroup, "scopeType" | "scopeId">, id: string): Promise<GroupGift[]> => (await memberClient.get(`${groupPath(g)}/campaigns/${id}/gifts`)).data.data ?? [];
