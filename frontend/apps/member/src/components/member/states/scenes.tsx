"use client";

/**
 * The drawings on empty pages. Each is a small picture of what will be there once there is
 * something to show, in the community's colour. They match the drawings in the mobile app.
 */
import * as React from "react";
import { Award, Bell, BookOpen, Briefcase, Calendar, Camera, Check, CheckCheck, Clock, Clock3, CreditCard, FileText, FolderOpen, GraduationCap, HandCoins, Heart, HelpCircle, ImageIcon, MapPin, Megaphone, Package, PartyPopper, Pencil, Phone, Play, Plus, Search, SearchX, Send, ShieldCheck, ShoppingBag, Stamp, Star, Store, Ticket, Trophy, Truck, User, UserCircle, Users, Vote } from "@alumni/ui";

type Ink = "solid" | "paper" | "strong" | "soft" | "faint";
type Part = {
  x: number; y: number; w: number; h: number; r: number; ink: Ink;
  turn?: number; icon?: React.ComponentType<{ size?: number }>; iconInk?: Ink;
};

const scenes = {
  events: [
    { x: 0, y: 2, w: 150, h: 128, r: 18, ink: "paper" },
    { x: 0, y: -47, w: 150, h: 30, r: 15, ink: "solid" },
    { x: -42, y: 0, w: 20, h: 20, r: 10, ink: "faint" },
    { x: -14, y: 0, w: 20, h: 20, r: 10, ink: "faint" },
    { x: 14, y: 0, w: 20, h: 20, r: 10, ink: "faint" },
    { x: 42, y: 0, w: 20, h: 20, r: 10, ink: "faint" },
    { x: -42, y: 30, w: 20, h: 20, r: 10, ink: "faint" },
    { x: -14, y: 30, w: 20, h: 20, r: 10, ink: "faint" },
    { x: 42, y: 30, w: 20, h: 20, r: 10, ink: "faint" },
    { x: 16, y: 32, w: 38, h: 38, r: 19, ink: "solid", icon: PartyPopper, iconInk: "paper" },
  ],
  going: [
    { x: -6, y: 0, w: 186, h: 96, r: 18, ink: "paper", turn: -0.08 },
    { x: -61, y: 5, w: 58, h: 78, r: 13, ink: "solid", turn: -0.08, icon: Ticket, iconInk: "paper" },
    { x: 22, y: -23, w: 82, h: 7, r: 4, ink: "strong" },
    { x: 17, y: -3, w: 64, h: 7, r: 4, ink: "soft" },
    { x: 20, y: 17, w: 74, h: 7, r: 4, ink: "faint" },
    { x: 84, y: -48, w: 42, h: 42, r: 21, ink: "solid", icon: Check, iconInk: "paper" },
  ],
  past: [
    { x: -40, y: 4, w: 100, h: 116, r: 14, ink: "paper", turn: -0.22 },
    { x: 38, y: 6, w: 100, h: 116, r: 14, ink: "paper", turn: 0.2 },
    { x: 0, y: -4, w: 106, h: 124, r: 14, ink: "paper" },
    { x: 0, y: -18, w: 84, h: 76, r: 10, ink: "faint", icon: Clock3, iconInk: "solid" },
    { x: -10, y: 39, w: 62, h: 7, r: 4, ink: "soft" },
  ],
  calendar: [
    { x: -10, y: 4, w: 156, h: 130, r: 18, ink: "paper" },
    { x: -42, y: -38, w: 58, h: 7, r: 4, ink: "strong" },
    { x: -48, y: -2, w: 36, h: 30, r: 8, ink: "faint" },
    { x: -6, y: -2, w: 36, h: 30, r: 8, ink: "soft" },
    { x: 36, y: -2, w: 36, h: 30, r: 8, ink: "faint" },
    { x: -48, y: 38, w: 36, h: 30, r: 8, ink: "soft" },
    { x: -6, y: 38, w: 36, h: 30, r: 8, ink: "faint" },
    { x: 36, y: 38, w: 36, h: 30, r: 8, ink: "faint" },
    { x: 78, y: -52, w: 52, h: 52, r: 26, ink: "solid", icon: Bell, iconInk: "paper" },
  ],
  conversations: [
    { x: -96, y: -34, w: 38, h: 38, r: 19, ink: "soft", icon: User, iconInk: "solid" },
    { x: -4, y: -36, w: 134, h: 58, r: 20, ink: "paper" },
    { x: -14, y: -46, w: 84, h: 7, r: 4, ink: "strong" },
    { x: -27, y: -27, w: 58, h: 7, r: 4, ink: "soft" },
    { x: 10, y: 40, w: 144, h: 58, r: 20, ink: "solid" },
    { x: 0, y: 30, w: 94, h: 7, r: 4, ink: "paper" },
    { x: -17, y: 49, w: 60, h: 7, r: 4, ink: "paper" },
    { x: 104, y: 40, w: 38, h: 38, r: 19, ink: "soft", icon: User, iconInk: "solid" },
  ],
  forum: [
    { x: -8, y: -46, w: 196, h: 56, r: 16, ink: "solid" },
    { x: -76, y: -46, w: 34, h: 34, r: 17, ink: "paper", icon: HelpCircle, iconInk: "solid" },
    { x: 8, y: -56, w: 108, h: 7, r: 4, ink: "paper" },
    { x: -8, y: -37, w: 76, h: 7, r: 4, ink: "paper" },
    { x: 16, y: 18, w: 164, h: 48, r: 14, ink: "paper" },
    { x: -40, y: 18, w: 28, h: 28, r: 14, ink: "soft", icon: User, iconInk: "solid" },
    { x: 32, y: 10, w: 96, h: 7, r: 4, ink: "strong" },
    { x: 17, y: 27, w: 66, h: 7, r: 4, ink: "soft" },
    { x: 36, y: 74, w: 124, h: 40, r: 14, ink: "paper" },
    { x: 0, y: 74, w: 24, h: 24, r: 12, ink: "soft", icon: User, iconInk: "solid" },
    { x: 52, y: 74, w: 56, h: 7, r: 4, ink: "soft" },
  ],
  people: [
    { x: -78, y: -18, w: 70, h: 70, r: 35, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 76, y: -30, w: 62, h: 62, r: 31, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: -22, y: 52, w: 56, h: 56, r: 28, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 10, y: -16, w: 98, h: 98, r: 49, ink: "solid", icon: Search, iconInk: "paper" },
  ],
  search: [
    { x: -22, y: -40, w: 168, h: 40, r: 12, ink: "paper" },
    { x: -42, y: -40, w: 92, h: 7, r: 4, ink: "soft" },
    { x: -22, y: 10, w: 168, h: 40, r: 12, ink: "paper" },
    { x: -55, y: 10, w: 66, h: 7, r: 4, ink: "soft" },
    { x: -22, y: 60, w: 168, h: 40, r: 12, ink: "paper" },
    { x: -47, y: 60, w: 82, h: 7, r: 4, ink: "soft" },
    { x: 68, y: 8, w: 92, h: 92, r: 46, ink: "solid", icon: SearchX, iconInk: "paper" },
  ],
  jobs: [
    { x: 0, y: 8, w: 202, h: 122, r: 20, ink: "paper" },
    { x: -60, y: -16, w: 52, h: 52, r: 14, ink: "solid", icon: Briefcase, iconInk: "paper" },
    { x: 34, y: -28, w: 98, h: 7, r: 4, ink: "strong" },
    { x: 18, y: -8, w: 66, h: 7, r: 4, ink: "soft" },
    { x: -53, y: 42, w: 66, h: 25, r: 13, ink: "faint" },
    { x: 24, y: 42, w: 72, h: 25, r: 13, ink: "soft" },
    { x: 92, y: -56, w: 46, h: 46, r: 23, ink: "paper", icon: User, iconInk: "solid" },
  ],
  news: [
    { x: -14, y: 4, w: 158, h: 150, r: 18, ink: "paper", turn: -0.06 },
    { x: -17, y: -32, w: 130, h: 58, r: 11, ink: "faint", turn: -0.06, icon: ImageIcon, iconInk: "strong" },
    { x: -21, y: 18, w: 112, h: 7, r: 4, ink: "strong" },
    { x: -30, y: 38, w: 90, h: 7, r: 4, ink: "soft" },
    { x: -22, y: 57, w: 108, h: 7, r: 4, ink: "faint" },
    { x: 80, y: 38, w: 62, h: 62, r: 31, ink: "solid", icon: Megaphone, iconInk: "paper" },
  ],
  albums: [
    { x: -48, y: -2, w: 122, h: 142, r: 12, ink: "paper", turn: -0.16 },
    { x: -50, y: -14, w: 100, h: 96, r: 8, ink: "soft", turn: -0.16, icon: Users, iconInk: "solid" },
    { x: 52, y: 4, w: 122, h: 142, r: 12, ink: "paper", turn: 0.13 },
    { x: 53, y: -8, w: 100, h: 96, r: 8, ink: "solid", turn: 0.13, icon: Camera, iconInk: "paper" },
  ],
  photos: [
    { x: -66, y: -35, w: 60, h: 60, r: 14, ink: "faint" },
    { x: 0, y: -35, w: 60, h: 60, r: 14, ink: "soft" },
    { x: 66, y: -35, w: 60, h: 60, r: 14, ink: "faint" },
    { x: -66, y: 33, w: 60, h: 60, r: 14, ink: "soft" },
    { x: 0, y: 33, w: 60, h: 60, r: 14, ink: "solid", icon: Camera, iconInk: "paper" },
    { x: 66, y: 33, w: 60, h: 60, r: 14, ink: "faint" },
  ],
  shop: [
    { x: -55, y: 4, w: 100, h: 142, r: 18, ink: "paper" },
    { x: -55, y: -23, w: 80, h: 72, r: 12, ink: "faint", icon: ShoppingBag, iconInk: "solid" },
    { x: -65, y: 48, w: 60, h: 24, r: 12, ink: "soft" },
    { x: 55, y: 4, w: 100, h: 142, r: 18, ink: "paper" },
    { x: 55, y: -23, w: 80, h: 72, r: 12, ink: "solid", icon: Store, iconInk: "paper" },
    { x: 45, y: 48, w: 60, h: 24, r: 12, ink: "soft" },
  ],
  cart: [
    { x: 0, y: 0, w: 122, h: 122, r: 61, ink: "solid", icon: ShoppingBag, iconInk: "paper" },
    { x: -104, y: -30, w: 50, h: 50, r: 14, ink: "paper", turn: -0.2, icon: ShoppingBag, iconInk: "strong" },
    { x: 103, y: -10, w: 50, h: 50, r: 14, ink: "paper", turn: 0.2, icon: BookOpen, iconInk: "strong" },
    { x: 52, y: 48, w: 42, h: 42, r: 21, ink: "paper", icon: Plus, iconInk: "solid" },
  ],
  orders: [
    { x: 0, y: -46, w: 92, h: 76, r: 18, ink: "paper", icon: Package, iconInk: "solid" },
    { x: 0, y: 48, w: 174, h: 7, r: 4, ink: "soft" },
    { x: -88, y: 48, w: 48, h: 48, r: 24, ink: "solid", icon: CreditCard, iconInk: "paper" },
    { x: 0, y: 48, w: 48, h: 48, r: 24, ink: "paper", icon: Truck, iconInk: "solid" },
    { x: 88, y: 48, w: 48, h: 48, r: 24, ink: "paper", icon: MapPin, iconInk: "strong" },
  ],
  services: [
    { x: -8, y: 0, w: 132, h: 160, r: 16, ink: "paper", turn: -0.05 },
    { x: -16, y: -48, w: 82, h: 7, r: 4, ink: "strong" },
    { x: -8, y: -23, w: 96, h: 7, r: 4, ink: "soft" },
    { x: -6, y: -2, w: 96, h: 7, r: 4, ink: "soft" },
    { x: -21, y: 19, w: 64, h: 7, r: 4, ink: "faint" },
    { x: 58, y: 48, w: 70, h: 70, r: 35, ink: "solid", icon: Stamp, iconInk: "paper" },
  ],
  requests: [
    { x: 0, y: -38, w: 184, h: 84, r: 18, ink: "paper" },
    { x: -54, y: -38, w: 50, h: 54, r: 12, ink: "faint", icon: FileText, iconInk: "solid" },
    { x: 30, y: -48, w: 90, h: 7, r: 4, ink: "strong" },
    { x: 16, y: -28, w: 62, h: 7, r: 4, ink: "soft" },
    { x: 0, y: 50, w: 164, h: 7, r: 4, ink: "soft" },
    { x: -82, y: 50, w: 44, h: 44, r: 22, ink: "solid", icon: Send, iconInk: "paper" },
    { x: 0, y: 50, w: 44, h: 44, r: 22, ink: "paper", icon: Clock, iconInk: "solid" },
    { x: 82, y: 50, w: 44, h: 44, r: 22, ink: "paper", icon: CheckCheck, iconInk: "strong" },
  ],
  notifications: [
    { x: 0, y: -40, w: 92, h: 92, r: 46, ink: "solid", icon: Bell, iconInk: "paper" },
    { x: -18, y: 38, w: 178, h: 38, r: 19, ink: "paper" },
    { x: -86, y: 38, w: 24, h: 24, r: 12, ink: "soft", icon: Calendar, iconInk: "solid" },
    { x: 2, y: 38, w: 112, h: 7, r: 4, ink: "strong" },
    { x: 18, y: 84, w: 178, h: 38, r: 19, ink: "paper" },
    { x: -50, y: 84, w: 24, h: 24, r: 12, ink: "soft", icon: Heart, iconInk: "solid" },
    { x: 28, y: 84, w: 92, h: 7, r: 4, ink: "soft" },
  ],
  polls: [
    { x: 0, y: 8, w: 210, h: 154, r: 20, ink: "paper" },
    { x: -40, y: -43, w: 98, h: 7, r: 4, ink: "strong" },
    { x: -10, y: -6, w: 160, h: 28, r: 10, ink: "solid", icon: Check, iconInk: "paper" },
    { x: -36, y: 32, w: 108, h: 28, r: 10, ink: "soft" },
    { x: -55, y: 66, w: 70, h: 20, r: 10, ink: "faint" },
    { x: 98, y: -66, w: 54, h: 54, r: 27, ink: "paper", icon: Vote, iconInk: "solid" },
  ],
  leaderboard: [
    { x: -72, y: 40, w: 66, h: 78, r: 12, ink: "soft" },
    { x: 0, y: 19, w: 66, h: 120, r: 12, ink: "solid" },
    { x: 72, y: 53, w: 66, h: 52, r: 12, ink: "faint" },
    { x: 0, y: -68, w: 58, h: 58, r: 29, ink: "paper", icon: Trophy, iconInk: "solid" },
    { x: -72, y: -26, w: 40, h: 40, r: 20, ink: "paper", icon: User, iconInk: "strong" },
    { x: 72, y: 0, w: 40, h: 40, r: 20, ink: "paper", icon: User, iconInk: "strong" },
  ],
  mentors: [
    { x: 0, y: 8, w: 130, h: 7, r: 4, ink: "soft" },
    { x: -84, y: 8, w: 92, h: 92, r: 46, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 84, y: 8, w: 92, h: 92, r: 46, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 0, y: 8, w: 70, h: 70, r: 35, ink: "solid", icon: GraduationCap, iconInk: "paper" },
    { x: 0, y: -62, w: 96, h: 28, r: 14, ink: "faint" },
    { x: 0, y: -62, w: 58, h: 7, r: 4, ink: "strong" },
  ],
  mentorRequests: [
    { x: -86, y: 46, w: 14, h: 14, r: 7, ink: "faint" },
    { x: -56, y: 26, w: 16, h: 16, r: 8, ink: "soft" },
    { x: -22, y: 4, w: 18, h: 18, r: 9, ink: "strong" },
    { x: 46, y: -28, w: 112, h: 112, r: 56, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: -4, y: 56, w: 66, h: 66, r: 33, ink: "solid", icon: Send, iconInk: "paper" },
  ],
  spotlights: [
    { x: 0, y: 4, w: 150, h: 170, r: 22, ink: "paper" },
    { x: 0, y: -26, w: 122, h: 92, r: 14, ink: "faint", icon: UserCircle, iconInk: "strong" },
    { x: 0, y: 42, w: 94, h: 7, r: 4, ink: "strong" },
    { x: 0, y: 62, w: 66, h: 7, r: 4, ink: "soft" },
    { x: 80, y: -72, w: 60, h: 60, r: 30, ink: "solid", icon: Star, iconInk: "paper" },
  ],
  story: [
    { x: -10, y: 0, w: 152, h: 166, r: 18, ink: "paper", turn: -0.05 },
    { x: -22, y: -50, w: 96, h: 7, r: 4, ink: "strong" },
    { x: -12, y: -23, w: 112, h: 7, r: 4, ink: "soft" },
    { x: -10, y: -2, w: 112, h: 7, r: 4, ink: "soft" },
    { x: -28, y: 19, w: 74, h: 7, r: 4, ink: "soft" },
    { x: -38, y: 40, w: 50, h: 7, r: 4, ink: "faint" },
    { x: 68, y: 52, w: 68, h: 68, r: 34, ink: "solid", icon: Pencil, iconInk: "paper" },
  ],
  resources: [
    { x: -34, y: -40, w: 92, h: 110, r: 12, ink: "paper", turn: -0.2, icon: FileText, iconInk: "strong" },
    { x: 38, y: -42, w: 92, h: 110, r: 12, ink: "paper", turn: 0.18, icon: Play, iconInk: "strong" },
    { x: 0, y: 36, w: 206, h: 112, r: 20, ink: "solid", icon: FolderOpen, iconInk: "paper" },
  ],
  businesses: [
    { x: 0, y: 26, w: 186, h: 126, r: 18, ink: "paper" },
    { x: 0, y: -47, w: 210, h: 46, r: 16, ink: "solid", icon: Store, iconInk: "paper" },
    { x: -43, y: 33, w: 70, h: 78, r: 12, ink: "faint", icon: Store, iconInk: "solid" },
    { x: 44, y: 8, w: 74, h: 7, r: 4, ink: "strong" },
    { x: 35, y: 29, w: 56, h: 7, r: 4, ink: "soft" },
    { x: 39, y: 60, w: 64, h: 26, r: 13, ink: "soft", icon: Phone, iconInk: "solid" },
  ],
  groups: [
    { x: 0, y: 0, w: 184, h: 184, r: 92, ink: "faint" },
    { x: 0, y: 0, w: 100, h: 100, r: 50, ink: "solid", icon: Users, iconInk: "paper" },
    { x: -86, y: -34, w: 48, h: 48, r: 24, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 78, y: -50, w: 48, h: 48, r: 24, ink: "paper", icon: UserCircle, iconInk: "strong" },
    { x: 54, y: 76, w: 48, h: 48, r: 24, ink: "paper", icon: UserCircle, iconInk: "strong" },
  ],
  give: [
    { x: 0, y: 40, w: 214, h: 96, r: 20, ink: "paper" },
    { x: -42, y: 20, w: 96, h: 7, r: 4, ink: "strong" },
    { x: 0, y: 54, w: 178, h: 14, r: 7, ink: "faint" },
    { x: -32, y: 54, w: 114, h: 14, r: 7, ink: "solid" },
    { x: 0, y: -52, w: 98, h: 98, r: 49, ink: "solid", icon: HandCoins, iconInk: "paper" },
  ],
  certificate: [
    { x: 0, y: -6, w: 214, h: 148, r: 16, ink: "paper" },
    { x: 0, y: -6, w: 188, h: 122, r: 10, ink: "faint" },
    { x: 0, y: -42, w: 104, h: 7, r: 4, ink: "strong" },
    { x: 0, y: -18, w: 144, h: 7, r: 4, ink: "soft" },
    { x: 0, y: 4, w: 112, h: 7, r: 4, ink: "soft" },
    { x: 64, y: 66, w: 68, h: 68, r: 34, ink: "solid", icon: Award, iconInk: "paper" },
  ],
  blocked: [
    { x: -42, y: -6, w: 122, h: 122, r: 61, ink: "paper", icon: User, iconInk: "strong" },
    { x: 58, y: 38, w: 98, h: 98, r: 49, ink: "solid", icon: ShieldCheck, iconInk: "paper" },
  ],
  gone: [
    { x: 0, y: 0, w: 162, h: 148, r: 22, ink: "faint" },
    { x: 0, y: 0, w: 134, h: 120, r: 16, ink: "paper", turn: 0.1, icon: HelpCircle, iconInk: "strong" },
    { x: 92, y: -66, w: 22, h: 22, r: 11, ink: "soft" },
    { x: -98, y: 62, w: 16, h: 16, r: 8, ink: "soft" },
  ],
} satisfies Record<string, Part[]>;

