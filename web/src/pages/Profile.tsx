// Profil : identité et SDIS, progression, objectifs, réglages, sécurité, rappels, sauvegarde.
import { useEffect, useMemo, useRef, useState } from 'react';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db, setSetting } from '../db/db';
import { biometricAvailable, disableLock, enableLock } from '../lib/lock';
import { eraseAll, exportBackup, restoreBackup, type BackupPart } from '../lib/backup';
import { reminderIcs } from '../lib/ics';
import { seedIfNeeded } from '../lib/seed';
import { fmtSize, isIOS, isStandalone, shareOrDownload } from '../lib/utils';
import { toast } from '../lib/toast';
import { ask, Btn, Field, Glass, PageHeader, Sheet, StatTile, Toggle } from '../components/ui';
import { CategoryManager } from '../components/docs';

const DAY = 86_400_000;
const useSetting = <T,>(key: string, fallback: T) => (useLiveQuery(() => db.settings.get(key), [key])?.value as T | undefined) ?? fallback;

export default function Profile() {
  const name = useSetting('userName', '');
  const grade = useSetting('userGrade', '');
  const sdis = useSetting('sdisName', '');
  const logo = useSetting<Blob | null>('logo', null);
  const theme = useSetting('theme', 'auto');
  const goal = useSetting('dailyGoal', 20);
  const lockEnabled = useSetting('lockEnabled', false);
  const reminder = useSetting('reminderTime', '19:00');
  const sessions = useLiveQuery(() => db.sessions.orderBy('date').reverse().toArray(), []) ?? [];
  const docs = useLiveQuery(() => db.documents.toArray(), []) ?? [];
  const cards = useLiveQuery(() => db.cards.toArray(), []) ?? [];
  const decks = useLiveQuery(() => db.decks.toArray(), []) ?? [];
  const questions = useLiveQuery(() => db.questions.toArray(), []) ?? [];
  const [bio, setBio] = useState(false);
  const [storage, setStorage] = useState<{ usage: number; quota: number; persisted: boolean } | null>(null);
  const [busy, setBusy] = useState('');
  const [progress, setProgress] = useState('');
  const [parts, setParts] = useState<BackupPart[] | null>(null);
  const [savedParts, setSavedParts] = useState<Set<number>>(new Set());
  const [history, setHistory] = useState(false);
  const [cats, setCats] = useState(false);
  const restoreInput = useRef<HTMLInputElement>(null);
  const logoUrl = useMemo(() => (logo ? URL.createObjectURL(logo) : null), [logo]);

  useEffect(() => {
    void biometricAvailable().then(setBio);
    (async () => {
      const est = await navigator.storage?.estimate?.();
      const persisted = (await navigator.storage?.persisted?.()) ?? false;
      if (est) setStorage({ usage: est.usage ?? 0, quota: est.quota ?? 0, persisted });
    })();
  }, [docs.length]);

  const quiz = sessions.filter((s) => s.kind === 'quiz');
  const totalQ = quiz.reduce((a, s) => a + s.total, 0);
  const rate = totalQ ? Math.round((quiz.reduce((a, s) => a + s.correct, 0) / totalQ) * 100) : 0;
  const mastered = cards.filter((c) => c.interval >= 21 && c.status !== 'archived').length;
  const days = useMemo(() => {
    const today = new Date(); today.setHours(0, 0, 0, 0);
    return Array.from({ length: 14 }, (_, k) => {
      const start = today.getTime() - (13 - k) * DAY;
      return { start, n: sessions.filter((s) => s.date >= start && s.date < start + DAY).reduce((a, s) => a + s.total, 0) };
    });
  }, [sessions]);
  const max = Math.max(goal, ...days.map((d) => d.n), 1);
  const weak = decks.map((d) => {
    const qs = questions.filter((q) => q.deckId === d.id && q.answered > 0);
    const total = qs.reduce((a, q) => a + q.answered, 0);
    return { d, total, rate: total ? qs.reduce((a, q) => a + q.correctCount, 0) / total : 1 };
  }).filter((x) => x.total >= 3).sort((a, b) => a.rate - b.rate).slice(0, 3);
  const strong = decks.filter((d) => {
    const dc = cards.filter((c) => c.deckId === d.id && c.status !== 'archived');
    return dc.length >= 3 && dc.filter((c) => c.interval >= 21).length / dc.length >= 0.8;
  });

  const toggleLock = async (v: boolean) => {
    try {
      if (v) { if (await enableLock()) toast('Verrouillage activé'); }
      else { await disableLock(); toast('Verrouillage désactivé'); }
    } catch { toast('Activation annulée ou impossible', 'warn'); }
  };

  const pickLogo = () => {
    const i = document.createElement('input');
    i.type = 'file'; i.accept = 'image/*';
    i.onchange = async () => {
      const f = i.files?.[0]; if (!f) return;
      const bmp = await createImageBitmap(f);
      const s = Math.min(1, 400 / Math.max(bmp.width, bmp.height));
      const c = document.createElement('canvas'); c.width = bmp.width * s; c.height = bmp.height * s;
      c.getContext('2d')!.drawImage(bmp, 0, 0, c.width, c.height);
      c.toBlob(async (b) => { if (b) { await setSetting('logo', b); toast('Logo mis à jour'); } }, 'image/png');
    };
    i.click();
  };

  // Étape 1 : préparation (sans charger les documents en mémoire).
  const doExport = async () => {
    setBusy('export');
    setSavedParts(new Set());
    try {
      const result = await exportBackup((step, done, total) => setProgress(`${step}… ${done}/${total}`));
      setParts(result);
    } catch (e) {
      toast((e as Error).message || "Échec de l'export", 'error');
    }
    setProgress('');
    setBusy('');
  };

  // Étape 2 : enregistrement de chaque fichier par un geste de l'utilisateur (exigé par iOS).
  const savePart = async (i: number) => {
    if (!parts) return;
    await shareOrDownload(parts[i].blob, parts[i].name);
    const next = new Set(savedParts).add(i);
    setSavedParts(next);
    if (next.size === parts.length) await setSetting('lastBackup', Date.now());
  };

  const doRestore = async (files: FileList | null) => {
    if (!files?.length) return;
    setBusy('restore');
    try { toast(await restoreBackup(Array.from(files))); } catch (e) { toast((e as Error).message || 'Fichier de sauvegarde invalide', 'error'); }
    setBusy('');
  };

  const lastBackup = useSetting<number | null>('lastBackup', null);

  return (
    <>
      <PageHeader title="Profil" />
      <main className="pb-tabbar mx-auto max-w-3xl px-4 pt-3">
        {!isStandalone() && (
          <Glass className="mb-4 p-4" tint="#C8102E">
            <div className="mb-1 flex items-center gap-2 font-bold"><L.Smartphone size={18} className="text-fire" /> Installer l'application</div>
            <p className="text-sm opacity-75">{isIOS()
              ? 'Dans Safari : touchez le bouton Partager, puis « Sur l’écran d’accueil ». L’app s’ouvrira en plein écran, comme une app classique, et fonctionnera hors connexion.'
              : 'Utilisez le menu de votre navigateur : « Installer l’application » ou « Ajouter à l’écran d’accueil ».'}</p>
          </Glass>
        )}

        <Section title="Mon profil">
          <div className="mb-4 flex items-center gap-3">
            <button onClick={pickLogo} className="relative shrink-0" aria-label="Logo du SDIS">
              {logoUrl ? <img src={logoUrl} alt="" className="h-16 w-16 rounded-2xl bg-white object-contain p-1 shadow" /> :
                <div className="flex h-16 w-16 items-center justify-center rounded-2xl bg-gradient-to-br from-fire-soft to-fire-deep text-white"><L.Flame size={30} /></div>}
              <span className="absolute -right-1 -bottom-1 rounded-full bg-night p-1 text-white"><L.Camera size={12} /></span>
            </button>
            <div className="flex-1 space-y-2">
              <SettingInput k="userName" value={name} placeholder="Prénom" className="py-2" />
              <SettingInput k="userGrade" value={grade} placeholder="Grade / fonction" className="py-2" />
            </div>
          </div>
          <Field label="Nom du SDIS"><SettingInput k="sdisName" value={sdis} placeholder="Ex. SDIS 78" /></Field>
          {logo && <button onClick={() => setSetting('logo', null)} className="text-sm text-red-600">Retirer le logo</button>}
        </Section>

        <h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wide opacity-55">Ma progression</h2>
        <div className="mb-3 grid grid-cols-2 gap-2.5">
          <StatTile value={String(docs.filter((d) => d.openCount > 0).length)} label="documents consultés" icon={<L.Eye size={20} />} color="#0B1A33" />
          <StatTile value={String(quiz.length)} label="quiz réalisés" icon={<L.ListChecks size={20} />} color="#C8102E" />
          <StatTile value={`${rate} %`} label="bonnes réponses" icon={<L.Target size={20} />} color="#2A9D8F" />
          <StatTile value={String(mastered)} label="cartes maîtrisées" icon={<L.BadgeCheck size={20} />} color="#1982C4" />
        </div>
        <Section title="">
          <div className="mb-2 text-sm font-semibold">Activité sur 14 jours <span className="font-normal opacity-50">(éléments révisés)</span></div>
          <div className="relative flex h-36 items-end gap-1.5">
            <div className="absolute inset-x-0 border-t border-dashed border-night/30 dark:border-white/30" style={{ bottom: `${(goal / max) * 100}%` }}>
              <span className="absolute -top-4 right-0 text-[10px] opacity-50">objectif {goal}</span>
            </div>
            {days.map((d) => (
              <div key={d.start} className="flex flex-1 flex-col items-center gap-1">
                <div className="w-full rounded-t-md bg-gradient-to-t from-fire-deep to-fire-soft" style={{ height: `${(d.n / max) * 112}px`, minHeight: d.n ? 3 : 0 }} title={`${d.n}`} />
                <span className="text-[9px] opacity-45">{new Date(d.start).getDate()}</span>
              </div>
            ))}
          </div>
          {weak.length > 0 && (
            <div className="mt-4">
              <div className="mb-1 text-sm font-semibold">Thèmes à approfondir</div>
              {weak.map(({ d, rate: r }) => <div key={d.id} className="flex py-1 text-sm"><span className="flex-1 truncate">{d.title}</span><span className={`font-bold ${r < 0.6 ? 'text-fire' : 'text-warn'}`}>{Math.round(r * 100)} %</span></div>)}
            </div>
          )}
          {strong.length > 0 && (
            <div className="mt-3">
              <div className="mb-1 text-sm font-semibold">Compétences acquises</div>
              {strong.map((d) => <div key={d.id} className="flex items-center gap-1.5 py-1 text-sm"><L.BadgeCheck size={15} className="text-ok" />{d.title}</div>)}
            </div>
          )}
          <button onClick={() => setHistory(true)} className="mt-3 flex items-center gap-2 text-sm font-semibold text-fire"><L.History size={16} /> Historique des résultats ({sessions.length})</button>
        </Section>

        <Section title="Objectif de révision">
          <Field label={`Objectif quotidien : ${goal} éléments`}>
            <input type="range" min={5} max={200} step={5} value={goal} onChange={(e) => setSetting('dailyGoal', Number(e.target.value))} className="w-full accent-fire" />
          </Field>
          <div className="text-sm opacity-70">Aujourd'hui : {days[13].n} / {goal}</div>
        </Section>

        <Section title="Apparence">
          <div className="mb-2 grid grid-cols-3 gap-1 rounded-2xl bg-black/5 p-1 dark:bg-white/8">
            {[['auto', 'Automatique'], ['light', 'Clair'], ['dark', 'Sombre']].map(([k, l]) => (
              <button key={k} onClick={() => setSetting('theme', k)} className={`rounded-xl py-2 text-sm font-semibold ${theme === k ? 'bg-white shadow dark:bg-white/15' : 'opacity-60'}`}>{l}</button>
            ))}
          </div>
          <button onClick={() => setCats(true)} className="flex w-full items-center gap-3 py-3 text-left"><L.Tags size={20} className="text-fire" /><span className="flex-1">Gérer les catégories</span><L.ChevronRight size={18} className="opacity-30" /></button>
        </Section>

        <Section title="Sécurité">
          <Toggle checked={lockEnabled} onChange={toggleLock} disabled={!bio} label="Verrouiller avec Face ID" icon={<L.ScanFace size={20} />} />
          <p className="text-xs opacity-55">{bio
            ? "L'application demande Face ID (ou le code de l'iPhone) à l'ouverture et après 30 s en arrière-plan. Vos données restent dans le stockage de l'app, protégé par le chiffrement de l'iPhone."
            : "Face ID n'est pas disponible dans ce navigateur. Installez l'app sur l'écran d'accueil depuis Safari pour l'activer."}</p>
        </Section>

        <Section title="Rappels de révision">
          <div className="flex items-center gap-3">
            <input type="time" className="field w-32" value={reminder} onChange={(e) => setSetting('reminderTime', e.target.value)} />
            <Btn variant="night" className="flex-1" onClick={() => { const [h, m] = reminder.split(':').map(Number); void shareOrDownload(reminderIcs(h, m), 'rappel-revision-sdis-pocket.ics'); }}>
              <L.CalendarPlus size={18} /> Ajouter au Calendrier
            </Btn>
          </div>
          <p className="mt-2 text-xs opacity-55">Une application web ne peut pas programmer de notifications sans serveur. Ce bouton crée un rendez-vous quotidien avec alerte dans le Calendrier de l'iPhone : ouvrez le fichier, puis touchez « Ajouter ».</p>
        </Section>

        <Section title="Données et sauvegarde">
          {storage && (
            <div className="mb-3 text-sm">
              <div className="flex justify-between"><span className="opacity-70">Espace utilisé</span><span className="font-semibold">{fmtSize(storage.usage)}{storage.quota ? ` / ${fmtSize(storage.quota)}` : ''}</span></div>
              <div className="flex justify-between"><span className="opacity-70">Stockage persistant</span><span className="font-semibold">{storage.persisted ? 'Oui' : 'Non garanti'}</span></div>
              <div className="flex justify-between"><span className="opacity-70">Dernière sauvegarde</span><span className="font-semibold">{lastBackup ? new Date(lastBackup).toLocaleDateString('fr-FR') : 'Jamais'}</span></div>
            </div>
          )}
          <div className="grid gap-2">
            <Btn onClick={doExport} disabled={!!busy}>{busy === 'export' ? <L.LoaderCircle className="animate-spin" size={18} /> : <L.Download size={18} />} {busy === 'export' ? 'Préparation…' : 'Exporter une sauvegarde complète'}</Btn>
            {progress && <p className="text-center text-xs opacity-70">{progress}</p>}
            <Btn variant="secondary" onClick={() => restoreInput.current?.click()} disabled={!!busy}><L.ArchiveRestore size={18} /> Restaurer une sauvegarde</Btn>
          </div>
          <input ref={restoreInput} type="file" multiple accept=".zip,application/zip" className="hidden" onChange={(e) => { void doRestore(e.target.files); e.target.value = ''; }} />
          <p className="mt-2 text-xs opacity-55">Tout est stocké uniquement sur cet appareil. Exportez régulièrement une sauvegarde (fichier .zip) dans l'app Fichiers : supprimer l'app de l'écran d'accueil ou effacer les données de Safari efface aussi vos documents.</p>
          <button onClick={async () => {
            if (await ask('Effacer toutes les données ?', { message: 'Documents, annotations, révisions, fiches et progression seront supprimés de cet appareil. Exportez une sauvegarde avant.', confirm: 'Tout effacer', danger: true })) {
              await eraseAll(); await seedIfNeeded(); toast('Données effacées');
            }
          }} className="mt-4 flex items-center gap-2 text-sm font-semibold text-red-600"><L.Trash2 size={16} /> Effacer toutes les données</button>
        </Section>

        <Section title="Confidentialité et IA">
          <ul className="space-y-1.5 text-sm opacity-75">
            <li className="flex gap-2"><L.Lock size={16} className="mt-0.5 shrink-0 text-ok" /> Aucun document n'est transmis à un serveur : l'application fonctionne entièrement sur l'appareil, même hors connexion.</li>
            <li className="flex gap-2"><L.ScanText size={16} className="mt-0.5 shrink-0 text-ok" /> La reconnaissance de texte (OCR) s'exécute localement.</li>
            <li className="flex gap-2"><L.Bot size={16} className="mt-0.5 shrink-0 opacity-60" /> IA générative : non disponible dans cette version gratuite. L'assistant affiche uniquement des extraits exacts de vos documents.</li>
            <li className="flex gap-2"><L.Cloud size={16} className="mt-0.5 shrink-0 opacity-60" /> Synchronisation cloud : non disponible (désactivée par conception).</li>
          </ul>
        </Section>

        <p className="mb-4 px-1 text-xs opacity-50">SDIS Pocket — version web 1.0. Outil documentaire et pédagogique personnel : il ne remplace ni les référentiels officiels ni les outils opérationnels du SDIS. Aucune procédure n'est fournie par l'application : seuls vos documents font foi.</p>
      </main>

      <Sheet open={history} onClose={() => setHistory(false)} title="Historique des résultats" full>
        {sessions.length === 0 && <p className="text-sm opacity-60">Aucune séance pour le moment.</p>}
        {sessions.map((s) => (
          <div key={s.id} className="flex items-center gap-3 border-b border-black/5 py-3 dark:border-white/5">
            {s.kind === 'quiz' ? <L.ListChecks size={20} className="text-fire" /> : <L.GalleryVerticalEnd size={20} className="text-fire" />}
            <div className="flex-1"><div className="text-sm font-semibold">{s.title}</div><div className="text-xs opacity-55">{new Date(s.date).toLocaleString('fr-FR')} · {Math.floor(s.duration / 60)} min {s.duration % 60} s</div></div>
            <span className={`font-bold tabular-nums ${s.total && s.correct / s.total >= 0.7 ? 'text-ok' : 'text-fire'}`}>{s.correct}/{s.total}</span>
          </div>
        ))}
      </Sheet>
      {cats && <CategoryManager onClose={() => setCats(false)} />}
      <Sheet open={!!parts} onClose={() => setParts(null)} title="Sauvegarde prête">
        {parts && (
          <>
            <p className="mb-4 text-sm opacity-75">{parts.length > 1
              ? `Votre bibliothèque est volumineuse : la sauvegarde est découpée en ${parts.length} fichiers. Enregistrez-les tous, l'un après l'autre (« Enregistrer dans Fichiers »).`
              : 'Touchez le bouton puis choisissez « Enregistrer dans Fichiers ».'}</p>
            <div className="space-y-2">
              {parts.map((p, i) => (
                <Btn key={p.name} full variant={savedParts.has(i) ? 'secondary' : 'primary'} onClick={() => savePart(i)}>
                  {savedParts.has(i) ? <L.CircleCheck size={18} /> : <L.Download size={18} />}
                  {parts.length > 1 ? `Partie ${i + 1}/${parts.length}` : 'Enregistrer la sauvegarde'} · {fmtSize(p.blob.size)}
                </Btn>
              ))}
            </div>
            <p className="mt-4 text-xs opacity-55">Pour restaurer : Profil › Restaurer une sauvegarde, puis sélectionnez tous les fichiers de cette sauvegarde en même temps.</p>
          </>
        )}
      </Sheet>
    </>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mb-5">
      {title && <h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wide opacity-55">{title}</h2>}
      <Glass className="p-4">{children}</Glass>
    </section>
  );
}

/** Champ texte enregistré dans les réglages (état local, enregistrement différé). */
function SettingInput({ k, value, placeholder, className = '' }: { k: string; value: string; placeholder: string; className?: string }) {
  const [v, setV] = useState(value);
  const dirty = useRef(false);
  useEffect(() => { if (!dirty.current) setV(value); }, [value]);
  useEffect(() => {
    if (!dirty.current) return;
    const t = setTimeout(() => { void setSetting(k, v.trim()); dirty.current = false; }, 400);
    return () => clearTimeout(t);
  }, [k, v]);
  return <input className={`field ${className}`} placeholder={placeholder} value={v} onChange={(e) => { dirty.current = true; setV(e.target.value); }} />;
}
