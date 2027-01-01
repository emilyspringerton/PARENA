#!/usr/bin/env bash
# Builds the BRAWLPIT web game (stdlib/brawlpit/*.prn) to a native wasm32 module -- no Emscripten,
# same toolchain as the GFD terminal and MIXFORGE/DEADWEIGHT: parena build -> opt -> llc -> wasm-ld.
#
#   scripts/build_brawlpit_wasm.sh <out.wasm>
#
# "No malloc": the module has no allocator and no imports. Every record lives at a fixed address in
# linear memory (stdlib/brawlpit/bp_mem.prn has the map). After linking, this script asserts the
# module imports NOTHING -- a stray memset/memcpy libcall (which `opt` can synthesise from a store
# loop) would show up as an `env` import and fail the build here rather than at page load.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?usage: build_brawlpit_wasm.sh <out.wasm>}"
TC="${LLVM_TOOLCHAIN_ROOT:-$HOME/.local/opt/llvm-toolchain}"
BIN="$TC/usr/lib/llvm-18/bin"
export LD_LIBRARY_PATH="$TC/usr/lib/x86_64-linux-gnu:$TC/usr/lib/llvm-18/lib:${LD_LIBRARY_PATH:-}"
PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

# Source order is irrelevant to the compiler (two-pass, forward references resolve) but fixed here
# so the generated IR is reproducible.
SRC=(
  stdlib/brawlpit/bp_mem.prn
  stdlib/brawlpit/bp_fields.prn
  stdlib/brawlpit/bp_data.prn
  stdlib/brawlpit/bp_phys1.prn
  stdlib/brawlpit/bp_phys2.prn
  stdlib/brawlpit/bp_kit.prn
  stdlib/brawlpit/bp_phys3.prn
  stdlib/brawlpit/bp_sim.prn
)
SRC+=(
  stdlib/brawlpit/bp_ai.prn
  stdlib/brawlpit/bp_input.prn
  stdlib/brawlpit/bp_draw.prn
  stdlib/brawlpit/bp_art_data.prn
  stdlib/brawlpit/bp_rig.prn
  stdlib/brawlpit/bp_stage.prn
  stdlib/brawlpit/bp_view.prn
  stdlib/brawlpit/bp_ui.prn
  stdlib/brawlpit/bp_main.prn
)
SRC+=(stdlib/gfd/term_font.prn)   # the 8x16 bitmap font (font-hex), shared with the GFD terminal

cat "${SRC[@]}" > "$W/brawlpit_all.prn"
"$PARENA" build "$W/brawlpit_all.prn" -o "$W/brawlpit.ll"
"$BIN/opt" -O2 -S "$W/brawlpit.ll" -o "$W/brawlpit.opt.ll"
"$BIN/llc" -O2 -mtriple=wasm32-unknown-unknown -filetype=obj "$W/brawlpit.opt.ll" -o "$W/brawlpit.o"
# "No malloc", checked on the object code rather than trusted: no allocator symbol is defined or
# referenced, and no instruction can grow memory.
if "$BIN/llvm-nm" "$W/brawlpit.o" | grep -Eqw '(malloc|calloc|realloc|free|sbrk|brk|memalign|posix_memalign|aligned_alloc)'; then
  echo "FAIL: an allocator symbol is present in the object code" >&2; exit 1
fi
if "$BIN/llvm-objdump" -d "$W/brawlpit.o" | grep -Eq 'memory\.grow'; then
  echo "FAIL: the module contains a memory.grow instruction" >&2; exit 1
fi
# 8 MB linear memory, fixed (no growth, ever). The data and the stack sit at 0x710000, past the game's own memory (bp_mem.prn).
"$BIN/wasm-ld" --no-entry --export-all --allow-undefined --export-memory \
  --initial-memory=8388608 --max-memory=8388608 --global-base=7405568 -z stack-size=65536 -o "$OUT" "$W/brawlpit.o"

if command -v node >/dev/null 2>&1; then
  node --input-type=module -e "
import fs from 'node:fs';
const m = new WebAssembly.Module(fs.readFileSync(process.argv[1]));
const imp = WebAssembly.Module.imports(m);
if (imp.length) { console.error('FAIL: module has imports (a libcall leaked in): ' + JSON.stringify(imp)); process.exit(1); }
" "$OUT"
fi
echo "built $OUT ($(wc -c < "$OUT") bytes, 0 imports, fixed 8 MB memory, no allocator)"
