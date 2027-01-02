/*
 * USB cable tunnel end-to-end test, without an iPad. A fake Apple USB service stands in for
 * usbmuxd, and this script plays the iPad app: it accepts the tunnel the agent opens, pairs through
 * it over TLS, starts video and acknowledges frames. The frames are the real capture of this PC's
 * screen encoded to H.264; they never leave the loopback interface and are not stored.
 *
 * Run: node --experimental-strip-types test/e2e-cable.ts   (after `cargo build -p vp-agent`, Windows)
 */
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createCipheriv, createDecipheriv, createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer, type AddressInfo, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { ClientHandshake, generateDeviceIdentity, b64u, type SessionKeys } from '../src/index.ts';

const root = resolve(import.meta.dirname, '../../..');
const exe = process.env.VP_AGENTD ?? join(root, 'agent/target/debug/vp-agentd.exe');
const IPAD_PORT = 47810;
const HTTPS_PORT = 47900;
// Only this test process talks to the agent's self-signed certificate.
process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0';

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
let output = '';
async function until<T>(what: string, check: () => T | undefined | false, timeoutMs = 20_000): Promise<T> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const value = check();
    if (value) return value;
    await sleep(50);
  }
  throw new Error(`timed out waiting for ${what}\n--- agent output ---\n${output}`);
}

// --- Fake Apple USB service ------------------------------------------------------------------
let plugged = true;
const armed: { socket: Socket; preamble: Record<string, unknown> }[] = [];
const tunnels = new Set<Socket>();

function reply(socket: Socket, body: string): void {
  const xml = Buffer.from(`<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>${body}</dict></plist>`);
  const header = Buffer.alloc(16);
  [16 + xml.length, 1, 8, 1].forEach((word, i) => header.writeUInt32LE(word, i * 4));
  socket.write(Buffer.concat([header, xml]));
}

const usbmux = createServer((socket) => {
  socket.on('error', () => undefined);
  let buffer = Buffer.alloc(0);
  const onRequest = (chunk: Buffer) => {
    buffer = Buffer.concat([buffer, chunk]);
    if (buffer.length < 16 || buffer.length < buffer.readUInt32LE(0)) return;
    const body = buffer.subarray(16, buffer.readUInt32LE(0)).toString();
    socket.off('data', onRequest);
    if (body.includes('<string>ListDevices</string>')) {
      const device = '<dict><key>DeviceID</key><integer>5</integer><key>Properties</key><dict><key>ConnectionType</key><string>USB</string></dict></dict>';
      reply(socket, `<key>DeviceList</key><array>${plugged ? device : ''}</array>`);
      return;
    }
    const port = Number(/<key>PortNumber<\/key><integer>(\d+)<\/integer>/.exec(body)?.[1]);
    const swapped = ((port & 0xff) << 8) | (port >> 8);
    if (!plugged || swapped !== IPAD_PORT) {
      reply(socket, '<key>MessageType</key><string>Result</string><key>Number</key><integer>3</integer>');
      return;
    }
    reply(socket, '<key>MessageType</key><string>Result</string><key>Number</key><integer>0</integer>');
    tunnels.add(socket);
    let line = Buffer.alloc(0);
    const onPreamble = (data: Buffer) => {
      line = Buffer.concat([line, data]);
      const end = line.indexOf(10);
      if (end < 0) return;
      socket.off('data', onPreamble);
      socket.pause();
      armed.push({ socket, preamble: JSON.parse(line.subarray(0, end).toString()) });
    };
    socket.on('data', onPreamble);
  };
  socket.on('data', onRequest);
});

// The iPad app pipes its own WebSocket client into the waiting tunnel: same here.
const bridge = createServer((client) => {
  const tunnel = armed.shift()?.socket;
  if (!tunnel) return client.destroy();
  client.on('error', () => tunnel.destroy());
  tunnel.on('error', () => client.destroy());
  tunnel.on('close', () => client.destroy());
  client.on('close', () => tunnel.destroy());
  client.pipe(tunnel);
  tunnel.pipe(client);
});

