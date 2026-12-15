// Détail d'un paquet : séances, fiche de révision, cartes, questions, validation humaine.
import { useState } from 'react';
import { useNavigate, useParams } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { citation, CONTENT_STATUS_LABEL, db, type Card, type ContentStatus, type Question } from '../db/db';
import { renderMarkdown } from '../lib/markdown';
import { toast } from '../lib/toast';
import { actionSheet, ask, Btn, Empty, Glass, IconBadge, IconButton, PageHeader, ProgressRing, Sheet } from '../components/ui';
import { CardSheet, DeckSheet, QuestionSheet, QuizSetupSheet } from '../components/study';

export default function DeckView() {
  const { id = '' } = useParams();
  const nav = useNavigate();
  const deck = useLiveQuery(() => db.decks.get(id), [id]);
  const cards = useLiveQuery(() => db.cards.where('deckId').equals(id).sortBy('createdAt'), [id]) ?? [];
  const questions = useLiveQuery(() => db.questions.where('deckId').equals(id).sortBy('createdAt'), [id]) ?? [];
  const source = useLiveQuery(() => (deck?.sourceDocId ? db.documents.get(deck.sourceDocId) : undefined), [deck?.sourceDocId]);
  const [tab, setTab] = useState<'cards' | 'questions'>('cards');
  const [showArchived, setShowArchived] = useState(false);
  const [editDeck, setEditDeck] = useState(false);
  const [card, setCard] = useState<{ card?: Card } | null>(null);
  const [question, setQuestion] = useState<{ q?: Question } | null>(null);
  const [setup, setSetup] = useState(false);
  const [sheet, setSheet] = useState(false);
  const [editSheet, setEditSheet] = useState(false);
  const [sheetText, setSheetText] = useState('');

  if (deck === undefined) return null;
  if (!deck) return <Empty icon={<L.Layers size={48} />} title="Paquet introuvable" text=""><Btn onClick={() => nav('/revisions')}>Retour</Btn></Empty>;

  const now = Date.now();
  const active = cards.filter((c) => c.status !== 'archived');
  const activeQ = questions.filter((q) => q.status !== 'archived');
  const due = active.filter((c) => c.due <= now);
  const pending = cards.filter((c) => c.status === 'generated').length + questions.filter((q) => q.status === 'generated').length;
  const mastery = active.length ? active.filter((c) => c.interval >= 21).length / active.length : 0;
  const defaultRef = source ? citation(source) : '';

  const menu = async () => {
    const i = await actionSheet([
      { label: 'Modifier le paquet', icon: <L.Pencil size={18} /> },
      { label: 'Nouvelle flashcard', icon: <L.SquarePlus size={18} /> },
      { label: 'Nouvelle question', icon: <L.ListPlus size={18} /> },
      { label: deck.sheet ? 'Modifier la fiche de révision' : 'Créer une fiche de révision', icon: <L.FileText size={18} /> },
      { label: 'Réinitialiser la progression', icon: <L.RotateCcw size={18} /> },
      { label: 'Supprimer le paquet', danger: true, icon: <L.Trash2 size={18} /> }
    ], deck.title);
    if (i === 0) setEditDeck(true);
    if (i === 1) setCard({});
    if (i === 2) setQuestion({});
    if (i === 3) { setSheetText(deck.sheet); setEditSheet(true); }
    if (i === 4 && await ask('Réinitialiser la progression ?', { message: 'Toutes les cartes redeviennent « à réviser ».', confirm: 'Réinitialiser', danger: true })) {
      await db.cards.where('deckId').equals(id).modify({ ease: 2.5, interval: 0, repetitions: 0, due: Date.now() });
    }
    if (i === 5 && await ask('Supprimer ce paquet ?', { message: 'Ses flashcards et questions seront supprimées.', confirm: 'Supprimer', danger: true })) {
      await db.cards.where('deckId').equals(id).delete();
      await db.questions.where('deckId').equals(id).delete();
      await db.decks.delete(id);
      nav('/revisions');
    }
  };

  const itemMenu = async (kind: 'card' | 'q', item: Card | Question) => {
    const archived = item.status === 'archived';
    const i = await actionSheet([
      { label: 'Modifier', icon: <L.Pencil size={18} /> },
      { label: 'Marquer comme vérifié', icon: <L.BadgeCheck size={18} /> },
      { label: archived ? 'Désarchiver' : 'Archiver', icon: <L.Archive size={18} /> },
      ...(item.sourceDocId ? [{ label: 'Voir la source', icon: <L.FileSearch size={18} /> }] : []),
      { label: 'Supprimer', danger: true, icon: <L.Trash2 size={18} /> }
    ]);
    if (i === null) return;
    const table = kind === 'card' ? db.cards : db.questions;
    const actions = ['edit', 'validate', 'archive', ...(item.sourceDocId ? ['source'] : []), 'delete'];
    const a = actions[i];
    if (a === 'edit') { if (kind === 'card') setCard({ card: item as Card }); else setQuestion({ q: item as Question }); }
    if (a === 'validate') await table.update(item.id, { status: 'validated' as ContentStatus });
    if (a === 'archive') await table.update(item.id, { status: (archived ? 'validated' : 'archived') as ContentStatus });
    if (a === 'source') nav(`/doc/${item.sourceDocId}?page=${item.sourcePage ?? 1}`);
    if (a === 'delete') await table.delete(item.id);
  };

  const validateAll = async () => {
    await db.cards.where('deckId').equals(id).filter((c) => c.status === 'generated').modify({ status: 'validated' });
    await db.questions.where('deckId').equals(id).filter((q) => q.status === 'generated').modify({ status: 'validated' });
    toast('Contenus marqués comme vérifiés');
  };

  const badge = (s: ContentStatus) => s !== 'validated' && (
    <span className={`shrink-0 rounded-full px-2 py-0.5 text-[10px] font-bold ${s === 'generated' ? 'bg-warn/20 text-warn' : 'bg-black/8 opacity-70 dark:bg-white/10'}`}>{CONTENT_STATUS_LABEL[s]}</span>
  );

  return (
    <>
      <PageHeader large={false} title={deck.title} left={<IconButton label="Retour" onClick={() => nav('/revisions')}><L.ChevronLeft /></IconButton>}
        right={<IconButton label="Menu" onClick={menu}><L.Ellipsis size={20} /></IconButton>} />
      <main className="pb-tabbar mx-auto max-w-3xl px-4 pt-4">
        <Glass className="mb-4 p-4">
          <div className="flex items-center gap-3.5">
            <IconBadge icon={deck.icon} color={deck.color} size={54} />
            <div className="min-w-0 flex-1">
              <div className="text-lg font-bold">{deck.title}</div>
              {deck.summary && <div className="line-clamp-3 text-xs opacity-60">{deck.summary}</div>}
            </div>
            <ProgressRing value={mastery} size={50} stroke={6} color={deck.color}><span className="text-[11px] font-bold">{Math.round(mastery * 100)}%</span></ProgressRing>
          </div>
          <div className="mt-4 grid grid-cols-2 gap-2">
            <Btn disabled={!active.length} onClick={() => nav(`/study/cards?deck=${id}${due.length ? '' : '&all=1'}`)}>
              <L.GalleryVerticalEnd size={18} /> {due.length ? `Réviser (${due.length})` : 'Flashcards'}
            </Btn>
            <Btn variant="night" disabled={!activeQ.length} onClick={() => setSetup(true)}><L.ListChecks size={18} /> QCM</Btn>
          </div>
        </Glass>

        {pending > 0 && (
          <div className="mb-4 flex gap-3 rounded-3xl bg-warn/12 p-4 text-sm">
            <L.TriangleAlert size={20} className="shrink-0 text-warn" />
            <div>
              <div className="font-semibold">{pending} élément(s) généré(s) à vérifier</div>
              <div className="text-xs opacity-70">Comparez chaque élément avec le document source avant de le valider.</div>
              <button onClick={validateAll} className="mt-1.5 text-xs font-bold text-fire">Tout marquer comme vérifié</button>
            </div>
          </div>
        )}

        {deck.sheet && (
          <Glass onClick={() => setSheet(true)} className="mb-3 flex items-center gap-3 p-4"><L.FileText size={20} className="text-fire" /><span className="flex-1 font-semibold">Fiche de révision</span><L.ChevronRight size={18} className="opacity-30" /></Glass>
        )}
        {source && (
          <Glass onClick={() => nav(`/doc/${source.id}`)} className="mb-4 flex items-center gap-3 p-4"><L.FileSearch size={20} className="text-fire" /><span className="flex-1 truncate text-sm">Source : {citation(source)}</span><L.ChevronRight size={18} className="opacity-30" /></Glass>
        )}

        <div className="mb-3 grid grid-cols-2 gap-1 rounded-2xl bg-black/5 p-1 dark:bg-white/8">
          {(['cards', 'questions'] as const).map((t) => (
            <button key={t} onClick={() => setTab(t)} className={`rounded-xl py-2 text-sm font-semibold ${tab === t ? 'bg-white shadow dark:bg-white/15' : 'opacity-60'}`}>
              {t === 'cards' ? `Flashcards (${active.length})` : `QCM (${activeQ.length})`}
            </button>
          ))}
        </div>

        <div className="glass divide-y divide-black/5 rounded-3xl px-4 dark:divide-white/5">
          {tab === 'cards' ? cards.filter((c) => showArchived || c.status !== 'archived').map((c) => (
            <button key={c.id} onClick={() => itemMenu('card', c)} className="block w-full py-3 text-left">
              <div className="flex items-start gap-2"><span className="line-clamp-2 flex-1 text-sm font-semibold">{c.front}</span>{badge(c.status)}</div>
              <div className="mt-0.5 line-clamp-2 text-xs opacity-65">{c.back}</div>
              <div className="mt-1 flex text-[10px] opacity-50"><span className="flex-1 truncate">{c.sourceRef}</span><span className={c.due <= now ? 'font-bold text-fire opacity-100' : ''}>{c.due <= now ? 'À réviser' : `Le ${new Date(c.due).toLocaleDateString('fr-FR')}`}</span></div>
            </button>
          )) : questions.filter((q) => showArchived || q.status !== 'archived').map((q) => (
            <button key={q.id} onClick={() => itemMenu('q', q)} className="block w-full py-3 text-left">
              <div className="flex items-start gap-2"><span className="line-clamp-3 flex-1 text-sm font-semibold">{q.prompt}</span>{q.type === 'truefalse' && <span className="text-[10px] font-bold text-fire">V/F</span>}{badge(q.status)}</div>
              <div className="mt-0.5 flex items-center gap-1 text-xs text-ok"><L.Check size={13} />{q.choices[q.correct]}</div>
              {q.answered > 0 && <div className="mt-0.5 text-[10px] opacity-50">Réussite : {Math.round((q.correctCount / q.answered) * 100)} % sur {q.answered} réponse(s)</div>}
            </button>
          ))}
          <button onClick={() => (tab === 'cards' ? setCard({}) : setQuestion({}))} className="flex w-full items-center gap-2 py-3.5 text-sm font-semibold text-fire">
            <L.CirclePlus size={18} /> {tab === 'cards' ? 'Ajouter une flashcard' : 'Ajouter une question'}
          </button>
        </div>
        <label className="mt-3 flex items-center gap-2 px-1 text-xs opacity-60"><input type="checkbox" className="accent-fire" checked={showArchived} onChange={(e) => setShowArchived(e.target.checked)} /> Afficher les éléments archivés</label>
      </main>

      {editDeck && <DeckSheet deck={deck} onClose={() => setEditDeck(false)} />}
      {card && <CardSheet deckId={id} card={card.card} defaultRef={defaultRef} onClose={() => setCard(null)} />}
      {question && <QuestionSheet deckId={id} question={question.q} defaultRef={defaultRef} onClose={() => setQuestion(null)} />}
      {setup && <QuizSetupSheet title={deck.title} mode="deck" deckId={id} available={activeQ.length} tfAvailable={activeQ.filter((q) => q.type === 'truefalse').length} onClose={() => setSetup(false)} />}
      <Sheet open={sheet} onClose={() => setSheet(false)} title="Fiche de révision" full onConfirm={() => window.print()} confirmLabel="Imprimer">
        <article className="md print-area" dangerouslySetInnerHTML={{ __html: renderMarkdown(deck.sheet) }} />
      </Sheet>
      <Sheet open={editSheet} onClose={() => setEditSheet(false)} title="Fiche de révision" full onConfirm={async () => { await db.decks.update(id, { sheet: sheetText }); setEditSheet(false); toast('Fiche enregistrée'); }}>
        <textarea className="field min-h-[60vh] font-mono text-sm" value={sheetText} onChange={(e) => setSheetText(e.target.value)} placeholder={'# Titre\n- point clé\n**gras**, ==surligné=='} />
      </Sheet>
    </>
  );
}
