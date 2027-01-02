import { invoke } from '@tauri-apps/api/core';
import { listen } from '@tauri-apps/api/event';

export interface SessionInfo {
  id: string; deviceId: string; deviceName: string; deviceKind: string; ip: string; startedAt: number;
  permission: 'control' | 'view'; streaming: boolean; video?: { codec: string; width: number; height: number; fps: number; targetKbps: number; hardware: boolean; encoder: string };
  stats?: { captureFps: number; sentFps: number; captureMs: number; encodeMs: number; sentKbps: number; inputProcessMs: number };
  rttMs?: number; activeApp?: string; viaRelay: boolean; link: 'lan' | 'usb' | 'relay'; localIp?: string;
}
export type TabletKind = 'ipad' | 'iphone' | 'apple' | 'android';
export interface UsbTablet { id: string; kind: TabletKind; name: string; vendorId: number; productId: number; driverMissing: boolean; }
export interface UsbLink {
  id: string; alias: string; description: string; interfaceIndex: number; localIp: string; peerIp?: string | null; kind: TabletKind; deviceName: string; url: string;
  network: 'public' | 'private' | 'domain' | 'unknown'; firewall: 'allowed' | 'blocked' | 'unknown'; internet: boolean; simulated: boolean;
}
export interface UsbStatus { enabled: boolean; devices: UsbTablet[]; links: UsbLink[]; }
/** The direct USB cable path to the iPad app (Apple USB service, no network). */
export interface CableStatus { service: boolean; devices: number; ready: number; }
export interface RelayStatus { state: 'disabled' | 'connecting' | 'connected' | 'error'; url?: string | null; error?: string | null; connectedAt?: number | null; udp: boolean; }
export interface PairingRequest { id: string; deviceId: string; deviceName: string; deviceKind: string; ip: string; sas: string; method: string; createdAt: number; expiresAt: number; }
export interface AgentStatus {
  running: boolean; error?: string; startedAt?: number; computerName: string; agentId: string; fingerprint: string; hostname: string; port: number; addresses: string[];
  networkMode: 'local-only' | 'remote-access'; relay: RelayStatus; sessions: SessionInfo[]; pendingPairing?: PairingRequest; connectWindowOpen: boolean;
  caps: { encoders: { codec: string; hardware: boolean; name: string }[]; displays: { id: string; name: string; width: number; height: number; refreshHz: number; primary: boolean }[]; activeDisplayId: string; pen: boolean; touch: boolean; maxFps: number };
  lockedSources: number; storeIntegrityWarning: boolean; version: string; usb: UsbStatus; cable: CableStatus;
}
export interface Permissions { screenRecording: boolean; accessibility: boolean; }
export type PermissionKind = 'screen-recording' | 'accessibility';
export interface Device { id: string; name: string; kind: string; pairedAt: number; lastSeenAt?: number; lastIp?: string; status: 'trusted' | 'untrusted' | 'revoked'; permission: 'control' | 'view'; pairingMethod: string; online: boolean; fingerprintDisplay: string; }
export interface ConnectInfo { url: string; qrSvg: string; code: string; expiresAt: number; computerName: string; fingerprint: string; setupUrl?: string; setupQrSvg?: string; authorityFingerprint: string; }
export interface AuditEntry { ts: number; severity: 'info' | 'notice' | 'warning' | 'critical'; kind: string; message: string; ip?: string; deviceName?: string; }
export interface Settings {
  schema: number; computerName: string;
  network: { mode: 'local-only' | 'remote-access'; httpsPort: number; advertiseMdns: boolean; allowNearbyPairing: boolean; relayUrl?: string | null; relayToken?: string | null; stunServers: string[]; usbDirect: boolean };
  security: { confirmEveryConnection: boolean; sessionMaxMinutes: number; trustExpiryDays: number; lockoutThreshold: number; lockoutMinutes: number; pairingTimeoutSeconds: number; notifyOnConnect: boolean; emergencyShortcut: string };
  streaming: { video: { profile: string; resolution: string; fps: 'auto' | number; bitrate: string; codec: string }; encoder: 'auto' | 'hardware-only' | 'software'; allowClientOverrides: boolean };
  input: { allowKeyboard: boolean; allowMouse: boolean; allowPen: boolean; allowTouch: boolean; penMode: 'windows-ink' | 'mouse'; detectActiveApp: boolean };
  display: { displayId?: string; preventSleep: boolean; sendVideo: boolean };
  advanced: { developerLoopback: boolean; verboseLogging: boolean; startServiceOnLaunch: boolean; launchAtLogin: boolean };
}

