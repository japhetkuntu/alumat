import type { SectionType } from "@alumni/site";

/**
 * The "Add a section" dialog, sorted the way people think about a page: how it opens, the story, what fills itself from the portal,
 * the people, and the practical details. The most used kinds come first in each group.
 */
export const SECTION_GROUPS: { title: string; hint: string; types: SectionType[] }[] = [
  { title: "Opening", hint: "The first thing visitors see", types: ["hero", "actions", "cta"] },
  { title: "Tell your story", hint: "Words and photos you write", types: ["text", "imagetext", "cards", "gallery", "video", "faq"] },
  { title: "Filled from your portal", hint: "Keeps itself up to date", types: ["news", "events", "stats", "services", "store", "fundraisers", "jobs", "businesses", "spotlights", "communities"] },
  { title: "People", hint: "Who you are and who supports you", types: ["leaders", "membership", "chapters", "partners"] },
  { title: "Practical", hint: "How to reach you", types: ["contact", "downloads", "social"] },
];

// A rough drawing of each layout, so people can tell the kinds apart at a glance. p = photo, t = text, b = button, n = number.
type Mark = [x: number, y: number, w: number, h: number, kind: "p" | "t" | "b" | "n"];
const row = (y: number, n: number, w: number, h: number, kind: Mark[4], gap = 6, x0 = 8): Mark[] =>
  Array.from({ length: n }, (_, i) => [x0 + i * (w + gap), y, w, h, kind] as Mark);
const lines = (x: number, y: number, ws: number[], gap = 6): Mark[] => ws.map((w, i) => [x, y + i * gap, w, 3, "t"] as Mark);

const SKETCH: Record<SectionType, Mark[]> = {
  hero: [...lines(8, 16, [44, 36], 7), ...lines(8, 32, [40, 30]), [8, 46, 22, 8, "b"], [62, 8, 50, 48, "p"]],
  actions: row(20, 4, 23, 24, "p", 5),
  cta: [[8, 14, 104, 36, "p"], ...lines(18, 26, [50]), [80, 24, 22, 10, "b"]],
  text: [[8, 10, 50, 5, "t"], ...lines(8, 22, [104, 100, 104, 70])],
  imagetext: [[8, 8, 48, 48, "p"], [64, 14, 40, 5, "t"], ...lines(64, 26, [48, 44, 46]), [64, 46, 20, 7, "b"]],
  cards: [...row(8, 3, 32, 22, "p", 4), ...row(34, 3, 26, 3, "t", 10), ...row(41, 3, 20, 3, "t", 16), ...row(48, 3, 14, 6, "b", 22)],
  gallery: [...row(8, 3, 32, 22, "p", 4), ...row(34, 3, 32, 22, "p", 4)],
  video: [[8, 8, 104, 48, "p"], [54, 26, 12, 12, "b"]],
  faq: [...[10, 22, 34, 46].flatMap((y) => [[8, y, 80, 4, "t"] as Mark, [104, y - 1, 6, 6, "t"] as Mark])],
  news: [...row(8, 3, 32, 20, "p", 4), ...row(32, 3, 30, 3, "t", 6), ...row(39, 3, 24, 3, "t", 12)],
  events: [...[8, 24, 40].flatMap((y) => [[8, y, 12, 12, "n"] as Mark, [26, y + 2, 60, 3, "t"] as Mark, [26, y + 8, 40, 3, "t"] as Mark])],
  stats: [...row(18, 3, 30, 12, "n", 7), ...row(36, 3, 22, 3, "t", 15)],
  services: [...row(8, 3, 32, 18, "p", 4), ...row(30, 3, 26, 3, "t", 10), ...row(40, 3, 14, 6, "b", 22)],
  store: [...row(8, 4, 23, 23, "p", 4), ...row(36, 4, 18, 3, "t", 9), ...row(43, 4, 10, 3, "n", 17)],
  fundraisers: [...row(8, 2, 50, 22, "p", 4), ...row(34, 2, 40, 3, "t", 14), ...row(42, 2, 50, 3, "t", 4), ...row(42, 2, 30, 3, "n", 24)],
  jobs: [...[10, 26, 42].flatMap((y) => [[8, y, 64, 4, "t"] as Mark, [8, y + 7, 40, 3, "t"] as Mark, [92, y, 20, 8, "b"] as Mark])],
  businesses: [...[10, 34].flatMap((y) => [[8, y, 14, 14, "p"] as Mark, [26, y + 2, 30, 3, "t"] as Mark, [26, y + 8, 24, 3, "t"] as Mark, [62, y, 14, 14, "p"] as Mark, [80, y + 2, 30, 3, "t"] as Mark, [80, y + 8, 24, 3, "t"] as Mark])],
  spotlights: [...row(8, 2, 50, 30, "p", 4), ...row(44, 2, 36, 3, "t", 18), ...row(51, 2, 26, 3, "t", 28)],
  communities: [...row(10, 3, 32, 30, "p", 4), ...row(46, 3, 24, 3, "t", 12)],
  leaders: [...row(10, 4, 20, 20, "p", 8, 10), ...row(36, 4, 18, 3, "t", 10, 11), ...row(43, 4, 12, 3, "t", 16, 14)],
  membership: [...row(10, 3, 32, 44, "t", 4).map(([x, y, w, h]) => [x, y, w, h, "p"] as Mark), ...row(16, 3, 20, 4, "n", 16, 14), ...row(44, 3, 20, 6, "b", 16, 14)],
  chapters: [[8, 10, 104, 5, "n"], ...[22, 32, 42, 52].map((y) => [8, y, 104, 3, "t"] as Mark)],
  partners: row(24, 5, 16, 14, "p", 6, 9),
  contact: [[8, 12, 36, 5, "t"], ...lines(8, 24, [44, 40, 48, 30], 7), [62, 8, 50, 48, "p"]],
  downloads: [...[10, 26, 42].flatMap((y) => [[8, y, 9, 11, "p"] as Mark, [22, y + 4, 60, 3, "t"] as Mark])],
  social: [...row(10, 3, 10, 10, "n", 5), [8, 26, 104, 30, "p"]],
};

const FILL: Record<Mark[4], number> = { p: 0.16, t: 0.34, b: 0.85, n: 0.6 };

export function SectionSketch({ type }: { type: SectionType }) {
  return (
    <svg viewBox="0 0 120 64" className="block h-auto w-full text-foreground" aria-hidden="true">
      <rect x="0.5" y="0.5" width="119" height="63" fill="none" stroke="currentColor" strokeOpacity="0.12" />
      {SKETCH[type].map(([x, y, w, h, k], i) => <rect key={i} x={x} y={y} width={w} height={h} fill="currentColor" fillOpacity={FILL[k]} />)}
    </svg>
  );
}
