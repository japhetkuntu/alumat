/** The one DNS record an institution adds so its domain reaches our server. */
export interface DnsRecord {
  type: "CNAME" | "A";
  /** What goes in the provider's Name (or Host) box: the part before the domain they own, or @ for that domain itself. */
  name: string;
  value: string;
  /** The domain whose DNS settings the record goes in. */
  zone: string;
}

/** Country endings that are registered one level down, as in school.edu.gh. */
const SECOND_LEVEL = new Set(["ac", "co", "com", "edu", "gob", "gouv", "gov", "go", "info", "mil", "ne", "net", "nom", "or", "org", "sch"]);

/** The domain in what someone is typing or has pasted, or null while it is not one yet. The server has the final say when it is added. */
export function domainIn(typed: string): string | null {
  const host = typed.trim().toLowerCase().replace(/^[a-z]+:\/\//, "").replace(/\/+$/, "").replace(/\.$/, "");
  return /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/.test(host) ? host : null;
}

/** null when the domain is a bare one and the server's address is unknown. */
export function dnsRecordFor(domain: string, cnameTarget: string, serverAddress?: string | null): DnsRecord | null {
  const labels = domain.toLowerCase().split(".");
  const country = labels.length > 2 && labels[labels.length - 1].length === 2 && SECOND_LEVEL.has(labels[labels.length - 2]);
  const owned = country ? 3 : 2;
  const zone = labels.slice(-owned).join(".");
  const name = labels.slice(0, -owned).join(".");
  // A bare domain cannot hold a CNAME, so it points at the server directly.
  if (name) return { type: "CNAME", name, value: cnameTarget, zone };
  return serverAddress ? { type: "A", name: "@", value: serverAddress, zone } : null;
}

/** Ready to paste into an email to whoever looks after the institution's domain. */
export function dnsInstructions(domain: string, r: DnsRecord): string {
  return [
    `To use ${domain} for your member portal, please add this record in the DNS settings of ${r.zone}:`,
    "",
    `Type: ${r.type}`,
    `Name (or Host): ${r.name}`,
    `Value (or Target): ${r.value}`,
    "TTL: leave it as it is",
    "",
    `If there is already a record named ${r.name === "@" ? `@ (or ${r.zone})` : r.name} of type A, AAAA or CNAME, replace it. Leave all other records, such as email, as they are.`,
    "If your DNS is on Cloudflare, set the record to \"DNS only\" (grey cloud).",
    "",
    "We check for it automatically and finish the setup once it is there.",
  ].join("\n");
}
