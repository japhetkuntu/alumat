"use client";

import { useEffect, useRef, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Badge, Button, Card, CardContent, CardSkeleton, ConfirmModal, Copy, ExternalLink, Input, Label, LoadError } from "@alumni/ui";
import {
  addInstitutionDomain, checkInstitutionDomain, getInstitutionDomain, removeInstitutionDomain, type InstitutionDomain,
} from "@/lib/platform-api";
import { handleApiError } from "@/lib/api-client";
import { dnsInstructions, dnsRecordFor, domainIn, type DnsRecord } from "@/lib/dns-record";

type Status = NonNullable<InstitutionDomain["status"]>;

const STATUS: Record<Status, { label: string; variant: "info" | "success" | "warning" | "destructive"; text: string }> = {
  WaitingForDns: { label: "Waiting for DNS", variant: "warning", text: "Whoever manages the domain adds the record below. We keep looking for it and carry on by ourselves once it is there." },
  SettingUp: { label: "Setting up", variant: "info", text: "The domain points to us. The server is getting its certificate, which usually takes under a minute." },
  Active: { label: "Active", variant: "success", text: "Members reach the portal here, and links in emails and messages use it. The certificate renews by itself." },
  Failed: { label: "Failed", variant: "destructive", text: "Setup stopped. Fix the problem, then try again." },
  Removing: { label: "Removing", variant: "info", text: "Members are back on the platform address. The server is taking this domain down. You can add it, or another one, again after that." },
};

function copy(text: string) {
  navigator.clipboard.writeText(text).then(() => toast.success("Copied"), () => toast.error("Could not copy. Select the text and copy it by hand."));
}

function DnsField({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex items-center gap-1.5 py-1.5 pl-3 pr-1">
      <dt className="w-11 shrink-0 text-[12.5px] text-muted-foreground">{label}</dt>
      <dd className="min-w-0 flex-1 break-words font-mono text-[13px] font-semibold">{value}</dd>
      <Button variant="ghost" size="sm" aria-label={`Copy ${label.toLowerCase()}`} onClick={() => copy(value)}><Copy size={13} /></Button>
    </div>
  );
}

/** The exact record to add, box by box, as DNS providers ask for it. */
function DnsSteps({ domain, record, found }: { domain: string; record: DnsRecord; found: boolean }) {
  return (
    <div className="space-y-3">
      <p className="text-[13px]">
        {found
          ? <>This record is in place in the DNS settings of <b className="break-words">{record.zone}</b>. Keep it there:</>
          : <>In the DNS settings of <b className="break-words">{record.zone}</b>, add this record:</>}
      </p>
      <dl className="divide-y divide-border border border-border">
        <DnsField label="Type" value={record.type} />
        <DnsField label="Name" value={record.name} />
        <DnsField label="Value" value={record.value} />
      </dl>
      <ul className="list-disc space-y-1 pl-4 text-muted-foreground [&>li]:text-[12.5px]">
        <li>Some providers call Name &ldquo;Host&rdquo;, and Value &ldquo;Target&rdquo; or &ldquo;Points to&rdquo;.</li>
        {record.name === "@" ? (
          <li>@ means {record.zone} itself. This replaces whatever website is there now.</li>
        ) : (
          <li>Enter only {record.name} as the name. The provider adds .{record.zone} by itself.</li>
        )}
        <li>On Cloudflare, set the record to &ldquo;DNS only&rdquo; (grey cloud).</li>
      </ul>
      <Button variant="outline" size="sm" onClick={() => copy(dnsInstructions(domain, record))}>Copy instructions to send</Button>
    </div>
  );
}

