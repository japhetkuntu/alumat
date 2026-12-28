"use client";

import { CARD_GRID } from "@alumni/ui";
import { ReadMore } from "@alumni/ui";
import { shareMessages } from "@alumni/ui";
import { richTextToPlain } from "@alumni/ui";
import { RichTextEditor } from "@alumni/ui";
import { LoadError } from "@alumni/ui";
import { ZoomableImage } from "@alumni/ui";
import { useEffect, useState } from "react";
import { useSearchParams } from "next/navigation";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Plus, Calendar, MapPin, Users, Pencil, Ticket, Bell, Copy, X } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import Link from "next/link";
import { Badge } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { FormSheet, FormSection, CheckOption, DropdownMenu, DropdownMenuTrigger, DropdownMenuContent, DropdownMenuItem, MoreHorizontal } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { formatDate, formatCurrency, formatCurrencyFit, cn } from "@alumni/ui";
import { getEvents, createEvent, updateEvent, cancelEvent, deleteEvent, getCommunities, getEventTicketing, setEventRegistrationClosed } from "@/lib/institution-api";
import { ImageUpload } from "@alumni/ui";
import { MultiImageUpload } from "@alumni/ui";
import { YouTubePreview } from "@alumni/ui";
import { AudienceScopePicker, inferAudienceMode, type AudienceMode } from "@alumni/ui";
import { useInstitutionNavTheme } from "@/components/institution/institution-layout";
import { PublicOption } from "@/components/institution/public-option";
import { handleApiError } from "@/lib/api-client";
import { toast } from "sonner";
import { useAuth } from "@/hooks/use-auth";
import { CardSkeleton } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import type { AlumniEvent, EventPriceOption, EventStatus } from "@/types";
import { MemberShareButton } from "@/components/institution/member-share-button";

function isPastEvent(e: { startDate: string; endDate?: string | null }): boolean {
  return new Date(e.endDate ?? e.startDate).getTime() < Date.now();
}

const statusVariant: Record<EventStatus, "success" | "secondary" | "info" | "warning" | "destructive"> = {
  Upcoming: "info", Ongoing: "success", Completed: "secondary", Cancelled: "destructive",
};

const statusOptions = ["Upcoming", "Ongoing", "Completed", "Cancelled"];

interface FormState {
  title: string;
  description: string;
  startDate: string;
  endDate: string;
  venue: string;
  capacity: string;
  isTicketed: boolean;
  /** The ways to RSVP and their prices (one row for a single price). */
  priceRows: PriceRow[];
  /** Tickets already bought. Above zero the event stays a paid one and a bought price can't be removed. */
  paidTicketCount: number;
  googleLocationUrl: string;
  status: string;
  audienceMode: AudienceMode;
  isPublic: boolean;
  yearGroups: number[];
  bannerImage: File | null;
  existingBannerUrl: string;
  images: File[];
  existingImageUrls: string[];
  youtubeVideoUrls: string;
  communityId: string;
}

/** One RSVP price being edited. `id` is set for a price that is already saved. */
interface PriceRow { key: string; id?: string; name: string; description: string; price: string; isActive: boolean; sold: number }
let priceKey = 0;
const newPriceRow = (over: Partial<PriceRow> = {}): PriceRow => ({ key: `p${++priceKey}`, name: "", description: "", price: "", isActive: true, sold: 0, ...over });
const rowsFromEvent = (opts?: EventPriceOption[]): PriceRow[] =>
  opts && opts.length > 0
    ? opts.map((o) => newPriceRow({ id: o.id, name: o.name, description: o.description ?? "", price: String(o.price), isActive: o.isActive, sold: o.soldCount ?? 0 }))
    : [newPriceRow()];
/** What is sent: the rows as JSON. A single unnamed price is simply called "RSVP". */
function priceOptionsJson(rows: PriceRow[]): string {
  return JSON.stringify(rows.map((r) => ({
    id: r.id, name: r.name.trim() || (rows.length === 1 ? "RSVP" : ""), description: r.description.trim() || undefined,
    price: r.price === "" ? undefined : Number(r.price), isActive: r.isActive,
  })));
}

const emptyForm: FormState = {
  title: "", description: "", startDate: "", endDate: "", venue: "", capacity: "",
  isTicketed: false, priceRows: [newPriceRow()], paidTicketCount: 0,
  googleLocationUrl: "", status: "Upcoming",
  audienceMode: "everyone", isPublic: false, yearGroups: [],
  bannerImage: null, existingBannerUrl: "", images: [], existingImageUrls: [], youtubeVideoUrls: "",
  communityId: "",
};

