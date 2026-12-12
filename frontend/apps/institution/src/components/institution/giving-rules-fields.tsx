"use client";

import { ChoiceOption } from "@alumni/ui";
import type { AfterDeadlineRule } from "@/types";

export type GivingMode = "give" | "giveOrPledge" | "pledgeFirst";

/** The giving mode shown in the form, from the two flags a fundraiser stores. */
export function givingModeOf(allowPledges: boolean | undefined, pledgeOnly: boolean | undefined): GivingMode {
  return pledgeOnly ? "pledgeFirst" : allowPledges ? "giveOrPledge" : "give";
}

/** The two flags a fundraiser stores, from the giving mode chosen in the form. */
export function givingFlags(mode: GivingMode): { allowPledges: boolean; pledgeOnly: boolean } {
  return { allowPledges: mode !== "give", pledgeOnly: mode === "pledgeFirst" };
}

const MODES: { value: GivingMode; label: string; hint: string }[] = [
  { value: "give", label: "Give now", hint: "Members pay straight away. No pledges." },
  {
    value: "giveOrPledge", label: "Give now or pledge",
    hint: "Members can pay straight away, or pledge an amount and a date and pay later. A pledge moves no money and isn't counted in the total raised.",
  },
  {
    value: "pledgeFirst", label: "Pledge first, then pay",
    hint: "Members pledge before they can pay. Only someone with an open pledge sees the Give button, to pay it off. Monthly giving is off.",
  },
];

const AFTER_DEADLINE: { value: AfterDeadlineRule; label: string; hint: string }[] = [
  { value: "Everyone", label: "Anyone can still give", hint: "Payments carry on after the deadline as before." },
  { value: "PledgersOnly", label: "Only members paying off a pledge", hint: "Members who pledged before the deadline can still pay it off. Nobody else can give." },
  { value: "Nobody", label: "Stop all payments", hint: "Nobody can pay once the deadline has passed, including members with an open pledge." },
];

/**
 * How members give to a fundraiser and who may still pay after its deadline. New pledges always stop at the deadline,
 * and monthly gifts pause once the fundraiser stops taking gifts from everyone.
 */
export function GivingRulesFields({ idPrefix, mode, afterDeadline, onModeChange, onAfterDeadlineChange }: {
  idPrefix: string;
  mode: GivingMode;
  afterDeadline: AfterDeadlineRule;
  onModeChange: (mode: GivingMode) => void;
  onAfterDeadlineChange: (rule: AfterDeadlineRule) => void;
}) {
  const pledgeFirst = mode === "pledgeFirst";
  return (
    <div className="space-y-5">
      <fieldset className="space-y-2">
        {/* The form section around this is already titled "How members give". */}
        <legend className="sr-only">How members give</legend>
        {MODES.map((m) => (
          <ChoiceOption
            key={m.value}
            id={`${idPrefix}-mode-${m.value}`}
            name={`${idPrefix}-mode`}
            checked={mode === m.value}
            onChange={() => {
              onModeChange(m.value);
              // A pledge-first fundraiser only ever takes pledgers, so "anyone can still give" would not mean anything.
              if (m.value === "pledgeFirst" && afterDeadline === "Everyone") onAfterDeadlineChange("PledgersOnly");
            }}
            label={m.label}
            hint={m.hint}
          />
        ))}
      </fieldset>

      <fieldset className="space-y-2">
        <legend className="mb-1 text-[13px] font-semibold">After the deadline</legend>
        <p className="mb-2 text-[12.5px] text-muted-foreground">New pledges always stop at the deadline. This decides who can still pay.</p>
        {AFTER_DEADLINE.map((r) => (
          <ChoiceOption
            key={r.value}
            id={`${idPrefix}-after-${r.value}`}
            name={`${idPrefix}-after`}
            checked={afterDeadline === r.value}
            disabled={pledgeFirst && r.value === "Everyone"}
            onChange={() => onAfterDeadlineChange(r.value)}
            label={r.label}
            hint={pledgeFirst && r.value === "Everyone" ? "Not for a pledge-first fundraiser: only members with a pledge can pay." : r.hint}
          />
        ))}
      </fieldset>
    </div>
  );
}
