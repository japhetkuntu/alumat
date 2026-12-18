"use client";

import React, { createContext, useContext, useSyncExternalStore } from "react";
import { AuthData, LoginRequest } from "@/types";
import { forgetStoredTokens, SESSION_HEADERS, institutionClient } from "@/lib/api-client";

interface AuthContextValue {
  user: AuthData | null;
  isLoading: boolean;
  login: (req: LoginRequest) => Promise<void>;
  /** Persists a session obtained outside the normal password login call —
   *  currently just the Google sign-in bridge, which already has the
   *  user/tokens payload from its own API call and only needs it stored. */
  setSession: (user: AuthData) => void;
  logout: () => void;
  isAdmin: boolean;
  isScopedAdmin: boolean;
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

function createJSONSnapshot<T>(key: string) {
  let cachedRaw: string | null = null;
  let cachedValue: T | null = null;
  return function getSnapshot(): T | null {
    const raw = localStorage.getItem(key);
    if (raw !== cachedRaw) {
      cachedRaw = raw;
      try {
        cachedValue = raw ? (JSON.parse(raw) as T) : null;
      } catch {
        localStorage.removeItem(key);
        cachedValue = null;
      }
    }
    return cachedValue;
  };
}

const getUserSnapshot = createJSONSnapshot<AuthData>("user");
const getUserServerSnapshot = () => null;

function useHasMounted() {
  return useSyncExternalStore(() => () => {}, () => true, () => false);
}

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const hasMounted = useHasMounted();
  const user = useSyncExternalStore(subscribeAuth, getUserSnapshot, getUserServerSnapshot);
  const isLoading = !hasMounted;

  function persist(u: AuthData) {
    forgetStoredTokens();
    // The backend returns firstName/lastName, not a combined `name` — derive
    // it once here so every screen that reads user?.name (sidebar, dashboard
    // greeting, etc.) gets the admin's real name instead of falling back to
    // a placeholder.
    const derivedName = u.name || [u.firstName, u.lastName].filter(Boolean).join(" ");
    const user: AuthData = { ...u, name: derivedName };
    localStorage.setItem("user", JSON.stringify(user));
    notifyAuth();
  }

  async function login(req: LoginRequest) {
    const res = await institutionClient.post<{ data: { user: AuthData } }>(
      "/auth/login",
      req
    );
    persist(res.data.data.user);
  }

  async function logout() {
    localStorage.removeItem("user");
    forgetStoredTokens();
    notifyAuth();
    await fetch("/api/v1/auth/logout", { method: "POST", headers: SESSION_HEADERS }).catch(() => undefined);
    window.location.href = "/login";
  }

  return (
    <AuthContext.Provider
      value={{
        user,
        isLoading,
        login,
        setSession: persist,
        logout,
        isAdmin: user?.role === "SuperAdmin" || user?.role === "ScopedAdmin",
        isScopedAdmin: user?.role === "ScopedAdmin",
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
