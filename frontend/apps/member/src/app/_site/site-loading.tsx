"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import axios from "axios";
import { publicMemberClient } from "@/lib/api-client";
import "./site-loading.css";

/** How long to wait before each new attempt. About half a minute in all before the page says it could not load. */
const RETRY_DELAYS_MS = [1200, 2500, 5000, 8000, 12000];

/**
 * Shown on an institution's home page when the server could not read the institution's branding. It shows no name, colour or copy
 * of its own, so nothing generic is shown in place of the institution. It checks again until the branding answers, then asks the
 * server to render the page again, so the real landing page or published website arrives whole. If it never answers, it says so.
 */
export function SiteLoading() {
  const router = useRouter();
  const [failed, setFailed] = useState(false);
  const [round, setRound] = useState(0);

  useEffect(() => {
    let cancelled = false;
    let timer: ReturnType<typeof setTimeout> | undefined;

    const attempt = async (i: number) => {
      try {
        await publicMemberClient.get("/public/institution/theme", { timeout: 8000 });
        if (cancelled) return;
        // If the server render works, this component is replaced and the timer below is cleared. If the server still cannot reach
        // the branding, it keeps checking on the same schedule, so it never refreshes forever.
        router.refresh();
      } catch (err) {
        if (cancelled) return;
        // 404: no institution at this address after all. Rendering again shows whatever the server decides this address is.
        const code = axios.isAxiosError(err) ? err.response?.status : undefined;
        if (code === 404) router.refresh();
        // Any other refusal (a suspended institution answers 403) will not change by waiting, so say so now.
        if (code && code >= 400 && code < 500 && code !== 408 && code !== 429) { setFailed(true); return; }
      }
      if (i >= RETRY_DELAYS_MS.length) { setFailed(true); return; }
      timer = setTimeout(() => void attempt(i + 1), RETRY_DELAYS_MS[i]);
    };

    timer = setTimeout(() => void attempt(0), 400);
    return () => { cancelled = true; clearTimeout(timer); };
  }, [round, router]);

  if (failed) {
    return (
      <main className="site-loading" role="alert">
        <div className="site-loading-message">
          <h1>This page could not load.</h1>
          <p>The site is not responding right now. Check your connection, or try again in a moment.</p>
          <button type="button" onClick={() => { setFailed(false); setRound((r) => r + 1); }}>Try again</button>
        </div>
      </main>
    );
  }

  return (
    <main className="site-loading" aria-busy="true">
      <div className="site-loading-mark" role="status">
        <span className="site-loading-line" aria-hidden="true"><span /></span>
        <span className="site-loading-label">Loading</span>
      </div>
    </main>
  );
}
