// Lecteur de documents : PDF (PDF.js) avec recherche, surlignage, soulignement et notes ;
// images, textes, Word (.docx), vidéos, liens. Fonctionne hors connexion.
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db, uid, type Annotation, type LibraryDocument } from '../db/db';
import { closePdf, openPdf, pdfjs, type PDFDocumentProxy } from '../lib/pdf';
import { normalize, snippet } from '../lib/utils';
import { toast } from '../lib/toast';
import { actionSheet, ask, Btn, Empty, IconButton, PageHeader, promptText, Sheet } from '../components/ui';
import { confirmDelete, DocumentInfoSheet, shareDoc } from '../components/docs';
import { GenerateSheet } from '../components/study';

const COLORS = [
  { name: 'Jaune', c: '#FFD60A' }, { name: 'Vert', c: '#4ADE80' }, { name: 'Bleu', c: '#60A5FA' },
  { name: 'Rose', c: '#F472B6' }, { name: 'Rouge', c: '#EF4444' }
];

export default function DocumentView() {
  const { id = '' } = useParams();
  const [params] = useSearchParams();
  const nav = useNavigate();
  const doc = useLiveQuery(() => db.documents.get(id), [id]);
  const [info, setInfo] = useState(false);
  const [gen, setGen] = useState(false);

  useEffect(() => {
    (async () => {
      const d = await db.documents.get(id);
      if (d) await db.documents.update(id, { openCount: d.openCount + 1, lastOpenedAt: Date.now() });
    })();
  }, [id]);

  if (doc === undefined) return null;
  if (!doc) return <Empty icon={<L.FileX size={48} />} title="Document introuvable" text="Il a peut-être été supprimé."><Btn onClick={() => nav('/library')}>Retour à la bibliothèque</Btn></Empty>;

  const menu = async (extra: { label: string; icon: React.ReactNode; run: () => void }[] = []) => {
    const items = [
      { label: doc.isFavorite ? 'Retirer des favoris' : 'Ajouter aux favoris', icon: <L.Star size={18} />, run: async () => { await db.documents.update(doc.id, { isFavorite: !doc.isFavorite }); toast(doc.isFavorite ? 'Retiré des favoris' : 'Ajouté aux favoris'); } },
      ...extra,
      { label: 'Infos, statut et versions', icon: <L.Info size={18} />, run: () => setInfo(true) },
      { label: 'Générer des révisions', icon: <L.WandSparkles size={18} />, run: () => setGen(true) },
      { label: 'Partager / télécharger', icon: <L.Share size={18} />, run: () => shareDoc(doc) },
      { label: 'Supprimer', icon: <L.Trash2 size={18} />, danger: true, run: async () => { if (await confirmDelete(doc)) nav('/library'); } }
    ];
    const i = await actionSheet(items, doc.title);
    if (i !== null) await items[i].run();
  };

  return (
    <>
      {doc.kind === 'pdf'
        ? <PdfReader doc={doc} initialPage={Number(params.get('page')) || doc.lastPage || 1} initialQuery={params.get('q') ?? ''} onMenu={menu} />
        : <OtherViewer doc={doc} onMenu={() => menu()} />}
      {info && <DocumentInfoSheet doc={doc} onClose={() => setInfo(false)} />}
      {gen && <GenerateSheet docId={doc.id} onClose={() => setGen(false)} />}
    </>
  );
}

// ---------- Lecteur PDF ----------

