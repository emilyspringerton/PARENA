# Bazel (MODULE.bazel, src/BUILD.bazel, tests/BUILD.bazel) is CI's and this
# repo's primary build system as of 2026-08-20 -- `bazel build //...` /
# `bazel test //tests:test_lexer_parser`. This Makefile is kept alongside
# for the fastest possible local edit-compile-test loop (no Bazel analysis
# overhead for a 5-file C project) — both stay in sync by hand since
# there's no codegen step between them yet.
CC := gcc
CFLAGS := -std=c99 -Wall -Wextra -pedantic -g

SRC := src/arena.c src/ast.c src/lexer.c src/parser.c src/region.c src/emit.c src/emit_ts.c src/emit_java.c src/emit_lua.c src/emit_llvm.c src/fmt.c src/i18n.c
OBJ := $(SRC:.c=.o)

.PHONY: all build test test-netkit test-i18n test-reflux-wow test-wasm-surface test-level-wasm-build test-forgedinface test-forgedlevel test-worldmap test-unicode test-emit-ts test-emit-java test-emit-lua test-usb-serial-java test-base4 test-base4-vector test-base4-matrix test-base4-pattern test-mag-gematria test-papercraft-note-version test-datetime test-http-router test-http-routes test-http-controller test-process test-log-jsonl test-log-projector test-mixforge-import test-mixforge-dsp test-media-synth test-git test-ami test-bstree test-v16-lexer test-v16-parser test-v16-engine v16-wasm test-v16-wasm test-sip-message test-sip-sdp test-sip-transaction test-dtmf test-g711 test-net-proxy test-net-udp test-net-stream test-net-stream-tls test-pentest-scan test-pentest-dot11 test-pentest-x509 test-net-rawsocket test-pentest-procmaps test-set test-io-mmap test-linalg-sparse test-linalg-matmul test-pentest-wireless test-net-l2socket test-net-unixsocket test-database-mssql-util test-editor-document test-editor-registry test-domain4 test-domain5 test-multifile test-webdriver test-shell test-serial test-traffic-router test-math-harmonics test-ui-menu test-aead test-quic-wire test-h3-wire test-h2-wire test-h2-client test-u32-ops test-sha2 test-quic-crypto test-quic-client test-lz4-block test-secure-channel test-tyler-voice test-wav test-png test-img-store test-spi test-i2c test-bytes test-sdl2 test-editor test-editor-render test-editor-widget test-editor-spotlight test-construct-split test-textmate-loader test-editor-io test-editor-undo test-editor-indent test-editor-navigation test-selfhost-lexer test-selfhost-parser test-selfhost-region test-selfhost-emit test-selfhost-main test-selfhost-main-multifile editor-demo editor-demo-smoke turbogrep test-parenabusybox parenabusybox parenash test-parenash test-mldsa test-mlkem avr-blink-hex avr-blink-upload avr-touch-reset avr-nano-old-bootloader-upload avr-feather-blink-hex avr-feather-blink-upload avr-blink-hex-clang avr-blink-upload-clang avr-blink-hex-llvm avr-blink-upload-llvm wasm-smoke host-led-blink-build test-emit-llvm test-camera-unify clean

all: build

# Real, deliberate TWO-STAGE bootstrap (2026-08-21, founder: "add it to
# the parena cli"): `parena ci-status` calls into `check()`, the C
# function stdlib/ci/status.prn itself compiles down to (a REAL PARENA
# module, not hand-written C -- see that file's own header comment) --
# but that C doesn't exist until SOME already-built parena has compiled
# it. Stage 1 (.parena-bootstrap) is an ordinary build with the
# ci-status subcommand compiled OUT (PARENA_HAS_CI_STATUS undefined --
# see main.c's own comment on that macro); it exists only to generate
# tools/ci_status_gen.c. Stage 2 (the real, shipped `parena` binary)
# recompiles main.c WITH that macro defined, this time linking the
# freshly-generated module C plus its own real host implementation
# (tools/ci_status_host.c) in. `build`'s own target is still just
# `parena` -- callers never need to know this is two stages under the
# hood.
build: parena

.parena-bootstrap: src/main.c $(OBJ)
	$(CC) $(CFLAGS) -o .parena-bootstrap src/main.c $(OBJ)

tools/ci_status_gen.c: .parena-bootstrap stdlib/ci/status.prn
	./.parena-bootstrap build stdlib/ci/status.prn -o tools/ci_status_gen.c

parena: src/main.c $(OBJ) tools/ci_status_gen.c tools/ci_status_host.c tools/ci_status.h
	$(CC) $(CFLAGS) -DPARENA_HAS_CI_STATUS -I runtime -I tools -include tools/ci_status.h \
		-o parena src/main.c $(OBJ) tools/ci_status_gen.c tools/ci_status_host.c

%.o: %.c
	$(CC) $(CFLAGS) -c -o $@ $<

test: tests/test_lexer_parser tests/test_region tests/test_emit
	./tests/test_lexer_parser
	./tests/test_region
	./tests/test_emit

# BRAWLPIT web game: build from source, then parity / engine / host tests (needs node, gcc, the LLVM
# toolchain under ~/.local/opt/llvm-toolchain, and a sibling ../BRAWLPIT checkout for the C engine).
test-brawlpit: .parena-bootstrap
	bash scripts/test_brawlpit.sh

test-shankpit460: .parena-bootstrap
	bash scripts/test_shankpit460.sh

# SHANKPIT Netkit (scanner / VNC / SSH logic as wasm): build, then DES + RFB + real-VNC-server interop tests.
# Needs the LLVM toolchain, python3 wasmtime + pycryptodome; libvncserver-dev for the interop leg.
test-netkit: .parena-bootstrap
	bash scripts/test_netkit.sh

# Bedrock Racers web game: build the static bundle, the physics / magnet / fire / engine tests, the soak baseline, and (when
# Playwright is configured) the real-browser test.
test-bedrockracers: .parena-bootstrap
	bash scripts/test_bedrockracers.sh

# VS0 domain 4 -- runs the real emitted program under ASan+UBSan (and
# Valgrind, if installed), plus a deliberately-broken fixture proving
# the check has teeth. Not part of the default `test` target since it
# shells out to gcc/ASan directly rather than using this Makefile's own
# $(CFLAGS)/$(OBJ) plumbing -- a real, separate integration check.
test-domain4: build
	bash tests/integration/run_domain4_check.sh

# test-new -- real, automated verification for `parena new` (kanban priority-queue card
# PXCL-9311, the C-target sibling of BURROW's own real `burrow new`).
test-new: build
	bash tests/integration/run_new_check.sh

# VS0 domain 5 -- the DoD's own literal CLI Runner acceptance bar: a real
# valid file exits 0 and writes real output, a real region-safety
# violation exits 1 and leaves no stale output file behind. Not folded
# into the plain `test` target for the same "separate, real integration
# check, not this Makefile's own $(CFLAGS)/$(OBJ) plumbing" reason
# test-domain4 already isn't.
test-domain5: build
	bash tests/integration/run_domain5_check.sh

test-multifile: build
	bash tests/integration/run_multifile_check.sh

# test-json -- real end-to-end verification for stdlib/json.prn (parsing
# actual JSON text and checking the resulting structure, not just "does
# it compile"). tests/test_json_gen.c is committed (matches how other
# generated stdlib .c isn't recreated fresh on every run elsewhere in
# this repo) but regenerated here to catch drift if json.prn changes.
test-json: build
	./parena build stdlib/string.prn stdlib/json.prn -o tests/test_json_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_json.c runtime/parena_runtime.c \
		-o /tmp/test_json_bin -lm
	/tmp/test_json_bin

# test-base4 -- real end-to-end verification for stdlib/base4/algebra.prn, a real, faithful port
# of examples/engine.py.txt's own "CUSTOM BASE-4 / BINARY ALGEBRA LAB" (founder real-time: "add to
# parena stdlibs"). tests/test_base4_gen.c is committed, same real convention test_json_gen.c/
# test_selfhost_lexer_gen.c above already use.
test-base4: build
	./parena build stdlib/base4/algebra.prn -o tests/test_base4_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_base4.c \
		runtime/parena_runtime.c -o /tmp/test_base4_bin -lm
	/tmp/test_base4_bin

# test-base4-vector -- real end-to-end verification for stdlib/base4/vector.prn, the LO/GRAMMAR.md
# Phase 1 stdlib slice (founder real-time, 2026-08-30: "continue working on lo adding to the
# stdlib libs necessary to make the language actually function"). Confirms a real, live compiler
# bug in the same class linalg.prn's own header already documents (loop-accumulator int literals
# silently boxed as double) -- see vector.prn's own doc comment on `dot`.
test-base4-vector: build
	./parena build stdlib/base4/algebra.prn stdlib/base4/vector.prn -o tests/test_base4_vector_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_base4_vector.c \
		runtime/parena_runtime.c -o /tmp/test_base4_vector_bin -lm
	/tmp/test_base4_vector_bin

# test-base4-matrix -- real end-to-end verification for stdlib/base4/matrix.prn (S208-06, LO's
# real STACK/MATMUL stdlib target). Confirms two real, live compiler bugs: sibling same-named
# loop bindings colliding at C emission (worked around in matrix.prn itself), and matmul's own
# accumulator double-boxing (same class as base4/vector.prn's own documented `dot` bug) -- see
# matrix.prn's own doc comments.
test-base4-matrix: build
	./parena build stdlib/base4/algebra.prn stdlib/base4/matrix.prn -o tests/test_base4_matrix_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_base4_matrix.c \
		runtime/parena_runtime.c -o /tmp/test_base4_matrix_bin -lm
	/tmp/test_base4_matrix_bin

# test-base4-pattern -- real end-to-end verification for stdlib/base4/pattern.prn (S208-07, LO's
# PCRE-lite pattern matcher over base4 vectors). All real test LOGIC lives in pattern.prn's own
# `self-test`, written in pure PARENA (founder real-time: "write the MAIN in pure parena, at least
# like the ffi for it") -- tests/test_base4_pattern.c is the thinnest possible external C shim,
# calling self-test once and checking the one returned Bool.
test-base4-pattern: build
	./parena build stdlib/base4/pattern.prn -o tests/test_base4_pattern_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_base4_pattern.c \
		runtime/parena_runtime.c -o /tmp/test_base4_pattern_bin -lm
	/tmp/test_base4_pattern_bin

# test-mag-gematria -- real end-to-end verification for stdlib/mag/gematria.prn, the PARENA
# playground port of QUEENSALLYONLINEBOOKOFMAGIFICATIONANDUNICOR's squish/gematria pipeline.
test-mag-gematria: build
	./parena build stdlib/string.prn stdlib/mag/gematria.prn -o tests/test_mag_gematria_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_mag_gematria.c \
		runtime/parena_runtime.c -o /tmp/test_mag_gematria_bin -lm
	/tmp/test_mag_gematria_bin

# test-papercraft-note-version -- real end-to-end verification for
# stdlib/papercraft/note_version_mod.prn (iCloud-style version-management decision logic).
test-papercraft-note-version: build
	./parena build stdlib/papercraft/notes_mod.prn stdlib/papercraft/note_version_mod.prn \
		-o tests/test_papercraft_note_version_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests \
		tests/test_papercraft_note_version.c runtime/parena_runtime.c \
		-o /tmp/test_papercraft_note_version_bin -lm
	/tmp/test_papercraft_note_version_bin

# test-datetime -- real end-to-end verification for stdlib/datetime.prn (Go-style reference-time
# layout formatting). Confirms a real, live emit.c bug: fixed 1024-char buffers involved in
# emitting #target/inline-c bodies silently truncate longer strings -- see datetime.prn's own
# header comment.
test-datetime: build
	./parena build stdlib/string.prn stdlib/datetime.prn -o tests/test_datetime_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_datetime.c \
		runtime/parena_runtime.c -o /tmp/test_datetime_bin -lm
	/tmp/test_datetime_bin

# test-http-router -- real end-to-end verification for stdlib/http/router.prn (LO
# FRAMEWORK_NORTHSTAR.md's Phase B proof point). Confirms a real, genuine, previously-latent
# vec-string-at double-dereference bug (also fixed in regex/pcre.prn's own copy).
test-http-router: build
	./parena build stdlib/string.prn stdlib/http/router.prn -o tests/test_http_router_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_http_router.c \
		runtime/parena_runtime.c -o /tmp/test_http_router_bin -lm
	/tmp/test_http_router_bin

# test-http-routes -- real end-to-end verification for stdlib/http/routes.prn (LO
# FRAMEWORK_NORTHSTAR.md's own Rails-like "batteries included" plan, real HTTP-method +
# route-table layer on top of http/router.prn's own path-pattern matching).
test-http-routes: build
	./parena build stdlib/string.prn stdlib/http/router.prn stdlib/http/routes.prn -o tests/test_http_routes_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_http_routes.c \
		runtime/parena_runtime.c -o /tmp/test_http_routes_bin -lm
	/tmp/test_http_routes_bin

# test-http-controller -- real end-to-end verification for stdlib/http/controller.prn +
# examples/shithub_controller_demo.prn (LO FRAMEWORK_NORTHSTAR.md's own Rails-like "batteries
# included" plan, Controllers pillar, S225-04): the real Request/Response shape and a real,
# hand-written dispatch chain from match-route to the right demo action.
test-http-controller: build
	./parena build stdlib/string.prn stdlib/http/router.prn stdlib/http/routes.prn \
		stdlib/http/controller.prn examples/shithub_controller_demo.prn -o tests/test_http_controller_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_http_controller.c \
		runtime/parena_runtime.c -o /tmp/test_http_controller_bin -lm
	/tmp/test_http_controller_bin

# test-process -- real end-to-end verification for stdlib/process.prn's own run-capture/
# run-capture-exit-code (a real, general subprocess-capture primitive; SQL projectors below
# shell out through it to real DB CLI clients).
test-process: build
	./parena build stdlib/string.prn stdlib/process.prn -o tests/test_process_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_process.c \
		runtime/parena_runtime.c -o /tmp/test_process_bin -lm
	/tmp/test_process_bin

# test-pitviper-gpg-mod -- real end-to-end verification for stdlib/pitviper/gpg_mod.prn's
# is-safe-key-field?/generate-key (founder real-time, 2026-09-22: "build in the gpg key
# generation affordances ... PARENA POWERED"). Validator accept/reject + Err-short-circuit only --
# the real gpg happy path is hand-verified out of band (scratch GNUPGHOME), not run here, so a
# test run never writes into whatever real keyring CI's own GNUPGHOME might point at.
test-pitviper-gpg-mod: build
	./parena build stdlib/string.prn stdlib/process.prn stdlib/pitviper/gpg_mod.prn \
		-o tests/test_pitviper_gpg_mod_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_pitviper_gpg_mod.c \
		runtime/parena_runtime.c -o /tmp/test_pitviper_gpg_mod_bin -lm
	/tmp/test_pitviper_gpg_mod_bin

# test-log-jsonl -- real end-to-end verification for stdlib/log/event.prn + stdlib/log/jsonl.prn
# (LO FRAMEWORK_NORTHSTAR.md's own event-sourcing extension: the append-only JSONL log SQL
# projectors will replay). array.prn is a real, required sibling of io.prn (io.prn's own
# read-floats references NDArray) -- same real, pre-existing gap test-selfhost-main's own
# Makefile comment already documents.
test-log-jsonl: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/json.prn \
		stdlib/log/event.prn stdlib/log/jsonl.prn -o tests/test_log_jsonl_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_log_jsonl.c \
		runtime/parena_runtime.c -o /tmp/test_log_jsonl_bin -lm
	/tmp/test_log_jsonl_bin

# test-log-projector -- real end-to-end verification for stdlib/log/projector.prn's own
# SQL-generation + real shell-invocation plumbing (SQLite/MySQL/PostgreSQL projectors over the
# JSONL event log). Real, honest, currently-unverified-live gap named in that file's own header
# comment: no real DB CLI/credentials exist in this sandbox, so this shims stand-in
# sqlite3/mysql scripts via a real, temporary PATH directory instead.
test-log-projector: build
	./parena build stdlib/string.prn stdlib/process.prn stdlib/log/event.prn stdlib/log/projector.prn \
		-o tests/test_log_projector_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_log_projector.c \
		runtime/parena_runtime.c -o /tmp/test_log_projector_bin -lm
	/tmp/test_log_projector_bin

