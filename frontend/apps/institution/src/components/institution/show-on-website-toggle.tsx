"use client";

import Link from "next/link";
import { toast } from "sonner";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { cn, ExternalLink, Globe } from "@alumni/ui";
import { getInstitutionProfile, updateCampaignWebsite } from "@/lib/institution-api";
import { handleApiError } from "@/lib/api-client";
import { buildMemberPortalShareUrl } from "@/lib/member-portal-share";
import type { Campaign } from "@/types";

/**
 * Lists a fundraiser or a year of dues on the institution's website. Members sign in to pay; for a fundraiser, guests
 * give without an account. Only a SuperAdmin can change it, and a community's own fundraiser never goes public.
 */
export function ShowOnWebsiteToggle({ campaign, isSuperAdmin, compact }: {
  campaign: Campaign; isSuperAdmin: boolean; compact?: boolean;
}) {
  const qc = useQueryClient();
  // The member site's address, so "Open its page" leaves this admin portal for the page visitors see.
  const { data: institution } = useQuery({ queryKey: ["institution-profile"], queryFn: getInstitutionProfile });
  const memberPortalUrl = institution?.memberPortalUrl;
  const isDues = !!campaign.isMembershipCampaign;
  const on = !!campaign.showOnWebsite;
  const privateToCommunity = !!campaign.communityId;
  const closed = campaign.status !== "Active";
  const canChange = isSuperAdmin && !privateToCommunity;
  const pageUrl = buildMemberPortalShareUrl(`/give/${campaign.id}`, memberPortalUrl);

  const mut = useMutation({
    mutationFn: (next: boolean) => updateCampaignWebsite(campaign.id, next),
    onSuccess: (updated) => {
      qc.setQueryData(["admin-campaign", campaign.id], updated);
      qc.invalidateQueries({ queryKey: ["admin-campaigns"] });
      qc.invalidateQueries({ queryKey: ["admin-campaign", campaign.id] });
      toast.success(updated.showOnWebsite ? "It's on your website now" : "Taken off your website");
    },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const hint = privateToCommunity
    ? "This fundraiser belongs to a community, so it stays private to that community."
    : !isSuperAdmin
      ? "Only a super admin can change what your website shows."
      : isDues
        ? "Visitors see the amount and sign in to pay. Not a member yet? They can join from there."
        : "Members sign in to give; anyone else can give without an account.";

  return (
    <div className={cn("flex items-start gap-3", compact ? "" : "border border-border bg-card p-4 sm:p-5")}>
      <Globe size={18} className="mt-0.5 shrink-0 text-muted-foreground" aria-hidden="true" />
      <div className="min-w-0 flex-1">
        <div className="flex items-center justify-between gap-3">
          <label htmlFor={`web-${campaign.id}`} className={cn("font-semibold", compact ? "text-[13px]" : "text-sm", canChange && "cursor-pointer")}>
            Show on your website
          </label>
          <button
            id={`web-${campaign.id}`}
            type="button"
            role="switch"
            aria-checked={on}
            disabled={!canChange || mut.isPending}
            onClick={() => mut.mutate(!on)}
            className={cn(
              "relative inline-flex h-6 w-11 shrink-0 items-center rounded-full border-2 border-transparent transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary disabled:cursor-not-allowed disabled:opacity-50",
              on ? "bg-primary" : "bg-muted-foreground/30",
            )}
          >
            <span className={cn("inline-block h-5 w-5 rounded-full bg-white shadow transition-transform motion-reduce:transition-none", on ? "translate-x-5" : "translate-x-0")} />
          </button>
        </div>
        <p className="mt-1 text-[12.5px] leading-snug text-muted-foreground text-pretty">{hint}</p>
        {on && !privateToCommunity && (
          <p className="mt-2 flex flex-wrap items-center gap-x-4 gap-y-1 text-[12.5px]">
            {closed && <span className="font-medium text-warning">Hidden while it&apos;s not open.</span>}
            <a href={pageUrl} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 font-medium text-primary hover:underline">
              Open its page <ExternalLink size={12} />
            </a>
            {!compact && (
              <Link href="/website" className="text-muted-foreground hover:text-foreground hover:underline">
                It shows in your website&apos;s Fundraisers and dues section
              </Link>
            )}
          </p>
        )}
      </div>
    </div>
  );
}
