"use client";

import { useState, useSyncExternalStore } from "react";
import Link from "next/link";
import { useParams, usePathname, useRouter, useSearchParams } from "next/navigation";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import {
  Button, buttonVariants, Input, Dialog, DialogContent, DialogHeader, DialogTitle, DialogDescription, DialogFooter,
  RichText, ShareLinkButton, YouTubeEmbed, ZoomableImage, cn, formatCurrency, formatDate,
  ArrowRight, Check, CheckCircle2, Loader2, Lock, RefreshCcw, XCircle,
} from "@alumni/ui";
import { getCampaignById, getDuesOptions, getPaystackPaymentStatus, initiatePaystackPayment, initiatePaystackPaymentGuest, renewMembership } from "@/lib/member-api";
import { DuesPlanPicker, duesStandingText, useDuesChoice } from "@/components/member/dues-plan-picker";
import { duesPlansOffered, hasDuesChoice, otherDuesPrices } from "@/lib/dues";
import { useAuth } from "@/hooks/use-auth";
import { PledgeCard, useOpenPledge } from "@/components/member/pledge-card";
import { useDisabledFeatures } from "@/components/member/member-layout";
import { handleApiError } from "@/lib/api-client";
import type { Campaign } from "@/types";

/** What the page shows of the institution, read on the server (there is no client-side theme). */
export interface GiveBrand {
  name: string;
  logoUrl?: string | null;
}

// Hydration-safe read of the page's own URL: "" on the server and the first client render, then the real one.
function useShareUrl() {
  return useSyncExternalStore(() => () => {}, () => window.location.href.split("?")[0], () => "");
}

/** Three suggested amounts that start at the smallest gift, rounded to amounts people actually give. */
function suggestedAmounts(smallest: number) {
  const nice = (v: number) => (v < 50 ? Math.ceil(v / 5) * 5 : v < 500 ? Math.ceil(v / 10) * 10 : Math.ceil(v / 50) * 50);
  const base = Math.max(1, smallest);
  return Array.from(new Set([nice(base), nice(base * 2.5), nice(base * 5)]));
}

function isNotFound(err: unknown) {
  return (err as { response?: { status?: number } } | null)?.response?.status === 404;
}

function daysLeft(deadline: string) {
  return Math.ceil((new Date(deadline).getTime() - Date.now()) / 86_400_000);
}

/**
 * The page a fundraiser or a year of dues opens on, from the institution's website or a shared link. Anyone can read it.
 * A signed-in member pays as themselves; a visitor can give to a fundraiser without an account, or sign in and come back
 * here. Dues are a member's, so a visitor is asked to sign in or join instead.
 */
