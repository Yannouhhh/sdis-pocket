// Composants de révision : génération, édition des paquets, cartes, questions, configuration de quiz.
import { useState } from 'react';
import { useNavigate } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { citation, db, uid, type Card, type Deck, type Question } from '../db/db';
import { generate, type GenOutput } from '../lib/generator';
import { newCardFields } from '../lib/srs';
import { toast } from '../lib/toast';
import { ColorIconPicker, Field, IconBadge, Sheet } from './ui';

// ---------- Génération depuis un document ----------

export function GenerateSheet({ docId, onClose }: { docId?: string; onClose: () => void }) {
  const nav = useNavigate();
  const docs = useLiveQuery(() => db.documents.filter((d) => d.indexState === 'indexed').sortBy('title'), []) ?? [];
  const decks = useLiveQuery(() => db.decks.orderBy('createdAt').reverse().toArray(), []) ?? [];
  const [selected, setSelected] = useState(docId ?? '');
  const [target, setTarget] = useState('');
  const [opts, setOpts] = useState({ cards: true, questions: true, sheet: true });
  const [out, setOut] = useState<GenOutput | null>(null);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');

  const analyse = async () => {
    setBusy(true); setMsg(''); setOut(null);
    const doc = await db.documents.get(selected);
    const text = await db.texts.get(selected);
    if (!doc || !text?.pages.some((p) => p.trim())) {
      setMsg("Ce document ne contient pas encore de texte exploitable (indexation en cours ou texte non reconnu).");
      setBusy(false);
      return;
    }
    await new Promise((r) => setTimeout(r, 30));
    const result = generate(doc.title, text.pages);
    setOut(result);
    if (!result.cards.length && !result.questions.length) {
      setMsg("Aucune définition, sigle ou valeur chiffrée détecté. Créez vos cartes manuellement dans un paquet.");
    }
    setBusy(false);
  };

  const save = async () => {
    const doc = await db.documents.get(selected);
    if (!doc || !out) return;
    let deckId = target;
    if (!deckId) {
      deckId = uid();
      const cat = doc.categoryId ? await db.categories.get(doc.categoryId) : undefined;
      await db.decks.add({
        id: deckId, title: doc.title, color: cat?.color ?? '#C8102E', icon: cat?.icon ?? 'Layers', createdAt: Date.now(),
        sourceDocId: doc.id, sheet: '', summary: `Généré le ${new Date().toLocaleDateString('fr-FR')} à partir de « ${doc.title} ».`
      });
    }
    const now = Date.now();
    if (opts.cards) {
      await db.cards.bulkAdd(out.cards.map((c) => ({
        id: uid(), deckId, front: c.front, back: c.back, sourceRef: citation(doc, c.page), sourceExcerpt: c.excerpt,
        sourceDocId: doc.id, sourcePage: c.page, status: 'generated' as const, origin: 'extraction' as const, createdAt: now, ...newCardFields()
      })));
    }
    if (opts.questions) {
      await db.questions.bulkAdd(out.questions.map((q) => ({
        id: uid(), deckId, type: q.type, prompt: q.prompt, choices: q.choices, correct: q.correct, explanation: q.explanation,
        sourceRef: citation(doc, q.page), sourceExcerpt: q.excerpt, sourceDocId: doc.id, sourcePage: q.page,
        status: 'generated' as const, origin: 'extraction' as const, createdAt: now, answered: 0, correctCount: 0
      })));
    }
    if (opts.sheet) await db.decks.update(deckId, { sheet: out.sheet });
    toast('Révisions créées — à vérifier');
    onClose();
    nav(`/deck/${deckId}`);
  };

  return (
    <Sheet open onClose={onClose} title="Générer des révisions" onConfirm={save} confirmLabel="Créer" confirmDisabled={!out || (!out.cards.length && !out.questions.length)} full>
      <Field label="Document">
        <select className="field" value={selected} onChange={(e) => { setSelected(e.target.value); setOut(null); }}>
          <option value="">Choisir un document indexé…</option>
          {docs.map((d) => <option key={d.id} value={d.id}>{d.title}</option>)}
        </select>
      </Field>
      <div className="mb-4 rounded-2xl bg-black/4 p-3 text-sm dark:bg-white/5">
        <div className="mb-1 flex items-center gap-2 font-semibold"><L.ScanSearch size={16} className="text-fire" /> Extraction sans IA</div>
        <p className="opacity-70">Repère les définitions « Terme : définition », les sigles et les valeurs chiffrées. Le texte du document est repris tel quel, avec la page source. Tout est marqué « À vérifier ».</p>
      </div>
      <Field label="Contenu à créer">
        {([['cards', 'Flashcards'], ['questions', 'QCM, vrai/faux et textes à trous'], ['sheet', 'Fiche de révision']] as const).map(([k, label]) => (
          <label key={k} className="flex items-center gap-3 py-1.5">
            <input type="checkbox" className="h-5 w-5 accent-fire" checked={opts[k]} onChange={(e) => setOpts({ ...opts, [k]: e.target.checked })} />{label}
          </label>
        ))}
      </Field>
      <Field label="Ajouter à">
        <select className="field" value={target} onChange={(e) => setTarget(e.target.value)}>
          <option value="">Nouveau paquet</option>
          {decks.map((d) => <option key={d.id} value={d.id}>{d.title}</option>)}
        </select>
      </Field>
      <button disabled={!selected || busy} onClick={analyse}
        className="pressable mb-4 flex w-full items-center justify-center gap-2 rounded-2xl bg-gradient-to-br from-night-soft to-night py-3.5 font-semibold text-white disabled:opacity-40">
        {busy ? <L.LoaderCircle className="animate-spin" size={18} /> : <L.WandSparkles size={18} />} Analyser le document
      </button>
      {msg && <p className="mb-3 text-sm opacity-70">{msg}</p>}
      {out && (out.cards.length > 0 || out.questions.length > 0) && (
        <div className="rounded-2xl bg-black/4 p-3 dark:bg-white/5">
          <div className="mb-2 text-sm font-semibold">Aperçu : {out.cards.length} flashcard(s), {out.questions.length} question(s)</div>
          {out.cards.slice(0, 3).map((c, i) => (
            <div key={i} className="border-t border-black/5 py-2 text-sm dark:border-white/5">
              <div className="font-semibold">{c.front}</div>
              <div className="line-clamp-2 opacity-70">{c.back}</div>
              <div className="text-xs opacity-45">p. {c.page}</div>
            </div>
          ))}
        </div>
      )}
    </Sheet>
  );
}

