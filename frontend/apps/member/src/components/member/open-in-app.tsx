"use client";

import { createContext, useContext } from "react";
import { usePathname, useSearchParams } from "next/navigation";

const AppAddressContext = createContext<string | null>(null);

/** Gives the sign-up and password reset pages the address that opens the phone app (see lib/app-link.ts), or null for no button. */
export const AppAddressProvider = AppAddressContext.Provider;

/** What the app reads from these links. Nothing else in the address, such as where to go after signing in, is passed on. */
const APP_PARAMS = ["ref", "community", "src", "ob", "token", "email"];

/**
 * Phones only open the app for the platform's own addresses, so a link on an institution's own domain always lands on the website.
 * This offers the same page at the platform address, which opens the app, or the same page on the website if it isn't installed.
 */
export function OpenInApp() {
  const address = useContext(AppAddressContext);
  const path = usePathname();
  const params = useSearchParams();
  if (!address) return null;

  const query = new URLSearchParams();
  for (const name of APP_PARAMS) {
    const value = params.get(name);
    if (value) query.set(name, value);
  }
  return (
    <p className="mb-6 flex items-center justify-between gap-3 border border-border px-4 py-1 text-[13.5px] text-foreground">
      Have the AlumUnion app?
      <a href={`${address}${path}${query.size ? `?${query}` : ""}`} className="flex min-h-11 shrink-0 items-center font-semibold text-primary hover:underline">
        Open in the app
      </a>
    </p>
  );
}
