"use client";

import * as React from "react";
import { cn } from "../lib/utils";

/** A titled group of fields inside a long form, so a form with many fields reads as a few clear parts. */
export function FormSection({
  title, hint, children, className,
}: { title: string; hint?: string; children: React.ReactNode; className?: string }) {
  return (
    <section className={cn("space-y-4 border-t border-border pt-5 first:border-t-0 first:pt-0", className)}>
      <div>
        <h3 className="text-[14px] font-bold leading-tight">{title}</h3>
        {hint && <p className="mt-0.5 text-[13px] leading-relaxed text-muted-foreground">{hint}</p>}
      </div>
      {children}
    </section>
  );
}

/** One yes/no choice: the whole row is the tap target, with the effect spelled out underneath. */
/** One of a set of mutually exclusive choices, laid out like {@link CheckOption}. Give every option in the set the same `name`. */
export function ChoiceOption({
  id, name, checked, onChange, label, hint, disabled,
}: { id: string; name: string; checked: boolean; onChange: () => void; label: string; hint?: string; disabled?: boolean }) {
  return (
    <label htmlFor={id} aria-disabled={disabled || undefined} className="flex cursor-pointer items-start gap-3 aria-disabled:cursor-not-allowed aria-disabled:opacity-60 border border-border bg-card p-3 transition-colors hover:bg-muted/40 has-[:checked]:border-primary/50 has-[:checked]:bg-primary/5">
      <input
        id={id}
        type="radio"
        name={name}
        checked={checked}
        disabled={disabled}
        onChange={onChange}
        className="mt-0.5 size-4 shrink-0 accent-[var(--primary)]"
      />
      <span className="min-w-0">
        <span className="block text-[14px] font-semibold leading-snug">{label}</span>
        {hint && <span className="mt-0.5 block text-[13px] leading-relaxed text-muted-foreground">{hint}</span>}
      </span>
    </label>
  );
}

export function CheckOption({
  id, checked, onChange, label, hint, disabled,
}: { id: string; checked: boolean; onChange: (v: boolean) => void; label: string; hint?: string; disabled?: boolean }) {
  return (
    <label htmlFor={id} aria-disabled={disabled || undefined} className="flex cursor-pointer items-start gap-3 aria-disabled:cursor-not-allowed aria-disabled:opacity-60 border border-border bg-card p-3 transition-colors hover:bg-muted/40 has-[:checked]:border-primary/50 has-[:checked]:bg-primary/5">
      <input
        id={id}
        type="checkbox"
        checked={checked}
        disabled={disabled}
        onChange={(e) => onChange(e.target.checked)}
        className="mt-0.5 size-4 shrink-0 accent-[var(--primary)]"
      />
      <span className="min-w-0">
        <span className="block text-[14px] font-semibold leading-snug">{label}</span>
        {hint && <span className="mt-0.5 block text-[13px] leading-relaxed text-muted-foreground">{hint}</span>}
      </span>
    </label>
  );
}
