"use client";

import { shareMessages } from "@alumni/ui";
import { RichText } from "@alumni/ui";
import { RichTextEditor } from "@alumni/ui";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useParams, useRouter } from "next/navigation";
import { Briefcase, ExternalLink, ArrowLeft, XCircle, Pencil, CheckCircle2, AlertCircle, ChevronRight } from "@alumni/ui";
import Link from "next/link";
import { toast } from "sonner";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { ImageUpload } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { formatDate } from "@alumni/ui";
import { ensureAbsoluteUrl } from "@alumni/ui";
import { ZoomableImage } from "@alumni/ui";
import { getInstitutionProfile, getJob, updateJob, closeJob, deleteJob, type UpdateJobBody } from "@/lib/institution-api";
import { buildMemberPortalShareUrl } from "@/lib/member-portal-share";
import { handleApiError } from "@/lib/api-client";
import { EmptyState } from "@alumni/ui";
import { ShareLinkButton } from "@alumni/ui";
import { useState } from "react";
import type { Job } from "@/types";

const statusConfig: Record<string, { variant: "success" | "secondary" | "destructive" | "warning" | "info"; label: string; icon: React.ReactNode }> = {
  Active: { variant: "success", label: "Active", icon: <CheckCircle2 size={14} /> },
  Closed: { variant: "secondary", label: "Closed", icon: <XCircle size={14} /> },
  Draft: { variant: "warning", label: "Draft", icon: <AlertCircle size={14} /> },
};

interface FormState {
  title: string;
  company: string;
  location: string;
  type: string;
  description: string;
  applyUrl: string;
  deadline: string;
  status: string;
  bannerImage: File | null;
  existingBannerUrl: string;
}

function toFormState(j: Job): FormState {
  return {
    title: j.title,
    company: j.company,
    location: j.location,
    type: j.type,
    description: j.description ?? "",
    applyUrl: j.applyUrl ?? "",
    deadline: j.deadline ? j.deadline.split("T")[0] : "",
    status: j.status,
    bannerImage: null,
    existingBannerUrl: j.bannerImageUrl ?? "",
  };
}

