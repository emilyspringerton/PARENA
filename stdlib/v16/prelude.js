// stdlib/v16/prelude.js -- the part of V16's library that is written in JavaScript. scripts/gen_js_prelude.py turns
// it into prelude.prn (the engine runs it at the start of every context); edit this file, not that one.
// Names that start with # are the engine's own functions.

//// language objects
Math.PI = 3.141592653589793; Math.E = 2.718281828459045; Math.LN2 = 0.6931471805599453; Math.LN10 = 2.302585092994046;
Math.LOG2E = 1.4426950408889634; Math.LOG10E = 0.4342944819032518; Math.SQRT2 = 1.4142135623730951; Math.SQRT1_2 = 0.7071067811865476;
Math.fround = x => +x; Math.log1p = x => Math.log(1 + x); Math.expm1 = x => Math.exp(x) - 1;
Math.sinh = x => (Math.exp(x) - Math.exp(-x)) / 2; Math.cosh = x => (Math.exp(x) + Math.exp(-x)) / 2;
Math.tanh = x => x > 20 ? 1 : x < -20 ? -1 : (Math.exp(2 * x) - 1) / (Math.exp(2 * x) + 1);
Math.imul = (a, b) => { const h = (a >>> 16) & 65535, l = a & 65535; return (l * b + (((h * b) << 16) >>> 0)) | 0; };
Math.clz32 = x => { x = x >>> 0; let n = 32; while (x) { x = x >>> 1; n--; } return n; };
Number.MAX_SAFE_INTEGER = 9007199254740991; Number.MIN_SAFE_INTEGER = -9007199254740991; Number.EPSILON = 2.220446049250313e-16;
Number.MAX_VALUE = 1.7976931348623157e308; Number.MIN_VALUE = 5e-324; Number.POSITIVE_INFINITY = Infinity;
Number.NEGATIVE_INFINITY = -Infinity; Number.NaN = NaN; Number.parseFloat = parseFloat; Number.parseInt = parseInt;
Number.isNaN = x => typeof x === 'number' && isNaN(x); Number.isFinite = x => typeof x === 'number' && isFinite(x);
Number.isInteger = x => Number.isFinite(x) && Math.floor(x) === x;
Number.isSafeInteger = x => Number.isInteger(x) && Math.abs(x) <= 9007199254740991;
Symbol.iterator = '@@iterator'; Symbol.asyncIterator = '@@asyncIterator'; Symbol.toPrimitive = '@@toPrimitive'; Symbol.toStringTag = '@@toStringTag';
Symbol.hasInstance = '@@hasInstance'; Symbol.for = k => '@@for ' + k;
Object.values = o => Object.keys(o).map(k => o[k]);
Object.entries = o => Object.keys(o).map(k => [k, o[k]]);
Object.assign = (t, ...src) => { for (const s of src) if (s != null) for (const k of Object.keys(s)) t[k] = s[k]; return t; };
Object.fromEntries = it => { const o = {}; for (const [k, v] of it) o[k] = v; return o; };
Object.getOwnPropertyNames = o => Object.keys(o);
Object.getOwnPropertySymbols = o => [];
Object.is = (a, b) => a === b ? a !== 0 || 1 / a === 1 / b : a !== a && b !== b;
Object.hasOwn = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
Object.freeze = o => #freeze(o); Object.isFrozen = o => #isfrozen(o); Object.seal = o => o; Object.isSealed = o => #isfrozen(o);
Object.preventExtensions = o => o; Object.isExtensible = o => !#isfrozen(o);
Object.defineProperty = (o, k, d) => {
  if (d.get || d.set) return #def(o, k, d.get, d.set);
  if ('value' in d || !(k in o)) o[k] = d.value;
  return o;
};
Object.defineProperties = (o, ds) => { for (const k of Object.keys(ds)) Object.defineProperty(o, k, ds[k]); return o; };
Object.getOwnPropertyDescriptor = (o, k) => { const d = #desc(o, k); return d ? { get: d[0], set: d[1], enumerable: true, configurable: true } : Object.hasOwn(o, k) ? { value: o[k], writable: true, enumerable: true, configurable: true } : undefined; };
Object.create = (p, ds) => { const o = Object.setPrototypeOf({}, p); if (ds) Object.defineProperties(o, ds); return o; };
Object.groupBy = (it, f) => { const r = {}; let i = 0; for (const x of it) { const k = f(x, i++); (r[k] ||= []).push(x); } return r; };
Object.prototype.valueOf = function () { return this; };
Object.prototype.toLocaleString = function () { return this.toString(); };
Object.prototype.isPrototypeOf = function (o) { while (o != null) { o = Object.getPrototypeOf(o); if (o === this) return true; } return false; };
Object.prototype.propertyIsEnumerable = function (k) { return Object.hasOwn(this, k); };
#def(Object.prototype, '__proto__', function () { return Object.getPrototypeOf(this); }, function (p) { Object.setPrototypeOf(this, p); });
Boolean.prototype.toString = function () { return this ? 'true' : 'false'; };
Boolean.prototype.valueOf = function () { return this; };
Number.prototype.valueOf = function () { return this; };
Number.prototype.toLocaleString = function (l, o) {
  const min = o && o.minimumFractionDigits || 0, max = o && o.maximumFractionDigits !== undefined ? o.maximumFractionDigits : Math.max(3, min);
  let [i, f = ''] = Math.abs(this).toFixed(max).split('.');
  while (f.length > min && f.endsWith('0')) f = f.slice(0, -1);
  let r = ''; while (i.length > 3) { r = ',' + i.slice(-3) + r; i = i.slice(0, -3); }
  return (this < 0 ? '-' : '') + i + r + (f ? '.' + f : '');
};
Function.prototype.toString = function () { return 'function ' + this.name + '() { [native code] }'; };
#def(Error.prototype, 'stack', function () { return this.toString(); });
Error.prototype.toString = function () { return this.message ? this.name + ': ' + this.message : this.name; };
Error.captureStackTrace = () => {};
globalThis = new Proxy({}, {
  get: (t, k) => #gget(k), set: (t, k, v) => { #gset(k, v); return true; }, has: (t, k) => #ghas(k),
  deleteProperty: (t, k) => { #gdel(k); return true; }, ownKeys: () => []
});
queueMicrotask = f => #job(f);
structuredClone = x => {
  if (Array.isArray(x)) return x.map(structuredClone);
  if (x instanceof Map) return new Map([...x].map(structuredClone));
  if (x instanceof Set) return new Set([...x].map(structuredClone));
  if (x instanceof Date) return new Date(x.getTime());
  if (x && typeof x === 'object') { const o = {}; for (const k of Object.keys(x)) o[k] = structuredClone(x[k]); return o; }
  return x;
};
Reflect = {
  get: (o, k) => o[k], set: (o, k, v) => { o[k] = v; return true; }, has: (o, k) => k in o, ownKeys: o => Object.keys(o),
  deleteProperty: (o, k) => delete o[k], getPrototypeOf: o => Object.getPrototypeOf(o), setPrototypeOf: (o, p) => { Object.setPrototypeOf(o, p); return true; },
  apply: (f, t, a) => f.apply(t, a), construct: (f, a) => new f(...a), defineProperty: (o, k, d) => { Object.defineProperty(o, k, d); return true; }
};
console.table = console.log; console.dir = console.log; console.trace = console.log; console.group = console.log; console.groupCollapsed = console.log;
console.groupEnd = () => {}; console.clear = () => {}; console.assert = (c, ...a) => { if (!c) console.error('Assertion failed:', ...a); };
#times = {}; console.time = (k = 'default') => { #times[k] = #now(); }; console.timeLog = (k = 'default') => console.log(k + ': ' + (#now() - #times[k]) + 'ms');
console.timeEnd = console.timeLog; #counts = {}; console.count = (k = 'default') => console.log(k + ': ' + (#counts[k] = (#counts[k] || 0) + 1));

//// arrays
#gen.next = function (v) {
  if (#costate(this['#co']) === 3) return { value: undefined, done: true };
  const r = #resume(this['#co'], 0, v);
  return { value: r, done: #costate(this['#co']) === 3 };
};
#gen.return = function (v) { #costate(this['#co'], 3); return { value: v, done: true }; };
#gen.throw = function (e) {
  if (#costate(this['#co']) === 3) throw e;
  const r = #resume(this['#co'], 1, e);
  return { value: r, done: #costate(this['#co']) === 3 };
};
#gen[Symbol.iterator] = function () { return this; };
class #ArrayIterator {
  constructor(a) { this['#a'] = a; this['#i'] = 0; }
  next() { const i = this['#i']++, a = this['#a']; return i < a.length ? { value: a[i], done: false } : { value: undefined, done: true }; }
  [Symbol.iterator]() { return this['#i'] ? this['#a'].slice(this['#i']) : this['#a']; }
  map(f) { return new #ArrayIterator(this['#a'].map(f)); }
  filter(f) { return new #ArrayIterator(this['#a'].filter(f)); }
  forEach(f) { this['#a'].forEach(f); }
  toArray() { return this['#a'].slice(this['#i']); }
}
#from = (n, f) => { const r = []; for (let i = 0; i < n; i++) r.push(f(i)); return r; };
Array.from = (it, f) => {
  if (it == null) throw new TypeError(it + ' is not iterable');
  const a = typeof it === 'string' || Array.isArray(it) || it[Symbol.iterator] || it['#co'] !== undefined ? [...it] : #from(it.length || 0, i => it[i]);
  return f ? a.map((x, i) => f(x, i)) : a;
};
Array.of = (...a) => a;
Object.assign(Array.prototype, {
  at(i) { i = Math.trunc(i) || 0; return this[i < 0 ? this.length + i : i]; },
  fill(v, s = 0, e = this.length) { if (s < 0) s = Math.max(0, this.length + s); if (e < 0) e = this.length + e; for (let i = s; i < e && i < this.length; i++) this[i] = v; return this; },
  lastIndexOf(v) { for (let i = this.length - 1; i >= 0; i--) if (this[i] === v) return i; return -1; },
  findLast(f) { for (let i = this.length - 1; i >= 0; i--) if (f(this[i], i, this)) return this[i]; },
  findLastIndex(f) { for (let i = this.length - 1; i >= 0; i--) if (f(this[i], i, this)) return i; return -1; },
  flat(d = 1) { const r = []; for (const x of this) if (Array.isArray(x) && d > 0) r.push(...x.flat(d - 1)); else r.push(x); return r; },
  flatMap(f) { return this.map(f).flat(); },
  reduceRight(f, ...init) {
    let i = this.length - 1, a;
    if (init.length) a = init[0]; else { if (i < 0) throw new TypeError('Reduce of empty array with no initial value'); a = this[i--]; }
    for (; i >= 0; i--) a = f(a, this[i], i, this);
    return a;
  },
  keys() { return new #ArrayIterator(this.map((x, i) => i)); },
  values() { return new #ArrayIterator(this); },
  entries() { return new #ArrayIterator(this.map((x, i) => [i, x])); },
  toReversed() { return this.slice().reverse(); },
  toSorted(f) { return this.slice().sort(f); },
  toSpliced(...a) { const r = this.slice(); r.splice(...a); return r; },
  with(i, v) { const r = this.slice(); r[i < 0 ? r.length + i : i] = v; return r; },
  toString() { return this.join(','); },
  toLocaleString() { return this.map(x => x == null ? '' : x.toLocaleString()).join(','); }
});
Array.prototype[Symbol.iterator] = Array.prototype.values;

//// strings and regular expressions
#subst = (t, m, s) => t.includes('$') ? t.split('$$').map(p => #dollar(p, m, s)).join('$') : t;
#dollar = (p, m, s) => {
  let r = '', i = 0;
  while (true) {
    const j = p.indexOf('$', i);
    if (j < 0) return r + p.slice(i);
    r += p.slice(i, j); const c = p[j + 1]; i = j + 2;
    if (c === '&') r += m[0]; else if (c === '`') r += s.slice(0, m.index); else if (c === "'") r += s.slice(m.index + m[0].length);
    else if (c === '<' && m.groups) { const e = p.indexOf('>', i); r += m.groups[p.slice(i, e)] ?? ''; i = e + 1; }
    else if (c >= '0' && c <= '9') { let n = +c; const d = p[i]; if (d >= '0' && d <= '9' && n * 10 + +d < m.length) { n = n * 10 + +d; i++; } if (n > 0 && n < m.length) r += m[n] ?? ''; else r += '$' + c; }
    else { r += '$'; i = j + 1; }
  }
};
#replaced = (f, m, s) => typeof f === 'function' ? String(m.groups ? f(...m, m.index, s, m.groups) : f(...m, m.index, s)) : #subst(String(f), m, s);
#isre = p => p instanceof RegExp;
#allmatches = (re, s) => {
  const r = []; let i = 0;
  while (i <= s.length) { const m = #rxexec(re, s, i, re.sticky); if (!m) break; r.push(m); i = m.index + (m[0].length || 1); }
  return r;
};
Object.assign(String.prototype, {
  toString() { return #tostr(this); }, valueOf() { return #tostr(this); },
  at(i) { return this[i < 0 ? this.length + i : i]; },
  concat(...a) { return this + a.join(''); },
  substr(i, n = this.length) { if (i < 0) i = Math.max(0, this.length + i); return this.substring(i, i + Math.max(0, n)); },
  padStart(n, p = ' ') { const k = n - this.length; return k > 0 && p ? p.repeat(Math.ceil(k / p.length)).slice(0, k) + this : this + ''; },
  padEnd(n, p = ' ') { const k = n - this.length; return k > 0 && p ? this + p.repeat(Math.ceil(k / p.length)).slice(0, k) : this + ''; },
  trimStart() { let i = 0; while (i < this.length && this[i].trim() === '') i++; return this.slice(i); },
  trimEnd() { let i = this.length; while (i > 0 && this[i - 1].trim() === '') i--; return this.slice(0, i); },
  localeCompare(o) { const a = this.toLowerCase(), b = String(o).toLowerCase(); return a < b ? -1 : a > b ? 1 : this < o ? 1 : this > o ? -1 : 0; },
  normalize() { return this + ''; }, toLocaleUpperCase() { return this.toUpperCase(); }, toLocaleLowerCase() { return this.toLowerCase(); },
  split(p, n) {
    if (!#isre(p)) return this.#split(p, n);
    const r = []; let i = 0;
    for (const m of #allmatches(p, this)) { if (m[0] === '' && (m.index === 0 || m.index >= this.length)) continue; r.push(this.slice(i, m.index), ...m.slice(1)); i = m.index + m[0].length; }
    r.push(this.slice(i));
    return n === undefined ? r : r.slice(0, n);
  },
  replace(p, f) {
    const s = this + '';
    if (!#isre(p)) { p = String(p); const i = s.indexOf(p); if (i < 0) return s; const m = [p]; m.index = i; return s.slice(0, i) + #replaced(f, m, s) + s.slice(i + p.length); }
    const ms = p.global ? #allmatches(p, s) : [p.exec(s)].filter(x => x), r = []; let i = 0;
    for (const m of ms) { r.push(s.slice(i, m.index), #replaced(f, m, s)); i = m.index + m[0].length; }
    if (p.global) p.lastIndex = 0;
    r.push(s.slice(i));
    return r.join('');
  },
  replaceAll(p, f) {
    if (#isre(p)) return this.replace(p, f);
    const s = this + '', r = []; p = String(p); let i = 0;
    while (true) { const j = s.indexOf(p, i); if (j < 0) break; const m = [p]; m.index = j; r.push(s.slice(i, j), #replaced(f, m, s)); i = j + p.length; if (!p) { if (j >= s.length) break; r.push(s[j]); i = j + 1; } }
    r.push(s.slice(i));
    return r.join('');
  },
  match(p) { if (!#isre(p)) p = new RegExp(p); if (!p.global) return p.exec(this); const a = #allmatches(p, this + '').map(m => m[0]); return a.length ? a : null; },
  matchAll(p) { return new #ArrayIterator(#allmatches(#isre(p) ? p : new RegExp(p), this + '')); },
  search(p) { const m = #rxexec(#isre(p) ? p : new RegExp(p), this + '', 0); return m ? m.index : -1; }
});
String.prototype[Symbol.iterator] = function () { return new #ArrayIterator(#iter(this + '')); };
String.raw = (a, ...v) => a.join('');
Object.assign(RegExp.prototype, {
  exec(s) {
    s = String(s); const g = this.global || this.sticky;
    const m = #rxexec(this, s, g ? this.lastIndex : 0, this.sticky);
    if (g) this.lastIndex = m ? m.index + m[0].length : 0;
    return m;
  },
  test(s) { return this.exec(s) !== null; },
  toString() { return '/' + this.source + '/' + this.flags; }
});
RegExp.escape = s => String(s).replace(/[\\^$.*+?()[\]{}|\/]/g, '\\$&');
#def(RegExp.prototype, 'global', function () { return this.flags.includes('g'); });
#def(RegExp.prototype, 'sticky', function () { return this.flags.includes('y'); });
#def(RegExp.prototype, 'ignoreCase', function () { return this.flags.includes('i'); });
#def(RegExp.prototype, 'multiline', function () { return this.flags.includes('m'); });

//// Map, Set, WeakMap, WeakSet
// entries sit in two arrays; an index object finds them by a text key (objects are found by looking)
#key = k => typeof k === 'string' ? 's' + k : typeof k === 'number' ? 'n' + (k === 0 ? 0 : k) : k === null || typeof k !== 'object' && typeof k !== 'function' ? 'p' + k : null;
Map = class Map {
  constructor(it) { this['#k'] = []; this['#v'] = []; this['#x'] = {}; if (it != null) for (const [k, v] of it) this.set(k, v); }
  ['#at'](k) { const t = #key(k); if (t === null) return this['#k'].indexOf(k); const i = this['#x'][t]; return typeof i === 'number' ? i : -1; }
  get size() { return this['#k'].length; }
  get(k) { const i = this['#at'](k); return i < 0 ? undefined : this['#v'][i]; }
  has(k) { return this['#at'](k) >= 0; }
  set(k, v) {
    const i = this['#at'](k);
    if (i >= 0) { this['#v'][i] = v; return this; }
    const t = #key(k); if (t !== null) this['#x'][t] = this['#k'].length;
    this['#k'].push(k); this['#v'].push(v); return this;
  }
  delete(k) {
    const i = this['#at'](k); if (i < 0) return false;
    this['#k'].splice(i, 1); this['#v'].splice(i, 1);
    const x = {}; this['#k'].forEach((q, j) => { const t = #key(q); if (t !== null) x[t] = j; }); this['#x'] = x;
    return true;
  }
  clear() { this['#k'] = []; this['#v'] = []; this['#x'] = {}; }
  forEach(f, t) { const ks = this['#k'].slice(); for (const k of ks) f.call(t, this.get(k), k, this); }
  keys() { return new #ArrayIterator(this['#k'].slice()); }
  values() { return new #ArrayIterator(this['#v'].slice()); }
  entries() { return new #ArrayIterator(this['#k'].map((k, i) => [k, this['#v'][i]])); }
  [Symbol.iterator]() { return this['#k'].map((k, i) => [k, this['#v'][i]]); }
  static groupBy(it, f) { const m = new Map(); let i = 0; for (const x of it) { const k = f(x, i++); if (m.has(k)) m.get(k).push(x); else m.set(k, [x]); } return m; }
};
Set = class Set {
  constructor(it) { this['#m'] = new Map(); if (it != null) for (const x of it) this['#m'].set(x, x); }
  get size() { return this['#m'].size; }
  has(x) { return this['#m'].has(x); }
  add(x) { this['#m'].set(x, x); return this; }
  delete(x) { return this['#m'].delete(x); }
  clear() { this['#m'].clear(); }
  forEach(f, t) { for (const x of this) f.call(t, x, x, this); }
  keys() { return this['#m'].keys(); } values() { return this['#m'].keys(); }
  entries() { return this['#m'].entries(); }
  [Symbol.iterator]() { return [...this['#m'].keys()]; }
  union(o) { return new Set([...this, ...o]); }
  intersection(o) { return new Set([...this].filter(x => o.has(x))); }
  difference(o) { return new Set([...this].filter(x => !o.has(x))); }
  isSubsetOf(o) { return [...this].every(x => o.has(x)); }
};
WeakMap = class WeakMap extends Map {}; WeakSet = class WeakSet extends Set {};
WeakRef = class WeakRef { constructor(o) { this['#o'] = o; } deref() { return this['#o']; } };

//// promises
Promise = class Promise {
  constructor(f) {
    this['#s'] = 0; this['#w'] = [];
    const [ok, no] = #settlers(this);
    try { f(ok, no); } catch (e) { no(e); }
  }
  then(ok, no) {
    const p = new Promise(() => {});
    this['#w'].push([p, ok, no]); if (this['#s']) #flush(this);
    return p;
  }
  catch(no) { return this.then(undefined, no); }
  finally(f) { return this.then(v => Promise.resolve(f()).then(() => v), e => Promise.resolve(f()).then(() => { throw e; })); }
  static resolve(v) { return v instanceof Promise ? v : new Promise(r => r(v)); }
  static reject(e) { return new Promise((r, no) => no(e)); }
  static withResolvers() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; }
  static all(ps) { return new Promise((ok, no) => { ps = [...ps]; const r = ps.map(() => undefined); let n = ps.length; if (!n) ok(r); ps.forEach((p, i) => Promise.resolve(p).then(v => { r[i] = v; if (!--n) ok(r); }, no)); }); }
  static allSettled(ps) { return new Promise(ok => { ps = [...ps]; const r = ps.map(() => undefined); let n = ps.length; const put = (i, x) => { r[i] = x; if (!--n) ok(r); }; if (!n) ok(r); ps.forEach((p, i) => Promise.resolve(p).then(value => put(i, { status: 'fulfilled', value }), reason => put(i, { status: 'rejected', reason }))); }); }
  static race(ps) { return new Promise((ok, no) => { for (const p of ps) Promise.resolve(p).then(ok, no); }); }
  static any(ps) { return new Promise((ok, no) => { ps = [...ps]; const errors = []; let n = ps.length; ps.forEach((p, i) => Promise.resolve(p).then(ok, e => { errors[i] = e; if (!--n) { const x = new Error('All promises were rejected'); x.name = 'AggregateError'; x.errors = errors; no(x); } })); }); }
};
// the two functions that settle promise p; only the first call of either counts
#settlers = p => {
  let done = false;
  const no = e => { if (!done) { done = true; #settle(p, 2, e); } };
  const ok = v => {
    if (done) return; done = true;
    if (v === p) return #settle(p, 2, new TypeError('Chaining cycle detected for promise'));
    let t; try { t = v !== null && (typeof v === 'object' || typeof v === 'function') ? v.then : undefined; } catch (e) { return #settle(p, 2, e); }
    if (typeof t !== 'function') return #settle(p, 1, v);
    #job(() => { const [a, b] = #settlers(p); try { t.call(v, a, b); } catch (e) { b(e); } });
  };
  return [ok, no];
};
#settle = (p, s, v) => { p['#s'] = s; p['#v'] = v; if (s === 2 && !p['#w'].length) #job(() => #job(() => { if (!p['#h']) #unhandled(v); })); #flush(p); };
#unhandled = e => console.error('Uncaught (in promise)', e);
#flush = p => {
  const w = p['#w']; p['#w'] = []; if (w.length) p['#h'] = true;
  for (const [q, ok, no] of w) #job(() => {
    const f = p['#s'] === 1 ? ok : no, [a, b] = #settlers(q);
    if (typeof f !== 'function') return p['#s'] === 1 ? a(p['#v']) : b(p['#v']);
    let r; try { r = f(p['#v']); } catch (e) { return b(e); }
    a(r);
  });
};
#keep(0, function (g) {
  return new Promise((ok, no) => {
    const step = (mode, v) => { // (g itself, not its number, keeps the frame from being collected)
      let r; try { r = #resume(g['#co'], mode, v); } catch (e) { return no(e); }
      if (#costate(g['#co']) === 3) ok(r); else Promise.resolve(r).then(v => step(0, v), e => step(1, e));
    };
    step(0);
  });
});

//// dates
#days = (y, m) => { y += Math.floor(m / 12); m = (m % 12 + 12) % 12; const a = m < 2 ? y - 1 : y, e = Math.floor(a / 400), q = a - e * 400, d = Math.floor((153 * ((m + 10) % 12) + 2) / 5); return e * 146097 + q * 365 + Math.floor(q / 4) - Math.floor(q / 100) + d - 719468; };
#civil = t => {
  const z = Math.floor(t / 864e5) + 719468, e = Math.floor(z / 146097), o = z - e * 146097;
  const q = Math.floor((o - Math.floor(o / 1460) + Math.floor(o / 36524) - Math.floor(o / 146096)) / 365), d = o - (365 * q + Math.floor(q / 4) - Math.floor(q / 100)), p = Math.floor((5 * d + 2) / 153);
  const m = p < 10 ? p + 2 : p - 10, ms = t - Math.floor(t / 864e5) * 864e5;
  return [q + e * 400 + (m < 2 ? 1 : 0), m, d - Math.floor((153 * p + 2) / 5) + 1, Math.floor(ms / 36e5), Math.floor(ms / 6e4) % 60, Math.floor(ms / 1e3) % 60, ms % 1e3, (Math.floor(t / 864e5) % 7 + 11) % 7];
};
#utc = (y, m = 0, d = 1, h = 0, i = 0, s = 0, ms = 0) => (#days(y, m) + d - 1) * 864e5 + h * 36e5 + i * 6e4 + s * 1e3 + ms;
#local = t => t + #tz(t) * 6e4;
#mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']; #dow = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
#long = { Jan: 'January', Feb: 'February', Mar: 'March', Apr: 'April', Jun: 'June', Jul: 'July', Aug: 'August', Sep: 'September', Oct: 'October', Nov: 'November', Dec: 'December', Sun: 'Sunday', Mon: 'Monday', Tue: 'Tuesday', Wed: 'Wednesday', Thu: 'Thursday', Fri: 'Friday', Sat: 'Saturday' };
#p2 = (n, k = 2) => String(n).padStart(k, '0');
#dateparse = s => {
  let m = /^(\d{4})-(\d\d)(?:-(\d\d))?(?:[T ](\d\d):(\d\d)(?::(\d\d)(?:\.(\d{1,3})\d*)?)?(Z|[+-]\d\d:?\d\d)?)?$/.exec(s.trim());
  if (m) {
    const t = #utc(+m[1], m[2] - 1, +(m[3] || 1), +(m[4] || 0), +(m[5] || 0), +(m[6] || 0), m[7] ? +m[7].padEnd(3, '0') : 0), z = m[8];
    if (!z) return m[4] ? #local(t) : t;
    return z === 'Z' ? t : t - (z[0] === '-' ? -1 : 1) * (+z.slice(1, 3) * 60 + +z.slice(-2)) * 6e4;
  }
  m = /(?:(\d{1,2})\s+)?([A-Za-z]{3})[a-z]*\.?\s+(?:(\d{1,2}),?\s+)?(\d{4})(?:\s+(\d\d?):(\d\d)(?::(\d\d))?)?\s*(GMT|UTC|Z)?/.exec(s);
  if (m) { const k = #mon.findIndex(x => x.toLowerCase() === m[2].toLowerCase()); if (k >= 0) { const t = #utc(+m[4], k, +(m[1] || m[3] || 1), +(m[5] || 0), +(m[6] || 0), +(m[7] || 0)); return m[8] ? t : #local(t); } }
  m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})(?:,?\s+(\d\d?):(\d\d)(?::(\d\d))?)?/.exec(s);
  return m ? #local(#utc(+m[3], m[1] - 1, +m[2], +(m[4] || 0), +(m[5] || 0), +(m[6] || 0))) : NaN;
};
Date = class Date {
  constructor(...a) {
    const x = a[0];
    this['#t'] = !a.length ? #now() : a.length > 1 ? #local(#utc(...a)) : x instanceof Date ? x['#t'] : typeof x === 'string' ? #dateparse(x) : +x;
  }
  ['#c']() { const t = this['#t']; return #civil(t - #tz(t) * 6e4); }
  ['#set'](i, v, utc) { const c = utc ? #civil(this['#t']) : this['#c'](); v.forEach((x, k) => { if (x !== undefined) c[i + k] = x; }); const t = #utc(...c.slice(0, 7)); return this['#t'] = utc ? t : #local(t); }
  getTime() { return this['#t']; } valueOf() { return this['#t']; } setTime(t) { return this['#t'] = +t; }
  getTimezoneOffset() { return #tz(this['#t']); } getYear() { return this.getFullYear() - 1900; }
  toISOString() { if (isNaN(this['#t'])) throw new RangeError('Invalid time value'); const c = #civil(this['#t']); return #p2(c[0], 4) + '-' + #p2(c[1] + 1) + '-' + #p2(c[2]) + 'T' + #p2(c[3]) + ':' + #p2(c[4]) + ':' + #p2(c[5]) + '.' + #p2(c[6], 3) + 'Z'; }
  toJSON() { return isNaN(this['#t']) ? null : this.toISOString(); }
  toUTCString() { const c = #civil(this['#t']); return #dow[c[7]] + ', ' + #p2(c[2]) + ' ' + #mon[c[1]] + ' ' + #p2(c[0], 4) + ' ' + #p2(c[3]) + ':' + #p2(c[4]) + ':' + #p2(c[5]) + ' GMT'; }
  toDateString() { const c = this['#c'](); return #dow[c[7]] + ' ' + #mon[c[1]] + ' ' + #p2(c[2]) + ' ' + #p2(c[0], 4); }
  toTimeString() { const c = this['#c'](), z = -#tz(this['#t']), a = Math.abs(z); return #p2(c[3]) + ':' + #p2(c[4]) + ':' + #p2(c[5]) + ' GMT' + (z < 0 ? '-' : '+') + #p2(Math.floor(a / 60)) + #p2(a % 60); }
  toString() { return isNaN(this['#t']) ? 'Invalid Date' : this.toDateString() + ' ' + this.toTimeString(); }
  toLocaleDateString(l, o) {
    if (isNaN(this['#t'])) return 'Invalid Date';
    const c = o && o.timeZone === 'UTC' ? #civil(this['#t']) : this['#c'](); if (!o || !(o.weekday || o.month || o.year || o.day)) return (c[1] + 1) + '/' + c[2] + '/' + c[0];
    const w = o.weekday ? o.weekday === 'long' ? #long[#dow[c[7]]] : #dow[c[7]] : '', d = o.day === '2-digit' ? #p2(c[2]) : o.day ? c[2] : '', y = o.year === '2-digit' ? #p2(c[0] % 100) : o.year ? c[0] : '';
    if (o.month !== 'long' && o.month !== 'short') return (w ? w + ', ' : '') + [o.month === '2-digit' ? #p2(c[1] + 1) : o.month ? c[1] + 1 : '', d, y].filter(x => x !== '').join('/');
    const n = o.month === 'long' ? #long[#mon[c[1]]] || 'May' : #mon[c[1]], md = d === '' ? n : n + ' ' + d;
    return (w ? w + ', ' : '') + md + (y === '' ? '' : (d === '' ? ' ' : ', ') + y);
  }
  toLocaleTimeString(l, o) {
    if (isNaN(this['#t'])) return 'Invalid Date';
    const c = this['#c'](), h12 = !(o && (o.hour12 === false || o.hourCycle === 'h23')), h = h12 ? c[3] % 12 || 12 : c[3], some = o && (o.hour || o.minute || o.second);
    return (o && o.hour === '2-digit' || !h12 ? #p2(h) : h) + ':' + #p2(c[4]) + (some && !o.second ? '' : ':' + #p2(c[5])) + (h12 ? c[3] < 12 ? ' AM' : ' PM' : '');
  }
  toLocaleString(l, o) { return this.toLocaleDateString(l, o) + ', ' + this.toLocaleTimeString(l, o); }
  static now() { return #now(); } static parse(s) { return #dateparse(String(s)); } static UTC(...a) { return #utc(...a); }
};
Date.prototype['@@str'] = true;
['FullYear', 'Month', 'Date', 'Hours', 'Minutes', 'Seconds', 'Milliseconds', 'Day'].forEach((n, i) => {
  Date.prototype['get' + n] = function () { return isNaN(this['#t']) ? NaN : this['#c']()[i]; };
  Date.prototype['getUTC' + n] = function () { return isNaN(this['#t']) ? NaN : #civil(this['#t'])[i]; };
  if (i < 7) { Date.prototype['set' + n] = function (...v) { return this['#set'](i, v); }; Date.prototype['setUTC' + n] = function (...v) { return this['#set'](i, v, true); }; }
});
#intl = v => ({ format: x => v(x), formatToParts: x => [{ type: 'literal', value: v(x) }], resolvedOptions: () => ({ locale: 'en-US', timeZone: 'UTC' }) });
Intl = {
  NumberFormat: function (l, o = {}) {
    return #intl(x => o.style === 'percent' ? (x * 100).toLocaleString(l, { maximumFractionDigits: 0, ...o }) + '%'
      : o.style === 'currency' ? (x < 0 ? '-' : '') + ({ USD: '$', EUR: '\u20ac', GBP: '\u00a3', JPY: '\u00a5' }[o.currency] || o.currency + ' ') + Math.abs(x).toLocaleString(l, { minimumFractionDigits: o.currency === 'JPY' ? 0 : 2, maximumFractionDigits: o.currency === 'JPY' ? 0 : 2, ...o })
      : Number(x).toLocaleString(l, o));
  },
  DateTimeFormat: function (l, o) { return #intl(x => { const d = x === undefined ? new Date() : new Date(x); return o && (o.hour || o.timeStyle) ? o.day || o.month || o.dateStyle ? d.toLocaleString(l, o) : d.toLocaleTimeString(l, o) : d.toLocaleDateString(l, o); }); }
};