/** An institution's own address for its member portal. SuperAdmins add it here; the DNS check, certificate and switch-over follow by themselves. */
export function InstitutionDomainCard({ institutionId, platformAddress }: { institutionId: string; platformAddress: string }) {
  const qc = useQueryClient();
  const key = ["institution-domain", institutionId];
  const [typed, setTyped] = useState("");
  const [confirming, setConfirming] = useState(false);
  const query = useQuery({
    queryKey: key,
    queryFn: () => getInstitutionDomain(institutionId),
    refetchInterval: (q) => (["WaitingForDns", "SettingUp", "Removing"].includes(q.state.data?.status ?? "") ? 5_000 : false),
  });
  const status = query.data?.status;

  // Going live or being removed changes the portal address shown elsewhere on this page.
  const previous = useRef(status);
  useEffect(() => {
    if (previous.current !== status && query.data) qc.invalidateQueries({ queryKey: ["institution", institutionId] });
    previous.current = status;
  }, [status, query.data, qc, institutionId]);

  const settled = { onError: (e: unknown) => { toast.error(handleApiError(e)); } };
  const store = (d: InstitutionDomain | null) => qc.setQueryData(key, d);
  const add = useMutation({ mutationFn: () => addInstitutionDomain(institutionId, typed), onSuccess: (d) => { store(d); setTyped(""); toast.success("Domain added"); }, ...settled });
  const check = useMutation({ mutationFn: () => checkInstitutionDomain(institutionId), onSuccess: store, ...settled });
  const remove = useMutation({ mutationFn: () => removeInstitutionDomain(institutionId), onSuccess: (d) => { store(d); setConfirming(false); toast.success("Domain removed"); }, ...settled });

  if (query.isLoading) return <CardSkeleton />;
  if (query.isError || !query.data) return <LoadError title="Could not load the domain" onRetry={() => query.refetch()} />;

  const d = query.data;
  const info = d.status ? STATUS[d.status] : null;
  // Shown from the moment a domain is typed for as long as it is kept: adding one again usually finds its record already there.
  const domain = d.status === "Removing" ? null : d.domain ?? domainIn(typed);
  const record = domain ? dnsRecordFor(domain, d.cnameTarget, d.serverAddress) : null;
  const found = (d.status === "SettingUp" || d.status === "Active") && !d.problem;

  return (
    <Card>
      <div className="border-b border-border px-5 py-4">
        <p className="text-[14px] font-semibold">Member portal domain</p>
        <p className="mt-0.5 text-[12px] text-muted-foreground">
          Lets members use the institution&apos;s own address. {platformAddress} keeps working, and staff still sign in at the platform address.
        </p>
      </div>
      <CardContent className="space-y-4 p-5">
        {!d.serverJobRunning && (
          <p className="border-l-2 border-destructive bg-destructive/5 px-4 py-3 text-[13px]" role="status">
            The server job that sets domains up has not run for a while. Nothing will be set up or removed until it does. To start it, run deploy/setup-custom-domains.sh on the server.
          </p>
        )}

        {info && d.domain ? (
          <div className="space-y-3">
            <div className="flex flex-wrap items-center gap-2">
              <span className="min-w-0 break-all font-mono text-[14px]">{d.domain}</span>
              <Badge variant={d.status === "Active" && d.problem ? "warning" : info.variant}>{d.status === "Active" && d.problem ? "Needs attention" : info.label}</Badge>
              {d.status === "Active" && (
                <a href={`https://${d.domain}`} target="_blank" rel="noreferrer" className="text-muted-foreground hover:text-foreground" aria-label="Open the portal"><ExternalLink size={13} /></a>
              )}
            </div>
            <p className="text-[13px] text-muted-foreground">{info.text}</p>
            {d.problem && <p className="break-words text-[13px] font-medium">{d.problem}</p>}
          </div>
        ) : (
          <form className="flex flex-wrap items-end gap-2" onSubmit={(e) => { e.preventDefault(); if (typed.trim()) add.mutate(); }}>
            <div className="min-w-[220px] flex-1 space-y-1.5">
              <Label htmlFor="portal-domain" className="text-[12.5px]">Domain</Label>
              <Input id="portal-domain" value={typed} maxLength={260} onChange={(e) => setTyped(e.target.value)} placeholder="alumni.school.edu" inputMode="url" autoCapitalize="none" spellCheck={false} />
            </div>
            <Button type="submit" disabled={!typed.trim()} isLoading={add.isPending} loadingText="Adding">Add domain</Button>
            <p className="w-full text-[12.5px] text-muted-foreground">Type the domain to see the exact DNS record it needs.</p>
          </form>
        )}

        {record && domain && <DnsSteps domain={domain} record={record} found={found} />}

        {d.status && d.status !== "Removing" && (
          <div className="flex flex-wrap gap-2">
            {d.status !== "SettingUp" && (
              <Button variant="outline" size="sm" onClick={() => check.mutate()} isLoading={check.isPending} loadingText="Checking">{d.status === "Failed" ? "Try again" : "Check now"}</Button>
            )}
            <Button variant="ghost" size="sm" onClick={() => setConfirming(true)}>Remove domain</Button>
          </div>
        )}
      </CardContent>

      <ConfirmModal
        open={confirming}
        title={`Remove ${d.domain}?`}
        message={`Members go back to ${platformAddress}. Links already sent with ${d.domain} will stop working.`}
        confirmLabel="Remove domain"
        onConfirm={() => remove.mutate()}
        isLoading={remove.isPending}
        onCancel={() => setConfirming(false)}
      />
    </Card>
  );
}
