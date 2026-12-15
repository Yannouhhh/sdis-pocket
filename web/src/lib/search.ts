// Recherche plein texte locale (TF-IDF), insensible aux accents.
// Chaque passage garde son document et sa page pour les citations.
import { normalize } from './utils';

export interface SnapshotDoc { id: string; title: string; pages: string[] }
export interface Passage { docId: string; docTitle: string; page: number; text: string; score: number }

const STOP = new Set(('le la les un une des de du d l et ou a au aux en dans par pour sur avec sans sous ce ces cet cette qui que quoi quel quelle quels quelles dont est sont etre il elle ils elles on nous vous je tu se sa son ses leur leurs ne pas plus moins comment pourquoi quand faut doit dois peut y c s n qu j t m me te mon ma mes tes nos vos the of and to').split(' '));

export function terms(query: string): string[] {
  const out: string[] = [];
  for (const t of normalize(query).split(/[^a-z0-9]+/)) {
    if (t.length >= 2 && !STOP.has(t) && !out.includes(t)) out.push(t);
  }
  return out;
}

export function chunks(page: string, size = 700): string[] {
  const paras = page.split('\n').map((p) => p.trim()).filter(Boolean);
  const res: string[] = [];
  let cur = '';
  for (const p of paras) {
    if (cur.length + p.length > size && cur) { res.push(cur); cur = ''; }
    cur += cur ? '\n' + p : p;
  }
  if (cur) res.push(cur);
  return res;
}

const count = (text: string, term: string) => {
  let n = 0, i = text.indexOf(term);
  while (i >= 0 && n < 50) { n++; i = text.indexOf(term, i + term.length); }
  return n;
};

export function searchPassages(query: string, docs: SnapshotDoc[], limit = 6): Passage[] {
  const qt = terms(query);
  if (!qt.length) return [];
  const nq = normalize(query.trim());
  const cands: { doc: SnapshotDoc; page: number; text: string; norm: string }[] = [];
  for (const doc of docs) {
    doc.pages.forEach((page, i) => {
      for (const c of chunks(page)) cands.push({ doc, page: i + 1, text: c, norm: normalize(c) });
    });
  }
  if (!cands.length) return [];
  const df = new Map(qt.map((t) => [t, cands.reduce((a, c) => a + (c.norm.includes(t) ? 1 : 0), 0)]));
  const total = cands.length;
  const scored: Passage[] = [];
  for (const c of cands) {
    let score = 0, matched = 0;
    for (const t of qt) {
      const tf = count(c.norm, t);
      if (!tf) continue;
      matched++;
      score += (1 + Math.log(tf)) * Math.log(1 + total / (df.get(t) || 1));
    }
    if (!matched) continue;
    score *= 0.5 + matched / qt.length;
    if (nq.length > 6 && c.norm.includes(nq)) score *= 1.8;
    if (qt.some((t) => normalize(c.doc.title).includes(t))) score *= 1.15;
    scored.push({ docId: c.doc.id, docTitle: c.doc.title, page: c.page, text: c.text, score });
  }
  return scored.sort((a, b) => b.score - a.score).slice(0, limit);
}

/** Résumé extractif (sans IA) : les phrases les plus représentatives, dans l'ordre du texte. */
export function extractiveSummary(pages: string[], maxSentences = 8): { sentence: string; page: number }[] {
  const sentences: { s: string; page: number; idx: number }[] = [];
  pages.forEach((p, i) => {
    p.replace(/\n+/g, ' ').split(/(?<=[.!?;])\s+/).forEach((s) => {
      const t = s.trim();
      if (t.length >= 40 && t.length <= 300) sentences.push({ s: t, page: i + 1, idx: sentences.length });
    });
  });
  if (!sentences.length) return [];
  const freq = new Map<string, number>();
  for (const { s } of sentences) for (const t of terms(s)) if (t.length > 3) freq.set(t, (freq.get(t) || 0) + 1);
  const ranked = sentences.map((x) => {
    const ts = terms(x.s).filter((t) => t.length > 3);
    const score = ts.reduce((a, t) => a + (freq.get(t) || 0), 0) / Math.max(4, ts.length);
    return { ...x, score };
  }).sort((a, b) => b.score - a.score).slice(0, maxSentences).sort((a, b) => a.idx - b.idx);
  return ranked.map((r) => ({ sentence: r.s, page: r.page }));
}
