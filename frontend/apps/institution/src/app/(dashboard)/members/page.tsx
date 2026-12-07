"use client";

import { LoadError } from "@alumni/ui";
import { useEffect, useRef, useState } from "react";
import { useSearchParams } from "next/navigation";
import { useQuery, useQueries, useMutation, useQueryClient } from "@tanstack/react-query";
import { CheckCircle, XCircle, Download, ShieldBan, ShieldCheck, MailCheck, MailX, Eye, Upload, Loader2 } from "@alumni/ui";
import { Pagination, ChipRow } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import { Users } from "@alumni/ui";
import { toast } from "sonner";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { Textarea } from "@alumni/ui";
import { UserAvatar } from "@alumni/ui";
import { ViewableAvatar } from "@/components/institution/viewable-avatar";
import { Card, CardContent } from "@alumni/ui";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { PhoneInput } from "@alumni/ui";
import { formatDate, cn } from "@alumni/ui";
import { getMembers, getAllMembers, getGroupDimensions, approveMember, rejectMember, banMember, unbanMember, importMembers, getInstitutionProfile, type ImportMemberItem } from "@/lib/institution-api";
import { MemberGroups } from "@/components/institution/member-groups";
import { Select, SelectContent, SelectGroup, SelectItem, SelectLabel, SelectSeparator, SelectTrigger, SelectValue } from "@alumni/ui";
import { handleApiError } from "@/lib/api-client";
import { TableSkeleton } from "@alumni/ui";
import type { MemberStatus } from "@/types";
import Link from "next/link";
import { useAuth } from "@/hooks/use-auth";
import { useInstitutionNavTheme } from "@/components/institution/institution-layout";

const CSV_HEADERS = ["firstName", "lastName", "email", "phone", "studentId", "graduationYear"] as const;
const CSV_TEMPLATE = [
  CSV_HEADERS.join(","),
  `Kwame,Mensah,kwame@example.com,+233241234567,ENG/20/0001,2020`,
  // Shows optional columns (phone, studentId) can be left blank — only firstName/lastName/email/graduationYear are required.
  `Ama,Owusu,ama@example.com,,,2019`,
].join("\n");
// Community institutions have no graduation years — their template omits the column entirely.
const CSV_TEMPLATE_COMMUNITY = [
  CSV_HEADERS.filter((h) => h !== "graduationYear").join(","),
  `Kwame,Mensah,kwame@example.com,+233241234567,ENG/20/0001`,
  `Ama,Owusu,ama@example.com,,,`,
].join("\n");

function downloadCsvTemplate(isCommunity: boolean, questions: { label: string }[] = []) {
  // The community's own questions become extra columns, headed by the question itself.
  const quote = (v: string) => `"${v.replace(/"/g, '""')}"`;
  const base = isCommunity ? CSV_TEMPLATE_COMMUNITY : CSV_TEMPLATE;
  const withQuestions = questions.length === 0 ? base : base.split("\n").map((line, i) => line + questions.map((q) => (i === 0 ? "," + quote(q.label) : ",")).join("")).join("\n");
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([withQuestions], { type: "text/csv" }));
  a.download = "member-upload-template.csv";
  a.click();
}

/** Minimal RFC4180 parser — handles quoted fields, embedded commas, and escaped quotes ("" inside a quoted field). */
function parseCsvText(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = "";
  let inQuotes = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inQuotes) {
      if (c === '"') {
        if (text[i + 1] === '"') { field += '"'; i++; } else inQuotes = false;
      } else field += c;
    } else if (c === '"') inQuotes = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && text[i + 1] === "\n") i++;
      row.push(field);
      field = "";
      if (row.some((f) => f.trim() !== "")) rows.push(row);
      row = [];
    } else field += c;
  }
  if (field !== "" || row.length > 0) { row.push(field); if (row.some((f) => f.trim() !== "")) rows.push(row); }
  return rows;
}

function normalizeHeader(h: string) {
  return h.trim().toLowerCase().replace(/[\s_-]+/g, "");
}

const HEADER_ALIASES: Record<string, keyof ImportMemberItem> = {
  firstname: "firstName",
  lastname: "lastName",
  email: "email",
  emailaddress: "email",
  phone: "phone",
  phonenumber: "phone",
  studentid: "studentId",
  graduationyear: "graduationYear",
  gradyear: "graduationYear",
  year: "graduationYear",
};

interface CsvParseResult {
  rows: ImportMemberItem[];
  errors: string[];
}

