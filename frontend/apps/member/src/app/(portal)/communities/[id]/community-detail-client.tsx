"use client";

import { CARD_GRID } from "@alumni/ui";
import { EmptyState } from "@/components/member/states";
import { MeetYourLeaders } from "@/components/member/leaders";
import { useState } from "react";
import { eventPriceLabel } from "@/lib/event-price";
import { richTextToPlain } from "@alumni/ui";
import { useParams, useRouter } from "next/navigation";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import Link from "next/link";
import {
  ArrowLeft, Users, Lock, Plus, MessageSquare, Clock, Crown, Check, X, UserMinus,
  Calendar, MapPin, FileText, ExternalLink, HandCoins, ArrowRight, Bell,
} from "@alumni/ui";
import { toast } from "sonner";
import { Button } from "@alumni/ui";
import { FormSheet } from "@alumni/ui";
import { ShareLinkButton } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Textarea } from "@alumni/ui";
import { CardSkeleton } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@alumni/ui";
import { formatDate, formatCurrency } from "@alumni/ui";
import { ZoomableImage } from "@alumni/ui";
import {
  getCommunity, joinCommunity, leaveCommunity, getCommunityMembers,
  getCommunityJoinRequests, approveJoinRequest, rejectJoinRequest, removeCommunityMember,
  getForumThreads, createThread,
  getEvents, rsvpEvent, getMyRsvps,
  getResources,
  getMyCampaigns,
} from "@/lib/member-api";
import { handleApiError } from "@/lib/api-client";
import { CommunityInvitePanel } from "@/components/member/community-invite-panel";

function safeDate(value: string | null | undefined): string {
  if (!value) return "";
  const d = new Date(value);
  if (isNaN(d.getTime())) return "";
  return formatDate(value);
}

/** A summary section's header — an icon, a title, an optional extra action
 *  (e.g. "New thread"), and a "see everything" link out to the relevant
 *  global feed, pre-filtered to this community. All in one row so a section
 *  with an extra action doesn't need its own separate flex wrapper — nesting
 *  that around this used to collapse the title+link pair to their own
 *  shrink-to-fit width instead of spanning the section. */
function SectionHeader({
  icon: Icon, title, seeAllHref, action,
}: { icon: React.ElementType; title: string; seeAllHref: string; action?: React.ReactNode }) {
  return (
    <div className="flex items-center justify-between gap-3 mb-3.5">
      <div className="flex items-center gap-3 min-w-0">
        <div className="h-8 w-8 rounded-lg flex items-center justify-center shrink-0 bg-accent-100">
          <Icon size={15} style={{ color: "var(--accent)" }} />
        </div>
        <h2 className="text-[15.5px] font-bold truncate" style={{ color: "var(--foreground)" }}>{title}</h2>
      </div>
      <div className="flex items-center gap-2.5 shrink-0">
        {action}
        <Link href={seeAllHref} className="flex items-center gap-1 text-[12.5px] font-semibold text-primary hover:underline">
          See all <ArrowRight size={12} />
        </Link>
      </div>
    </div>
  );
}

/** A section's empty state — a small dashed box instead of a bare sentence, so an empty section still reads as "designed" rather than unfinished. */
function SectionEmpty({ icon: Icon, children }: { icon: React.ElementType; children: React.ReactNode }) {
  return (
    <div
      className="rounded-2xl border border-dashed flex items-center gap-3 px-4 py-5"
      style={{ borderColor: "var(--border)", color: "var(--muted-foreground)" }}
    >
      <Icon size={16} className="shrink-0 opacity-60" />
      <p className="text-[13px]">{children}</p>
    </div>
  );
}

