"use client";

import { useParams } from "next/navigation";
import Link from "next/link";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { ArrowLeft, CheckCircle, XCircle, ShieldBan, ShieldCheck, MailCheck, MailX, MapPin, Building2, Briefcase, GraduationCap, Calendar, Link as LinkIcon, Smartphone, CreditCard, ChevronRight, Check, Share2, BookOpen } from "@alumni/ui";
import { useEffect, useState } from "react";
import { Input } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { ViewableAvatar } from "@/components/institution/viewable-avatar";
import { Textarea } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { formatDate, cn } from "@alumni/ui";
import { useFeatures } from "@/hooks/use-institution-features";
import { AppointWhere, LeadershipDialog, type AppointTarget } from "@/components/institution/leadership";
import { getMember, approveMember, rejectMember, banMember, unbanMember, activateMembership, getCampaigns, getInstitutionProfile, updateMemberCustomFields, updateMemberYearGroup, getBatches, getLeadership, type RegistrationField } from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import { CardSkeleton } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import { toast } from "sonner";
import type { MemberStatus } from "@/types";
import { useInstitutionNavTheme, useCohortLabels, useCohortPhrase } from "@/components/institution/institution-layout";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter, FormSelect, Label, FormError } from "@alumni/ui";
import { useAuth } from "@/hooks/use-auth";

const statusVariant: Record<MemberStatus, "success" | "warning" | "destructive" | "secondary"> = {
  Active: "success",
  Pending: "warning",
  Suspended: "destructive",
  Banned: "destructive",
  Blocked: "secondary",
};

type ModalState =
  | { type: "approve" }
  | { type: "reject" }
  | { type: "ban" }
  | { type: "unban" }
  | { type: "activate-membership" }
  | null;