# test-mixforge-import -- real end-to-end verification for stdlib/mixforge/import.prn (S243-01,
# MIXFORGE V0: paste-a-YouTube-URL track import). Real, temporary PATH directory shims a
# stand-in yt-dlp, same technique test-log-projector already established for sqlite3/mysql.
test-mixforge-import: build
	./parena build stdlib/string.prn stdlib/process.prn stdlib/log/event.prn stdlib/log/projector.prn \
		stdlib/mixforge/import.prn -o tests/test_mixforge_import_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_mixforge_import.c \
		runtime/parena_runtime.c -o /tmp/test_mixforge_import_bin -lm
	/tmp/test_mixforge_import_bin

# test-git -- real end-to-end verification for stdlib/git.prn (kanban cruise-queue card
# 342534534535: "copy the git interface paradigms and idoms and affordances from vs codes for
# GIT for our parena editor"). No stubbing needed -- a real `git` binary always exists in this
# sandbox, so this exercises every real function against an actual, freshly-created repo.
test-git: build
	./parena build stdlib/string.prn stdlib/process.prn stdlib/log/event.prn stdlib/log/projector.prn \
		stdlib/git.prn -o tests/test_git_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_git.c \
		runtime/parena_runtime.c -o /tmp/test_git_bin -lm
	/tmp/test_git_bin

# test-bstree -- real end-to-end verification for stdlib/bstree.prn (kanban priority-queue card
# "9933": a real, String-keyed ordered index -- insert/get/contains?, insert-or-update
# semantics, multi-key ordering, real misses).
test-bstree: build
	./parena build stdlib/string.prn stdlib/bstree.prn -o tests/test_bstree_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_bstree.c \
		runtime/parena_runtime.c -o /tmp/test_bstree_bin -lm
	/tmp/test_bstree_bin

# test-v16-lexer -- real end-to-end verification for stdlib/v16/lexer.prn (kanban priority-queue
# card 34134124, "parena v16 iteratejs engine" -- Phase 2a per PARENA/docs/V16_NORTHSTAR.md: a
# real, minimal JS tokenizer, the narrowest real slice past that doc's own scoping-only pass).
test-v16-lexer: build
	./parena build stdlib/string.prn stdlib/v16/lexer.prn -o tests/test_v16_lexer_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_v16_lexer.c \
		runtime/parena_runtime.c -o /tmp/test_v16_lexer_bin -lm
	/tmp/test_v16_lexer_bin

# test-v16-parser -- real end-to-end verification for stdlib/v16/parser.prn (V16 JS engine
# Phase 2b per PARENA/docs/V16_NORTHSTAR.md's own real phased plan -- the real JS expression
# parser built on top of Phase 2a's own lexer.prn output).
test-v16-parser: build
	./parena build stdlib/string.prn stdlib/v16/lexer.prn stdlib/v16/parser.prn -o tests/test_v16_parser_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_v16_parser.c \
		runtime/parena_runtime.c -o /tmp/test_v16_parser_bin -lm
	/tmp/test_v16_parser_bin

# test-v16-engine -- end-to-end verification for stdlib/v16/engine.prn, the V16 JS execution engine
# spike (founder real-time 2026-10-15: "spike out the v16 js execution engine it must run in WASM
# totally parena powered all arenas"). Runs the tests/v16/cases corpus natively.
test-v16-engine: build
	./parena build stdlib/string.prn stdlib/v16/engine.prn -o tests/test_v16_engine_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -DPARENA_NO_GRAPHICS -I runtime -I tests \
		tests/test_v16_engine.c runtime/parena_runtime.c -o /tmp/test_v16_engine_bin -lm
	/tmp/test_v16_engine_bin tests/v16/cases

# v16-wasm -- compile the V16 engine to a freestanding WebAssembly module (build/v16.wasm, zero
# imports). Needs any wasm32-wasi C compiler: by default `python3 -m ziglang cc` (pip install
# ziglang); override with V16_WASM_CC="clang --target=wasm32-wasi --sysroot=...". The engine is
# PARENA -> C via the normal emitter; the runtime's no-malloc static pool is the module's heap.
V16_WASM_CC ?= python3 -m ziglang cc -target wasm32-wasi
V16_WASM_POOL ?= 16777216
v16-wasm: build
	mkdir -p build
	./parena build stdlib/string.prn stdlib/v16/engine.prn -o build/v16_engine_gen.c
	$(V16_WASM_CC) -mexec-model=reactor -Oz -s -std=c99 -Wno-parentheses-equality -DPARENA_NO_MALLOC \
		-DPARENA_STATIC_POOL_BYTES=$(V16_WASM_POOL) -DV16_BUDGET=4194304 \
		-DV16_ENGINE_GEN='"build/v16_engine_gen.c"' -I runtime -I . \
		examples/v16_wasm/v16_host.c runtime/parena_runtime.c -o build/v16.wasm
	@ls -l build/v16.wasm

# test-v16-wasm -- run the same corpus against build/v16.wasm through wasmtime (python module).
test-v16-wasm: v16-wasm
	python3 tests/v16/run_wasm.py build/v16.wasm tests/v16/cases

# test-sip-message -- real end-to-end verification for stdlib/sip/message.prn (kanban
# priority-queue card 3124213, "SIP phone primitives in parena stdlib"): real request/response
# parsing, header lookup, and a built request round-tripping back through the same parser.
test-sip-message: build
	./parena build stdlib/string.prn stdlib/sip/message.prn -o tests/test_sip_message_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_sip_message.c \
		runtime/parena_runtime.c -o /tmp/test_sip_message_bin -lm
	/tmp/test_sip_message_bin

# test-sip-sdp -- real end-to-end verification for stdlib/sip/sdp.prn (CarePyre SIP Phone
# Phase 2, kanban priority-queue card CAREPYRE-911343): real session-level + m=/a=rtpmap
# parsing, a real honest MissingMediaLine error, and a real built offer round-tripping back
# through the same parser.
test-sip-sdp: build
	./parena build stdlib/string.prn stdlib/sip/sdp.prn -o tests/test_sip_sdp_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_sip_sdp.c \
		runtime/parena_runtime.c -o /tmp/test_sip_sdp_bin -lm
	/tmp/test_sip_sdp_bin

# test-sip-transaction -- real end-to-end verification for stdlib/sip/transaction.prn (CarePyre
# SIP Phone Phase 3, kanban priority-queue card CAREPYRE-911343): real outbound/inbound call
# progressions and real, honest InvalidTransition errors for nonsensical event/state pairings.
test-sip-transaction: build
	./parena build stdlib/sip/transaction.prn -o tests/test_sip_transaction_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_sip_transaction.c \
		runtime/parena_runtime.c -o /tmp/test_sip_transaction_bin -lm
	/tmp/test_sip_transaction_bin

# test-dtmf -- real end-to-end verification for stdlib/sip/dtmf.prn (CarePyre SIP Phone, kanban
# priority-queue card CAREPYRE-SIP-4324324): real RFC 4733 telephone-event payload parse/build,
# digit<->event mapping, and an all-zero-field build round-trip proving the inline-c build path
# isn't truncated by embedded zero bytes.
test-dtmf: build
	./parena build stdlib/string.prn stdlib/net/wire.prn stdlib/sip/dtmf.prn -o tests/test_dtmf_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_dtmf.c \
		runtime/parena_runtime.c -o /tmp/test_dtmf_bin -lm
	/tmp/test_dtmf_bin

# test-g711 -- real end-to-end verification for stdlib/sip/g711.prn (CarePyre SIP Phone Phase 4,
# the audio codec half): mu-law/A-law encode+decode against hand-derived exact values from the
# real canonical Sun/CCITT reference this module directly ports.
test-g711: build
	./parena build stdlib/sip/g711.prn -o tests/test_g711_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_g711.c \
		runtime/parena_runtime.c -o /tmp/test_g711_bin -lm
	/tmp/test_g711_bin

# test-net-proxy -- real end-to-end verification of stdlib/net/proxy.prn (kanban priority-queue
# card 434534, "use fatbaby proxy and proxy broker to inform vpn primatives built into parena"):
# real incoming-request parsing, real hop-by-hop header stripping (matching
# PRRJECT_FATBABY/broker/proxy.go's own exact list), and a real relay against a real local
# upstream HTTP server (tests/test_proxy_upstream_fixture.py).
test-net-proxy: build
	./parena build stdlib/string.prn stdlib/net/tcp.prn stdlib/net/http.prn stdlib/net/proxy.prn -o tests/test_net_proxy_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_net_proxy.c \
		runtime/parena_runtime.c -o /tmp/test_net_proxy_bin -lm
	/tmp/test_net_proxy_bin

# test-net-udp -- real end-to-end verification of stdlib/net/udp.prn (2026-09-11 rewrite -- see
# that file's own header comment for the real bug list this closes). Real live sockets, not a
# mock: binds two real UDP sockets, sends a real datagram, receives it, asserts the payload and
# the sender's own reported address/port both come back correct.
test-net-udp: build
	./parena build stdlib/string.prn stdlib/net/udp.prn -o tests/test_net_udp_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_net_udp.c \
		runtime/parena_runtime.c -o /tmp/test_net_udp_bin -lm
	/tmp/test_net_udp_bin

# test-net-tls -- real end-to-end verification of stdlib/net/tls.prn (S508e), mbedTLS via FFI.
# Requires libmbedtls-dev (sudo-queue/ has the permanent system-wide install script) and real
# network access to a real HTTPS server (defaults to https://okemily.com -- TLS_TEST_HOST/
# TLS_TEST_PORT env vars override). MBEDTLS_CFLAGS/MBEDTLS_LDFLAGS follow this Makefile's own
# AVR_TOOLCHAIN_ROOT-style ?= override convention -- defaults assume a standard system install.
MBEDTLS_CFLAGS ?=
MBEDTLS_LDFLAGS ?= -lmbedtls -lmbedx509 -lmbedcrypto
test-net-tls: build
	./parena build stdlib/string.prn stdlib/net/tls.prn -o tests/test_net_tls_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -DPARENA_WITH_TLS -DPARENA_NO_GRAPHICS \
		-I runtime -I tests $(MBEDTLS_CFLAGS) tests/test_net_tls.c \
		runtime/parena_runtime.c -o /tmp/test_net_tls_bin -lm $(MBEDTLS_LDFLAGS)
	/tmp/test_net_tls_bin

# test-net-stream -- real, hermetic (loopback only, no TLS library) verification of
# stdlib/net/stream.prn, PELLEGRINO's incremental TCP client: forks a one-shot server, asserts bytes
# are readable before the peer closes, final buffer exact, refused connect fails fast, line buffer,
# slots, and that a build without PARENA_WITH_TLS reports TLS as unavailable (never a fake success).
test-net-stream: build
	./parena build stdlib/string.prn stdlib/net/stream.prn -o tests/test_net_stream_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -Wno-unused-function -Wno-unused-variable -DPARENA_NO_GRAPHICS -I runtime -I tests tests/test_net_stream.c \
		runtime/parena_runtime.c -o /tmp/test_net_stream_bin -lm
	/tmp/test_net_stream_bin

# test-net-stream-tls -- the HTTPS half of net/stream against a local `openssl s_server`: trusted
# certificate -> response; untrusted certificate and wrong hostname -> refused with code 3; unreadable
# SSL_CERT_FILE -> code 4 (fails closed); plus the hardening cases (stale/superseded handles, fd
# guards, cwd bundle never trusted, exe-dir bundle used, truncation vs close_notify, handshake
# deadline vs a silent/dripping peer, EINTR). Needs the openssl CLI (python3 for the hostile-server
# cases) and mbedTLS dev headers/libs (MBEDTLS_CFLAGS / MBEDTLS_LDFLAGS as for test-net-tls). Skips
# cleanly when openssl is missing. -DPARENA_TLS_SKIP_SYSTEM_BUNDLES narrows trust to simulate a
# machine with no system store; the short handshake cap keeps the deadline cases fast.
test-net-stream-tls: build
	./parena build stdlib/string.prn stdlib/net/stream.prn -o tests/test_net_stream_tls_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -Wno-unused-function -Wno-unused-variable -DPARENA_WITH_TLS -DPARENA_NO_GRAPHICS \
		-DPARENA_TLS_SKIP_SYSTEM_BUNDLES -DPARENA_TLS_HANDSHAKE_MS=1500 \
		-I runtime -I tests $(MBEDTLS_CFLAGS) tests/test_net_stream_tls.c \
		runtime/parena_runtime.c -o /tmp/test_net_stream_tls_bin -lm $(MBEDTLS_LDFLAGS)
	/tmp/test_net_stream_tls_bin

# test-pentest-dot11 -- real end-to-end verification of stdlib/pentest/dot11.prn (KISMET_WIRELESS
# _NORTHSTAR.md's own real Phase 1: a native PARENA Radiotap+802.11 Beacon frame parser, kanban
# PENT-0011). Real, native PARENA (no FFI/host-glue needed, unlike pcap/scan above) -- tests
# against a hand-constructed, spec-accurate frame (see tests/test_pentest_dot11.c's own header
# comment for the real byte-offset-by-byte-offset layout and its own honest note on why no
# third-party dissector could cross-check it in this sandbox).
test-pentest-dot11: build
	./parena build stdlib/string.prn stdlib/pentest/dot11.prn -o tests/test_pentest_dot11_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_pentest_dot11.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_dot11_bin -lm
	/tmp/test_pentest_dot11_bin

# test-wire -- stdlib/net/wire.prn 真實端對端驗證(kanban PCAP-0022)。
test-wire: build
	./parena build stdlib/string.prn stdlib/net/wire.prn -o tests/test_wire_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_wire.c \
		runtime/parena_runtime.c -o /tmp/test_wire_bin -lm
	/tmp/test_wire_bin

# test-editor-unicode -- real end-to-end verification of the UTF-8 codepoint-boundary fix in
# stdlib/editor/buffer.prn (kanban cruise-queue card 3454353, "fix unicode in parena editor").
test-editor-unicode: build
	./parena build stdlib/string.prn stdlib/editor/buffer.prn -o tests/test_editor_unicode_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_unicode.c \
		runtime/parena_runtime.c -o /tmp/test_editor_unicode_bin -lm
	/tmp/test_editor_unicode_bin

# test-pentest-pcap -- real end-to-end verification for stdlib/pentest/pcap.prn's real host-side
# FFI glue (tools/pentest_pcap_host.c), kanban priority-queue card 435423, "parena PCAP
# primatives". Needs libpcap-dev installed (sudo-queue/47-install-libpcap-dev.sh, queued not yet
# run as of 2026-09-03 -- if that hasn't landed, `apt-get download libpcap0.8-dev && dpkg-deb -x
# <the .deb> /tmp/pcap_extract` gets the real headers without root, same real, live-verified path
# this target's own first pass used). tools/pentest_pcap_host.c is concatenated onto the
# generated output the same real way turbogrep_host.c/turbosed_host.c already are (Parena's own
# generated structs have no emitted header) -- but pentest_pcap's own host functions take a
# GENERATED struct (Capture) as a parameter, which ci_status.h's own `-include` forward-decl
# trick can't reach (a `-include`d header is textually prepended before parena_runtime.h itself,
# too early for a type the .prn file's own compile generates). Real, working fix instead: `sed`
# splices the 3 real forward declarations in right after parena's own auto-generated prototype
# block (anchored on the literal, always-generated `Result filter(Capture *, char *);` line),
# the one point in the file where Capture/Result/Option are already real and visible but no call
# site has fired yet.
test-pentest-pcap: build
	./parena build stdlib/string.prn stdlib/pentest/pcap.prn -o tests/test_pentest_pcap_gen.c
	sed -i '/^Result filter(Capture \*, char \*);$$/a\
Result pentest_pcap_start_capture(char *iface, Arena *dest);\
Option pentest_pcap_read_packet(Capture *cap, Arena *dest);\
int pentest_pcap_filter(Capture *cap, char *bpf_expr);' tests/test_pentest_pcap_gen.c
	cat tests/test_pentest_pcap_gen.c tools/pentest_pcap_host.c > /tmp/test_pentest_pcap_full.c
	cp /tmp/test_pentest_pcap_full.c tests/test_pentest_pcap_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_pentest_pcap.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_pcap_bin -lpcap
	/tmp/test_pentest_pcap_bin

