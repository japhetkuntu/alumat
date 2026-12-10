import type { Metadata } from "next";
import { buildEntityMetadata } from "@/lib/entity-og";
import { getInstitutionTheme } from "@/lib/theme";
import CampaignDetailClient from "./campaign-detail-client";

export async function generateMetadata({ params }: { params: Promise<{ campaignId: string }> }): Promise<Metadata> {
  const { campaignId } = await params;
  return buildEntityMetadata("campaign", campaignId);
}

/** The older address for the give page. Links already shared keep working; new links use /give/{id}. */
export default async function PaymentCampaignPage() {
  const theme = await getInstitutionTheme();
  return <CampaignDetailClient brand={theme ? { name: theme.displayName, logoUrl: theme.logoUrl } : undefined} />;
}
