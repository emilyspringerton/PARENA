function* count(n) { for (let i = 0; i < n; i++) { const got = yield i; if (got) console.log('got', got); } return 'done'; }
console.log([...count(3)]); const g = count(2); console.log(g.next(), g.next('hello'), g.next(), g.next());
function* inf() { let i = 0; while (true) yield i++; } const it = inf(); console.log(it.next().value, it.next().value, it.next().value);
function* deleg() { yield 1; const r = yield* [2, 3]; yield* count(2); yield 4; } console.log(Array.from(deleg()));
const o = { *[Symbol.iterator]() { yield 'a'; yield 'b'; } }; console.log([...o], Math.max(...count(5))); for (const x of o) console.log(x);
class Tree { constructor(v, l, r) { this.v = v; this.l = l; this.r = r; } *[Symbol.iterator]() { if (this.l) yield* this.l; yield this.v; if (this.r) yield* this.r; } }
console.log([...new Tree(2, new Tree(1), new Tree(3))]); function* tr() { try { yield 1; yield 2; } catch (e) { console.log('in gen', e); yield 'c'; } finally { console.log('cleanup'); } }
const t = tr(); console.log(t.next(), t.throw('x'), t.next()); const iter = { from: 1, to: 3, [Symbol.iterator]() { let c = this.from, l = this.to; return { next: () => c <= l ? { value: c++, done: false } : { value: undefined, done: true } }; } };
console.log([...iter]); const [p, q] = iter; console.log(p, q); function* clos() { let x = 0; const inc = () => ++x; yield inc(); yield inc(); yield x; } console.log([...clos()]);