const isTauri = '__TAURI_INTERNALS__' in window;
const demoSettings: Settings = {
  schema: 1, computerName: "Bryan's MacBook Pro", network: { mode: 'local-only', httpsPort: 47800, advertiseMdns: true, allowNearbyPairing: true, stunServers: [], usbDirect: true },
  security: { confirmEveryConnection: false, sessionMaxMinutes: 720, trustExpiryDays: 90, lockoutThreshold: 5, lockoutMinutes: 15, pairingTimeoutSeconds: 120, notifyOnConnect: true, emergencyShortcut: 'Super+Alt+Shift+Backspace' },
  streaming: { video: { profile: 'max-quality', resolution: '2160p', fps: 'auto', bitrate: 'max', codec: 'auto' }, encoder: 'auto', allowClientOverrides: true },
  input: { allowKeyboard: true, allowMouse: true, allowPen: true, allowTouch: true, penMode: 'windows-ink', detectActiveApp: true }, display: { preventSleep: true, sendVideo: true },
  advanced: { developerLoopback: false, verboseLogging: false, startServiceOnLaunch: true, launchAtLogin: false },
};
let demoStatus: AgentStatus = { running: true, computerName: demoSettings.computerName, agentId: 'desktop-preview', fingerprint: '78ED 88B6 50AB 3F4C', hostname: 'vp-preview.local', port: 47800, addresses: ['https://vp-preview.local:47800'], networkMode: 'local-only', relay: { state: 'disabled', udp: false }, sessions: [], connectWindowOpen: false, caps: { encoders: [{ codec: 'h264', hardware: true, name: 'Apple H.264 (VideoToolbox)' }, { codec: 'hevc', hardware: true, name: 'Apple HEVC (VideoToolbox)' }], displays: [{ id: '1', name: 'Built-in Retina Display', width: 2560, height: 1600, refreshHz: 60, primary: true }], activeDisplayId: '1', pen: true, touch: false, maxFps: 60 }, lockedSources: 0, storeIntegrityWarning: false, version: '0.11.0',
  cable: { service: true, devices: 1, ready: 1 },
  usb: { enabled: true, devices: [], links: [] } };
// Browser preview of a running session: open the page with #live, or #pair for a pairing request.
const demoDevices: Device[] = location.hash ? [{ id: 'demo', name: 'iPad de Bryan', kind: 'ipad', pairedAt: Date.now(), lastSeenAt: Date.now(), lastIp: '127.0.0.1', status: 'trusted', permission: 'control', pairingMethod: 'code', online: location.hash === '#live', fingerprintDisplay: '78ED 88B6 50AB 3F4C' }] : [];
const demoStream = () => location.hash !== '#live' ? {} : { sessions: [{ id: 'demo', deviceId: 'demo', deviceName: 'iPad de Bryan', deviceKind: 'ipad', ip: '127.0.0.1', startedAt: 0, permission: 'control' as const, streaming: true, viaRelay: false, link: 'usb' as const, activeApp: 'blender.exe', rttMs: 4 + Math.random() * 2, video: { codec: 'h264', width: 1728, height: 1080, fps: 60, targetKbps: 40000, hardware: true, encoder: 'Apple H.264' }, stats: { captureFps: 60, sentFps: 60, captureMs: 1, encodeMs: 6, sentKbps: 9000, inputProcessMs: 0.2 } }] };
const demoPairing = () => location.hash !== '#pair' ? {} : { pendingPairing: { id: 'p', deviceId: 'demo', deviceName: 'iPad de Bryan', deviceKind: 'ipad', ip: '127.0.0.1', sas: '482 913', method: 'code', createdAt: 0, expiresAt: 0 } };


