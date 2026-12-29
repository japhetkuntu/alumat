// ─── Common / API ────────────────────────────────────────────────────────────

export interface ApiResponse<T> {
  message: string;
  code: number;
  subCode: string;
  data: T | null;
  errors?: ErrorResponse[] | null;
}

export interface ErrorResponse {
  field: string;
  errorMessage: string;
}

export interface PagedResult<T> {
  pageIndex: number;
  pageSize: number;
  count: number;
  totalCount: number;
  totalPages: number;
  lowerBoundSize: number;
  upperBoundSize: number;
  results: T[];
}

export interface BaseFilter {
  page?: number;
  pageSize?: number;
  sortColumn?: string;
  sortDir?: string;
  search?: string;
}

// ─── Auth ─────────────────────────────────────────────────────────────────────

export type UserRole = "SuperAdmin" | "Admin" | "Member";
export type MemberStatus = "Pending" | "Active" | "Suspended" | "Banned" | "Blocked";

export interface AuthData {
  id: string;
  email: string;
  name: string;
  /** The API returns these two, not a combined name, so `name` is often empty: read them through the layout's display name. */
  firstName?: string;
  lastName?: string;
  role: UserRole;
  graduationYear?: number;
}

export interface LoginRequest {
  email: string;
  password: string;
}

export interface RegisterRequest {
  firstName: string;
  lastName: string;
  email: string;
  password: string;
  phone?: string;
  graduationYear: number;
  departmentId: string;
}

export interface AuthTokens {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
}

// ─── Department / Faculty ─────────────────────────────────────────────────────

export interface Faculty {
  id: string;
  name: string;
  createdAt: string;
}

export interface Department {
  id: string;
  name: string;
  facultyId: string;
  faculty?: Faculty;
  createdAt: string;
}

// ─── Member ───────────────────────────────────────────────────────────────────

export interface Member {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  phone?: string;
  graduationYear: number;
  departmentId: string;
  department?: Department;
  profilePictureUrl?: string;
  status: MemberStatus;
  role: UserRole;
  createdAt: string;
  // membership fields
  isMembershipActive?: boolean;
  membershipExpiry?: string;
  membershipYearsPaid?: number;
  lastMembershipPaidAt?: string;
  // profile fields (populated in directory / profile responses)
  company?: string;
  jobTitle?: string;
  location?: string;
  linkedInUrl?: string;
  bio?: string;
  departmentName?: string;
  employmentStatus?: string;
  // admin-facing fields
  memberNumber?: string;
  isEmailVerified?: boolean;
  rejectionCount?: number;
  banReason?: string;
}

export type MemberFilter = BaseFilter & {
  status?: MemberStatus;
  departmentId?: string;
  graduationYear?: number;
};

export interface AdminUser {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  role: UserRole;
  graduationYear?: number;
  isDisabled?: boolean;
  createdAt: string;
}

export interface CreateAdminRequest {
  firstName: string;
  lastName: string;
  email: string;
  password: string;
  role: UserRole;
  graduationYear?: number;
}

export interface UpdateAdminRequest {
  firstName: string;
  lastName: string;
  role: UserRole;
  graduationYear?: number;
  isDisabled?: boolean;
}

// ─── Campaign ─────────────────────────────────────────────────────────────────

export type CampaignStatus = "Draft" | "Active" | "Closed" | "Completed" | "Archived";