export type Scene = keyof typeof scenes;

const tint = (pct: number) => `color-mix(in srgb, var(--primary) ${pct}%, transparent)`;
const ink: Record<Ink, string> = {
  solid: "var(--primary)",
  paper: "var(--card)",
  strong: tint(42),
  soft: tint(20),
  faint: tint(9),
};

export function SceneArt({ scene }: { scene: Scene }) {
  const parts: Part[] = scenes[scene];
  return (
    <div aria-hidden className="relative h-[164px] w-[213px]">
      <div className="absolute left-0 top-0 h-[200px] w-[260px] origin-top-left scale-[0.82]">
        {parts.map((p, i) => {
          const Icon = p.icon;
          return (
            <span
              key={i}
              className="scene-part absolute flex items-center justify-center"
              style={{
                left: 130 + p.x - p.w / 2,
                top: 100 + p.y - p.h / 2,
                width: p.w,
                height: p.h,
                borderRadius: p.r,
                background: ink[p.ink],
                color: ink[p.iconInk ?? "solid"],
                boxShadow: p.ink === "paper" || p.ink === "solid" ? `0 7px 16px ${tint(10)}` : undefined,
                transform: p.turn ? `rotate(${p.turn}rad)` : undefined,
                animationDelay: `${Math.round((660 * i) / parts.length)}ms`,
              }}
            >
              {Icon && <Icon size={Math.round(Math.min(p.w, p.h) * 0.46)} />}
            </span>
          );
        })}
      </div>
    </div>
  );
}
