// Base de données locale (IndexedDB via Dexie).
// Toutes les données restent dans le navigateur de l'appareil : aucun serveur.

import Dexie, { type EntityTable } from 'dexie';

export type DocStatus = 'inForce' | 'toCheck' | 'archived' | 'replaced';
export type DocKind = 'pdf' | 'image' | 'text' | 'word' | 'excel' | 'powerpoint' | 'video' | 'link' | 'other';
export type IndexState = 'pending' | 'indexed' | 'noText' | 'failed';
export type ContentStatus = 'generated' | 'validated' | 'modified' | 'archived';
export type ContentOrigin = 'manual' | 'extraction';

export interface LibraryDocument {
  id: string;
  title: string;
  description: string;
  keywords: string;            // séparés par des virgules
  reference: string;           // n° de note de service, etc.
  version: string;
  publishedAt?: number;        // date de publication (timestamp)
  importedAt: number;
  lastOpenedAt?: number;
  openCount: number;
  lastPage: number;            // 1 = première page
  status: DocStatus;
  isFavorite: boolean;
  notes: string;               // annotations personnelles
  kind: DocKind;
  mimeType: string;
  fileName: string;
  size: number;
  url?: string;                // pour les liens Internet
  pageCount: number;
  folderId?: string;
  categoryId?: string;
  previousVersionId?: string;
  indexState: IndexState;
  usedOCR: boolean;
}

export interface StoredFile { id: string; blob: Blob }
export interface PageText { id: string; pages: string[] }

export interface Annotation {
  id: string;
  docId: string;
  page: number;
  type: 'highlight' | 'underline' | 'note';
  color: string;
  rects: { x: number; y: number; w: number; h: number }[]; // coordonnées relatives (0-1)
  text: string;          // texte surligné ou contenu de la note
  createdAt: number;
}

export interface Folder { id: string; name: string; color: string; icon: string; parentId?: string; createdAt: number }
export interface Category { id: string; name: string; color: string; icon: string; parentId?: string; order: number }

export interface Deck {
  id: string; title: string; summary: string; color: string; icon: string;
  createdAt: number; sourceDocId?: string; sheet: string;
}

export interface Card {
  id: string; deckId: string; front: string; back: string;
  sourceRef: string; sourceExcerpt: string; sourceDocId?: string; sourcePage?: number;
  status: ContentStatus; origin: ContentOrigin; createdAt: number;
  ease: number; interval: number; repetitions: number; lapses: number; due: number; lastReviewed?: number;
}

export type QuestionType = 'mcq' | 'truefalse';

export interface Question {
  id: string; deckId: string; type: QuestionType; prompt: string; choices: string[]; correct: number;
  explanation: string; sourceRef: string; sourceExcerpt: string; sourceDocId?: string; sourcePage?: number;
  status: ContentStatus; origin: ContentOrigin; createdAt: number;
  answered: number; correctCount: number; lastCorrect?: boolean; lastAnsweredAt?: number;
}

export interface Session {
  id: string; date: number; kind: 'flashcards' | 'quiz'; total: number; correct: number;
  duration: number; deckId?: string; title: string;
}

export interface Memo {
  id: string; title: string; body: string; color: string; pinned: boolean;
  createdAt: number; updatedAt: number; sourceDocId?: string; sourcePage?: number; image?: Blob;
}

export interface Setting { key: string; value: unknown }

export const db = new Dexie('sdis-pocket') as Dexie & {
  documents: EntityTable<LibraryDocument, 'id'>;
  files: EntityTable<StoredFile, 'id'>;
  texts: EntityTable<PageText, 'id'>;
  annotations: EntityTable<Annotation, 'id'>;
  folders: EntityTable<Folder, 'id'>;
  categories: EntityTable<Category, 'id'>;
  decks: EntityTable<Deck, 'id'>;
  cards: EntityTable<Card, 'id'>;
  questions: EntityTable<Question, 'id'>;
  sessions: EntityTable<Session, 'id'>;
  memos: EntityTable<Memo, 'id'>;
  settings: EntityTable<Setting, 'key'>;
};

db.version(1).stores({
  documents: 'id, title, folderId, categoryId, status, isFavorite, importedAt, lastOpenedAt, previousVersionId',
  files: 'id',
  texts: 'id',
  annotations: 'id, docId, [docId+page]',
  folders: 'id, parentId',
  categories: 'id, parentId, order',
  decks: 'id, createdAt, sourceDocId',
  cards: 'id, deckId, due, status',
  questions: 'id, deckId, status',
  sessions: 'id, date, deckId',
  memos: 'id, updatedAt, pinned',
  settings: 'key'
});

export const uid = () => crypto.randomUUID();

export async function getSetting<T>(key: string, fallback: T): Promise<T> {
  const row = await db.settings.get(key);
  return (row?.value as T) ?? fallback;
}

export async function setSetting(key: string, value: unknown) {
  await db.settings.put({ key, value });
}

export const STATUS_LABEL: Record<DocStatus, string> = {
  inForce: 'En vigueur', toCheck: 'À vérifier', archived: 'Archivé', replaced: 'Remplacé'
};
export const STATUS_COLOR: Record<DocStatus, string> = {
  inForce: '#2A9D8F', toCheck: '#E9A400', archived: '#6C757D', replaced: '#6A4C93'
};
export const CONTENT_STATUS_LABEL: Record<ContentStatus, string> = {
  generated: 'À vérifier', validated: 'Validé', modified: 'Modifié', archived: 'Archivé'
};

export function citation(doc: Pick<LibraryDocument, 'title' | 'version'>, page?: number) {
  let label = doc.title;
  if (doc.version) label += ` (${doc.version})`;
  if (page) label += ` — p. ${page}`;
  return label;
}