export interface Campaign {
  id: string;
  /** Set when this campaign belongs to a specific Community rather than the whole institution. */
  communityId?: string | null;
  communityName?: string | null;
  title: string;
  description?: string;
  targetAmount: number;
  amountPerMember: number;
  pensionerAmountPerMember?: number;
  /** Dues only: the price of one month and of a lifetime. Absent when that way of paying isn't offered. */
  monthlyAmount?: number;
  pensionerMonthlyAmount?: number;
  /** Dues only: the first month (1 to 12) owed when paying monthly. */
  monthlyFromMonth?: number;
  lifetimeAmount?: number;
  pensionerLifetimeAmount?: number;
  deadline: string;
  status: CampaignStatus;
  collectedAmount: number;
  paidCount: number;
  yearGroups?: number[];
  createdAt: string;
  bannerImageUrl?: string;
  youtubeVideoUrl?: string;
  allowManualPayments: boolean;
  /** Whether this fundraiser takes pledges; the pledge card is shown only when it does. */
  allowPledges?: boolean;
  /** Pledge first, then pay: only members with an open pledge can pay. */
  pledgeOnly?: boolean;
  /** Who may still pay once the deadline has passed. */
  afterDeadline?: "Everyone" | "PledgersOnly" | "Nobody";
  /** Who may pay right now: anyone, only members paying off an open pledge, or nobody. */
  givingAccess?: "Anyone" | "PledgersOnly" | "Nobody";
  /** Whether new pledges are being taken right now (pledges on, still running, deadline not passed). */
  takesPledges?: boolean;
  bankAccount?: {
    accountNumber: string;
    accountName: string;
    bankName: string;
    branch: string;
  };
  mobileMoneyAccount?: {
    mobileMoneyNumber: string;
    name: string;
    provider: string;
  };
  isMembershipCampaign?: boolean;
  membershipYear?: number;
  totalEligibleMembers?: number;
}

export interface CreateCampaignRequest {
  title: string;
  description: string;
  targetAmount: number;
  amountPerMember: number;
  deadline: string;
}

export type CampaignFilter = BaseFilter & {
  status?: CampaignStatus;
};

// ─── Contribution ─────────────────────────────────────────────────────────────

export type ContributionStatus = "Pending" | "Successful" | "Rejected";
export type ContributionMethod = "Manual" | "Paystack" | "MobileMoney" | "BankTransfer";

// User-facing label for a payment method — keeps processor names like
// "Paystack" out of anything a member reads while leaving the underlying
// API value untouched.
const CONTRIBUTION_METHOD_LABELS: Record<ContributionMethod, string> = {
  Manual: "Manual",
  Paystack: "Online payment",
  MobileMoney: "Mobile Money",
  BankTransfer: "Bank Transfer",
};

export function contributionMethodLabel(method: ContributionMethod | string): string {
  return CONTRIBUTION_METHOD_LABELS[method as ContributionMethod] ?? method;
}

export interface Contribution {
  id: string;
  campaignId: string;
  campaignTitle?: string;
  memberId: string;
  memberName?: string;
  memberEmail?: string;
  memberProfilePictureUrl?: string;
  memberNumber?: string;
  amount: number;
  paymentMethod: ContributionMethod;
  status: ContributionStatus;
  transactionRef?: string;
  notes?: string;
  /** Dues only: how it was paid, and what it covers in words, e.g. "January to March". */
  duesPlan?: "Monthly" | "Yearly" | "Lifetime";
  duesPeriod?: string;
  confirmedAt?: string;
  createdAt: string;
}

export interface InitiateContributionRequest {
  campaignId: string;
  amount: number;
  callbackUrl: string;
}

export interface InitiateContributionResponse {
  authorizationUrl: string;
  reference: string;
  contributionId: string;
}

export interface ManualPaymentRequest {
  campaignId: string;
  memberId: string;
  amount: number;
  paidAt: string;
  notes?: string;
}

export type ContributionFilter = BaseFilter & {
  campaignId?: string;
  memberId?: string;
  status?: ContributionStatus;
  method?: ContributionMethod;
};

// ─── Job ──────────────────────────────────────────────────────────────────────

export type JobType = "Full-time" | "Part-time" | "Contract" | "Internship";
export type JobStatus = "Active" | "Closed" | "Draft";

export interface Job {
  id: string;
  communityId?: string | null;
  communityName?: string | null;
  postedBy: string;
  title: string;
  company: string;
  location: string;
  type: JobType;
  description?: string;
  applyUrl?: string;
  deadline?: string;
  status: JobStatus;
  yearGroups?: number[];
  createdAt: string;
  bannerImageUrl?: string;
}

export type JobFilter = BaseFilter & {
  type?: JobType;
  status?: JobStatus;
  location?: string;
};

// ─── Event ────────────────────────────────────────────────────────────────────

export type EventStatus = "Upcoming" | "Ongoing" | "Completed" | "Cancelled";

/** One way to RSVP to a paid event, with its own price, for example "Attendance only" or "With certificate". */
export interface EventPriceOption {
  id: string;
  name: string;
  description?: string | null;
  price: number;
  isActive: boolean;
}

