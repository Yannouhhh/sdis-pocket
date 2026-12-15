import { db, getSetting, setSetting, uid } from '../db/db';
import { newCardFields } from './srs';

export const DEFAULT_CATEGORIES: [string, string, string][] = [
  ['Notes de service', 'FileText', '#0B1A33'], ['Notes opérationnelles', 'FileCog', '#1B2C4C'],
  ['Fiches techniques', 'Wrench', '#1982C4'], ['Fiches réflexes', 'Zap', '#E4572E'],
  ['Règlement opérationnel', 'Landmark', '#0B1A33'], ['Règlement intérieur', 'Building2', '#6C757D'],
  ['GDO', 'BookMarked', '#C8102E'], ['GTO', 'Book', '#9E0B22'], ['Référentiels de formation', 'GraduationCap', '#2A9D8F'],
  ['SSUAP', 'HeartPulse', '#D7263D'], ['Incendie', 'Flame', '#E4572E'], ['Secours routier', 'Car', '#1982C4'],
  ['Risques chimiques et technologiques', 'Atom', '#6A4C93'], ['Risques électriques', 'Zap', '#E9A400'],
  ['Opérations diverses', 'LayoutGrid', '#2A9D8F'], ['Matériels et engins', 'Truck', '#C8102E'],
  ['Transmissions radio', 'RadioTower', '#1982C4'], ['Commandement', 'Users', '#0B1A33'],
  ['Sécurité des intervenants', 'ShieldCheck', '#E9A400'], ['Formations et examens', 'ListChecks', '#2A9D8F']
];

export async function seedIfNeeded() {
  if (await getSetting('seeded', false)) return;
  if ((await db.categories.count()) === 0) {
    await db.categories.bulkAdd(DEFAULT_CATEGORIES.map(([name, icon, color], order) => ({ id: uid(), name, icon, color, order })));
  }
  if ((await db.decks.count()) === 0) {
    const deckId = uid();
    await db.decks.add({
      id: deckId, title: 'Démo — Prise en main de SDIS Pocket', color: '#0B1A33', icon: 'Sparkles', createdAt: Date.now(), sheet: '',
      summary: "Paquet de démonstration (aide à l'utilisation, aucun contenu opérationnel). Vous pouvez le supprimer."
    });
    const cards: [string, string][] = [
      ['Comment importer un document ?', 'Bibliothèque › bouton + › Importer des fichiers (PDF, Word, Excel, images, vidéos…).'],
      ['Comment scanner un document papier ?', 'Bibliothèque › + › Scanner : prenez les pages en photo, le texte est reconnu sur l’appareil.'],
      ['Où sont stockés mes documents ?', 'Uniquement dans cet appareil (stockage de l’application). Rien n’est envoyé sur Internet.'],
      ['Comment créer des révisions depuis un document ?', 'Ouvrez le document › Révisions › Générer. Vérifiez ensuite chaque carte.']
    ];
    await db.cards.bulkAdd(cards.map(([front, back]) => ({
      id: uid(), deckId, front, back, sourceRef: 'Aide SDIS Pocket', sourceExcerpt: '', status: 'validated' as const,
      origin: 'manual' as const, createdAt: Date.now(), ...newCardFields()
    })));
    await db.questions.add({
      id: uid(), deckId, type: 'mcq', prompt: 'Où SDIS Pocket stocke-t-il vos documents ?',
      choices: ['Sur un serveur du SDIS', 'Uniquement sur cet appareil', 'Sur GitHub', 'Chez un prestataire d’IA'], correct: 1,
      explanation: 'Tout reste dans le stockage local de l’application. Pensez à exporter des sauvegardes.', sourceRef: 'Aide SDIS Pocket',
      sourceExcerpt: '', status: 'validated', origin: 'manual', createdAt: Date.now(), answered: 0, correctCount: 0
    });
  }
  await setSetting('seeded', true);
}
