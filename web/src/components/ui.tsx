// Composants d'interface réutilisables.
import { useEffect, useState, type ReactNode } from 'react';
import * as L from 'lucide-react';
import { onToast } from '../lib/toast';

// ---------- Icônes ----------

export const ICON_NAMES = [
  'Folder', 'Flame', 'HeartPulse', 'Car', 'Atom', 'BookMarked', 'Book', 'FileText', 'FileCog', 'GraduationCap',
  'ShieldCheck', 'Droplets', 'Wind', 'Zap', 'Truck', 'RadioTower', 'Users', 'Landmark', 'Building2', 'Wrench',
  'ListChecks', 'LayoutGrid', 'TriangleAlert', 'Map', 'Siren', 'Tag', 'Layers', 'Sparkles', 'NotebookPen', 'Star'
] as const;

const ICONS: Record<string, L.LucideIcon> = {
  Folder: L.Folder, Flame: L.Flame, HeartPulse: L.HeartPulse, Car: L.Car, Atom: L.Atom, BookMarked: L.BookMarked,
  Book: L.Book, FileText: L.FileText, FileCog: L.FileCog, GraduationCap: L.GraduationCap, ShieldCheck: L.ShieldCheck,
  Droplets: L.Droplets, Wind: L.Wind, Zap: L.Zap, Truck: L.Truck, RadioTower: L.RadioTower, Users: L.Users,
  Landmark: L.Landmark, Building2: L.Building2, Wrench: L.Wrench, ListChecks: L.ListChecks, LayoutGrid: L.LayoutGrid,
  TriangleAlert: L.TriangleAlert, Map: L.Map, Siren: L.Siren, Tag: L.Tag, Layers: L.Layers, Sparkles: L.Sparkles,
  NotebookPen: L.NotebookPen, Star: L.Star
};

export function Icon({ name, size = 20, className }: { name: string; size?: number; className?: string }) {
  const C = ICONS[name] ?? L.Tag;
  return <C size={size} className={className} strokeWidth={2.1} />;
}

export const PALETTE = ['#C8102E', '#E4572E', '#E9A400', '#2A9D8F', '#1982C4', '#0B1A33', '#6A4C93', '#6C757D'];

// ---------- Conteneurs ----------

export function Glass({ children, className = '', onClick, tint }: { children: ReactNode; className?: string; onClick?: () => void; tint?: string }) {
  return (
    <div onClick={onClick} className={`glass rounded-3xl ${onClick ? 'pressable cursor-pointer' : ''} ${className}`}
      style={tint ? { backgroundImage: `linear-gradient(135deg, ${tint}22, transparent 70%)` } : undefined}>
      {children}
    </div>
  );
}

export function IconBadge({ icon, color = '#C8102E', size = 42 }: { icon: string; color?: string; size?: number }) {
  return (
    <div className="flex shrink-0 items-center justify-center text-white"
      style={{ width: size, height: size, borderRadius: size * 0.3, background: `linear-gradient(140deg, ${color}, ${color}cc)`, boxShadow: `0 6px 14px ${color}40` }}>
      <Icon name={icon} size={size * 0.46} />
    </div>
  );
}

export function Chip({ label, color = '#0B1A33', active, onClick, icon }: { label: string; color?: string; active?: boolean; onClick?: () => void; icon?: ReactNode }) {
  return (
    <button onClick={onClick} className="pressable inline-flex shrink-0 items-center gap-1.5 rounded-full px-3 py-1.5 text-xs font-semibold whitespace-nowrap"
      style={active ? { background: color, color: '#fff' } : { background: `${color}1f`, color }}>
      {icon}{label}
    </button>
  );
}

export function SectionTitle({ icon, title, action, onAction }: { icon?: ReactNode; title: string; action?: string; onAction?: () => void }) {
  return (
    <div className="mb-3 flex items-baseline gap-2 px-1">
      {icon && <span className="translate-y-0.5 text-fire">{icon}</span>}
      <h2 className="text-lg font-bold">{title}</h2>
      <div className="flex-1" />
      {action && <button onClick={onAction} className="text-sm font-semibold text-fire">{action}</button>}
    </div>
  );
}

