// Composants liés aux documents : miniature, ligne, fiche d'infos, dossiers, catégories.
import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import {
  db, uid, STATUS_COLOR, STATUS_LABEL, type Category, type DocStatus, type Folder, type LibraryDocument
} from '../db/db';
import { closePdf, openPdf, renderPageToCanvas } from '../lib/pdf';
import { deleteDocument, importNewVersion, indexDocument, shrinkPhoto } from '../lib/importer';
import { fmtDate, fmtSize, shareOrDownload } from '../lib/utils';
import { toast } from '../lib/toast';
import { actionSheet, ask, Chip, ColorIconPicker, Field, Icon, IconBadge, promptText, Sheet } from './ui';
import { GenerateSheet } from './study';

// ---------- Miniatures ----------

const thumbCache = new Map<string, string>();

// File d'attente : une seule miniature PDF générée à la fois (évite les pics mémoire).
let thumbChain: Promise<unknown> = Promise.resolve();
const queueThumb = <T,>(job: () => Promise<T>): Promise<T> => {
  const next = thumbChain.then(job, job);
  thumbChain = next.catch(() => undefined);
  return next;
};

export function DocThumb({ doc, width = 46 }: { doc: LibraryDocument; width?: number }) {
  const [src, setSrc] = useState<string | null>(thumbCache.get(doc.id) ?? null);
  const [visible, setVisible] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const el = box.current;
    if (!el || src) return;
    const io = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) { setVisible(true); io.disconnect(); } }, { rootMargin: '200px' });
    io.observe(el);
    return () => io.disconnect();
  }, [src]);
  useEffect(() => {
    let alive = true;
    if (src || !visible || !['pdf', 'image'].includes(doc.kind)) return;
    void queueThumb(async () => {
      if (!alive) return;
      const file = await db.files.get(doc.id);
      if (!file) return;
      let url: string | null = null;
      try {
        if (doc.kind === 'image') {
          const small = await shrinkPhoto(file.blob, 300);
          url = URL.createObjectURL(small);
        } else {
          const pdf = await openPdf(file.blob);
          const canvas = await renderPageToCanvas(pdf, 1, 220);
          url = canvas.toDataURL('image/jpeg', 0.7);
          canvas.width = 0; canvas.height = 0;
          await closePdf(pdf);
        }
      } catch { /* fichier illisible */ }
      if (url) { thumbCache.set(doc.id, url); if (alive) setSrc(url); }
    });
    return () => { alive = false; };
  }, [doc.id, doc.kind, src, visible]);

  const icon = { pdf: L.FileText, image: L.Image, text: L.FileType, word: L.FileText, excel: L.Sheet, powerpoint: L.Presentation, video: L.Film, link: L.Link, other: L.File }[doc.kind];
  const Ico = icon ?? L.File;
  return (
    <div ref={box} className="shrink-0 overflow-hidden rounded-lg shadow-md ring-1 ring-black/5" style={{ width, height: width * 1.32 }}>
      {src ? <img src={src} alt="" className="h-full w-full object-cover" /> : (
        <div className="flex h-full w-full items-center justify-center bg-gradient-to-br from-night-soft to-night text-white/90">
          <Ico size={width * 0.42} />
        </div>
      )}
    </div>
  );
}

export const clearThumb = (id: string) => thumbCache.delete(id);

// ---------- Ligne de document ----------

