"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Card, CardContent, Button, Badge, ShieldCheck } from "@alumni/ui";
import { beginMfaSetup, enableMfa, getMfaStatus } from "@/lib/platform-api";
import { MfaSetup, RecoveryCodes } from "@/components/platform/mfa-setup";

/** Settings card for the signed-in person's own authenticator: see whether it is on, or set it up. Turning it off is deliberately not here. */
export function TwoStepCard() {
  const qc = useQueryClient();
  const { data: status } = useQuery({ queryKey: ["mfa-status"], queryFn: getMfaStatus });
  const [setting, setSetting] = useState(false);
  const [codes, setCodes] = useState<string[] | null>(null);

  function finish() {
    setCodes(null);
    setSetting(false);
    qc.invalidateQueries({ queryKey: ["mfa-status"] });
    toast.success("Two-step sign-in is on");
  }

  return (
    <Card className="mb-4">
      <div className="px-5 py-4 border-b border-border flex items-center gap-2">
        <ShieldCheck size={15} className="text-primary" />
        <p className="text-[14px] font-semibold">Two-step sign-in</p>
        {status && <Badge variant={status.enabled ? "success" : "neutral"} className="ml-auto">{status.enabled ? "On" : "Off"}</Badge>}
      </div>
      <CardContent className="p-5">
        {codes ? (
          <div className="max-w-[440px]">
            <RecoveryCodes codes={codes} onDone={finish} doneLabel="Done" />
          </div>
        ) : setting ? (
          <div className="max-w-[440px]">
            <MfaSetup
              begin={beginMfaSetup}
              onEnable={async (code) => { setCodes((await enableMfa(code)).recoveryCodes); }}
            />
            <button type="button" className="mt-4 text-[13px] font-semibold hover:underline text-muted-foreground" onClick={() => setSetting(false)}>
              Cancel
            </button>
          </div>
        ) : status?.enabled ? (
          <div className="space-y-1 text-[13.5px]">
            <p>Signing in needs a code from your authenticator app as well as your password.</p>
            <p className="text-[12.5px] text-muted-foreground">
              {status.enabledAt ? `Turned on ${new Date(status.enabledAt).toLocaleDateString()}. ` : ""}
              {status.recoveryCodesLeft} recovery {status.recoveryCodesLeft === 1 ? "code" : "codes"} left.
              {status.recoveryCodesLeft <= 2 && " Ask another SuperAdmin to reset it, then set it up again to get a fresh set."}
              {" "}Lost your phone and your codes? Another SuperAdmin can reset it from Platform Staff.
            </p>
          </div>
        ) : (
          <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
            <div className="text-[13.5px]">
              <p>Add a second step so a stolen password is not enough to get into the platform.</p>
              <p className="text-[12.5px] text-muted-foreground mt-0.5">
                {status?.required
                  ? "It is required for everyone now. You will be asked to set it up next time you sign in if you have not."
                  : "Uses any authenticator app on your phone."}
              </p>
            </div>
            <Button className="shrink-0" onClick={() => setSetting(true)}>Set up</Button>
          </div>
        )}
      </CardContent>
    </Card>
  );
}
