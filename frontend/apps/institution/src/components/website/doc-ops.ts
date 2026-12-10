import { ALL_PHOTOS, BLOCKS, createItem, createSection, type SectionType, type SiteDocument, type PhotoFit, type SiteItem, type SiteLink, type SiteSection, uid } from "@alumni/site";

/** Pure changes to a page. Each takes a page and returns a new one, so history and autosave stay simple. */
type Doc = SiteDocument;
const clone = <T,>(v: T): T => (typeof structuredClone === "function" ? structuredClone(v) : JSON.parse(JSON.stringify(v)));

const withSection = (doc: Doc, id: string, fn: (s: SiteSection) => void): Doc => {
  const next = clone(doc);
  const s = next.sections.find((x) => x.id === id);
  if (s) fn(s);
  return next;
};

export const setProp = (doc: Doc, id: string, key: string, value: string) => withSection(doc, id, (s) => { s.props[key] = value; });
export const setItemField = (doc: Doc, id: string, itemId: string, key: string, value: string) => withSection(doc, id, (s) => { const it = s.items?.find((i) => i.id === itemId); if (it) it.fields[key] = value; });
export const setSection = <K extends keyof SiteSection>(doc: Doc, id: string, key: K, value: SiteSection[K]) => withSection(doc, id, (s) => { s[key] = value; });
// A new photo starts from the default fit: the old photo's chosen point means nothing for it.
const clearFit = (s: SiteSection, slot: string) => { if (s.imgFit) { delete s.imgFit[slot]; if (!Object.keys(s.imgFit).length) delete s.imgFit; } };
export const setPhoto = (doc: Doc, id: string, slot: string, url: string, fit?: PhotoFit) => withSection(doc, id, (s) => { s.imgs[slot] = url; clearFit(s, slot); if (fit) (s.imgFit ??= {})[slot] = fit; });
export const removePhoto = (doc: Doc, id: string, slot: string) => withSection(doc, id, (s) => { delete s.imgs[slot]; clearFit(s, slot); });
/**
 * One photo's own setting. Whatever matches the section's choice for all its photos is not stored, so the photo keeps following the
 * section. The chosen point is kept with "whole", so switching back to "fill" keeps it.
 */
export const setPhotoFit = (doc: Doc, id: string, slot: string, fit: PhotoFit) => withSection(doc, id, (s) => {
  const sectionWhole = s.imgFit?.[ALL_PHOTOS]?.fit === "whole";
  const whole = fit.fit === "whole";
  const centred = (fit.x ?? 50) === 50 && (fit.y ?? 50) === 50;
  const point = centred ? {} : { x: Math.round(fit.x ?? 50), y: Math.round(fit.y ?? 50) };
  const own: PhotoFit = whole === sectionWhole ? point : { fit: whole ? "whole" : "fill", ...point };
  if (!Object.keys(own).length) clearFit(s, slot);
  else (s.imgFit ??= {})[slot] = own;
});

/** The section's choice for all of its photos. Each photo's own fill-or-whole choice gives way to it; chosen points are kept. */
export const setSectionPhotoFit = (doc: Doc, id: string, whole: boolean) => withSection(doc, id, (s) => {
  const next: Record<string, PhotoFit> = {};
  for (const [slot, f] of Object.entries(s.imgFit ?? {})) {
    if (slot === ALL_PHOTOS) continue;
    if (f.x != null || f.y != null) next[slot] = { ...(f.x != null ? { x: f.x } : {}), ...(f.y != null ? { y: f.y } : {}) };
  }
  if (whole) next[ALL_PHOTOS] = { fit: "whole" };
  if (Object.keys(next).length) s.imgFit = next; else delete s.imgFit;
});
export const setLink = (doc: Doc, id: string, key: string, link: SiteLink, itemId?: string) => withSection(doc, id, (s) => { if (itemId) { const it = s.items?.find((i) => i.id === itemId); if (it) it.links[key] = link; } else s.links[key] = link; });

