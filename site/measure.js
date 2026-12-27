// The page is measured like a screen: pointing at a word of the main title closes a box around it,
// visitors pull their own lines out of the rulers and take a picture of the page to see that none of this is in it.
const RULER = 22, body = document.body, calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
const make = (tag, name, parent) => { const e = document.createElement(tag); e.className = name; parent.append(e); return e; };
// In Hebrew the scroll bar may be on the left, and the page starts after it.
const start = () => body.getBoundingClientRect().left + scrollX;
const top_ = document.querySelector(".ruler.top"), left = document.querySelector(".ruler.left");
document.documentElement.classList.add("live");
document.getElementById("try").hidden = false;

// ---- The main title, one word at a time.
function split(title, name) {
  const parts = title.textContent.trim().split(/(\s+)/);
  title.textContent = "";
  return parts.flatMap(part => {
    if (!part.trim()) { title.append(part); return []; }
    const word = make("span", name, title); word.textContent = part; return [word];
  });
}
const title = document.querySelector("h1");
let words = split(title, "word");
const board = document.createElement("canvas"), edges = new Map();

/** Where the ink of a text begins and ends around its starting point, for a size of 1. Read from its pixels: browsers do not agree on these numbers. */
function outline(text, style) {
  const size = 200, key = [text, style.fontWeight, style.fontFamily, document.fonts.status].join();
  if (edges.has(key)) return edges.get(key);
  const pen = board.getContext("2d", { willReadFrequently: true }), font = `${style.fontWeight} ${size}px ${style.fontFamily}`;
  pen.font = font; const width = pen.measureText(text).width, W = board.width = Math.ceil(width) + 2 * size, H = board.height = 3 * size;
  pen.font = font; pen.direction = "ltr"; pen.textAlign = "left"; pen.fillText(text, size, 2 * size); // A new width clears the font.
  const dots = pen.getImageData(0, 0, W, H).data; let l = W, r = 0, t = H, b = 0;
  for (let i = 3; i < dots.length; i += 4) if (dots[i] > 100) { const n = (i - 3) / 4, x = n % W, y = (n - x) / W; l = Math.min(l, x); r = Math.max(r, x + 1); t = Math.min(t, y); b = Math.max(b, y + 1); }
  const found = { l: (l - size) / size, r: (width + size - r) / size, t: (2 * size - t) / size, b: (b - 2 * size) / size };
  edges.set(key, found); return found;
}
/** The box of the letters themselves, without the space the line keeps around them. In page coordinates. */
function ink(word) {
  const r = word.getBoundingClientRect(), style = getComputedStyle(word), size = parseFloat(style.fontSize), x = scrollX - start(), dots = devicePixelRatio;
  const pen = board.getContext("2d", { willReadFrequently: true }); pen.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
  const m = pen.measureText(word.textContent), letters = [...word.textContent], all = outline(word.textContent, style);
  if (style.direction === "rtl") letters.reverse();
  // Browsers draw letters from a whole dot of the screen, not from the exact height of the line.
  const base = Math.floor((r.top + m.fontBoundingBoxAscent * r.height / (m.fontBoundingBoxAscent + m.fontBoundingBoxDescent)) * dots) / dots + scrollY;
  return { l: r.left + x + outline(letters[0], style).l * size, r: r.right + x - (parseFloat(style.letterSpacing) || 0) - outline(letters.at(-1), style).r * size, t: base - all.t * size, b: base + all.b * size };
}

let word = null;
/** Where the word is, and where its two sizes go: outside the title, as in a technical drawing, so that they cover no letter. */
function target() {
  const all = words.map(ink), mine = ink(word), row = all.filter(other => other.t < mine.b && other.b > mine.t);
  return { ...mine, x: Math.max(...row.map(other => other.r)) + 9, y: Math.min(...all.map(other => other.t)) - 9 };
}

