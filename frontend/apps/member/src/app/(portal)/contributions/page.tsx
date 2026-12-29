"use client";

import { CARD_GRID } from "@alumni/ui";
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { useAuth } from "@/hooks/use-auth";
import Link from "next/link";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import {
  CheckCircle2, CreditCard, Loader2, RefreshCcw,
  XCircle, HandCoins, Award, TrendingUp, AlertCircle,
} from "@alumni/ui";
import { Pagination, richTextToPlain } from "@alumni/ui";
import { PageHeader } from "@alumni/ui";
import { toast } from "sonner";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Progress } from "@alumni/ui";
import { TableSkeleton, Skeleton } from "@alumni/ui";
import {
  Dialog, DialogContent, DialogDescription,
  DialogFooter, DialogHeader, DialogTitle,
} from "@alumni/ui";
import { formatCurrency, formatCurrencyFit, formatDate } from "@alumni/ui";
import { cn } from "@alumni/ui";
import {
  getMyCampaigns,
  getMyContributions,
  getPaystackPaymentStatus,
  getMyBadges,
  badgeTitle,
  initiatePaystackPayment,
  renewMembership,
  getMyProfile,
  getMyRecurringGiving,
  getMyContributionSummary,
  cancelRecurringGiving,
} from "@/lib/member-api";
import { handleApiError } from "@/lib/api-client";
import type { Campaign, Contribution, ContributionStatus } from "@/types";
import { contributionMethodLabel } from "@/types";
import { openReceipt } from "@/lib/receipt";
import { useNavTheme } from "@/components/member/member-layout";
import { PaymentRedirectOverlay } from "@/components/member/payment-redirect-overlay";
import { SourceBadge } from "@/components/member/source-badge";
import { SourceFilterChips } from "@/components/member/source-filter-chips";
import { useDisabledFeatures } from "@/components/member/member-layout";
import { hasDuesChoice, otherDuesPrices } from "@/lib/dues";
import { fundraiserDateLabel } from "@/lib/fundraiser-date";

const statusVariant: Record<ContributionStatus, "success" | "warning" | "destructive"> = {
  Successful: "success",
  Pending:   "warning",
  Rejected:  "destructive",
};

type PollStatus = "loading" | "pending" | "success" | "error";

// Hydration-safe read of the pending Paystack reference from localStorage
// (see useHostname()): server and the first client render both see null,
// avoiding a mismatch, then React syncs to the real value right after mount.
// Writers (openStatusModal / payMut.onSuccess / closeModal below) update
// localStorage directly and call notifyPendingRef() instead of a setState.
const pendingRefListeners = new Set<() => void>();
function subscribePendingRef(callback: () => void) {
  pendingRefListeners.add(callback);
  return () => pendingRefListeners.delete(callback);
}
function notifyPendingRef() {
  pendingRefListeners.forEach((listener) => listener());
}
function getPendingRefSnapshot(): string | null {
  return localStorage.getItem("alumni-paystack-pending-ref");
}
function getPendingRefServerSnapshot(): string | null {
  return null;
}

/* ─────────────────────────────────────────────────────────────────────────
   PAYMENT STATUS MODAL
   ───────────────────────────────────────────────────────────────────────── */
