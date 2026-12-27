const [a, , b = 5, ...rest] = [1, 2, undefined, 4, 5]; console.log(a, b, rest);
const { x, y: { z = 3, w } = {}, ...others } = { x: 1, y: { w: 2 }, p: 7, q: 8 }; console.log(x, z, w, others);
let m = 1, n = 2; [m, n] = [n, m]; console.log(m, n);
const o = {}; [o.a, o['b']] = [10, 20]; ({ a: o.c, k: o.d = 'dk' } = { a: 30 }); console.log(o);
function f({ a = 1, b: { c } = { c: 9 } } = {}, [d, e = d] = [4], ...r) { return [a, c, d, e, r]; }
console.log(f(), f({ a: 2, b: { c: 3 } }, [5, 6], 7, 8));
const g = ({ id, tags: [first] }) => `${id}:${first}`; console.log(g({ id: 1, tags: ['t', 'u'] }));
for (const { k, v: [v1] } of [{ k: 1, v: [2] }, { k: 3, v: [4] }]) console.log(k, v1);
for (const [i, c] of ['x', 'y'].entries()) console.log(i, c);
const h = (a, b = a * 2, c = a + b) => a + b + c; console.log(h(1), h(1, 1), h(1, 1, 1), h.length, f.name);
console.log(Math.max(...[1, 5, 3], 4), [...'héy'], [...new Set([1, 1, 2])], { ...{ a: 1 }, b: 2, ...null });
const key = 'dyn', dyn = { [key + 1]: 1, [`${key}2`]: 2, 3: 'three', 'quo ted': 4 }; console.log(Object.keys(dyn), dyn[3], { b2: 1, 'quo ted': 4 });
const { [key + 1]: got } = dyn; console.log(got);
function args() { return [arguments.length, arguments[1], [].slice.call(arguments, 1)]; } console.log(args(1, 2, 3));
const arr = (...xs) => xs.length; console.log(arr(...[1, 2], 3, ...[]));
let q; ({ q } = { q: 3 }); console.log(q); let s = 0, t; t = s = 4; console.log(s, t);
