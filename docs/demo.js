// El trackpad de la portada: cada borde cambia algo de la pantalla dibujada. Sin librerías ni datos.
const mac = document.querySelector('.mac'), pad = mac.querySelector('.pad'), view = mac.querySelector('.view');
const finger = mac.querySelector('.finger'), hud = mac.querySelector('.hud'), edges = [...mac.querySelectorAll('.edge')];
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const state = { volume: .6, brightness: 1, seek: 0, tab: 0 };
const film = 200;
const time = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
const percent = new Intl.NumberFormat(document.documentElement.lang, { style: 'percent' });
let hide, playing;

function text(kind) {
  if (kind === 'tab') return view.querySelectorAll('.tabs span')[state.tab].textContent;
  return kind === 'seek' ? time(state.seek * film) : percent.format(state[kind]);
}
/// La medida de Brisa: una barra que acaba en un rizo.
function curl(value) {
  const end = 10 + value * 200;
  return value < .04 ? 'M10 40H10.1' : `M10 40H${end}a11 11 0 1 0 -10.3 -14.8`;
}
function draw(kind) {
  view.dataset.tab = state.tab;
  view.querySelectorAll('.tabs span').forEach((tab, index) => tab.classList.toggle('on', index === state.tab));
  const [one, two] = view.querySelectorAll('.gust path');
  one.style.strokeDashoffset = 1 - Math.min(state.seek / .75, 1);
  two.style.strokeDashoffset = 1 - Math.max((state.seek - .35) / .65, 0);
  // Con extremos redondos, un trazo sin longitud se vería como un punto.
  two.style.visibility = state.seek > .35 ? '' : 'hidden';
  one.style.visibility = state.seek > 0 ? '' : 'hidden';
  view.querySelector('.film b').style.width = `${state.seek * 100}%`;
  view.querySelector('.film span').textContent = time(state.seek * film);
  view.querySelector('.dim').style.opacity = (1 - state.brightness) * .78;
  for (const edge of edges) {
    const own = edge.dataset.kind;
    edge.setAttribute('aria-valuenow', own === 'tab' ? state.tab + 1 : Math.round(state[own] * 100));
    edge.setAttribute('aria-valuetext', text(own));
  }
  if (kind !== 'volume' && kind !== 'brightness') return hud.classList.remove('on');
  hud.querySelector('span').textContent = mac.querySelector(`[data-kind=${kind}] span`).textContent;
  hud.querySelector('b').textContent = text(kind);
  hud.querySelector('.level').setAttribute('d', curl(state[kind]));
  hud.classList.add('on');
  clearTimeout(hide);
  hide = setTimeout(() => hud.classList.remove('on'), 1100);
}
const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
function change(kind, amount) {
  if (kind === 'tab') state.tab = clamp(state.tab + amount, 0, 2); else state[kind] = clamp(state[kind] + amount, 0, 1);
  draw(kind);
}
function place(edge, along) {
  const isWide = edge.classList.contains('h'), x = edge.offsetLeft, y = edge.offsetTop;
  finger.style.left = `${isWide ? x + along : edge.classList.contains('left-e') ? 12 : pad.clientWidth - 12}px`;
  finger.style.top = `${!isWide ? y + along : edge.classList.contains('top-e') ? 12 : pad.clientHeight - 12}px`;
  finger.classList.add('on');
}
function stop() {
  cancelAnimationFrame(playing);
  playing = null;
  finger.classList.remove('on');
  for (const edge of edges) edge.classList.remove('live');
}

for (const edge of edges) {
  const kind = edge.dataset.kind, isWide = edge.classList.contains('h');
  let last = null, rest = 0;
  const along = event => { const box = edge.getBoundingClientRect(); return isWide ? event.clientX - box.left : event.clientY - box.top; };
  const length = () => isWide ? edge.clientWidth : edge.clientHeight;
  const leave = () => { last = null; rest = 0; edge.classList.remove('live'); finger.classList.remove('on'); };
  // Con el ratón basta con pasar por el borde, como el dedo en el trackpad; en una pantalla táctil, deslizar.
  edge.addEventListener('pointerenter', event => { stop(); last = along(event); });
  edge.addEventListener('pointerdown', event => { stop(); last = along(event); edge.setPointerCapture(event.pointerId); place(edge, clamp(last, 0, length())); });
  edge.addEventListener('pointermove', event => {
    const now = along(event);
    if (last === null) last = now;
    // Hacia arriba y hacia la derecha, más.
    const step = (isWide ? now - last : last - now) / length();
    last = now;
    edge.classList.add('live');
    place(edge, clamp(now, 0, length()));
    if (kind !== 'tab') return change(kind, step * 1.15);
    rest += step;
    if (Math.abs(rest) >= .22) { change('tab', Math.sign(rest)); rest = 0; }
  });
  edge.addEventListener('pointerleave', leave);
  edge.addEventListener('pointercancel', leave);
  edge.addEventListener('pointerup', event => { if (event.pointerType !== 'mouse') leave(); });
  edge.addEventListener('keydown', event => {
    const way = { ArrowUp: 1, ArrowRight: 1, ArrowDown: -1, ArrowLeft: -1 }[event.key];
    if (!way) return;
    event.preventDefault();
    stop();
    change(kind, kind === 'tab' ? way : way * .05);
  });
}

// Una sola vez al llegar: el dedo recorre el borde de abajo y dibuja la racha.
if (still) { state.seek = 1; draw(); } else {
  draw();
  const edge = mac.querySelector('[data-kind=seek]');
  let start;
  const step = now => {
    start ??= now + 250;
    const t = clamp((now - start) / 1900, 0, 1), eased = t < .5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2;
    if (now > start) { state.seek = eased; edge.classList.add('live'); place(edge, eased * edge.clientWidth); draw(); }
    if (t < 1) playing = requestAnimationFrame(step); else { edge.classList.remove('live'); finger.classList.remove('on'); playing = null; }
  };
  playing = requestAnimationFrame(step);
}
