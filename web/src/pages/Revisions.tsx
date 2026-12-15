// Onglet Révisions : paquets par thème, examen blanc, erreurs, fiches personnelles.
import { useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db } from '../db/db';
import { renderMarkdown } from '../lib/markdown';
import { actionSheet, Btn, Glass, IconBadge, IconButton, PageHeader, ProgressRing, SectionTitle } from '../components/ui';
import { DeckSheet, GenerateSheet, QuizSetupSheet } from '../components/study';

export default function Revisions() {
  const nav = useNavigate();
  const [params, setParams] = useSearchParams();
  const tab = params.get('tab') === 'memos' ? 'memos' : 'decks';
  const decks = useLiveQuery(() => db.decks.orderBy('createdAt').reverse().toArray(), []) ?? [];
  const cards = useLiveQuery(() => db.cards.toArray(), []) ?? [];
  const questions = useLiveQuery(() => db.questions.toArray(), []) ?? [];
  const [deckSheet, setDeckSheet] = useState(false);
  const [gen, setGen] = useState(false);
  const [setup, setSetup] = useState<null | 'exam' | 'errors'>(null);

  const now = Date.now();
  const activeCards = cards.filter((c) => c.status !== 'archived');
  const due = activeCards.filter((c) => c.due <= now);
  const activeQ = questions.filter((q) => q.status !== 'archived');
  const wrong = activeQ.filter((q) => q.lastCorrect === false);

  const plus = async () => {
    if (tab === 'memos') { nav('/memo/new'); return; }
    const i = await actionSheet([
      { label: 'Nouveau paquet', icon: <L.SquarePlus size={18} /> },
      { label: 'Générer depuis un document', icon: <L.WandSparkles size={18} /> }
    ]);
    if (i === 0) setDeckSheet(true);
    if (i === 1) setGen(true);
  };

  return (
    <>
      <PageHeader title="Révisions" right={<IconButton label="Ajouter" onClick={plus} className="bg-fire text-white hover:bg-fire"><L.Plus size={22} /></IconButton>} />
      <main className="pb-tabbar mx-auto max-w-3xl px-4 pt-3">
        <div className="mb-4 grid grid-cols-2 gap-1 rounded-2xl bg-black/5 p-1 dark:bg-white/8">
          {(['decks', 'memos'] as const).map((t) => (
            <button key={t} onClick={() => setParams(t === 'memos' ? { tab: 'memos' } : {}, { replace: true })}
              className={`rounded-xl py-2 text-sm font-semibold ${tab === t ? 'bg-white shadow dark:bg-white/15' : 'opacity-60'}`}>
              {t === 'decks' ? 'Paquets' : 'Mes fiches'}
            </button>
          ))}
        </div>

        {tab === 'decks' ? (
          <>
            <Glass className="mb-4 p-4" tint="#C8102E">
              <div className="flex items-center gap-4">
                <ProgressRing value={activeCards.length ? 1 - due.length / activeCards.length : 0} size={62}><L.Brain size={24} className="text-fire" /></ProgressRing>
                <div>
                  <div className="text-lg font-bold">{due.length ? `${due.length} carte(s) à réviser` : 'Tout est à jour'}</div>
                  <div className="text-xs opacity-60">Répétition espacée : chaque carte revient au bon moment pour être mémorisée.</div>
                </div>
              </div>
              {due.length > 0 && <Btn full className="mt-4" onClick={() => nav('/study/cards?due=1')}><L.Play size={18} /> Réviser maintenant</Btn>}
            </Glass>

            <div className="mb-6 grid grid-cols-2 gap-2.5">
              <Glass onClick={() => activeQ.length && setSetup('exam')} className={`p-4 ${activeQ.length ? '' : 'opacity-50'}`}>
                <IconBadge icon="ListChecks" color="#0B1A33" size={38} />
                <div className="mt-2 font-bold">Examen blanc</div>
                <div className="text-xs opacity-60">{activeQ.length} question(s), chronométré</div>
              </Glass>
              <Glass onClick={() => wrong.length && setSetup('errors')} className={`p-4 ${wrong.length ? '' : 'opacity-50'}`}>
                <IconBadge icon="TriangleAlert" color="#C8102E" size={38} />
                <div className="mt-2 font-bold">Mes erreurs</div>
                <div className="text-xs opacity-60">{wrong.length} question(s) à revoir</div>
              </Glass>
            </div>

            <SectionTitle icon={<L.Layers size={18} />} title="Paquets par thème" />
            {decks.length === 0 && (
              <Glass className="p-5 text-sm">
                <p className="mb-3 opacity-70">Créez un paquet manuellement ou générez des flashcards et QCM à partir d'un de vos documents.</p>
                <Btn full onClick={() => setGen(true)}><L.WandSparkles size={18} /> Générer depuis un document</Btn>
              </Glass>
            )}
            <div className="space-y-2.5">
              {decks.map((d) => {
                const dc = activeCards.filter((c) => c.deckId === d.id);
                const dq = activeQ.filter((q) => q.deckId === d.id);
                const dd = dc.filter((c) => c.due <= now).length;
                const pending = cards.filter((c) => c.deckId === d.id && c.status === 'generated').length + questions.filter((q) => q.deckId === d.id && q.status === 'generated').length;
                const mastery = dc.length ? dc.filter((c) => c.interval >= 21).length / dc.length : 0;
                return (
                  <Glass key={d.id} onClick={() => nav(`/deck/${d.id}`)} className="flex items-center gap-3.5 p-4">
                    <IconBadge icon={d.icon} color={d.color} size={48} />
                    <div className="min-w-0 flex-1">
                      <div className="line-clamp-2 font-semibold">{d.title}</div>
                      <div className="mt-1 flex flex-wrap gap-3 text-xs opacity-70">
                        <span className="flex items-center gap-1"><L.GalleryVerticalEnd size={13} />{dc.length}</span>
                        <span className="flex items-center gap-1"><L.ListChecks size={13} />{dq.length}</span>
                        {dd > 0 && <span className="flex items-center gap-1 text-fire"><L.Clock size={13} />{dd}</span>}
                        {pending > 0 && <span className="flex items-center gap-1 text-warn"><L.CircleAlert size={13} />{pending} à vérifier</span>}
                      </div>
                      <div className="mt-2 h-1.5 overflow-hidden rounded-full" style={{ background: `${d.color}22` }}><div className="h-full rounded-full" style={{ width: `${mastery * 100}%`, background: d.color }} /></div>
                    </div>
                    <L.ChevronRight size={18} className="opacity-30" />
                  </Glass>
                );
              })}
            </div>
          </>
        ) : <MemoList />}
      </main>
      {deckSheet && <DeckSheet onClose={() => setDeckSheet(false)} />}
      {gen && <GenerateSheet onClose={() => setGen(false)} />}
      {setup && <QuizSetupSheet title={setup === 'exam' ? 'Examen blanc' : 'Mes erreurs'} mode={setup}
        available={setup === 'exam' ? activeQ.length : wrong.length}
        tfAvailable={(setup === 'exam' ? activeQ : wrong).filter((q) => q.type === 'truefalse').length} onClose={() => setSetup(null)} />}
    </>
  );
}

