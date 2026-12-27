// render(seconds) draws one moment of the animation. Nothing here depends on the clock, so every recording is the same.
const $ = id => document.getElementById(id);
const GUIDE = "#FF3B30", LENGTH = 14.4, HIDE = 13.4;

// The mistakes in "Build", in points: easy to miss, until there is a line next to them.
const OFF = { ".title": [0, 3], ".buy": [4, 4] };
// Then the pointer, not Linjal, puts them right: [part, selected from, dragged from, to, let go, where it is held].
const FIXES = [[".title", 8.9, 9.1, 9.7, 10.1, 540, 335], [".buy", 10.7, 10.9, 11.5, 11.9, 660, 460]];

// ---- What the hand does: [start, end, kind, place, where along the guide]. h and v pull a guide out of the top and the left ruler.
const PULLS = [
  [1.3, 2.1, "h", 300, 400], [2.45, 3.1, "h", 340, 400], [3.4, 4, "h", 412, 400], [4.3, 4.9, "h", 428, 400],
  [5.2, 5.7, "v", 96, 456], [5.95, 6.6, "v", 456, 456],
];

const smooth = t => { t = Math.max(0, Math.min(1, t)); return t * t * t * (t * (6 * t - 15) + 10); };
const between = (t, a, b) => smooth((t - a) / (b - a)), mix = (a, b, t) => a + (b - a) * t;

// The path of the pointer: to the ruler, then to the place of the guide, then to the next one.
const REST = [400, 250], PATH = [[0, ...REST], [.5, ...REST]];
for (const [from, to, kind, at, along] of PULLS) {
  const there = kind === "h" ? [along, at] : [at, along];
  PATH.push(kind === "h" ? [from, along, 10] : [from, 10, along], [to, ...there], [to + .12, ...there]);
}
PATH.push([7.4, 400, 470], [8.1, 400, 470]);
for (const [part, selected, from, to, , x, y] of FIXES) PATH.push([selected - .1, x, y], [from, x, y], [to, x - OFF[part][0], y - OFF[part][1]], [to + .3, x - OFF[part][0], y - OFF[part][1]]);
PATH.push([13.1, ...REST], [LENGTH, ...REST]);

for (let n = 0; n <= 800; n += 20) for (const [band, across] of [[$("top"), true], [$("left"), false]]) {
  const long = n % 100 === 0, at = across ? n + 20 : n, tick = document.createElement("b");
  tick.style.cssText = across ? `left:${at}px;top:0;width:.5px;height:${long ? 6 : 3}px` : `top:${at}px;left:0;height:.5px;width:${long ? 6 : 3}px`;
  band.append(tick);
  if (!long) continue;
  const text = document.createElement("span");
  text.textContent = n * 2; text.style.cssText = across ? `left:${at + 2.5}px;top:7.5px` : `top:${at + 3}px;left:1px`;
  band.append(text);
}
const lines = PULLS.map(([, , kind]) => ["guides", "labels"].map(parent => {
  const part = document.createElement("div");
  part.className = kind; part.style.setProperty("--color", GUIDE); $(parent).append(part);
  return part;
}));

function render(t) {
  let x = REST[0], y = REST[1];
  for (let i = 1; i < PATH.length; i++) {
    const [a, ax, ay] = PATH[i - 1], [b, bx, by] = PATH[i];
    if (t >= a && t <= b) { const k = between(t, a, b); x = mix(ax, bx, k); y = mix(ay, by, k); }
  }
  $("pointer").style.transform = `translate(${x - 1}px, ${y - 1}px)`;

  let reading = null;
  PULLS.forEach(([from, to, kind, at], n) => {
    const hand = kind === "h" ? y : x, pulling = t > from && t < to;
    const place = Math.round((pulling ? hand : at) * 2) / 2, on = t > from && place > 20, [line, label] = lines[n];
    line.hidden = label.hidden = !on;
    line.style[kind === "h" ? "top" : "left"] = place + "px"; label.style[kind === "h" ? "top" : "left"] = place + 1 + "px";
    label.textContent = Math.round((place - 20) * 2);
    if (on && pulling) reading = label.textContent;
  });
  $("readout").hidden = !reading; $("readout").textContent = reading + " px";
  $("readout").style.left = Math.round(x + 14) + "px"; $("readout").style.top = Math.round(y + 14) + "px";

  // A closer look at the two screens around the button, where the lines miss.
  const near = between(t, 6.8, 7.6) - between(t, 12.3, 13), zoom = 1 + .75 * near;
  $("camera").style.transform = `translate(${near * (400 - 478 * 1.75)}px, ${near * (250 - 356 * 1.75)}px) scale(${zoom})`;

  for (const [part, selected, from, to, end] of FIXES) {
    const left = 1 - between(t, from, to), piece = $("build").querySelector(part);
    piece.setAttribute("transform", `translate(${OFF[part].map(far => far * left)})`);
    piece.querySelector(".selection").style.display = t > selected && t < end ? "" : "none";
  }

  $("linjal").hidden = t >= HIDE;
  $("keys").hidden = t < HIDE - .35 || t > HIDE + .45;
  $("keys").classList.toggle("press", t > HIDE - .1 && t < HIDE + .15);
}

function bake() {
  const turns = Array.from({ length: 181 }, (_, n) => { const angle = n / 180 * Math.PI * 5.2, far = 3 + 40 * n / 180; return `${(Math.cos(angle) * far).toFixed(2)} ${(Math.sin(angle) * far).toFixed(2)}`; });
  $("swirl").setAttribute("d", "M" + turns.join("L"));
  for (const [x, y] of [[-30, -18], [-12, -34], [14, -26], [33, -8], [22, 18], [2, 9], [-20, 14], [-6, 34], [36, 22], [-40, 6], [8, -6], [-14, -8]]) {
    const dot = document.createElementNS("http://www.w3.org/2000/svg", "rect");
    for (const [name, value] of Object.entries({ x: x - 2.5, y: y - 2, width: 5, height: 4, rx: 1.4, transform: `rotate(${x * 7} ${x} ${y})` })) dot.setAttribute(name, value);
    $("sugar").append(dot);
  }
}

/** The frame that a design tool puts around the part you hold. */
function select(piece) {
  const { x, y, width, height } = piece.getBBox(), frame = document.createElementNS("http://www.w3.org/2000/svg", "path");
  const corner = (cx, cy) => `M${cx - 2.5} ${cy - 2.5}h5v5h-5z`;
  frame.setAttribute("class", "selection");
  frame.setAttribute("d", `M${x} ${y}h${width}v${height}h${-width}z` + corner(x, y) + corner(x + width, y) + corner(x, y + height) + corner(x + width, y + height));
  piece.append(frame);
}

Promise.all(["600 20px Z", "400 20px B", "600 20px B"].map(font => document.fonts.load(font))).then(() => {
  bake();
  const build = $("design").cloneNode(true);
  build.id = "build"; build.setAttribute("transform", "translate(430 62)"); $("screens").append(build);
  for (const part in OFF) select(build.querySelector(part));
  render(0); document.title = "ready";
  if (location.hash === "#record") return;
  const play = now => { render(now / 1000 % LENGTH); requestAnimationFrame(play); };
  requestAnimationFrame(play);
});