function PdfReader({ doc, initialPage, initialQuery, onMenu }: {
  doc: LibraryDocument; initialPage: number; initialQuery: string;
  onMenu: (extra?: { label: string; icon: React.ReactNode; run: () => void }[]) => void;
}) {
  const nav = useNavigate();
  const [pdf, setPdf] = useState<PDFDocumentProxy | null>(null);
  const [error, setError] = useState('');
  const [page, setPage] = useState(initialPage);
  const [zoom, setZoom] = useState(1);
  const [ratio, setRatio] = useState(1.414);
  const [color, setColor] = useState(COLORS[0].c);
  const [searchOpen, setSearchOpen] = useState(false);
  const [query, setQuery] = useState(initialQuery);
  const [activeQuery, setActiveQuery] = useState(initialQuery);
  const containerRef = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(360);
  const annotations = useLiveQuery(() => db.annotations.where('docId').equals(doc.id).toArray(), [doc.id]) ?? [];
  const texts = useLiveQuery(() => db.texts.get(doc.id), [doc.id]);

  useEffect(() => {
    let destroyed = false;
    let instance: PDFDocumentProxy | null = null;
    (async () => {
      try {
        const file = await db.files.get(doc.id);
        if (!file) throw new Error('Fichier absent');
        instance = await openPdf(file.blob);
        if (destroyed) { await closePdf(instance); return; }
        const first = await instance.getPage(1);
        const vp = first.getViewport({ scale: 1 });
        setRatio(vp.height / vp.width);
        setPdf(instance);
      } catch {
        setError("Impossible d'ouvrir ce PDF. Il est peut-être endommagé ou protégé par mot de passe.");
      }
    })();
    return () => { destroyed = true; void closePdf(instance); };
  }, [doc.id]);

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    const ro = new ResizeObserver(() => setWidth(Math.min(el.clientWidth - 24, 900)));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  // Défilement initial vers la page demandée.
  const scrolled = useRef(false);
  useEffect(() => {
    if (!pdf || scrolled.current) return;
    scrolled.current = true;
    if (initialPage > 1) setTimeout(() => document.getElementById(`p-${initialPage}`)?.scrollIntoView(), 60);
  }, [pdf, initialPage]);

  // Mémorise la page courante.
  useEffect(() => {
    const t = setTimeout(() => { void db.documents.update(doc.id, { lastPage: page }); }, 600);
    return () => clearTimeout(t);
  }, [page, doc.id]);

  const onVisible = useCallback((n: number) => setPage(n), []);

  const goTo = (n: number) => document.getElementById(`p-${Math.max(1, Math.min(n, pdf?.numPages ?? 1))}`)?.scrollIntoView({ behavior: 'smooth' });

  const annotate = async (type: 'highlight' | 'underline') => {
    const sel = window.getSelection();
    if (!sel || sel.isCollapsed || !sel.rangeCount) { toast('Sélectionnez d’abord du texte (appui long)', 'warn'); return; }
    const range = sel.getRangeAt(0);
    const node = range.commonAncestorContainer instanceof Element ? range.commonAncestorContainer : range.commonAncestorContainer.parentElement;
    const pageEl = node?.closest('.pdf-page') as HTMLElement | null;
    if (!pageEl) { toast('Sélection hors du document', 'warn'); return; }
    const box = pageEl.getBoundingClientRect();
    const rects = Array.from(range.getClientRects())
      .filter((r) => r.width > 1 && r.height > 1)
      .map((r) => ({ x: (r.left - box.left) / box.width, y: (r.top - box.top) / box.height, w: r.width / box.width, h: r.height / box.height }));
    if (!rects.length) return;
    await db.annotations.add({ id: uid(), docId: doc.id, page: Number(pageEl.dataset.page), type, color, rects, text: sel.toString(), createdAt: Date.now() });
    sel.removeAllRanges();
    toast(type === 'highlight' ? 'Texte surligné' : 'Texte souligné');
  };

  const addNote = async () => {
    const text = await promptText(`Note — page ${page}`, { placeholder: 'Votre note' });
    if (!text?.trim()) return;
    const count = annotations.filter((a) => a.page === page && a.type === 'note').length;
    await db.annotations.add({ id: uid(), docId: doc.id, page, type: 'note', color: '#FFD60A', rects: [{ x: 0.55, y: 0.03 + count * 0.07, w: 0.42, h: 0.06 }], text: text.trim(), createdAt: Date.now() });
    toast('Note ajoutée');
  };

  const clearPage = async () => {
    const n = annotations.filter((a) => a.page === page).length;
    if (!n) { toast('Aucune annotation sur cette page', 'warn'); return; }
    if (await ask(`Effacer ${n} annotation(s) de la page ${page} ?`, { confirm: 'Effacer', danger: true })) {
      await db.annotations.where({ docId: doc.id, page }).delete();
    }
  };

  const hits = useMemo(() => {
    const q = activeQuery.trim();
    if (q.length < 2 || !texts) return [];
    const res: { page: number; text: string }[] = [];
    texts.pages.forEach((p, i) => {
      let idx = 0, n = 0;
      const np = normalize(p), nq = normalize(q);
      while ((idx = np.indexOf(nq, idx)) >= 0 && n < 5) {
        const s = snippet(p.slice(Math.max(0, idx - 80), idx + nq.length + 80), q, 60);
        if (s) res.push({ page: i + 1, text: s });
        idx += nq.length; n++;
      }
    });
    return res;
  }, [activeQuery, texts]);

  const pageWidth = Math.round(width * zoom);

  return (
    <div className="flex h-[100dvh] flex-col bg-[#E9ECF2] dark:bg-[#0A1222]">
      <PageHeader large={false} title={doc.title} subtitle={pdf ? `Page ${page} / ${pdf.numPages}` : ''}
        left={<IconButton label="Retour" onClick={() => nav(-1)}><L.ChevronLeft /></IconButton>}
        right={<>
          <IconButton label="Rechercher" onClick={() => setSearchOpen(true)}><L.Search size={20} /></IconButton>
          <IconButton label="Menu" onClick={() => onMenu([
            { label: 'Aller à la page…', icon: <L.ArrowRightToLine size={18} />, run: async () => { const v = await promptText('Aller à la page', { placeholder: `1 à ${pdf?.numPages ?? 1}` }); if (v) goTo(Number(v)); } },
            { label: 'Créer une fiche depuis cette page', icon: <L.NotebookPen size={18} />, run: () => nav(`/memo/new?doc=${doc.id}&page=${page}`) }
          ])}><L.Ellipsis size={20} /></IconButton>
        </>} />

      <div ref={containerRef} className="flex-1 overflow-auto px-3 pt-3 pb-32" style={{ WebkitOverflowScrolling: 'touch' }}>
        {error && <Empty icon={<L.TriangleAlert size={44} />} title="Lecture impossible" text={error} />}
        {pdf && Array.from({ length: pdf.numPages }, (_, i) => (
          <PdfPage key={i} pdf={pdf} n={i + 1} width={pageWidth} ratio={ratio} annotations={annotations.filter((a) => a.page === i + 1)}
            query={activeQuery} onVisible={onVisible} />
        ))}
      </div>

      {/* Barre d'annotation flottante, accessible au pouce */}
      <div className="fixed inset-x-0 bottom-0 z-30 flex justify-center px-3" style={{ paddingBottom: 'calc(env(safe-area-inset-bottom) + 10px)' }}>
        <div className="glass glass-strong flex items-center gap-0.5 rounded-full px-2 py-1.5">
          <IconButton label="Surligner" onClick={() => annotate('highlight')}><L.Highlighter size={20} /></IconButton>
          <IconButton label="Souligner" onClick={() => annotate('underline')}><L.Underline size={20} /></IconButton>
          <button aria-label="Couleur" onClick={async () => { const i = await actionSheet(COLORS.map((c) => ({ label: c.name, icon: <span className="inline-block h-4 w-4 rounded-full" style={{ background: c.c }} /> })), 'Couleur'); if (i !== null) setColor(COLORS[i].c); }}
            className="flex h-10 w-10 items-center justify-center"><span className="h-5 w-5 rounded-full ring-2 ring-white" style={{ background: color }} /></button>
          <IconButton label="Ajouter une note" onClick={addNote}><L.StickyNote size={20} /></IconButton>
          <IconButton label="Effacer les annotations de la page" onClick={clearPage}><L.Eraser size={20} /></IconButton>
          <span className="mx-1 h-6 w-px bg-current opacity-15" />
          <IconButton label="Zoom arrière" onClick={() => setZoom((z) => Math.max(1, +(z - 0.5).toFixed(1)))}><L.ZoomOut size={20} /></IconButton>
          <IconButton label="Zoom avant" onClick={() => setZoom((z) => Math.min(3, +(z + 0.5).toFixed(1)))}><L.ZoomIn size={20} /></IconButton>
        </div>
      </div>

      <Sheet open={searchOpen} onClose={() => setSearchOpen(false)} title="Rechercher dans le document">
        <form onSubmit={(e) => { e.preventDefault(); setActiveQuery(query); }} className="mb-3 flex gap-2">
          <input autoFocus className="field" value={query} enterKeyHint="search" onChange={(e) => setQuery(e.target.value)} placeholder="Mot ou expression" />
          <Btn type="submit" className="px-4"><L.Search size={18} /></Btn>
        </form>
        {doc.usedOCR && <p className="mb-2 text-xs opacity-60">Document scanné : la recherche utilise le texte reconnu par OCR.</p>}
        {!texts && <p className="text-sm opacity-60">Indexation du document en cours…</p>}
        {activeQuery && texts && <p className="mb-2 text-sm font-semibold">{hits.length} résultat(s)</p>}
        <div className="divide-y divide-black/5 dark:divide-white/5">
          {hits.map((h, i) => (
            <button key={i} onClick={() => { setSearchOpen(false); goTo(h.page); }} className="flex w-full gap-3 py-3 text-left">
              <span className="w-12 shrink-0 text-xs font-bold text-fire">p. {h.page}</span>
              <span className="text-sm opacity-80">{h.text}</span>
            </button>
          ))}
        </div>
      </Sheet>
    </div>
  );
}

