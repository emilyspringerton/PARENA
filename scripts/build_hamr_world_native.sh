#!/usr/bin/env bash
# Builds Hamr World (the SHANKPHONE SURVIVAL pane's game: the shankpit-460 engine + stdlib/shankpit_survival) to ONE native
# object for a C program -- the SHANKPIT OG app (founder 2026-11-30: "can we actually use PARENA to ship HAMR WORLD to the
# SHANKPIT OG APP? The main C app? it just replaces shankpit 'survival' mode").
#
#   scripts/build_hamr_world_native.sh <out.o> [llc -mtriple]     e.g. aarch64-linux-android26, armv7a-linux-androideabi26,
#                                                                   x86_64-linux-gnu (default: the host)
#
# Same source list as survival.wasm (scripts/build_shankpit_survival_wasm.sh), through the LLVM emitter's native mode
# (`-o x.native.ll`: linear memory is the module's own 8 MB `parena_mem`, src/emit_llvm.c emit_addr). The exports are the
# wasm module's (`sp_init`, `sp_frame`, `sp_key`, ... `sp_fb_addr`), as C functions; the host reads the framebuffer at
# parena_mem + sp_fb_addr(). Every other symbol (~5000 internal defns: `rgb`, `clamp`, `draw_text`, ...) is made local so
# it cannot collide with the host's C. Needs only libm (floor/floorf) and memset from the C library (+ the ARM EABI helpers on armv7).
# tests/hamr_world_native_test.sh checks the native build renders bit-for-bit what the wasm renders.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?usage: build_hamr_world_native.sh <out.o> [triple]}"
TRIPLE="${2:-}"
TC="${LLVM_TOOLCHAIN_ROOT:-$HOME/.local/opt/llvm-toolchain}"
BIN="$TC/usr/lib/llvm-18/bin"
export LD_LIBRARY_PATH="$TC/usr/lib/x86_64-linux-gnu:$TC/usr/lib/llvm-18/lib:${LD_LIBRARY_PATH:-}"
PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

mapfile -t SRC < <(grep -v '^#' stdlib/shankpit_survival/MODULES | grep -v '^$')
SRC+=(stdlib/gfd/term_font.prn)
cat "${SRC[@]}" > "$W/hamr_world.prn"
"$PARENA" build "$W/hamr_world.prn" -o "$W/hamr_world.native.ll" >/dev/null
"$BIN/opt" -O2 -S "$W/hamr_world.native.ll" -o "$W/hamr_world.opt.ll"
"$BIN/llc" -O2 ${TRIPLE:+-mtriple="$TRIPLE"} -relocation-model=pic -filetype=obj "$W/hamr_world.opt.ll" -o "$W/hamr_world.o"
"$BIN/llvm-objcopy" --wildcard --keep-global-symbol='sp_*' --keep-global-symbol=parena_mem "$W/hamr_world.o" "$OUT"
undef="$("$BIN/llvm-nm" -u "$OUT" | awk '{print $2}' | grep -vxE 'floorf?|memset|memcpy|memmove|__stack_chk_(fail|guard)|__aeabi_[a-z0-9]+' || true)"
if [ -n "$undef" ]; then echo "FAIL: unexpected undefined symbols: $undef" >&2; exit 1; fi
echo "built $OUT (${TRIPLE:-host}; $("$BIN/llvm-nm" --defined-only -g "$OUT" | grep -c ' T sp_') sp_* exports + parena_mem, $(wc -c < "$OUT") bytes)"
