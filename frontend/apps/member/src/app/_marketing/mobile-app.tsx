"use client";

import { useEffect, useRef, useState } from "react";

/** Real screens from the Flutter app, signed in to a made-up demo community. */
const SCREENS = [
  { id: "home", label: "Home", title: "Everything that needs you", text: "Dues to pay, events coming up and your member number, on the first screen.", alt: "The app's home screen with a member card, annual dues and a Pay button." },
  { id: "give", label: "Give", title: "Pay dues and give", text: "See what is due and how many have paid. Pay by Mobile Money or card.", alt: "The Give screen listing annual dues and a library fundraiser." },
  { id: "card", label: "Member card", title: "A member card that checks itself", text: "Anyone can point a phone camera at it to confirm the membership.", alt: "A member card with a photo, member number and QR code." },
  { id: "events", label: "Events", title: "Know what is coming up", text: "Reunions, talks and meetings by month, with the ones you are going to marked.", alt: "A list of upcoming events grouped by month." },
  { id: "chats", label: "Chats", title: "Talk to people you know", text: "Private chats with the members you have connected with.", alt: "A list of chats with other members." },
];

export function MobileApp() {
  const [active, setActive] = useState(0);
  // The screens turn by themselves until the visitor picks one.
  const [auto, setAuto] = useState(true);
  const [seen, setSeen] = useState(false);
  const stage = useRef<HTMLDivElement>(null);
  const swipeFrom = useRef<number | null>(null);

  useEffect(() => {
    const node = stage.current;
    if (!node) return;
    const observer = new IntersectionObserver(([entry]) => setSeen(entry.isIntersecting), { threshold: 0.4 });
    observer.observe(node);
    return () => observer.disconnect();
  }, []);

  const show = (index: number) => {
    setAuto(false);
    setActive((index + SCREENS.length) % SCREENS.length);
  };

  return (
    <section id="app" className="mk-app" aria-labelledby="app-title">
      <div className="mk-wrap mk-app-grid">
        <div className="mk-app-intro">
          <h2 id="app-title">The AlumUnion app is coming to iPhone and Android.</h2>
          <p>Members find their community, sign in, and see it in its own colours.</p>
        </div>

        <div ref={stage} className="mk-app-stage">
          <div
            className="mk-app-phone"
            onPointerDown={event => { swipeFrom.current = event.clientX; }}
            onPointerUp={event => {
              const moved = swipeFrom.current === null ? 0 : event.clientX - swipeFrom.current;
              swipeFrom.current = null;
              if (Math.abs(moved) > 40) show(active + (moved < 0 ? 1 : -1));
            }}
          >
            {SCREENS.map((screen, index) => (
              <img key={screen.id} src={`/marketing/app/${screen.id}.jpg`} alt={index === active ? screen.alt : ""} aria-hidden={index !== active}
                width={640} height={1391} loading="lazy" draggable={false} data-active={index === active || undefined} />
            ))}
          </div>
        </div>

        <div className="mk-app-side">
          <ul className="mk-app-list" data-auto={auto || undefined} data-playing={(auto && seen) || undefined}>
            {SCREENS.map((screen, index) => (
              <li key={screen.id}>
                <button type="button" aria-pressed={index === active} onClick={() => show(index)}>
                  <span className="mk-app-label">{screen.label}</span>
                  <span className="mk-app-title">{screen.title}</span>
                  <span className="mk-app-text">{screen.text}</span>
                  {auto && index === active && <span className="mk-app-progress" aria-hidden="true" onAnimationEnd={() => setActive((active + 1) % SCREENS.length)} />}
                </button>
              </li>
            ))}
          </ul>
          <p className="mk-app-caption" aria-live="polite">{SCREENS[active].text}</p>
        </div>

        <p className="mk-app-note">Not in the app stores yet. Until then, members use AlumUnion in their phone&apos;s browser. Screens show a demo community.</p>
      </div>
    </section>
  );
}
