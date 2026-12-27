// functions before their declaration, var hoisting, closures over later names
console.log(typeof later, early(2)); var later = 5;
function early(x) { return x * helper(x); }
function helper(n) { return n + K; } var K = 10;
console.log(early(2), later);
(function () {
  console.log(v); var v = 1;
  function inner() { return w === undefined ? 'unset' : w; }
  let w = 7; const { a, b: [c, d = 4] } = { a: 1, b: [3] };
  function uses() { return [a, c, d, w]; }
  console.log(uses(), inner());
  if (true) { console.log(blockFn()); function blockFn() { return 'block'; } }
  for (var i = 0; i < 2; i++) { var inLoop = i; }
  console.log(i, inLoop);
})();
const fs = []; for (let i = 0; i < 3; i++) { fs.push(() => i); } console.log(fs.map(f => f()));
const gs = []; for (const x of ['a', 'b']) { let y = x + x; gs.push(() => y); } console.log(gs.map(f => f()));
var hs = []; for (var j = 0; j < 3; j++) hs.push(() => j); console.log(hs.map(f => f()));
let k = 0; const ws = []; while (k < 3) { let z = k; k++; if (z === 1) continue; ws.push(() => z); } console.log(ws.map(f => f()));
{ let k = 'shadow'; console.log(k); } console.log(k);
const fact = function self(n) { return n < 2 ? 1 : n * self(n - 1); }; console.log(fact(5));
function outer() { return mid(); function mid() { return deep(); function deep() { return 'deep'; } } } console.log(outer());
switch (3) { case 1: let q = 1; default: console.log('dflt'); case 2: console.log('two'); break; case 4: console.log('no'); }
switch ('b') { default: console.log('d'); break; case 'b': console.log('b'); }
