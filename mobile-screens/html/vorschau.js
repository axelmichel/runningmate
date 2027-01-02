// Zeigt einen Entwurf im Browser an: füllt die {{platzhalter}} der Vorlage und zeichnet nach jedem Tippen neu.
class DCLogic {
  constructor(props) { this.props = props || {}; this.state = {}; }
  setState(next) { this.state = { ...this.state, ...next }; zeichne(); }
}
const wert = (pfad, daten) => {
  pfad = pfad.trim();
  if (pfad === 'true') return true;
  if (pfad === 'false') return false;
  return pfad.split('.').reduce((v, k) => (v == null ? undefined : v[k]), daten);
};
const GANZ = /^\s*\{\{([^}]+)\}\}\s*$/;
const fuelle = (text, daten) => text.replace(/\{\{([^}]+)\}\}/g, (_, p) => { const v = wert(p, daten); return v == null ? '' : v; });
const melde = (e) => e.currentTarget.hoert[e.type]?.(e);
function baue(knoten, daten, ziel) {
  for (const k of knoten.childNodes) {
    if (k.nodeType === 3) { ziel.append(fuelle(k.data, daten)); continue; }
    if (k.nodeType !== 1) continue;
    const name = k.localName;
    if (name === 'sc-if') { if (wert(k.getAttribute('value').match(GANZ)[1], daten)) baue(k, daten, ziel); continue; }
    if (name === 'sc-for') {
      const liste = wert(k.getAttribute('list').match(GANZ)[1], daten) || [];
      for (const eintrag of liste) baue(k, { ...daten, [k.getAttribute('as')]: eintrag }, ziel);
      continue;
    }
    const el = k.cloneNode(false);
    for (const { name: a, value } of [...k.attributes]) {
      const treffer = value.match(GANZ);
      if (treffer) {
        const v = wert(treffer[1], daten);
        if (a.startsWith('on')) { el.removeAttribute(a); (el.hoert ||= {})[a.slice(2)] = v; if (v) el.addEventListener(a.slice(2), melde); }
        else if (a === 'disabled') { if (!v) el.removeAttribute(a); }
        else el.setAttribute(a, v == null ? '' : v);
      } else if (value.includes('{{')) el.setAttribute(a, fuelle(value, daten));
    }
    baue(k, daten, el);
    ziel.append(el);
  }
}
// Übernimmt nur, was sich geändert hat, damit Regler beim Ziehen nicht ersetzt werden.
function gleicheAb(alt, neu) {
  const a = [...alt.childNodes], n = [...neu.childNodes];
  n.forEach((k, i) => {
    const v = a[i];
    if (!v) alt.append(k);
    else if (v.nodeType !== k.nodeType || v.nodeName !== k.nodeName) v.replaceWith(k);
    else if (k.nodeType === 3) { if (v.data !== k.data) v.data = k.data; }
    else {
      for (const { name } of [...v.attributes]) if (!k.hasAttribute(name)) v.removeAttribute(name);
      for (const { name, value } of k.attributes) if (v.getAttribute(name) !== value) v.setAttribute(name, value);
      for (const art of Object.keys(k.hoert || {})) if (!v.hoert?.[art]) v.addEventListener(art, melde);
      v.hoert = k.hoert;
      gleicheAb(v, k);
    }
  });
  a.slice(n.length).forEach((k) => k.remove());
}
let screen;
function zeichne() {
  const neu = document.createDocumentFragment();
  baue(document.getElementById('vorlage').content, screen.renderVals(), neu);
  gleicheAb(document.getElementById('app'), neu);
}
function starte(Klasse) { screen = new Klasse({}); zeichne(); }
