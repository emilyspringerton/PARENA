#!/usr/bin/env bash
# The soundtrack built alone (scripts/build_kikoryu_music_native.sh) plays what Hamr World's own module plays, sample for sample; it
# starts over, changes tracks at the next bar and follows the host's word; and it builds for Windows and Android.
# Needs node, gcc and the LLVM toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
D=tests/kikoryu_music_native; fail=0
scripts/build_shankpit_survival_wasm.sh "$W/survival.wasm" >/dev/null &
scripts/build_kikoryu_music_native.sh "$W/km.o" >/dev/null
wait $!
gcc -O2 -Wall -o "$W/km_test" "$D/km_test.c" "$W/km.o" -lm
for t in 2 6; do
  a="$("$W/km_test" hash $t 40)"; b="$(node "$D/km_wasm.mjs" "$W/survival.wasm" $t 40)"
  if [ "$a" = "$b" ]; then echo "PASS: track $t, 40 s: sample for sample Hamr World's ($a)"; else echo "FAIL: track $t: alone $a, Hamr World $b"; fail=1; fi
done
"$W/km_test" || fail=1
for t in x86_64-w64-windows-gnu aarch64-linux-android26 armv7a-linux-androideabi26 x86_64-linux-android26; do
  if scripts/build_kikoryu_music_native.sh "$W/$t.o" "$t" >/dev/null; then echo "PASS: builds for $t"; else echo "FAIL: build for $t"; fail=1; fi
done
exit $fail
