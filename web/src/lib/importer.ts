// Importation des documents et indexation (texte + OCR) en local.
import { db, uid, type DocKind, type LibraryDocument } from '../db/db';
import { closePdf, openPdf, pageText, renderPageToCanvas } from './pdf';
import { recognize } from './ocr';

export const ACCEPT = [
  'application/pdf', 'image/*', 'text/plain', 'text/markdown', 'text/csv', 'video/*',
  '.doc', '.docx', '.xls', '.xlsx', '.ppt', '.pptx', '.pages', '.numbers', '.key', '.rtf', '.md', '.txt'
].join(',');

export function kindOf(file: { name: string; type: string }): DocKind {
  const ext = file.name.split('.').pop()?.toLowerCase() ?? '';
  if (file.type === 'application/pdf' || ext === 'pdf') return 'pdf';
  if (file.type.startsWith('image/') || ['jpg', 'jpeg', 'png', 'heic', 'heif', 'gif', 'webp'].includes(ext)) return 'image';
  if (file.type.startsWith('video/') || ['mp4', 'mov', 'm4v', 'webm'].includes(ext)) return 'video';
  if (['doc', 'docx', 'pages', 'rtf'].includes(ext)) return 'word';
  if (['xls', 'xlsx', 'numbers', 'csv'].includes(ext)) return ext === 'csv' ? 'text' : 'excel';
  if (['ppt', 'pptx', 'key'].includes(ext)) return 'powerpoint';
  if (file.type.startsWith('text/') || ['txt', 'md'].includes(ext)) return 'text';
  return 'other';
}

function baseDoc(partial: Partial<LibraryDocument> & Pick<LibraryDocument, 'title' | 'kind'>): LibraryDocument {
  return {
    id: uid(), description: '', keywords: '', reference: '', version: '', importedAt: Date.now(),
    openCount: 0, lastPage: 1, status: 'inForce', isFavorite: false, notes: '', mimeType: '',
    fileName: '', size: 0, pageCount: 0, indexState: 'pending', usedOCR: false, ...partial
  };
}

export interface ImportOptions { folderId?: string; categoryId?: string }

export async function importFiles(files: File[], opts: ImportOptions = {}): Promise<{ ok: LibraryDocument[]; failed: string[] }> {
  const ok: LibraryDocument[] = [];
  const failed: string[] = [];
  for (const file of files) {
    try {
      const kind = kindOf(file);
      const title = file.name.replace(/\.[^.]+$/, '');
      const doc = baseDoc({
        title, kind, mimeType: file.type, fileName: file.name, size: file.size,
        folderId: opts.folderId, categoryId: opts.categoryId,
        indexState: ['pdf', 'image', 'text', 'word'].includes(kind) ? 'pending' : 'noText'
      });
      await db.transaction('rw', db.documents, db.files, async () => {
        await db.documents.add(doc);
        await db.files.add({ id: doc.id, blob: file });
      });
      ok.push(doc);
    } catch {
      failed.push(file.name);
    }
  }
  // Indexation en arrière-plan, document par document.
  void (async () => { for (const d of ok) await indexDocument(d.id); })();
  return { ok, failed };
}

export async function addLink(url: string, title: string, opts: ImportOptions = {}) {
  const doc = baseDoc({ title: title || url, kind: 'link', url, indexState: 'noText', ...opts });
  await db.documents.add(doc);
  return doc;
}

/**
 * Réduit immédiatement une photo de l'appareil photo (souvent 24 à 48 mégapixels)
 * en JPEG de 2000 px maximum. Une seule photo est décodée à la fois et la mémoire
 * est libérée aussitôt : Safari ferme l'application si la mémoire déborde.
 */
export async function shrinkPhoto(file: Blob, maxSide = 2000): Promise<Blob> {
  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, maxSide / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(bitmap.width * scale);
  canvas.height = Math.round(bitmap.height * scale);
  const ctx = canvas.getContext('2d')!;
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  bitmap.close();
  const blob: Blob = await new Promise((resolve, reject) =>
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('Conversion impossible'))), 'image/jpeg', 0.72));
  canvas.width = 0; canvas.height = 0; // libère la mémoire du canvas (important sur iOS)
  return blob;
}

/** Assemble des photos déjà réduites (JPEG) en un PDF, page par page. */
export async function imagesToPdf(jpegs: Blob[]): Promise<Blob> {
  const { PDFDocument } = await import('pdf-lib');
  const pdf = await PDFDocument.create();
  for (const jpeg of jpegs) {
    const img = await pdf.embedJpg(await jpeg.arrayBuffer());
    const scale = Math.min(1, 595 / img.width); // largeur A4 en points
    const page = pdf.addPage([img.width * scale, img.height * scale]);
    page.drawImage(img, { x: 0, y: 0, width: img.width * scale, height: img.height * scale });
  }
  const bytes = await pdf.save();
  return new Blob([bytes as BlobPart], { type: 'application/pdf' });
}

