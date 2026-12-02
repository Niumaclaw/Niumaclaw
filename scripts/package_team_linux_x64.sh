#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT/artifacts}"
PUBLISH_DIR="${PUBLISH_DIR:-$ROOT/publish/team-linux-x64}"
STAMP="${STAMP:-$(date +%Y%m%d%H%M%S)}"
PACKAGE="$OUT_DIR/niumaclaw-team-linux-x64-$STAMP.tar.gz"

cd "$ROOT"

if ! command -v dotnet >/dev/null 2>&1; then
  cat >&2 <<'EOF'
ERROR: dotnet SDK is not installed on this machine.
Install .NET 10 SDK first, then rerun this script.
EOF
  exit 1
fi

mkdir -p "$OUT_DIR"
rm -rf "$PUBLISH_DIR"

# Match the production host architecture: Linux x86_64.
# Production currently runs a self-contained CoreCLR publish (apphost + DLL + runtime files),
# not a single Native AOT binary, so use PublishAot=false here. This also allows cross-publishing
# from macOS without a Linux linker toolchain.
dotnet publish NiumaClaw.Team.csproj \
  -c Release \
  -r linux-x64 \
  --self-contained true \
  -p:PublishAot=false \
  -p:StripSymbols=false \
  -p:DebugType=none \
  -o "$PUBLISH_DIR"

# Ensure external frontend/static files are packaged next to the executable.
# This prevents the service from falling back to the large embedded/stale HtmlContent string.
cp -f "$ROOT/index.html" "$PUBLISH_DIR/index.html"
if [ -f "$ROOT/NiumaClaw.Team/agent_runner.py" ]; then
  cp -f "$ROOT/NiumaClaw.Team/agent_runner.py" "$PUBLISH_DIR/agent_runner.py"
elif [ -f "$ROOT/agent_runner.py" ]; then
  cp -f "$ROOT/agent_runner.py" "$PUBLISH_DIR/agent_runner.py"
fi

chmod +x "$PUBLISH_DIR/NiumaClaw.Team" 2>/dev/null || true

(
  cd "$PUBLISH_DIR"
  tar -czf "$PACKAGE" .
)

sha256sum "$PACKAGE" 2>/dev/null || shasum -a 256 "$PACKAGE"
echo "PACKAGE=$PACKAGE"
