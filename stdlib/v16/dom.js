// stdlib/v16/dom.js -- the browser's side of V16's library: the DOM classes, events, timers, fetch, storage. Written on
// the primitives of v16/dom.prn (#d...: a node is its number). scripts/gen_js_prelude.py turns it into domjs.prn.
// The embedder calls the functions kept under 1 (events), 2 (timers), 3 (a fetch is done), 4 (page life).

//// nodes
#wrap = n => n < 0 ? null : #dwrap(n) || #dkeep(n, #make(n));
#wraps = a => #list(a.map(#wrap));
#list = a => { a.item = i => a[i] ?? null; a.namedItem = k => a.find(e => e.id === k || e.getAttribute('name') === k) ?? null; return a; };
#num = x => x === null || x === undefined ? -1 : x['#n'] === undefined ? #oops('parameter is not of type Node') : x['#n'];
#oops = m => { throw new TypeError(m); };
#israw = x => x instanceof Node;
#tonode = x => #israw(x) ? x : document.createTextNode(String(x));
#into = (p, xs, before) => { for (const x of xs) p.insertBefore(#tonode(x), before); };
EventTarget = class EventTarget {
  addEventListener(t, f, o) {
    if (!f) return; const capture = o === true || !!(o && o.capture), on = this['#on'] ||= {}, l = on[t] ||= [];
    if (l.some(x => x.f === f && x.capture === capture)) return;
    const e = { f, capture, once: !!(o && o.once) }; l.push(e);
    if (o && o.signal) o.signal.addEventListener('abort', () => this.removeEventListener(t, f, o));
  }
  removeEventListener(t, f, o) { const l = this['#on'] && this['#on'][t]; if (l) this['#on'][t] = l.filter(x => x.f !== f || x.capture !== (o === true || !!(o && o.capture))); }
  dispatchEvent(e) { return #fire(this, e); }
};
Node = class Node extends EventTarget {
  constructor(n) { super(); this['#n'] = n; }
  get nodeType() { return #dkind(this['#n']); }
  get nodeName() { return #dname(this['#n']); }
  get parentNode() { return #wrap(#dlink(this['#n'], 0)); }
  get parentElement() { const p = this.parentNode; return p && p.nodeType === 1 ? p : null; }
  get firstChild() { return #wrap(#dlink(this['#n'], 1)); }
  get lastChild() { return #wrap(#dlink(this['#n'], 2)); }
  get nextSibling() { return #wrap(#dlink(this['#n'], 3)); }
  get previousSibling() { return #wrap(#dlink(this['#n'], 4)); }
  get childNodes() { const r = []; for (let c = #dlink(this['#n'], 1); c >= 0; c = #dlink(c, 3)) r.push(#wrap(c)); return #list(r); }
  get ownerDocument() { return document; }
  get isConnected() { return document.contains(this); }
  get baseURI() { return location.href; }
  get textContent() { return #dcontent(this['#n']); }
  set textContent(s) { #dsetcontent(this['#n'], s == null ? '' : s); }
  get nodeValue() { return null; }
  hasChildNodes() { return #dlink(this['#n'], 1) >= 0; }
  contains(o) { for (let n = #num(o); n >= 0; n = #dlink(n, 0)) if (n === this['#n']) return true; return false; }
  getRootNode() { let r = this; while (r.parentNode) r = r.parentNode; return r; }
  appendChild(c) { return this.insertBefore(c, null); }
  insertBefore(c, b) {
    const kids = c.nodeType === 11 ? c.childNodes.slice() : [c];
    #dinsert(this['#n'], #num(c), #num(b)); if (this.isConnected) kids.forEach(#arrived);
    return c;
  }
  removeChild(c) { if (#dlink(#num(c), 0) !== this['#n']) throw new Error('NotFoundError: The node to be removed is not a child of this node'); #dremove(c['#n']); return c; }
  replaceChild(c, old) { this.insertBefore(c, old); this.removeChild(old); return old; }
  cloneNode(deep) { return #wrap(#dclone(this['#n'], !!deep)); }
  isSameNode(o) { return this === o; }
  isEqualNode(o) { return !!o && #dhtml(this['#n'], true) === #dhtml(o['#n'], true); }
  normalize() { let t = null; for (const c of this.childNodes) if (c.nodeType === 3) { if (t) { t.data += c.data; c.remove(); } else t = c; } else { t = null; c.normalize(); } }
  compareDocumentPosition(o) {
    if (o === this) return 0; if (this.contains(o)) return 20; if (o.contains(this)) return 10;
    const path = n => { const p = []; for (; n; n = n.parentNode) p.unshift(n); return p; }, a = path(this), b = path(o); let i = 0;
    while (a[i] === b[i]) i++;
    if (!i) return 1; const k = a[i - 1].childNodes; return k.indexOf(a[i]) < k.indexOf(b[i]) ? 4 : 2;
  }
};
Object.entries({ ELEMENT_NODE: 1, TEXT_NODE: 3, COMMENT_NODE: 8, DOCUMENT_NODE: 9, DOCUMENT_TYPE_NODE: 10, DOCUMENT_FRAGMENT_NODE: 11, DOCUMENT_POSITION_PRECEDING: 2, DOCUMENT_POSITION_FOLLOWING: 4, DOCUMENT_POSITION_CONTAINS: 8, DOCUMENT_POSITION_CONTAINED_BY: 16 }).forEach(([k, v]) => { Node[k] = v; Node.prototype[k] = v; });
CharacterData = class CharacterData extends Node {
  get data() { return #dtext(this['#n']); } set data(s) { #dsettext(this['#n'], s); }
  get nodeValue() { return this.data; } set nodeValue(s) { this.data = s; }
  get textContent() { return this.data; } set textContent(s) { this.data = s; }
  get length() { return this.data.length; }
  appendData(s) { this.data += s; }
  get nextElementSibling() { return #wrap(#dlink(this['#n'], 5)); } get previousElementSibling() { return #wrap(#dlink(this['#n'], 6)); }
};
Text = class Text extends CharacterData {
  constructor(s) { super(typeof s === 'number' && #making ? s : #dnew(3, s === undefined ? '' : String(s))); #dkeep(this['#n'], this); }
  splitText(i) { const t = document.createTextNode(this.data.slice(i)); this.data = this.data.slice(0, i); this.after(t); return t; }
  get wholeText() { return this.data; }
};
Comment = class Comment extends CharacterData {};
DocumentType = class DocumentType extends Node { get name() { return 'html'; } };
#making = false;

//// what elements, fragments and the document share
#parentish = {
  get children() { const r = []; for (let c = #dlink(this['#n'], 1); c >= 0; c = #dlink(c, 3)) if (#dkind(c) === 1) r.push(#wrap(c)); return #list(r); },
  get firstElementChild() { return this.children[0] ?? null; },
  get lastElementChild() { return this.children.at(-1) ?? null; },
  get childElementCount() { return this.children.length; },
  querySelector(s) { return #wrap(#dquery(this['#n'], s, false)[0] ?? -1); },
  querySelectorAll(s) { return #wraps(#dquery(this['#n'], s, true)); },
  getElementsByTagName(t) { return #wraps(#dquery(this['#n'], t.toLowerCase(), true)); },
  getElementsByClassName(c) { return #wraps(#dquery(this['#n'], c.trim().split(/\s+/).map(x => '.' + #cssesc(x)).join(''), true)); },
  append(...x) { #into(this, x, null); },
  prepend(...x) { #into(this, x, this.firstChild); },
  replaceChildren(...x) { #dsetcontent(this['#n'], ''); #into(this, x, null); }
};
#cssesc = s => String(s).replace(/[^\w\u0080-\uffff-]/g, '\\$&').replace(/^-?\d/, '\\3$& ');
CSS = { escape: #cssesc, supports: () => false };
#childish = {
  remove() { if (#dlink(this['#n'], 0) >= 0) #dremove(this['#n']); },
  before(...x) { #into(this.parentNode, x, this); },
  after(...x) { #into(this.parentNode, x, this.nextSibling); },
  replaceWith(...x) { const p = this.parentNode; if (p) { #into(p, x, this); this.remove(); } }
};
// copy methods and accessors
#mix = (to, from) => { for (const k of Object.keys(from)) { const d = #desc(from, k); if (d) #def(to, k, d[0], d[1]); else to[k] = from[k]; } return to; };
#mix(CharacterData.prototype, #childish); #mix(DocumentType.prototype, #childish);
DocumentFragment = class DocumentFragment extends Node { constructor(n) { super(#making ? n : #dnew(11, '')); #dkeep(this['#n'], this); } };
#mix(DocumentFragment.prototype, #parentish);

//// class lists, styles, data attributes
#tokens = class DOMTokenList {
  constructor(e, a) { this['#e'] = e; this['#a'] = a; }
  ['#get']() { return (this['#e'].getAttribute(this['#a']) || '').split(/\s+/).filter(x => x); }
  ['#set'](l) { this['#e'].setAttribute(this['#a'], l.join(' ')); }
  get length() { return this['#get']().length; } get value() { return this['#e'].getAttribute(this['#a']) || ''; } set value(v) { this['#e'].setAttribute(this['#a'], v); }
  item(i) { return this['#get']()[i] ?? null; }
  contains(c) { return this['#get']().includes(c); }
  add(...c) { const l = this['#get'](), n = c.filter(x => !l.includes(x)); if (n.length) this['#set']([...l, ...new Set(n)]); }
  remove(...c) { const l = this['#get'](), n = l.filter(x => !c.includes(x)); if (n.length !== l.length) this['#set'](n); }
  toggle(c, f) { const has = this.contains(c), want = f === undefined ? !has : !!f; if (want && !has) this.add(c); else if (!want && has) this.remove(c); return want; }
  replace(a, b) { const l = this['#get'](), i = l.indexOf(a); if (i < 0) return false; l[i] = b; this['#set']([...new Set(l)]); return true; }
  forEach(f) { this['#get']().forEach(f); }
  toString() { return this.value; }
  [Symbol.iterator]() { return this['#get'](); }
};
#kebab = k => k === 'cssFloat' ? 'float' : k.startsWith('--') ? k : k.replace(/[A-Z]/g, c => '-' + c.toLowerCase());
#camel = k => k.replace(/-([a-z])/g, (m, c) => c.toUpperCase());
// a style attribute as [name, value] pairs, and back
#rules = s => { const r = []; let i = 0, d = 0, b = 0, q = ''; for (; i <= s.length; i++) { const c = s[i]; if (q) { if (c === q) q = ''; continue; } if (c === '"' || c === "'") q = c; else if (c === '(') d++; else if (c === ')') d--; else if (c === undefined || c === ';' && !d) { const p = s.slice(b, i), k = p.indexOf(':'); if (k > 0) r.push([p.slice(0, k).trim().toLowerCase(), p.slice(k + 1).trim()]); b = i + 1; } } return r; };
#stylewrite = (e, r) => { if (r.length) e.setAttribute('style', r.map(([k, v]) => k + ': ' + v + ';').join(' ')); else e.removeAttribute('style'); };
#stylemethods = {
  getPropertyValue(k) { const r = #rules(this['#e'].getAttribute('style') || '').findLast(x => x[0] === k); return r ? r[1].replace(/\s*!important$/, '') : ''; },
  getPropertyPriority(k) { const r = #rules(this['#e'].getAttribute('style') || '').findLast(x => x[0] === k); return r && r[1].endsWith('!important') ? 'important' : ''; },
  setProperty(k, v, p) { const r = #rules(this['#e'].getAttribute('style') || '').filter(x => x[0] !== k), i = String(v ?? '').trim(); if (i !== '') r.push([k, i + (p ? ' !important' : '')]); #stylewrite(this['#e'], r); },
  removeProperty(k) { const v = #stylemethods.getPropertyValue.call(this, k); #stylemethods.setProperty.call(this, k, ''); return v; },
  item(i) { return (#rules(this['#e'].getAttribute('style') || '')[i] || [''])[0]; }
};
#style = e => new Proxy({ '#e': e }, {
  get: (t, k) => k in #stylemethods ? #stylemethods[k].bind(t) : k === 'cssText' ? e.getAttribute('style') || '' : k === 'length' ? #rules(e.getAttribute('style') || '').length : #stylemethods.getPropertyValue.call(t, #kebab(k)),
  set: (t, k, v) => { if (k === 'cssText') #stylewrite(e, #rules(String(v))); else #stylemethods.setProperty.call(t, #kebab(k), v); return true; },
  has: () => true, ownKeys: () => #rules(e.getAttribute('style') || '').map(x => #camel(x[0])), deleteProperty: (t, k) => { #stylemethods.removeProperty.call(t, #kebab(k)); return true; }
});
#dataset = e => new Proxy({}, {
  get: (t, k) => e.getAttribute('data-' + #kebab(k)) ?? undefined, set: (t, k, v) => { e.setAttribute('data-' + #kebab(k), v); return true; },
  has: (t, k) => e.hasAttribute('data-' + #kebab(k)), deleteProperty: (t, k) => { e.removeAttribute('data-' + #kebab(k)); return true; },
  ownKeys: () => e.getAttributeNames().filter(n => n.startsWith('data-')).map(n => #camel(n.slice(5)))
});

//// elements
Element = class Element extends Node {
  get tagName() { return #dname(this['#n']).toUpperCase(); } get nodeName() { return this.tagName; } get localName() { return #dname(this['#n']); }
  get namespaceURI() { return 'http://www.w3.org/1999/xhtml'; }
  getAttribute(k) { return #dattr(this['#n'], String(k).toLowerCase()); }
  setAttribute(k, v) { k = String(k).toLowerCase(); #dsetattr(this['#n'], k, String(v)); if (k.startsWith('on')) this['#h_' + k] = undefined; }
  removeAttribute(k) { k = String(k).toLowerCase(); if (#dattr(this['#n'], k) !== null) #ddelattr(this['#n'], k); }
  hasAttribute(k) { return this.getAttribute(k) !== null; }
  toggleAttribute(k, f) { const w = f === undefined ? !this.hasAttribute(k) : !!f; if (w) { if (!this.hasAttribute(k)) this.setAttribute(k, ''); } else this.removeAttribute(k); return w; }
  getAttributeNames() { return #dattrs(this['#n']); } hasAttributes() { return this.getAttributeNames().length > 0; }
  getAttributeNS(n, k) { return this.getAttribute(k); } setAttributeNS(n, k, v) { this.setAttribute(k, v); } removeAttributeNS(n, k) { this.removeAttribute(k); }
  get attributes() { return #list(this.getAttributeNames().map(name => ({ name, localName: name, value: this.getAttribute(name), ownerElement: this }))); }
  get classList() { return this['#cl'] ||= new #tokens(this, 'class'); } set classList(v) { this.className = v; }
  get relList() { return new #tokens(this, 'rel'); }
  get innerHTML() { return #dhtml(this['#n'], false); }
  set innerHTML(s) { const f = #dparse(s == null ? '' : String(s)); #dsetcontent(this['#n'], ''); #dinsert(this['#n'], f, -1); }
  get outerHTML() { return #dhtml(this['#n'], true); }
  set outerHTML(s) { const p = this.parentNode; if (p) { #dinsert(p['#n'], #dparse(String(s)), this['#n']); this.remove(); } }
  setHTML(s) { this.innerHTML = s; }
  insertAdjacentHTML(w, s) { this['#adj'](w, #dparse(String(s))); }
  insertAdjacentElement(w, e) { this['#adj'](w, e['#n']); return e; }
  insertAdjacentText(w, s) { this['#adj'](w, #dnew(3, String(s))); }
  ['#adj'](w, n) {
    w = w.toLowerCase(); const p = #dlink(this['#n'], 0);
    if (w === 'beforebegin') #dinsert(p, n, this['#n']); else if (w === 'afterbegin') #dinsert(this['#n'], n, #dlink(this['#n'], 1));
    else if (w === 'beforeend') #dinsert(this['#n'], n, -1); else if (w === 'afterend') #dinsert(p, n, #dlink(this['#n'], 3)); else throw new SyntaxError('bad position ' + w);
  }
  matches(s) { return #dmatches(this['#n'], s); }
  closest(s) { for (let n = this['#n']; n >= 0 && #dkind(n) === 1; n = #dlink(n, 0)) if (#dmatches(n, s)) return #wrap(n); return null; }
  get nextElementSibling() { return #wrap(#dlink(this['#n'], 5)); } get previousElementSibling() { return #wrap(#dlink(this['#n'], 6)); }
  getBoundingClientRect() { return { x: 0, y: 0, left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0, toJSON() { return this; } }; }
  getClientRects() { return [this.getBoundingClientRect()]; }
  scrollIntoView() { #psetmetric(5, this['#n']); } scrollTo() {} scroll() {} scrollBy() {}
  get clientWidth() { return this === document.documentElement ? #pmetric(0) : 0; } get clientHeight() { return this === document.documentElement ? #pmetric(1) : 0; }
  get scrollTop() { return this === document.documentElement ? #pmetric(2) : 0; } set scrollTop(v) { if (this === document.documentElement || this === document.body) #psetmetric(2, v); }
  get scrollHeight() { return this === document.documentElement || this === document.body ? #pmetric(3) : 0; } get scrollWidth() { return this.clientWidth; } get scrollLeft() { return 0; } set scrollLeft(v) {}
  attachShadow() { return this; } get shadowRoot() { return null; } animate() { return { cancel() {}, finished: Promise.resolve() }; }
};
#mix(Element.prototype, #parentish); #mix(Element.prototype, #childish);
HTMLElement = class HTMLElement extends Element {
  get style() { return this['#st'] ||= #style(this); } set style(v) { this.setAttribute('style', v); }
  get dataset() { return this['#ds'] ||= #dataset(this); }
  get innerText() { return this.textContent; }
  set innerText(s) { this.textContent = ''; String(s).split('\n').forEach((l, i) => { if (i) this.append(document.createElement('br')); if (l) this.append(l); }); }
  get offsetWidth() { return 0; } get offsetHeight() { return 0; } get offsetTop() { return 0; } get offsetLeft() { return 0; } get offsetParent() { return this.hidden ? null : document.body; }
  click() { const e = new MouseEvent('click', { bubbles: true, cancelable: true }); if (#fire(this, e)) #default(this); }
  focus() { #psetmetric(4, this['#n']); } blur() { #psetmetric(4, -1); }
  get tabIndex() { return +(this.getAttribute('tabindex') ?? -1); } set tabIndex(v) { this.setAttribute('tabindex', v); }
  get isContentEditable() { return false; }
};
// attributes that are properties: text ones, yes/no ones, numbers, addresses
#reflect = (c, ks) => ks.split(' ').forEach(k => { const [p, a = p.toLowerCase()] = k.split(':'); #def(c.prototype, p, function () { return this.getAttribute(a) ?? ''; }, function (v) { this.setAttribute(a, v); }); });
#flags = (c, ks) => ks.split(' ').forEach(k => { const [p, a = p.toLowerCase()] = k.split(':'); #def(c.prototype, p, function () { return this.hasAttribute(a); }, function (v) { this.toggleAttribute(a, !!v); }); });
#urls = (c, ks) => ks.split(' ').forEach(a => #def(c.prototype, a, function () { const v = this.getAttribute(a); return v === null ? '' : #resolve(v); }, function (v) { this.setAttribute(a, v); }));
#reflect(Element, 'id className:class slot'); #reflect(HTMLElement, 'title lang dir name type alt rel target width height align placeholder htmlFor:for media content action method enctype pattern min max step accept color face size role ariaLabel:aria-label ariaHidden:aria-hidden ariaExpanded:aria-expanded');
#flags(HTMLElement, 'hidden disabled readOnly required multiple autofocus defer noModule:nomodule open defaultChecked:checked defaultSelected:selected loop controls autoplay muted draggable');
#urls(HTMLElement, 'href src');

//// the elements with a life of their own
#cls = {};
#element = (name, tags, body) => { const C = body(HTMLElement); globalThis[name] = C; tags.split(' ').forEach(t => { #cls[t] = C; }); };
#urlparts = 'protocol host hostname port pathname search hash origin';
#element('HTMLAnchorElement', 'a area', B => { const C = class HTMLAnchorElement extends B { toString() { return this.href; } }; #urlparts.split(' ').forEach(k => #def(C.prototype, k, function () { return this.href ? new URL(this.href)[k] : ''; })); return C; });
#element('HTMLInputElement', 'input', B => class HTMLInputElement extends B {
  get type() { return (this.getAttribute('type') || 'text').toLowerCase(); } set type(v) { this.setAttribute('type', v); }
  get value() { const t = this.type; return t === 'checkbox' || t === 'radio' ? this.getAttribute('value') ?? 'on' : t === 'submit' || t === 'button' || t === 'reset' || t === 'hidden' ? this.getAttribute('value') ?? '' : #dcontrol(this['#n'], 0); }
  set value(v) { const t = this.type; v = v == null ? '' : String(v); if ('checkbox radio submit button reset hidden'.split(' ').includes(t)) this.setAttribute('value', v); else #dsetcontrol(this['#n'], 0, v); }
  get valueAsNumber() { return this.value === '' ? NaN : Number(this.value); } get defaultValue() { return this.getAttribute('value') ?? ''; } set defaultValue(v) { this.setAttribute('value', v); }
  get checked() { return #dcontrol(this['#n'], 1) === '1'; } set checked(v) { #dsetcontrol(this['#n'], 1, v ? '1' : ''); }
  get form() { return this.closest('form'); } get labels() { return this.id ? document.querySelectorAll('label[for="' + this.id + '"]') : []; }
  select() { this.focus(); } setSelectionRange() {} get selectionStart() { return this.value.length; } get selectionEnd() { return this.value.length; }
  checkValidity() { return !(this.required && !(this.type === 'checkbox' ? this.checked : this.value)); } reportValidity() { return this.checkValidity(); } setCustomValidity() {}
  get validity() { return { valid: this.checkValidity(), valueMissing: !this.checkValidity() }; } get files() { return []; }
});
#element('HTMLTextAreaElement', 'textarea', B => class HTMLTextAreaElement extends B {
  get value() { return #dcontrol(this['#n'], 0); } set value(v) { #dsetcontrol(this['#n'], 0, v == null ? '' : String(v)); } get form() { return this.closest('form'); } get type() { return 'textarea'; }
  select() { this.focus(); } setSelectionRange() {} get selectionStart() { return this.value.length; } get selectionEnd() { return this.value.length; } checkValidity() { return !(this.required && !this.value); }
});
#element('HTMLButtonElement', 'button', B => class HTMLButtonElement extends B { get type() { return (this.getAttribute('type') || 'submit').toLowerCase(); } set type(v) { this.setAttribute('type', v); } get value() { return this.getAttribute('value') ?? ''; } set value(v) { this.setAttribute('value', v); } get form() { return this.closest('form'); } });
#element('HTMLOptionElement', 'option', B => class HTMLOptionElement extends B {
  get value() { return this.getAttribute('value') ?? this.text; } set value(v) { this.setAttribute('value', v); } get text() { return this.textContent.trim().replace(/\s+/g, ' '); } set text(v) { this.textContent = v; } get label() { return this.text; }
  get selected() { const s = this.closest('select'); return s ? s.selectedIndex === s.options.indexOf(this) : this.hasAttribute('selected'); } set selected(v) { const s = this.closest('select'); if (s && v) s.selectedIndex = s.options.indexOf(this); else this.toggleAttribute('selected', !!v); }
  get index() { const s = this.closest('select'); return s ? s.options.indexOf(this) : 0; }
});
#element('HTMLSelectElement', 'select', B => class HTMLSelectElement extends B {
  get options() { return this.querySelectorAll('option'); } get length() { return this.options.length; } get form() { return this.closest('form'); } get type() { return 'select-one'; }
  get selectedIndex() { const c = #dcontrol(this['#n'], 2); if (c !== '') return +c; const o = this.options, i = o.findIndex(x => x.hasAttribute('selected')); return i >= 0 ? i : o.length ? 0 : -1; }
  set selectedIndex(i) { if (!#dsetcontrol(this['#n'], 2, String(i))) this.options.forEach((o, k) => { if (o.hasAttribute('selected') !== (k === i)) o.toggleAttribute('selected', k === i); }); }
  get value() { const o = this.options[this.selectedIndex]; return o ? o.value : ''; } set value(v) { this.selectedIndex = this.options.findIndex(o => o.value === String(v)); }
  get selectedOptions() { const o = this.options[this.selectedIndex]; return o ? [o] : []; } add(o, b) { this.insertBefore(o, b ?? null); } checkValidity() { return !(this.required && !this.value); }
});
#element('HTMLFormElement', 'form', B => class HTMLFormElement extends B {
  get elements() { return this.querySelectorAll('input, select, textarea, button'); } get length() { return this.elements.length; }
  submit() { #psetmetric(6, #dplace(this['#n'])); } requestSubmit() { if (#fire(this, new SubmitEvent('submit', { bubbles: true, cancelable: true }))) this.submit(); }
  reset() { this.elements.forEach(e => { if (e.type === 'checkbox' || e.type === 'radio') e.checked = e.defaultChecked; else if (e.defaultValue !== undefined) e.value = e.defaultValue; }); #fire(this, new Event('reset', { bubbles: true })); }
  checkValidity() { return this.elements.every(e => !e.checkValidity || e.checkValidity()); } reportValidity() { return this.checkValidity(); }
});
#element('HTMLImageElement', 'img', B => class HTMLImageElement extends B { get complete() { return true; } get naturalWidth() { return +this.getAttribute('width') || 0; } get naturalHeight() { return +this.getAttribute('height') || 0; } decode() { return Promise.resolve(); } });
Image = function (w, h) { const i = document.createElement('img'); if (w) i.width = w; if (h) i.height = h; return i; };
Option = function (t, v, d, s) { const o = document.createElement('option'); if (t !== undefined) o.text = t; if (v !== undefined) o.value = v; if (s) o.selected = true; return o; };
#element('HTMLScriptElement', 'script', B => class HTMLScriptElement extends B { get text() { return this.textContent; } set text(v) { this.textContent = v; } get async() { return true; } set async(v) {} });
#element('HTMLTemplateElement', 'template', B => class HTMLTemplateElement extends B { get content() { const f = document.createDocumentFragment(); f.append(...this.childNodes.map(c => c.cloneNode(true))); return f; } });
#element('HTMLTableElement', 'table', B => class HTMLTableElement extends B { get rows() { return this.querySelectorAll('tr'); } get tBodies() { return this.children.filter(c => c.localName === 'tbody'); } get tHead() { return this.querySelector('thead'); }
  insertRow(i = -1) { const r = document.createElement('tr'), all = this.rows; if (i < 0 || i >= all.length) { if (!this.tBodies.length) this.append(document.createElement('tbody')); this.tBodies.at(-1).append(r); } else all[i].before(r); return r; } deleteRow(i) { this.rows.at(i).remove(); } });
#element('HTMLTableSectionElement', 'tbody thead tfoot', B => class HTMLTableSectionElement extends B { get rows() { return this.querySelectorAll('tr'); } insertRow(i = -1) { const r = document.createElement('tr'), all = this.rows; if (i < 0 || i >= all.length) this.append(r); else all[i].before(r); return r; } deleteRow(i) { this.rows.at(i).remove(); } });
#element('HTMLTableRowElement', 'tr', B => class HTMLTableRowElement extends B { get cells() { return this.children; } get rowIndex() { return this.closest('table').rows.indexOf(this); } insertCell(i = -1) { const c = document.createElement('td'), all = this.cells; if (i < 0 || i >= all.length) this.append(c); else all[i].before(c); return c; } deleteCell(i) { this.cells.at(i).remove(); } });
#element('HTMLDialogElement', 'dialog', B => class HTMLDialogElement extends B { show() { this.open = true; } showModal() { this.open = true; } close(v) { this.open = false; this.returnValue = v; #fire(this, new Event('close')); } });
#element('HTMLCanvasElement', 'canvas', B => class HTMLCanvasElement extends B { getContext() { return null; } toDataURL() { return 'data:,'; } });
#element('HTMLMediaElement', 'video audio', B => class HTMLMediaElement extends B { play() { return Promise.resolve(); } pause() {} load() {} get paused() { return true; } canPlayType() { return ''; } });
'Div Span Paragraph:p Heading:h1:h2:h3:h4:h5:h6 UList:ul OList:ol LI Label Body Head Html Link Meta Style Title Pre Quote:blockquote HR BR IFrame Details Section'.split(' ').forEach(s => { const [n, ...t] = s.split(':'), C = class extends HTMLElement {}; globalThis['HTML' + n + 'Element'] = C; (t.length ? t : [n.toLowerCase()]).forEach(x => { #cls[x] = C; }); });
#def(#cls.style.prototype, 'sheet', () => null);
SVGElement = class SVGElement extends HTMLElement { get tagName() { return this.localName; } get namespaceURI() { return 'http://www.w3.org/2000/svg'; } }; 'svg path g circle rect line polyline polygon ellipse text tspan defs use symbol'.split(' ').forEach(t => { #cls[t] = SVGElement; });
#make = n => {
  const k = #dkind(n); #making = true;
  try { return k === 1 ? new (#cls[#dname(n)] || HTMLElement)(n) : k === 3 ? new Text(n) : k === 8 ? new Comment(n) : k === 11 ? new DocumentFragment(n) : k === 10 ? new DocumentType(n) : k === 9 ? new Document(n) : new Node(n); } finally { #making = false; }
};

//// events
Event = class Event {
  constructor(type, o = {}) { this.type = type; this.bubbles = !!o.bubbles; this.cancelable = !!o.cancelable; this.composed = !!o.composed; this.defaultPrevented = false; this.target = null; this.currentTarget = null; this.eventPhase = 0; this.isTrusted = false; this.timeStamp = performance.now(); }
  preventDefault() { if (this.cancelable) this.defaultPrevented = true; }
  stopPropagation() { this['#stop'] = true; } stopImmediatePropagation() { this['#stop'] = true; this['#now'] = true; }
  get returnValue() { return !this.defaultPrevented; } set returnValue(v) { if (!v) this.preventDefault(); } get cancelBubble() { return !!this['#stop']; } set cancelBubble(v) { if (v) this.stopPropagation(); }
  get srcElement() { return this.target; } composedPath() { return this['#path'] || []; }
  initEvent(t, b, c) { this.type = t; this.bubbles = !!b; this.cancelable = !!c; }
};
CustomEvent = class CustomEvent extends Event { constructor(t, o = {}) { super(t, o); this.detail = o.detail ?? null; } initCustomEvent(t, b, c, d) { this.initEvent(t, b, c); this.detail = d; } };
'UIEvent MouseEvent:button,buttons,clientX,clientY,pageX,pageY,screenX,screenY,offsetX,offsetY,detail,ctrlKey,shiftKey,altKey,metaKey KeyboardEvent:key,code,keyCode,which,ctrlKey,shiftKey,altKey,metaKey,repeat InputEvent:data,inputType FocusEvent:relatedTarget SubmitEvent:submitter PointerEvent:button,clientX,clientY,pointerId,pointerType WheelEvent:deltaX,deltaY,clientX,clientY TouchEvent:touches PopStateEvent:state HashChangeEvent:oldURL,newURL MessageEvent:data,origin ErrorEvent:message,error StorageEvent:key,newValue ProgressEvent:loaded,total AnimationEvent TransitionEvent DragEvent ClipboardEvent'.split(' ').forEach(s => {
  const [n, f = ''] = s.split(':'), fs = f.split(',').filter(x => x);
  globalThis[n] = class extends Event { constructor(t, o = {}) { super(t, o); fs.forEach(k => { this[k] = o[k] ?? (/^(ctrl|shift|alt|meta)Key$|^repeat$/.test(k) ? false : /^(key|code|data|inputType|message|origin|pointerType)$/.test(k) ? '' : /^(relatedTarget|submitter|state|error|touches)$/.test(k) ? null : 0); }); } getModifierState() { return false; } };
});
// the handler property onclick & co: a function set by a script, or the attribute's text compiled
#handler = (t, type) => {
  const k = 'on' + type, v = t['#h_' + k];
  if (v !== undefined) return v;
  if (t === window) { if (#ghas(k)) return #gget(k); const b = document.body; return b && 'load beforeunload unload hashchange popstate message storage resize'.split(' ').includes(type) && b.hasAttribute(k) ? #handler(b, type) : null; }
  const s = t.getAttribute ? t.getAttribute(k) : null; if (s === null) return null;
  let f = null; try { f = #compile('event', s); } catch (e) { #report(e); }
  return t['#h_' + k] = f;
};
#onprops = 'click dblclick mousedown mouseup mousemove mouseover mouseout mouseenter mouseleave contextmenu wheel keydown keyup keypress input change submit reset focus blur load error abort resize scroll pointerdown pointerup pointermove touchstart touchend touchmove animationend transitionend toggle close DOMContentLoaded beforeunload unload hashchange popstate message storage readystatechange'.split(' ');
#onprops.forEach(t => #def(EventTarget.prototype, 'on' + t, function () { return #handler(this, t); }, function (f) { this['#h_on' + t] = typeof f === 'function' ? f : null; }));
#report = e => { console.error('Uncaught', e); if (typeof window.onerror === 'function') { try { window.onerror(String(e), location.href, 0, 0, e); } catch (x) { console.error('Uncaught', x); } } };
#calls = (t, e, capture) => {
  const all = t['#on'] && t['#on'][e.type], l = all ? all.filter(x => x.capture === capture) : [];
  e.currentTarget = t;
  if (!capture) { const h = #handler(t, e.type); if (h) l.unshift({ f: ev => { if (h.call(t, ev) === false) ev.preventDefault(); } }); }
  for (const x of l) {
    if (e['#now']) return;
    if (x.once) t['#on'][e.type] = t['#on'][e.type].filter(y => y !== x);
    try { if (typeof x.f === 'function') x.f.call(t, e); else x.f.handleEvent(e); } catch (err) { #report(err); }
  }
};
#fire = (t, e) => {
  const up = []; let p = t;
  while (p && p !== window) { up.push(p); p = p === document ? window : p instanceof Node ? p.parentNode : null; }
  if (t !== window && p === window) up.push(window);
  const outer = #ghas('event') ? #gget('event') : undefined; #gset('event', e);
  e.target = t; e['#path'] = up; e['#stop'] = false; e['#now'] = false;
  for (let i = up.length - 1; i > 0 && !e['#stop']; i--) { e.eventPhase = 1; #calls(up[i], e, true); }
  if (!e['#stop']) { e.eventPhase = 2; #calls(t, e, true); if (!e['#now']) #calls(t, e, false); }
  if (e.bubbles) for (let i = 1; i < up.length && !e['#stop']; i++) { e.eventPhase = 3; #calls(up[i], e, false); }
  e.eventPhase = 0; e.currentTarget = null; #gset('event', outer);
  return !e.defaultPrevented;
};

//// the document and the window
#idsel = i => '[id="' + String(i).replace(/["\\]/g, '\\$&') + '"]';
Document = class Document extends Node {
  get nodeName() { return '#document'; } get ownerDocument() { return null; }
  get documentElement() { return #wrap(#dspecial(0)); } get head() { return #wrap(#dspecial(1)); } get body() { return #wrap(#dspecial(2)); } set body(b) { this.body.replaceWith(b); }
  get doctype() { return this.childNodes.find(c => c.nodeType === 10) ?? null; }
  get title() { const t = this.querySelector('title'); return t ? t.textContent.trim().replace(/\s+/g, ' ') : ''; } set title(s) { let t = this.querySelector('title'); if (!t) this.head.append(t = this.createElement('title')); t.textContent = s; }
  getElementById(i) { return #wrap(#dquery(0, #idsel(i), false)[0] ?? -1); }
  getElementsByName(n) { return this.querySelectorAll('[name="' + n + '"]'); }
  createElement(t) { return #wrap(#dnew(1, String(t).toLowerCase())); } createElementNS(n, t) { return this.createElement(t); }
  createTextNode(s) { return new Text(s); } createComment(s) { return #wrap(#dnew(8, String(s))); } createDocumentFragment() { return new DocumentFragment(); }
  createEvent(k) { return new (globalThis[k.replace(/s$/, '')] || Event)(''); } createAttribute(name) { return { name, value: '' }; }
  importNode(n, deep) { return n.cloneNode(deep); } adoptNode(n) { n.remove(); return n; }
  createTreeWalker(root, what = -1, f) { let cur = root; const ok = n => (what === -1 || (what >> (n.nodeType - 1)) & 1) && (!f || (typeof f === 'function' ? f(n) : f.acceptNode(n)) === 1), next = n => { if (n.firstChild) return n.firstChild; while (n && n !== root) { if (n.nextSibling) return n.nextSibling; n = n.parentNode; } return null; }; return { root, get currentNode() { return cur; }, set currentNode(n) { cur = n; }, nextNode() { let n = next(cur); while (n && !ok(n)) n = next(n); if (n) cur = n; return n; } }; }
  createRange() { return { setStart() {}, setEnd() {}, selectNode() {}, selectNodeContents() {}, collapse() {}, createContextualFragment: s => #wrap(#dparse(s)), getBoundingClientRect: () => Element.prototype.getBoundingClientRect() }; }
  write(...s) { if (this['#done']) this.body.insertAdjacentHTML('beforeend', s.join('')); else #dwrite(s.join('')); } writeln(...s) { this.write(...s, '\n'); } open() {} close() {}
  get readyState() { return this['#state'] || 'loading'; } get URL() { return location.href; } get documentURI() { return location.href; } get domain() { return location.hostname; } get referrer() { return ''; }
  get location() { return location; } set location(u) { location.href = u; } get defaultView() { return window; } get characterSet() { return 'UTF-8'; } get charset() { return 'UTF-8'; } get compatMode() { return 'CSS1Compat'; } get contentType() { return 'text/html'; }
  get activeElement() { return #wrap(#dfocus()) || this.body; } get hidden() { return false; } get visibilityState() { return 'visible'; } hasFocus() { return true; }
  get forms() { return this.querySelectorAll('form'); } get images() { return this.querySelectorAll('img'); } get links() { return this.querySelectorAll('a[href], area[href]'); } get scripts() { return this.querySelectorAll('script'); } get all() { return this.querySelectorAll('*'); }
  get currentScript() { return this['#cur'] ?? null; } get styleSheets() { return []; } get scrollingElement() { return this.documentElement; } get cookie() { return #cookies.join('; '); } set cookie(c) { const p = c.split(';')[0].trim(), k = p.split('=')[0], i = #cookies.findIndex(x => x.split('=')[0] === k); if (/max-age=(0|-)|expires=thu, 01 jan 1970/i.test(c)) { if (i >= 0) #cookies.splice(i, 1); } else if (i >= 0) #cookies[i] = p; else #cookies.push(p); }
  execCommand() { return false; } getSelection() { return window.getSelection(); } elementFromPoint() { return null; } get implementation() { return { createHTMLDocument: () => document, hasFeature: () => true }; } get fonts() { return { ready: Promise.resolve(), load: () => Promise.resolve([]) }; }
};
#cookies = []; #mix(Document.prototype, #parentish); HTMLDocument = Document;
#dfocus = () => { const at = #pmetric(4); if (at < 0) return -1; const e = document.querySelectorAll('input, textarea, select, button').find(e => #dplace(e['#n']) === at); return e ? e['#n'] : -1; };
document = #wrap(0);
#win = new EventTarget();
#winprops = {
  get innerWidth() { return #pmetric(0); }, get innerHeight() { return #pmetric(1); }, get outerWidth() { return #pmetric(0); }, get outerHeight() { return #pmetric(1); },
  get scrollY() { return #pmetric(2); }, get pageYOffset() { return #pmetric(2); }, get scrollX() { return 0; }, get pageXOffset() { return 0; }
};
// `window` is the global object: its own events and measures, then the page's variables
globalThis = new Proxy(#win, {
  get: (t, k) => #ghas(k) ? #gget(k) : k in t ? t[k] : k in #winprops ? #winprops[k] : undefined,
  set: (t, k, v) => { if (k === 'location') location.href = v; else if (k.startsWith('on') && #onprops.includes(k.slice(2))) t[k] = v; else #gset(k, v); return true; },
  has: (t, k) => #ghas(k) || k in t || k in #winprops, deleteProperty: (t, k) => { #gdel(k); return true; }, ownKeys: () => []
});
window = globalThis; self = window; top = window; parent = window; frames = window; opener = null; name = ''; closed = false; length = 0; Window = EventTarget;
#win.dispatchEvent = e => #fire(window, e);
['addEventListener', 'removeEventListener', 'dispatchEvent'].forEach(k => { #gset(k, #win[k].bind(#win)); });
devicePixelRatio = 1; screen = { get width() { return innerWidth; }, get height() { return innerHeight; }, availWidth: 1920, availHeight: 1080, colorDepth: 24, orientation: { type: 'landscape-primary' } };
navigator = { userAgent: 'Mozilla/5.0 (compatible; Pellegrino; V16)', appName: 'Netscape', appVersion: '5.0', platform: 'PARENA', vendor: '', product: 'Gecko', language: 'en-US', languages: ['en-US', 'en'], onLine: true, cookieEnabled: true, hardwareConcurrency: 1, maxTouchPoints: 0, sendBeacon: () => true, clipboard: { writeText: () => Promise.reject(new Error('NotAllowedError')) }, userAgentData: undefined };
performance = { '#0': #now(), now() { return #now() - this['#0']; }, get timeOrigin() { return this['#0']; }, mark() {}, measure() {}, getEntriesByType: () => [], getEntriesByName: () => [], timing: {} };
scrollTo = (x, y) => #psetmetric(2, typeof x === 'object' ? x.top ?? 0 : y ?? 0); scroll = scrollTo; scrollBy = (x, y) => #psetmetric(2, #pmetric(2) + (typeof x === 'object' ? x.top ?? 0 : y ?? 0));
alert = m => { console.log('[alert]', m); }; confirm = m => { console.log('[confirm]', m); return true; }; prompt = (m, d = null) => { console.log('[prompt]', m); return d; }; print = () => {}; open = u => { location.href = u; return window; }; close = () => {}; focus = () => {}; blur = () => {}; stop = () => {}; postMessage = m => setTimeout(() => #fire(window, new MessageEvent('message', { data: m, origin: location.origin })), 0);
getSelection = () => ({ toString: () => '', rangeCount: 0, removeAllRanges() {}, addRange() {}, isCollapsed: true }); getComputedStyle = e => e.style; matchMedia = q => { const n = /(min|max)-width:\s*([\d.]+)(px|em|rem)/.exec(q), w = n ? n[2] * (n[3] === 'px' ? 1 : 16) : 0, r = new EventTarget(); r.media = q; r.matches = n ? n[1] === 'min' ? innerWidth >= w : innerWidth <= w : /prefers-color-scheme:\s*dark|^screen$|^all$/.test(q); r.addListener = f => r.addEventListener('change', f); r.removeListener = () => {}; return r; };
#storage = () => { const m = new Map(), s = { getItem: k => m.has(String(k)) ? m.get(String(k)) : null, setItem: (k, v) => { m.set(String(k), String(v)); }, removeItem: k => { m.delete(String(k)); }, clear: () => m.clear(), key: i => [...m.keys()][i] ?? null }; return new Proxy(s, { get: (t, k) => k === 'length' ? m.size : k in t ? t[k] : m.get(k), set: (t, k, v) => { m.set(k, String(v)); return true; }, has: (t, k) => m.has(k), ownKeys: () => [...m.keys()], deleteProperty: (t, k) => m.delete(k) }); };
localStorage = #storage(); sessionStorage = #storage(); crypto = { getRandomValues: a => { for (let i = 0; i < a.length; i++) a[i] = Math.floor(Math.random() * 256); return a; }, randomUUID: () => 'xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx'.replace(/x/g, () => Math.floor(Math.random() * 16).toString(16)) };
btoa = s => { const b = [...s].map(c => c.codePointAt(0)), t = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'; let r = ''; for (let i = 0; i < b.length; i += 3) { const n = b[i] << 16 | (b[i + 1] || 0) << 8 | (b[i + 2] || 0); r += t[n >> 18] + t[n >> 12 & 63] + (i + 1 < b.length ? t[n >> 6 & 63] : '=') + (i + 2 < b.length ? t[n & 63] : '='); } return r; };
atob = s => { const t = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'; let r = '', n = 0, k = 0; for (const c of s.replace(/=+$|\s/g, '')) { n = (n << 6 | t.indexOf(c)) & 16777215; k += 6; if (k >= 8) { k -= 8; r += String.fromCharCode(n >> k & 255); } } return r; };

//// addresses
URLSearchParams = class URLSearchParams {
  constructor(i = '') { this['#l'] = typeof i === 'string' ? i.replace(/^\?/, '').split('&').filter(x => x).map(p => { const k = p.indexOf('='); return (k < 0 ? [p, ''] : [p.slice(0, k), p.slice(k + 1)]).map(x => decodeURIComponent(x.replaceAll('+', ' '))); }) : i[Symbol.iterator] ? [...i].map(([k, v]) => [String(k), String(v)]) : Object.entries(i).map(([k, v]) => [k, String(v)]); }
  ['#ch']() { if (this['#u']) this['#u']['#q'](this.toString()); }
  get(k) { const p = this['#l'].find(x => x[0] === k); return p ? p[1] : null; } getAll(k) { return this['#l'].filter(x => x[0] === k).map(x => x[1]); } has(k) { return this['#l'].some(x => x[0] === k); }
  set(k, v) { const i = this['#l'].findIndex(x => x[0] === k); if (i < 0) this['#l'].push([k, String(v)]); else { this['#l'] = this['#l'].filter((x, j) => x[0] !== k || j === i); this['#l'][i][1] = String(v); } this['#ch'](); }
  append(k, v) { this['#l'].push([String(k), String(v)]); this['#ch'](); } delete(k) { this['#l'] = this['#l'].filter(x => x[0] !== k); this['#ch'](); } sort() { this['#l'].sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0); }
  forEach(f) { this['#l'].forEach(([k, v]) => f(v, k, this)); } keys() { return this['#l'].map(x => x[0]).values(); } values() { return this['#l'].map(x => x[1]).values(); } entries() { return this['#l'].slice().values(); } get size() { return this['#l'].length; }
  [Symbol.iterator]() { return this['#l'].slice(); } toString() { const e = s => encodeURIComponent(s).replaceAll('%20', '+'); return this['#l'].map(([k, v]) => e(k) + '=' + e(v)).join('&'); }
};
#split = u => /^([a-z][a-z\d+.-]*:)(?:\/\/(?:([^\/?#@]*)@)?([^\/?#:]*|\[[^\]]*\])(?::(\d*))?)?([^?#]*)(\?[^#]*)?(#.*)?$/i.exec(u);
#dots = p => { const r = []; for (const s of p.split('/')) if (s === '..') { if (r.length > 1) r.pop(); } else if (s !== '.') r.push(s); if (/\/\.\.?$/.test(p)) r.push(''); return r.join('/'); };
#join = (u, base) => {
  u = String(u).trim(); if (#split(u)) return u; const b = base && #split(base); if (!b) throw new TypeError('Invalid URL: ' + u);
  const o = b[1] + '//' + b[3] + (b[4] ? ':' + b[4] : ''); if (u.startsWith('//')) return b[1] + u; if (u[0] === '/') return o + #dots(u); if (u[0] === '?') return o + b[5] + u; if (u[0] === '#') return o + b[5] + (b[6] || '') + u; if (u === '') return o + b[5] + (b[6] || '');
  const q = u.search(/[?#]/), path = q < 0 ? u : u.slice(0, q); return o + #dots((b[5].slice(0, b[5].lastIndexOf('/') + 1) || '/') + path) + (q < 0 ? '' : u.slice(q));
};
#resolve = u => { try { return new URL(u, document.querySelector('base[href]') ? #join(document.querySelector('base[href]').getAttribute('href'), location.href) : location.href).href; } catch (e) { return u; } };
URL = class URL {
  constructor(u, base) {
    const m = #split(#join(u, base === undefined ? undefined : String(base))); if (!m) throw new TypeError('Invalid URL: ' + u);
    this.protocol = m[1].toLowerCase(); this['#a'] = m[3] !== undefined; this.username = (m[2] || '').split(':')[0]; this.password = (m[2] || '').split(':')[1] || ''; this.hostname = (m[3] || '').toLowerCase();
    this.port = m[4] === ({ 'http:': '80', 'https:': '443' })[this.protocol] ? '' : m[4] || ''; this.pathname = this['#a'] ? #dots(m[5] || '/') : m[5]; this['#s'] = m[6] && m[6] !== '?' ? m[6] : ''; this['#h'] = m[7] && m[7] !== '#' ? m[7] : ''; this.searchParams = new URLSearchParams(this['#s']); this.searchParams['#u'] = this;
  }
  ['#q'](s) { this['#s'] = s ? '?' + s : ''; }
  get search() { return this['#s']; } set search(s) { this['#q'](String(s).replace(/^\?/, '')); this.searchParams['#l'] = new URLSearchParams(this['#s'])['#l']; } get hash() { return this['#h']; } set hash(h) { h = String(h).replace(/^#/, ''); this['#h'] = h ? '#' + h : ''; }
  get host() { return this.hostname + (this.port ? ':' + this.port : ''); } get origin() { return this['#a'] ? this.protocol + '//' + this.host : 'null'; }
  get href() { return this.protocol + (this['#a'] ? '//' + (this.username ? this.username + (this.password ? ':' + this.password : '') + '@' : '') + this.host : '') + this.pathname + this['#s'] + this['#h']; }
  toString() { return this.href; } toJSON() { return this.href; } static canParse(u, b) { try { new URL(u, b); return true; } catch (e) { return false; } } static createObjectURL() { return 'blob:null'; } static revokeObjectURL() {}
};
#here = null; #href = () => #here ?? #purl();
location = { get href() { return #href(); }, set href(u) { #go(u, 0); }, assign: u => #go(u, 0), replace: u => #go(u, 1), reload: () => #pgo('', 4), toString() { return #href(); }, get ancestorOrigins() { return []; } };
#urlparts.split(' ').forEach(k => #def(location, k, () => { try { return new URL(#href())[k]; } catch (e) { return ''; } }, v => { const u = new URL(#href()); u[k] = v; #go(u.href, 0); }));
#go = (u, kind) => { const t = #join(u, #href()), old = #href(); if (/^javascript:/i.test(t)) return #run(decodeURIComponent(t.slice(11))); if (t.split('#')[0] === old.split('#')[0] && t.includes('#')) { #here = t; #hist.push([t, null]); setTimeout(() => #fire(window, new HashChangeEvent('hashchange', { oldURL: old, newURL: t })), 0); #psetmetric(5, #anchor(t)); return; } #pgo(t, kind); };
#anchor = t => { const i = decodeURIComponent(t.split('#')[1] || ''), e = i && (document.getElementById(i) || document.getElementsByName(i)[0]); return e ? e['#n'] : -1; };
#hist = []; #hat = 0;
history = {
  get length() { return Math.max(1, #hist.length); }, get state() { return #hist.length ? #hist[#hat][1] : null; }, scrollRestoration: 'auto',
  pushState(s, t, u) { if (!#hist.length) #hist.push([#href(), null]); #hist.length = #hat + 1; if (u != null) #here = #join(u, #href()); #hist.push([#href(), s]); #hat = #hist.length - 1; },
  replaceState(s, t, u) { if (u != null) #here = #join(u, #href()); #hist[#hat] = [#href(), s]; },
  go(n = 0) { const k = #hat + n; if (n && k >= 0 && k < #hist.length) { #hat = k; #here = #hist[k][0]; setTimeout(() => #fire(window, new PopStateEvent('popstate', { state: #hist[k][1] })), 0); } else #pgo('', n < 0 ? 2 : n > 0 ? 3 : 4); }, back() { this.go(-1); }, forward() { this.go(1); }
};

//// timers
#timers = []; #tid = 0;
#rewake = () => #wake(#timers.length ? #timers.reduce((a, t) => Math.min(a, t.at), Infinity) : -1);
#timer = (f, ms, args, every) => { const id = ++#tid; #timers.push({ id, f, at: #now() + Math.max(every === null ? 0 : 1, +ms || 0), every, args }); #rewake(); return id; };
setTimeout = (f, ms, ...a) => #timer(f, ms, a, null); setInterval = (f, ms, ...a) => #timer(f, ms, a, Math.max(4, +ms || 0));
clearTimeout = id => { #timers = #timers.filter(t => t.id !== id); #rewake(); }; clearInterval = clearTimeout;
#frames = []; requestAnimationFrame = f => { const id = ++#tid; #frames.push({ id, f }); if (#frames.length === 1) #timer(() => { const l = #frames; #frames = []; const t = performance.now(); for (const x of l) try { x.f(t); } catch (e) { #report(e); } }, 16, [], null); return id; };
cancelAnimationFrame = id => { #frames = #frames.filter(x => x.id !== id); }; requestIdleCallback = f => setTimeout(() => f({ didTimeout: false, timeRemaining: () => 10 }), 1); cancelIdleCallback = clearTimeout; setImmediate = (f, ...a) => setTimeout(f, 0, ...a);
#keep(2, () => {
  const now = #now(), due = #timers.filter(t => t.at <= now).sort((a, b) => a.at - b.at || a.id - b.id);
  for (const t of due) {
    if (!#timers.includes(t)) continue;
    if (t.every === null) #timers.splice(#timers.indexOf(t), 1); else t.at = now + t.every;
    try { if (typeof t.f === 'function') t.f(...t.args); else #run(String(t.f)); } catch (e) { #report(e); }
  }
  #rewake();
});

//// fetch, XMLHttpRequest
Headers = class Headers { constructor(h) { this['#m'] = {}; if (h) for (const [k, v] of h[Symbol.iterator] ? h : Object.entries(h)) this.append(k, v); } get(k) { return this['#m'][k.toLowerCase()] ?? null; } set(k, v) { this['#m'][k.toLowerCase()] = String(v); } append(k, v) { this.set(k, this.has(k) ? this.get(k) + ', ' + v : v); } has(k) { return k.toLowerCase() in this['#m'] && this['#m'][k.toLowerCase()] !== undefined; } delete(k) { delete this['#m'][k.toLowerCase()]; } forEach(f) { Object.entries(this['#m']).forEach(([k, v]) => f(v, k, this)); } entries() { return Object.entries(this['#m']).values(); } keys() { return Object.keys(this['#m']).values(); } [Symbol.iterator]() { return Object.entries(this['#m']); } };
Response = class Response { constructor(b = '', o = {}) { this['#b'] = b ?? ''; this.status = o.status ?? 200; this.statusText = o.statusText ?? ''; this.headers = o.headers instanceof Headers ? o.headers : new Headers(o.headers); this.url = o.url ?? ''; this.ok = this.status >= 200 && this.status < 300; this.redirected = false; this.type = 'basic'; this.bodyUsed = false; } text() { this.bodyUsed = true; return Promise.resolve(this['#b']); } json() { return this.text().then(JSON.parse); } blob() { return this.text().then(t => new Blob([t])); } clone() { return new Response(this['#b'], this); } static json(x) { return new Response(JSON.stringify(x)); } };
Request = class Request { constructor(u, o = {}) { this.url = #resolve(u.url ?? String(u)); this.method = (o.method || u.method || 'GET').toUpperCase(); this.body = o.body ?? u.body ?? null; this.headers = new Headers(o.headers || u.headers); } };
Blob = class Blob { constructor(p = [], o = {}) { this['#t'] = p.map(x => x instanceof Blob ? x['#t'] : String(x)).join(''); this.type = o.type || ''; this.size = this['#t'].length; } text() { return Promise.resolve(this['#t']); } };
FormData = class FormData { constructor(f) { this['#l'] = []; if (f) f.elements.forEach(e => { if (!e.name || e.disabled || e.localName === 'button' || 'submit button reset image'.split(' ').includes(e.type) || (e.type === 'checkbox' || e.type === 'radio') && !e.checked) return; this['#l'].push([e.name, e.value]); }); } };
['get', 'getAll', 'has', 'set', 'append', 'delete', 'forEach', 'keys', 'values', 'entries', '#ch', Symbol.iterator].forEach(k => { FormData.prototype[k] = URLSearchParams.prototype[k]; });
AbortController = class AbortController { constructor() { this.signal = new EventTarget(); this.signal.aborted = false; this.signal.throwIfAborted = () => { if (this.signal.aborted) throw this.signal.reason; }; } abort(r) { if (this.signal.aborted) return; const e = new Error('The operation was aborted'); e.name = 'AbortError'; this.signal.aborted = true; this.signal.reason = r ?? e; #fire(this.signal, new Event('abort')); } };
AbortSignal = { timeout: ms => { const c = new AbortController(); setTimeout(() => c.abort(), ms); return c.signal; } };
#asks = {}; #askid = 0; #waiting = []; #busy = 0;
// one request at a time goes out; done(status, header text, body). script: it is a <script>'s file, which may come from
// anywhere; whether a page may see another site's answer is for the browser to decide (status 0: it may not)
#ask = (url, method, body, type, done, script = false) => { #waiting.push({ url, method, body, type, done, script }); #pumpasks(); };
#pumpasks = () => { while (!#busy && #waiting.length) { const q = #waiting.shift(), id = ++#askid; #asks[id] = q; #busy = id; if (!#pfetch(id, q.url, q.method, q.body == null ? '' : q.body, q.script)) { #busy = 0; delete #asks[id]; #job(() => q.done(0, '', '')); } } };
#keep(3, (id, status, head, body) => { const q = #asks[id]; delete #asks[id]; if (#busy === id) #busy = 0; if (q) try { q.done(status, head, body); } catch (e) { #report(e); } #pumpasks(); });
#headers = t => new Headers(t.split('\n').slice(1).map(l => { const i = l.indexOf(':'); return i > 0 ? [l.slice(0, i).trim(), l.slice(i + 1).trim()] : null; }).filter(x => x));
fetch = (u, o = {}) => new Promise((ok, no) => {
  const r = new Request(u, o), s = o.signal; if (s && s.aborted) return no(s.reason); if (s) s.addEventListener('abort', () => no(s.reason));
  if (r.url.startsWith('data:')) { const i = r.url.indexOf(','), b = r.url.slice(i + 1); return ok(new Response(r.url.slice(0, i).endsWith(';base64') ? atob(b) : decodeURIComponent(b), { url: r.url })); }
  #ask(r.url, r.method, r.body instanceof FormData ? new URLSearchParams([...r.body]).toString() : r.body == null ? null : String(r.body), r.headers.get('content-type') || '', (status, h, b) => status ? ok(new Response(b, { status, headers: #headers(h), url: r.url })) : no(new TypeError('Failed to fetch')));
});
XMLHttpRequest = class XMLHttpRequest extends EventTarget {
  constructor() { super(); this.readyState = 0; this.status = 0; this.statusText = ''; this.responseText = ''; this.responseType = ''; this.response = ''; this.responseURL = ''; this.withCredentials = false; this.upload = new EventTarget(); }
  open(m, u) { this['#m'] = m.toUpperCase(); this['#u'] = #resolve(u); this['#go'](1); } setRequestHeader(k, v) {} overrideMimeType() {} abort() { this['#dead'] = true; }
  ['#go'](s) { this.readyState = s; #fire(this, new Event('readystatechange')); }
  send(b) { #ask(this['#u'], this['#m'], b == null ? null : String(b), '', (status, h, t) => { if (this['#dead']) return; this.status = status; this['#h'] = #headers(h); this.responseURL = this['#u']; if (status) { this.responseText = t; this.response = this.responseType === 'json' ? JSON.parse(t) : t; } this['#go'](4); #fire(this, new ProgressEvent(status ? 'load' : 'error', { loaded: t.length, total: t.length })); #fire(this, new ProgressEvent('loadend')); }); }
  getResponseHeader(k) { return this['#h'] ? this['#h'].get(k) : null; } getAllResponseHeaders() { return this['#h'] ? [...this['#h']].map(([k, v]) => k + ': ' + v).join('\r\n') : ''; }
};
Object.assign(XMLHttpRequest, { UNSENT: 0, OPENED: 1, HEADERS_RECEIVED: 2, LOADING: 3, DONE: 4 });

//// observers, and other things pages ask for
MutationObserver = class MutationObserver { constructor(f) {} observe() {} disconnect() {} takeRecords() { return []; } };
IntersectionObserver = class IntersectionObserver { constructor(f) { this['#f'] = f; } observe(e) { setTimeout(() => { try { this['#f']([{ target: e, isIntersecting: true, intersectionRatio: 1, boundingClientRect: e.getBoundingClientRect(), time: performance.now() }], this); } catch (x) { #report(x); } }, 0); } unobserve() {} disconnect() {} takeRecords() { return []; } };
ResizeObserver = class ResizeObserver { constructor(f) {} observe() {} unobserve() {} disconnect() {} };
DOMParser = class DOMParser { parseFromString(s) { const f = #wrap(#dparse(String(s))); f.body = f; f.documentElement = f; f.head = f; f.getElementById = i => f.querySelector(#idsel(i)); return f; } };
XMLSerializer = class XMLSerializer { serializeToString(n) { return #dhtml(n['#n'], true); } };
customElements = { define() {}, get() {}, whenDefined: () => new Promise(() => {}), upgrade() {} };
NodeFilter = { SHOW_ALL: -1, SHOW_ELEMENT: 1, SHOW_TEXT: 4, SHOW_COMMENT: 128, FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3 }; NodeList = Array; HTMLCollection = Array; DOMTokenList = #tokens; Storage = Object; CSSStyleDeclaration = Object;
TextEncoder = class TextEncoder { encode(s) { const r = []; for (const c of encodeURIComponent(s).match(/%..|./g) || []) r.push(c[0] === '%' && c.length === 3 ? parseInt(c.slice(1), 16) : c.charCodeAt(0)); return r; } };
TextDecoder = class TextDecoder { decode(a) { return a ? decodeURIComponent(Array.from(a).map(b => '%' + b.toString(16).padStart(2, '0')).join('')) : ''; } };

//// scripts that scripts bring, default actions, and what the embedder calls
#isjs = e => { const t = (e.getAttribute('type') || '').trim().toLowerCase(); return t === '' || t === 'module' || /^(text|application)\/(x-)?(java|ecma)script/.test(t); };
#exec = (e, code) => { document['#cur'] = e; try { #run(code); } catch (x) { #report(x); } document['#cur'] = null; };
#arrived = c => {
  if (c.nodeType !== 1) return;
  for (const s of c.localName === 'script' ? [c] : c.querySelectorAll('script')) {
    if (s['#ran'] || !#isjs(s)) continue; const src = s.getAttribute('src'); if (src === null && !s.textContent) continue; s['#ran'] = true;
    if (src === null) #exec(s, s.textContent); else #ask(#resolve(src), 'GET', null, '', (status, h, b) => { const ok = status >= 200 && status < 300; if (ok) #exec(s, b); #fire(s, new Event(ok ? 'load' : 'error')); }, true);
  }
  if (c.localName === 'img' || c.localName === 'link') setTimeout(() => #fire(c, new Event('load')), 0);
};
// what a click does when no script prevents it and the browser is not the one that clicked
#default = e => {
  const a = e.closest('a[href]'); if (a) return #go(a.getAttribute('href'), 0);
  const l = e.closest('label'), t = l && e.localName !== 'input' ? l.htmlFor ? document.getElementById(l.htmlFor) : l.querySelector('input, select, textarea') : e.closest('input, button, summary');
  if (!t) return; if (l && t !== e) return t.click();
  if (t.localName === 'summary') return t.parentNode.toggleAttribute('open');
  if (t.type === 'checkbox' || t.type === 'radio') { t.checked = t.type === 'radio' || !t.checked; #fire(t, new Event('input', { bubbles: true })); #fire(t, new Event('change', { bubbles: true })); }
  else if (t.type === 'submit' && t.form) t.form.requestSubmit(); else if (t.type === 'reset' && t.form) t.form.reset();
};
// (type, node, x, y, text): 1 when the browser may go on with what it does by itself. node -1 is the document's body, -2 the window
#keep(1, (type, n, x, y, text) => {
  const t = n === -2 ? window : (n < 0 ? document.body : #wrap(n)) || document, o = { bubbles: !'focus blur load resize scroll'.split(' ').includes(type), cancelable: !'input change focus blur load resize scroll'.split(' ').includes(type), clientX: x, clientY: y, pageX: x, pageY: y + #pmetric(2), detail: 1, key: text, data: text };
  const C = /^(click|dblclick|mouse|contextmenu)/.test(type) ? MouseEvent : type.startsWith('key') ? KeyboardEvent : type === 'input' ? InputEvent : type === 'submit' ? SubmitEvent : type === 'focus' || type === 'blur' ? FocusEvent : Event;
  if (C === KeyboardEvent) { o.code = text.length === 1 ? 'Key' + text.toUpperCase() : text; o.keyCode = o.which = ({ Enter: 13, Escape: 27, Tab: 9, Backspace: 8, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, ' ': 32, PageUp: 33, PageDown: 34, Home: 36, End: 35 })[text] ?? text.toUpperCase().charCodeAt(0); }
  if (type === 'click' && t instanceof Node) for (const k of ['mousedown', 'mouseup']) #fire(t, new MouseEvent(k, o));
  const e = new C(type, o); e.isTrusted = true;
  const ok = #fire(t, e); if (ok && type === 'click') { const a = t.closest && t.closest('a[href^="javascript:"]'); if (a) { #go(a.getAttribute('href'), 0); return 0; } }
  return ok ? 1 : 0;
});
// (what, node, text): 0 run a parsed <script> (text: its fetched source, or null for the text in it), 1 the document is read, 2 everything is loaded; returns the address to fetch first for an external script
#keep(4, (what, n, text) => {
  if (what === 0) {
    const s = #wrap(n); if (!#isjs(s) || s['#ran'] || s.noModule) return ''; const src = s.getAttribute('src');
    if (src !== null && text === null) return #resolve(src); s['#ran'] = true;
    if (src !== null && text === undefined) { #fire(s, new Event('error')); return ''; }
    if (s.type === 'module' && src === null || s.defer && src !== null || s.type === 'module') { #later.push([s, text ?? s.textContent]); return ''; }
    #exec(s, text ?? s.textContent); if (src !== null) #fire(s, new Event('load')); return '';
  }
  if (what === 1) { document['#state'] = 'interactive'; #fire(document, new Event('readystatechange')); for (const [s, c] of #later) { #exec(s, c); if (s.hasAttribute('src')) #fire(s, new Event('load')); } #later = []; document['#done'] = true; #fire(document, new Event('DOMContentLoaded', { bubbles: true })); if (location.hash) #psetmetric(5, #anchor(location.href)); return ''; }
  document['#state'] = 'complete'; #fire(document, new Event('readystatechange')); #fire(window, new Event('load')); #fire(window, new Event('pageshow')); return '';
});
#later = [];
