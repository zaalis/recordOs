import { Button, formatDuration, useToast } from '@vision-pro/design';
import { useCallback, useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { api, type AgentStatus, type AuditEntry, type ConnectInfo, type Device, type Look, type PairingRequest, type PermissionKind, type Permissions, type SessionInfo, type Settings, type Shared } from './api.ts';
import { Lenses, Switch } from './glass.tsx';
import { useDesktopLanguage } from './i18n.ts';
import { Chevron, Plate, Symbol, type Glyph } from './icons.tsx';
import { About, AdvancedPage, DisplayPage, InputPage, NetworkPage, PermissionNotices, PermissionsGroup, SecurityPage, StreamingPage, cableState, linkState } from './pages.tsx';
import { RingEditor } from './RingEditor.tsx';

/** The same three tabs as the iPad app. */
type Tab = 'home' | 'pair' | 'settings';
const TABS: { id: Tab; label: string; icon: Glyph }[] = [
  { id: 'home', label: 'Accueil', icon: 'display' }, { id: 'pair', label: 'Jumelage', icon: 'plus' }, { id: 'settings', label: 'Réglages', icon: 'sliders' },
];

type Section = 'network' | 'ring' | 'input' | 'display' | 'streaming' | 'latency' | 'security' | 'advanced' | 'about';
type Route = Section | `device:${string}`;
const SECTIONS: Record<Section, { label: string; icon: Glyph; color: string }> = {
  network: { label: 'Connexion', icon: 'cable', color: '#30b14f' },
  ring: { label: 'Roue des outils', icon: 'wheel', color: '#bf5af2' },
  input: { label: 'Apple Pencil et commandes', icon: 'pencil', color: '#ff9f0a' },
  display: { label: 'Écran', icon: 'display', color: '#0a84ff' },
  streaming: { label: 'Qualité', icon: 'gauge', color: '#5e5ce6' },
  latency: { label: 'Latence', icon: 'timer', color: '#ff375f' },
  security: { label: 'Sécurité', icon: 'lock', color: '#0a84ff' },
  advanced: { label: 'Démarrage', icon: 'power', color: '#30b14f' },
  about: { label: 'À propos', icon: 'info', color: '#7c7c82' },
};
const SETTINGS: Section[][] = [['network', 'ring', 'input'], ['display', 'streaming', 'latency'], ['security', 'advanced', 'about']];

const APPS: [RegExp, string][] = [[/^blender/, 'Blender'], [/^maya/, 'Maya'], [/^zbrush/, 'ZBrush'], [/^houdini/, 'Houdini'], [/^photoshop/, 'Photoshop']];
const milliseconds = (value?: number) => (value == null ? '—' : `${Math.round(value)} ms`);
/** All a running session shows: the creative application in front, and the milliseconds. */
const live = (session: SessionInfo) => [APPS.find(([exe]) => exe.test(session.activeApp ?? ''))?.[1], session.rttMs == null ? undefined : milliseconds(session.rttMs)]
  .filter(Boolean).join(' · ') || 'Connecté';
const deviceState = (device: Device) => (device.online ? 'Connecté' : device.status === 'trusted' ? 'Jumelé' : device.status === 'revoked' ? 'Révoqué' : 'À confirmer');

export function App() {
  useDesktopLanguage();
  const [tab, setTab] = useState<Tab>('home');
  const [route, setRoute] = useState<Route | null>(null);
  /** The page on the sliding sheet: it stays there while the sheet leaves. */
  const [sheet, setSheet] = useState<Route | null>(null);
  const [status, setStatus] = useState<AgentStatus | null>(null);
  const [settings, setSettings] = useState<Settings | null>(null);
  const [devices, setDevices] = useState<Device[]>([]);
  const [audit, setAudit] = useState<AuditEntry[]>([]);
  const [samples, setSamples] = useState<number[]>([]);
  const [permissions, setPermissions] = useState<Permissions | null>(null);
  const [look, setLook] = useState<Look>({ icons: 'color', tint: '#2f7bff' });
  const session = useRef<string | undefined>(undefined);
  /** A ring file opened from the Finder. */
  const [opened, setOpened] = useState<Shared | null>(null);
  const toast = useToast();

  useEffect(() => {
    const read = () => void api.openedProfile().then((file) => {
      if (file) { setOpened(file); setSheet('ring'); setRoute('ring'); }
    }, (error) => { toast(String(error), { icon: 'alert', tone: 'red' }); });
    read();
    let unsubscribe: () => void = () => {};
    void api.onRingFile(read).then((fn) => { unsubscribe = fn; });
    return () => unsubscribe();
  }, [toast]);

  const refresh = useCallback(async () => {
    const [nextStatus, nextSettings, nextDevices, nextAudit, nextLook, nextPermissions] = await Promise.all([api.status(), api.settings(), api.devices(), api.audit(100), api.look(), api.permissions()]);
    setStatus(nextStatus); setSettings(nextSettings); setDevices(nextDevices); setAudit(nextAudit); setLook(nextLook); setPermissions(nextPermissions);
    return nextStatus;
  }, []);

  useEffect(() => {
    const read = async () => {
      const current = (await refresh()).sessions[0];
      const fresh = current?.id !== session.current;
      session.current = current?.id;
      setSamples((all) => current?.rttMs == null ? (fresh ? [] : all) : [...(fresh ? [] : all), current.rttMs].slice(-60));
    };
    void read();
    const timer = window.setInterval(() => void read(), 1500);
    let unsubscribe: () => void = () => {};
    void api.onEvent(() => void refresh()).then((fn) => { unsubscribe = fn; });
    return () => { clearInterval(timer); unsubscribe(); };
  }, [refresh]);

  const attempt = async (work: () => Promise<unknown>) => {
    try { await work(); await refresh(); }
    catch (error) { toast(String(error), { icon: 'alert', tone: 'red' }); }
  };
  const save = async (next: Settings) => { setSettings(next); await attempt(() => api.saveSettings(next)); };
  const allow = (kind: PermissionKind) => attempt(() => api.requestPermission(kind));
  const open = (next: Route) => { setSheet(next); setRoute(next); };
  const back = () => setRoute(null);
  useEffect(() => {
    if (!route) return;
    const key = (event: KeyboardEvent) => { if (event.key === 'Escape' && !event.defaultPrevented) back(); };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [route]);

  if (!status || !settings) return <div className="desktop-loading"><span className="vp-spinner" /></div>;

  const page = { status, settings, save };
  const device = sheet?.startsWith('device:') ? devices.find((d) => d.id === sheet.slice(7)) : undefined;
  const respond = (request: PairingRequest, approve: boolean) => attempt(async () => {
    await api.respondPairing(request.id, approve);
    if (approve) { setTab('home'); back(); }
  });
  const line = (id: Section, value?: ReactNode) => <button type="button" className="row" key={id} onClick={() => open(id)}>
    <Plate name={SECTIONS[id].icon} color={SECTIONS[id].color} /><b>{SECTIONS[id].label}</b>{value}<Chevron /></button>;

  return (
    <div className="shell" data-icons={look.icons} style={{ '--tint': look.tint } as CSSProperties}>
      <Lenses />
      <main key={tab} className="page tab" data-under={route ? '' : undefined} inert={!!route}>
        {tab === 'home' && <Home status={status} permissions={permissions} allow={allow} devices={devices} attempt={attempt} pair={() => setTab('pair')} line={line} open={open} />}
        {tab === 'pair' && <Pairing status={status} start={() => attempt(() => api.service(true))} />}
        {tab === 'settings' && <><h1>Réglages</h1>{SETTINGS.map((group) => <div className="group" key={group[0]}>{group.map((id) => line(id))}</div>)}</>}
      </main>
      <main className="page detail" inert={!route} onTransitionEnd={(event) => { if (!route && event.target === event.currentTarget) setSheet(null); }}>
        {sheet && <header className="head"><button type="button" className="round glass" aria-label="Retour" onClick={back}><svg viewBox="0 0 11 19" aria-hidden="true"><path d="m9 2-7.500 7.500L9 17" /></svg></button>
          <h1>{device?.name ?? SECTIONS[sheet as Section]?.label ?? ''}</h1></header>}
        {sheet === 'network' && <NetworkPage {...page} />}
        {sheet === 'ring' && <RingEditor opened={opened} onSeen={() => setOpened(null)} />}
        {sheet === 'input' && <InputPage settings={settings} save={save} />}
        {sheet === 'display' && <DisplayPage {...page} />}
        {sheet === 'streaming' && <StreamingPage {...page} />}
        {sheet === 'latency' && <Latency status={status} samples={samples} />}
        {sheet === 'security' && <><PermissionsGroup permissions={permissions} allow={allow} /><SecurityPage {...page} audit={audit} /></>}
        {sheet === 'advanced' && <AdvancedPage {...page} />}
        {sheet === 'about' && <About status={status} />}
        {device && <DevicePage key={device.id} device={device} act={(action, value) => attempt(() => api.deviceAction(device.id, action, value))} onGone={back} />}
      </main>
      <div className="edge" />
      <nav className="tabs glass" aria-label="Navigation" style={{ '--i': TABS.findIndex((item) => item.id === tab) } as CSSProperties}>
        <span className="lens"><i key={tab} /></span>
        {TABS.map((item) => <button key={item.id} type="button" aria-current={tab === item.id ? 'page' : undefined} onClick={() => { setTab(item.id); back(); }}>
          <Symbol name={item.icon} /><span>{item.label}</span></button>)}
      </nav>
      {status.pendingPairing && <Approval key={status.pendingPairing.id} request={status.pendingPairing} respond={respond} />}
    </div>
  );
}

function Notice({ text, children }: { text: string; children?: ReactNode }) {
  return <div className="group" role="alert"><div className="row"><Plate name="alert" color="#ff9f0a" /><b className="wrap">{text}</b>{children}</div></div>;
}

/** This Mac and the tablet: once connected, both show the same picture. */
function Home({ status, permissions, allow, devices, attempt, pair, line, open }: { status: AgentStatus; permissions: Permissions | null; allow: (kind: PermissionKind) => Promise<void>; devices: Device[]; attempt: (work: () => Promise<unknown>) => Promise<void>; pair: () => void; line: (id: Section, value?: ReactNode) => ReactNode; open: (route: Route) => void }) {
  const session = status.sessions[0];
  const link = status.usb.links.find((l) => linkState(l).tone === 'orange');
  const paired = devices.some((d) => d.status === 'trusted');
  const plugged = status.cable.ready > 0 || status.cable.devices > 0;
  const idle = !status.running ? 'Arrêté' : !paired ? 'Jumelez votre iPad' : status.cable.ready > 0 ? 'Prêt' : plugged ? 'Ouvrez Record OS sur l’iPad' : 'Branchez l’iPad avec son câble';
  const cable = session ? live(session) : !status.usb.enabled ? 'Désactivé' : plugged ? 'iPad branché' : 'Aucun iPad';
  return <>
    <div className="hero" data-on={session ? '' : undefined}>
      <div className="duo" aria-hidden="true"><div className="pc"><div className="wall" /></div><div className="pad"><div className="wall" /></div></div>
      <h1>Record OS</h1>
      <div className="status" aria-live="polite"><span className="idle" aria-hidden={!!session}>{idle}</span><span className="live" aria-hidden={!session}>Connecté</span></div>
      {session ? <Button onClick={() => void attempt(api.emergency)}>Déconnecter</Button>
        : !status.running ? <Button variant="primary" onClick={() => void attempt(() => api.service(true))}>Démarrer</Button>
          : !paired && <Button variant="primary" onClick={pair}>Jumeler</Button>}
    </div>
    {permissions && <PermissionNotices permissions={permissions} allow={allow} />}
    {status.error && <Notice text={status.error} />}
    {status.storeIntegrityWarning && <Notice text="Le registre des appareils est endommagé : chaque connexion doit être autorisée." />}
    {!session && status.running && !status.cable.service && status.usb.enabled && <Notice text={cableState(status).text} />}
    {link && <Notice text={linkState(link).text} />}
    <div className="group">
      {line('network', <span data-on={session ? '' : undefined}>{cable}</span>)}
      {devices.map((d) => <button type="button" className="row" key={d.id} onClick={() => open(`device:${d.id}`)}>
        <Plate name="tablet" color="#0a84ff" /><b>{d.name}</b><span>{deviceState(d)}</span><Chevron /></button>)}
    </div>
    <div className="group">{line('ring')}{line('latency')}</div>
  </>;
}

function Approval({ request, respond }: { request: PairingRequest; respond: (request: PairingRequest, approve: boolean) => Promise<void> }) {
  const [busy, setBusy] = useState(false);
  const answer = (approve: boolean) => { setBusy(true); void respond(request, approve).finally(() => setBusy(false)); };
  return <div className="dialog-scrim"><section className="dialog" role="alertdialog" aria-modal="true" aria-labelledby="approval-title">
    <Plate name="tablet" color="#0a84ff" />
    <h2 id="approval-title">{request.deviceName}</h2>
    <p>Même nombre sur l’iPad ?</p>
    <b className="sas">{request.sas}</b>
    <div className="answers"><Button disabled={busy} onClick={() => answer(false)}>Refuser</Button><Button variant="primary" disabled={busy} onClick={() => answer(true)}>Autoriser</Button></div>
  </section></div>;
}

/** The code first; the QR code only for those who ask. */
function Pairing({ status, start }: { status: AgentStatus; start: () => Promise<void> }) {
  const [info, setInfo] = useState<ConnectInfo | null>(null);
  const [error, setError] = useState('');
  const [scan, setScan] = useState(false);
  const [now, setNow] = useState(() => Date.now());
  const open = useCallback(async (renew: boolean) => {
    try { setInfo(await api.openConnect(renew)); setNow(Date.now()); setError(''); } catch (reason) { setError(String(reason)); }
  }, []);
  useEffect(() => {
    if (!status.running) return;
    void open(false);
    const timer = window.setInterval(() => setNow(Date.now()), 1000);
    return () => { clearInterval(timer); void api.closeConnect(); };
  }, [status.running, open]);
  const remaining = info ? info.expiresAt - now : 0;
  // Never leave an expired code on screen.
  useEffect(() => { if (info && remaining <= 0 && !status.pendingPairing) void open(true); }, [info, remaining <= 0, status.pendingPairing, open]);
  useEffect(() => {
    if (!scan) return;
    const key = (event: KeyboardEvent) => { if (event.key === 'Escape') setScan(false); };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [scan]);

  const digits = info?.code.replace(/\D/g, '') ?? '';
  return <>
    <h1>Jumelage</h1>
    {error && <Notice text={error} />}
    {!status.running ? <Notice text="Record OS est arrêté."><Button size="sm" variant="primary" onClick={() => void start()}>Démarrer</Button></Notice>
      : info && <section className="pairing">
        <p>Code à saisir sur l’iPad</p>
        <div className="code" key={digits} role="text" aria-label={info.code}>{[...digits].map((digit, index) => <i key={index} style={{ animationDelay: `${index * 28}ms` }}>{digit}</i>)}</div>
        <small>{formatDuration(remaining)}</small>
        <Button variant="primary" size="lg" onClick={() => void open(true)}>Nouveau code</Button>
        <button type="button" className="quiet" onClick={() => setScan(true)}>Le code ne marche pas ?</button>
      </section>}
    {scan && info && <div className="dialog-scrim" onClick={(event) => { if (event.target === event.currentTarget) setScan(false); }}>
      <section className="dialog scan" role="dialog" aria-modal="true" aria-labelledby="scan-title">
        <h2 id="scan-title">Scannez ce QR code</h2>
        <img src={`data:image/svg+xml,${encodeURIComponent(info.qrSvg)}`} alt="QR code de jumelage" />
        <p>Sur l’iPad : Jumelage, puis « Scanner le QR code »</p>
        <Button autoFocus onClick={() => setScan(false)}>Fermer</Button>
      </section></div>}
  </>;
}

function DevicePage({ device, act, onGone }: { device: Device; act: (action: string, value?: string) => Promise<void>; onGone: () => void }) {
  const [name, setName] = useState(device.name);
  const [sure, setSure] = useState(false);
  const rename = () => { const next = name.trim(); if (next && next !== device.name) void act('rename', next); else setName(device.name); };
  return <>
    <div className="group">
      <label className="row plain"><b>Nom</b><input className="field" value={name} maxLength={48} onChange={(event) => setName(event.currentTarget.value)} onBlur={rename} onKeyDown={(event) => { if (event.key === 'Enter') event.currentTarget.blur(); }} /></label>
      <div className="row plain"><b>Contrôler le Mac</b><Switch label="Contrôler le Mac" checked={device.permission === 'control'} onChange={(control) => void act(control ? 'control' : 'view')} /></div>
    </div>
    <div className="group">
      <div className="row plain"><b>État</b><span data-on={device.online ? '' : undefined}>{deviceState(device)}</span></div>
      <div className="row plain"><b>Dernière connexion</b><span>{device.lastSeenAt ? new Date(device.lastSeenAt).toLocaleString('fr-FR', { dateStyle: 'medium', timeStyle: 'short' }) : '—'}</span></div>
      <div className="row plain"><b>Dernière adresse</b><span>{device.lastIp === '127.0.0.1' ? 'Câble USB' : device.lastIp ?? '—'}</span></div>
      <div className="row plain"><b>Clé</b><span className="mono">{device.fingerprintDisplay || '—'}</span></div>
    </div>
    <div className="answers">
      {device.status === 'untrusted' && <Button variant="primary" onClick={() => void act('trust')}>Faire confiance</Button>}
      {device.online && <Button onClick={() => void act('disconnect')}>Déconnecter</Button>}
      <Button variant="danger" onBlur={() => setSure(false)} onClick={() => { if (sure) void act('revoke').then(onGone); else setSure(true); }}>{sure ? 'Confirmer la suppression' : 'Supprimer'}</Button>
    </div>
  </>;
}

function Latency({ status, samples }: { status: AgentStatus; samples: number[] }) {
  const session = status.sessions[0];
  const sorted = [...samples].sort((a, b) => a - b);
  const at = (fraction: number) => milliseconds(sorted[Math.max(0, Math.ceil(sorted.length * fraction) - 1)]);
  const top = Math.max(20, ...samples);
  const stats: [string, string][] = [['Actuel', milliseconds(session?.rttMs)], ['Médiane', at(0.5)], ['Encodage', milliseconds(session?.stats?.encodeMs)]];
  return <>
    <div className="group">{stats.map(([label, value]) => <div className="row plain" key={label}><b>{label}</b><span className="number">{value}</span></div>)}</div>
    <div className="group plot" aria-hidden="true">{Array.from({ length: 60 }, (_, i) => samples[samples.length - 60 + i]).map((value, i) => <i key={i} style={{ height: value == null ? 3 : `${Math.max(4, (value / top) * 100)}%` }} />)}</div>
  </>;
}
