import { useEffect, useState } from 'react';
import { NavLink, Route, Routes, useLocation } from 'react-router';
import { useLiveQuery } from 'dexie-react-hooks';
import * as L from 'lucide-react';
import { db, getSetting } from './db/db';
import { seedIfNeeded } from './lib/seed';
import { resumePendingIndexing } from './lib/importer';
import { unlock } from './lib/lock';
import { Btn, DialogHost, ToastHost } from './components/ui';
import Home from './pages/Home';
import Library from './pages/Library';
import DocumentView from './pages/DocumentView';
import Revisions from './pages/Revisions';
import DeckView from './pages/DeckView';
import StudyCards from './pages/StudyCards';
import StudyQuiz from './pages/StudyQuiz';
import { MemoEdit, MemoView } from './pages/Memos';
import Assistant from './pages/Assistant';
import Profile from './pages/Profile';

const TABS = [
  { to: '/', label: 'Accueil', icon: L.House, end: true },
  { to: '/library', label: 'Bibliothèque', icon: L.LibraryBig },
  { to: '/revisions', label: 'Révisions', icon: L.Layers },
  { to: '/assistant', label: 'Assistant', icon: L.MessageSquareText },
  { to: '/profile', label: 'Profil', icon: L.CircleUserRound }
];

function TabBar() {
  return (
    <nav className="fixed inset-x-0 bottom-0 z-40 flex justify-center px-3" style={{ paddingBottom: 'calc(env(safe-area-inset-bottom) + 8px)' }}>
      <div className="glass glass-strong flex w-full max-w-md items-stretch justify-between rounded-[30px] px-1.5 py-1.5">
        {TABS.map(({ to, label, icon: Ico, end }) => (
          <NavLink key={to} to={to} end={end}
            className={({ isActive }) => `flex flex-1 flex-col items-center gap-0.5 rounded-3xl py-1.5 text-[10px] font-semibold transition-colors ${isActive ? 'bg-fire/12 text-fire' : 'opacity-60'}`}>
            <Ico size={22} strokeWidth={2.1} />
            <span>{label}</span>
          </NavLink>
        ))}
      </div>
    </nav>
  );
}

function LockScreen({ onUnlock }: { onUnlock: () => void }) {
  const [busy, setBusy] = useState(false);
  const tryUnlock = async () => {
    setBusy(true);
    if (await unlock()) onUnlock();
    setBusy(false);
  };
  useEffect(() => { void tryUnlock(); /* eslint-disable-next-line */ }, []);
  return (
    <div className="fixed inset-0 z-[80] flex flex-col items-center justify-center bg-gradient-to-br from-night-soft to-night px-8 text-white">
      <div className="mb-6 rounded-full bg-white/10 p-7 backdrop-blur"><L.Flame size={56} className="text-fire-soft" /></div>
      <h1 className="text-3xl font-bold">SDIS Pocket</h1>
      <p className="mt-2 opacity-70">Vos documents sont protégés.</p>
      <Btn className="mt-10 w-full max-w-xs" disabled={busy} onClick={tryUnlock}><L.ScanFace size={20} /> Déverrouiller</Btn>
    </div>
  );
}

export default function App() {
  const location = useLocation();
  const theme = useLiveQuery(() => db.settings.get('theme'), [])?.value as string | undefined;
  const [locked, setLocked] = useState<boolean | null>(null);

  useEffect(() => {
    (async () => {
      await seedIfNeeded();
      try { await navigator.storage?.persist?.(); } catch { /* non supporté */ }
      setLocked(await getSetting('lockEnabled', false));
      void resumePendingIndexing();
    })();
  }, []);

  // Verrouillage au retour au premier plan.
  useEffect(() => {
    let hiddenAt = 0;
    const onVis = async () => {
      if (document.hidden) { hiddenAt = Date.now(); return; }
      if (Date.now() - hiddenAt > 30_000 && await getSetting('lockEnabled', false)) setLocked(true);
    };
    document.addEventListener('visibilitychange', onVis);
    return () => document.removeEventListener('visibilitychange', onVis);
  }, []);

  useEffect(() => {
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const apply = () => document.documentElement.classList.toggle('dark', theme === 'dark' || (theme !== 'light' && mq.matches));
    apply();
    mq.addEventListener('change', apply);
    return () => mq.removeEventListener('change', apply);
  }, [theme]);

  useEffect(() => { window.scrollTo(0, 0); }, [location.pathname]);

  const hideTabs = /^\/(doc|study)\//.test(location.pathname) || location.pathname.startsWith('/memo/');

  return (
    <div className="app-bg min-h-full">
      <Routes>
        <Route path="/" element={<Home />} />
        <Route path="/library" element={<Library />} />
        <Route path="/doc/:id" element={<DocumentView />} />
        <Route path="/revisions" element={<Revisions />} />
        <Route path="/deck/:id" element={<DeckView />} />
        <Route path="/study/cards" element={<StudyCards />} />
        <Route path="/study/quiz" element={<StudyQuiz />} />
        <Route path="/memo/new" element={<MemoEdit />} />
        <Route path="/memo/:id" element={<MemoView />} />
        <Route path="/memo/:id/edit" element={<MemoEdit />} />
        <Route path="/assistant" element={<Assistant />} />
        <Route path="/profile" element={<Profile />} />
        <Route path="*" element={<Home />} />
      </Routes>
      {!hideTabs && <TabBar />}
      <ToastHost />
      <DialogHost />
      {locked && <LockScreen onUnlock={() => setLocked(false)} />}
    </div>
  );
}
