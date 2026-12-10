"use client";

import { Fragment, useRef, useState } from "react";
import { getMembers } from "@/lib/institution-api";
import type { Member } from "@/types";
import { BLOCKS, STOCK, checkBeforePublish, photoPosition, sized, type PhotoFit, type SectionType, type SiteDocument } from "@alumni/site";
import { Button, Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, Check as CheckIcon, AlertTriangle, Info, Loader2, cn } from "@alumni/ui";
import { inputCls } from "./fields";
import { SECTION_GROUPS, SectionSketch } from "./section-sketches";

// ── Pick a photo ──────────────────────────────────────────────────────────────────────────────────

const STARTERS = Array.from(new Set([STOCK.hero, STOCK.graduate, STOCK.toss, STOCK.campus, STOCK.library, ...STOCK.steps, ...STOCK.cards, ...STOCK.gallery]));

export function PhotoDialog({ open, current, onClose, onPick, onUpload, onRemove }: { open: boolean; current?: string; onClose: () => void; onPick: (url: string) => void; onUpload: () => void; onRemove: () => void }) {
  const [address, setAddress] = useState("");
  const ok = /^https:\/\/\S+$/i.test(address.trim());
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <DialogContent className="max-w-xl">
        <DialogHeader><DialogTitle>{current ? "Replace this photo" : "Add a photo"}</DialogTitle><DialogDescription>Upload your own, or start from one of ours. You can change it any time.</DialogDescription></DialogHeader>
        <div className="space-y-4">
          <div className="flex flex-wrap items-center gap-2">
            <Button onClick={onUpload}>Upload a photo</Button>
            {current && <Button variant="ghost" onClick={onRemove}>Remove this photo</Button>}
          </div>
          <div>
            <div className="mb-1.5 text-[12px] font-semibold text-muted-foreground">Starter photos</div>
            <div className="grid max-h-56 grid-cols-4 gap-1.5 overflow-auto sm:grid-cols-5">
              {STARTERS.map((u) => (
                <button key={u} type="button" onClick={() => onPick(u)} aria-label="Use this photo" className={cn("aspect-[4/3] overflow-hidden border border-border hover:border-primary", current === u && "ring-2 ring-primary")}>
                  <img src={sized(u, 240)} alt="" loading="lazy" className="h-full w-full object-cover" />
                </button>
              ))}
            </div>
          </div>
          <div>
            <div className="mb-1.5 text-[12px] font-semibold text-muted-foreground">Or use a photo from a web address</div>
            <div className="flex gap-2">
              <input className={inputCls} placeholder="https://…" value={address} onChange={(e) => setAddress(e.target.value)} aria-label="Photo address" />
              <Button variant="secondary" size="sm" disabled={!ok} onClick={() => { onPick(address.trim()); setAddress(""); }}>Use</Button>
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}

// ── How a photo sits in its frame ─────────────────────────────────────────────────────────────────

const clamp = (n: number) => Math.min(100, Math.max(0, n));

/**
 * Fill the frame around a chosen point, or show the whole photo. Each change is applied to the page at once (the page is visible
 * around the dialog on wide screens), and the preview here uses the frame's real shape.
 */