/** The community's own questions and this member's answers, correctable by staff. */
function AnswersCard({ memberId, questions, answers }: { memberId: string; questions: RegistrationField[]; answers: Record<string, string> }) {
  const qc = useQueryClient();
  const [draft, setDraft] = useState<Record<string, string>>(answers);
  // Re-sync when the saved answers change (after a save, or when moving between members).
  const saved = JSON.stringify(answers);
  useEffect(() => { setDraft(answers); }, [saved]); // eslint-disable-line react-hooks/exhaustive-deps
  const dirty = JSON.stringify(draft) !== saved;

  const save = useMutation({
    mutationFn: () => updateMemberCustomFields(memberId, draft),
    onSuccess: () => {
      toast.success("Answers saved");
      qc.invalidateQueries({ queryKey: ["member", memberId] });
      qc.invalidateQueries({ queryKey: ["admin-member", memberId] });
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  return (
    <Card>
      <CardHeader><CardTitle className="text-base">Answers to your questions</CardTitle></CardHeader>
      <CardContent className="space-y-3">
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
          {questions.map((q) => (
            <label key={q.id} className="block space-y-1.5">
              <span className="text-[12.5px] font-semibold">{q.label}{q.required && <span className="text-muted-foreground font-normal"> (required)</span>}</span>
              {q.type === "select" ? (
                <select
                  value={draft[q.id] ?? ""}
                  onChange={(e) => setDraft((d) => ({ ...d, [q.id]: e.target.value }))}
                  className="h-10 w-full rounded-md border border-input bg-background px-3 text-[13.5px]"
                >
                  <option value="">Not answered</option>
                  {q.options.map((o) => <option key={o} value={o}>{o}</option>)}
                </select>
              ) : (
                <Input value={draft[q.id] ?? ""} maxLength={200} onChange={(e) => setDraft((d) => ({ ...d, [q.id]: e.target.value }))} placeholder="Not answered" />
              )}
            </label>
          ))}
        </div>
        {dirty && <Button size="sm" isLoading={save.isPending} onClick={() => save.mutate()}>Save answers</Button>}
      </CardContent>
    </Card>
  );
}

/** Moves a member to the right year group when they picked the wrong one at sign-up. */
function YearGroupDialog({ memberId, current, required, onClose, onSaved }: { memberId: string; current: number; required: boolean; onClose: () => void; onSaved: () => void }) {
  const { user } = useAuth();
  const { singular } = useCohortLabels();
  const phrase = useCohortPhrase();
  const { data: batches = [] } = useQuery({ queryKey: ["batches"], queryFn: getBatches, staleTime: 60_000 });
  // A scoped admin can only move someone into a year group they look after.
  const allowed = user?.role === "ScopedAdmin" ? new Set(user.yearGroups ?? []) : null;
  const years = Array.from(new Set(batches.filter((b) => !allowed || allowed.has(b.year)).map((b) => b.year))).sort((a, b) => b - a);
  const [value, setValue] = useState(current > 0 ? String(current) : "");
  const [other, setOther] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const save = useMutation({
    onMutate: () => setError(null),
    mutationFn: () => updateMemberYearGroup(memberId, value ? Number(value) : null),
    onSuccess: () => { toast.success(`${singular} updated`); onSaved(); onClose(); },
    onError: (e) => { const m = handleApiError(e); setError(m); toast.error(m); },
  });
  const options = [
    ...(!required ? [{ value: "none", label: "No year group" }] : []),
    ...years.map((y) => ({ value: String(y), label: phrase.of(y) })),
    ...(!allowed ? [{ value: "other", label: "Another year…" }] : []),
  ];
  const unchanged = (value ? Number(value) : 0) === current;

  return (
    <Dialog open onOpenChange={(v) => !v && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader><DialogTitle>Change {singular.toLowerCase()}</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <p className="text-[13px] text-muted-foreground">Use this when a member chose the wrong one. Their dues, payments and messages stay as they are. They simply belong to the new {singular.toLowerCase()} from now on.</p>
          <div className="space-y-1.5">
            <Label>{singular}</Label>
            {other ? (
              <div className="flex gap-2">
                <Input type="number" autoFocus placeholder="e.g. 2004" value={value} onChange={(e) => setValue(e.target.value)} />
                <Button type="button" variant="outline" onClick={() => { setOther(false); setValue(current > 0 ? String(current) : ""); }}>Choose from list</Button>
              </div>
            ) : (
              <FormSelect
                className="w-full"
                fullWidth
                value={value || (required ? "" : "none")}
                placeholder={`Choose a ${singular.toLowerCase()}`}
                onValueChange={(v) => { if (v === "other") { setOther(true); setValue(""); } else setValue(v === "none" ? "" : v); }}
                options={options}
              />
            )}
          </div>
        </div>
        <FormError message={error} className="mt-3" />
        <DialogFooter>
          <Button variant="outline" onClick={onClose}>Cancel</Button>
          <Button isLoading={save.isPending} disabled={unchanged || (required && !value)} onClick={() => save.mutate()}>Save</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

export default function MemberDetailPage() {
  const { id } = useParams<{ id: string }>();
  const [modal, setModal] = useState<ModalState>(null);
  const [reasonText, setReasonText] = useState("");
  const [selectedYears, setSelectedYears] = useState<number[]>([]);
  const [copied, setCopied] = useState(false);

  const copyProfileLink = async () => {
    await navigator.clipboard.writeText(window.location.href);
    setCopied(true);
    toast.success("Profile link copied to clipboard");
    setTimeout(() => setCopied(false), 2500);
  };
  const qc = useQueryClient();

  const { data: member, isLoading } = useQuery({
    queryKey: ["admin-member", id],
    queryFn: () => getMember(id),
  });

  const { data: institution } = useQuery({
    queryKey: ["institution-profile"],
    queryFn: getInstitutionProfile,
  });
  const duesRequired = institution?.memberActivePolicy !== "ApprovedOnly";
  const { data: navTheme } = useInstitutionNavTheme();
  const isCommunity = navTheme?.organizationType === "Community";
  const [yearDialog, setYearDialog] = useState(false);
  const yearMode = navTheme?.graduationYearMode ?? (isCommunity ? "Off" : "Required");
  const { user: staff } = useAuth();
  const { data: posts = [] } = useQuery({
    queryKey: ["leadership", "member", id],
    queryFn: () => getLeadership({ memberId: id }),
    enabled: staff?.role === "SuperAdmin",
  });
  const [appointing, setAppointing] = useState(false);
  const [appointTarget, setAppointTarget] = useState<(AppointTarget & { noun: string }) | null>(null);
  const canChangeYear = yearMode !== "Off" && (staff?.role === "SuperAdmin" || (staff?.role === "ScopedAdmin" && (staff.yearGroups?.length ?? 0) > 0));
  const cohort = useCohortLabels();

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ["admin-member", id] });
    qc.invalidateQueries({ queryKey: ["admin-members"] });
    qc.invalidateQueries({ queryKey: ["admin-members-count"] });
  };

  const approveMut = useMutation({
    mutationFn: () => approveMember(id),
    onSuccess: () => { invalidate(); setModal(null); toast.success("Member approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const rejectMut = useMutation({
    mutationFn: () => rejectMember(id, reasonText || undefined),
    onSuccess: () => { invalidate(); setModal(null); setReasonText(""); toast.success("Registration rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const banMut = useMutation({
    mutationFn: () => banMember(id, reasonText || undefined),
    onSuccess: () => { invalidate(); setModal(null); setReasonText(""); toast.success("Member banned"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const unbanMut = useMutation({
    mutationFn: () => unbanMember(id),
    onSuccess: () => { invalidate(); setModal(null); toast.success("Member unbanned"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  // Dues campaigns only exist (and the API only answers) when Contributions is on.
  const features = useFeatures();
  const { data: campaignsData } = useQuery({
    queryKey: ["admin-campaigns-membership"],
    queryFn: () => getCampaigns(1, 100),
    enabled: features.enabled("Contributions"),
  });
  const membershipCampaigns = (campaignsData?.results ?? []).filter((c) => c.isMembershipCampaign && c.membershipYear);

  const activateMut = useMutation({
    mutationFn: () => activateMembership(id, selectedYears),
    onSuccess: () => { invalidate(); setModal(null); setSelectedYears([]); toast.success("Membership activated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  if (isLoading) return <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-6 page-enter"><CardSkeleton /><CardSkeleton /></div>;
  if (!member) return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto">
      <Link href="/members" className="inline-flex items-center gap-2 text-sm text-muted-foreground hover:text-foreground mb-6">
        <ArrowLeft size={14} /> Back to Members
      </Link>
      <EmptyState icon={<XCircle size={48} />} title="Member not found" description="This member profile doesn't exist or may have been removed." />
    </div>
  );

  const fullName = `${member.firstName} ${member.lastName}`;

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-6 page-enter">
      {/* Breadcrumb */}
      <div className="flex items-center justify-between gap-4 flex-wrap">
        <nav className="flex items-center gap-1.5 text-sm">
          <Link href="/members">
            <Button size="sm" variant="ghost" className="h-8 px-2 text-muted-foreground hover:text-foreground font-medium">
              Members
            </Button>
          </Link>
          <ChevronRight size={14} className="text-muted-foreground shrink-0" />
          <span className="font-semibold text-foreground truncate max-w-[180px]">{fullName}</span>
        </nav>
        <Button
          size="sm"
          variant="outline"
          className={cn(
            "gap-2 h-8 px-3 rounded-lg transition-all duration-300 font-medium",
            copied && "border-success/40 bg-success/10 text-success hover:bg-success/10"
          )}
          onClick={copyProfileLink}
        >
          {copied ? <><Check size={13} /> Link copied!</> : <><Share2 size={13} /> Share profile</>}
        </Button>
      </div>

      {/* Profile header */}
      <Card>
        <CardContent className="p-6">
          <div className="flex items-start gap-5">
            <ViewableAvatar src={member.profilePictureUrl} name={fullName} caption={member.email} size="xl" />
            <div className="flex-1">
              <div className="flex items-center gap-3 flex-wrap">
                <h2 className="text-xl font-bold">{fullName}</h2>
                <Badge variant={statusVariant[member.status as MemberStatus]}>{member.status}</Badge>
                {member.isEmailVerified
                  ? <span className="flex items-center gap-1 text-xs text-success"><MailCheck size={12} />Verified</span>
                  : <span className="flex items-center gap-1 text-xs text-muted-foreground"><MailX size={12} />Unverified</span>}
              </div>
              <p className="text-sm text-muted-foreground mt-1">{member.email}</p>
              {posts.length > 0 && (
                <div className="mt-2 flex flex-wrap gap-1.5">
                  {posts.map((p) => (
                    <span key={p.id} className="bg-secondary px-2.5 py-1 text-[12px] font-medium">
                      {p.title}{p.scopeType !== "Institution" && <span className="font-normal text-muted-foreground"> · {p.scopeName}</span>}
                    </span>
                  ))}
                </div>
              )}
              {staff?.role === "SuperAdmin" && member.status === "Active" && (
                <button type="button" onClick={() => setAppointing(true)}
                  className="mt-2 inline-flex min-h-8 items-center gap-1 text-[12.5px] font-medium text-primary underline-offset-2 hover:underline">
                  {posts.length > 0 ? "+ Give another leadership role" : "+ Appoint as a leader"}
                </button>
              )}
              {member.memberNumber && (
                <p className="text-sm font-mono text-primary mt-1">{member.memberNumber}</p>
              )}
            </div>
            <div className="flex gap-2 shrink-0 flex-wrap">
              {member.status === "Pending" && (
                <>
                  <Button size="sm" className="gap-1" onClick={() => setModal({ type: "approve" })}>
                    <CheckCircle size={13} />Approve
                  </Button>
                  <Button size="sm" variant="destructive" className="gap-1" onClick={() => { setReasonText(""); setModal({ type: "reject" }); }}>
                    <XCircle size={13} />Reject
                  </Button>
                </>
              )}
              {(member.status === "Active" || member.status === "Suspended") && (
                <Button size="sm" variant="destructive" className="gap-1" onClick={() => { setReasonText(""); setModal({ type: "ban" }); }}>
                  <ShieldBan size={13} />Ban
                </Button>
              )}
              {member.status === "Banned" && (
                <Button size="sm" className="gap-1" onClick={() => setModal({ type: "unban" })}>
                  <ShieldCheck size={13} />Unban
                </Button>
              )}
            </div>
          </div>
        </CardContent>
      </Card>

      {(institution?.registrationFields?.length ?? 0) > 0 && (
        <AnswersCard
          memberId={member.id}
          questions={institution!.registrationFields!}
          answers={member.customFields ?? {}}
        />
      )}

      {yearDialog && <YearGroupDialog memberId={member.id} current={member.graduationYear} required={yearMode === "Required"} onClose={() => setYearDialog(false)} onSaved={invalidate} />}

      {/* Details grid — mirrors the mockup's Personal / Professional / Membership 3-column layout */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <Card>
          <CardHeader><CardTitle className="text-base">Personal information</CardTitle></CardHeader>
          <CardContent className="space-y-3">
            {yearMode !== "Off" && (member.graduationYear > 0 || canChangeYear) && (
              <div className="flex items-center justify-between gap-3">
                <InfoRow icon={<GraduationCap size={14} />} label={cohort.singular} value={member.graduationYear > 0 ? String(member.graduationYear) : "Not set"} />
                {canChangeYear && <button type="button" onClick={() => setYearDialog(true)} className="shrink-0 text-[12.5px] font-semibold text-accent hover:underline">Change</button>}
              </div>
            )}
            {member.program && <InfoRow icon={<BookOpen size={14} />} label="Program" value={member.program} />}
            <InfoRow icon={<Calendar size={14} />} label="Joined" value={formatDate(member.createdAt)} />
            {member.phone && <InfoRow icon={<Smartphone size={14} />} label="Phone" value={member.phone} />}
          </CardContent>
        </Card>

        <Card>
          <CardHeader><CardTitle className="text-base">Professional information</CardTitle></CardHeader>
          <CardContent className="space-y-3">
            {member.company ? <InfoRow icon={<Building2 size={14} />} label="Company" value={member.company} /> : <p className="text-sm text-muted-foreground">Not provided</p>}
            {member.jobTitle && <InfoRow icon={<Briefcase size={14} />} label="Job Title" value={member.jobTitle} />}
            {member.location && <InfoRow icon={<MapPin size={14} />} label="Location" value={member.location} />}
            {member.linkedInUrl && <InfoRow icon={<LinkIcon size={14} />} label="LinkedIn" value={member.linkedInUrl} isLink />}
          </CardContent>
        </Card>

        <Card>
          <CardHeader><CardTitle className="text-base">Membership</CardTitle></CardHeader>
          <CardContent className="space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-[12px] text-muted-foreground">Membership state</span>
              <Badge variant={member.isMembershipActive ? "success" : "warning"}>
                {member.isMembershipActive ? "Active" : "Inactive"}
              </Badge>
            </div>
            {!duesRequired && (
              <p className="text-[12px] text-muted-foreground">
                This institution&apos;s active-member policy doesn&apos;t require dues. Approved members are active regardless of payment.
              </p>
            )}
            {duesRequired && member.membershipYearsPaid != null && member.membershipYearsPaid > 0 && (
              <div className="flex items-center justify-between">
                <span className="text-[12px] text-muted-foreground">Years paid</span>
                <span className="text-sm font-semibold">{member.membershipYearsPaid}</span>
              </div>
            )}
            {(member.isLifetimeMember || (duesRequired && member.isMembershipActive && member.membershipExpiry)) && (
              <div className="flex items-center justify-between">
                <span className="text-[12px] text-muted-foreground">Dues paid</span>
                <span className="text-sm font-semibold">{member.isLifetimeMember ? "For life" : `Until ${formatDate(member.membershipExpiry!)}`}</span>
              </div>
            )}
            {duesRequired && !member.isLifetimeMember && member.status === "Active" && membershipCampaigns.length > 0 && (
              <>
                <Button size="sm" className="w-full" onClick={() => { setSelectedYears([]); setModal({ type: "activate-membership" }); }}>
                  <CreditCard size={13} />Activate membership
                </Button>
                <p className="text-[12px] text-muted-foreground">Use for offline payments or migration backfill.</p>
              </>
            )}
          </CardContent>
        </Card>
      </div>

      {/* Bio */}
      {member.bio && (
        <Card>
          <CardHeader><CardTitle className="text-base">Bio</CardTitle></CardHeader>
          <CardContent>
            <p className="text-sm text-muted-foreground whitespace-pre-wrap">{member.bio}</p>
          </CardContent>
        </Card>
      )}

      {/* History and notes */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <Card className="md:col-span-2">
          <CardHeader><CardTitle className="text-base">History and notes</CardTitle></CardHeader>
          <CardContent className="space-y-3">
            <div className="border-l-2 border-border pl-3">
              <p className="text-sm font-semibold">Account created</p>
              <p className="text-[12px] text-muted-foreground">System &middot; {formatDate(member.createdAt)} &middot; Registration submitted</p>
            </div>
            {member.isEmailVerified && (
              <div className="border-l-2 border-border pl-3">
                <p className="text-sm font-semibold">Email verified</p>
                <p className="text-[12px] text-muted-foreground">System &middot; {formatDate(member.createdAt)}</p>
              </div>
            )}
            {member.status === "Active" && member.memberNumber && (
              <div className="border-l-2 border-border pl-3">
                <p className="text-sm font-semibold">Profile approved</p>
                <p className="text-[12px] text-muted-foreground">Assigned member number {member.memberNumber}</p>
              </div>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader><CardTitle className="text-base">Staff notes</CardTitle></CardHeader>
          <CardContent className="space-y-2">
            {(member.rejectionCount ?? 0) > 0 && (
              <p className="text-sm"><span className="font-medium text-warning">Rejections:</span> {member.rejectionCount}/3</p>
            )}
            {member.banReason && (
              <p className="text-sm"><span className="font-medium text-destructive">Ban reason:</span> {member.banReason}</p>
            )}
            {!(member.rejectionCount ?? 0) && !member.banReason && (
              <p className="text-[13px] text-muted-foreground">No moderation flags on this account.</p>
            )}
          </CardContent>
        </Card>
      </div>

      {/* Modals */}
      <AppointWhere open={appointing} onClose={() => setAppointing(false)} description={`Choose where ${member.firstName} will lead. You pick their role next.`}
        onChoose={(t) => { setAppointing(false); setAppointTarget(t); }} />
      {appointTarget && (
        <LeadershipDialog key={`${appointTarget.scopeType}-${appointTarget.scopeId}`} scopeType={appointTarget.scopeType} scopeId={appointTarget.scopeId} scopeName={appointTarget.scopeName}
          noun={appointTarget.noun} startAdding presetMember={{ id: member.id, name: fullName, photo: member.profilePictureUrl }} onClose={() => setAppointTarget(null)} />
      )}
      <ConfirmModal
        open={modal?.type === "approve"}
        title="Approve Member"
        message={`Approve ${fullName}? They will be granted active access and assigned a member number.`}
        confirmLabel="Approve"
        variant="default"
        isLoading={approveMut.isPending}
        onConfirm={() => approveMut.mutate()}
        onCancel={() => setModal(null)}
      />
      <ConfirmModal
        open={modal?.type === "reject"}
        title="Reject Registration"
        message={`Reject ${fullName}? After 3 rejections their account will be permanently blocked.`}
        confirmLabel="Reject"
        variant="destructive"
        isLoading={rejectMut.isPending}
        onConfirm={() => rejectMut.mutate()}
        onCancel={() => { setModal(null); setReasonText(""); }}
      >
        <Textarea placeholder="Reason for rejection (optional)" rows={2} value={reasonText} onChange={(e) => setReasonText(e.target.value)} />
      </ConfirmModal>
      <ConfirmModal
        open={modal?.type === "ban"}
        title="Ban Member"
        message={`Ban ${fullName}? They will be prevented from logging in.`}
        confirmLabel="Ban Member"
        variant="destructive"
        isLoading={banMut.isPending}
        onConfirm={() => banMut.mutate()}
        onCancel={() => { setModal(null); setReasonText(""); }}
      >
        <Textarea placeholder="Reason for ban (optional)" rows={2} value={reasonText} onChange={(e) => setReasonText(e.target.value)} />
      </ConfirmModal>
      <ConfirmModal
        open={modal?.type === "unban"}
        title="Unban Member"
        message={`Restore access for ${fullName}? Their status will be set to Active.`}
        confirmLabel="Unban"
        variant="default"
        isLoading={unbanMut.isPending}
        onConfirm={() => unbanMut.mutate()}
        onCancel={() => setModal(null)}
      />
      <ConfirmModal
        open={modal?.type === "activate-membership"}
        title="Activate Membership"
        message={`Select membership years to mark as paid for ${fullName}.`}
        confirmLabel={`Activate ${selectedYears.length} year(s)`}
        variant="default"
        isLoading={activateMut.isPending}
        onConfirm={() => activateMut.mutate()}
        onCancel={() => { setModal(null); setSelectedYears([]); }}
      >
        <div className="space-y-2 max-h-48 overflow-y-auto">
          {membershipCampaigns.map((c) => (
            <label key={c.id} className="flex items-center gap-2 cursor-pointer rounded-md border border-border/40 px-3 py-2 hover:bg-muted/30">
              <input
                type="checkbox"
                checked={selectedYears.includes(c.membershipYear!)}
                onChange={(e) => {
                  const year = c.membershipYear!;
                  setSelectedYears((prev) => e.target.checked ? [...prev, year] : prev.filter((y) => y !== year));
                }}
                className="rounded"
              />
              <span className="text-sm font-medium">{c.membershipYear}</span>
              <span className="text-xs text-muted-foreground">{c.title}</span>
            </label>
          ))}
        </div>
      </ConfirmModal>
    </div>
  );
}

function InfoRow({ icon, label, value, isLink }: { icon: React.ReactNode; label: string; value: string; isLink?: boolean }) {
  return (
    <div className="flex items-center gap-3">
      <span className="text-muted-foreground">{icon}</span>
      <div>
        <p className="text-xs text-muted-foreground">{label}</p>
        {isLink ? (
          <a href={value} target="_blank" rel="noopener noreferrer" className="text-sm text-primary hover:underline">{value}</a>
        ) : (
          <p className="text-sm font-medium">{value}</p>
        )}
      </div>
    </div>
  );
}
