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

export type UserRole = "SuperAdmin" | "ScopedAdmin" | "Member";
export type MemberStatus = "Pending" | "Active" | "Suspended" | "Banned" | "Blocked";

export interface AuthData {
  id: string;
  email: string;
  // The API returns firstName/lastName, not a combined name — `name` is
  // derived from those in useAuth's persist() before this is cached, so
  // every consumer of AuthData can keep reading a single display name.
  name: string;
  firstName?: string;
  lastName?: string;
  role: UserRole;
  // Only meaningful when role === "ScopedAdmin" — which year-groups/batches
  // and communities this staff account is restricted to.
  yearGroups?: number[];
  communityIds?: string[];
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
  program?: string;
  profilePictureUrl?: string;
  status: MemberStatus;
  role: UserRole;
  createdAt: string;
  // profile fields (populated in directory / profile responses)
  company?: string;
  jobTitle?: string;
  location?: string;
  linkedInUrl?: string;
  bio?: string;
  departmentName?: string;
  // admin-facing fields
  memberNumber?: string;
  isEmailVerified?: boolean;
  rejectionCount?: number;
  banReason?: string;
  /** Answers to the community's own registration questions, keyed by question id. */
  customFields?: Record<string, string> | null;
  /** The member's group when the roster was asked for grouped (MemberListParams.groupBy). */
  groupKey?: string | null;
  // membership fields
  isMembershipActive?: boolean;
  membershipExpiry?: string;
  isLifetimeMember?: boolean;
  membershipYearsPaid?: number;
  lastMembershipPaidAt?: string;
  studentId?: string;
}

export type MemberFilter = BaseFilter & {
  status?: MemberStatus;
  departmentId?: string;
  graduationYear?: number;
};

export interface InstitutionStaffUser {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  phone?: string;
  role: UserRole;
  yearGroups?: number[];
  communityIds?: string[];
  isDisabled?: boolean;
  createdAt: string;
  /** Added but has not signed in yet, so they may still be waiting on the email to choose a password. */
  invitePending?: boolean;
}

export interface CreateInstitutionStaffRequest {
  firstName: string;
  lastName: string;
  email: string;
  phone?: string;
  role: UserRole;
  yearGroups?: number[];
  communityIds?: string[];
}

export interface UpdateInstitutionStaffRequest {
  firstName: string;
  lastName: string;
  phone?: string;
  role: UserRole;
  yearGroups?: number[];
  communityIds?: string[];
  isDisabled?: boolean;
}

// ─── Campaign ─────────────────────────────────────────────────────────────────

export type CampaignStatus = "Draft" | "Active" | "Closed" | "Completed" | "Archived";

export interface CampaignPublicPage {
  isPublished: boolean;
  publishedAt?: string | null;
  /** "OptedIn" = only givers who ticked show-my-name; "Everyone" = every confirmed giver. */
  namePolicy: "OptedIn" | "Everyone";
  showTotalRaised: boolean;
  showTarget: boolean;
  showProgress: boolean;
  showContributorCount: boolean;
  showDeadline: boolean;
  message?: string | null;
}

export interface Campaign {
  id: string;
  communityId?: string | null;
  title: string;
  description?: string;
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
  status: CampaignStatus;
  collectedAmount: number;
  paidCount: number;
  yearGroups?: number[];
  isMembershipCampaign?: boolean;
  totalEligibleMembers?: number;
  isPaystackDisbursed: boolean;
  paystackDisbursedAt?: string;
  paystackDisbursedBy?: string;
  createdAt: string;
  /** True while nothing has been paid, pledged or set up as a monthly gift, so it may be deleted. The server checks again. */
  canDelete?: boolean;
  bannerImageUrl?: string;
  youtubeVideoUrl?: string;
  allowManualPayments: boolean;
  /** Members can pledge to this fundraiser. Off unless an administrator turns it on. */
  allowPledges: boolean;
  /** Pledge first, then pay: only members with an open pledge can pay. */
  pledgeOnly?: boolean;
  /** Who may still pay once the deadline has passed. */
  afterDeadline?: AfterDeadlineRule;
  /** Settings for the fundraiser's public, shareable page. */
  publicPage?: CampaignPublicPage;
  /** Listed on the institution's website, where members sign in to pay and guests give to a fundraiser. */
  showOnWebsite?: boolean;
  membershipYear?: number;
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
}

