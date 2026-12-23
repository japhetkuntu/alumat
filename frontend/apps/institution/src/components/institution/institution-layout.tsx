"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import {
  LayoutDashboard,
  Users,
  Megaphone,
  CreditCard,
  Briefcase,
  Calendar,
  Newspaper,
  MessageSquare,
  GraduationCap,
  FolderOpen,
  TrendingUp,
  Activity,
  Settings,
  Menu,
  ShieldCheck,
  ShieldAlert,
  ClipboardList,
  Star,
  Bell,
  LifeBuoy,
  X,
  Layers,
  Users2,
  Award,
  Radio,
  Sitemap,
  ShoppingBag,
  Images,
  Vote,
  Store,
  FileText,
  Filter,
  Landmark,
  Globe,
  BookOpen,
} from "@alumni/ui";
import { useState, useEffect, useMemo } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { cn } from "@alumni/ui";
import { InstitutionSwitcher } from "@/components/institution/institution-switcher";
import { PortalShellSkeleton, Skeleton } from "@alumni/ui";
import { useFeatures } from "@/hooks/use-institution-features";
import { useAuth } from "@/hooks/use-auth";
import { useHostname } from "@/hooks/use-hostname";
import { Button } from "@alumni/ui";
import { UserMenu, Settings as SettingsIcon } from "@alumni/ui";
import { GlobalSearch } from "@/components/institution/global-search";
import { AgreementGate } from "@/components/institution/agreement-gate";
import { NotificationPanel } from "@/components/institution/notification-panel";
import { PushNotificationPrompt } from "@/components/institution/push-notification-prompt";
import { InstallPromptBanner, useInstallPrompt } from "@/components/institution/install-prompt";
import { InstitutionSetupChecklist } from "@/components/institution/setup-checklist";
import { institutionClient } from "@/lib/api-client";
import { GPU_LAYER_STYLE } from "@/lib/gpu-layer-style";

// Maps each gateable nav item to the backend feature key that can disable it
// (see InstitutionFeatures in ReservEase.Alumni.PostgresDb.Sdk). Items not
// listed here are core plumbing and can never be disabled.
const NAV_FEATURE_KEYS: Record<string, string> = {
  "/campaigns": "Contributions",
  "/membership": "Contributions",
  "/contributions": "Contributions",
  "/jobs": "Jobs",
  "/events": "Events",
  "/news": "News",
  "/forum": "Forum",
  "/mentorship": "Mentorship",
  "/resources": "Resources",
  "/spotlights": "Spotlights",
  "/store": "Store",
  "/services": "Services",
  "/albums": "PhotoAlbums",
  "/business-directory": "BusinessDirectory",
  "/polls": "Polls",
  "/finance": "Ledger",
};

// Routes that aren't nav items but belong to a feature. Anything under a nav item's href inherits its feature too.
const EXTRA_ROUTE_FEATURES: Record<string, string> = {
  "/communities": "Groups",
  "/flagged-content": "Forum",
};

/** The feature that owns an admin path (or null if it isn't feature-gated), so a switched-off feature's pages never mount. */
function featureForPath(pathname: string): string | null {
  const routes = { ...NAV_FEATURE_KEYS, ...EXTRA_ROUTE_FEATURES };
  const match = Object.keys(routes)
    .filter((href) => pathname === href || pathname.startsWith(href + "/"))
    .sort((a, b) => b.length - a.length)[0];
  return match ? routes[match] : null;
}

