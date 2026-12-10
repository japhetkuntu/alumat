"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";
import { useAuth } from "@/hooks/use-auth";
import { pendingRedirect, REMEMBERED_REDIRECT_KEY } from "@/lib/redirect";

export function RedirectIfAuthenticated({ children }: { children: React.ReactNode }) {
  const { isLoading, isMember } = useAuth();
  const router = useRouter();

  useEffect(() => {
    if (!isLoading && isMember) {
      // Someone who signs in on this page (or just registered) goes where they were headed, not always the dashboard.
      // A Google sign-up comes back without the address's ?redirect=, so the one remembered before leaving counts too.
      const wanted = pendingRedirect();
      localStorage.removeItem(REMEMBERED_REDIRECT_KEY);
      router.replace(wanted ?? "/dashboard");
    }
  }, [isLoading, isMember, router]);

  if (isLoading || isMember) return null;
  return <>{children}</>;
}