export interface AlumniEvent {
  id: string;
  communityId?: string | null;
  communityName?: string | null;
  title: string;
  description?: string;
  startDate: string;
  endDate?: string;
  venue: string;
  capacity?: number;
  isTicketed: boolean;
  /** The lowest RSVP price on sale: "from" this amount when there are several. */
  ticketPrice?: number;
  /** The ways to RSVP and what each costs (only those on sale). */
  priceOptions?: EventPriceOption[];
  status: EventStatus;
  yearGroups?: number[];
  rsvpCount: number;
  /** The organiser stopped taking new RSVPs and ticket sales. Seats already taken stay. */
  registrationClosed?: boolean;
  createdAt: string;
  bannerImageUrl?: string;
  imageUrls?: string[];
  youtubeVideoUrls?: string[];
  googleLocationUrl?: string;
}

export type EventUpdateBlockType = "Text" | "Images" | "Video" | "Link" | "Files";

export interface EventUpdateItem { url: string; name: string; sizeBytes: number; contentType?: string }

/** One part of an update. Which fields are used depends on the type. */
export interface EventUpdateBlock {
  id: string;
  type: EventUpdateBlockType;
  heading?: string;
  text?: string;
  url?: string;
  label?: string;
  items: EventUpdateItem[];
}

export interface EventUpdate {
  id: string;
  eventId: string;
  title: string;
  category: string;
  isPinned: boolean;
  blocks: EventUpdateBlock[];
  createdAt: string;
  updatedAt?: string;
}

/** People with a seat get the updates. Everyone else gets only how many there are and of what kind, never any content. */
export interface EventUpdates {
  locked: boolean;
  count: number;
  categories: { category: string; count: number }[];
  updates: EventUpdate[];
}

export interface EventRegistration {
  id: string;
  eventId: string;
  eventTitle?: string;
  memberId: string;
  memberName?: string;
  memberEmail?: string;
  memberProfilePictureUrl?: string;
  status: "Confirmed" | "Cancelled";
  createdAt: string;
  updatedAt?: string;
  /** The ticket price paid, or absent for a free RSVP. Never includes any fee. */
  amountPaid?: number;
  /** Which RSVP price this ticket was bought at. */
  priceOptionName?: string;
  paidAt?: string;
}

// ─── News ─────────────────────────────────────────────────────────────────────

export type NewsStatus = "Draft" | "Published" | "Archived";

export interface NewsPost {
  id: string;
  communityId?: string | null;
  communityName?: string | null;
  authorId: string;
  authorName?: string;
  title: string;
  content: string;
  category: string;
  isPinned: boolean;
  status: NewsStatus;
  yearGroups?: number[];
  publishedAt?: string;
  createdAt: string;
  imageUrls?: string[];
  youtubeVideoUrls?: string[];
}

// ─── Forum ────────────────────────────────────────────────────────────────────

export interface ForumCategory {
  id: string;
  name: string;
  description?: string;
  sortOrder?: number;
  createdAt: string;
}

export interface ForumThread {
  id: string;
  categoryId: string;
  categoryName?: string;
  communityId?: string | null;
  communityName?: string | null;
  authorId: string;
  authorName?: string;
  authorProfilePictureUrl?: string;
  title: string;
  isPinned: boolean;
  isClosed: boolean;
  replyCount: number;
  createdAt: string;
  /** The start of the opening post, plain text. */
  excerpt?: string | null;
  lastActivityAt?: string | null;
  lastReplyByName?: string | null;
}

export interface ForumPost {
  id: string;
  threadId: string;
  authorId: string;
  authorName?: string;
  authorProfilePictureUrl?: string;
  content: string;
  createdAt: string;
  /** How many members marked this reply helpful. */
  helpfulCount?: number;
  markedHelpfulByMe?: boolean;
}

// ─── Mentorship ───────────────────────────────────────────────────────────────

export type MentorProfileStatus = "Pending" | "Approved" | "Rejected";

