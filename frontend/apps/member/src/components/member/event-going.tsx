"use client";

import { useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { ChevronRight, Dialog, DialogContent, DialogHeader, DialogTitle, UserAvatar } from "@alumni/ui";
import { useCohortPhrase, useFeatures, useNavTheme } from "@/components/member/member-layout";
import { getEventAttendees, type EventAttendees } from "@/lib/member-api";
import type { AlumniEvent } from "@/types";

/** Who is going, or undefined while that is unknown, can't be told, or isn't shown here: names are part of the directory, so they go when it is off. */
export function useEventAttendees(event: AlumniEvent | undefined): EventAttendees | undefined {
  const directoryOn = useFeatures().enabled("Directory");
  const { data } = useQuery({
    queryKey: ["event-attendees", event?.id],
    queryFn: () => getEventAttendees(event!.id),
    enabled: directoryOn && !!event && event.rsvpCount > 0 && event.status !== "Cancelled",
    retry: false,
  });
  return data && data.people.length > 0 ? data : undefined;
}

/** "Kwesi, Esther and 23 others are going", from the people who can be named and the seats taken. */
export function goingSentence({ total, people }: EventAttendees, me: boolean, past: boolean): string {
  const names = [...(me ? ["You"] : []), ...people.slice(0, 2).map((p) => p.name.split(" ")[0])];
  const others = Math.max(0, total - names.length);
  const alone = names.length === 1 && others === 0 && !me;
  const verb = past ? (alone ? "was there" : "were there") : alone ? "is going" : "are going";
  if (others > 0) return `${names.join(", ")} and ${others} ${others === 1 ? "other" : "others"} ${verb}`;
  if (names.length === 1) return `${names[0]} ${verb}`;
  return `${names.slice(0, -1).join(", ")} and ${names[names.length - 1]} ${verb}`;
}

/** Faces and names under an event's title. Opens the full list, where each person leads to the directory. */
export function EventGoing({ attendees, me, past }: { attendees: EventAttendees; me: boolean; past: boolean }) {
  const [open, setOpen] = useState(false);
  const cohort = useCohortPhrase();
  const isCommunity = useNavTheme().data?.organizationType === "Community";
  const { people, total } = attendees;
  // Photos first: a face says more than initials.
  const faces = [...people].sort((a, b) => Number(!!b.photoUrl) - Number(!!a.photoUrl)).slice(0, 4);
  const unnamed = total - people.length - (me ? 1 : 0);

  return (
    <>
      <button type="button" onClick={() => setOpen(true)} aria-haspopup="dialog"
        className="mt-4 flex min-h-11 w-full items-center gap-3 border-y border-border py-3 text-left transition-colors hover:border-foreground/40 sm:w-auto sm:pr-2">
        <span className="flex shrink-0 -space-x-2" aria-hidden>
          {faces.map((p) => <UserAvatar key={p.id} src={p.photoUrl} name={p.name} size="sm" className="ring-2 ring-background" />)}
        </span>
        <span className="min-w-0 flex-1 text-[14px] font-medium">{goingSentence(attendees, me, past)}</span>
        <ChevronRight size={16} className="shrink-0 text-muted-foreground" aria-hidden />
      </button>

      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="max-w-md" aria-describedby={undefined}>
          <DialogHeader><DialogTitle>{past ? "Who was there" : "Who's going"}</DialogTitle></DialogHeader>
          <ul className="mt-2 max-h-[60dvh] divide-y divide-border overflow-y-auto">
            {people.map((p) => (
              <li key={p.id}>
                <Link href={`/directory?search=${encodeURIComponent(p.name)}`} className="flex min-h-14 items-center gap-3 py-2 pr-1 transition-colors hover:text-primary">
                  <UserAvatar src={p.photoUrl} name={p.name} />
                  <span className="min-w-0 flex-1">
                    <span className="block text-[14.5px] font-medium break-words">{p.name}</span>
                    {!isCommunity && p.graduationYear ? <span className="block text-[13px] text-muted-foreground">{cohort.of(p.graduationYear)}</span> : null}
                  </span>
                  <ChevronRight size={16} className="shrink-0 text-muted-foreground" aria-hidden />
                </Link>
              </li>
            ))}
          </ul>
          {unnamed > 0 && <p className="mt-3 text-[13px] text-muted-foreground">and {unnamed} more</p>}
        </DialogContent>
      </Dialog>
    </>
  );
}
