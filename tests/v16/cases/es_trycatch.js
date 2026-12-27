function f(n) { try { if (n === 0) throw new Error('zero'); if (n === 1) return 'ret'; return 'end'; } catch (e) { return 'caught ' + e.message; } finally { console.log('fin', n); } }
console.log(f(0), f(1), f(2));
function g() { for (const i of [1, 2, 3]) { try { if (i === 1) continue; if (i === 2) break; } finally { console.log('loop fin', i); } } return 'done'; } console.log(g());
function h() { try { return 1; } finally { return 2; } } console.log(h());
function k() { try { try { throw 1; } finally { console.log('inner'); } } catch (e) { return e + 1; } finally { console.log('outer'); } } console.log(k());
try { null.x; } catch (e) { console.log(e.name, e.message); } try { undefined.foo(); } catch ({ message }) { console.log(message); }
try { let q = {}; q.nope(); } catch (e) { console.log(e.message); } try { nope(); } catch (e) { console.log(e.message); }
try { (void 0)(); } catch { console.log('no binding'); } try { throw { code: 5 }; } catch ({ code }) { console.log(code); }
function deep() { let r = ''; try { try { throw new TypeError('t'); } catch (e) { r += e.name; throw new RangeError('r'); } finally { r += '|f|'; } } catch (e) { r += e.name; } return r; } console.log(deep());
const e = new Error('m', { cause: 'c' }); console.log(e.cause, e.toString(), e instanceof Error, Object.prototype.toString.call([]));
function many() { let s = 0; for (let i = 0; i < 100; i++) { try { if (i % 3) throw i; s++; } catch (x) { s += x; } } return s; } console.log(many());
function lab() { a: try { return 'x'; } finally { break a; } return 'after'; } console.log(lab());
console.log([1, 2, 3].map(x => { try { if (x === 2) throw x; return x; } catch (e) { return -e; } }));
try { [1].forEach(() => { throw new Error('from cb'); }); } catch (e) { console.log(e.message); }
const o = { get bad() { throw new Error('getter'); }, toString() { throw new Error('tostr'); } };
try { o.bad; } catch (e) { console.log(e.message); } try { `${o}`; } catch (e) { console.log(e.message); } try { o + ''; } catch (e) { console.log(e.message); }