export function PhotoFitDialog({ open, src, fit, frame, allowWhole, onChange, onClose }: { open: boolean; src?: string; fit?: PhotoFit; frame?: number; allowWhole: boolean; onChange: (fit: PhotoFit) => void; onClose: () => void }) {
  const whole = allowWhole && fit?.fit === "whole";
  const x = fit?.x ?? 50, y = fit?.y ?? 50;
  const area = useRef<HTMLDivElement>(null);
  const dragging = useRef(false);
  const url = sized(src, 900);
  const ratio = frame && Number.isFinite(frame) ? Math.min(3, Math.max(0.5, frame)) : 4 / 3;

  const pointAt = (e: React.PointerEvent) => {
    // The photo is drawn whole inside the area; measure against the drawn photo, not the area around it.
    const img = area.current?.querySelector("img");
    const box = img?.getBoundingClientRect();
    if (!box || !box.width || !box.height) return;
    onChange({ fit: "fill", x: clamp(((e.clientX - box.left) / box.width) * 100), y: clamp(((e.clientY - box.top) / box.height) * 100) });
  };
  const nudge = (e: React.KeyboardEvent) => {
    const step = e.shiftKey ? 10 : 2;
    const moves: Record<string, [number, number]> = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] };
    const m = moves[e.key];
    if (!m) return;
    e.preventDefault();
    onChange({ fit: "fill", x: clamp(x + m[0]), y: clamp(y + m[1]) });
  };

  const option = (value: "fill" | "whole", title: string, hint: string) => {
    const on = (value === "whole") === whole;
    return (
      <button type="button" role="radio" aria-checked={on} onClick={() => onChange({ fit: value, x, y })}
        className={cn("flex-1 border p-3 text-left transition-colors", on ? "border-foreground bg-muted/60" : "border-border hover:border-foreground/50")}>
        <span className="flex items-center gap-2 text-[13.5px] font-semibold">
          <span aria-hidden="true" className={cn("grid size-3.5 place-items-center rounded-full border", on ? "border-foreground" : "border-muted-foreground/60")}>{on && <span className="size-1.5 rounded-full bg-foreground" />}</span>
          {title}
        </span>
        <span className="mt-1 block text-[12px] leading-snug text-muted-foreground">{hint}</span>
      </button>
    );
  };

  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <DialogContent className="sm:max-w-[760px]">
        <DialogHeader>
          <DialogTitle>Adjust this photo</DialogTitle>
          <DialogDescription>{allowWhole ? "Choose how it sits in its frame. The page changes as you go." : "This photo sits behind the words, so it always fills the space. Pick the part that must stay in view."}</DialogDescription>
        </DialogHeader>
        {allowWhole && (
          <div role="radiogroup" aria-label="How the photo fits" className="flex flex-col gap-2 sm:flex-row">
            {option("fill", "Fill the frame", "Covers the whole space. Edges that do not fit are trimmed.")}
            {option("whole", "Show the whole photo", "Nothing is cut off. Best for posters, flyers, logos and group photos.")}
          </div>
        )}
        <div className="grid gap-5 sm:grid-cols-[minmax(0,1.25fr)_minmax(0,1fr)]">
          <div>
            <div className="mb-1.5 text-[12px] font-semibold text-muted-foreground">{whole ? "Your photo" : "Click the part that must stay in view"}</div>
            <div
              ref={area}
              className={cn("relative grid h-[260px] place-items-center border border-border bg-muted/40 sm:h-[300px]", !whole && "cursor-crosshair touch-none")}
              {...(!whole ? {
                role: "slider", tabIndex: 0, "aria-label": "Part of the photo to keep in view", "aria-valuetext": `${Math.round(x)}% across, ${Math.round(y)}% down`,
                onPointerDown: (e: React.PointerEvent<HTMLDivElement>) => { dragging.current = true; e.currentTarget.setPointerCapture(e.pointerId); pointAt(e); },
                onPointerMove: (e: React.PointerEvent<HTMLDivElement>) => { if (dragging.current) pointAt(e); },
                onPointerUp: () => { dragging.current = false; },
                onKeyDown: nudge,
              } : {})}
            >
              {url && (
                <span className="relative inline-block max-h-full max-w-full">
                  <img src={url} alt="" draggable={false} className="block max-h-[258px] max-w-full select-none object-contain sm:max-h-[298px]" />
                  {!whole && (
                    <span aria-hidden="true" className="pointer-events-none absolute size-7 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-white shadow-[0_0_0_1px_rgba(0,0,0,.45),0_1px_6px_rgba(0,0,0,.35)]" style={{ left: `${x}%`, top: `${y}%` }}>
                      <span className="absolute left-1/2 top-1/2 size-1.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-white" />
                    </span>
                  )}
                </span>
              )}
            </div>
            {!whole && <p className="mt-1.5 text-[12px] text-muted-foreground">Drag the circle, or use the arrow keys.</p>}
          </div>
          <div>
            <div className="mb-1.5 text-[12px] font-semibold text-muted-foreground">How it looks on the page</div>
            <div className="relative w-full overflow-hidden border border-border bg-muted" style={{ aspectRatio: String(ratio) }}>
              {url && whole && <img src={url} alt="" aria-hidden="true" className="absolute inset-0 h-full w-full scale-125 object-cover opacity-60 blur-2xl saturate-[1.15]" />}
              {url && <img src={url} alt="" className={cn("absolute inset-0 h-full w-full", whole ? "object-contain" : "object-cover")} style={{ objectPosition: whole ? undefined : photoPosition({ x, y }) ?? "50% 50%" }} />}
            </div>
            <p className="mt-1.5 text-[12px] leading-snug text-muted-foreground">On phones the frame can be a different shape. {whole ? "The whole photo still shows." : "The part you picked stays in view."}</p>
          </div>
        </div>
        <div className="flex items-center justify-between gap-2 pt-1">
          <Button variant="ghost" size="sm" onClick={() => onChange({ fit: "fill", x: 50, y: 50 })} disabled={!whole && x === 50 && y === 50}>Reset</Button>
          <Button onClick={onClose}>Done</Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}

