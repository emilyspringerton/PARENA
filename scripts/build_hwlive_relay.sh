#!/usr/bin/env bash
# Build Hammer World Live's relay (stdlib/hwlive/relay.prn): PARENA -> TypeScript -> JavaScript for node 22+.
#   scripts/build_hwlive_relay.sh <out.mjs>
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:?usage: build_hwlive_relay.sh <out.mjs>}"
PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
"$PARENA" build stdlib/hwlive/relay.prn -o "$W/relay.ts" >/dev/null
node scripts/ts_strip.mjs "$W/relay.ts" "$out"   # node 22.13+ (module.stripTypeScriptTypes); errors are shown, not swallowed
echo "built $out ($(wc -c < "$out") bytes of JS, from PARENA)"