export interface CreateCampaignRequest {
  title: string;
  description: string;
  targetAmount: number;
  amountPerMember: number;
  deadline: string;
  allowManualPayments?: boolean;
  bankAccountNumber?: string;
  bankAccountName?: string;
  bankName?: string;
  bankBranch?: string;
  mobileMoneyNumber?: string;
  mobileMoneyName?: string;
  mobileMoneyProvider?: string;
}

export type CampaignFilter = BaseFilter & {
  status?: CampaignStatus;
};

export interface PaystackDisbursementSummary {
  totalPaidToPaystack: number;
  totalDisbursed: number;
  totalOutstanding: number;
  confirmedCount: number;
  disbursedCount: number;
}

export interface ReportSummary {
  totalMembers: number;
  totalContributions: number;
  totalCollected: number;
  totalCampaigns: number;
  activeCampaigns: number;
  closedCampaigns: number;
  totalEvents: number;
  totalJobs: number;
}

// ─── Contribution ─────────────────────────────────────────────────────────────

export type ContributionStatus = "Pending" | "Successful" | "Rejected";
export type ContributionMethod = "Manual" | "Paystack" | "MobileMoney" | "BankTransfer";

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
  /** Dues only: what the payment covers, e.g. "January to March", "Full year" or "Lifetime". */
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
export type JobStatus = "Active" | "Closed" | "Draft" | "Pending";

export interface Job {
  id: string;
  communityId?: string | null;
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
  isPublic?: boolean;
  createdAt: string;
  bannerImageUrl?: string;
  /** For a member's suggestion awaiting review: who suggested it. */
  suggestedByName?: string;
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
  /** Off stops new RSVPs at this price; people who bought it keep theirs. */
  isActive: boolean;
  /** Paid tickets bought at this price. */
  soldCount?: number | null;
}

export interface AlumniEvent {
  id: string;
  communityId?: string | null;
  title: string;
  description?: string;
  startDate: string;
  endDate?: string;
  venue: string;
  capacity?: number;
  isTicketed: boolean;
  /** The lowest RSVP price on sale: "from" this amount when there are several. */
  ticketPrice?: number;
  /** The ways to RSVP and what each costs. */
  priceOptions?: EventPriceOption[];
  /** Tickets bought so far (paid events only). */
  paidTicketCount?: number;
  /** Ticket money collected for this event: price times tickets. */
  ticketAmountCollected?: number;
  status: EventStatus;
  yearGroups?: number[];
  isPublic?: boolean;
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

/** One part of an event update. Which fields are used depends on the type. */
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
  postedByName?: string;
  createdAt: string;
  updatedAt?: string;
}

export interface EventRegistration {
  id: string;
  eventId: string;
  eventTitle?: string;
  memberId: string;
  memberName?: string;
  memberEmail?: string;
  memberProfilePictureUrl?: string;
  status: "Confirmed" | "Cancelled" | "PendingPayment" | "PaymentFailed";
  createdAt: string;
  updatedAt?: string;
  /** Ticket price paid, for a paid event. */
  amountPaid?: number;
  /** The RSVP price option this ticket was bought at. */
  priceOptionName?: string;
  paidAt?: string;
}

// ─── News ─────────────────────────────────────────────────────────────────────

export type NewsStatus = "Draft" | "Published" | "Archived";

export interface NewsPost {
  id: string;
  communityId?: string | null;
  authorId: string;
  authorName?: string;
  title: string;
  content: string;
  category: string;
  isPinned: boolean;
  status: NewsStatus;
  yearGroups?: number[];
  isPublic?: boolean;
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
  authorId: string;
  authorName?: string;
  authorProfilePictureUrl?: string;
  title: string;
  isPinned: boolean;
  isClosed: boolean;
  replyCount: number;
  createdAt: string;
}

export interface ForumPost {
  id: string;
  threadId: string;
  authorId: string;
  authorName?: string;
  authorProfilePictureUrl?: string;
  content: string;
  createdAt: string;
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
  /** Only present when explicitly requested (e.g. viewing full profile detail). */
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

// ─── Spotlight ────────────────────────────────────────────────────────────────

export interface Spotlight {
  id: string;
  memberId: string;
  memberName?: string;
  memberProfilePictureUrl?: string;
  memberGraduationYear?: number;
  title: string;
  story: string;
  imageUrl?: string;
  status: "Pending" | "Approved" | "Rejected" | "Archived";
  featuredMonth?: string;
  createdAt: string;
  /** True for the one spotlight an admin explicitly picked to show on the public site. */
  isFeatured: boolean;
  /** "Manual" (admin/self-submitted) or "Birthday" (system-generated). */
  type: string;
  coCelebrants: { memberId: string; name: string; profilePictureUrl?: string }[];
}

// ─── Notifications ───────────────────────────────────────────────────────────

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
  createdAt: string;
}

