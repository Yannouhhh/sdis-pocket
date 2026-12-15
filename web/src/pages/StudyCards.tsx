// Séance de flashcards recto/verso avec répétition espacée.
import { useEffect, useRef, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import * as L from 'lucide-react';
import { db, uid, type Card } from '../db/db';
import { applyGrade, GRADES, previewLabel, type Grade } from '../lib/srs';
import { haptic } from '../lib/utils';
import { Btn, IconButton, PageHeader, ProgressRing } from '../components/ui';

export default function StudyCards() {
  const nav = useNavigate();
  const [params] = useSearchParams();
  const deckId = params.get('deck') ?? undefined;
  const [queue, setQueue] = useState<Card[] | null>(null);
  const [title, setTitle] = useState('Révision du jour');
  const [index, setIndex] = useState(0);
  const [flipped, setFlipped] = useState(false);
  const [stats, setStats] = useState({ reviewed: 0, ok: 0 });
  const requeued = useRef(new Map<string, number>());
  const started = useRef(Date.now());
  const saved = useRef(false);
  const touch = useRef<number | null>(null);
  const [dx, setDx] = useState(0);

  useEffect(() => {
    (async () => {
      const now = Date.now();
      let cards = deckId ? await db.cards.where('deckId').equals(deckId).toArray() : await db.cards.toArray();
      cards = cards.filter((c) => c.status !== 'archived');
      if (!params.get('all')) cards = cards.filter((c) => c.due <= now);
      if (deckId) setTitle((await db.decks.get(deckId))?.title ?? 'Flashcards');
      setQueue(cards.sort(() => Math.random() - 0.5));
    })();
  }, [deckId, params]);

  const finished = queue !== null && index >= queue.length;

  useEffect(() => {
    if (!finished || saved.current || !stats.reviewed) return;
    saved.current = true;
    void db.sessions.add({ id: uid(), date: Date.now(), kind: 'flashcards', total: stats.reviewed, correct: stats.ok, duration: Math.round((Date.now() - started.current) / 1000), deckId, title });
  }, [finished, stats, deckId, title]);

  if (!queue) return null;
  const card = queue[index];

  const grade = async (g: Grade) => {
    if (!card) return;
    const patch = applyGrade(card, g);
    await db.cards.update(card.id, patch);
    haptic(g === 0 ? [20, 40, 20] : 12);
    setStats((s) => ({ reviewed: s.reviewed + 1, ok: s.ok + (g > 0 ? 1 : 0) }));
    if (g === 0) {
      const n = requeued.current.get(card.id) ?? 0;
      if (n < 2) { requeued.current.set(card.id, n + 1); setQueue((q) => [...q!, { ...card, ...patch }]); }
    }
    setFlipped(false);
    setIndex((i) => i + 1);
  };

  const quit = async () => {
    if (!saved.current && stats.reviewed) {
      saved.current = true;
      await db.sessions.add({ id: uid(), date: Date.now(), kind: 'flashcards', total: stats.reviewed, correct: stats.ok, duration: Math.round((Date.now() - started.current) / 1000), deckId, title });
    }
    nav(-1);
  };

  return (
    <div className="flex min-h-[100dvh] flex-col">
      <PageHeader large={false} title={title} left={<IconButton label="Fermer" onClick={quit}><L.X /></IconButton>} />
      {queue.length === 0 ? (
        <Summary title="Rien à réviser" total={0} ok={0} text="Toutes les cartes sont à jour. Revenez plus tard !" onClose={() => nav(-1)} />
      ) : finished ? (
        <Summary title="Séance terminée" total={stats.reviewed} ok={stats.ok} text="Les cartes sont reprogrammées selon vos réponses." onClose={() => nav(-1)} />
      ) : (
        <main className="mx-auto flex w-full max-w-xl flex-1 flex-col px-4 pt-4" style={{ paddingBottom: 'calc(env(safe-area-inset-bottom) + 16px)' }}>
          <div className="mb-1 h-1.5 overflow-hidden rounded-full bg-fire/15"><div className="h-full bg-fire transition-all" style={{ width: `${(index / queue.length) * 100}%` }} /></div>
          <p className="mb-4 text-center text-xs opacity-60">{queue.length - index} carte(s) restante(s)</p>

          <div className="flip flex-1" style={{ minHeight: 360 }}
            onTouchStart={(e) => { if (flipped) touch.current = e.touches[0].clientX; }}
            onTouchMove={(e) => { if (touch.current !== null) setDx(e.touches[0].clientX - touch.current); }}
            onTouchEnd={() => { if (touch.current !== null) { if (dx > 110) void grade(2); else if (dx < -110) void grade(0); } touch.current = null; setDx(0); }}>
            <div key={card.id + index} className="animate-in h-full" style={{ minHeight: 360, translate: `${dx}px 0`, rotate: `${dx / 25}deg` }}>
              <div onClick={() => { setFlipped((f) => !f); haptic(8); }} className={`flip-inner h-full cursor-pointer ${flipped ? 'flipped' : ''}`} style={{ minHeight: 360 }}>
                <Face label="Question" color="#0B1A33" text={card.front} status={card.status} footer="Touchez la carte pour la retourner" />
                <Face back label="Réponse" color="#C8102E" text={card.back} status={card.status} footer={card.sourceRef || undefined} />
              </div>
            </div>
          </div>

          <div className="mt-5">
            {flipped ? (
              <div className="animate-in grid grid-cols-4 gap-2">
                {GRADES.map(({ g, label, color }) => (
                  <button key={g} onClick={() => grade(g)} className="pressable flex flex-col items-center rounded-2xl py-3 text-white shadow-lg" style={{ background: `linear-gradient(140deg, ${color}, ${color}cc)` }}>
                    <span className="text-xs font-bold">{label}</span>
                    <span className="text-[10px] opacity-85">{previewLabel(card, g)}</span>
                  </button>
                ))}
              </div>
            ) : <Btn full variant="night" onClick={() => setFlipped(true)}><L.RefreshCw size={18} /> Afficher la réponse</Btn>}
            {flipped && <p className="mt-2 text-center text-[11px] opacity-50">Astuce : glissez la carte à droite (« Bien ») ou à gauche (« À revoir »).</p>}
          </div>
        </main>
      )}
    </div>
  );
}

function Face({ label, color, text, footer, status, back }: { label: string; color: string; text: string; footer?: string; status: string; back?: boolean }) {
  return (
    <div className={`flip-face ${back ? 'flip-back' : ''} flex flex-col rounded-[30px] border bg-white p-6 shadow-xl dark:bg-[#101C33]`} style={{ borderColor: `${color}40`, boxShadow: `0 18px 40px ${color}26` }}>
      <div className="flex items-center">
        <span className="flex-1 text-xs font-black tracking-widest" style={{ color }}>{label.toUpperCase()}</span>
        {status === 'generated' && <span className="text-[10px] font-bold text-warn">À vérifier</span>}
      </div>
      <div className="flex flex-1 items-center overflow-y-auto py-4"><p className="text-xl leading-snug font-semibold whitespace-pre-wrap">{text}</p></div>
      {footer && <p className="flex items-center gap-1 text-xs opacity-55"><L.FileSearch size={13} className="shrink-0" />{footer}</p>}
    </div>
  );
}

export function Summary({ title, total, ok, text, onClose, children }: { title: string; total: number; ok: number; text: string; onClose: () => void; children?: React.ReactNode }) {
  const ratio = total ? ok / total : 0;
  const color = ratio >= 0.7 ? '#2A9D8F' : '#C8102E';
  const verdict = !total ? '' : ratio >= 0.9 ? 'Excellent !' : ratio >= 0.7 ? 'Très bien' : ratio >= 0.5 ? 'Peut mieux faire' : 'À retravailler';
  return (
    <main className="animate-in mx-auto flex w-full max-w-xl flex-col items-center px-6 pt-10 pb-16 text-center">
      <ProgressRing value={ratio} size={170} stroke={14} color={color}>
        <div><div className="text-4xl font-bold tabular-nums">{Math.round(ratio * 100)} %</div><div className="text-sm opacity-60">{ok} / {total}</div></div>
      </ProgressRing>
      <h2 className="mt-6 text-2xl font-bold">{title}</h2>
      {verdict && <p className="mt-1 font-semibold" style={{ color }}>{verdict}</p>}
      <p className="mt-2 text-sm opacity-60">{text}</p>
      <Btn className="mt-6 w-full" onClick={onClose}>Terminer</Btn>
      {children}
    </main>
  );
}
