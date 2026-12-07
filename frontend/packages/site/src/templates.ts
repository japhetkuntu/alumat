import { MENU_DEFAULT } from "./blocks";
import { uid } from "./id";
import { STOCK } from "./photos";
import type { Background, SectionType, SiteBrand, SiteDocument, SiteItem, SiteLink, SiteSection, Spacing } from "./types";

export interface TemplateContext { brand: SiteBrand; /** "community" for non-alumni organisations; changes a few words only. */ kind?: "alumni" | "community" }

export interface TemplateInfo { key: string; name: string; description: string; vibe: boolean; font: SiteDocument["design"]["font"]; corners: string }

export const TEMPLATES: TemplateInfo[] = [
  { key: "vibrant", name: "Modern", description: "A full-colour opening, big photos and clean, flat cards.", vibe: true, font: "vibrant", corners: "14px" },
  { key: "journal", name: "Simple", description: "A calm letter from home: plain words, clear choices, big story photos.", vibe: false, font: "journal", corners: "0px" },
  { key: "campus", name: "Institution", description: "A rotating photo banner, quick links, news and events, a video and your social pages. Made for an alumni office.", vibe: false, font: "campus", corners: "6px" },
  { key: "classic", name: "Classic", description: "Calm and square-cornered, like a well-kept journal.", vibe: false, font: "heritage", corners: "6px" },
];

const none: SiteLink = { t: "none" };

export function newSection(type: SectionType, variant: string, props: Record<string, string> = {}, extra: Partial<SiteSection> = {}): SiteSection {
  return {
    id: uid(), type, variant, bg: "plain", space: "n", hidden: false, count: 3,
    menu: { on: type in MENU_DEFAULT, label: MENU_DEFAULT[type] ?? "" },
    props, imgs: {}, links: {}, ...extra,
  };
}

const item = (fields: Record<string, string>, links: Record<string, SiteLink> = {}): SiteItem => ({ id: uid(), fields, links });
const sec = (type: SectionType, variant: string, props: Record<string, string>, bg: Background = "plain", extra: Partial<SiteSection> = {}, space: Spacing = "n") =>
  newSection(type, variant, props, { bg, space, ...extra });

// Words that name the association rather than the school: "KNUST Alumni Association" is about KNUST.
const ORG = String.raw`(?:alumni|alumnae|association|society|union|portal|network|community|club|foundation|chapter|old\s+(?:students|boys|girls)'?)`;

/**
 * The school's own name inside the association's name, for "Once a … graduate". Only words at either end are taken off, so
 * "Demo Alumni Portal" gives "Demo" and "Alumni Association of the University of Ghana" gives "University of Ghana". If the
 * name is only such words, or they sit in the middle where taking them out would leave nonsense, it gives null and the line
 * is written without a name.
 */
export function schoolName(name: string): string | null {
  const original = name.replace(/\s+/g, " ").trim();
  let s = original;
  const tail = new RegExp(String.raw`(?:[\s,&-]+(?:and\s+)?${ORG})$`, "i");
  const head = new RegExp(String.raw`^(?:the\s+)?(?:${ORG}[\s,&-]+(?:and\s+)?)+(?:of|for)\s+`, "i");
  for (let prev = ""; prev !== s;) { prev = s; s = s.replace(tail, "").replace(/[\s,&-]+$/, "").trim(); }
  s = s.replace(head, "").replace(/^the\s+/i, "").trim();
  if (!s || new RegExp(String.raw`^${ORG}$`, "i").test(s)) return null;
  // An association word still in the middle ("Old Students Union of Accra Academy" style) means we cannot tell where the school's name is.
  if (new RegExp(String.raw`\b${ORG}\b`, "i").test(s)) return null;
  return s;
}

/** "a" or "an" for the name that follows, by how it sounds: "a KNUST", "a UMaT", "an MIT", "an Accra Academy", "a University". */
export function article(word: string): "a" | "an" {
  const first = word.split(/\s/)[0];
  // Two or more capitals reads as letters (KNUST, UMaT, MIT), so it goes by the sound of the first letter's name.
  if (/[A-Z].*[A-Z]/.test(first)) return /^[AEFHILMNORSX]/.test(first) ? "an" : "a";
  if (/^(uni|use|usu|eu|one|once)/i.test(first)) return "a";
  if (/^(hour|honou?r|heir)/i.test(first)) return "an";
  return /^[aeiou]/i.test(first) ? "an" : "a";
}

