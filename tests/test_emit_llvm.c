/* test_emit_llvm.c — real, v0 verification for the new LLVM IR emitter (src/emit_llvm.c). Same
 * real "check emit_llvm()'s own success/failure behavior directly, verify actual llc acceptance
 * separately" split test_emit_ts.c/test_emit_java.c's own header comments already establish --
 * this file checks the emitted TEXT (substring checks, same real discipline: exact-string
 * equality would be too brittle to SSA register-numbering/whitespace choices); the "does a real
 * `llc` actually accept this and lower it to correct AVR machine code" claim is verified
 * separately (see PARENA/docs/LLVM_BACKEND_NORTHSTAR.md's own Phase 3 write-up: examples/avr/
 * blink.prn's own real next-led-state, disassembled end to end against real llc + avr-ld output).
 */
#include "../src/arena.h"
#include "../src/ast.h"
#include "../src/emit_llvm.h"
#include "../src/parser.h"
#include "../src/region.h"
#include <stdio.h>
#include <string.h>

static int g_pass = 0;
static int g_fail = 0;

#define CHECK(cond, msg) do { \
    if (cond) { g_pass++; printf("PASS: %s\n", msg); } \
    else { g_fail++; printf("FAIL: %s\n", msg); } \
} while (0)

static const char *build_llvm(Arena *arena, const char *src, const char **out_error) {
    const char *parse_err = NULL;
    Node *program = parse_program(arena, src, strlen(src), &parse_err);
    if (!program) {
        *out_error = parse_err;
        return NULL;
    }
    const char *region_err = region_analyze(arena, program);
    if (region_err) {
        *out_error = region_err;
        return NULL;
    }
    return emit_llvm(arena, program, out_error);
}

/* the same, through emit_llvm_native (`-o x.native.ll`) */
static const char *build_llvm_native(Arena *arena, const char *src, const char **out_error) {
    const char *parse_err = NULL;
    Node *program = parse_program(arena, src, strlen(src), &parse_err);
    if (!program) {
        *out_error = parse_err;
        return NULL;
    }
    const char *region_err = region_analyze(arena, program);
    if (region_err) {
        *out_error = region_err;
        return NULL;
    }
    return emit_llvm_native(arena, program, out_error);
}

