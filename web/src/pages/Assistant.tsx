// Assistant documentaire : retrouve les passages de VOS documents qui répondent à la question
// et les cite (document, version, page, extrait exact). Il ne rédige rien et n'invente rien.
import { useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { citation, db } from '../db/db';
import { extractiveSummary, searchPassages, type Passage } from '../lib/search';
import { actionSheet, Disclaimer, Glass, IconButton, PageHeader, Sheet } from '../components/ui';

interface Exchange { id: number; question: string; passages: Passage[]; summary?: { sentence: string; page: number }[]; docId?: string; docTitle?: string }

const EXAMPLES = ["Missions du chef d'agrès", 'Contrôles avant engagement sous ARI', 'Périmètre de sécurité'];

export default function Assistant() {
  const nav = useNavigate();
  const docs = useLiveQuery(() => db.documents.toArray(), []) ?? [];
  const [input, setInput] = useState('');
  const [busy, setBusy] = useState(false);
  const [items, setItems] = useState<Exchange[]>([]);
  const [pick, setPick] = useState(false);
  const bottom = useRef<HTMLDivElement>(null);
  const indexed = docs.filter((d) => d.indexState === 'indexed' && d.status !== 'archived');

  useEffect(() => { bottom.current?.scrollIntoView({ behavior: 'smooth' }); }, [items.length]);

  const ask = async (q = input) => {
    const question = q.trim();
    if (question.length < 3 || busy) return;
    setBusy(true); setInput('');
    const texts = await db.texts.bulkGet(indexed.map((d) => d.id));
    const snaps = indexed.map((d, i) => ({ id: d.id, title: citation(d), pages: texts[i]?.pages ?? [] }));
    await new Promise((r) => setTimeout(r, 20));
    const passages = searchPassages(question, snaps, 6);
    setItems((x) => [...x, { id: Date.now(), question, passages }]);
    setBusy(false);
  };

  const summarize = async (docId: string) => {
    setPick(false);
    const d = docs.find((x) => x.id === docId);
    const t = await db.texts.get(docId);
    if (!d || !t) return;
    setItems((x) => [...x, { id: Date.now(), question: `Points clés de « ${d.title} »`, passages: [], summary: extractiveSummary(t.pages, 8), docId, docTitle: citation(d) }]);
  };

  return (
    <div className="flex min-h-[100dvh] flex-col">
      <PageHeader title="Assistant" right={<IconButton label="Menu" onClick={async () => {
        const i = await actionSheet([{ label: 'Points clés d’un document', icon: <L.ListTree size={18} /> }, { label: 'Effacer la conversation', danger: true, icon: <L.Trash2 size={18} /> }]);
        if (i === 0) setPick(true);
        if (i === 1) setItems([]);
      }}><L.Ellipsis size={20} /></IconButton>} />

      <main className="mx-auto w-full max-w-3xl flex-1 px-4 pt-3" style={{ paddingBottom: 'calc(env(safe-area-inset-bottom) + 170px)' }}>
        <Glass className="mb-4 flex items-center gap-3 p-3.5">
          <L.FileSearch size={22} className="shrink-0 text-fire" />
          <div className="text-xs"><div className="text-sm font-semibold">Recherche documentaire, 100 % sur l'appareil</div>
            <span className="opacity-60">Réponses = extraits exacts de vos {indexed.length} document(s) indexé(s), avec la référence et la page. Aucune IA, aucune invention.</span></div>
        </Glass>

        {items.length === 0 && (
          <div className="animate-in">
            <h2 className="mb-2 text-xl font-bold">Posez une question sur vos documents</h2>
            <p className="mb-4 text-sm opacity-60">Si l'information n'est pas dans vos documents, l'assistant vous le dit.</p>
            <div className="mb-5 flex flex-wrap gap-2">
              {EXAMPLES.map((e) => <button key={e} onClick={() => ask(e)} className="pressable rounded-full bg-fire/10 px-3 py-2 text-sm text-fire">{e}</button>)}
            </div>
            <Disclaimer />
          </div>
        )}

        {items.map((x) => (
          <div key={x.id} className="animate-in mb-6">
            <div className="mb-3 flex justify-end"><div className="max-w-[85%] rounded-3xl rounded-br-md bg-gradient-to-br from-fire-soft to-fire-deep px-4 py-2.5 text-sm font-medium text-white">{x.question}</div></div>
            {x.summary ? (
              <Glass className="p-4">
                <div className="mb-2 text-xs font-bold text-fire">Phrases clés extraites telles quelles — {x.docTitle}</div>
                {x.summary.length === 0 ? <p className="text-sm opacity-70">Texte insuffisant pour extraire des points clés.</p> : (
                  <ul className="space-y-2 text-sm">
                    {x.summary.map((s, i) => (
                      <li key={i} className="flex gap-2"><span className="mt-1.5 h-1.5 w-1.5 shrink-0 rounded-full bg-fire" />
                        <span>{s.sentence} <button onClick={() => nav(`/doc/${x.docId}?page=${s.page}`)} className="text-xs font-bold text-fire">p. {s.page}</button></span></li>
                    ))}
                  </ul>
                )}
              </Glass>
            ) : x.passages.length === 0 ? (
              <Glass className="p-4">
                <div className="flex items-center gap-2 font-semibold"><L.FolderSearch size={18} className="text-fire" /> Information introuvable dans vos documents</div>
                <p className="mt-1 text-sm opacity-65">Aucun passage ne correspond. Je ne peux pas répondre sans source : reformulez la question ou importez le document concerné.</p>
              </Glass>
            ) : (
              <>
                <div className="mb-2 px-1 text-xs font-bold opacity-55">Extraits les plus pertinents</div>
                <div className="space-y-2.5">
                  {x.passages.map((p, i) => (
                    <Glass key={i} className="p-4">
                      <div className="mb-1.5 flex gap-2 text-xs"><span className="font-black text-fire">[{i + 1}]</span><span className="font-semibold">{p.docTitle} — p. {p.page}</span></div>
                      <p className="line-clamp-[10] text-sm whitespace-pre-line opacity-85">{p.text}</p>
                      <button onClick={() => nav(`/doc/${p.docId}?page=${p.page}&q=${encodeURIComponent(x.question.split(' ').sort((a, b) => b.length - a.length)[0] ?? '')}`)}
                        className="mt-2 flex items-center gap-1 text-xs font-bold text-fire"><L.SquareArrowOutUpRight size={14} /> Ouvrir à la page {p.page}</button>
                    </Glass>
                  ))}
                </div>
              </>
            )}
            <div className="mt-3"><Disclaimer /></div>
          </div>
        ))}
        <div ref={bottom} />
      </main>

      <form onSubmit={(e) => { e.preventDefault(); void ask(); }} className="fixed inset-x-0 z-30 mx-auto flex max-w-3xl gap-2 px-3" style={{ bottom: 'calc(env(safe-area-inset-bottom) + 92px)' }}>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="Votre question…" enterKeyHint="send"
          className="glass glass-strong flex-1 rounded-3xl px-4 py-3.5 text-base outline-none placeholder:opacity-50" />
        <button type="submit" aria-label="Envoyer" disabled={busy || input.trim().length < 3}
          className="pressable flex h-[52px] w-[52px] shrink-0 items-center justify-center rounded-full bg-gradient-to-br from-fire-soft to-fire-deep text-white shadow-lg disabled:opacity-40">
          {busy ? <L.LoaderCircle className="animate-spin" /> : <L.ArrowUp />}
        </button>
      </form>

      <Sheet open={pick} onClose={() => setPick(false)} title="Choisir un document">
        {indexed.length === 0 && <p className="text-sm opacity-60">Aucun document indexé.</p>}
        {indexed.map((d) => <button key={d.id} onClick={() => summarize(d.id)} className="block w-full border-b border-black/5 py-3 text-left dark:border-white/5">{d.title}</button>)}
      </Sheet>
    </div>
  );
}
