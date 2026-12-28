"use client";

import { useEffect, useRef, useState } from "react";

const prefersReducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Advances an index on a timer. Stands still for people who ask for less motion, and while the tab is hidden. */
function useTicker(length: number, everyMs: number) {
  const [index, setIndex] = useState(0);
  useEffect(() => {
    if (prefersReducedMotion()) return;
    const id = window.setInterval(() => {
      if (!document.hidden) setIndex((i) => (i + 1) % length);
    }, everyMs);
    return () => window.clearInterval(id);
  }, [length, everyMs]);
  return index;
}

const KINDS = ["community", "school", "church", "association", "club"];

/** The headline names whoever is reading. Screen readers get one plain sentence. */
export function HeroHeadline() {
  const i = useTicker(KINDS.length, 2600);
  const previous = (i + KINDS.length - 1) % KINDS.length;
  return (
    <h1 aria-label="Give your community a home, at no cost to your institution.">
      <span aria-hidden="true">
        Give your
        <span className="mk-hero-words">
          {KINDS.map((kind, n) => <span key={kind} data-state={n === i ? "on" : n === previous ? "off" : undefined}>{kind}</span>)}
        </span>
        a home, <span className="mk-hero-accent">at no cost</span> to your institution.
      </span>
    </h1>
  );
}

const photo = (id: string) => `https://images.unsplash.com/photo-${id}?auto=format&fit=crop&crop=faces&w=520&h=680&q=78`;

const PEOPLE = [
  photo("1611432579402-7037e3e2c1e4"),
  photo("1615813967515-e1838c1c5116"),
  photo("1507152832244-10d45c7eda57"),
  photo("1563132337-f159f484226c"),
];

const ACTIVITY = [
  { initials: "KM", title: "Kofi paid his dues", detail: "GH₵200 by Mobile Money" },
  { initials: "EO", title: "Esi is coming to Homecoming", detail: "She’s bringing two classmates" },
  { initials: "YB", title: "Yaw gave to the library project", detail: "GH₵500 towards new books" },
  { initials: "AA", title: "Akosua posted a job", detail: "Accountant, Kumasi" },
  { initials: "NT", title: "Nii found his roommate", detail: "First time they’ve spoken in 14 years" },
];

/** Faces of a community, with what the product does for them arriving one line at a time. */
export function HeroScene() {
  const i = useTicker(ACTIVITY.length, 2800);
  const feed = [0, 1, 2].map((back) => ACTIVITY[(i + ACTIVITY.length - back) % ACTIVITY.length]);
  return (
    <div className="mk-scene">
      <div className="mk-scene-people" aria-hidden="true">
        {PEOPLE.map((src, n) => (
          <div key={src} className="mk-scene-face" style={{ animationDelay: `${n * 110}ms` }}>
            <img src={src} alt="" loading="eager" fetchPriority={n < 2 ? "high" : "auto"} />
          </div>
        ))}
      </div>
      <div className="mk-scene-feed" role="img" aria-label="Examples of activity in a community: a member paying dues, another signing up for Homecoming, a donation to a library project.">
        {feed.map((item, n) => (
          <div key={item.title} className="mk-scene-item" data-pos={n} aria-hidden="true">
            <span className="mk-scene-avatar">{item.initials}</span>
            <span className="mk-scene-text">
              <strong>{item.title}</strong>
              <span>{item.detail}</span>
            </span>
          </div>
        ))}
      </div>
      <p className="mk-scene-note">Stock photos. Names and activity are examples.</p>
    </div>
  );
}

/** Counts a typical software bill down to zero the first time it scrolls into view. Renders 0 without JavaScript. */
export function ZeroCounter() {
  const ref = useRef<HTMLSpanElement>(null);
  const [value, setValue] = useState(0);
  useEffect(() => {
    const node = ref.current;
    if (!node || prefersReducedMotion() || node.getBoundingClientRect().top < window.innerHeight) return;
    setValue(5000);
    let frame = 0;
    const observer = new IntersectionObserver(([entry]) => {
      if (!entry.isIntersecting) return;
      observer.disconnect();
      const start = performance.now();
      const step = (now: number) => {
        const p = Math.min(1, (now - start) / 1600);
        setValue(Math.round(5000 * Math.pow(1 - p, 4)));
        if (p < 1) frame = requestAnimationFrame(step);
      };
      frame = requestAnimationFrame(step);
    }, { threshold: 0.6 });
    observer.observe(node);
    return () => { observer.disconnect(); cancelAnimationFrame(frame); };
  }, []);
  return <span ref={ref} className="mk-zero-number">{value.toLocaleString("en-GH")}</span>;
}

