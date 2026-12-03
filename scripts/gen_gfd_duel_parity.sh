#!/usr/bin/env bash
# gen_gfd_duel_parity.sh -- regenerate GoblinFoxDragon/server/duel/testdata/duel_parity.txt
# FROM stdlib/gfd/duel_protocol.prn's generated C.
#
# Rows are never hand-written. The Go authority (server/duel/lifecycle.go) is checked against these
# rows by server/duel/parity_test.go; a disagreement means either the .prn mirror or the Go table
# changed without the other, so fix the side that is wrong and re-run this, never edit the fixture.
#
# The module is scalar-only, so the dumper supplies an empty parena_runtime.h in a temp dir rather
# than pulling PARENA's real runtime (which unconditionally includes SDL2, not needed or installed
# for a pure-integer module).
#
# Format: question a b c d | answer
#   0 phase end-reason is-winner 0 | outcome       (duel-outcome)
#   1 phase transition role 0     | allowed       (duel-transition-allowed)
#
# Usage: scripts/gen_gfd_duel_parity.sh   (PARENA_BIN and GFD_DIR are overridable)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${GFD_DIR:-$root/../GoblinFoxDragon}/server/duel/testdata/duel_parity.txt"
prn="$root/stdlib/gfd/duel_protocol.prn"

if [[ -n "${PARENA_BIN:-}" ]]; then
    parena="$PARENA_BIN"
elif [[ -x "$root/parena" ]]; then
    parena="$root/parena"
else
    parena="$root/.parena-bootstrap"
fi
[[ -x "$parena" ]] || { echo "no parena binary: build it with 'make parena' or set PARENA_BIN" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

"$parena" build "$prn" -o "$tmp/duel_protocol.c"
cat > "$tmp/parena_runtime.h" <<'H'
#ifndef PARENA_RUNTIME_H
#define PARENA_RUNTIME_H
#endif
H

cat > "$tmp/dump.c" <<'C'
#include <stdio.h>
#include "duel_protocol.c"

static void row(int q, int a, int b, int c, int answer) {
    printf("%d %d %d %d | %d\n", q, a, b, c, answer);
}

int main(void) {
    puts("# duel_parity.txt -- emitted from PARENA/stdlib/gfd/duel_protocol.prn via scripts/gen_gfd_duel_parity.sh.");
    puts("# Asserted by GoblinFoxDragon/server/duel/parity_test.go against lifecycle.go. Do not hand-edit.");
    puts("#");
    puts("#   0 phase end-reason is-winner | outcome");
    puts("#   1 phase transition role       | allowed");
    puts("# phase 0 IDLE 1 PENDING 2 ACTIVE 3 DONE; end-reason 0 NONE 1 HP 2 FORFEIT 3 EXPIRED 4 CANCELLED");
    puts("# outcome 0 NONE 1 WON 2 LOST 3 FORFEIT 4 CANCELLED");
    puts("# transition 1 CHALLENGE 2 ACCEPT 3 FORFEIT 4 HP 5 EXPIRE; role 1 CHALLENGER 2 DEFENDER 4 SYSTEM");
    puts("");

    puts("# duel-outcome");
    for (int phase = 0; phase <= 3; phase++) {
        for (int reason = 0; reason <= 4; reason++) {
            for (int winner = 0; winner <= 1; winner++) {
                row(0, phase, reason, winner, duel_outcome(phase, reason, winner));
            }
        }
    }

    puts("# duel-transition-allowed");
    for (int phase = 0; phase <= 3; phase++) {
        for (int transition = 1; transition <= 5; transition++) {
            for (int role = 1; role <= 4; role++) {
                if (role == 3) continue; /* no such role bit */
                row(1, phase, transition, role, duel_transition_allowed(phase, transition, role));
            }
        }
    }
    return 0;
}
C

cc -std=c99 -Wall -Wextra -Werror -I "$tmp" -o "$tmp/dump" "$tmp/dump.c"
mkdir -p "$(dirname "$out")"
"$tmp/dump" > "$out"
echo "wrote $out"