/** A starting page for an institution. Every word is plain and honest, nothing here invents a person, a number or a quote. */
export function buildTemplate(key: string, ctx: TemplateContext): SiteDocument {
  const info = TEMPLATES.find((t) => t.key === key) ?? TEMPLATES[0];
  if (info.key === "journal") return buildSimple(info, ctx);
  if (info.key === "campus") return buildInstitution(info, ctx);
  const community = ctx.kind === "community";
  const school = schoolName(ctx.brand.name);

  const hero = sec("hero", "split", {
    heading: community ? `A community that looks out for its own,` : school ? `Once ${article(school)} ${school} graduate,` : "Once a graduate,",
    heading2: community ? "and for each other." : "always part of the family.",
    body: ctx.brand.tagline?.trim() || (community ? "Meet members, find events near you and give back together." : "Reconnect with your classmates, find events near you and give back to the place that shaped you."),
    b1: community ? "Join us" : "Join the community", b2: "See what is on",
  }, info.vibe ? "brand" : "plain", { imgs: { main: STOCK.hero }, links: { b1: { t: "join" }, b2: { t: "none" } }, menu: { on: false, label: "" } });

  const actions = newSection("actions", "bar", {}, {
    bg: "plain", space: "c", menu: { on: false, label: "" },
    items: [
      item({ label: community ? "Join us" : "Join the community", hint: "Create your profile" }, { go: { t: "join" } }),
      item({ label: "Pay dues or give", hint: "Support your family" }, { go: { t: "portal", v: "contributions" } }),
      item({ label: "Update your details", hint: "Stay in touch" }, { go: { t: "portal", v: "profile" } }),
      item({ label: "Member sign in", hint: "Directory, events, jobs" }, { go: { t: "signin" } }),
    ],
  });
  const stats = sec("stats", "row", {}, "tint", {}, "c");

  const steps = sec("cards", "steps", { heading: `Your ${community ? "community" : "alumni family"} in three steps` }, "tint", {
    items: [
      item({ title: "Join", text: community ? "Create your profile. It takes two minutes." : "Make your profile and confirm your graduating year. It takes two minutes.", btn: "Join now" }, { btn: { t: "join" } }),
      item({ title: "Connect", text: "Find members near you and come to the next event.", btn: "See events" }, { btn: none }),
      item({ title: "Give back", text: "Mentor someone, back a good cause or hire from your own network.", btn: "Ways to give" }, { btn: none }),
    ],
  });
  steps.items!.forEach((it, i) => { steps.imgs["i" + it.id] = STOCK.steps[i]; });

  const services = sec("services", "cards", { heading: "Services for members" });
  const store = sec("store", "grid", { heading: "The store" }, "tint", { count: 4 });
  const fundraisers = sec("fundraisers", "cards", { heading: "Fundraisers you can back" }, info.vibe ? "brand" : "plain");
  const news = sec("news", info.vibe ? "grid" : "list", { heading: "News" });
  const spotlights = sec("spotlights", "cards", { heading: "Member spotlights" });
  const events = sec("events", "list", { heading: "Coming up" }, "tint");
  const jobs = sec("jobs", "list", { heading: "Opportunities" });
  const businesses = sec("businesses", "cards", { heading: "Member businesses" }, "tint");
  const communities = sec("communities", "cards", { heading: "Communities" });
  const cta = sec("cta", "band", { heading: community ? "Not a member yet?" : "Not a member yet?", body: "It takes two minutes to join.", b1: "Join now" }, "brand", { links: { b1: { t: "join" } }, menu: { on: false, label: "" } });

  // The buttons that point at a section on this page, wired once the sections exist.
  hero.links.b2 = { t: "anchor", v: events.id };
  steps.items![1].links.btn = { t: "anchor", v: events.id };
  steps.items![2].links.btn = { t: "anchor", v: fundraisers.id };

  const sections = info.vibe
    ? [hero, actions, stats, steps, services, store, fundraisers, news, spotlights, events, jobs, businesses, communities, cta]
    : [hero, actions, stats, services, news, spotlights, events, store, fundraisers, jobs, businesses, communities, cta];

  return {
    schemaVersion: 1,
    template: info.key,
    design: { useBrand: true, primary: null, logoUrl: null, name: null, font: info.font, corners: info.corners, dark: false, vibe: info.vibe, headerStyle: "solid", sticky: false },
    sections,
    footer: { text: ctx.brand.tagline ?? null, email: null, phone: null, addr: null, menu: true, style: "dark", credit: true, social: {} },
    seo: { title: null, description: null, shareImage: null },
    features: { Services: true, Store: true, Fundraisers: true, Jobs: true, Businesses: true, Communities: true },
  };
}

