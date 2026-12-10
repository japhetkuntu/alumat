"use client";

import { DataPromise } from "@/components/member/data-promise";
import { useState, useRef, useEffect, useMemo, Suspense } from "react";
import { richTextToPlain } from "@alumni/ui";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { z } from "zod";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { pendingRedirect, rememberRedirect, withRedirect } from "@/lib/redirect";
import { useAuth } from "@/hooks/use-auth";
import { toast } from "sonner";
import {
  Eye, EyeOff, ArrowLeft, CheckCircle2, Clock,
  CreditCard, Loader2, ChevronRight,
} from "@alumni/ui";

import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { FormSelect, SearchableSelect } from "@alumni/ui";
import { PhoneInput } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { memberClient, publicMemberClient, handleApiError, applyServerFieldErrors } from "@/lib/api-client";
import { getDepartments, getBatches, getCurrentMembershipCampaign, type Department, type Batch } from "@/lib/member-api";
import type { Campaign } from "@/types";
import { cn } from "@alumni/ui";
import { AuthMobileBrand } from "@/components/member/auth-mobile-brand";
import { buildGoogleBridgeUrl, useGoogleBridgeTheme } from "@/lib/google-bridge-theme";

// Always the fixed base domain, never this institution's own subdomain —
// that's the one origin actually registered with Google. localhost never
// serves HTTPS in local dev, so forcing https:// there would 404/fail the
// TLS handshake outright — only real (non-localhost) domains get it.
const GOOGLE_BASE_DOMAIN = process.env.NEXT_PUBLIC_BASE_DOMAIN;
const GOOGLE_AUTH_URL = GOOGLE_BASE_DOMAIN
  ? `${GOOGLE_BASE_DOMAIN.startsWith("localhost") ? "http" : "https"}://${GOOGLE_BASE_DOMAIN}/google-auth`
  : undefined;

// Dev-only: lets a local build reach a specific institution without real
// wildcard-subdomain DNS (see TenantResolutionMiddleware / X-Institution-Slug).
// Ignored by the backend outside Development, and hidden here in production
// builds since real members reach their institution via its actual subdomain.
const SHOW_WORKSPACE_FIELD = process.env.NODE_ENV === "development";

const currentYear = new Date().getFullYear();
const GRAD_YEAR_START = 1952;
const gradYears = Array.from(
  { length: currentYear - GRAD_YEAR_START + 1 },
  (_, i) => currentYear - i,
);

// Whether Student ID is required varies per institution (platform-configured
// via RequireStudentId — see the theme fetch below), so the schema is built
// dynamically instead of being a fixed module-level constant.
// `googleMode` is true once sign-up came in via "Continue with Google" — no
// password to collect (this account only ever signs in with Google), so the
// password fields are dropped from validation entirely rather than just
// hidden, which would otherwise still block submission.
function buildSchema(requireStudentId: boolean, googleMode: boolean, yearMode: "Off" | "Optional" | "Required") {
  const base = z.object({
    firstName: z.string().min(2, "Required"),
    lastName: z.string().min(2, "Required"),
    email: z.string().email("Enter a valid email"),
    phone: z.string()
      .min(9, "Enter a valid mobile number")
      .regex(/^[+0-9\s-]+$/, "Enter a valid mobile number"),
    studentId: requireStudentId ? z.string().min(1, "Please enter your member or student ID") : z.string().optional(),
    // Required: a real year. Optional: blank is fine, but a year that is given must be believable. Off: never asked.
    graduationYear: yearMode === "Required"
      ? z.coerce.number().min(GRAD_YEAR_START).max(currentYear)
      : yearMode === "Optional"
        ? z.preprocess((v) => (v === "" || v === null || v === 0 ? undefined : v), z.coerce.number().min(GRAD_YEAR_START).max(currentYear).optional())
        : z.coerce.number().optional(),
    departmentId: z.string().optional(),
    program: z.string().optional(),
    password: googleMode ? z.string().optional() : z.string().min(8, "Password must be at least 8 characters"),
    confirmPassword: z.string().optional(),
    // Must be ticked: the person is 18 or older and accepts the Terms and Privacy Policy. Recorded on the server.
    acceptedTerms: z.boolean().refine((v) => v === true, { message: "Please confirm to continue" }),
  });
  return googleMode ? base : base.refine((d) => d.password === d.confirmPassword, {
    message: "Passwords do not match",
    path: ["confirmPassword"],
  });
}

type FormData = z.infer<ReturnType<typeof buildSchema>>;
type Step = "form" | "otp" | "pending";

/* ─────────────────────────────────────────────────────────────────────────
   STEP INDICATOR
   ───────────────────────────────────────────────────────────────────────── */
const STEPS: { key: Step; label: string }[] = [
  { key: "form",    label: "Your details" },
  { key: "otp",     label: "Verify email" },
  { key: "pending", label: "Activate"     },
];