// Grouped by job-to-be-done, money first — an institution's own admins care
// most about dues/campaign health day to day, so that's the first thing they
// see below the dashboard, not buried under people/community management.
const baseNavItems = [
  { href: "/dashboard", label: "Dashboard", icon: LayoutDashboard },
  { href: "/engagement", label: "Community health", icon: Activity },
  { label: "Money", isHeader: true },
  { href: "/campaigns", label: "Fundraisers", icon: Megaphone },
  { href: "/membership", label: "Dues", icon: CreditCard },
  { href: "/contributions", label: "Contributions", icon: CreditCard },
  { href: "/payouts", label: "Payouts", icon: Landmark },
  { href: "/finance", label: "Finance", icon: BookOpen },
  { href: "/store", label: "Store", icon: ShoppingBag },
  { href: "/services", label: "Member Services", icon: FileText },
  { label: "People", isHeader: true },
  { href: "/members", label: "Members", icon: Users },
  { href: "/batches", label: "Batches", icon: Layers },
  { href: "/communities", label: "Groups", icon: Users2 },
  { href: "/leadership", label: "Leadership", icon: Award },
  { href: "/segments", label: "Saved audiences", icon: Filter },
  { label: "Community", isHeader: true },
  { href: "/jobs", label: "Jobs", icon: Briefcase },
  { href: "/events", label: "Events", icon: Calendar },
  { href: "/news", label: "News", icon: Newspaper },
  { href: "/forum", label: "Forum", icon: MessageSquare },
  { href: "/mentorship", label: "Mentorship", icon: GraduationCap },
  { href: "/resources", label: "Resources", icon: FolderOpen },
  { href: "/spotlights", label: "Spotlights", icon: Star },
  { href: "/albums", label: "Photo Albums", icon: Images },
  { href: "/website", label: "Website", icon: Globe },
  { href: "/polls", label: "Polls", icon: Vote },
  { href: "/business-directory", label: "Business Directory", icon: Store },
  { href: "/flagged-content", label: "Flagged Content", icon: ShieldAlert },
  { label: "Insights", isHeader: true },
  { href: "/ambassador", label: "My year groups", icon: Users2 },
  { href: "/analytics", label: "Analytics", icon: TrendingUp },
  { href: "/reports", label: "Reports", icon: FileText },
  { href: "/notifications", label: "Notifications", icon: Bell },
  { href: "/broadcast", label: "Broadcast", icon: Radio },
  { href: "/automations", label: "Automatic messages", icon: Activity },
  { label: "Institution", isHeader: true },
  { href: "/settings", label: "Settings", icon: Settings },
  { href: "/audit-log", label: "Audit Log", icon: ClipboardList },
  { href: "/support", label: "Support", icon: LifeBuoy },
];

interface InstitutionNavThemeData {
  disabledFeatures: string[];
  portalName?: string;
  portalTitle?: string;
  logoUrl?: string | null;
  iconUrl?: string | null;
  /** "Alumni" (default) or "Community" — see backend Institution.OrganizationType. Community institutions hide graduation-year/cohort UI throughout. */
  organizationType?: "Alumni" | "Community";
  /** Whether members have a graduation year at all (the source of truth; organizationType follows it). */
  graduationYearMode?: "Off" | "Optional" | "Required";
  /** Alumni-only relabeling of "Batch" — see backend Institution.CohortLabel. Null/absent falls back to "Batch"/"Batches". */
  cohortLabel?: string | null;
  cohortLabelPlural?: string | null;
}

/** Shared across the sidebar and any other screen (Members, Settings, composer pages) that needs this institution's org type/cohort wording — react-query dedupes the fetch since they all use the same queryKey. */
export function useInstitutionNavTheme() {
  return useQuery({
    queryKey: ["institution-nav-theme"],
    queryFn: async () => {
      const res = await institutionClient.get<{ data: InstitutionNavThemeData }>("/public/institution/theme");
      return res.data.data;
    },
    staleTime: 5 * 60 * 1000,
    retry: false,
  });
}

/** What this institution calls a year group. The default is deliberately plain ("Cohort") so it fits any kind of organisation. */
export const DEFAULT_COHORT_LABEL = "Cohort";
export const DEFAULT_COHORT_LABEL_PLURAL = "Cohorts";

/** The institution's own word for a year group, singular and plural, with the generic default when it has not chosen one. */
export function useCohortLabels() {
  const { data: theme } = useInstitutionNavTheme();
  return {
    singular: theme?.cohortLabel?.trim() || DEFAULT_COHORT_LABEL,
    plural: theme?.cohortLabelPlural?.trim() || DEFAULT_COHORT_LABEL_PLURAL,
  };
}

/** "Class of 2020" in whatever word the institution uses for a year group ("Batch of 2020"), falling back to "Class". */
export function useCohortPhrase() {
  const { data: theme } = useInstitutionNavTheme();
  const word = theme?.cohortLabel?.trim() || "Class";
  return { of: (year: number | string) => `${word} of ${year}`, word };
}

