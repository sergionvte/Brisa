// Explorador de gestos, escenas de cada función y temas. Todo se dibuja aquí; no se pide ni se guarda nada.
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const clamp = (value, low = 0, high = 1) => Math.min(Math.max(value, low), high);
const part = (t, from, to) => clamp((t - from) / (to - from));
const smooth = t => t * t * (3 - 2 * t);
const line = (d, color, width, more = '') => `<path d="${d}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round" ${more}/>`;
const box = (x, y, w, h, r, color, more = '') => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${color}" ${more}/>`;
const A = 'var(--a)', R = 'var(--r)', CHIP = 'var(--chip)', INK = '#f0f7f5';

const sun = (x, y, s) => `<circle cx="${x}" cy="${y}" r="${13 * s}" fill="${INK}"/>` + Array.from({ length: 8 }, (_, i) => { const a = i * Math.PI / 4, c = Math.cos(a), n = Math.sin(a); return line(`M${x + c * 21 * s} ${y + n * 21 * s}L${x + c * 28 * s} ${y + n * 28 * s}`, INK, 5 * s); }).join('');
const speaker = (x, y) => `<path d="M${x - 26} ${y - 9}h12l18-15v48l-18-15h-12z" fill="${INK}" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>`;
const key = (x, y) => box(x - 24, y - 6, 48, 26, 7, INK) + line(`M${x - 16} ${y - 16}l-5-9M${x} ${y - 18}v-10M${x + 16} ${y - 16}l5-9`, INK, 5);
/// La medida de la app: una barra que acaba en un rizo.
const level = icon => t => { const end = 190 + 170 * (.3 + .6 * t); return icon + line('M190 262H410', CHIP, 16) + line(`M190 262H${end}a25 25 0 1 0-23.5-33.6`, A, 16); };
const tiles = (count, draw) => t => {
  const at = Math.min(Math.floor(t * count), count - 1), w = 330 / count;
  return Array.from({ length: count }, (_, i) => `<g opacity="${i === at ? 1 : .45}">${draw(135 + i * w + 8, w - 16, i, i === at)}</g>`).join('');
};
const page = (x, w, i, on) => box(x, 172, w, 96, 13, on ? A : CHIP) + box(x + 12, 190, w - 24, 9, 4, on ? 'var(--g)' : INK) + box(x + 12, 208, (w - 24) * .6, 9, 4, on ? 'var(--g)' : INK);
const slides = {
  volume: ['top', level(speaker(286, 168) + line('M306 156a18 18 0 0 1 0 24M318 146a34 34 0 0 1 0 44', INK, 6))],
  brightness: ['left', level(sun(300, 168, 1))],
  keys: ['right', level(key(300, 172))],
  seek: ['bottom', t => box(180, 134, 240, 112, 16, CHIP) + `<path d="M286 166v48l40-24z" fill="${INK}"/>` + line('M184 276H416', CHIP, 10) + line(`M184 276H${184 + 232 * (.1 + .8 * t)}`, A, 10) + `<circle cx="${184 + 232 * (.1 + .8 * t)}" cy="276" r="12" fill="${INK}"/>`],
  track: ['bottom', t => { const move = smooth(part(t, .35, .65)); return [0, 1].map(i => `<g opacity="${i ? move : 1 - move}" transform="translate(${(i - move) * 150} 0)">${box(236, 150, 128, 128, 22, i ? R : A)}<circle cx="284" cy="238" r="13" fill="var(--g)"/><circle cx="326" cy="228" r="13" fill="var(--g)"/>${line('M293 238v-48l42-9v47', 'var(--g)', 8)}</g>`).join(''); }],
  tabs: ['bottom', t => { const at = Math.min(Math.floor(t * 3), 2); return box(146, 142, 308, 148, 18, CHIP) + [0, 1, 2].map(i => box(156 + i * 98, 152, 92, 30, 9, i === at ? INK : 'var(--card)')).join('') + box(164, 200, 272, 72, 11, [A, R, '#ffd9a8'][at]); }],
  windows: ['top', tiles(3, page)],
  desktop: ['top', t => { const move = smooth(part(t, .35, .7)); return `<clipPath id="see"><rect x="166" y="138" width="268" height="160" rx="18"/></clipPath><g clip-path="url(#see)"><g transform="translate(${move * 268} 0)">${box(166, 138, 268, 160, 0, CHIP)}${box(196, 168, 120, 84, 11, A)}${box(-102, 138, 268, 160, 0, 'color-mix(in srgb, var(--r) 40%, var(--g))')}${box(-14, 176, 140, 90, 11, R)}</g></g>`; }],
  scroll: ['right', t => `<clipPath id="see"><rect x="196" y="126" width="208" height="180" rx="16"/></clipPath>${box(196, 126, 208, 180, 16, CHIP)}<g clip-path="url(#see)"><g transform="translate(0 ${(t - 1) * 190})">${Array.from({ length: 13 }, (_, i) => i % 5 === 1 ? box(214, 140 + i * 28, 172, 44, 9, i % 2 ? A : R) : i % 5 === 2 ? '' : box(214, 146 + i * 28, [172, 0, 0, 140, 160][i % 5], 10, 5, INK, 'opacity=".7"')).join('')}</g></g>`],
  undo: ['left', t => { const left = 5 - Math.min(Math.floor(t * 4), 3); return [0, 1, 2, 3, 4].map(i => box(172 + i * 54, 226 - [30, 58, 44, 82, 66][i], 40, [30, 58, 44, 82, 66][i] + 20, 10, i < left ? (i % 2 ? R : A) : CHIP)).join('') + line('M286 270l-16 14 16 14M272 284h44', INK, 7); }],
  cursor: ['bottom', t => { const at = [172, 236, 279, 299, 344, 392][Math.min(Math.floor(t * 6), 5)]; return `<text x="176" y="240" font-size="84" font-weight="700" fill="${INK}" textLength="212" lengthAdjust="spacingAndGlyphs">Brisa</text>` + line(`M${at} 168V256`, A, 6); }],
  clips: ['bottom', t => { const at = Math.min(Math.floor(t * 6), 5); let x = 138; return [A, R, '#ffd9a8', A, INK, R].map((color, i) => { const on = i === at, w = on ? 174 : 20, tile = box(x, on ? 158 : 170, w, on ? 120 : 96, on ? 14 : 7, color) + (on ? [0, 1, 2].map(row => box(x + 20, 184 + row * 26, [112, 134, 78][row], 11, 5, 'var(--g)')).join('') : ''); x += w + 10; return tile; }).join(''); }],
  timer: ['top', t => { const all = [1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 20], at = Math.min(Math.floor(t * 11), 10); return `<text x="300" y="186" font-size="56" font-weight="700" text-anchor="middle" fill="${INK}">${all[at]} min</text><clipPath id="see"><rect x="140" y="206" width="320" height="90"/></clipPath><g clip-path="url(#see)">${all.map((m, i) => { const x = 300 + (i - at) * 64; return line(`M${x} 222v24`, INK, 5, 'opacity=".6"') + (i < 10 ? [1, 2, 3].map(k => line(`M${x + k * 16} 222v10`, INK, 4, 'opacity=".3"')).join('') : '') + `<text x="${x}" y="280" font-size="${i === at ? 26 : 20}" font-weight="700" text-anchor="middle" fill="${i === at ? A : INK}" opacity="${i === at ? 1 : .6}">${m}</text>`; }).join('')}</g>${line('M300 216v36', A, 9)}`; }],
};
const triangle = (x, way = 1) => `<path d="M${x} 176v76l${way * 54}-38z" fill="${INK}" stroke="${INK}" stroke-width="8" stroke-linejoin="round"/>`;
const win = (x, y, w, h, color) => box(x, y, w, h, 12, color) + `<circle cx="${x + 14}" cy="${y + 13}" r="4" fill="var(--g)"/><circle cx="${x + 26}" cy="${y + 13}" r="4" fill="var(--g)"/>`;
const skip = way => t => { const move = Math.sin(t * Math.PI) * 26 * way; return `<g transform="translate(${move} 0)">${way > 0 ? triangle(246) + triangle(302) + line('M368 178v72', INK, 11) : triangle(354, -1) + triangle(298, -1) + line('M232 178v72', INK, 11)}</g>`; };
const taps = {
  pause: ['topLeft', t => `<g opacity="${1 - t}">${line('M280 180v68M322 180v68', INK, 20)}</g><g opacity="${t}">${triangle(278)}</g>`],
  next: ['topRight', skip(1)],
  previous: ['topLeft', skip(-1)],
  mute: ['bottomRight', t => `<g transform="translate(-300 -214) scale(2)">${speaker(302, 214)}<g opacity="${1 - t}">${line('M322 202a18 18 0 0 1 0 24', INK, 6)}</g>${line(`M276 188L${276 + 50 * t} ${188 + 50 * t}`, R, t ? 7 : 0)}</g>`],
  last: ['bottomLeft', t => { const back = win(196 + 60 * t, 150 + 36 * t, 150, 104, R), front = win(256 - 60 * t, 186 - 36 * t, 150, 104, A); return t < .5 ? back + front : front + back; }],
  mission: ['topRight', t => [[A, 168, 138], [R, 312, 138], ['#ffd9a8', 168, 228], [INK, 312, 228]].map(([color, x, y], i) => win(236 + i * 6 + (x - 236 - i * 6) * t, 172 + i * 6 + (y - 172 - i * 6) * t, 120, 78, color)).join('')],
  lock: ['bottomRight', t => line('M270 208v-28a30 30 0 0 1 60 0v28', INK, 14, `transform="translate(0 ${-22 * (1 - t)})"`) + box(250, 204, 100, 78, 18, A)],
  notes: ['topRight', t => `<clipPath id="see"><rect x="150" y="126" width="300" height="176" rx="18"/></clipPath>${box(150, 126, 300, 176, 18, CHIP)}<g clip-path="url(#see)"><g transform="translate(${28 * t} 0)">${box(426, 150, 40, 128, 10, 'var(--card)')}${[R, A, '#ffd9a8', INK].map((color, i) => `<circle cx="438" cy="${170 + i * 29}" r="5.5" fill="${color}"/>`).join('')}</g><g transform="translate(${200 * (1 - t)} 0)">${box(266, 140, 168, 150, 18, 'var(--card)')}${box(276, 150, 148, 24, 8, CHIP)}${box(280, 153, 40, 18, 6, 'var(--card)')}${[[R, 291], [A, 334], ['#ffd9a8', 356], [INK, 410]].map(([color, x]) => `<circle cx="${x}" cy="162" r="4.5" fill="${color}"/>`).join('')}${[0, 1, 2].map(i => box(280, 188 + i * 30, 18, 18, 5, A, i ? 'opacity=".4"' : '') + box(308, 193 + i * 30, [84, 62, 74][i], 9, 4, INK)).join('')}</g></g>`],
};

