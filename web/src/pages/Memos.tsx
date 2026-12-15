// Fiches personnelles : consultation (rendu Markdown, image, source, impression) et édition.
import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { citation, db, uid } from '../db/db';
import { renderMarkdown } from '../lib/markdown';
import { toast } from '../lib/toast';
import { actionSheet, ask, Btn, Empty, Field, IconButton, PageHeader, PALETTE } from '../components/ui';

export function MemoView() {
  const { id = '' } = useParams();
  const nav = useNavigate();
  const memo = useLiveQuery(() => db.memos.get(id), [id]);
  const source = useLiveQuery(() => (memo?.sourceDocId ? db.documents.get(memo.sourceDocId) : undefined), [memo?.sourceDocId]);
  const img = useMemo(() => (memo?.image ? URL.createObjectURL(memo.image) : null), [memo?.image]);
  if (memo === undefined) return null;
  if (!memo) return <Empty icon={<L.NotebookPen size={48} />} title="Fiche introuvable" text=""><Btn onClick={() => nav('/revisions?tab=memos')}>Retour</Btn></Empty>;

  const menu = async () => {
    const i = await actionSheet([
      { label: memo.pinned ? 'Désépingler' : 'Épingler', icon: <L.Pin size={18} /> },
      { label: 'Imprimer / PDF', icon: <L.Printer size={18} /> },
      { label: 'Partager le texte', icon: <L.Share size={18} /> },
      { label: 'Supprimer', danger: true, icon: <L.Trash2 size={18} /> }
    ], memo.title);
    if (i === 0) await db.memos.update(id, { pinned: !memo.pinned });
    if (i === 1) window.print();
    if (i === 2) { try { await navigator.share({ title: memo.title, text: `${memo.title}\n\n${memo.body}` }); } catch { /* annulé */ } }
    if (i === 3 && await ask('Supprimer cette fiche ?', { confirm: 'Supprimer', danger: true })) { await db.memos.delete(id); nav('/revisions?tab=memos'); }
  };

  return (
    <>
      <PageHeader large={false} title={memo.title} left={<IconButton label="Retour" onClick={() => nav('/revisions?tab=memos')}><L.ChevronLeft /></IconButton>}
        right={<>
          <IconButton label="Modifier" onClick={() => nav(`/memo/${id}/edit`)}><L.Pencil size={19} /></IconButton>
          <IconButton label="Menu" onClick={menu}><L.Ellipsis size={20} /></IconButton>
        </>} />
      <main className="mx-auto max-w-3xl px-4 pt-4 pb-16">
        <article className="print-area glass rounded-3xl p-5" style={{ borderTop: `4px solid ${memo.color}` }}>
          <h1 className="text-2xl font-bold" style={{ color: memo.color }}>{memo.title}</h1>
          <p className="mb-3 text-xs opacity-50">Modifiée le {new Date(memo.updatedAt).toLocaleString('fr-FR')}</p>
          {img && <img src={img} alt="" className="mb-3 w-full rounded-2xl" />}
          <div className="md" dangerouslySetInnerHTML={{ __html: renderMarkdown(memo.body) }} />
          {source && <p className="mt-4 text-xs opacity-60">Source : {citation(source, memo.sourcePage || undefined)}</p>}
        </article>
        {source && (
          <Btn variant="secondary" full className="mt-4" onClick={() => nav(`/doc/${source.id}?page=${memo.sourcePage || 1}`)}>
            <L.FileSearch size={18} /> Ouvrir le document source
          </Btn>
        )}
      </main>
    </>
  );
}