// ─── Store ────────────────────────────────────────────────────────────────────

export type StoreProductStatus = "Active" | "Draft" | "Archived";

export interface StoreProductVariant {
  id: string;
  options: Record<string, string>;
  sku?: string;
  /** Effective price: the parent product's base price plus priceAdjustment. */
  price: number;
  /** Amount this option adds to the base price (0 for the base option). */
  priceAdjustment: number;
  quantityAvailable: number;
  imageUrl?: string;
}

export interface StoreProduct {
  id: string;
  name: string;
  description?: string;
  price: number;
  imageUrls?: string[];
  quantityAvailable: number;
  /** Delivery/pickup instructions shown to buyers — fulfillment itself happens outside the platform. */
  deliveryInfo?: string;
  status: StoreProductStatus;
  createdAt: string;
  /** Empty means this is a simple product with no variants. */
  variantOptionTypes?: string[];
  variants?: StoreProductVariant[];
  /** Shown beside the price, e.g. "per night". */
  priceLabel?: string;
  /** False means unlimited availability — no stock count is kept. */
  trackStock?: boolean;
  /** Whether this product is shown on the institution's public website. */
  showOnWebsite?: boolean;
  details?: StoreDetailItem[];
  /** Questions the buyer answers for this item. */
  fields?: ServiceFieldDefinition[];
  /** Delivery or pickup details collected for this item. */
  deliveryFields?: ServiceFieldDefinition[];
  /** This product's own fulfilment stages; empty means the store's default delivery stages apply to the order. */
  stages?: string[];
}

export interface StoreDetailItem {
  label: string;
  value: string;
}

/** The kinds of reusable set. A whole setup, or just one section of a product. */
export type StoreTemplateKind = "Setup" | "Questions" | "DeliveryDetails" | "Stages" | "Details" | "Variants";

export interface VariantOptionSet { name: string; values: string[] }

/** A reusable set copied into products: a whole setup, or just questions, delivery details, stages, details or variants. */
export interface StoreProductTemplate {
  id: string;
  kind: StoreTemplateKind;
  name: string;
  description?: string;
  priceLabel?: string;
  trackStock: boolean;
  deliveryInfo?: string;
  details: StoreDetailItem[];
  fields: ServiceFieldDefinition[];
  deliveryFields: ServiceFieldDefinition[];
  stages: string[];
  /** Only for the Variants kind. */
  variantOptions: VariantOptionSet[];
}

export interface StoreOrderItemAnswer {
  section: "Details" | "Delivery";
  key: string;
  label: string;
  type: ServiceFieldType;
  value: string;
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
  answers?: StoreOrderItemAnswer[];
  /** Empty means the order-level delivery status applies to this item. */
  stages?: string[];
  currentStage?: string;
  updates?: ServiceRequestUpdate[];
}

export interface StoreOrderDeliveryEvent {
  status: string;
  changedAt: string;
}

export interface StoreOrder {
  id: string;
  orderNumber: string;
  memberId: string;
  memberName?: string;
  memberEmail?: string;
  items: StoreOrderItem[];
  totalAmount: number;
  status: "Pending" | "Successful" | "Failed";
  transactionRef?: string;
  confirmedAt?: string;
  createdAt: string;
  deliveryStatus?: string;
  deliveryStatusUpdatedAt?: string;
  deliveryStatusHistory?: StoreOrderDeliveryEvent[];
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

export type ServiceTypeStatus = "Active" | "Draft" | "Archived";

export interface ServiceType {
  id: string;
  name: string;
  description?: string;
  price: number;
  status: ServiceTypeStatus;
  fields: ServiceFieldDefinition[];
  stages: string[];
  createdAt: string;
  /** The group this service is for, if any. */
  communityId?: string | null;
  /** Where its money goes: empty for automatic, else "institution", "group:{id}" or "year:{year}". */
  settlementTarget?: string | null;
  /** Whether this service is shown on the institution's public website. */
  showOnWebsite?: boolean;
  /** An optional photo for the service. */
  imageUrl?: string | null;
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
  memberId: string;
  memberName?: string;
  memberEmail?: string;
  memberProfilePictureUrl?: string;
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

/** Who may still pay into a fundraiser once its deadline has passed. New pledges always stop at the deadline. */
export type AfterDeadlineRule = "Everyone" | "PledgersOnly" | "Nobody";
