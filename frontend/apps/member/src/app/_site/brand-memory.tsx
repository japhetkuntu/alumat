"use client";

import { useEffect, useMemo, useSyncExternalStore } from "react";

/** What the home page's loader needs to look like the institution: its name, logo and main colour. */
export interface RememberedBrand {
  name: string;
  logoUrl: string | null;
  color: string | null;
}

// Storage is per address, and each institution has its own address, so one key holds one institution.
const KEY = "alumni:site-brand";

const noSubscribe = () => () => {};
const readRaw = () => { try { return window.localStorage.getItem(KEY); } catch { return null; } };

/** The brand this device remembers, read after hydration (the server always sees none), so both render the same first markup. */
export function useRememberedBrand(): RememberedBrand | null {
  const raw = useSyncExternalStore(noSubscribe, readRaw, () => null);
  return useMemo(() => parseBrand(raw), [raw]);
}

function parseBrand(raw: string | null): RememberedBrand | null {
  try {
    if (!raw) return null;
    const value = JSON.parse(raw) as Partial<RememberedBrand>;
    if (typeof value?.name !== "string" || !value.name) return null;
    return { name: value.name, logoUrl: typeof value.logoUrl === "string" ? value.logoUrl : null, color: typeof value.color === "string" ? value.color : null };
  } catch {
    return null;
  }
}

export function rememberBrand(brand: RememberedBrand) {
  try {
    window.localStorage.setItem(KEY, JSON.stringify(brand));
  } catch {
    // Private mode or full storage: the loader falls back to its plain look.
  }
}

/**
 * Keeps the institution's name, logo and colour on this device after any page renders with them, so if the branding is slow to
 * answer on a later visit, the loader can show the institution's own logo instead of a plain line. Renders nothing.
 */
export function RememberBrand({ name, logoUrl, color }: RememberedBrand) {
  useEffect(() => {
    rememberBrand({ name, logoUrl, color });
  }, [name, logoUrl, color]);
  return null;
}