function commaToArray(s: string): string[] | undefined {
  const arr = s.split(",").map(x => x.trim()).filter(Boolean);
  return arr.length > 0 ? arr : undefined;
}

function arrayToComma(arr?: string[]): string {
  return arr?.join(", ") ?? "";
}

/** Starting points for a new event: what an admin would otherwise type from scratch. Each only fills the words; the date, venue and price stay theirs to set. */
const EVENT_STARTERS: { key: string; label: string; title: string; venue?: string; description: string }[] = [
  { key: "reunion", label: "Reunion dinner", title: "Annual reunion dinner",
    description: "<p>Come and see the people you shared these years with. An evening of food, music and old stories, with a short programme and time to catch up.</p><p><strong>Who should come:</strong> everyone, and bring a classmate who has not been in touch for a while.</p><p><strong>What to wear:</strong> smart casual.</p>" },
  { key: "meeting", label: "Chapter meeting", title: "Monthly chapter meeting",
    description: "<p>Our regular meeting: updates from the leaders, what is coming up, and time to hear from members.</p><p><strong>Agenda:</strong> welcome, updates, open floor, close. It usually takes about an hour.</p>" },
  { key: "career", label: "Career evening", title: "Career evening: meet members in the field",
    description: "<p>Members share how they got where they are, then there is time to ask questions and meet people one on one. Newer members are especially welcome.</p><p>Bring a short introduction about yourself and what you are looking for.</p>" },
  { key: "webinar", label: "Online session", title: "Online session", venue: "Online",
    description: "<p>Join us online. We will share the link with everyone who RSVPs, and you can ask questions in the chat.</p><p><strong>Before you join:</strong> a quiet spot and a good connection help.</p>" },
  { key: "fundraiser", label: "Fundraising event", title: "Fundraising gala",
    description: "<p>An evening to raise money for a cause our community cares about. Every contribution goes to the project, and we will share the total and what it achieved afterwards.</p>" },
];

