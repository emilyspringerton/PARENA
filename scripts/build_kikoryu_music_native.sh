#!/usr/bin/env bash
# Builds Kikoryu's soundtrack (stdlib/shankpit_survival/sv_music.prn and the sound primitives under it), alone, to one native object
# for a C program: SHANKPIT's BIG_O (founder 2026-12-23: "can we steal some of the music from GFD").
#
#   scripts/build_kikoryu_music_native.sh <out.o> [llc -mtriple]    x86_64-w64-windows-gnu, x86_64-linux-gnu,
#                                                                   aarch64-linux-android26, armv7a-linux-androideabi26, ...
#
# Same road as build_hamr_world_native.sh, but the exports are named km_* (km_restart, km_track, km_render, ...) and the linear
# memory is km_mem, so it links beside Hamr World's own object (sp_*, parena_mem). Everything else is internal, and what nothing
# calls is dropped. The renaming is done on the IR: llvm-objcopy cannot do it for Windows objects.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?usage: build_kikoryu_music_native.sh <out.o> [triple]}"
TRIPLE="${2:-}"
TC="${LLVM_TOOLCHAIN_ROOT:-$HOME/.local/opt/llvm-toolchain}"
BIN="$TC/usr/lib/llvm-18/bin"
export LD_LIBRARY_PATH="$TC/usr/lib/x86_64-linux-gnu:$TC/usr/lib/llvm-18/lib:${LD_LIBRARY_PATH:-}"
PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
cat stdlib/mixforge/mixer.prn stdlib/mixforge/sampler.prn stdlib/media/synth.prn \
    stdlib/shankpit_survival/sv_music.prn stdlib/shankpit_survival/sv_music_alone.prn > "$W/km.prn"
"$PARENA" build "$W/km.prn" -o "$W/km.native.ll" >/dev/null
sed -E 's/@sp_music_/@km_/g; s/@parena_mem\b/@km_mem/g' "$W/km.native.ll" > "$W/km.ll"
API="$(grep -oE '^define [^@]*@km_[a-z0-9_]+' "$W/km.ll" | sed 's/.*@//' | paste -sd,),km_mem"
"$BIN/opt" -passes="internalize,default<O2>" -internalize-public-api-list="$API" -S "$W/km.ll" -o "$W/km.opt.ll"
"$BIN/llc" -O2 ${TRIPLE:+-mtriple="$TRIPLE"} -relocation-model=pic -filetype=obj "$W/km.opt.ll" -o "$OUT"
undef="$("$BIN/llvm-nm" -u "$OUT" | awk '{print $2}' | grep -vxE 'floorf?|memset|memcpy|memmove|_fltused|___chkstk_ms|__stack_chk_(fail|guard)|__aeabi_[a-z0-9]+' || true)"
if [ -n "$undef" ]; then echo "FAIL: unexpected undefined symbols: $undef" >&2; exit 1; fi
echo "built $OUT (${TRIPLE:-host}; $("$BIN/llvm-nm" --defined-only -g "$OUT" | grep -c ' T km_') km_* exports + km_mem, $(wc -c < "$OUT") bytes)"
