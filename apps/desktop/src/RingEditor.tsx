import { Button, useToast } from '@vision-pro/design';
import { useCallback, useEffect, useRef, useState, type CSSProperties, type KeyboardEvent } from 'react';
import { alreadyHasRing, AppIcon, AppPicker, ImportDialog } from './AppDialogs';
import { api, type Package, type PcApp, type Profile, type Ring, type Shared } from './api';
import { keysGlyph, Symbol, toolGlyph, type Glyph } from './icons';
import catalog from './ring-catalog.json';

type App = keyof typeof catalog;
type Item = Ring['items'][string];
const APPS: [App, string][] = [['blender', 'Blender'], ['houdini', 'Houdini'], ['maya', 'Maya'], ['zbrush', 'ZBrush'], ['photoshop', 'Photoshop']];
/** The colours of the ring on the iPad. */
const TINTS: Record<App, string> = { blender: '#e87d0d', houdini: '#ff9500', maya: '#0d8ca3', zbrush: '#804a29', photoshop: '#1c6bc7' };
/** Rings use the same key codes as on a PC; the Mac agent plays Ctrl as ⌘. */
const NAMES: Record<number, string> = { 8: 'Retour', 9: 'Tab', 13: 'Entrée', 16: '⇧', 17: '⌘', 18: '⌥', 27: 'Échap', 32: 'Espace', 33: 'Page ↑', 34: 'Page ↓', 35: 'Fin', 36: 'Début', 37: '←', 38: '↑', 39: '→', 40: '↓', 45: 'Inser', 46: 'Suppr', 106: 'Num *', 107: 'Num +', 109: 'Num −', 110: 'Num .', 111: 'Num /', 91: '⌃', 92: '⌃', 95: 'Veille', 160: '⇧', 161: '⇧', 162: '⌘', 163: '⌘', 164: '⌥', 165: '⌥', 172: 'Web', 180: 'Mail', 181: 'Média', 182: 'App 1', 183: 'App 2' };
/** Names given to the usual shortcuts, when the user has not chosen one. */
const USUAL: Record<string, string> = { '17,67': 'Copier', '17,86': 'Coller', '17,88': 'Couper', '17,90': 'Annuler', '17,89': 'Rétablir', '17,16,90': 'Rétablir', '17,83': 'Enregistrer', '17,70': 'Rechercher', '17,65': 'Tout', '17,78': 'Nouveau', '17,79': 'Ouvrir', '17,80': 'Imprimer', '46': 'Supprimer' };
// ⌘Tab, ⌘Espace, ⌘Q, ⌥⌘Échap.
const RESERVED = ['17,9', '17,32', '17,81', '17,18,27'];
const SEATS = [0, 1, 2, 3, 4, 5, 6, 7];

interface Seat { id: string; label: string; glyph: Glyph; keys?: number[]; own?: Item; opens?: string; original?: string; empty?: boolean }
interface Circle { id: string; title: string; seats: Seat[] }

/** The circles of an application that ships with Record OS, with the user's changes. */
function builtInCircle(app: App, ring: Ring, path: string[]): Circle {
  const pages = catalog[app];
  const page = pages.find((p) => p.id === path.at(-1)) ?? pages[0]!;
  return { id: page.id, title: page.title, seats: page.seats.map((seat, index) => {
    const id = `${page.id}.${index}`, own = ring.items[id];
    const keys: number[] | undefined = own?.keys ?? ('keys' in seat ? seat.keys as number[] : undefined);
    // A seat that leads to another circle, unless the user put something else in it.
    const opens = own ? undefined : pages.find((p) => p.title === seat.label && p.id !== page.id && !path.includes(p.id) && p !== pages[0])?.id;
    const label = own?.label ?? seat.label;
    return { id, own, keys, opens: 'section' in seat ? opens : undefined, label, original: seat.label, glyph: toolGlyph(label) };
  }) };
}

