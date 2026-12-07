import type { ReactNode } from "react";
import { sized } from "./photos";
import type { EditApi } from "./edit";

interface PhotoProps {
  src?: string | null;
  alt?: string;
  className?: string;
  /** Pixel width to ask the image service for. */
  width?: number;
  /** The first photo on a page loads at once; the rest wait until they are close to the screen. */
  priority?: boolean;
  position?: string;
  edit?: EditApi;
  sectionId?: string;
  slot?: string;
  /** What shows in an empty slot while editing. */
  prompt?: string;
  children?: ReactNode;
}

/**
 * A photo slot. Visitors get a normal lazy image over a soft shimmer. In the editor an empty slot is a button to add one, and a filled
 * one has small Replace and Remove buttons. An empty slot is only drawn in the editor, so a live page never shows a hole.
 */
export function Photo({ src, alt = "", className = "", width = 900, priority, position, edit, sectionId, slot, prompt, children }: PhotoProps) {
  const url = sized(src, width);
  if (!edit) {
    if (!url) return null;
    return (
      <div className={`img ${className}`} style={position ? ({ "--pos": position } as React.CSSProperties) : undefined}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={url} alt={alt} loading={priority ? "eager" : "lazy"} decoding="async" {...(priority ? { fetchPriority: "high" as const } : {})} />
        {children}
      </div>
    );
  }
  const has = !!url;
  const pick = () => { edit.select(sectionId!); edit.pickPhoto(sectionId!, slot!); };
  // An empty slot is one big "add a photo" button. A filled one is part of the section: clicking it selects the section like any
  // other click on the page, and the photo is changed with its own "Replace photo" button, so a click never opens a dialog by surprise.
  if (!has) {
    return (
      <div
        className={`img ${className} empty-slot`}
        style={position ? ({ "--pos": position } as React.CSSProperties) : undefined}
        role="button" tabIndex={0} aria-label="Add a photo" data-img={slot}
        onClick={(e) => { e.stopPropagation(); pick(); }}
        onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); pick(); } }}
      >
        <span className="slot-hint">{prompt ?? "Click to add a photo"}</span>
        {children}
      </div>
    );
  }
  return (
    <div className={`img ${className} has`} style={position ? ({ "--pos": position } as React.CSSProperties) : undefined} data-img={slot}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={url} alt={alt} loading="lazy" decoding="async" />
      <span className="photo-tools">
        <button type="button" onClick={(e) => { e.stopPropagation(); pick(); }}>Replace photo</button>
        <button type="button" onClick={(e) => { e.stopPropagation(); edit.select(sectionId!); edit.removePhoto(sectionId!, slot!); }}>Remove</button>
      </span>
      {children}
    </div>
  );
}
