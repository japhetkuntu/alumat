// Tells Android that links on this site may open the AlumUnion app. ANDROID_CERT_SHA256 is the
// signing certificate's SHA-256 fingerprint (several, comma separated, when Play re-signs the app).
// Answers 404 until it is set.
export const dynamic = "force-dynamic";

export function GET() {
  const fingerprints = (process.env.ANDROID_CERT_SHA256 ?? "")
    .split(",")
    .map((f) => f.trim().toUpperCase())
    .filter(Boolean);
  if (fingerprints.length === 0) return new Response("Not found", { status: 404 });

  return Response.json([
    {
      relation: ["delegate_permission/common.handle_all_urls"],
      target: {
        namespace: "android_app",
        package_name: "com.alumunion.app",
        sha256_cert_fingerprints: fingerprints,
      },
    },
  ]);
}
