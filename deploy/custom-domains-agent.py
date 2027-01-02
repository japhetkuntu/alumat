#!/usr/bin/env python3
"""Sets up institutions' own domains on this server: certificate, Nginx site, and taking both down again.

Runs all the time as root (alumni-custom-domains.service, installed by setup-custom-domains.sh). Every few seconds it asks the
Platform API what to do, does it, and reports back. Without --watch it does one round and stops. The API never gets rights on the server; this job does only three fixed things with a
host name that it checks itself.

Each domain gets its own file, /etc/nginx/sites-enabled/alumunion-domain-<domain>.conf. Its HTTPS part is a copy of the live
member portal's server block with the name and certificate swapped, and is refreshed on every run, so a later change to the main
config (security headers, limits) reaches these domains too. The main config itself is never edited. Nginx is only reloaded
after `nginx -t` passes; otherwise the previous files are put back.

Certificates use the HTTP check, so nothing is needed in the institution's DNS beyond pointing at us, and certbot's own timer
renews them.
"""
import fcntl
import json
import os
import re
import socket
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.request

MAIN_CONF = os.environ.get("NGINX_LIVE_CONF", "/etc/nginx/sites-available/alumunion")
SITES_DIR = os.environ.get("NGINX_SITES_DIR", "/etc/nginx/sites-enabled")
API_ENV = os.environ.get("PLATFORM_API_ENV", "/etc/alumunion/platform-api.env")
API_URL = os.environ.get("PLATFORM_API_URL", "http://127.0.0.1:5003") + "/api/v1/domain-agent"
WEBROOT = os.environ.get("ACME_WEBROOT", "/var/www/alumunion/acme")
LIVE_CERTS = "/etc/letsencrypt/live"
LOCK = os.environ.get("AGENT_LOCK", "/run/alumni-custom-domains.lock")
MEMBER_APP = "proxy_pass http://127.0.0.1:3002;"
PAUSE = 10  # seconds between rounds
HOST = re.compile(r"\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]\Z")


class SetupError(Exception):
    """Something went wrong that platform staff should read. The message is shown to them."""


def log(message):
    print(message, flush=True)


def run(*command, timeout=300):
    return subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)


# ── Platform API ──────────────────────────────────────────────────────────────

def agent_key():
    with open(API_ENV) as f:
        for line in f:
            name, _, value = line.strip().partition("=")
            if name == "CustomDomains__AgentKey":
                return value.strip().strip('"')
    raise SystemExit(f"CustomDomains__AgentKey is not set in {API_ENV}. Run setup-custom-domains.sh.")