function PdfPage({ pdf, n, width, ratio, annotations, query, onVisible }: {
  pdf: PDFDocumentProxy; n: number; width: number; ratio: number; annotations: Annotation[]; query: string; onVisible: (n: number) => void;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const textRef = useRef<HTMLDivElement>(null);
  const [near, setNear] = useState(false);
  const [height, setHeight] = useState(Math.round(width * ratio));

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const io = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (e.isIntersecting) setNear(true);
        if (e.intersectionRatio > 0.5) onVisible(n);
      }
    }, { rootMargin: '600px 0px', threshold: [0, 0.5] });
    io.observe(el);
    return () => io.disconnect();
  }, [n, onVisible]);

  useEffect(() => {
    if (!near) return;
    let cancelled = false;
    let task: { cancel: () => void } | null = null;
    let textLayer: { cancel: () => void } | null = null;
    (async () => {
      const page = await pdf.getPage(n);
      const base = page.getViewport({ scale: 1 });
      const scale = width / base.width;
      const viewport = page.getViewport({ scale });
      if (cancelled) return;
      setHeight(Math.round(viewport.height));
      const canvas = canvasRef.current!;
      const dpr = Math.min(window.devicePixelRatio || 1, 2.5);
      canvas.width = Math.floor(viewport.width * dpr);
      canvas.height = Math.floor(viewport.height * dpr);
      const ctx = canvas.getContext('2d')!;
      const render = page.render({ canvasContext: ctx, viewport, canvas, transform: dpr !== 1 ? [dpr, 0, 0, dpr, 0, 0] : undefined });
      task = render;
      try { await render.promise; } catch { return; }
      if (cancelled) return;
      const container = textRef.current!;
      container.replaceChildren();
      container.style.setProperty('--total-scale-factor', String(scale));
      container.style.setProperty('--scale-factor', String(scale));
      const tl = new pdfjs.TextLayer({ textContentSource: page.streamTextContent(), container, viewport });
      textLayer = tl;
      try { await tl.render(); } catch { return; }
      if (query.trim().length >= 2) {
        const nq = normalize(query.trim());
        container.querySelectorAll('span').forEach((s) => { if (normalize(s.textContent ?? '').includes(nq)) s.classList.add('search-hit'); });
      }
    })();
    return () => { cancelled = true; task?.cancel(); textLayer?.cancel(); };
  }, [near, pdf, n, width, query]);

  const removeNote = async (a: Annotation) => {
    const i = await actionSheet([{ label: 'Supprimer cette annotation', danger: true, icon: <L.Trash2 size={18} /> }], a.text.slice(0, 80));
    if (i === 0) await db.annotations.delete(a.id);
  };

  return (
    <div ref={ref} id={`p-${n}`} data-page={n} className="pdf-page" style={{ width, height }}>
      <canvas ref={canvasRef} style={{ width, height }} />
      <div className="anno-layer">
        {annotations.filter((a) => a.type !== 'note').map((a) => a.rects.map((r, i) => (
          <div key={`${a.id}-${i}`} style={{
            position: 'absolute', left: `${r.x * 100}%`, top: `${r.y * 100}%`, width: `${r.w * 100}%`, height: `${r.h * 100}%`,
            ...(a.type === 'highlight' ? { background: a.color, opacity: 0.4, mixBlendMode: 'multiply', borderRadius: 2 } : { borderBottom: `2px solid ${a.color}` })
          }} />
        )))}
      </div>
      <div ref={textRef} className="textLayer" />
      {annotations.filter((a) => a.type === 'note').map((a) => (
        <button key={a.id} onClick={() => removeNote(a)}
          className="absolute z-10 rounded-lg bg-[#FFF3B0] p-2 text-left text-[11px] leading-snug text-black shadow-lg"
          style={{ left: `${a.rects[0].x * 100}%`, top: `${a.rects[0].y * 100}%`, width: `${a.rects[0].w * 100}%` }}>
          <L.StickyNote size={12} className="mb-0.5 inline text-amber-600" /> {a.text}
        </button>
      ))}
      <div className="absolute right-2 bottom-1 z-10 text-[10px] text-black/40">{n}</div>
    </div>
  );
}