type BtnVariant = 'primary' | 'night' | 'secondary' | 'ghost' | 'danger';
export function Btn({ children, onClick, variant = 'primary', className = '', disabled, type = 'button', full }: {
  children: ReactNode; onClick?: () => void; variant?: BtnVariant; className?: string; disabled?: boolean; type?: 'button' | 'submit'; full?: boolean;
}) {
  const styles: Record<BtnVariant, string> = {
    primary: 'text-white bg-gradient-to-br from-fire-soft to-fire-deep shadow-[0_8px_20px_rgba(200,16,46,.35)]',
    night: 'text-white bg-gradient-to-br from-night-soft to-night shadow-[0_8px_20px_rgba(11,26,51,.3)]',
    secondary: 'bg-night/8 dark:bg-white/10',
    ghost: 'text-fire',
    danger: 'text-white bg-red-600'
  };
  return (
    <button type={type} disabled={disabled} onClick={onClick}
      className={`pressable inline-flex items-center justify-center gap-2 rounded-2xl px-4 py-3.5 font-semibold disabled:opacity-40 ${full ? 'w-full' : ''} ${styles[variant]} ${className}`}>
      {children}
    </button>
  );
}

export function ProgressRing({ value, size = 56, stroke = 7, color = '#C8102E', children }: { value: number; size?: number; stroke?: number; color?: string; children?: ReactNode }) {
  const r = (size - stroke) / 2, c = 2 * Math.PI * r;
  return (
    <div className="relative shrink-0" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90">
        <circle cx={size / 2} cy={size / 2} r={r} stroke={`${color}2e`} strokeWidth={stroke} fill="none" />
        <circle cx={size / 2} cy={size / 2} r={r} stroke={color} strokeWidth={stroke} fill="none" strokeLinecap="round"
          strokeDasharray={c} strokeDashoffset={c * (1 - Math.max(0, Math.min(1, value)))} style={{ transition: 'stroke-dashoffset .8s ease' }} />
      </svg>
      <div className="absolute inset-0 flex items-center justify-center">{children}</div>
    </div>
  );
}

export function StatTile({ value, label, icon, color }: { value: string; label: string; icon: ReactNode; color: string }) {
  return (
    <Glass className="p-4">
      <div style={{ color }}>{icon}</div>
      <div className="mt-2 text-2xl font-bold tabular-nums">{value}</div>
      <div className="text-xs opacity-60">{label}</div>
    </Glass>
  );
}

export function Empty({ icon, title, text, children }: { icon: ReactNode; title: string; text: string; children?: ReactNode }) {
  return (
    <div className="flex flex-col items-center px-6 py-12 text-center">
      <div className="mb-3 text-fire opacity-80">{icon}</div>
      <h3 className="text-lg font-bold">{title}</h3>
      <p className="mt-1 max-w-sm text-sm opacity-60">{text}</p>
      {children && <div className="mt-5 flex flex-col gap-2">{children}</div>}
    </div>
  );
}

export function Disclaimer({ text }: { text?: string }) {
  return (
    <div className="flex gap-2.5 rounded-2xl bg-fire/8 p-3 text-xs opacity-80">
      <L.ShieldAlert size={18} className="shrink-0 text-fire" />
      <span>{text ?? 'Seuls les documents officiels de votre SDIS font foi. Vérifiez toujours la source avant toute application opérationnelle.'}</span>
    </div>
  );
}

// ---------- En-tête de page ----------

export function PageHeader({ title, subtitle, left, right, large = true }: { title: string; subtitle?: string; left?: ReactNode; right?: ReactNode; large?: boolean }) {
  return (
    <header className="safe-top sticky top-0 z-30 glass-strong border-b border-black/5 backdrop-blur-xl dark:border-white/5">
      <div className="mx-auto flex max-w-3xl items-center gap-2 px-4 py-2.5">
        <div className="flex min-w-10 items-center">{left}</div>
        <div className={`flex-1 ${large ? '' : 'text-center'}`}>
          <h1 className={`${large ? 'text-2xl' : 'text-base'} truncate font-bold`}>{title}</h1>
          {subtitle && <p className="truncate text-xs opacity-60">{subtitle}</p>}
        </div>
        <div className="flex min-w-10 items-center justify-end gap-1">{right}</div>
      </div>
    </header>
  );
}

export function IconButton({ children, onClick, label, className = '' }: { children: ReactNode; onClick?: () => void; label: string; className?: string }) {
  return (
    <button aria-label={label} title={label} onClick={onClick}
      className={`pressable flex h-10 w-10 items-center justify-center rounded-full hover:bg-black/5 dark:hover:bg-white/10 ${className}`}>
      {children}
    </button>
  );
}

// ---------- Feuille modale (bas d'écran) ----------

