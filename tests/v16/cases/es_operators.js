console.log(5 & 3, 5 | 3, 5 ^ 3, ~5, 1 << 31, -1 >>> 0, -8 >> 1, 2 ** 10, 2 ** 3 ** 2, (-2) ** 2, 7 % -3, -7 % 3);
let a = 5; a &= 4; a |= 3; a ^= 1; a <<= 2; a >>= 1; a >>>= 1; a **= 2; a %= 10; console.log(a);
console.log(null ?? 'd', 0 ?? 'd', undefined?.x, null?.[1], ({ a: { b: 1 } }).a?.b, ({}).f?.(), ({ f() { return this.v; }, v: 3 }).f?.());
let n = null; n ??= 4; n ||= 5; n &&= 6; console.log(n); const o = { c: 0 }; o.c ||= 7; o.d ??= 8; o.c &&= 9; o['e'] ??= 1; console.log(o);
console.log((1, 2, 3), void 0, typeof null, typeof undefined, typeof (() => 1), typeof nope, typeof class {}, !!'', +'12', +'', +'x', -'3');
let i = 5; console.log(i++ + ++i, i-- - --i, i); const p = { n: 1, a: [1] }; p.n++; ++p.n; p.a[0]--; console.log(p, p.n++, p.n, --p.n);
console.log('b' in { b: 1 }, 1 in [5, 6], 2 in [5, 6], [] instanceof Array, ({}) instanceof Object, (() => 1) instanceof Function);
console.log(1 + '2', '3' * '4', [] + [], [] + {}, [1, 2] + [3], null + 1, undefined + 1, true + true, '5' - 2, 1 + null + 'x');
console.log(1 < 2 < 3, 3 > 2 > 1, '10' < '9', 10 < '9', null == undefined, null == 0, '' == 0, '1' == 1, [1] == 1, NaN != NaN, [2] == '2');
console.log(0xff, 0b101, 0o17, 1e3, .5, 1_000, 5..toString(), 0.1 + 0.2, 1 / 3, 1e21, 1e-7, 123456789012345680000, -0, [-0], 100 .toFixed(2));
console.log(true ? 1 : 2, false ? 1 : true ? 3 : 4, (a => b => a + b)(1)(2), (x => ({ x }))(4), (() => { })());
label: for (let x = 0; x < 3; x++) { for (let y = 0; y < 3; y++) { if (y === 1) continue label; if (x === 2) break label; console.log(x, y); } }
blk: { console.log('in'); if (a) break blk; console.log('never'); } do { a++; } while (a < 15); console.log(a);
var x = 1; { var x = 2; } console.log(x); if (x) ; else console.log('no'); for (; ;) { break; } console.log([, 1, ,].length);
const r = /a/g, d = 8 / 2 / 2; console.log(d, r.test('cat') /1); console.log(`a${1 + 1}b${`n${2}`}c\n${'}'}`, `\u0041\x42\u{1F600}`);
console.log(isNaN('x'), parseInt('12px'), parseInt('ff', 16), parseInt('0x1f'), parseFloat('3.14abc'), Number(''), Number(' 12 '), Number(null), Number([5]), Number('0x10'));
console.log([1, [2, [3, [4, [5]]]]], { a: { b: { c: { d: 1 } } } }, [undefined, null], [function foo() { }, class Bar { }, x => x], Symbol.iterator !== undefined);