/** The menu this staff member can actually see: role limits, disabled features and community-only rules already applied. */
function useNavItems() {
  const { user } = useAuth();
  const { data: theme } = useInstitutionNavTheme();
  const disabledFeatures = useMemo(() => new Set(theme?.disabledFeatures ?? []), [theme]);
  const isCommunity = theme?.organizationType === "Community";
  const cohortPlural = theme?.cohortLabelPlural?.trim() || DEFAULT_COHORT_LABEL_PLURAL;

  return useMemo(() => {
    const items = baseNavItems.filter((item) => {
      // Forum, Business Directory, Broadcast, and Spotlights stay
      // SuperAdmin-only (matches ForumController/BusinessDirectoryController/
      // BroadcastController/SpotlightsController's [Authorize(Roles = "SuperAdmin")]
      // on the backend exactly — a ScopedAdmin gets a 403 from any of these
      // today, so the nav item must never be shown to them in the first
      // place). Mentorship and Albums are partially available to a
      // ScopedAdmin too (scoped to their own batch/community) — see
      // MentorshipController/AlbumsController.
      if (item.href === "/forum" || item.href === "/business-directory" || item.href === "/broadcast" || item.href === "/spotlights" || item.href === "/flagged-content" || item.href === "/engagement" || item.href === "/leadership") {
        if (user?.role !== "SuperAdmin") return false;
      }
      if (item.href === "/mentorship" || item.href === "/albums") {
        if (user?.role !== "SuperAdmin" && user?.role !== "ScopedAdmin") return false;
      }
      if ((item.href === "/polls" || item.href === "/website" || item.href === "/store" || item.href === "/services" || item.href === "/audit-log" || item.href === "/payouts" || item.href === "/finance") && user?.role !== "SuperAdmin") return false;
      // Community institutions have no graduation years — Batches has nothing
      // to manage for them (they organize via Communities instead).
      if (item.href === "/batches" && isCommunity) return false;
      // The ambassador workspace is for scoped administrators only, and only where year groups exist.
      if (item.href === "/ambassador" && (user?.role !== "ScopedAdmin" || isCommunity)) return false;
      const featureKey = item.href ? NAV_FEATURE_KEYS[item.href] : undefined;
      if (featureKey && disabledFeatures.has(featureKey)) return false;
      return true;
    });

    if (user?.role === "SuperAdmin") {
      const peopleHeaderIndex = items.findIndex((item) => item.isHeader && item.label === "People");
      const insertAt = peopleHeaderIndex === -1 ? items.length : peopleHeaderIndex + 1;
      items.splice(insertAt, 0, { href: "/structure", label: "Structure", icon: Sitemap });
      items.splice(insertAt + 1, 0, { href: "/staff", label: "Institution Admins", icon: ShieldCheck });
    }

    // Drop any header whose group ended up with zero visible items (e.g. an
    // institution disables every feature in a whole section).
    // The year-group page carries the institution's own word for it.
    for (const item of items) if (item.href === "/batches") item.label = cohortPlural;

    return items.filter((item, idx) => {
      if (!item.isHeader) return true;
      const next = items[idx + 1];
      return !!next && !next.isHeader;
    });
  }, [user?.role, disabledFeatures, isCommunity, cohortPlural]);
}

