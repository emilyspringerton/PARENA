class Animal {
  #secret = 'hidden'; legs = 4; static count = 0; static { Animal.kind = 'fauna'; }
  constructor(name) { this.name = name; Animal.count++; }
  speak() { return `${this.name} makes a sound`; }
  get secret() { return this.#secret; } set secret(v) { this.#secret = v + '!'; }
  static create(n) { return new this(n); }
  ['comp' + 'uted']() { return 'computed'; }
  toString() { return 'Animal(' + this.name + ')'; }
}
class Dog extends Animal {
  tricks = [];
  constructor(name) { super(name); this.kind = 'dog'; }
  speak() { return super.speak() + ': woof'; }
  add(t) { this.tricks.push(t); return this; }
  get secret() { return 'dog ' + super.secret; }
}
class Puppy extends Dog { bark = () => this.name + ' yips'; }
const d = new Dog('Rex'), p = new Puppy('Bit');
console.log(d.speak(), p.speak(), p.bark(), p.legs, Animal.count, Animal.kind);
console.log(d.add('sit').add('roll').tricks, p.tricks, d.secret, d instanceof Animal, p instanceof Dog, d instanceof Puppy);
console.log(String(d), d + '', `${p}`, d.computed(), Dog.create('Z').name, Object.getPrototypeOf(d) === Dog.prototype);
const a = new Animal('x'); a.secret = 'y'; console.log(a.secret, a.constructor.name, d.constructor === Dog, typeof Dog);
function Old(x) { this.x = x; } Old.prototype.get = function () { return this.x; }; Old.stat = 3;
const o = new Old(9); console.log(o.get(), o instanceof Old, Old.stat, o.constructor === Old, Object.keys(o));
function Sub(x) { Old.call(this, x); } Sub.prototype = Object.create(Old.prototype); Sub.prototype.constructor = Sub;
console.log(new Sub(4).get(), new Sub(4) instanceof Old);
class MyErr extends Error { constructor(m, code) { super(m); this.name = 'MyErr'; this.code = code; } }
try { throw new MyErr('bad', 42); } catch (e) { console.log(e.name, e.message, e.code, e instanceof MyErr, e instanceof Error, String(e)); }
const obj = { n: 1, get dbl() { return this.n * 2; }, set dbl(v) { this.n = v / 2; }, inc() { this.n++; return this; }, async: 5, get: 6, set: 7, static: 8 };
obj.dbl = 10; console.log(obj.n, obj.dbl, obj.inc().inc().n, obj.async, obj.get, obj.set, obj.static);
const C = class { static x = 1; y = 2 }; console.log(C.x, new C().y);
console.log(new (class { constructor(v) { this.v = v; } })(3).v, new Date(0).getTime());
class Chain { a() { return this; } b = 1; } console.log(new Chain().a().a().b);
const mixin = B => class extends B { mixed() { return 'mixed ' + this.name; } };
class M extends mixin(Animal) {} console.log(new M('q').mixed());
class Acc { static #n = 0; static next() { return ++Acc.#n; } } console.log(Acc.next(), Acc.next());
const bound = d.speak.bind({ name: 'B', __proto__: Dog.prototype }); console.log(typeof bound);
console.log(Object.entries({ a: 1, b: 2 }).map(([k, v]) => k + v), 'name' in d, delete d.name, 'name' in d);
