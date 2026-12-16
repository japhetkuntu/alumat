// Tells iPhones that sign-up and password reset links on this site may open the AlumUnion app.
// Answers 404 until APPLE_TEAM_ID is set on the server, so nothing is claimed before the app exists.
export const dynamic = "force-dynamic";

export function GET() {
  const team = process.env.APPLE_TEAM_ID?.trim();
  if (!team) return new Response("Not found", { status: 404 });

  return Response.json({
    applinks: {
      details: [
        {
          appIDs: [`${team}.com.alumunion.app`],
          components: [{ "/": "/register" }, { "/": "/reset-password" }],
        },
      ],
    },
  });
}
