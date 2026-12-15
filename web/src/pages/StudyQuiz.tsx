// QCM, vrai/faux, examen blanc chronométré et révision des erreurs, avec correction sourcée.
import { useEffect, useRef, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import * as L from 'lucide-react';
import { db, uid, type Question } from '../db/db';
import { haptic } from '../lib/utils';
import { ask, Btn, IconButton, PageHeader } from '../components/ui';
import { Summary } from './StudyCards';

interface Answer { q: Question; selected: number | null; ok: boolean }

const shuffle = <T,>(a: T[]) => [...a].sort(() => Math.random() - 0.5);

export default function StudyQuiz() {
  const nav = useNavigate();
  const [params] = useSearchParams();
  const mode = params.get('mode') ?? 'deck';
  const title = params.get('title') ?? 'QCM';
  const deckId = params.get('deck') ?? undefined;
  const [qs, setQs] = useState<{ q: Question; order: number[] }[] | null>(null);
  const [i, setI] = useState(0);
  const [sel, setSel] = useState<number | null>(null);
  const [answers, setAnswers] = useState<Answer[]>([]);
  const [done, setDone] = useState(false);
  const [left, setLeft] = useState<number | null>(params.get('minutes') ? Number(params.get('minutes')) * 60 : null);
  const started = useRef(Date.now());
  const saved = useRef(false);

  useEffect(() => {
    (async () => {
      let list = deckId ? await db.questions.where('deckId').equals(deckId).toArray() : await db.questions.toArray();
      list = list.filter((q) => q.status !== 'archived');
      if (mode === 'errors') list = list.filter((q) => q.lastCorrect === false);
      if (params.get('tf')) list = list.filter((q) => q.type === 'truefalse');
      const count = Number(params.get('count')) || 10;
      setQs(shuffle(list).slice(0, count).map((q) => ({ q, order: q.type === 'truefalse' ? q.choices.map((_, k) => k) : shuffle(q.choices.map((_, k) => k)) })));
    })();
  }, [deckId, mode, params]);

  // Chronomètre
  useEffect(() => {
    if (left === null || done || !qs) return;
    if (left <= 0) { void timeUp(); return; }
    const t = setTimeout(() => setLeft((l) => (l === null ? null : l - 1)), 1000);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [left, done, qs]);

  const finish = async (all: Answer[]) => {
    setDone(true);
    if (saved.current || !all.length) return;
    saved.current = true;
    await db.sessions.add({ id: uid(), date: Date.now(), kind: 'quiz', total: qs?.length ?? all.length, correct: all.filter((a) => a.ok).length, duration: Math.round((Date.now() - started.current) / 1000), deckId, title });
  };

  const timeUp = async () => {
    if (!qs) return;
    const answered = new Set(answers.map((a) => a.q.id));
    const missing: Answer[] = [];
    for (const { q } of qs) {
      if (answered.has(q.id)) continue;
      await db.questions.update(q.id, { answered: q.answered + 1, lastCorrect: false, lastAnsweredAt: Date.now() });
      missing.push({ q, selected: null, ok: false });
    }
    const all = [...answers, ...missing];
    setAnswers(all);
    haptic([30, 60, 30]);
    await finish(all);
  };

  if (!qs) return null;
  const cur = qs[i];

  const choose = async (orig: number) => {
    if (sel !== null || !cur) return;
    setSel(orig);
    const ok = orig === cur.q.correct;
    haptic(ok ? 15 : [20, 40, 20]);
    await db.questions.update(cur.q.id, { answered: cur.q.answered + 1, correctCount: cur.q.correctCount + (ok ? 1 : 0), lastCorrect: ok, lastAnsweredAt: Date.now() });
    setAnswers((a) => [...a, { q: cur.q, selected: orig, ok }]);
  };

  const next = async () => {
    if (i + 1 < qs.length) { setI(i + 1); setSel(null); window.scrollTo(0, 0); }
    else await finish(answers);
  };

  const quit = async () => {
    if (done || !answers.length) { nav(-1); return; }
    if (await ask('Abandonner le quiz ?', { message: 'Vos réponses déjà données sont conservées dans les statistiques des questions.', confirm: 'Quitter', danger: true })) nav(-1);
  };

  const ok = answers.filter((a) => a.ok).length;
  const timer = left !== null ? `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}` : null;

  return (
    <div className="min-h-[100dvh]">
      <PageHeader large={false} title={title} left={<IconButton label="Fermer" onClick={quit}><L.X /></IconButton>}
        right={timer && !done ? <span className={`flex items-center gap-1 pr-2 text-sm font-bold tabular-nums ${left! < 30 ? 'text-fire' : ''}`}><L.Timer size={16} />{timer}</span> : undefined} />
      {qs.length === 0 ? (
        <Summary title="Aucune question" total={0} ok={0} text="Ajoutez des questions à vos paquets ou générez-les depuis un document." onClose={() => nav(-1)} />
      ) : done ? (
        <Summary title={title} total={qs.length} ok={ok} text="Les questions ratées sont disponibles dans « Mes erreurs »." onClose={() => nav(-1)}>
          <div className="mt-8 w-full space-y-2 text-left">
            <h3 className="px-1 text-xs font-semibold uppercase tracking-wide opacity-55">Correction détaillée</h3>
            {answers.map((a) => (
              <div key={a.q.id} className="glass rounded-2xl p-3.5 text-sm">
                <div className="flex gap-2">{a.ok ? <L.CircleCheck size={18} className="shrink-0 text-ok" /> : <L.CircleX size={18} className="shrink-0 text-fire" />}<span className="font-semibold">{a.q.prompt}</span></div>
                {!a.ok && <div className="mt-1 text-xs opacity-75">Bonne réponse : {a.q.choices[a.q.correct]}</div>}
                {a.q.explanation && <div className="mt-1 text-xs opacity-60">{a.q.explanation}</div>}
                {a.q.sourceRef && <div className="mt-1 text-[11px] opacity-45">{a.q.sourceRef}</div>}
              </div>
            ))}
          </div>
        </Summary>
      ) : (
        <main className="mx-auto max-w-xl px-4 pt-4 pb-32">
          <div className="mb-2 h-1.5 overflow-hidden rounded-full bg-fire/15"><div className="h-full bg-fire transition-all" style={{ width: `${((i + (sel !== null ? 1 : 0)) / qs.length) * 100}%` }} /></div>
          <div className="mb-3 flex items-center text-xs font-bold opacity-60">
            <span className="flex-1">Question {i + 1} / {qs.length}</span>
            {cur.q.type === 'truefalse' && <span className="text-fire opacity-100">VRAI / FAUX</span>}
            {cur.q.status === 'generated' && <span className="ml-2 text-warn">À vérifier</span>}
          </div>
          <h2 key={cur.q.id} className="animate-in mb-5 text-xl leading-snug font-bold">{cur.q.prompt}</h2>
          <div className="space-y-2.5">
            {cur.order.map((orig) => {
              const state = sel === null ? 'idle' : orig === cur.q.correct ? 'ok' : orig === sel ? 'ko' : 'dim';
              return (
                <button key={orig} disabled={sel !== null} onClick={() => choose(orig)}
                  className={`pressable flex w-full items-start gap-3 rounded-2xl border p-4 text-left font-medium transition-colors ${
                    state === 'ok' ? 'border-ok bg-ok/12' : state === 'ko' ? 'border-fire bg-fire/10' : 'border-black/8 bg-white dark:border-white/10 dark:bg-[#101C33]'} ${state === 'dim' ? 'opacity-50' : ''}`}>
                  {state === 'ok' ? <L.CircleCheck size={22} className="shrink-0 text-ok" /> : state === 'ko' ? <L.CircleX size={22} className="shrink-0 text-fire" /> : <L.Circle size={22} className="shrink-0 opacity-35" />}
                  <span>{cur.q.choices[orig]}</span>
                </button>
              );
            })}
          </div>
          {sel !== null && (
            <div className={`animate-in mt-4 rounded-3xl p-4 text-sm ${sel === cur.q.correct ? 'bg-ok/12' : 'bg-fire/10'}`}>
              <div className={`mb-1 flex items-center gap-1.5 font-bold ${sel === cur.q.correct ? 'text-ok' : 'text-fire'}`}>
                {sel === cur.q.correct ? <><L.BadgeCheck size={18} /> Bonne réponse</> : <><L.BadgeX size={18} /> Réponse incorrecte</>}
              </div>
              {cur.q.explanation && <p className="opacity-85">{cur.q.explanation}</p>}
              {cur.q.sourceRef && (
                <button onClick={() => cur.q.sourceDocId && nav(`/doc/${cur.q.sourceDocId}?page=${cur.q.sourcePage ?? 1}`)} className="mt-2 flex items-center gap-1 text-left text-xs font-semibold opacity-70">
                  <L.FileSearch size={14} /> Source : {cur.q.sourceRef}
                </button>
              )}
              {cur.q.sourceExcerpt && <p className="mt-1 line-clamp-5 text-xs italic opacity-60">« {cur.q.sourceExcerpt} »</p>}
            </div>
          )}
          {sel !== null && (
            <div className="fixed inset-x-0 bottom-0 z-30 mx-auto max-w-xl px-4" style={{ paddingBottom: 'calc(env(safe-area-inset-bottom) + 12px)' }}>
              <Btn full onClick={next}>{i + 1 < qs.length ? 'Question suivante' : 'Voir le résultat'} <L.ArrowRight size={18} /></Btn>
            </div>
          )}
        </main>
      )}
    </div>
  );
}