export interface MentorProfile {
  id: string;
  memberId: string;
  memberName?: string;
  memberProfilePictureUrl?: string;
  area: string;
  bio?: string;
  yearGroups?: number[];
  maxMentees: number;
  currentMenteeCount: number;
  status: MentorProfileStatus;
  createdAt: string;
  /** Only present when explicitly requested (e.g. viewing your own mentor profile). */
  contactLinkedInUrl?: string;
  contactPhoneNumber?: string;
}

export type MentorshipStatus = "Pending" | "Accepted" | "Rejected" | "Completed";

export interface MentorshipRequest {
  id: string;
  mentorProfileId: string;
  mentorProfileName?: string;
  menteeId: string;
  menteeName?: string;
  menteeProfilePictureUrl?: string;
  area: string;
  message?: string;
  status: MentorshipStatus;
  createdAt: string;
  /** Only present once this request is Accepted — the matched mentor's contact info. */
  contactLinkedInUrl?: string;
  contactPhoneNumber?: string;
}

// ─── Resource ─────────────────────────────────────────────────────────────────

export interface Resource {
  id: string;
  communityId?: string | null;
  communityName?: string | null;
  title: string;
  description?: string;
  category: string;
  type: "File" | "Link";
  fileUrl?: string;
  externalUrl?: string;
  yearGroups?: number[];
  uploadedBy?: string;
  downloadCount?: number;
  createdAt: string;
  bannerImageUrl?: string;
}

// ─── Dashboard ────────────────────────────────────────────────────────────────

export interface AdminDashboardStats {
  totalMembers: number;
  pendingApprovals: number;
  activeMembers: number;
  activeCampaigns: number;
  totalContributions: number;
  totalAmountCollected: number;
  upcomingEvents: number;
  openJobs: number;
}

export interface MemberDashboardStats {
  totalContributions: number;
  amountContributed: number;
  activeCampaigns: number;
  upcomingEvents: number;
}

// ─── Engagement Features ──────────────────────────────────────────────────────

export interface YearGroupLeaderboardEntry {
  yearGroup: number;
  totalMembers: number;
  membershipPaidCount: number;
  membershipRate: number;
  /** Null when fewer than three of the year group's members have given: the total would be their own giving. */
  totalContributed: number | null;
  eventAttendanceCount: number;
}

export interface MemberBadge {
  id: string;
  memberId: string;
  memberName?: string;
  badgeType: string;
  description?: string;
  earnedAt: string;
  createdAt: string;
}

export interface SpotlightCoCelebrant {
  memberId: string;
  name: string;
  profilePictureUrl?: string;
}

export interface Spotlight {
  id: string;
  memberId: string;
  memberName?: string;
  memberProfilePictureUrl?: string;
  memberGraduationYear?: number;
  title: string;
  story: string;
  imageUrl?: string;
  status: "Pending" | "Approved" | "Rejected";
  featuredMonth?: string;
  createdAt: string;
  /** "Manual" (the original admin/self-submitted flow) or "Birthday" (system-generated). */
  type?: "Manual" | "Birthday";
  /** Only present (and only ever non-empty) on a "Birthday" spotlight covering several members who share a birthday — memberName/memberId above is just the first of them. */
  coCelebrants?: SpotlightCoCelebrant[];
}

export interface Referral {
  id: string;
  referrerId: string;
  referrerName?: string;
  referredEmail: string;
  referredMemberId?: string;
  referredMemberName?: string;
  status: "Pending" | "Registered" | "MembershipPaid";
  createdAt: string;
}

export interface ReferralInfo {
  referralCode: string;
  totalReferrals: number;
  registeredReferrals: number;
  pendingReferrals: number;
  membershipPaidReferrals: number;
  points: number;
  /** Null if this member has never earned a point yet — "not ranked" rather than a rank number. */
  rank: number | null;
  hasReferrerBadge: boolean;
}

export interface ReferralLeaderboardEntry {
  rank: number;
  memberId: string;
  name: string;
  profilePictureUrl?: string | null;
  points: number;
  totalReferrals: number;
  membershipPaidReferrals: number;
}

export interface ClassNote {
  id: string;
  authorId: string;
  authorName?: string;
  authorProfilePictureUrl?: string;
  yearGroup: number;
  content: string;
  imageUrl?: string;
  likeCount: number;
  isLikedByMe: boolean;
  createdAt: string;
}

