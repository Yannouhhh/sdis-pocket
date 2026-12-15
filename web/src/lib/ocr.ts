// Reconnaissance de texte (OCR) avec Tesseract, exécutée localement.
// Le moteur est servi par l'application elle-même (dossier /ocr), sans CDN.
import { createWorker, type Worker } from 'tesseract.js';

let workerPromise: Promise<Worker> | null = null;

function base() {
  return new URL('./ocr/', document.baseURI).href;
}

export function getOcrWorker(): Promise<Worker> {
  if (!workerPromise) {
    workerPromise = createWorker('fra', 1, {
      workerPath: base() + 'worker.min.js',
      corePath: base(),
      langPath: base() + 'lang',
      workerBlobURL: false,
      gzip: true,
      cacheMethod: 'write'
    }).catch((error) => {
      workerPromise = null;
      throw error;
    });
  }
  return workerPromise;
}

export async function recognize(image: HTMLCanvasElement | Blob): Promise<string> {
  const worker = await getOcrWorker();
  const { data } = await worker.recognize(image);
  return data.text.replace(/[ \t]+/g, ' ').trim();
}

export async function terminateOcr() {
  if (workerPromise) {
    const worker = await workerPromise;
    await worker.terminate();
    workerPromise = null;
  }
}
