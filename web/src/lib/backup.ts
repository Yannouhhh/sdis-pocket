// Sauvegarde complète (.zip) : documents + annotations + révisions + fiches + progression.
// Conçue pour les grosses bibliothèques sur iPhone :
//  - les documents ne sont jamais chargés en mémoire (assemblage par référence) ;
//  - au-delà de PART_LIMIT, la sauvegarde est découpée en plusieurs fichiers .zip.
import { db, type Memo } from '../db/db';
import { safeName } from './utils';
import { buildZip, readZip, type ZipEntry } from './zip';

const PART_LIMIT = 200 * 1024 * 1024; // 200 Mo par fichier (marge de sécurité pour Safari iOS)
const MANIFEST = 'sdis-pocket.json';

export interface BackupPart { name: string; blob: Blob }
export type BackupProgress = (step: string, done: number, total: number) => void;

export async function exportBackup(onProgress?: BackupProgress): Promise<BackupPart[]> {
  onProgress?.('Lecture des données', 0, 1);
  const [documents, texts, annotations, folders, categories, decks, cards, questions, sessions, memos, settings] = await Promise.all([
    db.documents.toArray(), db.texts.toArray(), db.annotations.toArray(), db.folders.toArray(), db.categories.toArray(),
    db.decks.toArray(), db.cards.toArray(), db.questions.toArray(), db.sessions.toArray(), db.memos.toArray(),
    db.settings.toArray()
  ]);

  // Fichiers des documents (références Blob, aucune copie mémoire).
  const fileEntries: ZipEntry[] = [];
  const used = new Set<string>();
  const fileNames: Record<string, string> = {};
  const fileIds = await db.files.toCollection().primaryKeys();
  for (const id of fileIds) {
    const f = await db.files.get(id);
    if (!f) continue;
    const doc = documents.find((d) => d.id === id);
    const ext = doc?.fileName.split('.').pop() || 'bin';
    const base = safeName(doc?.title ?? id);
    let name = `Documents/${base}.${ext}`;
    let i = 2;
    while (used.has(name.toLowerCase())) name = `Documents/${base} ${i++}.${ext}`;
    used.add(name.toLowerCase());
    fileNames[id] = name;
    fileEntries.push({ name, data: f.blob });
  }

  const memoImages: Record<string, string> = {};
  const imageEntries: ZipEntry[] = [];
  for (const m of memos) {
    if (m.image) {
      const name = `Images/${m.id}.jpg`;
      memoImages[m.id] = name;
      imageEntries.push({ name, data: m.image });
    }
  }

  // Répartition en parties de 200 Mo maximum.
  const groups: ZipEntry[][] = [[]];
  let size = 0;
  for (const e of [...imageEntries, ...fileEntries]) {
    if (size + e.data.size > PART_LIMIT && groups[groups.length - 1].length) { groups.push([]); size = 0; }
    groups[groups.length - 1].push(e);
    size += e.data.size;
  }

  const stamp = new Date().toISOString().slice(0, 10);
  const total = groups.length;
  const manifest = {
    format: 'sdis-pocket-web', version: 2, exportedAt: new Date().toISOString(), parts: total,
    documents, texts, annotations, folders, categories, decks, cards, questions, sessions,
    memos: memos.map(({ image: _image, ...m }) => m), memoImages,
    settings: settings.filter((s) => s.key !== 'lockCredential' && !(s.value instanceof Blob)), fileNames
  };
  const readme =
    `Sauvegarde SDIS Pocket du ${new Date().toLocaleString('fr-FR')} — ${total} fichier(s) .zip au total.\n\n` +
    `Documents/ : vos fichiers. ${MANIFEST} : dossiers, catégories, favoris, annotations, révisions, fiches, progression.\n` +
    `Restauration : SDIS Pocket › Profil › Restaurer une sauvegarde, en sélectionnant TOUS les fichiers .zip de cette sauvegarde.\n` +
    `Attention : ces fichiers contiennent vos documents en clair. Conservez-les en lieu sûr.\n`;

  const parts: BackupPart[] = [];
  const allCount = groups.reduce((a, g) => a + g.length, 0);
  let doneBefore = 0;
  for (let p = 0; p < total; p++) {
    const entries: ZipEntry[] = [...groups[p]];
    if (p === 0) {
      entries.unshift(
        { name: MANIFEST, data: new Blob([JSON.stringify(manifest)], { type: 'application/json' }) },
        { name: 'LISEZ-MOI.txt', data: new Blob([readme], { type: 'text/plain' }) }
      );
    }
    const blob = await buildZip(entries, (d) => onProgress?.('Préparation de la sauvegarde', Math.min(allCount, doneBefore + d), allCount));
    doneBefore += groups[p].length;
    const suffix = total > 1 ? `-partie-${p + 1}-sur-${total}` : '';
    parts.push({ name: `SDIS-Pocket-sauvegarde-${stamp}${suffix}.zip`, blob });
  }
  return parts;
}

export async function restoreBackup(files: File[]): Promise<string> {
  // Fusionne le contenu de toutes les parties sélectionnées.
  const entries = new Map<string, Blob>();
  for (const f of files) for (const [k, v] of await readZip(f)) entries.set(k, v);
  const manifestBlob = entries.get(MANIFEST);
  if (!manifestBlob) throw new Error('Sélectionnez au moins la partie 1 de la sauvegarde (elle contient le fichier sdis-pocket.json).');
  const m = JSON.parse(await manifestBlob.text());

  const existing = new Set(await db.documents.toCollection().primaryKeys());
  let docs = 0;
  const missing: string[] = [];

  await db.folders.bulkPut(m.folders ?? []);
  await db.categories.bulkPut(m.categories ?? []);
  for (const d of m.documents ?? []) {
    if (existing.has(d.id)) continue;
    const name = m.fileNames?.[d.id];
    const blob = name ? entries.get(name) : undefined;
    if (name && !blob) { missing.push(d.title); continue; }
    if (blob) await db.files.put({ id: d.id, blob: new Blob([blob], { type: d.mimeType || '' }) });
    await db.documents.put(d);
    docs++;
  }
  const present = new Set(await db.documents.toCollection().primaryKeys());
  await db.texts.bulkPut((m.texts ?? []).filter((t: { id: string }) => present.has(t.id)));
  await db.annotations.bulkPut(m.annotations ?? []);
  await db.decks.bulkPut(m.decks ?? []);
  await db.cards.bulkPut(m.cards ?? []);
  await db.questions.bulkPut(m.questions ?? []);
  await db.sessions.bulkPut(m.sessions ?? []);
  for (const memo of (m.memos ?? []) as Memo[]) {
    const img = m.memoImages?.[memo.id];
    const blob = img ? entries.get(img) : undefined;
    await db.memos.put({ ...memo, image: blob ? new Blob([blob], { type: 'image/jpeg' }) : undefined });
  }
  for (const s of m.settings ?? []) if (!(await db.settings.get(s.key))) await db.settings.put(s);

  let msg = `${docs} document(s) restauré(s), révisions et fiches fusionnées`;
  if (missing.length) msg += ` · ${missing.length} document(s) manquant(s) : sélectionnez toutes les parties de la sauvegarde`;
  return msg;
}

export async function eraseAll() {
  await Promise.all(db.tables.map((t) => t.clear()));
}
