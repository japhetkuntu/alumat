import axios, { AxiosError, AxiosInstance, InternalAxiosRequestConfig } from "axios";
import type { FieldValues, Path, UseFormSetError } from "react-hook-form";
import { ApiResponse } from "@/types";

// Always same-origin: nginx (next.config's rewrite in local development) proxies /api/v1 to the API and keeps the Host
// header the tenant is resolved from. The session lives in HttpOnly cookies, which only same-origin requests carry.
// NEXT_PUBLIC_*_API_URL now only tells the development rewrite where to proxy.
export const API_URL = "/api/v1";

let isRefreshing = false;
let failedQueue: { resolve: () => void; reject: (err: unknown) => void }[] = [];

/** Tells the API to keep the tokens in HttpOnly cookies. It is also what stops another site using those cookies. */
export const SESSION_HEADERS = { "X-Auth-Mode": "cookie" };

/** Removes tokens an earlier version of the portal left where page scripts can read them. */
export function forgetStoredTokens() {
  ["access_token", "refresh_token", "tokens", "platform_tokens"].forEach((key) => localStorage.removeItem(key));
}

function processQueue(error: unknown) {
  failedQueue.forEach((p) => (error ? p.reject(error) : p.resolve()));
  failedQueue = [];
}

function clearAuthAndRedirect() {
  localStorage.removeItem("access_token");
  localStorage.removeItem("refresh_token");
  void fetch(`${API_URL}/auth/logout`, { method: "POST", headers: SESSION_HEADERS, keepalive: true }).catch(() => undefined);
  localStorage.removeItem("user");
  localStorage.removeItem("tokens");
  const currentPath = `${window.location.pathname}${window.location.search}`;
  const hasTarget = currentPath && !currentPath.startsWith("/login");
  if (hasTarget) localStorage.setItem("auth_redirect_after_login", currentPath);
  const redirectTarget = localStorage.getItem("auth_redirect_after_login") || "/";
  const query = redirectTarget && redirectTarget.startsWith("/") ? `?redirect=${encodeURIComponent(redirectTarget)}` : "";
  window.location.href = `/login${query}`;
}

function createClient(baseURL: string): AxiosInstance {
  const instance = axios.create({ baseURL, timeout: 30000, headers: SESSION_HEADERS });

  instance.interceptors.request.use((config) => {
    if (typeof window !== "undefined") {
      // Dev-only tenant override — see TenantResolutionMiddleware. Ignored by
      // the backend outside Development, so this is a no-op once real
      // wildcard-subdomain routing is live in production.
      const slug = localStorage.getItem("institution_slug");
      if (slug) {
        config.headers["X-Institution-Slug"] = slug;
      }
    }
    return config;
  });

  instance.interceptors.response.use(
    (res) => res,
    async (error: AxiosError) => {
      // The API refused because a feature was switched off after this browser cached the feature list;
      // tell the layout to refresh it so the page is replaced instead of left showing a load error.
      if (typeof window !== "undefined" && error.response?.status === 403 &&
          /feature is not enabled/i.test((error.response.data as { message?: string } | undefined)?.message ?? "")) {
        window.dispatchEvent(new Event("feature-disabled"));
      }
      const originalRequest = error.config as InternalAxiosRequestConfig & { _retry?: boolean };
      if (error.response?.status !== 401 || typeof window === "undefined" || originalRequest._retry) {
        return Promise.reject(error);
      }

      // Nobody is signed in (a wrong password, say), so there is nothing to renew and the page keeps its message.
      if (!localStorage.getItem("user") || /\/auth\/(login|google|mfa\/(verify|challenge))/.test(originalRequest.url ?? "")) {
        return Promise.reject(error);
      }

      originalRequest._retry = true;
      if (isRefreshing) {
        return new Promise<void>((resolve, reject) => {
          failedQueue.push({ resolve, reject });
        }).then(() => instance(originalRequest));
      }

      isRefreshing = true;

      try {
        // The refresh cookie does the work. The stored values only exist for a session from before cookies, and are
        // handed over once so that nobody has to sign in again.
        await axios.post(`${baseURL}/auth/refreshtoken`, {
          accessToken: localStorage.getItem("access_token") ?? "",
          refreshToken: localStorage.getItem("refresh_token") ?? "",
        }, { headers: SESSION_HEADERS });
        forgetStoredTokens();
        processQueue(null);
        return instance(originalRequest);
      } catch (refreshError) {
        processQueue(refreshError);
        clearAuthAndRedirect();
        return Promise.reject(refreshError);
      } finally {
        isRefreshing = false;
      }
    }
  );

  return instance;
}

export const memberClient = createClient(API_URL);

/** Unauthenticated client for public endpoints (e.g. registration flow) */
export const publicMemberClient = axios.create({ baseURL: API_URL, timeout: 15000, headers: SESSION_HEADERS });
publicMemberClient.interceptors.request.use((config) => {
  if (typeof window !== "undefined") {
    const slug = localStorage.getItem("institution_slug");
    if (slug) {
      config.headers["X-Institution-Slug"] = slug;
    }
  }
  return config;
});

export function handleApiError(error: unknown): string {
  if (axios.isAxiosError(error)) {
    const data = error.response?.data as ApiResponse<unknown> | undefined;
    if (data?.errors?.length) {
      return data.errors.map((e) => e.errorMessage).join(", ");
    }
    return data?.message ?? error.message;
  }
  if (error instanceof Error) return error.message;
  return "An unexpected error occurred";
}

/**
 * Maps backend field-level validation errors (ApiResponse.errors[]) onto a react-hook-form
 * form's fields via setError, so a server-side rejection highlights the specific input
 * instead of only surfacing as a flattened toast. Backend field keys are PascalCase
 * (ASP.NET ModelState); form field names are camelCase, so the first letter is lowercased
 * before matching. Returns true if at least one field error was applied.
 */
export function applyServerFieldErrors<TFieldValues extends FieldValues>(
  error: unknown,
  setError: UseFormSetError<TFieldValues>
): boolean {
  if (!axios.isAxiosError(error)) return false;
  const data = error.response?.data as ApiResponse<unknown> | undefined;
  if (!data?.errors?.length) return false;

  let applied = false;
  for (const e of data.errors) {
    if (!e.field || !e.errorMessage) continue;
    const fieldName = (e.field.charAt(0).toLowerCase() + e.field.slice(1)) as Path<TFieldValues>;
    setError(fieldName, { type: "server", message: e.errorMessage });
    applied = true;
  }
  return applied;
}
