import type { CSSProperties, ReactElement } from 'react';

/** Drawn for Record OS: one 24-unit grid, one stroke weight, solid accents (`f`). */
const GLYPHS = {
  cable: <><path d="M8.5 3.5v4M15.5 3.5v4M12 16.5v4" /><path className="f" d="M5.8 7.5h12.4a.8.8 0 0 1 .8.8v2.2a7 7 0 0 1-14 0V8.3a.8.8 0 0 1 .8-.8z" /></>,
  wifi: <><path d="M3 9.8a13 13 0 0 1 18 0M6.3 13.3a8.200 8.200 0 0 1 11.400 0" /><circle className="f" cx="12" cy="17.600" r="1.900" /></>,
  tablet: <><rect x="2.5" y="5" width="19" height="14" rx="3" /><path d="M9.5 16.2h5" /></>,
  wheel: <><circle cx="12" cy="12" r="9" /><circle className="f" cx="12" cy="12" r="2.6" />{[[12, 6.3], [17.7, 12], [12, 17.7], [6.3, 12]].map(([x, y]) => <circle className="f" key={`${x}${y}`} cx={x} cy={y} r="1.4" />)}</>,
  timer: <><circle cx="12" cy="13.7" r="7.6" /><path d="M9.7 2.8h4.6M12 2.8v3.3M12 13.7v-4M18.6 6.3l1.2 1.2" /><circle className="f" cx="12" cy="13.7" r="1.5" /></>,
  pencil: <><path d="M15.5 5 19 8.500 8.500 19 4 20l1-4.500z" /><path d="m13 7.500 3.500 3.500" /></>,
  display: <><rect x="2.5" y="4" width="19" height="13" rx="2.6" /><path d="M8.5 20.5h7M12 17v3.5" /></>,
  gauge: <><path d="M5.3 18.500a9 9 0 1 1 13.400 0" /><path d="m12 13 3.800-4.300" /><circle className="f" cx="12" cy="13" r="1.900" /></>,
  lock: <><rect className="f" x="5" y="10.500" width="14" height="10.500" rx="2.600" /><path d="M8 10.500v-3a4 4 0 0 1 8 0v3" /></>,
  power: <path d="M12 3v8.500M6.800 6.300a8 8 0 1 0 10.400 0" />,
  info: <><circle cx="12" cy="12" r="9" /><path d="M12 11.300v5" /><circle className="f" cx="12" cy="7.800" r="1.300" /></>,
  alert: <><path d="M12 3.800 21 19.500H3z" /><path d="M12 10v4" /><circle className="f" cx="12" cy="16.700" r="1.100" /></>,
  plus: <><rect x="3.5" y="3.5" width="17" height="17" rx="5" /><path d="M12 8.300v7.400M8.300 12h7.400" /></>,
  sliders: <><path d="M3.500 7.500h8M18 7.500h2.500M3.500 16.500H6M12.500 16.500h8" /><circle cx="14.750" cy="7.500" r="2.700" /><circle cx="9.250" cy="16.500" r="2.700" /></>,
  move: <path d="M12 3v18M3 12h18M9.500 5.500 12 3l2.500 2.500M9.500 18.500 12 21l2.500-2.500M5.500 9.500 3 12l2.500 2.500M18.500 9.500 21 12l-2.500 2.500" />,
  rotate: <path d="M19.500 12a7.500 7.500 0 1 1-2.200-5.300L20 9.300M20 4v5.300h-5.300" />,
  scale: <path d="M13 4h7v7M20 4l-7.500 7.500M11 20H4v-7M4 20l7.500-7.500" />,
  trash: <path d="M4 6.500h16M9 6.500V4h6v2.500M6 6.500 7 20h10l1-13.500M10 10.500v6M14 10.500v6" />,
  copy: <><rect x="8" y="8" width="12.500" height="12.500" rx="2.800" /><path d="M16 8V6a2.500 2.500 0 0 0-2.500-2.500H6A2.500 2.500 0 0 0 3.500 6v7.500A2.500 2.500 0 0 0 6 16h2" /></>,
  frame: <path d="M4 9V6a2 2 0 0 1 2-2h3M15 4h3a2 2 0 0 1 2 2v3M20 15v3a2 2 0 0 1-2 2h-3M9 20H6a2 2 0 0 1-2-2v-3M9.500 12h5M12 9.500v5" />,
  brush: <><path d="M20 4c-5 1.500-8.500 5-10.500 9l2 2C15.500 13 18.500 9 20 4z" /><path className="f" d="M8.500 14.200c-2.200.1-3 1.600-3.200 3.200-.1.900-.6 1.700-1.500 2 2.500 1 6.700.3 6.700-3.200z" /></>,
  cube: <path d="M12 3 20 7.500v9L12 21l-8-4.500v-9zM4 7.500l8 4.500 8-4.500M12 12v9" />,
  eye: <><path d="M2.500 12S6 5.500 12 5.500 21.500 12 21.500 12 18 18.500 12 18.500 2.500 12 2.500 12z" /><circle className="f" cx="12" cy="12" r="2.600" /></>,
  select: <><path d="M4 7V5a1 1 0 0 1 1-1h2M11 4h2M17 4h2a1 1 0 0 1 1 1v2M4 11v2M4 17v2a1 1 0 0 0 1 1h2" /><path className="f" d="m11 11 9.500 3.700-4 1.800-1.800 4z" /></>,
  key: <><rect x="2.500" y="6" width="19" height="12" rx="2.800" /><path d="M6.500 10h.01M10.200 10h.01M13.800 10h.01M17.500 10h.01M8 14h8" /></>,
  paste: <><rect x="5" y="4.500" width="14" height="16.500" rx="2.800" /><path className="f" d="M9 3h6a1 1 0 0 1 1 1v2.500H8V4a1 1 0 0 1 1-1z" /><path d="M9 12h6M9 16h4" /></>,
  cut: <><circle cx="6.500" cy="17.500" r="2.700" /><circle cx="17.500" cy="17.500" r="2.700" /><path d="M8 15.200 17 4M16 15.200 7 4" /></>,
  undo: <path d="M8.500 4.500 4 9l4.500 4.500M4.500 9H14a5.250 5.250 0 0 1 0 10.500H9" />,
  redo: <path d="M15.500 4.500 20 9l-4.500 4.500M19.500 9H10a5.250 5.250 0 0 0 0 10.500h5" />,
  save: <path d="M12 3.500v11M7.500 10.500 12 15l4.500-4.500M4 16v2a2.500 2.500 0 0 0 2.500 2.500h11A2.500 2.500 0 0 0 20 18v-2" />,
  search: <><circle cx="10.500" cy="10.500" r="6.500" /><path d="m15.500 15.500 5 5" /></>,
  folder: <path d="M3.500 17.500v-11A2.500 2.500 0 0 1 6 4h3.500l2.500 2.500h6A2.500 2.500 0 0 1 20.500 9v8.500A2.500 2.500 0 0 1 18 20H6a2.500 2.500 0 0 1-2.500-2.500z" />,
  add: <path d="M12 5v14M5 12h14" />,
} satisfies Record<string, ReactElement>;
export type Glyph = keyof typeof GLYPHS;