const svg = document.querySelector('.stage svg'), options = [...document.querySelectorAll('.options button')];
const bars = { top: 'M110 46H490', bottom: 'M110 394H490', left: 'M46 110V330', right: 'M554 110V330' };
const corners = { topLeft: [62, 62], topRight: [538, 62], bottomLeft: [62, 378], bottomRight: [538, 378] };
let frame, current = 'volume';
/// `isHand`: el dedo lo mueve quien visita la página, así que va justo donde está el puntero.
function paint(name, isTap, t, isHand) {
  const [place, scene] = (isTap ? taps : slides)[name];
  let marks = '', finger = '';
  if (isTap) {
    const [x, y] = corners[place];
    marks = `<circle cx="${x}" cy="${y}" r="17" fill="${A}"/>` + [0, .2].map(from => { const go = part(t, from, from + .3); return go > 0 && go < 1 ? `<circle cx="${x}" cy="${y}" r="${17 + go * 36}" fill="none" stroke="${A}" stroke-width="5" opacity="${1 - go}"/>` : ''; }).join('');
    t = smooth(part(t, .4, .85));
  } else {
    const isWide = place === 'top' || place === 'bottom', go = isHand ? t : smooth(part(t, .08, .86));
    const x = isWide ? 120 + 360 * go : place === 'left' ? 48 : 552, y = isWide ? (place === 'top' ? 48 : 392) : 320 - 200 * go;
    marks = line(bars[place], A, 14);
    if (isHand || t < 1) finger = `<circle cx="${x}" cy="${y}" r="25" fill="${INK}" opacity="${isHand ? .85 : .85 * part(t, 0, .08) * (1 - part(t, .9, 1))}"/>`;
    t = go;
  }
  svg.innerHTML = box(28, 28, 544, 384, 38, 'var(--card)') + Object.values(bars).map(d => line(d, CHIP, 14)).join('') + marks + scene(t) + finger;
}
function choose(button) {
  current = button.dataset.slide;
  for (const other of options) other.setAttribute('aria-pressed', other === button);
  cancelAnimationFrame(frame);
  clearTimeout(pause);
}
/// Lo elegido se repite mientras se ve. Con la mano encima, no.
let pause, isStageSeen = false;
function again(button, wait = 1700) {
  clearTimeout(pause);
  pause = setTimeout(() => { if (!isStageSeen || isSliding || document.hidden) return; const old = svg.cloneNode(true); show(button); blend(svg, old); }, wait);
}
function show(button) {
  const isTap = 'tap' in button.dataset, name = isTap ? button.dataset.tap : button.dataset.slide;
  choose(button);
  if (calm) return paint(name, isTap, 1);
  let start;
  const step = now => {
    start ??= now;
    const t = clamp((now - start) / 1700);
    paint(name, isTap, t);
    if (t < 1) frame = requestAnimationFrame(step); else again(button);
  };
  paint(name, isTap, 0);
  frame = requestAnimationFrame(step);
}
for (const button of options) button.addEventListener('click', () => show(button));
// El dibujo también se puede usar: deslizar por un borde o tocar dos veces una esquina.
const usual = { top: 'volume', left: 'brightness', right: 'keys', bottom: 'seek' };
const usualTap = { topLeft: 'pause', topRight: 'next', bottomLeft: 'last', bottomRight: 'mute' };
const spot = event => { const area = svg.getBoundingClientRect(); return [(event.clientX - area.left) / area.width * 600, (event.clientY - area.top) / area.height * 440]; };
let isSliding = false;
svg.addEventListener('pointermove', event => {
  const [x, y] = spot(event), isAcross = x > 95 && x < 505, isAlong = y > 95 && y < 345;
  const place = isAcross && y < 84 ? 'top' : isAcross && y > 356 ? 'bottom' : isAlong && x < 84 ? 'left' : isAlong && x > 516 ? 'right' : null;
  if (!place) { if (isSliding) rest(); return; }
  if (slides[current]?.[0] !== place) choose(options.find(option => option.dataset.slide === usual[place])); else cancelAnimationFrame(frame);
  isSliding = true;
  paint(current, false, place === 'top' || place === 'bottom' ? clamp((x - 120) / 360) : clamp((320 - y) / 200), true);
});
function rest() {
  isSliding = false;
  svg.lastElementChild.remove();
  if (!calm) again(options.find(option => option.dataset.slide === current), 3000);
}
svg.addEventListener('pointerleave', () => { if (isSliding) rest(); });
svg.addEventListener('dblclick', event => {
  const [x, y] = spot(event), corner = Object.keys(corners).find(name => Math.hypot(x - corners[name][0], y - corners[name][1]) < 50);
  if (corner) show(options.find(option => option.dataset.tap === usualTap[corner]));
});