export function MemoEdit() {
  const { id } = useParams();
  const [params] = useSearchParams();
  const nav = useNavigate();
  const docs = useLiveQuery(() => db.documents.orderBy('title').toArray(), []) ?? [];
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [color, setColor] = useState('#C8102E');
  const [docId, setDocId] = useState(params.get('doc') ?? '');
  const [page, setPage] = useState(Number(params.get('page')) || 0);
  const [image, setImage] = useState<Blob | undefined>();
  const [preview, setPreview] = useState(false);
  const area = useRef<HTMLTextAreaElement>(null);
  const imgUrl = useMemo(() => (image ? URL.createObjectURL(image) : null), [image]);

  useEffect(() => {
    (async () => {
      if (id) {
        const m = await db.memos.get(id);
        if (m) { setTitle(m.title); setBody(m.body); setColor(m.color); setDocId(m.sourceDocId ?? ''); setPage(m.sourcePage ?? 0); setImage(m.image); }
      } else if (params.get('doc')) {
        const d = await db.documents.get(params.get('doc')!);
        if (d) setTitle(`Fiche — ${d.title}`);
      }
    })();
  }, [id, params]);

  const insert = (snippet: string, newline = false) => {
    const el = area.current;
    const start = el?.selectionStart ?? body.length;
    const end = el?.selectionEnd ?? body.length;
    const selected = body.slice(start, end);
    const prefix = newline && start > 0 && body[start - 1] !== '\n' ? '\n' : '';
    const text = prefix + snippet.replace('texte', selected || 'texte');
    setBody(body.slice(0, start) + text + body.slice(end));
    setPreview(false);
    setTimeout(() => { el?.focus(); }, 0);
  };

  const pickImage = () => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/*';
    input.onchange = async () => {
      const f = input.files?.[0];
      if (!f) return;
      const bmp = await createImageBitmap(f);
      const scale = Math.min(1, 1600 / Math.max(bmp.width, bmp.height));
      const c = document.createElement('canvas');
      c.width = bmp.width * scale; c.height = bmp.height * scale;
      c.getContext('2d')!.drawImage(bmp, 0, 0, c.width, c.height);
      c.toBlob((b) => b && setImage(b), 'image/jpeg', 0.82);
    };
    input.click();
  };

  const save = async () => {
    const now = Date.now();
    const data = { title: title.trim(), body, color, sourceDocId: docId || undefined, sourcePage: docId ? page : undefined, image, updatedAt: now };
    let memoId = id;
    if (id) await db.memos.update(id, data);
    else { memoId = uid(); await db.memos.add({ id: memoId, pinned: false, createdAt: now, ...data }); }
    toast('Fiche enregistrée');
    nav(`/memo/${memoId}`, { replace: true });
  };

  return (
    <>
      <PageHeader large={false} title={id ? 'Modifier la fiche' : 'Nouvelle fiche'} left={<IconButton label="Annuler" onClick={() => nav(-1)}><L.X /></IconButton>}
        right={<button disabled={!title.trim()} onClick={save} className="px-2 font-bold text-fire disabled:opacity-30">Enregistrer</button>} />
      <main className="mx-auto max-w-3xl px-4 pt-4 pb-16">
        <input className="field mb-3 text-lg font-bold" placeholder="Titre de la fiche" value={title} onChange={(e) => setTitle(e.target.value)} />
        <div className="no-scrollbar mb-2 flex gap-2 overflow-x-auto">
          {[
            ['Titre', L.Heading, () => insert('## texte', true)], ['Gras', L.Bold, () => insert('**texte**')],
            ['Surligné', L.Highlighter, () => insert('==texte==')], ['Liste', L.List, () => insert('- texte', true)],
            ['Tableau', L.Table, () => insert('| Colonne 1 | Colonne 2 |\n|---|---|\n| Valeur | Valeur |\n', true)]
          ].map(([label, Ico, fn]) => {
            const I = Ico as typeof L.Bold;
            return <button key={label as string} onClick={fn as () => void} className="pressable flex shrink-0 items-center gap-1.5 rounded-full bg-fire/10 px-3 py-1.5 text-xs font-semibold text-fire"><I size={14} />{label as string}</button>;
          })}
          <button onClick={() => setPreview(!preview)} className="pressable flex shrink-0 items-center gap-1.5 rounded-full bg-night/10 px-3 py-1.5 text-xs font-semibold dark:bg-white/10">
            {preview ? <L.Pencil size={14} /> : <L.Eye size={14} />}{preview ? 'Éditer' : 'Aperçu'}
          </button>
        </div>
        {preview
          ? <div className="md glass min-h-64 rounded-2xl p-4" dangerouslySetInnerHTML={{ __html: renderMarkdown(body) }} />
          : <textarea ref={area} className="field min-h-72 font-mono text-[15px]" value={body} onChange={(e) => setBody(e.target.value)}
              placeholder={'## Points clés\n- …\n\n**À retenir** : ==important==\n\n| Élément | Valeur |\n|---|---|\n| … | … |'} />}

        <div className="mt-5">
          <Field label="Image (schéma, photo)">
            {imgUrl && <img src={imgUrl} alt="" className="mb-2 max-h-48 rounded-2xl" />}
            <div className="flex gap-2">
              <Btn variant="secondary" onClick={pickImage}><L.ImagePlus size={18} /> {image ? 'Remplacer' : 'Ajouter'}</Btn>
              {image && <Btn variant="ghost" onClick={() => setImage(undefined)}>Retirer</Btn>}
            </div>
          </Field>
          <Field label="Document source">
            <select className="field" value={docId} onChange={(e) => setDocId(e.target.value)}>
              <option value="">Aucun</option>
              {docs.map((d) => <option key={d.id} value={d.id}>{d.title}</option>)}
            </select>
          </Field>
          {docId && <Field label="Page"><input type="number" min={0} className="field" value={page || ''} onChange={(e) => setPage(Number(e.target.value))} /></Field>}
          <Field label="Couleur">
            <div className="flex flex-wrap gap-3">
              {PALETTE.map((c) => <button key={c} aria-label={c} onClick={() => setColor(c)} className="h-8 w-8 rounded-full" style={{ background: c, outline: color === c ? `3px solid ${c}` : 'none', outlineOffset: 3 }} />)}
            </div>
          </Field>
        </div>
      </main>
    </>
  );
}
