// km_wasm.mjs <survival.wasm> <track> <seconds> -- the same hash as `km_test hash`, from Hamr World's own module
import { readFileSync } from 'node:fs';
const [, , file, track, seconds] = process.argv;
const { instance } = await WebAssembly.instantiate(readFileSync(file), {});
const x = instance.exports;
if (x.sp_init) x.sp_init();
x.sp_music_track(+track);
let h = 2166136261, n = Math.trunc(+seconds * x.sp_music_rate());
while (n > 0) {
  const got = x.sp_music_render(Math.min(4096, n)), b = new Uint8Array(x.memory.buffer, x.sp_music_addr(), got * 8);
  for (const v of b) h = Math.imul(h ^ v, 16777619);
  n -= got;
}
console.log(h >>> 0);