export default function PublicCampaignContributionPage({ brand }: { brand?: GiveBrand }) {
  const { campaignId } = useParams() as { campaignId: string };
  const pathname = usePathname();
  const searchParams = useSearchParams();
  const router = useRouter();
  const qc = useQueryClient();
  const sharedByMemberId = searchParams.get("ref") || undefined;
  const { user, isMember, isLoading: authLoading } = useAuth();
  const disabledFeatures = useDisabledFeatures();
  const recurringGivingEnabled = !disabledFeatures.has("RecurringGiving");
  const rawShareUrl = useShareUrl();
  // A member's shared link carries their id, so a guest who gives through it is credited to them.
  const shareUrl = rawShareUrl && user?.id ? `${rawShareUrl}?ref=${user.id}` : rawShareUrl;

  const [amount, setAmount] = useState("");
  const [email, setEmail] = useState("");
  const [makeMonthly, setMakeMonthly] = useState(false);
  const [showName, setShowName] = useState(false);

  const signInHref = `/login?redirect=${encodeURIComponent(pathname)}`;
  const joinHref = `/register?redirect=${encodeURIComponent(pathname)}`;
  // Pledging needs an account, so a visitor signs in (or registers) and comes back here with the pledge form open.
  const pledgeSignInHref = `/login?redirect=${encodeURIComponent(`${pathname}?pledge=1`)}`;
  const pledgeJoinHref = `/register?redirect=${encodeURIComponent(`${pathname}?pledge=1`)}`;
  const arrivedToPledge = searchParams.get("pledge") === "1";
  const clearPledgeMarker = () => {
    const rest = new URLSearchParams(searchParams.toString());
    rest.delete("pledge");
    const query = rest.toString();
    router.replace(query ? `${pathname}?${query}` : pathname, { scroll: false });
  };

  const { data: campaign, isPending, error } = useQuery({
    queryKey: ["pub-campaign", campaignId],
    queryFn: () => getCampaignById(campaignId),
    enabled: Boolean(campaignId),
    retry: (count, err) => count < 2 && !isNotFound(err),
  });

  // Paystack sends the payer back here with the reference; check it and show the result in place.
  const paymentReference = searchParams.get("reference") || searchParams.get("trxref") || undefined;
  const { data: paymentStatusResult } = useQuery({
    queryKey: ["campaign-payment-status", paymentReference],
    queryFn: () => getPaystackPaymentStatus(paymentReference!),
    enabled: Boolean(paymentReference),
    refetchInterval: (query) => {
      const s = query.state.data?.status?.toLowerCase();
      return s && s !== "pending" && s !== "unknown" ? false : 4000;
    },
  });
  const returnedStatus = paymentReference ? (paymentStatusResult?.status?.toLowerCase() ?? "loading") : null;
  const returnedIsFinal = returnedStatus ? !["loading", "pending", "unknown"].includes(returnedStatus) : false;
  const returnedSucceeded = ["confirmed", "success", "successful"].includes(returnedStatus ?? "");
  const [creditedThisVisit, setCreditedThisVisit] = useState(false);
  if (returnedSucceeded && !creditedThisVisit) {
    setCreditedThisVisit(true);
    qc.invalidateQueries({ queryKey: ["pub-campaign", campaignId] });
  }

  const { data: duesOptions } = useQuery({
    queryKey: ["m-dues-options", campaignId],
    queryFn: () => getDuesOptions(campaignId),
    enabled: isMember && !!campaign?.isMembershipCampaign,
  });
  const dues = useDuesChoice(duesOptions);

  const payMutation = useMutation({
    mutationFn: (c: Campaign) => {
      const amountToPay = c.isMembershipCampaign ? dues.amount : Number(amount);
      // Back to this same page on this institution's own address, so the payer sees the result where they paid.
      const callbackUrl = `${window.location.origin}${pathname}`;
      if (isMember && c.isMembershipCampaign) return renewMembership(campaignId, callbackUrl, dues.choice);
      if (isMember) {
        return initiatePaystackPayment({
          campaignId, amount: amountToPay, callbackUrl,
          showOnWallOfSupport: !c.isMembershipCampaign && showName,
          setupRecurringGiving: !c.isMembershipCampaign && makeMonthly && (c.givingAccess ?? "Anyone") === "Anyone",
        });
      }
      return initiatePaystackPaymentGuest({ campaignId, amount: amountToPay, email: email.trim(), callbackUrl, sharedByMemberId });
    },
    onSuccess: (result: { authorizationUrl: string }) => { window.location.href = result.authorizationUrl; },
    onError: (error) => toast.error("We couldn't start the payment", { description: handleApiError(error) }),
  });

  // Pledge-first fundraisers, and those past their deadline that only take pledgers: only a member paying off an open pledge may give.
  const pledgersOnly = !!campaign && !campaign.isMembershipCampaign && campaign.givingAccess === "PledgersOnly";
  const { pledge: openPledge, isLoading: openPledgeLoading } = useOpenPledge(campaignId, isMember && pledgersOnly);
  // Start a pledger off with what is still to come; they can change it to pay part of it.
  const [prefilledPledgeId, setPrefilledPledgeId] = useState<string | null>(null);
  if (pledgersOnly && openPledge && prefilledPledgeId !== openPledge.id) {
    setPrefilledPledgeId(openPledge.id);
    if (openPledge.outstanding > 0) setAmount(String(openPledge.outstanding));
  }

  const header = (
    <header className="border-b border-border/60">
      <div className="mx-auto flex max-w-5xl items-center justify-between gap-4 px-5 py-4">
        <Link href="/" className="flex min-w-0 items-center gap-2.5">
          {brand?.logoUrl && <img src={brand.logoUrl} alt="" className="h-8 w-auto shrink-0" />}
          <span className="truncate text-[15px] font-semibold">{brand?.name ?? "Home"}</span>
        </Link>
        {!authLoading && (user ? (
          <Link href="/dashboard" className="shrink-0 text-[13px] font-medium text-muted-foreground hover:text-foreground">My portal</Link>
        ) : (
          <nav className="flex shrink-0 items-center gap-4 text-[13px]">
            <Link href={signInHref} className="text-muted-foreground hover:text-foreground">Sign in</Link>
            <Link href={joinHref} className="font-semibold text-primary hover:underline">Join</Link>
          </nav>
        ))}
      </div>
    </header>
  );

  // Pending (not "loading"): the server render and the first browser render both have no data yet, so both draw this.
  if (isPending) {
    return (
      <div className="min-h-dvh bg-background text-foreground">
        {header}
        <div className="mx-auto max-w-5xl px-5 py-10" aria-busy="true" aria-label="Loading">
          <div className="h-8 w-2/3 max-w-md animate-pulse bg-muted motion-reduce:animate-none" />
          <div className="mt-4 h-4 w-full max-w-xl animate-pulse bg-muted motion-reduce:animate-none" />
          <div className="mt-2 h-4 w-4/5 max-w-lg animate-pulse bg-muted motion-reduce:animate-none" />
        </div>
      </div>
    );
  }

  if (!campaign) {
    return (
      <div className="min-h-dvh bg-background text-foreground">
        {header}
        <main className="mx-auto max-w-md px-5 py-20 text-center">
          <h1 className="text-2xl font-semibold tracking-tight">{isNotFound(error) ? "Nothing to see here." : "This page could not load."}</h1>
          <p className="mt-3 text-[14px] text-muted-foreground text-pretty">
            {isNotFound(error) ? "It may have ended, or the link may be wrong. Ask whoever sent it for the current link." : "Check your connection and try again in a moment."}
          </p>
          <Link href="/" className="mt-6 inline-block text-[14px] font-semibold text-primary hover:underline">Go to the homepage</Link>
        </main>
      </div>
    );
  }

  const isDues = campaign.isMembershipCampaign;
  const duesStanding = isDues && duesOptions ? duesStandingText(duesOptions) : null;
  const nothingToPay = isDues && !!duesOptions && duesPlansOffered(duesOptions).length === 0;
  const isClosed = campaign.status !== "Active";
  const openEnded = !isDues && campaign.targetAmount <= 0;
  const pct = campaign.targetAmount > 0 ? Math.min(Math.round((campaign.collectedAmount / campaign.targetAmount) * 100), 100) : 0;
  const remaining = !isDues ? daysLeft(campaign.deadline) : null;
  const access = isDues ? "Anyone" : (campaign.givingAccess ?? "Anyone");
  const takesPledges = !isDues && (campaign.takesPledges ?? !!campaign.allowPledges);
  // Paying off a pledge: any part of it will do, so the fundraiser's smallest gift doesn't apply.
  const smallest = pledgersOnly ? 0 : Math.max(0, campaign.amountPerMember);
  const numericAmount = Number(amount);
  const amountTooSmall = !isDues && amount !== "" && numericAmount > 0 && numericAmount < smallest;
  const canPay = isDues ? isMember && dues.amount > 0 : numericAmount > 0 && !amountTooSmall;
  const presets = isDues || pledgersOnly ? [] : suggestedAmounts(smallest || 50);
  const emailInvalid = email.trim() !== "" && !/^\S+@\S+\.\S+$/.test(email.trim());

  const progress = isDues ? null : (
    <section aria-label="Progress" className="border-y border-border/60 py-5">
      <div className="flex items-end justify-between gap-4">
        <div>
          <p className="text-2xl font-bold tabular-nums">{formatCurrency(campaign.collectedAmount)}</p>
          <p className="mt-0.5 text-[13px] text-muted-foreground">{openEnded ? "raised so far" : `raised of ${formatCurrency(campaign.targetAmount)}`}</p>
        </div>
        {!openEnded && <p className="text-[15px] font-semibold tabular-nums">{pct}%</p>}
      </div>
      {!openEnded && (
        <div className="mt-3 h-1.5 w-full bg-muted" role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label={`${pct}% of the target`}>
          <div className="h-full bg-primary" style={{ width: `${pct}%` }} />
        </div>
      )}
      <p className="mt-3 text-[13px] text-muted-foreground tabular-nums">
        {campaign.paidCount === 0 ? "Be the first to give" : `${campaign.paidCount.toLocaleString("en-GH")} ${campaign.paidCount === 1 ? "person has" : "people have"} given`}
        {!isClosed && remaining != null && remaining >= 0 && ` · ${remaining === 0 ? "closes today" : `${remaining} ${remaining === 1 ? "day" : "days"} left`}`}
      </p>
    </section>
  );

  const payPanel = (
    <section aria-labelledby="pay-heading" className="border border-border bg-card p-5 sm:p-6">
      <h2 id="pay-heading" className="text-[17px] font-semibold">{isDues ? "Pay your dues" : "Give to this fundraiser"}</h2>

      {isClosed ? (
        <p className="mt-3 text-[14px] text-muted-foreground">
          {isDues ? "These dues are no longer being collected." : "This fundraiser has closed."} Thank you to everyone who took part.
        </p>
      ) : access === "Nobody" ? (
        <p className="mt-3 text-[14px] text-muted-foreground">
          This fundraiser&apos;s deadline has passed, so it is no longer taking payments. Thank you to everyone who took part.
        </p>
      ) : pledgersOnly && !isMember ? (
        <div className="mt-4 space-y-4">
          {takesPledges ? (
            <>
              <p className="text-[14px] text-muted-foreground text-pretty">
                This fundraiser takes pledges first. Sign in and pledge what you plan to give and by when. Then you can pay it off here, all at once or a bit at a time.
              </p>
              <Link href={pledgeSignInHref} className={cn(buttonVariants({ size: "lg" }), "w-full")}>Sign in to pledge <ArrowRight size={16} /></Link>
              <p className="text-center text-[13px] text-muted-foreground">
                Already pledged? <Link href={signInHref} className="font-semibold text-foreground underline underline-offset-2">Sign in to pay it off</Link>
              </p>
            </>
          ) : (
            <>
              <p className="text-[14px] text-muted-foreground text-pretty">
                The deadline has passed. Members who pledged before it can still pay off their pledge.
              </p>
              <Link href={signInHref} className={cn(buttonVariants({ size: "lg" }), "w-full")}>Sign in to pay your pledge <ArrowRight size={16} /></Link>
            </>
          )}
          {!authLoading && takesPledges && (
            <p className="text-center text-[13px] text-muted-foreground">
              Not a member yet? <Link href={pledgeJoinHref} className="font-semibold text-foreground underline underline-offset-2">Join {brand?.name ?? "us"}</Link>
            </p>
          )}
        </div>
      ) : pledgersOnly && openPledgeLoading ? (
        <div className="mt-4 flex items-center gap-2 text-[14px] text-muted-foreground"><Loader2 size={16} className="animate-spin motion-reduce:animate-none" /> Checking your pledge…</div>
      ) : pledgersOnly && !openPledge ? (
        <div className="mt-4 space-y-4">
          {takesPledges ? (
            <>
              <p className="text-[14px] text-muted-foreground text-pretty">
                This fundraiser takes pledges first. Pledge what you plan to give and by when, then pay it off here, all at once or a bit at a time.
              </p>
              <PledgeCard campaignId={campaign.id} campaignTitle={campaign.title} closesOn={campaign.deadline} allowNew pledgeFirst afterDeadline={campaign.afterDeadline} openOnArrival={arrivedToPledge} onArrivalHandled={clearPledgeMarker} />
            </>
          ) : (
            <p className="text-[14px] text-muted-foreground text-pretty">
              The deadline has passed. Only members paying off a pledge they made before it can still give.
            </p>
          )}
        </div>
      ) : isDues && !isMember ? (
        <div className="mt-4 space-y-4">
          <div className="flex items-baseline justify-between gap-3 border-b border-border/60 pb-4">
            <span className="text-[13px] text-muted-foreground">Amount</span>
            <span className="text-2xl font-bold tabular-nums">{formatCurrency(campaign.amountPerMember)}</span>
          </div>
          {hasDuesChoice(campaign) && <p className="text-[14px] tabular-nums">For the full year, {otherDuesPrices(campaign, false)}.</p>}
          <p className="text-[14px] text-muted-foreground text-pretty">Dues are paid by members, so they are kept on your record. Sign in and you will come straight back here to pay.</p>
          <Link href={signInHref} className={cn(buttonVariants({ size: "lg" }), "w-full")}>Sign in to pay <ArrowRight size={16} /></Link>
          <p className="text-center text-[13px] text-muted-foreground">
            Not a member yet? <Link href={joinHref} className="font-semibold text-foreground underline underline-offset-2">Join {brand?.name ?? "us"}</Link>
          </p>
        </div>
      ) : (
        <form
          className="mt-4 space-y-4"
          onSubmit={(e) => { e.preventDefault(); if (canPay && !emailInvalid) payMutation.mutate(campaign); }}
        >
          {pledgersOnly && openPledge && (
            <p className="text-[14px] text-pretty">
              Paying off your pledge of <span className="font-semibold tabular-nums">{formatCurrency(openPledge.amount)}</span>
              {openPledge.paid > 0 && <>: <span className="font-semibold tabular-nums">{formatCurrency(openPledge.outstanding)}</span> still to go</>}.
              {" "}Pay it all now or just a part.
            </p>
          )}
          {isMember && user && (
            <p className="text-[13px] text-muted-foreground">Paying as <span className="font-semibold text-foreground">{user.firstName} {user.lastName}</span></p>
          )}

          {duesStanding && <p className="border border-border bg-muted/30 px-4 py-3 text-[14px]"><span className="font-semibold">{duesStanding.title}</span>{duesStanding.note && <span className="block text-[13px] text-muted-foreground">{duesStanding.note}</span>}</p>}
          {isDues && duesOptions && <DuesPlanPicker options={duesOptions} choice={dues.choice} onChange={dues.setChoice} />}
          {isDues ? !hasDuesChoice(campaign) && !duesOptions?.isPaidInFull && (
            <div className="flex items-center justify-between gap-3 border border-border bg-muted/30 px-4 py-3">
              <span className="flex items-center gap-2 text-[13px] text-muted-foreground"><Lock size={14} /> Set by {brand?.name ?? "your association"}</span>
              <span className="text-xl font-bold tabular-nums">{formatCurrency(duesOptions?.yearAmount ?? campaign.amountPerMember)}</span>
            </div>
          ) : (
            <fieldset className="space-y-2.5">
              <legend className="mb-2 text-[13px] font-medium">Amount (GHS)</legend>
              {presets.length > 0 && <div className="grid grid-cols-3 gap-2">
                {presets.map((v) => (
                  <button
                    key={v}
                    type="button"
                    aria-pressed={numericAmount === v}
                    onClick={() => setAmount(String(v))}
                    className={cn(
                      "h-11 border text-[14px] font-semibold tabular-nums transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary",
                      numericAmount === v ? "border-primary bg-primary text-primary-foreground" : "border-border hover:border-foreground/40",
                    )}
                  >
                    {formatCurrency(v).replace(/\.00$/, "")}
                  </button>
                ))}
              </div>}
              <div className="relative">
                <span className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[13px] text-muted-foreground">GHS</span>
                <Input
                  type="number" inputMode="decimal" min={smallest || 0.01} step={0.01}
                  aria-label="Another amount, in Ghana cedis"
                  placeholder="Another amount"
                  value={amount}
                  onChange={(e) => setAmount(e.target.value)}
                  className="h-11 pl-12 text-[15px] tabular-nums"
                />
              </div>
              {smallest > 0 && (
                <p className={cn("text-[12px]", amountTooSmall ? "text-destructive" : "text-muted-foreground")}>The smallest gift is {formatCurrency(smallest)}.</p>
              )}
            </fieldset>
          )}

          {!isMember && !isDues && (
            <div className="space-y-1.5">
              <label htmlFor="give-email" className="block text-[13px] font-medium">Email for your receipt <span className="font-normal text-muted-foreground">(optional)</span></label>
              <Input id="give-email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="you@example.com" className="h-11" aria-invalid={emailInvalid || undefined} />
              {emailInvalid && <p className="text-[12px] text-destructive">Check this email address.</p>}
            </div>
          )}

          {isMember && !isDues && (
            <div className="space-y-2.5">
              {recurringGivingEnabled && access === "Anyone" && (
                <label className="flex cursor-pointer items-start gap-2.5 text-[13px]">
                  <input type="checkbox" className="mt-0.5 h-4 w-4 accent-[var(--color-primary)]" checked={makeMonthly} onChange={(e) => setMakeMonthly(e.target.checked)} />
                  <span><span className="flex items-center gap-1.5 font-medium"><RefreshCcw size={13} /> Give this every month</span><span className="text-muted-foreground">Stop any time from your contributions.</span></span>
                </label>
              )}
              <label className="flex cursor-pointer items-start gap-2.5 text-[13px]">
                <input type="checkbox" className="mt-0.5 h-4 w-4 accent-[var(--color-primary)]" checked={showName} onChange={(e) => setShowName(e.target.checked)} />
                <span><span className="font-medium">Show my name among the supporters</span><span className="block text-muted-foreground">Your amount is never shown.</span></span>
              </label>
            </div>
          )}

          {!nothingToPay && <Button type="submit" size="lg" className="w-full" disabled={!canPay || emailInvalid || payMutation.isPending}>
            {payMutation.isPending ? (
              <><Loader2 size={16} className="animate-spin motion-reduce:animate-none" /> Opening secure checkout…</>
            ) : (
              <>
                {isDues ? (dues.amount > 0 ? `Pay ${formatCurrency(dues.amount)}` : "Loading your dues") : canPay ? `${pledgersOnly ? "Pay" : "Give"} ${formatCurrency(numericAmount)}${makeMonthly && isMember && access === "Anyone" ? " a month" : ""}` : amountTooSmall ? `Give at least ${formatCurrency(smallest)}` : "Choose an amount"}
                <ArrowRight size={16} />
              </>
            )}
          </Button>}
          {!nothingToPay && <p className="text-center text-[12px] text-muted-foreground">Card or mobile money, through Paystack.</p>}

          {!user && !authLoading && !isDues && !isClosed && takesPledges && (
            <Link href={pledgeSignInHref} className="block text-center text-[13px] font-semibold text-primary underline-offset-2 hover:underline">
              Can&apos;t give right now? Sign in to pledge for later
            </Link>
          )}

          {!isMember && !authLoading && (
            <p className="border-t border-border/60 pt-4 text-center text-[13px] text-muted-foreground text-pretty">
              Already a member? <Link href={signInHref} className="font-semibold text-foreground underline underline-offset-2">Sign in</Link> so this gift is kept on your record.
            </p>
          )}

          {isMember && !isDues && (
            <PledgeCard campaignId={campaign.id} campaignTitle={campaign.title} closesOn={campaign.deadline} allowNew={takesPledges} afterDeadline={campaign.afterDeadline} openOnArrival={arrivedToPledge} onArrivalHandled={clearPledgeMarker} />
          )}
        </form>
      )}
    </section>
  );

  return (
    <div className="min-h-dvh bg-background text-foreground">
      {header}

      <main className="mx-auto max-w-5xl px-5 pb-16">
        {/* One copy of everything. On a phone the way to give comes right after the title; on a wide screen it sits beside the story. */}
        <div className="grid grid-cols-1 gap-8 pt-6 lg:grid-cols-[minmax(0,1fr)_380px] lg:grid-rows-[auto_1fr] lg:gap-x-12 lg:gap-y-0 lg:pt-10">
          <div className="min-w-0 lg:col-start-1 lg:row-start-1">
            {campaign.bannerImageUrl && (
              <ZoomableImage src={campaign.bannerImageUrl} alt="" wrapperClassName="mb-6 aspect-[16/7] bg-muted" className="h-full w-full object-cover" />
            )}
            <p className="text-[12px] font-semibold text-muted-foreground">
              {isDues ? `Membership dues${campaign.membershipYear ? ` · ${campaign.membershipYear}` : ""}` : isClosed ? "Closed fundraiser" : remaining != null && remaining < 0 ? `Fundraiser · deadline was ${formatDate(campaign.deadline)}` : `Fundraiser · closes ${formatDate(campaign.deadline)}`}
            </p>
            <h1 className="mt-2 text-3xl font-bold tracking-tight text-balance sm:text-4xl">{campaign.title}</h1>
          </div>

          <aside className="space-y-6 self-start lg:sticky lg:top-6 lg:col-start-2 lg:row-span-2 lg:row-start-1">
            {progress}
            {payPanel}
          </aside>

          <div className="min-w-0 lg:col-start-1 lg:row-start-2">
            {campaign.description && <RichText className="text-[15px] leading-relaxed text-foreground/85 lg:mt-6" content={campaign.description} />}
            {campaign.youtubeVideoUrl && <div className="mt-8"><YouTubeEmbed url={campaign.youtubeVideoUrl} /></div>}

            <div className="mt-8 flex items-center gap-3 border-t border-border/60 pt-6">
              <ShareLinkButton url={shareUrl} title={campaign.title} shareLabel="Share this page" onSuccess={(r) => r === "copied" && toast.success("Link copied")} />
              <span className="text-[13px] text-muted-foreground">{isDues ? "Remind another member." : "Every share helps."}</span>
            </div>
          </div>
        </div>
      </main>

      <footer className="border-t border-border/60">
        <p className="mx-auto max-w-5xl px-5 py-6 text-center text-[12px] text-muted-foreground">
          {brand?.name ?? "This community"} runs on <a href="https://alumunion.com" className="font-medium text-foreground/80 hover:underline">AlumUnion</a>. Payments are processed securely by Paystack.
        </p>
      </footer>

      {/* Back from Paystack: the result, right here. */}
      <Dialog open={Boolean(paymentReference)} onOpenChange={() => {}}>
        <DialogContent size="default">
          <DialogHeader>
            <DialogTitle>{!returnedIsFinal ? "Checking your payment" : returnedSucceeded ? "Thank you" : "We couldn't confirm this payment"}</DialogTitle>
            <DialogDescription>
              {!returnedIsFinal
                ? "This only takes a moment."
                : returnedSucceeded
                  ? (paymentStatusResult?.message ?? "Your payment has been received.")
                  : (paymentStatusResult?.message ?? "If money left your account, it will show here shortly. You don't need to pay again.")}
            </DialogDescription>
          </DialogHeader>
          <div className={cn(
            "mt-2 flex items-center gap-3 border p-4 text-sm font-medium",
            !returnedIsFinal ? "border-border" : returnedSucceeded ? "border-success/30 text-success" : "border-warning/30 text-warning",
          )}>
            {!returnedIsFinal ? <Loader2 size={18} className="shrink-0 animate-spin motion-reduce:animate-none" /> : returnedSucceeded ? <CheckCircle2 size={18} className="shrink-0" /> : <XCircle size={18} className="shrink-0" />}
            {!returnedIsFinal ? "Confirming with Paystack…" : returnedSucceeded ? (isDues ? "Your dues are paid." : "Your gift is in.") : "Status not confirmed yet"}
          </div>
          {returnedIsFinal && (
            <DialogFooter>
              {returnedSucceeded && !user && !isDues && (
                <Link href={joinHref} className={buttonVariants({ variant: "outline" })}>Join {brand?.name ?? "us"}</Link>
              )}
              <Button onClick={() => router.replace(pathname)}>{returnedSucceeded ? <><Check size={16} /> Done</> : "Close"}</Button>
            </DialogFooter>
          )}
        </DialogContent>
      </Dialog>
    </div>
  );
}