function EventForm({ id, init, onSave, showStatus, isSuperAdmin }: {
  id: string;
  init: FormState; onSave: (f: FormState) => void;
    showStatus: boolean;  isSuperAdmin: boolean;
}) {
  const [form, setForm] = useState(init);
  const f = <K extends keyof FormState>(k: K, v: FormState[K]) => setForm(prev => ({ ...prev, [k]: v }));
  const { data: communities = [] } = useQuery({ queryKey: ["communities"], queryFn: getCommunities });
  const { data: navTheme } = useInstitutionNavTheme();
  const isCommunity = navTheme?.organizationType === "Community";
  const { data: ticketing } = useQuery({ queryKey: ["event-ticketing"], queryFn: getEventTicketing });
  // Once tickets have sold the event stays a paid one (so no on/off choice), but its price can still change.
  const sold = form.paidTicketCount;
  const canCharge = !!ticketing?.paidEventsEnabled && !!ticketing?.payoutReady;
  return (
    <form id={id} className="space-y-5" onSubmit={(e) => { e.preventDefault(); onSave(form); }}>
          <FormSection title="The event">
            <div className="space-y-2"><Label>Event title</Label>
              <Input placeholder="e.g. Annual Gathering 2027" value={form.title} onChange={(e) => f("title", e.target.value)} required /></div>
            <div className="space-y-2"><Label>Description</Label>
              <RichTextEditor variant="compact" placeholder="What the event is, who should come, and what to bring." minHeight={140} value={form.description} onChange={(v) => f("description", v)} /></div>
          </FormSection>

          <FormSection title="When and where" hint="Members see the date, time and venue on the event and in their calendar.">
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <div className="space-y-2"><Label>Starts</Label>
                <Input type="datetime-local" value={form.startDate} onChange={(e) => f("startDate", e.target.value)} required /></div>
              <div className="space-y-2"><Label>Ends <span className="font-normal text-muted-foreground">(optional)</span></Label>
                <Input type="datetime-local" value={form.endDate} onChange={(e) => f("endDate", e.target.value)} /></div>
            </div>
            <div className="space-y-2"><Label>Venue</Label>
              <Input placeholder="e.g. Main Hall, Community Centre, or Online" value={form.venue} onChange={(e) => f("venue", e.target.value)} required /></div>
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <div className="space-y-2"><Label>Map or meeting link <span className="font-normal text-muted-foreground">(optional)</span></Label>
                <Input type="url" placeholder="Google Maps, Zoom, Meet, Teams…" value={form.googleLocationUrl} onChange={(e) => f("googleLocationUrl", e.target.value)} />
                <p className="text-[12.5px] text-muted-foreground">Members get a button beside the venue that opens it. Leave it empty and they get no button.</p></div>
              <div className="space-y-2"><Label>Capacity <span className="font-normal text-muted-foreground">(optional)</span></Label>
                <Input type="number" min={1} placeholder="No limit" value={form.capacity} onChange={(e) => f("capacity", e.target.value)} /></div>
            </div>
          </FormSection>

          <FormSection
            title="Paid RSVP"
            hint={form.isTicketed ? "Members pay when they RSVP." : "RSVPs are free unless you charge for them."}
          >
            {canCharge || form.isTicketed ? (
              <>
                {/* Before any sale it is a free choice; after, the event stays a paid one. */}
                {sold === 0 && (
                  <CheckOption
                    id="event-ticketed"
                    checked={form.isTicketed}
                    onChange={(v) => f("isTicketed", v)}
                    label="Charge to RSVP"
                    hint="Members pay online when they RSVP, instead of RSVPing for free."
                  />
                )}
                {form.isTicketed && (
                  <div className="space-y-4">
                    <PriceOptionsEditor rows={form.priceRows} onChange={(rows) => f("priceRows", rows)} sold={sold} />
                    <div className="space-y-1.5 border border-border bg-muted/40 p-3 text-[13px] leading-relaxed">
                      <p className="font-semibold text-foreground">Good to know</p>
                      <ul className="list-disc space-y-1 pl-4 text-muted-foreground">
                        <li><span className="text-foreground">Paid RSVPs are final.</span> Attendees can&apos;t cancel and nobody is refunded. A paid event can&apos;t be cancelled either, so no money ever has to go back.</li>
                        <li>You can change a price whenever you like, or add another. People who already paid keep what they paid, and new RSVPs pay the new price.</li>
                        <li>A paid event can&apos;t be deleted once someone has paid to RSVP, or made free. You can still change its date, venue and details, and attendees are told.</li>
                        <li>You receive the full RSVP price in your payout account, whichever price they pick.</li>
                      </ul>
                    </div>
                  </div>
                )}
              </>
            ) : (
              <p className="border border-border bg-muted/40 p-3 text-[13px] leading-relaxed text-muted-foreground">
                {ticketing && !ticketing.paidEventsEnabled
                  ? "Charging to RSVP isn't turned on for your community yet. Contact AlumUnion support to turn it on."
                  : ticketing && !ticketing.payoutReady
                    ? "Charging to RSVP is turned on, but your payout account isn't set up yet, so the money has nowhere to go. Contact AlumUnion support to set it up, then you can create paid events."
                    : "Checking whether you can charge to RSVP…"}
              </p>
            )}
          </FormSection>

          <FormSection title="Who it is for">
            <AudienceScopePicker
              mode={form.audienceMode}
              onModeChange={(mode) => f("audienceMode", mode)}
              communityId={form.communityId}
              onCommunityChange={(v) => f("communityId", v)}
              communities={communities}
              yearGroups={form.yearGroups}
              onYearGroupsChange={(years) => setForm((prev) => ({ ...prev, yearGroups: years }))}
              supportsCommunity
              hideYearGroups={isCommunity}
              restricted={!isSuperAdmin ? { reason: "Regular admins cannot choose an audience. This event will be restricted to your assigned year group or community." } : undefined}
            />
            <PublicOption id="event-public" checked={form.isPublic} onChange={(v) => f("isPublic", v)} forEveryone={isSuperAdmin && form.audienceMode === "everyone"} noun="event" />
            {showStatus && (
              <div className="space-y-2 sm:max-w-[calc(50%-0.5rem)]"><Label>Status</Label>
                <FormSelect className="w-full" value={form.status} onValueChange={(v) => f("status", v)}
                  options={statusOptions.filter(s => !(form.isTicketed && s === "Cancelled")).map(s => ({ value: s, label: s }))} /></div>
            )}
          </FormSection>

          <FormSection title="Photos and video" hint="All optional. A banner appears at the top of the event.">
            <div className="space-y-2"><Label>Banner image</Label>
              <ImageUpload file={form.bannerImage} existingUrl={form.existingBannerUrl} onChange={(file) => setForm(prev => ({ ...prev, bannerImage: file }))} onClearExisting={() => setForm(prev => ({ ...prev, existingBannerUrl: "" }))} label="Upload banner image" /></div>
            <div className="space-y-2"><Label>Event photos</Label>
              <MultiImageUpload files={form.images} existingUrls={form.existingImageUrls}
                onAddFile={(file) => setForm(prev => ({ ...prev, images: [...prev.images, file] }))}
                onRemoveFile={(i) => setForm(prev => ({ ...prev, images: prev.images.filter((_, idx) => idx !== i) }))}
                onRemoveExisting={(i) => setForm(prev => ({ ...prev, existingImageUrls: prev.existingImageUrls.filter((_, idx) => idx !== i) }))}
                label="Add photo" /></div>
            <div className="space-y-2"><Label>YouTube links</Label>
              <Input placeholder="https://youtube.com/… (separate several with commas)" value={form.youtubeVideoUrls} onChange={(e) => f("youtubeVideoUrls", e.target.value)} />
              {form.youtubeVideoUrls && (
                <div className="grid grid-cols-2 gap-2">
                  {form.youtubeVideoUrls.split(",").map((u, i) => u.trim() && <YouTubePreview key={i} url={u.trim()} />)}
                </div>
              )}
            </div>
          </FormSection>
          </form>
  );
}

