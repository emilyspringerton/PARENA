const log = (...a) => console.log(...a), wait = v => new Promise(r => queueMicrotask(() => r(v)));
log('start');
Promise.resolve(1).then(v => { log('then', v); return v + 1; }).then(v => { log(v); throw new Error('boom'); }).catch(e => { log('caught', e.message); return 'ok'; }).finally(() => log('finally')).then(log);
async function a() { log('a1'); const x = await wait(5); log('a2', x); try { await Promise.reject(new Error('rej')); } catch (e) { log('awaited', e.message); } return 'ret'; }
a().then(v => log('a ->', v)); const arrow = async x => { for (let i = 0; i < 3; i++) { x += await i; } return x; }; arrow(10).then(log);
Promise.all([1, wait(2), Promise.resolve(3)]).then(v => log('all', v)); Promise.race([wait('r1'), wait('r2')]).then(v => log('race', v));
Promise.allSettled([Promise.resolve(1), Promise.reject(2)]).then(r => log(JSON.stringify(r))); Promise.any([Promise.reject(1), wait('any')]).then(v => log(v));
(async () => { const o = { async m() { return await this.v; }, v: 'method' }; log(await o.m()); class K { async z() { return 'cls'; } static async s() { return 'st'; } } log(await new K().z(), await K.s()); })();
async function thrower() { throw new TypeError('async throw'); } thrower().catch(e => log(e.name)); (async () => { try { await thrower(); } finally { log('fin'); } })().catch(e => log('outer', e.message));
const thenable = { then(r) { r('thenable'); } }; Promise.resolve(thenable).then(log); (async () => log(await thenable))();
log('end');