export default function CommunityDetailPage() {
  const { id } = useParams<{ id: string }>();
  const router = useRouter();
  const qc = useQueryClient();
  const [showNewThread, setShowNewThread] = useState(false);
  const [form, setForm] = useState({ title: "", content: "" });
  const [confirmLeave, setConfirmLeave] = useState(false);
  const [membersOpen, setMembersOpen] = useState(false);
  const [requestsOpen, setRequestsOpen] = useState(false);

  const { data: community, isLoading } = useQuery({
    queryKey: ["m-community", id],
    queryFn: () => getCommunity(id),
  });

  const isApproved = community?.myStatus === "Approved";
  const isLeader = community?.myRole === "Leader";
  const shareUrl = typeof window !== "undefined" ? window.location.href : undefined;

  // Small previews only — the full lists live on the global feeds, filtered
  // to this community via `?communityId=`, so nothing here duplicates a page.
  const { data: threads = [], isLoading: threadsLoading } = useQuery({
    queryKey: ["m-community-threads-preview", id],
    queryFn: async () => (await getForumThreads(1, 3, undefined, undefined, undefined, id)).results,
    enabled: isApproved,
  });

  const { data: events = [], isLoading: eventsLoading } = useQuery({
    queryKey: ["m-community-events-preview", id],
    queryFn: async () => (await getEvents(1, 2, undefined, id)).results,
    enabled: isApproved,
  });

  const { data: myRsvps = [] } = useQuery({
    queryKey: ["m-rsvps"],
    queryFn: () => getMyRsvps(),
    enabled: isApproved,
  });
  const rsvpSet = new Set(myRsvps.map((r) => r.eventId));

  const { data: resources = [], isLoading: resourcesLoading } = useQuery({
    queryKey: ["m-community-resources-preview", id],
    queryFn: async () => (await getResources(1, 3, undefined, undefined, undefined, undefined, undefined, id)).results,
    enabled: isApproved,
  });

  const { data: campaigns = [], isLoading: campaignsLoading } = useQuery({
    queryKey: ["m-community-campaigns-preview", id],
    queryFn: async () => (await getMyCampaigns(1, 2, id)).results,
    enabled: isApproved,
  });

  const { data: members = [] } = useQuery({
    queryKey: ["m-community-members", id],
    queryFn: () => getCommunityMembers(id),
    enabled: isApproved, // fetched eagerly — the hero's avatar stack needs it before the drawer even opens
  });

  const { data: joinRequests = [] } = useQuery({
    queryKey: ["m-community-requests", id],
    queryFn: () => getCommunityJoinRequests(id),
    enabled: isLeader,
  });

  const rsvpMut = useMutation({
    mutationFn: (eventId: string) => rsvpEvent(eventId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["m-rsvps"] });
      qc.invalidateQueries({ queryKey: ["m-community-events-preview", id] });
      // The full Events list and the Calendar page each read this same
      // RSVP/event data through their own separate query keys.
      qc.invalidateQueries({ queryKey: ["m-events-list"] });
      qc.invalidateQueries({ queryKey: ["cal-rsvps"] });
      qc.invalidateQueries({ queryKey: ["cal-events"] });
      toast.success("You're in!");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const joinMut = useMutation({
    mutationFn: () => joinCommunity(id),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ["m-community", id] });
      // Communities list shows each card's myStatus/myRole badge too.
      qc.invalidateQueries({ queryKey: ["m-communities"] });
      toast.success(res?.message === "You're in" ? "You're in!" : "Join request sent");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const leaveMut = useMutation({
    mutationFn: () => leaveCommunity(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["m-community", id] });
      qc.invalidateQueries({ queryKey: ["m-communities"] });
      toast.success("You left the group");
      router.push("/communities");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const createThreadMut = useMutation({
    mutationFn: () => createThread({ title: form.title, content: form.content, communityId: id }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["m-community-threads-preview", id] });
      setShowNewThread(false);
      setForm({ title: "", content: "" });
      toast.success("Thread created");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const decideMut = useMutation({
    mutationFn: ({ membershipId, approve }: { membershipId: string; approve: boolean }) =>
      approve ? approveJoinRequest(id, membershipId) : rejectJoinRequest(id, membershipId),
    onSuccess: (_d, vars) => {
      qc.invalidateQueries({ queryKey: ["m-community-requests", id] });
      qc.invalidateQueries({ queryKey: ["m-community-members", id] });
      qc.invalidateQueries({ queryKey: ["m-community", id] });
      qc.invalidateQueries({ queryKey: ["m-communities"] });
      toast.success(vars.approve ? "Request approved" : "Request rejected");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const removeMut = useMutation({
    mutationFn: (memberId: string) => removeCommunityMember(id, memberId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["m-community-members", id] });
      // memberCount lives on the community object itself.
      qc.invalidateQueries({ queryKey: ["m-community", id] });
      qc.invalidateQueries({ queryKey: ["m-communities"] });
      toast.success("Member removed");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  if (isLoading) {
    return (
      <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto space-y-6 animate-pulse">
        <div className="h-44 rounded-3xl bg-secondary" />
        <CardSkeleton />
      </div>
    );
  }

  if (!community) {
    return (
      <div className="p-6 lg:p-10 max-w-[1400px] mx-auto">
        <EmptyState scene="gone" title="Group not found" description="This group may have been removed." />
      </div>
    );
  }

  const previewMembers = members.slice(0, 6);
  const allQuiet = isApproved && !threadsLoading && !eventsLoading && !resourcesLoading && !campaignsLoading
    && threads.length + events.length + resources.length + campaigns.length === 0;

  return (
    <div className="p-4 sm:p-6 lg:p-8 max-w-[1400px] mx-auto pb-20 space-y-6 sm:space-y-8">
      <Link href="/communities" className="flex items-center gap-1.5 text-[13.5px] font-semibold hover:underline w-fit" style={{ color: "var(--muted-foreground)" }}>
        <ArrowLeft size={15} /> Back to groups
      </Link>

      {/* ── Hero ── */}
      <div
        className="relative overflow-hidden rounded-3xl p-6 sm:p-10"
        style={{ background: "var(--primary)", color: "var(--primary-foreground)" }}
      >
        {community.coverImageUrl && (
          <>
            <ZoomableImage
              src={community.coverImageUrl}
              alt=""
              className="w-full h-full object-cover"
              wrapperClassName="absolute inset-0"
            />
            <div className="absolute inset-0 pointer-events-none" style={{ background: "color-mix(in oklch, color-mix(in oklch, var(--primary) 88%, black) 90%, transparent)" }}   /* even all over: a lighter patch of the cover photo would drag the white text under it down */ />
          </>
        )}
        <div className="relative flex flex-col gap-6 lg:flex-row lg:items-start lg:justify-between">
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2.5 mb-3">
              {isLeader && (
                <span className="inline-flex items-center gap-1.5 px-3 py-1 text-[12px] font-bold bg-black/55">
                  <Crown size={12} /> You lead this group
                </span>
              )}
              {community.myStatus === "Pending" && (
                <span className="inline-flex items-center gap-1.5 px-3 py-1 text-[12px] font-bold bg-black/55">
                  <Clock size={12} /> Request pending
                </span>
              )}
              {isLeader && joinRequests.length > 0 && (
                <button
                  onClick={() => setRequestsOpen(true)}
                  className="inline-flex items-center gap-1.5 px-3 py-1 text-[12px] font-bold bg-black/55 hover:bg-black/70 transition-colors"
                >
                  <Bell size={12} /> {joinRequests.length} join {joinRequests.length === 1 ? "request" : "requests"}
                </button>
              )}
            </div>
            {community.kind && <p className="mb-1.5 text-[12px] font-semibold text-white/70">{community.kind}</p>}
            <h1
              className="font-[family-name:var(--font-display)] font-bold leading-tight"
              style={{ fontSize: "clamp(1.75rem, 3.5vw, 2.75rem)", color: "var(--primary-foreground)" }}
            >
              {community.name}
            </h1>
            {community.description && (
              <p className="mt-3 max-w-[60ch] text-[15px] leading-relaxed text-white/85">
                {richTextToPlain(community.description)}
              </p>
            )}

            <div className="flex flex-wrap items-center gap-4 mt-6">
              <button onClick={() => setMembersOpen(true)} className="flex items-center gap-3 hover:opacity-90 transition-opacity">
                {previewMembers.length > 0 && (
                  <div className="flex items-center -space-x-2.5">
                    {previewMembers.map((m) => (
                      <div key={m.memberId} className="ring-2 ring-[color-mix(in_oklch,var(--primary)_85%,black)] rounded-full">
                        <UserAvatar name={m.name} size="sm" />
                      </div>
                    ))}
                  </div>
                )}
                <span className="flex items-center gap-1.5 text-[13.5px] font-medium text-white/80 underline decoration-white/30 underline-offset-2">
                  <Users size={14} /> {community.memberCount} {community.memberCount === 1 ? "member" : "members"}
                </span>
              </button>
            </div>
          </div>

          <div className="flex shrink-0 flex-wrap items-center gap-2">
            <ShareLinkButton
              url={shareUrl}
              title={community.name}
              variant="outline"
              size="sm"
              className="bg-white/10 border-white/40 text-white hover:bg-white/20 hover:text-white"
              onSuccess={(result) => toast.success(result === "shared" ? "Share sheet opened" : "Group link copied")}
              onError={(message) => toast.error(message)}
            />
            {!community.myStatus && (
              <Button
                onClick={() => joinMut.mutate()}
                isLoading={joinMut.isPending}
                loadingText="Requesting"
                className="bg-white font-bold hover:bg-white/90"
                style={{ color: "var(--primary)", height: 44 }}
              >
                Request to join
              </Button>
            )}
            {isApproved && !isLeader && (
              <Button
                variant="outline"
                onClick={() => setConfirmLeave(true)}
                isLoading={leaveMut.isPending}
                loadingText="Leaving"
                className="bg-transparent border-white/40 text-white hover:bg-white/10 hover:text-white hover:border-white/60 font-semibold"
                style={{ height: 44 }}
              >
                Leave group
              </Button>
            )}
          </div>
        </div>
      </div>

      <MeetYourLeaders scopeType="Community" scopeId={id} noun="group" />

      {!isApproved ? (
        <div className="card flex flex-col items-center gap-3 px-6 py-10 text-center">
          <div className="flex h-12 w-12 items-center justify-center rounded-full bg-secondary"><Lock size={20} className="text-muted-foreground" /></div>
          <div className="space-y-1">
            <p className="text-[16px] font-semibold">
              {community.myStatus === "Pending" ? "Your request is waiting for a leader" : "Join to see what is happening here"}
            </p>
            <p className="mx-auto max-w-[46ch] text-[13.5px] text-muted-foreground">
              {community.myStatus === "Pending"
                ? "You will get a notification as soon as a leader approves it. Then this group's fundraisers, events and discussions open up."
                : "Members of this group see its fundraisers, events, discussions and resources. Ask to join and a leader will review your request."}
            </p>
          </div>
        </div>
      ) : (
        <div className="space-y-8">
          {isLeader && <CommunityInvitePanel communityId={id} communityName={community.name} />}

          {allQuiet && (
            <div className="card flex flex-col items-start gap-3 p-5 sm:flex-row sm:items-center sm:justify-between">
              <div>
                <p className="text-[15px] font-semibold">It is quiet here for now</p>
                <p className="mt-0.5 text-[13.5px] text-muted-foreground">Fundraisers, events, discussions and resources for this group will show up here. Be the first to start a conversation.</p>
              </div>
              <Button size="sm" onClick={() => setShowNewThread(true)} className="shrink-0 gap-1.5"><Plus size={13} /> Start a discussion</Button>
            </div>
          )}

          {/* ── Fundraisers ── */}
          {!allQuiet && (<>
          <section>
            <SectionHeader icon={HandCoins} title="Fundraisers" seeAllHref={`/contributions?communityId=${id}`} />
            {campaignsLoading ? (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">{Array.from({ length: 2 }).map((_, i) => <CardSkeleton key={i} />)}</div>
            ) : campaigns.length === 0 ? (
              <SectionEmpty icon={HandCoins}>No fundraisers here right now.</SectionEmpty>
            ) : (
              <div className={`grid grid-cols-1 sm:grid-cols-2 gap-3 ${CARD_GRID}`}>
                {campaigns.map((c) => {
                  const pct = c.targetAmount > 0 ? Math.min(100, Math.round((c.collectedAmount / c.targetAmount) * 100)) : 0;
                  const openEnded = c.targetAmount <= 0;   // no target: nothing to measure progress against
                  return (
                    <Link key={c.id} href={`/contributions/${c.id}`} className="block group">
                      <div className="card flex flex-col p-4 transition-colors hover:border-primary/40 h-full">
                        <div className="flex items-start justify-between gap-3">
                          <p className="text-[14px] font-semibold line-clamp-2 group-hover:text-primary transition-colors">{c.title}</p>
                          <Badge variant="info" className="shrink-0 text-[12px]">{c.status}</Badge>
                        </div>
                        {!openEnded && (
                          <div className="mt-2 h-1.5 rounded-full overflow-hidden" style={{ background: "var(--secondary)" }}>
                            <div className="h-full rounded-full" style={{ width: `${pct}%`, background: "var(--primary)" }} />
                          </div>
                        )}
                        <p className="text-[12px] text-muted-foreground mt-auto pt-1.5">
                          {openEnded ? `${formatCurrency(c.collectedAmount)} raised so far` : `${formatCurrency(c.collectedAmount)} raised of ${formatCurrency(c.targetAmount)} · ${pct}%`}
                        </p>
                      </div>
                    </Link>
                  );
                })}
              </div>
            )}
          </section>

          {/* ── Events ── */}
          <section>
            <SectionHeader icon={Calendar} title="Upcoming events" seeAllHref={`/events?communityId=${id}`} />
            {eventsLoading ? (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">{Array.from({ length: 2 }).map((_, i) => <CardSkeleton key={i} />)}</div>
            ) : events.length === 0 ? (
              <SectionEmpty icon={Calendar}>No events scheduled here right now.</SectionEmpty>
            ) : (
              <div className={`grid grid-cols-1 sm:grid-cols-2 gap-3 ${CARD_GRID}`}>
                {events.map((e) => {
                  const hasRsvp = rsvpSet.has(e.id);
                  return (
                    <div key={e.id} className="card h-full p-4 flex flex-col">
                      <div className="flex items-start justify-between gap-3">
                        <Link href={`/events/${e.id}`} className="min-w-0">
                          <p className="text-[14px] font-semibold hover:text-primary transition-colors truncate">{e.title}</p>
                        </Link>
                        <Badge variant="info" className="shrink-0 text-[12px]">{e.status}</Badge>
                      </div>
                      <div className="flex flex-col gap-1.5 mt-2.5">
                        {safeDate(e.startDate) && <span className="flex items-center gap-1.5 text-[12px] text-muted-foreground"><Clock size={11} /> {safeDate(e.startDate)}</span>}
                        <span className="flex items-center gap-1.5 text-[12px] text-muted-foreground"><MapPin size={11} className="shrink-0" /> <span className="truncate">{e.venue}</span></span>
                      </div>
                      <div className="mt-auto pt-3">
                        {(e.status === "Upcoming" || e.status === "Ongoing") && !hasRsvp && e.registrationClosed && (
                          <span className="block w-full bg-secondary py-2 text-center text-[12.5px] font-semibold text-muted-foreground">{e.isTicketed ? "Ticket sales closed" : "RSVPs closed"}</span>
                        )}
                        {(e.status === "Upcoming" || e.status === "Ongoing") && !hasRsvp && !e.registrationClosed && e.isTicketed && (
                          <Button size="sm" className="w-full" onClick={() => router.push(`/events/${e.id}`)}>RSVP{e.ticketPrice ? ` · ${eventPriceLabel(e)}` : ""}</Button>
                        )}
                        {(e.status === "Upcoming" || e.status === "Ongoing") && !hasRsvp && !e.registrationClosed && !e.isTicketed && (
                          <Button size="sm" className="w-full" onClick={() => rsvpMut.mutate(e.id)} isLoading={rsvpMut.isPending && rsvpMut.variables === e.id} loadingText="RSVPing">RSVP</Button>
                        )}
                        {hasRsvp && <Badge variant="success" className="gap-1"><Check size={11} /> {e.isTicketed ? "Ticket confirmed" : "You're attending"}</Badge>}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </section>

          {/* ── Discussion ── */}
          <section>
            <SectionHeader
              icon={MessageSquare}
              title="Discussion"
              seeAllHref={`/forum?communityId=${id}`}
              action={
                <Button size="sm" variant="outline" onClick={() => setShowNewThread(true)} className="gap-1.5">
                  <Plus size={13} /> New thread
                </Button>
              }
            />


            {threadsLoading ? (
              <div className="space-y-3">{Array.from({ length: 2 }).map((_, i) => <CardSkeleton key={i} />)}</div>
            ) : threads.length === 0 ? (
              <SectionEmpty icon={MessageSquare}>No discussion yet, be the first to post.</SectionEmpty>
            ) : (
              <div className="space-y-2">
                {threads.map((t) => (
                  <Link key={t.id} href={`/forum/${t.id}`} className="block group">
                    <div className="card p-4 transition-colors hover:border-primary/40">
                      <p className="text-[14px] font-semibold group-hover:text-primary transition-colors">{t.title}</p>
                      <div className="flex items-center gap-4 mt-2">
                        {safeDate(t.createdAt) && <span className="flex items-center gap-1 text-[12px] text-muted-foreground"><Clock size={11} /> {safeDate(t.createdAt)}</span>}
                        <span className="flex items-center gap-1 text-[12px] text-muted-foreground"><MessageSquare size={11} /> {t.replyCount ?? 0} {(t.replyCount ?? 0) === 1 ? "reply" : "replies"}</span>
                      </div>
                    </div>
                  </Link>
                ))}
              </div>
            )}
          </section>

          {/* ── Resources ── */}
          <section>
            <SectionHeader icon={FileText} title="Resources" seeAllHref={`/resources?communityId=${id}`} />
            {resourcesLoading ? (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">{Array.from({ length: 2 }).map((_, i) => <CardSkeleton key={i} />)}</div>
            ) : resources.length === 0 ? (
              <SectionEmpty icon={FileText}>No resources shared here yet.</SectionEmpty>
            ) : (
              <div className={`grid grid-cols-1 sm:grid-cols-2 gap-3 ${CARD_GRID}`}>
                {resources.map((r) => (
                  <Link key={r.id} href={`/resources/${r.id}`} className="block group">
                    <div className="card p-4 flex items-start justify-between gap-3 transition-colors hover:border-primary/40 h-full">
                      <div className="min-w-0">
                        <p className="text-[14px] font-semibold group-hover:text-primary transition-colors truncate">{r.title}</p>
                        <p className="text-[12px] text-muted-foreground mt-1">{r.category}{r.type ? ` · ${r.type}` : ""}</p>
                      </div>
                      <ExternalLink size={14} className="shrink-0 text-muted-foreground mt-1" />
                    </div>
                  </Link>
                ))}
              </div>
            )}
          </section>
          </>)}

          <FormSheet
            open={showNewThread}
            onClose={() => setShowNewThread(false)}
            title="Start a discussion"
            description="Visible to everyone in this group."
            formId="community-thread-form"
            submitLabel="Post"
            savingLabel="Posting"
            saving={createThreadMut.isPending}
            submitDisabled={form.title.trim().length < 3 || form.content.trim().length < 3}
          >
            <form id="community-thread-form" className="space-y-5" onSubmit={(e) => { e.preventDefault(); createThreadMut.mutate(); }}>
              <div className="space-y-1.5">
                <Label htmlFor="ct-title">Title</Label>
                <Input id="ct-title" value={form.title} maxLength={150} autoFocus onChange={(e) => setForm((f) => ({ ...f, title: e.target.value }))} placeholder="What's on your mind?" required />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor="ct-body">Message</Label>
                <Textarea id="ct-body" rows={9} value={form.content} onChange={(e) => setForm((f) => ({ ...f, content: e.target.value }))} required />
              </div>
            </form>
          </FormSheet>
        </div>
      )}

      {/* ── Members drawer ── */}
      <Dialog open={membersOpen} onOpenChange={setMembersOpen}>
        <DialogContent className="max-w-md">
          <DialogHeader>
            <DialogTitle>{community.memberCount} {community.memberCount === 1 ? "member" : "members"}</DialogTitle>
          </DialogHeader>
          <div className="space-y-2 max-h-[60vh] overflow-y-auto -mx-1 px-1">
            {members.length === 0 ? (
              <EmptyState scene="people" title="No members yet" description="People appear here after they join and are approved." />
            ) : members.map((m) => (
              <div key={m.memberId} className="flex items-center justify-between gap-3 card px-3 py-2.5">
                <div className="flex items-center gap-3 min-w-0">
                  <UserAvatar name={m.name} size="sm" />
                  <div className="min-w-0">
                    <p className="text-[13.5px] font-semibold truncate">{m.name}</p>
                    {m.role === "Leader" && <Badge variant="info" className="text-[12px] gap-1 mt-0.5"><Crown size={9} /> Leader</Badge>}
                  </div>
                </div>
                {isLeader && m.role !== "Leader" && (
                  <Button size="sm" variant="ghost" className="gap-1.5 text-destructive shrink-0" onClick={() => removeMut.mutate(m.memberId)} isLoading={removeMut.isPending && removeMut.variables === m.memberId}>
                    <UserMinus size={13} /> Remove
                  </Button>
                )}
              </div>
            ))}
          </div>
        </DialogContent>
      </Dialog>

      {/* ── Join requests drawer (leader only) ── */}
      {isLeader && (
        <Dialog open={requestsOpen} onOpenChange={setRequestsOpen}>
          <DialogContent className="max-w-md">
            <DialogHeader>
              <DialogTitle>Join requests</DialogTitle>
            </DialogHeader>
            <div className="space-y-2 max-h-[60vh] overflow-y-auto -mx-1 px-1">
              {joinRequests.length === 0 ? (
                <EmptyState scene="mentorRequests" title="No pending requests" description="Requests to join appear here for you to approve or decline." />
              ) : joinRequests.map((r) => (
                <div key={r.membershipId} className="flex items-center justify-between gap-3 card px-3 py-2.5">
                  <div className="flex items-center gap-3 min-w-0">
                    <UserAvatar name={r.memberName} size="sm" />
                    <div className="min-w-0">
                      <p className="text-[13.5px] font-semibold truncate">{r.memberName}</p>
                      <p className="text-[12px] text-muted-foreground">{safeDate(r.requestedAt)}</p>
                    </div>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <Button size="sm" variant="outline" className="gap-1.5" onClick={() => decideMut.mutate({ membershipId: r.membershipId, approve: true })} isLoading={decideMut.isPending && decideMut.variables?.membershipId === r.membershipId && decideMut.variables.approve}>
                      <Check size={13} /> Approve
                    </Button>
                    <Button size="sm" variant="ghost" className="gap-1.5 text-destructive" onClick={() => decideMut.mutate({ membershipId: r.membershipId, approve: false })} isLoading={decideMut.isPending && decideMut.variables?.membershipId === r.membershipId && !decideMut.variables.approve}>
                      <X size={13} /> Reject
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          </DialogContent>
        </Dialog>
      )}

      <ConfirmModal
        open={confirmLeave}
        title="Leave this group?"
        message="You'll lose access to its discussions, wall, resources, and fundraisers unless a leader approves your request to rejoin."
        confirmLabel="Leave group"
        variant="destructive"
        isLoading={leaveMut.isPending}
        onConfirm={() => { leaveMut.mutate(); setConfirmLeave(false); }}
        onCancel={() => setConfirmLeave(false)}
      />
    </div>
  );
}
