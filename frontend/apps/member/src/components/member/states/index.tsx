"use client";

import * as React from "react";
import {
  Bell, Briefcase, Calendar, CalendarDays, Clock, FileText, FolderOpen, Globe, GraduationCap,
  Images, Megaphone, MessageSquare, Search, Skeleton, Star, Store, Truck, Trophy, Users, Vote, cn,
} from "@alumni/ui";
import { SceneArt, type Scene } from "./scenes";

type EmptyStateProps = {
  scene: Scene;
  title: string;
  description?: string;
  /** How the feature works, for the pages where that isn't obvious. */
  steps?: string[];
  action?: React.ReactNode;
  className?: string;
};

/** Nothing here yet: a drawing of what will appear, why it's empty, and how to change that. */
export function EmptyState({ scene, title, description, steps, action, className }: EmptyStateProps) {
  return (
    <div className={cn("flex flex-col items-center justify-center px-6 py-10 text-center sm:py-14", className)}>
      <SceneArt scene={scene} />
      <h3
        className="mt-4 font-[family-name:var(--font-display)] text-[16px] font-semibold"
        style={{ color: "var(--foreground)" }}
      >
        {title}
      </h3>
      {description && (
        <p className="mt-2 max-w-[420px] text-[13.5px] leading-relaxed" style={{ color: "var(--muted-foreground)" }}>
          {description}
        </p>
      )}
      {steps && steps.length > 0 && (
        <ol className="mt-5 w-full max-w-[360px] space-y-3 rounded-2xl border border-border bg-card p-4 text-left">
          {steps.map((step, i) => (
            <li key={step} className="flex items-center gap-3 text-[13.5px]">
              <span
                className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full text-[12.5px] font-semibold"
                style={{ color: "var(--primary)", background: "color-mix(in srgb, var(--primary) 10%, transparent)" }}
              >
                {i + 1}
              </span>
              {step}
            </li>
          ))}
        </ol>
      )}
      {action && <div className="mt-5">{action}</div>}
    </div>
  );
}

type Shape = "people" | "dated" | "threads" | "jobs" | "news" | "grid" | "tracked" | "rows" | "bars";

const kinds = {
  people: ["Finding your classmates", Search, "people"],
  events: ["Checking what’s on", Calendar, "dated"],
  threads: ["Catching up on the conversation", MessageSquare, "threads"],
  jobs: ["Looking for open roles", Briefcase, "jobs"],
  news: ["Getting the latest news", Megaphone, "news"],
  albums: ["Developing the photos", Images, "grid"],
  products: ["Stocking the shelves", Store, "grid"],
  orders: ["Tracking your orders", Truck, "tracked"],
  services: ["Getting the services list", FileText, "rows"],
  serviceRequests: ["Checking on your requests", Clock, "tracked"],
  notifications: ["Seeing what you missed", Bell, "people"],
  polls: ["Opening the ballot box", Vote, "bars"],
  ranks: ["Counting up the rankings", Trophy, "bars"],
  mentors: ["Finding mentors for you", GraduationCap, "people"],
  stories: ["Gathering member stories", Star, "grid"],
  resources: ["Opening the library", FolderOpen, "rows"],
  businesses: ["Visiting member businesses", Store, "rows"],
  groups: ["Gathering your groups", Users, "rows"],
  calendar: ["Lining up your dates", CalendarDays, "dated"],
  map: ["Finding where everyone is", Globe, "rows"],
} as const satisfies Record<string, readonly [string, React.ComponentType<{ size?: number }>, Shape]>;

export type LoadingKind = keyof typeof kinds;

/** "Finding your classmates", with its icon breathing gently. Sits above a skeleton. */
export function LoadingCaption({ kind, className }: { kind: LoadingKind; className?: string }) {
  const [message, Icon] = kinds[kind];
  return (
    <div role="status" className={cn("flex items-center justify-center gap-2.5 py-2", className)}>
      <span
        aria-hidden
        className="loading-breathe flex h-8 w-8 items-center justify-center rounded-full"
        style={{ color: "var(--primary)", background: "color-mix(in srgb, var(--primary) 10%, transparent)" }}
      >
        <Icon size={15} />
      </span>
      <span className="text-[13.5px]" style={{ color: "var(--muted-foreground)" }}>{message}</span>
    </div>
  );
}

