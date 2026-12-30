import { useEffect, useRef, useState, type CSSProperties, type KeyboardEvent } from 'react';
import { api, type Ring } from './api';
import { Symbol, toolGlyph } from './icons';
import catalog from './ring-catalog.json';

type App = keyof typeof catalog;
const APPS: [App, string][] = [['blender', 'Blender'], ['houdini', 'Houdini'], ['maya', 'Maya'], ['zbrush', 'ZBrush'], ['photoshop', 'Photoshop']];
/** The colours of the ring on the iPad. */
const TINTS: Record<App, string> = { blender: '#e87d0d', houdini: '#ff9500', maya: '#0d8ca3', zbrush: '#804a29', photoshop: '#1c6bc7' };
const NAMES: Record<number, string> = { 8: 'Retour', 9: 'Tab', 13: 'Entrée', 16: 'Shift', 17: 'Ctrl', 18: 'Alt', 27: 'Échap', 32: 'Espace', 33: 'Page ↑', 34: 'Page ↓', 35: 'Fin', 36: 'Début', 37: '←', 38: '↑', 39: '→', 40: '↓', 46: 'Suppr', 110: 'Num .', 188: ',', 190: '.' };
const keyName = (code: number) => NAMES[code] ?? (code >= 112 && code <= 123 ? `F${code - 111}` : code >= 96 && code <= 105 ? `Num ${code - 96}` : String.fromCharCode(code));
const shortcutName = (keys?: number[]) => keys?.map(keyName).join(' + ') ?? 'Auto';