/**
 * The prices an event is sold at. With one price it is just a price box, as before. "Offer a second price" turns it into a list where
 * each price has a name (for example "Attendance only" and "With certificate"). A price people have bought can't be deleted:
 * switch it off to stop selling it.
 */
const NAME_HINTS = ["e.g. Attendance only", "e.g. With certificate", "e.g. Student", "e.g. Group of five", "e.g. Sponsor", "e.g. VIP"];
const NOTE_HINTS = ["e.g. Entry to all sessions and lunch", "e.g. Everything above, plus a printed certificate", "e.g. Valid student ID needed", "e.g. Five places together", "e.g. Your name on the programme", "e.g. Reserved front table"];

function PriceOptionsEditor({ rows, onChange, sold }: { rows: PriceRow[]; onChange: (rows: PriceRow[]) => void; sold: number }) {
  const set = (key: string, patch: Partial<PriceRow>) => onChange(rows.map((r) => (r.key === key ? { ...r, ...patch } : r)));
  const several = rows.length > 1;
  const limit = 6;
  const soldNote = sold > 0 && (
    <p className="text-[12.5px] leading-relaxed text-muted-foreground">
      {sold} paid {sold === 1 ? "RSVP" : "RSVPs"} already. {sold === 1 ? "That person keeps" : "Those people keep"} what they paid; a new price applies to anyone who RSVPs from now on.
    </p>
  );

  if (!several) {
    const r = rows[0];
    return (
      <div className="space-y-3">
        <div className="space-y-2 sm:max-w-[calc(50%-0.5rem)]">
          <Label htmlFor={`po-price-${r.key}`}>RSVP price (GH₵)</Label>
          <Input id={`po-price-${r.key}`} type="number" min={1} step="0.01" placeholder="e.g. 150" value={r.price}
            onChange={(e) => set(r.key, { price: e.target.value })} required />
        </div>
        <button type="button" onClick={() => onChange([...rows, newPriceRow()])}
          className="inline-flex items-center gap-1.5 text-[13px] font-medium text-primary hover:underline">
          <Plus size={13} />Offer a second price, for example with a certificate
        </button>
        {soldNote}
      </div>
    );
  }

  return (
    <div className="space-y-3">
      <div>
        <Label>RSVP prices (GH₵)</Label>
        <p className="mt-1 text-[12.5px] leading-relaxed text-muted-foreground">Members pick one when they RSVP. Name each price so they know what they are paying for.</p>
      </div>
      <ul className="space-y-3">
        {rows.map((r, i) => (
          <li key={r.key} className={cn("space-y-3 border border-border p-3.5", !r.isActive && "bg-muted/40")}>
            <div className="flex items-center justify-between gap-2">
              <span className="text-[12px] font-semibold text-muted-foreground">Price {i + 1}</span>
              {r.sold > 0
                ? <span className="text-[12.5px] text-muted-foreground">{r.sold} bought. Switch it off to stop selling.</span>
                : <button type="button" onClick={() => onChange(rows.filter((x) => x.key !== r.key))}
                    className="inline-flex items-center gap-1 text-[12.5px] font-medium text-muted-foreground hover:text-destructive"><X size={12} />Remove</button>}
            </div>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-[1fr_9rem]">
              <div className="space-y-1.5">
                <Label htmlFor={`po-name-${r.key}`} className="text-[12.5px]">Name</Label>
                <Input id={`po-name-${r.key}`} maxLength={60} placeholder={NAME_HINTS[i % NAME_HINTS.length]} value={r.name}
                  onChange={(e) => set(r.key, { name: e.target.value })} required />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor={`po-price-${r.key}`} className="text-[12.5px]">Price</Label>
                <Input id={`po-price-${r.key}`} type="number" min={1} step="0.01" placeholder="e.g. 150" value={r.price}
                  onChange={(e) => set(r.key, { price: e.target.value })} required />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label htmlFor={`po-note-${r.key}`} className="text-[12.5px]">What it includes <span className="font-normal text-muted-foreground">(optional)</span></Label>
              <Input id={`po-note-${r.key}`} maxLength={200} placeholder={NOTE_HINTS[i % NOTE_HINTS.length]} value={r.description}
                onChange={(e) => set(r.key, { description: e.target.value })} />
            </div>
            {r.id && (
              <label className="inline-flex cursor-pointer items-center gap-2 text-[13px]">
                <input type="checkbox" checked={r.isActive} onChange={(e) => set(r.key, { isActive: e.target.checked })} />
                On sale
                {!r.isActive && <span className="text-muted-foreground">· not offered to new members</span>}
              </label>
            )}
          </li>
        ))}
      </ul>
      {rows.length < limit && (
        <Button type="button" size="sm" variant="outline" onClick={() => onChange([...rows, newPriceRow()])}><Plus size={13} />Add another price</Button>
      )}
      {soldNote}
    </div>
  );
}

