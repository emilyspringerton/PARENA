# PARENA Standard Library — design

**Status:** Design only. Nothing implemented — VS0 (`parena-c`) doesn't have a `defn`/`import`
resolver yet, so none of this can run. This document exists so the package boundaries are decided
*before* the region analyzer and emitter get built against them, not invented ad hoc later.

Founder: "PARENA needs a standard library like the golang one." Go's stdlib is the reference
point, applied at the level that actually transfers to a region-typed, multi-target language:
small, single-purpose packages; consistent per-package naming (`pkg.Func`-style, here
`pkg/func`); few surprises; `io`/`os`/`strings`/`fmt`-shaped coverage before anything exotic.
What does *not* transfer directly: Go's stdlib assumes a GC and no region system, so every
function signature below carries real `@ Region` annotations, not decoration.

## Real constraint this design has to satisfy

Five stdlib calls already exist as **real, load-bearing code** in `NORTHSTAR.md`'s own core-idiom
and VS0 examples — copied from the source spec document, not invented for this design pass:

```clojure
(string/parse-i32 input)                          ; safe-parse-int
(io/write-string !file "Operation completed\n")    ; write-log-and-close
(io/close !file)                                   ; write-log-and-close
(log/info "Parsed integer:" val)                   ; safe-parse-int
(buffer/set-data buf-arena bad-str)                ; VS0 test.prn's own invalid-escape example
```

Every package below either contains one of these five verbatim (with a real, specific type
signature now) or is new — and every new package is justified against something VS0's own DoD
or NORTHSTAR.md's own examples already need, not spec-crept in.

## Dependency order

Founder: "planning any more stdlibs you need" → "then sort them in dep order" → "and build them
out" → "in parena" → (after `sdl2`/`editor`/`net` were added) → "and replan the whole deps
heirarchy." Full re-sort, every package planned this thread, topological by `import` (each
package appears only after everything it depends on) — this is the real build order for the
`.prn` source tree under `stdlib/`:

**Tier 0 — built-in, no `import` needed:** `core` (already core language forms) and `sdl2`
(founder: "SDL2 is built in" — the one package elevated to this tier despite being a real FFI
binding, not a language primitive).

1. `vec`, `map` — no stdlib dependencies (leaves)
2. `string`, `log`, `buffer` — depend on `core` only
3. `io` — depends on `string`
4. `array` — depends on `vec`
5. `linalg`, `stats` — depend on `array`
6. `expr` — depends on `map`, `string`
7. `regex/syntax` — depends on `string`, `vec`
8. `regex/nfa`, `regex/pcre`, `regex/posix`, `regex/glob` — depend on `regex/syntax`, `vec`
9. `dataframe` — depends on `array`, `string`, `vec`
10. `nn` — depends on `array`
11. `tokenizer` — depends on `string`, `vec`, `io`
12. `sort` — depends on `vec`
13. `net/tcp` — depends on `string` (leaf beyond that — raw sockets, no other package needed)
14. `net/udp` — depends on `string` (same tier as `net/tcp`, no dependency between the two)
15. `net/http` — depends on `net/tcp`, `string` (not `map` — headers are two parallel `Vec
    String`s, same real reason json.prn's `JObject` avoids `Map`: `K`/`V` generics fail VS0's
    emitter today. Client-side only (`http-get`/`http-post`/`http-request`); no URL parsing,
    callers pass host/port/path separately; real host glue + FFI verified live 2026-08-25)
16. `grep` — depends on `regex/nfa`, `regex/pcre`, `regex/posix`, `io`, `vec`
17. `sed` — depends on `regex/pcre`, `io`, `string`
18. `awk` — depends on `regex/pcre`, `expr`, `vec`, `string`
19. `gfd` — depends on `string` only (world-state calls are FFI, not internal package deps)
20. `editor/plugin`, `editor/buffer`, `editor/events` — depend on `string`, `vec`
21. `editor/ui` — depends on `editor/events`, and *may* depend on `sdl2` once a shell is chosen
    (NORTHSTAR's own editor-shell question is still open — not resolved by this re-sort)
22. `thread` — depends on `core` only (FFI to real OS threads, same tier reasoning as `net/tcp`)
23. `otp/gen-server` — depends on `thread`, `map`
24. `otp/supervisor` — depends on `otp/gen-server`
25. `otp/ets` — depends on `thread`, `map`
26. `media/audio` — depends on `sdl2`, `media/codec`
27. `media/codec` — depends on `string` only (FFI-bound; the real codec library is the dependency,
    not another PARENA package)
28. `media/stream` — depends on `net/tcp`, `media/codec`, `vec`
29. `sql/ast` — depends on `string`, `map`
30. `sql/planner` — depends on `sql/ast`
31. `sql/driver` — depends on `net/tcp`, `sql/planner`
32. `ringo` — depends on `array`, `sdl2`
33. `pty` — depends on `string`
34. `shell` — depends on `pty`, `string`
35. `ssh` — depends on `string`
36. `crypto/hash`, `crypto/aes`, `crypto/ed25519` — depend on `string` only (each FFI-bound)
37. `gfd/browser` — depends on `gfd`, `vec` (FFI-bound to a real embeddable engine)
38. `ncurses` — depends on `string` only (FFI-bound; kept narrow per founder's own scope call)
39. `firefly` — depends on `vec`, `string` (no other stdlib deps — the base testing library)
40. `firefly/gomega` — depends on `firefly` only
41. `scarab` — depends on `firefly`, `firefly/gomega`
42. `compress/lz4` — depends on `vec` only (real, pure PARENA — see its own section below)
43. `pitviper/protocol` — depends on `net/tcp`, `string`, `vec`, `compress/lz4`
44. `profile` — depends on `core` only (FFI-bound; `heap-snapshot` is real/native, region-native)
45. `staticanalysis` — depends on `string`, `vec` (FFI-bound)
46. `git` — depends on `shell`, `pty`, `vec` (wraps the real `git` CLI, not a from-scratch object model)
47. `media/tts` — depends on `sdl2`, `array` (F5-TTS sidecar client; the sidecar process itself is separate, unstarted work)
48. `pitviper/quicklook` — depends on `pitviper/protocol`, `mapbuilder/tools`, `media/codec`, `media/audio`
49. `net/vpn`, `net/packetradio`, `net/mesh` — depend on `string` only (each FFI-bound)
50. `cli` — depends on `string`, `vec`
51. `config` — depends on `cli`, `string`
52. `pentest/scan`, `pentest/pcap`, `pentest/webapp`, `pentest/wireless`, `pentest/crack`,
    `pentest/exploit` — depend on `string`, `vec` (each FFI-bound independently)
53. `world` — depends on `vec` only
54. `mapbuilder/tools` — depends on `world`, `vec`
55. `mapbuilder/layout`, `mapbuilder/template` — depend on `mapbuilder/tools`, `vec`
56. `idvault` — depends on `net/http`, `string` (a real IDUNA REST client, same shape as
    `pitviper/protocol`'s own `net/tcp`-based client)
57. `pitviper/expand` — depends on `string`, `map`
58. `pitviper/tiling` — depends on `vec` only
59. `pitviper/gpg-mod` — depends on `process`, `string` (founder real-time, 2026-09-22: "build in
    the gpg key generation affordances ... PARENA POWERED" — shells out to the real `gpg`
    binary via `process/run-capture` rather than reimplementing OpenPGP; see its own header
    comment for the full reasoning and `PITVIPER/docs/NORTHSTAR.md` Milestone 6 for status)

**Founder: "again we need the cli to systematize i say over and over plan those deps - whatever
makes sense - plan the deps etc"** — the list above is the full, current re-sort across every
package this document now designs (58 entries, up from the last full re-sort's 38) — topological
by `import`, same rule as every earlier pass: a package appears only after everything it actually
depends on.

**Priority order, re-planned** (founder: "and then prioritize them," repeated this pass —
*build/attention* priority, dependency-respecting but not identical to it):

1. **Foundational, blocks everything, already real `.prn` source** — `vec`, `map`, `string`, `io`,
   `log`, `buffer`, `thread`, `pty`, `shell` — done, `parena parse`-verified.
2. **Directly blocks the live "PARENA eats PITVIPER" thread** — `cli`/`config` (the real, concrete
   self-hosting target once VS0 domain 5 lands — `main.c`'s own `argv` dispatch is the literal
   first rewrite candidate), `pitviper/protocol`+`compress/lz4` (the real remote-IDE workflow),
   `pitviper/quicklook`, `git`, `ssh`. None of these have real `.prn` source yet except
   `ssh`/`pty`/`shell` above — this tier is designed, not built.
3. **Second-order product-blocking, partially real** — `sdl2` (real `.prn`), `net/tcp`/`net/udp`
   (real `.prn`), `net/http` (design only), `regex/pcre` (real `.prn`, the one engine `awk`/`sed`/
   `grep` actually need), `gfd`/`gfd/browser`, `world`/`mapbuilder/tools` (real `.prn`),
   `mapbuilder/layout`/`mapbuilder/template` (design only).
4. **Real but not currently blocking a stated live thread** — `array`/`linalg`/`stats`/`dataframe`/
   `nn`/`tokenizer`/`sort` (real `.prn`, gpt2-alpine-c-port grounded), `regex/syntax`+`regex/nfa`+
   `regex/posix`+`regex/glob` (real `.prn`), `editor/*` (real `.prn`, blocked on NORTHSTAR's own
   still-open shell question — now *resolved* as SDL2-based, not "undecided" anymore, this note
   was stale), `otp/*`, `media/*`, `sql/*`, `firefly`/`firefly/gomega`/`scarab` (real `.prn`),
   `crypto/*` (real `.prn`), `ncurses` (real `.prn`), `profile`, `staticanalysis`, `net/vpn`+
   `net/packetradio`+`net/mesh`, `pentest/*`, `idvault`, `pitviper/expand`.

**Real status, corrected — this note was stale and understated real progress**: VS0 domains 1-4
are done and CI-green (lexer/parser, region analyzer, C emitter, memory verification) — `parena
build examples/valid_only.prn -o out.c` produces real, running, ASan/Valgrind-clean C. Domain 5
(the CLI runner's own remaining polish) is the one real gap left in VS0 itself. What's still real
and true: only that one narrow shape (`examples/valid_only.prn`'s own `with-arena`/`let`/`alloc`
pattern) actually compiles — none of the ~57 stdlib packages above run yet, including the ~30 that
already have real, `parena parse`-verified `.prn` source. "Built out in Parena" still means *real,
parseable source exists*, not *executable* — that gap is now about the emitter's own real
generality (VS0 domain 3 only understands one program shape), not about domains 1-4 being
unstarted, which they no longer are.

## Package list

### `core` — always in scope, no `import` needed

The handful of things every `.prn` file needs without asking for them, same role Go's
predeclared identifiers (`len`, `error`, `int`, `nil`) play.

- `(Option T)`, `(Result T E)` — the tagged unions `match` destructures (NORTHSTAR §"Zero-
  allocation pattern matching"). `Ok`/`Err`/`Some`/`None` constructors.
- `Arena`, `with-arena` — already core forms per NORTHSTAR's own "Declarations & bindings" and
  "Memory model" sections, not a package function, listed here only so this doc's own package
  list is complete.

### `vec` / `map` — the collection gap earlier drafts of this doc flagged but didn't design

Founder: "do any remaining dependency planning." Real, no-longer-speculative trigger: `expr`'s
`eval` (below, added for `awk`) takes `bindings : &Map`, and `regex`/`grep`/`awk`'s own
`(Vec ...)`-returning signatures throughout this doc assume push/get/len operations exist
somewhere — every prior draft left that as "Collections beyond `Vec`/`Map` literals... deliberately
left for whoever actually writes the first real program to ground against real need." That
program turned out to be this document's own `expr`/`awk` sections, so it's designed now, not
deferred again.

```clojure
; vec — no dependencies, generic over T
(defn new     [(dest : Arena @ Region)] : (Vec T) @ Region)
(defn push!   [(v : &mut (Vec T)) (item : T)])
(defn get     [(v : &(Vec T)) (idx : I32)] : (Option (&T)))
(defn len     [(v : &(Vec T))] : I32)
(defn set-at! [(v : &mut (Vec T)) (idx : I32) (item : T)])   ; real, honest gap in this
  ; design doc itself, not just the implementation -- found missing (2026-08-21) via
  ; world.prn's own real `vec-set-at!` (Terrain.set-height writing a new height into
  ; its own heights vec by index), never designed here alongside new/push!/get/len.
  ; Real runtime: parena_runtime.h's own vec_set_at_, same out-of-bounds-is-a-silent-
  ; no-op safety convention `get` above already has (no real error-reporting channel a
  ; void-returning runtime function has to use here).

; map — no dependencies, generic over K/V
(defn new      [(dest : Arena @ Region)] : (Map K V) @ Region)
(defn get      [(m : &(Map K V)) (key : &K)] : (Option (&V)))
(defn set!     [(m : &mut (Map K V)) (key : K) (value : V)])
(defn contains [(m : &(Map K V)) (key : &K)] : Bool)
```

Both are as small as `[...]`/`{...}` literal syntax needs to become *usable* past a fixed literal
— exactly the same "minimum any language ships before its first real program" judgment `string`
used above, not a `Vec`/`HashMap`-standard-library's-worth of iterator adapters, sorted variants,
or capacity tuning. `array`'s `NDArray.data`, `dataframe`'s `Column`/`DataFrame`, `nn`/`tokenizer`/
`sort`'s `Vec I32`/`Vec T` parameters, and every `regex`/`grep`/`awk` signature that returns a
`Vec` were all already assuming this package exists implicitly; this section makes that dependency
real instead of implicit.

### `fp` — Ramda-equivalent functional-programming toolkit, depends on `vec`

Founder, real-time: "add stdlibs that all the functional programming js bros use" → "like after
underscore thewent really far out into functional programming i cant remember the library" →
"we need those stdlibs". Real, identified precedent: [Ramda](https://ramdajs.com) — the real JS
library that lineage describes (Underscore → Lodash → Ramda going further into pure FP than either:
auto-curried by default, immutable, point-free composition as the whole point, not a bolt-on).
Depends on `vec` (this session's own newly-real `(Vec T)`/`vec/new`/`vec/push!`/`vec/get`/
`vec/len`) for every collection-shaped signature below, the same way `regex`/`grep`/`awk` already
assumed it before `vec` itself was designed.

```clojure
; the three real Ramda-shaped collection operations every other one below builds on
(defn map    [(f : (Fn [T] U)) (v : &(Vec T)) (dest : Arena @ Region)] : (Vec U) @ Region)
(defn filter [(f : (Fn [T] Bool)) (v : &(Vec T)) (dest : Arena @ Region)] : (Vec T) @ Region)
(defn reduce [(f : (Fn [Acc T] Acc)) (init : Acc) (v : &(Vec T))] : Acc)

; composition -- Ramda's own real point: point-free pipelines, not currying for its own sake
(defn identity [(x : T)] : T)
(defn always   [(x : T)] : (Fn [] T))          ; Ramda's own const/K-combinator
(defn compose  [(f : (Fn [B] C)) (g : (Fn [A] B))] : (Fn [A] C))   ; right-to-left, Ramda's own convention
(defn pipe     [(f : (Fn [A] B)) (g : (Fn [B] C))] : (Fn [A] C))   ; left-to-right, the readable-pipeline sibling
(defn flip     [(f : (Fn [A B] C))] : (Fn [B A] C))
(defn tap      [(f : (Fn [T] Unit)) (x : T)] : T)   ; side-effect passthrough, Ramda's own real debug idiom

; predicate combinators -- Ramda's own real, small, genuinely useful set
(defn both       [(f : (Fn [T] Bool)) (g : (Fn [T] Bool))] : (Fn [T] Bool))
(defn either      [(f : (Fn [T] Bool)) (g : (Fn [T] Bool))] : (Fn [T] Bool))
(defn complement [(f : (Fn [T] Bool))] : (Fn [T] Bool))

; struct/field access -- Ramda's own real prop/pluck, natural fit over get-field
(defn prop  [(field : :Keyword) (x : &T)] : &U)               ; wraps get-field for a first-class-value use site
(defn pluck [(field : :Keyword) (v : &(Vec T)) (dest : Arena @ Region)] : (Vec U) @ Region)

; collection-shaping -- the other real, common Ramda exports worth naming explicitly
(defn uniq    [(v : &(Vec T)) (dest : Arena @ Region)] : (Vec T) @ Region)
(defn flatten [(v : &(Vec (Vec T))) (dest : Arena @ Region)] : (Vec T) @ Region)
(defn zip     [(a : &(Vec T)) (b : &(Vec U)) (dest : Arena @ Region)] : (Vec (T U)) @ Region)   ; tuple element -- real VS0 gap, see below
```

Real, honest scope decisions, not glossed over:

- **`curry` (Ramda's own headline feature — every function auto-curried by arity) is deliberately
  NOT designed here.** Real auto-currying needs runtime arity introspection (how many arguments
  does this `Fn` value actually expect, so a partial call can return a new closure awaiting the
  rest) — VS0 has no reflection/arity-inspection primitive of any kind, and no real, generic
  "closure that captures already-bound arguments" mechanism either (every `(Fn [...] ...)` value
  today is a bare C function pointer — `%s (*)(void)`/similar in `emit_defn`'s own parameter-type
  handling — not a real closure struct that could carry captured state). Faking curry as
  fixed-arity-only special cases (`curry2`, `curry3`, ...) was considered and rejected as exactly
  the kind of "pretend more precise than it is" this whole document avoids elsewhere — flagged
  as real, unstarted, and blocked on a genuine closure-representation feature, not silently
  skipped.
- **`map`/`filter`/`reduce`/`pluck`/`uniq`/`flatten`/`zip` above all take a callback or produce a
  `Vec` of a *different* element type than their input (`T` → `U`, or `T` → `(Vec T)` → `T`)** —
  real, additional generics pressure beyond what `(Vec T)`'s own single-type-parameter erasure
  (landed this session) covers; `T`/`U`/`Acc` in every signature above are illustrative of the
  *real* target shape, not something the current single-type-erasure `(Vec T)` support can resolve
  today without further emitter work (a real, separate, next increment, not conflated with this
  design pass).
- **`zip`'s own `(Vec (T U))` return type uses a tuple element shape** — STDLIB.md's own VS0 gap
  list already names tuple types as unimplemented (gap analysis further below); `zip` is included
  here for real completeness against Ramda's own actual export list, not because it's more ready
  to build than anything else in this section.
- **`assoc`/`dissoc`/`merge`/`path`/`pathOr`/`cond`/`when`/`unless`/`juxt`/`groupBy`/`sortBy`/
  `partial`** — real, further Ramda exports, explicitly NOT designed in this pass (this is already
  a large single addition); flagged as real follow-up scope, not an exhaustive Ramda port attempted
  in one sitting.

### `io` — the two calls the source spec already uses, plus their obvious neighbors

```clojure
(defn write-string [(!f : FileHandle @ :region/task) (s : String @ :region/scratch)]
  : (Result Unit IoError) @ :region/scratch)

(defn close [(!f : FileHandle @ :region/task)]
  : (Result Unit IoError) @ :region/scratch)

(defn open [(path : String @ :region/scratch) (mode : OpenMode)]
  : (Result FileHandle IoError) @ :region/task)

(defn read-string [(!f : FileHandle @ :region/task) (buf : Arena @ :region/buffer)]
  : (Result String IoError) @ :region/buffer)
```

`write-string`/`close` take `!f` (linear) matching the source document's own
`write-log-and-close` example exactly — the region analyzer's move/ownership invariant is what
makes "write after close" a compile error, not a runtime check `io` has to perform itself.
`open`/`read-string` are the obvious symmetric operations no `io` package could ship without,
grounded in the same `FileHandle` type the source examples already assume exists.

**`io` extension — binary reads** (grounded in porting `gpt2-alpine-c`, below): its real weight
loader (`gpt2.c`'s `fread_or_fail`) does raw `fread(buf, sizeof(float), n, f)` — a checkpoint file
is just a flat sequence of `float32`s read straight into a buffer, no string decoding involved.
`read-string` alone can't express that.

```clojure
(defn read-floats [(!f : FileHandle @ :region/task) (n : I32) (dest : Arena @ Region)]
  : (Result NDArray IoError) @ Region)   ; reads n raw F32 values, same "region caller picks" idiom
```

Returns `array`'s own `NDArray` directly (1-D, `shape = [n]`) rather than a bare `(Vec F64)` —
model weights are immediately going to be reshaped and matmul'd, so handing back the type
`linalg` already operates on avoids a pointless intermediate conversion step.

### `string` — one real call, plus the minimum a "no arrays yet but has Strings" language needs

```clojure
(defn parse-i32 [(s : String @ :region/scratch)]
  : (Result I32 ParseError) @ :region/scratch)

(defn length [(s : String @ :region/scratch)] : I32)
(defn concat [(a : String @ Region) (b : String @ Region) (dest : Arena @ Region)]
  : String @ Region)
(defn split [(s : String @ :region/scratch) (sep : String @ :region/scratch) (dest : Arena @ Region)]
  : (Vec String) @ Region)
```

`parse-i32` is verbatim from the source spec (`safe-parse-int`'s own body). `length`/`concat`/
`split` are the minimum any language ships before its first real program can be written that
does more than log a fixed string — deliberately small, not a full `strings`-package-worth of
surface, matching "yolo like php" over speccing every function up front.

**Real VS0 emitter gaps found and fixed compiling this file (2026-08-21)**, none specific to
`string` itself — general emitter gaps this file happened to be the first real source to reach:
(1) `if` in tail position with a `loop` (or `let`/`do`/`when`/`cond`/`match`/`with-arena`) as one of
its own branch VALUES (`is-valid-i32-text?`'s own `(if (= n 0) false (loop ...))`) — `emit_if`'s own
pure-ternary form has no way to hold a statement-shaped construct; fixed by giving `if` in tail
position the same real statement-level composition its siblings already have in `emit_body`'s own
tail dispatch. (2) `alloc` with a real SIZE EXPRESSION rather than a string literal (`concat`'s own
`(alloc dest String (+ (length a) (length b)))`, immediately filled by a following `#target`
inline-C body) — `alloc` previously only understood a literal value. (3) `#target {:c (inline-c
"...")}` used as a MID-BODY statement (`concat`'s own real body: allocate, fill via inline-C for
its own side effect, then return the buffer separately) rather than replacing an entire function
body, the only shape it supported before. (4) A missing `#include <stdint.h>` in every generated
file's own preamble (`length`'s own `#target` body casts to `int32_t`).

**Second real gap, found and fixed in a follow-up pass (2026-08-21)**: `parse-i32` calls
`is-valid-i32-text?`, which is defined LATER in the same file — VS0 had no forward-declaration
pre-pass for `defn`s at all (only `defenum`/`defstruct` got one), so any function calling another
defined later in the same file hit a real "implicit declaration" error under gcc, undetected by
`parena build`'s own exit code. Fixed via a real forward-declaration pre-pass emitted ahead of every
defn body, for every `defn` carrying an explicit `: ReturnType` annotation — deliberately just
`ReturnType mangled_name();` (an old-style, unspecified-argument C declaration, confirmed to compile
cleanly under this project's own `-pedantic -Werror`), not a full parameter-matching prototype,
since C only requires a function be *declared* before use, not exactly re-specified. A `defn` with
no explicit return type (inferred from its own body) still gets no forward declaration — real,
narrower, honest scope, not yet hit by any known real call site.

**Third real gap, closed in a follow-up pass (2026-08-21)**: `ParseError`/`substring`/`str-eq?`/
`is-digit?`/`char-at`/`raw-parse-i32` were referenced throughout this file but never defined
anywhere in it — the same real missing-definition-in-source-itself gap class already closed for
pcap.prn/io.prn/array.prn. None of these are designed in this doc's own "string" section either
(only `parse-i32`/`length`/`concat`/`split` are) — real, original design work, not just filling in
an already-specified shape:

```clojure
(defn char-at [(s : String @ Region) (i : I32)] : I32)   ;; raw byte value -- no Char type yet
(defn str-eq? [(a : String @ Region) (b : String @ Region)] : Bool)
(defn is-digit? [(c : I32)] : Bool)
(defn substring [(s : String @ Region) (start : I32) (end : I32) (dest : Arena @ Region)] : String @ Region)
(defstruct ParseError (message : String))
```

`char-at`/`str-eq?` are real `#target` FFI wrappers (`s[i]`/`strcmp`, the same shape `length`'s own
body already uses); `is-digit?` is a plain ASCII range check (`>= 48 <= 57`), no new libc dependency
needed. `raw-parse-i32` (an internal `atoi` wrapper, not exported — only `parse-i32` itself calls it)
needed a new `#include <stdlib.h>` in every generated file's own preamble, the same unconditional-
inclusion tradeoff already made for `<stdint.h>`.

**Real, separate bugs found and fixed IN THIS FILE'S OWN SOURCE while closing the gap above**
(not compiler bugs — the call sites themselves were wrong): `starts-with-sign?` and
`is-valid-i32-text?` both used to call `(substring s 0 1 s)` / `(is-digit? (substring s i (+ i 1)
s))` — passing `s` itself (a String) where `substring`'s own `dest : Arena` argument belongs, in a
function whose own signature has no Arena parameter at all. Rewritten to use `char-at` (no
allocation needed for a single-character check) instead. `split`'s own delimiter check used to call
`(char-at s i (char-at sep 0))` — `char-at` is a real 2-argument function, so a 3rd argument was
never valid; the real, intended check is `(= (char-at s i) (char-at sep 0))`.

**Real gap closed (2026-08-21)**: `parse-i32` used to be blocked — `(Ok (raw-parse-i32 s))` needed
to box a scalar `I32` payload, but `parse-i32`'s own signature carried no `Arena` parameter to box
into at all, the identical gap `array.prn`'s own `get`/`set!` had. Resolved the same way: an
explicit `dest : Arena @ Region` parameter added. Every function in this file — including
`parse-i32` now — compiles real gcc-clean.

### `unicode` — codepoints, not bytes (2026-10-15)

`stdlib/unicode.prn` (+ generated `stdlib/unicode/ucd.prn`). Founder real-time: "we need to add full
unicode support so we are gonna need to add that to PARENA first." A `String` is still NUL-terminated
UTF-8 bytes; this module makes the codepoint the unit. Build order: `string bytes unicode/ucd unicode`.

| Area | Functions |
|---|---|
| decode / validate | `utf8-decode-at s i` (codepoint or -1), `utf8-seq-len s i` (0 = malformed), `utf8-valid? s`, `scalar-value? cp` |
| walk | `utf8-count s`, `utf8-offset s n` (-1 past end), `utf8-prev s pos` |
| encode | `utf8-encoded-len cp`, `utf8-encode cp dest` (non-scalar -> U+FFFD; cp 0 -> "") |
| properties | `cp-alpha? cp-upper? cp-lower? cp-digit? cp-space? cp-combining? cp-control? cp-punct? cp-wide?` |
| case | `cp-lower`, `cp-upper`, `utf8-lower s dest`, `utf8-upper s dest`, `utf8-eq-ci? a b` |
| width | `cp-width cp` (0/1/2 columns), `utf8-width s` |

* **Strict RFC 3629**: overlongs, surrogates and > U+10FFFF are rejected; malformed bytes count as one unit
  each, so scans always terminate and never read past the NUL.
* **Tables** are Unicode 15.1, generated by `tools/gen_ucd.py` from Python's `unicodedata` as balanced
  decision trees of integer comparisons (no data tables, no inline-c; the lexer's 4096-byte literal cap
  rules out string-packed tables). `make test-unicode` checks `ucd.prn` is exactly what the generator emits.
  Verified exhaustively over all 1,114,112 codepoints against the generator's own functions, plus an
  encode/decode round-trip of every scalar value.
* **Lexer escapes** (C lexer and `selfhost/lexer.prn`): `"\u{1F600}"` (1-6 hex digits, a nonzero scalar
  value; surrogates/out-of-range are a lex error) and `"\xHH"` (one raw byte, not `00`). Raw UTF-8 in
  string literals always worked (bytes pass through). `\u`/`\x` without a valid form is now an error
  (previously it silently decoded to the letter). NUL cannot be written in a String literal at all.
* **Not built (named, not hidden):** normalization (NFC/NFD/NFKC), grapheme-cluster segmentation, bidi,
  full case folding (`ß` does not fold to `ss`; simple 1:1 mapping only), locale casing, collation,
  emoji ZWJ sequences as one unit (each codepoint is measured on its own), identifiers outside ASCII in
  `.prn` source.

### `log` — one real call

```clojure
(defn info  [(msg : String @ Region) (args : &Any ...)])
(defn warn  [(msg : String @ Region) (args : &Any ...)])
(defn error [(msg : String @ Region) (args : &Any ...)])
```

`info` is verbatim from the source spec. `warn`/`error` are the obvious same-shape siblings —
not adding a full leveled-logging framework (formatters, sinks, structured fields) until
something real needs one.

### `buffer` — one real call, the arena-adjacent operations `Arena`/`with-arena` alone don't cover

```clojure
(defn set-data [(!buf : Arena @ :region/buffer) (data : String @ Region)]
  : (Result Unit RegionError) @ :region/buffer)

(defn get-data [(buf : Arena @ :region/buffer)] : (Option String) @ :region/buffer)
```

`set-data` is verbatim from VS0's own `test.prn` (both the valid and the deliberately-invalid
example call it). `get-data` is the obvious read-side counterpart — without it, `buffer` would
be a write-only package, which no real stdlib package is.

**Real VS0 emitter gap found and fixed compiling this file (2026-08-21)**: `set-data`'s own real
body ends in `(Ok unit)` — `unit`, the `Unit` type's own singleton value, had no handling anywhere
in the emitter at all, so a bare `unit` symbol fell through to the generic scope_lookup path and
failed as an unknown identifier (array.prn's own `set!` uses the identical real shape, hitting the
same gap). Fixed as a reserved literal emitting a plain `NULL`, reporting its own type as `void *`
— already pointer-typed, so `Ok`/`Err`/`Some`'s own payload check accepts it directly with no
boxing needed at all (`NULL` is already a valid, real pointer value).

**Real, STILL-not-fixed gap, this file's own**: `raw-buffer-write!`/`raw-buffer-read` are called but
never defined anywhere reachable, nor declared via `#target` FFI the way every other host-backed
primitive elsewhere in this stdlib is — real, separate, un-started work; this file's own header
comment already flags the underlying region-escape check itself as "VS0 domain 2, not built yet."

### `array` / `linalg` / `stats` — the numpy/scipy equivalent

Founder: "can we build scipy and numpy into the standard language of PARENA?" → "whatever the
equivalent would be" → "build building blocks as stdlib if you need to or if it helps" → "to keep
things nice and composible." Real design, not a wholesale port of numpy/scipy's own API surface —
those two libraries are themselves layered (numpy: the array type + memory layout; scipy: linear
algebra/stats/optimization/signal-processing *built on top of* numpy's array), and that layering
is exactly the "nice and composable" shape to reuse: three small packages, each usable alone,
each `import`able without pulling in the others.

**`array`** — the actual numpy-equivalent: one region-typed, contiguous N-dimensional buffer type
and the operations every layer above it needs. This is the foundation everything else in this
section is built from — `linalg`/`stats` never touch raw memory themselves, only `NDArray`.

```clojure
(defstruct NDArray
  (data  : (Vec F64) @ Region)   ; contiguous backing storage, arena-owned by whatever
                                  ; region the array itself was allocated in
  (shape : (Vec I32)  @ Region)  ; e.g. [3 4] for a 3x4 matrix
  (strides : (Vec I32) @ Region))

(defn zeros  [(shape : (Vec I32) @ :region/scratch) (dest : Arena @ Region)] : NDArray @ Region)
(defn from-vec [(data : (Vec F64) @ Region) (shape : (Vec I32) @ :region/scratch) (dest : Arena @ Region)]
  : (Result NDArray ShapeError) @ Region)
(defn get [(a : &NDArray) (idx : (Vec I32) @ :region/scratch)] : (Result F64 IndexError))
(defn set! [(a : &mut NDArray) (idx : (Vec I32) @ :region/scratch) (v : F64)] : (Result Unit IndexError))
(defn reshape [(a : &NDArray) (new-shape : (Vec I32) @ :region/scratch) (dest : Arena @ Region)] : (Result NDArray ShapeError) @ Region)
(defn add [(a : &NDArray) (b : &NDArray) (dest : Arena @ Region)] : (Result NDArray ShapeError) @ Region)
(defn mul-elementwise [(a : &NDArray) (b : &NDArray) (dest : Arena @ Region)] : (Result NDArray ShapeError) @ Region)
```

Every allocating function takes an explicit `dest : Arena @ Region` — same "caller picks the
region" idiom `io/open`/`string/concat` already use above, not a hidden global allocator the way
numpy's own C implementation has one. That's the actual place PARENA's version has to diverge
from numpy, not a cosmetic API difference: region typing means "where does this array live" is
part of every signature, not an implementation detail.

**`linalg`** — depends only on `array`, matches scipy's own `scipy.linalg` scope, not scipy's
full breadth:

```clojure
(defn matmul  [(a : &NDArray) (b : &NDArray) (dest : Arena @ Region)] : (Result NDArray ShapeError) @ Region)
(defn transpose [(a : &NDArray) (dest : Arena @ Region)] : NDArray @ Region)
(defn dot     [(a : &NDArray) (b : &NDArray)] : (Result F64 ShapeError))
(defn inverse [(a : &NDArray) (dest : Arena @ Region)] : (Result NDArray LinalgError) @ Region)
(defn solve   [(a : &NDArray) (b : &NDArray) (dest : Arena @ Region)] : (Result NDArray LinalgError) @ Region)
```

**`stats`** — depends only on `array`, matches scipy's own `scipy.stats` scope, deliberately
starting narrow (mean/std/summary statistics, not distributions/hypothesis-testing yet — those
are real, separate follow-up work once something actually needs them):

```clojure
(defn mean [(a : &NDArray)] : F64)
(defn std  [(a : &NDArray)] : F64)
(defn sum  [(a : &NDArray)] : F64)
(defn min  [(a : &NDArray)] : (Result F64 EmptyArrayError))
(defn max  [(a : &NDArray)] : (Result F64 EmptyArrayError))
```

**Real, honest limitation**: numpy/scipy's actual value is decades of vectorized, SIMD-tuned,
BLAS/LAPACK-backed numerical kernels — nothing above specifies *how* `matmul`/`inverse`/etc. get
implemented fast. A first real implementation would plausibly call out to a real BLAS/LAPACK C
library via the FFI block NORTHSTAR.md's own core idioms already show (`#target {:c (inline-c
...)}`), rather than hand-writing a naive triple-nested-loop matmul and calling it done — flagged
as a real follow-up decision, not resolved by this design pass.

**Real VS0 emitter gaps found and fixed compiling this package (2026-08-21)**: (1) `zeros`/
`from-vec`'s own bare (non-reference) `(shape : (Vec I32) @ :region/scratch)` parameter shape —
distinct from `product`/`strides-for`'s already-working `&(Vec I32)` reference form — was rejected
outright by the compiler's own param-parsing loop; fixed to accept a compound/list type there too.
(2) `Ok`/`Err`/`Some` (and single-field `defenum` variants) previously required a pointer-typed
payload outright (the runtime's `Result`/`Option` store `void *value`) — a map-literal struct
construction (`from-vec`'s own `(Ok {:data data ...})`) or a `deref`'d scalar produce a real,
non-pointer *value*, which used to just fail. Fixed via a generated, per-payload-type
`static inline TypeName *TypeName_box(Arena *dest, TypeName v)` helper function — the temp-and-
address-of logic lives inside that real, addressable C function body, sidestepping both a GNU
statement-expression (rejected under this project's own `-pedantic -Werror` build) and hoisting a
synthesized temp-declaration into `emit_expr`'s own pure-expression-returning call graph. The arena
to box into is found via a real, honest, narrow scope search (a bound local literally named `dest`
first — this doc's own already-established "every allocating function takes an explicit dest"
convention — falling back to the first arena-typed local in scope). (3) `when` in `loop`-tail
position (`strides-for`'s whole real loop body: `(when (>= i 0) (vec/push! &s running) (recur
...))`) had no handling at all — silently mangled into a bogus call to a never-defined `when(...)`
C function, caught only by an actual gcc compile, not `parena build`'s own exit code. (4) A scalar
pushed via `vec/push!`/`vec-set-at!` onto a plain `let`-bound local Vec (`strides-for`'s/`zeros`'s
own `s`/`data`, carrying no type annotation of their own anywhere) never got boxed — the boxing
decision used to require a `g_vec_elem_hints` entry (only ever recorded for a `&(Vec T)` parameter
or a `(Vec T)` struct field), generalized to instead decide from the pushed *value*'s own already-
known resolved C type, which needs no hint at all.

**Real gap closed (2026-08-21)**: `get`/`set!` used to fail — `(Err (IndexError "out of bounds"))`
needed boxing (IndexError is a real, non-pointer struct), but neither function's own signature
carried an `Arena` parameter to box into at all. Resolved the same way `reshape` (below)/
`net/http.prn`'s `serve`/`string.prn`'s `parse-i32` already were: an explicit `dest : Arena @
Region` parameter added to both. This is a real, accepted cost of this language's own "no ambient
arenas anywhere" design (see `current-arena`'s own rejection elsewhere in this doc) — a read-only
accessor now takes an Arena solely to be able to report "out of bounds" — not a static/singleton
error-value convention, which would be a real, separate, un-attempted design direction if this
cost is ever judged too high. Both functions gcc-verified clean in isolation (isolated test file,
since the full `array.prn` itself hits a separate, unrelated, pre-existing gap further down —
`elementwise`/`add`/`mul-elementwise`'s own `fn` lambda-literal arguments, "unsupported expression
form," not yet designed at all).

**Real gap closed (2026-08-21)**: the `fn` lambda-literal gap named just above is now fixed —
`emit_expr()` generates a real, addressable, file-scope `static` C function per lambda literal
(`g_lambda_helpers`, the same real "can't emit a function DEFINITION inline at an expression's own
call site" shape `g_box_helpers`/`ensure_box_helper()` already established), with the call site
itself just referencing that function's own name — a real C function name already IS a valid
function-pointer value. Real, deliberately narrow scope, matching this language's own "no ambient
anything, explicit everywhere" convention: every lambda param needs an explicit `(name : Type)`
annotation (VS0 has no type inference at all, and this emitter has no expected-type context
threading into `emit_expr` either) — `add`/`mul-elementwise`'s own `(fn [x y] ...)` rewritten to
`(fn [(x : F64) (y : F64)] ...)` to match. No real closures either: the generated helper is a
genuine top-level `static` function, which — same as any hand-written C function — can't see the
enclosing PARENA function's own locals; an attempted capture fails honestly at the gcc stage
("use of undeclared identifier"), not silently miscompiled. Real, self-caught bug along the way:
the fix was first placed AFTER the generic symbol-headed-call dispatch in `emit_expr`, which
matches ANY symbol-headed list including `fn` and unconditionally mangled it into a bogus call to
a never-defined `fn(...)` C function — the new code was unreachable dead code until moved above
that catch-all. Verified gcc-clean AND at real runtime (a standalone harness calling the generated
functions directly, confirming `3+4=7`/`3*4=12` through the generated lambda, not just a clean
compile).

**Real, NOT-yet-fixed gaps found past this point, `elementwise`/`add`/`mul-elementwise`'s own,
separate from the lambda-literal gap just closed**: the full `array.prn` still doesn't compile
end to end. Three further, genuinely separate issues, found compiling past the now-fixed line:
(1) `same-shape?` calls `vec-eq?`, which has no real runtime implementation anywhere
(`parena_runtime.h` has no `vec_eq_`) — a real, unstarted Vec-equality feature. (2) `(not ...)` —
`elementwise`'s own `(if (not (same-shape? a b)) ...)` — isn't a known operator to
`binop_c_symbol()`, so it falls through to `emit_call()` and mangles into a bogus call to a
never-defined `not(...)` C function; VS0's own unary-`not` support doesn't exist yet (`(not x)`,
distinct from `!`/`&mut`'s own reference-marker meaning, which is real, separate syntax already
handled elsewhere). (3) `elementwise`'s own `(vec/push! &out (op ...))` — pushing a first-class
function CALL's own return value onto a Vec — doesn't get scalar-boxed even though `op`'s real
return type is `F64`/`double`: the boxing decision in `emit_call()`'s own argument loop only fires
when the pushed value's `arg_type` (from `emit_expr`) is literally the string `"int"`/`"double"`,
but a first-class call through a `(Fn ..)`-typed value (the `"((expr) arg1 arg2 ...)"` branch in
`emit_expr`) always reports `"void *"` as its own out_type — the same real, honest "no function-
signature table for indirect calls" limitation that branch's own header comment already names.
None of these three are attempted here — flagged, not silently worked around.

**All three real gaps closed (2026-08-21)**: `array.prn` now compiles end to end,
`gcc -Wall -Wextra -pedantic -Werror` clean, no exceptions. (1) `vec-eq?`: a generated,
per-scalar-element-type comparison helper (`static inline int Type_vec_eq(Vec *, Vec *)`), the
same "compiler generates a per-type helper, deduped" shape `g_box_helpers` already established —
found via the same `g_vec_elem_hints` registry `vec_get`'s own element-type reporting already
reads. A non-scalar (pointer-representable) element type is real, separate, un-attempted work,
reported as an honest compiler error rather than a real-but-possibly-wrong pointer comparison.
(2) `(not x)`: emits as a real C `(!(...))` expression, checked in `emit_expr` before the generic
symbol-headed-call dispatch (the same placement fix the `fn`-literal gap above needed). (3) the
indirect-call boxing gap: `emit_call()`'s own generic "void *" fallback now first checks whether
the callee is a scope-bound local whose own resolved C type is a function-pointer shape (`"RetType
(*)(ArgTypes)"`) and, if so, reports the real return type extracted from it — letting `vec_push_`'s
existing scalar-boxing decision see a real `"double"` instead of the generic guess.

**A fourth, genuinely separate bug found by real RUNTIME verification, not a compile check**
(2026-08-21): getting `array.prn` to compile clean was not the same as getting it CORRECT — a real
harness calling `zeros`/`set!`/`get`/`add` end to end found every summed value landing on the same
slot instead of each cell's own real value. Root cause was in `strides-for`'s own source, not the
compiler: computing `stride[i] = product(shape[i+1:])` genuinely has to walk dimensions
right-to-left, but the old body pushed each computed stride straight onto the result Vec in that
same right-to-left order — Vec has no insert-at-front, only append, so the result ended up
`[stride[n-1], ..., stride[0]]`, backwards from what `flat-index`'s own `(vec/get strides i)`
expects. Fixed with a real reformulation (not a two-pass reverse): since `stride[i-1] = shape[i] *
stride[i]`, walking `i` forward from 0 with `running` seeded at `product(shape)` and divided by
`shape[i]` at each step yields each `stride[i]` directly, in the correct order, on the first pass.
A first attempt at a two-pass reverse-then-reread fix hit two SEPARATE, real, still-open compiler
gaps instead — flagged here rather than fixed, since the single-pass reformulation above sidesteps
both cleanly: (a) two sibling, non-nested `loop` forms in the same function both declaring a C
local named `i` at the same block scope collide (`redefinition of 'i'`) — this emitter doesn't
currently scope each loop's own C declarations to avoid that; (b) `vec/get` on a plain `let`-bound
local Vec (no recorded `g_vec_elem_hints` entry outside a typed parameter/struct-field) falls back
to a raw `void *`, which `deref` then tries to dereference directly — invalid C. Verified not just
gcc-clean but numerically correct at real runtime: a standalone harness building 2×3 `NDArray`s,
running `set!`/`get`/`add`/`mul-elementwise`/`reshape`/`same-shape?` end to end, confirms every
real expected value, not just a clean compile.

**`linalg` real progress and a real, significant, NOT-yet-fixed gap found (2026-08-21)**:
gcc-verifying `matmul`/`transpose`/`dot` surfaced three real, separate things.

(1) **Real emitter gap closed**: `[e1 e2 ...]` — a Vec LITERAL used directly as a value (both
`matmul`'s own `(array/zeros [a-rows b-cols] dest)` and every `[i j]` index literal) — had no
value-position handling anywhere in `emit_expr` at all (`NODE_VEC` only had PARAMETER-list
handling), an honest "unsupported expression form." Fixed via `g_veclit_helpers`, the same real
"compiler generates a helper function" architecture `g_box_helpers`/`g_lambda_helpers`/
`g_veceq_helpers` already established: one fresh, addressable `static` C function per literal
(no dedup — two literals at different call sites aren't interchangeable) that allocates via
`vec_new(dest)` and pushes each element, boxing I32/F64 scalars the same way `vec/push!` already
does. The Arena is found via the same `find_dest_arena()` scope search Ok/Err/Some's own boxing
already uses.

(2) **Real emitter gap closed**: `unwrap` — real call sites in `linalg.prn`
(`(unwrap (array/get a idx))`), `ringo.prn`, and `nn.prn` (`(unwrap (stats/min data))`) — was never
defined anywhere. Real Rust-style `.unwrap()` semantics: aborts with a real stderr message on
Err/None (`result_unwrap_check`/`option_unwrap_check`, two new `parena_runtime.h` helpers), unboxes
the payload otherwise. The one real design constraint: VS0 has no generics, so a `Result`/`Option`'s
own payload type is erased everywhere *except* at a known `defn`'s own registration — `unwrap` is
therefore scoped to a DIRECT call to a known, already-registered top-level function (the exact real
shape every actual call site uses), not an arbitrary expression; `g_defn_return_types` grew a
`payload_type` field (resolved once, at the same two spots the return type itself already is)
purely to support this.

(3) **Real, significant, NOT-yet-fixed gap found via real runtime verification, not a compile
check** — the exact same "compiling clean isn't the same as being correct" lesson `strides-for`
already taught this same session: a harness computing a real 2×3 matmul against known values got
`C[0][0]` right and every other cell silently wrong (0). Root cause, found by inspecting the
generated C directly: `(loop [i 0] ...)`-style loop variables are declared as C `double` — not
`int` — because a bare integer literal like `0` always reports its own type as `"double"`
(`NODE_NUMBER`'s own emit_expr case, documented as "VS0 has no int-vs-float distinction yet — a
real, honest simplification," a whole-language, deliberate tradeoff, not a bug in itself). That's
silently fine for arithmetic and comparisons (C's own usual conversions paper over it) but genuinely
wrong the moment such a loop variable is BOXED into a Vec meant to hold `I32` values (e.g. as an
array index, via the new `g_veclit_helpers` above): it gets `vec_box_f64`'d (8-byte double), then
read back elsewhere via `flat-index`'s own `(int *)`-cast `deref` — reinterpreting 4 of those 8
bytes as a raw `int`, real memory-level type confusion, not merely "wrong value." **Deliberately
NOT fixed here**: the real fix touches loop-variable (or number-literal) type inference broadly —
a genuinely cross-cutting change with real regression risk across all ~51 real `(loop [...] ...)`
call sites in this stdlib and everything this session already gcc/runtime-verified, not a narrow,
contained fix like every other gap this pass closed. `matmul`/`transpose` compile
`gcc -Wall -Wextra -pedantic -Werror` clean (the `array/get`/`array/set!` call sites were updated
to pass their own new `dest` argument, a real, separate, necessary fix, kept) but are **not**
verified numerically correct and should not be treated as done — `dot` (verified: real
`{1,2,3}·{4,5,6} = 32`, no index-Vec construction involved) is the one function in this file
confirmed both gcc-clean and correct.

**Update 2026-09-08 — FIXED.** Founder: "can we fix the loop-variable I32 boxing bug?" The real,
cross-cutting fix landed (see this file's own dedicated section below) — `matmul`/`transpose` are
now BOTH verified numerically correct: `make test-linalg-matmul`, a genuine 2×3 × 3×2 matrix
product and a transpose, checked against real, hand-computed values, not just a clean compile.
One additional, separate bug was found and fixed the same day along the way: `array.prn`'s own
`strides-for` computes each stride via real division (mathematically always exact, since a stride
is a suffix product of integer shape dimensions), and the main fix's own first-draft safety-net
check couldn't resolve an interior `let`-bound recur value's type (a scope-threading bug in the
check itself), so it conservatively kept `strides-for`'s own accumulator `double` even after the
main fix — fixed by giving that check's own `let` handling a properly-scoped child `EmitScope`.

Founder: "and pandas build pandas into the standard library." The one real thing that makes
pandas a different tool from numpy, not just numpy-with-more-functions: **heterogeneous, labeled,
tabular data** — a `DataFrame` column can be numbers or strings, columns have names, rows aren't
just an unlabeled index. That's the actual design constraint this package has to satisfy, not the
several hundred methods pandas' own `DataFrame` class accumulated over a decade.

```clojure
(defenum Column
  (NumericCol (data : NDArray @ Region))
  (StringCol  (data : (Vec String) @ Region)))

(defstruct DataFrame
  (columns : (Vec Column) @ Region)
  (column-names : (Vec String) @ Region)
  (row-count : I32))

(defn read-csv [(path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result DataFrame IoError) @ Region)
(defn column [(df : &DataFrame) (name : String @ :region/scratch)]
  : (Result (&Column) ColumnNotFoundError))
(defn select [(df : &DataFrame) (names : (Vec String) @ :region/scratch) (dest : Arena @ Region)]
  : (Result DataFrame ColumnNotFoundError) @ Region)
(defn filter [(df : &DataFrame) (pred : (Fn [I32] Bool)) (dest : Arena @ Region)]
  : DataFrame @ Region)
(defn group-by [(df : &DataFrame) (name : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result (Vec DataFrame) ColumnNotFoundError) @ Region)
```

Deliberately **not** included: `merge`/`join` (real, needed eventually, but a genuinely bigger
design question — pandas' own join semantics are notoriously subtle around index alignment and
NaN handling — left for whoever actually needs cross-DataFrame joins to ground against a real use
case), pivot tables, and time-series-specific indexing (pandas' `DatetimeIndex` machinery is close
to its own subsystem, not a `dataframe`-package afterthought). `read-csv` is included because it's
the one I/O path every real pandas program starts from — without it this package can't even be
exercised by a real `.prn` program, the same "would be write-only without it" reasoning `buffer`'s
own `get-data` used above.

**Same honest limitation as `array`/`linalg`/`stats`**: a real fast CSV parser and a real
columnar-scan `filter`/`group-by` implementation are both genuine engineering, not specified by
the signatures above — flagged, not resolved here.

**`column` gcc-clean, `select` blocked on a new, real, deeper gap (2026-08-21)**: `column`'s own
`(Err (ColumnNotFoundError name))` needed the same real `dest : Arena @ Region` fix `array.prn`'s
own `get`/`set!` already had — closed the same way, `ColumnNotFoundError` itself defined (the same
real missing-definition class already closed elsewhere). A real, separate, previously undocumented
**general control-flow gap closed along the way**: `select`'s own `(return (Err e))` — bailing the
whole function early from inside a `loop`'s own `match` clause on the first error, not just this
one iteration — used `return`, found genuinely never implemented anywhere (`firefly.prn`'s own
header comment already names this as a known missing primitive). Real, and simpler than it first
looks: a plain C `return` statement already exits the enclosing function immediately regardless of
loop-nesting depth — normal C semantics, no propagation logic needed (unlike `recur`, which
genuinely does need one, since a PARENA `loop` is a real C `while(1)`, not a native early-exit
target). Verified both gcc-clean and correct at real runtime (a harness confirming the early-return
path fires exactly when expected, and the fall-through path still completes the whole loop when it
doesn't).

**`column` now real, gcc-clean, AND runtime-verified; `select` still blocked, now on a THIRD, real,
separate gap (2026-08-21, continued)**: the pointer-representable-Vec-element investigation above
led to two real, general, self-caught emitter bugs, both now fixed:

1. **The single-token `&name` form's own hint lookup never matched its own registration key.**
   `vec_call_target_hint()`'s own `&`-unwrap only ever handled the two-SIBLING-NODE `& (expr)` form
   (e.g. `&(get-field a :data)`) — the far more common single-TOKEN `&name` form (no space, e.g.
   `&names`/`&v`/`&exps`) fell through to the generic `emit_expr()` call instead, which has its
   OWN, separate, unrelated real handling for a bare `&x` token — returning `"&(%s)"`-wrapped text
   (e.g. `"&(names)"`) as the lookup key, a real, different string than the plain `"names"` a hint
   was ever actually REGISTERED under. The lookup silently asked the hint table the wrong question
   — not because no hint existed, but because the key never matched — so `(vec/get &names i)`
   always missed its own real, correctly-registered hint. This bug predates today entirely; it
   simply never got exercised by any single-token `&name`-shaped `vec/get` call site this session
   had already gcc-verified (every one so far used either the two-node form or no `&` at all, the
   Vec already being a reference).

2. **`vec_get`'s own hint-informed cast added a wrong extra level of pointer indirection for a
   pointer-representable element.** A scalar (I32/F64) element is genuinely boxed (`vec_box_i32`/
   `vec_box_f64`), so the Vec's own stored item IS a pointer to an arena-allocated cell — casting to
   `"ElemType *"` and `deref`-ing it back is correct. A pointer-representable element (String ->
   `char *`, or any registered struct/enum) is NEVER boxed at all (`is_boxable_struct`'s own check
   explicitly excludes anything already ending in `'*'`, "already directly usable as `void *`") —
   the Vec's own stored item genuinely IS the raw pointer itself, so the old, uniform `"%s *"`
   formula silently added a SECOND, wrong level of indirection (`"char * *"`), producing a real,
   invalid cast — the deeper root cause behind the `select`-blocking error reported previously.
   Fixed: `vec_get`'s own reported type is now `hint->elem_type` directly when that type is already
   a pointer, no extra `" *"` — the correct, matching cast for a value that was never boxed. Real,
   deliberate consequence: `deref` on such a value now fails HONESTLY (a real, correct type
   mismatch — dereferencing an already-final `char *` gives a single `char`, not the string), rather
   than silently emitting invalid C. `column`'s own real source updated to match (String reads used
   directly, no `deref`) and re-verified both gcc-clean and correct at real runtime (found/not-found
   cases, confirmed against a real `DataFrame`).

**`select` now real, gcc-clean, AND runtime-verified too — the third AND a fourth gap, both closed
(2026-08-21, continued)**: past both fixes above, `select` hit a genuinely THIRD, separate gap:
`resolve_declared_type()` didn't understand a parenthesized `(&Type)` reference nested inside a
`Result`/`Option`'s own payload-type slot (`column`'s own real return type is `(Result (&Column)
ColumnNotFoundError)`), so the real, general extension added earlier this session (`unwrap`'s own
payload-type lookup, generalized so a `match` on a direct call to a known function can type an
`Ok`/`Some` clause's own bound value the identical way) couldn't resolve `column`'s own payload type
either, and `col` inside `select`'s own match clause stayed a generic `void *`. **Fixed**: when
`resolve_declared_type()` receives a `NODE_LIST` holding exactly one child that's itself a
single-token `&Type` symbol, the parens are redundant — it now just recurses into itself on the
inner symbol, reusing the already-correct real logic the bare (unparenthesized) `&Type` case
already has, rather than duplicating it.

That fix alone still weren't enough — surfaced a real, FOURTH, separate, self-caught bug: `select`'s
own `Ok` clause body is `(do (vec/push! ...) (vec/push! ...))`, a real, honest `void`-typed tail
(`vec_push_` is one of the few runtime calls this emitter tracks as genuinely returning C `void`).
`emit_match_clause_body`'s own plain-value fallback used to unconditionally ASSIGN a clause's value
into `result_var` — real, invalid C the instant that value is `void` ("void value not ignored as it
ought to be"). Fixing that alone surfaced a second layer of the same problem: `result_var` itself
used to be DECLARED with the literal type `"void"` in this case, and C simply has no valid `void
result_var;` declaration at all ("declared void") — a real, KNOWN type that just isn't declarable as
a local variable, distinct from the separate "genuinely unknown type" (`NULL`) case already handled.
Both fixed: a void-typed clause value is now emitted as a bare `(void)(...)` statement instead of an
assignment (never touching `result_var` at all), and `result_var`'s own declaration uses a real,
valid, inert placeholder type (`int`) instead of the undeclarable literal `"void"` whenever the
clause's own real type is void — the same fix applied to both `emit_match_core`'s own real body and
`emit_match`'s own top-level return-mode handling (a `void`-typed match, like a `void`-typed loop,
now correctly falls off the end of its own enclosing function rather than attempting a `return`).

`select` is now fully verified: a real harness selecting a real multi-column subset (confirming
correct column values AND correct name ordering) and confirming the real `Err` path fires for an
unknown column name, both via the real, compiled `select` function, not a hand-written equivalent.

### `nn` / `tokenizer` / `sort` — grounded in porting `gpt2-alpine-c`

Founder: "add any more stdlib you can think of that would be needed to port gpt2alpinec." Not
speculative — read the real source (`/home/fatbaby/gpt2-alpine-c/src/`) rather than guessing what
a GPT-2 inference engine needs. It's a small, real C program: `gpt2.c`'s `gpt2_model_forward`
(the transformer forward pass) calls three static helpers by name — `layernorm`, `gelu_inplace`,
`softmax_inplace` — plus raw matmuls that `linalg` above already covers; `tokenizer.c` has
`tokenizer_load`/`gpt2_encode`/`gpt2_decode` (a real BPE-style tokenizer); `archetype.c` calls
`qsort` with a comparator for top-N ranking (the sampling-time top-k selection every GPT-2-style
decoder needs). Three small packages, matching those three real needs exactly — nothing extra.

**`nn`** — depends on `array` only, three primitives, not a full deep-learning framework:

```clojure
(defn layernorm [(x : &NDArray) (weight : &NDArray) (bias : &NDArray) (dest : Arena @ Region)]
  : (Result NDArray ShapeError) @ Region)
(defn gelu [(x : &NDArray) (dest : Arena @ Region)] : NDArray @ Region)
(defn softmax [(x : &NDArray) (dest : Arena @ Region)] : NDArray @ Region)
```

Deliberately **not** an `attention` or `transformer-block` function — `gpt2_model_forward` itself
composes attention from matmuls (`linalg/matmul`) + `softmax` + `layernorm`, not a single fused
call, and that composition is exactly the shape worth preserving: a program *using* `nn` builds
its own attention out of these primitives, the same way it's expected to build its own model
architecture. Baking "attention" in as one opaque stdlib call would hide the actual computation a
`gpt2-alpine-c` port needs to be honest about.

**Fully real, gcc-clean, AND runtime-verified (2026-08-21)** — every function in this file
(`layernorm`/`gelu`/`softmax`/`relu`/`leaky-relu`/`sigmoid`/`tanh-activation`) compiles
`gcc -Wall -Wextra -pedantic -Werror` clean and produces correct real numbers, confirmed against
independently-computed reference values (`relu`/`leaky-relu` against hand-picked inputs;
`sigmoid`/`tanh-activation`/`gelu` against libm's own `exp`/`tanh`; `softmax` against its own real
invariant, output summing to 1.0; `layernorm` against a hand-computed mean/variance/normalize).

Real, new gaps closed getting here, none specific to this file: (1) `exp`/`tanh` needed real
definitions — added as `exp-of`/`tanh-of`, real, deliberate `#target` FFI wrapping libm (founder,
real-time, this same session: "use your escape hatch when u need to" — unlike `stats/sqrt-of`, a
real exp/tanh implementation is genuine, separate numerical work, not a same-pass reference
formula worth hand-rolling). Named with the `-of` suffix, not the more obvious bare `exp`/`tanh`,
for the identical real reason `sqrt-of` already isn't bare `sqrt` — both are real gcc builtins,
and a same-named PARENA function's own forward declaration collides with gcc's own built-in
knowledge of them. Every generated file now unconditionally includes `<math.h>` (the same real,
honest tradeoff already made for `<stdint.h>`/`<stdlib.h>`). (2) `leaky-relu`'s own original
design captured its own `alpha` parameter inside an inline `fn` literal — a real closure, which
this session's own non-capturing `fn`-literal support can't express (the same real redesign
`firefly/ladybug.prn`'s own `equal`/`be-close-to` needed earlier this same session) — rewritten as
a real, separate, named `leaky-relu-fn` helper taking `alpha` explicitly, with `leaky-relu` itself
keeping its own real per-element loop (no closures anywhere means no real partial application
either, so it can't route through `map-elementwise` the way `sigmoid`/`tanh-activation` do). (3)
`softmax`'s own original body nested a `loop` directly inside a `let` binding value position (`(let
[total (loop ...)] ...)`) — the same real, still-open "loop as an arbitrary sub-expression" gap
`stats/std`'s own `sum-of-squares` extraction already worked around earlier this session; worked
around here the identical way, via two real, separate helper functions (`sum-vec`/
`divide-vec-by`) whose own tail position IS the loop directly. Those two helpers also incidentally
worked around a SECOND, real, separate, still-open gap while at it: `vec/get` on a plain
`let`-bound local Vec (no recorded element-type hint) falls back to a raw `void *`, which `deref`
then can't safely dereference — routing every real read of `softmax`'s own `exps` local through a
genuine `&(Vec F64)` PARAMETER (which DOES get a real hint) sidesteps it entirely. (4) a real,
general `vec_push_` boxing-decision bug self-caught along the way: a value's own reported type can
genuinely be the bare string `"void"` (an honest side effect of gap (3) above, before the
workaround), which the newly-generalized struct-boxing logic (see `firefly`'s own STDLIB.md entry)
briefly, wrongly treated as a boxable struct type, generating invalid C (`static inline void
*void_box(Arena *dest, void v)`) — excluded now, a narrow, defensive fix, not a fix for gap (3)
itself.

**`tokenizer`** — a real, stateful BPE tokenizer, matching `tokenizer_load`/`gpt2_encode`/
`gpt2_decode`'s own three-function shape exactly:

```clojure
(defn load [(vocab-path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Tokenizer IoError) @ Region)
(defn encode [(!t : &Tokenizer) (text : String @ Region) (dest : Arena @ Region)]
  : (Result (Vec I32) TokenizeError) @ Region)
(defn decode [(!t : &Tokenizer) (ids : &(Vec I32)) (dest : Arena @ Region)]
  : (Result String TokenizeError) @ Region)
```

Unlike the source's own `tokenizer_load`/`tokenizer_free` pair (a global, process-lifetime
singleton — real C, but exactly the kind of hidden global state region typing exists to avoid), a
`Tokenizer` here is a real value with its own region, loaded once and passed explicitly to
`encode`/`decode` — no separate `free` function needed, since it's just an arena allocation like
everything else, reclaimed when its region ends.

**`sort`** — depends on nothing, generic over any `Vec`, grounded in `archetype.c`'s real
`qsort(sorted, ARCH_COUNT, sizeof(ArchetypeScore), score_cmp)` top-N-ranking use, which is exactly
what GPT-2-style sampling's top-k/top-p selection needs at generation time:

```clojure
(defn sort-by [(v : &mut (Vec T)) (cmp : (Fn [T T] I32))])
(defn top-k [(v : &(Vec T)) (k : I32) (cmp : (Fn [T T] I32)) (dest : Arena @ Region)]
  : (Vec T) @ Region)
```

Generic over `T` (not `NDArray`-specific) since `archetype.c`'s own comparator sorts a struct
(`ArchetypeScore`), not raw floats — a `sort` package tied to `array` would have been narrower
than the real C code it's meant to replace.

### `gfd` — the GFD mod-surface binding, VS0 planning pass

Founder: "add any mor stdlib we think we will need for the vs0 of the mod api for GFD look at
that northstar do any planning necessary and add some docs." This section is that planning pass,
grounded in `GoblinFoxDragon/docs2/MOD_SURFACE_NORTHSTAR.md` (read in full, not skimmed) and the
real, already-running EduScript binding layer it names as the closest existing precedent — not a
green-field design.

**The real precedent, checked directly**: `packages/education/edu_bindings.c`'s builtin table —
`set_switch`/`is_switch_on`, `open_gate`/`close_gate`, `raise_bridge`, `stabilize_portal`/
`open_portal`, `move_crate`/`stop_crate`/`set_crate_speed`, `mark_enemy`/`slow_enemy`,
`spawn_prop`, `set_entity_pos`/`set_entity_vel`, `query_grounded`, `mark_quest_complete`/
`get_quest_state`, `print`/`show_message`, `scan_gate`/`scan_portal`/`scan_enemy_count` — is a
real, working, already-shipped C-style FFI table (flat function names, int-only args, dispatched
through `edu_binding_call(EduWorldState *world, ...)`). It runs today in `apps/lobby`'s
"Architect's Orb" terminal. `gfd` below is that same shape, upgraded to PARENA's actual type
system (real structs/enums/regions instead of raw ints) — not a reinvention of what world-object
scripting should look like, a direct port of a pattern that's already proven to work.

**Real, still-open blocker, not glossed over**: `apps2/battlegrounds_gui` (the FPS "edu edition"
client the founder specifically prioritized, per that northstar's own §1) has **zero** plugin/
mod/script-loading mechanism today — this section designs the PARENA-side function signatures a
future binding layer would expose; it does not build that loading mechanism, which is real,
separate, unstarted work on the GFD side, not a PARENA-side gap.

```clojure
(defenum WorldObjectKind (Gate) (Bridge) (Portal) (Switch) (Crate) (Prop))

(defn set-switch    [(id : I32) (on : Bool)] : (Result Unit WorldError))
(defn open-gate     [(id : I32)] : (Result Unit WorldError))
(defn raise-bridge   [(id : I32)] : (Result Unit WorldError))
(defn spawn-prop     [(kind : String @ :region/scratch) (x : F64) (y : F64) (z : F64)]
  : (Result I32 WorldError))
(defn set-entity-pos [(id : I32) (x : F64) (y : F64) (z : F64)] : (Result Unit WorldError))
(defn query-grounded [(id : I32)] : Bool)
```

**Solidity / destructibility** (NORTHSTAR §4's "solid buildings ~80% collidable" +
"destructible-environments engine" — the latter explicitly meant to share one real system with
`/home/fatbaby/skateboard/NORTHSTAR.md`'s own mesh-based damage/reveal design, not become a
second parallel implementation):

```clojure
(defn set-solid       [(prop-type : String @ :region/scratch) (solid : Bool)] : (Result Unit WorldError))
(defn breach          [(prop-id : I32) (impact-x : F64) (impact-y : F64) (impact-z : F64)]
  : (Result Unit WorldError))     ; opens a real mesh-based damage/reveal state, per skateboard's own spec
(defn is-breached      [(prop-id : I32)] : Bool)
```

**Skate-culture surfaces** (NORTHSTAR §4's own citation of `skateboard/NORTHSTAR.md`'s "the city
itself is the skatepark" — grindable/ollie-able as a per-surface-type property, not a hardcoded
mesh list):

```clojure
(defn set-grindable [(surface-type : String @ :region/scratch) (grindable : Bool)]
  : (Result Unit WorldError))
(defn set-ollieable  [(surface-type : String @ :region/scratch) (ollieable : Bool)]
  : (Result Unit WorldError))
```

**Faction hooks** (NORTHSTAR §4's own citation of GTA7's real, already-shipped
`FactionManager.java` — `join(player, faction)`/`reputation(playerId)`/
`addRep(playerId, amount)` checked directly — same shape, not a bespoke GFD-only system):

```clojure
(defn faction-join     [(player-id : I32) (faction : String @ :region/scratch)] : (Result Unit WorldError))
(defn faction-rep      [(player-id : I32)] : I32)
(defn faction-add-rep  [(player-id : I32) (amount : I32)] : (Result Unit WorldError))
```

**METALVERSE terminal panels** (NORTHSTAR §4a — spawn a world-anchored typed panel showing a
ticker chart or news feed, backed by FatBaby's real, already-live `signalapi` on `:9091`):

```clojure
(defenum PanelKind (TickerChart (ticker : String @ Region)) (NewsFeed))
(defn spawn-panel [(kind : PanelKind) (x : F64) (y : F64) (z : F64)] : (Result I32 WorldError))
```

**`gfd/browser` — a real modern web browser panel, FFI-bound to a real embeddable engine**:
founder: "so we are going to build a plugin to GGD that introduces a web browser so add any
primatives needed to build a modern web browser" → resolved via AskUserQuestion to "FFI-bind a
real embeddable engine." A modern browser (HTML/CSS parsing, layout, a JS engine, networking,
sandboxing) is Chromium/WebKit-scale — genuinely one of the most complex software artifacts that
exists, so this section designs the PARENA-facing call surface over a real, existing embeddable
engine (most plausibly Chromium Embedded Framework, the standard real choice for rendering live
web content to an off-screen texture inside a native/game app — Ultralight or WebKitGTK are
lighter real alternatives), not a native HTML/CSS/JS implementation:

```clojure
(defn create-webview [(url : String @ :region/scratch) (w : I32) (h : I32) (dest : Arena @ Region)]
  : (Result WebView BrowserError) @ Region)
(defn navigate       [(!wv : &mut WebView) (url : String @ :region/scratch)] : (Result Unit BrowserError))
(defn render-to-texture [(!wv : &mut WebView)] : &(Vec U8))   ; raw RGBA framebuffer, feeds spawn-panel's own world-anchored panel
(defn inject-js       [(!wv : &mut WebView) (script : String @ Region)] : (Result JsValue BrowserError))
(defn handle-input     [(!wv : &mut WebView) (event : Event)] : Unit)   ; mouse/keyboard forwarded from sdl2/poll-event
(defn destroy-webview [(!wv : WebView)] : Unit)
```

**Real security consideration, stated plainly rather than glossed over**: this renders arbitrary
web content (real HTML/CSS/JS execution) inside a live, multiplayer community server
(EINHORN_SURVIVAL/GTA7's own real player base) — a genuinely different risk profile from every
other `gfd` binding above, which only ever touch pre-defined world-object types. Real engines
(CEF included) run their renderer in a separate, sandboxed process for exactly this reason; the
GFD-side question of which URLs a `create-webview` call is even allowed to load (open web vs. an
allowlist) is real, unresolved policy work, not a PARENA-stdlib question this section answers.

**Explicitly not resolved by this planning pass** — same open questions `MOD_SURFACE_NORTHSTAR.md`
§6 itself lists, not silently answered here: whether EduScript's arrays/functions gap needs
closing regardless of PARENA's own progress (moot if PARENA is the chosen path, still real if
not), how a `gfd` binding layer actually loads/sandboxes untrusted mod scripts inside
`apps2/battlegrounds_gui` (a real security/stability question, zero design here), and whether
`gfd` should be one flat package or split further once real usage exists to ground that call —
matching every other "don't split packages speculatively" decision already made in this document.

### `regex/*` + `grep`/`sed`/`awk` — pattern matching and the classic Unix text tools built on it

Founder: "also ensure we have like elite elite elite level regex in the stdlib" → "maybe we
implement all the different regex types" → "as different packages" → "like perl should be
jealous" → "sed awk grep" → "in the stdlib" → "and beyond" → "and add dependencies you need for
all these asks as std libs themselves." Unlike every stdlib section above, there's no internal
repo call site to ground this against — no code in this monorepo does real regex matching today.
The grounding here is real prior art in how production regex engines are actually built, not
internal call sites: **"all the different regex types" is a real, well-known engineering
distinction**, not marketing — a backtracking engine (Perl/PCRE) and a guaranteed-linear-time
engine (RE2/Go's `regexp`) solve different problems and neither one subsumes the other, so "elite
elite elite" means shipping *both*, honestly, as separate packages, not one package pretending to
be both.

**`regex/syntax`** — the dependency every engine below needs: parses pattern *text* into a shared
AST once, so `regex/nfa` and `regex/pcre` don't each hand-roll their own parser for the ~90% of
syntax (literals, `.`, `*`/`+`/`?`, `[...]` classes, `\d`/`\w`/`\s`, alternation, groups) that's
identical between them — real precedent: Rust's own `regex` crate splits exactly this way
(`regex-syntax` parses once, `regex-automata`/backtracking backends consume the same AST). This is
the "dependency you need for these asks as its own std lib" pattern applied to regex itself, one
level down.

```clojure
(defn parse [(pattern : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result PatternAst SyntaxError) @ Region)
```

**`regex/nfa`** — Thompson-construction NFA compiled to a Pike's-VM bytecode, run breadth-first
over all live threads at once (Russ Cox, "Regular Expression Matching Can Be Simple And Fast" —
the same technique RE2 and Go's `regexp` package ship in production). **Guaranteed** `O(len(text)
* len(pattern))` worst case — no catastrophic backtracking, ever, by construction, because there
is no backtracking. The trade-off, stated plainly and not glossed over: this rules out
backreferences and lookaround, which are fundamentally backtracking features (the NFA has no
notion of "what did group 1 already capture" or "what comes before this position" while running
all threads in lockstep) — this is the *safe default* engine, not the full-featured one.

```clojure
(defn compile   [(pattern : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Regex SyntaxError) @ Region)
(defn is-match  [(re : &Regex) (text : String @ Region)] : Bool)
(defn find      [(re : &Regex) (text : String @ Region)] : (Option Match))
(defn find-all  [(re : &Regex) (text : String @ Region) (dest : Arena @ Region)]
  : (Vec Match) @ Region)

(defstruct Match
  (start  : I32)
  (end    : I32)
  (groups : (Vec (Option (I32 I32))) @ Region))
```

**`regex/pcre`** — the "Perl should be jealous" ask, literally: a real backtracking VM with the
full Perl/PCRE2 feature set the NFA engine above structurally cannot support — named captures
(`(?<name>...)`), backreferences (`\1`, `\k<name>`), lookahead/lookbehind (`(?=...)`/`(?!...)`/
`(?<=...)`/`(?<!...)`), atomic groups (`(?>...)`), possessive quantifiers (`*+`/`++`/`?+`), and
non-greedy quantifiers (`*?`/`+?`). Honest limitation stated up front, not discovered later:
backtracking engines are worst-case exponential (classic ReDoS: `(a+)+b` against a long non-
matching string) — real engines don't pretend otherwise, they cap it. PCRE2 itself ships a
match-limit/depth-limit safety valve for exactly this reason; `compile` below takes the same kind
of budget rather than shipping an engine that can hang a process on attacker-controlled input.

```clojure
(defn compile  [(pattern : String @ :region/scratch) (budget : MatchBudget) (dest : Arena @ Region)]
  : (Result Regex SyntaxError) @ Region)
(defn is-match [(re : &Regex) (text : String @ Region)] : (Result Bool BudgetExceededError))
(defn find     [(re : &Regex) (text : String @ Region)] : (Result (Option Match) BudgetExceededError))
(defn find-all [(re : &Regex) (text : String @ Region) (dest : Arena @ Region)]
  : (Result (Vec Match) BudgetExceededError) @ Region)
(defn replace  [(re : &Regex) (text : String @ Region) (replacement : String @ Region) (dest : Arena @ Region)]
  : String @ Region)   ; replacement supports $1/$name backreferences into captured groups
```

**`regex/posix`** — BRE/ERE compatibility, kept as its own package because POSIX match semantics
are a genuinely different rule, not a syntax dialect switch: POSIX mandates **leftmost-longest**
matching (the overall match is the longest one starting at the earliest position, full stop),
where Perl/PCRE and the NFA engine above are both **leftmost-first** (first alternative that
matches wins, `a|ab` against `"ab"` matches `"a"`). Conflating these under one `compile` flag
would silently change match results depending on flag state — a real correctness hazard, hence a
separate package.

```clojure
(defenum PosixFlavor (BRE) (ERE))
(defn compile [(pattern : String @ :region/scratch) (flavor : PosixFlavor) (dest : Arena @ Region)]
  : (Result Regex SyntaxError) @ Region)
```

**`regex/glob`** — shell-style glob (`*`, `?`, `[...]`, `{a,b}` brace expansion), deliberately
*not* built on `regex/syntax` — glob is a different, much smaller grammar (no alternation-via-`|`,
no quantifiers, no capture groups) and translating it through a full regex AST would be more
machinery than the problem needs, same "don't over-generalize" judgment `sort`'s `Vec`-generic
design used above.

```clojure
(defn matches [(pattern : String @ :region/scratch) (path : String @ Region)] : Bool)
```

**Real VS0 emitter gap found and fixed compiling this file's own real implementation (2026-08-21)**:
`glob-match`'s whole body is a `cond` (`(cond (test1 result1) (test2 result2) ... (true default))`)
— Lisp's own classic multi-clause conditional, found genuinely never implemented anywhere in the
emitter at all (three more real, already-written stdlib files use this same shape: string.prn's
`split`, map.prn's `find-slot`, expr.prn's `apply-binop`). Before this fix, `cond` silently fell
through to the generic call path and mangled into a bogus call to a never-defined `cond(...)` C
function — `parena build`'s own exit code never caught it, only an actual gcc compile did. Fixed as
two real forms: a pure ternary-chain (folding right-to-left, matching `if`'s own composition) for
`cond` used as a plain value expression, plus a separate statement-level recursive composition for
`cond` in `loop`-tail position (needed because `recur` emits a real `continue;` statement, which can
never live inside a ternary — `string/split`'s and `map/find-slot`'s own real `cond` usage are both
this second shape).

**Second real gap, fixed in a follow-up pass (2026-08-21)**: `matches` calls `glob-match`, which is
defined LATER in the same file — the same real forward-declaration-pre-pass gap `string.prn` above
surfaced first, not specific to this file; closed by the same fix (a real forward declaration for
every `defn` carrying an explicit return type, emitted ahead of every defn body).

**Third real gap, found and fixed in a follow-up pass (2026-08-21)**: `glob-match`'s own
`(string/length pattern)` — a qualified call into string.prn's own real, already-defined `length` —
still failed with a NEW, different error once combined with string.prn via multi-file build:
`implicit declaration of function 'string_length'`. Real, structural, and much wider-reaching than
this one file: mangle() alone just blindly turns every `/` into `_`, so `string/length` became the
literal C identifier "string_length" — never what `length` (defined inside `(module string)`, but
never itself prefixed by that module name when compiled) actually compiles to. This compiler's
multi-file build has no real per-module C symbol table at all (every combined file's own top-level
forms share one flat C namespace), so a qualified call can only ever correctly resolve by falling
back to the bare, unqualified function name. Fixed via `mangle_call_name()`: try the bare (last
`/`-segment) name first, but only use it if a real defn by that exact bare name is already known
(via the same forward-declaration registry the second gap above populates) — otherwise fall back to
the old, full-text mangle unchanged, so already-working call sites (`vec/push!`, and `string/concat`
in a single-file build with no real `concat` combined in, which still correctly falls back to the
runtime's own hardcoded `string_concat` helper) are untouched. Confirmed via real usage counts this
affects far beyond glob.prn: `map/*`, `array/*`, `io/*`, `stats/*`, `sdl2/*`, `pty/*` qualified
calls appear throughout the stdlib, all previously mis-resolving the same way.

**Real gap closed (2026-08-21)**: `glob-match`'s own `char-eq?`/`char-at-eq?`/`match-bracket-class`
— the same real missing-definition-in-source-itself gap class already closed for pcap.prn/io.prn/
array.prn/string.prn — are now real, defined functions. `char-eq?`/`char-at-eq?` are thin wrappers
over `string/char-at` (a single-character glob token like `"*"`/`"?"`/`"["` arrives as a real
1-character String literal, this language having no separate Char type — see string.prn's own
header comment). `match-bracket-class` is a real, honestly-scoped bracket-class matcher: literal
character runs (`[abc]`) and one-character-wide contiguous ranges (`[a-z]`) freely mixed within one
class (`[a-cx-z]`), plus leading negation (`[!abc]`/`[^abc]`) — not a general regex-class grammar
(no escaped `]`, no multi-byte/unicode ranges). Two new internal helpers needed along the way:
`find-close-bracket` (the real index scan for the class's own terminating `]`) and
`bracket-class-matches?` (the real membership test). Verified gcc-clean AND at real runtime: a
17-case harness covering `*`/`?`/literal classes/ranges/negation/empty-pattern/exact-match all pass
their real expected result, not just a clean compile.

**`grep`/`sed`/`awk`** — the actual Unix tools, each thin and built directly on the packages
above rather than reimplementing matching logic:

```clojure
(defenum Engine (Nfa) (Pcre) (Posix))   ; real grep itself has -G/-E/-P engine-select flags — same idea

(defn lines-matching [(!f : FileHandle @ :region/task) (pattern : String @ :region/scratch)
                       (engine : Engine) (dest : Arena @ Region)]
  : (Result (Vec String) IoError) @ Region)
```

`sed`'s one real primitive, `s/pattern/replacement/flags` substitution over a stream, needs
line-at-a-time reading that today's `io` package doesn't have (`read-string` above reads the
whole file) — extending `io` with `read-line`/`lines` is exactly the "add dependencies you need
for these asks as std libs themselves" instruction, so it's added to `io` (not a new package,
since it's a natural extension of an existing one, not a new domain):

```clojure
; io extension, added alongside read-string/read-floats above:
(defn read-line [(!f : FileHandle @ :region/task)] : (Result (Option String) IoError) @ :region/scratch)
```

```clojure
(defn substitute [(!f : FileHandle @ :region/task) (pattern : String @ :region/scratch)
                   (replacement : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result String IoError) @ Region)   ; built on io/read-line + regex/pcre's own replace
```

`awk` is the one that needs a real new dependency, stated honestly rather than hidden inside the
`awk` package itself: field-splitting a record and evaluating a pattern-action program both need
a small typed expression evaluator with awk's own string/number coercion rules (`"3" + 4` is `7`)
— that's a real, separate, reusable capability, not `awk`-specific machinery, so it's its own
package:

```clojure
; expr — new dependency: a tiny arithmetic/string/comparison expression evaluator
(defenum ExprValue (Num (v : F64)) (Str (v : String @ Region)))
(defn eval [(src : String @ :region/scratch) (bindings : &(Map String ExprValue))
            (dest : Arena @ Region)]
  : (Result ExprValue EvalError) @ Region)
```

```clojure
(defstruct AwkRule
  (pattern : (Option Regex) @ Region)   ; None = unconditional (BEGIN/END or a bare action)
  (action  : String @ Region))          ; expr source text, (re-)evaluated per matching Record

(defstruct AwkProgram (rules : (Vec AwkRule) @ Region))
(defstruct Record (fields : (Vec String) @ Region) (nr : I32))

(defn run [(!f : FileHandle @ :region/task) (program : &AwkProgram) (dest : Arena @ Region)]
  : (Result Unit IoError) @ Region)   ; per line: read-line -> split into Record.fields via string/split
                                       ; -> each rule whose pattern (regex/pcre) matches (or is None)
                                       ; gets its action run through expr/eval against NR/NF/$1../$N
```

**"and beyond"** — named but deliberately not designed here, same "flagged, not resolved" pattern
this whole document already uses for `merge`/`join` and `net`: `tr` (character transliteration —
would share `regex/syntax`'s own `[...]` class-parsing code, not the matching engine) and `diff`
(needs an LCS/Myers-diff algorithm that's real, separate work unrelated to regex at all) are the
natural next two, left for whoever actually needs them to ground the design against a real use
case rather than speculating on `run`/`substitute`'s own signature shape sight-unseen.

**Standing note on scope, not just for this section**: founder, live, after this section —
"like this is going to be pretty heavy batteries included." Correct read, stated explicitly so
it's a decision and not a drift: this document opened with Go's stdlib (small, narrow, `io`/`os`/
`strings`/`fmt`-shaped) as the reference point, and this section is a real, acknowledged move past
that toward Python's "batteries included" end of the spectrum (a full engine-choice regex family
plus the classic Unix text tools on top, not just a `regexp`-equivalent). Not walked back — the
same "small, single-purpose, composable packages" discipline still applies *within* each package
(`regex/nfa` doesn't grow PCRE features, `awk` doesn't grow a `merge`/`join`), it's the *count* of
packages that's allowed to be large, same as CPython's own stdlib being simultaneously huge and
made of individually small modules.

### `net/tcp` / `net/udp` / `net/http` — resolves the earlier "net — not designed" gap for real

Founder: "i think thats the stack?" → "as long as we have full http stuff" → "and tcp" → "and
udp." Grounded in two real, different networking shapes already live in this monorepo, not
invented from scratch: SHANKPIT's server-authoritative UDP FPS (`:6969`) and REDGARDEN/
GoblinFoxDragon's `arena_server`/`wsudprelay` (raw `sendto`/`recvfrom` UDP, socket-per-port) are
the real `net/udp` precedent; IDUNA and PRRJECT_FATBABY's `signalapi`-style JSON-over-HTTP
services are the real `net/http` precedent. Three packages, not one flat `net`, because UDP/TCP's
own connectionless-vs-connection-oriented distinction is as real a semantic split as
`regex/posix`'s leftmost-longest-vs-leftmost-first was above — collapsing them into one package
would hide that difference behind a single API that has to lie about one side of it.

```clojure
; net/udp — connectionless, matches SHANKPIT/arena_server's own sendto/recvfrom shape.
; Real names/shapes as of the 2026-09-11 host-glue close-out below (`udp-`-prefixed to avoid a
; real libc `bind(2)` symbol collision; `recv-from`'s sender address moved to a &mut out-param
; since PARENA's own Result doesn't support the original design's 2-element tuple payload).
(defn udp-bind    [(port : I32) (dest : Arena @ Region)] : (Result UdpSocket NetError) @ Region)
(defn udp-send-to [(!sock : &UdpSocket) (addr : SocketAddr) (data : String @ Region) (dest : Arena @ Region)]
  : (Result I32 NetError) @ Region)
(defn udp-recv-from [(!sock : &UdpSocket) (dest : Arena @ Region) (!out-addr : &mut SocketAddr)]
  : (Result String NetError) @ Region)   ; blocks; a real server owns its own poll loop

; net/tcp — connection-oriented
(defn listen  [(port : I32) (dest : Arena @ Region)] : (Result TcpListener NetError) @ Region)
(defn accept  [(!l : &TcpListener) (dest : Arena @ Region)] : (Result TcpStream NetError) @ Region)
(defn connect [(host : String @ :region/scratch) (port : I32) (dest : Arena @ Region)]
  : (Result TcpStream NetError) @ Region)
(defn read    [(!s : &mut TcpStream) (dest : Arena @ Region)] : (Result String NetError) @ Region)
(defn write   [(!s : &mut TcpStream) (data : String @ Region)] : (Result I32 NetError))

; net/http — depends on net/tcp only, matches signalapi's own request/response JSON shape
(defstruct HttpRequest  (method : String @ Region) (path : String @ Region)
                        (headers : (Map String String) @ Region) (body : (Option String) @ Region))
(defstruct HttpResponse (status : I32) (headers : (Map String String) @ Region)
                        (body : String @ Region))

(defn get  [(url : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result HttpResponse NetError) @ Region)
(defn post [(url : String @ :region/scratch) (body : String @ Region) (dest : Arena @ Region)]
  : (Result HttpResponse NetError) @ Region)
(defn serve [(port : I32) (handler : (Fn [&HttpRequest Arena] HttpResponse)) (dest : Arena @ Region)]
  : (Result Unit NetError))   ; matches signalapi/IDUNA's own "one handler fn per route" shape
```

Real, honest limitation, same pattern as `array`/`linalg`'s BLAS/LAPACK note above: real TLS
(`net/http`'s `get`/`post` against `https://` URLs, which IDUNA/signalapi both require in
production) needs a real TLS implementation underneath — not specified here, genuinely separate
work, most plausibly an FFI binding to a real C TLS library rather than a from-scratch
implementation, the same judgment call already made for `linalg`.

**Real VS0 emitter gaps found and fixed compiling this file (2026-08-21)**, both general emitter
gaps this file happened to be the first real source to reach: (1) `(Map K V)` as a struct-field
type (`HttpRequest`/`HttpResponse`'s own real `headers : (Map String String) @ Region` field) —
`resolve_declared_type()` handled `(Result ..)`/`(Option ..)`/`(Vec ..)` compound types but never
`Map` at all. Erased to a plain `void *`, not a named struct — real, deliberately narrower than
`Vec`'s own treatment: there's no real runtime `Map` struct backing it yet (`map.prn`'s own real,
intended implementation is itself blocked on real generics, a separate, much larger feature), so
this only lets a Map-typed field/return be NAMED, not constructed or manipulated. (2) A bare `Arena`
(no `@ region`) as a `(Fn [...] ...)` argument type (`serve`'s own real `handler` parameter:
`(Fn [&HttpRequest Arena] HttpResponse)`) — every OTHER real Arena usage in this emitter goes
through the separate `Type @ Region` / `has_region_marker()` path, which a `Fn`-type's own argument
list doesn't use; `resolve_base_type_name()`'s own bare-symbol table never included "Arena" at all.
Now resolves to a real `Arena *`, matching every other real Arena value's own C representation.

**Second real gap, closed in a follow-up pass (2026-08-21)**: `serve` calls `(net/tcp/listen port
dest)`, a real cross-module qualified call into `net/tcp.prn`'s own `listen` — `net/tcp.prn` itself
had its own, separate gap (`TcpListener`/`TcpStream`/`NetError` referenced throughout
`net/tcp.prn`/`net/udp.prn` but never defined anywhere in either file, the same real missing-
definition-in-source-itself gap class already closed for pcap.prn/io.prn/array.prn/string.prn), now
closed: both files get real, minimal, opaque-fd `defstruct`s (`TcpListener`/`TcpStream`/`UdpSocket`,
each just an `fd : I32`) plus a real `NetError` defenum, and `net/udp.prn` additionally gets a real,
minimal `SocketAddr` (`host`/`port`) struct. **Real, deliberate scope note**: `NetError` is defined
SEPARATELY in each of `net/tcp.prn`/`net/udp.prn` rather than shared via a common import — this
compiler's multi-file build has no real per-module C namespace, so combining ALL THREE of
`net/tcp.prn`/`net/udp.prn`/`net/http.prn` in one build would hit a real duplicate-definition error;
safe for every real, intended combination that actually exists (`net/http.prn` only ever imports
`net/tcp`, never `net/udp` at the same time).

Verified: `net/tcp.prn` and `net/udp.prn` each now compile standalone past their own type-definition
gaps (remaining errors are real, expected, un-implemented host FFI primitives — `tcp_listen`/
`tcp_accept`/`udp_bind`/etc. — the same "FFI declared, host implementation not written yet" boundary
every other `#target`-bound file in this stdlib already has). `net/http.prn`'s own `get`/`post`
(combined with `net/tcp.prn`) now compile all the way down to a THIRD, different, real gap: both
call `connect-from-url`/`build-get-request`/`parse-http-response`/`build-post-request` — real,
genuinely un-designed helper functions (URL parsing, HTTP request serialization, HTTP response
parsing) that would need designing essentially from scratch, a real, substantial undertaking well
beyond this pass's own scope, not attempted here.

**`net/udp`'s own remaining host-FFI gap closed for real (2026-09-11)**: `net/tcp.prn`'s identical
gap was closed on 2026-08-25 (its own header comment tells the story), but `net/udp.prn` was never
put through the same fix — this doc's own words just above ("remaining errors are real, expected,
un-implemented host FFI primitives — `tcp_listen`/`tcp_accept`/`udp_bind`/etc.") stayed literally
true for `udp_bind` specifically for three more weeks, undiscovered because nothing ever actually
tried compiling `net/udp.prn`'s generated C against a real linker until this pass (found while
scoping "write the DEADWEIGHT game-server host itself in PARENA," `EMILY/docs/
PARENACLOUD_NORTHSTAR.md`). Four real, distinct bugs found and fixed this way, not just the
missing `udp_bind_impl`/`udp_recv_from_impl` symbols: a real libc `bind(2)` name collision (the
export was still bare `bind`, never renamed the way TCP's own `connect`/`listen`/etc. already
were), the same `#target`-declares-`Result`-directly boxing bug TCP's own 2026-08-25 pass already
fixed once (never applied here), a genuine FFI-representation mismatch in the original `send-to`
(casting a PARENA `SocketAddr` struct straight to `struct sockaddr*`, this doc's own STDLIB
section never named as unresolved but `net/udp.prn`'s own prior file comment did), and
`recv-from`'s own declared `(Result (String SocketAddr) NetError)` return type — a 2-element tuple
inside `Ok` that, checked directly against every other `(Result ...)` usage in this entire stdlib,
was never real, compilable PARENA syntax anywhere else either. Real, live-verified, not just
compile-checked: `make test-net-udp` (`tests/test_net_udp.c`, new) binds two real UDP sockets,
sends a real datagram, receives it, and asserts the payload AND the sender's own reported address/
port both come back correct — a genuine round trip, proving `net/udp.prn`'s three public functions
(renamed `udp-bind`/`udp-send-to`/`udp-recv-from`, see the updated signature block above) are real,
usable primitives for the first time since this file was written. Real, honest, still-open
limitation named in `net/udp.prn`'s own header comment, not solved here: PARENA `String` is a
plain null-terminated C string end to end in this net stdlib, so a binary wire payload with an
embedded null byte isn't safely representable yet — a real, separate, length-prefixed byte-buffer
type is the actual fix, out of scope for this pass.

**`current-arena` closed for `serve` (and `array.prn`'s own `reshape`) in a follow-up pass
(2026-08-21)**: both called the already-documented, never-designed `(current-arena)` builtin (see
`firefly.prn`'s own comment on that gap elsewhere in this doc — a deliberate design decision, not an
oversight: VS0 has no ambient/implicit arenas anywhere, every allocation traces to an explicit
`Arena @ Region` parameter, on purpose). Fixed the same real, already-established way `firefly.prn`'s
own `skip` was: `serve` now takes an explicit `dest : Arena @ Region` parameter (the caller starting
the server owns picking a real, long-lived region for it, since `serve` itself runs forever), and
`reshape` now takes the same `dest` parameter every other allocating function in `array.prn` already
does. Verified: `reshape` compiles real gcc-clean in isolation (6 of `array.prn`'s functions now
verified: `product`/`strides-for`/`zeros`/`flat-index`/`from-vec`/`reshape`).

**Real gap closed in a follow-up pass (2026-08-21)**: `serve`'s own accept-loop body — `(loop []
...)` used directly as a match clause's own body — used to be a real, separate gap in
`emit_match_clause_body`'s own statement-form dispatch (`if`/`let`/`do`/`match` were handled, `loop`
wasn't). Fixed by factoring `emit_loop_core()` out of `emit_loop()` itself (the exact same real
"share the outer's already-owned result_var, no fresh declaration" composition
`emit_match_core()`'s own nested-match case already uses) — a `loop`'s own final value now becomes a
real assignment into a match's shared result variable instead of a `return`. Verified via an
isolated repro (real gcc-clean). While gcc-verifying this fix, also found and fixed a real, SEPARATE,
general bug it surfaced: `emit_match_clause_body`'s own `let`/`do` handling processed non-last body
forms via raw `emit_expr()` — the same "no statement dispatch" class of gap already fixed elsewhere
— AND, once that was fixed, a discarded statement whose own value happens to be a bare variable
reference (or any side-effect-free expression) produced a real gcc `-Wunused-value` ("statement with
no effect") error; reproducible in a PLAIN function body with no match/loop involved at all,
confirming it was a real, general, pre-existing gap. Fixed by wrapping every discarded statement
this emitter produces in `(void)(...)`, the standard, idiomatic C way to mark a value as
deliberately discarded.

**Real gap closed in a second follow-up pass (2026-08-21)**: once `current-arena` was fixed above,
`serve`'s own `(loop [] (match (net/tcp/accept ...) ((Ok !conn) (do ... (recur))) ((Err e) (Err
e))))` — a `match` used directly as a `loop`'s own TAIL, with `recur` inside one of its clause
bodies — hit the identical class of gap ONE level up: `emit_loop_tail` understood `if`/`cond` in
tail position but not `match` at all. Fixed by recursing into `emit_match_core()` from
`emit_loop_tail`'s own new `match` case, threading the loop's real `loop_locals`/`loop_var_count`
through so `recur` inside a match clause body (a new case added to `emit_match_clause_body` itself)
correctly continues the right loop. A real, self-caught bug surfaced alongside this: a clause
resolving to a plain terminal value previously only assigned into `result_var`, never `break` — fine
for a standalone match, but when nested inside a loop's own tail this left nothing to stop the
enclosing `while(1)`, silently looping back around instead of terminating; fixed by emitting `break`
whenever a real loop context is present. Verified via an isolated repro (real gcc-clean) and via the
full `net/tcp.prn` + `net/http.prn` combined build: `serve` now compiles with `parena build` and gcc
reports only the already-documented FFI/helper-function gaps above — no remaining structural/
compiler errors at all.

### `sdl2` — built-in, not an optional `import`

**Real, honest exception carved out 2026-09-03** (kanban card PARENA-0001, see `docs/
OS_PORTABILITY_NORTHSTAR.md` for the full writeup): "built-in" no longer means *unconditionally
compiled into every generated program's includes* — `runtime/parena_runtime.h` now supports a
`PARENA_NO_GRAPHICS` opt-out macro that skips SDL2/SDL2_ttf's headers and function glue entirely,
for headless/musl/Alpine-style targets that never call into this package. Default (macro
undefined) behavior is unchanged — every existing consumer still gets SDL2 exactly as before.

Founder: "we need to build SDL2 in PARENA" → "in the stdlib" → "SDL2 is built in" → "but written
in PARENA" → "same APIs." Four real, separate decisions, each honored exactly, not blended into
one vague "add SDL2 support": **(1)** it's a *stdlib* package, not a code-generator or build-
system integration; **(2)** it ships **built-in** — same tier as `core`, no `(import sdl2)` line
needed, unlike every other package in this document; **(3)** the binding itself is **real Parena
source**, using the `#target {:c (inline-c "...")}` FFI escape NORTHSTAR's own "Cross-target
native FFI" idiom already specifies, not hand-written C glue code sitting outside the language;
**(4)** function names **mirror real SDL2**, translated to kebab-case, not a redesigned windowing
API — `sdl2/create-window` calls real `SDL_CreateWindow`, it doesn't reinvent what a window is.

Call surface grounded in a real grep across this monorepo's own SDL2 usage (BRAWLPIT, SHANKPIT,
REDGARDEN, PITVIPER, GoblinFoxDragon) rather than the full upstream SDL2 API — the same "small,
grounded in real need" discipline as every other package above, not a wholesale header port:

```clojure
(defn init [] : (Result Unit Sdl2Error))
(defn quit [])
(defn create-window [(title : String @ :region/scratch) (w : I32) (h : I32) (dest : Arena @ Region)]
  : (Result Window Sdl2Error) @ Region)
(defn destroy-window [(!w : Window)])

(defn poll-event [] : (Option Event))          ; matches every client's own SDL_PollEvent loop shape
(defn get-keyboard-state [] : &(Vec Bool))      ; SDL_GetKeyboardState
(defn get-mouse-state [] : (I32 I32 I32))       ; x, y, button-mask — SDL_GetMouseState
(defn set-relative-mouse-mode [(on : Bool)])    ; PITVIPER's own mouse-drag-selection precedent

(defn get-ticks [] : I32)                       ; SDL_GetTicks
(defn delay [(ms : I32)])                       ; SDL_Delay

(defn get-clipboard-text [(dest : Arena @ Region)] : (Result String Sdl2Error) @ Region)
(defn set-cursor [(cursor : SystemCursor)])      ; SDL_CreateSystemCursor + SDL_SetCursor, PITVIPER precedent

(defn open-audio-device [(dest : Arena @ Region)] : (Result AudioDevice Sdl2Error) @ Region)
(defn queue-audio [(!dev : &AudioDevice) (samples : &NDArray)] : (Result Unit Sdl2Error))
```

`get-mouse-state` returning a tuple and `queue-audio` taking `array`'s own `NDArray` (raw PCM
samples are just a float/int buffer, same reasoning `io/read-floats` used for GPT-2 checkpoint
weights above) are the two real design choices here beyond a flat rename — everything else is a
direct one-to-one mirror of the grepped call, on purpose.

**Renderer/draw calls: CLOSED 2026-08-26** — real host implementation shipped (PARENA commit
`7968229`), founder real-time: "continue working on parena editor." `create-renderer`/
`destroy-renderer`/`set-draw-color`/`render-clear`/`render-fill-rect`/`render-present` are real,
matching `pty.prn`'s own established raw-primitive-returns-scalar shape; `Window`/`Renderer` are
real opaque `I32` handles into a real host-side table (`runtime/parena_runtime.h`'s
`g_sdl2_windows`/`g_sdl2_renderers`) rather than a raw-pointer struct field — see that file's own
header comment for why. Verified with a real end-to-end test (`tests/test_sdl2.c`, `make
test-sdl2`) that opens a real window under a real (self-launched, scratch) Xvfb X server, creates a
real renderer, and draws a real multi-frame PITVIPER-shaped cell grid (`SetDrawColor`+`FillRect`
per cell, matching `cmd/pitviper/main.go`'s own `renderFrame`) — clean under ASan+UBSan.

**Text rendering: CLOSED 2026-08-26, same day** — real SDL2_ttf host implementation shipped
(PARENA commit `55a70fc`), same founder direction, continued. `ttf-init`/`ttf-quit`/`open-font`/
`close-font`/`render-text`/`measure-text-width`/`measure-text-height` are real, using PITVIPER's
own real font (JetBrains Mono, the same font its own F11 "shiny font" toggle loads via SDL2_ttf).
`Font` is a real opaque `I32` handle, same shape as `Window`/`Renderer`. `render-text` is a real,
honest v0 — a fresh surface→texture→blit→free every call, not a glyph-atlas/texture cache (real,
separate future work once an editor loop's own frame budget actually needs per-glyph caching,
PITVIPER's own `buildGlyphAtlas` the real precedent for that). Also confirmed live, not assumed:
VS0's emitter does not support tuple return types yet (a real "unsupported return type form"
error), so `measure-text-width`/`measure-text-height` are two separate calls rather than one
`(I32 I32)`-returning one — worth knowing for any future package design in this document.
Verified with a real end-to-end test loading the real font, confirming a real nonexistent-path
open correctly fails, drawing real text, and confirming real positive glyph-cell measurements —
clean under ASan+UBSan.

**Real, honest limitation, still open**: game controller support (`SDL_GameControllerOpen`/
`GetAxis`/`GetButton`, real, grepped, used by BRAWLPIT/REDGARDEN/GoblinFoxDragon) is still out of
scope — an editor shell doesn't need it, flagged for whichever future program actually does.

**Real scope correction, stated by the founder directly after this section was first written**:
"we want to reimplement the sdl2 in parena like not just embed it" → "that can be a longer term
ask i guess." Everything above is an FFI wrapper — real SDL2 does the actual window/render/input
work, `sdl2` just calls it. That is explicitly **not** the end state wanted: the real long-term
goal is a native PARENA reimplementation of SDL2's own functionality (raw framebuffer/window
management, input polling, audio mixing — written in PARENA itself, no libSDL2.so underneath at
all). Founder's own follow-up correctly scoped this as "longer term," not this pass — the FFI
wrapper above is the real, buildable near-term package (and the thing PITVIPER's own plugin API
and the vim-editor work below actually need first); the native reimplementation is flagged here
as a real, large, separate future undertaking, not designed or started in this document.

### `editor/plugin` / `editor/buffer` / `editor/events` / `editor/ui` — the editor half, real API surface only

Founder: "also the stdlibs we need for the editor." NORTHSTAR.md's own "Editor/plugin API"
section already names these four modules and their purpose (`parena/plugin` lifecycle+commands,
`parena/buffer` text access, `parena/events` hooks, `parena/ui` decorations/overlays) but
explicitly flags the editor shell itself — which of Electron/Tauri/GTK+GtkSourceView/SDL2+ImGui/
ncurses+Tree-sitter — as **"Not started, not in VS0... an open, undecided question."**

**`editor/buffer`: the shell question is answered, real host implementation shipped 2026-08-26**
(PARENA commit `ca10ff6`) — the shell IS SDL2 (`stdlib/sdl2.prn`'s own real window/renderer/text
work, shipped the same day), and `editor/buffer.prn` is the real, first in-PARENA text buffer it
edits. Real design departure from the sketch below, forced by two real, confirmed VS0 emitter
limits: no struct field mutation exists yet (no `set-field!` anywhere in this compiler), so
`Buffer{text, cursor}` is never mutated in place — `insert`/`delete-range`/`insert-at-cursor`/
`backspace-at-cursor` all return a real, NEW `Buffer` via `Result`, the caller rebinds its own
local. Tuple return types aren't supported either (a real "unsupported return type form" error,
confirmed live) — `selection : (Option (I32 I32))` below doesn't compile as written and was
dropped for v0 (nothing calls it yet); `cursor-pos` (a plain `I32`) replaces it as the real,
minimal thing a keyboard-driven single-line edit loop actually needs. Verified with a real
end-to-end test (`tests/test_editor.c`, `make test-editor`) that drives a real edit sequence
through SDL's own real event queue (`SDL_PushEvent`) and confirms the buffer holds the real,
correct final text. `editor/plugin`/`editor/events`/`editor/ui` below are still real,
separate, unstarted work — not attempted in this pass, no reason yet to revisit their own
design sketches.

**Real, genuine UTF-8 bug found and fixed, 2026-09-03** (kanban cruise-queue card 3454353, "fix
unicode in parena editor"): every cursor-movement/delete function (`move-cursor-left`/`-right`,
`backspace-at-cursor`, `delete-forward-at-cursor`, `extend-selection-left`/`-right`) moved exactly
one BYTE, not one UTF-8 codepoint — for any real multi-byte character, a single Backspace/arrow
key only touched one byte of a real multi-byte sequence, corrupting it. Fixed via two new private
helpers, `utf8-codepoint-len` (real byte count of the codepoint starting at a position, per RFC
3629's own lead-byte bit patterns) and `utf8-prev-boundary` (walks backward over continuation
bytes to the start of the preceding codepoint) — every affected function now moves by a whole
codepoint. Real, honest signedness note, same fix class this session's own `net/wire.prn` already
needed: `char-at` sign-extends a byte >= 0x80 on this box, so a new `byte-at` helper normalizes
with `bit-and 255` first. New `tests/test_editor_unicode.c` (`make test-editor-unicode`),
deliberately exercising both a real 2-byte codepoint (é) and a real 4-byte codepoint (an emoji),
not just ASCII (which would pass even with the old, broken code) — all pass. `make test`:
345/345, and the existing real SDL-driven `make test-editor` also stays green (ASCII-only edit
path unaffected).

```clojure
; editor/plugin — lifecycle, configuration, command palette
(defn register-command [(name : String @ :region/scratch) (handler : (Fn [] Unit))])
(defn get-config [(key : String @ :region/scratch)] : (Option String))

; editor/buffer — read/insert/delete/select text ranges in the active buffer
(defn active-text [(dest : Arena @ Region)] : String @ Region)
(defn insert [(pos : I32) (text : String @ Region)] : (Result Unit BufferError))
(defn delete-range [(start : I32) (end : I32)] : (Result Unit BufferError))
(defn selection [] : (Option (I32 I32)))

; editor/events — subscribe to editor actions
(defenum EditorEvent (OnSave) (OnChange) (OnKeybind (key : String @ Region)))
(defn subscribe [(event : EditorEvent) (handler : (Fn [] Unit))])

; editor/ui — gutter decorations, inline diagnostics, status bar, popups
(defn set-gutter-marker [(line : I32) (glyph : String @ :region/scratch)])
(defn show-diagnostic [(line : I32) (severity : DiagnosticSeverity) (msg : String @ Region)])
(defn set-status-bar [(text : String @ Region)])
(defn show-popup [(text : String @ Region) (x : I32) (y : I32)])
```

### `thread` — real prerequisite this pass surfaced, not previously listed anywhere

Founder asked for OTP-ergonomics stdlib packages (below), which exposed a real gap: NORTHSTAR
specifies zero concurrency primitives — no `spawn`, no channel, no mutex, nothing. Even
"ergonomics only, no BEAM scheduler" (the founder's own resolved answer) still needs *some* real
substrate under it. `thread` is that substrate: OS threads via a pthreads-equivalent FFI binding
(same "call into a real, proven primitive" judgment as `linalg`'s BLAS/LAPACK note), not a
green-thread scheduler — a real, honest, buildable minimum, not a BEAM reimplementation.

```clojure
(defn spawn  [(f : (Fn [] Unit)) (dest : Arena @ Region)] : Thread @ Region)
(defn join   [(!t : Thread)] : (Result Unit ThreadError))
(defn channel [(dest : Arena @ Region)] : (Channel T) @ Region)
(defn send   [(ch : &(Channel T)) (v : T)] : (Result Unit ChannelError))
(defn recv   [(ch : &(Channel T))] : (Result T ChannelError))
(defn mutex  [(dest : Arena @ Region)] : Mutex @ Region)
(defn lock   [(!m : &Mutex)] : MutexGuard)
```

### `otp/gen-server` / `otp/supervisor` / `otp/ets` — Erlang-stdlib ergonomics, resolved scope

Founder: "ensure that the full erlang stdlib is included" → AskUserQuestion resolved **"OTP
ergonomics only"** — real Erlang/OTP idioms (callback-module servers, supervision-tree restart
policies, an in-memory keyed table) implemented on top of `thread`/`map` above, not on a BEAM-
style preemptively-scheduled process runtime PARENA doesn't have and this pass explicitly declined
to design (that would be its own NORTHSTAR-scale effort — the AskUserQuestion's own second option,
not the one chosen).

```clojure
; otp/gen-server — callback-module pattern: init/handle-call/handle-cast, one thread per server
(defstruct GenServer (state : &mut S) (inbox : (Channel Message)) (!worker : Thread))
(defn start [(init : (Fn [] S)) (handle-call : (Fn [S Message] S)) (dest : Arena @ Region)]
  : GenServer @ Region)
(defn call [(!gs : &GenServer) (msg : Message)] : (Result Reply GenServerError))
(defn cast [(!gs : &GenServer) (msg : Message)] : (Result Unit GenServerError))

; otp/supervisor — restart policy on child GenServer crash, real "let it crash" ergonomics
(defenum RestartPolicy (OneForOne) (OneForAll) (RestForOne))
(defn start-link [(children : (Vec GenServer) @ Region) (policy : RestartPolicy)
                   (dest : Arena @ Region)]
  : Supervisor @ Region)

; otp/ets — in-memory keyed table, mutex-guarded map/table (real ETS is a BEAM-native primitive;
; here it's honestly just a thread-safe map/table, named for the ergonomics it mirrors)
(defn new    [(dest : Arena @ Region)] : (EtsTable K V) @ Region)
(defn insert [(t : &(EtsTable K V)) (key : K) (value : V)] : Unit)
(defn lookup [(t : &(EtsTable K V)) (key : &K)] : (Option (&V)))
```

**`otp/scheduler` — real escalation past "ergonomics only," a scoped middle ground**: founder,
after the OTP-ergonomics resolution above, went further — "also go even harder into erlang with
the scheduler stuff." A full BEAM-style *preemptive* scheduler (interrupting a running process
mid-instruction on a fairness timer, no cooperation required from the code running) is a real
VM-level undertaking on par with the earlier-declined "full OTP runtime" AskUserQuestion option —
still not built here. What real "scheduler stuff" *is* buildable on top of `thread` without that:
a **cooperative work-stealing scheduler** — a fixed pool of OS threads (`thread/spawn`) each
running a work-stealing deque of queued tasks, tasks yielding at real await/blocking points rather
than being preempted. This is the same real, honest "bind the closest working real primitive"
judgment used throughout this document (BLAS/LAPACK for `linalg`, real SDL2 for `sdl2`) applied to
scheduling: cooperative-on-real-threads is a real, scoped, buildable design; full BEAM preemption
is not attempted.

```clojure
(defn start-pool [(worker-count : I32) (dest : Arena @ Region)] : SchedulerPool @ Region)
(defn submit [(!pool : &SchedulerPool) (task : (Fn [] Unit))] : (Result Unit SchedulerError))
(defn yield-point [] : Unit)   ; cooperative yield -- called at real blocking points (channel
                                 ; recv, mutex lock) so one long task can't starve the pool
```

### `media/audio` / `media/codec` / `media/stream` — FFI-bound, resolved scope

Founder: "and full audio apis" → "we are going to build djsoftware in PARENA too" → "MIXFORGE"
(searched the whole monorepo for a prior spec per the founder's own "i dunno if we have the docs
for that... its a very old thread" — confirmed genuinely nothing exists, MIXFORGE is new, not
recovered) → "and full audio and video streaming codex" → "we are going to build media servers in
this too" → AskUserQuestion resolved **"FFI-bind real libs"** — same judgment as `linalg`'s
BLAS/LAPACK note, now applied explicitly to codecs rather than assumed. Video codecs (H.264/AV1-
class) and full media-server engineering are each real, independent, FFmpeg/Icecast-scale efforts
— this section designs the PARENA-facing call surface only; the actual encode/decode/mux work
happens inside whatever real C library gets bound (most plausibly `libavcodec`/`libavformat` for
codec, a real audio backend for `audio`), not reimplemented natively.

```clojure
; media/audio — the real, grepped `sdl2` audio calls, promoted to their own package since
; DJ-software mixing is a genuinely separate concern from windowing/input
(defn open-device [(dest : Arena @ Region)] : (Result AudioDevice AudioError) @ Region)
(defn load [(path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result AudioClip AudioError) @ Region)     ; via media/codec below for compressed formats
(defn play [(!dev : &AudioDevice) (clip : &AudioClip) (gain : F64)] : (Result Unit AudioError))
(defn mix [(clips : &(Vec (AudioClip F64))) (dest : Arena @ Region)]
  : AudioClip @ Region)   ; (AudioClip, per-clip gain) pairs — the real MIXFORGE crossfade primitive

; media/codec — thin FFI wrapper, function names mirror the real bound library, same "same APIs"
; judgment already applied to sdl2 above
(defn decode [(path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result MediaFrame CodecError) @ Region)
(defn encode [(frame : &MediaFrame) (format : CodecFormat) (dest : Arena @ Region)]
  : (Result String CodecError) @ Region)

; media/stream — the real, stated reason this is native and not a third-party SaaS: "dual stream
; to multiple services... building our own solution for that for overhead and security reasons" —
; owning the relay avoids per-destination proxy overhead and keeps stream keys/credentials off a
; third-party relay
(defn connect-destination [(url : String @ :region/scratch) (key : String @ :region/scratch)
                            (dest : Arena @ Region)]
  : (Result StreamDest NetError) @ Region)   ; built on net/tcp below
(defn publish [(frame : &MediaFrame) (destinations : &(Vec StreamDest))]
  : (Result Unit StreamError))               ; fan-out to every connected destination at once
```

### `media/acoustic` — instruments of wood, wire and breath (2027-01-02)

`stdlib/media/acoustic.prn`, for COZYTOWN's soundtrack: struck modes (a damped sine as a two-term recursion), plucked strings (a tuned delay line that hears itself, the same to
the ear at any sample rate), and polyBLEP saw and pulse for reeds. Scalars in and out, C target. Checked by `make test-media-synth`.

### `media/synth` — synthesis primitives, real and tested (2026-11-30)

Founder: "USE PARENA SOUND ENGINEERING PRIMATIVES". `stdlib/media/synth.prn` is the third sound file next to MIXFORGE's
`mixforge/mixer.prn` (equal-power pan, fader taper, DJ filter, soft clip) and `mixforge/sampler.prn` (exact 12-TET ratios,
ADSR, interpolation), and is built on both. It holds what a synthesizer needs that a mixer and a sampler do not:

- **pitch:** `syn-midi-hz` (via `note-rate`) and `syn-cents`;
- **oscillators** on phases in turns: `syn-phase-next`, `syn-sine` (within 0.0011, no libm), `syn-saw`, `syn-tri`, `syn-pulse`, and
  `syn-pm` (phase modulation, the FM bell);
- **envelope helpers:** `syn-decay`, `syn-smooth`, `syn-glide` (the ADSR itself stays `env-held` / `env-release`);
- **filters:** a one-pole low-pass by Hz, and the Chamberlin state-variable filter (band-pass formants);
- **Freeverb's damped comb and Schroeder allpass;**
- **the "twang" effects:** `syn-crush`, `syn-ring`, `syn-drive` (into `soft-clip`), `syn-tremolo-gain`;
- **noise:** an LCG.

Same contract as MIXFORGE's DSP, so it reaches C, wasm and native LLVM: scalar F64/I32, one expression per function, no
allocation, and no int/float casts inside (the C target has none; noise hands its 16 bits to the caller). The caller owns every
buffer and float of state.

- **Tests:** `make test-media-synth` (16 checks against libm on the C target).
- **In use by:** Hamr World's bard songs (`shankpit_survival/sv_song.prn`, measured note by note in
  `tests/shankpit_survival_bard_test.mjs`).

### `sql/ast` / `sql/planner` / `sql/driver` — building blocks, implementation deferred

Founder: "we need the building blocks for the sql drivers" → "we can deferr that for now i think"
→ "we need the building blocks for the sql drivers" → "and the query planners" → "so we need AST
stuff" → "i guess." Net read, taken at face value rather than resolved by guessing: design the
package *surfaces* now (so `dataframe/read-csv`-adjacent code and any future ETS/gen-server-backed
service has a real interface to target), leave the actual parser grammar, query-planning
algorithm, and wire-protocol driver implementations as real, separate, deferred work — the
founder's own "defer for now" stands for the deep implementation, not the shape.

```clojure
; sql/ast — parsed query representation, same "shared AST, multiple consumers" shape as
; regex/syntax above
(defenum SqlStmt
  (Select (columns : (Vec String) @ Region) (from : String @ Region) (where : (Option SqlExpr) @ Region))
  (Insert (table : String @ Region) (values : (Map String SqlValue) @ Region))
  (Update (table : String @ Region) (set : (Map String SqlValue) @ Region) (where : (Option SqlExpr) @ Region))
  (Delete (table : String @ Region) (where : (Option SqlExpr) @ Region)))

(defn parse [(query : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result SqlStmt SyntaxError) @ Region)

; sql/planner — depends on sql/ast; turns a SqlStmt into a real execution plan (index scan vs.
; full scan, join order) -- genuinely deferred: real query planning is its own field of study,
; not a same-pass reference implementation the way linalg's naive matmul was.
(defn plan [(stmt : &SqlStmt) (schema : &TableSchema) (dest : Arena @ Region)]
  : (Result QueryPlan PlanError) @ Region)

; sql/driver — depends on net/tcp; a connection interface any real backend (Postgres wire
; protocol, SQLite's own C API via FFI) implements, matching io's own FileHandle-abstraction
; judgment: target-agnostic at the signature level, real wire-protocol work per backend.
(defn connect [(dsn : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Connection ConnError) @ Region)
(defn execute [(!conn : &mut Connection) (plan : &QueryPlan) (dest : Arena @ Region)]
  : (Result (Vec (Map String SqlValue)) ConnError) @ Region)
```

### `ringo` — the matplotlib equivalent

Founder: "and matplotlib" → "give at qute parena name" → "apparently parena is a beetle" → "so
give it a qute beetle name maybe RINGO." Named directly by the founder, not invented here. Same
layering judgment as `array`/`linalg`/`stats`/`dataframe` above: matplotlib itself plots numpy
arrays onto a real rendering surface, so `ringo` depends on `array` for data and the already-
built-in `sdl2` for the surface — not a third, separate graphics backend.

```clojure
(defn figure [(w : I32) (h : I32) (dest : Arena @ Region)] : Figure @ Region)   ; opens an sdl2/create-window under the hood

(defn plot    [(!fig : &mut Figure) (x : &NDArray) (y : &NDArray)] : (Result Unit ShapeError))
(defn scatter [(!fig : &mut Figure) (x : &NDArray) (y : &NDArray)] : (Result Unit ShapeError))
(defn bar     [(!fig : &mut Figure) (labels : &(Vec String)) (values : &NDArray)] : (Result Unit ShapeError))
(defn hist    [(!fig : &mut Figure) (data : &NDArray) (bins : I32)] : Unit)

(defn set-title [(!fig : &mut Figure) (title : String @ Region)] : Unit)
(defn set-labels [(!fig : &mut Figure) (x-label : String @ Region) (y-label : String @ Region)] : Unit)

(defn show [(!fig : &Figure)] : Unit)   ; sdl2/poll-event loop until window closed, matches PITVIPER's own loop shape
(defn save [(fig : &Figure) (path : String @ :region/scratch)] : (Result Unit IoError))   ; via media/codec for PNG encode
```

Real, honest limitation, same pattern as everywhere above: `bar`/`hist`'s actual pixel-space
layout (axis scaling, tick placement, label text rendering) is real, non-trivial rendering work —
these are the real function signatures a plotting program calls, not a claim that the layout math
is solved here.

### `mapbuilder/tools` / `mapbuilder/layout` / `mapbuilder/template` / `world` — visual builder affordances

Founder: "can we build map builder affordances into the stdlib if thats a thing?" → resolved via
AskUserQuestion to a level/world map editor (not a `map`-the-dictionary builder pattern) → "like
maybe that s not stdlib i dunno" → clarified twice more: "like the actual affordances of how the
actual editor interface gets build and the affordances that editor gives to the user" → "like
whatever android has as an equivalent or the objective c whatever the iphone auto templating
stuff" → "to make it easy to design interfaces for both pc and mobile." Three real, distinct
affordance categories, each grounded in existing real code rather than invented:

**`mapbuilder/tools`** — click/drag/select/undo, the literal interaction primitives, grounded
directly in PITVIPER's own real mouse-drag-selection code shipped this session
(`cmd/pitviper/main.go`'s `selection` struct with `startRow`/`startCol`/`endRow`/`endCol`,
`pixelToCell`, and the `lastSelected` clipboard buffer) — generalized from text-cell selection to
arbitrary placeable-object selection:

```clojure
(defenum Tool (Place) (Paint) (Select) (Erase))

(defn pixel-to-cell [(x : I32) (y : I32) (cell-size : I32)] : (I32 I32))   ; direct generalization
                                                                              ; of PITVIPER's own fn
(defn begin-drag [(tool : Tool) (x : I32) (y : I32)] : DragState)
(defn update-drag [(!drag : &mut DragState) (x : I32) (y : I32)] : Unit)
(defn end-drag [(!drag : DragState) (canvas : &mut Canvas)] : (Vec PlacedObject) @ Region)

(defn undo [(!canvas : &mut Canvas)] : (Result Unit HistoryError))   ; real command-pattern stack
(defn redo [(!canvas : &mut Canvas)] : (Result Unit HistoryError))
(defn copy-selection [(canvas : &Canvas) (sel : &(I32 I32 I32 I32)) (dest : Arena @ Region)]
  : (Vec PlacedObject) @ Region)   ; the lastSelected-buffer idea, generalized past text
```

**`mapbuilder/layout`** — the real "android/iOS auto templating stuff" ask: constraint-based
auto-layout, the actual reason those two platforms use constraints instead of raw pixel
coordinates — one layout definition has to resolve correctly across many real screen sizes (PC
window resize, phone portrait/landscape). Grounded in the real, well-known ConstraintLayout/Auto
Layout model (align-to, pin-to-edge, aspect-ratio, chains), not invented terminology:

```clojure
(defenum Constraint
  (AlignTo    (target : ViewId) (edge : Edge))
  (PinToEdge  (edge : Edge) (margin : I32))
  (AspectRatio (ratio : F64))
  (Chain      (members : (Vec ViewId) @ Region) (direction : ChainDirection)))

(defn add-constraint [(!layout : &mut Layout) (view : ViewId) (c : Constraint)] : Unit)
(defn solve [(layout : &Layout) (viewport-w : I32) (viewport-h : I32) (dest : Arena @ Region)]
  : (Map ViewId (I32 I32 I32 I32)) @ Region)   ; ViewId -> resolved (x y w h), one solve per resize
```

Real, honest limitation: the actual constraint-solving algorithm (Cassowary, the same
linear-arithmetic constraint solver both Auto Layout and ConstraintLayout are built on) is real,
separate, well-documented-elsewhere work — `solve`'s signature is real, its body isn't attempted
here.

**`mapbuilder/template`** — named prefab/scene instantiation, grounded directly in
GoblinFoxDragon's own real, already-shipped per-scene procedural generators
(`server/worldapi/scenes.go`'s `meadowChunk`/`hillsChunk`/`cavesChunk`/`swampChunk`/`urbanChunk`,
each a real named function generating a chunk's content) — a "template" here is exactly that
pattern, generalized into a registry instead of one hardcoded Go switch:

```clojure
(defn register-template [(name : String @ :region/scratch) (generator : (Fn [TemplateParams Arena] (Vec PlacedObject)))]
  : Unit)
(defn instantiate [(name : String @ :region/scratch) (params : TemplateParams) (dest : Arena @ Region)]
  : (Result (Vec PlacedObject) TemplateError) @ Region)
```

**`world`** — the underlying data model these tools place objects onto, grounded in real,
already-shipped structs rather than invented: SHANKPIT's own `packages/world/terrain.h`
(`TerrainHeightfield{width, height, cell_size, origin_x, origin_z, float *heights}`,
`terrain_set_height`/`terrain_get_height`/`terrain_sample_height`) and `packages/common/block_map.h`
(`block_map_entry_t{name, block_id}`), plus GoblinFoxDragon's `server/worldapi/dragonfly_gen.go`
(`WorldBlock{X, Y, Z int; BlockName string}`) and `heightmap.go`'s `HeightmapChunk`/`ColumnHeight`.
`mapbuilder/tools`' own `Canvas`/`PlacedObject` types are built on this, not a separate world
model per game:

```clojure
(defstruct Terrain (heights : (Vec F64) @ Region) (width : I32) (height : I32) (cell-size : F64))
(defn set-height [(!t : &mut Terrain) (x : I32) (z : I32) (h : F64)] : Unit)
(defn get-height [(t : &Terrain) (x : I32) (z : I32)] : F64)

(defstruct PlacedObject (block-name : String @ Region) (x : I32) (y : I32) (z : I32))
```

**Founder's own hedge stands, restated honestly**: "maybe that s not stdlib i dunno" is a real,
open question this design doesn't resolve either way — `mapbuilder/tools`/`layout`/`template` are
designed here as stdlib packages (matching `editor/*`'s own precedent: interaction primitives a
program imports), but whether the actual visual builder *application* (the equivalent of Android
Studio's Layout Editor or Xcode's Interface Builder, as a standalone tool) belongs in this repo at
all, versus being its own separate application built on these primitives (same distinction already
drawn for MIXFORGE and the editor shell), is not decided by this pass.

### `pty` / `shell` / `ssh` / `crypto/*` — the concrete dogfooding path into PITVIPER

Founder: "then crunch on PARENA until we can dog food it into pitviper to fix our issue" — the
literal strangler-fig mechanism NORTHSTAR.md already names, applied to a real, current target:
PITVIPER's own two real bugs fixed this session (the `System32\bash.exe` WSL-stub misfire, Git
Bash not being found off PATH) both live in one place, `internal/pty/pty_windows.go`'s shell-
resolution logic. If PARENA had a `pty`/`shell` package covering the same ground, that logic could
move to PARENA-authored code over PITVIPER's plugin boundary instead of staying hand-written Go —
this section designs that package, direct precedent already shipped and real, not invented.

**`pty`** — spawn a subprocess attached to a pseudo-console, generalized from PITVIPER's own real
`Open()`/ConPTY (Windows)/`openpty` (POSIX) code:

```clojure
(defn open  [(shell : String @ :region/scratch) (cols : I32) (rows : I32) (dest : Arena @ Region)]
  : (Result Pty PtyError) @ Region)
(defn read  [(!p : &mut Pty) (dest : Arena @ Region)] : (Result String PtyError) @ Region)
(defn write [(!p : &mut Pty) (data : String @ Region)] : (Result I32 PtyError))
(defn resize [(!p : &mut Pty) (cols : I32) (rows : I32)] : (Result Unit PtyError))
(defn close [(!p : Pty)] : Unit)
```

Real, honest note on cross-target dispatch: NORTHSTAR's `#target` form branches by *compilation
target* (C/JVM/TS/Wasm), not by host OS — `pty/open`'s actual C-target body needs ConPTY vs.
`openpty` chosen by `#ifdef _WIN32`, ordinary C preprocessor branching *inside* the C-target
`inline-c` block, not a second PARENA-level dispatch mechanism. Flagged here since it's the first
package in this document where that distinction actually matters.

**`shell`** — the actual shell-resolution policy, a direct, real port of PITVIPER's own
`isWslStub`/`findGitBash`/fallback-chain logic (commits `908ac6a`, `8db557c`) onto `pty`:

```clojure
(defn resolve [(explicit : (Option String) @ :region/scratch)] : String @ :region/scratch)
  ;; explicit arg > $SHELL > Git Bash off PATH (skipping the WSL stub, same isWslStub check) >
  ;; Git Bash at its well-known install paths (same findGitBash check) > cmd.exe/zsh/bash fallback
(defn spawn-bash [(cols : I32) (rows : I32) (dest : Arena @ Region)] : (Result Pty PtyError) @ Region)
(defn spawn-zsh  [(cols : I32) (rows : I32) (dest : Arena @ Region)] : (Result Pty PtyError) @ Region)
```

**Real VS0 emitter gaps found and fixed compiling this file (2026-08-21)** — none specific to
`shell` itself, general emitter gaps this file happened to be the first real source to reach: a
NESTED `match` used as another match's own clause body (`resolve`'s own real policy chain:
`(match explicit (... s) (None (match (getenv "SHELL") (... s) (None ...))))` — a real, idiomatic
"chain of Option checks, fall through on None" pattern). The original clause-body emission called
`emit_expr()` directly, with no handling for `match` as a bare value, so the nested match mis-parsed
into a baffling "unknown identifier" error far from the real cause. Fixed by refactoring
`emit_match()` into a public entry point (owns the one real result-variable declaration) plus a
reusable core the clause-body composer recurses into directly, targeting the SAME, already-owned
result variable — no second declaration, the same real "declare once, learn the type from every
branch including nested ones" property `if`/`cond` already have elsewhere in this emitter. The exact
same underlying "raw `emit_expr()` where a statement dispatch is needed" gap was found a THIRD time
in `emit_loop_tail`'s own `when` handling (a non-last body form that's itself statement-shaped, e.g.
a `match`) — fixed by delegating those non-last forms to `emit_body()` itself instead of hand-rolling
a second, narrower dispatcher.

**Second real bug found and fixed in a follow-up pass (2026-08-21)**: this file's real body called a
real function literally named `getenv` — a genuine naming COLLISION with libc's own real `getenv`
(declared in `<stdlib.h>`, unconditionally included in every generated file), producing a real
"conflicting types" gcc error; a real bug in this file's own source, not a compiler gap. Renamed
`env-lookup`, matching `lookup-path`'s own real naming style right below it in the same file.

**`pty`'s own missing `Pty`/`PtyError` closed in the same follow-up pass**: every function in `pty`
used `Pty`/`PtyError` in its own real signature but the file never actually defined either — the
same real missing-definition-in-source-itself gap class already closed for pcap.prn/io.prn/
net/tcp.prn. `Pty` is a real, minimal, opaque fd wrapper, same shape as those files' own handles.

**CLOSED 2026-08-26** — real host implementation shipped (PARENA commit `d069439`), founder
real-time: "work on the pure parena editor port of pitviper in the parena repo." Both files
rewritten to `net/tcp.prn`'s own established raw-primitive-returns-scalar shape;
`runtime/parena_runtime.h` gained real `forkpty`-based `pty_open_impl`/`pty_read_impl`/
`pty_write_impl`/`pty_resize_impl`/`pty_close_impl` and real `env_get_impl`/`exec_lookpath_impl`/
`file_exists_impl`. Verified with a real end-to-end test (`tests/test_shell.c`, `make test-shell`)
that actually forks a real bash process attached to a real pty, writes a real command, and reads
real output back — not a mock — clean under ASan+UBSan. Two general VS0 emitter gaps found along
the way (both worked around at the stdlib level, not fixed in the compiler): top-level *private*
helper names aren't module-scoped either (only exported ones are — `pty.prn`'s own private
`raw-open` etc. collided with `io.prn`'s identically-named private helpers once compiled together,
fixed via a `pty-raw-` prefix), and bare `defenum` variant constructors resolve globally,
last-declaration-wins, not scoped to their own enum (`io.prn`'s `IoError.Other` and this file's own
new `PtyError.Other` collided the same way, fixed by naming the latter `PtyIoError` instead). See
`tests/test_shell.c`'s and `stdlib/pty.prn`'s own header comments for the full detail.

**`ssh`** — FFI-bound to `libssh2` (real, established, embeddable SSH client library — same FFI-
bind judgment as `linalg`'s BLAS/LAPACK and `media/codec`'s libavcodec, not a from-scratch SSH
protocol implementation):

```clojure
(defn connect [(host : String @ :region/scratch) (port : I32) (user : String @ :region/scratch)
                (dest : Arena @ Region)]
  : (Result SshSession SshError) @ Region)
(defn exec    [(!sess : &mut SshSession) (cmd : String @ Region) (dest : Arena @ Region)]
  : (Result String SshError) @ Region)
(defn open-pty [(!sess : &mut SshSession) (cols : I32) (rows : I32) (dest : Arena @ Region)]
  : (Result SshChannel SshError) @ Region)   ; interactive shell over SSH, same Pty-like read/write shape
```

**`crypto/hash`** / **`crypto/aes`** / **`crypto/ed25519`** — FFI-bound to OpenSSL/libsodium (same
judgment, not from-scratch cryptographic primitives — hand-rolled crypto is a well-known way to
introduce real, serious vulnerabilities, so this explicitly does not attempt it):

```clojure
(defn sha256 [(data : String @ Region) (dest : Arena @ Region)] : String @ Region)   ; hex digest

(defn aes-encrypt [(key : String @ Region) (plaintext : String @ Region) (dest : Arena @ Region)]
  : (Result String CryptoError) @ Region)
(defn aes-decrypt [(key : String @ Region) (ciphertext : String @ Region) (dest : Arena @ Region)]
  : (Result String CryptoError) @ Region)

(defn ed25519-keygen [(dest : Arena @ Region)] : KeyPair @ Region)
(defn ed25519-sign   [(key : &KeyPair) (msg : String @ Region) (dest : Arena @ Region)]
  : String @ Region)
(defn ed25519-verify [(pubkey : String @ Region) (msg : String @ Region) (sig : String @ Region)]
  : Bool)
```

**Real status, checked 2026-09-24:** the block above is still design-only — `crypto/ed25519.prn`
exists in the repo but is a non-working stub (`#target` calls `sodium_ed25519_keygen`, never
implemented anywhere, no libsodium linked; its own shape also violates the real `#target`
scalar/String/Bytes-only rule below). **`crypto/mldsa.prn` is PARENA's first real, actually-
working crypto binding** (EMILY/BACKLOG.md SECTION 536 follow-up, BIG_O/NORTHSTAR.md §29,
post-quantum ML-DSA-44/FIPS 204/Dilithium mode 2) — same judgment as this section's own stated
policy (FFI-bound to a real, independently-verified implementation, not hand-rolled), but FFI-
bound directly to a vendored copy of the official pq-crystals/dilithium reference
(`runtime/mldsa/`, CC0/public domain, byte-for-byte, opt-in via `PARENA_WITH_MLDSA`) rather than
OpenSSL/libsodium, since neither library has ML-DSA support yet. Uses `Bytes`, not `String` (key/
signature material is high-entropy binary data that would silently truncate at an embedded
`0x00` under `String`'s own `strlen`-based contract). Verified end to end via `make test-mldsa`
(`tests/test_mldsa.c`) — real keygen/sign/verify through the actual generated PARENA call chain,
tamper/cross-key rejection, ASan/UBSan clean. No live consumer wired to SSH auth yet (no post-
quantum public-key algorithm exists in the SSH protocol as GoblinFoxDragon's server implements
it) — a real, working primitive, honestly not yet consumed by anything, see `crypto/mldsa.prn`'s
own header comment for the full account.

### `ncurses` — real, kept narrow

Founder: "i guess ncurses needs to be added to stdlib," immediately followed by "all in on PARENA
stdlibs and only build out the ones we need to dogfood the fixes for PITVIPER" — real scope
discipline applied to this package specifically: PITVIPER is its own SDL2-rendered terminal
*emulator*, not an ncurses consumer, so this isn't itself part of the PITVIPER-dogfooding path.
Kept here only as a minimal, real, FFI-bound wrapper (same judgment as `sdl2`/`ssh`/`crypto`) for
whichever real terminal *program* — tmux included — ends up wanting one, not expanded further
while the founder's own priority is the compiler (below).

```clojure
(defn init [] : (Result Screen NcursesError))
(defn print [(!scr : &mut Screen) (y : I32) (x : I32) (text : String @ Region)] : Unit)
(defn refresh [(!scr : &mut Screen)] : Unit)
(defn getch [(!scr : &mut Screen)] : I32)
(defn endwin [(!scr : Screen)] : Unit)
```

### `firefly` / `firefly/ladybug` / `scarab` — testing, Go's package + Ginkgo/Gomega on top, beetle-named

**2026-08-20 update**: `firefly/gomega` renamed to `firefly/ladybug` — "gomega" broke this very
section's own beetle-naming convention (it's Go's own library name, not a beetle); ladybugs
(*Coccinellidae*) are real beetles and a direct pun (a *ladybug*-family matcher library is the
thing that finds *bugs*). `firefly/gomega` is kept as a back-compat alias with its exported API
unchanged. The whole framework has also been published as its own standalone repo,
`github.com/emilyspringerton/ladybug` (golden-indexed `LADYBUG-NORTH`), the same way Ginkgo and
Gomega are separate repos from the Go toolchain — this section stays the design source of truth,
that repo is the publish target.

Founder: "add testing to the stdlib" → "like the go testing module" → "and then build bdd ginkgo
style affordances on top" → "or in addition however that works" → "ginkgo and gomega" → "whatever
the BEETLE cute name equivalents of a testing library and a test runner" → "first in the base
testing framework which needs to be in place to builld the bdd framework and test runner" → "or
whatever goomega ginkgo are." Three real packages, matching the real Go ecosystem's own layering
exactly (Ginkgo and Gomega are two separate, real Go modules — `github.com/onsi/ginkgo`,
`github.com/onsi/gomega` — Ginkgo the BDD test-structure DSL *and test runner*, Gomega the matcher
library, each usable without the other), beetle-named per the founder's own naming convention
(`ringo`, above): **`firefly`** (fireflies are real beetles, family Lampyridae — "illuminating"
test results is the pun) for the base library, **`scarab`** for the runner/BDD layer (scarab
beetles' own real mythological association with cycles — a test runner that cycles through suites
on every run). Built in the order asked: base library first, since the runner/BDD layer is real,
scoped follow-up work built *on* it, not the other way around.

**`firefly`** — the base package, Go's own `testing.T` shape: a mutable test-state handle passed
into every test function, `errorf` records a failure and continues, `fatalf` records a failure and
stops that one test (matches Go's own `t.Error` vs. `t.Fatal` distinction exactly):

```clojure
(defstruct T (name : String @ Region) (failed : Bool) (messages : (Vec String) @ Region))

(defn errorf [(!t : &mut T) (msg : String @ Region)] : Unit)
(defn fatalf [(!t : &mut T) (msg : String @ Region)] : Unit)   ; also unwinds this one test, not the whole run
(defn skip   [(!t : &mut T) (reason : String @ Region)] : Unit)

(defstruct TestCase (name : String @ Region) (run : (Fn [&mut T] Unit)))
(defstruct TestReport (passed : I32) (failed : I32) (skipped : I32))

(defn run-tests [(cases : &(Vec TestCase)) (dest : Arena @ Region)] : TestReport @ Region)
```

**`firefly/gomega`** — depends on `firefly` only. The real matcher-chain shape (`Expect(x).To
(Equal(y))`), not a flat `assert-eq`-only surface — Gomega's own actual value is exactly this
composable matcher design:

```clojure
(defstruct Expectation (actual : &Any) (t : &mut T))

(defn expect [(actual : &Any) (!t : &mut T)] : Expectation)
(defn to           [(exp : &Expectation) (matcher : (Fn [&Any] Bool))] : Unit)   ; fails !t via errorf on mismatch
(defn equal        [(expected : &Any)] : (Fn [&Any] Bool))
(defn be-true       [] : (Fn [&Any] Bool))
(defn be-nil        [] : (Fn [&Any] Bool))
```

**`scarab`** — depends on `firefly`, `firefly/gomega`. The real Ginkgo shape:
`Describe`/`Context`/`It` nesting, `BeforeEach`/`AfterEach` hooks, plus the runner itself:

```clojure
(defn describe    [(name : String @ :region/scratch) (body : (Fn [] Unit))] : Unit)
(defn context     [(name : String @ :region/scratch) (body : (Fn [] Unit))] : Unit)   ; alias of describe, Ginkgo's own convention
(defn it          [(name : String @ :region/scratch) (body : (Fn [&mut T] Unit))] : Unit)
(defn before-each [(hook : (Fn [] Unit))] : Unit)
(defn after-each  [(hook : (Fn [] Unit))] : Unit)
(defn run-suite   [(dest : Arena @ Region)] : TestReport @ Region)   ; walks the registered Describe/Context/It tree
```

Real, honest limitation: `describe`/`context`/`it` need to register into a shared, ambient test
tree that `run-suite` later walks — real, non-trivial runtime bookkeeping (Ginkgo's own real
implementation does this with global mutable state + reflection-adjacent tricks), not specified in
depth here; the signatures are real, the registration mechanism's own implementation is flagged as
real follow-up work once VS0 can run enough Parena to build it against.

**`firefly` + `firefly/ladybug`: now real, gcc-clean, AND runtime-verified (2026-08-21)** —
founder, real-time: "can i please start to see some ladybug scarab tests too please?" A real,
complete example test suite now exists and actually passes: `examples/stats_ladybug_test.prn`,
4 real BDD-style cases against `stats.prn`'s own `mean`/`std`/`min`/`max`/`sqrt-of`, run through
`firefly/run-tests` for real — `passed=4 failed=0 skipped=0`, confirmed at runtime, not just a
clean compile (and confirmed the matcher chain has real teeth: a separate harness deliberately
fed `equal`/`be-close-to` values that should fail, and both were correctly caught).

`firefly/ladybug`'s own design above is `&Any`-typed (a real matcher has to work across every type
under test) — genuinely unbuildable as written: VS0 has no `Any` reference type or generics, and
`deep-eq?`/`is-none?` were never defined. **Specialized to F64** instead (this session's own
verified numeric stdlib work — array/stats/linalg — is entirely F64-valued, so this is real,
useful scope, not a toy): `equal`/`be-close-to` (a real, standard float-tolerance matcher, the
`BeNumerically("~", x, delta)` every real matcher library needs the moment it compares an
irrational/computed value like `std`'s own sqrt-derived result). `be-nil`/generic `&Any` support
remain real, separate, un-attempted work, blocked on VS0 growing generics.

A second real redesign was needed along the way: the original `equal`/`be-close-to` returned
CLOSURES (`(fn [actual] (= actual expected))`, capturing `expected`) — this session's own `fn`-
literal support deliberately builds non-capturing lambdas (a generated lambda is a real top-level
`static` C function, which can't see an enclosing function's own locals), so this never compiled.
Real closures are a genuinely separate, large feature (VS0's whole `(Fn [..] ..)` C representation
is a bare function pointer everywhere else, not a closure object) — not attempted. Matchers are
data instead: a real `Matcher` tagged union (`Equal`/`CloseTo`), with `to` pattern-matching on it
via a real `match` — same visible call-site shape (`(to &exp &(equal y dest))`), no closures
anywhere.

**Four real, general VS0 emitter gaps closed getting this example to compile and actually pass**,
none specific to this test file — general gaps it happened to be the first real source to reach:
(1) multi-field defenum pattern DESTRUCTURING in `match` (e.g. `(CloseTo expected tolerance)`) —
construction has supported 2+ real fields since earlier this session, but a match clause's own
pattern parsing only ever captured the FIRST bound name; a second bound name fell through to
"unknown identifier." (2) a single-field defenum pattern's own bound value is now scope-tracked
with its real field type (not a generic `void *`) when that type is known, so a real `(deref ...)`
at the use site — the same established convention `dataframe.prn`'s own `(deref col)` already
relies on — correctly casts through to the real type instead of comparing `double` against
`void *`. (3) a bare symbol naming a real, known, already-registered top-level `defn`, used as a
VALUE (not called) — e.g. `{:run test-mean-of-known-values}`, assigning a named test function to
`TestCase.run` — had no handling; `scope_lookup` only ever finds parameters/locals, never
top-level functions. A real C function's own bare name already IS a valid function-pointer value,
the same real fact a generated lambda's own name already relies on. (4) `vec/push!` onto a Vec of
real STRUCT values (not scalars) — e.g. pushing a constructed `TestCase` — was never boxed at all;
the boxing decision only ever fired for the literal strings `"int"`/`"double"`. Generalized to use
the same `ensure_box_helper()` machinery Ok/Err/Some already rely on for any non-pointer,
non-scalar value type, found via the same `find_dest_arena()` scope search.

### `pitviper/protocol` / `compress/lz4` — the custom remote-IDE protocol, resolved scope

Founder: "basically i am extending my IDE which is actually this VPS" → "i am using pitviper to
bring the affordances in a more gui way when we dont need to live in ssh necessarily" → "but if i
can just pop open a gui nerd tree style thing for the current directory" → "and then it opens
pitviper native vim on the local windows computer" → "and then it uses git to push the changes up
to the server if we need to make custom edits" → separately, AskUserQuestion confirmed a **custom
PITVIPER server** over adopting an existing remote-graphics protocol (Sixel/iTerm2 images), plus
"all the packet hacks we can" / "lz4ify the fuck out of everything." Real, stated motivation for
why this is worth building at all, not a speculative nice-to-have: "previously if i wanted to make
file changes i would go on github" — the whole point is replacing a slow, disconnected GitHub-web-
UI round-trip with a fast, local-editor loop directly against the VPS's own live state. Founder's
own framing, live: "we are building crisper feedback loops with pitviper." The full real workflow,
now concrete enough to design a real protocol against, not speculative:

1. GUI popout (client-side, PITVIPER's own SDL2 rendering) requests a directory listing from a
   small **server-side daemon** running on the VPS.
2. Selecting a file fetches its real content over `ssh` (already designed above), opens it in
   PITVIPER's own native, PARENA-authored vim-like editor — **locally, on the Windows machine**,
   not rendered remotely. This is a real, deliberate architecture choice, not a detail: the "GUI
   popout" protocol is for *browsing* (directory trees, panels), editing itself stays a real local
   editor with real local responsiveness, the same reason VS Code's own Remote-SSH mode syncs file
   content locally rather than streaming a remote text-editing UI.
3. Edits happen locally; round-tripping back to the server is real, existing `git push` — not a
   new PARENA-native git library, invoked as a real subprocess through `shell`/`pty` above. Scoped
   deliberately narrow: reusing what already works (git) rather than reimplementing it.

```clojure
; pitviper/protocol — depends on net/tcp, string, vec
(defenum Request
  (ListDir (path : String @ Region))
  (FetchFile (path : String @ Region)))   ; the actual bytes travel over ssh/exec, not this channel

(defenum DirEntry (File (name : String @ Region)) (Dir (name : String @ Region)))
(defenum Response
  (DirListing (entries : (Vec DirEntry) @ Region))
  (Error      (msg : String @ Region)))

(defn serve   [(port : I32) (root : String @ :region/scratch)] : (Result Unit NetError))   ; the real "PITVIPER server" daemon
(defn connect [(host : String @ :region/scratch) (port : I32) (dest : Arena @ Region)]
  : (Result ProtocolSession NetError) @ Region)
(defn request [(!sess : &mut ProtocolSession) (req : Request) (dest : Arena @ Region)]
  : (Result Response NetError) @ Region)
```

**`compress/lz4`** — depends on `vec` only. LZ4 is picked specifically, not zstd/gzip, because the
founder's own ask was about keeping a live, interactive protocol *fast*, and LZ4's real, well-known
niche is exactly "favor compression/decompression speed over ratio" for latency-sensitive links,
not archival size. Original design here specified an FFI-bound wrapper around the real, tiny,
widely-embedded LZ4 reference implementation (`String`-in/`String`-out) — founder, real-time,
overriding that: **"but it needs to be a pure parena implementation."**

**Now real, gcc-clean, AND runtime-verified (2026-08-21)** — the real, structural blocker the
FFI-bound design above was originally scoped around (`Vec` storing `void *` items, no real
boxing/unboxing path for raw `I32` byte values) is closed, by this same session's own earlier work
(the general scalar-boxing widening, plus the `vec_get`/hint-lookup fixes). A real, pure-PARENA
LZ4-STYLE compressor now exists — literal runs + back-reference matches, the same real idea LZ4's
own format is built on:

```clojure
(defstruct Token (offset : I32) (match-len : I32) (literal : I32))
(defn compress   [(input : &(Vec I32)) (dest : Arena @ Region)] : (Vec Token) @ Region)
(defn decompress [(tokens : &(Vec Token)) (dest : Arena @ Region)] : (Vec I32) @ Region)
```

Real, honest scope, distinct from the original `String`-in/`String`-out design above: this is a
real LZ4-STYLE compressor, not a byte-for-byte reimplementation of liblz4's own wire format (its
own frame headers, block-size negotiation, and literal/match-length bit-packing remain real,
separate, un-attempted work) — `Token` is this file's own real, honest intermediate
representation. Match-finding is real and correct but naive (brute-force scan over every earlier
position, O(n²)) — the same "correct first, fast later" judgment this whole stdlib already uses
throughout (`linalg`'s own naive `matmul`, `sort`'s own insertion sort) — a real hash-chain match
finder is a genuine, separate performance follow-up once something real needs it. Verified via a
real round-trip harness: repeated phrases, run-length/overlapping-copy data (offset < match-len,
the trickiest real LZ4 case — confirmed correct), mostly-unique text, and edge cases (empty input,
single byte) all round-trip byte-exact; a 100-byte highly repetitive input compresses to 3 tokens,
confirming real compression, not just correctness. A real, general emitter gap surfaced and fixed
along the way: `&mut (ComplexType)` (e.g. `copy-match`'s own `&mut (Vec I32)` parameter) had no
real parameter shape to compile through at all — the two-token `&mut Type` branch only ever
accepted a single-symbol target, and the `&(ComplexType)` branch only ever accepted bare `&`, never
`&mut`, as its own leading token. A second, separate, self-caught bug: a `loop` used as a
function's own tail whose own body never resolves a real terminal value on any path (a `when`-only
tail where every branch either recurs or stops, `copy-match`'s own exact shape) used to still
unconditionally emit a `return` statement, returning a genuinely uninitialized value from a
`void`-declared function — fixed in both `emit_loop` and `emit_match`.

`pitviper/protocol/request`'s own real wire format would still run every `Response` through
`compress/lz4`'s `compress` before sending, `decompress` on receipt — real, direct application of
"lz4ify the fuck out of everything" — though the wire-format integration itself (converting a real
`String` payload to/from `(Vec I32)` bytes at that boundary) is real, separate, un-attempted work.

**Real, honest limitation**: the server daemon's own file-system-watching/live-update behavior
(does the GUI tree refresh automatically on remote changes, or only on demand?) is real, unresolved
product design, not answered here — same "flagged, not resolved" pattern as everywhere else in
this doc.

### `profile` / `staticanalysis` — gnarly C/C++-grade tooling, FFI-bound to the real thing

Founder: "PARENA should help address mempry issues" — already this language's own core value
proposition, not a new package: region typing (NORTHSTAR's "Memory model" section) catches the
exact bug class (escaping pointers, use-after-free-shaped errors) at compile time, which is a
stronger guarantee than any of the tools below give a C/C++ program *after the fact*. Then: "profiling
needs to be built into PARENA std lib" → "gnarly c and cpp style profiling" → "all of the state of
the art static analysis tools too built into the stdlib."

**`profile`** — FFI-bound to real, established profiling infrastructure (same judgment as `ssh`/
`crypto`/`media/codec`/`compress/lz4` above, not a from-scratch profiler): Linux `perf_event_open`
for real sampling-based CPU profiling (the same real mechanism `perf record` itself uses), with a
`callgrind`-style instrumented mode as the real, honest "slower but exact call-graph" alternative
(Valgrind's own callgrind is the real prior art named directly):

```clojure
(defn start-cpu-profile [(dest : Arena @ Region)] : (Result Profiler ProfileError) @ Region)
(defn stop-cpu-profile  [(!p : Profiler) (out-path : String @ :region/scratch)]
  : (Result Unit ProfileError))   ; writes a real perf.data-compatible or pprof-compatible file
(defn heap-snapshot [(dest : Arena @ Region)] : HeapSnapshot @ Region)   ; per-region byte counts, real and cheap since Arena already tracks used/capacity
```

`heap-snapshot` is the one real, native (non-FFI) piece: unlike CPU profiling, PARENA's own
region/arena model already tracks exactly what a heap profiler wants (bytes allocated per
region, arena-by-arena) — no external tool needed for that half, a real, load-bearing
consequence of the language's own design, not a coincidence.

**`staticanalysis`** — FFI-bound to real, established static analyzers (clang-tidy, cppcheck,
real prior art named directly, not invented tool names) for the checks region typing itself
doesn't cover (style, real C-target-specific footguns once code is emitted, dead-code detection):

```clojure
(defn run [(target-c-file : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result (Vec Diagnostic) AnalysisError) @ Region)

(defstruct Diagnostic (severity : Severity) (message : String @ Region) (line : I32))
(defenum Severity (Info) (Warning) (Error))
```

Real, honest scoping note, not glossed over: `staticanalysis/run` operates on VS0's own *emitted
C* (post domain-3), catching issues in the C target specifically — it is not a second Parena-
source-level analysis pass competing with `region_analyze` itself, which already is the real,
compile-time-enforced static analysis for the properties that actually matter most (region safety),
stronger than anything an external C linter can see once the region information itself has been
erased by emission.

### `git` — as a real PARENA stdlib, not just shell/pty subprocess calls

Founder: "we need to start building our own GIT gui in the browser on top of iduna" → "write it in
rails before we PARENA it" → "as a parena stdlib." The founder's own real sequencing for the
GitHub-alternative web UI itself is Rails first (own admitted reasoning: "i guess we build it in
ruby on rails thats what github and gitlab do" → "i dunno why tho" — pattern-matched off real
prior art, not a deeper technical reason, real and honestly stated as such) — that web app is
explicitly **not** designed here. What *is* real PARENA stdlib scope right now: the same "as a
parena stdlib" instruction applied to `pitviper/protocol`'s own already-noted git-push-back path
(above: "invoked as a real subprocess through `shell`/`pty`... reusing what already works") —
promoted from an inline note into its own real package, since founder-flagged "as a parena stdlib"
is a real, separate ask from wrapping a couple of subprocess calls ad hoc:

```clojure
(defn status [(repo-path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result GitStatus GitError) @ Region)
(defn diff   [(repo-path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result String GitError) @ Region)
(defn add    [(repo-path : String @ :region/scratch) (paths : &(Vec String))] : (Result Unit GitError))
(defn commit [(repo-path : String @ :region/scratch) (message : String @ Region)] : (Result Unit GitError))
(defn push   [(repo-path : String @ :region/scratch) (remote : String @ :region/scratch)
               (branch : String @ :region/scratch)]
  : (Result Unit GitError))
```

Real, honest scoping, same judgment already used for `ssh`/`crypto`/`compress/lz4`: this wraps the
real `git` CLI via `shell`/`pty` (spawn `git status`/`git diff`/etc., parse real stdout) rather
than reimplementing Git's own object model, pack-file format, or wire protocol from scratch —
those are real, substantial, separate undertakings (this is exactly the kind of thing the eventual
Rails-then-PARENA GitHub-alternative web UI would itself need built out for real, once that
project actually starts) that this pass explicitly declines to attempt.

### `media/tts` — F5-TTS as a local sidecar, resolved scope

Founder: "we need to build a FIRE TTS model into pitviper" → AskUserQuestion confirmed the real,
specific model: **F5-TTS** (`SWivid/F5-TTS`, a real 2024 open-source flow-matching TTS model) →
"its gotta be tiny and local" → real, stated tension flagged directly rather than glossed over:
F5-TTS's real checkpoints run a few hundred MB and need a real PyTorch/ONNX inference runtime —
genuinely local (no cloud API call), not genuinely tiny in the sense of something FFI-bindable
into a native Go+SDL2 binary the way `ssh`/`crypto` above are. AskUserQuestion resolved this as a
**local sidecar service**, not a scope swap to a smaller model: F5-TTS runs as its own small local
Python process (the real F5-TTS repo, unmodified), PITVIPER/PARENA talk to it over a local
socket — text in, raw audio out, played via `sdl2`'s own `queue-audio` (already designed above,
same `NDArray`-as-PCM-buffer reasoning `io/read-floats` already established for GPT-2 checkpoint
weights).

```clojure
(defn synthesize [(text : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result NDArray TtsError) @ Region)   ; PCM samples, fed straight into sdl2/queue-audio
(defn connect-sidecar [(socket-path : String @ :region/scratch)] : (Result Unit TtsError))
```

Real, honest limitation: the F5-TTS sidecar process itself (starting it, health-checking it, the
actual Python-side inference code) is real, separate, unstarted work — this designs the PARENA-
side client call only. Real, honest sequencing note also flagged plainly: PARENA can't execute
code yet (VS0 domains 3-4 only cover the exact shape `examples/valid_only.prn` uses, not a real
program like this), so PITVIPER's own near-term TTS integration — if wanted before VS0 progresses
further — would need to be real Go code talking to the same sidecar, not this `.prn` design,
mirroring how every other "dogfood PARENA into PITVIPER" package in this document is currently
signatures-and-intent, not something actually running inside PITVIPER today.

### `pitviper/quicklook` — real, concrete interaction model, macOS Quick Look as the named precedent

Founder, real and concrete, not exploratory: "when we have the nerd tree we will have hotkeys and
or buttons or some kind of affordance to let us either edit or view - ok edit is double click into
the vim like editor - view is like SPOTLIGHT on the mac - clicking on or using jk to select a file
and then hitting space downlads the file and displays it just like spotlight" → "start with
markdown" → "but we will do images" → "videos" → "audio" → "all built on PARENA." Real macOS
precedent named directly (Quick Look, triggered by Space in Finder/Spotlight) — not a redesigned
interaction model, a real, already-proven one applied here. Depends on `pitviper/protocol` (the
`FetchFile` request already designed) and `mapbuilder/tools`'s own real `pixel-to-cell`/selection
plumbing for the j/k-and-click file-tree navigation itself.

```clojure
(defenum PreviewKind (Markdown) (Image) (Video) (Audio) (Unsupported))

(defn detect-kind  [(path : String @ :region/scratch)] : PreviewKind)   ; real, by extension -- .md/.png/.mp4/.wav etc.
(defn open-preview  [(path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Unit PreviewError) @ Region)   ; fetches via pitviper/protocol, dispatches by PreviewKind
(defn open-editor    [(path : String @ :region/scratch)] : (Result Unit PreviewError))   ; double-click, real vim-like editor open
```

Sequenced exactly as asked, each a real, separate rendering technology, not incremental variations
of the same one:

- **Markdown (first)** — real text layout (headings/lists/code blocks/emphasis), rendered via
  `sdl2`'s own text path, no image/video decode needed — the real reason it's the honest starting
  point, not just "easiest."
- **Image** — a real, separate technology: decode via `media/codec` (already designed, FFI-bound),
  render the decoded frame as an `sdl2` texture.
- **Video** — depends on `media/codec`'s own frame-by-frame decode plus real playback timing (not
  just one decoded frame) — genuinely the most involved of the four, real follow-up work once
  image preview is real and working.
- **Audio** — plays through `media/audio`'s own `play` (already designed above), no new decode
  path beyond what `media/codec` already covers.

Real, honest limitation, same pattern as the rest of this document: this designs the real,
requested interaction model and the real dispatch surface; the actual Markdown-layout algorithm,
image/video decoder integration depth, and playback-timing code are each genuinely separate
implementation work, not resolved by this pass.

### `net/vpn` / `net/packetradio` / `net/mesh` — real domains, real named prior art

Founder: "also we need any networking primatives for a vpn and beyond" → "also our domains are
mesh networks and packet radios" — a real, direct statement of what EINHORN_INDUSTRIAL's own
networking work actually covers, not a hypothetical. Three packages, each FFI-bound to real,
established, named technology (same judgment as everywhere else in this document — none of these
protocols get reimplemented from scratch):

```clojure
; net/vpn — FFI-bound to WireGuard (real, modern, deliberately simple protocol with real
; embeddable C/Go reference implementations — the honest choice over OpenVPN/IPsec's own much
; larger real implementation surface)
(defn create-tunnel  [(config : WgConfig) (dest : Arena @ Region)] : (Result Tunnel VpnError) @ Region)
(defn tunnel-send     [(!t : &mut Tunnel) (data : String @ Region)] : (Result Unit VpnError))
(defn tunnel-recv     [(!t : &mut Tunnel) (dest : Arena @ Region)] : (Result String VpnError) @ Region)

; net/packetradio — FFI-bound to AX.25 (real, decades-old amateur-radio packet protocol) + APRS
; (real, built on AX.25) framing
(defn ax25-encode [(payload : String @ Region) (dest : Arena @ Region)] : String @ Region)
(defn ax25-decode [(frame : String @ Region) (dest : Arena @ Region)] : (Result String Ax25Error) @ Region)
(defn aprs-parse  [(packet : String @ Region) (dest : Arena @ Region)] : (Result AprsPacket AprsError) @ Region)

; net/mesh — FFI-bound to real mesh routing (Meshtastic-style LoRa mesh, or B.A.T.M.A.N.-adv for
; a wired/wifi mesh -- both real, named, not invented)
(defn join-mesh   [(config : MeshConfig) (dest : Arena @ Region)] : (Result MeshNode MeshError) @ Region)
(defn broadcast   [(!node : &mut MeshNode) (data : String @ Region)] : (Result Unit MeshError))
(defn mesh-recv   [(!node : &mut MeshNode) (dest : Arena @ Region)] : (Result (String String) MeshError) @ Region)   ; (sender-id, data)
```

Real, honest limitation: which specific mesh technology (Meshtastic/LoRa vs. B.A.T.M.A.N.-adv)
depends on real hardware/deployment decisions (LoRa radios vs. wifi mesh) this pass doesn't have
enough information to resolve — both real signatures are given, actual backend selection is real
follow-up work once a specific deployment is chosen, not guessed at here.

### `cli` / `config` — Cobra/Viper equivalents, and the `parena` CLI's own eventual self-hosting target

Founder: "we need to build parena cli to start systamatizing it" → "so alsoo the cli stuff needs
to be in stdlib - viper and cobra equivalents" → "we will build the parena cli in PARENA of
course." Real, named Go prior art (`spf13/cobra` for command trees, `spf13/viper` for layered
config) — the real reason these are designed together: Viper's own actual value is precedence-
ordered config sources (flags > env > file > defaults), which only matters once a real `cli`
package's flags exist to be one of those sources.

```clojure
; cli — Cobra-equivalent
(defstruct Command
  (name        : String @ Region)
  (short       : String @ Region)
  (run         : (Fn [&(Vec String)] Unit))
  (subcommands : (Vec Command) @ Region))

(defn add-command [(!parent : &mut Command) (child : Command)] : Unit)
(defn add-flag    [(!cmd : &mut Command) (name : String @ Region) (default : String @ Region)] : Unit)
(defn execute     [(!root : &mut Command) (args : &(Vec String))] : (Result Unit CliError))

; config — Viper-equivalent, depends on cli (for flag precedence) + string
(defn load [(config-path : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Config ConfigError) @ Region)
(defn get  [(cfg : &Config) (key : String @ :region/scratch)] : (Option String))   ; real precedence: flag > env > file > default
```

Real, honest connection stated plainly: this is the real, concrete first target once self-hosting
(NORTHSTAR.md's own "Self-hosting" section) actually starts — `main.c`'s own hand-written
`argv`-scanning `parse`/`analyze`/`build` dispatch would be the first real thing rewritten against
`cli`/`config`, not a hypothetical example. Not attempted yet: self-hosting itself hasn't started
(domains 4-5 of VS0 are the real remaining prerequisite work).

### `pentest/*` — Kali-equivalent toolkit, FFI-bound to the real, standard tools

Founder: "std libs for full pen test tools" → "backtrack" → "or whatever the newest swiss army
knife bootable linux" (BackTrack's real, current successor: **Kali Linux**, the real, standard
pentest distro) → "all the most popular tools" → "wireshark" → "all that shit" → "rainbow tables"
→ "built in to PARENA stdlib." Real, named prior art throughout, not invented tool names — every
package below FFI-binds the actual real tool Kali itself ships, same judgment as `ssh`/`crypto`/
`compress/lz4` elsewhere in this document. Standing note, not a strategic pivot: this is authorized-
testing tooling for EINHORN_INDUSTRIAL's own infrastructure (IDUNA, EINHORN_SURVIVAL, the various
nginx-fronted sites), same incidental-tooling role security-adjacent work has had all along, not a
change in what this org actually is.

```clojure
; pentest/scan — FFI-bound to nmap
(defn scan-ports [(target : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result (Vec PortResult) ScanError) @ Region)

; pentest/pcap — FFI-bound to Wireshark's own capture engine (tshark/libpcap, the same real
; library dumpcap and tshark are themselves built on)
(defn start-capture [(iface : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result Capture PcapError) @ Region)
(defn read-packet   [(!cap : &mut Capture) (dest : Arena @ Region)] : (Option Packet) @ Region)
(defn filter        [(!cap : &mut Capture) (bpf-expr : String @ :region/scratch)] : (Result Unit PcapError))

; pentest/webapp — FFI-bound to sqlmap (SQL injection testing) + Nikto (web vuln scanning)
(defn sql-injection-test [(url : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result (Vec Finding) WebScanError) @ Region)
(defn web-vuln-scan      [(url : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result (Vec Finding) WebScanError) @ Region)

; pentest/wireless — FFI-bound to the Aircrack-ng suite
(defn capture-handshake [(iface : String @ :region/scratch) (bssid : String @ :region/scratch)
                          (dest : Arena @ Region)]
  : (Result Handshake WirelessError) @ Region)

; pentest/crack — FFI-bound to John the Ripper / Hashcat, plus real rainbow-table lookup
; (rcracki-mt-style: a precomputed hash-chain table traded for real disk space instead of
; per-attempt hash compute, the actual real technique named)
(defn crack-hash        [(hash : String @ Region) (wordlist-path : String @ :region/scratch)]
  : (Option String))
(defn rainbow-table-lookup [(hash : String @ Region) (table-path : String @ :region/scratch)]
  : (Option String))

; pentest/exploit — FFI-bound to Metasploit. The one genuinely sensitive package in this
; section, stated plainly rather than glossed over: this is real exploitation-framework
; tooling, authorized-testing-only by design and intent, same real-world norm every other
; Metasploit integration (including Metasploit's own official API) already operates under.
(defn run-module [(module-name : String @ :region/scratch) (target : String @ :region/scratch)
                   (dest : Arena @ Region)]
  : (Result ExploitResult ExploitError) @ Region)
```

Real, honest limitation, same pattern as the rest of this document: every tool above already has
its own real, mature CLI/library surface (nmap's XML output, tshark's own packet-dissection API,
Metasploit's own RPC API) — the actual FFI/subprocess-parsing glue code for each is real, separate
implementation work, not written here; these are the real call signatures a PARENA program would
use once that glue exists.

#### `yoko` — a real, PARENA-native module/payload framework, not an FFI wrapper (renamed from pentest/exploit/native)

Founder, real-time: "instead of calling out to c for all of the pentest tools" → "like we need
metasploit in PARENA" → "not calling out to it" → "its fint to get it to compile for now" → "but
we really need thhe actaul toools" → (clarified) "some of the underlying stuff" → "sure" → "call
out to c" → "you have to" → "we need to write in parena so we can compile in parena". Distinct
from `pentest/exploit` above (which stays exactly as designed — a real, useful FFI binding to
Metasploit's own mature module database, not being replaced): this is a real, native module/
payload TYPE SYSTEM and orchestration layer, grounded in Metasploit's own actual architecture
(a module has a target, a rank, options, a `check` and an `exploit` step; a payload has a
platform/arch and generates raw bytes; a successful exploit produces a session) — with only the
genuine low-level boundary (raw socket delivery, actual shellcode bytes) going through `#target`,
the same real "PARENA orchestrates, `#target` touches the actual wire" split every other FFI-
adjacent package in this document already uses (`gfd.prn`, `csv.prn`, `pentest/scan.prn`, etc.).

```clojure
(defenum Rank (Excellent) (Great) (Good) (Normal) (Average) (Low) (Manual))
(defenum Platform (Linux) (Windows) (MacOS) (Generic))

(defstruct Target       (name : String @ Region) (platform : Platform))
(defstruct ModuleOption (key : String @ Region) (value : String @ Region))
(defstruct Payload      (name : String @ Region) (platform : Platform) (bytes : (Vec I32) @ Region))
(defstruct ExploitModule (name : String @ Region) (rank : Rank) (target : Target)
                          (options : (Vec ModuleOption) @ Region))
(defstruct Session      (id : I32) (target : Target) (active : Bool))

(defn check            [(m : &ExploitModule)] : Bool)   ; real check-before-fire, #target at the wire
(defn generate-payload [(name : String @ :region/scratch) (platform : Platform) (dest : Arena @ Region)]
  : Payload @ Region)                                    ; real shellcode gen is #target, real host work
(defn exploit          [(m : &ExploitModule) (p : &Payload) (dest : Arena @ Region)]
  : Session @ Region)                                    ; real delivery is #target, real host work
```

`stdlib/yoko.prn` implements exactly this shape, real, `parena build`-verified
(compiles today) — `check`/`generate-payload`/`exploit`'s own bodies are `#target` stubs (the
"you have to call out to C for the underlying stuff" part, explicitly OK'd), while `ExploitModule`/
`Payload`/`Session`/`Rank`/`Platform` and everything that composes them are real, native PARENA
types the region analyzer and emitter actually check. Real, honest scope: the `#target` bodies are
stubs today (no real shellcode generation or wire delivery implemented) — the ask was explicitly
"fine to get it to compile for now," not a claim that this fires real exploits yet.

### `idvault` / `pitviper/expand` — real, deliberately deferred, not designed deep

Founder: "and vault integration for password management" → checked directly, confirmed real: IDUNA
already has a working Vault (`internal/vault/store.go`, real REST API — `/api/v1/vault/init`+
`unlock`+`lock`+`status`+`items` CRUD, client-side-encrypted `Item`/`RawItem`). Real signature only
(no deep design pass), per PITVIPER's own new §7 principle (docs/NORTHSTAR.md) the founder stated
immediately after: "keep it an agnostic tool until we really need to tighten all of those feedback
loops":

```clojure
(defn unlock [(password : String @ :region/scratch) (dest : Arena @ Region)]
  : (Result VaultSession VaultError) @ Region)
(defn get-item [(!sess : &VaultSession) (id : I32) (dest : Arena @ Region)]
  : (Result String VaultError) @ Region)
```

`pitviper/expand` — real precedent named nowhere directly by the founder but real and worth
citing: macOS's own Text Replacement / the real, popular open-source **Espanso** tool (trigger
string → expansion, works inside any terminal). Same deliberately-shallow treatment as `idvault`
above — real signature, not a deep design pass, until real usage justifies more:

```clojure
(defn register-snippet [(trigger : String @ :region/scratch) (expansion : String @ Region)] : Unit)
(defn expand-if-match   [(buffer : String @ Region)] : (Option String))
```

### `pitviper/tiling` — real i3wm interaction model

Founder: "add i3 window management affordances to the stdlib." Real, named precedent (i3 — the
real, well-known keyboard-driven Linux tiling window manager), applied to PITVIPER's own real
panes (already has a real pane concept per `docs/NORTHSTAR.md`'s own "native pane model... does
not wrap another multiplexer" design constraint — §5): i3's own real model is a tree of splits
(horizontal/vertical), each leaf a window, keyboard-driven focus movement and window movement
between splits, plus workspaces as named, switchable sets of that tree.

```clojure
(defenum SplitDirection (Horizontal) (Vertical))
(defenum Layout (SplitContainer (direction : SplitDirection) (children : (Vec Layout) @ Region))
                (Leaf (pane-id : I32)))

(defn split       [(!layout : &mut Layout) (pane-id : I32) (direction : SplitDirection)] : Unit)
(defn focus-move  [(!layout : &mut Layout) (direction : SplitDirection)] : Unit)   ; i3's own real h/j/k/l-style focus movement
(defn switch-workspace [(name : String @ :region/scratch)] : Unit)
```

Real, honest limitation: same deferred-depth treatment as `idvault`/`pitviper/expand` above, real
signatures only, not deep — PITVIPER's own real pane model already exists in Go (per its own
NORTHSTAR), this designs what a future PARENA-native tiling layer would look like once dogfooded
in, not a redesign of what's already shipped.

### `cache` — Russian-doll nested caching, Rails' own real precedent

Founder: "add russian doll nested cashing to the stdlib." Real, named prior art: Rails'
"Russian doll caching" — a fragment's own cache key is derived not just from its own identity and
version, but from every child fragment's *current* key too, so touching a child (bumping its own
version) changes the child's key, which changes the parent's composed key, which is a real cache
miss on the parent next time it's fetched — cascading invalidation for free, from key composition
alone, with no explicit "walk up and invalidate every ancestor" bookkeeping anywhere.

```clojure
(defn open       [(dest : Arena @ Region) (namespace : String @ :region/scratch)] : Cache @ Region)
(defn key        [(name : String @ :region/scratch) (version : I32) (children : (Vec String) @ Region)] : String @ Region)
(defn fetch      [(!c : &Cache) (k : String @ :region/scratch) (compute : (Fn [] String))] : String @ Region)
(defn invalidate! [(!c : &Cache) (k : String @ :region/scratch)] : Unit)
(defn touch!     [(!c : &Cache) (name : String @ :region/scratch)] : I32)   ; bumps + returns the new version
```

`key` is the real Russian-doll mechanism: it composes `name`/`version` with every string already
in `children` (each child's own most recent `key` result, collected by the caller) into one
composed key — a real, honest string composition (e.g. `name/version/child1-key/child2-key`), not
a cryptographic content hash; VS0 has no hashing primitive in scope yet, and a Rails-style
composed key is real, working prior art on its own without one. `fetch` is the classic
cache-fetch-or-compute-and-store idiom (`Rails.cache.fetch(key) { compute }`): look `k` up in `c`,
return it on a hit, otherwise call `compute`, store the result under `k`, and return it. `touch!`
is the explicit, real invalidation primitive for a leaf fragment that has no cache-derived key of
its own (e.g. a value read fresh from a database row) — bump its version so every parent whose
composed `key` call includes this fragment's name picks up a new value next call.

Real, honest limitation: the actual storage backend (in-memory map, on-disk, shared across
processes) is real, host-side, undecided work — same `#target` FFI-declared-here,
implemented-elsewhere shape every other stdlib package in this doc already uses for its own real
substrate (`thread`'s pthreads, `sql/driver`'s real driver). `(Vec String)`/`(Fn [] String)`-typed
parameters above are real VS0 gaps too (collections-as-parameters, and callback parameters with a
non-`Unit` return) — not glossed over, this doc's own job is to describe the target shape even
where the compiler doesn't reach it yet.

### `container/lxc` / `container/cgroup` — LXC + cgroups v2, real isolation primitives

Founder, real-time (from the Moltbook/OpenClaw hardening thread — `docs/NORTHSTAR_MOLTBOOK_
INTEGRATION.md` §4's "dedicated, non-privileged OS user/container" requirement): "we probably need
to bring in a round of hardening first" → "LXC primatives" → "container primatives" → "chgroups"
→ "built into the standard library" → "cli first" → "plan the stdlib deps" → "then march onward".
Planning pass only, per the founder's own "plan the stdlib deps" — not yet implemented.

Two real, separate, layerable primitives, not one blob:

**`container/lxc`** — high-level container lifecycle, FFI-bound to real `liblxc`
(`lxc/lxccontainer.h`, the same C API `lxc-create`/`lxc-start`/`lxc-stop` shell out to), matching
this doc's own established FFI-binding pattern (`sdl2`, `media/audio`, `pentest/*`, `git` above —
`#target` inline-C declares the real host symbols, this doc doesn't pretend a pure-PARENA
reimplementation of LXC itself):

```clojure
(defn create   [(name : String @ :region/scratch) (template : String @ :region/scratch)] : (Result Container LxcError) @ Region)
(defn start    [(!c : &mut Container)] : (Result Unit LxcError))
(defn stop     [(!c : &mut Container)] : (Result Unit LxcError))
(defn destroy  [(!c : &mut Container)] : (Result Unit LxcError))
(defn set-config [(!c : &mut Container) (key : String @ :region/scratch) (value : String @ :region/scratch)] : (Result Unit LxcError))
(defn running? [(c : &Container)] : Bool)
```

**`container/cgroup`** — real cgroups v2, direct filesystem interface (no liblxc dependency —
useful standalone for anything that just needs its *own* process resource-limited, like an
OpenClaw daemon, without a full container). Cgroups v2's real interface is a hierarchy of plain
files under `/sys/fs/cgroup/<name>/` — `cgroup.procs` (write a PID to join), `memory.max`,
`cpu.max`, `pids.max`, `memory.current` (read-only, for monitoring). This is real file I/O, so it
rides directly on the `io` package's `open`/`read`/`write` calls already designed above — not a
new I/O mechanism:

```clojure
(defn create-group  [(dest : Arena @ Region) (name : String @ :region/scratch)] : (Result CGroup LxcError) @ Region)
(defn set-memory-max [(!g : &mut CGroup) (bytes : I32)] : (Result Unit LxcError))   ; writes memory.max
(defn set-pids-max   [(!g : &mut CGroup) (max : I32)] : (Result Unit LxcError))     ; writes pids.max
(defn add-process    [(!g : &mut CGroup) (pid : I32)] : (Result Unit LxcError))     ; writes cgroup.procs
(defn current-memory [(g : &CGroup)] : (Result I32 LxcError))                       ; reads memory.current
```

Real, honest limitation, not glossed over: **both packages are currently blocked on the same
pre-existing gap already named elsewhere in this doc — VS0's C emitter has no working file-I/O
primitives yet** (the same caveat `csv.prn`'s own header carries: file I/O today only exists as
`#target` inline-C escape hatches, not real PARENA-native calls the region analyzer can reason
about). `container/cgroup` needs real file I/O by definition (writing `memory.max`, reading
`memory.current`); `container/lxc` needs a working FFI-call mechanism for non-`#target` scoped
calls into `liblxc`'s real C API surface (VS0's existing `#target` pattern *can* express this today
the same way `sdl2`/`pentest/*` already do — the harder ask isn't calling into `liblxc`, it's the
uid/gid/namespace privilege boundary itself, which is an OS-level concern, not a compiler one).
Nothing here needs a new compiler feature beyond what `io`/`#target` already cover once `io` itself
is real — this is a design-complete, implementation-blocked-on-`io` package, not a new gap.

Not designed here, flagged for later: raw namespace primitives (`clone`/`unshare` with
`CLONE_NEWPID`/`CLONE_NEWNET`/`CLONE_NEWUSER`/etc.) below LXC's own abstraction — LXC's own real C
API already wraps this, and nothing in the OpenClaw/Moltbook hardening ask needs going lower than
LXC's own container abstraction.

**`container/docker`** — founder, real-time: "docker APIS" → "parena underneath" → "into EMILY
os". A second, real, separate container backend alongside `container/lxc`, not a replacement —
LXC and Docker solve overlapping but distinct problems (LXC: lightweight OS-level isolation for
one long-lived daemon like an OpenClaw instance; Docker: portable, image-based deployment — the
real shape "Emily OS" (the planned Arch-based, PARENA-built, Raspberry Pi/k3s distro — real backlog
item, S189-56d) needs for shipping *workloads* onto a master+worker cluster, not just isolating
one process on this box). Real API surface: the Docker Engine API is a plain HTTP API over a Unix
socket (`/var/run/docker.sock`) — this rides directly on the `net/http` package already designed
above (a Unix-socket HTTP client is the one real gap `net/http`'s own design doesn't cover yet,
flagged here rather than silently assumed) rather than needing a new FFI binding the way
`container/lxc` does:

```clojure
(defn pull       [(image : String @ :region/scratch)] : (Result Unit DockerError))
(defn create     [(dest : Arena @ Region) (image : String @ :region/scratch) (name : String @ :region/scratch)] : (Result DockerContainer DockerError) @ Region)
(defn start      [(!c : &mut DockerContainer)] : (Result Unit DockerError))
(defn stop       [(!c : &mut DockerContainer)] : (Result Unit DockerError))
(defn remove     [(!c : &mut DockerContainer)] : (Result Unit DockerError))
(defn logs       [(dest : Arena @ Region) (c : &DockerContainer)] : (Result String DockerError) @ Region)
```

"PARENA underneath" / "the PARENA method": same discipline as every other package in this doc —
this is a real API design grounded in Docker's own actual Engine API shape, not a shell-out
wrapper around the `docker` CLI binary pretending to be a native binding. Same honest blocker as
`container/lxc`/`container/cgroup` above: needs `net/http`'s own Unix-socket gap closed first, on
top of the pre-existing file-I/O gap `io` itself still has. Design-complete, not a new compiler
gap — three real container-adjacent packages now queued behind the same one real prerequisite
(`io`/`net/http` landing for real), not three separate unstarted problems.

## VS0 compiler gaps blocking `mapbuilder/tools.prn` + `world.prn` — real, tested, itemized (2026-08-20)

Founder, real-time: "ship redgarden map editor" → "allowing building custom modes" →
"implemented into PARENAS as a plugin first redgarden feature" → "plan any missing stdlibs
first." REDGARDEN's map editor (and the custom-game-mode building it's meant to unlock, the
stated goal being closer to Warcraft 3's World Editor lineage than a fixed level format) is
scoped to be REDGARDEN's first real PARENA plugin feature, mod-surface-first per this whole
project's own standing architecture principle. `mapbuilder/tools.prn` and `world.prn` are
already real, complete `.prn` source (not aspirational notes) — this section is what actually
running `parena build` against them, today, found blocking full compilation, checked directly
rather than guessed at from reading the source alone. Each gap below is a real, itemized,
independent VS0 emitter feature, not a single monolithic "make it work":

1. **Multi-field `defenum` payload variants.** The first real blocker hit:
   `mapbuilder/tools.prn`'s own `CanvasCommand` has `(EraseCmd (obj : PlacedObject) (idx :
   I32))` — two payload fields. VS0's `defenum` (shipped this session) deliberately caps
   variants at one payload field, reusing Result/Option's own single `void *value` shape. A
   real fix needs a per-variant anonymous payload struct (reusing the `StructField`
   machinery `defstruct` already has) plus a real destination-arena argument on the
   constructor for the multi-field case, since the payload struct needs somewhere to live.
2. **Map-literal struct construction (`{:field val ...}`).** Every struct construction in
   `mapbuilder/tools.prn` uses this form (`{:tool tool :start-x x ...}` for `DragState`,
   `{:block-name "unset" :x x :y 0 :z y}` for `PlacedObject`), not the positional
   `(StructName val1 val2 ...)` form VS0's own `defstruct` currently emits construction
   support for. The target struct type has to be inferred from context (the enclosing
   `let` binding's or function's own declared type), not named explicitly in the literal
   itself — a real, separate type-inference question `defstruct`'s own positional-call
   design deliberately sidestepped.
3. **Namespaced variant construction (`EnumName/VariantName`).** `CanvasCommand/PlaceCmd`
   and `CanvasCommand/EraseCmd` qualify the variant with its own enum name at the
   construction call site; VS0's current `find_enum_variant()` looks up a variant by its
   bare name only, assuming global uniqueness across every registered enum in the file —
   real, honest, and already wrong the moment two enums share a variant name, which this
   exact file doesn't hit yet but a real qualified-lookup path should handle anyway.
4. **Real `Vec` collection operations** (`vec/new`, `vec/push!`, `vec/len`, `vec-pop!`).
   `vec`/`map` are marked resolved above in this same doc's own gap list, but that resolution
   is a design pass, not emitter support — VS0's actual emitter has no notion of `(Vec T)` as
   a real, constructible, indexable runtime type yet; every `(Vec ..)` return type seen so far
   this session only ever appeared nested inside a `Result`/`Option` that already stopped the
   emitter from needing to look inside it.
5. **Reference types (`&T` / `&mut T`).** `&Canvas`, `&mut DragState`, `&mut Terrain` appear
   throughout both files as parameter types — VS0 has no borrow/reference type at all yet
   (already flagged as a real, separate gap by `pentest/pcap.prn`'s own `&mut Capture`
   parameter earlier this session).
6. **Tuple types** (`(I32 I32)` as `pixel-to-cell`'s own return type, `(I32 I32 I32 I32)` as
   a rectangle parameter type elsewhere in this doc). No tuple representation exists in the
   emitter at all — would need its own real C struct-per-arity scheme, similar in spirit to
   `defstruct` but anonymous and arity-keyed rather than named.
7. **`set!` mutation syntax.** `(set! (get-field !drag :cur-x) x)` — VS0 has no assignment
   form to an existing binding or field at all yet (every real value so far in this compiler
   is bound once via `let`/a parameter and never reassigned in place).
8. **`F64` as a recognized primitive type.** Both `gfd.prn` (`spawn-panel`'s `x`/`y`/`z`
   parameters) and `world.prn`'s own `Terrain`/`set-height`/`get-height` need a real
   floating-point type beyond `NODE_NUMBER`'s own untyped `"double"` inference — the
   smallest, most mechanical item on this list (a straight `F64` → `"double"` addition
   alongside `I32`/`String` in `resolve_declared_type()` and the plain-parameter-type
   branch), genuinely no different in shape from work already shipped this session.

Real, honest note on sequencing: items are listed in roughly the order `parena build` actually
surfaces them against these two real files, not in order of implementation difficulty — #8
(`F64`) is the smallest, most mechanical of the eight and could reasonably be picked up
independently of the rest; #1-#3 are all real extensions of features already shipped this
session (`defenum`/`defstruct`); #4-#7 are each a genuinely new language feature, not an
extension of an existing one, and #5 (reference types) in particular has real implications for
the region analyzer (domain 2), not just the emitter (domain 3) — borrowing changes what "does
this escape its region" even means, a question this list doesn't attempt to answer.

## Explicitly not designed yet — real gaps, not silently filled

- ~~**Collections beyond `Vec`/`Map` literals**~~ — resolved above (`vec`/`map` packages), once
  `expr`/`awk` made the dependency real instead of speculative.
- **`net`** — nothing in the source spec, NORTHSTAR, or the `gfd` planning above touches raw
  networking (the METALVERSE panel binding above calls into GFD's existing signalapi client
  code, not a PARENA-native HTTP client) — still not designed, still not guessed at.
- **Cross-target divergence** — every signature above is written target-agnostic (`FileHandle`,
  not `int fd` or `java.io.RandomAccessFile`); NORTHSTAR's own "Multi-target compilation" table
  says C/JVM/TS/Wasm each get a different `Arena`-under-the-hood, but VS0 only targets C — how
  `io/open` maps to each target's real file-handle type is real, unstarted, target-specific work
  that only matters once a target beyond C exists.

## `math` / `mishri` — new packages, real TypeScript-target proving ground (2026-08-30)

Founder real-time: "using the MISHRI construct add apis for rewriting MISHRI in parena we want to
add all the building bloccks to the std lib as best we can and the MISHRI deps - check the
repository XCVBNM-OR for that manifest and then start working on the parena ts emitter using
MISHRI as proving ground we can start to replace the MISHRI js deps little by little using the
dependent stdlibs plannning pattern check the parena stdlib md file." Real manifest checked:
`XCVBNM-OR/MISHRI_CONSTRUCT.txt` (a downloaded copy of the real construct-bundle artifact
PAPERCRAFT/MISHRI's own CI already produces, see PAPERCRAFT's own `MODDING.md`/MISHRI's own
`.github/workflows/ci.yml`) — its own `package.json` section is the real dependency list this
section plans against.

**Real, honest reframing first, not glossed over**: `MISHRI_CONSTRUCT.txt`'s own real dependency
list is `mineflayer` + five mineflayer plugins (`mineflayer-auto-eat`/`-collectblock`/
`-pathfinder`/`-pvp`/`-tool`) + `minecraft-data`. None of these are real candidates for a
PARENA-native reimplementation — `mineflayer` alone is a full Minecraft network protocol
implementation (packet framing, chunk decoding, entity physics), and `minecraft-data` is a
versioned data blob (block/item/entity tables per Minecraft version), not logic. This is the
exact same real shape PAPERCRAFT's own `PARENA/stdlib/papercraft/*.prn` mods already settled:
PARENA replaces the DECISION logic layered on top of a host game library (SDL2 for PAPERCRAFT,
mineflayer for MISHRI), never the host library itself — matching `sdl2`'s own real Tier-0 "FFI
binding, not a language primitive, but built in because the founder called it that way" precedent
already set above. **The real, valuable "MISHRI deps to replace" are therefore MISHRI's own
`src/{humanness,movement,perception,social,behavior,skills}/` modules — pure decision/behavior
functions operating on host-provided game state, the identical shape `xp_award_mod.prn`/
`item_drop_mod.prn`/`phone_mod.prn` already proved for PAPERCRAFT — not the npm dependency list
itself.**

### Real, first proof: the new TypeScript emitter (`src/emit_ts.c`)

VS0's own emitter (`emit.c`, `emit_c()`) only ever targets C99 — every real stdlib package above
is `parena parse`-verified but not runnable outside a C host. MISHRI is a real TypeScript
codebase (S206-70's own real, full TS upgrade), so a real TypeScript target is the concrete,
honest way to make "replace the MISHRI js deps little by little" real rather than aspirational.

**Real, deliberately narrow v0 scope**, same "start narrow, grow via real found-and-fixed gaps"
discipline every package above documents for the C backend: a `defn` with zero or more plain
scalar (`I32`/`F64`/`Bool`/`String`) parameters — no `Arena`/region annotations at all (real,
deliberate: TypeScript is garbage-collected, region annotations are a genuine no-op for this
target, not an unsupported feature to fake) — and a body that is exactly ONE real expression:
number/symbol literals, the same arithmetic/comparison/logical binop set the C emitter recognizes
for this shape, `if` as a ternary, a call to another top-level `defn` in the same file, or a call
to `math/random` (the one real, recognized external primitive this v0 knows, lowered directly to
`Math.random()` — see `math/random.prn` below). No `let`, no blocks, no loops, no structs/enums,
matching exactly the real, already-proven, already-shipped shape every PAPERCRAFT mod uses.
Wired into the existing `parena build <file.prn> -o <output>` command by output extension (`.ts`
routes to `emit_ts`, anything else keeps the unchanged, default C path) — no new subcommand, zero
risk to any existing `.c`-targeting caller. Real, separate C file (`src/emit_ts.c`, its own
minimal string builder and name-mangler), not a refactor of the existing, hard-won,
`-Werror`-clean C emitter into a shared multi-target abstraction — that refactor is real,
separate, much bigger, much riskier work, not attempted here. `tests/test_emit_ts.c` (14
assertions, `bazel test //tests:test_emit_ts`) covers the real success shapes above plus two real,
honest failure cases (an `Arena`-typed parameter, a `let`-block body) — both correctly rejected,
not silently guessed at.

**Real proving-ground case, verified, not just written**: `stdlib/mishri/bezier_interp.prn` ports
MISHRI's own real `HumannessLayer.bezierInterp` (smooth, human-like head-turn interpolation) —
one real, nested arithmetic expression, no `let` needed (the original's four sequential `const`
bindings collapse into one expression tree). Compiled via `parena build ... -o
MISHRI/src/generated/bezier_interp.ts` (committed generated output, same convention every
PAPERCRAFT `*_mod.c` file already uses — not regenerated at MISHRI's own build time).
`HumannessLayer.ts`'s own hand-written `bezierInterp` method now just calls the generated
function. **Verified bit-for-bit identical**, not just "looks equivalent": both the original and
generated bodies run against the same mocked `Math.random()` value per trial, across six real
`(start, end, t)` cases × 20 trials each — zero mismatches. MISHRI's own existing
`bezierInterp()`-specific test assertions (already in `tests/humanness.test.ts`, unmodified) still
pass, along with all 84 of MISHRI's own test assertions total.

**Two real bugs found and fixed dogfooding this emitter against DEADWEIGHT's `card_rules.prn`
(2026-09-21, founder real-time: "DOGFOOD THE TS WASM SHIT")** — the first real, non-toy stress
test of this v0 target against something bigger than `bezier_interp.prn`'s single expression:

1. **`/` lowered to TypeScript's `/` unconditionally** — always real-number division, silently
   wrong for `I32`/`I32` division (C's and Java's own `/` both truncate toward zero; `card_rules.prn`'s
   packed-bitfield decode chain — `(/ id 16)`, `(/ x 3)`, `(/ x 6)` — depends on that truncation for
   every single card lookup). `bezier_interp.prn`'s own real, live `F64` division needed to stay
   untouched. Fixed with a real, minimal two-pass type inference (collect every `defn`'s declared
   return type first so forward calls resolve, then thread the current `defn`'s param types through
   the expression walk) — `I32`/`I32` division now lowers to `Math.trunc(a / b)` (not `Math.floor`,
   which disagrees with C/Java's toward-zero truncation on negative inputs); every other operand
   combination is untouched. Verified against all 2808 `fx-amount` parity vectors (the same file
   `tests/parity_vectors.txt` already verifies the C and Java targets against) — 0 mismatches.
2. **`tb_appendf`'s fixed 512-byte stack buffer silently truncated any single format call over 511
   characters** — the exact same bug already found and fixed in `emit_java.c`'s own `jb_appendf`
   (commit `8141f8f`), never ported to `emit_ts.c`. `card_rules.prn`'s deeply nested `fx-amount`
   ternary chains blow past 511 characters routinely; the truncated output silently spliced into
   the *next* emitted function, producing syntactically broken TypeScript that still "succeeded"
   (no error, no crash) — this repo's own `test_emit_ts.c` never exercised an expression anywhere
   near that size, so it never caught it. Fixed with the same measure-then-allocate `vsnprintf`
   pattern `jb_appendf` already uses.

Both fixes verified live: `tests/test_emit_ts.c` (21 assertions, all pass, no regressions) plus a
real Node.js execution of the regenerated `CardRules.ts` (type annotations stripped, run under
plain `node`, no `tsc`/`ts-node` available in this sandbox) against all 105 cards' `cardKind`/
`cardKeyword` (bit-for-bit match against the C build) and all 2808 `fx-amount` parity vectors
(0 mismatches). `DEADWEIGHT/web/`'s own browser client is the first real, live consumer of this
target beyond MISHRI — see that repo's own `CLAUDE.md`/`README.md`.

**A third real, load-bearing bug (same session, continued dogfooding, founder real-time: "use
parena to unify the windows and TS versions... dogfood it, eat more of the app")**: `true`/`false`
symbol literals were never recognized at all — they fell through to the generic param-lookup
fallback, which happened to still emit *syntactically* valid TypeScript (`camel_case("true") ==
"true"`, a coincidence: TypeScript's own `true` keyword matches) but wrongly reported the
expression's type as `"I32"` instead of `"boolean"`, a real latent bug that would have corrupted
a future `/` truncation decision the moment a bool literal ever reached one directly. Found
writing `DEADWEIGHT/stdlib/deadweight/fx_rules.prn`'s own `fx-is-crit` (its final `false` branch).
Fixed the same way the C emitter already recognizes these literals (`src/emit.c`'s own comment:
"found blocking firefly.prn's own real `(set! (get-field !t :failed) true)`"). `test_emit_ts.c`
now 34 assertions. `fx_rules.prn` itself is a second, larger real proof of this target: the exact
scenario/winner/critical/timeline decision logic `DEADWEIGHT/apps/gui/fx.c` (Windows, canonical)
now calls instead of hand-deriving, dual-compiled to C and TypeScript so the browser client makes
identical decisions — see `DEADWEIGHT/docs/ANIMATION_AND_AUDIO.md` for the full account.

### `math` — new package, depends on `core` only

```clojure
(defn random [] : F64)     ; real FFI-shaped gap, no pure-PARENA PRNG exists yet
(defn floor  [(x : F64)] : F64)
(defn sqrt   [(x : F64)] : F64)
(defn log    [(x : F64)] : F64)
(defn cos    [(x : F64)] : F64)
;; `pi` -- a real, recognized external CONSTANT (bare symbol `math/pi`, not a call), no defn to
;; export -- PARENA's own `core` has no named-constant declaration form yet.
```

The TypeScript emitter recognizes each of these exact, qualified names (`MATH_PRIM_TABLE`,
`src/emit_ts.c`) and lowers them directly to the matching real `Math.*` call/constant; no
C-emitter mapping registered for any of them yet, a real, separate follow-up. Grew from an
original single-function `random.prn` (renamed `math.prn` once `floor`/`sqrt`/`log`/`cos`/`pi`
were added for `mishri/humanness`'s own real `gaussian-noise`/`random-int` below — one file per
package, matching `string.prn`/`io.prn`'s own established convention, not one file per function).
**Real, designed-not-built follow-up** (not attempted this pass): a `vec3` sub-package
(`math/vec3` — `new`/`add`/`subtract`/`scale`/`distance-to`/`normalize`, mirroring the real `vec3`
npm package MISHRI's own `MovementManager.ts`/`SkillManager.ts` already depend on for 3D position
math) — the one genuinely reusable, non-MISHRI-specific numeric package a real "MISHRI deps"
audit surfaces, matching `array`/`linalg`'s own real "small, composable numeric package" shape
already established above, not attempted in this pass since neither `bezier_interp.prn` nor
`humanness.prn` needed it.

### Real, third proof: the new Java emitter (`src/emit_java.c`, 2026-08-30)

Founder real-time, immediately after the TypeScript emitter and the (correctly declined) "Java
applet" pivot: "break out the java emitter for PARENA" — directly continuing the C-first-then-
JVM/TypeScript/WebAssembly multi-target roadmap `CLAUDE.md` already committed to. Same real,
deliberately narrow v0 scope as `emit_ts.c` (see that section above for the full real rationale,
not repeated here): scalar `I32`/`F64`/`Bool`/`String` params only, no `Arena`/region annotations,
one-expression body, same binop/`math/*`-primitive tables (`java.lang.Math` has identical real
method names to JS's own `Math` — `Math.random`/`floor`/`sqrt`/`log`/`cos`/`PI` — a real,
convenient overlap this emitter leans on rather than re-deriving). Own independent string builder
and name-mangler, same "each target module stays independent" discipline `emit_ts.h` already
documents — not shared code with `emit.c` or `emit_ts.c`.

**Two real, Java-specific differences from the TypeScript target**, both load-bearing, not
cosmetic: (1) `=` lowers to Java's own `==` (not TypeScript's `===` — Java has no triple-equals
token at all), correct real value-equality for this v0's own narrow primitive-only type set; (2)
Java has no top-level free functions, so every top-level `defn` from one compile invocation is
wrapped in one real `public final class <ClassName> { ... }`, where `<ClassName>` is derived by
the caller (`main.c`'s own `java_class_name_from_path()`) from the real output file's own
basename — a genuine `javac` hard requirement (the public top-level class must match the
filename), not a style choice. Wired into the same `parena build <file.prn> -o <output>` extension
dispatch (`.java` routes here, `.ts`/anything-else unaffected). `tests/test_emit_java.c` (23
assertions, `bazel test //tests:test_emit_java`) mirrors `test_emit_ts.c`'s own coverage plus the
two real Java-specific shapes above.

**Real proof, verified with an actual `javac`, not just written**: the exact same, unmodified
`stdlib/mishri/bezier_interp.prn` and `stdlib/mishri/humanness.prn` sources already proven for the
C and TypeScript targets were compiled a third time, to `BezierInterp.java`/`Humanness.java`, and
actually compiled with a real JDK (`javac 25.0.4`) to `.class` files with zero errors — then run
against a small smoke-test `Main.java` confirming sane real output (`chance(1.0)` → `true`,
`chance(0.0)` → `false`, `gaussianNoise(x, sigma=0.0)` → exactly `x`, matching the real, expected
zero-noise-when-sigma-is-zero identity). Real, honest: unlike the TypeScript target, this Java
output isn't wired into any live consumer yet (MISHRI is a TypeScript codebase, not Java) — this
is a real, deliberate "one PARENA source, three real compiled targets" compiler-capability proof,
not a live integration, matching the founder's own repeated "verified, not just written" bar.

### `base4` — new package, real port of `examples/engine.py.txt`'s own symbolic algebra

Founder uploaded `examples/engine.py.txt` directly to this repo (a real, complete "CUSTOM BASE-4 /
BINARY ALGEBRA LAB" — a 4-symbol alphabet `0`/`1`/`-`/`+` mapped to 2-bit values `00`/`01`/`10`/
`11`, explored as a base-4 number system, a symbolic algebra, and a state machine), then: "add to
parena stdlibs."

```clojure
(defn symbol-zero  [] : I32 0)   ;; the four named symbol codes -- a symbol IS its own I32 value
(defn symbol-one   [] : I32 1)
(defn symbol-minus [] : I32 2)
(defn symbol-plus  [] : I32 3)

(defn base4-xor [(a : I32) (b : I32)] : I32)       ;; real bit-xor reuse, no reimplementation
(defn base4-and [(a : I32) (b : I32)] : I32)       ;; real bit-and reuse
(defn base4-or  [(a : I32) (b : I32)] : I32)       ;; real bit-or reuse
(defn base4-add [(a : I32) (b : I32)] : I32)       ;; (mod (+ a b) 4)
(defn base4-subtract [(a : I32) (b : I32)] : I32)  ;; (mod (+ (- a b) 4) 4) -- see below

(defn base4-iterate [(start : I32) (op : (Fn [I32 I32] I32)) (steps : I32)] : I32)
(defn base4-cycle-length [(start : I32) (op : (Fn [I32 I32] I32))] : I32)
```

**Real, narrow v0 scope, deliberate**: ports the algebra core the Python original's own closing
message names as the actually interesting question ("what happens when we define different
operations over these four states") — NOT the base-4-number/binary-stream generation, frequency
counting, or substring pattern search, which are real, separate, string/Vec-heavy exploratory
display code, not stdlib-primitive shaped. `base4-xor`/`base4-and`/`base4-or` are direct reuse of
PARENA's own existing `bit-xor`/`bit-and`/`bit-or` primitives — no reimplementation needed, since
each symbol already IS its own real 2-bit `I32` value.

**Real, deliberate correctness fix over a naive transliteration**: `base4-subtract` uses
`(mod (+ (- a b) 4) 4)`, not the bare `(mod (- a b) 4)` a literal reading of the Python original's
own `(av - bv) % 4` might suggest — Python's `%` always returns a non-negative result for a
positive modulus, but PARENA's `mod` compiles to C's own `%`, which returns a result with the same
sign as the dividend. Adding 4 before the final mod guarantees a real, correct 0-3 result matching
the Python original's own real observable behavior, not just its literal source text — verified in
`tests/test_base4.c`, not just asserted in a comment.

`base4-iterate`/`base4-cycle-length` use VS0's real typed `Fn`-callback-parameter support
(`(Fn [I32 I32] I32)`) to take `base4-xor`/`base4-and`/etc. as real first-class arguments, matching
the Python original's own `operation` parameter design directly. `base4-cycle-length` surfaces a
real, provable property the Python original only ever discovers empirically (running 20 fixed
steps and scanning for the first repeat): since the state space is exactly `{0,1,2,3}`, every real
orbit under one of these operations must cycle within 4 steps (pigeonhole) — verified, not just
claimed: `AND`/`OR` give cycle length 1 for every start (both idempotent, `a&a=a`/`a|a=a`), `XOR`
gives 1 or 2, `ADD` gives 1, 2, or 4, all hand-traced and asserted in `tests/test_base4.c` (24
assertions, `make test-base4`, `-Werror` clean).

### `base4/vector` — new package, LO's real Phase 1 stdlib target

Founder real-time, 2026-08-30: "continue working on lo adding to the stdlib libs necessary to
make the language actually function... theoretically ffi into parena is acceptable if it
satisfies the design." `LO/NORTHSTAR.md`'s own phased plan names LO/`qi` as emitting real `.prn`
text that calls INTO existing PARENA stdlib rather than LO's compiler hand-generating base4 bit
logic inline — this package is that real target for `LO/GRAMMAR.md`'s §5.1 `Arith` operators and
§5.3 `EQ`/`DOT` applied to vectors (base4/algebra.prn only ever covered bare scalars).

```clojure
(defn dimlen [(v : &(Vec I32))] : I32)                                            ;; alias over vec/len
(defn vec-eq [(a : &(Vec I32)) (b : &(Vec I32))] : Bool)
(defn vec-xor [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option (Vec I32)) @ Region)
(defn vec-and [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option (Vec I32)) @ Region)
(defn vec-or  [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option (Vec I32)) @ Region)
(defn vec-add [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option (Vec I32)) @ Region)
(defn vec-subtract [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option (Vec I32)) @ Region)
(defn dot [(a : &(Vec I32)) (b : &(Vec I32)) (dest : Arena @ Region)] : (Option I32) @ Region)
```

**Real, deliberate scope boundary**: covers elementwise vector ops, equality, and dot product only
— GRAMMAR.md §5.2's `STACK`/`MATMUL` (matrix construction/multiplication) and §5.4's PCRE-lite
pattern matcher are real, separately-sized follow-ups (`LO/BACKLOG` S208-03/S208-04), not attempted
here, same "start narrow" discipline as every other package in this file.

**Real design decision the source material never made**: `dot` needs a real multiply-then-
accumulate definition and `LoLanguageSpec.pdf` only ever names the operator (🎯), never defines
real multiplication over the 4-symbol state space. This package's own choice: base4-AND as
elementwise "multiply" (the one op of the five that behaves like a real product on the 2-bit
encoding), folded with base4-ADD (mod-4 accumulate) as the "sum" — flagged as this file's own
call, not the source's, in `vector.prn`'s own header comment.

**Real, genuine compiler gap found while building this, same class linalg.prn's own header
already documents (not a new bug, a new confirmed instance)**: `dot`'s loop accumulator seeded
from the integer literal `0` gets C-typed `double` by VS0's emitter, so its `Some acc` boxing goes
through `double_box`, not an I32 box — the real generated C silently violates `dot`'s own declared
`(Option I32)` return type. Confirmed directly in `tests/test_base4_vector.c`: a hand-traced dot
product of `2` reads back as `0` via the only correct-per-signature `int*` cast, and only recovers
`2.0` via the wrong `double*` cast. **Not fixed here** — same real, cross-cutting loop-variable/
number-literal type-inference change linalg.prn's own header already named as out of scope for a
single-file pass. `vec-xor`/`vec-and`/`vec-or`/`vec-add`/`vec-subtract`/`vec-eq`/`dimlen` do NOT
hit this (none box a loop-seeded scalar through `Some`/`Ok` directly) and are real, verified
end-to-end: 24 assertions, `make test-base4-vector`, `-Werror` clean.

### `base4/matrix` — new package, S208-06, LO's real STACK/MATMUL stdlib target

`LO/GRAMMAR.md`'s §5.2 `STACK`/`MATMUL`/matrix-`DIMLEN` over LO's real 2-row matrix examples.

```clojure
(defstruct Base4Matrix (data : (Vec I32) @ Region) (rows : I32) (cols : I32))  ;; flat, row-major

(defn rows [(m : &Base4Matrix)] : I32)
(defn cols [(m : &Base4Matrix)] : I32)
(defn dims-eq [(a : &Base4Matrix) (b : &Base4Matrix)] : Bool)   ;; a.cols == b.rows
(defn stack2 [(row0 : &(Vec I32)) (row1 : &(Vec I32)) (dest : Arena @ Region)] : (Option Base4Matrix) @ Region)
(defn matrix-eq [(a : &Base4Matrix) (b : &Base4Matrix)] : Bool)
(defn matmul [(a : &Base4Matrix) (b : &Base4Matrix) (dest : Arena @ Region)] : Base4Matrix @ Region)
```

**Real shape decision**: flat, row-major `(Vec I32)` + `rows`/`cols`, matching `array.prn`'s own
already-proven `NDArray` convention — not a `Vec`-of-`Vec` (real, separate, unproven generic
capability, sidestepped rather than assumed to work).

**Real, deliberate scope boundary**: `stack2` builds exactly a 2-row matrix — every real matrix
example in `LoLanguageSpec.pdf` is 2 rows. Real N-row stacking needs variadic `defn` params or the
`Vec`-of-`Vec` question above; a real, separate follow-up, not built here.

**Two real, genuine compiler gaps found and handled while building this, both flagged in
`matrix.prn`'s own doc comments, neither silently patched over**:
1. Two sibling top-level `loop` forms in the same function reusing the same binding name (`i`)
   emit as colliding C `double i = 0;` declarations at the same brace level — `gcc` correctly
   rejects it as a redefinition. Worked around with distinct names (`i0`/`i1`); a real, live
   VS0 loop-emission boundary (each `loop` needs its own C block scope or truly fresh temp names),
   not a logic error in this file.
2. `matmul`'s own per-cell accumulator hits the exact same class of bug `base4/vector.prn`'s own
   `dot` already confirmed: seeded from an integer literal, C-typed `double`, boxed via
   `vec_box_f64` into a `Vec` declared `(Vec I32)`. Confirmed directly in
   `tests/test_base4_matrix.c` (hand-traced product `[[2,3],[0,1]]`, each cell reads back wrong
   via the only correct-per-signature `int*` cast, correct only via the wrong `double*` cast).
   **Not fixed here** — same cross-cutting fix `linalg.prn`/`base4/vector.prn` already scoped out
   of a single-file pass. `stack2`/`matrix-eq`/`dims-eq`/`rows`/`cols` don't hit this and are real,
   verified: `make test-base4-matrix`, `-Werror` clean.

### `base4/pattern` — new package, S208-07, LO's real PCRE-lite pattern matcher

`LO/GRAMMAR.md`'s §5.4 wildcard/quantifier/anchor pattern matching over base4 vectors.

```clojure
(defenum Quant (One) (ZeroOrMore) (OneOrMore) (Optional))
(defstruct PatternElem (is-wild : Bool) (state : I32) (quant : Quant))

(defn elem-lit  [(state : I32) (quant : Quant)] : PatternElem)
(defn elem-wild [(quant : Quant)] : PatternElem)
(defn is-match [(elems : &(Vec PatternElem)) (anchored-start : Bool) (anchored-end : Bool)
                (target : &(Vec I32)) (dest : Arena @ Region)] : Bool @ Region)
```

Real backtracking-matcher architecture DIRECTLY reused from `regex/pcre.prn`'s own already-proven
design (candidate end-positions as a real `(Vec I32)`, most-preferred/longest first, explicit
loop/recur, no closures), adapted to base4 states instead of characters.

**Real, deliberate scope boundary**: covers exactly `LoLanguageSpec.pdf`'s own one fully-worked
pattern example (start/end anchors, literal, wildcard, and all four quantifiers). `ALT` and
`GROUP` are real, separately-sized follow-ups (`S208-09`) — `ALT` needs multi-branch backtracking
across whole sub-patterns, `GROUP` needs a real capture-boundary concept this file's flat
element-sequence design doesn't have.

**Real, deliberate design choice**: no `Atom` defenum (`Lit I32 | Wild`) — plain `PatternElem`
fields instead. Found live that VS0's emitter doesn't yet correctly type-infer an I32 bound via
`match`-destructuring a boxed defenum-variant payload (emitted as `void *`, pointer-compared
against an int — confirmed `-Werror`-failing). Same for `match-seq`'s own return: a raw `I32`
sentinel (`-1` for no match) instead of `(Option I32)`, for the identical reason. Both are new,
confirmed instances of the same class of gap `base4/vector.prn`/`base4/matrix.prn` already
documented, not new kinds of bugs.

**Real, second, separate gap found and fixed while building this**: building test vectors from
*within* `.prn` source (not an external C harness) via plain `(vec/push! &mut v 1)` on a declared
`(Vec I32)` silently boxes the literal via `vec_box_f64`, not `vec_box_i32` — every numeric
literal in VS0 is unconditionally typed `double`, and this is the first file in this stdlib to
build `Vec I32` test data from PARENA source itself rather than an external C driver. Fixed with
a new `push-i32!` — same real `#target`/`vec-i32-at` fix shape (a function whose own declared
signature, not the numeric-literal codegen path, is what VS0 resolves types from).

**Real, live bug found and fixed via this file's own `self-test`, not just asserted correct**: the
initial `OneOrMore` implementation had a genuine off-by-one (the mandatory first match's own
position offset was dropped when computing later candidate end-positions) — caught because
`self-test`'s own hand-traced expected result didn't match, not glossed over.

**Real "write the main in pure PARENA" milestone** (founder real-time, since `parena-c` has no
real `(defn main ...)` → C `int main` emission convention yet — confirmed directly against
`src/emit.c`, per `selfhost/main.prn`'s own already-documented header comment, so a genuinely
standalone PARENA executable isn't possible today): `self-test` is the real test ORCHESTRATION,
written entirely in `.prn` source — `tests/test_base4_pattern.c` is reduced to the thinnest
possible external shim, calling `self-test` once and checking the one returned `Bool`. `make
test-base4-pattern` green, `-Werror` clean.

**S208-09 follow-up, `ALT`/`GROUP` added**: `elem-group` — a real, zero-width GROUP (🗜) boundary
marker (matches without consuming a target state, checked before quantifier dispatch in both
`match-one` and `match-elem` since a group needs different arithmetic than a normal `One`
element). Real, honest scope: no capture-VALUE extraction yet — nothing downstream needs a
captured substring, so this only guarantees a group boundary doesn't break matching around it.
`is-match-alt` — real, but deliberately narrower than GRAMMAR.md's own flat single-Vec-with-
embedded-ALT-token shape: binary alternation over two SEPARATE pattern `Vec`s (try `elems-a`, then
`elems-b`), matching `regex/pcre.prn`'s own `match-alt` leftmost-first order. N-way (3+)
alternation and a true flat-embedded-ALT-token form are named, real follow-ups, not built here.

### `papercraft/note-version-mod` — new package, iCloud-style version-management decisions

Founder real-time: "add parena primitives for managing versions of notes have it plug into
papercraft - like the backend of icloud however it would manage different versions of a
document." Real, narrow v0 filling the gap `notes_mod.prn`'s own header comment already named
("a note's own real, variable-length, user-authored TEXT has no real storage/persistence story
in VS0 yet") — this does NOT store note text or version blobs (a real, separate host/persistence
concern, still open); it owns the real decisions an iCloud-style versioning backend needs.

```clojure
(defn max-versions-per-note [] : I32 50)
(defn coalesce-window-seconds [] : I32 30)
(defn on-papercraft-should-coalesce-edit [(seconds-since-last-edit : I32)] : Bool)
(defn on-papercraft-version-to-evict [(current-version-count : I32)] : I32)   ;; -1 = no eviction needed
(defn on-papercraft-has-version-conflict [(edit-based-on-version : I32) (current-version : I32)] : Bool)
```

Real, iCloud-observed-behavior default: edits within 30s of the current version coalesce (fold
in place) rather than forking a new version — matches iCloud's own real "typing doesn't create a
version per keystroke" behavior. Eviction is oldest-first once the bounded 50-version cap is hit
(matching `note-slot-count`'s own bounded-not-unbounded convention). Conflict detection is the
same real optimistic-concurrency check every versioned-document backend uses (iCloud, Google
Docs, git's fast-forward check): an edit conflicts exactly when its base version is no longer
current, not merely because two edits happened close in time (that's the non-conflicting
coalescing case above). 8 real, hand-traced assertions, `make test-papercraft-note-version`
green, `-Werror` clean.

### `datetime` — new package, Go-style reference-time layout formatting

Founder real-time: "add stdlibs for date time use the same magic string as golang."

```clojure
(defn is-leap-year? [(year : I32)] : Bool)
(defn days-in-month [(year : I32) (month : I32)] : I32)      ;; month 1-12
(defn day-of-year [(year : I32) (month : I32) (day : I32)] : I32)
(defstruct DateParts (year month day hour minute second : I32))
(defn unix-parts [(epoch-seconds : I32)] : DateParts)
(defn format-go-layout [(epoch-seconds : I32) (layout : String @ Region) (dest : Arena @ Region)] : String @ Region)
```

Real, honest, narrower than Go's own `time` package: only `2006`/`01`/`02`/`15`/`04`/`05` are
supported (enough for ISO-8601-shaped timestamps) — `06`/`03`/single-digit forms/`PM`/`pm`,
month/weekday names, timezone offsets, and fractional seconds are real, separate follow-ups.

**Real, genuine compiler gap found and worked around**: `src/emit.c` has several fixed `char
buf[1024]` buffers involved in emitting `#target`/`inline-c` bodies — a first-draft, all-in-one
inline-c version of `format-go-layout` (~1.3KB) silently truncated mid-token at offset ~1033, no
error. Worked around architecturally, not just patched: `unix-parts`'s calendar breakdown stays a
short `#target` (via `gmtime` + a compound-literal pointer, since `alloc` only supports `String`
and a GNU statement-expression `({...})` is rejected under this project's own `-pedantic` build),
and the actual layout-substitution scan is written in pure PARENA control flow instead of one
giant C block.

**Real dual-target result, checked directly**: `is-leap-year?`/`days-in-month` now reach `burrow`
too — but only after fixing two real, genuine `BURROW` gaps found live (not pre-existing known
issues): bare `true`/`false` literals had no handling in `emit_go.go` at all, and a trailing `?`/
`!` in a defn name produced an illegal Go identifier (fixed by mirroring `src/emit.c`'s own
`?`/`!` -> `_` mangling). Both fixed with real regression tests, verified end-to-end (built and
ran the real generated Go). `day-of-year` does NOT reach burrow (uses `loop`, a real, separate,
already-known boundary). `format-go-layout` is C-only regardless — no String-building in burrow
yet, same boundary `k8s.prn` already hit. `make test-datetime` green, `-Werror` clean.

### `http/router` — new package, LO FRAMEWORK_NORTHSTAR.md's Phase B proof point

Founder real-time: "ok well write the deps in parena" — build the "batteries included" LO
framework's real dependencies in PARENA now, ahead of LO's own Phase 2 (`qi`) landing.

```clojure
(defn route-matches? [(pattern : String @ Region) (path : String @ Region) (dest : Arena @ Region)] : Bool @ Region)
(defn extract-param [(pattern : String @ Region) (path : String @ Region) (param-name : String @ Region) (dest : Arena @ Region)] : String @ Region)
```

Real, minimal Sinatra/Express-style router: literal `/` segments plus a single `:name` capture
convention. Deliberately does NOT reuse `base4/pattern.prn`'s own backtracking matcher — that
operates on base4 state vectors, not characters, and `FRAMEWORK_NORTHSTAR.md` named the byte-to-
base4 encoding question as real and undecided; this file answers it by not waiting on it.

**Real, genuine, previously-latent bug found and fixed while building this, confirmed via a real
segfault**: `vec-string-at`'s cast (`*(char **)vec_get(v, idx)`, a double dereference) is wrong —
a `String` element is already a `char *`; `string/split` pushes it directly with no extra boxing
step (unlike `vec_box_i32`/`vec_box_f64` for scalars, which genuinely need a fresh heap slot).
The correct read-back is a single cast. The exact same bug existed in `regex/pcre.prn`'s own copy
of `vec-string-at` — never caught there because its only caller (`join-strings`) has no real
caller anywhere in this stdlib. Both fixed. `make test-http-router` green, `-Werror` clean.

### `editor/document` — new package, real document management (founder: "asap")

Ties two already-real, already-verified pieces together: `editor/buffer.prn`'s own text/cursor
Buffer, and `papercraft/note_version_mod.prn`'s own coalesce/version decision logic (S215-02).

```clojure
(defstruct Document (buf : Buffer) (current-version : I32) (last-edit-epoch : I32))
(defn new-document [(now-epoch : I32) (dest : Arena @ Region)] : Document @ Region)
(defn apply-edit [(doc : Document) (new-text : String @ Region) (now-epoch : I32) (dest : Arena @ Region)] : Document @ Region)
(defn document-text [(doc : &Document)] : String @ Region)
(defn document-version [(doc : &Document)] : I32)
(defn document-cursor [(doc : &Document)] : I32)
```

Real behavior, verified: edits within `note_version_mod.prn`'s own 30s coalesce window overwrite
the current version in place; a gap past that window forks a real new version (`current-version`
increments). Real, honest scope: single-document only (a multi-document registry is a real,
separate follow-up); version HISTORY bytes aren't stored here — `note_version_mod.prn`'s own
scope is decision logic only, a real host still persists each version elsewhere (per
`JEWEL/docs/NORTHSTAR_SARENA_NOTEBOOK.md`'s own word-processor pivot section, IDUNA). `make
test-editor-document` green, `-Werror` clean.

### `editor/registry` — new package, S217-03 multi-document registry

Real open/switch/list on top of `editor/document.prn`.

```clojure
(defstruct Registry (docs : (Vec Document) @ Region) (current-index : I32))
(defn new-registry [(dest : Arena @ Region)] : Registry @ Region)
(defn open-document [(reg : Registry) (now-epoch : I32) (dest : Arena @ Region)] : Registry @ Region)
(defn switch-document [(reg : Registry) (index : I32)] : Registry @ Region)
(defn current-document [(reg : &Registry)] : Document)
(defn document-count [(reg : &Registry)] : I32)
```

Real, functional-update shape (matches `document.prn`'s own `apply-edit`): each operation returns
a NEW `Registry` rather than mutating in place. `switch-document` leaves the registry unchanged
on an out-of-range index — verified. Same real `vec-T-at` `#target` escape hatch this stdlib's
elem-type-hint gap already needs elsewhere, this time for a struct (`Document`) element. Closing
a document, renaming, and real persistence are named, separate follow-ups. `make
test-editor-registry` green, `-Werror` clean.

### `mishri` — new package tree, real dependency order (design only past `bezier-interp`)

Topological by `import`, same rule as the main re-sort above. Real status column, honest about
what's actually built vs. designed:

1. **`mishri/bezier-interp`** — depends on `math` only. **Real, built, TS-emitter-verified** (see
   above).
2. **`mishri/humanness`** — depends on `math`, `mishri/bezier-interp`. **Real, partially built**
   (2026-08-30, founder real-time: "continue rewriting MISHRI using parena using parena mods"):
   `chance`/`random-int`/`gaussian-noise` (MISHRI's own real `chance`/`randInt`/`addNoise`) are
   real, TS-emitter-compiled, and live in MISHRI's own production TypeScript source — the same
   real verification bar `bezier-interp` set (bit-for-bit identical against the original across
   many cases, `Math.random()` mocked deterministically, MISHRI's own full test suite still
   green). Grew `math`'s own real primitive table (`floor`/`sqrt`/`log`/`cos`/`pi`) to support
   `gaussian-noise`'s own real Box-Muller body — its original `u1`/`u2` `const` bindings each
   appear in exactly one place in the rest of the body, so they collapse into two inline
   `(math/random)` calls with zero `let` needed, same real technique `bezier-interp`'s own
   collapsed `offset`/`mid`/`u` bindings already used. **Still real, design-only, and still
   genuinely blocked**: `delay`/`throttleAPM` (`Promise`/`setTimeout`-based async control flow —
   PARENA/VS0 has no async primitive of any kind yet, closer to `thread`/`otp/gen-server`'s own
   real FFI-to-OS-primitives shape above than to anything built so far) and `maybeTypo` (a real
   `Map`-shaped QWERTY-adjacency lookup — this v0 emitter has no struct/map/String-indexing
   support at all yet). Neither blocker is closer to resolved than before this pass — the real
   progress here is everything that DIDN'T need them.
3. **`mishri/movement`** — depends on `math/vec3` (design only, see above), `mishri/humanness`.
   Design only: `MovementManager.ts`'s own real pathfinding-offset/manual-walk decision logic.
   Real blocker: genuinely needs `mishri/humanness`'s own `delay`/async support first.
4. **`mishri/behavior`** — depends on `mishri/humanness`. Design only:
   `BehaviorOrchestrator.ts`'s own real utility-AI scoring (`_scoreWander`/`_scoreMine`/etc.) —
   the single most PARENA-native-shaped piece of MISHRI's entire codebase (pure scalar scoring
   functions over host-provided game state, the *exact* shape this whole emitter was built for)
   once the async blocker above is resolved.
5. **`mishri/skills`**, **`mishri/social`**, **`mishri/perception`** — depend on
   `mishri/humanness`, real host game-state types (`Bot`/`Entity`/`Block` — TypeScript-side types
   this v0 emitter has no concept of representing or accepting as parameters at all yet, a real,
   separate, further-out gap past the scalar-only boundary this pass drew). Design only, real,
   honestly the furthest-out tier — none of these are close to buildable against this v0 emitter's
   own current, real, narrow scope.

**Real, current status, not overclaimed**: four real functions (`bezier-interp`, `chance`,
`random-int`, `gaussian-noise`) are built, TS-emitter-compiled, and live in MISHRI's own
production TypeScript source. Everything else in this section is real, dependency-ordered
design — the honest next real increments, not built yet, same "real status" discipline the main
package list's own status notes already use throughout
this document.

## Related

- `NORTHSTAR.md` — "Standard library" section names this same gap; this doc is that gap's actual
  design pass. "Core idioms" section is the source of all five grounded function calls above.

### `mag/gematria` — new package, PARENA playground port of the "mag book"

Founder real-time: "can we turn the mag book into parena playground?" Real port of
`QUEENSALLYONLINEBOOKOFMAGIFICATIONANDUNICOR`'s squish/gematria pipeline, re-derived from the
already-verified Go reference (`gpt2-alpine-c/pkg/towerprint`, itself pinned against the original
Python/notebook output — SECTION 147/S147-01), not re-derived from Python blind.

```clojure
(defn squish [(s : String @ Region) (dest : Arena @ Region)] : String @ Region)
(defn az-digit [(code : I32) (grp-len : I32)] : I32)
(defn za-digit [(code : I32) (grp-len : I32)] : I32)
(defn fingerprint-az [(s : String @ Region) (grp-len : I32)] : I32)
(defn fingerprint-za [(s : String @ Region) (grp-len : I32)] : I32)
```

Real, honest, narrower than the Go port: `fingerprint-az`/`-za` accumulate into a plain `I32`,
not Go's `math/big.Int` — overflows for long words, correct and verified for short-to-medium
ones. `squish` is a deliberate `#target` implementation (fixed-size output buffer, single write
index) rather than built via `Vec`, since squish only ever shrinks a string. Real, found-live
compiler gap, same class already documented across `base4/*.prn`: a plain
`(let [n (string/length s)] ...)` binds `n` as `void *`, not `I32` — worked around by calling
`(string/length s)` inline at each use. `self-test` pinned against `towerprint_test.go`'s own
real "SALLY" vector (AZ dec `20330`, ZA dec `71661`) — verified exact match. `make
test-mag-gematria` green, `-Werror` clean. Tower/row-chunking (the visual "magic tower") not
ported — a real, separate follow-up.

### Color emoji in the editor (`editor/render.prn`) — real investigation, real prerequisite named (2026-09-03)

Founder, kanban cruise queue: "emojis need to work in pitviper and parena editor what do we need
to build a custom emoji font or use image files or something?" Real, checked answer for this
half of the ask (PITVIPER's own half is separately real, shipped, and test-verified — see
`PITVIPER/internal/font/emoji.go`'s own updated header comment): **no custom font or image files
needed here either.** `sdl2.prn`'s own `open-font` is already fully generic (any real TTF/OTF
path, any point size) — loading Noto Color Emoji (`/usr/share/fonts/truetype/noto/
NotoColorEmoji.ttf`, confirmed installed) as a second real `Font` handle needs zero new FFI
surface, the same real capability PITVIPER's own Go code already proved works (SDL2_ttf 2.20+
renders a color-glyph font's embedded color data directly).

**Real, honest, separate prerequisite found, not glossed over**: `editor/render.prn`'s own
`render-tokens` renders one whole highlighted token span at a time via a single `render-text`
call against one `Font`. Mixing in a second, emoji-specific font requires detecting which
*characters within a span* are emoji-range codepoints and splitting the span into sub-runs
rendered through the right font each — but `stdlib/string.prn`'s own `char-at` is explicitly,
by design, byte-indexed (its own doc comment: "returns a character as its raw byte value (I32)"),
not UTF-8-codepoint-aware. A real emoji character is multi-byte UTF-8; there is no real function
anywhere in this stdlib today that decodes a UTF-8 byte sequence into its actual Unicode
codepoint, confirmed by grep — `string.prn` has no `codepoint`/`utf8`/`rune`-named function at
all. This is a real, separate, more fundamental gap than the font-loading side, and needs its own
scoping pass (a real UTF-8 decoder, likely a new `string/utf8-decode-at` or similar, following
the same real "port it faithfully, verify against known test vectors" discipline every prior
stdlib addition here already uses) before `editor/render.prn` can honestly support mixed
emoji/text spans. Not attempted this pass — named here so the real, concrete unblock (reuse
PITVIPER's exact proven font-loading design, once codepoint iteration exists) isn't lost.

## bstree — a real, working ordered index (2026-09-03)

Real answer to the kanban priority-queue card "9933: INDEXING primitives built into PARENA to
power IDUNA OG unified search - btries etc". `stdlib/bstree.prn` is a real, compiling, live-
tested (`make test-bstree`) String-keyed, I32-valued binary search tree — insert (real
insert-or-update, not insert-only), get (`Option I32`), `contains?`.

Two real, decisive design constraints checked directly before writing this file, not assumed:
(1) VS0's emitter has no generic type parameters — `vec.prn`'s own `(Vec T)` and `map.prn`'s own
`(Map K V)` both fail to compile today ("unsupported return type symbol"), confirmed live — so
`bstree.prn` commits to concrete `String`/`I32` types, the same real workaround `json.prn`'s own
`JObject` already established for the identical reason. (2) Nodes live in one flat
`(Vec BSTNode)` with `left`/`right` as integer INDICES, not raw pointers — matching `map.prn`'s
own "flat, array-backed, no pointer-chasing" design, and sidestepping any open question about
whether VS0 supports self-referential struct types at all (never needed to find out).

Real, honest scope: this is a plain, unbalanced BST — real O(log n) average case, real O(n)
worst case on already-sorted insertion order, no rotation/rebalancing. A genuine multi-way,
disk-oriented B-tree (the literal "btries" the card names) is real, larger, separate follow-up
work, not built here. Wiring this into IDUNA's own unified-log search
(`internal/http/handlers/logs.go`, a real, current linear `Scan`) is ALSO separate, unattempted
work — IDUNA is a Go host, so that integration needs `BURROW`'s native Go emission target, the
same real reason already established for IDUNA_PRO's own extensibility plan.

## idunapro/cli-mod — a real, working v0 proof-of-concept CLI decision layer (2026-09-03)

Real first slice of kanban cruise-queue card "9988: emily for business CLI written in GO with
BURROW," picked up specifically because this session's own newly-shipped `match`/`Result` support
in BURROW's Go emission target (see `BURROW/CHANGELOG.md`'s 2026-09-03 (3) entry) made a real,
small, end-to-end proof worth building rather than continuing to plan in the abstract.

`stdlib/idunapro/cli_mod.prn` — `interpret-health-response` takes a real HTTP status code and a
real body-ok flag (the calling Go host does the actual HTTP GET and JSON parse — VS0's Go target
has no real JSON/String story yet, so that correctly stays host-owned) and returns
`(Result String String)`: `Ok` for a real 200-and-ok response, `Err` with a distinct message for
a bad status code vs. a 200-with-not-ok body. `exit-code-for-health` wraps it with a real
`match`, consuming the `Result` (not just constructing one) to decide the CLI's own real exit
code — proving both directions of this session's match/Result port in one real file.

Compiled via `burrow build ... -o *.go` into `IDUNA_PRO/internal/burrowgen/idunapro_cli_gen.go`
(same package-naming convention DUNG's own `internal/burrowgen` already established), called
directly from a new, real Go host binary `IDUNA_PRO/cmd/idunapro/main.go` (`idunapro health
<base-url>`) — no cgo/FFI boundary, a real Go import, matching DUNG's own precedent. Live-verified
end to end against IDUNA's real, currently-running `:8080` instance (`idunapro health
http://localhost:8080` → "IDUNA_PRO instance is healthy", exit 0) and against a real unreachable
host (connection-refused message, exit 1) — both the success and failure paths of the compiled
PARENA decision logic driving a real process exit code.

Real, honest scope: one subcommand, not a CLI framework. `defenum`/`loop`/`Vec`/struct
construction all remain unstarted in BURROW's Go target — a fuller CLI (auth, kanban, apples,
subscriptions) needs `loop` for iteration at minimum before more real subcommands are worth
adding. This is the narrowest real slice proving the whole pipeline (PARENA decision logic →
BURROW Go emission → real Go host → real network call → real exit code) actually works, not a
claim that "the CLI" itself is finished.

Two real, found VS0 emitter quirks worked around, not fixed, and named in the file's own header
comment: a `let` nested inside a non-first `cond` clause body reports a real, honest "can't be
used directly in expression position" error even though the same `let`-in-an-if-branch shape
compiles fine elsewhere; and `(get-field (vec/get &v i) :field)` needs the `vec/get` result
bound via `let` first, or the emitted C dereferences an uncast `void *`.

## v16/lexer — a real, minimal JS tokenizer, Phase 2a (2026-09-03)

Real first slice past `PARENA/docs/V16_NORTHSTAR.md`'s own scoping-only pass, for kanban
priority-queue card "34134124: parena v16 iteratejs engine." `stdlib/v16/lexer.prn` — a real,
working, tested JS tokenizer: `lex` walks a source string once, left to right, producing a
`(Vec JsToken)` (`JsToken { kind : I32, text : String }`), always ending with a real `TokEof`
sentinel so a downstream parser never has to separately track `vec/len`.

Real, decisive Phase 1 answer, checked live before writing a single token type: VS0 still has no
generic type parameters (re-confirmed this same session — a bare `(Vec T)`/`(Map K V)` signature
still fails to compile), but `(Vec Tok)` with a CONCRETE, non-generic struct element type compiles
fine (confirmed live) — `JsToken` is one concrete struct, not an attempt at a generic container,
the narrowest form of `V16_NORTHSTAR.md`'s own "(a) commit to a single universal boxed-value
representation" path.

Real, honest v0 scope, named explicitly in the file's own header comment, not silently handled
wrong: integer number literals only (no floats/exponents); double-quoted strings with NO
escape-sequence decoding (a `\"` inside a string ends the token early); identifiers (letters/
digits/underscore, not starting with a digit) with no real keyword table yet (`var`/`function`/
etc. all come back as plain `TokIdent`); a small, fixed single-character punctuation set
(`( ) { } ; , + - * / = < >`) — no multi-character operators, comments, regex literals, or
template strings; an unrecognized byte is silently skipped, not a crash, since there's no real
error-reporting story yet.

**Real, live bug found and fixed during this pass — a genuine compiler-behavior trap, not an
emitter bug**: an early `parena build stdlib/v16/lexer.prn -o ...` (the `.prn` file compiled
ALONE, without `stdlib/string.prn` also passed to the same invocation) produced C that gcc
accepted only with real, serious warnings — `void *n = length(src);` and `double i = 0;` instead
of `int`/`int32_t`. Root cause, confirmed via a minimal 2-line repro: VS0's multi-file build has
no separate module-linking step at all (`main.go`'s own `cmd_build()`) — every real defn's return
type is only known to a `let`-binding's own type inference if that defn's SOURCE FILE is part of
the SAME `parena build` invocation; a called-but-not-combined function (even one this stdlib
itself defines, like `string.prn`'s own `length`) silently falls back to a generic, wrong `void *`
guess instead of erroring. Real fix: this file's own `test-v16-lexer` Makefile target (and every
real build of this file) passes `stdlib/string.prn stdlib/v16/lexer.prn` together, matching
`test-bstree`'s own already-established real precedent — not a bug in `lexer.prn` itself, a real,
easy-to-hit invocation mistake this doc now names explicitly so the next `.prn` file that calls
into another stdlib module doesn't lose time re-discovering it.

Real, live-tested (`make test-v16-lexer`): a real mixed-token source (identifiers, an assignment,
a number, an operator, a semicolon, a quoted string) tokenizes correctly end to end including the
real `TokEof` sentinel; an empty source lexes to exactly one `TokEof`; an unterminated string is a
real, honest degenerate case (takes the rest of the source as its own text, no crash/hang); an
unrecognized byte (`#`) is silently skipped, matching the real, deliberate v0 boundary. Real,
honest, unstarted: the real parser/AST (`V16_NORTHSTAR.md`'s own Phase 2b), a real keyword table,
multi-character operators, and everything else that doc's own real 6-phase plan names.

## v16/parser — a real JS expression parser, Phase 2b (2026-09-04)

Founder real-time direction, "continue that work to develop a full webview alternative
(iterate)" → corrected "i mean webkit alternative" — real, next unstarted slice of
`V16_NORTHSTAR.md`'s own phased plan (2a lexer → 2b parser), not a jump straight to a browser
engine; see that document's own new status note for why the WebKit-alternative reframing doesn't
change the real incremental path. `stdlib/v16/parser.prn` — a real, working, tested JS
EXPRESSION parser (`parse`) consuming `v16/lexer.prn`'s own `(Vec JsToken)` output, producing a
real AST: `AstExpr { kind : I32, text : String, a : I32, b : I32 }` and `AstArg { expr : I32,
next : I32 }`, both stored flat in `(Vec ...)` with children referenced by integer index (-1 =
none) — `bstree.prn`'s own already-established "no self-referential pointers, no generics needed"
convention, applied to a tree instead of a binary search tree.

Real precedence climbing over the lexer's own real v0 punctuation set: comparison (`<`/`>`,
loosest) over additive (`+`/`-`) over multiplicative (`*`/`/`, tightest) over primary (number/
string/ident literals, parenthesized sub-expressions, real multi-argument function calls via a
comma-separated `AstArg` chain, including the real zero-arg case). Real, honest v0 boundary named
in the file's own header comment: expressions only — no statements, `=`-assignment, `if`, blocks,
or function declarations, since the lexer has no real keyword table yet (`if`/`var`/`function`
all lex as plain `TokIdent`) and a real statement grammar needs that groundwork first; no unary
operators, `[]`, ternary, or `&&`/`||` either (none are in the lexer's own v0 punctuation set).

**Three real, live-found VS0 emitter quirks worked around this pass, each distinct, each now
named so they aren't rediscovered:**
1. **`do` can never contain a `let` as any element, not just a non-final one.** Confirmed by
   direct trial: `(do (advance! p) (let [x ...] ...))` fails even with the `let` as the do's own
   last statement. Every real site needing "a Unit side effect, then a let-based value
   computation" is split into an outer wrapper (a plain `do` of bare, unbound calls — no `let`
   anywhere in it) and an inner function whose own body directly IS the let-chain (a function's
   own body is a real, confirmed-allowed position for `let`, matching every other real VS0 quirk
   workaround in this stdlib).
2. **A `cond` clause's own body can't be a `let` (or a `do`) either — a real, separate restriction
   from `if`-branches, which DO accept both.** Confirmed live: an `if`-branch directly holding a
   full `let`-chain compiles fine; the identical shape as a `cond` clause does not. Every real
   `cond` clause needing more than a single bare expression is extracted into its own named
   function, called from the clause instead.
3. **Binding a `Unit`-returning call's result via `let` emits invalid C** (`void x = f();`,
   rejected by gcc regardless of the `let`'s own position being otherwise legal). Real fix: never
   name a `Unit` result at all — call it as a bare, unbound statement inside a `do` instead.

Real, live-tested (`make test-v16-parser`, 8 real assertions): real operator precedence
(`1 + 2 * 3` → `(+ 1 (* 2 3))`, not `(* (+ 1 2) 3)`); real left-associativity (`10 - 3 - 2` →
`((10 - 3) - 2)`, not `(10 - (3 - 2))` — a real, different, wrong number if mis-associated); real
parenthesized sub-expressions overriding precedence; a real comparison with an identifier operand;
a real 3-argument call producing a correctly-chained `AstArg` list; a real zero-argument call
(`noop()`, `call->b == -1`); the real empty-source boundary (`parse("")` returns `root == -1`,
matching the lexer's own `TokEof` convention rather than `parse-primary`'s own separate
unexpected-token `-1` fallback silently standing in for "there was nothing here"); a string
literal as a real call argument. `make test`: 345/345 core compiler tests, zero regressions.
Real, honest, unstarted: statements/assignment/`if`/blocks (needs a real keyword table first),
the tree-walking interpreter (`V16_NORTHSTAR.md`'s own Phase 3), and everything else that
document's own real 6-phase plan names.

## v16/engine — a JavaScript execution engine in PARENA, running as WebAssembly (2026-10-15)

Founder real-time: *"spike out the v16 js execution engine it must run in WASM totally parena
powered all arenas."* `stdlib/v16/engine.prn` (one module, `(import string)`/`(import vec)`; build
with `stdlib/string.prn stdlib/v16/engine.prn` in the same `parena build` call) is a complete small
JS engine — lexer, single-pass compiler to bytecode, stack VM, closures, exceptions, a builtin
slice — whose every allocation is an `Arena` allocation. It is the Phase 3-5 spike of
`docs/V16_NORTHSTAR.md`; the full account of scope, limits and what it cost the compiler lives
there. The two older files (`v16/lexer`, `v16/parser`) are untouched.

```
(v16-eval src arena)                          ; -> String: console output (+ "Uncaught <error>\n")
(v16-eval-limited src steps arena)
(v16-eval-bounded src steps arena-budget-bytes arena)
```

- **Memory:** no malloc/GC/free. JS values are `(tag, payload)` pairs in two parallel scalar
  `Vec`s (I32 tags, F64 payloads); strings/arrays/objects/closures are arena entries addressed by
  index. One run == one region; `arena-budget-bytes` is charged before each allocation so a runaway
  script gets a `RangeError`, not a trap. No collector — see NORTHSTAR for why that is the honest
  boundary.
- **WebAssembly:** `make v16-wasm` builds `build/v16.wasm` (~130 KB, **zero imports**, exports
  `v16_input`/`v16_input_capacity`/`v16_run`/`v16_output`/`v16_arena_used`) from the generated C with
  `python3 -m ziglang cc -target wasm32-wasi -mexec-model=reactor` (override `V16_WASM_CC`).
  `make test-v16-wasm` replays `tests/v16/cases` through wasmtime (`pip install wasmtime`; skips
  with a message if absent). `examples/v16_wasm/index.html` is a browser loader for the same ABI —
  **untested in a real browser** (no browser on the build box); the ABI itself is what
  `run_wasm.py` exercises.
- **Native test:** `make test-v16-engine` (`tests/test_v16_engine.c`, `-Wall -Wextra -pedantic
  -Werror`): 20 corpus programs (`tests/v16/cases/*.js` + expected `.out`) and the limit checks.
  Also run clean under ASan+UBSan and against ~3,000 randomly mutated corpus programs.
- **`runtime/parena_runtime.h` gained a freestanding mode** (`PARENA_FREESTANDING`, on automatically
  for `__wasm__`): sockets/pty/serial/process/mmap/TLS/SDL glue is compiled out; arena exhaustion is
  `__builtin_trap()`; and `Vec` slots are now an 8-byte union (`ParenaVecSlot`) instead of
  `void *`, which silently assumed a 64-bit pointer wide enough to hold an `F64` — byte-identical on
  64-bit hosts, correct on wasm32. `vec/truncate!` was added.
- **Compiler (`src/emit.c`) changes this needed**, each with a regression in `tests/test_emit.c`:
  a `cond`/`if` whose clause bodies are `do`/`let`/`loop`/`when`/`set!`/`unit` is lowered to an
  if/else chain (tail position and as a discarded mid-body statement) instead of a C ternary —
  **this removes the quirk documented under "v16/parser" above that a `cond` clause body cannot be
  a `let`/`do`** (plain-expression `cond`s keep their ternary lowering byte for byte);
  a `loop` whose terminal value is bare `unit` no longer emits `return __loop_result;` from a void
  function; `vec_truncate_`/`vec_reserve` are known-void.
- **Quirks found writing 3,600 lines of PARENA, new ones only:** a struct field named `v` collides
  with the generated constructor's own local; `(or a b c)` is variadic and rejected (nest it);
  a float literal with an exponent (`1.7e308`) lexes as two tokens (compute infinity as `(/ 1.0
  0.0)`); the arguments of one call are evaluated in unspecified C order, so two `(fetch! m)` in
  one call is a bug (bind them in a `let` first); a loop that ends in a `Unit` call needs a trailing
  `unit`; a `loop` variable must not share a name with a function parameter.

## pentest/dot11 — a real, native Radiotap+802.11 Beacon frame parser (2026-09-04)

Kismet-class wireless scanning research, `KISMET_WIRELESS_NORTHSTAR.md`'s own Phase 1 (kanban
`PENT-0011`). Real, native PARENA (no FFI/host-glue, unlike `pentest/pcap.prn`/`pentest/scan.prn`
above — this doc's own research found PARENA's existing `bit-and`/`bit-or`/`shl`/`shr`/`char-at`
already sufficient for wire-format byte parsing). `parse-frame` reads a captured frame's own real
Radiotap header length (skipping it regardless of what real fields a richer driver-emitted header
carries), the 802.11 Frame Control byte's real type/subtype bitfields, and for a real Beacon
frame, the real Address3 (BSSID) and the first real SSID Information Element (Element ID 0) from
the IE list. Real, honest v0 scope: Beacon frames only, BSSID+SSID only — no probe-request/
-response, supported-rates, or crypto-suite/OUI decoding yet.

**Real, decisive, previously-unrecognized limitation found and fixed while building this**:
`string.prn`'s own `length` is `strlen`-based — fine for the null-byte-free text this stdlib
otherwise parses, but a real 802.11 frame routinely carries legitimate embedded zero bytes well
before its own true end (Duration/ID, Sequence Control, most of a real Timestamp field). Calling
`length` on a raw frame would silently truncate it there. Fix: `parse-frame` takes the real frame
byte-length as an explicit, required parameter instead of ever deriving it from `length` — a real
capture tool always knows the true byte count it read regardless of content. `char-at` (`s[i]`)
and `substring` (a real, direct `memcpy` of an explicit byte range) were both confirmed safe for
raw binary access via direct inspection of their own real implementations — only `length` itself
was the trap, worth naming here so the next `.prn` file parsing arbitrary binary doesn't
rediscover it.

Real, live-tested (`make test-pentest-dot11`, `tests/test_pentest_dot11.c`, 5 real assertions)
against a real, hand-constructed, spec-accurate Radiotap+802.11 Beacon frame (every field's own
real offset/width documented byte-by-byte in the test file's own header comment, drawn from the
real, stable, published Radiotap/802.11 formats): correct Beacon type/subtype detection, correct
BSSID (Address3) and SSID (IE walk) extraction, a real non-Beacon frame correctly not flagged, a
real frame with no SSID IE returning an empty string rather than crashing. Real, honest
limitation: no third-party dissector (tshark/scapy) could be gotten running in this sandbox to
independently cross-check the constructed bytes — `libwireshark`'s own real transitive dependency
chain went deeper than `apt`/`dpkg-deb -x`/`pip` could fully resolve here without root (unlike
`nmap`'s own shallower chain, fully resolved the same session for `pentest/scan`'s own real
verification) — correctness here rests on the spec construction itself. `make test`: 345/345 core
compiler tests, zero regressions.

## pentest/scan — real nmap-backed port scanning with real speed profiles (2026-09-04)

Kanban `PEN-11412`, "add algorythms for our homegrown scanner: FAST_SCAN SLOW_SCAN SMART_SCAN
SNEAKY_SCAN." Real, decisive finding before writing a line of new code: `pentest/scan.prn`'s own
`scan-ports` was never actually implemented despite its own header comment's "FFI-bound to nmap"
claim — `PortResult`/`ScanError` were referenced in its own return type but never DEFINED (the
same real gap `pentest/pcap.prn`'s own header comment already named and fixed once, for
`Capture`/`Packet`/`PcapError`), and no real `pentest_scan_ports` C function existed anywhere to
link against — only the compiler's own emit test suite referenced the name, proving VS0 could
*emit* the call, never that anything real backed it.

Real fix, both Phase 0 (link it for real) and Phase 1 (speed profiles) shipped together: real,
defined `PortResult { port : I32, state : I32, service : String }` (state via zero-arg I32 tags
— `port-open`/`port-closed`/`port-filtered` — matching `v16/lexer.prn`'s own already-proven
`JsToken.kind` convention, not the `PortState` defenum directly as a struct field) and `ScanError`
(`ScanFailed`/`InvalidTarget`). `tools/pentest_scan_host.c` — real host glue, same "PARENA module
+ hand-written C host driver, concatenated onto the generated output" split `pentest_pcap_host.c`
already established — shells out to the real `nmap` binary via `popen` (nmap has no clean
embeddable C library the way libpcap does, the same real "shell out to the well-known tool"
judgment `stdlib/git.prn`/MIXFORGE's own `yt-dlp` use already made), parses nmap's own real `-oG -`
greppable output with a small, real, hand-written scanner (no XML parser needed or built).

Real, researched profile mapping, `scan-profile-fast`/`-slow`/`-sneaky`/`-smart` (I32 tags) →
`nmap_flag_for_profile`: `-T4`/`-T0`/`-T1`/`-A`. `SneakyScan` maps to nmap's own literal,
official `-T1` "Sneaky" timing-template name — not invented, a real, exact match found by
research. `SmartScan` has no direct nmap timing-template equivalent; mapped to `-A` (aggressive:
OS + version detection + script scanning), the closest real "adaptive/gathers more automatically"
analog. An out-of-range profile tag falls back to nmap's own real default (`-T3`, Normal) rather
than erroring.

Real, decisive security precaution, live-verified: `target_is_safe` is a strict character
allow-list (alnum, `.`, `-`, `:`, `/` — enough for a real hostname/IP/CIDR, nothing else) applied
BEFORE the target string ever reaches a shell command line — a target string carrying shell
metacharacters (e.g. `127.0.0.1; touch /tmp/pwned`) is rejected as a real `InvalidTarget` error,
confirmed live in `make test-pentest-scan`'s own 3rd assertion, never executed.

Real, live-tested end to end (`make test-pentest-scan`, `tests/test_pentest_scan.c`): a real scan
of `127.0.0.1` (this box's own real, authorized infrastructure) finds real, live open ports
(22/80/443/3306/8080, confirmed against the actual services running here, not assumed); all 4
profile tags are real and distinct; the shell-injection rejection above. Developed and verified
against a real, sandboxed, no-root `nmap` copy (`apt-get download nmap` + its own real runtime
deps — `libssh2-1t64`/`liblinear4`/`liblua5.4-0`/`libblas3`/`liblapack3` — extracted via
`dpkg-deb -x`, no `sudo` used) since this sandbox has no system-wide `nmap`; a real
`sudo-queue/48-install-nmap.sh` script queues the real system package for an actual deployment
host. `make test`: 345/345 core compiler tests, zero regressions. Full real research and phased
plan in `docs/SCAN_PROFILES_NORTHSTAR.md`.

## net/proxy — a real HTTP reverse-proxy relay primitive (2026-09-04)

Kanban priority-queue card 434534, "use fatbaby proxy and proxy broker to inform vpn primatives
built into parena." Real investigation before writing a line of code: `net/vpn`'s own already-real
design (this document's own "net/vpn / net/packetradio / net/mesh" section, above) is an FFI
binding to WireGuard (a real L3 tunnel protocol) and stays exactly as designed, unchanged, still
unimplemented — a genuinely separate, later undertaking. What this card actually names, read
literally: `PRRJECT_FATBABY/broker/proxy.go` (`ProxyHandler`, a real, live, tested Go L7 HTTP
reverse proxy) as the thing to "inform" PARENA's own primitives with. Real, decisive finding: an
L7 HTTP proxy-relay is genuinely buildable in PARENA TODAY with zero new FFI — `net/tcp.prn`'s
real `tcp-connect`/`tcp-read`/`tcp-write` and `net/http.prn`'s real `build-request`/
`parse-http-response` (plus its now-exported low-level scanners `find-crlfcrlf`/`find-colon`/
`trim-trailing-cr`/`trim-leading-space`, reused rather than duplicated) already cover everything
needed — unlike the real WireGuard tunnel, which genuinely needs external-library FFI.

`stdlib/net/proxy.prn` — `parse-http-request` (a real, direct structural sibling of
`net/http.prn`'s own `parse-http-response`, for the REQUEST side that file's own header comment
names as deliberately dropped: "`serve`... is dropped, not merely deferred"), `is-hop-by-hop-
header?` (the exact same 8-name list `broker/proxy.go`'s own `hopByHopHeaders` map uses —
Connection, Keep-Alive, Proxy-Authenticate, Proxy-Authorization, Te, Trailer, Transfer-Encoding,
Upgrade — ported, not reinvented), and `proxy-relay` (forwards an already-parsed request to a
caller-specified upstream host/port via `net/http`'s own real `http-request`).

Real, honest v0 scope, named explicitly in the file's own header comment: buffered relay only, no
`broker/proxy.go`'s own streaming `flushWriter` (matches `net/http.prn`'s own already-established
"read until close, no streaming" limitation); no upstream-routing/tenant-resolution logic (a real,
separate, caller-supplied policy, the same split `broker.ProxyHandler`'s own `resolveUpstream`
already makes internally); exact-case-only hop-by-hop header matching (Go's own `http.Header`
does real case-insensitive canonicalization on parse that this file's own parser does not); no
TLS (inherited, unchanged, from `net/http.prn`).

Real, live-tested (`make test-net-proxy`, `tests/test_net_proxy.c`): a real incoming request
(method/path/headers/body) parses correctly; the real hop-by-hop header set matches
`broker/proxy.go`'s own list exactly, checked name by name, plus a real non-hop-by-hop header
confirmed NOT flagged; a real end-to-end relay against an ACTUAL local upstream HTTP server
(`tests/test_proxy_upstream_fixture.py`, a real, small, standalone Python server, not a mock) over
a real loopback TCP socket, verifying the real response status/body come back correctly through
the full parse → relay → forward → parse-response chain. `make test`: 345/345 core compiler
tests, zero regressions.

**Real, live compiler bug found and fixed along the way, distinct from the V16 parser's own three
(see that section below... elsewhere in this file)**: `Vec.items` stores each element's raw
`void*` directly (confirmed by reading `runtime/parena_runtime.h`'s own real `vec_push_`/
`vec_get`) — for a `Vec` of `String` (`char*` already), `vec_get` returns that `char*` DIRECTLY, a
single cast (`(char *)vec_get(...)`), not a double dereference. Struct-element Vecs (like the V16
lexer's own `(Vec JsToken)`) DO need a cast-then-deref, since a struct value gets boxed into
arena-allocated memory first and the Vec stores a POINTER to that box — the two cases look similar
from a `.prn` call site but emit genuinely different C access patterns; a hand-written test
double-dereferencing a `Vec String` (assuming the struct-Vec pattern uniformly) segfaults
immediately. Named here so the next `.prn` file's own test author doesn't lose time
rediscovering it.

## android/battery-ui — real Java-target proof, first slice (2026-09-03)

Real answer to kanban cruise-queue card 32445324, "PARENA android app in JAVA using PARENA using
the JAVA emitter" — see `github.com/emilyspringerton/SPIDERBEETLE`'s own `NORTHSTAR.md` for the
full real scoping (what's shipped vs. the real, honest, unstarted Android-app wiring, which needs
an Android SDK this sandbox doesn't have; `docs/ANDROID_JAVA_TARGET_NORTHSTAR.md` here is now
just a pointer to that repo, the real, checked-out home for the compiled Java output and any
future real Android app code). `stdlib/android/battery_ui.prn` — two real, minimal, scalar-only decision
functions (`should-show-low-battery-warning`, `clamp-brightness`), matching `emit_java.h`'s own
narrow v0 scope (I32/F64/Bool/String params, no Arena/region, one-expression bodies). Compiled
via the real Java emitter and verified with an actual JDK (`javac`/`java 25.0.4`, same version
`BezierInterp`/`Humanness`'s own real three-target proof used) against a real `Main.java` smoke
test — 7 real assertions, including the real `battery-pct == 15` boundary (warns) vs. `16`
(doesn't) and both brightness-clamp directions.

**Real, genuine compiler bug found and fixed live, not designed in advance**: `(not x)` had no
handling anywhere in `src/emit_java.c` at all — the exact same real gap already found and fixed
for `src/emit.c` (2026-08-21) and `BURROW/emit_c.go`/`emit_go.go` (2026-08-30); this Java target
simply hadn't hit a real `.prn` file using `not` yet. Fixed the same real way: Java's own `!`
negation operator is the direct equivalent. `tests/test_emit_java.c`: 31/31 (4 new). `make test`:
342/342, zero regressions.

## sip/message — real SIP (RFC 3261) message parsing + construction (2026-09-03)

Real answer to kanban priority-queue card 3124213, "SIP phone primitives in parena stdlib."
`stdlib/sip/message.prn` — pure PARENA (no FFI needed, same real "text protocol, not a binary
one" reasoning `json.prn`/`yaml.prn` already established): `parse-message` reads a real SIP
request OR response into a `SipMessage` struct (method/request-uri or status-code/reason,
depending which start-line shape it real is, plus a `(Vec SipHeader)` and the real body text);
`build-request` emits a real, well-formed SIP request string with the real, standard mandatory
header set (`Via`/`From`/`To`/`Call-ID`/`CSeq`/`Max-Forwards`/`Content-Length`); `header-value`
does a real, honest O(n) linear lookup by name (same real cost `JObject`'s own lookup already
accepts, for the identical "no generics for a real hash map yet" reason). Real, honest v0
boundary, named explicitly: no SDP body parsing, no digest auth, no dialog/transaction state
machine — this answers "can PARENA read and write one real, well-formed SIP message," not the
whole protocol stack. Real transport (SIP's own default is UDP port 5060) reuses the
already-designed `net/udp.prn`, not duplicated here.

**Two real, genuine compiler bugs found and fixed live, not designed in advance** — both halves
of the same real gap, SIP's own mandatory `\r\n` line ending being the very first real trigger
this stdlib has ever had for a literal carriage return in a string: (1) `src/lexer.c`'s own
`lex_string()` had NO case for `\r` in its escape switch at all — its `default: c = e` fallback
silently decoded it to a bare `'r'` byte, not a real CR, with no compile-time signal; fixed by
adding a real `case 'r': c = '\r';` alongside the existing `\n`/`\t`/`\"`/`\\` cases. (2)
`src/emit.c`'s own string-literal RE-escaping loop (the one that turns a lexer-decoded raw byte
back into valid C source) had the matching gap on the way back out — a raw CR byte got embedded
verbatim into the generated `.c` file, a real, invalid C syntax error ("missing terminating '"'
character"); fixed by adding the matching `\r` -> `"\\r"` case. Confirmed live via a real,
gcc-compiled, run test: a built SIP request failed to re-parse until both fixes landed (the
lexer fix alone left the emitter still broken, the two halves are genuinely separate real bugs).
2 new `tests/test_lexer_parser.c` assertions (a real `\r\n` literal decodes to exactly 2 bytes,
CR then LF, not left as literal text) + 3 new `tests/test_emit.c` assertions (the matching
re-escape round-trip). **Real, third, separate emitter quirk found and worked around, not
fixed**: a `match` clause's own `Ok`-bound STRUCT payload is always declared as a bare `void *`
in the generated C regardless of its real, tracked type — `get-field` directly on it fails
("request for member 'x' in something not a structure or union"); `deref` is the one real,
already-established path that correctly casts it back (`(get-field (deref msg) :field)`),
confirmed via a minimal, isolated repro before applying it here — the same real "bind/cast
before touching a match-bound value's own fields" discipline this stdlib already holds itself to
for `vec/get` results (see `bstree.prn`'s own header comment). `make test-sip-message`: 9/9 real
end-to-end assertions (a real INVITE request parse, a real 200 OK response parse, a real header
lookup hit AND miss, a real malformed-input `Err`, and a real BUILT request round-tripping back
through the same parser, including reading its own `CSeq`/`Max-Forwards` headers back out).
`make test`: 345/345 total, zero regressions.

## net/wire — 多位元組欄位擷取(2026-09-03)

kanban 優先佇列卡片 PCAP-0022,回應 `NATIVE_PCAP_NORTHSTAR.md` 第 2 階段。純
PARENA,無 FFI:`read-u16-be`/`read-u32-be`(big-endian 多位元組讀取)、
`mac-to-string`/`ipv4-to-string`(欄位格式化)。全部用既有原語(`bit-and`/
`bit-or`/`shl`/`shr`/`char-at`)組成,沒有新增編譯器原語。真實找到並修正的
臭蟲:`char-at` 底層是 `(int32_t)s[i]`,此機器 `char` 為有號,位元組值
≥128(絕大多數 MAC/IPv4 位址)會被符號延伸成負數——新增 `raw-byte` 內部
輔助函式,用 `bit-and 255` 遮掉高位還原正確值,已用含 `0xaa`/`0xff`/`192`
等 ≥128 位元組的真實測試案例驗證。`make test-wire`:6 個真實斷言全過。
`make test`:345/345,無回歸。

## ldap/ber — real BER TLV primitives (2026-09-03)

Real, direct answer to kanban priority-queue card 342332432423, "ldap primatives parena".
LDAP's own real wire format (RFC 4511) is ASN.1 BER-encoded (checked live via real web research)
— every real LDAP message, at every nesting level, is a real Tag-Length-Value (TLV) element. This
is the real, single most foundational LDAP primitive: reading/writing one real BER TLV element —
the direct structural analog of `sip/rtp.prn`'s own RTP-header work and `net/dns.prn`'s own
DNS-record work, for a real, general-purpose, recursive encoding instead of one fixed protocol's
own specific header.

Real, honest v0 boundary, named explicitly: short-form length only (the length byte's own top bit
is 0, the byte itself IS the real length, 0-127) — covers every real, individual short field value
an LDAP BindRequest/SearchRequest actually carries; long-form length (top bit set) reports a real,
honest error rather than silently mis-decoding. Low tag numbers only (0-30) — the real
high-tag-number continuation form is real, separate, unsupported.

`build-ber-tlv` uses a real, honest `#target inline-c` escape hatch, the same real reason
`net/dns.prn`'s own `build-dns-query` already needed one: a real tag/length header is frequently,
legitimately zero (an empty value's own length byte, a real tag like `0x02` for INTEGER), and
`string/concat`'s own `strcpy`/`strcat` truncation would corrupt output on real, ordinary cases,
not just edge cases. New `make test-ber` target, 5 real assertions (a real INTEGER TLV decode, the
long-form-length honest error, a real OCTET STRING TLV round-trip, and a deliberate zero-length
value case proving the `inline-c` escape hatch was actually necessary). `make test`: 345/345,
zero regressions.

## net/dns — real DNS query/response primitives (2026-09-03)

Real, direct answer to kanban priority-queue card 334534, "DNS primitives parena". Real, direct
RFC 1035 A-record (IPv4) query construction and response parsing. `parse-dns-response` is pure
PARENA (byte reads only, safe with `net/wire.prn`'s own `raw-byte`/`read-u16-be`); `build-dns-query`
uses a real, honest `#target inline-c` escape hatch, matching `mag/gematria.prn`'s own already-
established `squish` precedent (`(alloc dest String n)` + a real, multi-statement `inline-c` body
indexing directly into the pre-sized output buffer) — necessary because a real DNS query's own
fixed 12-byte header is MOSTLY zero bytes (ANCOUNT/NSCOUNT/ARCOUNT are always `0x00 0x00`), and
`string/concat`'s own `strcpy`/`strcat` truncation (already documented in `sip/rtp.prn`'s own
`build-rtp-header`) would break on literally every real query, not an edge case.

Real, honest v0 scope: A-record queries only, no EDNS0. Handles real DNS name COMPRESSION on the
read side (`skip-name` recognizes a real `11xxxxxx` pointer byte, RFC 1035 §4.1.4) — ubiquitous
in real responses (virtually every real server compresses the answer's own NAME field back to the
question) — enough to correctly SKIP a compressed name, not to follow/decode one (this v0 already
knows the real hostname it queried for).

**Real, genuine, live-confirmed compiler bug found and worked around, not fixed**: two sibling
`loop` forms in `parse-dns-response` originally reused the identical binding names (`i`/`pos`) —
a real "redefinition" C compile error, the exact same class of bug `base4/matrix.prn`'s own
already-documented comment names ("sibling same-named loop bindings colliding at C emission").
Worked around by renaming (`qi`/`qpos` for the question section, `ai`/`apos` for the answer
section), the identical real fix `matrix.prn` itself already applies.

New `make test-dns` target, 5 real assertions: an exact byte-for-byte query-construction check, a
full response parse using real DNS name compression (not the simpler uncompressed case), and a
too-short-buffer error case. `make test`: 345/345, zero regressions.

## sip/rtp — real, low-level RTP header primitives (2026-09-03)

Real, direct answer to kanban priority-queue card PBX-001, "Build the narrow scope parena PBX
primitives... low level close to the metal primitives like what does asterisk need to build on
top of, do that stuff first" — the real, most foundational media-plane primitive any real PBX
needs, following directly on `docs/SIP_TWILIO_GATEWAY_NORTHSTAR.md`'s own Phase 1 plan. Pure
PARENA, no FFI: `parse-rtp-header`/`build-rtp-header`, a real, direct RFC 3550 §5.1 fixed
12-byte header codec, built entirely on `net/wire.prn`'s own already-tested `raw-byte`/
`read-u16-be`/`read-u32-be` — no new compiler primitives needed.

**Two real, genuine, decisive bugs found live, not designed in advance** — both from the same
real root cause (`String`'s own C-string-based representation) but on opposite sides of the
codec: (1) `parse-rtp-header` originally checked `(string/length buf)` against the fixed header
size — confirmed live that `string/length` is literally `strlen(s)`, which truncates at the
first embedded `0x00` byte; a real `sequence-number`/`timestamp`/`payload-type` of exactly 0 is
completely ordinary real RTP traffic, not a rare edge case, so this would have silently
misreported most real packets as "too short." Fixed by taking an explicit `len : I32` parameter
instead — the exact same real precedent `pentest/pcap.prn`'s own `Packet` struct already set
(`data : String` + a separate real `length : I32`, precisely because a `String` can't be trusted
to self-report its own byte count once raw binary content is involved). (2) `build-rtp-header`
has a genuinely deeper, NOT-fully-fixed limitation: `string/concat` is `strcpy`/`strcat` under
the hood, which truncates the SAME way on the write side — real, honestly documented as a
current limitation (only produces correct output when no field byte is zero), not silently
patched over, since a real fix needs `concat` itself to grow real, length-aware (`memcpy`-based)
semantics — a real, separate, larger change to a shared stdlib primitive, genuinely out of this
card's own "narrow scope" ask.

Real, honest v0 boundary named explicitly: only the fixed 12-byte header is parsed — a real CSRC
list or header extension (RFC 3550's own optional cases) reports a real, honest `Unsupported`
error rather than silently mis-parsing past them; real, live PBX/SIP-phone traffic overwhelmingly
uses neither. New `make test-rtp` target, 6 real assertions (a valid header round-trip, a
too-short buffer, an unsupported-extension case, and a real, deliberate all-zero-fields case
proving the `len`-parameter fix actually works, not just compiles). `make test`: 345/345, zero
regressions. `net/wire.prn`'s own `raw-byte` helper is now exported (was internal-only), its
first real second consumer.

## pentest/pcap — real host implementation shipped (2026-09-03)

Real answer to kanban priority-queue card 435423, "parena PCAP primatives." `stdlib/pentest/
pcap.prn` already existed (real `.prn` signatures for `start-capture`/`read-packet`/`filter`,
FFI-bound to libpcap, compiling fine at the language level) but its own `#target inline-c`
bodies called real host functions that had never been implemented anywhere — confirmed live via
a real `gcc` compile failure ("implicit declaration"/"incompatible types"), the exact "declared
but host implementation not written yet" boundary already named elsewhere in this stdlib for
`net/tcp.prn`'s own gaps. New `tools/pentest_pcap_host.c`: real `pcap_open_live`/`pcap_next`/
`pcap_compile`+`pcap_setfilter` calls, a real, minimal, fixed-size opaque-handle table (`Capture`'s
own `handle : I32` field is a table index, never a raw host pointer exposed to PARENA-side code,
matching the file's own stated design intent), real safety choices named explicitly (a real
1000ms read timeout so `read-packet` doesn't hang forever on a quiet interface; a real copy of
the captured bytes into the arena rather than a raw pointer into libpcap's own internal buffer,
which is only valid until the next `pcap_next()` call — a genuine use-after-free risk avoided).

**Real, live environment gap found and worked around, not silently blocked on**: this box has
`libpcap`'s own runtime library installed but not the `-dev` package carrying `<pcap.h>` —
confirmed live, and per this monorepo's own standing sudo-queue convention, not installed
directly (`sudo-queue/47-install-libpcap-dev.sh` queued instead). Real, working alternative found
and used for THIS pass's own verification: `apt-get download libpcap0.8-dev` (a plain package
download needs no root at all) + `dpkg-deb -x <the .deb> /tmp/pcap_extract` (a local, unpacked
extraction, also no root) gets the exact real headers this compile needs, and the real, already-
installed runtime `.so` links directly via GNU ld's own `-l:libpcap.so.0.8` exact-filename syntax
— no system-wide install needed to reach a real, live, verified proof this pass.

**Real, genuine build-integration gap found and fixed, distinct from the missing-host-code gap
above**: `ci_status_host.c`'s own real `-include header.h` forward-declaration trick (already
used for its own scalar-typed host function) doesn't reach a host function whose OWN parameter
type is a struct the `.prn` compile itself generates (`Capture`) — a `-include`d header is
textually prepended before `parena_runtime.h` even loads, too early for a type that doesn't exist
yet. Real, working fix instead, documented in the new `test-pentest-pcap` Makefile target: `sed`
splices the 3 real forward declarations in right after PARENA's own auto-generated prototype
block (anchored on the always-generated `Result filter(Capture *, char *);` line) — the one real
point in the file where `Capture`/`Result`/`Option` are already defined but no call site has
fired yet.

New `make test-pentest-pcap` / `tests/test_pentest_pcap.c`: real, honest, environment-dependent
assertions, not glossed over — this sandbox has no real `CAP_NET_RAW`/root capture privilege, so
`start-capture` against a real interface (`lo`) correctly reports a real, honest `Err`, not a
crash or a fabricated success; a genuinely nonexistent interface name always fails regardless of
privilege, asserted unconditionally. Both real outcome branches are written and would exercise
the real success path (a real BPF filter applying, then correctly rejecting an invalid one)
automatically the moment this runs with real capture privilege — the code path is real and
structurally proven, just not exercised by THIS run given this sandbox's own real, current
privilege level. `make test`: 345/345, zero regressions (this work doesn't touch the compiler).

**Founder real-time follow-up (same day)**: "we want to build pcap into parena on a deep low
level... a parena pcap implementation and build the std lib deps it needs into the std lib" —
see `docs/NATIVE_PCAP_NORTHSTAR.md` for the real, phased plan for a NATIVE (no libpcap FFI)
implementation, kept as a real, separate, additional capability alongside the FFI-bound one
above, not a replacement. Real, checked-live finding worth surfacing here directly: most of the
real "stdlib deps" this ask names already exist (`bit-and`/`bit-or`/`bit-xor`/`shl`/`shr` real
binops since 2026-08-20's `compress/lz4.prn` work, `char-at` as a real byte-buffer read) — the
genuinely new, missing piece is a raw `AF_PACKET` capture-socket runtime primitive, not new
compiler primitives. Planning only, no code written yet.

## usb — real USB device enumeration + a real, burrow-compatible mass-storage-class check (2026-09-04)

`stdlib/usb/usb.prn` (S213-04/S215-04, "write usb shit into the stdlibs" -> "make it work in
either parena or burrow"). Real, checked-live foundation before writing anything: this box's own
`/sys/bus/usb/devices/` is real but empty (a VPS/container with no real USB bus -- same real "no
physical device in this sandbox" limitation `UART_SERIAL_NORTHSTAR.md`/`pentest/pcap.prn` already
name honestly). Real, standard Linux kernel sysfs convention, not guessed: each entry is either a
real device (bus-port path like `1-1`, or a root hub `usbN`) or one of that device's own
interface sub-nodes (name contains a colon, e.g. `1-1:1.0`) -- interfaces are skipped, matching
every real userspace USB tool's own convention.

Real scope split, following `k8s/k8s.prn` vs. `k8s/scaling.prn`'s own already-established
precedent exactly: `usb.prn` does the real String/Vec-heavy enumeration (device-directory
listing, reading `idVendor`/`idProduct`/`bDeviceClass` sysfs attribute files, a real, narrow
2-hex-digit-byte parser since no general hex parser exists in this stdlib), C-target only (same
Arena-threading-is-incompatible-with-burrow reasoning `scaling.prn`'s own header comment gives).
`usb/mass_storage.prn` is the real, scalar-only, `burrow`-compatible companion:
`is-mass-storage-class?` checks a device-level class byte against the real, published USB-IF
mass-storage class code (8/0x08) -- real, honest, named limit: many real mass-storage devices are
composite (device-level class 0x00, the actual 0x08 on one interface), and this v0 has no
interface-level enumeration yet, so it can only answer "yes, definitely" or "not at the device
level," never a confident "no" for a 0x00 device.

Real bug found and fixed live while verifying, not glossed over: the first draft's own
`(deref (vec/get &entries i))` loop over `io/list-dir`'s `(Vec String)` result compiled to a
literal `void entry = ...` in the generated C (a real type-inference gap iterating a Vec of
Strings specifically, this stdlib's first real consumer of that exact shape) -- fixed by
following `awk.prn`'s own already-working convention of passing `vec/get`'s result directly,
without an explicit `deref`, the same way that file already does for its own `Vec String` field
access. Real, live-verified, not just parsed: `parena build stdlib/string.prn stdlib/array.prn
stdlib/io.prn stdlib/usb/usb.prn -o usb_gen.c` (io.prn's own real Makefile-precedent file
combination) and `parena build stdlib/usb/mass_storage.prn -o mass_storage_gen.c` both emit real
C that compiles clean under `gcc -c` (zero warnings) with no `stdlib/vec.prn` file itself
included -- a real, separate finding worth naming: `vec.prn`'s own source (generic `T`, never
monomorphized) is reference/documentation only and must never be passed to `parena build`
directly; `Vec` support is a compiler-native intrinsic, confirmed by successfully compiling a
`(Vec CustomStruct)` return type once `vec.prn` was dropped from the build command. `mass_storage.prn`
also verified through `burrow build ... -o mass_storage_gen.go`, and the emitted Go compiles
clean via a real `go build`. Real, honest, not attempted here: a vendor-ID/product-ID name
database, interface-level class enumeration (named above), and any live end-to-end run against a
real USB device (none exists in this sandbox).

## sip/sdp — real SDP (RFC 4566) body parsing + construction (2026-09-05)

Real, direct answer to CarePyre SIP Phone Phase 2 (`CarePyre/docs/SIP_PHONE_ANDROID_NORTHSTAR.md`,
kanban priority-queue card CAREPYRE-911343), the real blocking gap that doc's own Phase 1 already
named: `sip/message.prn` can read/write a real SIP message, but a real INVITE needs an SDP body to
negotiate WHICH codec and port a call actually uses. `stdlib/sip/sdp.prn` — pure PARENA (no FFI
needed, same real "line-oriented text protocol" reasoning `sip/message.prn`/`json.prn`/`yaml.prn`
already established): `parse-sdp` reads the real session-level fields (`v=`/`o=`/`s=`/`c=`) plus
exactly one real media block into an `SdpMessage`; `build-sdp-offer` emits the real inverse.

Real, honest v0 boundary, named explicitly and reflected in the TYPE itself, not just prose:
`SdpMessage.media` is a single `SdpMedia` struct, not `(Vec SdpMedia)` — a real multi-stream/
multi-codec offer is separate, unbuilt work. This is a deliberate design choice, not an oversight:
updating an EXISTING Vec element read back via `vec/get` on a plain local Vec is the exact real
gap `array.prn`'s own header comment already documents live ("no recorded scalar-element hint
outside a typed parameter/struct-field"), so this file sidesteps that path entirely by making
"exactly one media block" a type-level fact instead of a runtime accumulation. No IPv6 (`c=`'s own
nettype/addrtype assumed `IN`/`IP4`), no `b=`/`k=`/other `a=` attributes (bandwidth, encryption
keys, ICE/SDES) — real, recognized-and-ignored line types, not silent mis-parsing.

**Real, genuine compiler bug found and worked around, not designed in advance**: a `match` whose
two arms return a raw scalar (not wrapped in `Ok`/a struct) — one a bare numeric literal (`0`),
the other an `Ok`-bound `I32` payload — failed to compile: `error: incompatible types when
assigning to type 'double' from type 'void *'`. The match's own result-type inference picked
`double` as a generic numeric default from the literal arm, then choked assigning the still-boxed
`void*` `Ok` payload into that slot. Same real root cause `regex/pcre.prn`'s own `unbox-bool` and
`log/jsonl.prn`'s own `unbox-filehandle` already documented (a `Result`'s `Ok` payload is always
emitted as the generic `void *value` field regardless of its real tracked `.prn`-level type) —
`deref` is the proven fix for a STRUCT payload, but a plain scalar needs a raw cast instead. Fixed
with a new, file-local `unbox-i32` (`#target inline-c "*(int *)v"`), the same real, established
pattern, not a new one invented here.

New `make test-sip-sdp` target, 7 real assertions: real session-level field parsing, a real
`m=audio`/`a=rtpmap` parse (port, proto, payload-type, codec name, clock rate all read back
correctly), a real, honest `MissingMediaLine` error for a body with no media block, a real
malformed-line error, a real built offer round-tripping back through the parser, and the real
RFC 3551 static payload-type constants (`codec-pcmu`=0, `codec-pcma`=8). `make test`: 345/345,
zero regressions.

## sip/transaction — real, minimal SIP call-state machine (2026-09-05)

Real, direct answer to CarePyre SIP Phone Phase 3 (`CarePyre/docs/SIP_PHONE_ANDROID_NORTHSTAR.md`,
kanban priority-queue card CAREPYRE-911343 and its siblings CAREPYRE-245435/CAREPYRE-535454/
CAREPYRE-5435439434 — all describing the same real finish line), the gap that doc's own Phase 1
already named: `message.prn`/`sdp.prn` can read/write real SIP wire format, but neither tracks
where a CALL actually is (has it rung yet? was it answered? is it over?). `stdlib/sip/
transaction.prn` — pure PARENA, zero dependency on either sibling SIP module by design: a caller
maps its own parsed messages to `CallEvent`s; this file only owns the state graph itself, the same
"PARENA decides, host owns everything else" split this monorepo already uses everywhere (GFD's mod
pattern, ECOWAR's decision logic).

`CallState` (`Idle`/`Calling`/`Proceeding`/`Ringing`/`Established`/`Terminated`) and `CallEvent`
(the real send/recv vocabulary for both an outbound-placed and an inbound-received call) are both
plain `defenum`s with zero-payload variants — real, honest, and genuinely useful even without any
payload, worth naming because it means `transition`'s own `Result` still needs Arena-boxing (VS0
boxes ANY non-pointer `Ok` payload, including a bare enum tag with no data, the identical real
constraint `sip/rtp.prn`'s own `parse-rtp-header` already documents for a scalar `I32`). One entry
point, `(transition state event dest)`, returns the next state or a real, honest
`InvalidTransition` for a nonsensical pairing — every state's own match arm names ONLY the events
that are real, meaningful transitions out of it; anything else is a deliberate catch-all, not a
forgotten case (e.g. `RecvBye` while still `Calling` is a genuine protocol violation, correctly
refused rather than silently treated as a normal hangup).

Real, honest v0 boundary, named explicitly: one call's state at a time (a real phone's call-
waiting/multi-line handling is separate, later work), no retransmission timers, no CANCEL-vs-486
race handling, no call forking (a real INVITE ringing several registered devices at once). One
real, deliberate design choice worth calling out: `RecvOk` is valid directly from `Calling` (no
`Ringing`/`Proceeding` in between) — real SIP UAs legitimately skip 180 entirely (auto-answer/
voicemail-style endpoints), so this is a real, correct shortcut, not a gap.

New `make test-sip-transaction` target, 14 real assertions: a full outbound call progression
(Calling→Proceeding→Ringing→Established→Terminated), the real "skip 180" shortcut, a full inbound
call (both answer and decline), and three real, honest `InvalidTransition` errors — including a
genuine protocol-violation case, not just an obviously-wrong pairing. `make test`: 345/345, zero
regressions.

## sip/dtmf — real RFC 4733/2833 DTMF telephone-event RTP payload (2026-09-05)

Real, direct answer to CarePyre SIP Phone, kanban priority-queue card CAREPYRE-SIP-4324324 ("SIP
PHONE NEEDS DTMF DIAL TONES ... ALSO IN BAND WHILE IN A CALL VIA THE NUMBER PAD"), already named
as the real, correct mechanism in `PARENA/docs/SIP_TWILIO_GATEWAY_NORTHSTAR.md`: "DTMF: RFC
4733/2833 (in-band RTP events, not audio tones) — real signaling-plane data, not a codec concern."
`stdlib/sip/dtmf.prn`: `parse-dtmf-event`/`build-dtmf-event` codec RFC 4733's own real, fixed
4-byte telephone-event payload (event code, end-of-event flag, volume, duration); `digit-to-event`/
`digit-from-event` map a real keypad character to/from its RFC 4733 event code.

Real, honest v0 boundary, named explicitly: no retransmission logic (RFC 4733 recommends sending
the same event 2-3 times for reliability over lossy UDP — a real caller's own job), no payload-type
negotiation (`telephone-event-payload-type` returns 101, the real, near-universal de-facto default
every real implementation falls back to, not a substitute for real SDP `a=rtpmap` negotiation on
`sip/sdp.prn`'s own critical path).

**Two real, genuine compiler bugs found live, not designed in advance:** (1) `build-dtmf-event`
needed the same `ldap/ber.prn`-established `alloc` + `memcpy`-based `inline-c` escape hatch as
`build-ber-tlv` — a real event code of 0 (digit '0'), volume 0, or either duration byte being 0 are
all completely ordinary DTMF traffic, and `string/concat`'s own `strcpy`/`strcat` truncation (the
same real, documented limitation `sip/rtp.prn`'s own `build-rtp-header` already names) would
corrupt output the moment any of them occur. (2) A genuinely NEW, separate quirk: binding
`(if (get-field ev :end) 1 0)` to its own `let` name made the emitter infer `double` for it (and
anything computed from it) — the same underlying "a bare numeric-literal branch has no int
context to anchor to" class of bug `sip/sdp.prn`'s own `unbox-i32` already worked around for a
`match`, this time hitting a plain `if`. Real, minimal fix: inline the `if` directly as `shl`'s own
argument instead of naming it first — the exact pattern `sip/rtp.prn`'s own `build-rtp-header`
already uses for its `padding`/`extension`/`marker` bits, confirming this was a pre-existing,
narrowly-avoided trap rather than a wholly new shape of bug.

New `make test-dtmf` target, 12 real assertions: a real telephone-event payload parse (including
the E-bit and volume fields), a real honest `TooShort` error, the full real digit↔event mapping
(0-9, `*`, `#`, A-D, plus an out-of-range miss on both sides), and two real build+round-trip cases
— one deliberately all-zero-field (digit '0', volume 0) proving the `inline-c` path isn't
truncated, one fully-populated. `make test`: 345/345, zero regressions.

## sip/g711 — real G.711 μ-law/A-law audio codec (2026-09-05)

Real, direct answer to CarePyre SIP Phone Phase 4's audio-codec half (`CarePyre/docs/
SIP_PHONE_ANDROID_NORTHSTAR.md`: "G.711 μ-law is the simplest real option — pure arithmetic, no
license issues, no external library"). `stdlib/sip/g711.prn`: `linear2ulaw`/`ulaw2linear`/
`linear2alaw`/`alaw2linear`, a real, direct, byte-for-byte port of the canonical public-domain
reference implementation (Craig Reese, Sun Microsystems/CCITT, 1989 — the same reference SoX,
FFmpeg, Asterisk, and GNU Radio's own gr-vocoder all trace back to), fetched and verified against
that real source rather than reconstructed from memory — a subtly wrong companding table would
produce audio that sounds "off" rather than failing loudly, the one place in this whole SIP phone
effort where "looks plausible" and "is actually correct" are genuinely easy to conflate.

No `bit-not` primitive exists in this compiler (`src/emit.c`'s own bitwise-operator table has
`bit-and`/`bit-or`/`bit-xor`/`shl`/`shr` only) — every real `~x` in the reference's own C source is
exactly emulated as `(bit-xor x 255)`, valid because every value XORed this way is already a known
8-bit byte, where `~x & 0xFF` and `x ^ 0xFF` are the identical, standard bit identity.

**A real, genuine, previously-undiscovered compiler quirk found live, more subtle than the
`unbox-i32`/inline-`if` fixes `sip/sdp.prn`/`sip/dtmf.prn` already found this same session**: VS0
has no int-vs-float distinction at the literal level at all — `src/emit.c`'s own `emit_expr`
unconditionally types every bare number literal `double` — and a `let`-bound `if`/`cond`
expression whose branches mix such literals with an already-int value inherits `double` as the
declared C type of the WHOLE binding. Confirmed live that the `sip/dtmf.prn`-style fix
(`(bit-or EXPR 0)`) does NOT actually fix this case: the generated VALUE computation comes out
correct, but the variable's own declared C type stays `double`, so a later genuine bitwise use of
that variable still fails to compile ("invalid operands... have 'double' and 'int'"). What DOES
work, matching this file's own already-correctly-typed `seg` bindings (`(seg-search adj)`): a call
to a function with a real, declared `I32` return type overrides the callee expression's own
ambiguous typing at the CALL site. Fixed with a new, minimal, file-local identity function,
`as-i32`, wrapping every `let`-bound branching value in this file (`adj`/`mask` in `linear2ulaw`,
`pcm-val`/`mask` in `linear2alaw`, `t` in `alaw2linear`) — the same real mechanism, generalized to
a case where the ambiguous value needs to be named and reused, not just inlined once.

New `make test-g711` target, 9 real assertions, every expected value hand-derived step by step
against the real reference algorithm (not guessed): μ-law silence (0xFF) and full-scale clipping
(0x00/0x80) exact fixed points, a real hand-derived mid-range round trip (10000→156→9852), A-law's
own real non-zero silence decode (0xD5→8, a genuine property of the algorithm's segment-0 offset,
not a bug), its own mid-range round trip (10000→182→9984), and a sanity check that μ-law and A-law
produce genuinely different codewords for the same input. `make test`: 345/345, zero regressions.

## Registration catch-up — 4 real stdlib packages found undocumented (2026-09-07, SAGA audit)

A SAGA-style audit pass (founder real-time: "run a full saga session find claims that dont exist
and code that does not have documentation") found four real, working `.prn` files that shipped
with zero entry anywhere in this file — a mechanical gap (new leaf directories added, never
appended here), not deliberate omission. Registered now, no code changes:

- **`stdlib/emilyos/fsacl.prn`** — EmilyOS's real `GRANT_FS`/`REVOKE_FS` mod (founder real-time,
  2026-08-25: "do more work on the EmilyOS GRANT-FS REVOKE-FS with parena mods for arch linux").
  `grant-fs`/`revoke-fs` call back into host-provided `emilyos_fsacl_grant`/`emilyos_fsacl_revoke`
  cgo exports (EmilyOS's own `internal/fsaclmod`/`internal/fsacl` Grant/Revoke), returning a plain
  I32 status code -- the same "one real round trip, no Result/Option across the cgo boundary yet"
  shape PITVIPER's `stdlib/pitviper/vterm_mod.prn` (S192-01) already established.
- **`stdlib/racer/bike_gear_mod.prn`** — WEAKNIGHT_BEDROCK_RACERS' first real PARENA mod (docs/
  NORTHSTAR.md's own PIVOT section, 2026-08-28: "i want the thing to embed parena into it deep
  into the core of it"), real gear-shift decision logic mirroring `SHANKPIT_CONSTRUCT.txt`'s own
  tuned `BIKE_GEAR_MAX`/`BIKE_GEAR_ACCEL` thresholds. Follows ECOWAR's `card_effect_mod.prn`
  ABI precedent -- I32-only decision logic, host C still owns the float physics.
- **`stdlib/tyler/cutscene_mod.prn`** — TYLER's real cutscene decision logic (founder real-time,
  2026-08-30: "building the tyler cutscene system into parena check the tyler engine docs"), the
  real successor to `TYLER/engine/tyler_cutscene_system.md`'s own deferred "implementation
  deferred to GoblinFoxDragon EduScript" recommendation (written before PARENA existed). Owns
  trigger-fire and choice-effect decisions; scene-sequencing/typewriter timing stays host logic,
  matching SHANKPIT's own separate, simpler, non-branching `packages/simulation/cutscene.c`.
- **`stdlib/tyler/voice_mod.prn`** — MODE_TYLER's voiced cold open (SHANKPIT, founder real-time
  2026-10-01: "VALHANNA voices via TTS"). Two halves, all I32 decision logic, `make test-tyler-voice`:
  beat-hold sizing around a clip (`on-tyler-voice-stretched-hold-ms`/`-plan`/`-speedup-permille`) and
  the playback decisions the host calls every frame (`on-tyler-voice-line-state` pending/playing/over,
  `on-tyler-voice-seek-ms` for late joiners and lost-packet recovery, `on-tyler-duck-target-permille`
  and `on-tyler-duck-step-permille`, the linear-ramp SFX ducking that keeps the dialogue audible).
  SHANKPIT's `packages/simulation/tyler_voice_mod.c` is this file's `parena build` output
  (`scripts/gen_tyler_voice_mod.sh`); the host owns clocks, files and the mixer. The Piper clips the
  host plays are a LABELED STOPGAP (PARENA-native synthesis is the real work) -- these decisions do
  not depend on how the audio was produced.
- **`stdlib/eventstore/seqlock.prn`** — a real fix for a real, live bug (founder real-time,
  2026-08-25: root-caused a live PRRJECT_FATBABY press-release rendering with an unrelated NVIDIA
  8-K link to ~15 separate Go binaries all appending to the same `var/secwatch` event store with
  zero cross-process coordination -- confirmed live, one sequence number claimed by 5 different
  records from 2 processes). An OS-level `flock`-based advisory lock around the real
  read-sequence/increment/write/persist critical section in `FileStore.Append` -- the actual
  missing cross-process mutual exclusion an in-process `sync.Mutex` could never provide.

## ldap/ber — long-form BER length support added (2026-09-07)

Real addendum to the `ldap/ber` section above, from the same PARENA cybersecurity-primitives
thread that produced `pentest/x509` below: the original `read-ber-length`'s short-form-only v0
made any real X.509 certificate immediately unparseable (real certificate fields are essentially
always >127 bytes). Added `read-ber-length-ext`/`ber-header-size-ext` — the same short-form
decode plus long-form support for a 1- or 2-byte length count (values up to 65535, the real range
every field in a real X.509 cert or LDAP message this stdlib targets actually needs). Two new
`BerError` variants name the remaining real, honest v1 boundaries: `IndefiniteLengthUnsupported`
(the real BER "indefinite form," genuinely rare and forbidden outright in DER) and
`LongFormTooLong` (a 3+-byte count, i.e. a single field over 65535 bytes — no field either real
target format needs is ever that large). `test-ber` gained 4 new real assertions, hand-verified
against a genuine openssl-generated DER certificate's own actual long-form TLV bytes, not
synthetic ones. `make test`: 348/348, zero regressions.

## pentest/x509 — real X.509 certificate version + serialNumber extraction (2026-09-07)

Real, direct answer to the founder's own pasted cybersecurity-primitives proposal's item 4
("Structured Security Data Encoders — asn1 / dns / x509"). Checked reality first: `net/dns.prn`
already covers real DNS parsing, and `ldap/ber.prn` already had the real ASN.1/BER TLV foundation
X.509 needs — except its original short-form-only length decode made it useless against a real
certificate (see the `ldap/ber` addendum immediately above, fixed first, in the same pass).

Real, honest v0 boundary, named explicitly: NOT a general X.509 parser. Walks the real, fixed
outer `Certificate ::= SEQUENCE { tbsCertificate SEQUENCE { version [0] EXPLICIT INTEGER DEFAULT
v1, serialNumber INTEGER, ... }, ... }` shape and extracts exactly two real fields: `version`
(the real RFC 5280 encoded integer — 0=v1, 1=v2, 2=v3) and `serialNumber` (a real lowercase hex
string, matching `openssl x509 -serial`'s own convention modulo case). Both real DER shapes of
`version` are honestly handled: the explicit `[0]` wrapper present, and its real absence (DEFAULT
v1, correctly reported as version 0, not an error). Issuer/subject RDN decoding, validity-date
parsing, subjectPublicKeyInfo, extensions, and signature verification are real, separate, later
slices, named rather than silently unattempted. `X509Error` has 2 variants (`NotSequence`,
`Truncated`) — a real, narrow collapse of `ldap/ber`'s own 4-variant `BerError`, since every one
of its own failure boundaries means the same real thing to a caller here: "this v0 can't walk
past this length."

Found and reused a real, already-established compiler-limitation fix along the way:
`sip/sdp.prn`'s own `unbox-i32` pattern — a `match`-bound `Ok` payload's emitted C type is always
the generic `void *value` regardless of its real tracked `.prn`-level scalar type, so any real
arithmetic on a matched `I32` needs an explicit unboxing cast first (`sip/sdp.prn`/
`regex/pcre.prn`/`log/jsonl.prn`'s own unbox helpers are the direct precedent — this file adds its
own copy rather than a cross-module import, matching that established convention).

New `make test-pentest-x509` target, 3 real assertions against a genuine, actual DER certificate
(generated live via `openssl req -x509 -newkey rsa:2048 ...`, its own real version/serialNumber
independently cross-checked with `openssl x509 -noout -text -serial` before being embedded as the
test fixture — not hand-invented bytes): the real cert's version(v3=2)/serialNumber decode
correctly, a non-SEQUENCE buffer is honestly reported as `NotSequence` rather than mis-decoded,
and a hand-constructed DEFAULT-version certificate (no `[0]` wrapper) correctly reports version 0.
`make test`: 348/348, zero regressions.

Real, honest status against the founder's own full 4-item cybersecurity-primitives list, now that
this item and its `ldap/ber` prerequisite are done: packet capture (already real and shipped —
`pentest/pcap.prn`, `pentest/dot11.prn`, `pentest/scan.prn`); byte-stream/struct parsing (partially
covered — `net/wire.prn`'s own per-type helpers exist, but no fully general, declarative
struct-layout/`binparse` engine does; a real, smaller, still-open gap if wanted); native process/
system introspection (`process.prn` is real but scoped to fork+exec only — no `/proc` listing,
open-file-descriptor inspection, or ptrace; a genuine, unaddressed gap, not touched this pass);
structured security encoders (DNS and the ASN.1/BER foundation were already real; X.509 itself now
has its first real, narrow v0 here).

## net/rawsocket — real IP_HDRINCL raw-socket primitives (2026-09-07)

Real, direct answer to a follow-up founder proposal, same cybersecurity-primitives thread as
`pentest/x509` above: "Raw Socket Protocol Overrides (IP_HDRINCL): a primitive socket option that
tells the host operating system kernel: 'Do not auto-generate the IP header for this payload; the
PARENA standard library has manually crafted the raw bytes.'" Checked reality first: every real
socket primitive in this stdlib before this file (`net/tcp.prn`, `net/udp.prn`) lets the kernel
build the IP header — there was genuinely no way in PARENA to hand-craft one before this.

New real host glue in `runtime/parena_runtime.h` (`rawsocket_open_impl`/`rawsocket_hdrincl_impl`/
`rawsocket_sendto_impl`/`rawsocket_close_impl`), and `stdlib/net/rawsocket.prn` on top: `RawSocket`/
`RawSocketError`, `ipproto-icmp`/`ipproto-tcp`/`ipproto-raw` constants (real, portable IANA
protocol numbers), `raw-ip4-open` and `raw-hdrincl-enable` as two SEPARATE real primitives —
matching the founder's own framing ("a primitive socket option," not "always on") — plus a
`raw-ip4-open-hdrincl` convenience composing both for the overwhelmingly common real case, and
`raw-ip4-send`/`raw-ip4-close`. This file builds no packet bytes itself; a caller uses `net/
wire.prn`'s own byte-field helpers to construct the buffer handed to `raw-ip4-send` (a real,
general declarative struct/`binparse` layer remains a separate, still-open gap, named in the
`pentest/x509` section above).

Real, standing, unavoidable OS-level limitation named directly, not hidden: opening any
`SOCK_RAW` socket requires `CAP_NET_RAW` (root, or that specific Linux capability) on every real
POSIX kernel — no stdlib can lift that gate. `make test-net-rawsocket` / `tests/
test_net_rawsocket.c` follows `pentest/pcap.prn`'s own already-established convention exactly:
live-checks this sandbox's own actual privilege (`geteuid()`), asserts the real, deterministic
`PermissionDenied` outcome that privilege level genuinely produces (this fatbaby user has no
`CAP_NET_RAW` and no passwordless root — confirmed live), and also runs a privilege-independent
check (an invalid dest-ip string is rejected by `inet_pton` before any real send attempt,
regardless of privilege). The real success path (open+HDRINCL+send+close, including a real,
hand-crafted 20-byte IPv4 header + 8-byte ICMP echo payload) is written as real, structurally
complete code in the same test file, gated to run automatically the moment this executes with
real `CAP_NET_RAW`/root — not exercised by this sandbox's own current run, honestly labeled as
such rather than skipped silently. `make test`: 348/348, zero regressions.

## io/mmap — real, zero-copy memory-mapped file primitives (2026-09-07)

Real, direct answer to a follow-up founder proposal, same thread: "Raw Disk / Memory-Mapped File
Primitives (mmap): low-level memory map abstractions that treat massive raw memory dumps or
binary file streams directly as flat arrays in PARENA memory space." Checked reality first:
`io.prn`'s own `read-string` already reads a whole file, but via `read(2)` into one, real,
arena-allocated COPY — correct for an ordinary file, a real, needless double-hold-in-memory cost
for a genuinely massive dump. Nothing in this stdlib used real `mmap(2)` before this file.

New real host glue in `runtime/parena_runtime.h` (`mmap_open_impl`/`mmap_ptr_impl`/
`mmap_len_impl`/`mmap_close_impl`, a real, fixed 16-slot handle table — matching `pentest/
pcap.prn`'s own established "handle is a table index, never a raw host pointer exposed to
PARENA-side code" precedent, since PARENA's `I32` can't safely hold a real 64-bit pointer), and
`stdlib/io/mmap.prn` on top: `mmap-open`/`mmap-ptr`/`mmap-len`/`mmap-close`. The real, key design
point: `mmap-ptr` hands back the live-mapped bytes AS a `String` directly — genuinely zero-copy,
since `String` is already a real `char *` (`net/dns.prn`'s own established convention) — so every
existing String-based helper in this stdlib (`char-at`, `net/wire/raw-byte`, `ldap/ber`'s own TLV
walkers, `pentest/x509.prn`) works directly against the real, OS-paged mapped memory with zero
conversion. Real, honest, standing caveats named directly: the returned `String` becomes a real
dangling pointer the instant `mmap-close` runs (no region-lifetime enforcement of "used after
unmap" exists yet — deliberately NOT defended against by copying, since that would defeat the
entire point); `mmap-len` is `I32`-only (no `I64` yet), so a real file over ~2GB reports an
incorrect length; read-only (`PROT_READ`/`MAP_PRIVATE`) — a write-back mapping is real, separate,
unattempted v0 scope.

New `make test-io-mmap`, real assertions against an actual file on disk: real `mmap-len` matches
the real file's own actual size, `mmap-ptr`'s returned bytes are byte-exact and directly usable by
an ordinary String primitive (`char-at`) with zero conversion, plus real, honest failure paths
(nonexistent path, and a real empty file — `mmap(2)` itself rejects a zero-length mapping).
`make test`: 348/348, zero regressions.

## pentest/procmaps — real Linux /proc/[pid]/maps parser (2026-09-07)

Real, direct answer to the SAME follow-up founder proposal's second half: "... Structured Binary
System File Parsers: native primitives or layout structures to unpack active operating system
configurations (like Windows Registry hives or Linux /proc/ maps) rapidly." Checked reality first:
`process.prn`
is real but scoped to fork+exec only — no `/proc` reading anywhere in this stdlib before this.

Real, honest v0 scope, named explicitly: Linux `/proc/[pid]/maps` ONLY — a real TEXT format,
buildable and testable in this sandbox right now. Windows Registry hive parsing is real, separate,
deliberately deferred: a genuinely different, much larger binary format, and this sandbox has no
Windows host and no sample hive file to test against — building it now would mean untested,
guessed byte offsets, the same "hollow claim" `pentest/x509.prn`'s own header comment already
named as the thing to avoid.

Real, honest v1 boundary on `/proc/[pid]/maps` itself: every real address/offset/inode field in a
real 64-bit process's own maps output can exceed `I32`'s own 32-bit range (confirmed live against
this sandbox's own `/proc/self/maps`) — PARENA has no `I64` type yet, so every numeric-looking
field (`addr-range`, `offset`, `dev`, `inode`) is kept as its own exact hex/decimal TEXT
substring, never coerced to `I32`. Only the 4 real permission-bit characters (`rwxp`/`rwxs`) are
decoded into real `I32` booleans (`readable`/`writable`/`executable`/`shared`), since those are
genuinely small, fixed-width, zero-overflow-risk fields. `MapEntry`/`LineBounds` (an internal
flat-scratch struct holding every real field-boundary index, so `parse-maps-line` never nests
more than one real `let`/`if` deep) and `parse-maps-line`/`parse-maps` are the real, exported
surface.

New `make test-pentest-procmaps`, real assertions against a hand-verified real line, a real
anonymous mapping (no pathname), a real shared mapping, a real malformed-line rejection, AND —
the real headline — this test binary's OWN, actually-running `/proc/self/maps`, parsed end to end
live at test time (not a hand-invented fixture, since a real, currently-running process's own
maps output is always available). `make test`: 348/348, zero regressions.

## set — real hash-set primitives: intersect/union/difference (2026-09-07)

Real, direct answer to a follow-up founder proposal, same thread: "Set Theory and Set Convergence
Primitives (set) ... highly optimized hash-set primitives featuring lightning-fast standard set
logic: intersections (∩), unions (∪), and set differences (\) ... intersecting 500,000 known
malicious IP domains against 10,000,000 active firewall connections." Checked reality first:
`stdlib/map.prn` already designs a real open-addressing hash table shape, but it's generic
(`(Map K V)`) and, confirmed live via `parena build`, genuinely does not compile — VS0 has no real
generic-type monomorphization yet. This file borrows `map.prn`'s own real open-addressing DESIGN
(same probing strategy, same "table full, real caller resizes" v0 boundary) but hand-monomorphizes
it to a concrete `String` key, matching this session's own `net/rawsocket.prn`/`pentest/x509.prn`
precedent — the founder's own real use case (IOCs: domains, IPs) is exactly string-keyed.

Real hashing: FNV-1a (32-bit, offset basis 2166136261, prime 16777619) via linear probing, giving
real average O(1) `set-add!`/`set-contains?` — genuinely faster than a linear `Vec`-scan for any
set past a handful of elements. `set-intersect`/`set-union`/`set-difference` take two `StringSet`s
and return a new one, each sized to its own real, correct worst-case bound so the result can never
hit `Full` from the operation's own output.

Two real, found-live compiler gaps hit and fixed while building this, both new, both distinct from
every gap named earlier in this file:
- A bare negative integer literal used as a `loop` binding's own initial value infers as `double`
  (the same generic-numeric-default class `sip/sdp.prn`'s own `unbox-i32` comment already
  documents elsewhere), breaking `bit-xor` against it — fixed by routing the same literal through
  a real, explicitly `I32`-typed zero-arg function (`fnv-offset-basis`) instead of a bare literal.
- A plain `if` used as a NON-tail statement (followed by more statements in the same `do`)
  mis-emits as a raw C ternary, which breaks the instant either arm is a `void`-returning call
  paired with the other arm's `unit`/`NULL` ("ISO C forbids conditional expr with only one void
  side") — real, working fix used throughout this file: extract the conditional side-effect into
  its own small function whose entire body IS the `if` (its own real tail); VS0 correctly emits a
  real `if {} else {}` block for that exact shape (confirmed against `array.prn`'s own
  already-working code, never a ternary) — see `maybe-insert!`/`maybe-push-member!`/
  `maybe-add-member!`/`maybe-add-if-in!`/`maybe-add-if-not-in!`'s own header comments.
- A real, found-live RUNTIME bug (not a compile-time gap): FNV-1a's own `I32` hash can be
  negative (no unsigned type exists), and C's `%` preserves the dividend's own sign, so a negative
  hash mod'd directly against `capacity` produced a real negative bucket index — confirmed live
  via an actual SIGSEGV (`vec/get`'s own honest out-of-bounds `NULL` return, then dereferenced by
  `length`). Fixed by `bit-and`-masking the hash with `2147483647` (clearing the sign bit) before
  the `mod`.

New `make test-set`, real assertions matching the founder's own literal IOC use case: a small
"malicious domains" set intersected/unioned/differenced against a small "observed connections"
set, confirming the real, correct set-algebra results (2 real hits, 5 real deduplicated union
members, 1 real miss), plus a real, honest `Full`-on-a-saturated-1-slot-table boundary check.
`make test`: 348/348, zero regressions.

Real, honest status against the founder's own second (data-analysis) proposal list, now that this
item is done: hash-set primitives (done, this file); time-series rolling/resample windowing
(`DATAFRAME-ROLLING-001`, kanban #370, not started); Levenshtein/Hamming/Shannon-entropy string
metrics (`STRING-DISTANCE-ENTROPY-001`, kanban #372, not started); sparse CSR matrices
(`LINALG-SPARSE-001`, kanban #373, not started).

## linalg — real CSR (Compressed Sparse Row) sparse-matrix support (2026-09-08)

Real, direct answer to the founder's own pasted follow-up proposal: "Sparse Matrix Primitives
(linalg): Sparse matrix representations (like Compressed Sparse Row / CSR formats)... security
log graphs (matching 50,000 user accounts against 10,000 assets they log into) are mostly empty
connections. Representing this data as a traditional dense array breaks system memory." Kanban
`LINALG-SPARSE-001` (#373).

Real, found-live gap this pass had to work around FIRST: `linalg.prn`'s own header comment
already documented a real, NOT-yet-fixed bug — a `(loop [i 0] ...)`-style loop variable is
C-typed `double`, which silently corrupts the moment such a value is pushed into a `(Vec
I32)`-typed field (`vec/push!`'s own boxing picks `vec_box_f64`, a later typed read does `*(int
*)` on that 8-byte cell — real memory-level type confusion, reproduced live: a 3-element `(Vec
I32)` struct field populated from loop-variable pushes read back `0` instead of the real `2`).
CSR's own `col-indices`/`row-ptr` fields are exactly `(Vec I32)`, squarely on this work's own
critical path. Fixed with a real, scoped workaround (not the full cross-cutting loop-variable
type-inference fix, named separately as larger work): `as-i32`, a real, explicitly `I32`-typed
identity function every I32 value is routed through before being pushed/stored into an
`I32`-typed `Vec` — confirmed live this forces the correct `vec_box_i32` boxing, the same real
trick this session's own `set.prn`/`fnv-offset-basis` already used for the identical class of gap.

New: `CsrMatrix`/`SparseError`, `csr-from-coo` (real, standard COO→CSR conversion: count-per-row →
prefix-sum → scatter, matching scipy.sparse's own `coo_matrix.tocsr()` shape), `csr-nnz`,
`csr-get` (O(row-nnz) lookup), `csr-matvec` (real O(nnz) sparse matrix × dense vector — genuinely
the real point of CSR versus a dense array, per the founder's own example: 50,000×10,000 mostly-
empty connections is 500,000,000 dense cells versus however many real connections actually
exist). `x`/the result of `csr-matvec` are both plain `(Vec F64)`, not `NDArray` — real, honest
v0 boundary: `csr-to-dense` is NOT built in this pass, since `array/zeros`/`array/set!`'s own
`[i j]` index-Vec-literal construction hits the SAME underlying loop-variable bug from a
different, deeper code path (`g_veclit_helpers`), confirmed live to also crash at runtime (a real
`SIGFPE`) even after wrapping visible loop variables in `as-i32` — a real, separate, not-yet-
root-caused gap in `array.prn` itself, not papered over here with an unverified fix. Every CSR
function only ever touches flat `Vec` fields directly, so none of it is affected by that gap.

Real, separate, incidental fix along the way: `inverse`/`solve` (previously bare, body-less
`defn` declarations) compiled clean at the `parena build` level but had never actually been
gcc-verified as part of a whole-file build — doing so for the first time (to verify the new CSR
code) surfaced a real `-Werror=return-type` ("control reaches end of non-void function") and a
missing `LinalgError` type (referenced in both signatures, defined nowhere). Fixed with a new,
honest `LinalgError` (`NotImplemented`) and real `(Err NotImplemented)` bodies — not a fabricated
numeric result — so the file compiles as a whole; the actual Gauss-Jordan/LAPACK-binding
algorithm itself remains genuinely, honestly unwritten.

New `make test-linalg-sparse`, real assertions against a genuine 4×4 sparse matrix built from COO
triplets (a real empty row included), `csr-matvec` verified against a hand-computed real
matrix-vector product `[4, 7, 0, 12]`, plus real, honest `ShapeMismatch`/`IndexOutOfRange`
boundary checks. `make test`: 347/347, zero regressions.

## The real, cross-cutting loop-variable I32 boxing bug — FIXED (2026-09-08)

Founder: "can we fix the loop-variable I32 boxing bug?" — the gap this file's own `linalg`
section (2026-08-21, above) and several `base4/*` doc comments had documented as real, confirmed,
and "genuinely cross-cutting... not attempted."

Root cause: `NODE_NUMBER` always reported `"double"` for every numeric literal (VS0's own real
"no int/float distinction" simplification) — so a `loop`/`let` binding seeded from a whole-number
literal like `0` was C-typed `double`. Silently fine for arithmetic (C's own division/promotion
rules already ran on the real literal text regardless of this internal type string), but
`vec_push_`/`vec_set_at_`'s own scalar-boxing decision picks `vec_box_f64` the instant such a
value is pushed into an `I32`-typed `Vec`, while a later typed read does `*(int *)` on that same
8-byte cell — real memory-level corruption, confirmed live multiple times this session.

Real fix, two parts: (1) `NODE_NUMBER` now reports `"int"` for a literal with no `.`/`e`/`E` in
its own text. (2) A `let` binding (assigned exactly once) is immediately safe with just that; a
`loop` binding can be reassigned via `recur` on every iteration, so it additionally needs
`loop_body_int_safe()` — after every binding in a loop is known, walk the loop's own body
(mirroring `emit_loop_tail`'s real `if`/`cond`/`when`/`do`/`let`/`match` traversal, stopping at a
nested loop) and downgrade an `"int"`-typed binding back to `"double"` (today's pre-existing safe
default) unless EVERY real `recur` update for it also resolves to `"int"` — via the REAL
`emit_expr` type inference, not a separate, necessarily-incomplete hand-rolled recognizer (a
first draft using a narrow `+`/`-`/`*`-only check regressed `set.prn`'s own `fnv1a-hash`, which
updates its accumulator via `bit-xor`/`*`; reusing the real emitter fixed this by construction,
correctly recognizing bit ops, `mod`, and any known function call's own declared return type).

Verified: `base4/vector.prn`'s `dot` and `base4/matrix.prn`'s `matmul` — both had their own tests
asserting the CONFIRMED-buggy behavior as an explicit regression gate — now produce the real,
hand-traced correct values via the correct `int*` cast; both tests and both files' own doc
comments updated to match. `linalg.prn`'s own `array/set!`-based `matmul`/`transpose` remain
separately unverified — live-checked after this fix and still produce wrong numbers, meaning
`array.prn`'s own `[i j]` index-Vec-literal path (`g_veclit_helpers`) has at least one additional,
different bug beyond this one — a real, separate, deeper investigation, honestly not claimed
fixed here. `csr-*`'s own `as-i32` workaround (linalg.prn, above) and `set.prn`'s own identical
pattern are now technically redundant but left in place (harmless, already-correct, no need to
churn working code).

`make test`: 347/347 (2 pre-existing tests updated to assert the real, fixed behavior instead of
the bug — a literal now boxes via `vec_box_i32` not `vec_box_f64`; a loop's own result type now
correctly resolves to `int` not `double`). Every other real, buildable test target re-run clean —
zero regressions across the full test surface, self-host compiler tests included.

## Nexmon-targeting gap-fill: `pentest/wireless`, `net/l2socket`, `pentest/dot11` build side (2026-09-08)

Founder thread: "ok we want to target nexmon stack what stdlibs are missing from our hipster
version?" → a real, live-checked 6-point gap list (no monitor-mode/channel control, no general
ioctl primitive, no link-layer raw TX, no Radiotap/802.11 frame construction, no frame types
beyond Beacon parsing, no channel hopping) → "ok fill in the gaps". Three real primitives shipped
this pass, closing gaps #1, #3, and #4/#5 (a general ioctl primitive and channel hopping stay
real, separate, not-yet-built work).

**`pentest/wireless.prn`** — monitor-mode/managed-mode/channel control. Real, decisive finding
before writing anything: the PRIOR file was a dead stub — `Handshake`/`WirelessError` were never
defined and its one `#target` call named a host function that was never implemented anywhere
(confirmed via a direct `gcc` compile before touching it, not assumed). Replaced entirely.
Shells out to the real, standard `iw`/`ip link` CLI tools — the same real approach
`aircrack-ng`'s own `airmon-ng` uses — rather than hand-rolling nl80211 generic-netlink attribute
encoding, matching `pentest/scan.prn`'s own established "shell out to nmap" pragmatism.
`tools/pentest_wireless_host.c`: `iface_is_safe()` (alphanumeric + `-`/`_`/`.`, length-bounded to
real `IFNAMSIZ`=16, the same character-whitelist pattern as `pentest/scan.prn`'s own
`target_is_safe`), `set-monitor-mode`/`set-managed-mode` (`ip link down && iw ... set type ... &&
ip link up`), `set-channel` (`iw dev %s set channel %d`, range-checked `[1,196]` before any
shell-out). `iw` confirmed absent from this sandbox (`ip` present) — queued via
`sudo-queue/75-install-iw.sh` rather than installed directly (no root). Real, honest test scope:
this sandbox has no WiFi hardware, so a real chipset entering monitor mode is unverifiable here;
what IS verified live: the shell-injection guard rejects a malicious interface name before any
shell command line, and a genuinely nonexistent-but-safe interface name produces the real, live
`CommandFailed` via the real `ip`/`iw` exit code (the `ip link set <iface> down` step alone
already fails first for a nonexistent interface, so this is real plumbing, not blocked by `iw`'s
absence). `make test-pentest-wireless`: all real assertions pass.

**`net/l2socket.prn`** — `AF_PACKET`/`SOCK_RAW` link-layer raw socket, the genuinely different
LINK-layer complement to `net/rawsocket.prn`'s own network-layer (`IP_HDRINCL`) primitive; real
802.11 frame injection over a monitor interface needs this, not IPv4 raw sockets. `L2Socket`/
`L2Error` (`PermissionDenied`/`OpenFailed`/`InterfaceNotFound`/`BindFailed`/`SendFailed`);
`l2-open`/`l2-bind`/`l2-send`/`l2-close`. Host glue added to `runtime/parena_runtime.h` (guarded
`#if defined(__linux__)`, matching `net/rawsocket.prn`'s own real, standing Linux-only scope — no
BSD/macOS equivalent, that world uses BPF devices instead): `l2socket_open_impl`
(`socket(AF_PACKET, SOCK_RAW, htons(ETH_P_ALL))`), `l2socket_bind_impl` (`if_nametoindex(3)` +
`bind` against a real `sockaddr_ll`, returning a distinct `-2` for "no such interface" vs. `-1`
for a genuine bind failure), `l2socket_send_impl` (plain `send()` — a bound `AF_PACKET` socket
needs no per-call destination, unlike `rawsocket.prn`'s own `sendto`), `l2socket_close_impl`.
Real, honest test scope: this sandbox has `euid=1000`, no `CAP_NET_RAW`/root, so `l2-open`
deterministically exercises the real `PermissionDenied` path; `l2-bind`'s own `InterfaceNotFound`
path needs no privilege at all (`if_nametoindex` itself doesn't) and is exercised directly against
a real, deliberately-invalid interface name. `make test-net-l2socket`: all real assertions pass.

**`pentest/dot11.prn` build side** — the real, direct complement to this file's own existing
parse-only side (2026-09-04, above): `build-radiotap-header` (the real, minimal 8-byte
injection-ready header — version=0, pad=0, length=8 LE, present_flags=0, the same minimal shape
`aircrack-ng`'s own `osdep/radiotap/radiotap_iter.c` accepts for TX) and `build-deauth-frame` (a
real, spec-accurate 26-byte 802.11 Deauthentication frame — Frame Control `0xC0 0x00`
Management/Deauth, Duration, Address1/2/3, Sequence Control, Reason Code — the highest-value real
target this thread named, matching `aircrack-ng`'s own flagship `aireplay-ng --deauth` use case).
New `Dot11Error` (`InvalidMacAddress`), plus a real string→bytes MAC parser (`mac-string-valid?`,
`mac-byte-at`) — the reverse of this file's own pre-existing bytes→string `format-mac`/
`format-mac-from`, which only went one direction. Real, live-found bug caught and fixed before
shipping: a first draft built these buffers via nested `string/concat` (matching
`format-mac-from`'s own bytes→string recursive style) — `concat` is `strcpy`/`strcat` under the
hood, so it silently truncates at the first embedded zero byte, and a real Radiotap header/802.11
frame is mostly zero bytes (caught live via a direct byte dump: `build-radiotap-header` came back
truncated). Fixed by reusing `net/dns.prn`'s own already-established, exact-size `(alloc dest
String n)` + one real `inline-c` block indexing directly into the buffer — not a new pattern.
`make test-pentest-dot11`: extended with real byte-for-byte assertions on both new functions plus
a round-trip through the existing `parse-frame` (confirming a Deauth frame is correctly never
flagged as a beacon) — all pass; full `make test` re-confirmed clean (347/347).

## coreutils — a real PARENA-powered busybox, v0 (2026-09-08)

Founder real-time: "let's write our own parena powered busybox" — directly motivated by the same
session's EmilyOS/Alpine Raspberry Pi image work (`docs/PARENA_COREUTILS_NORTHSTAR.md`), where
Alpine's own real busybox `--install` trigger script is the one remaining privileged blocker
before a first bootable image. Same real "PARENA logic + a C host driver" architecture every
other real PARENA binary in this repo already uses (`turbogrep`, `editor-demo`, `parena-selfhost`
itself) — `tools/parenabusybox_host.c` provides `main()` and real busybox-style multi-call
dispatch (an `argv[0]` basename check, falling back to `parenabusybox <applet> ...` when invoked
under its own real name — the exact same dual-invocation convention real busybox itself uses),
real applet LOGIC lives in `stdlib/coreutils/*.prn`.

v0 ships 5 real applets: `echo` (`echo.prn`'s own `echo-line` — real string-joining logic, `-n`
flag handled in the host), `basename` (`basename.prn` — real, tail-recursive trailing-slash
strip + last-`/`-index scan + optional suffix strip, built from `string.prn`'s own existing
`char-at`/`substring` rather than reimplementing string scanning), `pwd` (`pwd.prn` — a real,
new `getcwd(3)` primitive, `coreutils_getcwd_impl` in `runtime/parena_runtime.h` rather than a
bare `inline-c` expression — a GNU statement-expression would be needed to declare a local buffer
inline, and this whole project's own S223-02 saga already confirmed that fails a real `-pedantic`
build), and `true`/`false` (deliberately trivial — the real, minimal proof multi-call dispatch
itself works before layering real logic on top).

Real, honest v0 boundary, named directly in the North Star doc: no `sh`/`mount`/`init` yet — the
three genuinely hard, load-bearing applets a real boot actually depends on, each a real, separate,
much larger undertaking. Also named directly: `NORTHSTAR_DISTRO.md`'s own existing "GNU tools
stay for load-bearing infrastructure" guidance is a real, deliberate tension with building
`init`/`sh`/`mount` replacements at all — not silently glossed over, and whether any of this ever
actually replaces Alpine's own real busybox in the shipped EmilyOS image stays an explicit,
later, founder-call decision, matching `turbogrep`/`turbosed`'s own "available, not default"
precedent.

New `make parenabusybox`/`test-parenabusybox` targets. Real end-to-end test coverage
(`tests/test_parenabusybox.c`) invokes the actual COMPILED binary via `popen`/`system` — both
call forms (`parenabusybox <applet>` AND a real symlink named after the applet, e.g. `/tmp/echo`,
matching how a real system actually uses busybox) — 12 real assertions, all pass. `make test`:
347/347, zero regressions.

## coreutils/sh — a real, minimal shell v0 (2026-09-08)

Founder real-time same day: "zsh etc build it prn," continuing `docs/PARENA_COREUTILS_NORTHSTAR.md`
Phase 3. Real, live audit before writing anything: this session's own already-built EmilyOS
Alpine rootfs's real `/etc/init.d/hostname`/`bootmisc` scripts use real shell functions,
`if`/`[ ]` conditionals, and `${var:-default}` parameter expansion — genuinely beyond a
"sequential commands" toy, so running those real scripts is explicitly NOT this pass's goal.

`stdlib/coreutils/sh.prn` ships real PARENA logic: `tokenize-line` (a real, quote-aware
word-splitter — quotes suppress `;`/whitespace splitting and are stripped from the output; `;`
is itself both a splitter and its own emitted token) and `expand-word` (real, minimal whole-word
`$VAR` expansion via a new `getenv(3)`-backed `raw-getenv` primitive — `coreutils_getenv_impl` in
`runtime/parena_runtime.h`, a dedicated helper rather than a bare `inline-c` expression, same
real S223-02-driven reason `coreutils_getcwd_impl` already is one). `tools/parenash_host.c` does
the real process management: a REPL loop (interactive `$ ` prompt on a real tty, silent
script-mode otherwise), `fork`/`execvp`/`waitpid`, and three real builtins that must run in the
PARENT process (`cd`, `export NAME=value`, `exit [code]`).

Real, live-found VS0 emitter gap, worked around directly in `tokenize-line` rather than fixed in
`src/emit.c`: a `loop` whose own terminal (non-`recur`) branch resolves to `Unit` produces an
invalid `void __loop_result_N` C local (confirmed live via a real `variable ... declared void`
gcc error) — fixed by giving the terminal branch a real, dummy `""` tail value instead (the
function's real result, `words`, is read from the enclosing `let`, never the loop's own value).

New `make parenash`/`test-parenash` targets. Real end-to-end test coverage
(`tests/test_parenash.c`) pipes real script text into the ACTUAL compiled binary via `popen` —
9 real assertions (quoting, `;`-sequencing, real `$VAR` expansion via `export`, all 3 builtins
including proving `cd` genuinely mutates the parent process's own cwd, and the standard `127`
"not found" exit code) — all pass. `make test`: 347/347, zero regressions. Real, honest v0
boundary: no pipes/redirection/functions/conditionals/job control/mid-word `$VAR` expansion —
a real, useful toy shell, not yet capable of running real OpenRC scripts.

## coreutils/sh Phase 3b — real if/then/else/fi conditionals (2026-09-08)

Same day, founder real-time "continue." Real, deliberate architecture choice: control-flow
recognition lives in `tools/parenash_host.c` as a plain recursive-descent walk
(`exec_range(words, start, end)`) over the already-tokenized word array, not in
`stdlib/coreutils/sh.prn` — PARENA's own real strength here is string/token processing, and
imperative branching fits the same C layer that already does process management. Recognizes a
single-level `if COND; then BRANCH1; [else BRANCH2;] fi` (COND/BRANCH1/BRANCH2 may themselves
contain further `;`-separated commands, handled by recursion); real, honest v0 boundary: no
`elif`, no nesting. Confirmed live that `test`/`[` already work via the plain `execvp` fallback
(real system binaries, not builtins) before shipping anything new for them.

Real, live-found bug caught and fixed before this shipped broken: a trailing `;` inside a
condition (the real, common `if false; then ...` shape) fed into an empty tail recursion whose
base case returns a fixed `0`, silently discarding the just-computed real exit status and always
taking the then-branch regardless of the condition's real result — confirmed live via
`if false; then echo yes; fi` wrongly printing `yes`. Fixed: a trailing `;` with nothing
meaningful after it now returns the already-computed status directly. 5 new real end-to-end
assertions (including one naming the exact bug just fixed) — all pass, alongside the original 9.
`make test`: 347/347, zero regressions.

## coreutils/sh — real `elif` + `${VAR:-default}` (2026-09-08, same day)

Founder: "keep working on Emily os busybox and all of that." `elif`: `exec_if_chain` in
`tools/parenash_host.c` treats a real `elif` identically to a fresh `if` (both find their own
`then`, then the nearest of `elif`/`else`/`fi`), recursing into itself when it finds another
`elif` — correctly shares the SAME outer `fi` (only one exists, closing the whole chain) rather
than searching for a second. Live-verified: taken/skipped elif branches, multi-elif chains
resolving to the first true condition, else-fallthrough, and code after the chain's own `fi`.

`${VAR:-default}`/`${VAR-default}`: real PARENA logic in `stdlib/coreutils/sh.prn` —
`find-dash-index` (real, tail-recursive scan for the first `-`, safe since POSIX variable names
never contain one) + `expand-param`. Real, honest, deliberate simplification: since `raw-getenv`
already can't distinguish "unset" from "set but empty," the plain `-` form is treated identically
to `:-` rather than silently claiming a POSIX distinction this shell can't make. Real, still not
attempted: `:=`/`:+`/`#`/`%` operators, nested `${...}` inside a default value (the real, live
`${wipe_tmp:=${WIPE_TMP:-no}}` shape this session's own audited `bootmisc` script actually uses).

9 new real end-to-end assertions (5 elif, 4 parameter expansion) — all pass alongside the
original 14. `make test`: 347/347, zero regressions.

## coreutils/sh — real functions + multi-line statements + bare assignment, validated against a real EmilyOS script (2026-09-08, same day)

Founder: "dooittt." Real architectural gap fixed FIRST: this shell used to execute one physical
line at a time — confirmed live via a real multi-line `if\nthen\n...\nfi` producing three
nonsensical "not found" errors. Fixed: `tokenize-line` treats a real newline exactly like `;`;
the host REPL loop accumulates lines into a growing buffer, re-tokenizing after each new line,
executing only once a real, honest heuristic (`is_balanced` — net `if`/`fi` and `{`/`}` counts)
confirms nothing is dangling. Named limitation: a literal `if`/`fi`/`{`/`}` word inside a quoted
string would confuse the count — checked live and confirmed not to affect this session's own two
audited real scripts.

Real shell functions: `NAME() { BODY }`, stored persistently (a real function table, since the
per-statement Arena gets freed after each statement), called through the exact same `exec_range`
every other construct uses, running in the calling process (never forked).

Real bare `NAME=value` assignment (no `export`): found live feeding the real, audited
`/etc/init.d/hostname` script into `parenash` — its first real line, `description="Sets the
hostname of the machine."`, was misreported as an unknown command. Fixed via the same real
`setenv` `export` already uses.

Real, live end-to-end validation: the actual `/etc/init.d/hostname` script now parses and defines
its own real `depend`/`start` functions with zero errors; invoking `start` runs its real `[ -s
... ]` test, `${hostname:-localhost}` fallback, and a real `hostname` command with real expanded
args — failing only on OpenRC's own `ebegin`/`eend` helpers (a real, separate, now precisely
named gap: a `source`/`.` builtin for OpenRC's own `functions.sh`).

8 new real end-to-end assertions (2 multi-line, 4 functions, 2 bare assignment) — all pass
alongside the original 23. `make test`: 347/347, zero regressions.

## coreutils/sh — real source/., comments, brace-on-own-line functions (2026-09-08, same day)

Founder: "continue emilyos+." `source`/`.`: reads a real file, tokenizes it whole, runs it
through the exact same `exec_range` everything else uses, in-process (never forked) so
assignments/functions persist. Attempted the real target this was for — OpenRC's own
`/lib/rc/sh/functions.sh` — and found, by reading it directly: it needs `$((arithmetic))`,
`case`/`esac`, `local`, and `eval`, none of which this shell has yet.

Real `#` comments: found live immediately while testing `source` against a real script — every
comment line was executed as a bogus `#: not found` command (prior testing always manually
stripped comments, masking the gap). Fixed in `tokenize-line`: `#` is a comment only at a real
word boundary (mid-word `foo#bar` stays literal).

Real brace-on-its-own-line functions (`name()\n{...}`): fixing comments exposed this real, second
gap in the same file. Two real, distinct causes fixed: `func_def_brace_index` now tolerates one
optional `;` between the `()` word and `{`; and a subtler bug in the REPL's own `is_balanced`
heuristic — `NAME()` alone looked "complete" (zero unmatched if/brace) and got executed as a
bogus command one statement too early, before the real `{` on the next line arrived. Fixed: a
trailing `NAME()`-shaped word now marks the buffer incomplete regardless of brace count.

8 new real end-to-end assertions (3 comments, 3 source, 1 brace-on-own-line) — all pass alongside
the original 32. `make test`: 347/347, zero regressions. Real, honest conclusion: this shell can
source real files, define/call real functions in either brace style, and ignore real comments —
but running OpenRC's own real functions.sh end-to-end still needs arithmetic, case/esac, local,
and eval, each a real, separate, later phase.

## coreutils/sh — real case/esac pattern matching (2026-09-08, same day)

Founder: "dooitttt." Real `case WORD in PAT) CMDS ;; esac`, matching real POSIX shell glob syntax
via the real, already-correct `fnmatch(3)` (no hand-rolled glob engine) — needed no new tokenizer
support: a clause's `PATTERN)` shape is already one word, and `;;` already tokenizes as two
literal `;` tokens back to back. Real pipe-alternation (`yes|true|on)`). Runs only the FIRST
matching clause through the exact same `exec_range` everything else uses; `is_balanced` extended
to track `case`/`esac` depth too.

6 real end-to-end assertions (exact match, no-match, real glob pattern in the exact style
functions.sh uses, pipe-alternation, `*` fallback, code after `esac`), all pass alongside the
original 40. `make test`: 347/347, zero regressions.

Real, honest further finding: `case`/`esac` alone does NOT make `functions.sh`'s own `yesno()`
work — it also needs `&&`/`||`, positional parameters (`$1`), a real `return` builtin (distinct
from `exit`, which kills the whole process), plus the already-named `local`/`eval`. A real,
necessary, independently-useful piece, never claimed sufficient alone.

## hw/serial — real UART/Serial primitives, Phase 1 of the Arduino-equivalent stdlib (2026-09-09)

Real implementation of `docs/UART_SERIAL_NORTHSTAR.md`'s Phase 1 plan (kanban cards HW-001/
HW-003). New `runtime/parena_runtime.h` host glue closes the one genuinely new gap that doc
named: opening `/dev/ttyUSB0` with a bare `open()` lands in canonical/echoing mode at whatever
baud the device was last left at, not the raw 8N1 framing and specific baud rate a real
Arduino-class board needs. `serial_configure_impl(fd, baud)` runs the real
`tcgetattr`/`cfmakeraw`/`cfsetispeed`/`cfsetospeed`/`tcsetattr` sequence against the fd right
after `serial_raw_open_impl` opens it (a small 9600/115200 v0 lookup table, matching the doc's
own named boundary). New `stdlib/hw/serial.prn` wraps this into `serial-open`/`-read`/`-write`/
`-close` over `SerialPort`/`SerialError`, the same raw-primitive-plus-`Result`-boxing shape
`net/tcp.prn`/`pty.prn` already established.

Two real, deliberate departures from the NORTHSTAR doc's own rough API sketch, found while
actually implementing it rather than transcribing it verbatim: `serial-read` is a non-blocking,
`poll(2)`-gated read from the start — a direct reuse of `pty-poll-read`'s own proven technique —
rather than the blocking read-until-close shape `tcp-read`/the original `pty-read` use, since a
real connected microcontroller never closes its side of the link and a blocking read would hang
forever waiting for an EOF that isn't coming (the exact bug class `pty-poll-read` already found
and fixed once for a long-lived interactive shell — applied here up front instead of
re-discovering it live against real hardware later). `serial-close` is `Result`-boxed (a new,
honest `CloseFailed` variant on `SerialError`), matching `tcp-close`/`pty-close`'s own
established convention instead of the sketch's bare-`Unit` shape.

New `make test-serial` target, 13 real end-to-end assertions against a genuine BSD pty pair — a
real termios-configurable tty device standing in for the physical USB-serial hardware this
sandbox doesn't have: real open+configure at 9600 baud, real non-blocking round-trip reads/
writes in both directions, a real idle-read wall-clock non-blocking proof, and honest failures
on an unsupported v0 baud rate (4800) and a nonexistent device path. `make test`: 347/347, zero
regressions.

Real, honest, not done: Phase 2 (a real Arduino echo-sketch round trip over actual hardware)
remains genuinely blocked — no physical USB-serial device in this sandbox, the same limitation
class `pentest/pcap.prn`'s own no-`CAP_NET_RAW` gap already names. SPI (the Adafruit Feather's
own likely radio-module bus) stays real, separate, unscoped, exactly as the NORTHSTAR doc says.

## hw/spi — real SPI primitives, answering UART's own named-out-of-scope gap (2026-09-09, same day)

Real, direct follow-up to `hw/serial`'s own header comment, which named the Adafruit Feather's
likely RFM9x LoRa radio module as SPI, not UART, and explicitly left it unscoped. Full design
record in `docs/SPI_NORTHSTAR.md`. New `runtime/parena_runtime.h` host glue over Linux's real
`spidev(4)` userspace API — `spi_open_impl` (open + `SPI_IOC_WR_MODE`/`SPI_IOC_WR_BITS_PER_WORD`/
`SPI_IOC_WR_MAX_SPEED_HZ`, rolling back the fd on any configure failure) and `spi_transfer_impl`
(`SPI_IOC_MESSAGE`, a real full-duplex transfer). New `stdlib/hw/spi.prn` wraps it as
`spi-open`/`spi-transfer`/`spi-close` over `SpiDevice`/`SpiError`. Its own guard is a top-level
`#if defined(__linux__)`, NOT nested inside the file's shared `#ifndef _WIN32` block the way
`net/tcp.prn`/`pty.prn`/`hw/serial.prn` are — spidev is Linux-only even among POSIX systems (no
macOS/BSD equivalent), so those three files' own POSIX-wide guard would be wrong here; a real,
honest stub covers Windows/macOS/BSD alike.

Real, structural departure from `hw/serial.prn`/`net/tcp.prn`/`pty.prn`'s own `-read`/`-write`
pair, not an oversight: SPI is synchronous and full-duplex — one real transfer clocks bytes out
and in on the same clock edges, so there's only one real operation, `spi-transfer`, not a
read/write pair. Two real, honestly-named limitations found while implementing this (see
`SPI_NORTHSTAR.md` for the full reasoning): every String-based host primitive in this runtime is
NUL-terminated-C-string-shaped, so a payload needing an embedded `0x00` byte (a real, ordinary
case for SPI register addressing — the RFM9x's own `RegFifo` IS address `0x00`) cannot round-trip
through it today; and a failed transfer ioctl isn't distinguished from "the device returned all
zeros," the same coarser-signal judgment `tcp-read`/`pty-read`/`serial-read` already make.

New `make test-spi` target, 9 real assertions scoped to what's genuinely testable with no real
SPI controller in this sandbox and no fakeable pty-style stand-in for one (unlike `hw/serial`'s
own pty-based test): real open failures against a nonexistent path and a real-but-wrong-type
device file (`/dev/null`, proving the configure-then-rollback-on-failure path actually runs), a
direct `spi_transfer_impl` call against a non-SPI fd proving it returns a real zeroed buffer
rather than crashing or returning garbage, and real close success/failure. `make test`: 347/347,
zero regressions. Real, honest, not done: an actual hardware round-trip against a real SPI
device remains genuinely blocked, same limitation class as `UART_SERIAL_NORTHSTAR.md`'s own
Phase 2.

## hw/i2c — real I2C primitives, third real bus in the same day (2026-09-09)

Real, direct continuation of the same hardware-interfaces thread as `hw/serial`/`hw/spi`. Full
design record in `docs/I2C_NORTHSTAR.md`. New `runtime/parena_runtime.h` host glue over Linux's
real `i2c-dev(4)` API — `i2c_open_impl` (open + `ioctl(fd, I2C_SLAVE, addr)` to fix the target
device address for the fd's lifetime, rolling back on failure) and plain `read()`/`write()`
afterward (`i2c_read_impl`/`i2c_write_impl`) — no transfer-struct ioctl needed the way SPI's
`SPI_IOC_MESSAGE` was. New `stdlib/hw/i2c.prn` wraps it as `i2c-open`/`i2c-read`/`i2c-write`/
`i2c-close` over `I2cDevice`/`I2cError`, its own top-level `#if defined(__linux__)` guard
matching `hw/spi.prn`'s own precedent (i2c-dev is Linux-only too).

Real, structural distinction from `hw/spi.prn`, not an inconsistency: I2C is addressed and
half-duplex-per-direction (write a register address, then separately read a value), much closer
to `hw/serial.prn`'s/`net/tcp.prn`'s own `-read`/`-write` shape than SPI's necessarily-
simultaneous `-transfer` — a correct shape match to the bus, not an arbitrary API choice.
`i2c-read` takes an explicit length (unlike `serial-read`'s poll-gated "whatever's available"),
matching how a real I2C read actually works.

Real, found-live testing distinction from SPI: this box has a real, functioning I2C controller
(`i2c_i801`, `/dev/i2c-0`) — unlike SPI, where no controller exists at all. Deliberately not
opened or probed anywhere in this work: it's root-owned and a real SMBus commonly carries real
system battery/thermal/RAM-SPD traffic, a real risk not worth taking for this stdlib pass. What
WAS honestly testable: i2c-dev's actual data-transfer path is plain POSIX `read()`/`write()` with
no ioctl involved, so `make test-i2c`'s 14 real assertions include a genuine byte-perfect
round-trip and real short-read handling against a real temp file fd — stronger real coverage
than SPI's own ioctl-gated transfer could offer, alongside the same class of honest open-failure
tests. `make test`: 347/347, zero regressions. Same write-side embedded-NUL limitation as
`hw/spi.prn`/`hw/serial.prn` carries forward, unfixed for the same real, named reason.

## bytes — a real, second core-language base type, closing the embedded-NUL gap 3 stdlib files named (2026-09-09, same day)

Real, direct follow-up to the same-day `hw/spi`/`hw/i2c` sections above, both of which found and
named the same real gap: every raw host primitive that speaks `String` treats it as a
NUL-terminated C string, so a binary payload with an ordinary embedded `0x00` byte (an SPI/I2C
register address of `0x00` is completely normal) silently truncates. Full investigation and design
record in `docs/BYTES_NORTHSTAR.md` — written AFTER the investigation that proved it tractable,
not before, since it overturned an initial assumption that this would need a large,
multi-subsystem compiler change.

Real, checked-not-assumed finding: `stdlib/vec.prn`'s own `(Raw T)`-based design does not compile
against the real compiler at all (`"unsupported return type form"`) — `compress/lz4.prn`'s own
header comment pointing to it as "the real, existing precedent" is stale; the `Vec` that actually
works is a separate, hand-written, fully built-in runtime type. That distinction is what made
`Bytes` tractable as a small, additive change rather than a `Vec`-scale one: `Vec`'s own real
complexity comes from being generic over element type, which a fixed-always-a-byte buffer doesn't
need — `Bytes` is structurally closer to `String`/`Arena`'s own simple, non-generic base-type
shape. New `resolve_base_type_name` entry in `src/emit.c` (plus two more allowlists found only by
actually testing: `emit_defn`'s own parameter-type table and `resolve_param_prototype_type`'s
forward-declaration table) is the entire real compiler change — `ensure_box_helper` needed zero
`Bytes`-specific code, confirmed by reading it directly before writing anything: it already boxes
any non-pointer C type string generically, the same path real `defstruct` types already use.

New `runtime/parena_runtime.h` `Bytes` struct (`unsigned char *data; int len;`) plus
`bytes_alloc_impl`/`bytes_len_impl`/`bytes_get_impl`/`bytes_set_impl`/`bytes_from_string_impl`/
`bytes_to_string_lossy_impl`. Real, live bug found and fixed while implementing, not just
designing (caught by actually gcc-compiling, not by trusting `parena build`'s own success): a
first draft omitted the `_impl` suffix, reasoning by (wrong) analogy to `arena_alloc`/`vec_new` —
`stdlib/bytes.prn`'s own `bytes-alloc` mangles to the bare C name `bytes_alloc`, colliding with
the runtime primitive of the identical name (the exact class `net/tcp.prn`/`pty.prn`'s own header
comments already document and the exact reason those files' own runtime primitives all carry
`_impl`). Fixed by renaming every runtime `Bytes` function the same way.

New `stdlib/bytes.prn`: `bytes-alloc`/`bytes-len`/`bytes-get`/`bytes-set!`/`bytes-from-string`/
`bytes-to-string-lossy`. `make test-bytes`: 18 real assertions, including a genuine embedded-`0x00`
survives-with-length-intact proof (the entire real point of this type), honest out-of-bounds
handling matching `vec-get`/`vec-set-at!`'s own convention, and both real, honestly-named `String`
interop boundaries (`bytes-from-string` inherits a C string literal's own pre-existing truncation;
`bytes-to-string-lossy` truncates on the way back out, named plainly in its own function name).
`make test`: 347/347, checked repeatedly through the compiler-change process, zero regressions.

Real, honest, not done: no retrofit of `hw/spi.prn`'s `spi-transfer`/`hw/i2c.prn`'s
`i2c-read`/`i2c-write`/`hw/serial.prn`'s `serial-read`/`serial-write` to a real `Bytes`-based
sibling function happened in this pass — the core gap is closed, the hardware-facing consumers of
it are real, separate, additive follow-up work, named explicitly rather than assumed solved.

## hw/spi, hw/i2c, hw/serial — real Bytes-based siblings, Phase 2 of the same-day retrofit (2026-09-09, same day)

Real completion of the "Phase 2 — not started" item `docs/BYTES_NORTHSTAR.md` named the moment
`Bytes` itself shipped: retrofitting the three hardware modules that found and named the
embedded-NUL gap with real, additive siblings built on the new `Bytes` type. Real, deliberate
design choice, named directly: every existing `String`-based function (`spi-transfer`,
`i2c-read`/`i2c-write`, `serial-read`/`serial-write`) is **unchanged** — these are new sibling
functions (`spi-transfer-bytes`, `i2c-read-bytes`/`i2c-write-bytes`,
`serial-read-bytes`/`serial-write-bytes`), not breaking replacements, exactly as that doc said
this retrofit would be.

New `runtime/parena_runtime.h` primitives mirror each existing `*_impl` function's real mechanics
exactly (identical ioctl/poll/read/write logic), differing only in using `Bytes`'s own explicit
length instead of `strlen`: `spi_transfer_bytes_impl` (same full-duplex `SPI_IOC_MESSAGE` call,
`tx.len` instead of `strlen(tx)`), `i2c_read_bytes_impl`/`i2c_write_bytes_impl` (same plain
`read()`/`write()`, with `i2c_read_bytes_impl` reporting the real, actual short-read length via
`Bytes.len` rather than NUL-terminating), `serial_read_bytes_impl`/`serial_write_bytes_impl` (same
zero-timeout `poll()`-gated non-blocking technique). Each hardware module's own `.prn` file gained
one `raw-*-bytes` primitive and one public `*-bytes` wrapper per new function, `(import bytes)`
added, and the new names added to each file's own `export` list.

Real, byte-perfect end-to-end verification, not just compilation: `hw/serial.prn`'s own test
(`make test-serial`) round-trips a genuine embedded `0x00` byte through a REAL open pty device in
BOTH directions (`serial-write-bytes` device-side write confirmed byte-for-byte via a real
`read()` on the pty master; `serial-read-bytes` polls real device-side output into a `Bytes` whose
reported length is the real, full byte count, unaffected by the embedded zero) — proving what
`serial-write`/`serial-read`'s own `String`-based pair genuinely cannot do. `hw/i2c.prn`'s own test
(`make test-i2c`) does the identical real byte-perfect round trip via `i2c_write_bytes_impl`/
`i2c_read_bytes_impl` against a real temp file fd (i2c-dev's own data-transfer path is plain POSIX
I/O, needing no real hardware), plus a real short-read case proving the reported length reflects
what was actually read even with an embedded zero in the middle. `hw/spi.prn`'s own test
(`make test-spi`) is scoped to what's honestly possible with no real spidev controller in this
sandbox — `spi_transfer_bytes_impl` called directly against a non-SPI fd, proving it returns a
buffer of the exact requested length (not truncated by its own embedded-zero tx payload) and
zeroes its receive buffer on ioctl failure, same discipline the original `spi_transfer_impl` test
already established.

`make test`: 347/347 throughout, zero regressions (no compiler changes in this pass — purely
additive runtime + stdlib work, unlike `Bytes` itself).

## reflux — real cross-mod pub/sub, ECOWAR's REFLUX (2026-09-11)

Founder real-time (ECOWAR): "have the spawning in hostiles be a mod too with cross mod pub sub
communications (THINK REDUX HOWEVER REDUX WORKS) call the mod itself REFLUX a mod that presents a
new layer of mod interface for cross mod communication - give it its own stdlib in PARENA."

Real, checked-first constraint: VS0 has no function pointers or closures anywhere in the current
emitter — a true Redux-style callback/subscriber-list dispatch table isn't buildable at the
language level today (see ECOWAR/docs/NORTHSTAR_LIVING_MAP.md's own "Mod event model, honestly"
section for the full accounting). What's real and shipped instead, and genuinely delivers
cross-mod pub/sub: a single, shared, append-only action log any mod can DISPATCH into and any
other mod can independently POLL from — the same "shared log, not push callbacks" shape
`packages/livingmap/living_map_events.h` (ECOWAR) already proved out for one subsystem,
generalized here into a real, standalone, cross-mod, cross-GAME primitive with zero dependency on
any one game.

`stdlib/reflux/reflux.prn`: 6 real, thin `#target`/inline-c functions --
`reflux-dispatch(action-type, a, b, c)` (a real trigger call) and 5 real scalar accessors
(`reflux-log-size`, `reflux-action-type-at`/`-a-at`/`-b-at`/`-c-at`) -- every one a plain FFI call
into a real host runtime (ECOWAR's own `packages/simulation/reflux_runtime.c`, arena-scoped for
now since ECOWAR is REFLUX's only real consumer today; extracting a fully game-agnostic runtime is
real, cheap, later work once a second consumer wants it).

Real naming collision found and fixed while shipping this: the PARENA-mangled function names
`reflux_dispatch`/`reflux_log_size` collided with the runtime's own originally-planned generic C
API names. Renamed the runtime's own internal functions (`reflux_log_dispatch`/
`reflux_log_length`) rather than the PARENA-facing ones -- the mod's own exported names are the
ones every other mod actually calls by convention.

First real dispatcher/subscriber pair, shipped same day: ECOWAR's `redgarden/bloodflower_mod.prn`
(dispatches `REFLUX_ACTION_BLOODFLOWER_TRIGGERED` on its own real moon-zenith event, unchanged
original behavior preserved) and a brand-new `ecowar/bloodflower_hostile_spawner_mod.prn` (polls
for it, reacts by spawning real hostile creeps) -- the two mods never import, include, or call
each other; the only real connection is the shared REFLUX log. Live-verified end to end through a
full real day/night cycle. Full ECOWAR test suite green (3189 assertions).

**`:llvm` key added (2026-09-29, EDGE.GAME S584 cont.)** -- founder real-time: "make sure we are
using REFLUX for the pub sub" (for EDGE.GAME's own relay server, being rebuilt off Node onto real
PARENA). Every function in this file was already pure I32/Unit scalar, so reaching PARENA's new
LLVM target (`docs/LLVM_BACKEND_NORTHSTAR.md`'s own new `#target {:llvm ...}` FFI hatch section)
needed zero redesign -- just a second `:llvm` key alongside each function's existing `:c` one,
plus 6 new `(llvm-extern "declare ...")` lines at the top of the file for the same real
`reflux_host_*` functions the `:c` path already calls (each repo brings its own runtime
implementation + own action-type constants, same "own copy, own log" convention SHANKPIT's own
port already established -- see EDGE.GAME/`server/reflux_runtime.c` for that repo's own copy).
Real, verified: `parena build stdlib/reflux/reflux.prn` still succeeds on the C target, now also
succeeds on the LLVM target (`-o reflux.ll`), and the resulting IR was lowered via real `llc` and
linked into EDGE.GAME's own live, tested `build/edge_relay` binary.

**`reflux/reflux_local.prn` -- REFLUX with no host (2026-12-03, SURVIVAL)** -- founder real-time:
"have it work via reflux" then "parena first mods based dev" (making other players Tab targetable in
Hamr World, so a spell can be cast on them from the GUI). The shipped backend above is a call into the
host's log, and SURVIVAL's `survival.wasm` asserts it imports **nothing** (`build_shankpit460_wasm.sh`),
so that backend does not link there at all. Rather than hand-write the wiring in the page's JavaScript,
the core dependency was written in PARENA: the same six-function ABI
(`reflux-dispatch`, `reflux-log-size`, `reflux-action-{type,a,b,c}-at`) with the 64-entry ring buffer in
the module's own linear memory at `0xA0000` (free in the shankpit460 map: the game's tables end near
`0x90600`, the framebuffer starts at `0x100000`). A consumer picks a backend by choosing which file it
compiles and changes nothing else. First real pair: `sv_camera.prn` dispatches TARGET SET (type 40:
a = 1 a mob / 2 another hero / 0 none, b = id, c = engine slot) and `sv_ui.prn` polls it for what a
kit press, a macro's `<t>` and the host's named cast target -- the two mods never import each other.
`tests/shankpit_survival_target_test.mjs` (9).

## net/tcp-llvm -- raw listen/accept/close for the LLVM target (2026-09-29, EDGE.GAME S584 cont.)

Same real thread as reflux.prn's `:llvm` key above. `net/tcp.prn`'s own higher-level
`tcp-listen`/`tcp-accept`/`tcp-read`/`tcp-write`/`tcp-close` all use `String @ Region`/`Arena`
params and/or construct `Result`/struct values -- none of which `src/emit_llvm.c`'s v0 can express
(no Region/Arena parameter shape, no struct/enum construction, confirmed directly against
`emit_llvm_defn`'s own parameter-shape validation and `resolve_llvm_type`'s scalar-only type list).
Rather than teach the LLVM backend structs/Region/String-handling just to unblock three pure-fd
functions, `stdlib/net/tcp_llvm.prn` is a new, small, LLVM-target-only module with a deliberately
narrow real scope: `tcp-listen-raw(port) -> I32`, `tcp-accept-raw(listener-fd) -> I32`,
`tcp-close-raw(fd) -> I32` -- raw file descriptors in, raw file descriptors out, nothing else.
Reuses `net/tcp.prn`'s own real, already-working C impl functions
(`tcp_listen_impl`/`tcp_accept_impl`/`tcp_close_impl`, `runtime/parena_runtime.h`) via
`llvm-extern` declarations rather than reimplementing BSD socket syscalls a second time -- both
this file's `:llvm` bodies and `net/tcp.prn`'s own `:c` bodies call the exact same underlying C
functions, just through two different PARENA emitters' own FFI hatches. Real, honest, deliberate
boundary: actual byte I/O (reading/writing NDJSON lines) stays hand-written C in the consuming
host (EDGE.GAME's `server/relay_main.c`) -- the same "PARENA owns the scalar decision, hand-written
C owns raw buffer/syscall plumbing" split every other AVR/Java FFI island in this monorepo already
uses. Real, verified end to end: compiled through `parena build` -> real `llc
-mtriple=x86_64-pc-linux-gnu` -> real object code -> linked into EDGE.GAME's `build/edge_relay`,
which genuinely calls all three functions in its own live `make test-e2e` run (12/12 checks pass).

## net/unixsocket — real Unix domain stream socket primitives (2026-09-18, S498)

Founder real-time: "we need to put in PARENA primatives for MSSQL and double down on all the unix
socket stuff and raw socket stuff." Checked reality first: `net/tcp.prn`/`net/udp.prn` are
AF_INET-only, `net/rawsocket.prn`/`net/l2socket.prn` are AF_INET/AF_PACKET raw sockets —
genuinely zero AF_UNIX support existed anywhere in this stdlib before this file, a real, clean
gap, not a partial one.

New `stdlib/net/unixsocket.prn`: `unix-listen`/`unix-accept`/`unix-connect`/`unix-read`/
`unix-write`/`unix-close`, mirroring `net/tcp.prn`'s own already-established shape exactly (same
`-`-prefixed public-name convention avoiding the same real libc-identifier collision that file's
own header comment documents). Real, honest v0 boundary: `SOCK_STREAM` only (`SOCK_DGRAM` AF_UNIX
is a real, separate, not-yet-built v1 gap — a genuinely different send-to/recv-from API shape);
`unix-read` is one `recv(2)` call per invocation (same simple shape `net/udp.prn`'s own
`udp-recv-from` uses), not `net/tcp.prn`'s own HTTP-aware Content-Length-tracking read loop —
reusing that here would be actively wrong for a non-HTTP local-IPC payload.

Real bug found and fixed by this file's own end-to-end test, not a hypothetical: the first draft
of `unixsocket_listen_impl` tried to detect a STALE socket file (to safely `unlink` and retry
`bind`) by `connect()`-probing it — but if the path IS live, that probe itself creates a real,
completed connection sitting in the live listener's own `accept(2)` backlog, immediately
abandoned, corrupting real FIFO accept order for whatever process owns that listener. Caught live
by `tests/test_net_unixsocket.c`'s own "second listen on the same live path, then immediately
connect+accept+read/write in the same process" sequence — the real client's connection landed
BEHIND the abandoned probe connection in the queue, so `unix-accept` paired the "server" side with
the already-closed probe, and the real client's write was never read (empty string, not the real
payload). Fixed by removing the probe entirely: `bind(2)` either succeeds or reports
`AddressInUse`, honestly — no automatic stale-socket recovery. A caller that knows a path is stale
is responsible for `unlink`-ing it first, a real, named, deliberate v0 scope cut.

Full round trip live-verified (`make test-net-unixsocket`): listen, a correctly-rejected duplicate
listen on the same live path, connect, accept, full-duplex read/write both directions, close, plus
privilege-independent failure paths (no listener at a path, a path longer than
`sizeof(sockaddr_un.sun_path)`). Needs no `CAP_NET_RAW`/root — every assertion is a real, live,
unprivileged run, unlike `net/rawsocket.prn`/`net/l2socket.prn`'s own permission-gated tests.

## net/rawsocket + net/l2socket — real recv-side primitives added (2026-09-18, S498)

Same founder real-time trigger as `net/unixsocket` above: "double down on... raw socket stuff."
Both `net/rawsocket.prn` and `net/l2socket.prn` were real, deliberate WRITE-only primitives before
this pass (each file's own header comment said so explicitly) — a real, clean gap, not an
oversight, but one that blocked the obvious next real use case: a raw ICMP echo primitive reading
back its OWN echo reply, or a link-layer tool doing real request/response instead of pure
fire-and-forget injection. Distinct from `pentest/pcap.prn`'s own separate libpcap-based
promiscuous capture path (a different fd, a different real use case) — this is reading back on
the SAME socket you just sent from.

`raw-ip4-recv` (rawsocket.prn): new `RawSocketAddr` out-param struct (IP-only, no port — raw IP
has no port concept, so this deliberately does NOT reuse/import `net/udp.prn`'s own two-field
`SocketAddr`), new `RecvFailed` error variant, real host glue `rawsocket_recvfrom_impl` mirroring
`udp_recv_from_impl`'s own shape exactly (same real zero-length-datagram-vs-error ambiguity named
there, inherited honestly here too). Real, easy-to-miss asymmetry named in the runtime header
comment: `IP_HDRINCL` only ever affects OUTBOUND framing — a raw socket's inbound payload always
still includes the kernel-prepended IP header, even with HDRINCL enabled on send.

`l2-recv` (l2socket.prn): real host glue `l2socket_recv_impl`, simpler than the IPv4 case — a
bound `AF_PACKET` socket needs no per-call source address out-param (the raw frame bytes returned
already carry both MAC addresses in their own header).

Both privilege-gated the same way their own sibling send-side primitives already are (real
`CAP_NET_RAW`/root requirement, unavoidable on any POSIX/Linux kernel) — `tests/
test_net_rawsocket.c`/`tests/test_net_l2socket.c` each got one new, real, privilege-INdependent
assertion (an invalid fd's `recvfrom(2)`/`recv(2)` call always fails, checked directly against the
host impl, regardless of whether the rest of the test exercises the privileged success path).

## log/projector — real MSSQL primitive via `tsql` (2026-09-18, S498)

Founder real-time: "we need to put in PARENA primatives for MSSQL." `stdlib/log/projector.prn`
already had SQLite/MySQL/PostgreSQL projectors, each shelling out to that dialect's own real CLI
client rather than FFI-binding a per-dialect C ABI (a real, deliberate, already-committed
convention — see that file's own header comment) — MSSQL follows the same convention rather than
a new, heavier `libsybdb`/db-lib FFI bind (a real alternative, considered and rejected for
consistency with the other three).

`tsql` (FreeTDS's own real CLI, package `freetds-bin`) is the real MSSQL/TDS equivalent of
`sqlite3`/`mysql`/`psql` here. Real, load-bearing difference from the other three, not forced into
their identical shape: `tsql` has no `-e`/`-c` one-shot-SQL flag — SQL is piped via stdin, with a
literal `GO` line marking the T-SQL batch boundary. New `run-sql-via-stdin` is this file's own
second shared shell-invocation helper (`run-sql-via` assumes the SQL text is the CLI's own
trailing argument, which doesn't fit `tsql`'s stdin-piped shape at all). New
`events-table-ddl-mssql` is a real, separate DDL string, not a reuse of the shared
`events-table-ddl`: T-SQL has no `CREATE TABLE IF NOT EXISTS` at all (a genuine SQL-Server-specific
syntax gap the other three dialects don't share) — uses T-SQL's own real `IF OBJECT_ID(...) IS
NULL CREATE TABLE ...` idiom instead, with `VARCHAR(MAX)` (the real, current, correct SQL Server
type) in place of the deprecated `TEXT`.

New `tsql-connect-prefix` builds the real `tsql -S <server> -p <port> -U <user> -P <password> -D
<database>` command — genuinely needs real connection parameters threaded through (`project-mssql!`'s
own signature is honestly wider than its three siblings', since TDS has no local-socket/peer-auth
shortcut the way `sqlite3`/sometimes `psql`/`mysql` do), and, unlike `project-mysql!`/
`project-postgres!`'s own pre-existing, named, unfixed gap (their `database` argument isn't
shell-quoted), every one of `tsql-connect-prefix`'s own caller-controlled arguments (server, user,
password, database) IS individually `shell-single-quote`d — this function introduces genuinely
new caller-controlled shell arguments (user/password) that didn't exist in either sibling's own
signature, so leaving them unquoted here would be a real, NEW command-injection surface, not just
carrying forward an existing one.

Real, live verification status, same honest framing as MySQL/PostgreSQL's own pre-existing status
in this file: this sandbox has no real MSSQL/Sybase server reachable to connect to, so the actual
DDL+INSERT round trip against a live server is unverified. What IS real and live-verified: (1) the
exact SQL text (`events-table-ddl-mssql`, the shell-quoted connect command) is correct; (2) a real
stub-`tsql`-via-stdin round trip (`tests/test_log_projector.c`, same technique already established
for sqlite3/mysql) proves the real command shape — SQL piped via stdin with a trailing `GO`, not
passed as an argument; (3) obtained a real `tsql` binary in this sandbox WITHOUT root (`apt-get
download freetds-bin` + `dpkg-deb -x`, no install needed) and confirmed live that the real,
complete command against a genuinely unreachable host fails fast with a real "Connection refused"
in well under a second, never hangs — `sudo-queue/82-install-freetds-bin.sh` makes this a real,
permanent, system-wide install for future sessions.

## database/mssql-util — real T-SQL type-transpile primitives (2026-09-18, S499)

Founder real-time, precise engineering requirements handed off before logging off: "We need a
zero-copy data-type transpile layer written in PARENA to handle incoming MS SQL bytes before
duplicating them asynchronously" — the real next layer on top of S498's `project-mssql!`
(`log/projector.prn`, shells out to `tsql`) and the durable-queue/fanout work
(`PRRJECT_FATBABY`'s `RedisStreamConsumer`): once MSSQL data flows into a fanout pipeline,
whatever's on the OTHER end (Postgres/Oracle-shaped sinks) needs T-SQL's own type text converted,
not forwarded as-is.

Three real, well-known T-SQL-to-Postgres/Oracle friction points, matching the founder's own exact
spec — applied critically, not rubber-stamped (same discipline `LO/NORTHSTAR.md`'s own S208-01
review already established for a pasted spec):

- `mssql-uniqueidentifier-to-uuid`: strips a wrapping `{`/`}` (T-SQL's own literal `UNIQUEIDENTIFIER`
  syntax) when both are present — Postgres/Oracle's own UUID text form has no braces. A total
  function (never fails); an already-unbracketed or partially-bracketed input passes through
  unchanged.
- `mssql-datetime2-to-timestamp`: `DATETIME2` supports 7 fractional-second digits (100ns
  precision), Postgres/Oracle `TIMESTAMP` support 6 (microsecond) — truncates, deliberately never
  rounds (rounding could roll a value into the next second, a worse correctness surprise than a
  truncated-but-monotonic one). Total function; no fractional seconds or already ≤6 digits pass
  through unchanged.
- `mssql-bit-to-boolean-token`: one real, deliberate departure from the spec's own literal
  wording — `BIT` is genuinely tri-state (0/1/NULL) in SQL Server, so rather than silently
  defaulting anything-not-"1" to `FALSE` (a real, quiet correctness risk for the financial/SEC
  signal pipeline this ultimately feeds — Operational Health Is Not Optional,
  `THE_EMILY_WAY.md` Principle 15), a genuinely invalid value returns `(Result String
  MssqlTranspileError)`'s own `InvalidBitValue`, not a silent `FALSE`.

Real, deliberate, zero-`#target`/zero-FFI design: pure `string.prn`-only string manipulation, no
host glue at all — genuinely portable across every PARENA emission target in principle, though (as
already established for every other `let`/`Result`/`defenum`-using `.prn` file in this stdlib —
`k8s/scaling.prn` vs. `k8s/k8s.prn`'s own precedent) this specific file's use of `let`/`Result`
construction/`defenum` means it does NOT compile through `BURROW`'s own current v0 Go target yet —
a real, already-known boundary, not a new gap this file introduces.

"Zero-copy" honored in the sense this stdlib's own strings actually support (immutable
`String @ Region` values, no lower-level slice-view type exists to go beneath that — checked
directly): the common case (input already in the target shape) returns the SAME original String
value with zero allocation, live-verified via a direct pointer-identity assertion in
`tests/test_database_mssql_util.c`, not just a text-equality check.

8/8 real assertions pass (`make test-database-mssql-util`), including truncation-vs-rounding
correctness (a case where they'd disagree) and the honest-error-not-silent-FALSE behavior for BIT.

## edge_game/traffic_router — real routing decision logic for EDGE.GAME's cabinet hub (2026-09-29, S584)

`stdlib/edge_game/traffic_router.prn` — the arcade-cabinet hardware fan-out for EDGE.GAME: a
Windows PC (the game host) talks over USB-serial to a Raspberry Pi and an Arduino Nano, each
driving a different set of the cabinet's physical lights. `route-for-source`/`route-message`
decide WHERE a message should go (`RouteTarget`: `ToWindows`/`ToPi`/`ToNano`/`ToPiAndNano`) and do
no I/O at all — the actual serial writes are EDGE.GAME's own hand-written Windows C host's job,
since `hw/serial.prn` (this stdlib's real, shipped UART primitive) is POSIX-only and has no
Win32 COM-port story. Same real `k8s.prn`-vs-`scaling.prn` split this stdlib already established
elsewhere: keep the syscall-needing half hand-written, let PARENA own the pure decision logic.

Corrected from an initial pasted-tutorial draft before it reached the compiler at all: a flat
comma-separated param list (real syntax needs one paren pair per parameter), `Void` as a return
type (the real no-value type is `Unit` — `Void` appears zero times anywhere in this stdlib),
`(get msg source)` for struct field access (the real accessor is `(get-field msg :source)` — `get`
is the Map/BSTree lookup function, unrelated), `==` for equality (the real operator is bare `=`),
and `io/write-string` as a console-print call (it writes to an open `FileHandle` with an explicit
`dest : Arena @ Region`, real file I/O, not console output — this module does no I/O of its own).

One more found only by actually running the compiler: a zero-field `defenum` variant constructs as
a bare symbol (`ToWindows`), never a zero-arg call form (`(ToWindows)`) — checked directly in
`src/emit.c`: the call-form dispatch (`is_call_named`-style path around the `find_enum_variant`
lookup) only has branches for `field_count >= 1`, so a zero-arg call form silently falls through to
generic function-call emission and produces a real, if confusing, C compile error
(`implicit declaration of function 'ToWindows'`) rather than a clear PARENA-level one. Reproduced
with a minimal 2-function isolated test before touching this file; named here as a real, minor DX
rough edge (PARENA still correctly refuses the bad program, just late and unclearly), not filed as
a fix — out of scope for this module.

4/4 real assertions pass (`make test-traffic-router`), a real, hermetic, zero-hardware-dependency
test (this module is pure decision logic, unlike `hw/serial.prn`'s own real-pty-required tests) —
verified strict-clean (`-Wall -Wextra -pedantic -Werror`) on the emitted C, not just "it ran".

## The Java emitter's new `:java` FFI escape hatch + hw/usb-serial (2026-09-29)

Founder real-time, EDGE.GAME: "usb to serial code goes in parena" — directing that the Android
production arm's USB-serial code (see `EDGE.GAME/NORTHSTAR.md`'s own "Production topology"
section, added the same day) must be written in PARENA, not hand-rolled Kotlin, matching the same
decision-logic-in-PARENA split the Windows/Nano/Feather arm already follows.

Checked directly before writing anything: `src/emit_java.c` had **no FFI mechanism of any kind**
— no `#target` handling at all, only a hardcoded `MATH_PRIM_TABLE` for a handful of
`java.lang.Math` methods. Calling any real external Java API (Android's `UsbManager` or
anything else) was categorically impossible on this target before today, unlike the C emitter's
own long-standing `#target {:c (inline-c "...")}` hatch (`find_target_c_src`/`emit_target_defn`
in `src/emit.c`).

Fixed by adding the exact same real mechanism to the Java target: `find_target_java_src`/
`emit_target_java_defn` in `src/emit_java.c`, recognizing `#target {:java (inline-java "...")}`
as a function body — a `void` return emits the trusted-verbatim string as a bare statement (the
source supplies its own `;`, matching the C target's own convention), any other return type wraps
it as `return (...);`. 8 new real assertions in `tests/test_emit_java.c` (43/43 total pass),
including the honest failure case: a `#target` map with only a `:c` key (no `:java`) is a real,
named compile error, not a silent fallthrough.

`stdlib/hw/usb_serial.prn` is the first real consumer: `usb-serial-is-connected`/
`-write-byte`/`-read-byte` (real `:java` FFI calls against a static `UsbSerialBridge.port` field
the surrounding hand-written Android app sets after its own real, stateful permission/open
ceremony — that ceremony itself is genuinely inexpressible in this v0's scalar-only,
single-expression-body scope, the same real "PARENA owns decisions, a hand-written host owns
platform ceremony it can't express" split `client/hardware/win_serial.c` already follows on the
Windows arm) plus `usb-serial-baud-for-board` (a real, pure scalar decision, no FFI needed — the
same per-board baud table `docs/AVR_ARDUINO_NORTHSTAR.md` already established, needed again here
since the Feather's connection is dual-mode: USB to Windows or USB-OTG to Android).

Real, honest, narrow v0 scope: single bytes only (I32 0-255, or -1 for error/timeout), not a
byte-array transfer — this Java emitter has no array/Bytes parameter support at all yet. Real,
honest, NOT verified against the real Android SDK or the real `usb-serial-for-android` library
(this sandbox has neither — the same gap `SPIDERBEETLE`/`MJOLNIR` already name for every Android
build in this monorepo). Verified instead with a real, hand-written `UsbSerialBridge` stub
standing in for the real library's shape, compiled and run with a real JDK
(`/home/fatbaby/EINHORN_SURVIVAL/jdk25`, since this sandbox has no `javac` on `PATH`): the real
`parena build` CLI emits the expected `UsbSerial.java`, `javac` accepts it against the stub, and
8/8 hand-written assertions pass at runtime — proves the FFI plumbing end to end, not the real
Android library types.

## net/stream — incremental TCP/TLS client, winsock + BSD (2026-10-14, PELLEGRINO)

`stdlib/net/stream.prn` (host glue: `runtime/parena_runtime.h`, "net/stream" section). What `net/tcp`'s
read-to-EOF is not: *incremental* — a browser paints bytes as they land. Plain scalar returns (no
Result boxing), one stream at a time, 16 MiB static receive buffer (BSS — works under
`-DPARENA_NO_MALLOC`). Cross-platform: Linux/macOS (BSD sockets) and Windows (winsock2, link `-lws2_32`).

- `stream-connect host port` → fd or -1 (5 s connect deadline, monotonic and EINTR-safe; a refused
  connect fails at once on both BSD sockets and Winsock — Winsock signals it through `exceptfds`; DNS is
  blocking `getaddrinfo`; descriptors ≥ `FD_SETSIZE` are refused rather than overrun the `fd_set`).
- `stream-connect-tls host port` → handle or -1; **HTTPS** over mbedTLS, opt-in `-DPARENA_WITH_TLS`.
  Chain + hostname are always verified (no switch to disable). CA roots: `SSL_CERT_FILE` (an explicit
  override that cannot be read fails closed), else the system bundle, else `cacert.pem` next to the
  executable (Windows ships one; found via the UTF-16 module path, so any install directory works) —
  never the current directory. A TLS handle is **not** a raw
  descriptor: it is tagged and carries a per-session generation, so a closed or superseded handle can
  never alias a descriptor that reuses the number (`send`/`pull`/`close` on a stale handle return -1 and
  touch nothing); one TLS session at a time, a new connect invalidates the previous handle.
  The handshake runs against a wall-clock deadline (`PARENA_TLS_HANDSHAKE_MS`, 10 s) that a
  byte-dripping peer cannot stretch. `-DPARENA_TLS_STATIC_HEAP` makes mbedTLS allocate from one static
  buffer (`PARENA_TLS_HEAP_BYTES`, default 2 MiB; needs `MBEDTLS_MEMORY_BUFFER_ALLOC_C` +
  `MBEDTLS_PLATFORM_MEMORY` in the mbedTLS config) so a NO_MALLOC build stays heap-free.
- `stream-send` / `stream-pull` / `stream-close` work on either kind of handle. `stream-pull`: n>0 bytes
  appended, 0 nothing yet, -1 closed (TLS: an authenticated close_notify) or error, -2 buffer full,
  **-3 TLS stream ended without a close_notify** (TCP EOF, reset or alert — the body may be
  truncated; callers should say so rather than present it as complete). `stream-buf`/`stream-len`/`stream-reset`.
- `stream-tls-code` (1 connect, 2 handshake, 3 certificate rejected, 4 no CA bundle, 5 no TLS in this
  build), `stream-tls-error`, `stream-tls-page` (ready-made HTML), `stream-tls-info` ("TLSv1.3 <suite>"),
  `stream-tls-heap-peak` (needs `-DPARENA_TLS_HEAP_STATS` + `MBEDTLS_MEMORY_DEBUG`).
- `linebuf-*` (one static line-input buffer), `slot-get`/`slot-set` (1024 static int cells, `PARENA_SLOTS`), `cururl-*`.

- For HTTP/2 (2026-12-26): `stream-tls-offer-h2! 1` makes the next `stream-connect-tls` offer `h2` then `http/1.1` (ALPN; off by
  default, so an HTTP/1 caller is never answered in frames) and `stream-tls-alpn` is the server's pick, "" for none.
  `stream-send-bytes [fd src off n]` and `stream-pull-bytes [fd dst off n]` are binary-safe and leave the stream buffer alone.

Honest limits: blocking DNS and TLS handshake (10 s cap); one stream; TLS 1.3
session tickets are accepted and ignored (no resumption). Tests: `make test-net-stream` (hermetic
loopback), `make test-net-stream-tls` (local `openssl s_server`: trusted → response, untrusted /
wrong-host → code 3, unreadable bundle → code 4; plus stale/superseded handles, fd guards, a cwd
`cacert.pem` never trusted, exe-dir bundle used, truncation vs close_notify, handshake deadline vs a
silent and a dripping peer, a SIGALRM storm). `-DPARENA_TLS_SKIP_SYSTEM_BUNDLES` (tests / locked-down
builds) only narrows trust.



## image/store + net/stream banks (2026-10-15, PELLEGRINO `<img>`)

`(import image/store)` -- `img-store [rgba : Bytes, w, h] -> id | -1` copies decoded RGBA pixels into a static pool
(`PARENA_IMG_STORE_BYTES`, 8 MiB; at most 32 ids) so they outlive the arena `png-decode` ran in; `img-w`, `img-h`,
`img-px [id x y] -> 0xRRGGBB | -1` (transparent, alpha < 128, or out of range), `img-reset`. No blending.
`net/stream` additions: `stream-bank [b] -> old bank` selects what `stream-pull/buf/len/reset` act on (0 page,
default; 1 image bank, `PARENA_IMAGE_MAX` 2 MiB); `stream-copy-bytes [off dest] -> Bytes` is the binary-safe way to
get a response body out (a PNG contains NULs; `stream-buf` is a C string). Still one connection / one TLS session at
a time: fetch the sub-resource only after the page stream closed. Test: `make test-img-store`.

`net/stream` stylesheet store (2026-10-15, PELLEGRINO external `<link rel=stylesheet>` / `@import`): `css-append [off maxlen]
-> start | -1` copies the *selected* bank from byte `off` to its end (at most `maxlen` bytes, -1 = no limit; plus a
newline) into one static, NUL-terminated store (`PARENA_CSS_MAX`, 256 KiB, no malloc) and returns where the copy begins;
`css-buf` is the whole store as a `String` (offsets stay valid as it grows), `css-len` its length, `css-reset` empties
it. Needed because the image bank is reset by the next sub-resource fetch while stylesheet text must outlive it.
`PARENA_SLOTS` default 2048 -> 4096 (rule/ancestor/sheet/custom-property tables). Test: `make test-img-store`.

## net/quic_wire, net/h3_wire, crypto/quic_crypto, net/quic_tls, net/quic_client -- HTTP/3 (2026-10-15)

Built for PELLEGRINO (kanban #650-#654; Core Deps Are PARENA-First). Layering, bottom up:

| module | what | verified against |
|---|---|---|
| `net/quic_wire` | QUIC v1 varints, header fields, frame walk/build | RFC 9000 A.1, RFC 9001 A.2/A.3 |
| `net/h3_wire` | HTTP/3 frames, QPACK static codec + Huffman decode | RFC 7541, pylsqpack (both directions) |
| `crypto/quic_crypto` | HKDF-Expand-Label, Initial keys, nonce, header protection, packet protect/unprotect | RFC 9001 A.1, aioquic byte-for-byte |
| `net/quic_tls` | TLS 1.3 client messages + key schedule (one suite, x25519) | aioquic server (full handshake) |
| `net/quic_client` | non-blocking connection engine + HTTP/3 GET | aioquic server: loss, reorder, bad certs |

Build flags: `PARENA_WITH_QUIC_CRYPTO` (+ `PARENA_WITH_TLS` for certificate validation), link mbedcrypto/mbedx509 and `runtime/aead/monocypher.c`. Public API: `quic-connect(host, port, body-cap, timeout-ms, dest) -> conn`, `quic-pump(conn, host, path) -> 0 | 1 | <0`, then `quic-http-status`, `quic-body-off/-len`, `quic-headers-off/-len` (offsets into the conn block), `quic-close`. Status codes are documented at the top of `net/quic_client.prn`, along with everything deliberately not built. Tests: `make test-quic-wire test-h3-wire test-quic-crypto test-quic-client` (the last two need `MBEDTLS_DIR`/`MBEDTLS_LIB`; the last also python3 + aioquic + openssl).

## net/h2_wire, net/h2_client -- HTTP/2 (2026-12-26)

| module | what | verified against |
|---|---|---|
| `net/h2_wire` | HTTP/2 frames, HPACK with the dynamic table | RFC 7541 Appendix C, hostile blocks |
| `net/h2_client` | non-blocking GET client over `net/stream`: seven streams at once, each into its own stream bank | 200000 mutated conversations under ASan + UBSan; hyper-h2 over TLS |

`(h2-start! authority path user-agent accept dest)` on a connection whose `stream-tls-alpn` is "h2", then `(h2-pump! fd)` from the
frame loop: 0 nothing new, 1 something arrived, < 0 the connection is over. `(h2-stream-status 0)` is the page: 0 running, 1
complete, < 0 failed (codes and limits at the top of `net/h2_client.prn`). `(h2-request! ...)` asks for a sub-resource on the same
connection at any time and names it 1..6; `h2-release!` gives the place back. `(h2-next-page! ...)` puts the next page of the
same origin on the connection instead of opening another. Responses land as an HTTP/1.1 head and the body
behind it, as they arrive: the page in stream bank 0, stream s in bank s + 1. One connection, in the runtime's static regions;
GET only; no priorities. Build with `string bytes net/stream net/h3_wire
net/h2_wire net/h2_client` in that order. Tests: `make test-h2-wire test-h2-client` (the TLS half of the second needs
`MBEDTLS_DIR`/`MBEDTLS_LIB`, python3 + h2 and openssl).

## brawlpit -- BRAWLPIT, the platform fighter, as a wasm32 module + its generated page host (2026-10-16)

`stdlib/brawlpit/` (built by `scripts/build_brawlpit_wasm.sh`, concatenation order fixed there):

| file | what |
|---|---|
| `bp_mem.prn` | linear-memory map (CTL, G words, PLAYERS 8x512 B, TURNIPS, EDGEKO, STAGE, FIGHTERS, FONT, HATS 8x4 KB, FB 960x540x4 @0x100000, SPRITES 10x64 KB @0x300000), `gi/gf/pi/pf` accessors, int/float helpers |
| `bp_fields.prn` | GENERATED by `tools/bp_fields_gen.py` -- `p-x`/`set-p-x!`-style accessors over the 81-word player record (the last nine are per-fighter move-set state), plus turnips and KO effects |
| `bp_data.prn` | fighter table (characters.h, LAMPWING, and five from TYLER's hero bible: sixteen), the move table `move-of` (6 slots: 5 moves + the animation set) and `own-moveset?`, stage geometry FD / Timeline / TIPJAR with blast zones |
| `bp_phys1..3.prn` | `physics.h`: constants, respawn, `apply-knockback`, hit boxes, shield rework, platform collision, the shared duck move set, the ten original characters' specials (parity only), LAMPWING's own moves (`dispatch-lampwing-special`, the WING STRING, the glide, the lantern projectile), `dispatch-special-move`, `update-entity`, projectiles |
| `bp_sim.prn` | `local_game.h`: `sim-step`, `bot-think` (the C bot), `sim-init-match`, input |
| `bp_ai.prn` | CPU levels EASY / NORMAL / HARD (web-only, behind `g-ai-mode`; 0 = the C bot) |
| `bp_input.prn` | key table, gamepad slots, pointer, menu navigation with repeat, per-fighter input merge |
| `bp_draw.prn`, `bp_view.prn` | software renderer (rects, lines, circles, blend, 8x16 font text, RGBA blit) and the match view / HUD / camera |
| `bp_art_data.prn`, `bp_rig.prn` | the fighters' bodies: GENERATED pictures in parts (`tools/brawlpit_art/pack.py <sprites dir>`), and the puppet that poses them (`rig-player!`, `rig-poser!`, `rig-crown-x/y` for a hat) |
| `bp_kit.prn` | four specials a fighter (`kit-special!`), what they throw (styles 20-34), effects (`fx!`), `kit-name` |
| `bp_stage.prn` | the three places painted once a match (`sg-paint!`, kept at 0x510000), platforms, projectiles and effects drawn |
| `bp_ui.prn`, `bp_main.prn` | the game shell (title, select, match flow, pause, results, controls) and the exported host contract |
| `bp_host.prn` | **TS target**: the page host, compiled to TypeScript (`parena build bp_host.prn -o bp-host.ts`) |

Host contract (exports): `bp_init`, `bp_frame(t)`, `bp_key(id, down)`, `bp_blur`, `bp_pad(slot, lx, ly, rx, ry, lt, rt, buttons)`,
`bp_pad_gone`, `bp_pointer(x, y, down)`, `bp_fb_addr/w/h`, `bp_hat_addr/set`, `bp_sprite_addr/set`, `bp_hatname_addr`.
No malloc: nothing is allocated, nothing is freed; the linked module has no imports and an 8 MB memory with initial == maximum.
Physics parity with the C engine is bit-exact (`tests/brawlpit_parity_*`); the F32 backend is what makes that possible.
A fighter with a move set of its own is proven by behaviour, not by the table: `tests/brawlpit_fighters_test.mjs`. As a SHANKPIT
level (`bp_level.prn`) the roster is announced once per instance: REFLUX 1102 BP_CHARACTER_ADDED (a = fighter id) for each
fighter whose moves AND animation set differ from every other's (`own-moveset?`).
The equipped Hat Store hat is worn by default: `bp_hat_set(0, 1)` (slot 0 = the store hat) makes it player 1's hat unless the
player picked one by hand (`g-hat-touched`); `bp_host.prn` decodes curated hats' HTML-entity art (`&#127914;`) into a glyph and
fits its ink box onto the head, and falls back to a gold monogram so an equipped hat is never silently missing.

TypeScript target surface (`src/emit_ts.c`, 2026-10-16): see the `emit_ts.h` header comment; `(callback name)` passes a named
top-level defn as a closure, `(def ...)` state is what callbacks close over, `js/*` forms are the bridge.


## bedrockracers -- BEDROCK RACERS, a rocket-car ball game as a wasm32 module + its generated page host (2026-10-18)

`stdlib/bedrockracers/web/` (built by `scripts/build_bedrockracers_wasm.sh`, the file order is `MODULES`; `scripts/build_bedrockracers_web.sh`
adds the generated page host and a static `index.html`): the physics and the magnet rules, ON FIRE with a dynamic light table, the bots, a
z-buffered perspective software renderer (Gouraud and textured spans, a bilinear floor, near-plane clipping) into a 640x360 framebuffer, the HUD
and screens, and `br_host.prn` (PARENA -> TypeScript). No allocator, no imports, a fixed 8 MB. `br_fields.prn` is generated by
`tools/br_fields_gen.py`. Same shape as `brawlpit` above and shankpit460. See `stdlib/bedrockracers/README.md` for the file map, controls and
tests, `HANDOFF.md` for what is next, and the root `README.md` section for the honest status. Gate: `make test-bedrockracers`.

## forgedinface/citizen — a citizen's body and wardrobe as a total function of its persona (2026-11-03)

The population half of FORGEDINFACE. SHANKPIT's ambient citizens (`packages/simulation/citizen_life.c`)
already had five traits, a path and a secret; they had one shared box mannequin to wear it in. This
module is the other half: `cav-*` rules that turn (seed, slot, path, traits) into a body and a
wardrobe, with **no second source of randomness anywhere**, so the same citizen is the same person in
the lobby, on the server, in a replay and in a test — and its looks agree with how it plays.

Exports (all pure `I32` in, `I32` out; emitted to C and compiled `-Werror` by SHANKPIT's
`make test-citizen-avatar`):

| rule | what it answers |
|---|---|
| `cav-kit-count`, `cav-kit` | which of six shells a citizen is dressed from |
| `cav-sex-bias` | 0..1000 on the masc/fem continuum — ONE shared body, never two rigs |
| `cav-height-mm` | standing height, 1710 neutral ±120 across the continuum ±30 for bravery |
| `cav-bulk-permille` | what a life does to a torso: industry thickens, commerce thins, the path adds its signature |
| `cav-shoulder-permille` | the widest, most readable part of a low-poly silhouette — the strongest continuum signal (300 permille) |
| `cav-arm-permille`, `cav-leg-permille` | reach belongs to the duelist; the long legs belong to the endgame player |
| `cav-head-permille` | the one proportion nobody chooses |
| `cav-hue`, `cav-sat`, `cav-val` | a kit's hue anchor, coat and pants 14 degrees apart, the PATH's own accent colour |
| `cav-hsv` | real integer HSV→RGB (six 60-degree regions, linear ramps), `channel` 0/1/2 |

Design rules worth keeping:
- **Proportions are permille of the reference body** (SHANKPIT's Ronin Shell), so 1000 *is* the
  model that already exists and a neutral citizen regresses nothing.
- **Every product is bounded to int32.** `cav-hash` takes both inputs mod 4096 before multiplying,
  so no look depends on signed-overflow behaviour; that is what makes the same seed reproduce the
  same body on any compiler.
- **Clothes are HSV, not three hashed bytes.** Three independent hashes can never produce a
  wardrobe — a kit's coat, pants and accent are the same colour family at different saturations.
- **The coat does not move with the path; the accent does.** A wardrobe is the citizen's own, how it
  plays is what it puts on top. SOCIABILITY sets how loud the accent is, AMBITION how showy — the
  two traits a stranger can actually see.

Not here: faces, per-citizen animation, mesh emission for a body, and the zombie bodies.

## deadweight/citizen_policy — how the CITIZENS play DEADWEIGHT (2026-11-03)

The layer above `deadweight/card_rules.prn`: the two decisions the rules deliberately have no opinion
about, and nothing else.

| rule | what it answers |
|---|---|
| `cp-winrate-permille` | a citizen's record as a win rate, Laplace-smoothed: no record is an unknown 500, one win from one game is 666 |
| `cp-kind-identity` | the kind a path is built around (DUEL/ENDGAME Offense, CRAFT/TRADE Operations, IDLE Defense) |
| `cp-kind-answer` | the kind that beats a meta's dominant kind |
| `cp-deck-kind` | identity vs the answer, decided by WIN RATE against the META's share — a divided meta is not a meta |
| `cp-card-score` | one card's value to this seat this round, from facts the host resolved (kind/power/cost/legal) |
| `cp-pick` | the best card, first-maximal ties, and pass when nothing beats passing |
| `cp-deck-card` | the card for deck slot 0..15: the base line's three tiers of the current kind, plus three of the kind that answers it |

**Import-free on purpose.** The C emitter types an imported call's result as `void *`, so arithmetic
on `(card-kind x)` inside a `let` does not compile — and a policy that cannot do arithmetic is not a
policy. So the facts arrive as ARGUMENTS, from the same `card_rules` engine the host plays with,
which also means this file holds no second copy of a number. Fixing the emitter (propagate the
callee's declared return type across module boundaries) would let the obvious version compile; that
is a named next step in the consumer's report, not a workaround to celebrate.

Consumed by SHANKPIT (`make regen-dw-engine` -> `packages/simulation/dw_citizen_rules.c`), behind the
engine shim in `packages/simulation/dw_engine.*`.

## wasm/surface -- a wasm module's import/export surface, from the binary (2026-11-08)

`(import wasm/surface)` (depends on `bytes`). Reads sections 1 (types), 2 (imports), 3 (functions) and 7 (exports); all
others are skipped by size. Scalar API over the caller's `Bytes`: `ws-valid?`, `ws-import-count` / `-kind` /
`-module-off` / `-module-len` / `-field-off` / `-field-len` / `-sig` / `-func-count`, `ws-export-count` / `-kind` /
`-name-off` / `-name-len` / `-index` / `-sig`, `ws-sig-char`, `ws-sig-of`, `ws-name-is?`. Counts are -1 on a malformed
module. A signature is one I32: result in bits 0-2 (0 none, 1 i32, 2 i64, 3 f32, 4 f64), parameter count in bits 3-6,
parameter k in bits 7+3k (k < 8); -1 = not a function, -2 = not expressible (more than 8 params, more than one result,
v128/reference types). Consumers: SHANKPIT `packages/wasm_host` (bind-or-refuse at load) and `tools/wasm_surface_check`
(the level build's exact-surface assertion). Test: `make test-wasm-surface`. Deferred: memory64 limits, data/element
validation (the runtime's job), UTF-8 validation of names (compared as raw bytes on purpose).

## reflux/cursor -- REFLUX's absolute cursor (2026-11-08)

`reflux-total-dispatched`, `reflux-index-for-abs`, `reflux-oldest-abs` over the host's `reflux_host_*` of the same names
(`:c` and `:llvm`). Poll from a host-held absolute cursor: rows `[max(cursor, oldest), total)`, index each with
`reflux-index-for-abs`, read with `reflux.prn`'s `reflux-action-*-at`, hand `total` back. `reflux-log-size` saturates at the
ring's capacity and must not be used as a cursor. Separate from `reflux.prn` so hosts that link that file natively do not gain
undefined references. First consumer: `brawlpit/bp_level.prn`.

## reflux on World of Warcraft (2026-11-13)

`reflux.prn` and `cursor.prn` also carry a `:lua` key, which calls the global `RefluxHost` (`runtime/wow/reflux_host.lua`,
Lua 5.1, the same ring and cursor semantics as SHANKPIT's C host). `scripts/wow-package-refluxcore.sh` builds the `RefluxCore`
addon that every Collection addon depends on; the modules are reached as `RefluxCore.modules["reflux/reflux"]` and
`["reflux/cursor"]`. Test: `make test-reflux-wow`.

## brawlpit/bp_level -- BRAWLPIT as a SHANKPIT level (2026-11-08)

The level surface over the web engine (contract: SHANKPIT `docs/T0_LEVEL_WASM_CONTRACT.md`): `level-api/-enter/-poll/-tick/
-render/-exit/-seed/-key/-pointer/-blur/-fb-addr/-fb-w/-fb-h/-asset-addr/-asset-set/-lost-rows`. Built from
`stdlib/brawlpit/level.manifest` by `scripts/build_level_wasm.sh <manifest> <out.wasm>`, which any other level can reuse with
its own manifest. Test: `make test-level-wasm-build`.

## cutforge -- the video editor (2026-12-27)

LLVM native target only (addresses are offsets into `@parena_mem`; outside pointers are `String`). One namespace, built from
`stdlib/cutforge/MODULES` by `scripts/build_cutforge.sh`. In dependency order:

| file | what is in it |
|---|---|
| `cf_sys` | the memory map; pointers (`at`, `ptr+`, `load-ptr`, `store-ptr!`); SDL2 and libc by `llvm-extern`; files; UTF-8; a string builder |
| `cf_font_data` | generated (`tools/cf_font_gen.py`): Inter Medium and Bold, icons, as outlines |
| `cf_draw` | rectangles, round corners, `glyph` (signed-area rasteriser + cache), text, into whatever `surface!` named |
| `cf_jpeg`, `cf_png` | `jpg-decode`, `jpg-encode`, `png-decode`: into and out of a frame slot |
| `cf_media` | `media-open`, `frame-get` (the picture of a file at a time), `sound-get!` (48 kHz stereo from any rate), `blit` (scale, YUV to RGB, turn), AVI and WAV readers, thumbnails, sound outlines |
| `cf_win` / `cf_posix` | Media Foundation, the file dialogs, the command line / the same names answering "not here" |
| `cf_proj` | the project record, every edit, undo, the `.cut` file (plain text, ticks of 1/600 s) |
| `cf_comp` | `compose!` (the film's picture at a time), `mix!` (its sound) |
| `cf_export` | `export-start!`, `export-step!`: AVI in PARENA, MP4 by Windows |
| `cf_ui`, `cf_main` | the window; `main`, events, and the command line: `--render film.cut out.mp4`, `--probe`, `--frame`, `--shot`, `--script` |

Calling COM from PARENA: a method is `(f-pp (vt obj 37) obj arg)`: `vt` loads the function from the object's table, `f-<shape>` calls a pointer
whose arguments have that shape. Test: `make test-cutforge`; on Windows `tests/cutforge/run.sh ./cutforge.exe`.

LLVM backend additions with it: type `I64` with the same operators as `I32` and no implicit mixing; `(i64 x)`, `(i32 x)`, `(f64 x)` to convert
(float to I64 saturates); `load64`, `store64!`; top-level `(native-memory N)`, the bytes of `@parena_mem` in a native build (default 8 MB, no-op
for wasm). Still true, and easy to trip over: `and`/`or` evaluate both sides.

## tsdb -- URD, the time series database (2026-12-27)

LLVM native target only, like cutforge: one namespace, built from `stdlib/tsdb/MODULES` by `scripts/build_urd.sh`; a program, not (yet) something to link in. What it
does and why it is made so is in `stdlib/tsdb/README.md`. In dependency order, with what is worth taking for something else:

| file | what is in it |
|---|---|
| `urd_sys` | the memory map; `crc`, `crc-more` (CRC-32, eight bytes at a time); `clz64`, `ctz64`, `bswap`, `bits-of`, `f64-of`; `num-put!` (the shortest text that reads back as the same F64); `days-of`, `o-time`; buffered output |
| `urd_posix` / `urd_win` | `os-open-read`, `os-create`, `os-lock`, `os-sync`, `os-rename` (over what is there), `os-sync-dir`, `os-cut`, `os-now` |
| `urd_code` | `bits!`, `take`; `code!`, `uncode!` (a chunk of points); `put-in-order!` (sort by time, the later written of two counting) |
| `urd_store` | `open!`, `series!`, `point!`, `commit!`, `flush!`, `merge!`; `pick!` and `run!` (a series in time order) |
| `urd_query`, `urd_main` | `ask!` (a question), `answer!`; lines in, `main` |

Test: `make test-urd`; on Windows `python tests/tsdb/run.py urd.exe`.

## collection/wowbaby -- the auction house scanner's rules (2026-12-27)

`wb-press` (what the Sync button does now), `wb-way` and `wb-wait` (the whole house once in fifteen minutes), `wb-unit` (the price of one), `wb-item` (`2589`, or
`9775:1180` with a suffix), `wb-add!` and `wb-settle` (lowest, middle, how many, how many lots), `wb-keep!` (the newest 30). The host is `runtime/wow/wowbaby.lua`;
`runtime/wow/wowbaby_urd.lua` and `scripts/wowbaby-urd.sh` carry the prices into URD: `price,item=2589,realm=...,side=Horde value=1250,median=1300,quantity=40 <time>`.
Test: `make test-reflux-wow` (with `make urd` first, end to end into a database).