const widths = ["82%", "64%", "74%", "56%", "70%", "60%"];

function Lines({ i, third }: { i: number; third?: boolean }) {
  return (
    <div className="min-w-0 flex-1 space-y-2">
      <Skeleton className="h-4 rounded" style={{ width: widths[i % 6] }} />
      <Skeleton className="h-3 rounded" style={{ width: widths[(i + 3) % 6] }} />
      {third && <Skeleton className="h-2.5 w-1/4 rounded" />}
    </div>
  );
}

function Item({ shape, i }: { shape: Shape; i: number }) {
  switch (shape) {
    case "people":
      return <div className="flex items-center gap-3"><Skeleton className="h-11 w-11 shrink-0 rounded-full" /><Lines i={i} /></div>;
    case "dated":
      return <div className="flex items-center gap-3"><Skeleton className="h-14 w-[52px] shrink-0 rounded-xl" /><Lines i={i} third /></div>;
    case "threads":
      return (
        <div className="flex items-start gap-3">
          <Skeleton className="h-10 w-10 shrink-0 rounded-full" />
          <div className="min-w-0 flex-1 space-y-2.5"><Skeleton className="h-5 w-24 rounded-md" /><Lines i={i} third /></div>
        </div>
      );
    case "jobs":
      return (
        <div className="space-y-3">
          <Lines i={i} />
          <div className="flex gap-2"><Skeleton className="h-6 w-[74px] rounded-full" /><Skeleton className="h-6 w-[92px] rounded-full" /></div>
        </div>
      );
    case "news":
      return <div className="flex items-center gap-3"><Lines i={i} third /><Skeleton className="h-[72px] w-[92px] shrink-0 rounded-xl" /></div>;
    case "tracked":
      return (
        <div className="space-y-4">
          <div className="flex items-center gap-3"><Skeleton className="h-12 w-12 shrink-0 rounded-xl" /><Lines i={i} /></div>
          <div className="flex items-center">
            <Skeleton className="h-[22px] w-[22px] rounded-full" /><Skeleton className="h-1 flex-1" />
            <Skeleton className="h-[22px] w-[22px] rounded-full" /><Skeleton className="h-1 flex-1" />
            <Skeleton className="h-[22px] w-[22px] rounded-full" />
          </div>
        </div>
      );
    case "bars":
      return (
        <div className="space-y-3">
          <Skeleton className="h-4 w-36 rounded" />
          <Skeleton className="h-[18px] rounded-md" style={{ width: ["95%", "70%", "52%", "34%"][i % 4] }} />
        </div>
      );
    case "grid":
      return (
        <div className="space-y-2.5">
          <Skeleton className="aspect-[4/3] w-full rounded-2xl" />
          <Skeleton className="h-4 w-3/4 rounded" /><Skeleton className="h-3 w-2/5 rounded" />
        </div>
      );
    default:
      return <div className="flex items-center gap-3"><Skeleton className="h-[52px] w-[52px] shrink-0 rounded-xl" /><Lines i={i} /></div>;
  }
}

/** A page that is still loading: what for, above a skeleton in the shape of what will appear. */
export function LoadingState({ kind, className }: { kind: LoadingKind; className?: string }) {
  const shape: Shape = kinds[kind][2];
  const grid = shape === "grid";
  const count = grid ? 6 : shape === "tracked" || shape === "bars" ? 3 : 5;
  return (
    <div className={cn("space-y-3", className)} aria-busy="true">
      <LoadingCaption kind={kind} />
      {grid ? (
        <div aria-hidden className="grid grid-cols-2 gap-4 lg:grid-cols-3">
          {Array.from({ length: count }, (_, i) => <Item key={i} shape={shape} i={i} />)}
        </div>
      ) : (
        <div aria-hidden className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-card">
          {Array.from({ length: count }, (_, i) => <div key={i} className="p-4"><Item shape={shape} i={i} /></div>)}
        </div>
      )}
    </div>
  );
}
