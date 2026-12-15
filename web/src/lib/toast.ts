// Petites notifications éphémères (« toasts »).
type Listener = (t: { id: number; message: string; tone: 'ok' | 'warn' | 'error' } | null) => void;
let listener: Listener | null = null;
let counter = 0;

export const onToast = (l: Listener) => { listener = l; };

export function toast(message: string, tone: 'ok' | 'warn' | 'error' = 'ok') {
  const id = ++counter;
  listener?.({ id, message, tone });
  setTimeout(() => { if (counter === id) listener?.(null); }, 2800);
}
