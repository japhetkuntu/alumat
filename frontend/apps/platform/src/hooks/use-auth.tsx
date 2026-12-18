"use client";

import React, { createContext, useContext, useSyncExternalStore } from "react";
import { AuthData, LoginRequest } from "@/types";
import { loginPlatformStaff, type PlatformLoginResult } from "@/lib/platform-api";
import { forgetStoredTokens, SESSION_HEADERS, handleApiError } from "@/lib/api-client";

interface AuthContextValue {
  user: AuthData | null;
  isLoading: boolean;
  /** Signs in with a password. When a second step is due, nothing is stored and the challenge comes back to be answered. */
  login: (req: LoginRequest) => Promise<PlatformLoginResult>;
  /** Persists a session obtained outside the normal password login call —
   *  currently just the Google sign-in bridge, which already has the
   *  user/tokens payload from its own API call and only needs it stored. */
  setSession: (user: AuthData) => void;
  logout: () => void;
  isPlatformStaff: boolean;
  role: AuthData["role"] | undefined;
  isSuperAdmin: boolean;
}

const AuthContext = createContext<AuthContextValue | null>(null);

// Hydration-safe read of auth state from localStorage, modeled as an external
// store (see useHostname()) instead of setState-in-effect: the server and the
// first client render both see `null`/`false`, avoiding a hydration mismatch,
// then React syncs to the real value right after mount.
const authListeners = new Set<() => void>();
function subscribeAuth(callback: () => void) {
  authListeners.add(callback);
  return () => authListeners.delete(callback);
}
function notifyAuth() {
  authListeners.forEach((listener) => listener());
}

let cachedRaw: string | null = null;
let cachedUser: AuthData | null = null;
function getUserSnapshot(): AuthData | null {
  const raw = localStorage.getItem("platform_user");
  if (raw !== cachedRaw) {
    cachedRaw = raw;
    try {
      cachedUser = raw ? (JSON.parse(raw) as AuthData) : null;
    } catch {
      localStorage.removeItem("platform_user");
      forgetStoredTokens();
      cachedUser = null;
    }
  }
  return cachedUser;
}
const getUserServerSnapshot = () => null;

function useHasMounted() {
  return useSyncExternalStore(() => () => {}, () => true, () => false);
}

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const hasMounted = useHasMounted();
  const user = useSyncExternalStore(subscribeAuth, getUserSnapshot, getUserServerSnapshot);

  async function login(req: LoginRequest) {
    try {
      const result = await loginPlatformStaff(req);
      if (result.mfa || !result.user || !result.tokens) return result;
      const userData: AuthData = {
        id: result.user.id,
        email: result.user.email,
        name: result.user.name,
        role: result.user.role as AuthData["role"],
      };
      localStorage.setItem("platform_user", JSON.stringify(userData));
      notifyAuth();
      return result;
    } catch (error) {
      throw new Error(handleApiError(error));
    }
  }

  function setSession(user: AuthData) {
    forgetStoredTokens();
    localStorage.setItem("platform_user", JSON.stringify(user));
    notifyAuth();
  }

  async function logout() {
    localStorage.removeItem("platform_user");
    forgetStoredTokens();
    notifyAuth();
    await fetch("/api/v1/auth/logout", { method: "POST", headers: SESSION_HEADERS }).catch(() => undefined);
    window.location.href = "/login";
  }

  return (
    <AuthContext.Provider
      value={{
        user,
        isLoading: !hasMounted,
        login,
        setSession,
        logout,
        isPlatformStaff: !!user,
        role: user?.role,
        isSuperAdmin: user?.role === "SuperAdmin",
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used within AuthProvider");
  return ctx;
}