def call(path, body=None):
    request = urllib.request.Request(
        API_URL + path, data=None if body is None else json.dumps(body).encode(),
        headers={"X-Agent-Key": agent_key(), "Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response).get("data")


def report(item, outcome, problem=None):
    try:
        call(f"/{item['id']}/report", {"outcome": outcome, "problem": problem})
    except urllib.error.HTTPError as e:
        if e.code == 404:  # removed altogether meanwhile, so nothing will ever ask for it to be taken down
            log(f"{item['domain']}: no longer wanted, taking it down")
            remove(item["domain"])
            return
        if e.code != 409:  # 409: staff changed it meanwhile, and the next plan says what to do instead
            raise
        log(f"{item['domain']}: changed while working on it, leaving it to the next run")


# ── Nginx ─────────────────────────────────────────────────────────────────────

def server_blocks(text):
    """The top-level server { } blocks. Braces inside comments do not count."""
    blocks, start, depth = [], None, 0
    lines = text.splitlines(keepends=True)
    for number, line in enumerate(lines):
        code = re.sub(r"(^|\s)#.*", "", line)
        if start is None and depth == 0 and re.match(r"\s*server\s*\{", code):
            start = number
        depth += code.count("{") - code.count("}")
        if start is not None and depth == 0:
            blocks.append("".join(lines[start:number + 1]))
            start = None
    return blocks


def http_block(domain):
    return f"""server {{
	listen 80;
	listen [::]:80;
	server_name {domain};

	location ^~ /.well-known/acme-challenge/ {{
		root {WEBROOT};
		default_type text/plain;
	}}

	location / {{
		return 301 https://$host$request_uri;
	}}
}}
"""


def https_block(domain, main_conf):
    """The live member portal's HTTPS block, answering for this domain with its own certificate."""
    found = [b for b in server_blocks(main_conf) if MEMBER_APP in b and re.search(r"^\s*listen\s+443\b", b, re.M)]
    if len(found) != 1:
        raise SetupError(f"Could not find the member portal's HTTPS server block in {MAIN_CONF}.")
    block = found[0]
    for pattern, value in (
        (r"^(\s*)server_name\s[^;]*;", rf"\g<1>server_name {domain};"),
        (r"^(\s*)ssl_certificate\s[^;]*;", rf"\g<1>ssl_certificate     {LIVE_CERTS}/{domain}/fullchain.pem;"),
        (r"^(\s*)ssl_certificate_key\s[^;]*;", rf"\g<1>ssl_certificate_key {LIVE_CERTS}/{domain}/privkey.pem;"),
    ):
        block, count = re.subn(pattern, value, block, flags=re.M)
        if count != 1:
            raise SetupError(f"The member portal's server block in {MAIN_CONF} does not look as expected.")
    # It is the institution's domain: never tell browsers to force HTTPS on their other sites, or to make this listener the default.
    block = re.sub(r"(Strict-Transport-Security\s+\"[^\"]*?);\s*includeSubDomains", r"\1", block, flags=re.I)
    return re.sub(r"^(\s*listen\b[^;]*?)\s+default_server", r"\1", block, flags=re.M)


def conf_path(domain):
    return os.path.join(SITES_DIR, f"alumunion-domain-{domain}.conf")


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except FileNotFoundError:
        return None


def write(path, text):
    if text is None:
        if os.path.exists(path):
            os.remove(path)
        return
    with open(path + ".new", "w") as f:
        f.write(text)
    os.replace(path + ".new", path)


def apply(changes):
    """Writes the given files ({path: text, or None to delete}) and reloads Nginx. Puts everything back if Nginx refuses them."""
    before = {path: read(path) for path in changes}
    if before == changes:
        return
    for path, text in changes.items():
        write(path, text)
    test = run("nginx", "-t")
    if test.returncode != 0:
        for path, text in before.items():
            write(path, text)
        log(test.stderr)
        raise SetupError("Nginx refused the configuration, so nothing was changed on the server. Its log has the details.")
    reload = run("systemctl", "reload", "nginx")
    if reload.returncode != 0:
        raise SetupError("Nginx could not be reloaded.")


# ── The three jobs ────────────────────────────────────────────────────────────

def get_certificate(domain):
    os.makedirs(WEBROOT, mode=0o755, exist_ok=True)
    result = run("certbot", "certonly", "--non-interactive", "--agree-tos", "--keep-until-expiring", "--webroot", "-w", WEBROOT,
                 "--cert-name", domain, "-d", domain)
    if result.returncode != 0:
        output = result.stdout + result.stderr
        log(output)
        detail = re.search(r"^\s*(?:Detail|Error):\s*(.+)$", output, re.M)
        limited = re.search(r"too many [^\n]*", output)
        reason = detail.group(1) if detail else limited.group(0) if limited else "see the server job's log"
        raise SetupError(f"Could not get a certificate: {reason}")


def check_live(domain):
    """Asks this server for the site by name, over HTTPS, with the certificate checked as a browser would."""
    problem = None
    for _ in range(5):
        try:
            with socket.create_connection(("127.0.0.1", 443), timeout=10) as raw:
                with ssl.create_default_context().wrap_socket(raw, server_hostname=domain) as tls:
                    tls.sendall(f"GET /health HTTP/1.1\r\nHost: {domain}\r\nConnection: close\r\n\r\n".encode())
                    status = tls.recv(64).split(b"\r\n")[0].decode()
            if " 200" in status:
                return
            problem = status
        except OSError as e:  # includes TLS errors
            problem = str(e)
        time.sleep(2)  # a reload takes a moment to reach every worker
    raise SetupError(f"The certificate is ready, but the site did not answer correctly: {problem}")


def set_up(domain):
    path = conf_path(domain)
    before = read(path)
    try:
        https = https_block(domain, read(MAIN_CONF) or "")
        apply({path: http_block(domain)})
        get_certificate(domain)
        apply({path: http_block(domain) + "\n" + https})
        check_live(domain)
    except Exception:
        try:
            apply({path: before})
        except SetupError as e:
            log(f"{domain}: could not undo: {e}")
        raise


def remove(domain):
    apply({conf_path(domain): None})
    if os.path.exists(f"/etc/letsencrypt/renewal/{domain}.conf"):
        result = run("certbot", "delete", "--non-interactive", "--cert-name", domain)
        if result.returncode != 0:
            log(result.stdout + result.stderr)
            raise SetupError("Could not delete the certificate.")


def refresh(domains):
    """Brings working domains in line with the main config after it changed."""
    main_conf = read(MAIN_CONF) or ""
    apply({conf_path(d): http_block(d) + "\n" + https_block(d, main_conf) for d in domains})


def main():
    with open(LOCK, "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            log("Already running.")
            return 0
        if "--watch" not in sys.argv:
            return work()
        while True:
            try:
                work()
            except Exception as e:  # one bad round must not stop the job
                log(f"This round failed: {e}")
            time.sleep(PAUSE)


def work():
    try:
        plan = call("/plan")
    except (urllib.error.URLError, TimeoutError) as e:
        log(f"Platform API did not answer: {e}")  # restarting for a deploy, for example; the next run tries again
        return 1

    for name in ("remove", "setup", "active"):
        bad = [i for i in plan[name] if not HOST.match(i["domain"])]
        if bad:
            raise SystemExit(f"Refusing host names that do not look right: {bad}")

    failed = False
    for item in plan["remove"]:
        try:
            remove(item["domain"])
            report(item, "removed")
            log(f"{item['domain']}: removed")
        except Exception as e:  # stays "Removing", so the next run tries again
            failed = True
            log(f"{item['domain']}: could not remove: {e}")

    if plan["active"]:
        try:
            refresh([i["domain"] for i in plan["active"]])
        except Exception as e:
            failed = True
            log(f"Could not refresh the working domains: {e}")

    for item in plan["setup"]:
        try:
            set_up(item["domain"])
        except Exception as e:
            failed = True
            log(f"{item['domain']}: {e}")
            report(item, "failed", str(e) if isinstance(e, SetupError) else "Something went wrong on the server. Its job log has the details.")
        else:
            report(item, "active")
            log(f"{item['domain']}: active")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
