import Link from "next/link";
import type { ReactNode } from "react";
import { FitImage, Progress } from "@alumni/ui";

export interface StripCard {
  id: string;
  href: string;
  title: string;
  image?: string | null;
  meta: string;
  /** A short state over the photo, such as "You're going". */
  tag?: string;
  /** 0 to 100, for a fundraiser with a target. */
  progress?: number;
}

/**
 * A row of photo cards on Home. On a phone it swipes sideways with the next card peeking in, and a single card
 * takes the full width; from a tablet up it is a short grid, with "See all" for the rest.
 */
export function HomeStrip({ title, href, cards, icon }: { title: string; href: string; cards: StripCard[]; icon: ReactNode }) {
  if (cards.length === 0) return null;
  const id = `home-${title.toLowerCase().replace(/\W+/g, "-")}`;
  return (
    <section aria-labelledby={id} className="space-y-3">
      <div className="flex items-center justify-between gap-3">
        <h2 id={id} className="text-[16px] font-bold text-foreground">{title}</h2>
        <Link href={href} className="py-2 text-[13.5px] font-semibold text-primary">See all</Link>
      </div>
      <ul className="-mx-4 flex snap-x snap-mandatory scroll-px-4 gap-3 overflow-x-auto px-4 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden sm:mx-0 sm:grid sm:auto-rows-fr sm:grid-cols-2 sm:overflow-visible sm:px-0 lg:grid-cols-3">
        {cards.map((c) => (
          <li key={c.id} className={`shrink-0 snap-start sm:w-auto sm:[&:nth-child(n+5)]:hidden lg:[&:nth-child(n+4)]:hidden ${cards.length === 1 ? "w-full" : "w-[80%]"}`}>
            <Link href={c.href} className="group flex h-full flex-col border border-border bg-card transition-colors hover:border-primary/40">
              <div className="relative flex h-36 items-center justify-center overflow-hidden bg-muted text-muted-foreground">
                {c.image ? <FitImage src={c.image} alt="" className="h-full w-full" /> : icon}
                {c.tag && <span className="absolute left-3 top-3 bg-card px-2 py-1 text-[12px] font-semibold text-foreground">{c.tag}</span>}
              </div>
              <div className="flex flex-1 flex-col gap-1.5 p-3.5">
                <p className="line-clamp-2 text-[15px] font-semibold leading-snug group-hover:text-primary">{c.title}</p>
                {c.progress !== undefined && <Progress value={c.progress} className="h-1.5" />}
                <p className="mt-auto line-clamp-2 text-[12.5px] text-muted-foreground">{c.meta}</p>
              </div>
            </Link>
          </li>
        ))}
      </ul>
    </section>
  );
}