// --- Encrypted channel, text and binary --------------------------------------------------------
const u32 = (n: number) => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
const u64 = (n: number) => { const b = Buffer.alloc(8); b.writeBigUInt64BE(BigInt(n)); return b; };

class Cipher {
  seq = 0;
  private readonly key: Buffer;
  private readonly direction: number;
  constructor(key: Uint8Array, direction: number) {
    this.key = Buffer.from(key);
    this.direction = direction;
  }
  private parameters() {
    return {
      iv: Buffer.concat([u32(this.direction), u64(this.seq)]),
      aad: Buffer.concat([Buffer.from('Vision-Pro/1 frame'), u32(this.direction), u32(0), u64(this.seq)]),
    };
  }
  seal(plain: Buffer): Buffer {
    const { iv, aad } = this.parameters();
    const cipher = createCipheriv('aes-256-gcm', this.key, iv);
    cipher.setAAD(aad);
    const out = Buffer.concat([cipher.update(plain), cipher.final(), cipher.getAuthTag()]);
    this.seq++;
    return out;
  }
  open(data: Buffer): Buffer {
    const { iv, aad } = this.parameters();
    const decipher = createDecipheriv('aes-256-gcm', this.key, iv);
    decipher.setAAD(aad);
    decipher.setAuthTag(data.subarray(data.length - 16));
    const out = Buffer.concat([decipher.update(data.subarray(0, data.length - 16)), decipher.final()]);
    this.seq++;
    return out;
  }
}

/** Plays the iPad: handshake, then encrypted JSON and binary messages. */
async function connect(port: number, mode: 'pair' | 'auth', identity: Awaited<ReturnType<typeof generateDeviceIdentity>>) {
  const socket = new WebSocket(`wss://127.0.0.1:${port}/ws`);
  socket.binaryType = 'arraybuffer';
  const inbox: (string | Buffer)[] = [];
  let closed = false;
  socket.onmessage = (event) => inbox.push(typeof event.data === 'string' ? event.data : Buffer.from(event.data as ArrayBuffer));
  socket.onclose = () => { closed = true; };
  const next = () => until('a message', () => inbox.shift() ?? (closed ? 'closed' : undefined));
  const json = async () => JSON.parse(String(await next())) as Record<string, any>;

  const handshake = new ClientHandshake(identity, 'Cable iPad', 'ipad', mode, undefined);
  const hello = await json();
  assert.equal(hello.t, 'hello');
  const init = await handshake.onHello(hello as never);
  socket.send(JSON.stringify({ t: 'init', v: 1, mode, clientEph: init.clientEph, nC: init.nC, deviceId: identity.deviceId, devicePub: b64u(identity.publicRaw), deviceName: 'Cable iPad', deviceKind: 'ipad' }));
  const reveal = await json();
  const { sig, keys } = await handshake.onReveal(reveal as never);
  const tx = new Cipher((keys as SessionKeys & { c2s: Uint8Array }).c2s, 1);
  const rx = new Cipher((keys as SessionKeys & { s2c: Uint8Array }).s2c, 2);
  socket.send(JSON.stringify({ t: 'prove', sig }));

  const sendJson = (message: object) => {
    const seq = tx.seq;
    const data = tx.seal(Buffer.from(JSON.stringify(message))).toString('base64url');
    socket.send(JSON.stringify({ t: 'enc', e: 0, s: seq, d: data }));
  };
  const sendBinary = (plain: Buffer) => {
    const header = Buffer.concat([Buffer.from('VB'), u32(0), u64(tx.seq)]);
    socket.send(Buffer.concat([header, tx.seal(plain)]));
  };
  /** Next decrypted message: an object, or the plaintext of a binary message. */
  const receive = async (): Promise<Record<string, any> | Buffer> => {
    const message = await next();
    if (message === 'closed') return { t: 'closed' };
    if (typeof message === 'string') {
      const frame = JSON.parse(message);
      assert.equal(frame.t, 'enc', message);
      assert.equal(frame.s, rx.seq);
      return JSON.parse(rx.open(Buffer.from(frame.d, 'base64url')).toString());
    }
    assert.equal(message.subarray(0, 2).toString(), 'VB');
    assert.equal(Number(message.readBigUInt64BE(6)), rx.seq);
    return rx.open(message.subarray(14));
  };
  if (mode === 'pair') sendJson({ t: 'pair.request' });
  return { socket, sendJson, sendBinary, receive };
}

