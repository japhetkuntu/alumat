import type { CSSProperties, ReactNode, MouseEvent } from "react";
import { photoPosition, sized } from "./photos";
import type { EditApi } from "./edit";
import type { PhotoFit } from "./types";

interface PhotoProps {
  src?: string | null;
  alt?: string;
  className?: string;
  /** Pixel width to ask the image service for. */
  width?: number;
  /** The first photo on a page loads at once; the rest wait until they are close to the screen. */
  priority?: boolean;
  position?: string;
  /** How the photo sits in its frame: trimmed to fill it around a chosen point, or shown whole. */
  fit?: PhotoFit | null;
  edit?: EditApi;
  sectionId?: string;
  slot?: string;
  /** What shows in an empty slot while editing. */
  prompt?: string;
  children?: ReactNode;
}

/** The frame's width ÷ height, measured from the button's own photo slot. */
const frameOf = (e: MouseEvent) => {
  const box = (e.currentTarget as HTMLElement).closest(".img")?.getBoundingClientRect();
  return box && box.height > 0 ? box.width / box.height : undefined;
};

/**
 * A photo slot. Visitors get a normal lazy image over a soft shimmer. In the editor an empty slot is a button to add one, and a filled
 * one has small Replace, Adjust and Remove buttons. An empty slot is only drawn in the editor, so a live page never shows a hole.
 * A photo set to "whole" is drawn uncut, over a blurred copy of itself so the frame never shows empty bars.
 */
export function Photo({ src, alt = "", className = "", width = 900, priority, position, fit, edit, sectionId, slot, prompt, children }: PhotoProps) {
  const url = sized(src, width);
  const whole = fit?.fit === "whole";
  const pos = photoPosition(fit) ?? position;
  const style = pos ? ({ "--pos": pos } as CSSProperties) : undefined;
  const cls = `img ${className}${whole ? " fit-whole" : ""}`;
  // eslint-disable-next-line @next/next/no-img-element
  const backdrop = whole && url ? <img className="bd" src={url} alt="" aria-hidden="true" loading="lazy" decoding="async" /> : null;
  if (!edit) {
    if (!url) return null;
    return (
      <div className={cls} style={style}>
        {backdrop}
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={url} alt={alt} loading={priority ? "eager" : "lazy"} decoding="async" {...(priority ? { fetchPriority: "high" as const } : {})} />
        {children}
      </div>
    );
  }
  const has = !!url;
  const pick = (e: MouseEvent) => { edit.select(sectionId!); edit.pickPhoto(sectionId!, slot!, frameOf(e)); };
  // An empty slot is one big "add a photo" button. A filled one is part of the section: clicking it selects the section like any
  // other click on the page, and the photo is changed with its own "Replace photo" button, so a click never opens a dialog by surprise.
  if (!has) {
    return (
      <div
        className={`img ${className} empty-slot`}
        style={style}
        role="button" tabIndex={0} aria-label="Add a photo" data-img={slot}
        onClick={(e) => { e.stopPropagation(); pick(e); }}
        onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); edit.select(sectionId!); edit.pickPhoto(sectionId!, slot!, frameOf(e as unknown as MouseEvent)); } }}
      >
        <span className="slot-hint">{prompt ?? "Click to add a photo"}</span>
        {children}
      </div>
    );
  }
  return (
    <div className={`${cls} has`} style={style} data-img={slot}>
      {backdrop}
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={url} alt={alt} loading="lazy" decoding="async" />
      <span className="photo-tools">
        <button type="button" onClick={(e) => { e.stopPropagation(); pick(e); }}>Replace photo</button>
        <button type="button" onClick={(e) => { e.stopPropagation(); edit.select(sectionId!); edit.adjustPhoto(sectionId!, slot!, { frame: frameOf(e), whole: true }); }}>Adjust</button>
        <button type="button" onClick={(e) => { e.stopPropagation(); edit.select(sectionId!); edit.removePhoto(sectionId!, slot!); }}>Remove</button>
      </span>
      {children}
    </div>
  );
}
