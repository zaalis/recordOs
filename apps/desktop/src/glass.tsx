import { useEffect, useRef, type PointerEvent } from 'react';

/** The springs of SwiftUI (duration, bounce), sampled once into CSS `linear()` curves. */
function spring(name: string, duration: number, bounce: number) {
  const w = (2 * Math.PI) / duration, z = 1 - bounce, total = (Math.log(1000) / (z * w)) * (bounce ? 1 : 1.35);
  const at = (t: number) => {
    if (!bounce) return 1 - Math.exp(-w * t) * (1 + w * t);
    const d = w * Math.sqrt(1 - z * z);
    return 1 - Math.exp(-z * w * t) * (Math.cos(d * t) + ((z * w) / d) * Math.sin(d * t));
  };
  const steps = Array.from({ length: 41 }, (_, i) => (i === 40 ? 1 : +at((total * i) / 40).toFixed(4)));
  document.documentElement.style.setProperty(`--${name}`, `linear(${steps.join()})`);
  document.documentElement.style.setProperty(`--${name}-t`, `${total.toFixed(3)}s`);
}
spring('smooth', 0.5, 0);
spring('snappy', 0.4, 0.15);
spring('bouncy', 0.5, 0.3);

/** A pill seen from above: its rim bends what is behind it, the middle leaves it straight. */
function refraction(w: number, h: number, rim: number): string {
  const canvas = Object.assign(document.createElement('canvas'), { width: w, height: h });
  const context = canvas.getContext('2d');
  if (!context) return '';
  const r = h / 2, image = context.createImageData(w, h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const dx = x + 0.5 - Math.min(w - r, Math.max(r, x + 0.5)), dy = y + 0.5 - r, d = Math.hypot(dx, dy) || 1;
    const bend = Math.min(1, Math.max(0, 1 - (r - d) / rim) ** 2);
    image.data.set([128 - (dx / d) * bend * 127, 128 - (dy / d) * bend * 127, 128, 255], (y * w + x) * 4);
  }
  context.putImageData(image, 0, 0);
  return canvas.toDataURL();
}

const LENSES = [{ id: 'refract-tabs', w: 348, h: 64, rim: 17, scale: 46, blur: 3 }, { id: 'refract-knob', w: 56, h: 38, rim: 13, scale: 9, blur: 0 }]
  .map((lens) => ({ ...lens, map: refraction(lens.w, lens.h, lens.rim) }));

/** The filters behind the Liquid Glass of the tab bar and of the switches. */
export function Lenses() {
  return <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true">{LENSES.map(({ id, w, h, scale, blur, map }) => (
    <filter key={id} id={id} x="0" y="0" width={w} height={h} filterUnits="userSpaceOnUse" colorInterpolationFilters="sRGB">
      <feImage href={map} x="0" y="0" width={w} height={h} preserveAspectRatio="none" result="map" />
      <feGaussianBlur in="SourceGraphic" stdDeviation={blur} result="soft" />
      <feDisplacementMap in="soft" in2="map" scale={scale} xChannelSelector="R" yChannelSelector="G" />
    </filter>
  ))}</svg>;
}

/** Click it, or hold the knob and slide it: the knob is a drop of glass while it moves. */
export function Switch({ checked, onChange, label, disabled }: { checked: boolean; onChange: (checked: boolean) => void; label: string; disabled?: boolean }) {
  const ref = useRef<HTMLButtonElement>(null);
  const timer = useRef(0);
  const slid = useRef(false);
  useEffect(() => () => clearTimeout(timer.current), []);

  const settle = () => {
    clearTimeout(timer.current);
    timer.current = window.setTimeout(() => ref.current?.classList.remove('lift'), 340);
  };
  const press = (event: PointerEvent<HTMLButtonElement>) => {
    const element = event.currentTarget, start = event.clientX, from = checked ? 1 : 0;
    let x = from;
    slid.current = false;
    clearTimeout(timer.current);
    element.setPointerCapture(event.pointerId);
    element.classList.add('lift');
    element.onpointermove = (move) => {
      if (!slid.current && Math.abs(move.clientX - start) < 4) return;
      slid.current = true;
      element.classList.add('drag');
      x = Math.min(1, Math.max(0, from + (move.clientX - start) / 22));
      element.style.setProperty('--x', String(x));
    };
    element.onpointerup = element.onpointercancel = (end) => {
      element.onpointermove = element.onpointerup = element.onpointercancel = null;
      element.classList.remove('drag');
      element.style.removeProperty('--x');
      settle();
      if (slid.current && end.type === 'pointerup' && x > 0.5 !== checked) onChange(x > 0.5);
    };
  };
  return <button ref={ref} type="button" role="switch" className="switch" aria-checked={checked} aria-label={label} disabled={disabled} onPointerDown={press}
    onClick={() => { if (slid.current) { slid.current = false; return; } ref.current?.classList.add('lift'); settle(); onChange(!checked); }}><i /></button>;
}
