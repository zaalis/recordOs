import { Button } from '@vision-pro/design';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { api, iconUrl, type Package, type PcApp, type Profile } from './api';

export function AppIcon({ icon }: { icon?: string }) {
  return icon ? <img className="app-icon" src={iconUrl(icon)} alt="" /> : <span className="app-icon none" />;
}

function Sheet({ className = '', label, onClose, children }: { className?: string; label: string; onClose: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => { ref.current?.showModal(); }, []);
  return <dialog ref={ref} className={`dialog sheet ${className}`} aria-label={label} onCancel={(event) => { event.preventDefault(); onClose(); }}
    // Escape closes this window, not the page behind it.
    onKeyDown={(event) => { if (event.key === 'Escape') { event.preventDefault(); onClose(); } }}
    onClick={(event) => { if (event.target === event.currentTarget) onClose(); }}>{children}</dialog>;
}

const icons = new Map<string, string | undefined>();

/** The icon of a program. Windows gives a hundred of them in less than half a second. */
function ProgramIcon({ path }: { path: string }) {
  const [icon, setIcon] = useState(icons.get(path));
  useEffect(() => {
    if (icons.has(path)) return;
    let current = true;
    void api.appIcon(path).catch(() => null).then((found) => { icons.set(path, found?.png); if (current) setIcon(found?.png); });
    return () => { current = false; };
  }, [path]);
  return <AppIcon icon={icon} />;
}

const plain = (text: string) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();

/** Every program found on this PC. `taken` are those that already have a ring. */
export function AppPicker({ taken, onPick, onClose }: { taken: (exe: string) => boolean; onPick: (app: PcApp) => Promise<void>; onClose: () => void }) {
  const [apps, setApps] = useState<PcApp[] | null>(null);
  const [search, setSearch] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    let current = true;
    void api.apps().catch(() => []).then((found) => { if (current) setApps(found); });
    return () => { current = false; };
  }, []);
  const pick = (app: PcApp) => { setBusy(true); void onPick(app).finally(() => setBusy(false)); };
  const wanted = plain(search.trim());
  const found = apps?.filter((app) => plain(`${app.name} ${app.exe}`).includes(wanted));
  return <Sheet className="apps" label="Ajouter une application" onClose={onClose}>
    <h2>Ajouter une application</h2>
    <input className="find" autoFocus type="search" placeholder="Rechercher" aria-label="Rechercher une application" value={search} onChange={(event) => setSearch(event.target.value)} />
    <div className="list" translate="no">
      {found?.map((app) => <button type="button" className="row" key={app.exe} disabled={busy || taken(app.exe)} onClick={() => pick(app)}>
        <ProgramIcon path={app.path} /><b>{app.name}</b><span>{taken(app.exe) ? 'Déjà ajoutée' : app.running ? 'Ouverte' : ''}</span></button>)}
      {!found && <div className="desktop-loading"><span className="vp-spinner" /></div>}
      {found?.length === 0 && <p className="desktop-empty">Aucune application trouvée</p>}
    </div>
    <div className="answers"><Button disabled={busy} onClick={() => void api.chooseApp().catch(() => null).then((app) => { if (app) pick(app); })}>Choisir un .exe…</Button><Button onClick={onClose}>Fermer</Button></div>
  </Sheet>;
}

/** What a shared file contains, before anything is replaced. */
export function ImportDialog({ value, blocked, replaces, builtIn, onAccept, onClose }: { value: Package; blocked: { label: string; keys: string }[]; replaces?: string; builtIn: boolean; onAccept: () => Promise<void>; onClose: () => void }) {
  const [busy, setBusy] = useState(false);
  const count = Object.values(value.items).filter((item) => item.use !== 'folder').length;
  return <Sheet label="Importer une roue" onClose={onClose}>
    {!builtIn && <AppIcon icon={value.icon} />}
    <h2 translate="no">{value.name}</h2>
    <p>{count} {count > 1 ? 'outils' : 'outil'}{builtIn ? (count > 1 ? ' modifiés' : ' modifié') : (value.app && ` · ${value.app}`)}{replaces && <><br />Remplace vos réglages actuels pour <span translate="no">{replaces}</span>.</>}</p>
    {blocked.length > 0 && <div className="blocked"><b>{blocked.length > 1 ? 'Raccourcis dangereux retirés' : 'Raccourci dangereux retiré'}</b>
      {blocked.map((item, index) => <div key={index} translate="no"><span>{item.label}</span><span>{item.keys}</span></div>)}</div>}
    <div className="answers"><Button disabled={busy} onClick={onClose}>Annuler</Button>
      <Button variant="primary" autoFocus disabled={busy} onClick={() => { setBusy(true); void onAccept().finally(() => setBusy(false)); }}>{replaces ? 'Remplacer' : 'Importer'}</Button></div>
  </Sheet>;
}

export const alreadyHasRing = (exe: string, profiles: Profile[]) =>
  profiles.some((p) => p.exe === exe) || /^(blender(-launcher)?|maya|mayabatch|zbrush(core)?|houdini(fx|apprentice)?|photoshop)\.exe$/.test(exe);
