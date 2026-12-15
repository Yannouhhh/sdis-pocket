// Copie locale des fichiers OCR (Tesseract) et du worker PDF.js :
// l'application fonctionne sans appel à un CDN externe.
import { build } from 'esbuild';
import { cpSync, mkdirSync, existsSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const out = resolve(root, 'public/ocr');
mkdirSync(resolve(out, 'lang'), { recursive: true });

await build({
  entryPoints: [resolve(root, 'node_modules/tesseract.js/src/worker-script/browser/index.js')],
  bundle: true,
  minify: true,
  format: 'iife',
  platform: 'browser',
  define: { global: 'self', 'process.env.NODE_ENV': '"production"' },
  outfile: resolve(out, 'worker.min.js'),
  logLevel: 'warning',
});

for (const f of ['tesseract-core-lstm.wasm.js', 'tesseract-core-simd-lstm.wasm.js', 'tesseract-core-relaxedsimd-lstm.wasm.js']) {
  cpSync(resolve(root, 'node_modules/tesseract.js-core', f), resolve(out, f));
}
cpSync(resolve(root, 'node_modules/@tesseract.js-data/fra/4.0.0_best_int/fra.traineddata.gz'), resolve(out, 'lang/fra.traineddata.gz'));
console.log('OCR assets prêts', existsSync(resolve(out, 'worker.min.js')));
