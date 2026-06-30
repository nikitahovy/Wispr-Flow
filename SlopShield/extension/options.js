const DEFAULT_MODEL = "qwen/qwen3.6-27b";
const DEFAULT_HOSTS = ["instagram.com", "x.com", "twitter.com", "reddit.com", "tiktok.com", "localhost"];

const $ = (id) => document.getElementById(id);

async function load() {
  const d = await chrome.storage.local.get(["groqKey", "threshold", "model", "enabledHosts"]);
  $("groqKey").value = d.groqKey || "";
  const thr = typeof d.threshold === "number" ? d.threshold : 0.7;
  $("threshold").value = thr;
  $("thrVal").textContent = thr;
  $("model").value = d.model || DEFAULT_MODEL;
  $("hosts").value = (d.enabledHosts || DEFAULT_HOSTS).join(", ");
}

$("threshold").addEventListener("input", (e) => { $("thrVal").textContent = e.target.value; });

$("save").addEventListener("click", async () => {
  const hosts = $("hosts").value.split(",").map((s) => s.trim()).filter(Boolean);
  await chrome.storage.local.set({
    groqKey: $("groqKey").value.trim(),
    threshold: parseFloat($("threshold").value),
    model: $("model").value.trim() || DEFAULT_MODEL,
    enabledHosts: hosts.length ? hosts : DEFAULT_HOSTS,
  });
  $("saved").textContent = "Saved ✓";
  setTimeout(() => ($("saved").textContent = ""), 1500);
});

load();
