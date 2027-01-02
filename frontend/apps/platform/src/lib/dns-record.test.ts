import { describe, expect, it } from "vitest";
import { dnsInstructions, dnsRecordFor, domainIn } from "./dns-record";

const record = (domain: string) => dnsRecordFor(domain, "domains.alumunion.com", "207.154.217.100");

describe("domainIn", () => {
  it.each([["alumni.school.edu", "alumni.school.edu"], [" https://Alumni.School.edu/ ", "alumni.school.edu"]])("reads %s", (typed, domain) => {
    expect(domainIn(typed)).toBe(domain);
  });
  it.each(["", "alumni", "alumni.", "alumni.school.e", "alumni school.edu", "school.edu/x"])("waits at '%s'", (typed) => {
    expect(domainIn(typed)).toBeNull();
  });
});

describe("dnsRecordFor", () => {
  it.each([
    ["alumni.school.edu", "alumni", "school.edu"],
    ["alumni.umat.edu.gh", "alumni", "umat.edu.gh"],
    ["my.alumni.school.co.uk", "my.alumni", "school.co.uk"],
    ["www.school.io", "www", "school.io"],
  ])("%s is a CNAME named %s in %s", (domain, name, zone) => {
    expect(record(domain)).toEqual({ type: "CNAME", name, value: "domains.alumunion.com", zone });
  });

  it.each(["school.edu", "umat.edu.gh", "school.co"])("%s is an A record for the domain itself", (domain) => {
    expect(record(domain)).toEqual({ type: "A", name: "@", value: "207.154.217.100", zone: domain });
  });

  it("has nothing to offer a bare domain when the server's address is unknown", () => {
    expect(dnsRecordFor("school.edu", "domains.alumunion.com", null)).toBeNull();
  });

  it("writes the message with the same three values", () => {
    const text = dnsInstructions("alumni.umat.edu.gh", record("alumni.umat.edu.gh")!);
    expect(text).toContain("DNS settings of umat.edu.gh");
    expect(text).toContain("Type: CNAME\nName (or Host): alumni\nValue (or Target): domains.alumunion.com");
  });
});
