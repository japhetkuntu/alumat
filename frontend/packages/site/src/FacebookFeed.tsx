"use client";

import { useEffect, useRef, useState } from "react";
import { facebookEmbed } from "./embed";

/**
 * A Facebook page feed that fits its column. Facebook draws the feed at the width written in its address and cuts off anything
 * wider than the frame, so the frame waits until it knows how wide its column is (a phone column is narrower than Facebook's 500).
 */
export function FacebookFeed({ page }: { page: string }) {
  const box = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState<number | null>(null);
  useEffect(() => {
    const el = box.current; if (!el) return;
    // Only a real change of column width reloads the frame; small changes while scrolling on a phone do not.
    const measure = () => setWidth((w) => { const next = Math.floor(el.clientWidth); return w !== null && Math.abs(w - next) < 24 ? w : next; });
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  const src = width ? facebookEmbed(page, 560, width) : null;
  return (
    <div ref={box} className="fbbox">
      {src && <iframe key={src} src={src} title="Facebook page" loading="lazy" scrolling="no" allow="encrypted-media" referrerPolicy="strict-origin-when-cross-origin" style={{ width: Math.min(500, width ?? 500) }} />}
    </div>
  );
}
