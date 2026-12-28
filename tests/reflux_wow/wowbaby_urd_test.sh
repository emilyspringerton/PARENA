#!/usr/bin/env bash
# Wow Baby to URD, end to end: the file that wowbaby_test.lua left goes through scripts/wowbaby-urd.sh into a real database, twice.
#   tests/reflux_wow/wowbaby_urd_test.sh <import-prices.sh> <folder left by wowbaby_test.lua> <urd>
# Without an urd (it needs LLVM 18) this says so and passes; .github/workflows/urd.yml has one.
set -euo pipefail
IMPORT="$1"; L="$2"; URD="${3:-}"
if [ -z "$URD" ] || [ ! -x "$URD" ]; then echo "wowbaby to urd: skipped, no urd at '$URD' (make urd)"; exit 0; fi
read -r POINTS LOW NAMES < "$L/want.txt"
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', wanted '$3'"; exit 1; fi; }
for n in once twice; do
  WOW_WTF_DIR="$L/WTF" WOWBABY_DB="$D/prices" URD_BIN="$URD" bash "$IMPORT" >/dev/null 2>"$D/err" || { cat "$D/err"; echo "FAIL importing $n"; exit 1; }
  is "read $n: the points" "$("$URD" query "$D/prices" 'count(*)')" "$POINTS"
  is "read $n: the sum of the lowest prices" "$("$URD" query "$D/prices" 'sum(price)')" "$LOW"
done
"$URD" compact "$D/prices" >/dev/null
is "compacted: the points" "$("$URD" info "$D/prices" | sed -n 's/^points *\([0-9]*\).*/\1/p')" "$POINTS"
is "whose they are" "$("$URD" query "$D/prices" 'count(price) by realm, side' | sed 's/  [0-9]*$//')" "realm=Den, the = one side=Horde"
is "the names" "$(wc -l < "$D/prices.names.tsv" | tr -d ' ')" "$NAMES"
if WOW_WTF_DIR="$D" WOWBABY_DB="$D/x" URD_BIN="$URD" bash "$IMPORT" >/dev/null 2>&1; then echo "FAIL no Account folder is an error"; exit 1; fi
echo "wowbaby to urd: ok"