/** Change the look only. The sections, words and photos stay exactly as they are. */
export function applyLook(doc: SiteDocument, key: string): SiteDocument {
  const info = TEMPLATES.find((t) => t.key === key);
  if (!info) return doc;
  return { ...doc, template: info.key, design: { ...doc.design, font: info.font, corners: info.corners, vibe: info.vibe } };
}

/** The Simple look: a plain opening, three clear things to do, then stories. Nothing here invents a person, a number or a quote. */
function buildSimple(info: TemplateInfo, ctx: TemplateContext): SiteDocument {
  const community = ctx.kind === "community";
  const school = schoolName(ctx.brand.name);
  const hero = sec("hero", "intro", {
    heading: community ? "A community that looks out for its own" : "A lifelong community",
    body: ctx.brand.tagline?.trim() || (community
      ? "This page is your home. Meet members, find events near you and give back together."
      : `As ${school ? `${article(school)} ${school}` : "a"} graduate you are part of a community shaping the world. This page is your home: reconnect, ask for help, or help advance our work.`),
    b1: community ? "Join us" : "Join the community", b2: "Member sign in",
  }, "tint", { imgs: { bg: STOCK.campus }, links: { b1: { t: "join" }, b2: { t: "signin" } }, menu: { on: false, label: "" } }, "r");

  const boxes = sec("cards", "plain", { heading: "What would you like to do?" }, "plain", {
    items: [
      item({ title: "Stay connected", text: "Find classmates and members near you, and join groups that share your interests.", btn: "Open the directory" }, { btn: { t: "portal", v: "directory" } }),
      item({ title: "Update your details", text: "Keep your record current so we can reach you with news and events.", btn: "Update profile" }, { btn: { t: "portal", v: "profile" } }),
      item({ title: "Get involved", text: "Mentor someone, hire from your own network or support a good cause.", btn: "Ways to give" }, { btn: { t: "portal", v: "contributions" } }),
    ],
  });

  const spotlights = sec("spotlights", "cards", { heading: community ? "Member stories" : "Alumni stories" });
  const news = sec("news", "grid", { heading: "News" }, "tint");
  const events = sec("events", "list", { heading: "Coming up" });
  const services = sec("services", "cards", { heading: "Services for members" }, "tint");
  const store = sec("store", "grid", { heading: "The store" }, "plain", { count: 4 });
  const fundraisers = sec("fundraisers", "cards", { heading: "Fundraisers you can back" }, "tint");
  const jobs = sec("jobs", "list", { heading: "Opportunities" });
  const businesses = sec("businesses", "cards", { heading: "Member businesses" }, "tint");
  const communities = sec("communities", "cards", { heading: "Communities" });
  const cta = sec("cta", "band", { heading: "Not a member yet?", body: "It takes two minutes to join.", b1: "Join now" }, "brand", { links: { b1: { t: "join" } }, menu: { on: false, label: "" } });

  return {
    schemaVersion: 1, template: info.key,
    design: { useBrand: true, primary: null, logoUrl: null, name: null, font: info.font, corners: info.corners, dark: false, vibe: false, headerStyle: "solid", sticky: false },
    sections: [hero, boxes, spotlights, news, events, services, store, fundraisers, jobs, businesses, communities, cta],
    footer: { text: ctx.brand.tagline ?? null, email: null, phone: null, addr: null, menu: true, style: "light", credit: true, social: {} },
    seo: { title: null, description: null, shareImage: null },
    features: { Services: true, Store: true, Fundraisers: true, Jobs: true, Businesses: true, Communities: true },
  };
}

