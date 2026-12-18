// Panggil fungsi database Supabase (RPC) lewat REST
async function rpc(fn, args = {}) {
  const c = window.ENTJOK;
  const r = await fetch(`${c.url}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: c.key, "Content-Type": "application/json" },
    body: JSON.stringify(args),
    cache: "no-store",
  });
  const text = await r.text();
  const d = text ? JSON.parse(text) : null;
  if (!r.ok) throw new Error((d && d.message) || "Gagal terhubung");
  return d;
}
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
function waitText(ahead, rooms) {
  const m = Math.round((ahead * (window.ENTJOK.minutesPerGuest || 60)) / Math.max(1, rooms || 1));
  if (m <= 0) return "Sebentar lagi";
  if (m < 60) return `± ${m} menit`;
  const h = Math.floor(m / 60), r = m % 60;
  return `± ${h} jam${r ? ` ${r} menit` : ""}`;
}
const clock = (t) => new Date(t).toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" });