paint('volume', false, 1);
options[0].setAttribute('aria-pressed', true);

// Cada dibujo se repite mientras se ve: enseña el final un momento y se funde con el principio. Fuera de la vista, todo se para.
document.documentElement.classList.add('js');
const scenes = [...document.querySelectorAll('.scene')], timers = new Map(), visible = new Set();
for (const drawing of [svg, ...scenes.map(scene => scene.querySelector('svg'))]) {
  const loop = document.createElement('div');
  loop.className = 'loop';
  drawing.replaceWith(loop);
  loop.append(drawing);
}
/// El dibujo `old`, quieto, se va a la vez que entra `now`.
function blend(now, old) {
  for (const copy of now.parentElement.querySelectorAll('.still')) copy.remove();
  old.classList.add('still');
  now.after(old);
  const how = { duration: 650, easing: 'ease-in-out' };
  now.animate({ opacity: [0, 1] }, how);
  old.animate({ opacity: [1, 0] }, { ...how, fill: 'forwards' }).finished.then(() => old.remove(), () => old.remove());
}
const moves = scene => scene.getAnimations({ subtree: true }).filter(move => move instanceof CSSAnimation);
function rewind(scene) { for (const move of moves(scene)) { move.currentTime = 0; move.play(); } }
function play(scene, order = scenes.indexOf(scene)) {
  clearTimeout(timers.get(scene));
  scene.classList.add('play');
  const left = Math.max(0, ...moves(scene).map(move => move.effect.getComputedTiming().endTime - (move.currentTime ?? 0)));
  // No todas a la vez: cada una espera algo distinto.
  timers.set(scene, setTimeout(() => {
    if (!visible.has(scene) || document.hidden) return;
    const drawing = scene.querySelector('svg'), old = drawing.cloneNode(true);
    rewind(scene);
    blend(drawing, old);
    play(scene, order);
  }, left + 1400 + order % 3 * 400));
}
function stop(scene) { clearTimeout(timers.get(scene)); scene.classList.remove('play'); }
const breeze = document.querySelector('.breeze');
const seen = new IntersectionObserver(entries => {
  for (const { isIntersecting, target } of entries) {
    if (target === breeze) { if (isIntersecting) { breeze.classList.add('play'); seen.unobserve(breeze); } continue; }
    if (target === stage) { isStageSeen = isIntersecting; if (calm) continue; if (isIntersecting) { if (!isSliding) show(pressed()); } else { cancelAnimationFrame(frame); clearTimeout(pause); } continue; }
    if (isIntersecting) { visible.add(target); if (!calm) play(target); } else { visible.delete(target); stop(target); }
  }
}, { threshold: .4 });
const stage = document.querySelector('.stage'), pressed = () => options.find(option => option.getAttribute('aria-pressed') === 'true') ?? options[0];
for (const item of [...scenes, stage, breeze]) seen.observe(item);
document.addEventListener('visibilitychange', () => {
  if (calm || document.hidden) return;
  for (const scene of visible) play(scene);
  if (isStageSeen && !isSliding) again(pressed(), 400);
});

