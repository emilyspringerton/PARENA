# PARENA

**"PARENA is a language to make your software more programmable via fluid and composible plugin
APIS."** — founder's own mission statement. The adoption mechanism: bolt a plugin/FFI boundary
onto existing software first, let PARENA code live there, and PARENA eats more of the host from
the outside in, iteratively — not a rewrite. See `NORTHSTAR.md`'s "What this is" for the full
statement.

A new systems language: S-expression syntax, compile-time region-based memory safety (no GC, no
manual free), linear ownership for native resources, multiple compilation targets (C first, then
JVM/TypeScript/WebAssembly). Ships its own editor/plugin API as a first-class part of the design.
Full design: `NORTHSTAR.md`. Full standard-library design: `STDLIB.md`.

**Status (2026-08-20): all 5 VS0 DoD domains are complete** — lexer/parser, region analyzer, C
emitter, memory verification (ASan/UBSan/real Valgrind), and the CLI runner (`parena parse` /
`parena analyze` / `parena build file.prn -o out.c`) all real, all CI-verified. This is a closed
milestone for VS0 *itself* — it does not mean the mod-surface stdlib is finished; that's real,
separate, ongoing work tracked below and in `STDLIB.md`/`EMILY/BACKLOG.md`. The emitter has grown
well past the original spec-grounded minimum since VS0 closed: `defenum`/`defstruct` (real
user-defined tagged unions and structs), generic `Arena @ Region` params/returns, `Bool`/`F64`,
`(Vec T)` (a real, working, arena-allocated dynamic array — `vec/new`/`vec/push!`/`vec/get`/
`vec/len`), `&Type`/`&mut Type` reference parameters/fields/returns plus `deref`, `do`, and `set!`
— each landed by actually compiling real `.prn` files (not synthetic snippets) and their emitted C
with `gcc -Wall -Wextra -pedantic -Werror`, not just trusting `parena build`'s own exit code.

The `stdlib/` directory holds real `.prn` source for the packages below, in the dependency order
given here. Most files parse and region-analyze cleanly; how far each one gets through the C
emitter varies by package — some compile completely end to end (`gfd.prn`, `csv.prn`'s pure-PARENA
portions), others are blocked on real, specific, itemized gaps (see `STDLIB.md`'s own gap-analysis
sections) rather than a blanket "not implemented yet." "Built out in Parena" means *real Parena
source exists*, checked per-file against the current compiler — not a claim that the whole
standard library links and runs.

