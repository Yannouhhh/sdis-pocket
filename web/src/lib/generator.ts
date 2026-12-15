// Génération de flashcards, QCM, vrai/faux et fiche de révision SANS IA :
// règles d'extraction (« Terme : définition », sigles, valeurs chiffrées).
// Le texte du document est repris tel quel, avec sa page source.
import { normalize } from './utils';

export interface GenCard { front: string; back: string; page: number; excerpt: string }
export interface GenQuestion { type: 'mcq' | 'truefalse'; prompt: string; choices: string[]; correct: number; explanation: string; page: number; excerpt: string }
export interface GenOutput { cards: GenCard[]; questions: GenQuestion[]; sheet: string }

interface Def { term: string; def: string; page: number; excerpt: string; acronym: boolean }
interface Fig { sentence: string; value: string; unit: string; page: number }

const shuffle = <T,>(a: T[]) => { const b = [...a]; for (let i = b.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [b[i], b[j]] = [b[j], b[i]]; } return b; };
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const trunc = (s: string, n: number) => (s.length > n ? s.slice(0, n - 1) + '…' : s);
const BANNED = ['http', 'www', 'page', 'tél', 'tel', 'mail', 'fax', 'date', 'objet', 'réf', 'ref', 'pj', 'copie', 'destinataire', 'signé', 'le chef', 'annexe', 'version'];

const isAcronym = (t: string) => t.length <= 10 && !t.includes(' ') && /[A-Z].*[A-Z]/.test(t) && t === t.toUpperCase();

function validTerm(t: string) {
  if (t.length < 2 || t.length > 60 || t.split(' ').length > 7) return false;
  if (!/^\p{L}/u.test(t)) return false;
  const l = t.toLowerCase();
  return !BANNED.some((b) => l.startsWith(b));
}

const cleanTerm = (s: string) => s.trim().replace(/^[•\-–—*·▪►✓\d.)\s]+/u, '').trim();