const tabs = [...document.querySelectorAll('[role=tab]')];
function open(tab) {
  for (const other of tabs) {
    const isOpen = other === tab, name = other.id.slice(4);
    other.setAttribute('aria-selected', isOpen);
    other.tabIndex = isOpen ? 0 : -1;
    document.getElementById(`panel-${name}`).hidden = !isOpen;
    document.querySelector(`[data-for=${name}]`).hidden = !isOpen;
  }
  const panel = document.getElementById(tab.getAttribute('aria-controls'));
  if (panel.classList.contains('scene') && !calm) { rewind(panel); visible.add(panel); play(panel); }
}
for (const [index, tab] of tabs.entries()) {
  tab.addEventListener('click', () => open(tab));
  tab.addEventListener('keydown', event => {
    const way = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
    if (!way) return;
    event.preventDefault();
    const next = tabs[(index + way + tabs.length) % tabs.length];
    next.focus();
    open(next);
  });
}

const themes = [...document.querySelectorAll('[data-pick]')], shots = [...document.querySelectorAll('.shots source, .shots img')];
/// Las capturas de ese tema, ya cargadas: así no se ve un hueco al cambiarlas.
async function ready(theme) {
  const isLight = matchMedia('(prefers-color-scheme: light)').matches;
  await Promise.all([...document.querySelectorAll('.shots picture')].map(picture => {
    const image = new Image();
    image.src = other(isLight ? picture.firstElementChild.srcset : picture.lastElementChild.getAttribute('src'), theme);
    return image.decode().catch(() => {});
  }));
}
const other = (path, theme) => path.replace(/-[a-z]+-(light|dark)\.webp$/, `-${theme}-$1.webp`);
let chosen = 'brisa';
function wear(theme) {
  document.documentElement.dataset.theme = theme;
  for (const item of document.querySelectorAll('[data-follows]')) item.dataset.theme = theme;
  for (const shot of shots) { const kind = shot.localName === 'img' ? 'src' : 'srcset'; shot.setAttribute(kind, other(shot.getAttribute(kind), theme)); }
}
for (const button of themes) button.addEventListener('click', async () => {
  const theme = chosen = button.dataset.pick;
  for (const one of themes) one.setAttribute('aria-pressed', one === button);
  await Promise.race([ready(theme), new Promise(done => setTimeout(done, 700))]);
  // Si mientras cargaban se ha elegido otro, vale el último.
  if (theme !== chosen) return;
  if (calm || !document.startViewTransition) wear(theme); else document.startViewTransition(() => wear(theme));
});