// ── Add a section ─────────────────────────────────────────────────────────────────────────────────

export function AddSectionDialog({ open, disabled, doc, onClose, onAdd }: { open: boolean; disabled: string[]; doc: SiteDocument; onClose: () => void; onAdd: (t: SectionType) => void }) {
  const [q, setQ] = useState("");
  const query = q.trim().toLowerCase();
  const matches = (t: SectionType) => !query || `${BLOCKS[t].name} ${BLOCKS[t].description}`.toLowerCase().includes(query);
  // A section kind added to the site package later still shows up here, at the end, until it is given a group.
  const grouped = new Set(SECTION_GROUPS.flatMap((g) => g.types));
  const rest = (Object.keys(BLOCKS) as SectionType[]).filter((t) => !grouped.has(t));
  const groups = [...SECTION_GROUPS, ...(rest.length ? [{ title: "More", hint: "", types: rest }] : [])].map((g) => ({ ...g, types: g.types.filter(matches) })).filter((g) => g.types.length);
  const close = () => { setQ(""); onClose(); };
  const card = (type: SectionType) => {
    const b = BLOCKS[type];
    const off = !!b.platformFeature && disabled.includes(b.platformFeature);
    const hidden = !!b.feature && doc.features[b.feature] === false;
    return (
      <button key={type} type="button" disabled={off} onClick={() => { setQ(""); onAdd(type); }}
        className="group flex flex-col border border-border bg-background p-2 text-left transition-colors hover:border-foreground focus-visible:border-foreground focus-visible:outline-none disabled:cursor-not-allowed disabled:opacity-50">
        <SectionSketch type={type} />
        <span className="mt-2 flex items-center gap-1.5 text-[13.5px] font-semibold">{b.name}</span>
        <span className="mt-0.5 text-[12px] leading-snug text-muted-foreground">{off ? `${b.feature ?? b.name} is not available for your institution.` : hidden ? `${b.description} Switched off for the website right now, so visitors will not see it.` : b.description}</span>
      </button>
    );
  };
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) close(); }}>
      <DialogContent className="sm:max-w-[960px]">
        <DialogHeader><DialogTitle>Add a section</DialogTitle><DialogDescription>Pick one. You can change its layout, photos and words afterwards.</DialogDescription></DialogHeader>
        <input className={inputCls} type="search" autoFocus placeholder="Search, for example “photos” or “events”" aria-label="Search sections" value={q} onChange={(e) => setQ(e.target.value)} />
        <div className="max-h-[60vh] space-y-6 overflow-auto pr-1 pt-1">
          {groups.map((g) => (
            <section key={g.title} aria-labelledby={`grp-${g.title}`}>
              <div className="mb-2 flex items-baseline gap-2">
                <h3 id={`grp-${g.title}`} className="m-0 text-[13px] font-bold">{g.title}</h3>
                <span className="text-[12px] text-muted-foreground">{g.hint}</span>
              </div>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-4">{g.types.map(card)}</div>
            </section>
          ))}
          {!groups.length && <p className="m-0 py-8 text-center text-[13px] text-muted-foreground">No section matches “{q.trim()}”.</p>}
        </div>
      </DialogContent>
    </Dialog>
  );
}

