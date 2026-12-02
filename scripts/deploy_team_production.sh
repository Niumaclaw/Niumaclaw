#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SSH_KEY="${SSH_KEY:-$HOME/Downloads/hh123456.pem}"
SSH_USER="${SSH_USER:-root}"
SSH_HOST="${SSH_HOST:-115.29.184.198}"
REMOTE_BASE="${REMOTE_BASE:-/opt/niumaclaw}"
PACKAGE="${1:-}"
STAMP="${STAMP:-$(date +%Y%m%d%H%M%S)}"
REMOTE_TMP="/tmp/niumaclaw-team-$STAMP.tar.gz"
REMOTE_RELEASE="$REMOTE_BASE/releases/$STAMP"
PREVIOUS_RELEASE=""

if [ -z "$PACKAGE" ]; then
  latest="$(ls -1t "$ROOT"/artifacts/niumaclaw-team-linux-x64-*.tar.gz 2>/dev/null | head -1 || true)"
  if [ -n "$latest" ]; then
    PACKAGE="$latest"
  else
    cat >&2 <<'EOF'
Usage: scripts/deploy_team_production.sh path/to/niumaclaw-team-linux-x64-*.tar.gz

No package was provided and no package was found under ./artifacts.
Build one first with:
  scripts/package_team_linux_x64.sh
EOF
    exit 1
  fi
fi

if [ ! -f "$PACKAGE" ]; then
  echo "ERROR: package not found: $PACKAGE" >&2
  exit 1
fi

ssh_opts=(-i "$SSH_KEY" -o IdentitiesOnly=yes -o BatchMode=yes)
remote="$SSH_USER@$SSH_HOST"

echo "==> Preflight: $remote"
ssh "${ssh_opts[@]}" "$remote" "
  set -euo pipefail
  test -d '$REMOTE_BASE/current/team'
  test -f '$REMOTE_BASE/shared/env'
  systemctl is-active --quiet niumaclaw-team.service
  systemctl is-active --quiet niumaclaw-localnode.service
  systemctl is-active --quiet niumaclaw-postgres.service
  readlink -f '$REMOTE_BASE/current'
"

PREVIOUS_RELEASE="$(ssh "${ssh_opts[@]}" "$remote" "readlink -f '$REMOTE_BASE/current'")"
echo "==> Current release: $PREVIOUS_RELEASE"
echo "==> Uploading package: $PACKAGE"
scp -i "$SSH_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$PACKAGE" "$remote:$REMOTE_TMP"

echo "==> Creating release: $REMOTE_RELEASE"
ssh "${ssh_opts[@]}" "$remote" "
  set -euo pipefail
  mkdir -p '$REMOTE_RELEASE'
  cp -a '$REMOTE_BASE/current/localnode' '$REMOTE_RELEASE/localnode'
  mkdir -p '$REMOTE_RELEASE/team'
  tar -xzf '$REMOTE_TMP' -C '$REMOTE_RELEASE/team'
  rm -f '$REMOTE_TMP'
  test -x '$REMOTE_RELEASE/team/NiumaClaw.Team'
  test -f '$REMOTE_RELEASE/team/index.html'
  chown -R niumaclaw:niumaclaw '$REMOTE_RELEASE'
  chmod +x '$REMOTE_RELEASE/team/NiumaClaw.Team' '$REMOTE_RELEASE/localnode/NiumaClaw.LocalNode' 2>/dev/null || true
  sha256sum '$REMOTE_RELEASE/team/index.html' '$REMOTE_RELEASE/team/NiumaClaw.Team' 2>/dev/null || true
"

echo "==> Switching current symlink and restarting services"
ssh "${ssh_opts[@]}" "$remote" "
  set -euo pipefail
  ln -sfn '$REMOTE_RELEASE' '$REMOTE_BASE/current'
  systemctl restart niumaclaw-localnode.service
  systemctl restart niumaclaw-team.service
  sleep 3
  systemctl is-active --quiet niumaclaw-localnode.service
  systemctl is-active --quiet niumaclaw-team.service
  curl -fsS --max-time 10 http://127.0.0.1:14055/api/auth/me >/tmp/niumaclaw-auth-check.json
  grep -q 'authenticated' /tmp/niumaclaw-auth-check.json
"

echo "==> Verifying public endpoint"
if curl -fsS --max-time 20 https://niuma.wiki/api/auth/me | grep -q 'authenticated'; then
  echo "Deploy OK: https://niuma.wiki/api/auth/me responded normally."
  echo "Previous release for rollback: $PREVIOUS_RELEASE"
else
  cat >&2 <<EOF
ERROR: public verification failed. Rolling back to $PREVIOUS_RELEASE
EOF
  ssh "${ssh_opts[@]}" "$remote" "
    set -euo pipefail
    ln -sfn '$PREVIOUS_RELEASE' '$REMOTE_BASE/current'
    systemctl restart niumaclaw-localnode.service
    systemctl restart niumaclaw-team.service
  "
  exit 1
fi