export interface NotificationPreference {
  id: string;
  membershipReminders: boolean;
  campaignAlerts: boolean;
  eventReminders: boolean;
  jobAlerts: boolean;
  classNoteAlerts: boolean;
  spotlightAlerts: boolean;
  engagementMessages?: boolean;
  smsAlerts: boolean;
  digestFrequency: "None" | "Weekly" | "Monthly";
}

export interface NotificationItem {
  id: string;
  recipientId: string;
  recipientType: string;
  title: string;
  body: string;
  type: string;
  isRead: boolean;
  readAt?: string | null;
  relatedEntityId?: string | null;
  relatedEntityType?: string | null;
  actionUrl?: string | null;
  imageUrl?: string | null;
  createdAt: string;
}

// ─── Store ────────────────────────────────────────────────────────────────────

export interface StoreProductVariant {
  id: string;
  options: Record<string, string>;
  sku?: string;
  /** Effective price: the product's base price plus this option's extra amount. */
  price: number;
  quantityAvailable: number;
  imageUrl?: string;
}

export interface StoreDetailItem {
  label: string;
  value: string;
}

export interface StoreProduct {
  id: string;
  name: string;
  description?: string;
  price: number;
  /** Shown beside the price, e.g. "per night". */
  priceLabel?: string | null;
  /** False = unlimited availability; quantityAvailable is meaningless. */
  trackStock: boolean;
  details: StoreDetailItem[];
  /** Questions the buyer answers for this item. */
  fields: ServiceFieldDefinition[];
  /** Delivery/handover questions the buyer answers for this item. */
  deliveryFields: ServiceFieldDefinition[];
  /** Per-item progress stages; empty = the institution's order-level delivery stages apply. */
  stages: string[];
  imageUrls?: string[];
  quantityAvailable: number;
  /** Delivery/pickup instructions from institution staff — fulfillment happens outside the platform. */
  deliveryInfo?: string;
  status: string;
  createdAt: string;
  /** Empty means this is a simple product with no variants. */
  variantOptionTypes: string[];
  variants: StoreProductVariant[];
}

export interface StoreOrderItem {
  productId: string;
  productName: string;
  productImageUrl?: string;
  unitPrice: number;
  quantity: number;
  deliveryInfo?: string;
  variantId?: string;
  variantOptions?: Record<string, string>;
  sku?: string;
  answers: StoreOrderItemAnswer[];
  stages: string[];
  currentStage?: string | null;
  updates: ServiceRequestUpdate[];
}

export interface StoreOrderItemAnswer {
  section: "Details" | "Delivery";
  key: string;
  label: string;
  type: ServiceFieldType;
  value: string;
}

export interface StoreOrderDeliveryEvent {
  status: string;
  changedAt: string;
}

export interface StoreOrder {
  id: string;
  orderNumber: string;
  items: StoreOrderItem[];
  totalAmount: number;
  status: "Pending" | "Successful" | "Failed";
  transactionRef?: string;
  confirmedAt?: string;
  createdAt: string;
  deliveryStatus?: string | null;
  deliveryStatusUpdatedAt?: string | null;
  deliveryStatusHistory: StoreOrderDeliveryEvent[];
}

export type ServiceFieldType = "Text" | "TextArea" | "Number" | "Date" | "Select" | "File";

export interface ServiceFieldDefinition {
  key: string;
  label: string;
  type: ServiceFieldType;
  required: boolean;
  options?: string[];
  helpText?: string;
}

export interface ServiceType {
  id: string;
  name: string;
  description?: string;
  price: number;
  status: string;
  fields: ServiceFieldDefinition[];
  stages: string[];
  createdAt: string;
}

export interface ServiceRequestUpdate {
  changedAt: string;
  stage?: string;
  note?: string;
  attachmentUrl?: string;
  changedByStaffName?: string;
}

export interface ServiceRequest {
  id: string;
  requestNumber: string;
  serviceTypeId: string;
  serviceTypeName: string;
  amount: number;
  fieldAnswers: Record<string, string>;
  attachments: Record<string, string>;
  paymentStatus: "NotRequired" | "Pending" | "Successful" | "Failed";
  transactionRef?: string;
  confirmedAt?: string;
  currentStage: string;
  updates: ServiceRequestUpdate[];
  createdAt: string;
}
