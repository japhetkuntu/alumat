"use client";

import { useEffect, useState } from "react";

type Check =
  | { state: "Valid"; name: string; photoUrl?: string | null; memberNumber?: string | null; duesPaid?: boolean | null }
  | { state: "Expired" | "Invalid" | "Checking" | "Unreachable" };

const messages = {
  Expired: {
    title: "This code has expired",
    body: "Codes change every few minutes. Ask them to open their member card again, then scan it once more.",
  },
  Invalid: {
    title: "This is not a valid member card",
    body: "The code wasn't issued by this community, or the person is no longer a member.",
  },
  Unreachable: {
    title: "We couldn't check this card",
    body: "Check your connection and reload the page.",
  },
};

/** Where the QR code on a member's card in the app leads. The code travels in the fragment, so it stays out of server logs. */
export default function VerifyMemberPage() {
  const [check, setCheck] = useState<Check>({ state: "Checking" });

  useEffect(() => {
    let current = true;
    const run = async () => {
      setCheck({ state: "Checking" });
      try {
        const response = await fetch("/api/v1/membercard/verify", {
          method: "POST",
          // With no subdomain (local dev) the community comes from the same stored slug the portal uses.
          headers: {
            "Content-Type": "application/json",
            ...(localStorage.getItem("institution_slug") ? { "X-Institution-Slug": localStorage.getItem("institution_slug")! } : {}),
          },
          body: JSON.stringify({ token: window.location.hash.slice(1) }),
          cache: "no-store",
        });
        if (!response.ok) throw new Error(String(response.status));
        const { data } = (await response.json()) as { data: Check };
        if (current) setCheck(data);
      } catch {
        if (current) setCheck({ state: "Unreachable" });
      }
    };
    void run();
    window.addEventListener("hashchange", run);
    return () => {
      current = false;
      window.removeEventListener("hashchange", run);
    };
  }, []);

  return (
    <main className="flex min-h-dvh items-center justify-center bg-neutral-100 px-5 py-10 text-neutral-900">
      <div className="w-full max-w-sm rounded-2xl border border-neutral-200 bg-white p-8 text-center" aria-live="polite">
        {check.state === "Checking" ? (
          <p className="text-neutral-600">Checking this member card…</p>
        ) : check.state === "Valid" ? (
          <>
            {check.photoUrl ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={check.photoUrl} alt="" className="mx-auto h-32 w-32 rounded-full object-cover" />
            ) : (
              <div className="mx-auto flex h-32 w-32 items-center justify-center rounded-full bg-neutral-100 text-4xl font-semibold text-neutral-500">
                {check.name.split(" ").map((part) => part[0]).slice(0, 2).join("")}
              </div>
            )}
            <h1 className="mt-5 text-2xl font-semibold">{check.name}</h1>
            {check.memberNumber && <p className="mt-1 text-sm text-neutral-600">{check.memberNumber}</p>}
            <p className="mt-6 rounded-xl bg-green-50 px-4 py-3 font-semibold text-green-800">Verified member</p>
            {check.duesPaid === true && <p className="mt-2 rounded-xl bg-green-50 px-4 py-3 text-green-800">Dues paid</p>}
            {check.duesPaid === false && <p className="mt-2 rounded-xl bg-amber-50 px-4 py-3 text-amber-900">Dues not paid</p>}
          </>
        ) : (
          <>
            <h1 className="text-xl font-semibold">{messages[check.state].title}</h1>
            <p className="mt-3 text-neutral-600">{messages[check.state].body}</p>
          </>
        )}
      </div>
    </main>
  );
}
