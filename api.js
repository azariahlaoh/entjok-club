// Calls the Supabase database functions (RPC) over REST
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
  if (!r.ok) throw new Error((d && d.message) || "Can't reach the queue");
  return d;
}
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// Minutes to wait with `ahead` guests in front, shared across open rooms
const waitMin = (ahead, rooms) => Math.round((ahead * (window.ENTJOK.minutesPerGuest || 60)) / Math.max(1, rooms || 1));
function dur(m) {
  if (m < 60) return `${m} min`;
  const h = Math.floor(m / 60), r = m % 60;
  return `${h} h${r ? ` ${r} min` : ""}`;
}
const sentence = (s) => (/[.!?]$/.test(s) ? s : s + ".");
const clock = (t) => new Date(t).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });

// Header figures: waiting now, being called, rough wait for a new guest
function figures(q, rooms) {
  const waiting = q.filter((x) => x.status === "waiting").length;
  const called = q.filter((x) => x.status === "called").length;
  $("fWait").textContent = waiting;
  $("fCalled").textContent = called || "—";
  $("fTime").textContent = dur(waitMin(waiting, rooms));
}
