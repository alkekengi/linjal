// The page is written in English. The other languages are in text/<language>.json: one is loaded only when it is needed,
// because the address asks for it (?lang=it), it was chosen before, or the browser prefers it.
(() => {
  const page = document.documentElement, OTHERS = ["it", "fr", "rm", "de", "nb", "sv", "pl", "ru", "el", "tr", "sw", "he"];
  const known = code => { code = (code || "").toLowerCase().split("-")[0]; if (code === "no" || code === "nn") code = "nb"; return code === "en" || OTHERS.includes(code) ? code : null; };
  const remember = code => { try { return code ? localStorage.setItem("language", code) : localStorage.getItem("language"); } catch { return null; } };
  const load = code => code === "en" ? null : fetch(`text/${code}.json`).then(answer => answer.ok ? answer.json() : Promise.reject(answer.status));
  const each = (name, use) => document.querySelectorAll(`[data-${name}]`).forEach(element => use(element, element.getAttribute(`data-${name}`)));
  const english = {};

  /** Texts with a link are written as "before <a>link</a> after": the link itself is already in the page. */
  function write(element, text) {
    const link = element.querySelector("a"), parts = text.split(/<\/?a>/);
    if (!link || parts.length !== 3) { element.textContent = text; return; }
    link.textContent = parts[1]; element.replaceChildren(parts[0], link, parts[2]);
  }
  function show(code, texts) {
    page.lang = code; page.dir = code === "he" ? "rtl" : "ltr";
    each("text", (element, key) => write(element, texts[key]));
    each("done-text", (element, key) => { element.dataset.done = texts[key]; });
    each("label", (element, key) => element.setAttribute("aria-label", texts[key]));
    const menu = document.getElementById("languages");
    menu.querySelectorAll("a").forEach(link => { link.hidden = link.lang === code; if (link.hidden) menu.querySelector("summary").textContent = link.textContent; });
    document.dispatchEvent(new Event("language"));
  }

  const asked = known(new URLSearchParams(location.search).get("lang"));
  const first = asked || known(remember()) || (navigator.languages || []).map(known).find(Boolean) || "en";
  const loading = load(first);
  if (loading) { page.style.visibility = "hidden"; setTimeout(() => { page.style.visibility = ""; }, 1500); } // No flash of English.

  document.addEventListener("DOMContentLoaded", async () => {
    each("text", (element, key) => { const link = element.querySelector("a"); english[key] = link ? element.innerHTML.replace(/<a [^>]*>/, "<a>") : element.textContent; });
    each("done-text", (element, key) => { english[key] = element.dataset.done; });
    each("label", (element, key) => { english[key] = element.getAttribute("aria-label"); });
    try { show(first, await loading || english); } catch { show("en", english); }
    page.style.visibility = "";
    document.getElementById("languages").addEventListener("click", async event => {
      const link = event.target.closest("a");
      if (!link || event.metaKey || event.ctrlKey || event.shiftKey) return;
      event.preventDefault();
      try { show(link.lang, await load(link.lang) || english); } catch { return; }
      remember(link.lang); history.replaceState(null, "", `?lang=${link.lang}`);
      document.getElementById("languages").open = false;
    });
  });
})();
