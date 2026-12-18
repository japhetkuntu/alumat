import type { NextConfig } from "next";
import path from "path";

const nextConfig: NextConfig = {
  output: "standalone",
  // Trace files from the workspace root so the standalone output mirrors the
  // monorepo layout: apps/admin/server.js — which is where the systemd service starts it from.
  outputFileTracingRoot: path.join(__dirname, "../../"),
  turbopack: {
    root: "../../",
  },
  // @alumni/ui ships raw TS/TSX source (no build step), so Next must transpile it itself.
  transpilePackages: ["@alumni/ui"],
  // The browser always calls same-origin /api/v1, which carries the session cookies. nginx proxies it in production;
  // this rewrite does the same in local development.
  async rewrites() {
    return [{ source: "/api/v1/:path*", destination: `${process.env.NEXT_PUBLIC_PLATFORM_API_URL?.startsWith("http") ? process.env.NEXT_PUBLIC_PLATFORM_API_URL : "http://localhost:5300/api/v1"}/:path*` }];
  },
};

export default nextConfig;