export function DocRow({ doc, categories, folders, showFolder }: { doc: LibraryDocument; categories?: Category[]; folders?: Folder[]; showFolder?: boolean }) {
  const nav = useNavigate();
  const [info, setInfo] = useState(false);
  const [gen, setGen] = useState(false);
  const cat = categories?.find((c) => c.id === doc.categoryId);
  const folder = folders?.find((f) => f.id === doc.folderId);
  const details = [doc.reference, doc.version, doc.pageCount ? `${doc.pageCount} p.` : '', doc.kind === 'link' ? 'Lien' : fmtSize(doc.size)].filter(Boolean).join(' · ');

  const more = async (e: React.MouseEvent) => {
    e.stopPropagation();
    const i = await actionSheet([
      { label: doc.isFavorite ? 'Retirer des favoris' : 'Ajouter aux favoris', icon: <L.Star size={18} /> },
      { label: 'Infos, catégorie, statut, version', icon: <L.Info size={18} /> },
      { label: 'Générer des révisions', icon: <L.WandSparkles size={18} /> },
      { label: 'Partager / télécharger', icon: <L.Share size={18} /> },
      { label: 'Supprimer', danger: true, icon: <L.Trash2 size={18} /> }
    ], doc.title);
    if (i === 0) { await db.documents.update(doc.id, { isFavorite: !doc.isFavorite }); toast(doc.isFavorite ? 'Retiré des favoris' : 'Ajouté aux favoris'); }
    if (i === 1) setInfo(true);
    if (i === 2) setGen(true);
    if (i === 3) await shareDoc(doc);
    if (i === 4) await confirmDelete(doc);
  };

  return (
    <>
      <div onClick={() => nav(`/doc/${doc.id}`)} className="pressable flex cursor-pointer items-center gap-3 px-1 py-2.5">
        <DocThumb doc={doc} />
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-1.5">
            <span className="line-clamp-2 font-semibold">{doc.title}</span>
            {doc.isFavorite && <L.Star size={14} className="shrink-0 fill-warn text-warn" />}
          </div>
          <div className="mt-1 flex flex-wrap items-center gap-1.5">
            {doc.status !== 'inForce' && <Chip label={STATUS_LABEL[doc.status]} color={STATUS_COLOR[doc.status]} />}
            {cat && <Chip label={cat.name} color={cat.color} icon={<Icon name={cat.icon} size={12} />} />}
            <span className="text-xs opacity-55">{details}</span>
          </div>
          {showFolder && folder && <div className="mt-0.5 flex items-center gap-1 text-xs opacity-50"><L.Folder size={12} />{folder.name}</div>}
        </div>
        {doc.indexState === 'pending' && <L.LoaderCircle size={16} className="animate-spin opacity-50" />}
        <button aria-label="Actions" onClick={more} className="flex h-10 w-8 items-center justify-center opacity-50"><L.Ellipsis size={20} /></button>
      </div>
      {info && <DocumentInfoSheet doc={doc} onClose={() => setInfo(false)} />}
      {gen && <GenerateSheet docId={doc.id} onClose={() => setGen(false)} />}
    </>
  );
}

export async function shareDoc(doc: LibraryDocument) {
  if (doc.kind === 'link' && doc.url) {
    if (navigator.share) { try { await navigator.share({ url: doc.url, title: doc.title }); } catch { /* annulé */ } }
    else window.open(doc.url, '_blank', 'noopener');
    return;
  }
  const file = await db.files.get(doc.id);
  if (file) await shareOrDownload(file.blob, doc.fileName || `${doc.title}.pdf`);
}

export async function confirmDelete(doc: LibraryDocument) {
  if (await ask(`Supprimer « ${doc.title} » ?`, { message: 'Le fichier et ses annotations seront supprimés de cet appareil. Les paquets de révision sont conservés.', confirm: 'Supprimer', danger: true })) {
    await deleteDocument(doc.id);
    clearThumb(doc.id);
    toast('Document supprimé');
    return true;
  }
  return false;
}

// ---------- Fiche d'infos ----------