function MemoList() {
  const nav = useNavigate();
  const memos = useLiveQuery(() => db.memos.toArray(), []) ?? [];
  const [q, setQ] = useState('');
  const list = useMemo(() => memos
    .filter((m) => !q || (m.title + ' ' + m.body).toLowerCase().includes(q.toLowerCase()))
    .sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.updatedAt - a.updatedAt), [memos, q]);
  return (
    <>
      <div className="glass mb-4 flex items-center gap-2.5 rounded-2xl px-4 py-3">
        <L.Search size={18} className="opacity-50" />
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Rechercher dans mes fiches" className="w-full bg-transparent outline-none placeholder:opacity-50" />
      </div>
      {memos.length === 0 && (
        <Glass className="p-5 text-sm">
          <p className="mb-3 opacity-70">Créez vos fiches mémo : titres, listes, tableaux, surlignage, image, lien vers le document source, impression.</p>
          <Btn full onClick={() => nav('/memo/new')}><L.NotebookPen size={18} /> Créer une fiche</Btn>
        </Glass>
      )}
      <div className="grid grid-cols-2 gap-2.5">
        {list.map((m) => (
          <button key={m.id} onClick={() => nav(`/memo/${m.id}`)} className="glass pressable relative min-h-40 overflow-hidden rounded-3xl p-4 text-left">
            <span className="absolute inset-y-4 left-0 w-1 rounded-full" style={{ background: m.color }} />
            <div className="flex items-start gap-1">
              <div className="line-clamp-2 flex-1 font-bold">{m.title}</div>
              {m.pinned && <L.Pin size={14} className="shrink-0 text-fire" />}
            </div>
            <div className="mt-2 line-clamp-4 text-xs opacity-60" dangerouslySetInnerHTML={{ __html: renderMarkdown(m.body).replace(/<[^>]+>/g, ' ') }} />
            <div className="mt-2 text-[10px] opacity-40">{new Date(m.updatedAt).toLocaleDateString('fr-FR')}</div>
          </button>
        ))}
      </div>
    </>
  );
}
