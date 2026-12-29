"use client";

import { EmptyState } from "@/components/member/states";
import { useEffect, useState } from "react";
import { RichText } from "@alumni/ui";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useParams, useRouter } from "next/navigation";
import { useAuth } from "@/hooks/use-auth";
import { PledgeCard, useOpenPledge } from "@/components/member/pledge-card";
import {
  CreditCard, Loader2, ArrowLeft, Calendar, Target,
  Users, CheckCircle2, Award, Copy, Check,
  Share2, ExternalLink, AlertCircle, Megaphone, HeartHandshake,
} from "@alumni/ui";
import Link from "next/link";
import { toast } from "sonner";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Progress } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { YouTubeEmbed } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { ZoomableImage } from "@alumni/ui";
import { formatCurrency, formatCurrencyFit, formatDate, cn } from "@alumni/ui";
import {
  getCampaignById, getMyProfile,
  initiatePaystackPayment, renewMembership, getMyContributions,
  getCampaignUpdates, getWallOfSupport, getDuesOptions,
} from "@/lib/member-api";
import { SourceBadge } from "@/components/member/source-badge";
import { handleApiError } from "@/lib/api-client";
import type { Campaign } from "@/types";
import { PaymentRedirectOverlay } from "@/components/member/payment-redirect-overlay";
import { useDisabledFeatures } from "@/components/member/member-layout";
import { DuesPlanPicker, duesStandingText, useDuesChoice } from "@/components/member/dues-plan-picker";
import { duesPlansOffered, hasDuesChoice } from "@/lib/dues";
import { fundraiserDateLabel } from "@/lib/fundraiser-date";

