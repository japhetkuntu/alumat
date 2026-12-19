"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { memberClient } from "@/lib/api-client";

interface MobileBrandTheme {
  displayName?: string | null;
  iconUrl?: string | null;
  logoUrl?: string | null;
  tagline?: string | null;
}

// Mirrors the icon → initials fallback used in the desktop branding panel
// (see (auth)/layout.tsx) — this block only renders on small screens, where
// that panel is hidden, so it needs its own client-side fetch of the same
// public theme endpoint (the layout's fetch is server-only).
function useAuthTheme() {
  return useQuery({
    queryKey: ["auth-mobile-theme"],
    queryFn: async () => {
      const res = await memberClient.get<{ data: MobileBrandTheme }>("/public/institution/theme");
      return res.data.data;
    },
    staleTime: 5 * 60 * 1000,
    retry: false,
  });
}

export function AuthMobileBrand({ fallbackTagline }: { fallbackTagline: string }) {
  const { data: theme } = useAuthTheme();
  const displayName = theme?.displayName || "Member Portal";
  const markImage = theme?.iconUrl || theme?.logoUrl;

  return (
    // One compact line: on a phone the form should start on the first screen, button included.
    <Link href="/" className="mb-7 flex items-center gap-3 md:hidden">
      <span className="flex h-11 w-11 shrink-0 items-center justify-center overflow-hidden border border-border bg-primary/10">
        <img src={markImage || "/alumunion-mark.svg"} alt="" className="h-full w-full object-cover" />
      </span>
      <span className="min-w-0">
        <span className="block font-[family-name:var(--font-display)] text-[17px] font-semibold leading-tight tracking-tight text-foreground">{displayName}</span>
        <span className="block truncate text-[12.5px] text-muted-foreground">{theme?.tagline || fallbackTagline}</span>
      </span>
    </Link>
  );
}