export interface Ring { updated: number; items: Record<string, { label: string; keys: number[]; use?: string }> }
/** How the iPad shows its icons. */
export interface Look { icons: 'color' | 'dark' | 'clear' | 'tint'; tint: string }
let demoRing: Ring = { updated: 0, items: {} };
/** The ring of a program the user added; its shortcuts are in `Ring.items`, under its id. */
export interface Profile { id: string; name: string; exe: string; tint: string; icon?: string }
export interface PcApp { name: string; exe: string; path: string; running: boolean }
/** A ring read from a file. */
export interface Package { format: string; version: number; app: string; name: string; tint?: string; icon?: string; items: Ring['items'] }
/** What a file holds. `blocked` are the harmful shortcuts already taken out of `package`. */
export interface Shared { package: Package; blocked: Ring['items'][string][]; replaces?: string }
let demoProfiles: Profile[] = [];
const demoIcon = (tint: string) => btoa(`<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" rx="15" fill="${tint}"/><circle cx="32" cy="32" r="14" fill="#fff"/></svg>`);
const demoApps: PcApp[] = [['Figma', true], ['Adobe Premiere Pro 2027', true], ['Google Chrome', false], ['OBS Studio', false], ['Obsidian', false], ['Unreal Engine', false], ['Word', false]]
  .map(([name, running]) => ({ name: name as string, exe: `${(name as string).toLowerCase()}.exe`, path: name as string, running: running as boolean }));
const demoTint = (name: string) => ['#a259ff', '#2a7bd1', '#d2452f', '#1f9d61', '#c4457a'][name.length % 5]!;
/** Icons are PNG; the browser preview draws its own. */
export const iconUrl = (icon: string) => `data:image/${icon.startsWith('PHN2') ? 'svg+xml' : 'png'};base64,${icon}`;

