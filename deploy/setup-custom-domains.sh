#!/usr/bin/env bash
# Lets institutions use their own domain for the member portal. Run once on the server, after deploying the Platform API that has it:
#   sudo bash /opt/alumunion-src/deploy/setup-custom-domains.sh
#
# It gives the Platform API and the server job a shared key, and installs the job (custom-domains-agent.py) on a two-minute timer.
# Safe to run again; do so after pulling a new version of the job. After this, domains are added in the platform portal.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE=/etc/alumunion/platform-api.env
LIVE="${NGINX_LIVE_CONF:-/etc/nginx/sites-available/alumunion}"
HOOK=/etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh

[[ "$(id -u)" -eq 0 ]] || { echo "Run this with sudo."; exit 1; }
[[ -f "$ENV_FILE" ]] || { echo "Cannot find $ENV_FILE."; exit 1; }
grep -qE '^[[:space:]]*listen[[:space:]]+443' "$LIVE" || { echo "$LIVE has no HTTPS yet. Set that up first (setup-ssl.sh)."; exit 1; }

command -v certbot >/dev/null && command -v python3 >/dev/null || { apt-get update -qq; apt-get install -y -qq certbot python3; }

if ! grep -qE '^CustomDomains__AgentKey=.{32,}' "$ENV_FILE"; then
  sed -i '/^CustomDomains__AgentKey=/d' "$ENV_FILE"
  printf '\nCustomDomains__AgentKey=%s\n' "$(openssl rand -hex 32)" >> "$ENV_FILE"
  echo "Added a key to $ENV_FILE. Restarting the Platform API so it reads it."
  systemctl restart alumni-platform-api
fi

# Renewed certificates are only used after a reload. setup-ssl.sh installs the same hook.
if [[ ! -f "$HOOK" ]]; then
  install -d -m 755 "$(dirname "$HOOK")"
  printf '#!/bin/sh\nnginx -t && systemctl reload nginx\n' > "$HOOK"
  chmod 755 "$HOOK"
fi

install -d -m 755 /usr/local/lib/alumunion /var/www/alumunion/acme
install -m 755 "$HERE/custom-domains-agent.py" /usr/local/lib/alumunion/custom-domains-agent.py

cat > /etc/systemd/system/alumni-custom-domains.service <<'EOF'
[Unit]
Description=Alumni Portal: set up institutions' own domains
After=network-online.target nginx.service alumni-platform-api.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 /usr/local/lib/alumunion/custom-domains-agent.py
TimeoutStartSec=30min
SyslogIdentifier=alumni-custom-domains
EOF
cat > /etc/systemd/system/alumni-custom-domains.timer <<'EOF'
[Unit]
Description=Alumni Portal: check institutions' own domains every two minutes

[Timer]
OnBootSec=2min
OnUnitInactiveSec=2min

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now alumni-custom-domains.timer

echo "Trying one run..."
for _ in $(seq 1 30); do
  curl -fsS -o /dev/null http://127.0.0.1:5003/health 2>/dev/null && break
  sleep 2
done
if systemctl start alumni-custom-domains.service; then
  echo "Done. Add a domain in the platform portal: an institution, Branding, Member portal domain."
else
  journalctl -u alumni-custom-domains -n 15 --no-pager
  echo "The job is installed but this run did not work (see above). A 404 means the Platform API on this server does not have this feature yet: deploy it, then run this again."
  exit 1
fi
