// tests/netkit/gfd_history_test.mjs -- the SHANKPHONE GFD screen's command-line history (nk_host_gfd.prn): Up fills in the last line
// typed, like a terminal, so Up + Enter repeats "sell copper ore"; Down walks back to the line being typed. Runs the built page host
// against a stub DOM.   node tests/netkit/gfd_history_test.mjs <nk-host.js>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const els = {};
const mk = (id) => ({ id, value: '', hidden: false, textContent: '', placeholder: '', style: {}, dataset: {}, focused: 0,
  focus() { this.focused++; globalThis.document.activeElement = this; }, setSelectionRange(a, b) { this.sel = [a, b]; },
  appendChild() {}, addEventListener() {}, querySelectorAll: () => [], scrollTop: 0, scrollHeight: 0 });
globalThis.window = globalThis;
globalThis.document = { getElementById: (id) => (els[id] ||= mk(id)), activeElement: null, createElement: () => mk('x'), addEventListener() {} };
globalThis.fetch = () => new Promise(() => {});
globalThis.localStorage = { getItem: () => null, setItem() {} };
// the bundle ends by calling boot(); drop that line and import the rest
const src = fs.readFileSync(process.argv[2], 'utf8').replace(/\nboot\(\);\s*$/, '\n');
const tmp = path.join(os.tmpdir(), `nk-host-hist-${process.pid}.mjs`); fs.writeFileSync(tmp, src);
const m = await import(tmp); fs.unlinkSync(tmp);
let pass = 0, fail = 0; const ok = (c, s) => { c ? pass++ : fail++; console.log((c ? 'PASS ' : 'FAIL ') + s); };
const box = els['gfd-input'] = mk('gfd-input');
const key = (k) => { let pd = false; m.gfdOnInputKey({ key: k, preventDefault: () => { pd = true; } }); return pd; };
const send = (t) => { box.value = t; m.onGfdSend({ preventDefault() {} }); };
send('sell copper ore'); ok(box.value === '', 'send clears the line');
ok(key('ArrowUp') && box.value === 'sell copper ore', 'Up fills in the last command');
ok(box.sel[0] === 15, 'caret at the end');
send(box.value); key('ArrowUp'); ok(box.value === 'sell copper ore', 'Up, Enter, Up: same line again (no duplicate)');
box.value = ''; send('look'); send('north');
box.value = 'cas';
key('ArrowUp'); ok(box.value === 'north', 'Up: north');
key('ArrowUp'); ok(box.value === 'look', 'Up: look');
key('ArrowUp'); ok(box.value === 'sell copper ore', 'Up: sell copper ore');
key('ArrowUp'); ok(box.value === 'sell copper ore', 'Up at the oldest stays');
key('ArrowDown'); key('ArrowDown'); ok(box.value === 'north', 'Down twice: north');
key('ArrowDown'); ok(box.value === 'cas', 'Down past the newest: the half-typed line is back');
ok(!key('a'), 'other keys pass through');
send(''); key('ArrowUp'); ok(box.value === 'north', 'an empty send is not history');
for (let i = 0; i < 60; i++) send('c' + i);
let n = 0; box.value = ''; while (true) { const v = box.value; key('ArrowUp'); if (box.value === v) break; n++; }
ok(n === 50 && box.value === 'c10', `history keeps the last 50 (${n}, oldest ${box.value})`);
console.log(`${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
