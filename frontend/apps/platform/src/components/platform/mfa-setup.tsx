"use client";

import { useEffect, useRef, useState } from "react";
import { QRCodeSVG } from "qrcode.react";
import { toast } from "sonner";
import { Button, Input, Label, Copy, Download, Loader2 } from "@alumni/ui";
import axios from "axios";
import { handleApiError } from "@/lib/api-client";
import type { MfaSetup as MfaSetupData } from "@/lib/platform-api";

/** Groups a secret in fours so it can be read out and typed into an authenticator app. */
function spaced(secret: string) {
  return secret.replace(/(.{4})/g, "$1 ").trim();
}

/**
 * Sets up an authenticator app: scan the code (or type the key), then prove it works with the first six digits. Used both at
 * sign-in, when it is compulsory and the person has no session yet, and from Settings once signed in. The caller decides what
 * "begin" and "onEnable" talk to, so this does not care which of the two it is in.
 */
export function MfaSetup({
  begin,
  onEnable,
  submitLabel = "Turn on",
}: {
  begin: () => Promise<MfaSetupData>;
  onEnable: (code: string) => Promise<void>;
  submitLabel?: string;
}) {
  const [setup, setSetup] = useState<MfaSetupData | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // Starting makes a new secret each time, so it must run once, not once per render pass.
  const started = useRef(false);

  useEffect(() => {
    if (started.current) return;
    started.current = true;
    begin().then(setSetup).catch((e) => setLoadError(handleApiError(e)));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  async function submit(e?: React.FormEvent) {
    e?.preventDefault();
    if (busy || code.replace(/\D/g, "").length !== 6) return;
    setBusy(true);
    setError(null);
    try {
      await onEnable(code);
    } catch (err) {
      setError(axios.isAxiosError(err) && err.response?.status === 429 ? "Too many attempts. Wait a minute, then try again." : handleApiError(err));
      setCode("");
    } finally {
      setBusy(false);
    }
  }

  if (loadError) return <p className="text-[13px] font-medium text-destructive">{loadError}</p>;
  if (!setup) {
    return (
      <div className="flex items-center gap-2 py-6 text-[13px]" style={{ color: "var(--muted-foreground)" }}>
        <Loader2 size={16} className="animate-spin" /> Getting your setup code…
      </div>
    );
  }

  return (
    <form onSubmit={submit} className="space-y-5">
      <ol className="space-y-5 text-[13.5px]" style={{ color: "var(--foreground)" }}>
        <li className="space-y-3">
          <p>
            <span className="font-semibold">1.</span> Open an authenticator app (Google Authenticator, Microsoft Authenticator, 1Password, Authy) and scan this code.
          </p>
          <div className="flex flex-col items-start gap-3 sm:flex-row sm:items-center">
            {/* A QR code needs a light background and a quiet border to scan, in dark mode too. The app's global `svg { stroke: currentColor }`
                (for icons) would thicken every module until the code is a solid block, so it is switched off on the element itself:
                that rule is not in a CSS layer, so a utility class cannot beat it but an inline style can. */}
            <div className="shrink-0 rounded-md bg-white p-3 border" style={{ borderColor: "var(--border)" }}>
              <QRCodeSVG value={setup.uri} size={148} level="M" style={{ stroke: "none", display: "block" }} />
            </div>
            <div className="min-w-0 space-y-1.5">
              <p className="text-[12px]" style={{ color: "var(--muted-foreground)" }}>Cannot scan? Enter this key instead:</p>
              <p className="font-mono text-[13px] font-semibold tracking-wide break-all" data-testid="mfa-secret">{spaced(setup.secret)}</p>
              <button
                type="button"
                className="inline-flex items-center gap-1.5 text-[12.5px] font-semibold hover:underline"
                style={{ color: "var(--primary)" }}
                onClick={() => { void navigator.clipboard?.writeText(setup.secret); toast.success("Key copied"); }}
              >
                <Copy size={12} /> Copy key
              </button>
            </div>
          </div>
        </li>
        <li className="space-y-1.5">
          <Label htmlFor="mfa-first-code" className="text-[13.5px] font-normal">
            <span className="font-semibold">2.</span> Enter the 6-digit code the app shows.
          </Label>
          <Input
            id="mfa-first-code"
            inputMode="numeric"
            autoComplete="one-time-code"
            placeholder="123 456"
            value={code}
            onChange={(e) => setCode(e.target.value)}
            className="h-12 text-[18px] tracking-[0.25em] font-mono"
            maxLength={9}
          />
          {error && <p className="text-[12px] font-medium text-destructive">{error}</p>}
        </li>
      </ol>
      <Button type="submit" className="w-full font-semibold" style={{ height: 48 }} isLoading={busy} loadingText="Checking…" disabled={code.replace(/\D/g, "").length !== 6}>
        {submitLabel}
      </Button>
    </form>
  );
}

/**
 * The recovery codes, shown once. Each works one time if the phone is lost, and they cannot be read again later, so the person
 * has to say they have kept them before they can carry on.
 */
export function RecoveryCodes({ codes, onDone, doneLabel = "Continue" }: { codes: string[]; onDone: () => void; doneLabel?: string }) {
  const [saved, setSaved] = useState(false);
  const text = `AlumUnion Platform recovery codes\nEach code works once.\n\n${codes.join("\n")}\n`;

  function download() {
    const url = URL.createObjectURL(new Blob([text], { type: "text/plain" }));
    const a = document.createElement("a");
    a.href = url;
    a.download = "alumunion-recovery-codes.txt";
    a.click();
    URL.revokeObjectURL(url);
  }

  return (
    <div className="space-y-5">
      <p className="text-[13.5px]" style={{ color: "var(--foreground)" }}>
        Keep these somewhere safe, such as a password manager. If you lose your phone, each one lets you sign in <strong>once</strong>. They are
        shown only now.
      </p>
      <ul className="grid grid-cols-2 gap-2 rounded-md border p-4 font-mono text-[14px] font-semibold tracking-wide" style={{ borderColor: "var(--border)", background: "var(--muted)" }} data-testid="recovery-codes">
        {codes.map((c) => <li key={c}>{c}</li>)}
      </ul>
      <div className="flex flex-wrap gap-4">
        <button type="button" className="inline-flex items-center gap-1.5 text-[13px] font-semibold hover:underline" style={{ color: "var(--primary)" }}
          onClick={() => { void navigator.clipboard?.writeText(codes.join("\n")); toast.success("Codes copied"); }}>
          <Copy size={13} /> Copy
        </button>
        <button type="button" className="inline-flex items-center gap-1.5 text-[13px] font-semibold hover:underline" style={{ color: "var(--primary)" }} onClick={download}>
          <Download size={13} /> Download
        </button>
      </div>
      <label className="flex items-start gap-2.5 text-[13.5px] cursor-pointer">
        <input type="checkbox" className="mt-0.5 h-4 w-4" checked={saved} onChange={(e) => setSaved(e.target.checked)} />
        I have saved these codes
      </label>
      <Button className="w-full font-semibold" style={{ height: 48 }} disabled={!saved} onClick={onDone}>{doneLabel}</Button>
    </div>
  );
}
