// tests/v16dom/jsdom_check.js PAGE.html PAGE.out -- does jsdom agree with an expected output? (npm install jsdom@24)
// What was logged must be the same text; the two documents must be the same tree (each is written out by jsdom).
const { JSDOM, VirtualConsole, ResourceLoader } = require('jsdom'), fs = require('fs'), path = require('path'), util = require('util');
const file = process.argv[2], out = [], vc = new VirtualConsole();
for (const k of ['log', 'info', 'warn', 'error', 'debug']) vc.on(k, (...a) => out.push(util.formatWithOptions({ breakLength: Infinity, compact: 100 }, ...a)));
vc.on('jsdomError', e => out.push('Uncaught ' + String(e.detail || e.message).split('\n')[0]));
class Local extends ResourceLoader { fetch(url) { try { return Promise.resolve(fs.readFileSync(path.join(path.dirname(file), path.basename(new URL(url).pathname)))); } catch (e) { return Promise.reject(e); } } }
const dom = new JSDOM(fs.readFileSync(file, 'utf8'), { url: 'https://example.test/dir/page.html?q=1#frag', runScripts: 'dangerously', resources: new Local(), pretendToBeVisual: true, virtualConsole: vc });
const show = (what, a, b) => {
  if (a === b) return true;
  const x = a.split('\n'), y = b.split('\n'); let n = 0;
  console.log('== ' + path.basename(file) + ': ' + what);
  for (let i = 0; i < Math.max(x.length, y.length) && n < 12; i++) if (x[i] !== y[i]) { console.log(`  ${i + 1} jsdom: ${x[i]}\n  ${i + 1} v16:   ${y[i]}`); n++; }
  return false;
};
setTimeout(() => {
  const [log, html = ''] = fs.readFileSync(process.argv[3], 'utf8').split('----\n'), noscript = s => s.replace(/<noscript>[^]*?<\/noscript>/g, '<noscript></noscript>').replace(/\s+(?=<\/body>)/g, '').trim();
  const a = show('console', out.map(l => l + '\n').join(''), log.replace(/^\[page\].*\n/gm, '')), b = show('document', noscript(dom.serialize()).replace(/></g, '>\n<'), noscript(new JSDOM(html).serialize()).replace(/></g, '>\n<'));
  if (a && b) console.log('ok ' + path.basename(file));
  process.exit(a && b ? 0 : 1);
}, 700);