function parseMembersCsv(text: string, isCommunity: boolean, yearRequired: boolean, questions: { id: string; label: string }[] = []): CsvParseResult {
  const table = parseCsvText(text);
  if (table.length === 0) return { rows: [], errors: ["The file is empty."] };

  const headerRow = table[0].map(normalizeHeader);
  const columnFor: Partial<Record<keyof ImportMemberItem, number>> = {};
  headerRow.forEach((h, i) => {
    const field = HEADER_ALIASES[h];
    if (field) columnFor[field] = i;
  });

  // A column headed with one of the community's questions (or its id) carries that answer.
  const questionColumns: { id: string; index: number }[] = [];
  headerRow.forEach((h, i) => {
    const q = questions.find((x) => normalizeHeader(x.label) === h || normalizeHeader(x.id) === h);
    if (q && !HEADER_ALIASES[h]) questionColumns.push({ id: q.id, index: i });
  });

  const requiredColumns = !yearRequired
    ? (["firstName", "lastName", "email"] as const)
    : (["firstName", "lastName", "email", "graduationYear"] as const);
  const missing = requiredColumns.filter((f) => columnFor[f] === undefined);
  if (missing.length > 0) {
    return { rows: [], errors: [`Missing required column(s): ${missing.join(", ")}. Download the template to see the expected format.`] };
  }

  const rows: ImportMemberItem[] = [];
  const errors: string[] = [];
  for (let r = 1; r < table.length; r++) {
    const cells = table[r];
    const get = (f: keyof ImportMemberItem) => (columnFor[f] !== undefined ? (cells[columnFor[f]!] ?? "").trim() : "");
    const firstName = get("firstName");
    const lastName = get("lastName");
    const email = get("email");
    const graduationYearRaw = get("graduationYear");
    const graduationYear = Number(graduationYearRaw);

    if (!firstName || !lastName || !email || (yearRequired && (!graduationYearRaw || !Number.isFinite(graduationYear)))) {
      errors.push(`Row ${r + 1}: missing or invalid required field(s)`);
      continue;
    }
    rows.push({
      firstName, lastName, email,
      graduationYear: graduationYearRaw && Number.isFinite(graduationYear) ? graduationYear : undefined,
      phone: get("phone") || undefined,
      studentId: get("studentId") || undefined,
      customFields: questionColumns.length > 0
        ? Object.fromEntries(questionColumns.map((c) => [c.id, (cells[c.index] ?? "").trim()]).filter(([, v]) => v))
        : undefined,
    });
  }
  return { rows, errors };
}

const statusVariant: Record<MemberStatus, "success" | "warning" | "destructive" | "secondary"> = {
  Active: "success",
  Pending: "warning",
  Suspended: "destructive",
  Banned: "destructive",
  Blocked: "secondary",
};

const STATUS_FILTERS: { label: string; value: MemberStatus | "" }[] = [
  { label: "All", value: "" },
  { label: "Pending", value: "Pending" },
  { label: "Active", value: "Active" },
  { label: "Suspended", value: "Suspended" },
  { label: "Banned", value: "Banned" },
  { label: "Blocked", value: "Blocked" },
];

type ModalState =
  | { type: "approve"; memberId: string; name: string }
  | { type: "reject"; memberId: string; name: string }
  | { type: "ban"; memberId: string; name: string }
  | { type: "unban"; memberId: string; name: string }
  | null;

