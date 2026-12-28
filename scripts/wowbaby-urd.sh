#!/usr/bin/env bash
# scripts/wowbaby-urd.sh -- Wow Baby's scans into an URD database (stdlib/tsdb). Run it after pressing Sync, or after logging out: the game writes an add-on's
# data only then. It may be run as often as you like; what is in already does not go in twice.
#
# Environment:
#   WOW_WTF_DIR     REQUIRED. The client's WTF folder
#   WOWBABY_DB      REQUIRED. The database's folder (made if missing), outside every repository
#   URD_BIN         urd (default: urd beside this script, else build/urd/urd, else on the PATH)
#   WOWBABY_ADDON / WOWBABY_VAR   the add-on's folder / its global   (WowBaby / WowBabyDB)
#   LUA51           a Lua 5.1 interpreter (lua5.1)
# Item names go to <database>.names.tsv. Exit codes: 0 done; 1 a file was skipped or a line not understood; 2 setup error.
# usage: scripts/wowbaby-urd.sh [--lots]
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$here/wowbaby_urd.lua" ]; then lib="$here"; else lib="$here/../runtime/wow"; fi
LUA51="${LUA51:-lua5.1}"; ADDON="${WOWBABY_ADDON:-WowBaby}"; VAR="${WOWBABY_VAR:-WowBabyDB}"
die() { echo "wowbaby-urd: $*" >&2; exit 2; }
[ -n "${WOW_WTF_DIR:-}" ] || die "WOW_WTF_DIR is not set"
[ -n "${WOWBABY_DB:-}" ] || die "WOWBABY_DB is not set"
[ -d "$WOW_WTF_DIR/Account" ] || die "no Account folder under WOW_WTF_DIR=$WOW_WTF_DIR"
command -v "$LUA51" >/dev/null 2>&1 || die "no Lua 5.1 at LUA51=$LUA51"
URD="${URD_BIN:-}"
if [ -z "$URD" ]; then for u in "$here/urd" "$here/urd.exe" "$here/../build/urd/urd" "$(command -v urd || true)"; do [ -n "$u" ] && [ -x "$u" ] && { URD="$u"; break; }; done; fi
[ -n "$URD" ] || die "no urd (make urd, or set URD_BIN)"
files=()
for f in "$WOW_WTF_DIR"/Account/*/SavedVariables/"$ADDON".lua; do [ -f "$f" ] && files+=("$f"); done
[ ${#files[@]} -gt 0 ] || die "no $ADDON.lua yet: press Sync at the auction house, and again when the scan is done"
"$LUA51" "$lib/wowbaby_urd.lua" "$lib/journal_reader.lua" "$VAR" "$@" --names "${WOWBABY_DB%/}.names.tsv" "${files[@]}" | "$URD" write "$WOWBABY_DB"
s=("${PIPESTATUS[@]}")
[ "${s[1]}" -ge 2 ] && exit 2
[ "${s[0]}" -eq 0 ] && [ "${s[1]}" -eq 0 ]