export function DocumentInfoSheet({ doc, onClose }: { doc: LibraryDocument; onClose: () => void }) {
  const categories = useLiveQuery(() => db.categories.orderBy('order').toArray(), []) ?? [];
  const folders = useLiveQuery(() => db.folders.toArray(), []) ?? [];
  const versions = useLiveQuery(async () => {
    const all = await db.documents.toArray();
    const chain: LibraryDocument[] = [];
    let cur: LibraryDocument | undefined = all.find((d) => d.id === doc.id);
    let guard = 0;
    while (cur?.previousVersionId && guard++ < 50) cur = all.find((d) => d.id === cur!.previousVersionId);
    guard = 0;
    while (cur && guard++ < 50) { chain.push(cur); cur = all.find((d) => d.previousVersionId === cur!.id); }
    return chain;
  }, [doc.id]) ?? [];
  const [f, setF] = useState(doc);
  const set = <K extends keyof LibraryDocument>(k: K, v: LibraryDocument[K]) => setF((x) => ({ ...x, [k]: v }));

  const save = async () => {
    await db.documents.put(f);
    toast('Infos enregistrées');
    onClose();
  };

  const newVersion = async () => {
    const input = document.createElement('input');
    input.type = 'file';
    input.onchange = async () => {
      const file = input.files?.[0];
      if (!file) return;
      const v = await promptText('Numéro de la nouvelle version', { placeholder: 'Ex. v3 ou 2025-01', message: 'La version actuelle passera au statut « Remplacé ».' });
      if (v === null) return;
      await importNewVersion(doc.id, file, v);
      toast('Nouvelle version importée');
      onClose();
    };
    input.click();
  };

  const mainCats = categories.filter((c) => !c.parentId);
  return (
    <Sheet open onClose={onClose} title="Infos du document" onConfirm={save} full>
      <Field label="Titre"><input className="field" value={f.title} onChange={(e) => set('title', e.target.value)} /></Field>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Référence"><input className="field" placeholder="NS 2024-015" value={f.reference} onChange={(e) => set('reference', e.target.value)} /></Field>
        <Field label="Version"><input className="field" placeholder="v2" value={f.version} onChange={(e) => set('version', e.target.value)} /></Field>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <Field label="Publié le">
          <input type="date" className="field" value={f.publishedAt ? new Date(f.publishedAt).toISOString().slice(0, 10) : ''}
            onChange={(e) => set('publishedAt', e.target.value ? new Date(e.target.value).getTime() : undefined)} />
        </Field>
        <Field label="Statut">
          <select className="field" value={f.status} onChange={(e) => set('status', e.target.value as DocStatus)}>
            {(Object.keys(STATUS_LABEL) as DocStatus[]).map((s) => <option key={s} value={s}>{STATUS_LABEL[s]}</option>)}
          </select>
        </Field>
      </div>
      <Field label="Catégorie">
        <select className="field" value={f.categoryId ?? ''} onChange={(e) => set('categoryId', e.target.value || undefined)}>
          <option value="">Aucune</option>
          {mainCats.map((c) => [
            <option key={c.id} value={c.id}>{c.name}</option>,
            ...categories.filter((s) => s.parentId === c.id).map((s) => <option key={s.id} value={s.id}>   ↳ {s.name}</option>)
          ])}
        </select>
      </Field>
      <Field label="Dossier">
        <select className="field" value={f.folderId ?? ''} onChange={(e) => set('folderId', e.target.value || undefined)}>
          <option value="">Racine de la bibliothèque</option>
          {flattenFolders(folders).map(({ folder, depth }) => <option key={folder.id} value={folder.id}>{'   '.repeat(depth)}{folder.name}</option>)}
        </select>
      </Field>
      <Field label="Mots-clés" hint="Séparés par des virgules"><input className="field" value={f.keywords} onChange={(e) => set('keywords', e.target.value)} /></Field>
      <Field label="Description"><textarea className="field" rows={2} value={f.description} onChange={(e) => set('description', e.target.value)} /></Field>
      <Field label="Mes annotations"><textarea className="field" rows={3} value={f.notes} onChange={(e) => set('notes', e.target.value)} /></Field>
      {doc.kind === 'link' && <Field label="Adresse"><input className="field" value={f.url ?? ''} onChange={(e) => set('url', e.target.value)} /></Field>}
      <label className="mb-4 flex items-center gap-3"><input type="checkbox" className="h-5 w-5 accent-fire" checked={f.isFavorite} onChange={(e) => set('isFavorite', e.target.checked)} /> Favori</label>

      <div className="mb-4 rounded-2xl bg-black/4 p-3 dark:bg-white/5">
        <div className="mb-2 text-xs font-semibold uppercase tracking-wide opacity-55">Versions</div>
        {versions.map((v) => (
          <div key={v.id} className="flex items-center gap-2 py-1.5 text-sm">
            <span className="h-2.5 w-2.5 rounded-full" style={{ background: v.status === 'inForce' ? '#C8102E' : '#999' }} />
            <span className={v.id === doc.id ? 'font-bold' : ''}>{v.version || 'Sans numéro'}</span>
            <span className="opacity-55">· {fmtDate(v.importedAt)} · {STATUS_LABEL[v.status]}</span>
          </div>
        ))}
        {doc.kind !== 'link' && <button onClick={newVersion} className="mt-2 flex items-center gap-2 text-sm font-semibold text-fire"><L.FilePlus2 size={16} /> Importer une nouvelle version</button>}
      </div>

      <div className="space-y-1 text-sm opacity-70">
        <div>Format : {doc.kind === 'link' ? 'Lien Internet' : doc.fileName.split('.').pop()?.toUpperCase()} · {fmtSize(doc.size)}</div>
        <div>Ajouté le {fmtDate(doc.importedAt, true)} · {doc.openCount} consultation(s)</div>
        <div>Recherche : {{ pending: 'indexation en cours', indexed: 'contenu indexé', noText: 'aucun texte détecté', failed: "échec de l'indexation" }[doc.indexState]}{doc.usedOCR ? ' (OCR)' : ''}</div>
      </div>
      {['pdf', 'image'].includes(doc.kind) && (
        <button onClick={() => { void indexDocument(doc.id, true); toast('Reconnaissance du texte relancée'); }} className="mt-3 flex items-center gap-2 text-sm font-semibold text-fire">
          <L.ScanText size={16} /> Relancer la reconnaissance de texte (OCR)
        </button>
      )}
    </Sheet>
  );
}