function toFormState(e: AlumniEvent): FormState {
  return {
    title: e.title, description: e.description ?? "", venue: e.venue,
    startDate: e.startDate ? e.startDate.slice(0, 16) : "",
    endDate: e.endDate ? e.endDate.slice(0, 16) : "",
    capacity: e.capacity != null ? String(e.capacity) : "",
    isTicketed: e.isTicketed,
    priceRows: rowsFromEvent(e.priceOptions),
    paidTicketCount: e.paidTicketCount ?? 0,
    googleLocationUrl: e.googleLocationUrl ?? "",
    status: e.status,
    audienceMode: inferAudienceMode(e.communityId, e.yearGroups),
    isPublic: !!e.isPublic,
    yearGroups: e.yearGroups ?? [],
    bannerImage: null,
    existingBannerUrl: e.bannerImageUrl ?? "",
    images: [], existingImageUrls: e.imageUrls ?? [],
    youtubeVideoUrls: arrayToComma(e.youtubeVideoUrls),
    communityId: e.communityId ?? "",
  };
}

export default function AdminEventsPage() {
  const { user } = useAuth();
  const isSuperAdmin = user?.role === "SuperAdmin";

  const focusId = useSearchParams().get("focus");
  const [showCreate, setShowCreate] = useState(false);
  const [copyFrom, setCopyFrom] = useState<AlumniEvent | null>(null);
  const [starter, setStarter] = useState<string | null>(null);
  const [editEvent, setEditEvent] = useState<AlumniEvent | null>(null);
  const [cancelTarget, setCancelTarget] = useState<AlumniEvent | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<AlumniEvent | null>(null);
  const [page, setPage] = useState(1);
  const pageSize = 12;
  const qc = useQueryClient();

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["admin-events", page],
    queryFn: () => getEvents(page, pageSize),
    placeholderData: (prev) => prev,
  });

  const createMut = useMutation({
    mutationFn: ({ f, copyOf }: { f: FormState; copyOf?: AlumniEvent }) => createEvent({
      communityId: isSuperAdmin && f.audienceMode === "community" ? f.communityId || undefined : undefined,
      title: f.title, description: f.description || undefined,
      startDate: f.startDate, endDate: f.endDate || undefined, venue: f.venue,
      capacity: f.capacity ? Number(f.capacity) : undefined,
      isTicketed: f.isTicketed,
      priceOptionsJson: f.isTicketed ? priceOptionsJson(f.priceRows) : undefined,
      googleLocationUrl: f.googleLocationUrl || undefined,
      yearGroups: isSuperAdmin && f.audienceMode === "yearGroups" ? f.yearGroups : undefined,
      isPublic: isSuperAdmin && f.audienceMode === "everyone" ? f.isPublic : false,
      bannerImage: f.bannerImage || undefined,
      images: f.images.length > 0 ? f.images : undefined,
      youtubeVideoUrls: commaToArray(f.youtubeVideoUrls),
      // A copy reuses the original's photos that were left in the form.
      ...(copyOf ? { copyFromEventId: copyOf.id, keepBanner: !f.bannerImage && !!f.existingBannerUrl, keepImageUrls: f.existingImageUrls } : {}),
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-events"] }); setShowCreate(false); setCopyFrom(null); toast.success(copyFrom ? "Event duplicated" : "Event created"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const updateMut = useMutation({
    mutationFn: ({ id, f }: { id: string; f: FormState }) => updateEvent(id, {
      communityId: isSuperAdmin && f.audienceMode === "community" ? f.communityId || undefined : undefined,
      title: f.title, description: f.description || undefined,
      startDate: f.startDate, endDate: f.endDate || undefined, venue: f.venue,
      capacity: f.capacity ? Number(f.capacity) : undefined,
      status: f.status,
      isTicketed: f.isTicketed,
      priceOptionsJson: f.isTicketed ? priceOptionsJson(f.priceRows) : undefined,
      googleLocationUrl: f.googleLocationUrl || undefined,
      yearGroups: isSuperAdmin && f.audienceMode === "yearGroups" ? f.yearGroups : undefined,
      isPublic: isSuperAdmin && f.audienceMode === "everyone" ? f.isPublic : false,
      bannerImage: f.bannerImage || undefined,
      images: f.images.length > 0 ? f.images : undefined,
      existingImageUrls: f.existingImageUrls.length > 0 ? f.existingImageUrls : undefined,
      youtubeVideoUrls: commaToArray(f.youtubeVideoUrls),
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-events"] }); setEditEvent(null); toast.success("Event updated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const cancelMut = useMutation({
    mutationFn: (id: string) => cancelEvent(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-events"] }); setCancelTarget(null); toast.success("Event cancelled"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const registrationMut = useMutation({
    mutationFn: ({ e, closed }: { e: AlumniEvent; closed: boolean }) => setEventRegistrationClosed(e.id, closed),
    onSuccess: (_d, { e, closed }) => {
      qc.invalidateQueries({ queryKey: ["admin-events"] });
      toast.success(closed
        ? "RSVPs closed. People already going keep their place."
        : "RSVPs reopened.");
    },
    onError: (err) => toast.error(handleApiError(err)),
  });

  const deleteMut = useMutation({
    mutationFn: (id: string) => deleteEvent(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-events"] }); setDeleteTarget(null); toast.success("Event deleted"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const events = data?.results ?? [];

  // A link from the checklist or a recommendation names one event: bring it into view.
  useEffect(() => {
    if (focusId) document.getElementById(`event-${focusId}`)?.scrollIntoView({ block: "center", behavior: "smooth" });
  }, [focusId, data]);
  const totalPages = data?.totalPages ?? 1;

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-5">
      <div className="flex items-end justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Events</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">Publish events and track RSVPs and capacity.</p>
        </div>
        <Button onClick={() => setShowCreate(true)}><Plus size={14} />Create event</Button>
      </div>

      <FormSheet
        open={showCreate || editEvent !== null || copyFrom !== null}
        onClose={() => { setShowCreate(false); setEditEvent(null); setCopyFrom(null); setStarter(null); }}
        title={editEvent ? "Edit event" : copyFrom ? "Duplicate event" : "Create event"}
        description={editEvent ? editEvent.title : copyFrom ? `A new event started from "${copyFrom.title}"` : "Members RSVP from their portal, paying if you charge, and you see who is coming."}
        formId="event-form"
        submitLabel={editEvent ? "Save changes" : copyFrom ? "Create the copy" : "Create event"}
        saving={createMut.isPending || updateMut.isPending}
        size="lg"
      >
        {editEvent ? (
          <>
          {(isPastEvent(editEvent) || editEvent.status === "Completed" || editEvent.status === "Cancelled") && (
            <p className="mb-5 border border-border bg-muted/30 px-3.5 py-3 text-[13px] leading-relaxed text-muted-foreground">
              {editEvent.status === "Cancelled"
                ? "This event was cancelled. You can still fix its details or photos; people are not told again."
                : "This event is over. You can still add a recap, photos or fix details; people who went are not notified about edits."}
              {" "}Moving it to a future date does notify the people going.
            </p>
          )}
          <EventForm
            key={editEvent.id}
            id="event-form"
            init={toFormState(editEvent)}
            showStatus
            isSuperAdmin={isSuperAdmin}
            onSave={(f) => updateMut.mutate({ id: editEvent.id, f })}
          />
          </>
        ) : copyFrom ? (
          <>
            <p className="mb-5 border border-border bg-muted/30 px-3.5 py-3 text-[13px] leading-relaxed text-muted-foreground">
              Everything is copied except the date: choose when this one happens. People who RSVPed, payments and updates stay with the original.
            </p>
            <EventForm
              key={`copy-${copyFrom.id}`}
              id="event-form"
              init={{ ...toFormState(copyFrom), startDate: "", endDate: "", status: "Upcoming", paidTicketCount: 0, priceRows: toFormState(copyFrom).priceRows.map((r) => ({ ...r, id: undefined, sold: 0, isActive: true })) }}
              showStatus={false}
              isSuperAdmin={isSuperAdmin}
              onSave={(f) => createMut.mutate({ f, copyOf: copyFrom })}
            />
          </>
        ) : showCreate ? (
          <>
            <div className="mb-5 space-y-2" role="group" aria-label="Start from a template">
              <p className="text-[12.5px] font-semibold text-muted-foreground">Start from</p>
              <div className="flex flex-wrap gap-2">
                {EVENT_STARTERS.map((t) => (
                  <button
                    key={t.key}
                    type="button"
                    aria-pressed={starter === t.key}
                    onClick={() => setStarter(starter === t.key ? null : t.key)}
                    className={`border px-3 py-1.5 text-[12.5px] font-medium transition-colors ${starter === t.key ? "border-primary bg-primary text-primary-foreground" : "border-border text-muted-foreground hover:border-primary hover:text-foreground"}`}
                  >
                    {t.label}
                  </button>
                ))}
              </div>
            </div>
            <EventForm
              key={`new-${starter ?? "blank"}`}
              id="event-form"
              init={(() => { const t = EVENT_STARTERS.find((x) => x.key === starter); return t ? { ...emptyForm, title: t.title, description: t.description, venue: t.venue ?? "" } : emptyForm; })()}
              showStatus={false}
              isSuperAdmin={isSuperAdmin}
              onSave={(f) => createMut.mutate({ f })}
            />
          </>
        ) : null}
      </FormSheet>

      {isError || (!isLoading && !data) ? (
        <LoadError onRetry={() => refetch()} />
      ) : isLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">{Array.from({ length: 4 }).map((_, i) => <CardSkeleton key={i} />)}</div>
      ) : events.length === 0 ? (
        <EmptyState icon={<Calendar size={40} />} title="Events give members a reason to show up" description="Post a dinner, meeting or meetup with the date and venue. Members RSVP from their portal and you can see who is coming." action={<Button size="sm" onClick={() => setShowCreate(true)}><Plus size={14} />Create event</Button>} />
      ) : (
        <div className={`grid grid-cols-1 md:grid-cols-2 gap-4 ${CARD_GRID}`}>
          {events.map((e) => (
            <Card key={e.id} id={`event-${e.id}`} className={cn("stagger-item flex h-full flex-col transition-colors hover:border-primary/40 overflow-hidden scroll-mt-24", isPastEvent(e) && "opacity-70", e.id === focusId && "ring-2 ring-primary")}>
              {e.bannerImageUrl ? (
                <ZoomableImage src={e.bannerImageUrl} alt={e.title} wrapperClassName="h-36 shrink-0" className="w-full h-full object-cover" />
              ) : (
                <div className="flex h-36 shrink-0 items-center justify-center bg-muted/40"><Calendar size={28} className="text-muted-foreground" /></div>
              )}
              <CardContent className="flex flex-1 flex-col p-5">
                <div className="flex flex-wrap items-start justify-between mb-3 gap-2">
                  <div className="flex items-center gap-1.5">
                    <Badge variant={statusVariant[e.status]}>{e.status}</Badge>
                    {isPastEvent(e) && <Badge variant="secondary">Past</Badge>}
                    {e.registrationClosed && e.status !== "Cancelled" && e.status !== "Completed" && <Badge variant="warning">RSVPs closed</Badge>}
                  </div>
                  {e.isTicketed && e.ticketPrice && (
                    <span className="inline-flex items-center gap-1.5 text-sm font-semibold text-success"><Ticket size={13} />{(e.priceOptions ?? []).filter((o) => o.isActive).length > 1 ? "From " : ""}{formatCurrency(e.ticketPrice)}</span>
                  )}
                  <div className="flex items-center gap-2">
                    {e.yearGroups && e.yearGroups.length > 0 ? (
                      <Badge variant="secondary" className="text-[12px] font-bold">
                        {e.yearGroups.length === 1
                          ? `Cohort ${e.yearGroups[0]}`
                          : `Cohorts ${e.yearGroups.slice(0, 2).join(", ")}${e.yearGroups.length > 2 ? "…" : ""}`}
                      </Badge>
                    ) : (
                      <Badge variant="outline" className="text-[12px] font-bold">
                        All years
                      </Badge>
                    )}
                  </div>
                </div>
                <h3 className="font-semibold mb-2 line-clamp-2">{e.title}</h3>
                {e.description && <div className="mb-3"><ReadMore lines={2} className="text-sm text-muted-foreground">{richTextToPlain(e.description)}</ReadMore></div>}
                <div className="space-y-1.5 text-xs text-muted-foreground">
                  <div className="flex items-center gap-1.5"><Calendar size={11} />{formatDate(e.startDate)}</div>
                  <div className="flex items-center gap-1.5">
                    <MapPin size={11} className="shrink-0" />
                    {e.googleLocationUrl ? (
                      <a href={e.googleLocationUrl} target="_blank" rel="noopener noreferrer" className="line-clamp-1 text-blue-600 hover:underline">
                        {e.venue}
                      </a>
                    ) : (
                      <span className="line-clamp-1">{e.venue}</span>
                    )}
                  </div>
                  <div className="flex items-center gap-1.5">
                    <Users size={11} />{e.rsvpCount} {e.rsvpCount === 1 ? "RSVP" : "RSVPs"}{e.capacity && ` / ${e.capacity} capacity`}
                  </div>
                  {e.isTicketed && (
                    <div className="flex items-center gap-1.5">
                      <Ticket size={11} />{formatCurrencyFit(e.ticketAmountCollected ?? 0)} collected
                    </div>
                  )}
                </div>
                <div className="mt-auto space-y-2 pt-4">
                  <div className="flex gap-2">
                    <Link href={`/events/${e.id}/rsvps`} className="flex-1">
                      <Button size="sm" variant="outline" className="w-full"><Users size={12} />View RSVPs</Button>
                    </Link>
                    <Link href={`/events/${e.id}/updates`} className="flex-1">
                      <Button size="sm" variant="outline" className="w-full"><Bell size={12} />Updates</Button>
                    </Link>
                    <DropdownMenu>
                      <DropdownMenuTrigger asChild>
                        <Button size="sm" variant="outline" aria-label={`More actions for ${e.title}`} className="px-3"><MoreHorizontal size={15} /></Button>
                      </DropdownMenuTrigger>
                      <DropdownMenuContent align="end" className="min-w-[170px]">
                        <DropdownMenuItem onSelect={() => setEditEvent(e)}><Pencil size={14} />Edit</DropdownMenuItem>
                        <DropdownMenuItem onSelect={() => setCopyFrom(e)}><Copy size={14} />Duplicate</DropdownMenuItem>
                        {e.status !== "Cancelled" && e.status !== "Completed" && (
                          <DropdownMenuItem onSelect={() => registrationMut.mutate({ e, closed: !e.registrationClosed })}>
                            {e.registrationClosed
                              ? "Reopen RSVPs"
                              : "Stop taking RSVPs"}
                          </DropdownMenuItem>
                        )}
                        {e.status !== "Cancelled" && e.status !== "Completed" && (e.isTicketed
                          ? <DropdownMenuItem disabled>Paid events can&apos;t be cancelled</DropdownMenuItem>
                          : <DropdownMenuItem destructive onSelect={() => setCancelTarget(e)}>Cancel event</DropdownMenuItem>)}
                        {(e.status === "Cancelled" || e.status === "Completed" || e.isTicketed) && (e.isTicketed && (e.paidTicketCount ?? 0) > 0
                          ? <DropdownMenuItem disabled>Can&apos;t delete: paid RSVPs</DropdownMenuItem>
                          : <DropdownMenuItem destructive onSelect={() => setDeleteTarget(e)}>Delete</DropdownMenuItem>)}
                      </DropdownMenuContent>
                    </DropdownMenu>
                  </div>
                  {e.status !== "Cancelled" && (
                    <MemberShareButton fill memberPath={`/events/${e.id}`} title={e.title} message={shareMessages.event({ title: e.title, startDate: e.startDate, venue: e.venue, description: e.description })} />
                  )}
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />

      <ConfirmModal
        open={!!cancelTarget}
        title="Cancel Event"
        message={`Cancel "${cancelTarget?.title}"? This cannot be undone.`}
        confirmLabel="Cancel Event"
        variant="destructive"
        isLoading={cancelMut.isPending}
        onConfirm={() => cancelTarget && cancelMut.mutate(cancelTarget.id)}
        onCancel={() => setCancelTarget(null)}
      />
      <ConfirmModal
        open={!!deleteTarget}
        title="Delete Event"
        message={`Permanently delete "${deleteTarget?.title}"?`}
        confirmLabel="Delete"
        variant="destructive"
        isLoading={deleteMut.isPending}
        onConfirm={() => deleteTarget && deleteMut.mutate(deleteTarget.id)}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
}
