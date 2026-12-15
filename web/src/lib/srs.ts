// Répétition espacée (SM-2 simplifié, comme Anki).
import type { Card } from '../db/db';

export type Grade = 0 | 1 | 2 | 3; // À revoir, Difficile, Bien, Facile
export const GRADES: { g: Grade; label: string; color: string }[] = [
  { g: 0, label: 'À revoir', color: '#C8102E' },
  { g: 1, label: 'Difficile', color: '#E4572E' },
  { g: 2, label: 'Bien', color: '#2A9D8F' },
  { g: 3, label: 'Facile', color: '#1982C4' }
];

const DAY = 86_400_000;
const startOfDay = (t: number) => { const d = new Date(t); d.setHours(0, 0, 0, 0); return d.getTime(); };

export function nextInterval(card: Card, g: Grade): number {
  if (g === 0) return 0;
  if (g === 1) return Math.max(1, Math.round(Math.max(card.interval, 1) * 1.2));
  if (g === 2) return card.repetitions === 0 ? 1 : card.repetitions === 1 ? 3 : Math.max(card.interval + 1, Math.round(card.interval * card.ease));
  return card.repetitions === 0 ? 4 : Math.max(card.interval + 2, Math.round(Math.max(card.interval, 1) * Math.min(3, card.ease + 0.15) * 1.3));
}

export function applyGrade(card: Card, g: Grade, now = Date.now()): Partial<Card> {
  if (g === 0) {
    return { repetitions: 0, lapses: card.lapses + 1, interval: 0, ease: Math.max(1.3, card.ease - 0.2), due: now + 10 * 60_000, lastReviewed: now };
  }
  const interval = Math.min(365, nextInterval(card, g));
  const ease = g === 1 ? Math.max(1.3, card.ease - 0.15) : g === 3 ? Math.min(3, card.ease + 0.15) : card.ease;
  return { interval, ease, repetitions: card.repetitions + 1, due: startOfDay(now) + interval * DAY, lastReviewed: now };
}

export const previewLabel = (card: Card, g: Grade) => (g === 0 ? '10 min' : `${Math.min(365, nextInterval(card, g))} j`);

export const newCardFields = () => ({ ease: 2.5, interval: 0, repetitions: 0, lapses: 0, due: Date.now() });