function nalTypes(data: Buffer): number[] {
  const types: number[] = [];
  for (let i = 0; i + 3 < data.length; i++) {
    if (data[i] === 0 && data[i + 1] === 0 && data[i + 2] === 1) {
      types.push(data[i + 3]! & 0x1f);
      i += 3;
    }
  }
  return types;
}

const home = mkdtempSync(join(tmpdir(), 'vp-cable-'));
await new Promise<void>((done) => usbmux.listen(0, '127.0.0.1', done));
await new Promise<void>((done) => bridge.listen(0, '127.0.0.1', done));
const bridgePort = (bridge.address() as AddressInfo).port;
writeFileSync(join(home, 'settings.json'), JSON.stringify({ schema: 2, network: { mode: 'local-only', httpsPort: HTTPS_PORT, advertiseMdns: false } }));
// A program the user gave a ring to: the smallest valid PNG stands for its icon.
const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
const program = { id: 'x0a1b2c3d', name: 'Figma', exe: 'figma.exe', tint: '#a259ff', icon: PNG };
writeFileSync(join(home, 'profiles.json'), JSON.stringify([program]));
const agent = spawn(exe, ['--approve-all'], {
  env: { ...process.env, VISION_PRO_HOME: home, RUST_LOG: 'info,str0m=warn', VP_USBMUX_ADDR: `127.0.0.1:${(usbmux.address() as AddressInfo).port}` },
  stdio: ['pipe', 'pipe', 'pipe'],
});
for (const stream of [agent.stdout, agent.stderr]) {
  stream.setEncoding('utf8');
  stream.on('data', (chunk: string) => { output += chunk; });
}

