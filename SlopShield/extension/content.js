// Scans feed images, asks the worker for a verdict, blurs likely-AI ones with a
// "view anyway?" badge. Handles infinite scroll via MutationObserver.
(() => {
  const MIN_DIM = 150;            // ignore avatars/icons
  const seen = new WeakSet();     // images already queued/scanned
  const revealed = new Set();     // cacheKeys the user chose to reveal

  const keyOf = (url) => url.split("#")[0].split("?")[0];

  function isCandidate(img) {
    if (seen.has(img)) return false;
    if (!img.src || !img.src.startsWith("http")) return false;
    const w = img.naturalWidth || img.width;
    const h = img.naturalHeight || img.height;
    if (w && h && (w < MIN_DIM || h < MIN_DIM)) return false; // 0 = not loaded yet → allow
    return true;
  }

  function blur(img, info) {
    if (revealed.has(keyOf(img.src))) return;
    const wrap = document.createElement("div");
    wrap.className = "slopshield-wrap";
    img.parentNode.insertBefore(wrap, img);
    wrap.appendChild(img);
    img.classList.add("slopshield-blur");

    const badge = document.createElement("button");
    badge.className = "slopshield-badge";
    badge.textContent = `🤖 Likely AI (${Math.round(info.likelihood * 100)}%) — view anyway?`;
    if (info.reason) badge.title = info.reason;
    badge.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      img.classList.remove("slopshield-blur");
      revealed.add(keyOf(img.src));
      badge.remove();
    });
    wrap.appendChild(badge);
  }

  async function scan(img) {
    if (!isCandidate(img)) return;
    seen.add(img);
    try {
      const info = await chrome.runtime.sendMessage({ type: "scan", url: img.src });
      if (info && info.verdict === "ai") blur(img, info);
    } catch { /* worker asleep / navigation — ignore */ }
  }

  // Debounce scans so a burst of new nodes batches into one pass.
  let queued = [];
  let timer = null;
  function enqueue(img) {
    if (!isCandidate(img)) return;
    queued.push(img);
    if (!timer) timer = setTimeout(flush, 400);
  }
  function flush() {
    timer = null;
    const batch = queued;
    queued = [];
    batch.forEach(scan);
  }

  function scanAll(root = document) {
    root.querySelectorAll("img").forEach(enqueue);
  }

  chrome.storage.local.get(["enabledHosts"]).then((d) => {
    const hosts = d.enabledHosts ||
      ["instagram.com", "x.com", "twitter.com", "reddit.com", "tiktok.com", "localhost"];
    if (!hosts.some((h) => location.hostname.includes(h))) return;

    scanAll();
    const mo = new MutationObserver((muts) => {
      for (const m of muts) {
        for (const n of m.addedNodes) {
          if (n.nodeType !== 1) continue;
          if (n.tagName === "IMG") enqueue(n);
          else if (n.querySelectorAll) n.querySelectorAll("img").forEach(enqueue);
        }
      }
    });
    mo.observe(document.documentElement, { childList: true, subtree: true });
  });
})();