function StepIndicator({ step }: { step: Step }) {
  const current = STEPS.findIndex((s) => s.key === step);
  return (
    <div className="flex items-center justify-center gap-0 mb-8">
      {STEPS.map((s, i) => {
        const done   = i < current;
        const active = i === current;
        return (
          <div key={s.key} className="flex items-center">
            {/* Circle */}
            <div className="flex flex-col items-center gap-1.5 shrink-0">
              <div
                className={cn(
                  "w-7 h-7 rounded-full flex items-center justify-center text-[12px] font-bold border-2 transition-all duration-300",
                  done   && "bg-primary border-primary text-white",
                  active && "border-accent bg-accent/10 text-accent",
                  !done && !active && "border-border bg-background text-muted-foreground",
                )}
              >
                {done ? <CheckCircle2 size={13} /> : i + 1}
              </div>
              <span
                className={cn(
                  "text-[12px] font-medium leading-none whitespace-nowrap",
                  active && "text-primary",
                  done   && "text-foreground/60",
                  !done && !active && "text-muted-foreground",
                )}
              >
                {s.label}
              </span>
            </div>
            {/* Connector */}
            {i < STEPS.length - 1 && (
              <div
                className={cn(
                  "w-6 sm:w-16 h-[2px] mx-1.5 sm:mx-2 mt-[-12px] rounded-full transition-all duration-500 shrink-0",
                  done ? "bg-primary" : "bg-border",
                )}
              />
            )}
          </div>
        );
      })}
    </div>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   HELPERS
   ───────────────────────────────────────────────────────────────────────── */
function formatCurrency(amount: number) {
  return new Intl.NumberFormat("en-GH", {
    style: "currency", currency: "GHS", minimumFractionDigits: 2,
  }).format(amount);
}

function formatDeadline(dateStr: string) {
  return new Intl.DateTimeFormat("en-GH", {
    day: "numeric", month: "long", year: "numeric",
  }).format(new Date(dateStr));
}

/* ─────────────────────────────────────────────────────────────────────────
   MEMBERSHIP CAMPAIGN CARD
   ───────────────────────────────────────────────────────────────────────── */
function MembershipCampaignCard({ campaign, email }: { campaign: Campaign; email: string }) {
  const [now] = useState(() => Date.now());
  const daysLeft = Math.max(
    0,
    Math.ceil((new Date(campaign.deadline).getTime() - now) / 86_400_000),
  );

  return (
    <div className="rounded-xl border border-border overflow-hidden bg-primary/5">
      {campaign.bannerImageUrl && (
        <img
          src={campaign.bannerImageUrl}
          alt={campaign.title}
          className="w-full h-24 object-cover"
        />
      )}
      <div className="p-4 space-y-3">
        {/* Header row */}
        <div className="flex items-start justify-between gap-3">
          <div className="flex-1 min-w-0 space-y-1">
            <Badge variant="accent">Membership {campaign.membershipYear}</Badge>
            <h3 className="text-[14px] font-semibold leading-snug" style={{ color: "var(--foreground)" }}>
              {campaign.title}
            </h3>
          </div>
          <div className="shrink-0 text-right">
            <p className="text-[20px] font-bold" style={{ color: "var(--primary)" }}>
              {formatCurrency(campaign.amountPerMember)}
            </p>
            <p className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>per member</p>
          </div>
        </div>

        {campaign.description && (
          <p className="text-[12.5px] leading-relaxed line-clamp-2" style={{ color: "var(--muted-foreground)" }}>
            {richTextToPlain(campaign.description)}
          </p>
        )}

        {/* Meta */}
        <div className="flex items-center gap-1.5 text-[12px]" style={{ color: "var(--muted-foreground)" }}>
          <Clock size={11} className="shrink-0" />
          <span>Closes {formatDeadline(campaign.deadline)}</span>
          {daysLeft > 0 && (
            <span
              className="font-semibold ml-1"
              style={{ color: daysLeft <= 7 ? "var(--destructive)" : "var(--warning)" }}
            >
              · {daysLeft}d left
            </span>
          )}
        </div>

        {/* CTA */}
        <Link
          href={`/activate-membership/${campaign.id}${email ? `?email=${encodeURIComponent(email)}` : ""}`}
          className="flex items-center justify-center gap-2 w-full rounded-lg px-4 py-2.5 text-[13.5px] font-semibold text-white transition-opacity hover:opacity-90"
          style={{ background: "var(--primary)" }}
        >
          <CreditCard size={14} />
          Activate: {formatCurrency(campaign.amountPerMember)}
        </Link>

        <p className="text-center text-[12px]" style={{ color: "var(--muted-foreground)" }}>
          Payment confirms your membership and speeds up approval.
        </p>
      </div>
    </div>
  );
}

function MembershipCampaignSection({ email }: { email: string }) {
  const [campaign, setCampaign] = useState<Campaign | null | undefined>(undefined);

  useEffect(() => {
    getCurrentMembershipCampaign().then(setCampaign).catch(() => setCampaign(null));
  }, []);

  if (campaign === undefined) {
    return (
      <div className="rounded-xl border p-5 flex items-center gap-3 text-[13px]"
        style={{ borderColor: "var(--border)", color: "var(--muted-foreground)" }}>
        <Loader2 size={15} className="animate-spin shrink-0" />
        Checking for active membership dues…
      </div>
    );
  }

  if (!campaign) {
    return (
      <div className="rounded-xl border p-4" style={{ borderColor: "var(--border)", background: "var(--secondary)" }}>
        <p className="text-[13px] font-semibold mb-1" style={{ color: "var(--foreground)" }}>
          Membership activation
        </p>
        <p className="text-[12.5px] leading-relaxed" style={{ color: "var(--muted-foreground)" }}>
          No active membership dues for {currentYear} yet. You can activate your membership from your
          dashboard once approved, or contact the community office directly.
        </p>
      </div>
    );
  }

  return <MembershipCampaignCard campaign={campaign} email={email} />;
}

/* ─────────────────────────────────────────────────────────────────────────
   FIELD ERROR
   ───────────────────────────────────────────────────────────────────────── */
function FieldError({ message }: { message?: string }) {
  if (!message) return null;
  return (
    <p role="alert" className="text-[12px] font-medium text-destructive animate-in fade-in slide-in-from-top-1">
      {message}
    </p>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   PASSWORD INPUT
   ───────────────────────────────────────────────────────────────────────── */
function PasswordInput({
  id, placeholder, show, onToggle, registration, error,
}: {
  id: string;
  placeholder: string;
  show: boolean;
  onToggle: () => void;
  registration: ReturnType<ReturnType<typeof useForm<FormData>>["register"]>;
  error?: string;
}) {
  return (
    <div className="space-y-1.5">
      <div className="relative">
        <Input
          id={id}
          type={show ? "text" : "password"}
          placeholder={placeholder}
          error={!!error}
          className="h-11 text-[14px] pr-11"
          {...registration}
        />
        <button
          type="button"
          onClick={onToggle}
          className="absolute right-0 top-0 h-full w-11 flex items-center justify-center transition-colors"
          style={{ color: "var(--muted-foreground)" }}
          aria-label={show ? "Hide password" : "Show password"}
        >
          {show ? <EyeOff size={16} /> : <Eye size={16} />}
        </button>
      </div>
      <FieldError message={error} />
    </div>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   REGISTER FORM
   ───────────────────────────────────────────────────────────────────────── */
interface RegistrationSession {
  user: Parameters<ReturnType<typeof useAuth>["setSession"]>[0];
  tokens: Parameters<ReturnType<typeof useAuth>["setSession"]>[1];
}

function RegisterForm() {
  const router = useRouter();
  const searchParams = useSearchParams();
  // Captured once on mount rather than read fresh from searchParams at submit time — a member
  // who spends a few minutes on the multi-step form before submitting shouldn't lose the
  // referral credit if, for whatever reason, the param ever stopped reading (e.g. a client-side
  // navigation elsewhere and back). This is also what the register?ref= link the invite kit and
  // referral emails generate actually gets used for — previously this page never read the
  // param at all, so no referral tracking or gamification ever recorded a single link-based signup.
  // Where the member was headed (e.g. an event link opened from a message); carried back to sign-in after registering.
  // A Google sign-up comes back here without the query string, so fall back to the destination remembered before leaving.
  const [destination] = useState(() => searchParams.get("redirect") || pendingRedirect());
  const [referralCode] = useState(() => searchParams.get("ref")?.trim() || "");
  // A community invitation (from a leader sharing into their group): the group and where it was shared.
  // The server checks both; they only add context, never trust.
  const [communityId] = useState(() => searchParams.get("community")?.trim() || "");
  const [inviteChannel] = useState(() => searchParams.get("src")?.trim().toLowerCase() || "");
  // A partner onboarding link (?ob=): it fixes the student ID and gets the member approved on registering. Kept in session storage as
  // well, since signing up with Google leaves this page and comes back without the original query string.
  const [onboardingToken] = useState(() => {
    const fromUrl = searchParams.get("ob")?.trim() || "";
    try {
      if (fromUrl) { sessionStorage.setItem("onboarding-token", fromUrl); return fromUrl; }
      return sessionStorage.getItem("onboarding-token") || "";
    } catch { return fromUrl; }
  });
  const onboardingLink = useQuery({
    queryKey: ["onboarding-link", onboardingToken],
    queryFn: async () => {
      const res = await publicMemberClient.get<{ data: { state: "valid" | "expired" | "used" | "replaced" | "notfound"; studentId?: string | null; portalName?: string | null; redirectUrl?: string | null } }>(
        `/public/onboarding-link/${encodeURIComponent(onboardingToken)}`);
      return res.data.data;
    },
    enabled: !!onboardingToken,
    staleTime: 0,
    retry: false,
  });
  const linkIsValid = onboardingLink.data?.state === "valid";
  // Where the success screen sends someone who registered through a partner link.
  const [partner, setPartner] = useState<{ portalName?: string | null; redirectUrl?: string | null }>({});
  const { setSession } = useAuth();
  // A member approved on registering comes back from the server already signed in. They go straight to the app, unless the
  // community asks new members to activate their membership first: then the session waits here until they press the button.
  const [heldSession, setHeldSession] = useState<RegistrationSession | null>(null);
  const { data: googleBridgeTheme } = useGoogleBridgeTheme();
  const [showPassword, setShowPassword] = useState(false);
  const [showConfirmPassword, setShowConfirmPassword] = useState(false);
  const [step, setStep] = useState<Step>("form");
  const [formSubStep, setFormSubStep] = useState<1 | 2 | 3>(1);
  const [email, setEmail] = useState("");
  // Set from the register/verify-otp/google-register response — the institution
  // may have AutoApproveMembers on, in which case there's no actual approval
  // step left, and the "pending" screen below shouldn't claim there is one.
  const [approved, setApproved] = useState(false);
  const [otp, setOtp] = useState(["", "", "", "", "", ""]);
  const [verifying, setVerifying] = useState(false);
  const [resending, setResending] = useState(false);
  const [resendsLeft, setResendsLeft] = useState(3);
  const [departments, setDepartments] = useState<Department[]>([]);
  const [batches, setBatches] = useState<Batch[]>([]);
  // Starts "" to match SSR (localStorage isn't available server-side), then
  // syncs from any previously-saved workspace slug once mounted client-side.
  const [workspaceSlug, setWorkspaceSlug] = useState("");
  const inputRefs = useRef<(HTMLInputElement | null)[]>([]);

  // Set once "Continue with Google" comes back from the bridge with a raw ID
  // token (see /google-auth) — name/email are pre-filled and locked, the
  // password sub-step is skipped entirely, and submission goes to
  // /auth/google-register instead of /auth/register + OTP.
  const [googleIdToken, setGoogleIdToken] = useState<string | null>(null);
  const [submittingGoogle, setSubmittingGoogle] = useState(false);

  useEffect(() => {
    if (SHOW_WORKSPACE_FIELD) {
      setWorkspaceSlug(localStorage.getItem("institution_slug") ?? "");
    }
  }, []);

  function updateWorkspaceSlug(value: string) {
    setWorkspaceSlug(value);
    const trimmed = value.trim().toLowerCase();
    if (trimmed) {
      localStorage.setItem("institution_slug", trimmed);
      // Mirrored into a cookie so the server-side theme fetch in layout.tsx
      // (no access to localStorage) can also forward X-Institution-Slug.
      document.cookie = `institution_slug=${trimmed}; path=/; max-age=2592000; samesite=lax`;
    } else {
      localStorage.removeItem("institution_slug");
      document.cookie = "institution_slug=; path=/; max-age=0";
    }
  }

  useEffect(() => {
    getDepartments().then(setDepartments).catch(() => {});
    getBatches().then(setBatches).catch(() => {});
  }, []);

  // Institutions that haven't set up their own batches yet fall back to the
  // platform's generic year range, so registration never breaks for them.
  const graduationYearOptions = batches.length > 0
    ? batches.map((b) => ({
        value: String(b.year),
        // Always surface the year alongside the batch name — a member who's
        // forgotten what their institution called their batch can still find
        // themselves by year. Skip the suffix if the name already contains
        // the year (e.g. "Batch of 2020") to avoid "Batch of 2020 (2020)".
        label: b.name.includes(String(b.year)) ? b.name : `${b.name} (${b.year})`,
      }))
    : gradYears.map((y) => ({ value: String(y), label: String(y) }));

  // Whether Student ID is required is per-institution config (RequireStudentId),
  // defaulting to true (the previous, always-required behavior) until the
  // real value loads, so the field never briefly appears optional by mistake.
  const { data: theme } = useQuery({
    queryKey: ["m-register-institution-theme"],
    queryFn: async () => {
      const res = await publicMemberClient.get<{ data: {
        requireStudentId: boolean; promptMembershipActivationAtSignup: boolean;
        programOfStudyEnabled: boolean; programsOfStudy: string[];
        organizationType: "Alumni" | "Community"; graduationYearMode?: "Off" | "Optional" | "Required"; collectMemberId?: boolean; registrationFields?: { id: string; label: string; type: "text" | "select"; required: boolean; options: string[] }[]; disabledFeatures?: string[];
      } }>("/public/institution/theme");
      return res.data.data;
    },
    staleTime: 5 * 60 * 1000,
    retry: false,
  });
  // The "no-login preview" moment for a shared referral link — who sent it and something real
  // and specific about the community (their batch, a live fundraiser), shown above the form
  // instead of a cold signup screen. Silently absent (not an error state) for a plain, code-less
  // visit, an unknown/expired code, or while the query is loading.
  const { data: referralPreview } = useQuery({
    queryKey: ["referral-preview", referralCode, communityId],
    queryFn: async () => {
      const res = await publicMemberClient.get<{ data: {
        referrerFirstName: string; referrerGraduationYear: number | null;
        sameBatchActiveMembers: number; totalActiveMembers: number;
        openFundraiserTitle: string | null; openFundraiserCollected: number | null; openFundraiserTarget: number | null;
        communityName?: string | null;
      } | null }>("/public/referral-preview", { params: { code: referralCode, ...(communityId ? { communityId } : {}) } });
      return res.data.data;
    },
    enabled: !!referralCode,
    staleTime: 5 * 60 * 1000,
    retry: false,
  });
  const requireStudentId = theme?.requireStudentId ?? true;
  const programOfStudyEnabled = theme?.programOfStudyEnabled ?? false;
  const programsOfStudy = theme?.programsOfStudy ?? [];
  // When the community uses no graduation years, the membership-details sub-step is skipped entirely
  // (see nextFromStep1/totalSteps below). Defaults to asking for one while the theme is still loading.
  // Whether this community asks for a graduation year at all. Older answers carry only the type, so fall back to that.
  const yearMode: "Off" | "Optional" | "Required" = theme?.graduationYearMode ?? (theme?.organizationType === "Community" ? "Off" : "Required");
  const collectMemberId = theme?.collectMemberId ?? true;
  // Nothing to ask on the details step at all: no year and no member ID (a program list still rides on the step when one of those shows).
  const customQuestions = theme?.registrationFields ?? [];
  const isCommunity = yearMode === "Off" && !collectMemberId && customQuestions.length === 0;
  // Answers to the community's own questions. Kept outside the form schema because the questions differ per community.
  const [customAnswers, setCustomAnswers] = useState<Record<string, string>>({});
  const [customErrors, setCustomErrors] = useState<Record<string, string>>({});
  function customAnswersAreComplete() {
    const missing: Record<string, string> = {};
    for (const q of customQuestions) if (q.required && !(customAnswers[q.id] ?? "").trim()) missing[q.id] = "Required";
    setCustomErrors(missing);
    return Object.keys(missing).length === 0;
  }
  const CUSTOM_PROGRAM_VALUE = "__custom__";
  const [programMode, setProgramMode] = useState<"select" | "custom">("select");
  // Opt-in per institution (default off) — most institutions don't want a
  // payment ask on the registration success screen before a member is even
  // approved. Defaults to false (not shown) until the real value loads.
  // Activation is a payment, so there's nothing to ask for when the institution has Contributions switched off.
  const promptMembershipActivation = (theme?.promptMembershipActivationAtSignup ?? false) && !theme?.disabledFeatures?.includes("Contributions");
  // The student ID is collected on the membership-details sub-step, which communities without graduation years skip, so
  // requiring it there would block the form on a field nobody can fill in.
  const schema = useMemo(
    () => buildSchema(requireStudentId && collectMemberId && !isCommunity && !onboardingToken, !!googleIdToken, yearMode),
    [requireStudentId, collectMemberId, googleIdToken, yearMode, isCommunity, onboardingToken],
  );
  const totalSteps = isCommunity ? 2 : 3;
  // formSubStep stays 1|2|3 internally (Community orgs just skip 2); this is
  // the position to actually display, so the progress UI never shows a gap.
  const visibleSubStep = isCommunity && formSubStep === 3 ? 2 : formSubStep;

  const {
    register,
    handleSubmit,
    watch,
    setValue,
    trigger,
    setError,
    formState: { errors, isSubmitting },
  } = useForm<FormData>({
    resolver: zodResolver(schema),
    defaultValues: { acceptedTerms: false },
  });

  // Relay from the Google sign-in bridge (see /google-auth) — a raw,
  // not-yet-verified ID token plus the name/email it claims, purely to
  // prefill the form. The token itself is only ever checked server-side,
  // when it's actually submitted below.
  useEffect(() => {
    const hash = window.location.hash;
    if (!hash.startsWith("#googleReg=")) return;
    try {
      const { idToken, email: gEmail, firstName, lastName } =
        JSON.parse(atob(decodeURIComponent(hash.slice("#googleReg=".length))));
      history.replaceState(null, "", window.location.pathname + window.location.search);
      setGoogleIdToken(idToken);
      setValue("firstName", firstName || "");
      setValue("lastName", lastName || "");
      setValue("email", gEmail || "");
    } catch {
      history.replaceState(null, "", window.location.pathname + window.location.search);
    }
    // Runs once on mount only — the fragment is consumed and stripped immediately.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // The link decides the student ID, so the form never asks for it: it is filled in here and only shown as text.
  useEffect(() => {
    if (linkIsValid && onboardingLink.data?.studentId) setValue("studentId", onboardingLink.data.studentId);
  }, [linkIsValid, onboardingLink.data?.studentId, setValue]);

  async function onSubmit(data: FormData) {
    try {
      await memberClient.post("/auth/register", { ...data, customFields: customAnswers, ...(onboardingToken ? { onboardingToken } : {}), ...(referralCode ? { referralCode, ...(communityId ? { communityId } : {}), ...(inviteChannel ? { channel: inviteChannel } : {}) } : {}) });
      setEmail(data.email);
      setStep("otp");
      setResendsLeft(3);
      toast.success("Verification code sent to your email");
    } catch (err) {
      const appliedToField = applyServerFieldErrors<FormData>(err, setError);
      if (!appliedToField) toast.error(handleApiError(err));
    }
  }

  async function onSubmitGoogle(data: FormData) {
    if (!googleIdToken) return;
    setSubmittingGoogle(true);
    try {
      const res = await memberClient.post<{ message?: string; data?: { approved?: boolean; portalName?: string | null; redirectUrl?: string | null; session?: RegistrationSession | null } }>("/auth/google-register", {
        idToken: googleIdToken,
        ...(onboardingToken ? { onboardingToken } : {}),
        phone: data.phone,
        studentId: data.studentId,
        graduationYear: data.graduationYear,
        departmentId: data.departmentId,
        program: data.program,
        customFields: customAnswers,
        acceptedTerms: data.acceptedTerms,
        ...(referralCode ? { referralCode } : {}),
        ...(referralCode && communityId ? { communityId } : {}),
        ...(referralCode && inviteChannel ? { channel: inviteChannel } : {}),
      });
      setEmail(data.email);
      setApproved(!!res.data?.data?.approved);
      setPartner({ portalName: res.data?.data?.portalName, redirectUrl: res.data?.data?.redirectUrl });
      if (onboardingToken) try { sessionStorage.removeItem("onboarding-token"); } catch { /* nothing to clear */ }
      setStep("pending");
      toast.success(res.data?.data?.session ? "Welcome, you're signed in!" : (res.data?.message ?? "Registration submitted. Your account is pending admin approval."));
      signInOrHold(res.data?.data?.session);
    } catch (err) {
      const appliedToField = applyServerFieldErrors<FormData>(err, setError);
      if (!appliedToField) toast.error(handleApiError(err));
    } finally {
      setSubmittingGoogle(false);
    }
  }

  function handleOtpChange(index: number, value: string) {
    if (!/^\d*$/.test(value)) return;
    const next = [...otp];
    next[index] = value.slice(-1);
    setOtp(next);
    if (value && index < 5) inputRefs.current[index + 1]?.focus();
  }

  function handleOtpKeyDown(index: number, e: React.KeyboardEvent) {
    if (e.key === "Backspace" && !otp[index] && index > 0) {
      inputRefs.current[index - 1]?.focus();
    }
  }

  function handleOtpPaste(e: React.ClipboardEvent) {
    e.preventDefault();
    const pasted = e.clipboardData.getData("text").replace(/\D/g, "").slice(0, 6);
    if (!pasted) return;
    const next = [...otp];
    for (let i = 0; i < 6; i++) next[i] = pasted[i] || "";
    setOtp(next);
    inputRefs.current[Math.min(pasted.length, 5)]?.focus();
  }

  function signInOrHold(session: RegistrationSession | null | undefined) {
    if (!session) return;   // waiting for approval: they cannot sign in yet
    if (promptMembershipActivation) { setHeldSession(session); return; }
    setSession(session.user, session.tokens);   // the sign-in pages send a signed-in member to their destination
  }

  async function verifyOtp() {
    const code = otp.join("");
    if (code.length !== 6) { toast.error("Enter the complete 6-digit code"); return; }
    setVerifying(true);
    try {
      const res = await memberClient.post<{ message?: string; data?: { approved?: boolean; portalName?: string | null; redirectUrl?: string | null; session?: RegistrationSession | null } }>("/auth/verify-otp", { email, otp: code });
      setApproved(!!res.data?.data?.approved);
      setPartner({ portalName: res.data?.data?.portalName, redirectUrl: res.data?.data?.redirectUrl });
      if (onboardingToken) try { sessionStorage.removeItem("onboarding-token"); } catch { /* nothing to clear */ }
      toast.success(res.data?.data?.session ? "Email verified. Welcome, you're signed in!" : (res.data?.message ?? "Email verified! Your account is pending admin approval."));
      setStep("pending");
      signInOrHold(res.data?.data?.session);
    } catch (err) {
      toast.error(handleApiError(err));
    } finally {
      setVerifying(false);
    }
  }

  async function resendOtp() {
    setResending(true);
    try {
      const res = await memberClient.post("/auth/resend-otp", { email });
      toast.success(res.data?.message ?? "Verification code resent");
      setResendsLeft((p) => p - 1);
      setOtp(["", "", "", "", "", ""]);
      inputRefs.current[0]?.focus();
    } catch (err) {
      toast.error(handleApiError(err));
    } finally {
      setResending(false);
    }
  }

  /* ── Sub-step navigation ── */
  async function nextFromStep1() {
    const ok = await trigger(["firstName", "lastName", "email", "phone", "acceptedTerms"]);
    if (!ok) return;
    // Communities without graduation years skip the membership-details sub-step entirely
    // (formSubStep stays 1|2|3 internally; step 2's back button also returns
    // here — see its onClick below). Google mode also skips the password
    // sub-step — for a Community org that means Google signup submits right
    // from here, since step 2 (where non-Community Google mode submits) is
    // itself being skipped; without this check it would otherwise land on
    // step 3's password fields, which Google-authenticated members should
    // never be asked to set.
    if (isCommunity && googleIdToken) { await handleSubmit(onSubmitGoogle)(); return; }
    setFormSubStep(isCommunity ? 3 : 2);
  }
  async function nextFromStep2() {
    const ok = await trigger(["studentId", "graduationYear"]);
    const customOk = customAnswersAreComplete();
    if (!ok || !customOk) return;
    // Google mode skips the password sub-step (and the OTP step after it)
    // entirely — submit straight from here instead of advancing to step 3.
    if (googleIdToken) { await handleSubmit(onSubmitGoogle)(); return; }
    setFormSubStep(3);
  }

  if (onboardingToken && !linkIsValid) {
    const info = onboardingLink.data;
    const portal = info?.portalName || "the portal you came from";
    const message =
      onboardingLink.isLoading ? "Checking your registration link…"
      : onboardingLink.isError ? "We could not check your registration link. Check your connection and try again."
      : info?.state === "expired" ? `This registration link has expired. Go back to ${portal} and start again.`
      : info?.state === "replaced" ? `This registration link has been replaced by a newer one. Go back to ${portal} and start again.`
      : info?.state === "used" ? "This registration link has already been used. Sign in to your account instead."
      : "This registration link is not valid.";
    return (
      <div className="w-full space-y-5 animate-in fade-in slide-in-from-bottom-4 duration-500" role="status">
        <h1 className="font-[family-name:var(--font-display)]" style={{ fontSize: "1.65rem", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)", lineHeight: 1.2 }}>
          {onboardingLink.isLoading ? "One moment" : onboardingLink.isError ? "Something went wrong" : info?.state === "used" ? "Already registered" : "This link can't be used"}
        </h1>
        <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>{message}</p>
        {!onboardingLink.isLoading && (
          <div className="flex flex-col gap-3 sm:flex-row">
            {onboardingLink.isError && <Button className="flex-1" style={{ height: 42 }} onClick={() => onboardingLink.refetch()}>Try again</Button>}
            {(info?.state === "used" || info?.state === "notfound") && <Button className="flex-1" style={{ height: 42 }} onClick={() => router.push("/login")}>Go to sign in</Button>}
            {info && info.state !== "used" && info.redirectUrl && (
              <Button className="flex-1" style={{ height: 42 }} onClick={() => window.location.assign(info.redirectUrl!)}>Back to {portal}</Button>
            )}
          </div>
        )}
      </div>
    );
  }

  return (
    <div className="w-full animate-in fade-in slide-in-from-bottom-4 duration-500">

      <AuthMobileBrand fallbackTagline="Create your account" />

      {/* Step indicator */}
      <StepIndicator step={step} />

      {/* ══════════════════════════════════════════════
          STEP: FORM
      ══════════════════════════════════════════════ */}
      {step === "form" && (
        <>
          {/* Referral preview — the whole reason a shared link is worth opening before signing up */}
          {formSubStep === 1 && referralPreview && (
            <div
              className="mb-5 p-4 rounded-lg border flex items-start gap-3"
              style={{ background: "var(--brand-primary-50, var(--secondary))", borderColor: "var(--brand-primary-200, var(--border))" }}
            >
              <div
                className="w-9 h-9 rounded-full flex items-center justify-center shrink-0 font-bold text-[13px]"
                style={{ background: "var(--primary)", color: "var(--primary-foreground)" }}
              >
                {referralPreview.referrerFirstName.charAt(0).toUpperCase()}
              </div>
              <div className="text-[13px] leading-relaxed" style={{ color: "var(--foreground)" }}>
                <p className="font-semibold mb-0.5">{referralPreview.referrerFirstName} invited you{referralPreview.communityName ? <> to join {referralPreview.communityName}</> : null}</p>
                <p style={{ color: "var(--muted-foreground)" }}>
                  {referralPreview.referrerGraduationYear
                    ? `${referralPreview.sameBatchActiveMembers} member${referralPreview.sameBatchActiveMembers === 1 ? "" : "s"} from ${referralPreview.referrerGraduationYear} `
                    : `${referralPreview.totalActiveMembers} member${referralPreview.totalActiveMembers === 1 ? "" : "s"} `}
                  already here.
                  {referralPreview.openFundraiserTitle && referralPreview.openFundraiserTarget && (
                    <> There&apos;s an active fundraiser, &ldquo;{referralPreview.openFundraiserTitle}&rdquo;, at{" "}
                      {Math.round(((referralPreview.openFundraiserCollected ?? 0) / referralPreview.openFundraiserTarget) * 100)}% of its goal.</>
                  )}
                </p>
              </div>
            </div>
          )}

          {/* Heading */}
          <div className="mb-6">
            <p className="text-[12px] font-bold tracking-[0.12em] uppercase mb-2" style={{ color: "var(--primary)" }}>
              Step {visibleSubStep} of {totalSteps}
            </p>
            <h1
              className="font-[family-name:var(--font-display)] mb-1"
              style={{ fontSize: "1.65rem", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)", lineHeight: 1.2 }}
            >
              {formSubStep === 1 && "Personal details"}
              {formSubStep === 2 && "A few more details"}
              {formSubStep === 3 && "Secure your account"}
            </h1>
            <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
              {formSubStep === 1 && "Start with your basic contact information."}
              {formSubStep === 2 && "Help us verify your connection to your institution."}
              {formSubStep === 3 && "Choose a strong password to protect your account."}
            </p>
          </div>

          {/* Sub-step progress — minimal dots */}
          <div className="flex gap-1.5 mb-6">
            {Array.from({ length: totalSteps }, (_, i) => i + 1).map((n) => (
              <div
                key={n}
                className={cn(
                  "h-1 rounded-full transition-all duration-300",
                  n < visibleSubStep  ? "flex-1 bg-primary" :
                  n === visibleSubStep ? "flex-[2] bg-primary/50" :
                                      "flex-1 bg-border",
                )}
              />
            ))}
          </div>

          <form onSubmit={handleSubmit(onSubmit)}>

            {/* ── Sub-step 1: Personal info ── */}
            {formSubStep === 1 && (
              <div className="space-y-4 animate-in fade-in slide-in-from-right-3 duration-250">
                {SHOW_WORKSPACE_FIELD && (
                  <div className="space-y-1.5">
                    <Label htmlFor="workspace" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                      Workspace (dev only)
                    </Label>
                    <Input
                      id="workspace"
                      placeholder="greenfield"
                      className="h-11 text-[14px]"
                      value={workspaceSlug}
                      onChange={(e) => updateWorkspaceSlug(e.target.value)}
                    />
                    <p className="text-[12px] text-muted-foreground">
                      Institution slug, stands in for real subdomain routing until wildcard DNS is set up.
                    </p>
                  </div>
                )}
                {googleIdToken ? (
                  <div className="flex items-center justify-between gap-3 rounded-xl border p-3 bg-accent/5" style={{ borderColor: "var(--border)" }}>
                    <div className="min-w-0">
                      <p className="text-[13px] font-semibold truncate" style={{ color: "var(--foreground)" }}>
                        {watch("firstName")} {watch("lastName")}
                      </p>
                      <p className="text-[12px] truncate" style={{ color: "var(--muted-foreground)" }}>{watch("email")} · via Google</p>
                    </div>
                    <button type="button" onClick={() => setGoogleIdToken(null)}
                      className="text-[12px] font-semibold shrink-0 hover:underline" style={{ color: "var(--primary)" }}>
                      Use a different method
                    </button>
                  </div>
                ) : GOOGLE_AUTH_URL ? (
                  <>
                    <a
                      href={buildGoogleBridgeUrl(GOOGLE_AUTH_URL, { portal: "member", mode: "register", return: typeof window !== "undefined" ? window.location.origin : "", theme: googleBridgeTheme })}
                      onClick={rememberRedirect}
                      className="flex items-center justify-center gap-2.5 w-full h-11 border text-[13.5px] font-semibold transition-colors hover:bg-muted/50"
                      style={{ borderColor: "var(--border)", color: "var(--foreground)" }}
                    >
                      <svg width="16" height="16" viewBox="0 0 48 48" aria-hidden="true">
                        <path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3c-1.6 4.7-6.1 8-11.3 8-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.6 6 29.6 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.7-.4-3.5z" />
                        <path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.6 15.9 18.9 13 24 13c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.6 6 29.6 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
                        <path fill="#4CAF50" d="M24 44c5.5 0 10.4-1.9 14.3-5.1l-6.6-5.6c-2 1.5-4.6 2.5-7.7 2.5-5.2 0-9.6-3.3-11.3-8l-6.6 5.1C9.6 39.6 16.3 44 24 44z" />
                        <path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.3-2.2 4.2-4.1 5.6l6.6 5.6C41.4 36.1 44 30.5 44 24c0-1.3-.1-2.7-.4-3.5z" />
                      </svg>
                      Sign up with Google
                    </a>
                    <div className="flex items-center gap-3">
                      <div className="h-px flex-1" style={{ background: "var(--border)" }} />
                      <span className="text-[12px] font-semibold uppercase tracking-wide" style={{ color: "var(--muted-foreground)" }}>or</span>
                      <div className="h-px flex-1" style={{ background: "var(--border)" }} />
                    </div>
                  </>
                ) : null}
                <div className="grid grid-cols-2 gap-3">
                  <div className="space-y-1.5">
                    <Label htmlFor="firstName" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                      First name
                    </Label>
                    <Input id="firstName" placeholder="Kwame" autoFocus={!googleIdToken} error={!!errors.firstName}
                      disabled={!!googleIdToken} className="h-11 text-[14px]" {...register("firstName")} />
                    <FieldError message={errors.firstName?.message} />
                  </div>
                  <div className="space-y-1.5">
                    <Label htmlFor="lastName" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                      Last name
                    </Label>
                    <Input id="lastName" placeholder="Mensah" error={!!errors.lastName}
                      disabled={!!googleIdToken} className="h-11 text-[14px]" {...register("lastName")} />
                    <FieldError message={errors.lastName?.message} />
                  </div>
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="email" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                    {onboardingToken ? "Your personal email address" : "Email address"}
                  </Label>
                  <Input id="email" type="email" placeholder={onboardingToken ? "yourname@gmail.com" : "you@example.com"} error={!!errors.email}
                    disabled={!!googleIdToken} className="h-11 text-[14px]" {...register("email")} />
                  <FieldError message={errors.email?.message} />
                  {/* Only on a partner link: students tend to type their school address, which they lose after they leave. */}
                  {onboardingToken && (
                    <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
                      Use a personal email you will keep, like Gmail or Outlook. Please do not use your school email: it stops working once you leave, and you would lose access to your account.
                    </p>
                  )}
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="phone" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                    Mobile number
                  </Label>
                  <PhoneInput id="phone" error={!!errors.phone}
                    value={watch("phone") ?? ""}
                    onChange={(val) => setValue("phone", val, { shouldValidate: true })} />
                  <FieldError message={errors.phone?.message} />
                  <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
                    Used to reach you by SMS for important updates.
                  </p>
                </div>
                <div className="space-y-1.5">
                  <div className="border p-3" style={{ borderColor: "var(--border)", background: "var(--muted)" }}>
                    <p className="mb-2 text-[12.5px] font-semibold" style={{ color: "var(--foreground)" }}>How your details are used</p>
                    <DataPromise compact />
                  </div>
                  <label className="flex cursor-pointer items-start gap-2.5 text-[12.5px] leading-snug" style={{ color: "var(--foreground)" }}>
                    <input type="checkbox" className="mt-0.5 h-4 w-4 shrink-0 accent-primary" {...register("acceptedTerms")} />
                    <span>
                      I am 18 or older, and I agree to the{" "}
                      <Link href="/terms" target="_blank" className="font-semibold hover:underline" style={{ color: "var(--primary)" }}>Terms</Link>{" "}
                      and{" "}
                      <Link href="/privacy" target="_blank" className="font-semibold hover:underline" style={{ color: "var(--primary)" }}>Privacy Policy</Link>.
                    </span>
                  </label>
                  <FieldError message={errors.acceptedTerms?.message} />
                </div>
                <Button type="button" className="w-full text-[14px] font-semibold mt-1" style={{ height: 44 }}
                  onClick={nextFromStep1} isLoading={isCommunity && !!googleIdToken && submittingGoogle} loadingText="Creating account…">
                  {isCommunity ? (googleIdToken ? "Create account" : "Next: create password") : "Next: a few more details"} <ChevronRight size={15} className="ml-1" />
                </Button>
              </div>
            )}

            {/* ── Sub-step 2: Membership details ── */}
            {formSubStep === 2 && (
              <div className="space-y-4 animate-in fade-in slide-in-from-right-3 duration-250">
                {linkIsValid && (
                  <div className="space-y-1 border-l-2 border-primary bg-muted/40 py-2.5 pl-3.5 pr-3">
                    <p className="text-[12px] font-semibold uppercase tracking-wider text-muted-foreground">Student ID</p>
                    <p className="text-[14px] font-semibold">{onboardingLink.data?.studentId}</p>
                  </div>
                )}
                {collectMemberId && !onboardingToken && <div className="space-y-1.5">
                  <Label htmlFor="studentId" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                    Member or student ID{!requireStudentId && <span className="font-normal text-muted-foreground"> (optional)</span>}
                  </Label>
                  <Input id="studentId" placeholder="ENG/20/0001" autoFocus error={!!errors.studentId}
                    className="h-11 text-[14px]" {...register("studentId")} />
                  <FieldError message={errors.studentId?.message} />
                </div>}
                <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                  {yearMode !== "Off" && <div className="space-y-1.5">
                    <Label className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                      Graduation year{yearMode === "Optional" && <span className="font-normal text-muted-foreground"> (optional)</span>}
                    </Label>
                    <FormSelect
                      value={watch("graduationYear") ? String(watch("graduationYear")) : ""}
                      onValueChange={(v) => setValue("graduationYear", Number(v) as unknown as number, { shouldValidate: true })}
                      placeholder="Select year"
                      fullWidth
                      options={graduationYearOptions}
                    />
                    <FieldError message={errors.graduationYear?.message} />
                  </div>}
                  {departments.length > 0 && (
                    <div className="space-y-1.5">
                      <Label className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                        Department{" "}
                        <span className="font-normal" style={{ color: "var(--muted-foreground)" }}>(optional)</span>
                      </Label>
                      <FormSelect
                        value={watch("departmentId") ?? ""}
                        onValueChange={(v) => setValue("departmentId", v, { shouldValidate: true })}
                        placeholder="Select"
                        fullWidth
                        options={departments.map((d) => ({ value: d.id, label: d.name }))}
                      />
                    </div>
                  )}
                  {programOfStudyEnabled && (
                    <div className="space-y-1.5 sm:col-span-2">
                      <Label className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                        Program / course of study{" "}
                        <span className="font-normal" style={{ color: "var(--muted-foreground)" }}>(optional)</span>
                      </Label>
                      {programMode === "select" ? (
                        <SearchableSelect
                          value={watch("program") ?? ""}
                          onValueChange={(v) => {
                            if (v === CUSTOM_PROGRAM_VALUE) {
                              setProgramMode("custom");
                              setValue("program", "", { shouldValidate: true });
                            } else {
                              setValue("program", v, { shouldValidate: true });
                            }
                          }}
                          placeholder="Select your program"
                          searchPlaceholder="Search programs"
                          options={[
                            ...programsOfStudy.map((p) => ({ value: p, label: p })),
                            { value: CUSTOM_PROGRAM_VALUE, label: "Not listed, let me type it", pinned: true },
                          ]}
                        />
                      ) : (
                        <div className="flex flex-col gap-2 sm:flex-row">
                          <Input
                            className="h-11 text-[14px]"
                            placeholder="Type your program"
                            autoFocus
                            {...register("program")}
                          />
                          {programsOfStudy.length > 0 && (
                            <Button
                              type="button" variant="outline" className="shrink-0 text-[13px]"
                              onClick={() => { setProgramMode("select"); setValue("program", "", { shouldValidate: true }); }}
                            >
                              Choose from list
                            </Button>
                          )}
                        </div>
                      )}
                    </div>
                  )}
                </div>
                {customQuestions.map((q) => (
                  <div key={q.id} className="space-y-1.5">
                    <Label htmlFor={`cf-${q.id}`} className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                      {q.label}{!q.required && <span className="font-normal text-muted-foreground"> (optional)</span>}
                    </Label>
                    {q.type === "select" ? (
                      <FormSelect
                        value={customAnswers[q.id] ?? ""}
                        onValueChange={(v) => setCustomAnswers((a) => ({ ...a, [q.id]: v }))}
                        placeholder="Select"
                        fullWidth
                        options={q.options.map((o) => ({ value: o, label: o }))}
                      />
                    ) : (
                      <Input id={`cf-${q.id}`} maxLength={200} className="h-11 text-[14px]" value={customAnswers[q.id] ?? ""}
                        onChange={(e) => setCustomAnswers((a) => ({ ...a, [q.id]: e.target.value }))} />
                    )}
                    <FieldError message={customErrors[q.id]} />
                  </div>
                ))}
                <div className="flex gap-3 mt-1">
                  <Button type="button" variant="outline" className="flex-1 text-[14px] font-medium" style={{ height: 44 }}
                    onClick={() => setFormSubStep(1)}>
                    <ArrowLeft size={14} className="mr-1.5" /> Back
                  </Button>
                  <Button type="button" className="flex-[2] text-[14px] font-semibold" style={{ height: 44 }}
                    onClick={nextFromStep2} isLoading={submittingGoogle} loadingText="Creating account…">
                    {googleIdToken ? "Create account" : "Next: create password"} <ChevronRight size={15} className="ml-1" />
                  </Button>
                </div>
              </div>
            )}

            {/* ── Sub-step 3: Password ── */}
            {formSubStep === 3 && (
              <div className="space-y-4 animate-in fade-in slide-in-from-right-3 duration-250">
                <div className="space-y-1.5">
                  <Label htmlFor="password" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                    Password
                  </Label>
                  <PasswordInput
                    id="password"
                    placeholder="Min. 8 characters"
                    show={showPassword}
                    onToggle={() => setShowPassword(s => !s)}
                    registration={register("password")}
                    error={errors.password?.message}
                  />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="confirmPassword" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                    Confirm password
                  </Label>
                  <PasswordInput
                    id="confirmPassword"
                    placeholder="Repeat your password"
                    show={showConfirmPassword}
                    onToggle={() => setShowConfirmPassword(s => !s)}
                    registration={register("confirmPassword")}
                    error={errors.confirmPassword?.message}
                  />
                </div>
                <div className="flex gap-3 mt-1">
                  <Button type="button" variant="outline" className="flex-1 text-[14px] font-medium" style={{ height: 44 }}
                    onClick={() => setFormSubStep(isCommunity ? 1 : 2)}>
                    <ArrowLeft size={14} className="mr-1.5" /> Back
                  </Button>
                  <Button type="submit" className="flex-[2] text-[14px] font-semibold" style={{ height: 44 }}
                    isLoading={isSubmitting} loadingText="Creating account…">
                    Create account
                  </Button>
                </div>
              </div>
            )}

          </form>

          <p className="text-center text-[13px] mt-6" style={{ color: "var(--muted-foreground)" }}>
            Already have an account?{" "}
            <Link href={withRedirect("/login", destination)} className="font-semibold hover:underline" style={{ color: "var(--primary)" }}>
              Sign in
            </Link>
          </p>
        </>
      )}

      {/* ══════════════════════════════════════════════
          STEP: OTP
      ══════════════════════════════════════════════ */}
      {step === "otp" && (
        <div className="animate-in fade-in slide-in-from-bottom-3 duration-300">
          <div className="mb-7">
            <p className="text-[12px] font-bold tracking-[0.12em] uppercase mb-2" style={{ color: "var(--primary)" }}>
              Step 2 of 3
            </p>
            <h1 className="font-[family-name:var(--font-display)] mb-1"
              style={{ fontSize: "1.65rem", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)", lineHeight: 1.2 }}>
              Check your email
            </h1>
            <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
              We sent a 6-digit code to{" "}
              <span className="font-semibold" style={{ color: "var(--foreground)" }}>{email}</span>.
              Enter it below.
            </p>
          </div>

          {/* OTP inputs */}
          <div className="flex justify-center gap-2 mb-6" onPaste={handleOtpPaste}>
            {otp.map((digit, i) => (
              <input
                key={i}
                ref={(el) => { inputRefs.current[i] = el; }}
                type="text"
                inputMode="numeric"
                maxLength={1}
                value={digit}
                onChange={(e) => handleOtpChange(i, e.target.value)}
                onKeyDown={(e) => handleOtpKeyDown(i, e)}
                className={cn(
                  "h-12 w-12 rounded-xl border text-center text-xl font-bold transition-all duration-150",
                  "focus:outline-none focus:ring-2 focus:ring-offset-0",
                  digit
                    ? "border-primary bg-primary/5 text-primary"
                    : "border-input bg-background text-foreground focus:border-primary focus:ring-primary/20",
                )}
                style={{ fontVariantNumeric: "tabular-nums" }}
              />
            ))}
          </div>

          <Button
            className="w-full text-[14px] font-semibold mb-4"
            style={{ height: 44 }}
            onClick={verifyOtp}
            isLoading={verifying}
            loadingText="Verifying…"
            disabled={otp.join("").length !== 6}
          >
            Verify &amp; continue
          </Button>

          <div className="text-center text-[13px] mb-5" style={{ color: "var(--muted-foreground)" }}>
            Didn&apos;t receive it?{" "}
            {resendsLeft > 0 ? (
              <button type="button" onClick={resendOtp} disabled={resending}
                className="font-semibold hover:underline disabled:opacity-50 transition-opacity"
                style={{ color: "var(--primary)" }}>
                {resending ? "Sending…" : `Resend (${resendsLeft} left)`}
              </button>
            ) : (
              <span className="font-semibold text-destructive">No resend attempts left</span>
            )}
          </div>

          <button
            type="button"
            onClick={() => { setStep("form"); setFormSubStep(1); setOtp(["", "", "", "", "", ""]); }}
            className="flex items-center gap-1.5 text-[13px] mx-auto transition-colors hover:underline"
            style={{ color: "var(--muted-foreground)" }}
          >
            <ArrowLeft size={13} /> Back to registration
          </button>
        </div>
      )}

      {/* ══════════════════════════════════════════════
          STEP: PENDING
      ══════════════════════════════════════════════ */}
      {step === "pending" && (
        <div className="animate-in fade-in slide-in-from-bottom-3 duration-300 space-y-5">
          <div className="mb-2">
            <h1 className="font-[family-name:var(--font-display)] mb-1"
              style={{ fontSize: "1.65rem", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)", lineHeight: 1.2 }}>
              {approved ? "You're all set." : "You're almost in."}
            </h1>
            <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
              {approved ? "Your account is ready — you can sign in right away." : "Email verified. Complete the step below to speed up approval."}
            </p>
          </div>

          {/* Status card */}
          <div className="rounded-xl border divide-y" style={{ borderColor: "var(--border)" }}>
            <div className="flex items-center gap-3 p-4">
              <div className="shrink-0 w-8 h-8 rounded-full flex items-center justify-center bg-success/10 border border-success/25">
                <CheckCircle2 size={16} className="text-success" />
              </div>
              <div>
                <p className="text-[13.5px] font-semibold" style={{ color: "var(--foreground)" }}>Email verified</p>
                <p className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>{email}</p>
              </div>
            </div>
            <div className="flex items-center gap-3 p-4">
              <div className={cn("shrink-0 w-8 h-8 rounded-full flex items-center justify-center border", approved ? "bg-success/10 border-success/25" : "bg-warning/10 border-warning/25")}>
                {approved ? <CheckCircle2 size={16} className="text-success" /> : <Clock size={16} className="text-warning" />}
              </div>
              <div>
                <p className="text-[13.5px] font-semibold" style={{ color: "var(--foreground)" }}>{approved ? "Account active" : "Awaiting admin review"}</p>
                <p className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>{approved ? "You can sign in now" : "Usually within 24 hours"}</p>
              </div>
            </div>
          </div>

          {/* Back to the partner portal the member came from, when they registered through its link */}
          {partner.redirectUrl && (
            <div className="rounded-xl border p-4 space-y-3" style={{ borderColor: "var(--border)" }}>
              <p className="text-[13px]" style={{ color: "var(--muted-foreground)" }}>
                Finish what you started on {partner.portalName || "your portal"}. You can come back here any time.
              </p>
              <Button className="w-full text-[13.5px] font-semibold" style={{ height: 42 }} onClick={() => window.location.assign(partner.redirectUrl!)}>
                Continue to {partner.portalName || "your portal"}
              </Button>
            </div>
          )}

          {/* Membership activation — opt-in per institution, see Settings > Re-engagement & giving */}
          {promptMembershipActivation && (
            <div>
              <p className="text-[13px] font-semibold mb-1" style={{ color: "var(--foreground)" }}>
                Activate your membership
              </p>
              <p className="text-[12.5px] mb-3" style={{ color: "var(--muted-foreground)" }}>
                Paying the activation fee confirms your membership and helps us approve you faster.
              </p>
              <MembershipCampaignSection email={email} />
            </div>
          )}

          {/* Footer actions */}
          <div className="flex flex-col sm:flex-row gap-3 pt-1">
            {/* A partner link is spent and fixed to one student ID, so there is nothing to start over with. */}
            {!onboardingToken && (
              <Button variant="outline" className="flex-1 text-[13.5px] font-medium" style={{ height: 42 }}
                onClick={() => { setStep("form"); setFormSubStep(1); setOtp(["", "", "", "", "", ""]); }}>
                Register another account
              </Button>
            )}
            {heldSession ? (
              <Button className="flex-1 text-[13.5px] font-semibold" style={{ height: 42 }}
                onClick={() => setSession(heldSession.user, heldSession.tokens)}>
                Go to my dashboard
              </Button>
            ) : (
              <Button className="flex-1 text-[13.5px] font-semibold" style={{ height: 42 }}
                onClick={() => router.push(withRedirect("/login", destination))}>
                Go to sign in
              </Button>
            )}
          </div>
        </div>
      )}

    </div>
  );
}

export default function RegisterClient() {
  return (
    <Suspense fallback={
      <div className="w-full flex items-center justify-center py-20">
        <Loader2 size={26} className="animate-spin" style={{ color: "var(--primary)" }} />
      </div>
    }>
      <RegisterForm />
    </Suspense>
  );
}