// ---------- Paquet ----------

export function DeckSheet({ deck, onClose }: { deck?: Deck; onClose: () => void }) {
  const [title, setTitle] = useState(deck?.title ?? '');
  const [summary, setSummary] = useState(deck?.summary ?? '');
  const [color, setColor] = useState(deck?.color ?? '#C8102E');
  const [icon, setIcon] = useState(deck?.icon ?? 'Layers');
  const save = async () => {
    if (deck) await db.decks.update(deck.id, { title: title.trim(), summary, color, icon });
    else await db.decks.add({ id: uid(), title: title.trim(), summary, color, icon, createdAt: Date.now(), sheet: '' });
    toast(deck ? 'Paquet modifié' : 'Paquet créé');
    onClose();
  };
  return (
    <Sheet open onClose={onClose} title={deck ? 'Modifier le paquet' : 'Nouveau paquet'} onConfirm={save} confirmDisabled={!title.trim()}>
      <div className="mb-4 flex items-center gap-3">
        <IconBadge icon={icon} color={color} size={48} />
        <input autoFocus className="field text-lg font-semibold" placeholder="Thème (ex. ARI, SUAP…)" value={title} onChange={(e) => setTitle(e.target.value)} />
      </div>
      <Field label="Description"><textarea className="field" rows={2} value={summary} onChange={(e) => setSummary(e.target.value)} /></Field>
      <ColorIconPicker color={color} icon={icon} onColor={setColor} onIcon={setIcon} />
    </Sheet>
  );
}

// ---------- Flashcard ----------