export function flattenFolders(folders: Folder[]) {
  const rows: { folder: Folder; depth: number }[] = [];
  const visit = (f: Folder, depth: number) => {
    rows.push({ folder: f, depth });
    folders.filter((c) => c.parentId === f.id).sort((a, b) => a.name.localeCompare(b.name, 'fr')).forEach((c) => visit(c, depth + 1));
  };
  folders.filter((f) => !f.parentId).sort((a, b) => a.name.localeCompare(b.name, 'fr')).forEach((f) => visit(f, 0));
  return rows;
}

// ---------- Dossiers ----------

export function FolderSheet({ folder, parentId, onClose }: { folder?: Folder; parentId?: string; onClose: () => void }) {
  const [name, setName] = useState(folder?.name ?? '');
  const [color, setColor] = useState(folder?.color ?? '#C8102E');
  const [icon, setIcon] = useState(folder?.icon ?? 'Folder');
  const save = async () => {
    if (folder) await db.folders.update(folder.id, { name: name.trim(), color, icon });
    else await db.folders.add({ id: uid(), name: name.trim(), color, icon, parentId, createdAt: Date.now() });
    toast(folder ? 'Dossier modifié' : 'Dossier créé');
    onClose();
  };
  return (
    <Sheet open onClose={onClose} title={folder ? 'Modifier le dossier' : 'Nouveau dossier'} onConfirm={save} confirmDisabled={!name.trim()}>
      <div className="mb-4 flex items-center gap-3">
        <IconBadge icon={icon} color={color} size={48} />
        <input autoFocus className="field text-lg font-semibold" placeholder="Nom du dossier" value={name} onChange={(e) => setName(e.target.value)} />
      </div>
      <ColorIconPicker color={color} icon={icon} onColor={setColor} onIcon={setIcon} />
    </Sheet>
  );
}

export async function deleteFolder(folder: Folder) {
  if (!(await ask(`Supprimer « ${folder.name} » ?`, { message: 'Ses sous-dossiers sont supprimés. Les documents ne sont pas effacés : ils reviennent à la racine.', confirm: 'Supprimer', danger: true }))) return;
  const all = await db.folders.toArray();
  const ids: string[] = [];
  const collect = (id: string) => { ids.push(id); all.filter((f) => f.parentId === id).forEach((c) => collect(c.id)); };
  collect(folder.id);
  await db.transaction('rw', db.folders, db.documents, async () => {
    await db.documents.where('folderId').anyOf(ids).modify({ folderId: undefined });
    await db.folders.bulkDelete(ids);
  });
  toast('Dossier supprimé');
}

// ---------- Catégories ----------