try {
  const first = await until('the agent to arm a tunnel', () => armed[0]);
  assert.equal(first.preamble.vp, 1);
  for (const key of ['id', 'name', 'host', 'fp', 'ca']) assert.ok(first.preamble[key], `preamble ${key}`);
  assert.equal(createHash('sha256').update('x').digest().length, 32);
  console.log('✓ the PC introduces itself over the cable');

  const identity = await generateDeviceIdentity();
  const ipad = await connect(bridgePort, 'pair', identity);
  const seen: string[] = [];
  let ready: Record<string, any> | undefined;
  while (!ready) {
    const message = (await ipad.receive()) as Record<string, any>;
    seen.push(message.t);
    assert.notEqual(message.t, 'closed', seen.join(' '));
    if (message.t === 'session.ready') ready = message;
  }
  assert.equal(ready.link, 'usb');
  console.log(`✓ pairing and session through the cable (${seen.join(' → ')})`);
  await until('a new idle tunnel', () => armed.length === 1);
  console.log('✓ a new tunnel is armed for the next session');

  ipad.sendJson({ t: 'cable.offer', video: { profile: 'low-latency', resolution: 'auto', fps: 'auto', bitrate: 'auto', codec: 'auto' }, display: { width: 2388, height: 1668, refreshHz: 120 } });
  let answer: Record<string, any> | undefined;
  const videos: Buffer[] = [];
  const control: string[] = [];
  const messages: Record<string, any>[] = [];
  const read = async () => {
    const message = await ipad.receive();
    if (Buffer.isBuffer(message)) {
      if (message[0] === 1) videos.push(message);
      return message;
    }
    if (message.t === 'cable.answer') answer = message;
    else if (message.t === 'cable.control') { control.push((message.m as any).t); messages.push(message.m as any); }
    else assert.fail(`unexpected ${JSON.stringify(message)}`);
    return undefined;
  };
  const ack = (frame: Buffer) => ipad.sendBinary(Buffer.concat([Buffer.from([4]), frame.subarray(4, 8)]));

  // Receive frames and acknowledge each one.
  while (videos.length < 4) {
    const before = videos.length;
    await read();
    if (videos.length > before) ack(videos.at(-1)!);
  }
  assert.ok(answer, 'cable.answer first');
  const keyframe = videos[0]!;
  assert.equal(keyframe[1], 1, 'the first frame is a keyframe');
  const types = nalTypes(keyframe.subarray(8));
  for (const type of [7, 8, 5]) assert.ok(types.includes(type), `NAL ${type} in first frame: ${types}`);
  console.log(`✓ H.264 ${answer.video.width}×${answer.video.height}@${answer.video.fps} (${answer.video.encoder}), keyframe with SPS/PPS`);

  ipad.sendJson({ t: 'cable.control', m: { t: 'ping', id: 7, t0: 1 } });
  ipad.sendBinary(Buffer.from([3, 10, 0, 0, 0])); // input: release all (injects nothing)
  while (!control.includes('pong')) {
    const before = videos.length;
    await read();
    if (videos.length > before) ack(videos.at(-1)!);
  }
  console.log('✓ control messages and input travel through the cable');

  /** Keeps the pictures flowing until a control message matches. */
  const controlled = async (what: string, match: (m: Record<string, any>) => boolean) => {
    const deadline = Date.now() + 15_000;
    for (;;) {
      const found = messages.find(match);
      if (found) return found;
      assert.ok(Date.now() < deadline, `no ${what}: ${control.join(' ')}`);
      const before = videos.length;
      await read();
      if (videos.length > before) ack(videos.at(-1)!);
    }
  };
  const listed = await controlled('ring.profiles', (m) => m.t === 'ring.profiles');
  assert.deepEqual(listed.profiles, [{ id: program.id, name: 'Figma', exe: program.exe, tint: '#a259ff' }]);
  assert.equal(listed.adopts, true);
  const icon = await controlled('ring.icon', (m) => m.t === 'ring.icon');
  assert.deepEqual([icon.id, icon.png], [program.id, PNG]);
  writeFileSync(join(home, 'profiles.json'), JSON.stringify([{ ...program, name: 'Figma Desktop' }]));
  await controlled('the new name', (m) => m.t === 'ring.profiles' && m.profiles[0]?.name === 'Figma Desktop');
  const items = { 'x0a1b2c3d.main.0': { label: 'Vue', keys: [], use: 'folder' }, 'x0a1b2c3d.f0.1': { label: 'Zoom', keys: [90] } };
  const updated = Date.now();
  ipad.sendJson({ t: 'cable.control', m: { t: 'ring.save', updated, items } });
  ipad.sendJson({ t: 'cable.control', m: { t: 'ping', id: 9, t0: 1 } });
  await controlled('pong', (m) => m.t === 'pong' && m.id === 9);
  const kept = await until('the ring on disk', () => {
    try { return JSON.parse(readFileSync(join(home, 'ring.json'), 'utf8')) as Record<string, any>; } catch { return undefined; }
  });
  assert.equal(kept.updated, updated);
  assert.equal(kept.items['x0a1b2c3d.main.0'].use, 'folder');
  console.log('✓ the programs added on the PC reach the iPad with their icon, and its edits come back');

  // A white ring made on the iPad: its shortcuts, then the ring, then its removal.
  const white = { id: 'x00c0ffee', name: 'Ma roue', exe: '', tint: '#ffffff' };
  const command = (m: Record<string, unknown>) => ipad.sendJson({ t: 'cable.control', m });
  const disk = () => JSON.parse(readFileSync(join(home, 'profiles.json'), 'utf8')) as Record<string, any>[];
  command({ t: 'ring.save', updated: updated + 1, items: { ...items, 'x00c0ffee.main.0': { label: 'Copier', keys: [17, 67] } } });
  command({ t: 'ring.adopt', ...white });
  await controlled('the ring taken', (m) => m.t === 'ring.adopted' && m.id === white.id);
  assert.deepEqual(disk().map((p) => [p.id, p.name, p.exe]), [[program.id, 'Figma Desktop', program.exe], [white.id, 'Ma roue', '']]);
  await controlled('the list with it', (m) => m.t === 'ring.profiles' && m.profiles.length === 2);
  command({ t: 'ring.adopt', ...white, id: '../escape' });
  command({ t: 'ring.adopt', ...white, name: 'Mon dessin' });
  await controlled('the new name taken', (m) => m.t === 'ring.adopted' && m.id === white.id && disk().some((p) => p.name === 'Mon dessin'));
  assert.equal(disk().length, 2);
  command({ t: 'ring.forget', id: white.id });
  await controlled('the ring forgotten', (m) => m.t === 'ring.adopted' && disk().length === 1);
  assert.deepEqual(disk().map((p) => p.id), [program.id]);
  console.log('✓ a ring made on the iPad is kept by the PC, renamed and removed');

  ipad.sendJson({ t: 'cable.control', m: { t: 'client.log', text: 'interface was busy\nfor 900 ms' } });
  while (!output.includes('iPad: interface was busyfor 900 ms')) {
    const before = videos.length;
    await read();
    if (videos.length > before) ack(videos.at(-1)!);
  }
  console.log('✓ what the iPad notices reaches the log of the PC');

  // A drawing tablet without a picture: the PC still answers, maps input and sends no video.
  const offer = { t: 'cable.offer', video: { profile: 'low-latency', resolution: 'auto', fps: 'auto', bitrate: 'auto', codec: 'auto' }, display: { width: 2388, height: 1668, refreshHz: 120 } };
  answer = undefined;
  ipad.sendJson({ ...offer, pictureless: true });
  while (!answer) await read();
  assert.equal((answer as Record<string, any>).video.pictureless, true);
  const silentFrom = videos.length;
  control.length = 0;
  ipad.sendJson({ t: 'cable.control', m: { t: 'app.command', command: 'brush', value: 'Grab' } });
  ipad.sendJson({ t: 'cable.control', m: { t: 'ping', id: 8, t0: 1 } });
  while (!control.includes('pong')) await read();
  assert.equal(videos.length, silentFrom, 'no picture in drawing-tablet mode');
  console.log('✓ drawing-tablet mode: answered, pong received, no video');

  // And the picture comes back on demand.
  answer = undefined;
  ipad.sendJson(offer);
  while (!answer || videos.length === silentFrom) await read();
  assert.equal((answer as Record<string, any>).video.pictureless, false);
  ack(videos.at(-1)!);
  console.log('✓ the picture comes back');

  // Without acknowledgements the PC must stop sending instead of queueing old pictures.
  const stalledFrom = videos.length;
  const stopAt = Date.now() + 1500;
  let pending = read();
  while (Date.now() < stopAt) {
    const done = await Promise.race([pending.then(() => true), sleep(100).then(() => false)]);
    if (done) pending = read();
  }
  const unacknowledged = videos.length - stalledFrom;
  // The window is 3, checked before encoding: one frame already inside the encoder still comes out.
  assert.ok(unacknowledged <= 4, `${unacknowledged} frames queued without acknowledgement`);
  console.log(`✓ flow control: ${unacknowledged} frame(s) sent without acknowledgement`);
  pending.catch(() => undefined);

  // Unplugging ends the session.
  plugged = false;
  for (const tunnel of tunnels) tunnel.destroy();
  await until('session end in the log', () => /disconnected \(/.test(output));
  console.log('✓ unplugging the cable ends the session');

  console.log('e2e cable OK');
  process.exitCode = 0;
} catch (error) {
  console.error(error);
  console.error(output.slice(-4000));
  process.exitCode = 1;
} finally {
  agent.kill();
  usbmux.close();
  bridge.close();
  setTimeout(() => {
    rmSync(home, { recursive: true, force: true });
    process.exit(process.exitCode ?? 0);
  }, 700);
}
