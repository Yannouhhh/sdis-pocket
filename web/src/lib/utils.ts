export const fmtSize = (bytes: number) => {
  if (bytes < 1024) return `${bytes} o`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} Ko`;
  if (bytes < 1024 * 1024 * 1024) return `${(bytes / 1024 / 1024).toFixed(1).replace('.', ',')} Mo`;
  return `${(bytes / 1024 / 1024 / 1024).toFixed(2).replace('.', ',')} Go`;
};

export const fmtDate = (ts?: number, withTime = false) =>
  ts ? new Date(ts).toLocaleDateString('fr-FR', withTime
    ? { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }
    : { day: 'numeric', month: 'short', year: 'numeric' }) : '—';

export const normalize = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

export const includesFolded = (haystack: string, needle: string) => normalize(haystack).includes(normalize(needle));

export function snippet(text: string, query: string, radius = 70): string | null {
  const n = normalize(text);
  const q = normalize(query.trim());
  if (!q) return null;
  const i = n.indexOf(q);
  if (i < 0) return null;
  // La normalisation conserve la longueur pour les caractères latins usuels.
  const start = Math.max(0, i - radius);
  const end = Math.min(text.length, i + q.length + radius);
  return (start > 0 ? '…' : '') + text.slice(start, end).replace(/\s+/g, ' ') + (end < text.length ? '…' : '');
}

export const haptic = (pattern: number | number[] = 10) => {
  try { navigator.vibrate?.(pattern); } catch { /* iOS : non supporté */ }
};

export const isStandalone = () =>
  window.matchMedia('(display-mode: standalone)').matches || (navigator as unknown as { standalone?: boolean }).standalone === true;

export const isIOS = () => /iPhone|iPad|iPod/.test(navigator.userAgent);

export function downloadBlob(blob: Blob, name: string) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 30_000);
}

/** Partage via la feuille de partage iOS si disponible, sinon téléchargement. */
export async function shareOrDownload(blob: Blob, name: string) {
  const file = new File([blob], name, { type: blob.type || 'application/octet-stream' });
  if (navigator.canShare?.({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: name });
      return;
    } catch (e) {
      if ((e as Error).name === 'AbortError') return;
    }
  }
  downloadBlob(blob, name);
}

export const safeName = (s: string) => s.replace(/[\\/:*?"<>|#%&]/g, '-').trim().slice(0, 120) || 'Document';

export const clamp = (v: number, a: number, b: number) => Math.min(b, Math.max(a, v));