// ---------- Autres formats ----------

function OtherViewer({ doc, onMenu }: { doc: LibraryDocument; onMenu: () => void }) {
  const nav = useNavigate();
  const [url, setUrl] = useState<string | null>(null);
  const [html, setHtml] = useState<string | null>(null);
  const [text, setText] = useState<string | null>(null);

  useEffect(() => {
    let objectUrl: string | null = null;
    (async () => {
      const file = await db.files.get(doc.id);
      if (!file) return;
      if (doc.kind === 'image' || doc.kind === 'video') { objectUrl = URL.createObjectURL(file.blob); setUrl(objectUrl); }
      if (doc.kind === 'text') setText(await file.blob.text());
      if (doc.kind === 'word' && doc.fileName.toLowerCase().endsWith('.docx')) {
        const mammoth = await import('mammoth');
        const res = await mammoth.convertToHtml({ arrayBuffer: await file.blob.arrayBuffer() });
        setHtml(res.value);
      }
    })();
    return () => { if (objectUrl) URL.revokeObjectURL(objectUrl); };
  }, [doc.id, doc.kind, doc.fileName]);

  const previewable = doc.kind === 'image' || doc.kind === 'video' || doc.kind === 'text' || doc.kind === 'link' || (doc.kind === 'word' && doc.fileName.toLowerCase().endsWith('.docx'));

  return (
    <div className="min-h-[100dvh]">
      <PageHeader large={false} title={doc.title} left={<IconButton label="Retour" onClick={() => nav(-1)}><L.ChevronLeft /></IconButton>}
        right={<IconButton label="Menu" onClick={onMenu}><L.Ellipsis size={20} /></IconButton>} />
      <main className="mx-auto max-w-3xl px-4 pt-4 pb-16">
        {doc.kind === 'image' && url && <img src={url} alt={doc.title} className="w-full rounded-2xl shadow-lg" />}
        {doc.kind === 'video' && url && <video src={url} controls playsInline className="w-full rounded-2xl bg-black shadow-lg" />}
        {doc.kind === 'text' && text !== null && <pre className="glass rounded-3xl p-4 text-sm whitespace-pre-wrap">{text}</pre>}
        {html !== null && <article className="md glass rounded-3xl bg-white p-5 text-black" dangerouslySetInnerHTML={{ __html: html }} />}
        {doc.kind === 'link' && (
          <Empty icon={<L.Link size={44} />} title={doc.title} text={doc.url ?? ''}>
            <Btn onClick={() => window.open(doc.url, '_blank', 'noopener')}><L.ExternalLink size={18} /> Ouvrir le lien</Btn>
            <p className="text-xs opacity-55">Nécessite une connexion Internet. Le site s'ouvre dans Safari.</p>
          </Empty>
        )}
        {!previewable && (
          <Empty icon={<L.FileQuestion size={44} />} title="Aperçu non disponible dans l'application web"
            text="Ce format (Excel, PowerPoint, ancien Word…) ne peut pas être affiché par le navigateur. Ouvrez-le avec une autre app de l'iPhone : le fichier reste stocké ici.">
            <Btn onClick={() => shareDoc(doc)}><L.Share size={18} /> Ouvrir avec…</Btn>
          </Empty>
        )}
        {doc.notes && <div className="glass mt-4 rounded-3xl p-4 text-sm"><div className="mb-1 font-semibold">Mes annotations</div>{doc.notes}</div>}
      </main>
    </div>
  );
}
