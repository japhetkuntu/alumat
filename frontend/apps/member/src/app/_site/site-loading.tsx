"use client";

import { useEffect, useState, type CSSProperties } from "react";
import { useRouter } from "next/navigation";
import axios from "axios";
import { publicMemberClient } from "@/lib/api-client";
import { rememberBrand, useRememberedBrand, type RememberedBrand } from "./brand-memory";
import "./site-loading.css";

/** How long to wait before each new attempt. About half a minute in all before the page says it could not load. */
const RETRY_DELAYS_MS = [1200, 2500, 5000, 8000, 12000];

/**
 * Shown on an institution's home page when the server could not read the institution's branding. It never shows a generic name or
 * colour: it shows the institution's own logo, name and colour when this device has seen them before (see brand-memory.tsx) or as
 * soon as the browser's own check answers, and a plain line otherwise. It checks again until the branding answers, then asks the
 * server to render the page again, so the real landing page or published website arrives whole. If it never answers, it says so.
 */
export function SiteLoading() {
  const router = useRouter();
  const [failed, setFailed] = useState(false);
  const [round, setRound] = useState(0);
  const remembered = useRememberedBrand();
  const [fresh, setBrand] = useState<RememberedBrand | null>(null);
  const brand = fresh ?? remembered;

  useEffect(() => {
    let cancelled = false;
    let timer: ReturnType<typeof setTimeout> | undefined;

    const attempt = async (i: number) => {
      try {
        const res = await publicMemberClient.get("/public/institution/theme", { timeout: 8000 });
        if (cancelled) return;
        // Show the real logo for the moment the page takes to render again.
        const t = res.data?.data;
        const name = t?.displayName || t?.portalName;
        if (name) {
          const fresh = { name, logoUrl: t.logoUrl ?? null, color: t.primaryColorHex ?? null };
          setBrand(fresh);
          rememberBrand(fresh);
        }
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

  const style = brand?.color ? ({ "--site-brand": brand.color } as CSSProperties) : undefined;

  if (failed) {
    return (
      <main className="site-loading" role="alert" style={style}>
        <div className="site-loading-message">
          {brand && <BrandMark brand={brand} still />}
          <h1>This page could not load.</h1>
          <p>The site is not responding right now. Check your connection, or try again in a moment.</p>
          <button type="button" onClick={() => { setFailed(false); setRound((r) => r + 1); }}>Try again</button>
        </div>
      </main>
    );
  }

  return (
    <main className="site-loading" aria-busy="true" style={style}>
      <div className="site-loading-mark" role="status">
        {brand && <BrandMark brand={brand} />}
        <span className="site-loading-line" aria-hidden="true"><span /></span>
        <span className={brand ? "site-loading-label is-named" : "site-loading-label"}>{brand ? brand.name : "Loading"}</span>
      </div>
    </main>
  );
}

/** The institution's logo, or its initials in its colour when there is no logo or the logo does not load. */
function BrandMark({ brand, still }: { brand: RememberedBrand; still?: boolean }) {
  const [broken, setBroken] = useState(false);
  const initials = brand.name.split(/\s+/).filter((w) => /^[A-Za-z0-9]/.test(w)).slice(0, 2).map((w) => w[0]!.toUpperCase()).join("");
  return (
    <span className={still ? "site-loading-logo is-still" : "site-loading-logo"} aria-hidden="true">
      {brand.logoUrl && !broken ? (
        <img src={brand.logoUrl} alt="" onError={() => setBroken(true)} />
      ) : (
        <span className="site-loading-initials">{initials || brand.name[0]}</span>
      )}
    </span>
  );
}