export function Sheet({ open, onClose, title, children, onConfirm, confirmLabel = 'Enregistrer', confirmDisabled, full }: {
  open: boolean; onClose: () => void; title: string; children: ReactNode; onConfirm?: () => void; confirmLabel?: string; confirmDisabled?: boolean; full?: boolean;
}) {
  useEffect(() => {
    if (!open) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { document.body.style.overflow = prev; };
  }, [open]);
  if (!open) return null;
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/40 backdrop-blur-[2px] sm:items-center" onClick={onClose}>
      <div onClick={(e) => e.stopPropagation()}
        className={`sheet-in safe-bottom flex w-full max-w-xl flex-col rounded-t-[28px] bg-[#F7F8FB] shadow-2xl sm:rounded-[28px] dark:bg-[#0E1A30] ${full ? 'h-[94vh]' : 'max-h-[92vh]'}`}>
        <div className="flex items-center gap-2 border-b border-black/5 px-4 py-3 dark:border-white/5">
          <button onClick={onClose} className="min-w-20 text-left text-fire">Annuler</button>
          <h3 className="flex-1 truncate text-center font-semibold">{title}</h3>
          <div className="min-w-20 text-right">
            {onConfirm && <button disabled={confirmDisabled} onClick={onConfirm} className="font-bold text-fire disabled:opacity-30">{confirmLabel}</button>}
          </div>
        </div>
        <div className="overflow-y-auto px-4 py-4">{children}</div>
      </div>
    </div>
  );
}

export function Field({ label, children, hint }: { label: string; children: ReactNode; hint?: string }) {
  return (
    <label className="mb-4 block">
      <span className="mb-1.5 block text-xs font-semibold uppercase tracking-wide opacity-55">{label}</span>
      {children}
      {hint && <span className="mt-1 block text-xs opacity-50">{hint}</span>}
    </label>
  );
}

export function Toggle({ checked, onChange, label, icon, disabled }: { checked: boolean; onChange: (v: boolean) => void; label: string; icon?: ReactNode; disabled?: boolean }) {
  return (
    <button disabled={disabled} onClick={() => onChange(!checked)} className="flex w-full items-center gap-3 py-3 text-left disabled:opacity-40">
      {icon && <span className="text-fire">{icon}</span>}
      <span className="flex-1">{label}</span>
      <span className={`relative h-[31px] w-[51px] rounded-full transition-colors ${checked ? 'bg-ok' : 'bg-black/15 dark:bg-white/20'}`}>
        <span className={`absolute top-[2px] h-[27px] w-[27px] rounded-full bg-white shadow transition-all ${checked ? 'left-[22px]' : 'left-[2px]'}`} />
      </span>
    </button>
  );
}

export function ColorIconPicker({ color, icon, onColor, onIcon }: { color: string; icon: string; onColor: (c: string) => void; onIcon: (i: string) => void }) {
  return (
    <>
      <Field label="Couleur">
        <div className="flex flex-wrap gap-3">
          {PALETTE.map((c) => (
            <button key={c} onClick={() => onColor(c)} className="h-8 w-8 rounded-full" aria-label={c}
              style={{ background: c, outline: color === c ? `3px solid ${c}` : 'none', outlineOffset: 3 }} />
          ))}
        </div>
      </Field>
      <Field label="Icône">
        <div className="grid grid-cols-6 gap-2">
          {ICON_NAMES.map((n) => (
            <button key={n} onClick={() => onIcon(n)} className="flex h-11 items-center justify-center rounded-xl"
              style={icon === n ? { background: color, color: '#fff' } : { background: `${color}1a`, color }}>
              <Icon name={n} />
            </button>
          ))}
        </div>
      </Field>
    </>
  );
}

// ---------- Boîtes de dialogue globales (confirmation, saisie, menu d'actions) ----------

type DialogState =
  | { kind: 'confirm'; title: string; message?: string; confirm: string; danger?: boolean; resolve: (v: boolean) => void }
  | { kind: 'prompt'; title: string; message?: string; value: string; placeholder?: string; resolve: (v: string | null) => void }
  | { kind: 'actions'; title?: string; actions: { label: string; danger?: boolean; icon?: ReactNode }[]; resolve: (i: number | null) => void };

let setDialog: ((d: DialogState | null) => void) | null = null;

export const ask = (title: string, opts: { message?: string; confirm?: string; danger?: boolean } = {}) =>
  new Promise<boolean>((resolve) => setDialog?.({ kind: 'confirm', title, message: opts.message, confirm: opts.confirm ?? 'Confirmer', danger: opts.danger, resolve }));

