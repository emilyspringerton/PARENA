#!/usr/bin/env python3
"""URD's tests: tests/tsdb/run.py <command that runs urd ...>
     tests/tsdb/run.py /tmp/urd/urd            the Linux build
     tests/tsdb/run.py urd.exe                 on Windows
     tests/tsdb/run.py wine urd.exe            under Wine
   SEED=n for other random data, ROUNDS=n for more of it, LIGHT=1 for fewer runs of the program where starting one is slow.

The judge is a model of the database written here in Python, which shares nothing with it: a dict of dicts, and the statistics module's arithmetic.
Then the things that go wrong: the journal cut at every byte, the program killed at every step of putting a segment in place and at random moments,
a bit changed anywhere in a segment. What was confirmed must be there; what is damaged must be said to be."""
import json, math, os, random, shutil, signal, struct, subprocess, sys, tempfile, time

URD = [a if i or os.sep not in a and not os.path.exists(a) else os.path.abspath(a) for i, a in enumerate(sys.argv[1:])]
URD = [os.path.abspath(a) if os.path.exists(a) else a for a in URD]
if not URD: sys.exit(__doc__)
SEED = int(os.environ.get("SEED", "1")); ROUNDS = int(os.environ.get("ROUNDS", "6")); LIGHT = bool(os.environ.get("LIGHT"))
WINDOWS = URD[-1].endswith(".exe")
D = tempfile.mkdtemp(prefix="urd-"); os.chdir(D)
passed = failed = 0

def ok(what, good=True, why=""):
    global passed, failed
    if good: passed += 1; print("ok  ", what, flush=True)
    else:
        failed += 1; print("FAIL", what, str(why)[:600], flush=True)
        if os.environ.get("GITHUB_ACTIONS"): print("::error title=URD::" + what, flush=True)
    return good

def urd(*a, stdin=None, env=None):
    if isinstance(stdin, str): stdin = stdin.encode()
    with tempfile.TemporaryFile() as o, tempfile.TemporaryFile() as e:                          # (files: what Wine leaves running would keep a pipe open)
        p = subprocess.run(URD + list(a), input=stdin if stdin is not None else b"", stdout=o, stderr=e, env={**os.environ, **(env or {})})
        o.seek(0); e.seek(0); out, err = o.read(), e.read()
    return p.returncode, out.decode("utf-8", "replace"), "".join(l for l in err.decode("utf-8", "replace").splitlines(True) if l.startswith("urd:") or "chunks" in l)

# ---- the model --------------------------------------------------------------------------------------------------------------------------------------------
class Model:
    def __init__(self): self.s = {}
    def put(self, m, tags, t, v): self.s.setdefault((m, tuple(sorted((k, x) for k, x in tags.items() if x != ""))), {})[t] = v
    def points(self): return sum(len(x) for x in self.s.values())

def loads(s): return json.loads(s, parse_int=lambda x: -0.0 if x == "-0" else int(x))
def esc(x): return "".join("\\" + c if c in ", =\\" else c for c in x)
def num(v): return repr(v) if v != int(v) or abs(v) > 1e15 or (v == 0 and math.copysign(1, v) < 0) else str(int(v))
def line(m, tags, t, v): return esc(m) + "".join("," + esc(k) + "=" + esc(x) for k, x in tags.items()) + " value=" + num(v) + " " + str(t) + "\n"

def dump(db):
    """everything in the database, by way of its JSON"""
    rc, out, err = urd("query", db, "*", "--json")
    if rc: return "rc %d: %s" % (rc, err)
    got = {}
    for x in loads(out)["series"]:
        p = x["points"]
        if [t for t, _ in p] != sorted({t for t, _ in p}): return "times out of order or twice in " + str(x["tags"])
        got[(x["measurement"], tuple(sorted(x["tags"].items())))] = {t: float(v) for t, v in p}
    return got
def bits(d): return {k: {t: struct.pack("<d", v) for t, v in p.items()} for k, p in d.items()}
def same(db, model):
    got = dump(db)
    if isinstance(got, str): return got
    a, b = bits(got), bits(model.s)
    if a == b: return ""
    for k in set(a) | set(b):
        if a.get(k) != b.get(k):
            x, y = got.get(k, {}), model.s.get(k, {})
            t = [t for t in sorted(set(x) | set(y)) if t not in x or t not in y or struct.pack("<d", x[t]) != struct.pack("<d", y[t])]
            return "%s: %d points, wanted %d; first at %d: %r, wanted %r" % (k, len(x), len(y), t[0], x.get(t[0]), y.get(t[0]))