**Real source exists today** (`stdlib/`) for: `vec`, `map`, `string`, `unicode` (strict UTF-8 codec, Unicode 15.1 properties/simple case mapping/width; `\u{...}` string escapes), `log`, `buffer`, `io`,
`thread`, `sdl2`, `net/tcp`, `net/udp`, `net/http`, `array`, `linalg` (matmul/transpose/dot;
inverse/solve deferred), `stats`, `dataframe` (column/select; read-csv/filter/group-by deferred),
`nn`, `tokenizer` (load; encode/decode deferred), `sort`, `regex/syntax`, `regex/nfa` (signatures
only), `regex/pcre` (a real, working backtracking matcher), `regex/posix`, `regex/glob`, `expr`,
`grep`, `sed`, `awk`, `gfd` (compiles completely, zero warnings), `csv` (the LONGMA port —
`split`/`generate`, pure PARENA except the real file-I/O gap every stdlib package still shares),
`editor/plugin`, `editor/buffer`, `editor/events`, `editor/ui`, `ringo`, `world`,
`mapbuilder/tools`, `pty`, `shell`, `ssh`, `crypto/hash`, `crypto/aes`, `crypto/ed25519`,
`gfd/browser`, `pentest/{scan,pcap,webapp,wireless,crack,exploit}` (5 of 6 compile clean; `pcap`
blocked on a reference-typed parameter), `yoko` (a real, native Metasploit-shaped module/payload
type system — `#target` at the genuine low-level boundary), `firefly` (**compiles completely,
verified with real `gcc -Wall -Wextra -pedantic -Werror`**, not just `parena build`'s own exit
code — the first of the ladybug testing framework's own files to reach this bar), `firefly/ladybug`
(renamed from `firefly/gomega` — see the Testing section below; still blocked on the pre-existing
no-module-linking gap when compiled standalone), `firefly/gomega` (kept as a back-compat alias,
same blocker), `scarab` (still blocked on its own multi-field `defenum` payload gap). Every other
package in the tables below is designed in `STDLIB.md` but has no `.prn`
file yet (`otp/*`, `media/*`, `sql/*`, `mapbuilder/layout`, `mapbuilder/template`, `container/*` —
LXC/cgroups/Docker, designed for the Moltbook/OpenClaw hardening + Emily OS threads, blocked on the
shared file-I/O gap before real `.prn` source is worth writing).

### FORGEDINFACE — character rig core (`stdlib/forgedinface/`)

The avatar/character builder for the online game, starting where a builder actually has to start:
bones. Real today — a canonical 20-bone flat skeleton (a parent's index is always lower than its
children's), forward kinematics from bind translation + unit quaternion + per-bone scale,
2-influence linear blend skinning, morph targets (blend shapes) applied inside the skinning pass,
masculine/feminine proportions as scalars over one shared topology, a GLB/VRM container reader, a
glTF/VRM humanoid bone remap, the JSON chunk as real text and then as a PARSED document
(`glb/count-at` reports node/skin/mesh/accessor counts over the real `stdlib/json.prn` parser),
and a software renderer (pinhole projection + edge-function rasterisation with a z-buffer, writing
an arena pixel buffer — software because a window cannot be verified on a headless box, and a
presenter is a thin layer over the buffer rather than a second renderer). Quaternions rather than
Euler angles because `math` has no `sin`. `make test-forgedinface` compiles it with `gcc -Werror`
and passes four PARENA-native checks (`rig=1 glb_json=1 render=1 projection=1`) whose numbers are
hand-derived — a 4x4 right triangle covers exactly 10 pixels, a farther triangle is rejected by the
depth test, and one unit off-axis at focal length f is exactly one pixel off-centre. Not yet: GLB
body decode (accessors/bufferViews/skins), lighting, textures, clothing, export — see
`stdlib/forgedinface/NORTHSTAR.md`.

### FORGEDLEVEL — parametric, recursive level builder (`stdlib/forgedlevel/`)

The map/level builder that sits next to FORGEDINFACE, built the way the founder described it: a
material, then a cinder block, then a wall tool that lays blocks, then a plan of walls, then a
PARENA mod that parameterizes the whole thing. Real today — parametric materials (density, bevel,
weathering) feeding a recursive assembly library (one flat cell buffer with `offset`/`span` per
assembly, i.e. what nested vectors compile to, minus the allocation), a 4x2x2-cell cinder block
with real cores, a wall tool with mortar joints and running bond, and plan quantities (blocks,
half blocks, primitive cells, volume, mass) computed from stored ids rather than from geometry.
Recursion is by id and ids only point backwards, so a nested cycle cannot be expressed. A real
mod, `mods/cottage.prn`, sets the wall parameters from its own file. `make test-forgedlevel`
compiles both through `parena build` under `gcc -Werror` and runs hand-derived assertions
(9 blocks per 4 m course, 320 mm slack, 27+2 blocks, 336000 cm3 = 806.4 kg in concrete). Also real:
floor-plan painting (a 2D grid with Bresenham runs, rectangles, and `enclosed-area` — a fixpoint
flood from the border that answers "did my walls actually close"), and face-culled mesh emission
(one quad per exposed face, 8 floats per vertex, centred, indexed) — one cell is 6 quads, two
cells sharing a face are 10, the real cinder block is 40. Painted cells then EXTRUDE: each cell is
one block footprint repeated once per course, with courses derived from the same pitch rule the
wall tool uses, so the height slider and the masonry agree by construction (800 mm at 200 mm
courses + 10 mm joints is 3 courses, 36 blocks, 432000 cm3, 1036.8 kg of concrete).
`make test-forgedlevel` passes `level=1 plan2d=1 line=1 mesh=1 cull=1 extrude=1 mod=1`. Not yet:
floor slabs, lintels, adjacency/joinery, the bevel pass, mechanical FK/IK, RL actuators, SDF/3D
print, serialization, host — see `stdlib/forgedlevel/NORTHSTAR.md`.

## The Hoard: your WoW gear manager, on this PC

One page that shows every character's equipped gear, bags, bank and mail, plus mail in flight between your
characters. Search for an item to see who has it, or for a character to see what they carry. It runs on this
machine, needs no login and no public hosting, and only you can reach it (it listens on 127.0.0.1 only).

**Start it** from Git Bash, in the PARENA checkout (`D:/WORKSPACE/MONOREPO/PARENA`):

```bash
bash scripts/hoard.sh
```

**Then open:** http://127.0.0.1:8765/ (http://localhost:8765/ works too). Leave the window running; `Ctrl+C` stops it.

**CSV instead of the page:**

```bash
bash scripts/hoard.sh -csv D:/WORKSPACE/data/collection/hoard.csv
```

The CSV columns are `character, realm, account, location, slot, item_id, name, count`. While the server runs, the
same CSV is also at http://127.0.0.1:8765/api/hoard.csv (the page's **Download CSV** button).

**Settings.** `scripts/hoard.sh` reads `../scripts/collection-env.sh` itself, so on this PC there is nothing to set.
Elsewhere, set these env vars:

| var | what |
|---|---|
| `WOW_WTF_DIR` | the client's `WTF` folder (required, no default) |
| `HOARD_PORT` | port, default `8765` |
| `LUA51` | a Lua 5.1 interpreter (MSYS2 `mingw-w64-ucrt-x86_64-lua51`) |
| `COLLECTION_TMP` | where the server is built (outside the repo) |

It needs `gcc` (MSYS2 UCRT64) and the bootstrap compiler `.parena-bootstrap`, the same toolchain as the rest of
PARENA.

**Getting characters onto it:** install the addons, then log each character in once and `/reload` (open the bank
and a mailbox once too). WoW saves only on `/reload` or logout, and the page follows within a few seconds. The full
steps are in [`docs/HOARD.md`](docs/HOARD.md).

## Standard library — full planned API surface

Every package below is designed in `STDLIB.md` with real function signatures (region-typed,
matching NORTHSTAR's own `(var : Type @ Region)` form). This table is the index; `STDLIB.md` is
the source of truth for signatures, grounding, and honestly-stated limitations.

### Built-in (no `import` needed)

| Package | Purpose |
|---|---|
| `core` | `Option`/`Result`, `Arena`/`with-arena` — already core language forms |
| `sdl2` | Windowing/input/audio-device/clipboard, FFI-bound to real SDL2, same function names. Long-term goal is a *native* PARENA reimplementation (not FFI) — explicitly deferred, not started |

### Foundation

| Package | Purpose |
|---|---|
| `vec` | Growable array — `new`/`push!`/`get`/`len`. **Real, working, `parena build`-verified today** — a real arena-allocated runtime `Vec` struct, not just a design |
| `map` | Open-addressing hash table — `new`/`get`/`set!`/`contains` |
| `fp` | Ramda-equivalent FP toolkit — `map`/`filter`/`reduce`/`compose`/`pipe`/`prop`/`pluck`/predicate combinators. Real auto-currying explicitly deferred (needs a real closure representation VS0 doesn't have yet) |
| `string` | `parse-i32`/`length`/`concat`/`split` |
| `log` | `info`/`warn`/`error` |
| `buffer` | `set-data`/`get-data` on an arena-backed buffer |
| `io` | `open`/`close`/`read-string`/`write-string`/`read-line`/`read-floats` |
| `thread` | OS-thread FFI — `spawn`/`join`/`channel`/`send`/`recv`/`mutex`/`lock` |

### Numeric (numpy/scipy/pandas-equivalent, gpt2-alpine-c-port-grounded)

| Package | Purpose |
|---|---|
| `array` | Region-typed N-dimensional `NDArray` — the numpy equivalent |
| `linalg` | `matmul`/`transpose`/`dot`/`inverse`/`solve` (FFI to real BLAS/LAPACK, not native) |
| `stats` | `mean`/`std`/`sum`/`min`/`max` |
| `dataframe` | Heterogeneous labeled tabular data — `read-csv`/`column`/`select`/`filter`/`group-by` |
| `nn` | `layernorm`/`gelu`/`softmax` — the 3 primitives `gpt2-alpine-c` actually calls |
| `tokenizer` | Real BPE — `load`/`encode`/`decode`, matches `gpt2-alpine-c`'s own 3-function shape |
| `sort` | Generic `sort-by`/`top-k` |

### Pattern matching & text tools

| Package | Purpose |
|---|---|
| `regex/syntax` | Shared pattern-AST parser every engine below compiles |
| `regex/nfa` | Thompson/Pike's-VM, guaranteed-linear-time, no backrefs/lookaround (RE2/Go-style) |
| `regex/pcre` | Full backtracking: named captures, backrefs, lookaround, possessive quantifiers |
| `regex/posix` | BRE/ERE, leftmost-longest matching |
| `regex/glob` | Shell-style `*`/`?`/`[...]`/`{a,b}` |
| `expr` | Tiny arithmetic/string/comparison evaluator (awk's own coercion rules) |
| `grep` | `lines-matching`, engine-selectable (`Nfa`/`Pcre`/`Posix`) |
| `sed` | `substitute` (`s/pattern/replacement/`) over a stream |
| `awk` | Field/record pattern-action programs (`AwkProgram`/`AwkRule`) |

### Networking & media

| Package | Purpose |
|---|---|
| `net/tcp` | `listen`/`accept`/`connect`/`read`/`write` |
| `net/udp` | `bind`/`send-to`/`recv-from` |
| `net/http` | `get`/`post`/`serve` |
| `netkit/nk_smb` + `nk_smb_files` + `nk_md` | **Windows file sharing (SMB) for SHANKPIT Netkit, read only, all PARENA (wasm32).**<br>**Without a password:** a probe reports the computer name, workgroup or domain, Windows release and build, SMB dialect, signing, cipher and clock (`scripts/netkit_smb_probe.sh <host>`).<br>**With an account:** it signs in with NTLMv2 + MIC (SPNEGO, mechListMIC; MD4/MD5/HMAC in `nk_md.prn`), signs every request (SMB 2.1, HMAC-SHA256) and checks the server's signatures. It then lists shares (DCE/RPC srvsvc), lists folders and previews text files (`NETKIT_SMB_PASSWORD=… scripts/netkit_smb_browse.sh <host> --user U shares \| ls <share> [path] \| cat <share> <path>`). The tablet's **Files** button runs the same code.<br>**Tested:** `tests/netkit/{smb,smb_files,md}_spec.prn` (59 + 49 + 23 specs). They cover RFC and MS-NLMP vectors and replays of signed sessions recorded from real Samba 4.19 and impacket. Live-Samba legs run in `scripts/test_netkit.sh`.<br>**Limits:** **not yet run against a real Windows PC**. SMB 3.x signing (AES-CMAC + KDF) is not in PARENA yet, so the browse session uses 2.1. It never writes. |
| `netkit/nk_edit` + `nk_kit` | **A text editor in SHANKPIT Netkit that saves to a USB drive plugged into the tablet, and a VNC kit for a Windows PC with no screen.** All PARENA (wasm32): the document, cursor, Shift-selection, undo (typing grouped by word), goal column for Up/Down, auto-indent, find, UTF-8-safe moves and the file's own line ends (a `.bat` stays CRLF, a BOM is kept) are `nk_edit.prn`, modelled on `stdlib/editor/buffer.prn`'s API over linear memory (1 MB documents). `nk_kit.prn` checks the VNC password against what VNC and `setup.bat` can carry and writes `setup.conf` and `NETKIT.TXT` (the blind steps and the one Win+R line that finds the drive and runs `setup.bat` as administrator). The page (`host/nk_host_drive.prn`, the **USB** tab) draws only the visible lines and reaches the drive through Android's folder picker (`DriveStore.java` in SHANKPIT).<br>**Tested:** `tests/netkit/edit_spec.prn` (43 specs) and a one-off headless-Chromium run of the whole screen against an in-memory drive (34 checks). The APK builds and passes lint.<br>**Limits:** **not yet run on a real tablet with a real USB stick**, and the kit has not been run on the PC yet. Monospace layout only (wide CJK/emoji characters misplace taps). |
| `media/audio` | `open-device`/`load`/`play`/`mix` — the real MIXFORGE crossfade primitive |
| `media/codec` | `decode`/`encode`, FFI-bound to a real codec library (libavcodec-class) |
| `media/stream` | `connect-destination`/`publish` — native multi-destination fan-out (dual-streaming, avoids third-party relay overhead/credential exposure) |

### Concurrency ergonomics (Erlang/OTP-inspired, not a BEAM port)

| Package | Purpose |
|---|---|
| `otp/gen-server` | Callback-module servers (`init`/`handle-call`/`handle-cast`) on real `thread`s |
| `otp/supervisor` | Restart policies (`OneForOne`/`OneForAll`/`RestForOne`) over child gen-servers |
| `otp/ets` | Thread-safe in-memory keyed table |
| `otp/scheduler` | Cooperative work-stealing task pool on real OS threads — real BEAM-style preemption is a much bigger, explicitly deferred undertaking |

### SQL — building blocks, real implementation deferred

| Package | Purpose |
|---|---|
| `sql/ast` | Parsed `Select`/`Insert`/`Update`/`Delete` representation |
| `sql/planner` | `SqlStmt` → `QueryPlan` — real query planning genuinely deferred |
| `sql/driver` | Backend-agnostic `Connection`/`execute`, real wire-protocol work per backend |

### Plotting

| Package | Purpose |
|---|---|
| `ringo` | The matplotlib equivalent — `figure`/`plot`/`scatter`/`bar`/`hist`/`show`/`save`, plots `array`'s `NDArray` onto an `sdl2` window. Named by the founder: "apparently parena is a beetle" -> "RINGO" |

### Testing

| Package | Purpose |
|---|---|
| `firefly` | The base testing library — Go `testing.T`-shaped (`errorf`/`fatalf`/`skip`/`run-tests`). Beetle-named: fireflies are real beetles (Lampyridae) |
| `firefly/ladybug` | The matcher-chain library — `expect(x).to(equal(y))`, real Gomega shape. Renamed from `firefly/gomega` (that broke the beetle-naming convention — Gomega is Go's own library name, not a beetle; ladybugs are real beetles, and a direct "finds bugs" pun) |
| `firefly/gomega` | Kept as a back-compat alias of `firefly/ladybug` — exported API unchanged, delegates straight through |
| `scarab` | BDD + test runner, the real Ginkgo shape — `describe`/`context`/`it`/`before-each`/`after-each`/`run-suite`. Beetle-named for the real scarab cycle/renewal association |
| `scarab/wasm` + `firefly/ladybug_wasm` | The same runner and matchers for the **wasm32 target** (PARENA's LLVM emitter): a spec compiles *into* the module it tests and calls its functions directly. `sc-describe!`/`sc-context!`/`sc-it!`/`sc-end!`/`sc-finish!`; `lb-equal`, `lb-be-true`, `lb-be->`, `lb-str-equal`, `lb-have-prefix`, `lb-bytes-equal`, `lb-hex-equal`, `lb-text-equal`, …; hex fixtures (`sc-hex!`) and input files from the host. Run: `scripts/scarab_wasm.sh <spec.prn> --modules <list> [--file <f>]` (host: `stdlib/scarab/host.prn`, PARENA → TS under node 24+). Working: the Netkit names, scanner and maker-table generator suites (`tests/netkit/*_spec.prn`) replaced their Python tests, as did the VNC viewer (an independent Hextile encoder in the spec), the SSH terminal (vs pyte's frozen screens), the garage, DES, SHA-256, ChaCha20, Poly1305, X25519, SHA-512 and Ed25519 suites (against literal RFC vectors and frozen answers from independent libraries in `tests/netkit/vectors/`), and `tests/scarab/run_self_test.sh` checks the framework's own failure reports byte for byte. No function values on this target, so a "before each" is a helper the spec calls. |

This whole framework is also published as its own standalone repo,
[`github.com/emilyspringerton/ladybug`](https://github.com/emilyspringerton/ladybug) — EINHORN_INDUSTRIAL's
official BDD framework, the same way Ginkgo/Gomega are their own repos rather than bundled into Go
itself. That repo's own CI verifies domains 1+2 (parse/region-analyze) on all four files today;
`STDLIB.md`'s own gap list names exactly what's still blocking a full `parena build` there.

`stdlib/tests/` holds real `.prn` test files written *using* `firefly`, dogfooding it against the
stdlib itself — `vec_test.prn`, `map_test.prn`, `world_test.prn` so far.

### World/map building

| Package | Purpose |
|---|---|
| `world` | Terrain/block placement data model, grounded in SHANKPIT's `TerrainHeightfield` and GoblinFoxDragon's `WorldBlock`/heightmap |
| `mapbuilder/tools` | Click/drag/select/undo affordances, direct generalization of PITVIPER's own real mouse-drag-selection code |
| `mapbuilder/layout` | Constraint-based auto-layout (Android ConstraintLayout / iOS Auto Layout model) — for PC + mobile interface design |
| `mapbuilder/template` | Named prefab/scene instantiation, grounded in GoblinFoxDragon's real per-scene procedural generators |

### Shell/remote/crypto — the concrete dogfooding path into PITVIPER

| Package | Purpose |
|---|---|
| `pty` | Spawn a subprocess on a pseudo-console, generalized from PITVIPER's own ConPTY/openpty code |
| `shell` | The actual shell-resolution policy — direct port of PITVIPER's `isWslStub`/`findGitBash` fix |
| `ssh` | `connect`/`exec`/`open-pty`, FFI-bound to libssh2 |
| `crypto/hash` `crypto/aes` `crypto/ed25519` | Design only — `crypto/ed25519.prn` exists but is a non-working stub (no libsodium linked) |
| `crypto/mldsa` | **Real, working, verified** (`make test-mldsa`) — post-quantum ML-DSA-44/FIPS 204 keygen/sign/verify, FFI-bound to a vendored, independently-verified copy of the official pq-crystals/dilithium reference (opt-in via `PARENA_WITH_MLDSA`). PARENA's first actually-working crypto binding. No live SSH-auth consumer yet — see `stdlib/crypto/mldsa.prn`'s own header comment |

### Editor/plugin API — shell resolved: a PARENA-authored, SDL2-based vim-like editor, hosted by PITVIPER

| Package | Purpose |
|---|---|
| `editor/plugin` | Lifecycle, config, command-palette registration |
| `editor/buffer` | Read/insert/delete/select text ranges |
| `editor/events` | Subscribe to `OnSave`/`OnChange`/`OnKeybind`/`OnDragDrop`/`OnPaste` |
| `editor/ui` | Gutter markers, diagnostics, status bar, popups — renders via `sdl2` |

NORTHSTAR's own "editor shell: Electron/Tauri/GTK/SDL2+ImGui/ncurses+Tree-sitter, undecided"
question is resolved: a modal, Vim-like editor built on `sdl2`, following the same
plugin-boundary-first adoption mechanic named above — `PITVIPER` (Go+SDL2, already real, already
ships ConPTY + mouse-drag-selection + clipboard) hosts it short-term and grows a real plugin API;
the PARENA rewrite happens incrementally once VS0 can compile something this size. Concrete next
step, not yet started: PITVIPER's own Go-side plugin API.

### Mod-surface binding

| Package | Purpose |
|---|---|
| `gfd` | World-object/solidity/skate-surface/faction/METALVERSE-panel bindings for GoblinFoxDragon's `apps2/battlegrounds_gui`, matching the real, already-shipped EduScript builtin table |
| `gfd/browser` | A real, modern web browser panel — FFI-bound to a real embeddable engine (CEF-class), not a native HTML/CSS/JS implementation. Real, unresolved security note: which URLs it can load is GFD-side policy, not answered here |

### Native CLI tooling — `parena ci-status`, a real, narrow dogfooding milestone

The `parena` binary ships a real subcommand, `parena ci-status`, that polls a commit's own
GitHub Actions check-run status directly (`stdlib/ci/status.prn`, module `ci/status`, exported
`check`). Real, honest scope: it replaces the specific ad-hoc `python3`-plus-`curl` one-liners
this session's own workflow had been reaching for repeatedly to check build status — not a
general "phase out Python" initiative, just this one recurring, narrow job (founder, 2026-08-21:
"you are always checking that shit in python" → "build a small parena tool" → "instead of using
python" → "use native parena"). Real, distinct exit codes, matching a normal CLI tool's own
branchable convention: `0` = every check-run completed and green, `1` = at least one still
pending, `2` = completed with at least one real failure, `3` = no check-runs found or the
request itself failed. Same honest `#target` FFI convention every other host-interop file in
this stdlib already uses (`io.prn`/`net/tcp.prn`/`pty.prn`) — the stdlib has no JSON parser or
TLS client of its own yet, so the one `#target` function shells out to the already-installed
`curl` via `popen` and does crude, substring-based extraction of this one specific GitHub API
response shape. Not a general HTTP/JSON library.

The build that produces it is a real, deliberate two-stage bootstrap (`Makefile`): stage 1
(`.parena-bootstrap`, an ordinary build with `ci-status` compiled out) exists only to compile
`stdlib/ci/status.prn` itself down to C (`tools/ci_status_gen.c`) — using PARENA to build part of
its own tooling. Stage 2 recompiles the real, shipped `parena` binary with that generated C
linked back in alongside its host implementation (`tools/ci_status_host.c`). `make build`'s own
target is still just `parena`; callers never need to know it's two stages underneath. A real,
small-scale, working instance of PARENA dogfooding itself — not the full self-hosting compiler
NORTHSTAR's own longer-term plan describes, but a genuine, verified, checked-in first step in
that direction.

## Self-hosting dogfooding: turbogrep/turbosed/turboawk

Three real CLI tools, each PARENA-compiled `stdlib/regex/pcre.prn` + `stdlib/{grep,sed,awk}.prn`
concatenated with a thin C host wrapper (`tools/turbo{grep,sed}_host.c`) — genuine dogfooding,
not synthetic test files:

- **turbogrep** — real, working, and actually **installed**: `~/.local/bin/grep` resolves to
  `turbogrep-router.sh`, an AST-based capability check that routes a pattern here if PARENA's own
  regex engine can handle it, falling back to real `grep` otherwise (currently ~8x slower than
  system grep, down from an initial ~430x — see `docs/TURBOGREP_VERIFICATION_REPORT.md`). Every
  invocation logs to `var/grep-invocations.ndjson` to guide its own next work.
- **turbosed** — real and working (`docs/TURBOSED_VERIFICATION_REPORT.md`, verified against real
  GNU sed output across 68 real `.prn` files), deliberately **not** routed into `~/.local/bin/sed`
  — sed mutates real pipelines, a higher bar than grep's read-only matching.
- **turboawk** — `stdlib/expr.prn`'s arithmetic/string/variable-binding evaluator and
  `stdlib/awk.prn`'s read-split-match-evaluate pipeline both compile and pass real end-to-end
  tests (`make test-awk`, 10/10). No CLI binary yet — `expr.prn`'s expression language has no
  `print`/output primitive, so a real, honest `turboawk` command needs that designed first; not
  faked by shipping a tool with nothing to print.

## REDGARDEN mods: PARENA driving another repo's live gameplay

`stdlib/redgarden/` compiles real PARENA mods straight into REDGARDEN's own C binaries (pure
C-to-C linking, no cgo layer) — "the mod is the trigger, host C does the real work": Bloodflower
(day/night lunar event), Tree passive (auto-attack + self-heal), build templates (shop auto-buy),
item curriculum (NORTHSTAR §26.3.2's stat-blending generation primitive), and Duck's Smoke Bomb
(a real AoE target-denial ability). Same pattern already proven in EmilyOS (`fsaclmod`,
GRANT_FS/REVOKE_FS) and PITVIPER (`scrollmod`, mod-surface v0) — real, live, shipped features in
other repos' own production code, not a demo.

## Adopting PARENA in your own repo: where does your `.prn` file live?

Real, direct answer to kanban priority-queue cards `PX-001`/`PX-BZ-001`: *"we need to add support
to commit the .prn file right in the same directory as the generated output... currently the
idiom is to add your mod to the stdlib... not sure how that would work with bazel and other build
tools."* Real, checked-not-assumed finding: **this already works today, no compiler change
needed** — `parena build <file>.prn -o <out>` (and `burrow build`, its Go-target counterpart)
accepts a `.prn` file at any path; nothing enforces that source live inside this repo's own
`stdlib/`. Contributing to `stdlib/` is a real, useful convention (shared code, reviewed once,
usable by every consumer) — it was never the only supported option.

**Two real, live examples already exist in this monorepo, both pre-dating any dedicated
tooling**: `DUNG/parena/entry.prn` (co-located with its own generated
`internal/burrowgen/entry_gen.go`, regenerated via a `//go:generate` directive, checked into a
plain `go_library` Bazel rule) and `ladybug/BUILD.bazel` (a hand-written genrule invoking
`@parena//src:parena` directly against a co-located `.prn` file).

**New, real, reusable Bazel macro** (`bazel/parena_compile.bzl`, `parena_compile_c`) closes the
one genuine friction point those two examples still had: every adopting repo previously had to
hand-write its own genrule. A consuming repo's own `BUILD.bazel` now needs only:

```python
load("@parena//bazel:parena_compile.bzl", "parena_compile_c")

parena_compile_c(
    name = "my_mod_gen",
    prn = "my_mod.prn",
    out = "my_mod_gen.c",
    deps = [],  # extra .prn files needed in the same build invocation, e.g. a stdlib module
)
```

Real, live-verified, not just written: built via a real `bazel build` in this repo's own
`bazel/testdata/` (both single-file and multi-file `deps` cases), producing correct, real C
output. Real, deliberate v0 scope: the C target only — an analogous macro for BURROW's own Go/TS/
Java targets would live in the BURROW repo (a different Bazel module), real, separate, honest,
not-yet-built follow-up. For non-Bazel build tools (Make, plain shell scripts), the exact same
co-location already works trivially — it's just a file path argument, no macro needed at all
(this repo's own `Makefile` already does this for every `test-*` target, e.g. `test-wire`/
`test-sip-message`).

## `parena new` — a real, "batteries included" scaffolding command

Real, direct answer to kanban priority-queue card `PXCL-9311`: *"make parena cli tool do the same
thing burrow new does but for C instead of for go"* — the direct C-target sibling of BURROW's own
already-shipped `burrow new`. `parena new <name>` generates a real, immediately-runnable starter:
`<name>.prn` (a minimal PARENA decision-logic module), `main.c` (a real C host including the
compiled output directly and calling into it), and a local copy of `runtime/parena_runtime.h`/
`.c` (so the new project doesn't need this repo's own source tree at a known relative path) —
then actually compiles AND RUNS the result via a real `gcc`/`cc` invocation before returning
success, so a broken scaffold is a real, honest failure in this command, never silently handed to
the user. Built headless (`main.c` defines `PARENA_NO_GRAPHICS` before including the runtime
header, this same repo's own real SDL2 opt-out), matching `burrow new`'s own "don't force a
heavier dependency on a trivial scaffold" judgment. Real, honest v0 assumption: run it from this
repo's own root (the runtime files are looked up relative to the current working directory, not
argv[0]) — a real, more portable fix is separate, later work. Live-verified via
`tests/integration/run_new_check.sh` (`make test-new`): a real scaffold builds, runs, prints the
correct output, and a second `parena new` on the same name correctly refuses to overwrite it.

## V16 — a JavaScript engine written in PARENA, running as WebAssembly (spike, 2026-10-15)

`stdlib/v16/engine.prn` is a small but real JavaScript execution engine (closures, arrow functions,
try/catch, for-of, switch, arrays/objects, `console.log`, `JSON.stringify`, `Math`, array/string
methods) written entirely in PARENA — no malloc, no GC: every token, bytecode word, value, string,
closure and the output buffer is bump-allocated from one `Arena`, and a per-run byte budget turns a
runaway script into a `RangeError`. It compiles PARENA → C → WebAssembly:

```bash
pip install ziglang wasmtime           # any wasm32 C compiler works; these two are the default
make test-v16-engine                   # corpus natively, -Wall -Wextra -pedantic -Werror
make v16-wasm                          # build/v16.wasm  (~130 KB, zero imports, 5 exports)
make test-v16-wasm                     # same corpus through wasmtime
```

**Honest status:** a spike, not a conformant engine — no `this`/prototypes/classes, `finally`,
generators, async, regex, template literals, destructuring, `JSON.parse`, `Date`/`Math.random`,
Unicode semantics or GC; not run against test262; the browser loader
(`examples/v16_wasm/index.html`) is untested in a real browser. Full account, limits and the
road ahead: `docs/V16_NORTHSTAR.md`; API and build details: `STDLIB.md` "v16/engine".

## BRAWLPIT in the browser — a whole game as WebAssembly, and the page's JS generated from PARENA (2026-10-16)

`stdlib/brawlpit/bp_*.prn` is BRAWLPIT, the platform fighter, ported to PARENA and compiled to one
wasm32 module: eleven fighters, shields, smashes, blast zones, projectiles, the
CPU fighters, the menus, and a software renderer into a 960x540 RGBA framebuffer. **No malloc**: every
record is a fixed-address array in linear memory, the module imports nothing and its 8 MB memory cannot
grow (the build fails if an allocator symbol, an undefined symbol, a `memory.grow`, or any import appears).
The browser page needs JavaScript only for what a browser alone can do (instantiate the wasm, blit the
framebuffer, forward keys / gamepad / pointer, turn the equipped hat into pixels), and that host code, `bp_host.prn`, is
PARENA compiled to **TypeScript** by `emit_ts` and type-stripped to JS -- nothing hand-written.

```bash
scripts/build_brawlpit_web.sh out/          # out/brawlpit.wasm + out/bp-host.js (+ the .ts)
make test-brawlpit                          # build + every test below (needs node, gcc, the LLVM toolchain, ../BRAWLPIT)
```

* **parity** -- the physics is a line-for-line port of `BRAWLPIT/packages/common/physics.h` + `local_game.h` on the
  new **F32** wasm backend. `tests/brawlpit_parity_test.mjs` runs the real C engine and the wasm engine over 74
  scripted scenarios (all 10 characters, 3 stages, 1v1 / 3-way / 4-player / two humans / sandbox, chasers, special
  spam, restarts) and requires every player word and projectile equal after every one of 174,600 ticks, comparing
  floats as raw bits; a coverage check fails the run unless KOs, high-percent launches, shield breaks, parries,
  every character's special and both Duck projectiles were reached.
* **fighters** -- ten fighters share the duck move set and differ only in stats (the original per-character specials
  stay behind a flag for the parity tests). **LAMPWING** (fighter 10) is the first with a move set and an animation
  set of its own: LANTERN DROP (a mine), SILK TETHER (reels the opponent in), MOTH GLIDE, CANDLE BLINK (a backward
  teleport), a jab-jab-launcher WING STRING, and a moth drawn from code in 13 poses instead of the duck atlas.
  `bp_data.prn`'s move table says which slots differ; `tests/brawlpit_fighters_test.mjs` (33 checks) drives LAMPWING
  and a duck fighter side by side and fails unless every one of those slots really behaves differently. Fighters 0-9
  are untouched: the parity run is still bit-identical. Original design; nothing copied from any fighting game.
* **engine / host** -- 88 + 61 assertions: module hygiene (0 imports, no allocator export, fixed memory), menus and
  match flow by key events only, 2P / free-for-all / practice rules, hats and portraits drawn by the wasm,
  determinism, the CPU brain; and the generated `bp-host.js` driving the real wasm under a DOM stub.
  `WOTAN/scripts/brawlpit-browser-test.mjs` does the same in headless Chromium (26 checks).
* **hats** -- the player's equipped Hat Store hat is **worn by default**: when the page calls `bp_hat_set(0, 1)` the
  engine makes it player 1's hat (on the select screen, or mid-match if it lands late); only a hand-picked NO HAT /
  colour hat overrides it, and the CPU and player 2 never wear it. A pixel hat is a PNG (`image_url`); a curated
  catalogue hat has none and IDUNA stores its art as an HTML-entity string (`&#127914;`), which `bp_host.prn`
  decodes (numeric references, in PARENA -> TypeScript, no `innerHTML`), draws as a glyph, and fits onto the head.
  Honest limit: the glyph path was exercised here with a text symbol -- this build machine has no emoji font.
* **compiler work this needed** (the "if PARENA can't express it, that is the first task" rule): the LLVM backend
  gained `F32`, float memory ops, `f32/f64/i32` conversions (saturating, never trapping), `sqrt/fabs/floor`
  intrinsics, typed `let` binders and `cond/case/dotimes/inc!/...` sugar; the TypeScript backend gained statements,
  locals, `loop/recur`, module state (`def`, `start`), `Any` and a typed JS bridge (`js/get`, `js/call`, `js/new`,
  `callback` ...). Existing TS output (MISHRI, DEADWEIGHT rules) is byte-identical.

**Honest status:** verified in Node and headless Chromium only -- not on Firefox/Safari, not on a phone (there are no
touch controls), and the keyboard / gamepad paths were driven synthetically, no physical controller was attached.
No audio. Online play is not built (the page is local: vs CPU, two players on one keyboard / pads, free-for-all,
practice). The CPU brain levels EASY/NORMAL/HARD are new web code, not part of the parity-tested simulation
(CLASSIC is the C engine's own bot). Consumer: `WOTAN/BRAWLPIT/`. Details: `STDLIB.md` "brawlpit".

## BEDROCK RACERS in the browser — a rocket-car ball game as WebAssembly (2026-10-18)

`stdlib/bedrockracers/web/br_*.prn` is Bedrock Racers, a Rocket League-style Quidditch game: four teams of three rocket cars in one
stadium (a rounded box whose floor, walls and ceiling you can all drive on), one ball and four upside-down corner goals. Every car has
a **magnet**: hold it to carry the ball, let go to throw it, hold it at a team-mate to pass, bump a carrier to steal; be in on two of
your team's goals in a row and you are **ON FIRE** (a full tank, faster throws, more reach, a stadium lit in flame). It is one wasm32
module (~215 KB, **no malloc, zero imports, a fixed 8 MB**) with the physics, the rules, bots at three skill levels, a z-buffered
perspective software renderer into a 640x360 framebuffer, the HUD and the screens. The page host, `br_host.prn`, is PARENA compiled
to **TypeScript** and type-stripped to `br-host.js` -- no hand-written JavaScript.

```bash
scripts/build_bedrockracers_web.sh out/      # out/index.html + bedrockracers.wasm + br-host.js (+ the .ts): serve it statically
make test-bedrockracers                      # build + every test below + the soak line (the browser test needs Playwright configured)
```

* **drawing only reads the sim** -- `tests/br_engine_test.mjs` runs one match drawn every tick and one never drawn for 700 ticks and
  requires every car and ball byte to be identical; the bots' soak line (`tests/br_soak_baseline.txt`, 24 bot-minutes) must stay
  byte-identical across any render-only change.
* **engine / host** -- 92 assertions: module hygiene, every export the page host calls exists, no two global words share a slot,
  the title / pause / results flow by keys and by clicks, keyboard / right mouse / gamepad mapping, the camera through a wall-to-ceiling
  climb and a kickoff, HUD pixel guards, the frame budget. `tests/br_browser_test.mjs` serves the static bundle and drives it in
  headless Chromium (33 checks, 60 fps), with real clicks, a Gamepad API shim, focus loss, and the frames an embed produces (pad polling that throws, a refused fullscreen).
* **can a person win?** `tests/br_human_player.mjs` is a keyboard-only player (only `br_key` events and what is on screen: no test hooks,
  no oracle) for the amber team's first car against EASY bots: chase the ball, hold F to carry it, run at the corner its throw already
  points at, let go once the throw is aimed within a few degrees of the corner's apex. **Seed 1 scores, reproducibly, at tick 12940**
  (the sim is deterministic), so yes, with the default controls. The honest rate is low: 1 of 7 four-minute matches (seeds 1-7), because
  the bots swarm the carrier and touch most throws in flight (a note for tuning EASY, not done: that is a design call).
* **found by looking at it** -- pausing did not freeze the view; after a goal scored from the ceiling the camera stayed upside down with
  its eye outside the arena; a carried ball hid the road; the overtime banner could never show. Each is fixed and has a test.

**Honest status:** verified in Node and headless Chromium only -- not on Firefox/Safari, not on a phone (no touch controls), and the
gamepad path was driven synthetically. No audio. Online multiplayer (a lockstep room on IDUNA, up to four teams, a rated ladder) is
live at WOTAN `/bedrockracers/` since 2026-10-21; only two humans have been tested in one room. Street tricks / jukes and different
car classes are not started, and the CHAMPION bot level has no league yet. Frame time in Node on a shared vCPU: median ~8.4 ms,
p99 ~10 ms. Details: `stdlib/bedrockracers/README.md`, `HANDOFF.md`.

## Hamr World as native code — the same game in a C program (2026-11-30)

Hamr World (the SHANKPHONE SURVIVAL pane's game: the shankpit-460 engine plus `stdlib/shankpit_survival/`) also builds to
**one native object** that a C program links and calls, for the SHANKPIT OG app (Android NDK / desktop). The LLVM emitter
has a native mode: `parena build x.prn -o x.native.ll`. A 64-bit process has no linear memory at address 0, so the module
defines its own 8 MB `parena_mem` and every load/store address is an offset into it. `str-addr` gives a String's offset
from that block, and the wasm output is unchanged.

```bash
scripts/build_hamr_world_native.sh hw.o                            # host (x86-64)
scripts/build_hamr_world_native.sh hw.o aarch64-linux-android26    # Android arm64 (armv7a-linux-androideabi26 too)
tests/hamr_world_native_test.sh                                     # native vs wasm, bit for bit
scripts/build_kikoryu_music_native.sh km.o [triple]                 # only its soundtrack (sv_music.prn), Windows too: SHANKPIT's BIG_O
tests/kikoryu_music_native_test.sh                                  # sample for sample what Hamr World plays
```

The exports are the wasm module's, as C functions (`sp_init`, `sp_frame`, `sp_key`, `sp_pointer`, `sp_zone`, …). The host
reads the 640×360 framebuffer at `parena_mem + sp_fb_addr()`. Every other symbol is made local, and the object needs only
`floor`/`floorf` and `memset` from libc. **Status:** the test drives the wasm and native builds with the same input (title,
arena, a walk, New Handington, the Meadow) and the framebuffer hashes match at every checkpoint. The arm64 and armv7
objects build. The C emitter (`-o x.c`) cannot compile this game yet: it lacks typed `let` bindings and the memory
built-ins.

## Hammer World Live — the Twitch Plays stream, on the cloud box (2026-12-01)

`ops/hammer_world_live/` runs Hamr World on the game box with no GPU, for a Twitch Plays stream in which chat drives one shared hero.
**Step 1 (render) is done:** Chrome draws the SHANKPHONE page's stream mode (`index.html#live`: SURVIVAL only, the 640×360
framebuffer at 2× in a 1280×720 window) on an Xvfb display, at about half a core. **Step 2 (stream) is built** (FFmpeg, 720p24,
a keyframe every 48 frames) and waits on the Twitch stream key. A 60 s test encode on the box held 24 fps. **Step 4's chat bridge
is built, not yet on the box:** `stdlib/hwlive/relay.prn` (PARENA → JS, node 22.3+) holds the shared hero's guest session on the
MUD for the stream page and reads Twitch chat itself, anonymously over IRC (no Twitch app or token needed to read). The page sends
every chat line to the MUD as a command, unvoted and in order; `!` lines are left for ZZZVVIBOT. `tests/hwlive/relay_test.mjs` (29)
and `tests/hwlive/live_page_browser_test.mjs` (9, the page in headless Chromium) pass. MIXFORGE audio, iPad DJ control, the Parena
RTMP sender and the Iduna controls are later steps. Status and numbers are in its README.

## A robot dog's insides — physics and a trained network in PARENA, running in a C game (2026-12-25)

`stdlib/goldenband/*.prn` is what moves the robot dogs in SHANKPIT's BIG_O: a servo law with a real maker's torque-speed curve, the dynamics of a
four-legged robot (13 bodies, 12 joints, reduced coordinates, exact rotor inertia), inference for a small neural network, and the gait rules. It is
ordinary PARENA over F32 buffers (`stdlib/tensor/f32.prn`): no allocation, no state of its own, the same floats every time. Compiled to C it takes
about 5 microseconds a physics step here, which is what let the same file be both the game's physics and the one the policies were trained in.

```bash
make test-goldenband     # momentum, energy, work, weight, friction; a network by hand; ASan + UBSan
```

**Honest status:** four legs of three joints only; legs do not collide with one another. Trained and run in simulation, never on a robot. The trainer and
the robot's data are in GOLDENBAND (`tools/gbdog`, `robots/b2.grobot.json`).

## CUTFORGE — a video editor for Windows, all of it PARENA (2026-12-27)

`stdlib/cutforge/*.prn` is a small non-linear video editor in the shape of iMovie: a media bin, a viewer, and a timeline whose clips close
up behind every edit. Import, drag in, trim, split, reorder, dissolve, fades, volume, titles, music, undo, projects, export. It is one 320 KB
program with `main` written in PARENA: **no C file is compiled**. The LLVM emitter's native mode makes the object file, and the program calls
what it needs by C ABI with `llvm-extern`: SDL2 (window, sound, events, files) and, on Windows, the system's Media Foundation, through COM.
Every buffer is a fixed range of one block of memory; there is no allocator in it.

```bash
SDL2_MINGW=.../SDL2-2.30.9/x86_64-w64-mingw32 scripts/build_cutforge.sh windows out/   # cutforge.exe, SDL2.dll, a zip (needs LLVM 18, mingw-w64)
make cutforge            # the development build, Linux
make test-cutforge       # drives the editor with a mouse and keys, exports, and has ffmpeg judge the result
```

* **a rough cut by itself** (2026-12-28, `cf_rough.prn`) -- the **Rough cut** button, or `cutforge --rough new.cut recording ...`, looks over
  recordings and puts what is worth keeping on the timeline as ordinary clips, oldest recording first (by the date and time in the file names).
  Left out: **loading screens** (`--loading 1`: from 1 second on), **standing still with nobody talking** (`--still 60`), black stretches of 10 s
  and more, and, when asked, what is quiet for that recording (`--quiet 2`: pauses from 2 seconds on). 0 keeps them; the button asks the same.
  The recordings are only read, an existing `.cut` is never written over, and one undo takes it back. An MP4 lists the size of every frame, so
  where a picture froze is known without decoding it: an hour takes one to two minutes.
* **a long recording in parts** (`cf_parts.prn`) -- `--rough` also writes `new-01.cut`, `.jpg` and `.txt` and so on beside the whole cut: parts of about
  five minutes (`--parts 5`, 0 writes none), small enough for an AI model to look through. Each is a project of its own, 36 pictures with their
  times in the recording, and a list of its clips and of what was left out between them, and why. A part ends where something was left out, else at
  a quiet second. `new.txt` lists the parts.
* **what a rough cut does not know** -- meaning: it does not pick highlights or aim at a length. A loading screen is known by its look, World of
  Warcraft's on a 16:9 screen (a painting between two bands of stone); another game's is kept, unless it stands for a minute. A window left open
  for a minute without a word (a trade, the character screen) counts as standing still. Loud music counts as talk.
* **codecs in PARENA** -- JPEG (baseline, both ways), motion JPEG AVI with PCM (both ways), PNG with a streaming inflate, WAV, and an outline
  font rasteriser, so a 12 px label and a 200 px title are the same letters.
* **codecs from Windows** -- MP4, MOV, MP3 and the rest in, H.264 + AAC MP4 out. This is the operating system's Media Foundation, loaded by
  name at start; without it (Windows "N") the PARENA formats still work. A PARENA H.264 is the open item, not started.
* **what you see is what is written** -- the viewer and the export ask the same compositor and mixer (`cf_comp.prn`), whose curves are
  `video/nle.prn`'s, the ones NOCK's editor uses.
* **compiler work this needed** -- the LLVM backend gained `I64` (`(i64 x)`, `load64`, `store64!`), `(native-memory N)`, and names and line
  numbers in its call errors.
* **why it is not in the SHANKPIT engine** -- that engine is a 3D game loop on OpenGL, and an editor needs none of it. CUTFORGE draws into a
  plain RGBA framebuffer and is fed events, so SHANKPIT could show it on a screen the way it shows PELLEGRINO. Not done.

**Status:** CI (`.github/workflows/cutforge.yml`) builds both programs and runs the suite on Linux and on a real Windows machine. **Limits:** one
picture track (no picture in picture), the timeline is 30 fps, 720p or 1080p, 64 files a project, no progressive JPEG, no HEVC without Microsoft's
extension, frames over 4K are refused, AVI stops at 4 GB, not code-signed. Nobody has edited a real film with it yet.

## URD — a time series database, all of it PARENA (2026-12-27)

`stdlib/tsdb/` keeps numbers that change over time (prices, sensors, counters), takes little room for them, and answers questions about them:

```bash
make urd                 # build/urd/urd, one program of about 100 KB; `make urd-windows` for urd.exe
echo "price,item=2589,realm=Whitemane value=1250 1798414600" | build/urd/urd write prices
build/urd/urd query prices "avg(price) where realm=Whitemane every 1h by item"
build/urd/urd query prices "change(price) from -7d by item top 10"
make test-urd
```

A journal with checksums, sorted segments that are never changed, a manifest replaced by renaming, Gorilla coding (delta-of-delta times, XOR values, whole-number
deltas where those are shorter), statistics of every chunk in the index so that most averages are answered without reading the data. InfluxDB's line protocol in; text,
CSV or JSON out. Two million made-up hourly prices take 2.6 bytes a point (SQLite: 18.1) and the average of each of 1,000 items 2 ms (SQLite: 79 ms); SQLite is
quicker for one item. How it works, how that was measured and what was tested: [`stdlib/tsdb/README.md`](stdlib/tsdb/README.md).

**Status:** the suite (a Python model as the judge, the journal cut at every byte, kills at every step and at random, flipped bits) passes on Linux and Windows
(`.github/workflows/urd.yml`). **Limits:** one user at a time, 65,536 series, no server, no index of tags. A real power cut has not been tested.

**Wow Baby** (`stdlib/collection/wowbaby.prn`) is what fills it: a World of Warcraft add-on with one button, Sync, that scans the auction house and then saves.
`WOW_WTF_DIR=<WoW>/_forever_/WTF WOWBABY_DB=prices scripts/wowbaby-urd.sh` puts the scans into a database; then `urd query prices "change(price) from -7d by item top 10"`.
Tested in a stubbed game client; not yet run in the real one.

## `plugins/static_analysis` — multi-tier IR lifter + SSA (Python)

Headless binary analysis: `Lifter.open(path)` (ELF64 / PE32+ / raw x86-64) indexes functions and gives each
one `llil` -> `mlil` -> `ssa` / `optimized_ssa` -> `hlil`. SSA has φ-nodes, versioned `vars_read`/`vars_written`
and def-use maps; `optimize()` does constant propagation/folding, branch folding and dead-code elimination.
Run the tests with `python3 -m unittest plugins.static_analysis.test_static_analysis -v`.
**Status:** tested on hand-assembled snippets, hand-built ELF/PE images and gcc -O0/-O2 output. **Limits:** x86-64
integer subset only (SSE/x87/string ops/adc/sbb/mul are reported as `unimplemented`, never guessed); no jump-table
recovery or type inference; cross-block flag reuse is handled only through single-predecessor chains.

## Related

- `NORTHSTAR.md` — language design, VS0 Definition of Done, self-hosting plan
- `STDLIB.md` — every package above, with real signatures, grounding, and stated limitations
- `stdlib/` — the real `.prn` source tree, in build order
- `EMILY/BACKLOG.md` — S189-13 (VS0 compiler status) and S189-14/15 (stdlib build history)
- `ladybug` — EINHORN_INDUSTRIAL's own BDD testing framework, written in PARENA (`firefly`/
  `firefly/ladybug` above are its stdlib half)
- `longma` — a real PARENA port of a CSV split/generate tool (`stdlib/csv.prn` above)