export const api = {
  enableHoudini: () => invoke<void>('enable_houdini'),
  shortcuts: (app: string) => isTauri ? invoke<{version: string; bindings: Record<string, number[]>} | null>('shortcut_snapshot', {app}) : Promise.resolve(null),
  look: () => isTauri ? invoke<Look>('get_look') : Promise.resolve<Look>({ icons: (new URLSearchParams(location.search).get('icons') ?? 'color') as Look['icons'], tint: '#9b5cf6' }),
  ring: () => isTauri ? invoke<Ring>('get_ring') : Promise.resolve(demoRing),
  setRing: async (items: Ring['items']) => isTauri ? invoke<Ring>('set_ring', { items }) : (demoRing = { updated: Date.now(), items }),
  keyNames: () => isTauri ? invoke<Record<number, string>>('key_names') : Promise.resolve<Record<number, string>>({}),
  profiles: () => isTauri ? invoke<Profile[]>('get_profiles') : Promise.resolve(demoProfiles),
  apps: () => isTauri ? invoke<PcApp[]>('list_apps') : Promise.resolve(demoApps),
  appIcon: (path: string) => isTauri ? invoke<{ png: string; tint: string } | null>('app_icon', { path }) : Promise.resolve({ png: demoIcon(demoTint(path)), tint: demoTint(path) }),
  chooseApp: () => isTauri ? invoke<PcApp | null>('choose_app') : Promise.resolve(null),
  addProfile: async ({ name, exe, path }: PcApp): Promise<Profile> => {
    if (isTauri) return invoke<Profile>('add_profile', { name, exe, path });
    const profile = { id: `x${(demoProfiles.length + 1).toString().padStart(8, '0')}`, name, exe, tint: demoTint(name), icon: demoIcon(demoTint(name)) };
    demoProfiles = [...demoProfiles, profile];
    const starter: [string, number[]][] = [['Copier', [17, 67]], ['Coller', [17, 86]], ['Rétablir', [17, 89]], ['Enregistrer', [17, 83]], ['Rechercher', [17, 70]], ['Tout', [17, 65]], ['Annuler', [17, 90]], ['Couper', [17, 88]]];
    demoRing = { updated: Date.now(), items: { ...demoRing.items, ...Object.fromEntries(starter.map(([label, keys], seat) => [`${profile.id}.main.${seat}`, { label, keys }])) } };
    return profile;
  },
  renameProfile: async (id: string, name: string) => { if (isTauri) await invoke('rename_profile', { id, name }); else demoProfiles = demoProfiles.map((p) => p.id === id ? { ...p, name } : p); },
  removeProfile: async (id: string) => { if (isTauri) await invoke('remove_profile', { id }); else demoProfiles = demoProfiles.filter((p) => p.id !== id); },
  exportProfile: (id: string) => isTauri ? invoke<boolean>('export_profile', { id }) : Promise.resolve(true),
  openProfile: () => isTauri ? invoke<Shared | null>('open_profile')
    : Promise.resolve({ package: { format: 'record-os-ring', version: 1, app: 'figma.exe', name: 'Figma', tint: demoTint('Figma'), icon: demoIcon(demoTint('Figma')), items: { 'main.0': { label: 'Cadre', keys: [70] } } }, blocked: [{ label: 'Enregistrer', keys: [18, 115] }, { label: 'Ouvrir', keys: [91, 82] }], replaces: demoProfiles[0]?.name } as Shared),
  /** The file that was double-clicked in the Finder, once. */
  openedProfile: () => isTauri ? invoke<Shared | null>('opened_profile') : Promise.resolve(null),
  onRingFile: (callback: () => void) => isTauri ? listen('ring-file', callback) : Promise.resolve(() => undefined),
  importProfile: (value: Package) => isTauri ? invoke<string>('import_profile', { package: value }) : Promise.resolve(demoProfiles[0]?.id ?? 'blender'),
  status: () => isTauri ? invoke<AgentStatus>('get_status') : Promise.resolve({ ...demoStatus, ...demoStream(), ...demoPairing() }),
  settings: () => isTauri ? invoke<Settings>('get_settings') : Promise.resolve(structuredClone(demoSettings)),
  devices: () => isTauri ? invoke<Device[]>('get_devices') : Promise.resolve(demoDevices),
  audit: (limit = 100) => isTauri ? invoke<AuditEntry[]>('get_audit', { limit }) : Promise.resolve([]),
  service: async (running: boolean) => { if (isTauri) await invoke('set_service', { running }); else demoStatus = { ...demoStatus, running }; },
  openConnect: async (refresh = false) => isTauri ? invoke<ConnectInfo>('open_connect', { refresh }) : { url: 'https://vp-preview.local:47800/', qrSvg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><rect width="10" height="10" fill="white"/><path d="M1 1h3v3H1zm5 0h3v3H6zM1 6h3v3H1zm5 0h1v1H6zm2 0h1v3H8zM6 8h1v1H6z" fill="black"/></svg>', code: '482 913', expiresAt: Date.now() + 120000, computerName: demoSettings.computerName, fingerprint: demoStatus.fingerprint, authorityFingerprint: 'A1:B2:C3:D4' },
  closeConnect: () => isTauri ? invoke('close_connect') : Promise.resolve(),
  respondPairing: (id: string, approve: boolean) => invoke<boolean>('respond_pairing', { id, approve }),
  deviceAction: (id: string, action: string, value?: string) => invoke<boolean>('device_action', { id, action, value }),
  saveSettings: async (settings: Settings) => { if (isTauri) await invoke('save_settings', { settings }); else { Object.assign(demoSettings, structuredClone(settings)); demoStatus = { ...demoStatus, networkMode: settings.network.mode }; } },
  emergency: () => isTauri ? invoke<number>('emergency_disconnect') : Promise.resolve(0),
  unlock: () => isTauri ? invoke('unlock_sources') : Promise.resolve(),
  allowUsbLink: async (id: string) => { if (isTauri) await invoke('allow_usb_link', { id }); else demoStatus = { ...demoStatus, usb: { ...demoStatus.usb, links: demoStatus.usb.links.map((l) => l.id === id ? { ...l, network: 'private', firewall: 'allowed', internet: false } : l) } }; },
  permissions: () => isTauri ? invoke<Permissions>('get_permissions') : Promise.resolve({ screenRecording: true, accessibility: location.hash !== '#permissions' }),
  requestPermission: (kind: PermissionKind) => isTauri ? invoke('request_permission', { kind }) : Promise.resolve(),
  onEvent: (callback: () => void) => isTauri ? listen('agent-event', callback) : Promise.resolve(() => undefined),
};