const REVEAL = [
  ".mk-section-heading", ".mk-product-frame", ".mk-stories",
  ".mk-whatsapp-grid > div", ".mk-show", ".mk-receipt", ".mk-feature-cta",
  ".mk-pipeline-node", ".mk-wide-story-photo", ".mk-offer-heading", ".mk-setup-step", ".mk-faq",
].join(",");

/**
 * Lets sections rise into place as they are reached. Only what starts below the
 * fold is ever hidden, and only once this has run, so the page is complete without it.
 */
export function ScrollReveal() {
  useEffect(() => {
    if (prefersReducedMotion() || !("IntersectionObserver" in window)) return;
    const waiting = Array.from(document.querySelectorAll<HTMLElement>(`.marketing-site :is(${REVEAL})`))
      .filter((el) => el.getBoundingClientRect().top > window.innerHeight);
    const show = (el: Element) => {
      el.classList.remove("mk-wait");
      observer.unobserve(el);
    };
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        // Anything already scrolled past (a jump from the nav) shows at once.
        if (entry.isIntersecting || entry.boundingClientRect.top < 0) show(entry.target);
      });
    }, { rootMargin: "0px 0px -8% 0px" });
    waiting.forEach((el) => {
      const index = el.parentElement ? Array.from(el.parentElement.children).indexOf(el) : 0;
      el.style.setProperty("--mk-delay", `${(index % 6) * 70}ms`);
      el.classList.add("mk-reveal", "mk-wait");
      observer.observe(el);
    });
    const catchUp = () => waiting.forEach((el) => {
      if (el.classList.contains("mk-wait") && el.getBoundingClientRect().top < window.innerHeight * 0.92) show(el);
    });
    window.addEventListener("scroll", catchUp, { passive: true });
    return () => {
      observer.disconnect();
      window.removeEventListener("scroll", catchUp);
      waiting.forEach((el) => el.classList.remove("mk-reveal", "mk-wait"));
    };
  }, []);
  return null;
}

type ProblemStory = { icon: React.ReactNode; tab: string; title: string; desc: string; fix: string; before: React.ReactNode; after: React.ReactNode };

/** The three problems, one at a time, each with today's mess and the same job in the product side by side. */
export function ProblemStories({ items }: { items: ProblemStory[] }) {
  const [active, setActive] = useState(0);
  // Phones have no room for the two side by side, so there they are a switch.
  const [fixed, setFixed] = useState(false);
  const pick = (index: number) => { setActive(index); setFixed(false); };
  const tabs = useRef<(HTMLButtonElement | null)[]>([]);
  const onKeyDown = (event: React.KeyboardEvent) => {
    const step = event.key === "ArrowRight" ? 1 : event.key === "ArrowLeft" ? -1 : 0;
    if (!step) return;
    event.preventDefault();
    const next = (active + step + items.length) % items.length;
    pick(next);
    tabs.current[next]?.focus();
  };
  return (
    <div className="mk-stories">
      <div className="mk-story-tabs" role="tablist" aria-label="Common problems" onKeyDown={onKeyDown}>
        {items.map((item, i) => (
          <button key={item.title} ref={(node) => { tabs.current[i] = node; }} type="button" role="tab"
            id={`mk-story-tab-${i}`} aria-controls={`mk-story-${i}`} aria-selected={i === active}
            tabIndex={i === active ? 0 : -1} onClick={() => pick(i)}>
            <span aria-hidden="true">{item.icon}</span>{item.tab}
          </button>
        ))}
      </div>
      {items.map((item, i) => (
        <div key={item.title} className="mk-story" role="tabpanel" id={`mk-story-${i}`} aria-labelledby={`mk-story-tab-${i}`} hidden={i !== active}>
          <div className="mk-story-copy">
            <h3>{item.title}</h3>
            <p>{item.desc}</p>
          </div>
          <div className="mk-story-switch" role="group" aria-label="Compare">
            <button type="button" aria-pressed={!fixed} onClick={() => setFixed(false)}>Today</button>
            <button type="button" aria-pressed={fixed} onClick={() => setFixed(true)}>With AlumUnion</button>
          </div>
          <div className="mk-story-compare" data-fixed={fixed}>
            <div className="mk-story-side mk-story-before"><h4>Today</h4>{item.before}</div>
            <span className="mk-story-arrow" aria-hidden="true">→</span>
            <div className="mk-story-side mk-story-after"><h4>With AlumUnion</h4>{item.after}</div>
          </div>
          <p className="mk-story-fix">{item.fix}</p>
        </div>
      ))}
    </div>
  );
}

