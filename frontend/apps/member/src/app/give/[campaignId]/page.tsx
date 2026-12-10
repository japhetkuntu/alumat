import type { Metadata } from "next";
import { buildEntityMetadata } from "@/lib/entity-og";
import { getInstitutionTheme } from "@/lib/theme";
import CampaignDetailClient from "../../payment-campaign/[campaignId]/campaign-detail-client";

export async function generateMetadata({ params }: { params: Promise<{ campaignId: string }> }): Promise<Metadata> {
  const { campaignId } = await params;
  return buildEntityMetadata("campaign", campaignId);
}

/** Where a fundraiser or dues card on the institution's website opens: read it, then sign in to pay or give as a guest. */
export default async function GivePage() {
  const theme = await getInstitutionTheme();
  return <CampaignDetailClient brand={theme ? { name: theme.displayName, logoUrl: theme.logoUrl } : undefined} />;
}