export function RingEditor() {
  const [ring, setRing] = useState<Ring | null>(null);
  const [app, setApp] = useState<App>('blender');
  const [path, setPath] = useState<string[]>([]);
  const [chosen, setChosen] = useState<number | null>(null);
  const side = useRef<HTMLDivElement>(null);
  useEffect(() => { if (chosen !== null) side.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); }, [chosen]);
  const [recording, setRecording] = useState<string | null>(null);
  // The iPad may have edited the ring: read it again when the window comes back.
  useEffect(() => {
    const load = () => void api.ring().then(setRing);
    load();
    window.addEventListener('focus', load);
    return () => window.removeEventListener('focus', load);
  }, []);
  const [snapshot, setSnapshot] = useState<Awaited<ReturnType<typeof api.shortcuts>>>(null);
  const [feedback, setFeedback] = useState('');
  useEffect(() => {
    let current = true;
    setSnapshot(null);
    setFeedback('');
    const read = async () => {
      const data = await api.shortcuts(app).catch(() => null);
      if (current) setSnapshot(data && typeof data.version === 'string' && data.bindings ? data : null);
    };
    void read();
    const timer = window.setInterval(read, 5000);
    return () => { current = false; clearInterval(timer); };
  }, [app]);
  if (!ring) return null;
  const previous = localStorage.getItem('approved-version-' + app);
  const changes = catalog[app].flatMap(page => page.seats.flatMap((seat, index) => {
    const id = page.id + '.' + index;
    const keys = snapshot?.bindings[id];
    if (!Array.isArray(keys) || !keys.length || keys.length > 4 || !keys.every(Number.isInteger)) return [];
    const key = keys[keys.length - 1]!;
    if (key < 65 || key > 90 || !keys.slice(0, -1).every(k => [17, 16, 18].includes(k))) return [];
    if (!('keys' in seat)) return [];
    const own = ring.items[id];
    if (own?.use) return [];
    const before = own?.keys ?? seat.keys;
    if (String(keys) === String(before)) return [];
    return [{ id, page: page.title, before, keys, label: own?.label ?? seat.label }];
  }));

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
  const changeShortcut = (id: string, value: Ring['items'][string] | null) => {
    const items = { ...ring.items };
    if (value) items[id] = {label: value.label, keys: value.keys}; else delete items[id];
    void save(items);
  };
  const record = (event: KeyboardEvent, id: string, label: string) => {
    if (recording !== id) return;
    event.preventDefault();
    event.stopPropagation();
    // A modifier alone is not a shortcut yet.
    if ([16, 17, 18, 91].includes(event.keyCode)) return;
    const keys = [event.ctrlKey && 17, event.shiftKey && 16, event.altKey && 18, event.keyCode].filter((key): key is number => Boolean(key));
    setRecording(null);
    const page = catalog[app].find(p => id.startsWith(p.id + '.'));
    const duplicate = page?.seats.find((seat, index) => {
      const other = page.id + '.' + index;
      const codes = ring.items[other]?.keys ?? ('keys' in seat ? seat.keys : []);
      return id !== other && String(codes) === String(keys);
    });
    if (duplicate || ['18,9', '18,115', '17,27', '17,16,27'].includes(String(keys))) {
      setFeedback(duplicate ? 'Déjà attribué à ' + duplicate.label : 'Raccourci système Windows');
      return;
    }
    changeShortcut(id, { label, keys });
  };

  const pages = catalog[app];
  const page = pages.find((p) => p.id === path.at(-1)) ?? pages[0]!;
  const seats = page.seats.map((seat, index) => {
    const id = `${page.id}.${index}`, own = ring.items[id];
    const keys: number[] | undefined = own?.keys ?? ('keys' in seat ? seat.keys as number[] : undefined);
    // A seat that leads to another circle, unless the user put something else in it.
    const opens = own ? undefined : pages.find((p) => p.title === seat.label && p.id !== page.id && !path.includes(p.id) && p !== pages[0])?.id;
    return { id, own, keys, opens: 'section' in seat ? opens : undefined, label: own?.label ?? seat.label, original: seat.label };
  });
  const seat = chosen === null ? undefined : seats[chosen];
  const leave = () => { setChosen(null); setRecording(null); setFeedback(''); };

  return <div className="ring-editor" style={{ '--tint': TINTS[app] } as CSSProperties}>
    <div className="ring-apps" role="tablist">{APPS.map(([id, name]) => <button key={id} type="button" role="tab" aria-selected={app === id} onClick={() => { setApp(id); setPath([]); leave(); }}>{name}</button>)}</div>
    <div className="ring-stage">
      <div className="ring" key={page.id}>
        {path.length ? <button type="button" className="hub" aria-label="Retour" onClick={() => { setPath(path.slice(0, -1)); leave(); }}>
          <svg viewBox="0 0 11 19" aria-hidden="true"><path d="m9 2-7.500 7.500L9 17" /></svg>{page.title}</button>
          : <span className="hub">{APPS.find(([id]) => id === app)![1]}</span>}
        {seats.map((item, index) => {
          const angle = (index / seats.length) * 2 * Math.PI;
          return <button type="button" className="seat" key={item.id} aria-pressed={chosen === index} data-opens={item.opens ? '' : undefined}
            style={{ left: `calc(50% + ${Math.sin(angle) * 132}px)`, top: `calc(50% - ${Math.cos(angle) * 132}px)` }}
            onClick={() => { leave(); if (item.opens) setPath([...path, item.opens]); else setChosen(index); }}>
            <Symbol name={toolGlyph(item.label)} /><span>{item.label}</span></button>;
        })}
      </div>
      <div className="ring-side" ref={side}>
        {seat ? <>
          <div className="group"><label className="row plain"><b>Nom</b><input className="field" aria-label={`Nom de ${seat.original}`} maxLength={24} defaultValue={seat.label} key={seat.id + seat.label} disabled={!seat.keys || !!seat.own?.use}
            onBlur={(event) => { const next = event.target.value.trim(); if (next && next !== seat.label && seat.keys) changeShortcut(seat.id, { label: next, keys: seat.keys }); else event.target.value = seat.label; }}
            onKeyDown={(event) => { if (event.key === 'Enter') event.currentTarget.blur(); }} /></label>
            <div className="row plain"><b>Raccourci</b>{seat.own?.use ? <span>Choisi sur l’iPad</span>
              : <button type="button" className="keys" key={seat.id} aria-label={`Raccourci de ${seat.label}`} onClick={() => setRecording(seat.id)} onBlur={() => setRecording(null)} onKeyDown={(event) => record(event, seat.id, seat.label)}>
                {recording === seat.id ? 'Appuyez…' : shortcutName(seat.keys)}</button>}</div></div>
          {seat.own && <button type="button" className="quiet" onClick={() => changeShortcut(seat.id, null)}>Rétablir « {seat.original} »</button>}
        </> : <p className="foot">Touchez un outil pour changer son raccourci.</p>}
        {feedback && <p className="foot" role="status">{feedback}</p>}
      </div>
    </div>
    {app === 'houdini' && !snapshot && <button type="button" className="quiet" onClick={() => void api.enableHoudini()
      .then(() => setFeedback('Connecteur activé. Redémarrez Houdini 22.'))
      .catch((error) => setFeedback(String(error)))}>Installer le connecteur Houdini 22</button>}
    {snapshot && (changes.length > 0 || previous !== snapshot.version) && <div className="group">
      <div className="row plain"><b>{previous && previous !== snapshot.version ? `${previous} → ` : ''}{snapshot.version}</b>
        {previous !== snapshot.version && <button type="button" className="keys" onClick={() => {
          localStorage.setItem('approved-version-' + app, snapshot.version);
          setFeedback('Version mémorisée');
        }}>Mémoriser cette version</button>}</div>
      {changes.map((change) => <div className="row plain" key={change.id}><b>{change.page} · {change.label}</b>
        <button type="button" className="keys" onClick={() => changeShortcut(change.id, change)}>{shortcutName(change.before)} → {shortcutName(change.keys)} · Appliquer</button></div>)}
    </div>}
  </div>;
}