export function AdminSidebar({ onClose }: { onClose?: () => void }) {
  const pathname = usePathname();
  const { user } = useAuth();
  // Cosmetic/structural only: reads the actual hostname this session is on.
  // Real per-subdomain tenant resolution against the backend is future work.
  const tenantHost = useHostname();

  const { data: theme } = useInstitutionNavTheme();
  const disabledFeatures = useMemo(() => new Set(theme?.disabledFeatures ?? []), [theme]);
  const isCommunity = theme?.organizationType === "Community";
  const portalBrandName = theme?.portalTitle || theme?.portalName || "Institution Portal";
  const brandMark = theme?.iconUrl || theme?.logoUrl;

  const navItems = useNavItems();

  return (
    <div className="flex flex-col h-full bg-sidebar text-sidebar-foreground w-[248px] select-none">
      <div className="px-4 pt-5 pb-4 border-b border-sidebar-border">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2.5 min-w-0">
            {brandMark ? (
              <img src={brandMark} alt={portalBrandName} className="w-8 h-8 rounded-md object-cover shrink-0 border border-white/10 shadow-sm" />
            ) : (
              <div className="w-8 h-8 rounded-md bg-primary flex items-center justify-center text-white text-[14px] font-bold shrink-0">
                {portalBrandName.charAt(0).toUpperCase()}
              </div>
            )}
            <div className="overflow-hidden">
              <p className="font-bold text-[15px] tracking-tight truncate text-white leading-tight">{portalBrandName}</p>
            </div>
          </div>
          {onClose && (
            <Button variant="ghost" size="sm" className="h-8 w-8 p-0 text-sidebar-foreground hover:bg-white/10 hover:text-white" onClick={onClose} aria-label="Close sidebar">
              <X size={14} />
            </Button>
          )}
        </div>
        <InstitutionSwitcher />
        <div className="mt-3 flex items-center gap-1.5 text-[12px]">
          {tenantHost && (
            <span className="font-mono text-blue-300/90 truncate" title={tenantHost}>{tenantHost}</span>
          )}
          <span className="text-slate-500">&middot;</span>
          <span className="text-slate-400 shrink-0">{user?.role ?? "SuperAdmin"}</span>
        </div>
      </div>

      <nav className="flex-1 overflow-y-auto px-3 py-3 custom-scrollbar">
        {navItems.map((item, i) => {
          if (item.isHeader) {
            return (
              <div key={i} className="flex items-center gap-2 px-3 pt-6 pb-1.5 first:pt-1">
                <span className="h-px w-2.5 bg-white/15 shrink-0" />
                <p className="text-[12px] font-bold text-slate-500 uppercase tracking-[0.14em]">{item.label}</p>
              </div>
            );
          }

          const active = pathname === item.href || pathname.startsWith(item.href + "/");
          const isHome = item.href === "/dashboard";
          return (
            <Link
              key={item.href}
              href={item.href!}
              onClick={onClose}
              className={cn(
                "flex items-center gap-2.5 px-3 rounded-md transition-all duration-150 ease-[cubic-bezier(0.2,0,0,1)] group relative mb-0.5",
                isHome ? "py-2.5 mb-2 text-[13.5px] font-semibold" : "py-2 text-[13px] font-medium",
                // Matches the member portal's own active-nav treatment (see
                // member-layout.tsx) — the vivid top-level --accent color
                // directly, not --sidebar-accent (a muted light/dark pastel
                // pair meant for a light sidebar), so the institution's
                // secondary color actually reads here instead of disappearing
                // into a barely-different shade of the dark sidebar.
                active
                  ? "bg-accent/10 text-accent font-semibold"
                  : "text-sidebar-foreground hover:bg-white/5 hover:text-white active:scale-[0.99]"
              )}
            >
              {item.icon && <item.icon size={isHome ? 17 : 16} className="shrink-0" strokeWidth={active || isHome ? 2.25 : 2} />}
              {item.label}
            </Link>
          );
        })}
      </nav>
    </div>
  );
}

/** At most one top-of-page nudge at a time — the home-screen install prompt takes priority over the push-notification ask, since installing subsumes it on platforms where push requires the installed app. */
function PortalNudge() {
  const { visible: installVisible } = useInstallPrompt();
  return installVisible ? <InstallPromptBanner /> : <PushNotificationPrompt />;
}

function useCurrentPageTitle() {
  const pathname = usePathname();
  return useMemo(() => {
    const match = baseNavItems.find((item) => !item.isHeader && item.href && (pathname === item.href || pathname.startsWith(item.href + "/")));
    if (match) return match.label;
    // Staff is added to the menu only for SuperAdmins, so it is not in the base list.
    if (pathname === "/staff" || pathname.startsWith("/staff/")) return "Institution Admins";
    if (pathname === "/structure") return "Structure";
    return "Dashboard";
  }, [pathname]);
}