export function extractDefinitions(pages: string[]): Def[] {
  const out: Def[] = [];
  const seen = new Set<string>();
  const acr = /([A-ZÀ-Ý][\p{L}'’\- ]{6,90}?)\s*\(([A-Z][A-Z0-9]{1,9})\)/gu;
  pages.forEach((page, pi) => {
    for (const raw of page.split('\n')) {
      const line = raw.trim();
      if (line.length < 8 || line.length > 400) continue;
      const m = line.match(/^(.{2,70}?)\s?(?: : |: | = )(.+)$/);
      if (m) {
        const term = cleanTerm(m[1]);
        const def = m[2].trim();
        if (validTerm(term) && def.length >= 10 && def.length <= 300 && /\p{L}/u.test(def)) {
          const key = normalize(term);
          if (!seen.has(key)) {
            seen.add(key);
            out.push({ term, def: cap(def), page: pi + 1, excerpt: line, acronym: isAcronym(term) });
          }
          continue;
        }
      }
      for (const mm of line.matchAll(acr)) {
        const expansion = mm[1].trim();
        const acronym = mm[2];
        const initials = normalize(expansion.split(/[\s\-'’]+/).map((w) => w[0] ?? '').join('')).toUpperCase();
        if (!initials.includes(acronym[0])) continue;
        const key = normalize(acronym);
        if (seen.has(key)) continue;
        seen.add(key);
        const words = expansion.split(' ');
        const keep = Math.min(words.length, Math.max(acronym.length * 2, 3));
        out.push({ term: acronym, def: cap(words.slice(-keep).join(' ')), page: pi + 1, excerpt: line, acronym: true });
      }
    }
  });
  return out;
}

export function extractFigures(pages: string[]): Fig[] {
  const re = /(\d+(?:[.,]\d+)?)\s?(m³\/h|l\/min|L\/min|km\/h|bars?|°C|%|mètres?|litres?|minutes?|secondes?|heures?|kg|km|cm|mm|ans|min|m|l|L|s|h)(?![\p{L}])/u;
  const out: Fig[] = [];
  const seen = new Set<string>();
  pages.forEach((page, pi) => {
    for (const raw of page.replace(/\n/g, ' ').split(/[.;!?•]/)) {
      const s = raw.trim();
      if (s.length < 30 || s.length > 220) continue;
      const m = s.match(re);
      if (!m) continue;
      if (m[1].length >= 4 && !/[.,]/.test(m[1])) continue; // années, numéros
      const key = normalize(s);
      if (seen.has(key)) continue;
      seen.add(key);
      out.push({ sentence: s, value: m[1], unit: m[2], page: pi + 1 });
      if (out.length >= 60) return;
    }
  });
  return out;
}

function numericChoices(value: string): string[] | null {
  const comma = value.includes(',');
  const n = parseFloat(value.replace(',', '.'));
  if (!(n > 0)) return null;
  const int = Number.isInteger(n);
  const fmt = (x: number) => (int ? String(Math.round(x)) : (comma ? x.toFixed(1).replace('.', ',') : x.toFixed(1)));
  const set = [value];
  for (const c of [n * 2, n / 2, n * 1.5, n + (int ? 1 : 0.5), n * 3, n - (int ? 1 : 0.5)]) {
    const t = fmt(c);
    if (c > 0 && !set.includes(t)) set.push(t);
    if (set.length === 4) break;
  }
  return set.length === 4 ? set : null;
}

export function generate(title: string, pages: string[], maxCards = 40, maxQuestions = 30): GenOutput {
  const defs = extractDefinitions(pages);
  const figs = extractFigures(pages);
  const cards: GenCard[] = [];
  const questions: GenQuestion[] = [];
  const fronts = new Set<string>();

  for (const d of defs) {
    const front = d.acronym ? `Que signifie le sigle « ${d.term} » ?` : `Définition : « ${d.term} »`;
    if (fronts.has(front)) continue;
    fronts.add(front);
    cards.push({ front, back: d.def, page: d.page, excerpt: d.excerpt });
    if (cards.length >= maxCards) break;
  }
  for (const f of figs) {
    if (cards.length >= maxCards) break;
    const blank = f.sentence.replace(f.value, '____');
    if (blank === f.sentence) continue;
    const front = `Complétez : ${blank}`;
    if (fronts.has(front)) continue;
    fronts.add(front);
    cards.push({ front, back: `${f.value} ${f.unit}`.trim(), page: f.page, excerpt: f.sentence });
  }

  // QCM sur les définitions (distracteurs = autres définitions du même document)
  if (defs.length >= 4) {
    defs.forEach((d, i) => {
      if (questions.length >= maxQuestions) return;
      const others = shuffle(defs.filter((o) => o.term !== d.term && o.acronym === d.acronym)).slice(0, 3);
      if (others.length < 3) return;
      const pos = Math.floor(Math.random() * 4);
      if (i % 2 === 0) {
        const choices = others.map((o) => trunc(o.def, 140));
        const right = trunc(d.def, 140);
        if (choices.includes(right)) return;
        choices.splice(pos, 0, right);
        questions.push({ type: 'mcq', prompt: d.acronym ? `Que signifie le sigle « ${d.term} » ?` : `Quelle est la définition de « ${d.term} » ?`, choices, correct: pos, explanation: `${d.term} : ${d.def}`, page: d.page, excerpt: d.excerpt });
      } else {
        const choices = others.map((o) => o.term);
        if (choices.includes(d.term)) return;
        choices.splice(pos, 0, d.term);
        questions.push({ type: 'mcq', prompt: `Quel terme correspond à : « ${trunc(d.def, 160)} » ?`, choices, correct: pos, explanation: `${d.term} : ${d.def}`, page: d.page, excerpt: d.excerpt });
      }
    });
  }

  // Vrai / faux : définition exacte ou définition d'un autre terme
  if (defs.length >= 2) {
    shuffle(defs).slice(0, 10).forEach((d) => {
      if (questions.length >= maxQuestions) return;
      const truthy = Math.random() < 0.5;
      const other = defs.find((o) => o.term !== d.term && o.acronym === d.acronym);
      if (!truthy && !other) return;
      const shown = truthy ? d.def : other!.def;
      questions.push({
        type: 'truefalse', prompt: `« ${d.term} » : ${trunc(shown, 200)}`, choices: ['Vrai', 'Faux'], correct: truthy ? 0 : 1,
        explanation: `${d.term} : ${d.def}`, page: d.page, excerpt: d.excerpt
      });
    });
  }

  // Texte à trous sur les valeurs chiffrées
  for (const f of figs) {
    if (questions.length >= maxQuestions) break;
    const choices = numericChoices(f.value);
    const blank = f.sentence.replace(f.value, '____');
    if (!choices || blank === f.sentence) continue;
    const sh = shuffle(choices);
    questions.push({
      type: 'mcq', prompt: `Complétez : ${blank}`, choices: sh.map((c) => `${c} ${f.unit}`.trim()), correct: sh.indexOf(f.value),
      explanation: f.sentence, page: f.page, excerpt: f.sentence
    });
  }

  return { cards, questions, sheet: makeSheet(title, defs, figs) };
}

export function makeSheet(title: string, defs: Def[], figs: Fig[]): string {
  const lines = [`# Fiche de révision — ${title}`, ''];
  const acr = defs.filter((d) => d.acronym), terms = defs.filter((d) => !d.acronym);
  if (acr.length) { lines.push('## Sigles', ...acr.slice(0, 40).map((d) => `- **${d.term}** : ${d.def} *(p. ${d.page})*`), ''); }
  if (terms.length) { lines.push('## Définitions et notions clés', ...terms.slice(0, 40).map((d) => `- **${d.term}** : ${d.def} *(p. ${d.page})*`), ''); }
  if (figs.length) { lines.push('## Valeurs à retenir', ...figs.slice(0, 30).map((f) => `- ${f.sentence} *(p. ${f.page})*`), ''); }
  if (lines.length <= 2) lines.push("Aucune définition ni valeur chiffrée n'a été détectée automatiquement dans ce document.");
  lines.push('', '*Fiche générée automatiquement à partir du document : à vérifier avant usage.*');
  return lines.join('\n');
}