/** The circles of a program the user added: eight free seats, and a folder behind each one. */
function ownCircle(profile: Profile, ring: Ring, path: string[]): Circle {
  const id = path.at(-1) ?? `${profile.id}.main`;
  const root = id.endsWith('.main');
  const title = root ? profile.name : ring.items[`${profile.id}.main.${id.at(-1)}`]?.label ?? '';
  return { id, title, seats: SEATS.map((index) => {
    const seat = `${id}.${index}`, own = ring.items[seat];
    if (!own) return { id: seat, label: '', glyph: 'add', empty: true };
    const folder = root && own.use === 'folder';
    return { id: seat, own, label: own.label, keys: folder ? undefined : own.keys, opens: folder ? `${profile.id}.f${index}` : undefined, glyph: folder ? 'folder' : keysGlyph(own.label, own.keys) };
  }) };
}

/** Symbols are dark on a pale ring, such as the white ones made on the iPad. */
function pale(tint: string) {
  const [r, g, b] = [1, 3, 5].map((at) => (parseInt(tint.slice(at, at + 2), 16) / 255) ** 2.2);
  return 0.2126 * r! + 0.7152 * g! + 0.0722 * b! > 0.42;
}

export function RingEditor({ opened, onSeen }: { opened: Shared | null; onSeen: () => void }) {
  const [ring, setRing] = useState<Ring | null>(null);
  const [profiles, setProfiles] = useState<Profile[]>([]);
  const [owner, setOwner] = useState<string>('blender');
  const [path, setPath] = useState<string[]>([]);
  const [chosen, setChosen] = useState<number | null>(null);
  const [recording, setRecording] = useState<string | null>(null);
  const [feedback, setFeedback] = useState('');
  const [picking, setPicking] = useState(false);
  const [shared, setShared] = useState<Shared | null>(null);
  const [sure, setSure] = useState(false);
  const [printed, setPrinted] = useState<Record<number, string>>({});
  const side = useRef<HTMLDivElement>(null);
  const toast = useToast();
  useEffect(() => { if (chosen !== null) side.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); }, [chosen]);

  const load = useCallback(async () => {
    const [nextRing, nextProfiles] = await Promise.all([api.ring(), api.profiles()]);
    setRing(nextRing); setProfiles(nextProfiles);
  }, []);
  // The iPad may have edited the ring: read it again when the window comes back.
  useEffect(() => {
    const read = () => void load();
    read();
    void api.keyNames().then(setPrinted);
    window.addEventListener('focus', read);
    return () => window.removeEventListener('focus', read);
  }, [load]);

  useEffect(() => { if (opened) { setShared(opened); onSeen(); } }, [opened, onSeen]);

  const profile = profiles.find((p) => p.id === owner);
  const app = profile ? null : owner in catalog ? owner as App : 'blender';
  const [snapshot, setSnapshot] = useState<Awaited<ReturnType<typeof api.shortcuts>>>(null);
  useEffect(() => {
    let current = true;
    setSnapshot(null);
    if (!app) return;
    const read = async () => {
      const data = await api.shortcuts(app).catch(() => null);
      if (current) setSnapshot(data && typeof data.version === 'string' && data.bindings ? data : null);
    };
    void read();
    const timer = window.setInterval(read, 5000);
    return () => { current = false; clearInterval(timer); };
  }, [app]);
  if (!ring) return null;

  const keyName = (code: number) => NAMES[code] ?? (code >= 112 && code <= 135 ? `F${code - 111}` : code >= 96 && code <= 105 ? `Num ${code - 96}` : printed[code]?.toUpperCase() ?? String.fromCharCode(code));
  // As the Mac agent plays them: Blender and Maya keep Control, except for Z, S, O and N.
  const shortcutName = (keys?: number[]) => {
    if (!keys) return 'Auto';
    const main = keys.at(-1)!;
    const control = /^(blender|maya)/.test(profiles.find((p) => p.id === owner)?.exe ?? owner);
    // Redo is ⇧⌘Z on a Mac.
    if (!control && String(keys) === '17,89') return '⇧ + ⌘ + Z';
    return keys.map((code) => code === 17 && control && ![90, 83, 79, 78].includes(main) ? '⌃' : keyName(code)).join(' + ');
  };

  const leave = () => { setChosen(null); setRecording(null); setFeedback(''); setSure(false); };
  const select = (id: string) => { setOwner(id); setPath([]); leave(); };
  const failed = (error: unknown) => { toast(String(error), { icon: 'alert', tone: 'red' }); };

  const save = async (items: Ring['items']) => {
    try {
      const current = await api.ring();
      if (current.updated !== ring.updated) {
        setRing(current);
        setFeedback('La roue a changé. Vérifiez la nouvelle configuration avant de valider.');
        return;
      }
      setRing(await api.setRing(items));
      setFeedback('Roue enregistrée');
    } catch {
      setFeedback('Enregistrement impossible. Vérifiez le raccourci.');
    }
  };
  const change = (seat: Seat, value: Item | null) => {
    const items = { ...ring.items };
    // What a folder held goes with it.
    if (seat.opens && profile && value?.use !== 'folder') for (const id of Object.keys(items)) if (id.startsWith(`${seat.opens}.`)) delete items[id];
    if (value) items[seat.id] = value; else delete items[seat.id];
    void save(items);
  };

  const circle = profile ? ownCircle(profile, ring, path) : builtInCircle(app!, ring, path);
  const seat = chosen === null ? undefined : circle.seats[chosen];
  const inRoot = path.length === 0;
  const contents = seat?.opens ? Object.keys(ring.items).filter((id) => id.startsWith(`${seat.opens}.`)).length : 0;

  const record = (event: KeyboardEvent, target: Seat) => {
    if (recording !== target.id) return;
    event.preventDefault();
    event.stopPropagation();
    // A modifier alone is not a shortcut yet.
    if ([16, 17, 18, 91, 92].includes(event.keyCode) || event.keyCode < 8 || event.keyCode > 226) return;
    const keys = [(event.metaKey || event.ctrlKey) && 17, event.shiftKey && 16, event.altKey && 18, event.keyCode].filter((key): key is number => Boolean(key));
    setRecording(null);
    const duplicate = circle.seats.find((other) => other.id !== target.id && other.keys?.length && String(other.keys) === String(keys));
    if (duplicate || RESERVED.includes(String(keys))) {
      setFeedback(duplicate ? 'Déjà attribué à ' + duplicate.label : 'Raccourci système macOS');
      return;
    }
    // A name that only described the old shortcut follows the new one.
    const automatic = target.empty || (profile && target.keys && target.label === (USUAL[String(target.keys)] ?? shortcutName(target.keys).slice(0, 24)));
    change(target, { label: automatic ? USUAL[String(keys)] ?? shortcutName(keys).slice(0, 24) : target.label, keys });
  };

  const add = async (found: PcApp) => {
    try {
      const made = await api.addProfile(found);
      await load();
      setPicking(false);
      select(made.id);
    } catch (error) { setPicking(false); failed(error); }
  };
  const share = async () => {
    try { if (await api.exportProfile(owner)) toast('Roue exportée'); } catch (error) { failed(error); }
  };
  const open = async () => {
    try { setShared(await api.openProfile()); } catch (error) { failed(error); }
  };
  const accept = async (value: Package) => {
    try {
      const id = await api.importProfile(value);
      await load();
      setShared(null);
      select(id);
      toast('Roue importée');
    } catch (error) { setShared(null); failed(error); }
  };
  const remove = async () => {
    if (!sure) { setSure(true); return; }
    try { await api.removeProfile(owner); await load(); select('blender'); } catch (error) { failed(error); }
  };

  const previous = app && localStorage.getItem('approved-version-' + app);
  const changes = !app ? [] : catalog[app].flatMap((page) => page.seats.flatMap((item, index) => {
    const id = page.id + '.' + index;
    const keys = snapshot?.bindings[id];
    if (!Array.isArray(keys) || !keys.length || keys.length > 4 || !keys.every(Number.isInteger)) return [];
    const key = keys[keys.length - 1]!;
    if (key < 65 || key > 90 || !keys.slice(0, -1).every((k) => [17, 16, 18].includes(k))) return [];
    if (!('keys' in item)) return [];
    const own = ring.items[id];
    if (own?.use) return [];
    const before = own?.keys ?? item.keys;
    if (String(keys) === String(before)) return [];
    return [{ id, page: page.title, before, keys, label: own?.label ?? item.label }];
  }));
  const customised = !!profile || Object.keys(ring.items).some((id) => id.startsWith(`${app}.`));

  return <div className="ring-editor" data-pale={profile && pale(profile.tint) ? '' : undefined} style={{ '--tint': profile?.tint ?? TINTS[app!] } as CSSProperties}>
    <div className="ring-apps" role="tablist" translate="no">
      {APPS.map(([id, name]) => <button key={id} type="button" role="tab" aria-selected={app === id} onClick={() => select(id)}>{name}</button>)}
      {profiles.map((p) => <button key={p.id} type="button" role="tab" aria-selected={owner === p.id} onClick={() => select(p.id)}><AppIcon icon={p.icon} />{p.name}</button>)}
      <button type="button" onClick={() => setPicking(true)}><Symbol name="add" />Ajouter</button>
    </div>
    <div className="ring-stage">
      <div className="ring" key={circle.id} translate="no">
        {path.length ? <button type="button" className="hub" aria-label="Retour" onClick={() => { setPath(path.slice(0, -1)); leave(); }}>
          <svg viewBox="0 0 11 19" aria-hidden="true"><path d="m9 2-7.500 7.500L9 17" /></svg><span>{circle.title}</span></button>
          : <span className="hub">{profile?.icon && <AppIcon icon={profile.icon} />}<span>{profile?.name ?? APPS.find(([id]) => id === app)![1]}</span></span>}
        {circle.seats.map((item, index) => {
          const angle = (index / circle.seats.length) * 2 * Math.PI;
          return <button type="button" className="seat" key={item.id} aria-label={item.empty ? `Place ${index + 1}, libre` : item.label} aria-pressed={chosen === index} data-opens={item.opens ? '' : undefined} data-empty={item.empty ? '' : undefined}
            style={{ left: `calc(50% + ${Math.sin(angle) * 132}px)`, top: `calc(50% - ${Math.cos(angle) * 132}px)` }}
            // A folder of the user's is chosen first, so that it can be renamed; a second click opens it.
            onClick={() => { const enter = item.opens && (!profile || chosen === index); leave(); if (enter) setPath([...path, item.opens!]); else setChosen(index); }}>
            <Symbol name={item.glyph} />{item.label && <span>{item.label}</span>}</button>;
        })}
      </div>
      <div className="ring-side" ref={side}>
        {seat ? <>
          <div className="group">
            {profile && inRoot && <div className="row plain"><b>Type</b><div className="kind">
              <button type="button" aria-pressed={!seat.opens} disabled={!seat.opens || contents > 0} onClick={() => change(seat, null)}>Raccourci</button>
              <button type="button" aria-pressed={!!seat.opens} onClick={() => { if (!seat.opens) change(seat, { label: 'Dossier', keys: [], use: 'folder' }); }}>Dossier</button></div></div>}
            {!seat.empty && <label className="row plain"><b>Nom</b><input className="field" aria-label={`Nom de ${seat.original ?? seat.label}`} maxLength={24} defaultValue={seat.label} key={seat.id + seat.label} disabled={!profile && (!seat.keys || !!seat.own?.use)}
              onBlur={(event) => { const next = event.target.value.trim(); if (next && next !== seat.label) change(seat, seat.opens && profile ? { label: next, keys: [], use: 'folder' } : { label: next, keys: seat.keys ?? [] }); else event.target.value = seat.label; }}
              onKeyDown={(event) => { if (event.key === 'Enter') event.currentTarget.blur(); }} /></label>}
            {seat.opens && profile ? <div className="row plain"><b>Outils</b><button type="button" className="keys" onClick={() => { const next = seat.opens!; leave(); setPath([...path, next]); }}>{contents ? `Ouvrir (${contents})` : 'Ouvrir'}</button></div>
              : <div className="row plain"><b>Raccourci</b>{!profile && seat.own?.use ? <span>Choisi sur l’iPad</span>
                : <button type="button" className="keys" key={seat.id} aria-label={`Raccourci de ${seat.label || 'la place libre'}`} onClick={() => { setFeedback(''); setRecording(seat.id); }} onBlur={() => setRecording(null)} onKeyDown={(event) => record(event, seat)}>
                  {recording === seat.id ? 'Appuyez…' : seat.empty ? 'Choisir' : shortcutName(seat.keys)}</button>}</div>}</div>
          {seat.own && <button type="button" className="quiet" onClick={() => change(seat, null)}>{!profile ? `Rétablir « ${seat.original} »` : contents ? `Supprimer le dossier et ${contents > 1 ? `ses ${contents} outils` : 'son outil'}` : 'Vider cette place'}</button>}
        </> : <p className="foot">Touchez un outil pour changer son raccourci.</p>}
        {feedback && <p className="foot" role="status">{feedback}</p>}
      </div>
    </div>
    {profile && <div className="group">
      <label className="row plain"><b>Nom</b><input className="field" aria-label="Nom de la roue" maxLength={40} defaultValue={profile.name} key={profile.id + profile.name}
        onBlur={(event) => { const next = event.target.value.trim(); if (next && next !== profile.name) void api.renameProfile(profile.id, next).then(load, failed); else event.target.value = profile.name; }}
        onKeyDown={(event) => { if (event.key === 'Enter') event.currentTarget.blur(); }} /></label>
      {profile.exe && <div className="row plain"><b>Programme</b><span translate="no">{profile.exe.replace(/\.exe$/, '')}</span></div>}</div>}
    <div className="answers ring-actions">
      <Button onClick={() => void open()}>Importer…</Button>
      <Button disabled={!customised} onClick={() => void share()}>Exporter…</Button>
      {profile && <Button variant="danger" onBlur={() => setSure(false)} onClick={() => void remove()}>{sure ? 'Confirmer la suppression' : 'Supprimer'}</Button>}
    </div>
    {app === 'houdini' && !snapshot && <button type="button" className="quiet" onClick={() => void api.enableHoudini()
      .then(() => setFeedback('Connecteur activé. Redémarrez Houdini 22.'))
      .catch((error) => setFeedback(String(error)))}>Installer le connecteur Houdini 22</button>}
    {app && snapshot && (changes.length > 0 || previous !== snapshot.version) && <div className="group">
      <div className="row plain"><b>{previous && previous !== snapshot.version ? `${previous} → ` : ''}{snapshot.version}</b>
        {previous !== snapshot.version && <button type="button" className="keys" onClick={() => {
          localStorage.setItem('approved-version-' + app, snapshot.version);
          setFeedback('Version mémorisée');
        }}>Mémoriser cette version</button>}</div>
      {changes.map((item) => <div className="row plain" key={item.id}><b>{item.page} · {item.label}</b>
        <button type="button" className="keys" onClick={() => void save({ ...ring.items, [item.id]: { label: item.label, keys: item.keys } })}>{shortcutName(item.before)} → {shortcutName(item.keys)} · Appliquer</button></div>)}
    </div>}
    {picking && <AppPicker taken={(exe) => alreadyHasRing(exe, profiles)} onPick={add} onClose={() => setPicking(false)} />}
    {shared && <ImportDialog value={shared.package} blocked={shared.blocked.map((item) => ({ label: item.label, keys: shortcutName(item.keys) }))} replaces={shared.replaces} builtIn={shared.package.app in catalog} onAccept={() => accept(shared.package)} onClose={() => setShared(null)} />}
  </div>;
}
