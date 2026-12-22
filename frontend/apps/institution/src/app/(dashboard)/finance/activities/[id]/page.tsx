"use client";

import { use } from "react";
import { ActivityDetail } from "@/components/institution/finance/activity-detail";

export default function ActivityPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  return <ActivityDetail id={id} />;
}
