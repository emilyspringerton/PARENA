#!/usr/bin/env python3
"""Turn a JavaScript library file into a PARENA module of string constants for the V16 engine.

    scripts/gen_js_prelude.py SOURCE.js OUT.prn MODULE PREFIX

The file is cut into scripts at the lines that start with `////` (each becomes one script the engine runs), and each
script into pieces short enough for a C99 string literal. The module exports, for PREFIX p:
    p-count            how many pieces there are
    p-part i           piece i
    p-ends? i          is piece i the last one of its script?
Comment lines, blank lines and leading blanks are dropped: the text ends up in every binary.
"""
import sys

LIMIT = 3600  # bytes of a piece, escapes included (C99 promises 4095)


def scripts(text):
    out, cur = [], []
    for line in text.split("\n"):
        s = line.strip()
        if s.startswith("////"):
            if cur:
                out.append("\n".join(cur) + "\n")
            cur = []
        elif s and not s.startswith("//"):
            cur.append(s)
    if cur:
        out.append("\n".join(cur) + "\n")
    return out


def esc(ch):
    return {'"': '\\"', "\\": "\\\\", "\n": "\\n"}.get(ch, ch)


def pieces(script):
    out, cur, n = [], [], 0
    for ch in script:
        e = esc(ch)
        k = len(e.encode())
        if n + k > LIMIT:
            out.append("".join(cur))
            cur, n = [], 0
        cur.append(e)
        n += k
    out.append("".join(cur))
    return out


def main():
    src, dst, module, p = sys.argv[1:5]
    parts, last = [], []
    for s in scripts(open(src, encoding="utf-8").read()):
        ps = pieces(s)
        parts += ps
        last.append(len(parts) - 1)
    o = [f";; {dst} -- generated from {src.split('/')[-1]} by scripts/gen_js_prelude.py. Do not edit: change the .js file and run",
         ";; `make v16-prelude`.",
         "", f"(module {module})", f"(export {p}-count {p}-part {p}-ends?)", "",
         f"(defn {p}-count [] : I32 {len(parts)})", ""]
    ends = " ".join(f"((= i {i}) true)" for i in last)
    o += [f"(defn {p}-ends? [(i : I32)] : Bool", f"  (cond {ends} (true false)))", ""]
    for i, t in enumerate(parts):
        o += [f"(defn {p}-{i} [] : String @ Region", f'  "{t}")', ""]
    o += [f"(defn {p}-part [(i : I32)] : String @ Region", "  (cond"]
    o += [f"    ((= i {i}) ({p}-{i}))" for i in range(len(parts))]
    o += ['    (true "")))', ""]
    open(dst, "w", encoding="utf-8").write("\n".join(o))


main()
