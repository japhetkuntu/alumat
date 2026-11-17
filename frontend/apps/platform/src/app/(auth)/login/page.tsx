"use client";

import { useEffect, useState } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { z } from "zod";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import axios from "axios";
import { Eye, EyeOff, ArrowLeft } from "@alumni/ui";

import { Button } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { useAuth } from "@/hooks/use-auth";
import { handleApiError } from "@/lib/api-client";
import { beginChallengeSetup, enableChallengeSetup, verifyMfa, type MfaChallenge, type PlatformLoginResult } from "@/lib/platform-api";
import { MfaSetup, RecoveryCodes } from "@/components/platform/mfa-setup";
import type { AuthData, AuthTokens } from "@/types";

const schema = z.object({
  email: z.string().email("Enter a valid email"),
  password: z.string().min(1, "Password is required"),
});
type FormData = z.infer<typeof schema>;

/** URL fragment (never sent to any server) the Google sign-in bridge hands
 *  back with the already-issued session — see the member app's /google-auth. */
function useGoogleAuthRelay(onSession: (user: unknown, tokens: unknown) => void, onChallenge: (challenge: MfaChallenge) => void) {
  useEffect(() => {
    const hash = window.location.hash;
    if (!hash.startsWith("#auth=")) return;
    try {
      const payload = JSON.parse(atob(decodeURIComponent(hash.slice("#auth=".length))));
      history.replaceState(null, "", window.location.pathname + window.location.search);
      // Google proved who they are, but a second step is still due before there is a session.
      if (payload.mfa) onChallenge(payload.mfa as MfaChallenge);
      else onSession(payload.user, payload.tokens);
    } catch {
      history.replaceState(null, "", window.location.pathname + window.location.search);
    }
    // Runs once on mount only — the fragment is consumed and stripped immediately.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
}

function GoogleSignInButton() {
  // Always the fixed base domain, never this portal's own subdomain — that's
  // the one origin actually registered with Google.
  const baseDomain = process.env.NEXT_PUBLIC_BASE_DOMAIN;
  const bridgeUrl = baseDomain
    ? `${baseDomain.startsWith("localhost") ? "http" : "https"}://${baseDomain}/google-auth`
    : undefined;
  const [origin, setOrigin] = useState("");
  useEffect(() => { setOrigin(window.location.origin); }, []);
  if (!bridgeUrl || !origin) return null;
  const href = `${bridgeUrl}?portal=platform&return=${encodeURIComponent(origin)}`;
  return (
    <div className="space-y-5">
    <a
      href={href}
      className="flex items-center justify-center gap-2.5 w-full h-12 border text-[14px] font-semibold transition-colors hover:bg-muted/50"
      style={{ borderColor: "var(--border)", color: "var(--foreground)" }}
    >
      <svg width="16" height="16" viewBox="0 0 48 48" aria-hidden="true">
        <path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3c-1.6 4.7-6.1 8-11.3 8-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.6 6 29.6 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.7-.4-3.5z" />
        <path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.6 15.9 18.9 13 24 13c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.6 6 29.6 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
        <path fill="#4CAF50" d="M24 44c5.5 0 10.4-1.9 14.3-5.1l-6.6-5.6c-2 1.5-4.6 2.5-7.7 2.5-5.2 0-9.6-3.3-11.3-8l-6.6 5.1C9.6 39.6 16.3 44 24 44z" />
        <path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.3-2.2 4.2-4.1 5.6l6.6 5.6C41.4 36.1 44 30.5 44 24c0-1.3-.1-2.7-.4-3.5z" />
      </svg>
      Continue with Google
    </a>
    <div className="flex items-center gap-3">
      <div className="h-px flex-1" style={{ background: "var(--border)" }} />
      <span className="text-[12px] font-semibold uppercase tracking-wide" style={{ color: "var(--muted-foreground)" }}>or sign in with email</span>
      <div className="h-px flex-1" style={{ background: "var(--border)" }} />
    </div>
    </div>
  );
}

type Step =
  | { kind: "credentials" }
  | { kind: "verify"; token: string }
  | { kind: "setup"; token: string }
  | { kind: "codes"; codes: string[]; user: AuthData; tokens: AuthTokens };

function StepHeading({ eyebrow, title, children }: { eyebrow: string; title: string; children?: React.ReactNode }) {
  return (
    <div className="space-y-2">
      <p className="text-[12px] font-bold tracking-[0.1em] uppercase" style={{ color: "var(--primary)" }}>{eyebrow}</p>
      <h1
        className="font-[family-name:var(--font-display)] leading-tight"
        style={{ fontSize: "clamp(1.5rem, 3vw, 1.75rem)", fontWeight: 700, color: "var(--foreground)", letterSpacing: "-0.01em" }}
      >
        {title}
      </h1>
      {children && <p className="text-[14px]" style={{ color: "var(--muted-foreground)" }}>{children}</p>}
    </div>
  );
}

/** A rate-limited request comes back as a bare 429 with no message of ours, which would otherwise read "Request failed with status code 429". */
function friendlyError(err: unknown): string {
  if (axios.isAxiosError(err) && err.response?.status === 429) return "Too many attempts. Wait a minute, then try again.";
  return handleApiError(err);
}

/** The second step: the six digits from the authenticator app, or one of the recovery codes. */
function VerifyStep({ token, onSession, onExpired, onBack }: {
  token: string;
  onSession: (result: PlatformLoginResult) => void;
  onExpired: () => void;
  onBack: () => void;
}) {
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(value: string) {
    if (busy || !value.trim()) return;
    setBusy(true);
    setError(null);
    try {
      onSession(await verifyMfa(token, value));
    } catch (err) {
      // 401 means the sign-in itself is gone (took too long, or too many wrong codes); anything else is just a wrong code.
      if (axios.isAxiosError(err) && err.response?.status === 401) {
        toast.error("Sign in again", { description: handleApiError(err) });
        onExpired();
        return;
      }
      setError(friendlyError(err));
      setCode("");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-7">
      <StepHeading eyebrow="Two-step sign-in" title="Enter your code">
        Open your authenticator app and enter the 6-digit code for AlumUnion Platform.
      </StepHeading>
      <form onSubmit={(e) => { e.preventDefault(); void submit(code); }} className="space-y-4">
        <div className="space-y-1.5">
          <Label htmlFor="mfa-code" className="text-[13px] font-semibold">Code</Label>
          <Input
            id="mfa-code"
            autoFocus
            autoComplete="one-time-code"
            inputMode="text"
            autoCapitalize="characters"
            spellCheck={false}
            placeholder="123 456"
            value={code}
            onChange={(e) => {
              setCode(e.target.value);
              // Six digits is a complete authenticator code: no need to make them press the button.
              if (/^\d{6}$/.test(e.target.value.replace(/\s/g, ""))) void submit(e.target.value);
            }}
            className="h-12 text-[18px] tracking-[0.2em] font-mono"
          />
          {error && <p className="text-[12px] font-medium text-destructive">{error}</p>}
          <p className="text-[12.5px]" style={{ color: "var(--muted-foreground)" }}>
            Lost your phone? Type one of your recovery codes here instead.
          </p>
        </div>
        <Button type="submit" className="w-full font-semibold text-[15px]" style={{ height: 52 }} isLoading={busy} loadingText="Checking…" disabled={!code.trim()}>
          Verify
        </Button>
      </form>
      <button type="button" onClick={onBack} className="inline-flex items-center gap-1.5 text-[13px] font-semibold hover:underline" style={{ color: "var(--muted-foreground)" }}>
        <ArrowLeft size={13} /> Back to sign in
      </button>
    </div>
  );
}

export default function PlatformLoginPage() {
  const { login, setSession } = useAuth();
  const router = useRouter();
  const [showPassword, setShowPassword] = useState(false);
  const [step, setStep] = useState<Step>({ kind: "credentials" });

  function enter(user: AuthData, tokens: AuthTokens) {
    setSession(user, tokens);
    toast.success("Welcome back.", { description: "You're signed in to the Platform Portal." });
    router.push("/dashboard");
  }

  /** Handles whatever a sign-in step returned: a session, or another step to complete first. */
  function handleResult(result: PlatformLoginResult) {
    if (result.mfa) {
      setStep({ kind: result.mfa.kind, token: result.mfa.challengeToken });
      return;
    }
    if (!result.user || !result.tokens) return;
    const user = result.user as AuthData;
    // A freshly made set of recovery codes is shown once, before going in, so they cannot be lost to the redirect.
    if (result.recoveryCodes?.length) setStep({ kind: "codes", codes: result.recoveryCodes, user, tokens: result.tokens });
    else enter(user, result.tokens);
  }

  useGoogleAuthRelay(
    (user, tokens) => enter(user as AuthData, tokens as AuthTokens),
    (challenge) => setStep({ kind: challenge.kind, token: challenge.challengeToken }),
  );

  const {
    register,
    handleSubmit,
    formState: { errors, isSubmitting },
  } = useForm<FormData>({ resolver: zodResolver(schema) });

  async function onSubmit(data: FormData) {
    try {
      const result = await login(data);
      // `login` has already stored a plain session; only a second step still needs handling here.
      if (result.mfa) handleResult(result);
      else {
        router.push("/dashboard");
        toast.success("Welcome back.", { description: "You're signed in to the Platform Portal." });
      }
    } catch (err) {
      toast.error("Sign-in failed", { description: handleApiError(err) });
    }
  }

  if (step.kind === "verify") {
    return (
      <div className="w-full max-w-[420px] mx-auto animate-in fade-in slide-in-from-bottom-4 duration-500">
        <VerifyStep token={step.token} onSession={handleResult} onExpired={() => setStep({ kind: "credentials" })} onBack={() => setStep({ kind: "credentials" })} />
      </div>
    );
  }

  if (step.kind === "setup") {
    const token = step.token;
    return (
      <div className="w-full max-w-[440px] mx-auto animate-in fade-in slide-in-from-bottom-4 duration-500 space-y-6">
        <StepHeading eyebrow="Two-step sign-in" title="Set up your authenticator">
          The platform now asks for a code from your phone as well as your password. It takes a minute.
        </StepHeading>
        <MfaSetup
          begin={() => beginChallengeSetup(token)}
          onEnable={async (code) => handleResult(await enableChallengeSetup(token, code))}
          submitLabel="Turn on and sign in"
        />
        <button type="button" onClick={() => setStep({ kind: "credentials" })} className="inline-flex items-center gap-1.5 text-[13px] font-semibold hover:underline" style={{ color: "var(--muted-foreground)" }}>
          <ArrowLeft size={13} /> Back to sign in
        </button>
      </div>
    );
  }

  if (step.kind === "codes") {
    const { user, tokens } = step;
    return (
      <div className="w-full max-w-[440px] mx-auto animate-in fade-in slide-in-from-bottom-4 duration-500 space-y-6">
        <StepHeading eyebrow="Two-step sign-in is on" title="Save your recovery codes" />
        <RecoveryCodes codes={step.codes} onDone={() => enter(user, tokens)} doneLabel="Continue to the portal" />
      </div>
    );
  }

  return (
    <div className="w-full max-w-[420px] mx-auto animate-in fade-in slide-in-from-bottom-4 duration-500">
      <div className="space-y-7">
        <div className="space-y-2">
          <p className="text-[12px] font-bold tracking-[0.1em] uppercase" style={{ color: "var(--primary)" }}>
            Platform Portal
          </p>
          <h1
            className="font-[family-name:var(--font-display)] leading-tight"
            style={{ fontSize: "clamp(1.5rem, 3vw, 1.75rem)", fontWeight: 700, color: "var(--foreground)", letterSpacing: "-0.01em" }}
          >
            Sign in to manage the platform
          </h1>
          <p className="text-[14px]" style={{ color: "var(--muted-foreground)" }}>
            Internal tool for platform operations, support, and billing staff.
          </p>
        </div>

        <GoogleSignInButton />

        <form onSubmit={handleSubmit(onSubmit)} className="space-y-4">
          <div className="space-y-1.5">
            <Label htmlFor="email" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
              Email address
            </Label>
            <Input
              id="email"
              type="email"
              placeholder="you@alumunion.com"
              autoComplete="email"
              {...register("email")}
              className="h-12 text-[15px]"
            />
            {errors.email && (
              <p className="text-[12px] font-medium text-destructive">{errors.email.message}</p>
            )}
          </div>

          <div className="space-y-1.5">
            <div className="flex items-center justify-between">
              <Label htmlFor="password" className="text-[13px] font-semibold" style={{ color: "var(--foreground)" }}>
                Password
              </Label>
              <Link href="/reset-password" className="text-[12.5px] font-semibold hover:underline" style={{ color: "var(--primary)" }}>
                Forgot password?
              </Link>
            </div>
            <div className="relative">
              <Input
                id="password"
                type={showPassword ? "text" : "password"}
                placeholder="••••••••"
                autoComplete="current-password"
                {...register("password")}
                className="h-12 text-[15px] pr-12"
              />
              <button
                type="button"
                onClick={() => setShowPassword((v) => !v)}
                className="absolute right-0 top-0 h-full w-12 flex items-center justify-center"
                style={{ color: "var(--muted-foreground)" }}
                aria-label={showPassword ? "Hide password" : "Show password"}
              >
                {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>
            {errors.password && (
              <p className="text-[12px] font-medium text-destructive">{errors.password.message}</p>
            )}
          </div>

          <Button type="submit" className="w-full font-semibold text-[15px] mt-1" style={{ height: 52 }} isLoading={isSubmitting} loadingText="Signing in…">
            Sign in
          </Button>
        </form>
      </div>
    </div>
  );
}
