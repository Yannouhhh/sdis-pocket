// Bibliothèque : dossiers, catégories, filtres, recherche titre + contenu, import.
import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db, STATUS_COLOR, STATUS_LABEL, type DocStatus, type Folder, type LibraryDocument, type PageText } from '../db/db';
import { ACCEPT, addLink, importFiles, importScan, onIndexProgress, shrinkPhoto, type IndexProgress } from '../lib/importer';
import { includesFolded, snippet } from '../lib/utils';
import { toast } from '../lib/toast';
import { actionSheet, Btn, Chip, Empty, Icon, IconBadge, IconButton, PageHeader, promptText, Sheet } from '../components/ui';
import { CategoryManager, deleteFolder, DocRow, FolderSheet } from '../components/docs';

type Sort = 'recent' | 'title' | 'opened' | 'published' | 'size';
const SORTS: { k: Sort; label: string }[] = [
  { k: 'recent', label: 'Ajout récent' }, { k: 'title', label: 'Titre' }, { k: 'opened', label: 'Dernière ouverture' },
  { k: 'published', label: 'Date de publication' }, { k: 'size', label: 'Taille' }
];

export default function Library() {
  const nav = useNavigate();
  const [params, setParams] = useSearchParams();
  const folderId = params.get('folder') ?? undefined;
  const filter = params.get('cat') ? `cat:${params.get('cat')}` : params.get('f') ?? 'all';
  const [query, setQuery] = useState(params.get('q') ?? '');
  const [sort, setSort] = useState<Sort>('recent');
  const [folderEdit, setFolderEdit] = useState<{ folder?: Folder } | null>(null);
  const [cats, setCats] = useState(false);
  const [scan, setScan] = useState(false);
  const [progress, setProgress] = useState<IndexProgress | null>(null);
  const [drag, setDrag] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);

  const docs = useLiveQuery(() => db.documents.toArray(), []) ?? [];
  const folders = useLiveQuery(() => db.folders.toArray(), []) ?? [];
  const categories = useLiveQuery(() => db.categories.orderBy('order').toArray(), []) ?? [];
  const texts = useLiveQuery(async (): Promise<PageText[]> => (query.trim().length >= 2 ? db.texts.toArray() : []), [query.trim().length >= 2]) ?? [];
  const folder = folders.find((f) => f.id === folderId);

  useEffect(() => onIndexProgress(setProgress), []);
  useEffect(() => {
    const action = params.get('action');
    if (!action) return;
    params.delete('action');
    setParams(params, { replace: true });
    if (action === 'import') setTimeout(() => fileInput.current?.click(), 50);
    if (action === 'scan') setScan(true);
  }, [params, setParams]);

  const setFilter = (f: string) => {
    const p = new URLSearchParams(params);
    p.delete('cat'); p.delete('f');
    if (f.startsWith('cat:')) p.set('cat', f.slice(4)); else if (f !== 'all') p.set('f', f);
    setParams(p, { replace: true });
  };

  const sorter = (a: LibraryDocument, b: LibraryDocument) => {
    switch (sort) {
      case 'title': return a.title.localeCompare(b.title, 'fr', { numeric: true });
      case 'opened': return (b.lastOpenedAt ?? 0) - (a.lastOpenedAt ?? 0);
      case 'published': return (b.publishedAt ?? 0) - (a.publishedAt ?? 0);
      case 'size': return b.size - a.size;
      default: return b.importedAt - a.importedAt;
    }
  };

  const applyFilter = (list: LibraryDocument[]) => {
    if (filter === 'fav') return list.filter((d) => d.isFavorite);
    if (filter.startsWith('status:')) return list.filter((d) => d.status === filter.slice(7));
    if (filter.startsWith('cat:')) {
      const id = filter.slice(4);
      const ids = new Set([id, ...categories.filter((c) => c.parentId === id).map((c) => c.id)]);
      return list.filter((d) => d.categoryId && ids.has(d.categoryId));
    }
    return list;
  };

  const searching = query.trim().length >= 2;
  const filtering = filter !== 'all';
  const subfolders = folders.filter((f) => (f.parentId ?? undefined) === folderId).sort((a, b) => a.name.localeCompare(b.name, 'fr'));
  const here = docs.filter((d) => (d.folderId ?? undefined) === folderId).sort(sorter);

  const results = useMemo(() => {
    if (!searching) return null;
    const q = query.trim();
    const titleHits = applyFilter(docs).filter((d) =>
      [d.title, d.reference, d.keywords, d.description, d.notes, d.version, categories.find((c) => c.id === d.categoryId)?.name ?? '']
        .some((x) => x && includesFolded(x, q))).sort(sorter);
    const allowed = new Set(applyFilter(docs).map((d) => d.id));
    const contentHits: { doc: LibraryDocument; page: number; text: string }[] = [];
    for (const t of texts) {
      if (!allowed.has(t.id)) continue;
      const doc = docs.find((d) => d.id === t.id);
      if (!doc) continue;
      let n = 0;
      t.pages.forEach((p, i) => {
        if (n >= 3) return;
        const s = snippet(p, q);
        if (s) { contentHits.push({ doc, page: i + 1, text: s }); n++; }
      });
      if (contentHits.length > 80) break;
    }
    const folderHits = folders.filter((f) => includesFolded(f.name, q));
    return { titleHits, contentHits, folderHits };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [searching, query, docs, texts, folders, filter, sort, categories]);

  const onFiles = async (files: FileList | File[] | null) => {
    if (!files || !files.length) return;
    const list = Array.from(files);
    const catId = filter.startsWith('cat:') ? filter.slice(4) : undefined;
    const { ok, failed } = await importFiles(list, { folderId, categoryId: catId });
    toast(`${ok.length} document(s) importé(s)${failed.length ? ` · ${failed.length} échec(s)` : ''}`, failed.length ? 'warn' : 'ok');
  };

  const plus = async () => {
    const i = await actionSheet([
      { label: 'Importer des fichiers', icon: <L.FileUp size={18} /> },
      { label: 'Scanner un document', icon: <L.ScanLine size={18} /> },
      { label: 'Ajouter un lien Internet', icon: <L.Link size={18} /> },
      { label: folder ? 'Nouveau sous-dossier' : 'Nouveau dossier', icon: <L.FolderPlus size={18} /> },
      { label: 'Gérer les catégories', icon: <L.Tags size={18} /> }
    ]);
    if (i === 0) fileInput.current?.click();
    if (i === 1) setScan(true);
    if (i === 2) {
      const url = await promptText('Adresse du lien', { placeholder: 'https://…' });
      if (!url) return;
      const title = await promptText('Titre du lien', { value: url.replace(/^https?:\/\/(www\.)?/, '').split('/')[0] });
      await addLink(url.startsWith('http') ? url : `https://${url}`, title ?? url, { folderId });
      toast('Lien ajouté');
    }
    if (i === 3) setFolderEdit({});
    if (i === 4) setCats(true);
  };

  const folderMenu = async (f: Folder) => {
    const i = await actionSheet([{ label: 'Renommer / personnaliser', icon: <L.Pencil size={18} /> }, { label: 'Supprimer', danger: true, icon: <L.Trash2 size={18} /> }], f.name);
    if (i === 0) setFolderEdit({ folder: f });
    if (i === 1) await deleteFolder(f);
  };

  const sortMenu = async () => {
    const i = await actionSheet(SORTS.map((s) => ({ label: s.label + (s.k === sort ? '  ✓' : '') })), 'Trier par');
    if (i !== null) setSort(SORTS[i].k);
  };

  const listDocs = (list: LibraryDocument[], showFolder = false) => (
    <div className="glass divide-y divide-black/5 rounded-3xl px-3 dark:divide-white/5">
      {list.map((d) => <DocRow key={d.id} doc={d} categories={categories} folders={folders} showFolder={showFolder} />)}
    </div>
  );

  const parent = folder?.parentId ? folders.find((f) => f.id === folder.parentId) : undefined;

  return (
    <div onDragOver={(e) => { e.preventDefault(); setDrag(true); }} onDragLeave={() => setDrag(false)}
      onDrop={(e) => { e.preventDefault(); setDrag(false); void onFiles(e.dataTransfer.files); }}>
      <PageHeader title={folder?.name ?? 'Bibliothèque'} subtitle={folder ? (parent ? `Dans ${parent.name}` : 'Dossier') : `${docs.length} document(s)`}
        left={folder ? <IconButton label="Retour" onClick={() => nav(parent ? `/library?folder=${parent.id}` : '/library')}><L.ChevronLeft /></IconButton> : undefined}
        right={<>
          <IconButton label="Trier" onClick={sortMenu}><L.ArrowUpDown size={20} /></IconButton>
          {folder && <IconButton label="Dossier" onClick={() => folderMenu(folder)}><L.SlidersHorizontal size={20} /></IconButton>}
          <IconButton label="Ajouter" onClick={plus} className="bg-fire text-white hover:bg-fire"><L.Plus size={22} /></IconButton>
        </>} />
      <input ref={fileInput} type="file" multiple accept={ACCEPT} className="hidden" onChange={(e) => { void onFiles(e.target.files); e.target.value = ''; }} />

      <main className="pb-tabbar mx-auto max-w-3xl px-4 pt-3">
        <div className="glass mb-3 flex items-center gap-2.5 rounded-2xl px-4 py-3">
          <L.Search size={18} className="opacity-50" />
          <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Titre, contenu, référence, mot-clé…" enterKeyHint="search"
            className="w-full bg-transparent text-base outline-none placeholder:opacity-50" />
          {query && <button aria-label="Effacer" onClick={() => setQuery('')}><L.CircleX size={18} className="opacity-40" /></button>}
        </div>

        <div className="no-scrollbar -mx-4 mb-4 flex gap-2 overflow-x-auto px-4">
          <Chip label="Tous" active={filter === 'all'} onClick={() => setFilter('all')} />
          <Chip label="Favoris" color="#E9A400" active={filter === 'fav'} onClick={() => setFilter(filter === 'fav' ? 'all' : 'fav')} icon={<L.Star size={12} />} />
          {(['toCheck', 'replaced', 'archived'] as DocStatus[]).map((s) => (
            <Chip key={s} label={STATUS_LABEL[s]} color={STATUS_COLOR[s]} active={filter === `status:${s}`} onClick={() => setFilter(filter === `status:${s}` ? 'all' : `status:${s}`)} />
          ))}
          {categories.filter((c) => !c.parentId).map((c) => (
            <Chip key={c.id} label={c.name} color={c.color} icon={<Icon name={c.icon} size={12} />} active={filter === `cat:${c.id}`} onClick={() => setFilter(filter === `cat:${c.id}` ? 'all' : `cat:${c.id}`)} />
          ))}
        </div>

        {progress && (
          <div className="glass mb-4 flex items-center gap-3 rounded-2xl p-3 text-sm">
            <L.LoaderCircle size={18} className="animate-spin text-fire" />
            <span>{progress.ocr ? 'Reconnaissance du texte (OCR)' : 'Indexation'} — page {progress.page}/{progress.total}</span>
          </div>
        )}

        {results ? (
          <>
            {results.folderHits.length > 0 && <Section title="Dossiers">{results.folderHits.map((f) => <FolderRow key={f.id} f={f} docs={docs} folders={folders} onMenu={folderMenu} />)}</Section>}
            {results.titleHits.length > 0 && <Section title="Documents">{listDocs(results.titleHits, true)}</Section>}
            <Section title={`Dans le contenu (${results.contentHits.length})`}>
              {results.contentHits.length === 0 ? <p className="px-1 text-sm opacity-60">Aucune occurrence dans le texte des documents indexés.</p> : (
                <div className="glass divide-y divide-black/5 rounded-3xl px-4 dark:divide-white/5">
                  {results.contentHits.map((h, i) => (
                    <button key={i} onClick={() => nav(`/doc/${h.doc.id}?page=${h.page}&q=${encodeURIComponent(query.trim())}`)} className="block w-full py-3 text-left">
                      <div className="flex items-center gap-2"><span className="flex-1 truncate text-sm font-semibold">{h.doc.title}</span><span className="text-xs font-bold text-fire">p. {h.page}</span></div>
                      <p className="mt-1 line-clamp-3 text-xs opacity-65">{h.text}</p>
                    </button>
                  ))}
                </div>
              )}
            </Section>
          </>
        ) : filtering ? (
          <Section title={`${applyFilter(docs).length} document(s)`}>
            {applyFilter(docs).length ? listDocs(applyFilter(docs).sort(sorter), true) : <p className="px-1 text-sm opacity-60">Aucun document pour ce filtre.</p>}
          </Section>
        ) : (
          <>
            {subfolders.length > 0 && <Section title={folder ? 'Sous-dossiers' : 'Dossiers'}>{subfolders.map((f) => <FolderRow key={f.id} f={f} docs={docs} folders={folders} onMenu={folderMenu} />)}</Section>}
            {here.length > 0 && <Section title={folder ? 'Documents' : subfolders.length ? 'Documents non classés' : 'Documents'}>{listDocs(here)}</Section>}
            {!subfolders.length && !here.length && (
              <Empty icon={<L.LibraryBig size={48} />} title={folder ? 'Dossier vide' : 'Bibliothèque vide'}
                text="Importez vos GDO, notes de service et fiches réflexes (PDF, Word, Excel, images, vidéos), ou scannez un document papier. Tout reste sur cet appareil.">
                <Btn onClick={() => fileInput.current?.click()}><L.FileUp size={18} /> Importer des fichiers</Btn>
                <Btn variant="secondary" onClick={() => setScan(true)}><L.ScanLine size={18} /> Scanner un document</Btn>
              </Empty>
            )}
          </>
        )}
      </main>

      {drag && <div className="pointer-events-none fixed inset-4 z-50 flex items-center justify-center rounded-3xl border-4 border-dashed border-fire bg-fire/10 text-lg font-bold text-fire">Déposez vos fichiers ici</div>}
      {folderEdit && <FolderSheet folder={folderEdit.folder} parentId={folderId} onClose={() => setFolderEdit(null)} />}
      {cats && <CategoryManager onClose={() => setCats(false)} />}
      {scan && <ScanSheet folderId={folderId} onClose={() => setScan(false)} />}
    </div>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return <section className="mb-5"><h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wide opacity-55">{title}</h2>{children}</section>;
}

function FolderRow({ f, docs, folders, onMenu }: { f: Folder; docs: LibraryDocument[]; folders: Folder[]; onMenu: (f: Folder) => void }) {
  const nav = useNavigate();
  const ids = new Set<string>();
  const collect = (id: string) => { ids.add(id); folders.filter((c) => c.parentId === id).forEach((c) => collect(c.id)); };
  collect(f.id);
  const count = docs.filter((d) => d.folderId && ids.has(d.folderId)).length;
  const subs = folders.filter((c) => c.parentId === f.id).length;
  return (
    <div className="glass mb-2 flex items-center gap-3 rounded-2xl p-3">
      <button onClick={() => nav(`/library?folder=${f.id}`)} className="pressable flex flex-1 items-center gap-3 text-left">
        <IconBadge icon={f.icon} color={f.color} size={40} />
        <div><div className="font-semibold">{f.name}</div><div className="text-xs opacity-55">{count} document(s){subs ? ` · ${subs} sous-dossier(s)` : ''}</div></div>
      </button>
      <button aria-label="Actions" onClick={() => onMenu(f)} className="p-2 opacity-50"><L.Ellipsis size={20} /></button>
    </div>
  );
}

// ---------- Scanner (photos → PDF + OCR) ----------

function ScanSheet({ folderId, onClose }: { folderId?: string; onClose: () => void }) {
  const [pages, setPages] = useState<Blob[]>([]);
  const [title, setTitle] = useState(`Scan du ${new Date().toLocaleDateString('fr-FR')}`);
  const [busy, setBusy] = useState(false);
  const [processing, setProcessing] = useState(0);
  const cam = useRef<HTMLInputElement>(null);
  const previews = useMemo(() => pages.map((p) => URL.createObjectURL(p)), [pages]);
  useEffect(() => () => previews.forEach((u) => URL.revokeObjectURL(u)), [previews]);

  // Chaque photo est réduite tout de suite, une par une, puis l'original est oublié.
  const addPhotos = async (files: File[]) => {
    for (const f of files) {
      setProcessing((n) => n + 1);
      try {
        const small = await shrinkPhoto(f);
        setPages((p) => [...p, small]);
      } catch {
        toast('Photo illisible, réessayez', 'warn');
      } finally {
        setProcessing((n) => n - 1);
      }
    }
  };

  const save = async () => {
    setBusy(true);
    try {
      await importScan(pages, title.trim(), { folderId });
      toast('Document scanné enregistré — texte en cours de reconnaissance');
      onClose();
    } catch {
      toast("Échec de l'enregistrement du scan", 'error');
      setBusy(false);
    }
  };

  return (
    <Sheet open onClose={onClose} title="Scanner un document" onConfirm={save} confirmLabel={busy ? '…' : 'Enregistrer'} confirmDisabled={!pages.length || busy || processing > 0} full>
      <input ref={cam} type="file" accept="image/*" capture="environment" className="hidden"
        onChange={(e) => { const list = e.target.files ? Array.from(e.target.files) : []; e.target.value = ''; void addPhotos(list); }} />
      <input className="field mb-4" value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Titre du document" />
      <div className="mb-4 grid grid-cols-3 gap-2">
        {previews.map((u, i) => (
          <div key={u} className="relative overflow-hidden rounded-xl shadow">
            <img src={u} alt={`Page ${i + 1}`} className="aspect-[3/4] w-full object-cover" />
            <span className="absolute bottom-1 left-1 rounded-full bg-black/60 px-2 text-xs text-white">{i + 1}</span>
            <button aria-label="Retirer" onClick={() => setPages(pages.filter((_, k) => k !== i))} className="absolute top-1 right-1 rounded-full bg-black/60 p-1 text-white"><L.X size={14} /></button>
          </div>
        ))}
        {processing > 0 && (
          <div className="flex aspect-[3/4] flex-col items-center justify-center gap-1 rounded-xl bg-black/5 text-xs opacity-70 dark:bg-white/8">
            <L.LoaderCircle size={22} className="animate-spin text-fire" /> Traitement…
          </div>
        )}
        <button disabled={processing > 0} onClick={() => cam.current?.click()} className="flex aspect-[3/4] flex-col items-center justify-center gap-1 rounded-xl border-2 border-dashed border-fire/40 text-fire disabled:opacity-40">
          <L.Camera size={26} /><span className="text-xs font-semibold">{pages.length ? 'Page suivante' : 'Photographier'}</span>
        </button>
      </div>
      <p className="text-xs opacity-60">Touchez « Photographier » pour chaque page, bien à plat et éclairée. Les pages sont assemblées en PDF et le texte est reconnu sur l'appareil (OCR), sans envoi sur Internet.</p>
    </Sheet>
  );
}
