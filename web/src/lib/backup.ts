// Sauvegarde complète (.zip) : documents + annotations + révisions + fiches + progression.
import { zip, unzip, strToU8, strFromU8 } from 'fflate';
import { db, type Memo } from '../db/db';
import { safeName } from './utils';

const pzip = (files: Record<string, Uint8Array>) =>
  new Promise<Uint8Array>((res, rej) => zip(files, { level: 0 }, (e, d) => (e ? rej(e) : res(d))));
const punzip = (data: Uint8Array) =>
  new Promise<Record<string, Uint8Array>>((res, rej) => unzip(data, (e, d) => (e ? rej(e) : res(d))));

export async function exportBackup(): Promise<Blob> {
  const [documents, texts, annotations, folders, categories, decks, cards, questions, sessions, memos, settings, files] = await Promise.all([
    db.documents.toArray(), db.texts.toArray(), db.annotations.toArray(), db.folders.toArray(), db.categories.toArray(),
    db.decks.toArray(), db.cards.toArray(), db.questions.toArray(), db.sessions.toArray(), db.memos.toArray(),
    db.settings.toArray(), db.files.toArray()
  ]);
  const out: Record<string, Uint8Array> = {};
  const used = new Set<string>();
  const fileNames: Record<string, string> = {};
  for (const f of files) {
    const doc = documents.find((d) => d.id === f.id);
    const ext = doc?.fileName.split('.').pop() || 'bin';
    let name = `Documents/${safeName(doc?.title ?? f.id)}.${ext}`;
    let i = 2;
    while (used.has(name.toLowerCase())) name = `Documents/${safeName(doc?.title ?? f.id)} ${i++}.${ext}`;
    used.add(name.toLowerCase());
    fileNames[f.id] = name;
    out[name] = new Uint8Array(await f.blob.arrayBuffer());
  }
  const memoImages: Record<string, string> = {};
  for (const m of memos) {
    if (m.image) {
      const name = `Images/${m.id}.jpg`;
      out[name] = new Uint8Array(await m.image.arrayBuffer());
      memoImages[m.id] = name;
    }
  }
  const manifest = {
    format: 'sdis-pocket-web', version: 1, exportedAt: new Date().toISOString(),
    documents, texts, annotations, folders, categories, decks, cards, questions, sessions,
    memos: memos.map(({ image: _image, ...m }) => m), memoImages,
    settings: settings.filter((s) => s.key !== 'lockCredential'), fileNames
  };
  out['sdis-pocket.json'] = strToU8(JSON.stringify(manifest));
  out['LISEZ-MOI.txt'] = strToU8(
    `Sauvegarde SDIS Pocket du ${new Date().toLocaleString('fr-FR')}\n\n` +
    `Documents/ : vos fichiers. sdis-pocket.json : dossiers, catégories, favoris, annotations, révisions, fiches, progression.\n` +
    `Restauration : SDIS Pocket › Profil › Restaurer une sauvegarde.\n` +
    `Attention : ce fichier contient vos documents en clair. Conservez-le en lieu sûr.\n`
  );
  const data = await pzip(out);
  return new Blob([data as BlobPart], { type: 'application/zip' });
}

export async function restoreBackup(file: File): Promise<string> {
  const entries = await punzip(new Uint8Array(await file.arrayBuffer()));
  const raw = entries['sdis-pocket.json'];
  if (!raw) throw new Error('Fichier de sauvegarde invalide');
  const m = JSON.parse(strFromU8(raw));
  const existing = new Set((await db.documents.toArray()).map((d) => d.id));
  let docs = 0;
  await db.transaction('rw', [db.documents, db.files, db.texts, db.annotations, db.folders, db.categories, db.decks, db.cards, db.questions, db.sessions, db.memos, db.settings], async () => {
    await db.folders.bulkPut(m.folders ?? []);
    await db.categories.bulkPut(m.categories ?? []);
    for (const d of m.documents ?? []) {
      if (existing.has(d.id)) continue;
      const name = m.fileNames?.[d.id];
      if (name && entries[name]) await db.files.put({ id: d.id, blob: new Blob([entries[name] as BlobPart], { type: d.mimeType || '' }) });
      await db.documents.put(d);
      docs++;
    }
    await db.texts.bulkPut(m.texts ?? []);
    await db.annotations.bulkPut(m.annotations ?? []);
    await db.decks.bulkPut(m.decks ?? []);
    await db.cards.bulkPut(m.cards ?? []);
    await db.questions.bulkPut(m.questions ?? []);
    await db.sessions.bulkPut(m.sessions ?? []);
    for (const memo of (m.memos ?? []) as Memo[]) {
      const img = m.memoImages?.[memo.id];
      await db.memos.put({ ...memo, image: img && entries[img] ? new Blob([entries[img] as BlobPart], { type: 'image/jpeg' }) : undefined });
    }
    for (const s of m.settings ?? []) if (!(await db.settings.get(s.key))) await db.settings.put(s);
  });
  return `${docs} document(s) restauré(s), révisions et fiches fusionnées`;
}

export async function eraseAll() {
  await Promise.all(db.tables.map((t) => t.clear()));
}