/** The Institution look, for an alumni office: a banner of photos, the few things people come to do, then news and events, a video, downloads and social pages. Empty places (the video, downloads) are there to fill and stay hidden from visitors until they are. */
function buildInstitution(info: TemplateInfo, ctx: TemplateContext): SiteDocument {
  const community = ctx.kind === "community";
  const slideList = [
    item({ title: community ? `Welcome to ${ctx.brand.name}` : `Welcome home, ${ctx.brand.name}`, text: ctx.brand.tagline?.trim() || "Stay connected to the people and the place that shaped you." }, { go: { t: "join" } }),
    item({ title: "Come to the next gathering", text: "Reunions, talks and meet-ups, near you and online." }, { go: { t: "portal", v: "events" } }),
    item({ title: "Give back", text: "Mentor someone, hire from your network or back a good cause." }, { go: { t: "portal", v: "contributions" } }),
  ];
  const hero = sec("hero", "slides", { heading: "", body: "", b1: "", b2: "" }, "plain", { items: slideList, menu: { on: false, label: "" } }, "c");
  [STOCK.hero, STOCK.campus, STOCK.toss].forEach((u, i) => { hero.imgs["i" + slideList[i].id] = u; });

  const actions = newSection("actions", "bar", {}, {
    bg: "plain", space: "c", menu: { on: false, label: "" },
    items: [
      item({ label: community ? "Join us" : "Register as an alumnus", hint: "Create your profile" }, { go: { t: "join" } }),
      item({ label: "Job opportunities", hint: "Posted by members" }, { go: { t: "portal", v: "jobs" } }),
      item({ label: "Pay dues or give", hint: "Support your family" }, { go: { t: "portal", v: "contributions" } }),
      item({ label: "Member sign in", hint: "Directory, events, jobs" }, { go: { t: "signin" } }),
    ],
  });
  const spotlights = sec("spotlights", "cards", { heading: community ? "Member of the month" : "Alumni in the spotlight" }, "tint");
  const news = sec("news", "list", { heading: "Stories" });
  const events = sec("events", "list", { heading: "Programmes and events" }, "tint");
  const video = sec("video", "wide", { heading: "Watch", body: "", url: "" });
  const downloads = sec("downloads", "list", { heading: "Newsletters and downloads" }, "tint", { items: [] });
  const social = sec("social", "follow", { heading: "Follow us", body: "Stay close to what is happening between events.", fb: "" });
  const leaders = sec("leaders", "row", { heading: community ? "Our leaders" : "Alumni executives" }, "tint", { items: [], menu: { on: false, label: "" } });
  const chapters = sec("chapters", "table", { heading: "Chapters" }, "plain", { items: [], menu: { on: false, label: "" } });
  const services = sec("services", "cards", { heading: "Services for members" }, "tint");
  const store = sec("store", "grid", { heading: "The store" }, "plain", { count: 4 });
  const fundraisers = sec("fundraisers", "cards", { heading: "Fundraisers you can back" }, "tint");
  const jobs = sec("jobs", "list", { heading: "Opportunities" }, "plain", { menu: { on: false, label: "" } });
  const businesses = sec("businesses", "cards", { heading: "Member businesses" }, "tint", { menu: { on: false, label: "" } });
  const communities = sec("communities", "cards", { heading: "Communities" }, "plain", { menu: { on: false, label: "" } });
  const contact = sec("contact", "split", { heading: "Contact us", addr: "", mail: "", tel: "" }, "tint", { imgs: { map: STOCK.campus } });

  return {
    schemaVersion: 1, template: info.key,
    design: { useBrand: true, primary: null, logoUrl: null, name: null, font: info.font, corners: info.corners, dark: false, vibe: false, headerStyle: "solid", sticky: true },
    sections: [hero, actions, spotlights, news, events, video, downloads, social, leaders, chapters, services, store, fundraisers, jobs, businesses, communities, contact],
    footer: { text: ctx.brand.tagline ?? null, email: null, phone: null, addr: null, menu: true, style: "dark", credit: true, social: {} },
    seo: { title: null, description: null, shareImage: null },
    features: { Services: true, Store: true, Fundraisers: true, Jobs: true, Businesses: true, Communities: true },
  };
}
