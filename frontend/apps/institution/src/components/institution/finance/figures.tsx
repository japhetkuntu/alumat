import { cn } from "@alumni/ui";

export interface Figure { label: string; value: string; strong?: boolean }

/**
 * Three or so headline figures in one bordered panel: a row each on a phone (label left, amount right, so the whole set fits
 * one screen), side by side from `sm` up.
 */
export function Figures({ items, className }: { items: Figure[]; className?: string }) {
  return (
    <dl className={cn("grid divide-y divide-border border border-border bg-card sm:grid-cols-3 sm:divide-x sm:divide-y-0", className)}>
      {items.map((f) => (
        <div key={f.label} className="flex items-baseline justify-between gap-4 px-4 py-3.5 sm:block sm:px-5 sm:py-4">
          <dt className="text-[13px] text-muted-foreground sm:mb-1.5">{f.label}</dt>
          <dd className={cn("min-w-0 text-right text-[17px] tabular-nums sm:text-left sm:text-[21px]", f.strong ? "font-bold" : "font-semibold")}>{f.value}</dd>
        </div>
      ))}
    </dl>
  );
}
