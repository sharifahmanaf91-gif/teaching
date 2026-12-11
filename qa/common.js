// Shared helpers for the student page and the lecturer screen.
(function () {
  const cfg = window.QA_CONFIG || {};
  const base = cfg.API_BASE || (cfg.SUPABASE_URL || "").replace(/\/+$/, "") + "/rest/v1";
  const key = (cfg.SUPABASE_KEY || "").trim();

  function configured() {
    return !!(cfg.API_BASE || (cfg.SUPABASE_URL && key));
  }

  async function rpc(name, args, opts) {
    const headers = { "Content-Type": "application/json" };
    if (key) {
      headers.apikey = key;
      // New "sb_publishable_..." keys go only in apikey; old JWT anon keys also go in Authorization.
      if (!key.startsWith("sb_")) headers.Authorization = "Bearer " + key;
    }
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), (opts && opts.timeout) || 12000);
    let res;
    try {
      res = await fetch(base + "/rpc/" + name, {
        method: "POST", headers, body: JSON.stringify(args || {}), signal: ctrl.signal, cache: "no-store"
      });
    } catch (e) {
      throw new Error("No connection. Check your internet and try again.");
    } finally {
      clearTimeout(timer);
    }
    const text = await res.text();
    let data = null;
    try { data = text ? JSON.parse(text) : null; } catch (e) { /* not JSON */ }
    if (!res.ok) {
      const msg = (data && (data.message || data.error)) || ("Server error " + res.status);
      const err = new Error(msg);
      err.status = res.status;
      throw err;
    }
    return data;
  }

  // A random id kept on this phone, so we can stop double votes and spam
  // without asking for names or logins.
  function deviceId() {
    let id = null;
    try { id = localStorage.getItem("qa_device_id"); } catch (e) { /* private mode */ }
    if (!id || id.length < 8) {
      const a = new Uint8Array(12);
      (window.crypto || window.msCrypto).getRandomValues(a);
      id = Array.from(a, (b) => b.toString(16).padStart(2, "0")).join("");
      try { localStorage.setItem("qa_device_id", id); } catch (e) { /* ignore */ }
    }
    return id;
  }

  function store(k, v) {
    try {
      if (v === undefined) return JSON.parse(localStorage.getItem(k) || "null");
      localStorage.setItem(k, JSON.stringify(v));
    } catch (e) { return null; }
  }

  function el(tag, attrs, ...kids) {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (k === "class") n.className = v;
      else if (k === "text") n.textContent = v;
      else if (k.startsWith("on")) n.addEventListener(k.slice(2), v);
      else if (v !== false && v != null) n.setAttribute(k, v === true ? "" : v);
    }
    for (const kid of kids.flat()) {
      if (kid == null || kid === false) continue;
      n.appendChild(typeof kid === "string" ? document.createTextNode(kid) : kid);
    }
    return n;
  }

  function timeAgo(iso) {
    const s = Math.max(0, (Date.now() - new Date(iso).getTime()) / 1000);
    if (s < 60) return "just now";
    if (s < 3600) return Math.floor(s / 60) + " min ago";
    return Math.floor(s / 3600) + " h ago";
  }

  // Poller: asks the server for changes every few seconds. Only changed
  // questions come back, so it stays light even with 100+ phones.
  function poller(code, onData, intervalMs) {
    let since = null, timer = null, stopped = false, failures = 0, busy = false, again = false;
    async function tick() {
      if (stopped) return;
      if (busy) { again = true; return; }
      busy = true;
      try {
        const data = await rpc("qa_poll", { p_code: code, p_since: since });
        since = data.now;
        failures = 0;
        onData(data, null);
      } catch (e) {
        failures++;
        onData(null, e);
      }
      busy = false;
      if (again) { again = false; timer = setTimeout(tick, 0); return; }
      const hidden = document.visibilityState === "hidden";
      const wait = hidden ? 20000 : Math.min(intervalMs * Math.pow(2, failures), 30000);
      // small random jitter so 100 phones do not all ask at the same moment
      timer = setTimeout(tick, wait + Math.random() * 800);
    }
    document.addEventListener("visibilitychange", () => {
      if (document.visibilityState === "visible" && !stopped) { clearTimeout(timer); tick(); }
    });
    tick();
    return {
      now() { clearTimeout(timer); tick(); },
      reset() { since = null; clearTimeout(timer); tick(); },
      stop() { stopped = true; clearTimeout(timer); }
    };
  }

  // Word cloud: groups words and sizes them by how many people sent them.
  const CLOUD_COLOURS = ["#0f766e", "#1d4ed8", "#b45309", "#be185d", "#6d28d9", "#15803d", "#c2410c", "#0e7490"];
  function renderCloud(container, words, opts) {
    const counts = new Map();
    for (const w of words) counts.set(w, (counts.get(w) || 0) + 1);
    const list = [...counts.entries()].sort((a, b) => b[1] - a[1]).slice(0, (opts && opts.max) || 80);
    container.textContent = "";
    if (!list.length) {
      container.appendChild(el("p", { class: "cloud-empty", text: (opts && opts.empty) || "No words yet." }));
      return;
    }
    const top = list[0][1];
    const minS = (opts && opts.minSize) || 1, maxS = (opts && opts.maxSize) || 4;
    // put the biggest words in the middle
    const ordered = [];
    list.forEach((item, i) => (i % 2 ? ordered.push(item) : ordered.unshift(item)));
    for (const [word, n] of ordered) {
      const size = minS + (maxS - minS) * (top === 1 ? 0.3 : (n - 1) / (top - 1));
      const hash = [...word].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7);
      container.appendChild(el("span", {
        class: "cloud-word",
        style: `font-size:${size.toFixed(2)}rem;color:${CLOUD_COLOURS[hash % CLOUD_COLOURS.length]}`,
        title: n + (n === 1 ? " person" : " people"),
        text: word
      }));
    }
  }

  window.QA = { configured, rpc, deviceId, store, el, timeAgo, poller, renderCloud };
})();