export function addItem(doc: Doc, id: string): { doc: Doc; item?: SiteItem } {
  let made: SiteItem | undefined;
  const next = withSection(doc, id, (s) => { made = createItem(s.type); (s.items ??= []).push(made); });
  return { doc: next, item: made };
}
export const removeItem = (doc: Doc, id: string, itemId: string) => withSection(doc, id, (s) => { s.items = (s.items ?? []).filter((i) => i.id !== itemId); delete s.imgs["i" + itemId]; clearFit(s, "i" + itemId); });
export const moveItem = (doc: Doc, id: string, itemId: string, dir: -1 | 1) => withSection(doc, id, (s) => {
  const list = s.items ?? []; const i = list.findIndex((x) => x.id === itemId), j = i + dir;
  if (i >= 0 && j >= 0 && j < list.length) { const [m] = list.splice(i, 1); list.splice(j, 0, m); }
});

export function insertSection(doc: Doc, type: SectionType, at?: number): { doc: Doc; section: SiteSection } {
  const section = createSection(type);
  const next = clone(doc);
  const last = next.sections.length - 1;
  // A new section goes before the closing call to action unless the admin chose a spot.
  const pos = at ?? (next.sections[last]?.type === "cta" ? last : next.sections.length);
  next.sections.splice(Math.max(0, Math.min(pos, next.sections.length)), 0, section);
  return { doc: next, section };
}
export function removeSection(doc: Doc, id: string): Doc { const next = clone(doc); next.sections = next.sections.filter((s) => s.id !== id); return next; }
export function moveSection(doc: Doc, id: string, dir: -1 | 1): Doc {
  const next = clone(doc); const i = next.sections.findIndex((s) => s.id === id), j = i + dir;
  if (i >= 0 && j >= 0 && j < next.sections.length) { const [m] = next.sections.splice(i, 1); next.sections.splice(j, 0, m); }
  return next;
}
export function reorderSection(doc: Doc, fromId: string, toId: string): Doc {
  const next = clone(doc); const from = next.sections.findIndex((s) => s.id === fromId), to = next.sections.findIndex((s) => s.id === toId);
  if (from < 0 || to < 0 || from === to) return doc;
  const [m] = next.sections.splice(from, 1); next.sections.splice(to, 0, m);
  return next;
}
export function duplicateSection(doc: Doc, id: string): { doc: Doc; section?: SiteSection } {
  const next = clone(doc); const i = next.sections.findIndex((s) => s.id === id);
  if (i < 0) return { doc };
  const copy = clone(next.sections[i]); copy.id = uid();
  // Every item gets its own identifier, and its photo moves with it.
  const imgs: Record<string, string> = {};
  for (const [k, v] of Object.entries(copy.imgs)) if (!k.startsWith("i") || k.length < 2) imgs[k] = v;
  const fits = Object.fromEntries(Object.entries(copy.imgFit ?? {}).filter(([k]) => !k.startsWith("i") || k.length < 2));
  copy.items?.forEach((it) => {
    const old = it.id; it.id = uid();
    const url = next.sections[i].imgs["i" + old]; if (url) imgs["i" + it.id] = url;
    const fit = next.sections[i].imgFit?.["i" + old]; if (fit) fits["i" + it.id] = fit;
  });
  copy.imgs = imgs;
  if (Object.keys(fits).length) copy.imgFit = fits; else delete copy.imgFit;
  next.sections.splice(i + 1, 0, copy);
  return { doc: next, section: copy };
}

export const setDesign = <K extends keyof Doc["design"]>(doc: Doc, key: K, value: Doc["design"][K]): Doc => ({ ...doc, design: { ...doc.design, [key]: value } });
export const setFooter = <K extends keyof Doc["footer"]>(doc: Doc, key: K, value: Doc["footer"][K]): Doc => ({ ...doc, footer: { ...doc.footer, [key]: value } });
export const setSeo = (doc: Doc, key: keyof Doc["seo"], value: string | null): Doc => ({ ...doc, seo: { ...doc.seo, [key]: value } });
export const setFeature = (doc: Doc, key: keyof Doc["features"], on: boolean): Doc => ({ ...doc, features: { ...doc.features, [key]: on } });
export const setSocial = (doc: Doc, key: string, value: string): Doc => ({ ...doc, footer: { ...doc.footer, social: { ...doc.footer.social, [key]: value } } });

export const sectionName = (s: SiteSection) => (s.menu.on && s.menu.label ? s.menu.label : BLOCKS[s.type].name);