export function CategoryManager({ onClose }: { onClose: () => void }) {
  const categories = useLiveQuery(() => db.categories.orderBy('order').toArray(), []) ?? [];
  const counts = useLiveQuery(async () => {
    const m = new Map<string, number>();
    (await db.documents.toArray()).forEach((d) => d.categoryId && m.set(d.categoryId, (m.get(d.categoryId) ?? 0) + 1));
    return m;
  }, []) ?? new Map<string, number>();
  const [edit, setEdit] = useState<{ cat?: Category; parentId?: string } | null>(null);
  const main = useMemo(() => categories.filter((c) => !c.parentId), [categories]);

  const act = async (c: Category) => {
    const i = await actionSheet([
      { label: 'Modifier', icon: <L.Pencil size={18} /> },
      ...(c.parentId ? [] : [{ label: 'Ajouter une sous-catégorie', icon: <L.Plus size={18} /> }]),
      { label: 'Supprimer', danger: true, icon: <L.Trash2 size={18} /> }
    ], c.name);
    if (i === null) return;
    const action = c.parentId ? ['edit', 'delete'][i] : ['edit', 'sub', 'delete'][i];
    if (action === 'edit') setEdit({ cat: c, parentId: c.parentId });
    if (action === 'sub') setEdit({ parentId: c.id });
    if (action === 'delete' && await ask(`Supprimer « ${c.name} » ?`, { message: 'Les sous-catégories sont supprimées ; les documents deviennent « sans catégorie ».', confirm: 'Supprimer', danger: true })) {
      const ids = [c.id, ...categories.filter((s) => s.parentId === c.id).map((s) => s.id)];
      await db.documents.where('categoryId').anyOf(ids).modify({ categoryId: undefined });
      await db.categories.bulkDelete(ids);
    }
  };

  const move = async (c: Category, dir: -1 | 1) => {
    const list = [...main];
    const i = list.findIndex((x) => x.id === c.id);
    const j = i + dir;
    if (j < 0 || j >= list.length) return;
    [list[i], list[j]] = [list[j], list[i]];
    await Promise.all(list.map((x, k) => db.categories.update(x.id, { order: k })));
  };

  return (
    <Sheet open onClose={onClose} title="Catégories" full onConfirm={() => setEdit({})} confirmLabel="Ajouter">
      <p className="mb-3 text-xs opacity-60">Touchez une catégorie pour la modifier, la supprimer ou lui ajouter une sous-catégorie.</p>
      {main.map((c) => (
        <div key={c.id}>
          <div className="flex items-center gap-3 py-2">
            <button onClick={() => act(c)} className="flex flex-1 items-center gap-3 text-left">
              <IconBadge icon={c.icon} color={c.color} size={36} /><span className="font-medium">{c.name}</span>
              <span className="ml-auto text-xs opacity-50">{counts.get(c.id) ?? 0}</span>
            </button>
            <button aria-label="Monter" onClick={() => move(c, -1)} className="p-1 opacity-40"><L.ChevronUp size={18} /></button>
            <button aria-label="Descendre" onClick={() => move(c, 1)} className="p-1 opacity-40"><L.ChevronDown size={18} /></button>
          </div>
          {categories.filter((s) => s.parentId === c.id).map((s) => (
            <button key={s.id} onClick={() => act(s)} className="flex w-full items-center gap-3 py-1.5 pl-8 text-left text-sm">
              <L.CornerDownRight size={14} className="opacity-40" /><IconBadge icon={s.icon} color={s.color} size={28} />{s.name}
              <span className="ml-auto text-xs opacity-50">{counts.get(s.id) ?? 0}</span>
            </button>
          ))}
        </div>
      ))}
      {edit && <CategoryEditor cat={edit.cat} parentId={edit.parentId} order={categories.length} parent={categories.find((c) => c.id === edit.parentId)} onClose={() => setEdit(null)} />}
    </Sheet>
  );
}

function CategoryEditor({ cat, parentId, parent, order, onClose }: { cat?: Category; parentId?: string; parent?: Category; order: number; onClose: () => void }) {
  const [name, setName] = useState(cat?.name ?? '');
  const [color, setColor] = useState(cat?.color ?? parent?.color ?? '#C8102E');
  const [icon, setIcon] = useState(cat?.icon ?? parent?.icon ?? 'Tag');
  const save = async () => {
    if (cat) await db.categories.update(cat.id, { name: name.trim(), color, icon });
    else await db.categories.add({ id: uid(), name: name.trim(), color, icon, parentId, order });
    onClose();
  };
  return (
    <Sheet open onClose={onClose} title={cat ? 'Modifier' : parent ? `Sous-catégorie de ${parent.name}` : 'Nouvelle catégorie'} onConfirm={save} confirmDisabled={!name.trim()}>
      <div className="mb-4 flex items-center gap-3">
        <IconBadge icon={icon} color={color} size={48} />
        <input autoFocus className="field text-lg font-semibold" placeholder="Nom" value={name} onChange={(e) => setName(e.target.value)} />
      </div>
      <ColorIconPicker color={color} icon={icon} onColor={setColor} onIcon={setIcon} />
    </Sheet>
  );
}