export default function AdminJobDetailPage() {
  const { id } = useParams() as { id: string };
  const router = useRouter();
  const qc = useQueryClient();

  const [isEditing, setIsEditing] = useState(false);
  const [form, setForm] = useState<FormState | null>(null);
  const [closeTarget, setCloseTarget] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState(false);

  const { data: job, isLoading } = useQuery({
    queryKey: ["admin-job", id],
    queryFn: () => getJob(id),
  });
  const { data: institution } = useQuery({
    queryKey: ["institution-profile"],
    queryFn: getInstitutionProfile,
  });

  const updateMut = useMutation({
    mutationFn: (f: FormState) =>
      updateJob(id, {
        title: f.title,
        company: f.company,
        location: f.location,
        type: f.type,
        description: f.description || undefined,
        applyUrl: f.applyUrl || undefined,
        deadline: f.deadline || undefined,
        status: f.status,
        bannerImage: f.bannerImage || undefined,
      } as UpdateJobBody),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["admin-job", id] });
      qc.invalidateQueries({ queryKey: ["admin-jobs"] });
      setIsEditing(false);
      toast.success("Job updated");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const closeMut = useMutation({
    mutationFn: () => closeJob(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["admin-job", id] });
      qc.invalidateQueries({ queryKey: ["admin-jobs"] });
      setCloseTarget(false);
      toast.success("Job closed");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const deleteMut = useMutation({
    mutationFn: () => deleteJob(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["admin-jobs"] });
      toast.success("Job deleted");
      router.push("/jobs");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const startEdit = () => {
    if (job) {
      setForm(toFormState(job));
      setIsEditing(true);
    }
  };

  const f = (k: keyof FormState, v: string | File | null) =>
    setForm((prev) => prev ? { ...prev, [k]: v } : prev);

  if (isLoading) {
    return (
      <div className="p-4 sm:p-8 lg:p-12 max-w-5xl mx-auto space-y-8 animate-pulse">
        <div className="h-8 w-32 bg-muted rounded-lg" />
        <div className="h-56 w-full bg-muted rounded-2xl" />
        <div className="space-y-4">
          <div className="h-10 w-2/3 bg-muted rounded-lg" />
          <div className="h-4 w-full bg-muted rounded-lg" />
          <div className="h-4 w-5/6 bg-muted rounded-lg" />
        </div>
      </div>
    );
  }

  if (!job) return (
    <div className="p-4 sm:p-6 lg:p-12 max-w-6xl mx-auto">
      <Button variant="ghost" size="sm" className="mb-6 font-bold" onClick={() => router.push("/jobs")}>
        <ArrowLeft size={16} className="mr-2" /> Back to Jobs
      </Button>
      <EmptyState icon={<Briefcase size={48} />} title="Job not found" description="This listing may have been removed or the link is incorrect." />
    </div>
  );

  const sc = statusConfig[job.status] ?? statusConfig.Active;
  const shareUrl = buildMemberPortalShareUrl(`/jobs/${id}`, institution?.memberPortalUrl);

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-6 pb-16">
      {/* Breadcrumb */}
      <nav className="flex items-center justify-between animate-in fade-in slide-in-from-top-4 duration-500">
        <div className="flex items-center gap-1.5 text-sm">
          <Button
            variant="ghost"
            size="sm"
            className="h-8 px-2 rounded-lg hover:bg-black/5 dark:hover:bg-white/5 font-bold group"
            onClick={() => router.push("/jobs")}
          >
            <ArrowLeft size={15} className="mr-1 group-hover:-translate-x-0.5 transition-transform" />
            Jobs
          </Button>
          <ChevronRight size={14} className="text-muted-foreground/50" />
          <span className="text-[13px] font-semibold text-foreground/70 truncate max-w-[200px] sm:max-w-xs">{job.title}</span>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <ShareLinkButton
            url={shareUrl}
            title={job.title}
            message={shareMessages.job(job)}
            variant="outline"
            size="sm"
            onSuccess={(result) => {
              toast.success(result === "shared" ? "Share sheet opened" : "Member portal link copied");
              if (!institution?.memberPortalUrl) {
                toast.warning("Members can't open this link: it points to the admin portal because no member portal address is set. Add one in Settings.");
              }
            }}
            onError={(message) => {
              if (!institution?.memberPortalUrl) {
                toast.warning("Member portal URL is not configured, so this uses the current origin as a fallback.");
              }
              toast.error(message);
            }}
          />
          <Badge variant={sc.variant} className="flex items-center gap-1.5 h-7 px-3 font-bold text-[12px]">
            {sc.icon}
            {sc.label}
          </Badge>
        </div>
      </nav>

      {/* Edit Form */}
      {isEditing && form ? (
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Edit Job Posting</CardTitle>
          </CardHeader>
          <CardContent>
            <form
              className="space-y-4"
              onSubmit={(e) => {
                e.preventDefault();
                if (form) updateMut.mutate(form);
              }}
            >
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="space-y-2">
                  <Label>Job Title</Label>
                  <Input value={form.title} onChange={(e) => f("title", e.target.value)} required />
                </div>
                <div className="space-y-2">
                  <Label>Company</Label>
                  <Input value={form.company} onChange={(e) => f("company", e.target.value)} required />
                </div>
                <div className="space-y-2">
                  <Label>Location</Label>
                  <Input value={form.location} onChange={(e) => f("location", e.target.value)} required />
                </div>
                <div className="space-y-2">
                  <Label>Job Type</Label>
                  <FormSelect
                    value={form.type}
                    onValueChange={(v) => f("type", v)}
                    options={[
                      { value: "Full-time", label: "Full-time" },
                      { value: "Part-time", label: "Part-time" },
                      { value: "Contract", label: "Contract" },
                      { value: "Internship", label: "Internship" },
                    ]}
                  />
                </div>
                <div className="space-y-2">
                  <Label>Deadline</Label>
                  <Input type="date" value={form.deadline} onChange={(e) => f("deadline", e.target.value)} />
                </div>
                <div className="space-y-2">
                  <Label>Apply URL</Label>
                  <Input type="url" value={form.applyUrl} onChange={(e) => f("applyUrl", e.target.value)} />
                </div>
                <div className="space-y-2">
                  <Label>Status</Label>
                  <FormSelect
                    value={form.status}
                    onValueChange={(v) => f("status", v)}
                    options={[
                      { value: "Active", label: "Active" },
                      { value: "Closed", label: "Closed" },
                      { value: "Draft", label: "Draft" },
                    ]}
                  />
                </div>
                <div className="space-y-2">
                  <Label>Banner Image</Label>
                  <ImageUpload
                    file={form.bannerImage}
                    existingUrl={form.existingBannerUrl}
                    onChange={(file) => setForm((prev) => prev ? { ...prev, bannerImage: file } : prev)}
                    onClearExisting={() => setForm((prev) => prev ? { ...prev, existingBannerUrl: "" } : prev)}
                    label="Upload banner image"
                  />
                </div>
              </div>
              <div className="space-y-2">
                <Label>Description</Label>
                <RichTextEditor variant="compact" minHeight={160} value={form.description} onChange={(v) => f("description", v)} />
              </div>
              <div className="flex gap-3">
                <Button type="submit" size="sm" isLoading={updateMut.isPending} loadingText="Saving">
                  Save Changes
                </Button>
                <Button type="button" size="sm" variant="outline" onClick={() => setIsEditing(false)}>
                  Cancel
                </Button>
              </div>
            </form>
          </CardContent>
        </Card>
      ) : (
        <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_300px] gap-8 lg:gap-12">
          <div className="min-w-0 space-y-8">
            <header>
              <h1 className="text-2xl sm:text-[32px] font-bold leading-tight text-foreground" style={{ marginBottom: 6 }}>
                {job.title}
              </h1>
              <p className="text-[15px] text-muted-foreground">{job.company}, {job.location}</p>
            </header>

            {job.bannerImageUrl && (
              <ZoomableImage
                src={job.bannerImageUrl}
                alt={job.title}
                className="w-full h-full object-cover"
                wrapperClassName="block w-full aspect-[21/9] overflow-hidden border border-border"
              />
            )}

            <section>
              <h2 className="text-lg font-semibold" style={{ marginBottom: 12 }}>Job description</h2>
              {job.description ? (
                <RichText className="max-w-[68ch] text-[15px] text-foreground/85" content={job.description} />
              ) : (
                <p className="text-[15px] text-muted-foreground">No description was added to this posting.</p>
              )}
            </section>
          </div>

          <aside className="space-y-6 lg:border-l lg:border-border lg:pl-8">
            <dl className="divide-y divide-border border-y border-border text-[14px]">
              {([
                ["Status", `${sc.label}. ${job.status === "Active" ? "Visible to members" : job.status === "Draft" ? "Not yet published" : job.status === "Pending" ? "Waiting for review" : "No longer accepting applications"}`],
                ["Type", job.type],
                ["Company", job.company],
                ["Location", job.location],
                ...(job.deadline ? [["Deadline", formatDate(job.deadline)]] : []),
                ["Posted", formatDate(job.createdAt)],
              ] as [string, string][]).map(([label, value]) => (
                <div key={label} className="flex justify-between gap-4 py-2.5">
                  <dt className="shrink-0 text-muted-foreground">{label}</dt>
                  <dd className="min-w-0 break-words text-right font-medium">{value}</dd>
                </div>
              ))}
            </dl>

            <div className="flex flex-col gap-2">
              <Button onClick={startEdit}>
                <Pencil size={15} />
                Edit posting
              </Button>
              {job.applyUrl && (
                <a href={ensureAbsoluteUrl(job.applyUrl)} target="_blank" rel="noopener noreferrer">
                  <Button variant="outline" className="w-full">
                    <ExternalLink size={15} />
                    Open application link
                  </Button>
                </a>
              )}
              {job.status === "Active" && (
                <Button variant="outline" onClick={() => setCloseTarget(true)}>
                  <XCircle size={15} />
                  Close job
                </Button>
              )}
              <Button variant="ghost" className="text-destructive hover:bg-destructive/10 hover:text-destructive" onClick={() => setDeleteTarget(true)}>
                Delete posting
              </Button>
            </div>
          </aside>
        </div>
      )}

      <ConfirmModal
        open={closeTarget}
        title="Close Job Posting"
        message={`Close "${job.title}" at ${job.company}? Members will no longer see this posting.`}
        confirmLabel="Close Job"
        variant="destructive"
        isLoading={closeMut.isPending}
        onConfirm={() => closeMut.mutate()}
        onCancel={() => setCloseTarget(false)}
      />

      <ConfirmModal
        open={deleteTarget}
        title="Delete Job Posting"
        message={`Permanently delete "${job.title}" at ${job.company}? This cannot be undone.`}
        confirmLabel="Delete"
        variant="destructive"
        isLoading={deleteMut.isPending}
        onConfirm={() => deleteMut.mutate()}
        onCancel={() => setDeleteTarget(false)}
      />
    </div>
  );
}