// ---- The box and its four lines.
const layer = make("div", "measure", body); layer.setAttribute("aria-hidden", "true");
const lines = { l: make("div", "long v", layer), r: make("div", "long v", layer), t: make("div", "long h", layer), b: make("div", "long h", layer) };
const box = make("div", "box", layer), wide = make("div", "size w", layer), tall = make("div", "size t", layer);
const EDGES = ["l", "t", "r", "b", "x", "y"], ease = t => 1 - (1 - Math.max(0, Math.min(1, t))) ** 4;
let now, from, started = 0, running = false;

function measure(next) {
  if (next === word) return;
  const shown = !!word;
  word = next;
  layer.classList.toggle("on", !!word);
  if (!word) return;
  const goal = target();
  // The first box opens from the middle of the word; the next ones slide over from the word before.
  if (!shown) { const x = (goal.l + goal.r) / 2, y = (goal.t + goal.b) / 2; now = { ...goal, l: x, r: x, t: y, b: y }; }
  from = { ...now }; started = performance.now();
  if (!running) { running = true; requestAnimationFrame(draw); }
}
function draw(time) {
  if (!word) { running = false; return; }
  const goal = target(), t = calm ? 1 : (time - started) / 420;
  for (const edge of EDGES) now[edge] = from[edge] + (goal[edge] - from[edge]) * ease(t);
  show();
  if (t < 1) requestAnimationFrame(draw); else running = false;
}
function show() {
  const w = Math.max(0, now.r - now.l), h = Math.max(0, now.b - now.t), limit = document.documentElement.clientWidth - 3;
  // The border stays outside the letters, on whole pixels, so that it never covers them. The long lines carry on its sides.
  const x = Math.floor(now.l) - 2, y = Math.floor(now.t) - 2, right = Math.ceil(now.r), bottom = Math.ceil(now.b);
  box.style.transform = `translate(${x}px, ${y}px)`; box.style.width = right + 2 - x + "px"; box.style.height = bottom + 2 - y + "px";
  lines.l.style.transform = `translateX(${x + 1}px)`; lines.r.style.transform = `translateX(${right}px)`;
  lines.t.style.transform = `translateY(${y + 1}px)`; lines.b.style.transform = `translateY(${bottom}px)`;
  wide.textContent = Math.round(w); tall.textContent = Math.round(h);
  wide.style.transform = `translate(${Math.max(RULER + 3, Math.min(now.l + w / 2 - wide.offsetWidth / 2, limit - wide.offsetWidth))}px, ${now.y - 22}px)`;
  tall.style.transform = `translate(${Math.min(now.x, limit - tall.offsetWidth)}px, ${now.t + h / 2 - 11}px)`;
}

// ---- Rulers, and the size of everything.
function scale() {
  const height = body.offsetHeight, width = document.documentElement.clientWidth;
  layer.style.height = left.style.height = height + "px";
  document.querySelectorAll(".line.v").forEach(line => { line.style.height = height + "px"; });
  top_.replaceChildren(); left.replaceChildren();
  for (const [ruler, length, edge] of [[top_, width, "left"], [left, height - 60, "top"]]) {
    for (let n = 0; n < length; n += 100) { const i = make("i", "", ruler); i.textContent = n; i.style[edge] = RULER + n + 4 + "px"; }
  }
  if (word && !running) { now = target(); show(); }
  surround();
}

// ---- The visitor. With a finger, a tap on a word measures it and a tap elsewhere clears it.
title.addEventListener("pointerover", event => { const over = event.target.closest(".word"); if (over && event.pointerType !== "touch") measure(over); });
title.addEventListener("pointerleave", event => { if (event.pointerType !== "touch") measure(null); });
document.addEventListener("click", event => measure(event.target.closest(".word")));