# test-pentest-scan -- real end-to-end verification for stdlib/pentest/scan.prn's real host-side
# FFI glue (tools/pentest_scan_host.c), kanban PEN-11412. Shells out to the real `nmap` binary
# (no library link needed, unlike pcap above) -- same real sed-splice trick as test-pentest-pcap
# for the same real reason (PARENA's own generated structs have no emitted header, so
# pentest_scan_host.c's own forward declaration has to land after parena's own generated
# prototype block, anchored on the always-generated `Result scan_ports(char *, int, Arena *);`
# line). Real target: 127.0.0.1 (authorized -- this box's own real infrastructure).
test-pentest-scan: build
	./parena build stdlib/string.prn stdlib/pentest/scan.prn -o tests/test_pentest_scan_gen.c
	sed -i '/^Result scan_ports(char \*, int, Arena \*);$$/a\
Result pentest_scan_ports(char *target, int profile, Arena *dest);' tests/test_pentest_scan_gen.c
	cat tests/test_pentest_scan_gen.c tools/pentest_scan_host.c > /tmp/test_pentest_scan_full.c
	cp /tmp/test_pentest_scan_full.c tests/test_pentest_scan_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_pentest_scan.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_scan_bin
	/tmp/test_pentest_scan_bin

# test-pentest-wireless -- real end-to-end verification for stdlib/pentest/wireless.prn's real
# host-side FFI glue (tools/pentest_wireless_host.c), the Nexmon-targeting thread (2026-09-08):
# real monitor-mode/channel control via `ip`/`iw`. Real, honest, environment-dependent: this
# sandbox has no real WiFi hardware, so this verifies real command construction, the real
# shell-injection guard, and the real, live failure path against a genuinely nonexistent
# interface -- not a real chipset actually entering monitor mode.
test-pentest-wireless: build
	./parena build stdlib/string.prn stdlib/pentest/wireless.prn -o tests/test_pentest_wireless_gen.c
	sed -i '/^Result set_channel(char \*, int, Arena \*);$$/a\
Result pentest_wireless_set_monitor_mode(char *iface, Arena *dest);\
Result pentest_wireless_set_managed_mode(char *iface, Arena *dest);\
Result pentest_wireless_set_channel(char *iface, int channel, Arena *dest);' tests/test_pentest_wireless_gen.c
	cat tests/test_pentest_wireless_gen.c tools/pentest_wireless_host.c > /tmp/test_pentest_wireless_full.c
	cp /tmp/test_pentest_wireless_full.c tests/test_pentest_wireless_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_pentest_wireless.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_wireless_bin -lm
	/tmp/test_pentest_wireless_bin

# test-net-l2socket -- real end-to-end verification for stdlib/net/l2socket.prn (Nexmon-targeting
# thread, 2026-09-08 follow-up): real AF_PACKET link-layer raw socket for 802.11 frame injection.
test-net-l2socket: build
	./parena build stdlib/string.prn stdlib/net/l2socket.prn -o tests/test_net_l2socket_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_net_l2socket.c \
		runtime/parena_runtime.c -o /tmp/test_net_l2socket_bin -lm
	/tmp/test_net_l2socket_bin

# test-net-unixsocket -- real end-to-end verification for stdlib/net/unixsocket.prn (S498,
# founder real-time: "double down on all the unix socket stuff and raw socket stuff"). Unlike
# rawsocket/l2socket, this needs no CAP_NET_RAW/root -- every assertion is a real, live,
# unprivileged round trip.
test-net-unixsocket: build
	./parena build stdlib/string.prn stdlib/net/unixsocket.prn -o tests/test_net_unixsocket_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_net_unixsocket.c \
		runtime/parena_runtime.c -o /tmp/test_net_unixsocket_bin -lm
	/tmp/test_net_unixsocket_bin

# test-database-mssql-util -- real end-to-end verification for stdlib/database/mssql-util.prn
# (S499, founder-specified T-SQL type-transpile layer: UNIQUEIDENTIFIER/DATETIME2/BIT). Pure
# string logic, no #target/FFI at all -- every assertion is a real, live, unprivileged run.
test-database-mssql-util: build
	./parena build stdlib/string.prn stdlib/database/mssql-util.prn -o tests/test_database_mssql_util_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_database_mssql_util.c \
		runtime/parena_runtime.c -o /tmp/test_database_mssql_util_bin -lm
	/tmp/test_database_mssql_util_bin

# test-editor-document -- real end-to-end verification for stdlib/editor/document.prn (real
# document management: editor/buffer.prn + papercraft/note_version_mod.prn tied together).
test-editor-document: build
	./parena build stdlib/string.prn stdlib/editor/buffer.prn stdlib/papercraft/note_version_mod.prn \
		stdlib/editor/document.prn -o tests/test_editor_document_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_document.c \
		runtime/parena_runtime.c -o /tmp/test_editor_document_bin -lm
	/tmp/test_editor_document_bin

# test-editor-registry -- real end-to-end verification for stdlib/editor/registry.prn (S217-03:
# multi-document registry on top of editor/document.prn).
test-editor-registry: build
	./parena build stdlib/string.prn stdlib/editor/buffer.prn stdlib/papercraft/note_version_mod.prn \
		stdlib/editor/document.prn stdlib/editor/registry.prn -o tests/test_editor_registry_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_registry.c \
		runtime/parena_runtime.c -o /tmp/test_editor_registry_bin -lm
	/tmp/test_editor_registry_bin

# test-textmate-loader -- real end-to-end verification for stdlib/editor/textmate_loader.prn
# (the real ".tmLanguage.json" grammar loader, "using text mate files" per founder real-time)
# and stdlib/editor/lang_json.prn (the first real language mod built on it) -- same discipline
# test-json above already establishes: not just "does it compile," actually loads a real
# grammar and tokenizes real source through it, checking real token scopes/spans.
test-textmate-loader: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/regex/syntax.prn \
		stdlib/regex/pcre.prn stdlib/json.prn stdlib/editor/textmate.prn \
		stdlib/editor/textmate_loader.prn stdlib/editor/lang_json.prn \
		-o tests/test_textmate_loader_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_textmate_loader.c runtime/parena_runtime.c \
		-o /tmp/test_textmate_loader_bin -lm
	/tmp/test_textmate_loader_bin

# test-yaml -- real end-to-end verification for stdlib/yaml.prn, same
# discipline as test-json above (real parsing + structure checks, not
# just "does it compile").
test-yaml: build
	./parena build stdlib/string.prn stdlib/yaml.prn -o tests/test_yaml_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_yaml.c runtime/parena_runtime.c \
		-o /tmp/test_yaml_bin -lm
	/tmp/test_yaml_bin

# stdlib/re/x86.prn -- x86-64 encoding-layout decoder (RE workbench, PARENA-native port of the
# lifter.py decode() length/field logic). Headless. Differentially checked against the Python
# decoder (48,672 instructions, 0 mismatches, 2026-10-14) -- see the CHANGELOG.
test-x86: build
	./parena build stdlib/string.prn stdlib/re/x86.prn -o tests/test_x86_gen.c
	$(CC) -std=c99 -DPARENA_NO_GRAPHICS -Wall -Wextra -I runtime -I tests tests/test_x86.c \
		runtime/parena_runtime.c -o /tmp/test_x86_bin -lm
	/tmp/test_x86_bin

# stdlib/editor/hexview.prn -- the reverse-engineering workbench's hex view (row formatting,
# embedded-NUL safety, offset<->cell geometry). Headless (PARENA_NO_GRAPHICS).
test-hexview: build
	./parena build stdlib/string.prn stdlib/editor/hexview.prn -o tests/test_hexview_gen.c
	$(CC) -std=c99 -DPARENA_NO_GRAPHICS -Wall -Wextra -I runtime -I tests tests/test_hexview.c \
		runtime/parena_runtime.c -o /tmp/test_hexview_bin -lm
	/tmp/test_hexview_bin

# test-awk -- real end-to-end verification for stdlib/expr.prn (the
# arithmetic/string/variable-binding expression evaluator) and
# stdlib/awk.prn's own read-split-match-evaluate pipeline, same
# discipline as test-json/test-yaml above. Deliberately NOT a
# `turboawk` CLI target (unlike turbogrep/turbosed below): expr.prn's
# expression language has no `print`/output primitive yet, so there is
# no real, honest CLI to build here -- see tests/test_awk.c's own
# header comment. This target is the real thing that exists today.
test-awk: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn \
		stdlib/regex/syntax.prn stdlib/regex/pcre.prn stdlib/expr.prn stdlib/awk.prn \
		-o tests/test_awk_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_awk.c runtime/parena_runtime.c \
		-o /tmp/test_awk_bin -lm
	/tmp/test_awk_bin

# test-webdriver -- real end-to-end verification for
# stdlib/net/webdriver.prn (the WebDriver-protocol "Selenium bindings"),
# same discipline as test-json/test-yaml above. Fully self-contained,
# no external process orchestration here: tests/test_webdriver.c itself
# starts and stops tests/fake_webdriver_server (a real Go binary
# standing in for a real WebDriver driver -- see that file's own header
# for the honest scope of what it stands in for) through real PARENA
# FFI (stdlib/process.prn's process-spawn/process-kill), not shell
# scripting around this Makefile target.
test-webdriver: build
	./parena build stdlib/string.prn stdlib/json.prn stdlib/net/tcp.prn stdlib/net/http.prn \
		stdlib/net/webdriver.prn stdlib/process.prn -o tests/test_webdriver_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_webdriver.c runtime/parena_runtime.c \
		-o /tmp/test_webdriver_bin -lm
	cd tests && go build -o fake_webdriver_server fake_webdriver_server.go
	cd tests && /tmp/test_webdriver_bin ./fake_webdriver_server 9515

# test-shell -- real end-to-end verification for stdlib/pty.prn and
# stdlib/shell.prn, the concrete "PARENA eats PITVIPER" dogfooding step
# (a real, direct port of PITVIPER's own internal/pty/pty_linux.go +
# pty_windows.go shell-resolution policy). Same discipline as
# test-json/test-yaml/test-awk above, but the strongest version of it in
# this file: actually forks a real bash process attached to a real pty,
# writes a real command, and reads real output back -- not a mock pty,
# not a stubbed subprocess.
test-shell: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/pty.prn \
		stdlib/shell.prn -o tests/test_shell_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_shell.c runtime/parena_runtime.c \
		-o /tmp/test_shell_bin -lm
	/tmp/test_shell_bin

# test-serial -- real end-to-end verification for stdlib/hw/serial.prn
# (docs/UART_SERIAL_NORTHSTAR.md, kanban cards HW-001/HW-003). This box
# has no physical USB-serial device (that doc's own Phase 2 already
# names this as a real, honest limitation), so this exercises the real
# open()+termios-configure()+read()+write()+close() sequence against a
# real BSD pty pair instead -- a genuine termios-configurable tty
# device, not a mock.
test-serial: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/hw/serial.prn -o tests/test_serial_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_serial.c runtime/parena_runtime.c \
		-o /tmp/test_serial_bin -lm
	/tmp/test_serial_bin

# test-traffic-router -- real end-to-end verification for
# stdlib/edge_game/traffic_router.prn (EDGE.GAME S584, the arcade-cabinet
# hardware fan-out). Pure decision logic, no real hardware needed -- every
# check runs against plain in-process calls.
test-wav: build
	./parena build stdlib/bytes.prn stdlib/media/wav.prn -o tests/test_wav_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_wav.c \
		runtime/parena_runtime.c -o /tmp/test_wav_bin -lm
	/tmp/test_wav_bin $(WAV_REF)

test-img-store: build
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime tests/test_img_store.c runtime/parena_runtime.c -o /tmp/test_img_store_bin -lm
	/tmp/test_img_store_bin

# test-wasm-surface -- stdlib/wasm/surface.prn (the wasm binary's import/export surface, PARENA-first:
# SHANKPIT's level host and the level build's exact-surface check both stand on it). Hand-assembled
# fixture: every import kind, a limit with a max, a custom section, a re-exported import, every truncation.
test-wasm-surface: build
	./parena build stdlib/bytes.prn stdlib/wasm/surface.prn -o tests/test_wasm_surface_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_wasm_surface.c \
		runtime/parena_runtime.c -o /tmp/test_wasm_surface_bin -lm
	/tmp/test_wasm_surface_bin

# test-level-wasm-build -- scripts/build_level_wasm.sh: the BRAWLPIT level (stdlib/brawlpit/level.manifest)
# builds with exactly its manifest surface, and a parse error / unlisted FFI / missing export / wrong
# signature each fail the build, located, leaving the previous module untouched. Needs LLVM 18 (skips without).
test-level-wasm-build: tools/wasm_surface_check
	tests/level_wasm_build_test.sh

# wasm_surface_check -- print or assert a module's exact import/export surface, no node needed
# (scripts/build_level_wasm.sh runs it on every level build).
tools/wasm_surface_gen.c: .parena-bootstrap stdlib/bytes.prn stdlib/wasm/surface.prn
	./.parena-bootstrap build stdlib/bytes.prn stdlib/wasm/surface.prn -o tools/wasm_surface_gen.c

tools/wasm_surface_check: tools/wasm_surface_check.c tools/wasm_surface_gen.c runtime/parena_runtime.c
	$(CC) -std=c99 -O2 -Wall -Wextra -pedantic -Werror -I runtime -I tools tools/wasm_surface_check.c \
		runtime/parena_runtime.c -o tools/wasm_surface_check -lm

test-png: build
	./parena build stdlib/bytes.prn stdlib/compress/inflate.prn stdlib/image/png.prn -o tests/test_png_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -Wno-uninitialized -I runtime -I tests tests/test_png.c \
		runtime/parena_runtime.c -o /tmp/test_png_bin -lm
	/tmp/test_png_bin

test-tyler-voice: build
	./parena build stdlib/tyler/voice_mod.prn -o tests/test_tyler_voice_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_tyler_voice.c \
		runtime/parena_runtime.c -o /tmp/test_tyler_voice_bin -lm
	/tmp/test_tyler_voice_bin

# test-math-harmonics -- hand-derived checks for stdlib/math/math.prn's pure-PARENA Chebyshev
# angular harmonics (cos-2t/sin-2t/cos-3t/cos-5t), card #446.
test-math-harmonics: build
	./parena build stdlib/math/math.prn -o tests/test_math_harmonics_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_math_harmonics.c \
		runtime/parena_runtime.c -o /tmp/test_math_harmonics_bin -lm
	/tmp/test_math_harmonics_bin

# test-ui-menu -- shared grid-menu logic (card #483): hand-derived checks + a differential test against
# a verbatim copy of SHANKPIT's lobby C (nav, hit-test, double-click timing).
test-ui-menu: build
	./parena build stdlib/ui/menu.prn -o tests/test_ui_menu_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_ui_menu.c \
		runtime/parena_runtime.c -o /tmp/test_ui_menu_bin -lm
	/tmp/test_ui_menu_bin

test-traffic-router: build
	./parena build stdlib/edge_game/traffic_router.prn -o tests/test_traffic_router_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_traffic_router.c \
		runtime/parena_runtime.c -o /tmp/test_traffic_router_bin -lm
	/tmp/test_traffic_router_bin

# test-spi -- real end-to-end verification for stdlib/hw/spi.prn, scoped
# to what's genuinely testable in this sandbox (no real spidev controller
# exists here, and unlike a serial port there's no fakeable pty-style
# stand-in for one) -- see tests/test_spi.c's own header comment.
test-spi: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/hw/spi.prn -o tests/test_spi_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_spi.c runtime/parena_runtime.c \
		-o /tmp/test_spi_bin -lm
	/tmp/test_spi_bin

# test-i2c -- real end-to-end verification for stdlib/hw/i2c.prn. Unlike
# test-spi, this one exercises a REAL byte-perfect read/write round trip
# (i2c-dev's own data-transfer path is plain POSIX read()/write() once
# open, no ioctl needed for that part) against a real temp file standing
# in for an open device fd -- see tests/test_i2c.c's own header comment
# for why this box's own real, live, root-owned /dev/i2c-0 is
# deliberately not touched.
test-i2c: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/hw/i2c.prn -o tests/test_i2c_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_i2c.c runtime/parena_runtime.c \
		-o /tmp/test_i2c_bin -lm
	/tmp/test_i2c_bin