export default function AdminMembersPage() {
  const { user } = useAuth();
  const [search, setSearch] = useState("");
  const [answer, setAnswer] = useState("");
  const searchParams = useSearchParams();
  const [statusFilter, setStatusFilter] = useState<MemberStatus | "">(() => (searchParams.get("status") as MemberStatus | null) ?? "");
  const [page, setPage] = useState(1);
  // Group by any datapoint the community has: a profile field or one of its own questions. "" is the plain roster.
  const [groupBy, setGroupBy] = useState(() => searchParams.get("groupBy") ?? "");
  // The dashboard scrolls inside <main>, so a new page has to take the reader back to the top of the list itself.
  const firstPage = useRef(true);
  useEffect(() => {
    if (firstPage.current) { firstPage.current = false; return; }
    document.querySelector("main")?.scrollTo({ top: 0, behavior: "smooth" });
  }, [page]);
  const [modal, setModal] = useState<ModalState>(null);
  const [reasonText, setReasonText] = useState("");
  const [showImport, setShowImport] = useState(false);
  const [csvFileName, setCsvFileName] = useState<string | null>(null);
  const [csvParsed, setCsvParsed] = useState<CsvParseResult | null>(null);
  const [showAddMember, setShowAddMember] = useState(false);
  const [addMemberForm, setAddMemberForm] = useState({
    firstName: "", lastName: "", email: "", phone: "", studentId: "", graduationYear: "",
  });
  const pageSize = 25;
  const qc = useQueryClient();

  const { data: navTheme } = useInstitutionNavTheme();
  const isCommunity = navTheme?.organizationType === "Community";
  // A year is only demanded when the community made it a requirement; Optional accepts rows without one.
  const { data: institutionProfile } = useQuery({ queryKey: ["institution-profile"], queryFn: getInstitutionProfile });
  const questions = institutionProfile?.registrationFields ?? [];
  const { data: dimensions = [] } = useQuery({ queryKey: ["member-group-dimensions"], queryFn: getGroupDimensions, staleTime: 5 * 60_000 });
  const activeDimension = dimensions.find((d) => d.key === groupBy) ?? null;
  const yearRequired = (navTheme?.graduationYearMode ?? (isCommunity ? "Off" : "Required")) === "Required";

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["admin-members", search, answer, statusFilter, page],
    queryFn: () => getMembers({ search: search || undefined, answerContains: answer || undefined, status: statusFilter || undefined, page, pageSize }),
    placeholderData: (prev) => prev,
  });

  // Aggregate counts per status for the filter pills — matches the mockup's "All · 8,492" pattern.
  const countQueries = useQueries({
    queries: STATUS_FILTERS.map((f) => ({
      queryKey: ["admin-members-count", f.value],
      queryFn: () => getMembers({ status: f.value || undefined, pageSize: 1 }),
      staleTime: 60_000,
    })),
  });

  // "admin-members-count" is a separate key prefix (used by the status
  // filter pills), so it needs its own invalidation alongside the roster.
  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ["admin-members"] });
    qc.invalidateQueries({ queryKey: ["admin-members-count"] });
    qc.invalidateQueries({ queryKey: ["admin-member-groups"] });
  };

  const approveMut = useMutation({
    mutationFn: (id: string) => approveMember(id),
    onSuccess: () => { invalidate(); setModal(null); toast.success("Member approved"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const rejectMut = useMutation({
    mutationFn: ({ id, reason }: { id: string; reason?: string }) => rejectMember(id, reason),
    onSuccess: () => { invalidate(); setModal(null); setReasonText(""); toast.success("Member rejected"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const banMut = useMutation({
    mutationFn: ({ id, reason }: { id: string; reason?: string }) => banMember(id, reason),
    onSuccess: () => { invalidate(); setModal(null); setReasonText(""); toast.success("Member banned"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const unbanMut = useMutation({
    mutationFn: (id: string) => unbanMember(id),
    onSuccess: () => { invalidate(); setModal(null); toast.success("Member unbanned"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const importMut = useMutation({
    mutationFn: (members: ImportMemberItem[]) => importMembers(members),
    onSuccess: (result) => {
      invalidate();
      setShowImport(false);
      setCsvFileName(null);
      setCsvParsed(null);
      toast.success(
        result.imported > 0
          ? `${result.imported} member(s) added — each was emailed a link to set their password.`
          : "No new members were added."
      );
      if (result.skipped > 0) toast(`${result.skipped} row(s) skipped (already registered or out of scope).`);
      if (result.errors.length > 0) {
        toast.error(`Errors: ${result.errors.slice(0, 3).join("; ")}`);
      }
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  function handleCsvFile(file: File) {
    setCsvFileName(file.name);
    setCsvParsed(null);
    const reader = new FileReader();
    reader.onload = () => setCsvParsed(parseMembersCsv(String(reader.result ?? ""), isCommunity, yearRequired, questions));
    reader.onerror = () => setCsvParsed({ rows: [], errors: ["Could not read that file."] });
    reader.readAsText(file);
  }

  const addMemberMut = useMutation({
    mutationFn: (member: ImportMemberItem) => importMembers([member]),
    onSuccess: (result) => {
      if (result.imported > 0) {
        invalidate();
        setShowAddMember(false);
        setAddMemberForm({ firstName: "", lastName: "", email: "", phone: "", studentId: "", graduationYear: "" });
        toast.success("Member added — they've been emailed a link to set their password.");
      } else {
        toast.error(result.errors[0] ?? "Could not add member");
      }
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const members = data?.results ?? [];
  const totalCount = data?.totalCount ?? 0;
  const totalPages = data?.totalPages ?? 1;
  const densityCellClass = "py-2.5";
  const densityRowClass = "h-[52px]";
  const actionFocusClass = "focus-visible:ring-2 focus-visible:ring-ring/50 focus-visible:ring-offset-1";
  const [exportLoading, setExportLoading] = useState(false);

  const closeModal = () => { setModal(null); setReasonText(""); };

  const handleConfirm = () => {
    if (!modal) return;
    if (modal.type === "approve") approveMut.mutate(modal.memberId);
    else if (modal.type === "reject") rejectMut.mutate({ id: modal.memberId, reason: reasonText || undefined });
    else if (modal.type === "ban") banMut.mutate({ id: modal.memberId, reason: reasonText || undefined });
    else if (modal.type === "unban") unbanMut.mutate(modal.memberId);
  };

  const handleExportCsv = async () => {
    setExportLoading(true);
    try {
      // Read page by page: the API returns at most 200 members per request.
      const rows = await getAllMembers({ search: search || undefined, answerContains: answer || undefined, status: statusFilter || undefined });
      if (!rows.length) { toast.error("No members to export"); return; }
      const headers = ["id", "firstName", "lastName", "email", "phone", "graduationYear", "department", "status", "memberNumber"];
      const csv = [headers.join(","), ...rows.map((m) =>
        headers.map((h) => `"${String(m[h as keyof typeof m] ?? "").replace(/"/g, '""')}"`).join(",")
      )].join("\n");
      const a = document.createElement("a");
      a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
      a.download = `members-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      toast.success(`Exported ${rows.length} members`);
    } catch (e) {
      toast.error(handleApiError(e));
    } finally {
      setExportLoading(false);
    }
  };

  return (
    <div className="p-4 sm:p-[26px] max-w-[1300px] mx-auto">
      <div className="flex items-end justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Members</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">
            {totalCount.toLocaleString()} {totalCount === 1 ? "record" : "records"} &middot;{" "}
            {user?.role === "ScopedAdmin" && user.yearGroups?.length
              ? `scoped to your assigned year group${user.yearGroups.length > 1 ? "s" : ""} (${user.yearGroups.join(", ")})`
              : "scoped to this institution"}
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          <Button variant="outline" onClick={() => setShowImport(true)}>
            <Upload size={14} />Bulk upload
          </Button>
          <Button variant="outline" disabled={exportLoading} onClick={handleExportCsv}>
            {exportLoading ? <><Loader2 size={14} className="animate-spin" />Exporting…</> : <><Download size={14} />Export roster</>}
          </Button>
          <Button onClick={() => setShowAddMember(true)}>
            Add member
          </Button>
        </div>
      </div>

      <div className="flex flex-col gap-2 mt-5 mb-3 sm:flex-row sm:flex-wrap sm:items-center">
        <Input
          value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1); }}
          placeholder="Search name, email, member number"
          className="w-full sm:w-[260px] h-9"
        />
        {questions.length > 0 && (
          <Input
            value={answer}
            onChange={(e) => { setAnswer(e.target.value); setPage(1); }}
            placeholder={`Search answers, e.g. ${questions[0].label}`}
            aria-label="Search members by their answers to your questions"
            className="w-full sm:w-[260px] h-9"
          />
        )}
        <ChipRow label="Filter by status" activeKey={String(statusFilter)}>
        {STATUS_FILTERS.map((f, i) => {
          const count = countQueries[i]?.data?.totalCount;
          const active = statusFilter === f.value;
          return (
            <button
              key={f.label}
              aria-pressed={active}
              onClick={() => { setStatusFilter(f.value); setPage(1); }}
              className={cn(
                "px-3 py-2 border text-[12.5px] font-semibold transition-colors",
                active ? "bg-primary/10 text-primary border-blue-300" : "bg-white text-foreground border-border hover:bg-muted"
              )}
            >
              {f.label}{count != null ? ` · ${count.toLocaleString()}` : ""}
            </button>
          );
        })}
        </ChipRow>
        {dimensions.length > 0 && (
          <div className="flex items-center gap-2 sm:ml-auto">
            <span className="text-[12.5px] text-muted-foreground whitespace-nowrap" id="group-by-label">Group by</span>
            <Select value={groupBy || "none"} onValueChange={(v) => setGroupBy(v === "none" ? "" : v)}>
              <SelectTrigger aria-labelledby="group-by-label" className="h-9 w-full sm:w-[200px]">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value="none">No grouping</SelectItem>
                <SelectSeparator />
                <SelectGroup>
                  <SelectLabel>Profile</SelectLabel>
                  {dimensions.filter((d) => !d.isCustom).map((d) => <SelectItem key={d.key} value={d.key}>{d.label}</SelectItem>)}
                </SelectGroup>
                {dimensions.some((d) => d.isCustom) && (
                  <SelectGroup>
                    <SelectLabel>Your questions</SelectLabel>
                    {dimensions.filter((d) => d.isCustom).map((d) => <SelectItem key={d.key} value={d.key}>{d.label}</SelectItem>)}
                  </SelectGroup>
                )}
              </SelectContent>
            </Select>
          </div>
        )}
      </div>

      {activeDimension ? (
        <MemberGroups
          dimension={activeDimension}
          filters={{ search: search || undefined, answerContains: answer || undefined, status: statusFilter || undefined }}
          questions={questions}
          isCommunity={isCommunity}
        />
      ) : (<>

      <Card className="overflow-hidden">
        <div className="px-4 py-3.5 border-b border-border flex items-center justify-between">
          <b className="text-[13.5px]">Member roster</b>
          <span className="text-[12.5px] text-muted-foreground">
            Showing {members.length ? (page - 1) * pageSize + 1 : 0}&ndash;{(page - 1) * pageSize + members.length} of {totalCount.toLocaleString()}
          </span>
        </div>
        <CardContent className="p-0">
          <div className="hidden md:block">
          <Table className="min-w-[760px] sm:min-w-[960px]">
            <TableHeader>
              <TableRow>
                <TableHead>Member</TableHead>
                <TableHead>Number</TableHead>
                {!isCommunity && <TableHead>Graduation year</TableHead>}
                <TableHead>Status</TableHead>
                <TableHead>Email</TableHead>
                <TableHead>Joined</TableHead>
                <TableHead className="text-right sticky right-0 z-20 bg-muted/35 shadow-[-1px_0_0_0_var(--border)]">Action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {isError ? (
                <TableRow><TableCell colSpan={isCommunity ? 6 : 7}><LoadError className="py-8" onRetry={() => refetch()} /></TableCell></TableRow>
              ) : isLoading ? (
                <TableSkeleton rows={8} cols={isCommunity ? 6 : 7} />
              ) : members.length === 0 ? (
                <TableRow><TableCell colSpan={isCommunity ? 6 : 7}>
  <EmptyState
    icon={<Users size={40} />}
    title={search || statusFilter ? "No members match" : "Add your first members"}
    description={search || statusFilter ? "Nothing matches your search or status filter." : "Import a list from a spreadsheet or add people one by one. Members can also register themselves."}
    action={search || statusFilter ? (
      <Button variant="outline" size="sm" className="font-semibold" onClick={() => { setSearch(""); setAnswer(""); setStatusFilter(""); setPage(1); }}>Clear search and filters</Button>
    ) : (
      <div className="flex flex-wrap items-center justify-center gap-2">
        <Button size="sm" className="font-semibold" onClick={() => setShowImport(true)}><Upload size={14} className="mr-1.5" />Import from a file</Button>
        <Button variant="outline" size="sm" className="font-semibold" onClick={() => setShowAddMember(true)}>Add one member</Button>
      </div>
    )}
  />
</TableCell></TableRow>
              ) : members.map((m) => (
                <TableRow key={m.id} className={densityRowClass}>
                  <TableCell className={densityCellClass}>
                    <div className="flex items-center gap-3">
                      <ViewableAvatar
                        caption={m.email}
                        src={m.profilePictureUrl}
                        name={`${m.firstName} ${m.lastName}`}
                        size="sm"
                      />
                      <div className="min-w-0">
                        <p className="font-medium text-sm leading-tight truncate max-w-[220px]">{m.firstName} {m.lastName}</p>
                        <p className="text-xs text-muted-foreground truncate max-w-[220px]">{m.email}</p>
                        {m.rejectionCount != null && m.rejectionCount > 0 && (
                          <p className="text-[12px] text-orange-500 leading-tight">Rejected {m.rejectionCount}×</p>
                        )}
                      </div>
                    </div>
                  </TableCell>
                  <TableCell className={`text-sm font-mono text-muted-foreground whitespace-nowrap ${densityCellClass}`}>{m.memberNumber ?? "—"}</TableCell>
                  {!isCommunity && <TableCell className={`text-sm whitespace-nowrap ${densityCellClass}`}>{m.graduationYear > 0 ? m.graduationYear : "—"}</TableCell>}
                  <TableCell className={`whitespace-nowrap ${densityCellClass}`}><Badge variant={statusVariant[m.status]}>{m.status}</Badge></TableCell>
                  <TableCell className={densityCellClass}>
                    <span className={cn("inline-flex items-center gap-1.5 text-[12px]", m.isEmailVerified ? "text-success" : "text-muted-foreground")}>
                      {m.isEmailVerified ? <MailCheck size={14} /> : <MailX size={14} />}
                      {m.isEmailVerified ? "Verified" : "Unverified"}
                    </span>
                  </TableCell>
                  <TableCell className={`text-sm text-muted-foreground whitespace-nowrap ${densityCellClass}`}>{formatDate(m.createdAt)}</TableCell>
                  <TableCell className={`text-right sticky right-0 z-10 bg-card/95 backdrop-blur-sm shadow-[-1px_0_0_0_var(--border)] ${densityCellClass}`}>
                    <div className="flex items-center justify-end gap-1.5">
                      <Link href={`/members/${m.id}`}>
                        <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md ${actionFocusClass}`} title="View details">
                          <Eye size={15} />
                        </Button>
                      </Link>
                      {m.status === "Pending" && (
                        <>
                          <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-success hover:text-success hover:bg-success/10 dark:hover:bg-success/100/10 ${actionFocusClass}`} title="Approve"
                            onClick={() => setModal({ type: "approve", memberId: m.id, name: `${m.firstName} ${m.lastName}` })}>
                            <CheckCircle size={15} />
                          </Button>
                          <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-destructive hover:text-destructive/90 hover:bg-destructive/10 ${actionFocusClass}`} title="Reject"
                            onClick={() => { setReasonText(""); setModal({ type: "reject", memberId: m.id, name: `${m.firstName} ${m.lastName}` }); }}>
                            <XCircle size={15} />
                          </Button>
                        </>
                      )}
                      {(m.status === "Active" || m.status === "Suspended") && (
                        <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-destructive hover:text-destructive/90 hover:bg-destructive/10 ${actionFocusClass}`} title="Ban member"
                          onClick={() => { setReasonText(""); setModal({ type: "ban", memberId: m.id, name: `${m.firstName} ${m.lastName}` }); }}>
                          <ShieldBan size={15} />
                        </Button>
                      )}
                      {m.status === "Banned" && (
                        <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-success hover:text-success hover:bg-success/10 dark:hover:bg-success/100/10 ${actionFocusClass}`} title="Unban member"
                          onClick={() => setModal({ type: "unban", memberId: m.id, name: `${m.firstName} ${m.lastName}` })}>
                          <ShieldCheck size={15} />
                        </Button>
                      )}
                    </div>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          </div>

          {/* Mobile: stacked cards instead of a cramped table */}
          <div className="md:hidden divide-y divide-border">
            {isError ? (
              <LoadError className="py-8" onRetry={() => refetch()} />
            ) : isLoading ? (
              <div className="p-4 space-y-3">
                {Array.from({ length: 5 }).map((_, i) => <div key={i} className="h-16 rounded-md bg-muted animate-pulse" />)}
              </div>
            ) : members.length === 0 ? (
              (
  <EmptyState
    icon={<Users size={40} />}
    title={search || statusFilter ? "No members match" : "Add your first members"}
    description={search || statusFilter ? "Nothing matches your search or status filter." : "Import a list from a spreadsheet or add people one by one. Members can also register themselves."}
    action={search || statusFilter ? (
      <Button variant="outline" size="sm" className="font-semibold" onClick={() => { setSearch(""); setAnswer(""); setStatusFilter(""); setPage(1); }}>Clear search and filters</Button>
    ) : (
      <div className="flex flex-wrap items-center justify-center gap-2">
        <Button size="sm" className="font-semibold" onClick={() => setShowImport(true)}><Upload size={14} className="mr-1.5" />Import from a file</Button>
        <Button variant="outline" size="sm" className="font-semibold" onClick={() => setShowAddMember(true)}>Add one member</Button>
      </div>
    )}
  />
)
            ) : members.map((m) => (
              <div key={m.id} className="p-4 space-y-2.5">
                <div className="flex items-center gap-3">
                  <ViewableAvatar src={m.profilePictureUrl} name={`${m.firstName} ${m.lastName}`} caption={m.email} size="sm" />
                  <div className="min-w-0 flex-1">
                    <p className="font-medium text-sm leading-tight truncate">{m.firstName} {m.lastName}</p>
                    <p className="text-xs text-muted-foreground truncate">{m.email}</p>
                  </div>
                  <Badge variant={statusVariant[m.status]}>{m.status}</Badge>
                </div>
                <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-muted-foreground">
                  <span>{m.memberNumber ?? "—"}</span>
                  {!isCommunity && (
                    <>
                          <span>{m.graduationYear ? `Cohort ${m.graduationYear}` : "—"}</span>
                    </>
                  )}
                  <span className={cn("inline-flex items-center gap-1", m.isEmailVerified ? "text-success" : "text-muted-foreground")}>
                    {m.isEmailVerified ? <MailCheck size={12} /> : <MailX size={12} />}
                    {m.isEmailVerified ? "Verified" : "Unverified"}
                  </span>
                  <span>Joined {formatDate(m.createdAt)}</span>
                </div>
                <div className="flex items-center justify-end gap-1.5 pt-1">
                  <Link href={`/members/${m.id}`}>
                    <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md ${actionFocusClass}`} title="View details">
                      <Eye size={15} />
                    </Button>
                  </Link>
                  {m.status === "Pending" && (
                    <>
                      <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-success hover:text-success hover:bg-success/10 ${actionFocusClass}`} title="Approve"
                        onClick={() => setModal({ type: "approve", memberId: m.id, name: `${m.firstName} ${m.lastName}` })}>
                        <CheckCircle size={15} />
                      </Button>
                      <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-destructive hover:text-destructive/90 hover:bg-destructive/10 ${actionFocusClass}`} title="Reject"
                        onClick={() => { setReasonText(""); setModal({ type: "reject", memberId: m.id, name: `${m.firstName} ${m.lastName}` }); }}>
                        <XCircle size={15} />
                      </Button>
                    </>
                  )}
                  {(m.status === "Active" || m.status === "Suspended") && (
                    <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-destructive hover:text-destructive/90 hover:bg-destructive/10 ${actionFocusClass}`} title="Ban member"
                      onClick={() => { setReasonText(""); setModal({ type: "ban", memberId: m.id, name: `${m.firstName} ${m.lastName}` }); }}>
                      <ShieldBan size={15} />
                    </Button>
                  )}
                  {m.status === "Banned" && (
                    <Button size="icon" variant="ghost" className={`h-8 w-8 rounded-md text-success hover:text-success hover:bg-success/10 ${actionFocusClass}`} title="Unban member"
                      onClick={() => setModal({ type: "unban", memberId: m.id, name: `${m.firstName} ${m.lastName}` })}>
                      <ShieldCheck size={15} />
                    </Button>
                  )}
                </div>
              </div>
            ))}
          </div>
        </CardContent>
      </Card>

      <div className="mt-3">
        <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
      </div>
      </>)}

      {/* Confirm modals */}
      <ConfirmModal
        open={modal?.type === "approve"}
        title="Approve Member"
        message={`Approve ${modal?.type === "approve" ? modal.name : ""}? They will be granted active access and assigned a member number.`}
        confirmLabel="Approve"
        variant="default"
        isLoading={approveMut.isPending}
        onConfirm={handleConfirm}
        onCancel={closeModal}
      />
      <ConfirmModal
        open={modal?.type === "reject"}
        title="Reject Registration"
        message={`Reject ${modal?.type === "reject" ? modal.name : ""}? After 3 rejections their account will be permanently blocked.`}
        confirmLabel="Reject"
        variant="destructive"
        isLoading={rejectMut.isPending}
        onConfirm={handleConfirm}
        onCancel={closeModal}
      >
        <Textarea placeholder="Reason for rejection (optional)" rows={2} value={reasonText} onChange={(e) => setReasonText(e.target.value)} />
      </ConfirmModal>
      <ConfirmModal
        open={modal?.type === "ban"}
        title="Ban Member"
        message={`Ban ${modal?.type === "ban" ? modal.name : ""}? They will be prevented from logging in.`}
        confirmLabel="Ban Member"
        variant="destructive"
        isLoading={banMut.isPending}
        onConfirm={handleConfirm}
        onCancel={closeModal}
      >
        <Textarea placeholder="Reason for ban (optional)" rows={2} value={reasonText} onChange={(e) => setReasonText(e.target.value)} />
      </ConfirmModal>
      <ConfirmModal
        open={modal?.type === "unban"}
        title="Unban Member"
        message={`Restore access for ${modal?.type === "unban" ? modal.name : ""}? Their status will be set to Active.`}
        confirmLabel="Unban"
        variant="default"
        isLoading={unbanMut.isPending}
        onConfirm={handleConfirm}
        onCancel={closeModal}
      />

      {/* Import Members Dialog */}
      <Dialog open={showImport} onOpenChange={(open) => { setShowImport(open); if (!open) { setCsvFileName(null); setCsvParsed(null); } }}>
        <DialogContent className="max-w-lg">
          <DialogHeader>
            <DialogTitle>Bulk-upload members</DialogTitle>
            <DialogDescription>
              Upload a CSV of your roster. Anyone new gets an account created automatically and an email with a link to set their password and get into the member portal — no manual passwords to hand out.
            </DialogDescription>
          </DialogHeader>
          <div className="space-y-3">
            <div className="flex items-center justify-between gap-3 rounded-lg border border-accent/30 bg-accent/5 px-3.5 py-3">
              <div>
                <p className="text-[13px] font-semibold">Not sure how to format your file?</p>
                <p className="text-[12px] text-muted-foreground mt-0.5">Start from our template — it opens fine in Excel, Numbers, or Google Sheets. Fill it in and save as CSV.</p>
              </div>
              <Button type="button" variant="outline" size="sm" onClick={() => downloadCsvTemplate(isCommunity, questions)} className="shrink-0">
                <Download size={13} />
                Get template
              </Button>
            </div>

            <label
              className={cn(
                "flex flex-col items-center justify-center gap-2 rounded-lg border-2 border-dashed p-6 text-center cursor-pointer transition-colors",
                csvFileName ? "border-accent/50 bg-accent/5" : "border-border hover:border-accent/40 hover:bg-muted/40"
              )}
            >
              <Upload size={20} className="text-muted-foreground" />
              <p className="text-[13px] font-semibold">{csvFileName ?? "Click to choose a CSV file"}</p>
              <p className="text-[12px] text-muted-foreground">
                Required columns: {(!yearRequired ? ["firstName", "lastName", "email"] : ["firstName", "lastName", "email", "graduationYear"]).join(", ")}. Optional: phone, studentId{questions.length > 0 ? `, and one column for each of your questions (${questions.map((q) => q.label).join(", ")})` : ""}.
              </p>
              <input
                type="file"
                accept=".csv,text/csv"
                className="hidden"
                onChange={(e) => { const f = e.target.files?.[0]; if (f) handleCsvFile(f); e.target.value = ""; }}
              />
            </label>

            {csvParsed && (
              <div className={cn("rounded-lg border px-3 py-2.5 text-[12.5px]", csvParsed.rows.length > 0 ? "border-success/40 bg-success/5" : "border-destructive/40 bg-destructive/5")}>
                {csvParsed.rows.length > 0 ? (
                  <p className="font-semibold text-success">{csvParsed.rows.length} member{csvParsed.rows.length === 1 ? "" : "s"} ready to upload</p>
                ) : (
                  <p className="font-semibold text-destructive">No valid rows found</p>
                )}
                {csvParsed.errors.length > 0 && (
                  <ul className="mt-1.5 space-y-0.5 text-muted-foreground">
                    {csvParsed.errors.slice(0, 5).map((e, i) => <li key={i}>&bull; {e}</li>)}
                    {csvParsed.errors.length > 5 && <li>&bull; …and {csvParsed.errors.length - 5} more</li>}
                  </ul>
                )}
              </div>
            )}
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => { setShowImport(false); setCsvFileName(null); setCsvParsed(null); }}>Cancel</Button>
            <Button
              disabled={!csvParsed || csvParsed.rows.length === 0 || importMut.isPending}
              onClick={() => csvParsed && importMut.mutate(csvParsed.rows)}
            >
              {importMut.isPending
                ? <><Loader2 size={14} className="animate-spin" />Uploading…</>
                : csvParsed?.rows.length ? `Upload ${csvParsed.rows.length} member${csvParsed.rows.length === 1 ? "" : "s"}` : "Upload members"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* Add Member Dialog */}
      <Dialog open={showAddMember} onOpenChange={setShowAddMember}>
        <DialogContent className="max-w-lg">
          <DialogHeader>
            <DialogTitle>Add Member</DialogTitle>
            <DialogDescription>
              Adds the member directly with an active status; they&apos;ll use &quot;Forgot password&quot; to set their own password on first login.
            </DialogDescription>
          </DialogHeader>
          <div className="space-y-3">
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label>First name</Label>
                <Input value={addMemberForm.firstName} onChange={(e) => setAddMemberForm((f) => ({ ...f, firstName: e.target.value }))} />
              </div>
              <div className="space-y-1.5">
                <Label>Last name</Label>
                <Input value={addMemberForm.lastName} onChange={(e) => setAddMemberForm((f) => ({ ...f, lastName: e.target.value }))} />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label>Email</Label>
              <Input type="email" value={addMemberForm.email} onChange={(e) => setAddMemberForm((f) => ({ ...f, email: e.target.value }))} />
            </div>
            <div className="space-y-1.5">
              <Label>Mobile number</Label>
              <PhoneInput value={addMemberForm.phone} onChange={(val) => setAddMemberForm((f) => ({ ...f, phone: val }))} />
            </div>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              {!isCommunity && (
                <div className="space-y-1.5">
                  <Label>Graduation year{!yearRequired && <span className="font-normal text-muted-foreground"> (optional)</span>}</Label>
                  <Input type="number" placeholder="2024" value={addMemberForm.graduationYear} onChange={(e) => setAddMemberForm((f) => ({ ...f, graduationYear: e.target.value }))} />
                </div>
              )}
              <div className="space-y-1.5">
                <Label>Member or student ID <span className="font-normal text-muted-foreground">(optional)</span></Label>
                <Input value={addMemberForm.studentId} onChange={(e) => setAddMemberForm((f) => ({ ...f, studentId: e.target.value }))} />
              </div>
            </div>
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setShowAddMember(false)}>Cancel</Button>
            <Button
              disabled={
                addMemberMut.isPending ||
                !addMemberForm.firstName.trim() ||
                !addMemberForm.lastName.trim() ||
                !addMemberForm.email.trim() ||
                (yearRequired && !addMemberForm.graduationYear) ||
                !addMemberForm.phone.trim()
              }
              onClick={() =>
                addMemberMut.mutate({
                  firstName: addMemberForm.firstName.trim(),
                  lastName: addMemberForm.lastName.trim(),
                  email: addMemberForm.email.trim(),
                  graduationYear: addMemberForm.graduationYear ? Number(addMemberForm.graduationYear) : undefined,
                  phone: addMemberForm.phone.trim(),
                  studentId: addMemberForm.studentId.trim() || undefined,
                })
              }
            >
              {addMemberMut.isPending ? <><Loader2 size={14} className="animate-spin" />Adding...</> : "Add member"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