// ── Publish ───────────────────────────────────────────────────────────────────────────────────────

export function PublishDialog({ open, doc, disabled, liveUrl, isLive, onClose, onPublish, onFix }: { open: boolean; doc: SiteDocument; disabled: string[]; liveUrl?: string | null; isLive: boolean; onClose: () => void; onPublish: () => Promise<void>; onFix: (sectionId: string) => void }) {
  const [phase, setPhase] = useState<"check" | "busy" | "done">("check");
  const [error, setError] = useState<string | null>(null);
  const checks = checkBeforePublish(doc, disabled);
  const bad = checks.filter((c) => !c.ok).length;
  const blocked = checks.some((c) => c.blocking && !c.ok);
  const close = () => { if (phase === "busy") return; setPhase("check"); setError(null); onClose(); };
  const go = async () => {
    setPhase("busy"); setError(null);
    try { await onPublish(); setPhase("done"); } catch (e) { setError(e instanceof Error ? e.message : "It could not be published. Please try again."); setPhase("check"); }
  };
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) close(); }}>
      <DialogContent className="max-w-lg">
        {phase === "done" ? (
          <div className="space-y-4 py-2 text-center">
            <div className="mx-auto grid h-14 w-14 place-items-center rounded-full bg-primary text-primary-foreground"><CheckIcon size={26} /></div>
            <DialogHeader className="items-center"><DialogTitle>Your website is live</DialogTitle><DialogDescription>Visitors see this version now. Every change is saved, and you can put an earlier version back.</DialogDescription></DialogHeader>
            {liveUrl && <a className="block truncate border border-border bg-muted/40 px-3 py-2 text-[13px] hover:bg-muted" href={liveUrl} target="_blank" rel="noopener noreferrer">{liveUrl.replace(/^https?:\/\//, "")}</a>}
            <div className="flex justify-center gap-2"><Button variant="secondary" onClick={close}>Done</Button>{liveUrl && <a href={liveUrl} target="_blank" rel="noopener noreferrer"><Button>See it as a visitor</Button></a>}</div>
          </div>
        ) : (
          <>
            <DialogHeader>
              <DialogTitle>{phase === "busy" ? "Publishing…" : bad ? "Almost ready" : isLive ? "Publish your changes" : "Ready to go live"}</DialogTitle>
              <DialogDescription>{blocked ? "Some words from the builder are still on the page. Replace or remove them, then publish." : bad ? `${bad} thing${bad === 1 ? "" : "s"} to look at. You can publish anyway, or fix ${bad === 1 ? "it" : "them"} first.` : "Everything looks good. Your changes go live in about a second."}</DialogDescription>
            </DialogHeader>
            <ul className="m-0 grid list-none gap-1.5 p-0">
              {checks.map((c, i) => (
                <li key={i} className={cn("flex items-start gap-2.5 border p-2.5 text-[13px]", c.ok ? (c.info ? "border-border bg-muted/40" : "border-primary/30 bg-primary/5") : "border-amber-300 bg-amber-50")}>
                  <span className="mt-0.5 shrink-0">{c.ok ? (c.info ? <Info size={15} /> : <CheckIcon size={15} className="text-primary" />) : <AlertTriangle size={15} className="text-amber-700" />}</span>
                  <span className="min-w-0 flex-1"><b className="font-semibold">{c.text}</b>{c.detail && <span className="mt-0.5 block text-[12px] text-muted-foreground">{c.detail}</span>}</span>
                  {c.sectionId && <button type="button" className="shrink-0 text-[12px] font-semibold text-primary underline" onClick={() => { close(); onFix(c.sectionId!); }}>Show me</button>}
                </li>
              ))}
            </ul>
            {error && <p className="m-0 text-[13px] text-destructive">{error}</p>}
            <div className="flex justify-end gap-2">
              <Button variant="secondary" onClick={close} disabled={phase === "busy"}>{bad ? "Keep editing" : "Not yet"}</Button>
              <Button onClick={go} disabled={blocked} isLoading={phase === "busy"} loadingText="Publishing…">{bad ? "Publish anyway" : "Publish now"}</Button>
            </div>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}

export { Loader2 };

// ── Earlier versions ──────────────────────────────────────────────────────────────────────────────

import { useQuery } from "@tanstack/react-query";
import { getWebsiteVersions, restoreWebsiteVersion } from "@/lib/institution-api";

export function VersionsDialog({ open, onClose, onRestored, onTakeDown }: { open: boolean; onClose: () => void; onRestored: () => void; onTakeDown: () => Promise<void> }) {
  const q = useQuery({ queryKey: ["website-versions"], queryFn: getWebsiteVersions, enabled: open, staleTime: 0 });
  const [busy, setBusy] = useState<string | null>(null);
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <DialogContent className="max-w-md">
        <DialogHeader><DialogTitle>Earlier versions</DialogTitle><DialogDescription>Put an earlier published version back into the editor. Visitors see nothing change until you publish it again.</DialogDescription></DialogHeader>
        {q.isLoading ? <p className="text-[13px] text-muted-foreground">Loading…</p> : !(q.data ?? []).length ? <p className="text-[13px] text-muted-foreground">Nothing yet. A version is kept each time you publish.</p> : (
          <ul className="m-0 grid max-h-72 list-none gap-1.5 overflow-auto p-0">
            {q.data!.map((v) => (
              <li key={v.id} className="flex items-center justify-between gap-3 border border-border p-2.5 text-[13px]">
                <span><b className="font-semibold">{new Date(v.publishedAt).toLocaleString("en-GB", { day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" })}</b><span className="block text-[12px] text-muted-foreground">by {v.publishedBy || "an admin"}</span></span>
                <Button size="sm" variant="secondary" isLoading={busy === v.id} onClick={async () => { setBusy(v.id); try { await restoreWebsiteVersion(v.id); onRestored(); onClose(); } finally { setBusy(null); } }}>Put this back</Button>
              </li>
            ))}
          </ul>
        )}
        <div className="border-t border-border pt-3">
          <Button variant="destructive" size="sm" isLoading={busy === "down"} onClick={async () => { if (!window.confirm("Take the website down? Visitors will see your standard landing page again. Your draft and every version are kept.")) return; setBusy("down"); try { await onTakeDown(); onClose(); } finally { setBusy(null); } }}>Take the website down</Button>
          <p className="m-0 mt-1.5 text-[12px] text-muted-foreground">Goes back to your standard landing page at once. You can publish again any time.</p>
        </div>
      </DialogContent>
    </Dialog>
  );
}

// ── Search and commands (Ctrl or Cmd + K) ─────────────────────────────────────────────────────────

export interface Command { group: string; label: string; hint?: string; run: () => void }

export function CommandPalette({ open, commands, onClose }: { open: boolean; commands: Command[]; onClose: () => void }) {
  const [q, setQ] = useState(""), [sel, setSel] = useState(0);
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const list = commands.filter((c) => words.every((w) => `${c.label} ${c.group}`.toLowerCase().includes(w))).slice(0, 40);
  const run = (c?: Command) => { if (!c) return; onClose(); setQ(""); setTimeout(c.run, 30); };
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) { onClose(); setQ(""); } }}>
      <DialogContent className="max-w-xl gap-0 p-0">
        <DialogHeader className="sr-only"><DialogTitle>Search and commands</DialogTitle><DialogDescription>Type to find a section or an action.</DialogDescription></DialogHeader>
        <input autoFocus className="h-12 w-full border-b border-border bg-background px-4 text-[15px] outline-none" placeholder="Search sections, looks and actions" aria-label="Search" value={q}
          onChange={(e) => { setQ(e.target.value); setSel(0); }}
          onKeyDown={(e) => { if (e.key === "ArrowDown") { e.preventDefault(); setSel((s) => Math.min(list.length - 1, s + 1)); } else if (e.key === "ArrowUp") { e.preventDefault(); setSel((s) => Math.max(0, s - 1)); } else if (e.key === "Enter") { e.preventDefault(); run(list[sel]); } }} />
        <ul role="listbox" className="m-0 max-h-[50vh] list-none overflow-auto p-1.5">
          {list.length === 0 && <li className="p-6 text-center text-[13px] text-muted-foreground">Nothing matches “{q}”. Try a section name, like “events”.</li>}
          {list.map((c, i) => (
            <Fragment key={i}>
              {c.group !== list[i - 1]?.group && <li role="presentation" className="px-2.5 pb-1 pt-2.5 text-[11px] font-bold uppercase tracking-[0.08em] text-muted-foreground">{c.group}</li>}
              <li role="option" aria-selected={i === sel} onMouseMove={() => setSel(i)} onClick={() => run(c)} className={cn("flex cursor-pointer items-center justify-between gap-3 px-2.5 py-2 text-[13.5px]", i === sel && "bg-primary/10")}><span>{c.label}</span>{c.hint && <small className="text-[12px] text-muted-foreground">{c.hint}</small>}</li>
            </Fragment>
          ))}
        </ul>
      </DialogContent>
    </Dialog>
  );
}

// ── Choose leaders from your members ──────────────────────────────────────────────────────────────

/** The admin picks the people. Only a name, a role and the profile photo are copied onto the website, nothing else from the profile. */
export function MemberPickerDialog({ open, onClose, onPick }: { open: boolean; onClose: () => void; onPick: (people: Member[]) => void }) {
  const [text, setText] = useState(""), [chosen, setChosen] = useState<Record<string, Member>>({});
  const q = useQuery({ queryKey: ["website-member-search", text], queryFn: () => getMembers({ search: text.trim() || undefined, status: "Active", pageSize: 12 }), enabled: open, staleTime: 15_000 });
  const rows = q.data?.results ?? [];
  const count = Object.keys(chosen).length;
  const close = () => { setChosen({}); setText(""); onClose(); };
  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) close(); }}>
      <DialogContent className="max-w-lg">
        <DialogHeader><DialogTitle>Add people from your members</DialogTitle><DialogDescription>Only their name and profile photo are put on the website. You choose who appears, and you can set their role afterwards.</DialogDescription></DialogHeader>
        <input className={inputCls} placeholder="Search by name" aria-label="Search members" value={text} onChange={(e) => setText(e.target.value)} autoFocus />
        <ul className="m-0 grid max-h-[320px] list-none gap-1 overflow-auto p-0" aria-busy={q.isLoading}>
          {q.isLoading && Array.from({ length: 4 }, (_, i) => <li key={i} className="h-12 animate-pulse bg-muted" />)}
          {!q.isLoading && rows.length === 0 && <li className="p-3 text-[13px] text-muted-foreground">No active members match.</li>}
          {rows.map((m) => {
            const on = !!chosen[m.id];
            return (
              <li key={m.id}>
                <label className={cn("flex cursor-pointer items-center gap-3 border border-border p-2", on && "border-foreground bg-muted")}>
                  <input type="checkbox" checked={on} onChange={() => setChosen((c) => { const n = { ...c }; if (n[m.id]) delete n[m.id]; else n[m.id] = m; return n; })} />
                  {m.profilePictureUrl ? <img src={m.profilePictureUrl} alt="" className="h-9 w-9 object-cover" /> : <span className="grid h-9 w-9 place-items-center bg-muted text-[12px] font-semibold">{(m.firstName[0] ?? "") + (m.lastName[0] ?? "")}</span>}
                  <span className="min-w-0 flex-1"><span className="block truncate text-[14px] font-medium">{m.firstName} {m.lastName}</span><span className="block truncate text-[12px] text-muted-foreground">{[m.jobTitle, m.graduationYear ? `Class of ${m.graduationYear}` : null].filter(Boolean).join(" · ")}</span></span>
                </label>
              </li>
            );
          })}
        </ul>
        <div className="flex justify-end gap-2">
          <Button variant="ghost" onClick={close}>Cancel</Button>
          <Button disabled={!count} onClick={() => { onPick(Object.values(chosen)); close(); }}>Add {count || ""} {count === 1 ? "person" : "people"}</Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