function PaymentStatusModal({
  reference, open, onClose, onConfirmed, campaignTitle, amount,
}: {
  reference: string | null;
  open: boolean;
  onClose: () => void;
  onConfirmed: () => void;
  campaignTitle?: string;
  amount?: number;
}) {
  const [status, setStatus]   = useState<PollStatus>("loading");
  const [message, setMessage] = useState("");
  const [seconds, setSeconds] = useState(10);
  const [newBadge, setNewBadge] = useState<string | null>(null);
  const router = useRouter();
  const { user } = useAuth();
  // Kept in a ref so a parent that re-renders (it does, once the payment is confirmed and the lists refresh) cannot restart the check.
  const confirmedRef = useRef(onConfirmed);
  useEffect(() => { confirmedRef.current = onConfirmed; });

  const reset = useCallback(() => { setStatus("loading"); setMessage(""); setSeconds(10); setNewBadge(null); }, []);

  const poll = useCallback(async () => {
    if (!reference) return;
    setStatus("loading");
    try {
      const res = await getPaystackPaymentStatus(reference);
      const n = res.status?.toLowerCase() ?? "unknown";
      if (n === "confirmed" || n === "success" || n === "successful") {
        setStatus("success"); setMessage(res.message ?? "Thank you. Your payment is recorded and shows in your payment history below.");
        confirmedRef.current();
        // Paying can earn a badge (a first gift, a membership streak). Say so now, while the member is looking at the screen.
        getMyBadges().then((all) => {
          const justNow = all.find((b) => Date.now() - new Date(b.earnedAt).getTime() < 3 * 60_000);
          if (justNow) setNewBadge(badgeTitle(justNow.badgeType));
        }).catch(() => { /* the badge shows up on the profile anyway */ });
        return;
      }
      if (n === "pending" || n === "unknown") {
        setStatus("pending"); setMessage("We are still waiting for confirmation. Please do not pay again. If money left your account, it will show in your payment history shortly."); return;
      }
      setStatus("error"); setMessage(res.message ?? "We could not confirm this payment. If you were not charged, you can try again. If you were, it will show in your payment history once confirmed.");
    } catch (err) {
      setStatus("error"); setMessage(handleApiError(err));
    }
  }, [reference]);

  // Legitimate external-system sync: starting the payment-status poll (a
  // network request) when the modal opens, not adjusting state from a prop.
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { if (!open) return; reset(); poll(); }, [open, reset, poll]);

  useEffect(() => {
    if (!open || status === "success" || status === "error") return;
    const id = setInterval(() => setSeconds(p => { if (p <= 1) { poll(); return 10; } return p - 1; }), 1000);
    return () => clearInterval(id);
  }, [open, status, poll]);

  const Icon = status === "loading" ? Loader2
    : status === "success" ? CheckCircle2
    : status === "error"   ? XCircle
    : AlertCircle;

  const iconColor = status === "success" ? "text-success"
    : status === "error" ? "text-destructive"
    : status === "pending" ? "text-warning"
    : "text-primary";

  const title = {
    loading: "Verifying payment…",
    pending: "Payment pending",
    success: user?.firstName ? `Thank you, ${user.firstName}!` : "Thank you!",
    error:   "Something went wrong",
  }[status];

  const resolved = status === "success" || status === "error";

  return (
    <Dialog open={open} onOpenChange={open => !open && onClose()}>
      <DialogContent className="max-w-sm">
        {(campaignTitle || amount != null) && (
          <div
            className="flex items-center justify-between gap-3 -mt-1 mb-1 px-3.5 py-2.5 rounded-xl"
            style={{ background: "var(--secondary)" }}
          >
            <span className="text-[13px] font-semibold truncate" style={{ color: "var(--foreground)" }}>
              {campaignTitle ?? "Contribution"}
            </span>
            {amount != null && (
              <span className="text-[13px] font-bold tabular-nums shrink-0" style={{ color: "var(--foreground)" }}>
                {formatCurrencyFit(amount)}
              </span>
            )}
          </div>
        )}

        <DialogHeader className="items-center text-center gap-3">
          <div className={cn("relative w-16 h-16 rounded-full flex items-center justify-center",
            status === "success" ? "bg-success/10" :
            status === "error"   ? "bg-destructive/10" :
            status === "pending" ? "bg-warning/10" : "bg-primary/10")}>
            {status === "loading" && (
              <div className="absolute inset-0 rounded-full animate-ping opacity-30" style={{ background: "var(--primary)" }} />
            )}
            <Icon size={30} className={cn(iconColor, "relative", status === "loading" && "animate-spin")} />
          </div>
          <DialogTitle className="text-[17px]">{title}</DialogTitle>
          {message && (
            <DialogDescription className="text-[13.5px] text-center leading-relaxed max-w-[280px]">
              {message}
            </DialogDescription>
          )}
        </DialogHeader>
        {status === "success" && newBadge && (
          <p className="mx-auto -mt-1 bg-secondary px-3.5 py-1.5 text-[13px] font-semibold">You earned a badge: {newBadge}</p>
        )}
        {status === "success" && (
          <p className="mx-auto max-w-[290px] text-center text-[13px] text-muted-foreground">
            Your community will be glad to see you here. Know someone who has not joined yet?{" "}
            <button type="button" className="font-semibold text-primary underline underline-offset-4" onClick={() => { onClose(); router.push("/referrals"); }}>Invite them</button>
          </p>
        )}
        <DialogFooter className="flex-col sm:flex-row gap-2 mt-2">
          {!resolved && (
            <Button
              variant="outline"
              onClick={() => poll()}
              disabled={status === "loading"}
              className="flex-1 gap-2 font-semibold"
            >
              <RefreshCcw size={14} className={status === "loading" ? "animate-spin" : ""} />
              {status === "loading" ? "Checking…" : `Check again (${seconds}s)`}
            </Button>
          )}
          <Button
            onClick={onClose}
            variant={resolved ? "default" : "ghost"}
            className="flex-1 font-semibold"
          >
            {status === "success" ? "Done" : status === "error" ? "Try again" : "I'll check later"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   CAMPAIGN CARD
   ───────────────────────────────────────────────────────────────────────── */
function CampaignCard({
  campaign,
  myPayment,
  membershipPaid,
  isPensioner,
  getMemberAmount,
  onPay,
  onCheckStatus,
  isPaying,
}: {
  campaign: Campaign;
  myPayment: Contribution | undefined;
  membershipPaid: boolean;
  isPensioner: boolean;
  getMemberAmount: (c: Campaign) => number;
  onPay: (amount: number, setupRecurringGiving: boolean) => void;
  onCheckStatus: () => void;
  isPaying: boolean;
}) {
  const c = campaign;
  const isMembership = !!c.isMembershipCampaign;
  const amount = getMemberAmount(c);
  // Paid by the year, the month or once for life: that is chosen on the dues' own page.
  const duesChoice = hasDuesChoice(c);
  const [makeMonthly, setMakeMonthly] = useState(false);
  const disabledFeatures = useDisabledFeatures();
  const recurringGivingEnabled = !disabledFeatures.has("RecurringGiving");

  // Membership dues are a fixed price — nothing to adjust. A fundraiser's
  // "per member" figure is only ever a suggestion (the detail/checkout page
  // already accepts any amount); the card previously gave zero indication
  // of that, so a tap on "Pay ₵X" always locked in the minimum. Quick chips
  // right here mean upgrading the amount costs one extra tap, not a trip to
  // another page — the one-tap "pay the suggested amount" path is unchanged.
  const [adjusting, setAdjusting] = useState(false);
  const [customAmount, setCustomAmount] = useState<string>("");
  const payAmount = !isMembership && customAmount && Number(customAmount) > 0 ? Number(customAmount) : amount;
  const isBumped = !isMembership && amount > 0 && payAmount > amount;
  // A fundraiser with no set amount: the member must type one before the Pay button works.
  const memberChooses = !isMembership && amount <= 0;
  const hasAmount = payAmount > 0;
  const quickMultiples = [1.5, 2, 3];
  // Who the fundraiser takes money from right now (its pledge and after-deadline settings). A card can only take an
  // ordinary gift; paying off a pledge happens on the fundraiser's own page, which knows the member's pledge.
  const access = isMembership ? "Anyone" : (c.givingAccess ?? "Anyone");
  const open = access === "Anyone";
  const closedNote = access === "Nobody"
    ? "This fundraiser's deadline has passed, so it is no longer taking payments."
    : c.takesPledges
      ? "This fundraiser takes pledges first. Open it to make a pledge, or to pay off one you made."
      : "The deadline has passed. Only members paying off a pledge they made before it can still give.";

  const pct = isMembership && c.totalEligibleMembers
    ? Math.round((c.paidCount / c.totalEligibleMembers) * 100)
    : c.targetAmount > 0 ? Math.round((c.collectedAmount / c.targetAmount) * 100) : 0;
  // A fundraiser with no target just keeps collecting: show what has been raised, with no bar and no percentage.
  const openEnded = !isMembership && c.targetAmount <= 0;

  return (
    <div
      className="flex h-full flex-col rounded-2xl border overflow-hidden"
      style={{ borderColor: "var(--border)", background: "var(--background)" }}
    >
      {/* The picture area is always there, so a card without a photo is laid out like the rest */}
      <div className="relative flex w-full shrink-0 items-center justify-center overflow-hidden" style={{ height: 160, background: "color-mix(in oklch, var(--primary) 8%, var(--muted))" }}>
        {c.bannerImageUrl ? (
          <img
            src={c.bannerImageUrl}
            alt={c.title}
            className="absolute inset-0 w-full h-full object-cover"
          />
        ) : isMembership ? (
          <CreditCard size={36} style={{ color: "var(--primary)", opacity: 0.6 }} />
        ) : (
          <HandCoins size={36} style={{ color: "var(--primary)", opacity: 0.6 }} />
        )}
      </div>

      {/* Card body */}
      <div className="flex flex-1 flex-col gap-4 p-5">

        {/* Title + status badge */}
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0 flex-1">
            <SourceBadge communityId={c.communityId} communityName={c.communityName} yearGroups={c.yearGroups} className="mb-1.5" />
            {isMembership && (
              <p className="text-[12px] font-bold mb-1.5" style={{ color: "var(--primary)" }}>
                Membership dues
              </p>
            )}
            <h3
              className="font-[family-name:var(--font-display)] leading-snug line-clamp-2"
              style={{ fontSize: "1rem", fontWeight: 700, color: "var(--foreground)" }}
            >
              {c.title}
            </h3>
            {c.description && (
              <p className="text-[13px] mt-1.5 line-clamp-2 leading-relaxed" style={{ color: "var(--muted-foreground)" }}>
                {richTextToPlain(c.description)}
              </p>
            )}
          </div>
          {myPayment && !(c.isMembershipCampaign && myPayment.duesPlan === "Monthly" && myPayment.status === "Successful" && !membershipPaid) && (
            <Badge variant={statusVariant[myPayment.status]} className="text-[12px] font-bold shrink-0">
              {myPayment.status}
            </Badge>
          )}
        </div>

        {/* Progress */}
        <div className="space-y-1.5">
          {!openEnded && <Progress value={pct} className="h-2" />}
          <div className="flex items-center justify-between text-[12px]" style={{ color: "var(--muted-foreground)" }}>
            <span>
              {isMembership
                ? `${c.paidCount} of ${c.totalEligibleMembers ?? "?"} members paid`
                : openEnded
                  ? `${formatCurrency(c.collectedAmount)} raised so far`
                  : `${formatCurrency(c.collectedAmount)} raised of ${formatCurrency(c.targetAmount)}`}
            </span>
            {!openEnded && <span className="font-semibold">{pct}%</span>}
          </div>
          {!isMembership && c.paidCount > 0 && (
            <p className="text-[12px] font-medium" style={{ color: "var(--primary)" }}>
              {c.paidCount} {c.paidCount === 1 ? "member" : "members"} {c.paidCount === 1 ? "has" : "have"} given
            </p>
          )}
        </div>

        {/* Amount + deadline row */}
        <div className="mt-auto rounded-xl overflow-hidden" style={{ background: "var(--secondary)" }}>
          <div className="flex items-start justify-between gap-3 py-3 px-4">
            <div className="min-w-0 flex-1">
              <p className="text-[12px] font-semibold mb-0.5" style={{ color: "var(--muted-foreground)" }}>
                {isMembership ? (duesChoice ? "Full year" : "Your amount") : memberChooses ? "Amount" : "Suggested"}
              </p>
              {memberChooses && open ? (
                <input
                  type="number"
                  min={1}
                  value={customAmount}
                  onChange={(e) => setCustomAmount(e.target.value)}
                  placeholder="GH₵ you choose"
                  aria-label="Amount to give, in Ghana cedis"
                  className="mt-1 h-10 w-full rounded-lg border px-2 py-1 text-[16px] font-semibold tabular-nums"
                  style={{ background: "var(--background)", borderColor: "var(--border)", color: "var(--foreground)" }}
                />
              ) : <p className="text-[17px] font-bold tabular-nums" title={hasAmount ? formatCurrency(payAmount) : undefined} style={{ color: isBumped ? "var(--primary)" : "var(--foreground)" }}>
                {hasAmount ? formatCurrencyFit(payAmount) : "You choose"}
                {isPensioner && isMembership && (
                  <span className="text-[12px] font-normal ml-1.5" style={{ color: "var(--muted-foreground)" }}>
                    pensioner rate
                  </span>
                )}
                {duesChoice && (
                  <span className="mt-0.5 block text-[12.5px] font-normal" style={{ color: "var(--muted-foreground)" }}>{otherDuesPrices(c, isPensioner)}</span>
                )}
                {open && !isMembership && !membershipPaid && (
                  <button
                    type="button"
                    onClick={() => setAdjusting((v) => !v)}
                    aria-expanded={adjusting}
                    aria-label={isBumped ? "Change the amount" : "Give more than the suggested amount"}
                    data-card-more
                    className="ml-2.5 inline-flex items-center gap-1 text-[12px] font-semibold"
                    style={{ color: "var(--primary)" }}
                  >
                    <TrendingUp size={11} />
                    {isBumped ? "Change" : "Give more"}
                  </button>
                )}
              </p>}
            </div>
            <div className="text-right shrink-0">
              <p className="text-[12px] font-semibold mb-0.5" style={{ color: "var(--muted-foreground)" }}>
                {fundraiserDateLabel(c.deadline, isMembership)}
              </p>
              <p className="text-[14px] font-semibold whitespace-nowrap" style={{ color: "var(--foreground)" }}>
                {formatDate(c.deadline)}
              </p>
            </div>
          </div>

          {/* Quick amount picker — one extra tap to give more, never in the way of the default one-tap pay flow below. */}
          {open && adjusting && !memberChooses && !isMembership && !membershipPaid && (
            <div className="flex flex-wrap items-center gap-1.5 px-4 pb-3 pt-0.5 animate-in fade-in slide-in-from-top-1 duration-200">
              {quickMultiples.map((mult) => {
                const value = Math.round(amount * mult);
                const active = Number(customAmount) === value;
                return (
                  <button
                    key={mult}
                    type="button"
                    onClick={() => setCustomAmount(String(value))}
                    title={formatCurrency(value)} className="whitespace-nowrap px-2.5 py-1 text-[12px] font-bold rounded-lg border transition-colors tabular-nums"
                    style={active
                      ? { background: "var(--primary)", color: "var(--primary-foreground)", borderColor: "var(--primary)" }
                      : { background: "var(--background)", color: "var(--foreground)", borderColor: "var(--border)" }}
                  >
                    {formatCurrencyFit(value)}
                  </button>
                );
              })}
              <input
                type="number"
                min={1}
                value={customAmount}
                onChange={(e) => setCustomAmount(e.target.value)}
                placeholder="Custom"
                aria-label="Amount to give, in Ghana cedis"
                className="w-20 text-[12px] px-2 py-1 font-semibold rounded-lg border tabular-nums"
                style={{ background: "var(--background)", borderColor: "var(--border)", color: "var(--foreground)" }}
              />
              {customAmount && (
                <button
                  type="button"
                  onClick={() => { setCustomAmount(""); setAdjusting(false); }}
                  className="text-[12px] font-semibold underline underline-offset-2"
                  style={{ color: "var(--muted-foreground)" }}
                >
                  Reset
                </button>
              )}
            </div>
          )}
        </div>

        {/* Make it monthly — logged-in members only; recurring needs an
            identity to re-charge later. Mirrors the public campaign share
            page's identical toggle. */}
        {open && !isMembership && !membershipPaid && recurringGivingEnabled && (
          <label className="flex items-start gap-2.5 cursor-pointer select-none">
            <input
              type="checkbox"
              checked={makeMonthly}
              onChange={(e) => setMakeMonthly(e.target.checked)}
              className="mt-0.5 h-4 w-4 rounded border-input shrink-0"
            />
            <span className="text-[12.5px] leading-snug" style={{ color: "var(--muted-foreground)" }}>
              Make this monthly
              <span className="block text-[12px] mt-0.5 opacity-75">
                Charged automatically. Cancel anytime on this page.
              </span>
            </span>
          </label>
        )}

        {!open && (
          <div className="flex items-start gap-2.5 px-3 py-2.5 rounded-xl" style={{ background: "var(--secondary)", border: "1px solid var(--border)" }}>
            <AlertCircle size={16} className="shrink-0 mt-0.5" style={{ color: "var(--muted-foreground)" }} />
            <p className="text-[13px] text-pretty" style={{ color: "var(--muted-foreground)" }}>{closedNote}</p>
          </div>
        )}

        {/* Membership paid confirmation */}
        {membershipPaid && (
          <div className="flex items-center gap-2.5 px-3 py-2.5 rounded-xl bg-success/10 border border-success/20">
            <CheckCircle2 size={16} className="text-success shrink-0" />
            <p className="text-[13px] font-semibold text-success">
              {myPayment?.status === "Pending" ? "Your payment is waiting to be confirmed." : duesChoice ? "Your dues are paid up." : "Membership paid for this year."}
            </p>
          </div>
        )}

        {/* Pending payment check */}
        {myPayment?.status === "Pending" && myPayment.transactionRef && (
          <div className="flex items-center justify-between gap-3 px-3 py-2.5 rounded-xl bg-warning/10 border border-warning/20">
            <p className="text-[13px] font-medium" style={{ color: "var(--muted-foreground)" }}>
              Payment is being processed.
            </p>
            <Button
              size="sm"
              variant="outline"
              className="shrink-0 font-semibold text-[12.5px] gap-1.5"
              style={{ height: 34 }}
              onClick={onCheckStatus}
            >
              <RefreshCcw size={12} />
              Check status
            </Button>
          </div>
        )}

        {/* Action buttons */}
        <div className="flex flex-wrap gap-2 pt-1">
          <Link href={`/contributions/${c.id}`} className="flex-1 min-w-[8rem]">
            <Button
              variant="outline"
              className="w-full font-semibold text-[13.5px]"
              style={{ height: 42 }}
            >
              View details
            </Button>
          </Link>

          {membershipPaid && (
            <Link href="/membership-certificate" className="flex-1 min-w-[8rem]">
              <Button
                variant="outline"
                className="w-full font-semibold text-[13.5px] gap-1.5 border-warning/50 text-warning hover:bg-warning/10"
                style={{ height: 42 }}
              >
                <Award size={14} />
                Certificate
              </Button>
            </Link>
          )}

          {duesChoice && !membershipPaid && (
            <Link href={`/contributions/${c.id}`} className="flex-1 min-w-[8rem]">
              <Button className="w-full gap-2 font-bold text-[13.5px]" style={{ height: 42 }}><CreditCard size={14} /> Pay dues</Button>
            </Link>
          )}

          {open && !membershipPaid && !duesChoice && (
            <Button
              className={`whitespace-nowrap px-3 font-bold text-[13.5px] gap-2 ${makeMonthly ? "basis-full sm:basis-0 sm:flex-1" : "flex-1"}`}
              // Inline, because the page's touch-target rule (min-width: 44px on every button) outranks a class: the button must never be narrower than its text.
              style={{ height: 42, minWidth: "max-content" }}
              onClick={() => onPay(payAmount, makeMonthly)}
              disabled={isPaying || !hasAmount}
            >
              {isPaying
                ? <><Loader2 size={14} className="animate-spin" /> Processing…</>
                : !hasAmount
                ? <><CreditCard size={14} /> Enter an amount</>
                : makeMonthly
                ? <><CreditCard size={14} /> Give {formatCurrency(payAmount)} monthly</>
                : <><CreditCard size={14} /> {isMembership ? "Pay" : "Give"} {formatCurrency(payAmount)}</>}
            </Button>
          )}
        </div>
      </div>
    </div>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   PAGE
   ───────────────────────────────────────────────────────────────────────── */
export default function MemberContributionsPage() {
  const searchParams = useSearchParams();
  const [page, setPage]               = useState(1);
  const [communityId, setCommunityId] = useState<string | null>(() => searchParams.get("communityId"));
  const [payingCampaignId, setPaying] = useState<string | null>(null);
  const [payingContext, setPayingContext] = useState<{ title: string; amount: number } | null>(null);
  const [statusModalContext, setStatusModalContext] = useState<{ title: string; amount: number } | null>(null);
  const pendingReference = useSyncExternalStore(subscribePendingRef, getPendingRefSnapshot, getPendingRefServerSnapshot);
  // Set synchronously (before the localStorage write below) the instant we know
  // we're about to hard-navigate to Paystack. useSyncExternalStore re-reads
  // localStorage on EVERY render, not just when notifyPendingRef() fires — so
  // the very next render this component gets (triggered by payMut's own
  // onSettled → setPaying(null), which always runs right after onSuccess)
  // would otherwise pick up the reference we just wrote and flip the status
  // modal open, which then fires a poll fetch that page-unload aborts mid-flight
  // as a flashed "error" state, one frame before the browser actually leaves.
  // This ref suppresses that self-triggered open deterministically, with no
  // reliance on timing.
  const redirectingRef = useRef(false);
  const pageSize = 20;
  const qc = useQueryClient();

  const { data: campaignsData } = useQuery({
    queryKey: ["m-campaigns", communityId],
    queryFn:  () => getMyCampaigns(1, 50, communityId || undefined),
  });

  const { data: contribData, isLoading } = useQuery({
    queryKey:        ["m-contributions", page],
    queryFn:         () => getMyContributions({ page, pageSize }),
    placeholderData: (prev) => prev,
  });

  const { data: allContribData } = useQuery({
    queryKey:  ["m-contributions-all"],
    queryFn:   () => getMyContributions({ pageSize: 500 }),
    staleTime: 30_000,
  });

  const { data: profile } = useQuery({
    queryKey: ["m-profile"],
    queryFn:  getMyProfile,
  });

  const { data: navTheme } = useNavTheme();
  function showReceipt(c: Contribution) {
    const opened = openReceipt({
      institutionName: navTheme?.displayName ?? "Your community",
      logoUrl: navTheme?.logoUrl ?? null,
      colour: navTheme?.primaryColorHex ?? null,
      memberName: `${profile?.firstName ?? ""} ${profile?.lastName ?? ""}`.trim() || c.memberName || "Member",
      memberNumber: profile?.memberNumber ?? c.memberNumber ?? null,
      memberEmail: profile?.email ?? c.memberEmail ?? null,
      campaignTitle: `${c.campaignTitle ?? "Contribution"}${c.duesPeriod ? ` (${c.duesPeriod})` : ""}`,
      amount: formatCurrency(c.amount),
      method: contributionMethodLabel(c.paymentMethod),
      reference: c.transactionRef ?? null,
      paymentId: c.id,
      paidOn: formatDate(c.confirmedAt ?? c.createdAt),
    });
    if (!opened) toast.error("Your browser blocked the receipt window. Allow pop-ups for this site and try again.");
  }

  // Which dues are settled comes from the server: one month paid isn't the year, and a lifetime payment settles years it wasn't made on.
  const { data: summary } = useQuery({ queryKey: ["m-contribution-summary"], queryFn: getMyContributionSummary });
  const settledDues = new Set(summary?.paidCampaignIds ?? []);

  const { data: recurringGifts } = useQuery({
    queryKey: ["m-recurring-giving"],
    queryFn:  getMyRecurringGiving,
  });

  const cancelRecurringMut = useMutation({
    mutationFn: cancelRecurringGiving,
    onSuccess: () => {
      toast.success("Recurring gift cancelled");
      qc.invalidateQueries({ queryKey: ["m-recurring-giving"] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const isPensioner = profile?.employmentStatus === "Pensioner";
  const getMemberAmount = useCallback((c: Campaign) =>
    isPensioner && c.pensionerAmountPerMember != null ? c.pensionerAmountPerMember : c.amountPerMember,
  [isPensioner]);

  const allContributions = allContribData?.results ?? contribData?.results ?? [];

  const activeCampaigns = (campaignsData?.results ?? [])
    .filter((c) => c.status === "Active")
    .sort((a, b) => {
      const aHasPaid = allContributions.some((co) => co.campaignId === a.id && co.status !== "Rejected");
      const bHasPaid = allContributions.some((co) => co.campaignId === b.id && co.status !== "Rejected");
      // Fundraisers that have stopped taking money go last.
      const aEnded = a.givingAccess === "Nobody", bEnded = b.givingAccess === "Nobody";
      if (aEnded !== bEnded) return aEnded ? 1 : -1;
      if (aHasPaid !== bHasPaid) return aHasPaid ? 1 : -1;
      if (a.isMembershipCampaign !== b.isMembershipCampaign) return a.isMembershipCampaign ? -1 : 1;
      return 0;
    });

  const contributions = contribData?.results ?? [];
  const totalPages    = contribData?.totalPages ?? 1;
  const totalPaid     = allContributions
    .filter((c) => c.status === "Successful")
    .reduce((sum, c) => sum + c.amount, 0);

  const payMut = useMutation({
    mutationFn: ({ campaignId, amount, isMembership, setupRecurringGiving }: { campaignId: string; amount: number; isMembership?: boolean; setupRecurringGiving?: boolean }) => {
      // Built client-side (not baked into the backend's shared PaystackConfig
      // fallback) so the Paystack redirect lands back on THIS institution's
      // own subdomain, not the bare platform domain — see activate-membership's
      // callbackOrigin comment for the same reasoning.
      const callbackUrl = `${window.location.origin}/contributions/callback`;
      return isMembership
        ? renewMembership(campaignId, callbackUrl)
        : initiatePaystackPayment({ campaignId, amount, callbackUrl, setupRecurringGiving });
    },
    onSuccess: (data: { authorizationUrl?: string; reference?: string }) => {
      if (data?.authorizationUrl) {
        // See redirectingRef above — must be set before the localStorage
        // write so it's already true by the time onSettled's setPaying(null)
        // triggers this component's next render.
        redirectingRef.current = true;
        if (data.reference) {
          localStorage.setItem("alumni-paystack-pending-ref", data.reference);
        }
        window.location.href = data.authorizationUrl;
      } else {
        toast.success("Payment initiated.");
        qc.invalidateQueries({ queryKey: ["m-contributions"] });
        qc.invalidateQueries({ queryKey: ["m-campaigns"] });
      }
    },
    onError:   (e) => { toast.error(handleApiError(e)); setPayingContext(null); },
    onSettled: () => setPaying(null),
  });

  const openStatusModal = (reference: string, context?: { title: string; amount: number }) => {
    setStatusModalContext(context ?? null);
    localStorage.setItem("alumni-paystack-pending-ref", reference);
    notifyPendingRef();
  };

  const closeModal = () => {
    setStatusModalContext(null);
    localStorage.removeItem("alumni-paystack-pending-ref");
    notifyPendingRef();
  };

  return (
    <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto space-y-8 sm:space-y-10">

      {/* ── Page header ── */}
      <div className="animate-in fade-in slide-in-from-bottom-3 duration-500">
        <PageHeader
          title="Give"
          description="Pay your dues and support fundraisers."
        />
      </div>

      {/* ── Active campaigns ── */}
      <section className="space-y-4">
        <h2 className="text-[15px] font-bold" style={{ color: "var(--foreground)" }}>
          Active fundraisers &amp; dues
        </h2>

        <div className="flex flex-wrap items-center gap-2">
          <SourceFilterChips value={communityId} onChange={setCommunityId} divider={false} />
        </div>

        {activeCampaigns.length > 0 && (
          <div className={`grid grid-cols-1 xl:grid-cols-2 gap-4 ${CARD_GRID}`}>
            {activeCampaigns.map((c) => {
              const myPayment = allContributions
                .filter((co) => co.campaignId === c.id && co.status !== "Rejected")
                .sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime())[0];
              const membershipPaid = !!c.isMembershipCampaign && (settledDues.has(c.id) || myPayment?.status === "Pending");

              return (
                <CampaignCard
                  key={c.id}
                  campaign={c}
                  myPayment={myPayment}
                  membershipPaid={membershipPaid}
                  isPensioner={isPensioner}
                  getMemberAmount={getMemberAmount}
                  isPaying={payingCampaignId === c.id && payMut.isPending}
                  onPay={(amount, setupRecurringGiving) => {
                    if (amount > 0) {
                      setPaying(c.id);
                      setPayingContext({ title: c.title, amount });
                      payMut.mutate({ campaignId: c.id, amount, isMembership: !!c.isMembershipCampaign, setupRecurringGiving });
                    }
                  }}
                  onCheckStatus={() => myPayment?.transactionRef && openStatusModal(myPayment.transactionRef, { title: c.title, amount: myPayment.amount })}
                />
              );
            })}
          </div>
        )}
        {activeCampaigns.length === 0 && (
          <p className="text-[13px] py-2" style={{ color: "var(--muted-foreground)" }}>
            No active fundraisers here right now.
          </p>
        )}
      </section>

      {/* ── Recurring gifts — only shown once at least one exists; the toggle to
           create one lives on each campaign's own contribute page. ── */}
      {recurringGifts && recurringGifts.filter((r) => r.status === "Active" || r.status === "Paused").length > 0 && (
        <section className="space-y-4">
          <div>
            <h2 className="text-[15px] font-bold flex items-center gap-2" style={{ color: "var(--foreground)" }}>
              <RefreshCcw size={15} className="text-primary" />
              Recurring gifts
            </h2>
            <p className="text-[13px] mt-0.5" style={{ color: "var(--muted-foreground)" }}>
              Standing monthly gifts, charged automatically
            </p>
          </div>

          <div className={`grid grid-cols-1 sm:grid-cols-2 gap-3 ${CARD_GRID}`}>
            {recurringGifts.filter((r) => r.status === "Active" || r.status === "Paused").map((r) => (
              <div
                key={r.id}
                className="h-full rounded-2xl border p-4 flex items-start justify-between gap-3"
                style={{ borderColor: "var(--border)", background: "var(--card)" }}
              >
                <div className="min-w-0">
                  <p className="text-[13.5px] font-bold truncate" style={{ color: "var(--foreground)" }}>
                    {r.campaignTitle ?? "Fundraiser"}
                  </p>
                  <p className="text-[12px] mt-0.5 tabular-nums" style={{ color: "var(--muted-foreground)" }}>
                    {formatCurrency(r.amount)}/month
                    {r.cardLast4 && ` · ${r.cardType ?? "card"} •••• ${r.cardLast4}`}
                  </p>
                  <p className="text-[12px] mt-1" style={{ color: "var(--muted-foreground)" }}>
                    {r.status === "Paused" ? "Paused: fundraiser is no longer active" : `Next charge ${formatDate(r.nextChargeDate)}`}
                  </p>
                </div>
                <Button
                  size="sm"
                  variant="outline"
                  className="shrink-0"
                  disabled={cancelRecurringMut.isPending}
                  onClick={() => cancelRecurringMut.mutate(r.id)}
                >
                  Cancel
                </Button>
              </div>
            ))}
          </div>
        </section>
      )}

      {/* ── Payment history ── */}
      <section className="space-y-4">
        <div className="flex items-center justify-between">
          <div>
            <h2 className="text-[15px] font-bold" style={{ color: "var(--foreground)" }}>
              Payment history
            </h2>
            <p className="text-[13px] mt-0.5" style={{ color: "var(--muted-foreground)" }}>
              All your contributions over time
            </p>
          </div>
          {totalPaid > 0 && (
            <div className="text-right">
              <p className="text-[12px] font-semibold mb-0.5" style={{ color: "var(--muted-foreground)" }}>
                Total confirmed
              </p>
              <p
                className="font-[family-name:var(--font-display)] font-bold tabular-nums"
                style={{ fontSize: "1.25rem", color: "var(--primary)", letterSpacing: "-0.02em" }}
              >
                {formatCurrencyFit(totalPaid)}
              </p>
            </div>
          )}
        </div>

        {/* Table — desktop */}
        <div
          className="hidden sm:block rounded-2xl border overflow-hidden"
          style={{ borderColor: "var(--border)" }}
        >
          <div className="overflow-x-auto">
            <table className="w-full min-w-[600px] border-collapse">
              <thead>
                <tr style={{ background: "var(--secondary)", borderBottom: "1px solid var(--border)" }}>
                  {["Fundraiser / Dues", "Amount", "Method", "Status", "Date"].map((h) => (
                    <th
                      key={h}
                      className="text-left px-5 py-3.5 text-[12px] font-bold"
                      style={{ color: "var(--muted-foreground)" }}
                    >
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {isLoading ? (
                  <TableSkeleton rows={5} cols={5} />
                ) : contributions.length === 0 ? (
                  <tr>
                    <td colSpan={5} className="px-5 py-16 text-center">
                      <div className="space-y-2 max-w-xs mx-auto">
                        <div
                          className="w-12 h-12 rounded-full flex items-center justify-center mx-auto"
                          style={{ background: "var(--secondary)" }}
                        >
                          <TrendingUp size={20} style={{ color: "var(--muted-foreground)" }} />
                        </div>
                        <p className="text-[14px] font-semibold" style={{ color: "var(--foreground)" }}>
                          No payments yet
                        </p>
                        <p className="text-[13px]" style={{ color: "var(--muted-foreground)" }}>
                          Support a fundraiser or pay your dues above to get started.
                        </p>
                      </div>
                    </td>
                  </tr>
                ) : contributions.map((c, i) => (
                  <tr
                    key={c.id}
                    className="transition-colors"
                    style={{
                      borderBottom: i < contributions.length - 1 ? "1px solid var(--border)" : "none",
                      background: "var(--background)",
                    }}
                    onMouseEnter={e => (e.currentTarget.style.background = "var(--secondary)")}
                    onMouseLeave={e => (e.currentTarget.style.background = "var(--background)")}
                  >
                    <td className="px-5 py-4">
                      <p className="text-[14px] font-semibold" style={{ color: "var(--foreground)" }}>
                        {c.campaignTitle ?? "Contribution"}
                      </p>
                      {c.duesPeriod && <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>{c.duesPeriod}</p>}
                      <p className="text-[12px] mt-0.5 font-mono" style={{ color: "var(--muted-foreground)" }}>
                        #{c.id.slice(0, 8)}
                      </p>
                    </td>
                    <td className="px-5 py-4">
                      <span className="text-[14px] font-bold tabular-nums" style={{ color: "var(--foreground)" }}>
                        {formatCurrencyFit(c.amount)}
                      </span>
                    </td>
                    <td className="px-5 py-4">
                      <Badge variant="secondary" className="text-[12px] font-semibold">
                        {contributionMethodLabel(c.paymentMethod)}
                      </Badge>
                    </td>
                    <td className="px-5 py-4">
                      <Badge variant={statusVariant[c.status]} className="text-[12px] font-semibold">
                        {c.status}
                      </Badge>
                    </td>
                    <td className="px-5 py-4 text-right">
                      <span className="text-[13px]" style={{ color: "var(--muted-foreground)" }}>
                        {formatDate(c.confirmedAt ?? c.createdAt)}
                      </span>
                      {c.status === "Successful" && (
                        <button
                          type="button"
                          onClick={() => showReceipt(c)}
                          className="mt-1 block ml-auto text-[12px] font-semibold text-primary hover:underline"
                        >
                          Receipt
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        {/* Mobile list — stacked cards instead of table */}
        <div className="sm:hidden space-y-2">
          {isLoading ? (
            Array.from({ length: 4 }).map((_, i) => (
              <div
                key={i}
                className="rounded-xl border p-4 flex items-start gap-4"
                style={{ borderColor: "var(--border)", background: "var(--background)" }}
              >
                <Skeleton className="w-9 h-9 rounded-xl shrink-0" />
                <div className="flex-1 min-w-0 space-y-2">
                  <div className="flex items-start justify-between gap-2">
                    <Skeleton className="h-4 w-32" variant="text" />
                    <Skeleton className="h-4 w-16" variant="text" />
                  </div>
                  <Skeleton className="h-3 w-24" variant="text" />
                </div>
              </div>
            ))
          ) : contributions.length === 0 ? (
            <div className="py-12 text-center space-y-2">
              <div
                className="w-12 h-12 rounded-full flex items-center justify-center mx-auto"
                style={{ background: "var(--secondary)" }}
              >
                <TrendingUp size={20} style={{ color: "var(--muted-foreground)" }} />
              </div>
              <p className="text-[14px] font-semibold" style={{ color: "var(--foreground)" }}>No payments yet</p>
              <p className="text-[13px]" style={{ color: "var(--muted-foreground)" }}>
                Support a fundraiser or pay your dues above to get started.
              </p>
            </div>
          ) : contributions.map((c) => (
            <div
              key={c.id}
              className="rounded-xl border p-4 flex items-start gap-4"
              style={{ borderColor: "var(--border)", background: "var(--background)" }}
            >
              <div
                className="w-9 h-9 rounded-xl flex items-center justify-center shrink-0 mt-0.5"
                style={{ background: "var(--card)", border: "1px solid var(--border-emphasis, var(--border))" }}
              >
                <CreditCard size={16} style={{ color: "var(--primary)" }} />
              </div>
              <div className="flex-1 min-w-0">
                <div className="flex items-start justify-between gap-2">
                  <p className="text-[14px] font-semibold leading-snug" style={{ color: "var(--foreground)" }}>
                    {c.campaignTitle ?? "Contribution"}
                    {c.duesPeriod && <span className="block text-[12.5px] font-normal" style={{ color: "var(--muted-foreground)" }}>{c.duesPeriod}</span>}
                  </p>
                  <p className="text-[14px] font-bold tabular-nums shrink-0" style={{ color: "var(--foreground)" }}>
                    {formatCurrencyFit(c.amount)}
                  </p>
                </div>
                <div className="flex items-center gap-2 mt-1.5">
                  <Badge variant={statusVariant[c.status]} className="text-[12px] font-semibold">
                    {c.status}
                  </Badge>
                  <span className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>
                    {formatDate(c.confirmedAt ?? c.createdAt)}
                  </span>
                  {c.status === "Successful" && (
                    <button
                      type="button"
                      onClick={() => showReceipt(c)}
                      className="ml-auto text-[12px] font-semibold text-primary"
                    >
                      Receipt
                    </button>
                  )}
                </div>
              </div>
            </div>
          ))}
        </div>

        <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
      </section>

      <PaymentRedirectOverlay
        visible={!!payingContext}
        campaignTitle={payingContext?.title}
        amount={payingContext?.amount}
      />

      <PaymentStatusModal
        reference={pendingReference}
        open={!!pendingReference && !redirectingRef.current}
        campaignTitle={statusModalContext?.title}
        amount={statusModalContext?.amount}
        onClose={closeModal}
        onConfirmed={() => {
          // The member closes this themselves (Done), so they get to see the thank-you. Only the lists behind it refresh now.
          // Broad "m-contributions" prefix (not the current page's exact key)
          // so every page/variant of this query — including the campaign
          // detail page's ["m-contributions", { campaignId }] — refreshes too.
          qc.invalidateQueries({ queryKey: ["m-contributions"] });
          qc.invalidateQueries({ queryKey: ["m-contributions-all"] });
          qc.invalidateQueries({ queryKey: ["m-contributions-recent"] });
          qc.invalidateQueries({ queryKey: ["m-contribution-summary"] });
          qc.invalidateQueries({ queryKey: ["m-dues-options"] });
          qc.invalidateQueries({ queryKey: ["m-membership-status"] });
          qc.invalidateQueries({ queryKey: ["m-membership-current-unpaid"] });
          qc.invalidateQueries({ queryKey: ["m-current-membership-campaign"] });
          qc.invalidateQueries({ queryKey: ["m-campaigns"] });
          qc.invalidateQueries({ queryKey: ["m-recurring-giving"] });
          // The Calendar page reads its own separate campaigns/contributions/
          // membership queries over the same underlying data.
          qc.invalidateQueries({ queryKey: ["cal-campaigns"] });
          qc.invalidateQueries({ queryKey: ["cal-contributions"] });
          qc.invalidateQueries({ queryKey: ["cal-membership"] });
        }}
      />
    </div>
  );
}