export function CardSheet({ deckId, card, defaultRef, onClose }: { deckId: string; card?: Card; defaultRef?: string; onClose: () => void }) {
  const [front, setFront] = useState(card?.front ?? '');
  const [back, setBack] = useState(card?.back ?? '');
  const [ref, setRef] = useState(card?.sourceRef ?? defaultRef ?? '');
  const save = async () => {
    if (card) {
      const changed = card.front !== front || card.back !== back;
      await db.cards.update(card.id, { front, back, sourceRef: ref, status: changed ? 'modified' : 'validated' });
    } else {
      await db.cards.add({ id: uid(), deckId, front, back, sourceRef: ref, sourceExcerpt: '', status: 'validated', origin: 'manual', createdAt: Date.now(), ...newCardFields() });
    }
    toast('Flashcard enregistrée');
    onClose();
  };
  return (
    <Sheet open onClose={onClose} title={card ? 'Flashcard' : 'Nouvelle flashcard'} onConfirm={save} confirmLabel={card?.status === 'generated' ? 'Valider' : 'Enregistrer'} confirmDisabled={!front.trim() || !back.trim()}>
      <Field label="Recto (question)"><textarea autoFocus className="field" rows={3} value={front} onChange={(e) => setFront(e.target.value)} /></Field>
      <Field label="Verso (réponse)"><textarea className="field" rows={4} value={back} onChange={(e) => setBack(e.target.value)} /></Field>
      <Field label="Référence du document source"><input className="field" placeholder="Ex. GDO SAP — p. 12" value={ref} onChange={(e) => setRef(e.target.value)} /></Field>
      {card?.sourceExcerpt && <p className="rounded-2xl bg-black/4 p-3 text-xs italic opacity-70 dark:bg-white/5">Extrait d'origine : « {card.sourceExcerpt} »</p>}
    </Sheet>
  );
}

// ---------- Question ----------

export function QuestionSheet({ deckId, question, defaultRef, onClose }: { deckId: string; question?: Question; defaultRef?: string; onClose: () => void }) {
  const [type, setType] = useState<'mcq' | 'truefalse'>(question?.type ?? 'mcq');
  const [prompt, setPrompt] = useState(question?.prompt ?? '');
  const [choices, setChoices] = useState<string[]>(() => {
    const c = question?.type === 'mcq' ? [...question.choices] : [];
    while (c.length < 4) c.push('');
    return c.slice(0, 6);
  });
  const [correct, setCorrect] = useState(question?.correct ?? 0);
  const [explanation, setExplanation] = useState(question?.explanation ?? '');
  const [ref, setRef] = useState(question?.sourceRef ?? defaultRef ?? '');

  const filled = choices.filter((c) => c.trim());
  const valid = prompt.trim() && (type === 'truefalse' || (filled.length >= 2 && choices[correct]?.trim()));

  const save = async () => {
    let finalChoices = ['Vrai', 'Faux'];
    let finalCorrect = Math.min(correct, 1);
    if (type === 'mcq') {
      const right = choices[correct].trim();
      finalChoices = choices.map((c) => c.trim()).filter(Boolean);
      finalCorrect = finalChoices.indexOf(right);
    }
    if (question) {
      const changed = question.prompt !== prompt || question.choices.join('|') !== finalChoices.join('|') || question.correct !== finalCorrect;
      await db.questions.update(question.id, { type, prompt, choices: finalChoices, correct: finalCorrect, explanation, sourceRef: ref, status: changed ? 'modified' : 'validated' });
    } else {
      await db.questions.add({ id: uid(), deckId, type, prompt, choices: finalChoices, correct: finalCorrect, explanation, sourceRef: ref, sourceExcerpt: '', status: 'validated', origin: 'manual', createdAt: Date.now(), answered: 0, correctCount: 0 });
    }
    toast('Question enregistrée');
    onClose();
  };

  return (
    <Sheet open onClose={onClose} title={question ? 'Question' : 'Nouvelle question'} onConfirm={save} confirmLabel={question?.status === 'generated' ? 'Valider' : 'Enregistrer'} confirmDisabled={!valid} full>
      <div className="mb-4 grid grid-cols-2 gap-1 rounded-2xl bg-black/5 p-1 dark:bg-white/8">
        {(['mcq', 'truefalse'] as const).map((t) => (
          <button key={t} onClick={() => { setType(t); setCorrect(0); }} className={`rounded-xl py-2 text-sm font-semibold ${type === t ? 'bg-white shadow dark:bg-white/15' : 'opacity-60'}`}>
            {t === 'mcq' ? 'QCM' : 'Vrai / Faux'}
          </button>
        ))}
      </div>
      <Field label={type === 'mcq' ? 'Énoncé' : 'Affirmation'}><textarea autoFocus className="field" rows={3} value={prompt} onChange={(e) => setPrompt(e.target.value)} /></Field>
      {type === 'truefalse' ? (
        <Field label="Bonne réponse">
          <div className="grid grid-cols-2 gap-2">
            {['Vrai', 'Faux'].map((l, i) => (
              <button key={l} onClick={() => setCorrect(i)} className={`rounded-2xl py-3 font-semibold ${correct === i ? 'bg-ok text-white' : 'bg-black/5 dark:bg-white/8'}`}>{l}</button>
            ))}
          </div>
        </Field>
      ) : (
        <Field label="Propositions" hint="Touchez le cercle pour désigner la bonne réponse. Les propositions vides sont ignorées.">
          {choices.map((c, i) => (
            <div key={i} className="mb-2 flex items-center gap-2">
              <button aria-label="Bonne réponse" onClick={() => setCorrect(i)} className={correct === i ? 'text-ok' : 'opacity-40'}>
                {correct === i ? <L.CircleCheck size={24} /> : <L.Circle size={24} />}
              </button>
              <input className="field" placeholder={`Proposition ${i + 1}`} value={c} onChange={(e) => setChoices(choices.map((x, k) => (k === i ? e.target.value : x)))} />
            </div>
          ))}
          {choices.length < 6 && <button onClick={() => setChoices([...choices, ''])} className="text-sm font-semibold text-fire">+ Ajouter une proposition</button>}
        </Field>
      )}
      <Field label="Explication (correction)"><textarea className="field" rows={3} value={explanation} onChange={(e) => setExplanation(e.target.value)} /></Field>
      <Field label="Référence du document source"><input className="field" value={ref} onChange={(e) => setRef(e.target.value)} /></Field>
    </Sheet>
  );
}

// ---------- Configuration d'un quiz / examen blanc ----------

export function QuizSetupSheet({ title, mode, deckId, available, tfAvailable, onClose }: {
  title: string; mode: 'deck' | 'exam' | 'errors'; deckId?: string; available: number; tfAvailable: number; onClose: () => void;
}) {
  const nav = useNavigate();
  const [tf, setTf] = useState(false);
  const pool = tf ? tfAvailable : available;
  const [count, setCount] = useState(Math.min(mode === 'exam' ? 20 : 10, Math.max(1, available)));
  const [timed, setTimed] = useState(mode === 'exam');
  const [minutes, setMinutes] = useState(20);
  const start = () => {
    const p = new URLSearchParams({ mode, count: String(Math.min(count, pool)), title });
    if (deckId) p.set('deck', deckId);
    if (timed) p.set('minutes', String(minutes));
    if (tf) p.set('tf', '1');
    onClose();
    nav(`/study/quiz?${p}`);
  };
  return (
    <Sheet open onClose={onClose} title={title} onConfirm={start} confirmLabel="Commencer" confirmDisabled={pool === 0}>
      <div className="mb-4 text-sm opacity-70">{pool} question(s) disponible(s)</div>
      <Field label={`Nombre de questions : ${Math.min(count, pool)}`}>
        <input type="range" min={1} max={Math.max(1, pool)} value={Math.min(count, pool)} onChange={(e) => setCount(+e.target.value)} className="w-full accent-fire" />
      </Field>
      <label className="mb-3 flex items-center gap-3"><input type="checkbox" className="h-5 w-5 accent-fire" checked={tf} onChange={(e) => setTf(e.target.checked)} /> Uniquement vrai / faux</label>
      <label className="mb-3 flex items-center gap-3"><input type="checkbox" className="h-5 w-5 accent-fire" checked={timed} onChange={(e) => setTimed(e.target.checked)} /><L.Timer size={18} className="text-fire" /> Quiz chronométré</label>
      {timed && (
        <Field label={`Durée : ${minutes} min`} hint="À la fin du temps, les questions sans réponse sont comptées comme fausses.">
          <input type="range" min={1} max={120} value={minutes} onChange={(e) => setMinutes(+e.target.value)} className="w-full accent-fire" />
        </Field>
      )}
    </Sheet>
  );
}
