/**
 * Logs a failed server-side call to the member API. On a developer's machine the API is often simply
 * not running, which is not a bug in the page, so that one case is a short warning: console.error
 * would open Next's red error overlay. Everything else, and all of production, stays an error.
 */
export function logApiFailure(message: string, err: unknown) {
  const code = (err as { cause?: { code?: string } } | null)?.cause?.code;
  if (process.env.NODE_ENV === "development" && code === "ECONNREFUSED") {
    console.warn(`${message} (the API isn't running locally)`);
    return;
  }
  console.error(message, err);
}