function pull(line, event) {
  event.preventDefault();
  const across = line.classList.contains("h");
  const put = e => {
    const at = across ? e.pageY : e.pageX - start();
    line.style[across ? "top" : "left"] = at + "px";
    line.at = across ? e.clientY : e.clientX;
    line.firstChild.textContent = Math.max(0, Math.round(at - RULER));
    if (!across) line.firstChild.style.top = scrollY + RULER + 8 + "px";
  };
  const move = e => { if (e.pointerId === event.pointerId) put(e); };
  const end = e => {
    if (e.pointerId !== event.pointerId) return;
    for (const [name, call] of [["pointermove", move], ["pointerup", end], ["pointercancel", end]]) removeEventListener(name, call);
    if (line.at <= RULER) line.remove();
  };
  for (const [name, call] of [["pointermove", move], ["pointerup", end], ["pointercancel", end]]) addEventListener(name, call);
  put(event);
}
for (const [ruler, kind] of [[top_, "h"], [left, "v"]]) ruler.addEventListener("pointerdown", event => {
  const line = make("div", "line " + kind, body); make("span", "", line);
  if (kind === "v") line.style.height = body.offsetHeight + "px";
  pull(line, event);
});
document.addEventListener("pointerdown", event => { const line = event.target.closest(".line"); if (line) pull(line, event); });

// ---- The guides around the title about screenshots: they come out of the rulers when the visitor gets there.
const clean = document.getElementById("clean");
let letters = split(clean.querySelector("h2"), "");
const guides = ["v", "h up", "v", "h"].map((kind, n) => { const guide = make("div", "guide " + kind, clean); guide.setAttribute("aria-hidden", "true"); guide.style.setProperty("--n", n); make("span", "", guide); return guide; });
function surround() {
  const boxes = letters.map(ink), top = clean.getBoundingClientRect().top + scrollY;
  const places = [Math.min(...boxes.map(box => box.l)) - 2, Math.min(...boxes.map(box => box.t)) - 2, Math.max(...boxes.map(box => box.r)), Math.max(...boxes.map(box => box.b))].map(Math.round);
  guides.forEach((guide, n) => { guide.style[n % 2 ? "top" : "left"] = places[n] - (n % 2 ? top : 0) + "px"; guide.firstChild.textContent = places[n] - RULER; });
}
new IntersectionObserver(([entry]) => { if (entry.intersectionRatio > .45) clean.classList.add("on"); else if (!entry.isIntersecting) clean.classList.remove("on"); }, { threshold: [0, .5] }).observe(clean);

// ---- The picture: the page as it is now, without what Linjal draws over it.
const shot = document.getElementById("shot"); shot.hidden = false;
let gone = 0;
shot.addEventListener("click", () => {
  document.querySelector(".print")?.remove(); clearTimeout(gone);
  const w = document.documentElement.clientWidth, h = innerHeight, ratio = Math.min(320 / w, .5, 260 / h);
  const print = document.createElement("button"), view = make("div", "", print), copy = make("div", "", view), note = make("span", "", print);
  print.className = "print"; note.textContent = shot.dataset.done; view.inert = true; view.setAttribute("aria-hidden", "true");
  view.style.width = w * ratio + "px"; view.style.height = h * ratio + "px"; note.style.width = w * ratio + "px";
  for (const part of body.children) if (!part.matches(".ruler, .corner, .measure, .line, .print, .flash, script")) copy.append(part.cloneNode(true));
  copy.querySelectorAll(".guide").forEach(part => part.remove());
  copy.querySelectorAll("[id]").forEach(part => part.removeAttribute("id"));
  copy.style.width = w + "px"; copy.style.transform = `scale(${ratio}) translateY(${-scrollY}px)`;
  const flash = make("div", "flash", body); setTimeout(() => flash.remove(), 400);
  body.append(print);
  const away = () => { clearTimeout(gone); print.remove(); };
  print.addEventListener("click", away); gone = setTimeout(away, 9000);
});

// language.js has changed the texts: the titles are whole again.
document.addEventListener("language", () => { measure(null); words = split(title, "word"); letters = split(clean.querySelector("h2"), ""); scale(); document.fonts.ready.then(scale); });

scale();
new ResizeObserver(scale).observe(body);
document.fonts.ready.then(scale);

const copy = document.getElementById("copy"), command = document.getElementById("command");
copy.addEventListener("click", async () => {
  if (copy.textContent === copy.dataset.done) return;
  const label = copy.textContent;
  try { await navigator.clipboard.writeText(command.textContent); copy.textContent = copy.dataset.done; }
  catch { getSelection().selectAllChildren(command); }
  setTimeout(() => { if (copy.textContent === copy.dataset.done) copy.textContent = label; }, 2000);
});
