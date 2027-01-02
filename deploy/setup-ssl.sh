#!/usr/bin/env bash
# Makes the HTTPS certificates renew themselves, using Cloudflare DNS. Run once on the server:
#   sudo bash /opt/alumunion-src/deploy/setup-ssl.sh
#
# Both certificates are wildcards, so Let's Encrypt wants a DNS TXT record as proof each time. Certbot's Cloudflare
# plugin adds and removes that record, so nobody has to. After this, certbot's own timer renews with no manual step.
#
# You need a Cloudflare API token limited to this one domain (My Profile, API Tokens, Create Token, "Edit zone DNS"
# template, Zone Resources: Include, Specific zone, your domain). The script asks for it and keeps it in a file only root
# can read. Never commit it. To replace it later: setup-ssl.sh --new-token
#
# It finds the certificates the live Nginx config uses and keeps their names and domains, so Nginx needs no change.
# Everything is tried against Let's Encrypt's test service first: if that fails, the live certificates are not touched.
# Safe to run again: certificates already set up are tested but not issued again.
#
# On a new server, where Nginx has no certificates yet, name the domains:
#   sudo PLATFORM_BASE_DOMAIN=alumunion.com ADMIN_BASE_DOMAIN=admin.alumunion.com ACME_EMAIL=you@example.com \
#     bash /opt/alumunion-src/deploy/setup-ssl.sh
set -euo pipefail

LIVE="${NGINX_LIVE_CONF:-/etc/nginx/sites-available/alumunion}"
LE_DIR=/etc/letsencrypt
CREDENTIALS="$LE_DIR/cloudflare.ini"
HOOK="$LE_DIR/renewal-hooks/deploy/reload-nginx.sh"

NEW_TOKEN=0
case "${1:-}" in
  "") ;;
  --new-token) NEW_TOKEN=1 ;;
  *) echo "Usage: sudo bash setup-ssl.sh [--new-token]"; exit 1 ;;
esac

[[ "$(id -u)" -eq 0 ]] || { echo "Run this with sudo."; exit 1; }

echo "== 1/5: Certbot's Cloudflare plugin =="
apt-get update -qq
apt-get install -y -qq certbot python3-certbot-dns-cloudflare
if [[ "$(certbot plugins 2>/dev/null)" != *dns-cloudflare* ]]; then
  echo "Certbot cannot see its Cloudflare plugin. It was probably installed with snap; if so, run these and try again:"
  echo "  snap set certbot trust-plugin-with-root=ok && snap install certbot-dns-cloudflare"
  exit 1
fi

echo "== 2/5: which certificates =="
NAMES=()
if [[ -f "$LIVE" ]]; then
  while IFS= read -r name; do NAMES+=("$name"); done < <(
    sed -nE 's#^[[:space:]]*ssl_certificate[[:space:]]+/etc/letsencrypt/live/([^/]+)/fullchain\.pem;.*#\1#p' "$LIVE" | sort -u)
fi
if [[ ${#NAMES[@]} -eq 0 ]]; then
  if [[ -z "${PLATFORM_BASE_DOMAIN:-}" || -z "${ADMIN_BASE_DOMAIN:-}" ]]; then
    echo "No certificates found in $LIVE. On a new server, set PLATFORM_BASE_DOMAIN and ADMIN_BASE_DOMAIN (see the top of this file)."
    exit 1
  fi
  NAMES=("$PLATFORM_BASE_DOMAIN" "$ADMIN_BASE_DOMAIN")
fi

# The domains on a certificate, one per line: what it covers today, or the wildcard set for one that does not exist yet.
domains_for() {
  local cert="$LE_DIR/live/$1/fullchain.pem"
  if [[ -f "$cert" ]]; then
    openssl x509 -in "$cert" -noout -ext subjectAltName | grep -o 'DNS:[^, ]*' | sed 's/^DNS://'
  else
    echo "*.$1"
    if [[ "$1" == "${PLATFORM_BASE_DOMAIN:-}" ]]; then echo "$1"; fi
  fi
}

for name in "${NAMES[@]}"; do
  domains="$(domains_for "$name")" || { echo "Could not read the domains on certificate '$name'."; exit 1; }
  echo "  $name: ${domains//$'\n'/, }"
done

echo "== 3/5: Cloudflare token =="
if [[ ! -s "$CREDENTIALS" || "$NEW_TOKEN" -eq 1 ]]; then
  read -rsp "Paste the Cloudflare API token (it will not be shown): " token
  echo
  token="${token//[[:space:]]/}"
  [[ -n "$token" ]] || { echo "No token given, nothing changed."; exit 1; }
  install -d -m 755 "$LE_DIR"
  install -m 600 /dev/null "$CREDENTIALS"
  printf 'dns_cloudflare_api_token = %s\n' "$token" > "$CREDENTIALS"
  unset token
  echo "Saved to $CREDENTIALS (only root can read it)."
else
  echo "Using the token already in $CREDENTIALS."
fi
chmod 600 "$CREDENTIALS"

# issue <certificate name> [extra certbot options]
issue() {
  local name="$1" domain
  shift
  local args=(certonly --non-interactive --agree-tos --cert-name "$name"
    --dns-cloudflare --dns-cloudflare-credentials "$CREDENTIALS" --dns-cloudflare-propagation-seconds 30)
  if [[ -n "${ACME_EMAIL:-}" ]]; then args+=(-m "$ACME_EMAIL"); fi
  while IFS= read -r domain; do args+=(-d "$domain"); done < <(domains_for "$name")
  certbot "${args[@]}" "$@"
}

echo "== 4/5: test run (live certificates are not touched) =="
for name in "${NAMES[@]}"; do
  if ! issue "$name" --dry-run; then
    echo
    echo "The test for '$name' failed, so no certificate was changed. Usual causes: the token is wrong or lacks DNS edit"
    echo "permission for this domain. Create a new one and run: sudo bash $0 --new-token"
    exit 1
  fi
done

echo "== 5/5: switch to automatic renewal =="
# Nginx only reads certificates when it starts or reloads, so reload it after every renewal.
install -d -m 755 "$(dirname "$HOOK")"
cat > "$HOOK" <<'HOOK_EOF'
#!/bin/sh
nginx -t && systemctl reload nginx
HOOK_EOF
chmod 755 "$HOOK"

for name in "${NAMES[@]}"; do
  if grep -qE '^authenticator = dns-cloudflare$' "$LE_DIR/renewal/$name.conf" 2>/dev/null; then
    echo "$name already renews through Cloudflare."
  else
    # --force-renewal because certbot only saves the new method when it really issues a certificate.
    issue "$name" --force-renewal
  fi
done

if ! nginx -t; then
  echo "The certificates are fine, but Nginx's config has an error, so it was not reloaded. Fix it, then: systemctl reload nginx"
  exit 1
fi
systemctl reload nginx

TIMER=""
for unit in certbot.timer snap.certbot.renew.timer; do
  if systemctl enable --now "$unit" 2>/dev/null; then TIMER="$unit"; break; fi
done
[[ -n "$TIMER" ]] || { echo "Certificates are issued, but certbot's renewal timer was not found, so they will NOT renew by themselves."; exit 1; }

# The same path the timer takes, against the test service.
for name in "${NAMES[@]}"; do certbot renew --cert-name "$name" --dry-run; done

echo
echo "Done. $TIMER checks twice a day and renews when a certificate is close to expiring:"
for name in "${NAMES[@]}"; do
  echo "  $name: valid until $(openssl x509 -in "$LE_DIR/live/$name/fullchain.pem" -noout -enddate | cut -d= -f2)"
done