type ShowcaseItem = { icon: React.ReactNode; label: string; title: string; desc: string; visual: React.ReactNode };

/**
 * The features, one group at a time: a list on one side, the chosen feature shown large on the other.
 * Plays through by itself while on screen, and stops for good as soon as the visitor picks something.
 * On a phone the picture opens inside the list instead.
 */
export function FeatureShowcase({ groups }: { groups: { label: string; blurb: string; items: ShowcaseItem[] }[] }) {
  const [group, setGroup] = useState(0);
  const [item, setItem] = useState(0);
  const [auto, setAuto] = useState(false);
  const [inView, setInView] = useState(false);
  const root = useRef<HTMLDivElement>(null);
  const tabs = useRef<(HTMLButtonElement | null)[]>([]);

  useEffect(() => {
    // Not on a phone: rows opening and closing by themselves would move the page under a thumb.
    setAuto(!prefersReducedMotion() && window.matchMedia("(min-width: 1024px)").matches);
    const node = root.current;
    if (!node || !("IntersectionObserver" in window)) return;
    const observer = new IntersectionObserver(([entry]) => setInView(entry.isIntersecting), { threshold: 0.35 });
    observer.observe(node);
    return () => observer.disconnect();
  }, []);

  const pickGroup = (index: number) => { setAuto(false); setGroup(index); setItem(0); };
  const next = () => {
    if (item + 1 < groups[group].items.length) return setItem(item + 1);
    setGroup((group + 1) % groups.length);
    setItem(0);
  };
  const onKeyDown = (event: React.KeyboardEvent) => {
    const step = event.key === "ArrowRight" ? 1 : event.key === "ArrowLeft" ? -1 : 0;
    if (!step) return;
    event.preventDefault();
    const target = (group + step + groups.length) % groups.length;
    pickGroup(target);
    tabs.current[target]?.focus();
  };

  return (
    <div ref={root} className="mk-show" data-running={auto && inView}>
      <div className="mk-tabs" role="tablist" aria-label="Feature groups" onKeyDown={onKeyDown}>
        {groups.map((g, i) => (
          <button key={g.label} ref={(node) => { tabs.current[i] = node; }} type="button" role="tab"
            id={`mk-tab-${i}`} aria-controls={`mk-panel-${i}`} aria-selected={i === group}
            tabIndex={i === group ? 0 : -1} onClick={() => pickGroup(i)}>
            {g.label}
          </button>
        ))}
      </div>
      {groups.map((g, gi) => (
        <div key={g.label} className="mk-tab-panel" role="tabpanel" id={`mk-panel-${gi}`} aria-labelledby={`mk-tab-${gi}`} hidden={gi !== group}>
          <p className="mk-tab-blurb">{g.blurb}</p>
          <div className="mk-show-grid">
            <ul className="mk-show-list">
              {g.items.map((f, fi) => {
                const open = gi === group && fi === item;
                return (
                  <li key={f.title} data-open={open}>
                    <button type="button" aria-expanded={open} onClick={() => { setAuto(false); setItem(fi); }}>
                      <span className="mk-show-icon" aria-hidden="true">{f.icon}</span>
                      <span className="mk-show-name"><small>{f.label}</small>{f.title}</span>
                    </button>
                    <div className="mk-show-body" hidden={!open}>
                      <p>{f.desc}</p>
                      <div className="mk-show-inline">{f.visual}</div>
                      {auto && open && <i className="mk-show-progress" aria-hidden="true" onAnimationEnd={next} />}
                    </div>
                  </li>
                );
              })}
            </ul>
            {gi === group && (
              <div className="mk-show-stage" aria-hidden="true">
                <div className="mk-show-visual" key={item}>{g.items[item].visual}</div>
              </div>
            )}
          </div>
        </div>
      ))}
    </div>
  );
}
