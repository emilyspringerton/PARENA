// tests/iduna_web_api_test.mjs -- where a WOTAN game's page host finds IDUNA (stdlib/iduna/web_api.prn, prepended to every game host):
// its own origin on WOTAN, window.IDUNA_API_ORIGIN in an itch.io build. Runs the GENERATED functions out of a built host.
//   node tests/iduna_web_api_test.mjs <sp-host.js | bp-host.js | rg-host.js | d2-host.js | br-host.js> ...
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
for (const file of process.argv.slice(2)) {
  const js = fs.readFileSync(file, 'utf8');
  const fn = (name) => { const i = js.indexOf(`export function ${name}(`); if (i < 0) throw new Error(`${name} not in ${file}`);
    let d = 0, j = js.indexOf('{', i); for (; j < js.length; j++) { if (js[j] === '{') d++; else if (js[j] === '}' && --d === 0) break; }
    return js.slice(i + 'export '.length, j + 1); };
  const make = (win) => new Function('window', `${['idunaOrigin', 'idunaUrl', 'idunaWsUrl', 'wotanUrl'].map(fn).join('\n')}
    return { url: idunaUrl, ws: idunaWsUrl, wotan: wotanUrl };`)(win);
  const site = make({ location: { protocol: 'https:', host: 'wotan.okemily.com' } });
  ok(site.url('/api/v1/d2/status') === '/api/v1/d2/status' && site.ws('/api/v1/d2/play') === 'wss://wotan.okemily.com/api/v1/d2/play' &&
     site.wotan('/account/') === '/account/', `${file}: on WOTAN, every URL is what it always was`);
  ok(make({ location: { protocol: 'http:', host: 'localhost:8090' } }).ws('/x') === 'ws://localhost:8090/x', `${file}: plain http stays ws://`);
  const itch = make({ location: { protocol: 'https:', host: 'html-classic.itch.zone' }, IDUNA_API_ORIGIN: 'https://iam.okemily.com/',
    WOTAN_SITE_ORIGIN: 'https://wotan.okemily.com' });
  ok(itch.url('/api/v1/d2/status') === 'https://iam.okemily.com/api/v1/d2/status' && itch.ws('/api/v1/d2/play') === 'wss://iam.okemily.com/api/v1/d2/play',
     `${file}: an itch build talks to the configured IDUNA, over wss`);
  ok(itch.wotan('/d2/u.html?id=7') === 'https://wotan.okemily.com/d2/u.html?id=7', `${file}: and links WOTAN pages on WOTAN`);
  ok(!/location\.host\s*\+\s*"\/api\//.test(js) && !/fetch\("\/api\/v1/.test(js), `${file}: no IDUNA URL is built past web_api.prn`);
}
console.log(`\niduna_web_api_test: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
