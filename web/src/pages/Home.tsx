// Tableau de bord.
import { useMemo, useState } from 'react';
import { useNavigate } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db, type LibraryDocument, type Question } from '../db/db';
import { Disclaimer, Glass, Icon, IconBadge, SectionTitle, StatTile } from '../components/ui';
import { DocThumb } from '../components/docs';
import { normalize } from '../lib/utils';

const DAY = 86_400_000;

export default function Home() {
  const nav = useNavigate();
  const docs = useLiveQuery(() => db.documents.orderBy('importedAt').reverse().toArray(), []) ?? [];
  const cards = useLiveQuery(() => db.cards.toArray(), []) ?? [];
  const questions = useLiveQuery(() => db.questions.toArray(), []) ?? [];
  const sessions = useLiveQuery(() => db.sessions.toArray(), []) ?? [];
  const decks = useLiveQuery(() => db.decks.toArray(), []) ?? [];
  const categories = useLiveQuery(() => db.categories.orderBy('order').toArray(), []) ?? [];
  const name = useLiveQuery(() => db.settings.get('userName'), [])?.value as string | undefined;
  const sdis = useLiveQuery(() => db.settings.get('sdisName'), [])?.value as string | undefined;
  const logo = useLiveQuery(() => db.settings.get('logo'), [])?.value as Blob | undefined;
  const logoUrl = useMemo(() => (logo ? URL.createObjectURL(logo) : null), [logo]);
  const [q, setQ] = useState('');

  const now = Date.now();
  const due = cards.filter((c) => c.status !== 'archived' && c.due <= now);
  const favorites = docs.filter((d) => d.isFavorite);
  const recent = docs.filter((d) => d.lastOpenedAt).sort((a, b) => (b.lastOpenedAt ?? 0) - (a.lastOpenedAt ?? 0));
  const serviceCats = new Set(categories.filter((c) => normalize(c.name).includes('note')).map((c) => c.id));
  categories.forEach((c) => { if (c.parentId && serviceCats.has(c.parentId)) serviceCats.add(c.id); });
  const newNotes = docs.filter((d) => d.categoryId && serviceCats.has(d.categoryId) && d.importedAt > now - 30 * DAY && d.status !== 'replaced');
  const quiz = sessions.filter((s) => s.kind === 'quiz');
  const totalQ = quiz.reduce((a, s) => a + s.total, 0);
  const rate = totalQ ? Math.round((quiz.reduce((a, s) => a + s.correct, 0) / totalQ) * 100) : 0;
  const streak = useMemo(() => {
    const days = new Set(sessions.map((s) => new Date(s.date).toDateString()));
    let n = 0;
    const d = new Date();
    if (!days.has(d.toDateString())) d.setDate(d.getDate() - 1);
    while (days.has(d.toDateString())) { n++; d.setDate(d.getDate() - 1); }
    return n;
  }, [sessions]);
  const activeDecks = decks.filter((dk) => cards.some((c) => c.deckId === dk.id && c.status !== 'archived' && c.due <= now));
  const pool = questions.filter((x) => x.status !== 'archived').sort((a, b) => a.createdAt - b.createdAt);
  const daily = pool.length ? pool[Math.floor(now / DAY) % pool.length] : undefined;

  const hour = new Date().getHours();
  const greet = (hour >= 18 || hour < 5 ? 'Bonsoir' : 'Bonjour') + (name ? ` ${name}` : '');

  return (
    <main className="safe-top pb-tabbar mx-auto max-w-3xl px-4">
      <header className="flex items-center gap-3.5 pt-5 pb-4">
        {logoUrl ? <img src={logoUrl} alt="Logo" className="h-14 w-14 rounded-2xl bg-white object-contain p-1 shadow-lg" /> : (
          <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-gradient-to-br from-fire-soft to-fire-deep text-white shadow-[0_8px_20px_rgba(200,16,46,.35)]"><L.Flame size={28} /></div>
        )}
        <div className="min-w-0">
          <h1 className="truncate text-3xl font-bold">{greet}</h1>
          <p className="text-sm capitalize opacity-60">{sdis || new Date().toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' })}</p>
        </div>
      </header>

      <form onSubmit={(e) => { e.preventDefault(); if (q.trim().length >= 2) nav(`/library?q=${encodeURIComponent(q.trim())}`); }}
        className="glass mb-5 flex items-center gap-2.5 rounded-2xl px-4 py-3.5">
        <L.Search size={18} className="opacity-50" />
        <input value={q} onChange={(e) => setQ(e.target.value)} enterKeyHint="search" placeholder="Rechercher dans tous les documents"
          className="w-full bg-transparent text-base outline-none placeholder:opacity-50" />
      </form>

      <div className="mb-6 grid grid-cols-4 gap-2.5">
        {[
          { label: 'Importer', icon: L.FileUp, color: '#C8102E', go: '/library?action=import' },
          { label: 'Scanner', icon: L.ScanLine, color: '#1982C4', go: '/library?action=scan' },
          { label: 'Réviser', icon: L.Layers, color: '#2A9D8F', go: due.length ? '/study/cards?due=1' : '/revisions' },
          { label: 'Assistant', icon: L.MessageSquareText, color: '#0B1A33', go: '/assistant' }
        ].map(({ label, icon: Ico, color, go }) => (
          <button key={label} onClick={() => nav(go)} className="glass pressable flex flex-col items-center gap-2 rounded-3xl py-3.5">
            <span className="flex h-12 w-12 items-center justify-center rounded-full text-white" style={{ background: `linear-gradient(140deg, ${color}, ${color}cc)`, boxShadow: `0 6px 14px ${color}55` }}><Ico size={22} /></span>
            <span className="text-xs font-semibold">{label}</span>
          </button>
        ))}
      </div>

      <div className="mb-6 grid grid-cols-2 gap-2.5">
        <StatTile value={String(docs.length)} label="documents" icon={<L.LibraryBig size={20} />} color="#0B1A33" />
        <StatTile value={String(due.length)} label="cartes à réviser" icon={<L.Clock size={20} />} color="#C8102E" />
        <StatTile value={`${rate} %`} label="réussite aux QCM" icon={<L.Target size={20} />} color="#2A9D8F" />
        <StatTile value={`${streak} j`} label="série de révisions" icon={<L.Flame size={20} />} color="#E4572E" />
      </div>

      {daily && <DailyQuestion q={daily} />}
      {newNotes.length > 0 && <Carousel title="Nouvelles notes de service" icon={<L.Megaphone size={18} />} docs={newNotes} />}
      {recent.length > 0 && <Carousel title="Reprendre la lecture" icon={<L.BookOpen size={18} />} docs={recent} progress />}
      {favorites.length > 0 && <Carousel title="Favoris" icon={<L.Star size={18} />} docs={favorites} />}
      {docs.length > 0 && <Carousel title="Derniers ajouts" icon={<L.Clock size={18} />} docs={docs.slice(0, 12)} />}

      {activeDecks.length > 0 && (
        <section className="mb-6">
          <SectionTitle icon={<L.Layers size={18} />} title="Révisions en cours" action="Tout réviser" onAction={() => nav('/study/cards?due=1')} />
          <div className="space-y-2.5">
            {activeDecks.slice(0, 3).map((dk) => {
              const n = cards.filter((c) => c.deckId === dk.id && c.status !== 'archived' && c.due <= now).length;
              return (
                <Glass key={dk.id} onClick={() => nav(`/deck/${dk.id}`)} className="flex items-center gap-3 p-4">
                  <IconBadge icon={dk.icon} color={dk.color} />
                  <div className="min-w-0 flex-1"><div className="truncate font-semibold">{dk.title}</div><div className="text-xs text-fire">{n} carte(s) à réviser</div></div>
                  <L.ChevronRight size={18} className="opacity-30" />
                </Glass>
              );
            })}
          </div>
        </section>
      )}

      <section className="mb-6">
        <SectionTitle icon={<L.LayoutGrid size={18} />} title="Catégories" />
        <div className="grid grid-cols-3 gap-2.5">
          {categories.filter((c) => !c.parentId).map((c) => {
            const ids = new Set([c.id, ...categories.filter((s) => s.parentId === c.id).map((s) => s.id)]);
            const n = docs.filter((d) => d.categoryId && ids.has(d.categoryId)).length;
            return (
              <button key={c.id} onClick={() => nav(`/library?cat=${c.id}`)} className="glass pressable flex min-h-24 flex-col items-center justify-center gap-1.5 rounded-2xl p-2 text-center">
                <span style={{ color: c.color }}><Icon name={c.icon} size={22} /></span>
                <span className="line-clamp-2 text-[11px] leading-tight font-semibold">{c.name}</span>
                <span className="text-[10px] tabular-nums opacity-50">{n}</span>
              </button>
            );
          })}
        </div>
      </section>

      <Disclaimer text="SDIS Pocket est un outil personnel de consultation et de révision. Il ne remplace ni les référentiels officiels ni les outils opérationnels de votre SDIS." />
    </main>
  );
}

function Carousel({ title, icon, docs, progress }: { title: string; icon: React.ReactNode; docs: LibraryDocument[]; progress?: boolean }) {
  const nav = useNavigate();
  return (
    <section className="mb-6">
      <SectionTitle icon={icon} title={title} />
      <div className="no-scrollbar -mx-4 flex gap-3 overflow-x-auto px-4 pb-1">
        {docs.slice(0, 12).map((d) => (
          <button key={d.id} onClick={() => nav(`/doc/${d.id}${progress ? `?page=${d.lastPage}` : ''}`)} className="pressable w-[110px] shrink-0 text-left">
            <DocThumb doc={d} width={110} />
            <div className="mt-2 line-clamp-2 text-xs font-semibold">{d.title}</div>
            {progress && d.pageCount > 0 && (
              <div className="mt-1 h-1 overflow-hidden rounded-full bg-fire/15"><div className="h-full bg-fire" style={{ width: `${(d.lastPage / d.pageCount) * 100}%` }} /></div>
            )}
          </button>
        ))}
      </div>
    </section>
  );
}

function DailyQuestion({ q }: { q: Question }) {
  const [sel, setSel] = useState<number | null>(null);
  const answer = async (i: number) => {
    if (sel !== null) return;
    setSel(i);
    const ok = i === q.correct;
    await db.questions.update(q.id, { answered: q.answered + 1, correctCount: q.correctCount + (ok ? 1 : 0), lastCorrect: ok, lastAnsweredAt: Date.now() });
  };
  return (
    <Glass className="mb-6 p-4">
      <div className="mb-2 flex items-center gap-2 text-sm font-bold text-fire"><L.MessageCircleQuestion size={18} /> Question du jour</div>
      <p className="mb-3 font-semibold">{q.prompt}</p>
      <div className="space-y-2">
        {q.choices.map((c, i) => {
          const state = sel === null ? 'idle' : i === q.correct ? 'ok' : i === sel ? 'ko' : 'dim';
          return (
            <button key={i} onClick={() => answer(i)} disabled={sel !== null}
              className={`pressable flex w-full items-start gap-2.5 rounded-2xl p-3 text-left text-sm ${state === 'ok' ? 'bg-ok/15' : state === 'ko' ? 'bg-fire/12' : 'bg-black/4 dark:bg-white/6'} ${state === 'dim' ? 'opacity-50' : ''}`}>
              {state === 'ok' ? <L.CircleCheck size={18} className="shrink-0 text-ok" /> : state === 'ko' ? <L.CircleX size={18} className="shrink-0 text-fire" /> : <L.Circle size={18} className="shrink-0 opacity-40" />}
              {c}
            </button>
          );
        })}
      </div>
      {sel !== null && (
        <div className="animate-in mt-3 text-sm">
          {q.explanation && <p className="opacity-80">{q.explanation}</p>}
          {q.sourceRef && <p className="mt-1 flex items-center gap-1 text-xs opacity-55"><L.FileSearch size={13} />{q.sourceRef}</p>}
        </div>
      )}
    </Glass>
  );
}