export function Symbol({ name }: { name: Glyph }) {
  return <svg className="symbol" viewBox="0 0 24 24" aria-hidden="true">{GLYPHS[name]}</svg>;
}

/** The plate takes the iPad's icon style; the glyph never changes. */
export function Plate({ name, color }: { name: Glyph; color: string }) {
  return <span className="plate" style={{ '--c': color } as CSSProperties}><Symbol name={name} /></span>;
}

export function Chevron() {
  return <svg className="chevron" viewBox="0 0 9 15" aria-hidden="true"><path d="m1.500 1.500 6 6-6 6" /></svg>;
}

const TOOLS: [RegExp, Glyph][] = [
  [/^(Déplacer|Move)/, 'move'], [/^Tourner/, 'rotate'], [/^(Échelle|Transformer|Ajuster)/, 'scale'], [/^(Supprimer|Effacer|Gomme)/, 'trash'],
  [/^(Dupliquer|Grouper|Joindre|Parenter)/, 'copy'], [/^(Cadrer|Tout)$/, 'frame'], [/^(Pinceau|Brosses|Sculpt|Standard|Clay|Dam|hPolish|Trim|Inflate|Snake|Draw)/, 'brush'],
  [/^(Affich|Masque|Vue|Solo|Persp|Ombré|Filaire|Textures|Lumières|Smooth|Cage|PolyFrame)/, 'eye'], [/^(Sélection|Désélect|Lasso|Rectangle|Inverser|Vertex|Edge|Face$|Composants|Édition)/, 'select'],
  [/^(Objet|Ajouter|Modéliser|Géométrie|Cube|Sphère|Ico|Cylindre|Plan|Cône|Torus|Vide|Extrude|Inset|Bevel|Loop|Merge|Fill|Diviser|Niveau|Sol)/, 'cube'],
];
export const toolGlyph = (label: string): Glyph => TOOLS.find(([pattern]) => pattern.test(label))?.[1] ?? 'key';
/** The shortcuts nearly every program shares; the iPad draws the same ones. */
const SHARED: Record<string, Glyph> = { '17,67': 'copy', '17,86': 'paste', '17,88': 'cut', '17,90': 'undo', '17,89': 'redo', '17,16,90': 'redo', '17,83': 'save', '17,70': 'search', '17,65': 'select', '46': 'trash' };
export const keysGlyph = (label: string, keys: number[]): Glyph => SHARED[String(keys)] ?? toolGlyph(label);
