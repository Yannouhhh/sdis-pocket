// PDF.js : rendu et extraction de texte, entièrement dans le navigateur.
import * as pdfjs from 'pdfjs-dist';
import workerUrl from 'pdfjs-dist/build/pdf.worker.min.mjs?url';

pdfjs.GlobalWorkerOptions.workerSrc = workerUrl;

export { pdfjs };
export type PDFDocumentProxy = pdfjs.PDFDocumentProxy;

export async function openPdf(data: ArrayBuffer | Blob): Promise<pdfjs.PDFDocumentProxy> {
  const buffer = data instanceof Blob ? await data.arrayBuffer() : data;
  return pdfjs.getDocument({ data: new Uint8Array(buffer) }).promise;
}

export async function pageText(pdf: pdfjs.PDFDocumentProxy, pageNumber: number): Promise<string> {
  const page = await pdf.getPage(pageNumber);
  const content = await page.getTextContent();
  let text = '';
  let lastY: number | null = null;
  for (const item of content.items) {
    if (!('str' in item)) continue;
    const y = item.transform[5];
    if (lastY !== null && Math.abs(y - lastY) > 2) text += '\n';
    else if (text && !text.endsWith(' ') && !text.endsWith('\n')) text += ' ';
    text += item.str;
    if (item.hasEOL) text += '\n';
    lastY = y;
  }
  return text.replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
}

/** Rend une page dans un canvas (pour l'affichage, l'OCR ou une miniature). */
export async function renderPageToCanvas(pdf: pdfjs.PDFDocumentProxy, pageNumber: number, width: number): Promise<HTMLCanvasElement> {
  const page = await pdf.getPage(pageNumber);
  const base = page.getViewport({ scale: 1 });
  const scale = width / base.width;
  const viewport = page.getViewport({ scale });
  const canvas = document.createElement('canvas');
  canvas.width = Math.floor(viewport.width);
  canvas.height = Math.floor(viewport.height);
  const ctx = canvas.getContext('2d')!;
  await page.render({ canvasContext: ctx, viewport, canvas }).promise;
  return canvas;
}

/** Libère la mémoire et le worker associés à un PDF ouvert. */
export async function closePdf(pdf: pdfjs.PDFDocumentProxy | null | undefined) {
  try { await pdf?.loadingTask.destroy(); } catch { /* déjà fermé */ }
}