export default function CampaignDetailPage() {
  useAuth();
  const { id } = useParams() as { id: string };
  const router = useRouter();
  const [amount, setAmount]         = useState("");
  const [preset, setPreset]         = useState<number | null>(null);
  const [shareCopied, setShareCopied] = useState(false);
  const [redirecting, setRedirecting] = useState(false);
  const [showOnWall, setShowOnWall] = useState(false);
  const [makeMonthly, setMakeMonthly] = useState(false);
  // On a phone the amount and Pay button sit below the story, so a bar offers them until they scroll into view.
  const [payPanel, setPayPanel] = useState<HTMLElement | null>(null);
  const [payPanelReached, setPayPanelReached] = useState(false);
  useEffect(() => {
    if (!payPanel) return;
    const observer = new IntersectionObserver(([entry]) => {
      setPayPanelReached(entry.isIntersecting || entry.boundingClientRect.top < 0);
    }, { rootMargin: "0px 0px -120px 0px" });
    observer.observe(payPanel);
    return () => observer.disconnect();
  }, [payPanel]);
  const disabledFeatures = useDisabledFeatures();
  const recurringGivingEnabled = !disabledFeatures.has("RecurringGiving");
  const qc = useQueryClient();

  const { data: campaign, isLoading } = useQuery({
    queryKey: ["campaign", id],
    queryFn:  () => getCampaignById(id),
  });

  const { data: myContributions } = useQuery({
    queryKey: ["m-contributions", { campaignId: id }],
    queryFn:  () => getMyContributions({ campaignId: id }),
  });

  const { data: profile } = useQuery({
    queryKey: ["m-profile"],
    queryFn:  getMyProfile,
  });

  const { data: duesOptions, isError: duesOptionsFailed, refetch: refetchDuesOptions } = useQuery({
    queryKey: ["m-dues-options", id],
    queryFn:  () => getDuesOptions(id),
    enabled:  !!campaign?.isMembershipCampaign,
  });
  const dues = useDuesChoice(duesOptions);

  const { data: updates = [], isLoading: updatesLoading } = useQuery({
    queryKey: ["campaign-updates", id],
    queryFn:  () => getCampaignUpdates(id),
  });

  const { data: wallOfSupport = [] } = useQuery({
    queryKey: ["campaign-wall", id],
    queryFn:  () => getWallOfSupport(id),
  });

  const payMut = useMutation({
    mutationFn: (payAmount: number) => {
      // Built client-side so the Paystack redirect lands back on THIS
      // institution's own subdomain, not the backend's shared fallback host.
      const callbackUrl = `${window.location.origin}/contributions/callback`;
      return campaign?.isMembershipCampaign
        ? renewMembership(id, callbackUrl, dues.choice)
        : initiatePaystackPayment({ campaignId: id, amount: payAmount, callbackUrl, showOnWallOfSupport: showOnWall, setupRecurringGiving: makeMonthly && (campaign?.givingAccess ?? "Anyone") === "Anyone" });
    },
    onSuccess: (data: { authorizationUrl?: string }) => {
      if (data?.authorizationUrl) {
        window.location.href = data.authorizationUrl;
      } else {
        setRedirecting(false);
        toast.success("Payment initiated.");
        qc.invalidateQueries({ queryKey: ["campaign", id] });
        qc.invalidateQueries({ queryKey: ["m-contributions"] });
        qc.invalidateQueries({ queryKey: ["m-dues-options", id] });
        qc.invalidateQueries({ queryKey: ["m-contributions-all"] });
        qc.invalidateQueries({ queryKey: ["m-contributions-recent"] });
        qc.invalidateQueries({ queryKey: ["m-campaigns"] });
        qc.invalidateQueries({ queryKey: ["m-recurring-giving"] });
        qc.invalidateQueries({ queryKey: ["m-membership-status"] });
        qc.invalidateQueries({ queryKey: ["m-membership-current-unpaid"] });
        qc.invalidateQueries({ queryKey: ["m-current-membership-campaign"] });
        qc.invalidateQueries({ queryKey: ["cal-campaigns"] });
        qc.invalidateQueries({ queryKey: ["cal-contributions"] });
        qc.invalidateQueries({ queryKey: ["cal-membership"] });
      }
    },
    onError: (e) => { setRedirecting(false); toast.error(handleApiError(e)); },
  });

  // Pledge-first fundraisers, and those past their deadline that only take pledgers: only a member paying off an open pledge may give.
  const { pledge: openPledge, isLoading: openPledgeLoading } = useOpenPledge(
    id, !!campaign && !campaign.isMembershipCampaign && campaign.givingAccess === "PledgersOnly");

  /* ── Loading ── */
  if (isLoading) {
    return (
      <div className="p-6 lg:p-10 max-w-5xl mx-auto space-y-6 animate-pulse">
        <div className="h-6 w-28 rounded-lg" style={{ background: "var(--secondary)" }} />
        <div className="h-64 w-full rounded-2xl" style={{ background: "var(--secondary)" }} />
        <div className="space-y-3">
          <div className="h-8 w-2/3 rounded-lg" style={{ background: "var(--secondary)" }} />
          <div className="h-4 w-full rounded-lg" style={{ background: "var(--secondary)" }} />
          <div className="h-4 w-4/5 rounded-lg" style={{ background: "var(--secondary)" }} />
        </div>
      </div>
    );
  }

  if (!campaign) return (
    <div className="p-6 lg:p-10 max-w-5xl mx-auto">
      <Button variant="ghost" size="sm" className="mb-6 font-semibold gap-2" onClick={() => router.push("/contributions")}>
        <ArrowLeft size={15} /> Back
      </Button>
      <EmptyState
        scene="gone"
        title="Not found"
        description="This may have ended or the link is incorrect."
      />
    </div>
  );

  /* ── Derived values ── */
  const hasPaid        = myContributions?.results.some(c => c.status === "Successful" || c.status === "Pending");
  const isMembership   = !!campaign.isMembershipCampaign;
  // An offline payment the institution hasn't confirmed yet: wait for it rather than invite a second one.
  const duesPending    = isMembership && !!myContributions?.results.some(c => c.status === "Pending");
  const membershipPaid = isMembership && !!duesOptions?.isPaidInFull;
  const duesStanding   = duesOptions ? duesStandingText(duesOptions) : null;
  const duesToPay      = !!duesOptions && !duesPending && duesPlansOffered(duesOptions).length > 0;
  const isPensioner    = profile?.employmentStatus === "Pensioner";
  const memberAmount   = isPensioner && campaign.pensionerAmountPerMember != null
    ? campaign.pensionerAmountPerMember : campaign.amountPerMember;

  const pct = isMembership && campaign.totalEligibleMembers
    ? Math.round((campaign.paidCount / campaign.totalEligibleMembers) * 100)
    : campaign.targetAmount > 0
      ? Math.round((campaign.collectedAmount / campaign.targetAmount) * 100) : 0;

  const access         = isMembership ? "Anyone" : (campaign.givingAccess ?? "Anyone");
  const takesPledges   = !isMembership && (campaign.takesPledges ?? !!campaign.allowPledges);
  const pledgersOnly   = access === "PledgersOnly";
  const payingPledge   = pledgersOnly && !!openPledge;
  // A fundraiser with no set amount (0) leaves the box empty: the member must type what they want to give.
  // Someone paying off a pledge starts with what is still to come.
  const suggested      = payingPledge ? openPledge.outstanding
    : !isMembership && campaign.amountPerMember > 0 ? campaign.amountPerMember : 0;
  const memberChooses  = !isMembership && campaign.amountPerMember <= 0;
  const displayAmount  = isMembership ? String(dues.amount) : (amount || (suggested > 0 ? String(suggested) : ""));
  const numericAmount  = Number(displayAmount);
  const isValidAmount  = numericAmount > 0;
  const isActive       = campaign.status === "Active";
  const showGiveForm   = isActive && (access === "Anyone" || payingPledge);
  const canPay         = showGiveForm && isValidAmount && (!isMembership || duesToPay);
  const monthlyAllowed = access === "Anyone";

  const publicLink = typeof window !== "undefined"
    ? `${window.location.origin}/payment-campaign/${id}`
    : `/payment-campaign/${id}`;

  function copyLink() {
    void navigator.clipboard.writeText(publicLink);
    setShareCopied(true);
    toast.success("Link copied to clipboard.");
    setTimeout(() => setShareCopied(false), 2500);
  }

  return (
    <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto pb-20">

      {/* ── Nav row ── */}
      <div className="flex items-center justify-between mb-6 sm:mb-8">
        <button
          onClick={() => router.push("/contributions")}
          className="flex items-center gap-1.5 text-[13.5px] font-semibold transition-colors hover:underline"
          style={{ color: "var(--muted-foreground)" }}
        >
          <ArrowLeft size={15} /> Back
        </button>
        <Badge variant={isActive ? "success" : "secondary"} className="text-[12px] font-bold">
          {campaign.status}
        </Badge>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 lg:gap-12">

        {/* ════════════════════════════════════════════
            LEFT — main content
        ════════════════════════════════════════════ */}
        <div className="lg:col-span-7 space-y-8">

          {/* Title + meta */}
          <div>
            {isMembership && (
              <p className="text-[12px] font-bold mb-2" style={{ color: "var(--primary)" }}>
                Membership dues
              </p>
            )}
            <h1
              className="font-[family-name:var(--font-display)] leading-tight mb-4"
              style={{ fontSize: "clamp(1.5rem, 3.5vw, 2.25rem)", fontWeight: 700, letterSpacing: "-0.02em", color: "var(--foreground)" }}
            >
              {campaign.title}
            </h1>
            <SourceBadge communityId={campaign.communityId} communityName={campaign.communityName} yearGroups={campaign.yearGroups} className="mb-3" />
            <div className="flex flex-wrap gap-x-5 gap-y-2">
              {[
                { icon: Calendar, text: `${fundraiserDateLabel(campaign.deadline, isMembership)} ${formatDate(campaign.deadline)}` },
                // A fundraiser with no target has no goal to list.
                ...(campaign.targetAmount > 0 ? [{ icon: Target, text: `Goal: ${formatCurrencyFit(campaign.targetAmount)}` }] : []),
                { icon: Users,    text: `${campaign.paidCount} contributor${campaign.paidCount !== 1 ? "s" : ""}` },
              ].map(({ icon: Icon, text }) => (
                <div key={text} className="flex items-center gap-1.5 text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
                  <Icon size={14} style={{ color: "var(--primary)" }} />
                  {text}
                </div>
              ))}
            </div>
          </div>

          {/* Banner / video */}
          {(campaign.youtubeVideoUrl || campaign.bannerImageUrl) && (
          <div className="rounded-2xl overflow-hidden border" style={{ borderColor: "var(--border)" }}>
            {campaign.youtubeVideoUrl ? (
              <YouTubeEmbed url={campaign.youtubeVideoUrl} />
            ) : (
              <ZoomableImage
                src={campaign.bannerImageUrl!}
                alt={campaign.title}
                className="w-full object-cover"
                style={{ maxHeight: 420 }}
              />
            )}
          </div>
          )}

          {/* Progress — shown in main content on mobile, sidebar on desktop */}
          <div className="lg:hidden">
            <ProgressBlock campaign={campaign} isMembership={isMembership} pct={pct} />
          </div>

          {/* Description */}
          <div>
            <h2
              className="font-[family-name:var(--font-display)] mb-4 pb-3 border-b"
              style={{ fontSize: "1.1rem", fontWeight: 700, color: "var(--foreground)", borderColor: "var(--border)" }}
            >
              {isMembership ? "About these dues" : "About this fundraiser"}
            </h2>
            {campaign.description ? (
              <RichText className="text-[15.4px]" content={campaign.description} />
            ) : (
              <p className="leading-[1.85]" style={{ fontSize: "0.9625rem", color: "var(--muted-foreground)" }}>{`No details have been provided for this ${isMembership ? "membership dues item" : "fundraiser"} yet. Please contact the community office for more information.`}</p>
            )}
          </div>

          {/* Updates — closes the loop on what the money actually did */}
          {!isMembership && (
            <div>
              <h2
                className="font-[family-name:var(--font-display)] mb-4 pb-3 border-b flex items-center gap-2"
                style={{ fontSize: "1.1rem", fontWeight: 700, color: "var(--foreground)", borderColor: "var(--border)" }}
              >
                <Megaphone size={17} style={{ color: "var(--primary)" }} /> Updates
              </h2>
              {updatesLoading ? (
                <p className="text-[13px]" style={{ color: "var(--muted-foreground)" }}>Loading updates…</p>
              ) : updates.length === 0 ? (
                <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
                  No updates yet. The community office will post progress here as this fundraiser moves forward.
                </p>
              ) : (
                <div className="space-y-4">
                  {updates.map((u) => (
                    <div key={u.id} className="rounded-xl border overflow-hidden" style={{ borderColor: "var(--border)" }}>
                      {u.imageUrl && (
                        <ZoomableImage src={u.imageUrl} alt="" className="w-full object-cover" style={{ maxHeight: 280 }} />
                      )}
                      <div className="p-4">
                        <p className="whitespace-pre-wrap leading-relaxed" style={{ fontSize: "0.925rem", color: "var(--foreground)" }}>
                          {u.body}
                        </p>
                        <p className="text-[12px] mt-2" style={{ color: "var(--muted-foreground)" }}>
                          {u.postedByName ? `${u.postedByName} · ` : ""}{formatDate(u.createdAt)}
                        </p>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {/* Wall of support — opt-in names only, never amounts */}
          {!isMembership && wallOfSupport.length > 0 && (
            <div>
              <h2
                className="font-[family-name:var(--font-display)] mb-4 pb-3 border-b flex items-center gap-2"
                style={{ fontSize: "1.1rem", fontWeight: 700, color: "var(--foreground)", borderColor: "var(--border)" }}
              >
                <HeartHandshake size={17} style={{ color: "var(--accent)" }} /> Wall of support
              </h2>
              <div className="flex flex-wrap gap-3">
                {wallOfSupport.map((entry, i) => (
                  <div key={i} className="flex items-center gap-2 pr-3 pl-1.5 py-1.5 border" style={{ borderColor: "var(--border)" }}>
                    <UserAvatar name={entry.name} size="sm" />
                    <span className="text-[13px] font-medium" style={{ color: "var(--foreground)" }}>{entry.name}</span>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Share link */}
          <div
            className="rounded-2xl border p-4 sm:p-5"
            style={{ borderColor: "var(--brand-primary-300, var(--color-border-info))", background: "var(--brand-primary-100, var(--color-background-info))" }}
          >
            <div className="flex items-center gap-2.5 mb-3">
              <div
                className="w-8 h-8 rounded-lg flex items-center justify-center shrink-0"
                style={{ background: "var(--background)", border: "1px solid var(--brand-primary-300, var(--color-border-info))" }}
              >
                <Share2 size={14} style={{ color: "var(--primary)" }} />
              </div>
              <div>
                <p className="text-[13.5px] font-semibold" style={{ color: "var(--foreground)" }}>
                  Share this {isMembership ? "dues link" : "fundraiser"}
                </p>
                <p className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>
                  {access === "Anyone"
                    ? "Anyone with this link can contribute, no sign-in needed"
                    : access === "Nobody"
                    ? "This fundraiser is no longer taking payments"
                    : "People sign in to pledge, then pay off their pledge"}
                </p>
              </div>
            </div>
            <div className="flex items-center gap-2">
              <div
                className="flex-1 flex items-center h-9 rounded-lg border px-3 gap-2 min-w-0 overflow-hidden"
                style={{ background: "var(--background)", borderColor: "var(--border)" }}
              >
                <ExternalLink size={11} style={{ color: "var(--muted-foreground)" }} className="shrink-0" />
                <span className="text-[12px] font-mono truncate" style={{ color: "var(--muted-foreground)" }}>
                  {publicLink}
                </span>
              </div>
              <Button
                size="sm"
                variant={shareCopied ? "default" : "outline"}
                className={cn("shrink-0 gap-1.5 font-semibold text-[12.5px]", shareCopied && "bg-success hover:bg-success border-success text-white")}
                style={{ height: 36 }}
                onClick={copyLink}
              >
                {shareCopied ? <><Check size={12} /> Copied</> : <><Copy size={12} /> Copy</>}
              </Button>
              <a href={publicLink} target="_blank" rel="noreferrer">
                <Button size="sm" variant="ghost" className="shrink-0 gap-1 font-semibold text-[12.5px]"
                  style={{ height: 36, color: "var(--primary)" }}>
                  <ExternalLink size={12} /> Preview
                </Button>
              </a>
            </div>
          </div>

        </div>

        {/* ════════════════════════════════════════════
            RIGHT — sticky sidebar
        ════════════════════════════════════════════ */}
        <aside ref={setPayPanel} className="scroll-mt-20 lg:col-span-5">
          <div
            className="rounded-2xl border overflow-hidden lg:sticky lg:top-24"
            style={{ borderColor: "var(--border)", background: "var(--background)" }}
          >
            {/* Top accent */}
            <div className="h-1 w-full" style={{ background: "var(--primary)" }} />

            <div className="p-5 sm:p-6 space-y-6">

              {/* Progress */}
              <div className="hidden lg:block">
                <ProgressBlock campaign={campaign} isMembership={isMembership} pct={pct} />
              </div>

              {/* Amount + deadline info row */}
              <div
                className={cn("grid grid-cols-1 divide-y rounded-xl overflow-hidden", !memberChooses && "min-[400px]:grid-cols-2 min-[400px]:divide-x min-[400px]:divide-y-0")}
                style={{ background: "var(--secondary)", borderColor: "var(--border)", border: "1px solid var(--border)" }}
              >
                {!memberChooses && <div className="p-4">
                  <p className="text-[12px] font-semibold mb-1" style={{ color: "var(--muted-foreground)" }}>
                    {!isMembership ? "Suggested" : hasDuesChoice(campaign) ? "Full year" : "Your amount"}
                  </p>
                  <p
                    className="font-[family-name:var(--font-display)] font-bold tabular-nums"
                    title={memberChooses ? undefined : formatCurrency(memberAmount)}
                    style={{ fontSize: "clamp(1rem, 5.4vw, 1.25rem)", color: "var(--foreground)", letterSpacing: "-0.02em", whiteSpace: "nowrap" }}
                  >
                    {memberChooses ? "You choose" : formatCurrencyFit(memberAmount)}
                  </p>
                  {isPensioner && isMembership && (
                    <p className="text-[12px] mt-0.5" style={{ color: "var(--muted-foreground)" }}>Pensioner rate</p>
                  )}
                </div>}
                <div className="p-4">
                  <p className="text-[12px] font-semibold mb-1" style={{ color: "var(--muted-foreground)" }}>
                    {fundraiserDateLabel(campaign.deadline, isMembership)}
                  </p>
                  <p className="text-[15px] font-semibold" style={{ color: "var(--foreground)" }}>
                    {formatDate(campaign.deadline)}
                  </p>
                  <DaysLeft deadline={campaign.deadline} />
                </div>
              </div>

              {/* Membership paid state */}
              {duesStanding && (
                <div className={cn("flex items-center gap-3 p-4 rounded-xl border", duesStanding.good ? "bg-success/10 border-success/20" : "bg-warning/10 border-warning/20")}>
                  {duesStanding.good ? <CheckCircle2 size={18} className="text-success shrink-0" /> : <AlertCircle size={18} className="text-warning shrink-0" />}
                  <div>
                    <p className={cn("text-[14px] font-semibold", duesStanding.good && "text-success")}>{duesStanding.title}</p>
                    {duesStanding.note && <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>{duesStanding.note}</p>}
                  </div>
                </div>
              )}

              {duesPending && (
                <p className="text-[13.5px] text-pretty" style={{ color: "var(--muted-foreground)" }}>
                  Your payment is waiting to be confirmed. You can pay again once it is.
                </p>
              )}

              {isMembership && duesOptionsFailed && (
                <div className="flex items-center justify-between gap-3 text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
                  <span>We couldn&apos;t load your dues.</span>
                  <Button size="sm" variant="outline" onClick={() => refetchDuesOptions()}>Try again</Button>
                </div>
              )}

              {/* Certificate link */}
              {duesOptions?.isPaidUp && (duesOptions.isLifetime || !!duesOptions.paidThrough) && (
                <Link href="/membership-certificate">
                  <Button variant="outline" className="w-full gap-2 font-semibold text-[13.5px] border-warning/50 text-warning hover:bg-warning/10"
                    style={{ height: 42 }}>
                    <Award size={15} /> View membership certificate
                  </Button>
                </Link>
              )}

              {/* Already contributed notice (non-membership) */}
              {hasPaid && !isMembership && (
                <div
                  className="flex items-center gap-2 px-3 py-2.5 rounded-lg"
                  style={{ background: "var(--card)", border: "1px solid var(--border-emphasis, var(--border))" }}
                >
                  <CheckCircle2 size={14} style={{ color: "var(--primary)" }} className="shrink-0" />
                  <p className="text-[13px] font-semibold" style={{ color: "var(--brand-primary-700, var(--color-text-info))" }}>
                    You&apos;ve contributed to this fundraiser before.
                  </p>
                </div>
              )}

              {/* Who may give, when it isn't everyone */}
              {isActive && !showGiveForm && (
                <div className="space-y-4">
                  <div
                    className="flex items-start gap-2.5 p-3.5 rounded-xl"
                    style={{ background: "var(--secondary)", border: "1px solid var(--border)" }}
                  >
                    {pledgersOnly && openPledgeLoading
                      ? <Loader2 size={16} className="animate-spin motion-reduce:animate-none shrink-0 mt-0.5" style={{ color: "var(--muted-foreground)" }} />
                      : <AlertCircle size={16} style={{ color: "var(--muted-foreground)" }} className="shrink-0 mt-0.5" />}
                    <p className="text-[13.5px] text-pretty" style={{ color: "var(--muted-foreground)" }}>
                      {access === "Nobody"
                        ? "This fundraiser's deadline has passed, so it is no longer taking payments."
                        : openPledgeLoading
                        ? "Checking your pledge…"
                        : takesPledges
                        ? "This fundraiser takes pledges first. Pledge what you plan to give and by when, then pay it off here, all at once or a bit at a time."
                        : "The deadline has passed. Only members paying off a pledge they made before it can still give."}
                    </p>
                  </div>
                  {pledgersOnly && !openPledgeLoading && takesPledges && (
                    <PledgeCard campaignId={id} campaignTitle={campaign.title} closesOn={campaign.deadline} allowNew pledgeFirst afterDeadline={campaign.afterDeadline} />
                  )}
                </div>
              )}

              {payingPledge && showGiveForm && (
                <p className="text-[13.5px] text-pretty" style={{ color: "var(--foreground)" }}>
                  Paying off your pledge of <span className="font-semibold tabular-nums">{formatCurrency(openPledge.amount)}</span>
                  {openPledge.paid > 0 && <>: <span className="font-semibold tabular-nums">{formatCurrency(openPledge.outstanding)}</span> still to go</>}.
                  {" "}Pay it all now or just a part.
                </p>
              )}

              {/* Amount input — non-membership only */}
              {!isMembership && showGiveForm && (
                <div className="space-y-3">
                  <p className="text-[12px] font-bold" style={{ color: "var(--muted-foreground)" }}>
                    Choose an amount (GHS)
                  </p>
                  {/* Preset buttons — only when there is a set amount to multiply */}
                  {suggested > 0 && !payingPledge && <div className="grid grid-cols-3 gap-2">
                    {([1, 2, 5] as const).map((multiplier) => {
                      const val = multiplier * campaign.amountPerMember;
                      const active = preset === multiplier;
                      return (
                        <button
                          key={multiplier}
                          onClick={() => { setPreset(multiplier); setAmount(String(val)); }}
                          className={cn(
                            "min-w-0 whitespace-nowrap rounded-xl px-1 py-2.5 text-[13px] font-semibold border transition-colors",
                            active
                              ? "text-white border-transparent"
                              : "border-border hover:border-primary/40",
                          )}
                          style={{
                            background: active ? "var(--primary)" : "var(--background)",
                            color: active ? "white" : "var(--foreground)",
                          }}
                        >
                          <span className="block text-[12px] mb-0.5 font-bold opacity-60">
                            {multiplier}×
                          </span>
                          {formatCurrencyFit(val, "GHS", 12)}
                        </button>
                      );
                    })}
                  </div>}
                  {suggested <= 0 && !payingPledge && <div className="grid grid-cols-4 gap-2">
                    {[20, 50, 100, 200].map((val) => (
                      <button
                        key={val}
                        type="button"
                        aria-pressed={amount === String(val)}
                        onClick={() => { setPreset(null); setAmount(String(val)); }}
                        className={cn("min-h-11 rounded-xl border text-[14px] font-semibold transition-colors",
                          amount === String(val) ? "border-transparent bg-primary text-primary-foreground" : "border-border hover:border-primary/40")}
                      >
                        {val}
                      </button>
                    ))}
                  </div>}
                  <Input
                    aria-label="Amount in Ghana cedis"
                    type="number"
                    inputMode="decimal"
                    min={0.01}
                    step="0.01"
                    value={displayAmount}
                    onChange={e => { setPreset(null); setAmount(e.target.value); }}
                    className="h-12 text-[16px] font-semibold"
                    placeholder={payingPledge ? "Enter the amount to pay" : suggested > 0 ? "Enter an amount" : "Enter the amount you want to give"}
                  />
                </div>
              )}

              {/* Make it monthly — logged-in members only; recurring needs an
                  identity to re-charge later, guests have none (this page is
                  portal-only anyway). Mirrors the public campaign share page's
                  identical toggle. */}
              {!isMembership && showGiveForm && monthlyAllowed && recurringGivingEnabled && (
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
                      Automatically give {numericAmount > 0 ? formatCurrency(numericAmount) : "this amount"} every month. Cancel anytime from your contributions.
                    </span>
                  </span>
                </label>
              )}

              {/* Wall of support opt-in — off by default; amounts are never shown regardless */}
              {!isMembership && showGiveForm && (
                <label className="flex items-start gap-2.5 cursor-pointer select-none">
                  <input
                    type="checkbox"
                    checked={showOnWall}
                    onChange={(e) => setShowOnWall(e.target.checked)}
                    className="mt-0.5 h-4 w-4 rounded border-input shrink-0"
                  />
                  <span className="text-[12.5px] leading-snug" style={{ color: "var(--muted-foreground)" }}>
                    Show my name on this fundraiser&apos;s wall of support
                    <span className="block text-[12px] mt-0.5 opacity-75">Only your name, never the amount you gave.</span>
                  </span>
                </label>
              )}

              {isMembership && showGiveForm && duesToPay && (
                <DuesPlanPicker options={duesOptions} choice={dues.choice} onChange={dues.setChoice} />
              )}

              {/* Pay button */}
              {showGiveForm && (!isMembership || duesToPay) && (
                <Button
                  className="w-full font-bold text-[15px] gap-2"
                  style={{ height: 48 }}
                  disabled={!canPay || payMut.isPending || redirecting}
                  onClick={() => { setRedirecting(true); payMut.mutate(numericAmount); }}
                >
                  {payMut.isPending ? (
                    <><Loader2 size={16} className="animate-spin" /> Processing…</>
                  ) : (
                    <><CreditCard size={16} />
                      {isMembership
                        ? `Pay ${formatCurrency(numericAmount)}`
                        : !isValidAmount
                        ? "Enter an amount"
                        : payingPledge
                        ? `Pay ${formatCurrency(numericAmount)}`
                        : makeMonthly && monthlyAllowed
                        ? `Give ${formatCurrency(numericAmount)} monthly`
                        : hasPaid ? `Give ${formatCurrency(numericAmount)} again` : `Give ${formatCurrency(numericAmount)}`}
                    </>
                  )}
                </Button>
              )}

              {!isMembership && showGiveForm && (
                <PledgeCard campaignId={id} campaignTitle={campaign.title} closesOn={campaign.deadline} allowNew={takesPledges} afterDeadline={campaign.afterDeadline} />
              )}

              {!isActive && (
                <div
                  className="flex items-center gap-2.5 p-3.5 rounded-xl"
                  style={{ background: "var(--secondary)", border: "1px solid var(--border)" }}
                >
                  <AlertCircle size={16} style={{ color: "var(--muted-foreground)" }} className="shrink-0" />
                  <p className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>
                    This {isMembership ? "membership dues item" : "fundraiser"} is no longer accepting contributions.
                  </p>
                </div>
              )}

              <p className="text-center text-[12px]" style={{ color: "var(--muted-foreground)", opacity: 0.6 }}>
                Payments are processed securely online
              </p>

              {/* Manual payment instructions */}
              {campaign.allowManualPayments && (
                <div
                  className="rounded-xl border p-4 space-y-3"
                  style={{ borderColor: "var(--border)", background: "var(--secondary)" }}
                >
                  <p className="text-[13px] font-bold" style={{ color: "var(--foreground)" }}>
                    Pay manually
                  </p>
                  <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
                    Use your member number as the payment reference:{" "}
                    <span className="font-bold font-mono" style={{ color: "var(--foreground)" }}>
                      {profile?.memberNumber ?? "—"}
                    </span>
                  </p>

                  {campaign.bankAccount && (
                    <div className="space-y-1 pt-2 border-t" style={{ borderColor: "var(--border)" }}>
                      <p className="text-[12px] font-bold" style={{ color: "var(--muted-foreground)" }}>Bank transfer</p>
                      {[
                        ["Account name",   campaign.bankAccount.accountName],
                        ["Account number", campaign.bankAccount.accountNumber],
                        ["Bank",           campaign.bankAccount.bankName],
                        ["Branch",         campaign.bankAccount.branch],
                      ].map(([label, value]) => value && (
                        <div key={label} className="flex items-center justify-between gap-3">
                          <span className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>{label}</span>
                          <span className="text-[12.5px] font-semibold text-right" style={{ color: "var(--foreground)" }}>{value}</span>
                        </div>
                      ))}
                    </div>
                  )}

                  {campaign.mobileMoneyAccount && (
                    <div className="space-y-1 pt-2 border-t" style={{ borderColor: "var(--border)" }}>
                      <p className="text-[12px] font-bold" style={{ color: "var(--muted-foreground)" }}>Mobile money</p>
                      {[
                        ["Provider", campaign.mobileMoneyAccount.provider],
                        ["Name",     campaign.mobileMoneyAccount.name],
                        ["Number",   campaign.mobileMoneyAccount.mobileMoneyNumber],
                      ].map(([label, value]) => value && (
                        <div key={label} className="flex items-center justify-between gap-3">
                          <span className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>{label}</span>
                          <span className="text-[12.5px] font-semibold text-right" style={{ color: "var(--foreground)" }}>{value}</span>
                        </div>
                      ))}
                    </div>
                  )}

                  {!campaign.bankAccount && !campaign.mobileMoneyAccount && (
                    <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
                      No account details configured yet. Contact the community office.
                    </p>
                  )}
                </div>
              )}

            </div>
          </div>
        </aside>

        {showGiveForm && !membershipPaid && (!isMembership || duesToPay) && !payPanelReached && (
          <div className="fixed inset-x-0 z-30 px-3 lg:hidden" style={{ bottom: "calc(4rem + var(--nav-pad))" }}>
            <Button
              className="h-12 w-full gap-2 text-[15px] font-bold shadow-md"
              onClick={() => payPanel?.scrollIntoView({ behavior: "smooth", block: "start" })}
            >
              <CreditCard size={16} />
              {isMembership ? (hasDuesChoice(campaign) ? "Pay your dues" : `Pay ${formatCurrency(numericAmount)}`) : payingPledge ? "Pay your pledge" : "Give"}
            </Button>
          </div>
        )}

      </div>

      <PaymentRedirectOverlay
        visible={redirecting}
        campaignTitle={campaign.title}
        amount={numericAmount}
      />
    </div>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   PROGRESS BLOCK — shared between mobile (main) and desktop (sidebar)
   ───────────────────────────────────────────────────────────────────────── */
function ProgressBlock({ campaign, isMembership, pct }: {
  campaign: Campaign; isMembership: boolean; pct: number;
}) {
  // No target: just what has been raised. A bar and a percentage of nothing would say something untrue.
  if (!isMembership && campaign.targetAmount <= 0) {
    return (
      <div className="space-y-1.5">
        <p
          className="font-[family-name:var(--font-display)] font-bold tabular-nums leading-none"
          style={{ fontSize: "2rem", color: "var(--primary)", letterSpacing: "-0.03em" }}
          title={formatCurrency(campaign.collectedAmount)}
        >
          {formatCurrencyFit(campaign.collectedAmount)}
        </p>
        <p className="text-[12px] font-semibold" style={{ color: "var(--muted-foreground)" }}>raised so far, open to every gift</p>
      </div>
    );
  }
  return (
    <div className="space-y-2">
      <div className="flex items-end justify-between gap-2">
        <p
          className="font-[family-name:var(--font-display)] font-bold tabular-nums leading-none"
          style={{ fontSize: "2rem", color: "var(--foreground)", letterSpacing: "-0.03em" }}
        >
          {pct}%
        </p>
        <p className="text-[12px] font-semibold mb-1" style={{ color: "var(--muted-foreground)" }}>
          {isMembership ? "members paid" : "of goal reached"}
        </p>
      </div>
      <Progress value={pct} className="h-2.5" />
      <div className="flex items-center justify-between text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
        <span className="font-semibold" style={{ color: "var(--primary)" }} title={isMembership ? undefined : formatCurrency(campaign.collectedAmount)}>
          {isMembership
            ? `${campaign.paidCount} paid`
            : formatCurrencyFit(campaign.collectedAmount)}
        </span>
        <span>
          {isMembership
            ? `${campaign.totalEligibleMembers ?? "?"} eligible`
            : `Goal: ${formatCurrencyFit(campaign.targetAmount)}`}
        </span>
      </div>
    </div>
  );
}

/* ─────────────────────────────────────────────────────────────────────────
   DAYS LEFT — small plain-language countdown
   ───────────────────────────────────────────────────────────────────────── */
function DaysLeft({ deadline }: { deadline: string }) {
  const [now] = useState(() => Date.now());
  const days = Math.ceil((new Date(deadline).getTime() - now) / 86_400_000);
  if (days < 0) return null;
  if (days === 0) return <p className="text-[12px] text-destructive mt-0.5 font-medium">Last day today</p>;
  if (days <= 7)  return <p className="text-[12px] mt-0.5 font-medium text-warning">{days} day{days !== 1 ? "s" : ""} left</p>;
  return <p className="text-[12px] mt-0.5" style={{ color: "var(--muted-foreground)" }}>{days} days left</p>;
}