export async function importScan(jpegs: Blob[], title: string, opts: ImportOptions = {}) {
  const blob = await imagesToPdf(jpegs);
  const file = new File([blob], `${title || 'Scan'}.pdf`, { type: 'application/pdf' });
  const result = await importFiles([file], opts);
  if (result.ok[0]) await db.documents.update(result.ok[0].id, { title: title || result.ok[0].title });
  return result.ok[0];
}

export interface IndexProgress { docId: string; page: number; total: number; ocr: boolean }
type ProgressListener = (p: IndexProgress | null) => void;
const progressListeners = new Set<ProgressListener>();
export const onIndexProgress = (l: ProgressListener) => { progressListeners.add(l); return () => { progressListeners.delete(l); }; };
const emit = (p: IndexProgress | null) => progressListeners.forEach((l) => l(p));

/** Extrait le texte d'un document (PDF.js, puis OCR pour les pages scannées). */
export async function indexDocument(docId: string, forceOCR = false) {
  const doc = await db.documents.get(docId);
  const file = await db.files.get(docId);
  if (!doc || !file) return;
  await db.documents.update(docId, { indexState: 'pending' });
  try {
    let pages: string[] = [];
    let usedOCR = false;
    let pageCount = doc.pageCount;

    if (doc.kind === 'pdf') {
      const pdf = await openPdf(file.blob);
      pageCount = pdf.numPages;
      await db.documents.update(docId, { pageCount });
      for (let p = 1; p <= pdf.numPages; p++) {
        emit({ docId, page: p, total: pdf.numPages, ocr: false });
        let text = await pageText(pdf, p);
        if (forceOCR || text.replace(/\s/g, '').length < 20) {
          emit({ docId, page: p, total: pdf.numPages, ocr: true });
          try {
            const canvas = await renderPageToCanvas(pdf, p, 1700);
            const ocr = await recognize(canvas);
            canvas.width = 0; canvas.height = 0;
            if (ocr.length > text.length) { text = ocr; usedOCR = true; }
          } catch { /* moteur OCR indisponible : on garde le texte natif */ }
        }
        pages.push(text);
      }
      await closePdf(pdf);
    } else if (doc.kind === 'image') {
      emit({ docId, page: 1, total: 1, ocr: true });
      pages = [await recognize(file.blob)];
      usedOCR = true;
      pageCount = 1;
    } else if (doc.kind === 'text') {
      pages = [await file.blob.text()];
      pageCount = 1;
    } else if (doc.kind === 'word' && doc.fileName.toLowerCase().endsWith('.docx')) {
      const mammoth = await import('mammoth');
      const result = await mammoth.extractRawText({ arrayBuffer: await file.blob.arrayBuffer() });
      pages = [result.value];
      pageCount = 1;
    }

    const hasText = pages.some((p) => p.trim().length > 0);
    await db.texts.put({ id: docId, pages });
    await db.documents.update(docId, { indexState: hasText ? 'indexed' : 'noText', usedOCR, pageCount });
  } catch (e) {
    console.error(e);
    await db.documents.update(docId, { indexState: 'failed' });
  } finally {
    emit(null);
  }
}

/** Reprend les indexations interrompues (fermeture de l'app pendant un OCR). */
export async function resumePendingIndexing() {
  const pending = await db.documents.filter((d) => d.indexState === 'pending').toArray();
  for (const d of pending) await indexDocument(d.id);
}

export async function deleteDocument(id: string) {
  await db.transaction('rw', [db.documents, db.files, db.texts, db.annotations], async () => {
    await db.documents.delete(id);
    await db.files.delete(id);
    await db.texts.delete(id);
    await db.annotations.where('docId').equals(id).delete();
    await db.documents.where('previousVersionId').equals(id).modify({ previousVersionId: undefined });
  });
}

export async function importNewVersion(oldId: string, file: File, version: string) {
  const old = await db.documents.get(oldId);
  if (!old) return;
  const { ok } = await importFiles([file], { folderId: old.folderId, categoryId: old.categoryId });
  const doc = ok[0];
  if (!doc) return;
  await db.documents.update(doc.id, {
    title: old.title, reference: old.reference, keywords: old.keywords, description: old.description,
    version, previousVersionId: old.id, isFavorite: old.isFavorite, status: 'inForce'
  });
  await db.documents.update(old.id, { status: 'replaced', isFavorite: false });
  return doc.id;
}
