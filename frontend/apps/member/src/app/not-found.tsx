import Link from "next/link";
import { getInstitutionThemeStatus } from "@/lib/theme";

export default async function NotFound() {
  // Only the platform's own domain has no institution behind it; everywhere else "home" is the member's dashboard.
  const { status } = await getInstitutionThemeStatus();
  const platform = status === "not-found";
  return (
    <div className="min-h-screen flex items-center justify-center bg-background">
      <div className="text-center space-y-4 px-4">
        {platform && <img src="/alumunion-logo-horizontal.svg" alt="AlumUnion" width={1490} height={405} className="mx-auto mb-8 h-12 w-auto" />}
        <h1 className="text-6xl font-bold tracking-tight text-foreground">404</h1>
        <p className="text-lg text-muted-foreground">{platform ? "We looked everywhere, even the old WhatsApp group. This page isn\u2019t here." : "The page you\u2019re looking for doesn\u2019t exist."}</p>
        <Link href={platform ? "/" : "/dashboard"} className={`inline-flex min-h-11 items-center justify-center bg-primary px-6 text-sm font-medium text-primary-foreground hover:bg-primary/90 ${platform ? "rounded-full" : "rounded-md"}`}>
          {platform ? "Back to the home page" : "Back to Dashboard"}
        </Link>
      </div>
    </div>
  );
}
