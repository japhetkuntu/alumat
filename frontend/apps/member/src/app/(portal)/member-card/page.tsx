"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { QRCodeSVG } from "qrcode.react";
import { ArrowLeft, Button, CardSkeleton, LoadError, UserAvatar } from "@alumni/ui";
import { useCohortPhrase, useNavTheme } from "@/components/member/member-layout";
import { getMemberCardToken, getMyProfile } from "@/lib/member-api";
import { handleApiError } from "@/lib/api-client";

const MINUTE = 60_000;
/** The server makes a code good for ten minutes; one older than this is taken down rather than left on screen to fail at the gate. */
const CODE_LASTS = 9 * MINUTE;

/** The QR that opens this community's own check page. Renewed well inside its ten minutes, and whenever the member comes back to the tab. */
function CardCode() {
  const { data: token, dataUpdatedAt, error, isFetching, refetch } = useQuery({
    queryKey: ["m-card-token"],
    queryFn: getMemberCardToken,
    refetchInterval: 4 * MINUTE,
    refetchOnWindowFocus: "always",
    refetchOnMount: "always",
    staleTime: 0,
    gcTime: 0,
    retry: false,
  });
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const tick = () => setNow(Date.now());
    const timer = window.setInterval(tick, 15_000);
    document.addEventListener("visibilitychange", tick);
    return () => { window.clearInterval(timer); document.removeEventListener("visibilitychange", tick); };
  }, []);

  if (token && now - dataUpdatedAt < CODE_LASTS) {
    return (
      <QRCodeSVG value={`${window.location.origin}/verify-member#${token}`} level="M" marginSize={2} bgColor="#ffffff" fgColor="#000000"
        title="Code to check this membership" className="h-auto w-full"
        // The site outlines every svg in the text colour, which would paint white lines over the code.
        style={{ stroke: "none" }} />
    );
  }
  return (
    <div className="flex aspect-square flex-col items-center justify-center gap-4 p-4 text-center text-[14px] text-neutral-700" role="status">
      {isFetching ? "Getting your code…" : (
        <>
          <p>{error ? handleApiError(error) : "Your code has expired. Check your connection and get a new one."}</p>
          <Button size="sm" onClick={() => void refetch()}>Get a new code</Button>
        </>
      )}
    </div>
  );
}

/** The member's card: something to show at a gate. Anyone can scan it to check the membership is real. */
export default function MemberCardPage() {
  const cohort = useCohortPhrase();
  const { data: theme } = useNavTheme();
  const { data: profile, isLoading, isError, refetch } = useQuery({ queryKey: ["m-profile"], queryFn: getMyProfile });

  if (isLoading) return <div className="mx-auto max-w-[380px] p-4 sm:p-6"><CardSkeleton /></div>;
  if (isError || !profile) return <div className="p-4 sm:p-6"><LoadError onRetry={() => refetch()} /></div>;

  const name = `${profile.firstName} ${profile.lastName ?? ""}`.trim();
  const community = theme?.displayName;
  const mark = theme?.iconUrl || theme?.logoUrl;
  const year = theme?.organizationType !== "Community" && profile.graduationYear && profile.graduationYear > 0 ? cohort.of(profile.graduationYear) : null;
  const line = [year, profile.departmentName].filter(Boolean).join(" · ");

  return (
    <div className="mx-auto w-full max-w-[412px] p-4 sm:p-6">
      <Link href="/dashboard" className="mb-4 inline-flex min-h-11 items-center gap-2 text-[14px] font-medium text-muted-foreground hover:text-foreground">
        <ArrowLeft size={15} aria-hidden /> Home
      </Link>
      <section aria-label="Member card" className="p-5 text-white sm:p-6" style={{ background: "var(--brand-primary-dark, var(--primary))" }}>
        <div className="flex items-center gap-3">
          {mark && <img src={mark} alt="" className="h-9 w-9 shrink-0 bg-white object-contain p-0.5" />}
          <p className="min-w-0 text-[14px] font-semibold leading-snug break-words">{community}</p>
        </div>
        <div className="mt-5 flex items-center gap-4">
          <UserAvatar src={profile.profilePictureUrl} name={name} size="xl" className="shrink-0 bg-white" />
          <div className="min-w-0">
            <h1 className="text-[20px] font-bold leading-tight break-words" style={{ marginBottom: 0, color: "white" }}>{name}</h1>
            {line && <p className="mt-1 text-[13.5px] text-white/80 break-words">{line}</p>}
            {profile.memberNumber && <p className="mt-1.5 text-[14px] font-semibold tabular-nums break-all">{profile.memberNumber}</p>}
          </div>
        </div>
        <div className="mt-5 bg-white"><CardCode /></div>
        <p className="mt-4 text-center text-[13px] text-white/80">Scan with any phone camera to check this membership</p>
      </section>
    </div>
  );
}