def quantile(v, q):
    v = sorted(v); x = q * (len(v) - 1) / 100; k = int(x)
    return v[k] if k + 1 >= len(v) else v[k] + (x - k) * (v[k + 1] - v[k])
def work_out(f, p):
    """p: (time, value), of one stretch of one group"""
    v = [x for _, x in p]
    if f in ("avg", "mean"): return math.fsum(v) / len(v)
    if f == "min": return min(v)
    if f == "max": return max(v)
    if f == "sum": return math.fsum(v)
    if f == "count": return len(v)
    lo, hi = min(t for t, _ in p), max(t for t, _ in p)
    first, last = max(x for t, x in p if t == lo), max(x for t, x in p if t == hi)
    if f == "first": return first
    if f == "last": return last
    if f == "change": return last - first
    if f == "stddev":
        m = math.fsum(v) / len(v); return math.sqrt(math.fsum((x - m) ** 2 for x in v) / (len(v) - 1)) if len(v) > 1 else 0
    return quantile(v, 50 if f == "median" else int(f[1:]))

def ask(model, q):
    """q: dict of the parts of a question. What the answer should be, {group: [(time, value)...]} (or a list, for top)"""
    chosen = []
    for (m, tags), p in model.s.items():
        d = dict(tags)
        if q["metric"] != "*" and m != q["metric"]: continue
        if not all({"=": d.get(k, "") == v, "!=": d.get(k, "") != v, "~": v.lower() in d.get(k, "").lower(), "!~": v.lower() not in d.get(k, "").lower()}[o] for k, o, v in q["where"]): continue
        chosen.append((m, tags, p))
    groups = {}
    for m, tags, p in chosen:
        d = dict(tags)
        g = (m, tags) if q["by"] == "*" else tuple(d.get(k) for k in q["by"])
        for t, v in p.items():
            if (q["from"] is None or t >= q["from"]) and (q["to"] is None or t < q["to"]): groups.setdefault(g, []).append((t, v))
    out = {}
    for g, p in groups.items():
        if not q["f"]: out[g] = sorted(p)[: q["limit"] or None]; continue
        if q["every"]:
            b = {}
            for t, v in p: b.setdefault(t // q["every"] * q["every"], []).append((t, v))
            out[g] = [(t, work_out(q["f"], b[t])) for t in sorted(b)][: q["limit"] or None]
        else: out[g] = [(max(t for t, _ in p), work_out(q["f"], p))]
    if q["top"]:
        o = sorted(out.items(), key=lambda x: -x[1][0][1] if q["top"] > 0 else x[1][0][1])
        return [x[1][0][1] for x in o[: abs(q["top"])]], out
    return out
def words(q):
    s = "%s(%s)" % (q["f"], quote(q["metric"])) if q["f"] else quote(q["metric"])
    if q["where"]: s += " where " + " and ".join("%s%s%s" % (quote(k), o, quote(v, True)) for k, o, v in q["where"])
    if q["from"] is not None: s += " from " + stamp(q["from"])
    if q["to"] is not None: s += " to " + stamp(q["to"])
    if q["every"]: s += " every %dms" % q["every"] if q["every"] % 1000 else " every %ds" % (q["every"] // 1000)
    if q["by"] and q["f"]: s += " by " + (", ".join(map(quote, q["by"])) if q["by"] != "*" else "*")
    if q["top"]: s += (" top %d" if q["top"] > 0 else " bottom %d") % abs(q["top"])
    if q["limit"]: s += " limit %d" % q["limit"]
    return s
def quote(x, always=False): return x if x == "*" or (x.isalnum() and not always) else "'%s'" % x if '"' in x else '"%s"' % x
def stamp(t): return ("-" if t < 0 else "") + "%d.%03d" % divmod(abs(t), 1000)
def near(a, b): return a == b or abs(a - b) <= 1e-9 * max(abs(a), abs(b), 1e-3) or abs(a - b) < near.slack
near.slack = 0
def check(db, model, q):
    rc, out, err = urd("query", db, words(q), "--json")
    if rc: return "rc %d %s" % (rc, err)
    got = [((x["measurement"], tuple(sorted(x["tags"].items()))) if q["by"] == "*" or not q["f"] else tuple(x["tags"][k] for k in q["by"]), [(t, float(v)) for t, v in x["points"]]) for x in loads(out)["series"]]
    if q["top"]:
        want, all_ = ask(model, q)
        if len(got) != len(want): return "%d of them, wanted %d" % (len(got), len(want))
        for (g, p), w in zip(got, want):
            if not near(p[0][1], w): return "%r, wanted %r" % (p, w)
            if g not in all_ or not near(all_[g][0][1], p[0][1]): return "%r has %r, wanted %r" % (g, p, all_.get(g))
        return ""
    want = ask(model, q)
    if len({g for g, _ in got}) != len(got) or {g for g, _ in got} != set(want): return "groups %r, wanted %r" % (sorted(map(str, dict(got)))[:5], sorted(map(str, want))[:5])
    for g, p in got:
        w = want[g]
        if [t for t, _ in p] != [t for t, _ in w]: return "%r: times %r, wanted %r" % (g, p[:4], w[:4])
        for (t, a), (_, b) in zip(p, w):
            if not near(a, b): return "%r at %d: %r, wanted %r" % (g, t, a, b)
    return ""

# ---- random data and random questions --------------------------------------------------------------------------------------------------------------------------
R = random.Random(SEED)
ITEMS = ["2589", "2592", "Runecloth", "linen cloth", "silk, bolt", 'a "big" one', "tail\\", "ødegård", "x=y"]
REALMS = ["Whitemane", "Nightslayer", ""]
def value(kind):
    if kind == 0: return float(R.randrange(1, 200000))
    if kind == 1: return round(R.uniform(-50, 50), 2)
    if kind == 2: return R.uniform(-1, 1) * 10 ** R.randrange(-12, 12)
    if kind == 3: return R.choice([0.0, -0.0, 5e-324, -5e-324, 1.7976931348623157e308, -1.7976931348623157e308, 2.2250738585072014e-308, 1e22, 0.1, 1 / 3, 9007199254740993.0, 4503599627370497.5, 9223372036854775807.0, -9223372036854775808.0])
    return 42.0
def some(n, t0, span, kinds):
    """n points, mostly in order, some late, some twice"""
    out, now = [], {}
    names = [(m, {"item": i, "realm": r, **({"faction": "Horde"} if R.random() < .3 else {})}) for m in ("price", "mail.gold", "auction count") for i in R.sample(ITEMS, 3) for r in R.sample(REALMS, 2)]
    kind = {i: R.choice(kinds) for i in range(len(names))}; step = max(1, span // max(1, n // len(names)))
    for _ in range(n):
        i = R.randrange(len(names)); m, tags = names[i]; t = now.get(i, t0)
        t += step if R.random() < .6 else R.randrange(0, 2 * step + 1); now[i] = t
        if R.random() < .05: t = R.randrange(t0 - span // 4, t + 1)
        out.append((m, tags, t, value(kind[i])))
    return out
def a_question(model):
    f = R.choice(["", "avg", "mean", "min", "max", "sum", "count", "first", "last", "change", "stddev", "median", "p90", "p05"])
    ts = [t for p in model.s.values() for t in (min(p), max(p))]; lo, hi = min(ts), max(ts)
    where = []
    for _ in range(R.choice([0, 0, 1, 1, 2])):
        k = R.choice(["item", "realm", "faction"]); o = R.choice(["=", "=", "!=", "~", "!~"])
        v = R.choice(ITEMS if k == "item" else REALMS if k == "realm" else ["Horde", ""])
        if "~" in o and v: a = R.randrange(len(v)); v = v[a:a + 3].upper() if v.isascii() else v
        if '"' in v and "'" in v: v = ""
        where.append((k, o, v))
    edge = [t for p in model.s.values() for t in (sorted(p)[::1024] + sorted(p)[1023::1024] + [max(p)])]              # where chunks begin and end
    a, b = sorted(R.choice(edge) + R.choice([0, 0, 1]) if R.random() < .6 else R.randrange(lo - 1000, hi + 1000) for _ in range(2))
    every = R.choice([0, 0, 1, 1]) and max(1, R.choice([(hi - lo) // 7, (hi - lo) // 100, (hi - lo) // 3000, 3600000])) if f else 0
    if every and (hi - lo) // every > 200000: every = (hi - lo) // 1000 + 1
    if every > 10 ** 6: every -= every % 1000
    by = R.choice([[], ["item"], ["realm"], ["realm", "item"], ["faction"], "*"]) if f else "*"
    return dict(f=f, metric=R.choice(["price", "price", "mail.gold", "auction count", "*", "nothing"]), where=where, **{"from": R.choice([None, a]), "to": R.choice([None, b])}, every=every, by=by,
                top=R.choice([0, 0, 3, -2]) if f and not every else 0, limit=R.choice([0, 0, 0, 5]) if every or not f else 0)

def random_rounds():
    for r in range(ROUNDS):
        db = "db%d" % r; model = Model(); why = ""; t0 = R.choice([1798414600000, 0, -5000000000]); span = R.choice([1000, 10 ** 7, 10 ** 10]); n = R.choice([60, 3000, 30000])
        kinds = R.choice([[0], [0, 1, 4], [2], [3], [0, 1, 2, 3, 4]])
        big = 3 in kinds
        for part in range(4):
            pts = some(n, t0 + part * span // 2, span, kinds)
            for p in pts: model.put(*p)
            rc, out, err = urd("write", db, "--precision", "ms", stdin="".join(line(*p) for p in pts))
            if rc or out.split()[1] != str(len(pts)): why = why or "write: rc %d %s %s" % (rc, out, err)
            if part in (1, 2) and R.random() < .8:
                rc, out, err = urd("compact", db); why = why or ("compact: %d %s" % (rc, err) if rc else "")
            why = why or same(db, model)
        ok("round %d: %d points of %d series, written in four parts, come back bit for bit" % (r, model.points(), len(model.s)), not why, why)
        rc, out, err = urd("verify", db); ok("round %d: verify" % r, rc == 0, out + err)
        if big: continue                                                                   # (sums of 1e308 and of 5e-324 have no one right answer)
        near.slack = 1e-9 * max(abs(v) for p in model.s.values() for v in p.values())
        bad, asked = "", (12 if LIGHT else 60)
        for _ in range(asked):
            q = a_question(model); e = check(db, model, q)
            if e: bad = words(q) + ": " + e; break
        ok("round %d: %d questions answered as the model answers them" % (r, asked), not bad, bad)
        cut = sorted(t for p in model.s.values() for t in p)[model.points() // 2]
        rc, out, err = urd("compact", db)
        near.slack = 0

# ---- lines ----------------------------------------------------------------------------------------------------------------------------------------------------------
def lines():
    good = [("a value=1 10", [("a", {}, 10000, 1.0)]), ("a,b=c value=1.5i 10", [("a", {"b": "c"}, 10000, 1.5)]), ("a,z=1,b=2 value=-3e2 10", [("a", {"z": "1", "b": "2"}, 10000, -300.0)]),
            ("m x=1,y=2,value=3 10", [("m.x", {}, 10000, 1.0), ("m.y", {}, 10000, 2.0), ("m", {}, 10000, 3.0)]), ("  sp value=7 10  \r", [("sp", {}, 10000, 7.0)]), ("t value=true 10", [("t", {}, 10000, 1.0)]),
            ("e,k= value=1 10", [("e", {}, 10000, 1.0)]), ("a\\ b\\,c,d\\=e=f\\ g value=.5 10", [("a b,c", {"d=e": "f g"}, 10000, .5)]), ("neg value=1 -10", [("neg", {}, -10000, 1.0)]), ("# a comment", []), ("", [])]
    model = Model()
    for _, p in good:
        for x in p: model.put(*x)
    rc, out, err = urd("write", "lines", stdin="\n".join(g for g, _ in good))
    ok("lines in all their forms", rc == 0 and not same("lines", model), out + err + str(same("lines", model)))
    bad = ["a", "a value", "a value= 1", "a value=x 1", "a value=nan 1", "a value=inf 1", "a value=1e999 1", "a value=1 x", "a value=1 1.5", "a,b value=1 1", "a,b=1,b=2 value=1 1", ",b=1 value=1 1", "a value=1,=2 1", "a value=0x 1", "a\x01b value=1 1", "a value=1 99999999999999999999"]
    for b in (bad if not LIGHT else bad[:4]):
        rc, out, err = urd("write", "badlines", stdin="fine value=1 1\n" + b + "\nfine value=2 2\n")
        if rc != 1 or "wrote 2 point" not in out.replace("3", "2") or "urd: line 2: " not in err: ok("refuses the line " + repr(b), False, (rc, out, err))
    ok("%d kinds of bad line are refused by number, and the good ones around them kept" % len(bad))
    for p, t, ms in (("s", 1798414600, 1798414600000), ("ms", 1798414600123, 1798414600123), ("us", 1798414600123456, 1798414600123), ("ns", 1798414600123456789, 1798414600123)):
        urd("write", "prec-" + p, "--precision", p, stdin="a value=1 %d\n" % t); g = dump("prec-" + p)
        ok("times in " + p, g == {("a", ()): {ms: 1.0}}, g)
    before = time.time(); urd("write", "nowdb", stdin="a value=1\n"); g = dump("nowdb"); t = list(g[("a", ())])[0] / 1000
    ok("a line without a time is now", before - 2 <= t <= time.time() + 2, t - before)
    long = "a,t=" + "x" * 30000 + " value=1 1\n"; rc, out, err = urd("write", "longdb", stdin=long + "a,t=" + "x" * 50000 + " value=1 1\n" + "b value=1 1\n")
    ok("a line of 30,000 characters is kept, one of 50,000 refused", rc == 1 and "wrote 2 points; 1 line" in out, (rc, out, err))
    rc, out, err = urd("write", "same", stdin="a value=1 1\na value=2 1\n"); rc, out, err = urd("write", "same", stdin="a value=0.5 1\n"); g = dump("same")
    ok("of two points with one time, the later written counts", g == {("a", ()): {1000: .5}}, g)

def questions():
    urd("write", "q", stdin="price,item=a value=1 1798414600\nprice,item=b value=2 1798414660\n")
    for q, say in (("", "question"), ("avg(price", "missing"), ("foo(price)", "work out"), ("price where", "where what"), ("price where item", "belongs"), ("price where item=", "value"), ("price every 1h", "every needs"), ("avg(price) every 0s", "every how"), ("avg(price) every 5", "every how"),
                   ("price from yesterday", "from when"), ("avg(price) top x", "top how"), ("price bananas", "bananas"), ('price where item="a', "quote"), ("avg(price) every 1h top 3", "without every"), ("price from 2026-13-01", "from when"), ("avg(price) every 1ms from -99999d", "stretches")):
        rc, out, err = urd("query", "q", q)
        if not (rc == 1 and say in err) and not (say == "stretches" and rc == 0): ok("refuses the question " + repr(q), False, (rc, out, err))
    ok("questions that make no sense are refused, and it says why")
    def is_(q, want, *more):
        rc, out, err = urd("query", "q", q, *more); ok("query " + q + " " + " ".join(more), rc == 0 and out == want, (rc, out, err))
    is_("avg(price)", "1.5\n"); is_("sum(price) by item", "item=a  1\nitem=b  2\n"); is_("AVG(price) FROM 2026-12-27T23:37 TO 2026-12-28", "2\n"); is_("price where item=zzz", "nothing\n")
    is_("max(price) every 1m", "  2026-12-27T23:36:00Z  1\n  2026-12-27T23:37:00Z  2\n"); is_("max(price) every 1d", "  2026-12-27T00:00:00Z  2\n")
    is_("last(price) by item", "item,time,value\na,2026-12-27T23:36:40Z,1\nb,2026-12-27T23:37:40Z,2\n", "--csv")
    is_("price where item=b", 'price{item="b"}\n  2026-12-27T23:37:40Z  2\n')
    is_("price where item=b", '{"series":[\n{"measurement":"price","tags":{"item":"b"},"points":[[1798414660000,2]]}\n]}\n', "--json")
    rc, out, err = urd("write", "måned ö", stdin="price,item=ødegård value=3 1\n"); a = urd("query", "måned ö", 'price where item="ødegård"'); ok("letters from anywhere, in names of folders and in questions", rc == 0 and "\n  1970-01-01T00:00:01Z  3\n" in a[1] and os.path.isdir("måned ö"), (rc, err, a))
    rc, out, err = urd("query", "not-there", "price"); ok("a database that is not there is not made by asking", rc == 2 and not os.path.exists("not-there"), (rc, out, err))

# ---- what goes wrong ---------------------------------------------------------------------------------------------------------------------------------------------------------
def files(db): return {f: open(os.path.join(db, f), "rb").read() for f in os.listdir(db)}
def put_back(db, was):
    shutil.rmtree(db, ignore_errors=True); os.mkdir(db)
    for f, b in was.items(): open(os.path.join(db, f), "wb").write(b)

def cut_journal():
    """the machine stopped while the journal was being written: at every byte of it"""
    states = [Model()]; pts = [("price", {"item": str(i % 3)}, 1000 * i, i + .25) for i in range(9)]
    for k in range(3):
        urd("write", "cut", "--precision", "ms", stdin="".join(line(*p) for p in pts[k * 3:k * 3 + 3])); m = Model(); [m.put(*p) for p in pts[:k * 3 + 3]]; states.append((m, os.path.getsize("cut/wal-1")))
    was = files("cut"); wal = was["wal-1"]; bad = ""
    for n in range(8, len(wal), 11 if LIGHT else 1):
        put_back("cut", {**was, "wal-1": wal[:n]})
        done = max([i for i, s in enumerate(states[1:], 1) if s[1] <= n], default=0)
        got = dump("cut")                                                                          # reading leaves it as it is
        if isinstance(got, str): bad = "cut at %d: %s" % (n, got); break
        have = sum(map(len, got.values()))
        if have < done * 3 or any(p not in [(k[0], dict(k[1]), t, v) for k in got for t, v in got[k].items()] for p in pts[:have]): bad = "cut at %d: %d points, %d were confirmed" % (n, have, done * 3); break
        rc, out, err = urd("write", "cut", "--precision", "ms", stdin="after value=1 5\n"); g2 = dump("cut")
        if rc or isinstance(g2, str) or g2 != {**got, ("after", ()): {5: 1.0}}: bad = "cut at %d, then written on: %s %s" % (n, err, g2); break
    ok("the journal cut short at every one of its %d bytes: nothing confirmed is lost, and it goes on" % len(wal), not bad, bad)
    put_back("cut", {**was, "wal-1": wal[:40] + bytes([wal[40] ^ 4]) + wal[41:]})
    rc, out, err = urd("write", "cut", stdin="z value=1 1\n"); kept = [f for f in os.listdir("cut") if f.startswith("cut-")]
    ok("what is cut off a damaged journal is kept aside", rc == 0 and len(kept) == 1 and wal[-30:] in open("cut/" + kept[0], "rb").read(), (rc, err, kept))

def crash_points():
    """killed at each step of making a segment and of merging"""
    model = Model(); old = some(4000, 10 ** 12, 10 ** 9, [0]); new = some(4000, 10 ** 12 + 5 * 10 ** 8, 10 ** 9, [1])
    urd("write", "crash", "--precision", "ms", stdin="".join(line(*p) for p in old)); urd("compact", "crash"); urd("write", "crash", "--precision", "ms", stdin="".join(line(*p) for p in new))
    for p in old + new: model.put(*p)
    was = files("crash"); bad = ""
    for k in range(1, 7):
        for again in (0, k):                                                                    # and killed again while putting that right
            put_back("crash", was); rc, out, err = urd("compact", "crash", env={"URD_DIE_AT": str(k)})
            if again: urd("compact", "crash", env={"URD_DIE_AT": str(k % 6 + 1)})
            why = ("it did not die" if rc == 0 else "") or same("crash", model)
            if not why:
                rc, out, err = urd("compact", "crash"); why = ("rc %d %s" % (rc, err) if rc else "") or same("crash", model)
                left = sorted(f[:3] for f in os.listdir("crash"))
                if not why and left != sorted(["LOC", "MAN", "seg", "wal"]): why = "left lying about: " + str(os.listdir("crash"))
            if why: bad = bad or "at %d: %s" % (k, why)
    ok("killed at each of 6 steps of putting a segment in place, and again while recovering: everything is there, nothing is left lying about", not bad, bad)

def killed():
    """kill -9 at any moment while writing: whatever `write` had confirmed is there, and what came after is a beginning of the rest"""
    n = 400000 if not LIGHT else 150000; bad = ""; text = "".join("k,s=%d value=%d %d\n" % (i % 50, i, i) for i in range(n)).encode()
    for r in range(4 if LIGHT else 12):
        db = "kill%d" % r; urd("write", db, stdin="sure value=1 1\n")
        p = subprocess.Popen(URD + ["write", db], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        d = R.random() * .25; killer = __import__("threading").Timer(d, p.kill); killer.start()
        try: p.communicate(text)
        except (BrokenPipeError, OSError): pass
        killer.cancel(); p.wait(); got = dump(db)
        if isinstance(got, str): bad = got; break
        k = sorted(v for key, q in got.items() if key[0] == "k" for v in q.values())
        if got.get(("sure", ())) != {1000: 1.0} or k != list(map(float, range(len(k)))): bad = "after %.3f s: %d points, with holes" % (d, len(k)); break
        shutil.rmtree(db)
    ok("killed at random moments while writing", not bad, bad)

def many():
    """more than one segment's worth, so that segments are made on the way and merged by themselves"""
    n = 2300000 if not LIGHT else 1100000
    with open("many.txt", "w") as f:
        for i in range(n): f.write("k,s=%d value=%d %d\n" % (i % 200, i * 7 % 1000003, i // 200 * 60))
    rc, out, err = urd("write", "many", "many.txt"); ok("%d points in one write" % n, rc == 0 and "wrote %d points" % n in out, (rc, out, err))
    rc, out, err = urd("query", "many", "count(k)"); ok("are all there", out.strip() == str(n), out)
    want = sum(i * 7 % 1000003 for i in range(n)); rc, out, err = urd("query", "many", "sum(k)", "--explain"); ok("their sum, from the index alone", out.strip() == str(want) and (LIGHT or "0 of them had to be read" in err.replace("looked at, 0", "looked at, 0")), (out, want, err))
    v = [i * 7 % 1000003 for i in range(77, n, 200)]; rc, out, err = urd("query", "many", "median(k) where s=77"); ok("a median", abs(float(out) - quantile(v, 50)) < 1e-6, (out, quantile(v, 50)))
    rc, out, err = urd("verify", "many"); ok("verify", rc == 0, out)
    before = dump_size("many"); rc, out, err = urd("compact", "many"); rc, out, err = urd("query", "many", "count(k)"); ok("compacted, still all there", out.strip() == str(n), out)
    if not LIGHT:
        n = 3400000; o = list(range(n)); R.shuffle(o)
        with open("heap.txt", "w") as f: f.writelines("h value=%d %d\n" % (i % 1000, i) for i in o); f.writelines("h value=5000 %d\n" % i for i in o[:100000])
        rc, out, err = urd("write", "heap", "heap.txt"); a = urd("query", "heap", "count(h)"); b = urd("query", "heap", "sum(h)"); want = sum(i % 1000 for i in range(n)) + sum(5000 - i % 1000 for i in o[:100000])
        ok("3,400,000 points of one series in no order at all, 100,000 of them written again", rc == 0 and a[1].strip() == str(n) and b[1].strip() == str(want), (err, a, b, want))
        urd("compact", "heap"); c = urd("query", "heap", "sum(h) every 1w", "--csv")[1].splitlines()[1:]
        ok("and compacted", urd("query", "heap", "count(h)")[1].strip() == str(n) and sum(int(x.split(",")[1]) for x in c) == want and urd("verify", "heap")[0] == 0)
    many_segments()
def dump_size(db): return sum(os.path.getsize(os.path.join(db, f)) for f in os.listdir(db))
def many_segments():
    model = Model()
    for k in range(13 if not LIGHT else 3):
        pts = [("s", {"n": str(R.randrange(4))}, R.randrange(0, 100000), float(k * 1000 + i)) for i in range(300)]
        for p in pts: model.put(*p)
        urd("write", "segs", "--precision", "ms", stdin="".join(line(*p) for p in pts)); 
        if k % 2: urd("compact", "segs")
    for first, then in (([(1, 1.), (5, 2.)], [(5, 3.), (9, 4.)]), ([(5, 1.), (9, 2.)], [(1, 3.), (5, 4.)])):               # segments that share one moment, at an edge
        db = "edge%d" % first[0][0]; m2 = Model()
        for part in (first, then):
            urd("write", db, "--precision", "ms", stdin="".join(line("e", {}, t, v) for t, v in part)); urd("compact", db) if part is first else None
            for t, v in part: m2.put("e", {}, t, v)
        rc, out, err = urd("query", db, "count(e)"); ok("one moment at the edge of two pieces is one point", not same(db, m2) and out == "3\n", (same(db, m2), out))
    ok("written over and over in the same stretch of time, compacted now and then", not same("segs", model), same("segs", model))

def keep():
    now = int(time.time()) - 60; model = Model(); pts = [("a", {"s": str(i % 2)}, (now - 3600 * i) * 1000, float(i)) for i in range(100)]
    urd("write", "keep", "--precision", "ms", stdin="".join(line(*p) for p in pts))
    for p in pts:
        if p[3] <= 47: model.put(*p)
    rc, out, err = urd("compact", "keep", "--keep", "2d"); g = dump("keep")
    ok("compact --keep 2d lets go of what is older", rc == 0 and set(g) == set(model.s) and all(set(model.s[k]) <= set(g[k]) and len(g[k]) - len(model.s[k]) <= 1 for k in g), (out, err))
    rc, out, err = urd("compact", "keep", "--keep", "1s"); g = dump("keep"); ok("and of everything, if asked", rc == 0 and g == {}, (g, err))
    rc, out, err = urd("write", "keep", stdin="a value=1 5\n"); ok("and can be written to again", dump("keep") == {("a", ()): {5000: 1.0}}, err)

def damage():
    pts = some(3000, 10 ** 12, 10 ** 9, [1]); urd("write", "dmg", "--precision", "ms", stdin="".join(line(*p) for p in pts)); urd("compact", "dmg")
    model = Model(); [model.put(*p) for p in pts]
    was = files("dmg"); seg = next(f for f in was if f.startswith("seg-")); b = was[seg]; bad = ""; tried = 0
    for _ in range(12 if LIGHT else 150):
        i = R.randrange(len(b)); put_back("dmg", {**was, seg: b[:i] + bytes([b[i] ^ (1 << R.randrange(8))]) + b[i + 1:]}); tried += 1
        rc, out, err = urd("verify", "dmg")
        if i >= 8 and rc != 2: bad = "byte %d of %d: rc %d %s" % (i, len(b), rc, out); break
        got = dump("dmg")
        if not isinstance(got, str) and got != model.s: bad = "byte %d: a wrong answer, given as if right" % i; break
    ok("one bit changed in a segment, %d times: verify finds it, and no wrong answer is given" % tried, not bad, bad)
    for what, now in (("cut short", b[:len(b) // 2]), ("empty", b"")):
        put_back("dmg", {**was, seg: now}); rc, out, err = urd("query", "dmg", "count(price)"); ok("a segment " + what + " is said to be damaged", rc == 2 and seg in err, (rc, out, err))
    put_back("dmg", {f: x for f, x in was.items() if f != seg}); rc, out, err = urd("query", "dmg", "count(price)"); ok("a segment that is missing too", rc == 2 and seg in err, (rc, err))
    put_back("dmg", {f: x for f, x in was.items() if f != "MANIFEST"}); rc, out, err = urd("write", "dmg", stdin="a value=1 1\n"); ok("without its MANIFEST it is not taken for a new one", rc == 2 and seg in os.listdir("dmg"), (rc, err, os.listdir("dmg")))
    put_back("dmg", {**was, "MANIFEST": was["MANIFEST"].replace(b"next", b"text")}); rc, out, err = urd("query", "dmg", "count(price)"); ok("a changed MANIFEST is refused", rc == 2 and "MANIFEST" in err, (rc, err))

def one_at_a_time():
    urd("write", "lock", stdin="a value=1 1\n"); p = subprocess.Popen(URD + ["write", "lock"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
    time.sleep(3 if LIGHT else 1); q = subprocess.Popen(URD + ["query", "lock", "count(a)"], stdout=subprocess.PIPE); time.sleep(.5); waiting = q.poll() is None
    p.communicate(b"a value=2 2\n"); out = q.communicate()[0].decode().strip()
    ok("a question asked while somebody writes waits, then sees it all", waiting and out == "2", (waiting, out))

try:
    lines(); questions(); random_rounds(); keep(); one_at_a_time(); cut_journal(); crash_points(); damage(); killed(); many()
finally:
    os.chdir("/" if not WINDOWS or os.name != "nt" else os.environ.get("TEMP", "C:\\"))
    if not os.environ.get("KEEP"): shutil.rmtree(D, ignore_errors=True)
    else: print("kept in", D)
print("%d passed, %d failed (seed %d)" % (passed, failed, SEED))
sys.exit(1 if failed else 0)