export function InstitutionLayout({ children }: { children: React.ReactNode }) {
  const [mobileOpen, setMobileOpen] = useState(false);
  const { isLoading, isAdmin, user, logout } = useAuth();
  const router = useRouter();
  const pathname = usePathname();
  const pageTitle = useCurrentPageTitle();
  const navForSearch = useNavItems();
  const searchPages = useMemo(
    () => navForSearch.filter((i) => !i.isHeader && i.href).map((i) => ({ href: i.href as string, label: i.label })),
    [navForSearch],
  );

  // A page owned by a feature mounts only once we know the feature is on. Mounting earlier fires its
  // requests (which the API refuses with 403 when the feature is off); a switched-off feature's page,
  // reached by a bookmark or an old link, sends the admin to the dashboard instead.
  const features = useFeatures();
  const routeFeature = featureForPath(pathname);
  const featureOff = !!routeFeature && features.ready && features.disabled.has(routeFeature);
  const holdPage = !!routeFeature && (!features.ready || featureOff);
  useEffect(() => {
    if (featureOff) router.replace("/dashboard");
  }, [featureOff, router]);

  // A request was refused because its feature is off, so the cached feature list is out of date.
  const queryClient = useQueryClient();
  useEffect(() => {
    const refresh = () => queryClient.invalidateQueries({ queryKey: ["institution-nav-theme"] });
    window.addEventListener("feature-disabled", refresh);
    return () => window.removeEventListener("feature-disabled", refresh);
  }, [queryClient]);

  // Client pages can't export metadata, so the browser tab and history show the page name here.
  useEffect(() => {
    const base = document.title.split(" · ").pop() || "Community Portal";
    document.title = `${pageTitle} · ${base}`;
  }, [pageTitle]);

  useEffect(() => {
    if (!isLoading && !isAdmin && pathname !== "/login") {
      router.replace("/login");
    }
  }, [isLoading, isAdmin, pathname, router]);

  if (isLoading || !isAdmin) return <PortalShellSkeleton sidebarWidth={248} />;

  const accountMenu = (showName: boolean) => (
    <UserMenu
      name={user?.name ?? "Staff"}
      email={user?.email}
      role={user?.role ?? "SuperAdmin"}
      showName={showName}
      links={[{ label: "Profile and settings", icon: SettingsIcon, onSelect: () => router.push("/settings") }]}
      onLogout={logout}
    />
  );

  return (
    <div className="flex h-screen bg-background overflow-hidden selection:bg-accent/10">
      {/* Desktop sidebar */}
      <div className="hidden lg:flex shrink-0">
        <AdminSidebar />
      </div>

      {/* Mobile overlay */}
      {mobileOpen && (
        <div className="fixed inset-0 z-[9999] flex lg:hidden">
          <div className="fixed inset-0 bg-black/40 backdrop-blur-sm animate-in fade-in duration-300" onClick={() => setMobileOpen(false)} />
          <div className="relative z-10 animate-in slide-in-from-left duration-500 shadow-2xl">
            <AdminSidebar onClose={() => setMobileOpen(false)} />
          </div>
        </div>
      )}

      <div className="flex-1 flex flex-col min-w-0 bg-background relative">
        {/* Desktop header — matches the Platform Portal's translucent topbar */}
        <div className="hidden lg:flex items-center justify-between px-6 h-14 border-b border-border bg-background/80 backdrop-blur-xl sticky top-0 z-40">
          <p className="text-[14px] font-semibold text-foreground tracking-tight truncate">{pageTitle}</p>
          <div className="flex items-center gap-4 shrink-0">
            <GlobalSearch pages={searchPages} hotkey />
            <NotificationPanel />
            {accountMenu(true)}
          </div>
        </div>

        {/* Mobile header — `fixed`, not `sticky`: this div's actual ancestor
            is NOT a scrolling container (that's <main>, a sibling below
            it), so `sticky` never had a scroll box to stick within — on iOS
            Safari's dynamic viewport (address bar collapsing/expanding),
            that's exactly what let the header scroll away with the page
            instead of staying put. `fixed` pins it to the true viewport
            regardless. GPU_LAYER_STYLE avoids a WebKit repaint bug where a
            fixed + backdrop-blur layer can fail to redraw after a sibling
            blur layer (the mobile drawer overlay) unmounts. */}
        <div
          className="lg:hidden fixed top-0 left-0 right-0 z-40 flex items-center justify-between px-4 h-14 border-b border-border bg-background/80 backdrop-blur-xl"
          style={{ paddingTop: 'env(safe-area-inset-top)', ...GPU_LAYER_STYLE }}
        >
          <div className="flex min-w-0 flex-1 items-center gap-3">
            <Button variant="ghost" size="sm" className="h-9 w-9 p-0 rounded-lg hover:bg-muted -ml-1" onClick={() => setMobileOpen(true)} aria-label="Open menu">
              <Menu size={20} />
            </Button>
            <span className="font-bold text-[15px] tracking-tight truncate">{pageTitle}</span>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            <GlobalSearch pages={searchPages} />
            <NotificationPanel />
            {accountMenu(false)}
          </div>
        </div>

        <main className="flex-1 overflow-y-auto bg-background selection:bg-accent/20 relative pt-14 lg:pt-0">
          <div className="max-w-[1800px] mx-auto min-h-full">
            <AgreementGate />
            <PortalNudge />
            {holdPage ? <div className="p-4 sm:p-6 space-y-4" aria-busy="true"><Skeleton className="h-8 w-56" /><Skeleton className="h-40 w-full" /></div> : children}
          </div>
        </main>
      </div>
      <InstitutionSetupChecklist />
    </div>
  );
}