export const promptText = (title: string, opts: { message?: string; value?: string; placeholder?: string } = {}) =>
  new Promise<string | null>((resolve) => setDialog?.({ kind: 'prompt', title, message: opts.message, value: opts.value ?? '', placeholder: opts.placeholder, resolve }));

export const actionSheet = (actions: { label: string; danger?: boolean; icon?: ReactNode }[], title?: string) =>
  new Promise<number | null>((resolve) => setDialog?.({ kind: 'actions', title, actions, resolve }));

export function DialogHost() {
  const [d, setD] = useState<DialogState | null>(null);
  const [value, setValue] = useState('');
  useEffect(() => { setDialog = (x) => { setD(x); if (x?.kind === 'prompt') setValue(x.value); }; return () => { setDialog = null; }; }, []);
  if (!d) return null;
  const close = () => {
    if (d.kind === 'confirm') d.resolve(false);
    else if (d.kind === 'prompt') d.resolve(null);
    else d.resolve(null);
    setD(null);
  };
  if (d.kind === 'actions') {
    return (
      <div className="fixed inset-0 z-[60] flex items-end justify-center bg-black/40 p-3 sm:items-center" onClick={close}>
        <div className="sheet-in safe-bottom w-full max-w-md" onClick={(e) => e.stopPropagation()}>
          <div className="overflow-hidden rounded-3xl bg-white/95 backdrop-blur-xl dark:bg-[#16243F]/95">
            {d.title && <div className="border-b border-black/5 px-4 py-3 text-center text-sm opacity-60 dark:border-white/5">{d.title}</div>}
            {d.actions.map((a, i) => (
              <button key={i} onClick={() => { d.resolve(i); setD(null); }}
                className={`flex w-full items-center gap-3 border-b border-black/5 px-5 py-4 text-left last:border-0 active:bg-black/5 dark:border-white/5 ${a.danger ? 'text-red-600' : ''}`}>
                <span className={a.danger ? '' : 'text-fire'}>{a.icon}</span>{a.label}
              </button>
            ))}
          </div>
          <button onClick={close} className="mt-2 w-full rounded-3xl bg-white/95 py-4 font-bold text-fire dark:bg-[#16243F]/95">Annuler</button>
        </div>
      </div>
    );
  }
  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-black/40 p-6" onClick={close}>
      <div className="animate-in w-full max-w-sm rounded-3xl bg-white p-5 shadow-2xl dark:bg-[#16243F]" onClick={(e) => e.stopPropagation()}>
        <h3 className="text-center text-lg font-bold">{d.title}</h3>
        {d.message && <p className="mt-2 text-center text-sm opacity-70">{d.message}</p>}
        {d.kind === 'prompt' && (
          <input autoFocus className="field mt-4" value={value} placeholder={d.placeholder} onChange={(e) => setValue(e.target.value)}
            onKeyDown={(e) => { if (e.key === 'Enter') { d.resolve(value); setD(null); } }} />
        )}
        <div className="mt-5 grid grid-cols-2 gap-2">
          <Btn variant="secondary" onClick={close}>Annuler</Btn>
          {d.kind === 'confirm'
            ? <Btn variant={d.danger ? 'danger' : 'primary'} onClick={() => { d.resolve(true); setD(null); }}>{d.confirm}</Btn>
            : <Btn onClick={() => { d.resolve(value); setD(null); }}>OK</Btn>}
        </div>
      </div>
    </div>
  );
}

export function ToastHost() {
  const [t, setT] = useState<{ id: number; message: string; tone: 'ok' | 'warn' | 'error' } | null>(null);
  useEffect(() => onToast(setT), []);
  if (!t) return null;
  const Ico = t.tone === 'ok' ? L.CircleCheck : t.tone === 'warn' ? L.TriangleAlert : L.CircleX;
  return (
    <div className="pointer-events-none fixed inset-x-0 top-0 z-[70] flex justify-center px-4" style={{ paddingTop: 'calc(env(safe-area-inset-top) + 10px)' }}>
      <div key={t.id} className="animate-in glass glass-strong flex items-center gap-2 rounded-full px-4 py-3 text-sm font-semibold">
        <Ico size={18} className={t.tone === 'ok' ? 'text-ok' : t.tone === 'warn' ? 'text-warn' : 'text-red-600'} />
        {t.message}
      </div>
    </div>
  );
}