int main(void) {
    /* --- real, zero-arg I32 constant --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn xp-award [] : I32 60)";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "zero-arg I32 constant emits successfully");
        if (ir) {
            CHECK(strstr(ir, "define i32 @xp_award() {") != NULL, "defn name mangled to snake_case, typed i32");
            CHECK(strstr(ir, "ret i32 60") != NULL, "zero-arg defn body returns the real literal, no fabricated instructions");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- the exact real shape examples/avr/blink.prn uses: Bool param, `not` --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn next-led-state [(current : Bool)] : Bool\n  (not current))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "Bool param + not emits successfully (the real examples/avr/blink.prn shape)");
        if (ir) {
            CHECK(strstr(ir, "define i1 @next_led_state(i1 %current) {") != NULL,
                  "Bool lowers to i1 for both param and return type");
            CHECK(strstr(ir, "= xor i1 %current, true") != NULL,
                  "not lowers to LLVM's own real xor-against-true idiom, not a fabricated `not` opcode");
            CHECK(strstr(ir, "ret i1 %0") != NULL, "returns the real SSA register the xor produced");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- scalar param + if/else (-> select) + binop + nested call --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn material-paper [] : I32 0)\n"
            "(defn on-item-for-object-destroyed [(material : I32)] : I32\n"
            "  (if (= material (material-paper)) 1 0))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "scalar param + if/else + binop + nested call emits successfully");
        if (ir) {
            CHECK(strstr(ir, "define i32 @material_paper() {") != NULL, "first defn mangled correctly");
            CHECK(strstr(ir, "define i32 @on_item_for_object_destroyed(i32 %material) {") != NULL,
                  "second defn's own scalar param uses real LLVM `type %name` order");
            CHECK(strstr(ir, "call i32 @material_paper()") != NULL,
                  "nested zero-arg call correctly typed from the two-pass sig table (forward-safe)");
            CHECK(strstr(ir, "icmp eq i32") != NULL, "= lowers to a real icmp eq (i1 result, not a fabricated == token)");
            CHECK(strstr(ir, "select i1") != NULL, "if/else lowers to a real select instruction, not a branch/phi pair");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- a trapping arm forces a real branch: `select` would evaluate both sides --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn safe-div [(a : I32) (b : I32)] : I32\n"
            "  (if (<= b 0) 0 (/ a b)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "if whose else-arm divides emits successfully");
        if (ir) {
            /* Found live 2026-11-04 building the GFD-frontend VS0 rules to wasm: the arms were
               "pure" (no calls, no stores), so both were evaluated under a `select`, and the guard
               `(<= b 0)` did nothing -- b = 0 trapped with divide by zero on the arm that was
               supposed to be skipped. C (src/emit.c) ran the same source correctly, which is what
               made it a parity bug rather than a source bug. */
            CHECK(strstr(ir, "sdiv i32") != NULL, "division still lowers to a real sdiv");
            CHECK(strstr(ir, "select i1") == NULL,
                  "a dividing arm is NOT lowered to select (both arms would run, and one traps)");
            CHECK(strstr(ir, "br i1") != NULL,
                  "a dividing arm lowers to real basic blocks, so only the taken arm runs");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- the same shape without a trap still selects: the fix must not cost every `if` a branch --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn pick [(a : I32) (b : I32)] : I32\n"
            "  (if (<= b 0) (- a b) (+ a b)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "if over non-trapping arithmetic emits successfully");
        if (ir) {
            CHECK(strstr(ir, "select i1") != NULL,
                  "non-trapping if still lowers to select (no basic-block splitting regression)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- F64 arithmetic: proves the real add/fadd opcode split LLVM (unlike C/TS/Java) needs --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn add-half [(x : F64)] : F64 (+ x 0.5))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "F64 arithmetic emits successfully");
        if (ir) {
            CHECK(strstr(ir, "define double @add_half(double %x) {") != NULL, "F64 lowers to double");
            CHECK(strstr(ir, "= fadd double %x, 0.5") != NULL,
                  "+ on double operands lowers to fadd (not add -- the real, distinct LLVM float opcode)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- I32 arithmetic + a bare integer literal needing top-down type disambiguation --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn add-one [(x : I32)] : I32 (+ x 1))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "I32 arithmetic with a bare literal operand emits successfully");
        if (ir) {
            CHECK(strstr(ir, "= add i32 %x, 1") != NULL,
                  "+ on i32 operands lowers to add (the integer opcode, distinct from double's fadd)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real, additive (2026-09-18, S501): `mod`, previously entirely missing from
       ARITH_TABLE -- a real parity gap with src/emit.c's own binary-op table found live by
       comparing the two tables directly. LLVM has genuinely distinct signed-integer (`srem`) and
       float (`frem`) remainder instructions, resolved via the identical bottom-up operand-type
       dispatch every other arithmetic entry already uses. */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn is-even [(x : I32)] : I32 (mod x 2))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "mod on i32 operands emits successfully");
        if (ir) {
            CHECK(strstr(ir, "= srem i32 %x, 2") != NULL,
                  "mod on i32 operands lowers to srem (the real signed-integer-remainder opcode, "
                  "not a fabricated %% token)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn remainder [(x : F64)] : F64 (mod x 2.5))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "mod on double operands emits successfully");
        if (ir) {
            CHECK(strstr(ir, "= frem double %x, 2.5") != NULL,
                  "mod on double operands lowers to frem (the real, distinct float-remainder "
                  "opcode, not the integer srem)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real, additive (2026-09-18, S501): `!=`, previously entirely missing from CMP_TABLE --
       the identical real class of gap src/emit.c's own header comment already documented finding
       for this exact operator (found live building PAPERCRAFT's own weapon_mod.prn there).
       Before this entry, `(!= a b)` fell through this dispatch and was wrongly treated as a call
       to a function literally named `!=`. */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn differs [(x : I32) (y : I32)] : Bool (!= x y))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "!= on i32 operands emits successfully");
        if (ir) {
            CHECK(strstr(ir, "= icmp ne i32 %x, %y") != NULL,
                  "!= on i32 operands lowers to a real icmp ne (not a fabricated call to a "
                  "function named !=)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn differs-f [(x : F64) (y : F64)] : Bool (!= x y))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "!= on double operands emits successfully");
        if (ir) {
            CHECK(strstr(ir, "= fcmp one double %x, %y") != NULL,
                  "!= on double operands lowers to fcmp one (\"ordered not-equal\", matching this "
                  "table's own existing o* IEEE-754-aware convention, not the integer icmp ne)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real, additive (2026-09-18, S501 continuation): bit-and/bit-or/bit-xor/shl/shr,
       previously entirely missing from ARITH_TABLE -- a real parity gap with src/emit.c's own
       binary-op table (that one added these 2026-08-20 for stdlib/compress/lz4.prn's own
       byte-level token-header packing) found live by comparing the two tables directly, the
       same discipline that already found mod/!= missing. Real, honest, deliberately
       INTEGER-ONLY: unlike mod/!=, bitwise ops have no real float counterpart on any real ISA --
       a double operand is a real, honest compile error (checked explicitly, not a crash or a
       garbage opcode string from a silently-NULL f64_op). */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn pack [(x : I32) (y : I32)] : I32 "
                           "(bit-or (shl x 4) (bit-and y 15)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "bit-or/shl/bit-and on i32 operands emit successfully");
        if (ir) {
            CHECK(strstr(ir, "= shl i32 %x, 4") != NULL,
                  "shl lowers to the real LLVM shl instruction (not a fabricated call)");
            CHECK(strstr(ir, "= and i32 %y, 15") != NULL,
                  "bit-and lowers to the real LLVM and instruction, distinct from the boolean "
                  "and's own bitwise-but-different-arity dispatch above");
            CHECK(strstr(ir, "= or i32") != NULL,
                  "bit-or lowers to the real LLVM or instruction, composing correctly with the "
                  "nested shl/bit-and results");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn unpack-hi [(x : I32)] : I32 (shr (bit-xor x -1) 4))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "bit-xor/shr on i32 operands emit successfully");
        if (ir) {
            CHECK(strstr(ir, "= xor i32 %x, -1") != NULL,
                  "bit-xor lowers to the real LLVM xor instruction");
            CHECK(strstr(ir, "= ashr i32") != NULL,
                  "shr lowers to ashr (arithmetic, sign-preserving right shift -- matching this "
                  "v0's own signed I32 semantics, the same real choice sdiv/srem already made "
                  "over their unsigned counterparts), not lshr");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn bad-bit-and [(x : F64)] : F64 (bit-and x 1.0))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "bit-and on double operands is a real, honest compile error, not "
                           "invalid/garbage IR");
        CHECK(err != NULL && strstr(err, "bitwise") != NULL,
              "the error message names the real problem (bitwise operators need integer "
              "operands), not a generic failure");
        arena_free_all(&arena);
    }

    /* --- real, follow-up: a call's own real argument type/count are validated against the
       callee's declared signature (2026-09-10), also closing "bare literal call argument fails
       with no type context" for free (the literal now picks up the real declared param type) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn add-one [(x : I32)] : I32 (+ x 1))\n"
            "(defn call-it [] : I32 (add-one 5))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "a bare literal call argument now works (picks up the callee's own declared param type)");
        if (ir) {
            CHECK(strstr(ir, "call i32 @add_one(i32 5)") != NULL,
                  "the literal argument is correctly typed i32 in the emitted call instruction");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real, honest error path: wrong argument count --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn add-one [(x : I32)] : I32 (+ x 1))\n"
            "(defn broken [] : I32 (add-one 1 2))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "a call with the wrong argument count is a real, honest compile error, not a malformed call instruction");
        arena_free_all(&arena);
    }

    /* --- real, honest error path: wrong argument type --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn takes-bool [(b : Bool)] : Bool b)\n"
            "(defn broken [(x : I32)] : Bool (takes-bool x))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "a call argument whose real type doesn't match the callee's declared parameter type is a real, honest compile error");
        arena_free_all(&arena);
    }

    /* --- real, honest error path: undeclared symbol reference --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn broken [] : I32 undeclared-name)";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "reference to an undeclared symbol is a real, honest compile error, not silently-wrong IR");
        CHECK(err != NULL && strstr(err, "undeclared") != NULL, "error message names the real problem");
        arena_free_all(&arena);
    }

    /* --- real String support: a global constant + a plain `ptr` return, opaque-pointer style --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn greeting [] : String \"hi\")";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "String literal return emits successfully");
        if (ir) {
            CHECK(strstr(ir, "@.str.0 = private unnamed_addr constant [3 x i8] c\"hi\\00\"") != NULL,
                  "String literal becomes a real global constant with the correct byte length (2 chars + real trailing NUL)");
            CHECK(strstr(ir, "define ptr @greeting() {") != NULL, "String return type lowers to ptr (opaque pointer)");
            CHECK(strstr(ir, "ret ptr @.str.0") != NULL,
                  "the global's own name is used directly as the ptr value -- no getelementptr decay needed under opaque pointers");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real String escaping: embedded quote, backslash, and newline all hex-escape correctly --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn tricky [] : String \"a\\\"b\\\\c\\nd\")";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "String with embedded quote/backslash/newline emits successfully");
        if (ir) {
            CHECK(strstr(ir, "c\"a\\22b\\5Cc\\0Ad\\00\"") != NULL,
                  "every special byte hex-escapes to LLVM's own real \\XX syntax (not C's \\\" / \\\\ / \\n)");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real String parameter passed straight through (no operations on it needed in this v0) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn identity-str [(s : String)] : String s)";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "String parameter emits successfully");
        if (ir) {
            CHECK(strstr(ir, "define ptr @identity_str(ptr %s) {") != NULL, "String param lowers to ptr");
            CHECK(strstr(ir, "ret ptr %s") != NULL, "parameter reference returned directly, no global involved");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- real, honest error path: an i32-expected literal that looks like a float --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn broken [] : I32 2.0)";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "a float-looking literal in I32 context is a real, honest compile error, not invalid IR");
        arena_free_all(&arena);
    }

    /* --- real, honest error path: type mismatch across if branches (a nested call's OWN real,
       independently-computed F64 return type genuinely conflicts with the I32 then-branch --
       proves the mismatch is caught even when neither branch is a bare literal expected_type
       could silently coerce) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn half [] : F64 0.5)\n"
            "(defn broken [(b : Bool)] : I32 (if b 1 (half)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "mismatched if-branch types (I32 vs a call's own real F64 return type) is a real, honest compile error");
        arena_free_all(&arena);
    }

    /* --- 2026-09-27 regression (stdlib/mixforge/mixer.prn): a float literal on the LEFT of an
       arithmetic/comparison op in F64 context used to be hinted I32 and rejected --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn inv [(x : F64)] : F64 (- 1.0 x))\n"
            "(defn pos? [(x : F64)] : Bool (< 0.0 x))\n"
            "(defn nest [(k : F64)] : F64 (* 0.5 (+ 1.0 k)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "float literal as lhs operand in F64 context emits successfully");
        if (ir) {
            CHECK(strstr(ir, "fsub double 1.0, %x") != NULL, "(- 1.0 x) lowers to fsub double");
            CHECK(strstr(ir, "fcmp olt double 0.0, %x") != NULL, "(< 0.0 x) lowers to fcmp double");
            CHECK(strstr(ir, "fadd double 1.0, %k") != NULL, "nested (+ 1.0 k) lowers to fadd double");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- 2026-09-27 regression: a function body longer than lb_appendf's old 512-byte scratch
       buffer was silently truncated (no `ret`, invalid IR) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn sq [(x : F64)] : F64 (* x x))\n"
            "(defn long [(x : F64)] : F64 (+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) "
            "(+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) (+ (sq x) (sq x))))))))))))))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "long function body emits successfully");
        if (ir) {
            const char *def = strstr(ir, "define double @long(");
            CHECK(def != NULL && strlen(def) > 512, "long function body really exceeds the old 512-byte buffer");
            CHECK(def != NULL && strstr(def, "  ret double %") != NULL, "long function body keeps its ret (not truncated)");
        }
        arena_free_all(&arena);
    }

    /* --- 2026-09-29, the new #target {:llvm (inline-llvm "...")} FFI hatch (founder real-time:
       "parena really needs to just emit the fucking llvm code for the server... we eat that tech
       debt") -- same real shape emit_java.c's own :java hatch tests already establish, adapted for
       LLVM's SSA-return convention (see emit_target_llvm_defn's own header comment). --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(llvm-extern \"declare i32 @abs(i32)\")\n"
            "(defn abs-via-ffi [(x : I32)] : I32\n  #target {:llvm (inline-llvm \"call i32 @abs(i32 %x)\")})";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "non-void :llvm FFI body emits successfully");
        if (ir) {
            CHECK(strstr(ir, "declare i32 @abs(i32)") != NULL, "llvm-extern's declare line appears verbatim in the module");
            CHECK(strstr(ir, "%result = call i32 @abs(i32 %x)") != NULL,
                  "inline-llvm text is prefixed with %result = , not spliced as a bare expression");
            CHECK(strstr(ir, "ret i32 %result") != NULL, "the wrapper's own ret references %result, matching the prefix above");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- void-returning :llvm FFI body -- no %result prefix, no assignment, just ret void --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(llvm-extern \"declare void @tcp_close_impl(i32)\")\n"
            "(defn close-fd [(fd : I32)] : Unit\n  #target {:llvm (inline-llvm \"call void @tcp_close_impl(i32 %fd)\")})";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "void :llvm FFI body emits successfully");
        if (ir) {
            CHECK(strstr(ir, "call void @tcp_close_impl(i32 %fd)") != NULL,
                  "void inline-llvm text is spliced as a bare statement, no %result assignment");
            CHECK(strstr(ir, "%result = call void") == NULL, "void FFI body never gets a %result prefix");
            CHECK(strstr(ir, "ret void") != NULL, "void FFI body still gets a real ret void");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }

    /* --- a #target map with no :llvm key is a real, honest compile error, not a silent fallback
       to another target's key or a malformed splice --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src = "(defn c-only [] : I32\n  #target {:c (inline-c \"1\")})";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir == NULL, "a #target map with only a :c key (no :llvm) is a real compile error on the LLVM target");
        CHECK(err != NULL && strstr(err, ":llvm") != NULL, "the error names the missing :llvm key specifically");
        arena_free_all(&arena);
    }

    /* --- a forward-referencing call to an FFI-bodied function still resolves its real signature --
       closes the same real "sig table must see #target defns too" gap the child_count==7 fix in
       both the pre-scan pass and emit_llvm_defn's own validation exists to close. --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(llvm-extern \"declare i32 @abs(i32)\")\n"
            "(defn caller [(x : I32)] : I32 (callee x))\n"
            "(defn callee [(x : I32)] : I32\n  #target {:llvm (inline-llvm \"call i32 @abs(i32 %x)\")})";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "a plain defn can forward-call an FFI-bodied defn declared later in the file");
        if (ir) {
            CHECK(strstr(ir, "call i32 @callee(i32 %x)") != NULL,
                  "the forward call resolves callee's real signature (i32 -> i32), not a fabricated one");
        } else {
            printf("  error: %s\n", err);
        }
        arena_free_all(&arena);
    }


    /* --- 2026-10-16: let / set! / loop / recur / when / memory ops (GFD web terminal) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn sum-to [(n : I32)] : I32 (loop [i 0 acc 0] (if (> i n) acc (recur (+ i 1) (+ acc i)))))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "loop/recur with a valued exit emits successfully");
        if (ir) {
            CHECK(strstr(ir, "alloca i32") != NULL, "loop bindings become entry-block allocas");
            CHECK(strstr(ir, "br label %L0") != NULL, "recur is a back-edge to the loop header");
            CHECK(strstr(ir, "select") == NULL, "a loop's tail if is a real branch, not a select");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn put [(p : I32) (v : I32)] : Unit (do (store8! p v) (store32! (+ p 4) v)))"
            "(defn get [(p : I32)] : I32 (+ (load8 p) (load32 (+ p 4))))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "memory ops emit successfully");
        if (ir) {
            CHECK(strstr(ir, "define void @put") != NULL && strstr(ir, "ret void") != NULL,
                  "a Unit-returning defn ends in ret void");
            CHECK(strstr(ir, "trunc i32") != NULL && strstr(ir, "store i8") != NULL, "store8! truncates to a byte store");
            CHECK(strstr(ir, "zext i8") != NULL, "load8 zero-extends to i32");
            CHECK(strstr(ir, "inttoptr i32") != NULL, "addresses are converted with inttoptr");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn f [(n : I32)] : I32 (let [x 1] (set! x (+ x n)) (when (> x 5) (set! x 5)) x))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "let + set! + when emit successfully");
        if (!ir) printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *err = NULL;
        CHECK(build_llvm(&arena, "(defn f [(n : I32)] : I32 (do (set! n 3) n))", &err) == NULL,
              "set! on a parameter is a compile error");
        arena_free_all(&arena);
        arena_init(&arena);
        err = NULL;
        CHECK(build_llvm(&arena, "(defn f [(n : I32)] : I32 (+ (recur 1) n))", &err) == NULL,
              "recur outside loop tail position is a compile error");
        arena_free_all(&arena);
        arena_init(&arena);
        err = NULL;
        CHECK(build_llvm(&arena, "(defn f [] : I32 (loop [i 0] (if (> i 3) i (recur 1 2))))", &err) == NULL,
              "recur with the wrong argument count is a compile error");
        arena_free_all(&arena);
    }

    /* --- F32, float memory, conversions, math intrinsics, AST sugar (2026-10-16, BRAWLPIT web) --- */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn lerp [(a : F32) (b : F32) (t : F32)] : F32 (+ a (* (- b a) t)))"
            "(defn k [] : F32 0.1)"
            "(defn neg [(x : F32)] : F32 (- x))"
            "(defn lt [(a : F32) (b : F32)] : Bool (< a b))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "F32 params/returns/literals emit successfully");
        if (ir) {
            CHECK(strstr(ir, "define float @lerp(float %a, float %b, float %t)") != NULL, "F32 maps to LLVM float");
            CHECK(strstr(ir, "fsub float %b, %a") != NULL && strstr(ir, "fmul float") != NULL, "F32 arithmetic uses float ops");
            CHECK(strstr(ir, "ret float 0x3FB99999A0000000") != NULL, "an F32 literal is the float-rounded value in hex (0.1f)");
            CHECK(strstr(ir, "fneg float %x") != NULL, "unary minus on a float is fneg");
            CHECK(strstr(ir, "fcmp olt float %a, %b") != NULL, "F32 comparison is fcmp on float");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn put [(a : I32) (v : F32)] : Unit (storef32! a v))"
            "(defn get [(a : I32)] : F32 (loadf32 a))"
            "(defn putd [(a : I32) (v : F64)] : Unit (storef64! a v))"
            "(defn getd [(a : I32)] : F64 (loadf64 a))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "float memory ops emit successfully");
        if (ir) {
            CHECK(strstr(ir, "store float %v, ptr") != NULL, "storef32! stores a float");
            CHECK(strstr(ir, "load float, ptr") != NULL, "loadf32 loads a float");
            CHECK(strstr(ir, "store double %v, ptr") != NULL && strstr(ir, "load double, ptr") != NULL, "storef64!/loadf64 use double");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn a [(x : I32)] : F32 (f32 x))"
            "(defn b [(x : F32)] : I32 (i32 x))"
            "(defn c [(x : F64)] : F32 (f32 x))"
            "(defn d [(x : F32)] : F64 (f64 x))"
            "(defn e [] : F32 (f32 60))"
            "(defn f [(x : F32)] : F32 (sqrt x))"
            "(defn g [(x : F32)] : F32 (fabs x))"
            "(defn h [(x : F32)] : F32 (floor x))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "numeric conversions and math builtins emit successfully");
        if (ir) {
            CHECK(strstr(ir, "sitofp i32 %x to float") != NULL, "(f32 i32) is sitofp");
            CHECK(strstr(ir, "@llvm.fptosi.sat.i32.f32") != NULL, "(i32 float) is the saturating, non-trapping truncate");
            CHECK(strstr(ir, "fptrunc double %x to float") != NULL, "(f32 f64) is fptrunc");
            CHECK(strstr(ir, "fpext float %x to double") != NULL, "(f64 f32) is fpext");
            CHECK(strstr(ir, "ret float 0x404E000000000000") != NULL, "(f32 60) is a constant, not a conversion");
            CHECK(strstr(ir, "declare float @llvm.sqrt.f32(float)") != NULL, "sqrt declares its intrinsic once in the header");
            CHECK(strstr(ir, "call float @llvm.fabs.f32") != NULL && strstr(ir, "call float @llvm.floor.f32") != NULL,
                  "fabs and floor lower to intrinsics");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *err = NULL;
        CHECK(build_llvm(&arena, "(defn f [(a : I32) (b : F32)] : F32 (+ a b))", &err) == NULL,
              "mixing I32 and F32 in one operator is a compile error (no implicit coercion)");
        arena_free_all(&arena);
        arena_init(&arena);
        err = NULL;
        CHECK(build_llvm(&arena, "(defn f [(a : F32)] : F32 (let [(x : I32) a] a))", &err) == NULL,
              "a typed let binder rejects a mismatched initializer");
        arena_free_all(&arena);
        arena_init(&arena);
        err = NULL;
        CHECK(build_llvm(&arena, "(defn sqrt [(x : F32)] : F32 x) (defn f [(x : F32)] : F32 (sqrt x))", &err) != NULL,
              "a user defn named like a builtin shadows it");
        arena_free_all(&arena);
    }
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn sum4 [(a : I32) (b : I32) (c : I32) (d : I32)] : I32 (+ a b c d))"
            "(defn pick [(c : I32)] : I32 (case c 0 10 (1 2) 20 99))"
            "(defn clampi [(x : I32)] : I32 (cond (< x 0) 0 (> x 9) 9 :else x))"
            "(defn tri [(n : I32)] : I32 (let [s 0] (dotimes [i n] (add! s i)) (inc! s) s))"
            "(defn guard [(a : I32) (b : I32)] : Bool (and (> a 0) (< b 5) (!= a b)))"
            "(defn typed [] : F32 (let [(x : F32) 0.5] (mul! x 2.0) x))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "cond/case/dotimes/inc!/add!/variadic sugar emits successfully");
        if (ir) {
            CHECK(strstr(ir, "add i32 %") != NULL, "variadic + left-folds into binary adds");
            CHECK(strstr(ir, "icmp eq i32 %c, 0") != NULL && strstr(ir, "icmp eq i32 %c, 2") != NULL,
                  "case tests each listed value, including grouped alternatives");
            CHECK(strstr(ir, "@pick") != NULL && strstr(ir, "ret i32 %") != NULL, "case produces a value");
            CHECK(strstr(ir, "alloca float") != NULL, "a typed let binder makes an F32 slot from a bare literal");
        } else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }

    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn f [(a : I32) (b : I32)] : I32 (let [d (if (< a b) 1 -1)] (* d 7)))"
            "(defn g [(a : I32)] : F64 (let [w (cond (< a 0) 0.5 (> a 9) 2.5 :else 1.0)] (* w 2.0)))";
        const char *err = NULL;
        const char *ir = build_llvm(&arena, src, &err);
        CHECK(ir != NULL, "a let initializer that is an if/cond over number literals takes its type from the literals");
        if (ir) CHECK(strstr(ir, "select i1") != NULL && strstr(ir, "i32 1, i32 -1") != NULL, "an I32 literal if as a let binding lowers to a select");
        else printf("  error: %s\n", err);
        arena_free_all(&arena);
    }

    /* native mode (Hamr World in the SHANKPIT OG C app): linear memory is @parena_mem, not address 0 */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(defn put [(p : I32) (v : I32)] : Unit (store32! (+ p 524288) v))"
            "(defn get [(p : I32)] : I32 (load32 (+ p 524288)))"
            "(defn nm [] : String \"Whisker Charm\")"
            "(defn at [(i : I32)] : I32 (load8 (+ (str-addr (nm)) i)))";
        const char *err = NULL;
        const char *ir = build_llvm_native(&arena, src, &err);
        CHECK(ir != NULL, "native: memory ops and str-addr emit successfully");
        if (ir) {
            CHECK(strstr(ir, "@parena_mem = global [8388608 x i8] zeroinitializer") != NULL, "native: the module defines its 8 MB @parena_mem");
            CHECK(strstr(ir, "getelementptr i8, ptr @parena_mem, i32") != NULL, "native: an address is an offset into @parena_mem");
            CHECK(strstr(ir, "inttoptr") == NULL, "native: no inttoptr (there is no memory at address 0)");
            CHECK(strstr(ir, "sub i64") != NULL && strstr(ir, "ptrtoint (ptr @parena_mem to i64)") != NULL,
                  "native: str-addr is the String's offset from @parena_mem");
        } else printf("  error: %s\n", err);
        const char *wasm = build_llvm(&arena, src, &err);
        CHECK(wasm != NULL && strstr(wasm, "@parena_mem") == NULL && strstr(wasm, "inttoptr i32") != NULL,
              "the wasm module is unchanged: no @parena_mem, addresses still inttoptr");
        arena_free_all(&arena);
    }

    /* I64 and (native-memory N) (CUTFORGE: file offsets, media timestamps, frames that do not fit in 8 MB) */
    {
        Arena arena;
        arena_init(&arena);
        const char *src =
            "(native-memory 268435456)"
            "(defn hns [(ms : I32)] : I64 (* (i64 ms) 10000))"
            "(defn secs [(t : I64)] : F64 (/ (f64 t) 10000000.0))"
            "(defn back [(t : I64)] : I32 (i32 (/ (- t) 10000)))"
            "(defn sat [(x : F64)] : I64 (i64 x))"
            "(defn later? [(a : I64) (b : I64)] : Bool (and (> a b) (!= a 0)))"
            "(defn keep [(p : I32) (t : I64)] : I64 (do (store64! p t) (load64 p)))";
        const char *err = NULL;
        const char *ir = build_llvm_native(&arena, src, &err);
        CHECK(ir != NULL, "I64 params, arithmetic, compares, conversions and load64/store64! emit successfully");
        if (ir) {
            CHECK(strstr(ir, "@parena_mem = global [268435456 x i8]") != NULL, "(native-memory N) sizes @parena_mem");
            CHECK(strstr(ir, "sext i32 %ms to i64") != NULL && strstr(ir, "mul i64 %0, 10000") != NULL,
                  "(i64 x) sign-extends and a literal beside an I64 is one");
            CHECK(strstr(ir, "sitofp i64 %t to double") != NULL && strstr(ir, "trunc i64") != NULL && strstr(ir, "sub i64 0, %t") != NULL,
                  "I64 to F64, I64 to I32, unary minus");
            CHECK(strstr(ir, "declare i64 @llvm.fptosi.sat.i64.f64(double)") != NULL, "F64 to I64 saturates, never traps");
            CHECK(strstr(ir, "icmp sgt i64 %a, %b") != NULL && strstr(ir, "store i64 %t") != NULL && strstr(ir, "load i64") != NULL,
                  "I64 compares and memory");
        } else printf("  error: %s\n", err);
        CHECK(build_llvm(&arena, src, &err) != NULL, "native-memory is a no-op in a wasm module");
        CHECK(build_llvm(&arena, "(defn m [(a : I64) (b : I32)] : I64 (+ a b))", &err) == NULL, "I64 + I32 is an error, not a silent widening");
        CHECK(build_llvm_native(&arena, "(native-memory 12)", &err) == NULL, "native-memory below 64 KB is refused");
        CHECK(build_llvm(&arena, "(defn m [] : I32 (nope 1))", &err) == NULL && err && strstr(err, "nope, line 1") != NULL,
              "an unknown call is named, with its line");
        arena_free_all(&arena);
    }

    printf("\n%d passed, %d failed\n", g_pass, g_fail);
    return g_fail == 0 ? 0 : 1;
}
