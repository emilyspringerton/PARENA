#!/usr/bin/env bash
# Hamr World native == Hamr World wasm, bit for bit. Builds survival.wasm and the native object (build_hamr_world_native.sh),
# drives both with one input script (tests/hamr_world_native/parity_script.txt: the title, the arena, a walk, New Handington,
# the Meadow) and compares a hash of the 640x360 framebuffer at every checkpoint. Then cross-builds the Android objects.
# Needs node, gcc and the LLVM toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
D=tests/hamr_world_native
scripts/build_shankpit_survival_wasm.sh "$W/survival.wasm" >/dev/null
scripts/build_hamr_world_native.sh "$W/hw.o"
gcc -O2 -o "$W/parity_native" "$D/parity_native.c" "$W/hw.o" -lm
"$W/parity_native" "$D/parity_script.txt" > "$W/native.txt"
node "$D/parity_wasm.mjs" "$W/survival.wasm" "$D/parity_script.txt" > "$W/wasm.txt"
pass=0; fail=0
while read -r tag nh && read -r _ wh <&3; do
  if [ "$nh" = "$wh" ]; then echo "PASS: $tag: native framebuffer == wasm ($nh)"; pass=$((pass+1))
  else echo "FAIL: $tag: native $nh != wasm $wh"; fail=$((fail+1)); fi
done < "$W/native.txt" 3< "$W/wasm.txt"
[ "$(wc -l < "$W/native.txt")" -ge 6 ] || { echo "FAIL: too few checkpoints"; fail=$((fail+1)); }
for t in aarch64-linux-android26 armv7a-linux-androideabi26; do
  if scripts/build_hamr_world_native.sh "$W/hw-$t.o" "$t" >/dev/null; then echo "PASS: builds for $t"; pass=$((pass+1))
  else echo "FAIL: build for $t"; fail=$((fail+1)); fi
done
echo; echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