# test-bytes -- real end-to-end verification for stdlib/bytes.prn
# (docs/BYTES_NORTHSTAR.md), PARENA's real second core-language base
# type alongside String, closing the embedded-NUL-byte gap test-spi/
# test-serial/test-i2c all independently found and named the same day.
test-bytes: build
	./parena build stdlib/bytes.prn -o tests/test_bytes_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -I runtime -I tests tests/test_bytes.c runtime/parena_runtime.c \
		-o /tmp/test_bytes_bin -lm
	/tmp/test_bytes_bin

# test-mldsa -- real end-to-end verification for stdlib/crypto/mldsa.prn (EMILY/BACKLOG.md
# SECTION 536 follow-up, BIG_O/NORTHSTAR.md §29), PARENA's first real, working crypto binding.
# -DPARENA_WITH_MLDSA is the real, deliberate opt-in (matching PARENA_WITH_TLS's own established
# shape) -- most PARENA consumers never define it and pay nothing. runtime/mldsa/*.c is the
# vendored, independently-verified CRYSTALS-Dilithium reference (see that directory's own
# attribution header); no -pedantic here since the vendored reference code isn't guaranteed
# pedantic-C99-clean, matching test-shell's own plain -std=c99 -Wall -Wextra scope.
test-mldsa: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/crypto/mldsa.prn -o tests/test_mldsa_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests -DPARENA_WITH_MLDSA \
		tests/test_mldsa.c runtime/parena_runtime.c runtime/mldsa/*.c \
		-o /tmp/test_mldsa_bin -lm
	/tmp/test_mldsa_bin

# test-sdl2 -- real end-to-end verification for stdlib/sdl2.prn, the
# first real slice of a PARENA-authored editor shell (founder: "continue
# working on parena editor"). Actually opens a real SDL2 window and
# renders real frames -- this box has no real X server, so a scratch
# Xvfb instance is launched on :97 for the duration of the test only
# (killed in a trap either way) rather than assuming a display is
# already up, same "make the target reproducible from a clean checkout"
# discipline test-webdriver's own fake_webdriver_server already follows.
test-sdl2: build
	./parena build stdlib/string.prn stdlib/sdl2.prn -o tests/test_sdl2_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_sdl2.c runtime/parena_runtime.c \
		-o /tmp/test_sdl2_bin -lSDL2 -lSDL2_ttf -lm
	@Xvfb :97 -screen 0 1280x720x24 & echo $$! > /tmp/test_sdl2_xvfb.pid; \
	trap 'kill $$(cat /tmp/test_sdl2_xvfb.pid) 2>/dev/null; rm -f /tmp/test_sdl2_xvfb.pid' EXIT; \
	sleep 1; \
	DISPLAY=:97 /tmp/test_sdl2_bin

# test-editor -- real end-to-end verification of the actual keyboard-
# driven text editing loop: stdlib/editor/buffer.prn (real text buffer +
# cursor) fed by stdlib/sdl2.prn's own real SDL_TEXTINPUT/SDL_KEYDOWN
# events (founder: "continue working on parena editor"). Drives a real
# edit sequence through SDL's own real event queue (SDL_PushEvent, tests/
# test_editor.c's own header comment has the full reasoning for why this
# is real input, not a mock) and confirms the buffer holds the real,
# correct final text.
test-editor: build
	./parena build stdlib/string.prn stdlib/sdl2.prn stdlib/editor/buffer.prn -o tests/test_editor_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_editor.c runtime/parena_runtime.c \
		-o /tmp/test_editor_bin -lSDL2 -lSDL2_ttf -lm
	@Xvfb :98 -screen 0 1280x720x24 & echo $$! > /tmp/test_editor_xvfb.pid; \
	trap 'kill $$(cat /tmp/test_editor_xvfb.pid) 2>/dev/null; rm -f /tmp/test_editor_xvfb.pid' EXIT; \
	sleep 1; \
	DISPLAY=:98 /tmp/test_editor_bin

# test-editor-render -- real end-to-end verification tying together
# everything shipped this session: the tokenizer, the real PARENA
# grammar, a real theme (scope -> color), and real rendering -- the
# concrete "see real syntax-highlighted PARENA source on screen" moment
# (founder: "start adding all of the features of textmate" -> "ALL THE
# FEATURES").
test-editor-render: build
	./parena build stdlib/string.prn stdlib/regex/syntax.prn stdlib/regex/pcre.prn stdlib/sdl2.prn \
		stdlib/editor/textmate.prn stdlib/editor/textmate_parena.prn stdlib/editor/textmate_markdown.prn \
		stdlib/editor/theme.prn stdlib/editor/render.prn -o tests/test_editor_render_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_editor_render.c runtime/parena_runtime.c \
		-o /tmp/test_editor_render_bin -lSDL2 -lSDL2_ttf -lm
	@Xvfb :96 -screen 0 1280x720x24 & echo $$! > /tmp/test_editor_render_xvfb.pid; \
	trap 'kill $$(cat /tmp/test_editor_render_xvfb.pid) 2>/dev/null; rm -f /tmp/test_editor_render_xvfb.pid' EXIT; \
	sleep 1; \
	DISPLAY=:96 /tmp/test_editor_render_bin

# test-editor-widget -- real end-to-end verification of stdlib/editor/
# widget.prn's Toggle type, the first real slice of the "UI widget
# system" (2026-08-27, founder real-time, chosen as the next thread
# after v0.77.0-v0.80.0 shipped).
test-editor-widget: build
	./parena build stdlib/string.prn stdlib/sdl2.prn stdlib/editor/widget.prn -o tests/test_editor_widget_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_editor_widget.c runtime/parena_runtime.c \
		-o /tmp/test_editor_widget_bin -lSDL2 -lSDL2_ttf -lm
	@Xvfb :98 -screen 0 1280x720x24 & echo $$! > /tmp/test_editor_widget_xvfb.pid; \
	trap 'kill $$(cat /tmp/test_editor_widget_xvfb.pid) 2>/dev/null; rm -f /tmp/test_editor_widget_xvfb.pid' EXIT; \
	sleep 1; \
	DISPLAY=:98 /tmp/test_editor_widget_bin

# test-editor-spotlight -- real end-to-end verification of stdlib/
# editor/spotlight.prn, the PARENA editor's own Ctrl+T/Cmd+T command
# palette (2026-08-27, founder real-time: "quick open via ctrl+t...
# thats going to be a magic spotlight feature"). Pure logic, no SDL2/
# Xvfb needed -- see tests/test_editor_spotlight.c's own header
# comment for the real reasoning.
test-editor-spotlight: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/expr.prn \
		stdlib/editor/construct_split.prn stdlib/editor/spotlight.prn -o tests/test_editor_spotlight_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_spotlight.c \
		runtime/parena_runtime.c -o /tmp/test_editor_spotlight_bin -lm
	/tmp/test_editor_spotlight_bin

# test-construct-split -- real, dedicated verification of stdlib/
# editor/construct_split.prn's own splitting algorithm, independent of
# the Spotlight overlay it plugs into (2026-08-28, founder real-time:
# "i want this as a parena mod... if i type /construct-split 10 if it
# is a construct file it should use file start and file end to open
# up new panes with the chunks of the file broken into roughly equal
# 10 sizes its not gonna be totally equal"). Pure logic, no SDL2/Xvfb
# needed -- see tests/test_construct_split.c's own header comment.
test-construct-split: build
	./parena build stdlib/string.prn stdlib/array.prn \
		stdlib/editor/construct_split.prn -o tests/test_construct_split_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_construct_split.c \
		runtime/parena_runtime.c -o /tmp/test_construct_split_bin -lm
	/tmp/test_construct_split_bin

# turbogrep -- real, standalone verification/benchmark CLI for
# stdlib/grep.prn (see docs/TURBOGREP_VERIFICATION_REPORT.md for the
# real corpus run this backs). tools/turbogrep_host.c is deliberately
# concatenated onto the end of the generated grep output rather than
# compiled as its own translation unit -- Parena's own generated
# structs (FileHandle/Engine/OpenMode/Vec/Arena/Result) have no
# emitted header yet, so a separate .c file would need hand-duplicated
# declarations with a real, silent ABI-mismatch risk if they ever
# drift; concatenation instead inherits the real, single, generated
# definitions directly, the same shape this session's own /tmp test
# harnesses already verified working. Not wired into the `parena` CLI
# itself the way `ci-status` is -- see EMILY/BACKLOG.md's own S170-295
# for why (turbo-sed/turbo-awk don't exist yet, and a system PATH swap
# is a separate, explicitly-approved step).
turbogrep: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/regex/syntax.prn \
		stdlib/regex/pcre.prn stdlib/grep.prn -o /tmp/turbogrep_gen.c
	cat /tmp/turbogrep_gen.c tools/turbogrep_host.c > /tmp/turbogrep_full.c
	$(CC) -std=c99 -O2 -I runtime /tmp/turbogrep_full.c src/arena.c -o turbogrep

# parenabusybox -- real PARENA-powered busybox v0 (docs/PARENA_COREUTILS_NORTHSTAR.md,
# 2026-09-08). Real multi-call dispatch (tools/parenabusybox_host.c provides main(), real applet
# LOGIC lives in stdlib/coreutils/*.prn) -- same real "PARENA + C host driver" shape turbogrep's
# own target above already establishes.
parenabusybox: build
	./parena build stdlib/string.prn stdlib/coreutils/echo.prn stdlib/coreutils/basename.prn \
		stdlib/coreutils/pwd.prn stdlib/coreutils/wc.prn stdlib/coreutils/head.prn \
		stdlib/coreutils/yes.prn -o /tmp/parenabusybox_gen.c
	cat /tmp/parenabusybox_gen.c tools/parenabusybox_host.c > /tmp/parenabusybox_full.c
	$(CC) -std=c99 -O2 -I runtime /tmp/parenabusybox_full.c src/arena.c -o parenabusybox

test-parenabusybox: parenabusybox
	cp parenabusybox /tmp/parenabusybox
	ln -sf /tmp/parenabusybox /tmp/echo
	ln -sf /tmp/parenabusybox /tmp/basename
	ln -sf /tmp/parenabusybox /tmp/true
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime tests/test_parenabusybox.c \
		-o /tmp/test_parenabusybox_bin
	/tmp/test_parenabusybox_bin

# parenash -- the PARENA-powered busybox's own `sh` applet (docs/PARENA_COREUTILS_NORTHSTAR.md
# Phase 3, 2026-09-08). Real tokenizing/quoting/`;`-splitting/`$VAR` logic in
# stdlib/coreutils/sh.prn; tools/parenash_host.c does the real REPL loop + fork/execvp/waitpid +
# cd/exit builtins. Built as its own separate binary (not folded into parenabusybox's own
# multi-call dispatch) since a real shell needs its own real main()/REPL loop, not a single
# argv-in-argv-out applet call.
parenash: build
	./parena build stdlib/string.prn stdlib/coreutils/sh.prn -o /tmp/parenash_gen.c
	cat /tmp/parenash_gen.c tools/parenash_host.c > /tmp/parenash_full.c
	$(CC) -std=c99 -O2 -I runtime /tmp/parenash_full.c src/arena.c -o parenash

test-parenash: parenash
	cp parenash /tmp/parenash
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime tests/test_parenash.c \
		-o /tmp/test_parenash_bin
	/tmp/test_parenash_bin


turbosed: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/regex/syntax.prn \
		stdlib/regex/pcre.prn stdlib/sed.prn -o /tmp/turbosed_gen.c
	cat /tmp/turbosed_gen.c tools/turbosed_host.c > /tmp/turbosed_full.c
	$(CC) -std=c99 -O2 -I runtime /tmp/turbosed_full.c src/arena.c -o turbosed

# editor-demo -- the real, standalone, runnable PARENA editor (founder:
# "continue working on parena editor"): a real SDL2 window, a real
# interactive event loop, real keyboard-driven single-line text editing
# with real live syntax highlighting -- every real piece shipped this
# session (buffer, tokenizer, grammar, theme, renderer) tied together
# into an actual program a real person can run and type into. Same real
# "host driver concatenated onto the generated .c" shape as turbogrep/
# turbosed above, but links runtime/parena_runtime.c (not src/arena.c)
# -- this program needs the real SDL2/SDL2_ttf host glue turbogrep/
# turbosed don't.
# PRNFMT_RENAME -- real, standard C symbol-renaming (the same technique
# real, large C codebases use for exactly this, e.g. zlib's own
# "prefix all symbols" build option): src/arena.c's own arena_init/
# arena_alloc/arena_strdup/arena_free_all collide at LINK time (not
# just the real, separately-solved Arena TYPE collision runtime/
# prnfmt_bridge.c's own header comment documents) with runtime/
# parena_runtime.c's own identically-named functions once both land in
# the SAME final editor-demo executable -- confirmed live via a real
# "multiple definition of `arena_init`" linker error, not assumed.
# Fixed by recompiling src/arena.c + src/fmt.c FRESH for this one link
# (not reusing src/arena.o/src/fmt.o, which are compiled for the real
# `parena` compiler's own, separate linkage) with these 4 symbols
# preprocessor-renamed -- applied consistently to src/arena.c, src/
# fmt.c (which itself calls arena_alloc/arena_strdup internally), and
# runtime/prnfmt_bridge.c (which also calls them), so every reference
# resolves to the same real, renamed symbol.
PRNFMT_RENAME := -Darena_init=pf_arena_init -Darena_alloc=pf_arena_alloc \
	-Darena_strdup=pf_arena_strdup -Darena_free_all=pf_arena_free_all

# editor-demo's own real source-file list lives in examples/editor-demo-sources.txt, NOT
# hardcoded here -- real, confirmed-live recurring bug (2026-08-28, the 2nd+ real instance in
# THIS repo alone: pty.prn/shell.prn were missed here once already this session, now json.prn/
# textmate_loader.prn/lang_json.prn hit the SAME class in CI's own separate hardcoded copy of
# this exact list, .github/workflows/ci.yml's "Generate editor-demo C source" step). CI now
# reads the same file, so this list only needs updating in ONE real place going forward.
editor-demo: build
	./parena build $(shell tr '\n' ' ' < examples/editor-demo-sources.txt) -o /tmp/editor_demo_gen.c
	cat /tmp/editor_demo_gen.c examples/editor_main.c > /tmp/editor_demo_full.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror $(PRNFMT_RENAME) -c src/arena.c -o /tmp/pf_arena.o
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror $(PRNFMT_RENAME) -c src/fmt.c -o /tmp/pf_fmt.o
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror $(PRNFMT_RENAME) -I runtime -c runtime/prnfmt_bridge.c -o /tmp/pf_bridge.o
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime /tmp/editor_demo_full.c runtime/parena_runtime.c \
		/tmp/pf_bridge.o /tmp/pf_arena.o /tmp/pf_fmt.o \
		-o editor-demo -lSDL2 -lSDL2_ttf -lm

# avr-blink-hex / avr-blink-upload -- real AVR target (2026-09-10, founder
# real-time: "lets update parena so that it can run on an arduino... start
# with making the onboard led blink"). Uses a real, no-sudo-acquired avr-gcc/
# avrdude toolchain (apt-get download gcc-avr avr-libc avrdude binutils-avr
# libftdi1 libhidapi-libusb0 libusb-0.1-4, then dpkg -x each .deb into a
# real, user-owned directory -- no root, no system-wide install; see
# docs/AVR_ARDUINO_NORTHSTAR.md for the full, reproducible recipe).
# AVR_TOOLCHAIN_ROOT/AVR_PORT are real overridable variables, not hardcoded
# assumptions -- a different box's toolchain location or serial port just
# overrides them on the command line (`make avr-blink-upload AVR_PORT=/dev/ttyUSB0`).
#
# examples/avr/blink.prn compiles through the SAME `parena build` -> C
# pipeline every other target uses; examples/avr/blink_gen.c's own quoted
# `#include "parena_runtime.h"` resolves to examples/avr/parena_runtime.h
# (a real, minimal AVR-safe stub, NOT the shared Linux-syscall-heavy
# runtime/parena_runtime.h, which does not compile under avr-gcc's
# freestanding environment) purely because that stub lives in the same
# directory as the generated file -- no -I trickery, no emit_c.c changes.
AVR_TOOLCHAIN_ROOT ?= /home/fatbaby/.local/opt/avr-toolchain
AVR_MCU ?= atmega328p
AVR_F_CPU ?= 16000000UL
AVR_PORT ?= /dev/ttyACM0
AVR_BAUD ?= 115200
AVR_PROGRAMMER ?= arduino
# Real, overridable source file (EDGE.GAME S584, editor_main.c's own Upload button now passes
# this explicitly instead of the previous hardcoded assumption) -- must export a
# `next-led-state : Bool -> Bool` function, the same real contract blink.prn itself establishes;
# blink_main.c/blink_main_feather.c's #include "blink_gen.c" only ever calls that one function
# name, so any drop-in replacement source needs to match it, same as blink.prn's own real shape.
AVR_PRN_SOURCE ?= examples/avr/blink.prn

avr-blink-hex: build
	./parena build $(AVR_PRN_SOURCE) -o examples/avr/blink_gen.c
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-gcc -Wall -Os -DF_CPU=$(AVR_F_CPU) -mmcu=$(AVR_MCU) \
		examples/avr/blink_main.c -o examples/avr/blink.elf
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-objcopy -O ihex -R .eeprom examples/avr/blink.elf examples/avr/blink.hex

# Real, honest v0 constraint (same one docs/UART_SERIAL_NORTHSTAR.md's own
# Phase 2 already names): no physical Arduino exists in this sandbox, so
# this target's own avrdude invocation is verified to correctly build the
# real .hex and correctly ATTEMPT the flash (failing only at port-open,
# never at compile/link/avrdude-invocation) -- not verified against real
# hardware. LD_LIBRARY_PATH is set inline because avrdude's own libftdi1/
# libhidapi-libusb0/libusb-0.1-4 shared-library deps were fetched the same
# no-sudo way and live under AVR_TOOLCHAIN_ROOT, not system-wide.
avr-blink-upload: avr-blink-hex
	LD_LIBRARY_PATH=$(AVR_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$$LD_LIBRARY_PATH \
		$(AVR_TOOLCHAIN_ROOT)/usr/bin/avrdude -C $(AVR_TOOLCHAIN_ROOT)/etc/avrdude.conf \
		-p $(AVR_MCU) -c $(AVR_PROGRAMMER) -P $(AVR_PORT) -b $(AVR_BAUD) \
		-U flash:w:examples/avr/blink.hex:i

# Real, named per-board profiles (EDGE.GAME S584, founder real-time: "feather 32u4 we are going
# to need to be able to control that and the nano - there is a regular arduino around here too so
# the different usb speeds needs to be accounted for"). avr-blink-upload's own AVR_MCU/AVR_PORT/
# AVR_BAUD/AVR_PROGRAMMER were already real, overridable variables -- but nothing named the actual
# values for each real board, and a single avrdude call (no reset step) genuinely does not work
# for the 32u4: its Caterina bootloader needs a real "1200-baud touch" reset FIRST (open the port
# at 1200 baud, close it, wait out its short bootloader window) -- the Arduino IDE does this
# invisibly; avrdude itself has no equivalent flag. Three distinct real profiles, confirmed against
# avrdude's own `-c '?'`/`-p '?'` listings and avr-gcc's own `-mmcu=atmega32u4` acceptance, not
# assumed:
#   - Arduino Uno / Nano (NEW bootloader, optiboot): atmega328p, "arduino" (STK500v1), 115200 baud,
#     no touch-reset -- this is exactly avr-blink-upload's own existing default, unchanged.
#   - Arduino Nano (OLD bootloader): the SAME atmega328p chip and hex as above -- only the upload
#     baud differs (57600, not 115200). A real, common gotcha: flashing an old-bootloader Nano at
#     115200 just times out with no useful error, easy to mistake for a wiring/driver problem.
#   - Adafruit Feather 32u4 (Caterina bootloader): atmega32u4, "avr109" (AVR109 AppNote protocol),
#     57600 baud, clocked at 8MHz (Adafruit's own published board spec -- 3.3V logic, not the
#     16MHz/5V Uno/Nano clock -- matters for `_delay_ms` timing in AVR-libc), and REQUIRES the
#     touch-reset below before avrdude can connect at all.
AVR_TOUCH_RESET_BAUD ?= 1200

avr-touch-reset:
	python3 tools/avr_touch_reset.py $(AVR_PORT) $(AVR_TOUCH_RESET_BAUD)
	sleep 2

avr-nano-old-bootloader-upload: avr-blink-hex
	LD_LIBRARY_PATH=$(AVR_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$$LD_LIBRARY_PATH \
		$(AVR_TOOLCHAIN_ROOT)/usr/bin/avrdude -C $(AVR_TOOLCHAIN_ROOT)/etc/avrdude.conf \
		-p atmega328p -c arduino -P $(AVR_PORT) -b 57600 \
		-U flash:w:examples/avr/blink.hex:i

avr-feather-blink-hex: build
	./parena build $(AVR_PRN_SOURCE) -o examples/avr/blink_gen.c
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-gcc -Wall -Os -DF_CPU=8000000UL -mmcu=atmega32u4 \
		examples/avr/blink_main_feather.c -o examples/avr/blink_feather.elf
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-objcopy -O ihex -R .eeprom examples/avr/blink_feather.elf examples/avr/blink_feather.hex

# Real, honest v0 constraint, same as avr-blink-upload above: no physical Feather exists in this
# sandbox, so avr-touch-reset is verified against a real pty (tools/avr_touch_reset.py's own
# header comment), and this target is verified to correctly build the real .hex and correctly
# ATTEMPT the touch-reset + flash (failing only at port-open, never at compile/link/avrdude
# invocation) -- not verified against a real 32u4's own USB-CDC enumeration.
avr-feather-blink-upload: avr-feather-blink-hex avr-touch-reset
	LD_LIBRARY_PATH=$(AVR_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$$LD_LIBRARY_PATH \
		$(AVR_TOOLCHAIN_ROOT)/usr/bin/avrdude -C $(AVR_TOOLCHAIN_ROOT)/etc/avrdude.conf \
		-p atmega32u4 -c avr109 -P $(AVR_PORT) -b 57600 \
		-U flash:w:examples/avr/blink_feather.hex:i

# avr-blink-hex-clang / avr-blink-upload-clang -- real, alternate AVR
# target using clang instead of avr-gcc (2026-09-10, founder real-time:
# "continue working on LLVM we want to do both plans first the clang
# rout then the direct AVR route start the clang work" -- this is the
# real "clang route" Phase 0/1 from docs/LLVM_BACKEND_NORTHSTAR.md).
# Coexists with avr-blink-hex/avr-blink-upload above -- avr-gcc is NOT
# replaced, this is a real, separate, parallel path proving clang can
# do the same job. Uses LLVM_TOOLCHAIN_ROOT, a real, no-sudo-acquired
# clang/LLVM install (`apt-get download clang-18 llvm-18 libllvm18
# libclang-cpp18 libclang1-18 libclang-common-18-dev`, then `dpkg -x`
# each .deb into a user-owned directory -- same real recipe
# AVR_TOOLCHAIN_ROOT itself used, see docs/LLVM_BACKEND_NORTHSTAR.md for
# the full reproduction steps). Still genuinely needs avr-ld (from
# AVR_TOOLCHAIN_ROOT's own binutils-avr) -- clang does not eliminate
# that dependency, confirmed live; nor does it eliminate avr-libc
# (headers + crt startup + per-MCU libc.a) or avr-gcc's own libgcc.a
# (real, provides `_exit`, which clang has no equivalent for -- reusing
# avr-gcc's real libgcc.a here rather than hand-rolling a stub, found
# and verified live). AVR_GCC_ARCH/AVR_CRT are real, separate,
# overridable variables (not derived from AVR_MCU automatically, unlike
# avr-gcc's own `-mmcu` flag) -- must be kept in sync with AVR_MCU by
# hand if that's ever changed; a real, named, not-yet-automated
# limitation of this manual link-line approach.
LLVM_TOOLCHAIN_ROOT ?= /home/fatbaby/.local/opt/llvm-toolchain
AVR_GCC_ARCH ?= avr5
AVR_CRT ?= crtatmega328p.o

avr-blink-hex-clang: build
	./parena build examples/avr/blink.prn -o examples/avr/blink_gen.c
	LD_LIBRARY_PATH=$(LLVM_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/lib:$$LD_LIBRARY_PATH \
		$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/bin/clang-18 -target avr -mmcu=$(AVR_MCU) -DF_CPU=$(AVR_F_CPU) -Os \
		-isystem $(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/include \
		-c examples/avr/blink_main.c -o examples/avr/blink_clang.o
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-ld -o examples/avr/blink_clang.elf --gc-sections -m$(AVR_GCC_ARCH) \
		$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib/$(AVR_GCC_ARCH)/$(AVR_CRT) \
		examples/avr/blink_clang.o \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib/$(AVR_GCC_ARCH) \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/gcc/avr/7.3.0/$(AVR_GCC_ARCH) \
		-l$(AVR_MCU) -lc -lgcc
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-objcopy -O ihex -R .eeprom examples/avr/blink_clang.elf examples/avr/blink_clang.hex

# Real, honest v0 constraint, same as avr-blink-upload above: no
# physical Arduino exists in this sandbox, so avrdude can only be
# verified to correctly build+attempt the flash, not to succeed against
# real hardware.
avr-blink-upload-clang: avr-blink-hex-clang
	LD_LIBRARY_PATH=$(AVR_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$$LD_LIBRARY_PATH \
		$(AVR_TOOLCHAIN_ROOT)/usr/bin/avrdude -C $(AVR_TOOLCHAIN_ROOT)/etc/avrdude.conf \
		-p $(AVR_MCU) -c $(AVR_PROGRAMMER) -P $(AVR_PORT) -b $(AVR_BAUD) \
		-U flash:w:examples/avr/blink_clang.hex:i

# avr-blink-hex-llvm / avr-blink-upload-llvm -- the real "direct AVR
# route" (2026-09-10, docs/LLVM_BACKEND_NORTHSTAR.md's own Phase 3 v0):
# `parena` itself emits real LLVM IR (`src/emit_llvm.c`, `-o output.ll`)
# for examples/avr/blink.prn's own next-led-state -- there is NO C
# representation of that decision logic anywhere in this path, unlike
# avr-blink-hex(-clang) above (both of which still go through
# examples/avr/blink_gen.c, plain C text). `llc` (from
# LLVM_TOOLCHAIN_ROOT, the same toolchain the clang route already uses)
# lowers that IR straight to a real AVR object file. The C host
# (examples/avr/blink_main_llvm.c, distinct from blink_main.c -- see
# its own header comment for the real, load-bearing ABI reason: LLVM's
# i1 needs an `unsigned char` extern, not `int`) is still compiled by
# clang, since hand-emitting IR for register/hardware access is real,
# separate, not-attempted scope -- this closes the "our compiler emits
# LLVM directly" ask for the DECISION LOGIC specifically, not the whole
# program.
avr-blink-hex-llvm: build
	./parena build examples/avr/blink.prn -o examples/avr/blink.ll
	LD_LIBRARY_PATH=$(LLVM_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/lib:$$LD_LIBRARY_PATH \
		$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/bin/llc -mtriple=avr -mcpu=$(AVR_MCU) -filetype=obj \
		examples/avr/blink.ll -o examples/avr/blink_llvm_logic.o
	LD_LIBRARY_PATH=$(LLVM_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/lib:$$LD_LIBRARY_PATH \
		$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/bin/clang-18 -target avr -mmcu=$(AVR_MCU) -DF_CPU=$(AVR_F_CPU) -Os \
		-isystem $(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/include \
		-c examples/avr/blink_main_llvm.c -o examples/avr/blink_llvm_host.o
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-ld -o examples/avr/blink_llvm.elf --gc-sections -m$(AVR_GCC_ARCH) \
		$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib/$(AVR_GCC_ARCH)/$(AVR_CRT) \
		examples/avr/blink_llvm_host.o examples/avr/blink_llvm_logic.o \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib/$(AVR_GCC_ARCH) \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/avr/lib \
		-L$(AVR_TOOLCHAIN_ROOT)/usr/lib/gcc/avr/7.3.0/$(AVR_GCC_ARCH) \
		-l$(AVR_MCU) -lc -lgcc
	$(AVR_TOOLCHAIN_ROOT)/usr/bin/avr-objcopy -O ihex -R .eeprom examples/avr/blink_llvm.elf examples/avr/blink_llvm.hex

avr-blink-upload-llvm: avr-blink-hex-llvm
	LD_LIBRARY_PATH=$(AVR_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$$LD_LIBRARY_PATH \
		$(AVR_TOOLCHAIN_ROOT)/usr/bin/avrdude -C $(AVR_TOOLCHAIN_ROOT)/etc/avrdude.conf \
		-p $(AVR_MCU) -c $(AVR_PROGRAMMER) -P $(AVR_PORT) -b $(AVR_BAUD) \
		-U flash:w:examples/avr/blink_llvm.hex:i

# wasm-smoke -- real, live proof (2026-09-22, founder real-time: "we can go full wasm with
# parena we need to dog food that anyways") that the SAME LLVM backend already proven against
# AVR above reaches WebAssembly with ZERO new compiler code: `llc` already registers wasm32/
# wasm64 as real targets (confirmed via `llc --version`'s own "Registered Targets" list), so
# `-mtriple=wasm32-unknown-unknown` is the entire delta versus the AVR route's `-mtriple=avr`.
# `wasm-ld` (from the same lld-18 package as llc-18, extracted into LLVM_TOOLCHAIN_ROOT the same
# no-sudo `apt-get download` + `dpkg-deb -x` way avr-blink-hex-llvm's own toolchain already was)
# links the object into a real .wasm module; `node --experimental-wasm-*`-free plain
# WebAssembly.instantiate (Node 18+, no flags needed) executes it for real. examples/wasm/
# clamp.prn is real F64 scalar math (a clamp -- the exact class of operation SHANKPIT's own
# physics.h leans on constantly), not the AVR route's own trivial Bool toggle, proving this on
# something closer to real physics content. This is the real, live validation behind retargeting
# CAPTCHA_FPS_PHYSICS_DOGFOOD_NORTHSTAR.md's own Phase 1 at `emit_llvm.c` (add defstruct/array
# support there) instead of `emit_ts.c` -- one compiler investment reaches native AND wasm32/
# wasm64, not just one target. Scalar-only today, same real v0 boundary this whole LLVM backend
# already has (see docs/LLVM_BACKEND_NORTHSTAR.md) -- structs/arrays/loops are real, separate,
# not-yet-built compiler work, not solved by this target switch alone.
wasm-smoke: build
	./parena build examples/wasm/clamp.prn -o examples/wasm/clamp.ll
	LD_LIBRARY_PATH=$(LLVM_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/lib:$$LD_LIBRARY_PATH \
		$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/bin/llc -mtriple=wasm32-unknown-unknown -filetype=obj \
		examples/wasm/clamp.ll -o examples/wasm/clamp.o
	LD_LIBRARY_PATH=$(LLVM_TOOLCHAIN_ROOT)/usr/lib/x86_64-linux-gnu:$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/lib:$$LD_LIBRARY_PATH \
		$(LLVM_TOOLCHAIN_ROOT)/usr/lib/llvm-18/bin/wasm-ld --no-entry --export-all --allow-undefined \
		-o examples/wasm/clamp.wasm examples/wasm/clamp.o
	node examples/wasm/run_clamp_smoke.mjs

# host-led-blink-build -- real follow-up (2026-09-10, founder real-time:
# "we need the led on the board to actually flash (there's one built in
# you can make blink)"). No physical Arduino exists in this sandbox
# (confirmed: no USB devices at all), so this reuses the SAME
# examples/avr/blink.prn decision logic against a real, different,
# actually-present target: this box's own /sys/class/leds/*::scrolllock
# keyboard LED. A normal x86 host build -- no cross-compiler, no AVR
# stub -- examples/host_led/'s own quoted #include "parena_runtime.h"
# has no local stub to shadow the real one, so it resolves to the real
# runtime/parena_runtime.h via -I runtime, same as every other ordinary
# target in this Makefile. See examples/host_led/led_main.c's own header
# comment for the full story; running it needs root (writes to a
# root-owned sysfs file), routed through sudo-queue/77-blink-onboard-led.sh
# rather than this target invoking sudo itself.
host-led-blink-build: build
	./parena build examples/avr/blink.prn -o examples/host_led/blink_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime examples/host_led/led_main.c -o examples/host_led/led_blink

# test-editor-io -- real end-to-end verification of the editor's own
# real save/load path (stdlib/io.prn's file-open/write-string/
# read-line/file-close + editor/buffer.prn's from-text), the same real
# functions examples/editor_main.c's own save_to_file/load_first_line
# helpers call.
test-editor-io: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/editor/buffer.prn \
		-o tests/test_editor_io_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_io.c \
		runtime/parena_runtime.c -o /tmp/test_editor_io_bin -lm
	/tmp/test_editor_io_bin

# test-selfhost-lexer -- real end-to-end verification of
# selfhost/lexer.prn, the first real slice of PARENA's own
# self-hosting effort (NORTHSTAR.md's own "Self-hosting" section).
test-selfhost-lexer: build
	./parena build stdlib/string.prn selfhost/lexer.prn -o tests/test_selfhost_lexer_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_lexer.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_lexer_bin -lm
	/tmp/test_selfhost_lexer_bin

# test-selfhost-parser -- real end-to-end verification of
# selfhost/parser.prn, the real second domain of PARENA's own
# self-hosting effort.
test-selfhost-parser: build
	./parena build stdlib/string.prn selfhost/lexer.prn selfhost/parser.prn -o tests/test_selfhost_parser_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_parser.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_parser_bin -lm
	/tmp/test_selfhost_parser_bin

# test-selfhost-region -- real end-to-end verification of
# selfhost/region.prn, the real third domain of PARENA's own
# self-hosting effort.
test-selfhost-region: build
	./parena build stdlib/string.prn selfhost/lexer.prn selfhost/parser.prn selfhost/region.prn \
		-o tests/test_selfhost_region_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_region.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_region_bin -lm
	/tmp/test_selfhost_region_bin

# test-selfhost-emit -- real end-to-end verification of
# selfhost/emit.prn, the real fourth domain of PARENA's own
# self-hosting effort. Real compile+run, not just in-process
# assertions -- see that test's own header comment.
test-selfhost-emit: build
	./parena build stdlib/string.prn selfhost/lexer.prn selfhost/parser.prn selfhost/emit.prn \
		-o tests/test_selfhost_emit_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_emit.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_emit_bin -lm
	/tmp/test_selfhost_emit_bin

# test-selfhost-main -- real end-to-end verification of selfhost/
# main.prn's own build-file, the real fifth domain of PARENA's own
# self-hosting effort (the CLI-runner analog to src/main.c's own
# cmd_build): a real disk-to-disk pipeline function, not just an
# in-memory one. Needs stdlib/array.prn compiled in alongside
# stdlib/io.prn (io.prn's own read-floats references NDArray, which
# array.prn defines -- a real, pre-existing gap in io.prn only
# surfaced once something finally compiles it standalone with its own
# full sibling set).
test-selfhost-main: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn selfhost/lexer.prn \
		selfhost/parser.prn selfhost/region.prn selfhost/emit.prn selfhost/main.prn \
		-o tests/test_selfhost_main_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_main.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_main_bin -lm
	/tmp/test_selfhost_main_bin

# test-selfhost-main-multifile -- real end-to-end verification of
# selfhost/main.prn's own build-files (2026-08-28, "continue working on
# parena self hosted" / "removing c ffi when possible"), the multi-file
# companion to build-file above: parses EACH input path, merges every
# file's top-level children into ONE combined unit, region-analyzes and
# emits it exactly once -- the real "multiple files are combined into
# one compilation unit" behavior `parena build a.prn b.prn -o out.c`'s
# own usage line documents, reproduced through the selfhost pipeline.
test-selfhost-main-multifile: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn selfhost/lexer.prn \
		selfhost/parser.prn selfhost/region.prn selfhost/emit.prn selfhost/main.prn \
		-o tests/test_selfhost_main_multifile_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_selfhost_main_multifile.c \
		runtime/parena_runtime.c -o /tmp/test_selfhost_main_multifile_bin -lm
	/tmp/test_selfhost_main_multifile_bin

# parena-selfhost -- the real, standalone, argv-parsing self-hosted compiler
# binary (2026-09-02, "continue working on parena self hosted compiler"),
# closing the honest gap selfhost/main.prn's own header comment names:
# "NOT yet a real argv-parsing standalone executable". selfhost/cli_main.c
# is the thin, hand-written C OS-interop layer (argv -> a real Vec String,
# an exit code back out) -- same real "small C driver calling into
# compiled PARENA logic" shape every selfhost test harness already
# established, just a real, permanent binary instead of a test-only one.
# All real compiler logic (parse/region-analyze/emit/write) still lives
# entirely in selfhost/*.prn, unchanged.
parena-selfhost: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn selfhost/lexer.prn \
		selfhost/parser.prn selfhost/region.prn selfhost/emit.prn selfhost/main.prn \
		-o selfhost/selfhost_cli_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime selfhost/cli_main.c \
		runtime/parena_runtime.c -o parena-selfhost -lm

# test-selfhost-cli -- real end-to-end verification of parena-selfhost
# itself (not a driver calling build-file/build-files in-process, an
# actual `fork`+`exec` of the real compiled binary with real argv) --
# proves the whole real chain: argv parsing, single- and multi-file
# build, a real nonzero exit code + real stderr message on a real
# failure (a nonexistent input path), matching src/main.c's own real
# CLI contract, not just that build-file/build-files themselves work
# (already proven by test-selfhost-main/-multifile above).
test-selfhost-cli: parena-selfhost
	./parena-selfhost build examples/valid_only.prn -o /tmp/selfhost_cli_single.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -o /tmp/selfhost_cli_single_bin \
		tests/integration/driver_valid_only.c /tmp/selfhost_cli_single.c runtime/parena_runtime.c
	/tmp/selfhost_cli_single_bin && echo "PASS: parena-selfhost build (single file) -> real, compiled, correctly-running output"
	./parena-selfhost build examples/selfhost_multifile_a.prn examples/selfhost_multifile_b.prn -o /tmp/selfhost_cli_multi.c
	grep -q get_message /tmp/selfhost_cli_multi.c && grep -q use_message /tmp/selfhost_cli_multi.c && echo "PASS: parena-selfhost build (multi-file) produced real output containing both real functions"
	./parena-selfhost build examples/this_file_does_not_exist.prn -o /tmp/selfhost_cli_fail.c; \
		test $$? -ne 0 && echo "PASS: parena-selfhost exits nonzero on a real, honest failure"
	@echo "ALL PASS"

# test-editor-undo -- real, direct verification of the Ctrl+Z undo
# stack semantics (push/pop/overflow), the same real logic
# examples/editor_main.c's own push_undo/pop_undo use.
test-editor-undo: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/editor/buffer.prn \
		-o tests/test_editor_undo_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_editor_undo.c \
		runtime/parena_runtime.c -o /tmp/test_editor_undo_bin -lm
	/tmp/test_editor_undo_bin

# test-editor-indent -- real, direct verification of paren_depth_before,
# examples/editor_main.c's own real auto-indent-on-Enter bracket-
# nesting counter. Pure C string logic, no PARENA/SDL dependency at
# all -- no `./parena build` step needed.
test-editor-indent:
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -o /tmp/test_editor_indent_bin tests/test_editor_indent.c
	/tmp/test_editor_indent_bin

# test-editor-navigation -- real, direct verification of parent_dir_of,
# the file-tree sidebar's own real directory-navigation helper
# (2026-08-27, closing v0.83.0's own honest "clicking a subdirectory
# opens it as a file" gap).
test-editor-navigation:
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -o /tmp/test_editor_navigation_bin tests/test_editor_navigation.c
	/tmp/test_editor_navigation_bin

# editor-demo-smoke -- real, bounded build-verification run for
# editor-demo on this repo's own headless dev box (a real, scratch Xvfb
# instance, killed either way) -- confirms the real binary launches and
# runs its real event loop without crashing. NOT a substitute for
# actually running `./editor-demo` on a real machine with a real screen
# and a real keyboard -- that's the actual deliverable this target only
# checks doesn't crash on startup.
editor-demo-smoke: editor-demo
	@Xvfb :95 -screen 0 1280x720x24 & echo $$! > /tmp/editor_demo_xvfb.pid; \
	trap 'kill $$(cat /tmp/editor_demo_xvfb.pid) 2>/dev/null; rm -f /tmp/editor_demo_xvfb.pid' EXIT; \
	sleep 1; \
	DISPLAY=:95 timeout 2 ./editor-demo; \
	code=$$?; \
	if [ $$code -ne 0 ] && [ $$code -ne 124 ]; then echo "editor-demo exited abnormally: $$code"; exit 1; fi; \
	echo "editor-demo ran its real event loop without crashing"

tests/test_lexer_parser: tests/test_lexer_parser.c $(OBJ)
	$(CC) $(CFLAGS) -o tests/test_lexer_parser tests/test_lexer_parser.c $(OBJ)

tests/test_region: tests/test_region.c $(OBJ)
	$(CC) $(CFLAGS) -o tests/test_region tests/test_region.c $(OBJ)

tests/test_emit: tests/test_emit.c $(OBJ)
	$(CC) $(CFLAGS) -o tests/test_emit tests/test_emit.c $(OBJ)

test-emit-ts: tests/test_emit_ts.c $(OBJ)
	$(CC) $(CFLAGS) -Werror -o tests/test_emit_ts tests/test_emit_ts.c $(OBJ)
	./tests/test_emit_ts

test-emit-java: tests/test_emit_java.c $(OBJ)
	$(CC) $(CFLAGS) -Werror -o tests/test_emit_java tests/test_emit_java.c $(OBJ)
	./tests/test_emit_java

# test-emit-lua -- the Lua/Luau target (src/emit_lua.c), the third world in the three-way merge:
# NOOBTOPIA (Roblox/Luau) requires the SAME .prn SHANKPIT compiles to C, so a threshold lives in one
# place. Covers the plain integer ladder shape the rules are made of and `let`, which the DEADWEIGHT
# citizen policy needed and v0 did not have. The end-to-end half (does a real interpreter accept the
# output, and do the numbers match SHANKPIT's C) lives in NOOBTOPIA: scripts/gen_deadweight.sh and
# tests/deadweight_test.lua.
test-emit-lua: tests/test_emit_lua.c $(OBJ)
	$(CC) $(CFLAGS) -Werror -o tests/test_emit_lua tests/test_emit_lua.c $(OBJ)
	./tests/test_emit_lua

# test-i18n -- the translation core module (src/i18n.c): ids, lowering with and without a catalogue,
# extraction round trip, malformed tr refusals, the 12-locale missing-string check, and one end-to-end
# build through the real Lua emitter. Every expected value is hand-derived (see the test header).
test-i18n: tests/test_i18n.c $(OBJ)
	$(CC) $(CFLAGS) -Werror -o tests/test_i18n tests/test_i18n.c $(OBJ)
	./tests/test_i18n

# test-reflux-wow -- REFLUX core on the World of Warcraft target: builds stdlib/reflux/reflux.prn and
# cursor.prn with the real `parena build` to Lua, loads them with runtime/wow/reflux_host.lua under a real
# Lua 5.1 interpreter (WoW's dialect), and checks ring, cursor and truncating-division behaviour against
# SHANKPIT's C runtime. LUA51 and REFLUX_WOW_OUT are environment-overridable.
LUA51 ?= lua5.1
URD_BIN ?= build/urd/urd
REFLUX_WOW_OUT ?= tests/reflux_wow/out
test-reflux-wow: .parena-bootstrap runtime/wow/reflux_host.lua tests/reflux_wow/reflux_wow_test.lua
	mkdir -p $(REFLUX_WOW_OUT)
	./.parena-bootstrap build stdlib/reflux/reflux.prn -o $(REFLUX_WOW_OUT)/reflux.lua
	./.parena-bootstrap build stdlib/reflux/cursor.prn -o $(REFLUX_WOW_OUT)/cursor.lua
	./.parena-bootstrap build tests/reflux_wow/idiv.prn -o $(REFLUX_WOW_OUT)/idiv.lua
	$(LUA51) tests/reflux_wow/reflux_wow_test.lua runtime/wow/reflux_host.lua \
		$(REFLUX_WOW_OUT)/reflux.lua $(REFLUX_WOW_OUT)/cursor.lua $(REFLUX_WOW_OUT)/idiv.lua
	@# the packager must refuse without a confirmed interface number...
	@if env -u WOW_INTERFACE bash scripts/wow-package-refluxcore.sh >/dev/null 2>&1; then \
		echo "FAIL: packager built RefluxCore without WOW_INTERFACE"; exit 1; fi
	@# ...and with a test-only one, produce an addon that loads in .toc order under Lua 5.1.
	WOW_INTERFACE=99999 REFLUXCORE_OUT=$(REFLUX_WOW_OUT)/pkg bash scripts/wow-package-refluxcore.sh
	$(LUA51) tests/reflux_wow/toc_load_test.lua $(REFLUX_WOW_OUT)/pkg/RefluxCore
	@# spec Step 2: the lua/ bridge to WoW's API globals, tables and escaped strings, executed under Lua 5.1...
	./.parena-bootstrap build tests/reflux_wow/interop.prn -o $(REFLUX_WOW_OUT)/interop.lua
	$(LUA51) tests/reflux_wow/interop_test.lua $(REFLUX_WOW_OUT)/interop.lua
	@# spec Steps 5-6: the v1 event record and the SavedVariables journal, a REFLUX subscriber, as one module.
	./.parena-bootstrap build stdlib/reflux/reflux.prn stdlib/reflux/cursor.prn stdlib/collection/journal.prn \
		-o $(REFLUX_WOW_OUT)/journal.lua
	$(LUA51) tests/reflux_wow/journal_test.lua runtime/wow/reflux_host.lua $(REFLUX_WOW_OUT)/journal.lua
	@# COV-REFLUX-IDS: the Collection's reserved action-type range, 2000-2999, ten per addon.
	./.parena-bootstrap build stdlib/collection/ids.prn -o $(REFLUX_WOW_OUT)/ids.lua
	$(LUA51) tests/reflux_wow/ids_test.lua $(REFLUX_WOW_OUT)/ids.lua
	@# The gear ledger (tools/hoard): Fafnir's Bed's SavedVariables -> the JSON the page reads and the CSV.
	./.parena-bootstrap build stdlib/collection/ledger.prn -o $(REFLUX_WOW_OUT)/ledger.lua
	rm -rf $(REFLUX_WOW_OUT)/ledger && mkdir -p $(REFLUX_WOW_OUT)/ledger
	$(LUA51) tests/reflux_wow/ledger_test.lua runtime/wow/ledger_export.lua runtime/wow/journal_reader.lua \
		$(REFLUX_WOW_OUT)/ledger.lua $(REFLUX_WOW_OUT)/ledger $(LUA51)
	@# COV-6b: the external SavedVariables reader, on journals the real journal module wrote...
	rm -rf $(REFLUX_WOW_OUT)/reader && mkdir -p "$(REFLUX_WOW_OUT)/reader/wtf/Account/1234#1/Realm Name/Emily/SavedVariables"
	$(LUA51) tests/reflux_wow/journal_reader_test.lua runtime/wow/reflux_host.lua $(REFLUX_WOW_OUT)/journal.lua \
		runtime/wow/journal_reader.lua $(REFLUX_WOW_OUT)/ids.lua $(REFLUX_WOW_OUT)/reader \
		"$(REFLUX_WOW_OUT)/reader/wtf/Account/1234#1/Realm Name/Emily/SavedVariables/CollectionJournal.lua"
	@# ...then through the env-driven wrapper over a WTF tree (space in the realm, a .bak beside the file):
	@# refuses without its env, reads 2 rows once, appends nothing the second time.
	@if env -u WOW_WTF_DIR COLLECTION_EVENTS=x bash scripts/collection-journal-read.sh >/dev/null 2>&1; then \
		echo "FAIL: reader ran without WOW_WTF_DIR"; exit 1; fi
	WOW_WTF_DIR=$(REFLUX_WOW_OUT)/reader/wtf COLLECTION_EVENTS=$(REFLUX_WOW_OUT)/reader/store/events.ndjson \
		bash scripts/collection-journal-read.sh | grep -q "2 rows read, 2 appended"
	WOW_WTF_DIR=$(REFLUX_WOW_OUT)/reader/wtf COLLECTION_EVENTS=$(REFLUX_WOW_OUT)/reader/store/events.ndjson \
		bash scripts/collection-journal-read.sh | grep -q "2 rows read, 0 appended, 2 already stored"
	@test "$$(wc -l < $(REFLUX_WOW_OUT)/reader/store/events.ndjson)" -eq 2 || { echo "FAIL: wrapper store has wrong line count"; exit 1; }
	@echo "journal reader wrapper: ok"
	@# The shipped client (RefluxCore + CollectionJournal + Fafnir's Bed + reader): refuses without an
	@# interface number, then packaged with a test-only one and played end to end in a stubbed client...
	@if env -u WOW_INTERFACE bash scripts/wow-package-collection.sh >/dev/null 2>&1; then \
		echo "FAIL: client packaged without WOW_INTERFACE"; exit 1; fi
	rm -rf $(REFLUX_WOW_OUT)/clientwork && mkdir -p $(REFLUX_WOW_OUT)/clientwork
	WOW_INTERFACE=99999 COLLECTION_WITH_TABLED=1 COLLECTION_CLIENT_OUT=$(REFLUX_WOW_OUT)/client bash scripts/wow-package-collection.sh
	$(LUA51) tests/reflux_wow/client_test.lua $(REFLUX_WOW_OUT)/client $(REFLUX_WOW_OUT)/clientwork
	@# ...and its reader/ runs on its own, with no compiler beside it.
	WOW_WTF_DIR=$(REFLUX_WOW_OUT)/reader/wtf COLLECTION_EVENTS=$(REFLUX_WOW_OUT)/clientwork/pkg.ndjson PARENA_BIN=/nonexistent \
		bash $(REFLUX_WOW_OUT)/client/reader/read-journal.sh | grep -q "2 rows read, 2 appended"
	@echo "packaged reader: ok"
	@# The four fun addons in the same package -- Hrungnir (70), Ratatoskr Roll (65), Völva (72), Saga of Fools
	@# (73) -- played across sessions and a week, their REFLUX rows journalled, and the 12-locale string check.
	$(LUA51) tests/reflux_wow/fun_test.lua $(REFLUX_WOW_OUT)/client
	@# Dagr (/utc): the UTC clock against os.date over 68 years, and its frame.
	$(LUA51) tests/reflux_wow/dagr_test.lua $(REFLUX_WOW_OUT)/client
	@# MacroSync: /ascend against a stubbed macro list and spellbook (paladin set), and every haiku 5-7-5.
	$(LUA51) tests/reflux_wow/macrosync_test.lua $(REFLUX_WOW_OUT)/client
	@# The Collection hub (/collection): its registry against the package, the window, Open, and older clients.
	$(LUA51) tests/reflux_wow/hub_test.lua $(REFLUX_WOW_OUT)/client
	@# Huginn (/huginn): quest arrows, the mini log's toggles, waypoints, other maps, arrival, the refresh budget.
	$(LUA51) tests/reflux_wow/huginn_test.lua $(REFLUX_WOW_OUT)/client
	@# Ursa (/ursa): the guide's rules, then a character who does what it says in a made-up country; another one without a database.
	$(LUA51) tests/reflux_wow/ursa_test.lua $(REFLUX_WOW_OUT)/client
	@# Ursa Minor (/ursa bag): somebody who follows the arrow to the sleeping bag, from five beginnings, on maps of the real size.
	$(LUA51) tests/reflux_wow/ursa_minor_test.lua $(REFLUX_WOW_OUT)/client
	@# Nidhogg (/junk): bags full of everything that must not go, and the client's one-a-press rule.
	$(LUA51) tests/reflux_wow/nidhogg_test.lua $(REFLUX_WOW_OUT)/client
	@# Kinfolk (/kin): one page for a family whose members three other addons know in part.
	$(LUA51) tests/reflux_wow/kinfolk_test.lua $(REFLUX_WOW_OUT)/client
	@# Wow Baby (/wowbaby): the auction house scanner at a made-up auction house, then its prices in a real URD database if one is built (make urd).
	rm -rf $(REFLUX_WOW_OUT)/wowbaby
	$(LUA51) tests/reflux_wow/wowbaby_test.lua $(REFLUX_WOW_OUT)/client $(REFLUX_WOW_OUT)/wowbaby
	bash tests/reflux_wow/wowbaby_urd_test.sh $(REFLUX_WOW_OUT)/client/reader/import-prices.sh $(REFLUX_WOW_OUT)/wowbaby $(URD_BIN)
	@# EcoWar (tabled, test only): captain and players in stubbed clients, all four modes, both carriers, the league and the ratings.
	$(LUA51) tests/reflux_wow/ecowar_test.lua $(REFLUX_WOW_OUT)/client
	@# The sixteen party games, each played end to end with a four-player party.
	$(LUA51) tests/reflux_wow/games_test.lua $(REFLUX_WOW_OUT)/client
	@# The Character Board across three stubbed sessions, then the CSV export on the SavedVariables it leaves.
	rm -rf $(REFLUX_WOW_OUT)/csvwork
	$(LUA51) tests/reflux_wow/board_csv_test.lua $(REFLUX_WOW_OUT)/client $(REFLUX_WOW_OUT)/csvwork
	@# Step 7, the event store (stdlib/collection/eventstore.prn): its rules through the real wrapper, then the
	@# on-disk check against PRRJECT_FATBABY's real Go FileStore (skipped without PRRJECT_FATBABY_DIR and Go).
	bash tests/collection_store/store_test.sh $(REFLUX_WOW_OUT)/store
	bash tests/collection_store/go_interop.sh $(REFLUX_WOW_OUT)/gointerop
	@# ...and a misspelled lua/ form fails the build instead of emitting `M.lua/...`.
	@if ./.parena-bootstrap build tests/reflux_wow/bad_interop.prn -o $(REFLUX_WOW_OUT)/bad.lua >/dev/null 2>&1; then \
		echo "FAIL: an unknown lua/ form was emitted"; exit 1; fi

# test-usb-serial-java -- real CLI-level proof for stdlib/hw/usb_serial.prn (EDGE.GAME's Android
# arm, S584): runs the actual `parena build` binary (not just emit_java() directly, unlike
# test-emit-java above), then compiles the result with a real javac against tests/java_stubs/
# (a hand-written stand-in for the real usb-serial-for-android library -- this sandbox has no
# Android SDK, see stdlib/hw/usb_serial.prn's own header for the full real, named gap) and runs
# the real assertions. JAVAC/JAVA are overridable (this sandbox's only JDK isn't on PATH):
#   make test-usb-serial-java JAVAC=/home/fatbaby/EINHORN_SURVIVAL/jdk25/bin/javac JAVA=/home/fatbaby/EINHORN_SURVIVAL/jdk25/bin/java
# Skips cleanly (not a failure) if no javac is found anywhere.
JAVAC ?= javac
JAVA ?= java
test-usb-serial-java: parena
	@if ! command -v $(JAVAC) >/dev/null 2>&1; then \
		echo "SKIP: test-usb-serial-java -- no javac found (pass JAVAC=/path/to/javac)"; \
	else \
		mkdir -p tests/usb_serial_java && \
		./parena build stdlib/hw/usb_serial.prn -o tests/usb_serial_java/UsbSerial.java && \
		cp tests/java_stubs/UsbSerialBridge.java tests/java_stubs/UsbSerialSmoke.java tests/usb_serial_java/ && \
		$(JAVAC) tests/usb_serial_java/*.java && \
		$(JAVA) -cp tests/usb_serial_java UsbSerialSmoke; \
	fi

# test-mixforge-dsp -- C-target check of stdlib/mixforge/mixer.prn + sampler.prn (MIXFORGE's
# 4-track mixer + MIDI sampler DSP, 2026-09-27). The browser/WASM side of the same two files is
# built and tested in the MIXFORGE repo (scripts/build_dsp_wasm.sh, web/dsp_test.mjs).
test-mixforge-dsp: build
	./parena build stdlib/mixforge/mixer.prn stdlib/mixforge/sampler.prn -o tests/test_mixforge_dsp_gen.c
	$(CC) -std=c99 -D_DEFAULT_SOURCE -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_mixforge_dsp.c \
		runtime/parena_runtime.c -o /tmp/test_mixforge_dsp_bin -lm
	/tmp/test_mixforge_dsp_bin

# test-media-synth -- C-target check of stdlib/media/synth.prn, PARENA's synthesis primitives (oscillators, filters, reverb
# blocks, twang), built on mixforge/mixer.prn + sampler.prn. On wasm/native they play Hamr World's bard songs.
test-media-synth: build
	./parena build stdlib/mixforge/mixer.prn stdlib/mixforge/sampler.prn stdlib/media/synth.prn -o tests/test_media_synth_gen.c
	$(CC) -std=c99 -D_DEFAULT_SOURCE -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_media_synth.c \
		runtime/parena_runtime.c -o /tmp/test_media_synth_bin -lm
	/tmp/test_media_synth_bin

test-emit-llvm: tests/test_emit_llvm.c $(OBJ)
	$(CC) $(CFLAGS) -Werror -o tests/test_emit_llvm tests/test_emit_llvm.c $(OBJ)
	./tests/test_emit_llvm

clean:
	rm -f parena .parena-bootstrap tests/test_lexer_parser tests/test_region tests/test_emit \
		tests/test_emit_ts tests/test_emit_java tests/test_emit_llvm src/*.o tools/ci_status_gen.c

# test-rtp -- real end-to-end verification for stdlib/sip/rtp.prn (kanban priority-queue card
# PBX-001, "narrow scope parena PBX primitives... close to the metal like what does asterisk need").
test-rtp: build
	./parena build stdlib/string.prn stdlib/net/wire.prn stdlib/sip/rtp.prn -o tests/test_rtp_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_rtp.c \
		runtime/parena_runtime.c -o /tmp/test_rtp_bin -lm
	/tmp/test_rtp_bin

# test-ami -- real end-to-end verification for stdlib/pbx/ami.prn (kanban cruise-queue card
# PBX-003, Phase 1 of PBX_ASTERISK_NORTHSTAR.md's own plan). Real, honest boundary: exercises
# the real wire-format parsing/building against real AMI message samples -- a real login round
# trip against a live Asterisk instance is Phase 2, untestable in this sandbox.
test-ami: build
	./parena build stdlib/string.prn stdlib/pbx/ami.prn -o tests/test_ami_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_ami.c \
		runtime/parena_runtime.c -o /tmp/test_ami_bin -lm
	/tmp/test_ami_bin

# test-dns -- real end-to-end verification for stdlib/net/dns.prn (kanban priority-queue card
# 334534, "DNS primitives parena").
test-dns: build
	./parena build stdlib/string.prn stdlib/net/wire.prn stdlib/net/dns.prn -o tests/test_dns_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_dns.c \
		runtime/parena_runtime.c -o /tmp/test_dns_bin -lm
	/tmp/test_dns_bin

# test-ber -- real end-to-end verification for stdlib/ldap/ber.prn (kanban priority-queue card
# 342332432423, "ldap primatives parena").
test-ber: build
	./parena build stdlib/string.prn stdlib/net/wire.prn stdlib/ldap/ber.prn -o tests/test_ber_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_ber.c \
		runtime/parena_runtime.c -o /tmp/test_ber_bin -lm
	/tmp/test_ber_bin

# test-pentest-x509 -- real end-to-end verification for stdlib/pentest/x509.prn (PARENA
# cybersecurity-primitives thread, 2026-09-07): a genuine openssl-generated DER certificate's own
# real version/serialNumber, extracted via the ldap/ber long-form BER extension.
test-pentest-x509: build
	./parena build stdlib/string.prn stdlib/net/wire.prn stdlib/ldap/ber.prn stdlib/pentest/x509.prn \
		-o tests/test_pentest_x509_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_pentest_x509.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_x509_bin -lm
	/tmp/test_pentest_x509_bin

# test-net-rawsocket -- real end-to-end verification for stdlib/net/rawsocket.prn (PARENA
# cybersecurity-primitives thread, 2026-09-07 follow-up: "Raw Socket Protocol Overrides
# (IP_HDRINCL)"). Real, honest, environment-dependent: this sandbox has no real CAP_NET_RAW/root,
# so the real, deterministic PermissionDenied path is what actually runs here.
test-net-rawsocket: build
	./parena build stdlib/string.prn stdlib/net/rawsocket.prn -o tests/test_net_rawsocket_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_net_rawsocket.c \
		runtime/parena_runtime.c -o /tmp/test_net_rawsocket_bin -lm
	/tmp/test_net_rawsocket_bin

# test-pentest-procmaps -- real end-to-end verification for stdlib/pentest/procmaps.prn (PARENA
# cybersecurity-primitives thread, 2026-09-07 follow-up: "Structured Binary System File Parsers
# ... Linux /proc/ maps"). Parses this test binary's OWN real, live /proc/self/maps.
test-pentest-procmaps: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/io.prn stdlib/pentest/procmaps.prn \
		-o tests/test_pentest_procmaps_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_pentest_procmaps.c \
		runtime/parena_runtime.c -o /tmp/test_pentest_procmaps_bin -lm
	/tmp/test_pentest_procmaps_bin

# test-set -- real end-to-end verification for stdlib/set.prn (PARENA data-analysis-primitives
# thread, 2026-09-07 follow-up: "Set Theory and Set Convergence Primitives ... intersections,
# unions, and set differences"). Real IOC-vs-observed-connections intersect/union/difference.
test-set: build
	./parena build stdlib/string.prn stdlib/array.prn stdlib/set.prn -o tests/test_set_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_set.c \
		runtime/parena_runtime.c -o /tmp/test_set_bin -lm
	/tmp/test_set_bin

# test-io-mmap -- real end-to-end verification for stdlib/io/mmap.prn (PARENA
# cybersecurity-primitives thread, 2026-09-07 follow-up: "Raw Disk / Memory-Mapped File
# Primitives (mmap)"). Real, live mmap of an actual file, zero-copy access verified.
test-io-mmap: build
	./parena build stdlib/string.prn stdlib/io/mmap.prn -o tests/test_io_mmap_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_io_mmap.c \
		runtime/parena_runtime.c -o /tmp/test_io_mmap_bin -lm
	/tmp/test_io_mmap_bin

# test-linalg-sparse -- real end-to-end verification for stdlib/linalg.prn's new CSR sparse-
# matrix primitives (PARENA data-analysis-primitives thread, 2026-09-07/08 follow-up: "Sparse
# Matrix Primitives... CSR formats"). Real 4x4 sparse matrix from COO triplets, real matvec.
test-linalg-matmul: build
	./parena build stdlib/array.prn stdlib/linalg.prn -o tests/test_linalg_matmul_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_linalg_matmul.c \
		runtime/parena_runtime.c -o /tmp/test_linalg_matmul_bin -lm
	/tmp/test_linalg_matmul_bin

test-linalg-sparse: build
	./parena build stdlib/array.prn stdlib/linalg.prn -o tests/test_linalg_sparse_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_linalg_sparse.c \
		runtime/parena_runtime.c -o /tmp/test_linalg_sparse_bin -lm
	/tmp/test_linalg_sparse_bin

# Per-package build fragments (parallel-work convention, 2026-10-01): each work package adds its own
# mk/<pkg>.mk with its own test targets instead of editing this file.
-include mk/*.mk

# test-k8s-gitops -- stdlib/k8s/gitops.prn (single Ingress, doc joiner, reconcile decision table).
test-k8s-gitops: build
	./parena build stdlib/string.prn stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn -o tests/test_k8s_gitops_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_k8s_gitops.c \
		runtime/parena_runtime.c -o /tmp/test_k8s_gitops_bin -lm
	/tmp/test_k8s_gitops_bin

# parena-gitops -- pull-based GitOps reconciler (stdlib/k8s/gitops.prn decides; tools/gitops_host.c plumbs).
parena-gitops: build stdlib/k8s/gitops.prn tools/gitops_host.c
	./parena build stdlib/string.prn stdlib/k8s/gitops.prn -o tools/gitops_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -D_POSIX_C_SOURCE=200809L -I runtime -I tools tools/gitops_host.c \
		runtime/parena_runtime.c -o parena-gitops -lm

# parena-k8s-render -- print Deployment+Service(+Ingress) for one app (feeds the GitOps repo).
parena-k8s-render: build stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn tools/k8s_render_host.c
	./parena build stdlib/string.prn stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn -o tools/render_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tools tools/k8s_render_host.c \
		runtime/parena_runtime.c -o parena-k8s-render -lm

# parena-pod-render -- multi-container Pod (+PVC/Service/Ingress) from a spec file (k8s/pod.prn).
parena-pod-render: build stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn stdlib/k8s/pod.prn tools/pod_render_host.c
	./parena build stdlib/string.prn stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn stdlib/k8s/pod.prn -o tools/pod_render_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -D_POSIX_C_SOURCE=200809L -I runtime -I tools tools/pod_render_host.c \
		runtime/parena_runtime.c -o parena-pod-render -lm

# test-k8s-pod -- stdlib/k8s/pod.prn fragments + the rendered core-pod shape (sockets volume, Recreate, no LB).
test-k8s-pod: build
	./parena build stdlib/string.prn stdlib/k8s/k8s.prn stdlib/k8s/gitops.prn stdlib/k8s/pod.prn -o tests/test_k8s_pod_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_k8s_pod.c \
		runtime/parena_runtime.c -o /tmp/test_k8s_pod_bin -lm
	/tmp/test_k8s_pod_bin

# test-aead -- crypto/aead.prn (XChaCha20-Poly1305, vendored Monocypher 4.0.2) incl. a Go x/crypto KAT.
test-aead: build
	./parena build stdlib/bytes.prn stdlib/crypto/aead.prn -o tests/test_aead_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests -DPARENA_WITH_AEAD \
		tests/test_aead.c runtime/parena_runtime.c runtime/aead/monocypher.c \
		-fsanitize=address,undefined -o /tmp/test_aead_bin -lm
	/tmp/test_aead_bin

# test-quic-wire -- net/quic_wire.prn (QUIC v1 varints, long/short header fields, frames). RFC 9000 A.1 + RFC 9001 A.2/A.3 vectors.
test-quic-wire: build
	./parena build stdlib/bytes.prn stdlib/net/quic_wire.prn -o tests/test_quic_wire_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -I runtime -I tests \
		tests/test_quic_wire.c runtime/parena_runtime.c -fsanitize=address,undefined -o /tmp/test_quic_wire_bin -lm
	/tmp/test_quic_wire_bin

# test-h3-wire -- net/h3_wire.prn (HTTP/3 frames + QPACK static-table codec incl. Huffman). Vectors: RFC 7541 + pylsqpack.
test-h3-wire: build
	./parena build stdlib/bytes.prn stdlib/string.prn stdlib/net/h3_wire.prn -o tests/test_h3_wire_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -I runtime -I tests \
		tests/test_h3_wire.c runtime/parena_runtime.c -fsanitize=address,undefined -o /tmp/test_h3_wire_bin -lm
	/tmp/test_h3_wire_bin

# test-u32-ops -- the u32-* word forms (src/emit.c) emit defined C: wrap-around, logical shifts, rotations,
# unsigned compare, the high product word. Under UBSan, so an emitted signed overflow fails the run.
test-u32-ops: build
	./parena build tests/u32/u32_ops.prn -o tests/test_u32_ops_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -I runtime -I tests \n		tests/test_u32_ops.c -fsanitize=undefined -fno-sanitize-recover=undefined -o /tmp/test_u32_ops_bin -lm
	/tmp/test_u32_ops_bin

# test-sha2 -- crypto/sha2.prn (pure-PARENA SHA-256, HMAC-SHA256, HKDF, TLS 1.3 HKDF-Expand-Label) against
# published vectors only: FIPS 180-4 / NIST, RFC 4231, RFC 5869, RFC 8448.
test-sha2: build
	./parena build stdlib/bytes.prn stdlib/string.prn stdlib/crypto/sha2.prn -o tests/test_sha2_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -I runtime -I tests \n		tests/test_sha2.c runtime/parena_runtime.c -fsanitize=address,undefined -fno-sanitize-recover=undefined \n		-o /tmp/test_sha2_bin -lm
	/tmp/test_sha2_bin

# test-h2-wire -- net/h2_wire.prn (HTTP/2 frames + HPACK with the dynamic table). Vectors: RFC 7541 Appendix C
# (C.2-C.5, each sequence on one decoder table, table size checked after every block). Huffman and prefix
# integers come from net/h3_wire, so both modules are in the build.
test-h2-wire: build
	./parena build stdlib/bytes.prn stdlib/string.prn stdlib/net/h3_wire.prn stdlib/net/h2_wire.prn -o tests/test_h2_wire_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -I runtime -I tests \
		tests/test_h2_wire.c runtime/parena_runtime.c -fsanitize=address,undefined -o /tmp/test_h2_wire_bin -lm
	/tmp/test_h2_wire_bin

# test-h2-client -- net/h2_client.prn (HTTP/2 GET over net/stream). First in process: frames fed by hand, every
# rule a server can break, 200000 mutated conversations, under ASan + UBSan. Then over TLS + ALPN against a
# hyper-h2 server (needs MBEDTLS_DIR + MBEDTLS_LIB, see test-quic-crypto, python3 + h2, openssl; skipped otherwise).
H2_CLIENT_PRN = stdlib/string.prn stdlib/bytes.prn stdlib/net/stream.prn stdlib/net/h3_wire.prn stdlib/net/h2_wire.prn stdlib/net/h2_client.prn
test-h2-client: build
	./parena build $(H2_CLIENT_PRN) -o tests/test_h2_client_gen.c
	$(CC) -std=c99 -O1 -Wall -Wextra -D_DEFAULT_SOURCE -DPARENA_NO_GRAPHICS -I runtime -I tests \
		tests/test_h2_client.c runtime/parena_runtime.c -fsanitize=address,undefined -o /tmp/test_h2_client_bin -lm
	/tmp/test_h2_client_bin
	@test -n "$(MBEDTLS_DIR)" -a -n "$(MBEDTLS_LIB)" || { echo "SKIP the TLS half: set MBEDTLS_DIR and MBEDTLS_LIB"; exit 0; }; \
	$(CC) -std=c99 -O1 -Wall -Wextra -D_DEFAULT_SOURCE -DPARENA_NO_GRAPHICS -DPARENA_WITH_TLS -I runtime -I tests \
		-I $(MBEDTLS_DIR)/include tests/test_h2_client.c runtime/parena_runtime.c $(MBEDTLS_LIB) \
		-fsanitize=address,undefined -o /tmp/test_h2_client_tls_bin -lm && \
	tests/h2/run_h2_client_test.sh /tmp/test_h2_client_tls_bin

# test-quic-crypto -- crypto/quic_crypto.prn (RFC 9001 packet protection) over mbedTLS. Needs mbedTLS headers +
# libmbedcrypto: MBEDTLS_DIR=<mbedtls source tree with include/> and MBEDTLS_LIB=<libmbedcrypto.a or libmbed.a>
# (PELLEGRINO pins 3.6.7). Vectors: RFC 9001 A.1 + aioquic-produced packets (tests/quic_crypto_vectors.h).
test-quic-crypto: build
	@test -n "$(MBEDTLS_DIR)" -a -n "$(MBEDTLS_LIB)" || { echo "SKIP: set MBEDTLS_DIR and MBEDTLS_LIB"; exit 0; }
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/crypto/quic_crypto.prn -o tests/test_quic_crypto_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -DPARENA_WITH_QUIC_CRYPTO -I runtime -I tests -I $(MBEDTLS_DIR)/include \
		tests/test_quic_crypto.c runtime/parena_runtime.c $(MBEDTLS_LIB) -fsanitize=address,undefined -o /tmp/test_quic_crypto_bin -lm
	/tmp/test_quic_crypto_bin

# test-quic-client -- net/quic_client.prn (QUIC v1 + HTTP/3 GET, TLS 1.3 in PARENA) end to end against an
# aioquic server, incl. wrong-cert / untrusted-CA rejection, a dropped Initial, loss and reordering.
# Needs MBEDTLS_DIR + MBEDTLS_LIB (see test-quic-crypto), python3 + aioquic, openssl; skips otherwise.
test-quic-client: build
	@test -n "$(MBEDTLS_DIR)" -a -n "$(MBEDTLS_LIB)" || { echo "SKIP: set MBEDTLS_DIR and MBEDTLS_LIB"; exit 0; }
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/net/quic_wire.prn stdlib/net/h3_wire.prn \
		stdlib/crypto/quic_crypto.prn stdlib/net/quic_tls.prn stdlib/net/quic_client.prn -o tests/test_quic_client_gen.c
	$(CC) -std=c99 -Wall -Wextra -DPARENA_NO_GRAPHICS -DPARENA_WITH_QUIC_CRYPTO -DPARENA_WITH_TLS -D_POSIX_C_SOURCE=200809L \
		-I runtime -I tests -I $(MBEDTLS_DIR)/include tests/test_quic_client.c runtime/parena_runtime.c \
		runtime/aead/monocypher.c $(MBEDTLS_LIB) -fsanitize=address,undefined -o /tmp/test_quic_client_bin -lm
	tests/h3/run_quic_client_test.sh /tmp/test_quic_client_bin

# test-lz4-block -- compress/lz4_block.prn (real LZ4 block format). Decodes liblz4-produced vectors,
# and (when python `lz4` is importable: PYTHONPATH=<dir>) has liblz4 decode OUR output too.
test-lz4-block: build
	./parena build stdlib/bytes.prn stdlib/compress/lz4_block.prn -o tests/test_lz4_block_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests -fsanitize=address,undefined \
		tests/test_lz4_block.c runtime/parena_runtime.c -o /tmp/test_lz4_block_bin -lm
	rm -rf /tmp/lz4b_out && mkdir -p /tmp/lz4b_out && LZ4B_OUT=/tmp/lz4b_out /tmp/test_lz4_block_bin
	@if python3 -c "import lz4.block" 2>/dev/null; then python3 tests/lz4_block/verify_ours.py /tmp/lz4b_out; \
	else echo "SKIP: python lz4 not importable -- set PYTHONPATH to run the liblz4-decodes-ours half"; fi

# test-secure-channel -- net/secure_channel.prn: ML-KEM handshake + LZ4 + XChaCha20-Poly1305 frames.
test-secure-channel: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/crypto/aead.prn stdlib/compress/lz4_block.prn \
		stdlib/crypto/mlkem.prn stdlib/net/secure_channel.prn -o tests/test_secure_channel_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests -DPARENA_WITH_MLKEM -DPARENA_WITH_AEAD \
		tests/test_secure_channel.c runtime/parena_runtime.c runtime/mlkem/*.c runtime/aead/monocypher.c \
		-fsanitize=address,undefined -o /tmp/test_secure_channel_bin -lm
	/tmp/test_secure_channel_bin

# test-mlkem -- crypto/mlkem.prn end to end (ML-KEM-768, vendored pq-crystals `standard` ref).
# Run `make test-mlkem-interop` too for the Go crypto/mlkem cross-check.
test-mlkem: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/crypto/mlkem.prn -o tests/test_mlkem_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests -DPARENA_WITH_MLKEM \
		tests/test_mlkem.c runtime/parena_runtime.c runtime/mlkem/*.c \
		-fsanitize=address,undefined -o /tmp/test_mlkem_bin -lm
	/tmp/test_mlkem_bin

test-mlkem-interop:
	cd tests/mlkem_interop && ./run.sh

# test-unicode -- stdlib/unicode.prn (strict UTF-8 codec, properties, simple case mapping, width) over
# the generated Unicode 15.1 tables in stdlib/unicode/ucd.prn (tools/gen_ucd.py), plus the C lexer's
# \u{...}/\xHH string escapes (valid forms decode, malformed forms must fail the build).
test-unicode: build
	./parena build stdlib/string.prn stdlib/bytes.prn stdlib/unicode/ucd.prn stdlib/unicode.prn -o tests/test_unicode_gen.c
	$(CC) -std=c99 -Wall -Wextra -I runtime -I tests tests/test_unicode.c runtime/parena_runtime.c \
		-o /tmp/test_unicode_bin -lm
	/tmp/test_unicode_bin
	@python3 tools/gen_ucd.py | cmp - stdlib/unicode/ucd.prn && echo "ucd.prn matches tools/gen_ucd.py"
	@printf '(module e)\n(export a)\n(defn a [] : String "\\u{e9}\\u{1F600}\\x41")\n' > /tmp/esc_ok.prn
	@./parena build /tmp/esc_ok.prn -o /tmp/esc_ok.c && grep -q 'return "\xc3\xa9\xf0\x9f\x98\x80A"\|return "é😀A"' /tmp/esc_ok.c
	@for t in '"\u{0}"' '"\u{D800}"' '"\u{110000}"' '"\u41"' '"\x4"' '"\x00"'; do \
		printf '(module e)\n(export a)\n(defn a [] : String %s)\n' "$$t" > /tmp/esc_bad.prn; \
		if ./parena build /tmp/esc_bad.prn -o /tmp/esc_bad.c >/dev/null 2>&1; then echo "FAIL: $$t accepted"; exit 1; fi; \
	done; echo "lexer escapes OK"

# test-forgedinface -- real end-to-end verification for stdlib/forgedinface/rig.prn (FORGEDINFACE
# v0: canonical 20-bone rig, FK, 2-influence LBS, masc/fem proportions, GLB/VRM container reader).
# Same convention as test-base4-pattern: every real assertion is PARENA-native (`self-test` in
# rig.prn itself); tests/test_forgedinface.c is only the thinnest C shim, because parena-c has no
# `(defn main ...)` -> C `int main` emission convention.
test-forgedinface: build
	./parena build stdlib/string.prn stdlib/json.prn stdlib/forgedinface/rig.prn -o tests/test_forgedinface_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_forgedinface.c \
		runtime/parena_runtime.c -o /tmp/test_forgedinface_bin -lm
	/tmp/test_forgedinface_bin

# test-forgedlevel -- real end-to-end verification for stdlib/forgedlevel/level.prn (FORGEDLEVEL
# v0: parametric materials, the recursive assembly library, the cinder block, the wall tool and
# plan quantities) plus stdlib/forgedlevel/mods/cottage.prn, the example PARENA mod that
# parameterizes the wall tool. Same convention as test-forgedinface: every real assertion is
# PARENA-native (`self-test` in level.prn, `self-test-mod` in cottage.prn);
# tests/test_forgedlevel.c is only the thinnest C shim.
test-forgedlevel: build
	./parena build stdlib/forgedlevel/level.prn stdlib/forgedlevel/mods/cottage.prn -o tests/test_forgedlevel_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -I runtime -I tests tests/test_forgedlevel.c \
		runtime/parena_runtime.c -o /tmp/test_forgedlevel_bin -lm
	/tmp/test_forgedlevel_bin

# test-js-target -- `parena build x.prn -o x.js`: the TypeScript emitter, unannotated (tests/js_target).
test-js-target: .parena-bootstrap
	bash tests/js_target/js_target_test.sh ./.parena-bootstrap
.PHONY: test-js-target

# test-camera-unify -- BACKLOG SECTION 636 (UNIFY-0/4): the shared REDGARDEN+SHANKPIT camera mods
# (WoW wheel zoom with first-person at full zoom-in, client-side click-to-move decisions, third-person follow options).
# Compiles the five stdlib/camera/*.prn with the real compiler and round-trips them from C. Headless (no SDL).
test-camera-unify: .parena-bootstrap
	./.parena-bootstrap build stdlib/camera/ease.prn stdlib/camera/zoom_cam_mod.prn stdlib/camera/click_move_mod.prn \
		stdlib/camera/camera_follow_mod.prn stdlib/camera/mouse_drag_mod.prn -o tests/test_camera_unify_gen.c
	$(CC) -std=c99 -Wall -Wextra -pedantic -Werror -DPARENA_NO_GRAPHICS -I runtime -I tests \
		-DCAMERA_UNIFY_INCLUDE_GEN='"test_camera_unify_gen.c"' tests/test_camera_unify.c -o /tmp/test_camera_unify_bin -lm
	/tmp/test_camera_unify_bin

# test-worldmap -- the WORLDMAP contract (stdlib/worldmap): wm_rules.prn built by BURROW to C and Go, same vectors through both.
test-worldmap:
	scripts/test_worldmap_parity.sh
