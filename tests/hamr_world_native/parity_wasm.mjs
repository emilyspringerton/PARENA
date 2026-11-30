// parity_wasm.mjs -- the same parity script against the wasm build
import fs from 'node:fs';
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; const t = fs.readFileSync(process.argv[3], 'utf8').split(/\s+/).filter(Boolean);
let now = 1000, i = 0; const n = () => Number(t[i++]);
while (i < t.length) {
  const op = t[i++];
  if (op === 'init') x.sp_init();
  else if (op === 'frame') { const k = n(); for (let j = 0; j < k; j++) { now += 16; x.sp_frame(now); } }
  else if (op === 'ptr') x.sp_pointer(n(), n());
  else if (op === 'btn') x.sp_button(n(), n());
  else if (op === 'lock') x.sp_lock(n());
  else if (op === 'key') x.sp_key(n(), n());
  else if (op === 'mouse') x.sp_mouse(n(), n());
  else if (op === 'zone') x.sp_zone(n(), n(), n());
  else if (op === 'hash') {
    const tag = t[i++]; const p = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4); let h = 2166136261;
    for (let j = 0; j < p.length; j++) h = Math.imul(h ^ p[j], 16777619) >>> 0;
    console.log(tag, h.toString(16).padStart(8, '0'));
  }
}
