// Claude on Garmin - relay (Cloudflare Worker).
//
// Holds the latest usage snapshot from each source (one per computer / Claude account).
//   PUT /v1/usage   Authorization: Bearer <WRITE_TOKEN>   body: snapshot with optional "source"
//   GET /v1/usage   Authorization: Bearer <READ_TOKEN>    (from the watch)
//
// GET returns every source, plus the most recently updated one at the top level so that
// watch app versions from before multiple sources keep working:
//   { "updated_at": ..., "five_hour": {...}, "seven_day": {...},
//     "sources": [ { "source": "MAC", "updated_at": ..., ... }, { "source": "PC", ... } ] }
//
// Bindings required:
//   USAGE        KV namespace
//   WRITE_TOKEN  secret
//   READ_TOKEN   secret

const JSON_HEADERS = { "Content-Type": "application/json", "Cache-Control": "no-store" };
const KEY_PREFIX = "usage:";
const DEFAULT_SOURCE = "MAIN";   // for snapshots pushed without a source label
const MAX_SOURCES = 6;
// A source that stops pushing disappears after its weekly window must have reset.
const SNAPSHOT_TTL_SECONDS = 8 * 24 * 3600;

function json(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });
}

// Constant-time comparison; an unset secret never matches.
function tokenMatches(given, expected) {
  if (!expected || !given || given.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < given.length; i++) diff |= given.charCodeAt(i) ^ expected.charCodeAt(i);
  return diff === 0;
}

function cleanWindow(w) {
  if (!w || typeof w.pct !== "number" || !isFinite(w.pct)) return undefined;
  const out = { pct: Math.round(w.pct * 10) / 10 };
  if (Number.isInteger(w.resets_at)) out.resets_at = w.resets_at;
  return out;
}

// Store only the fields the watch reads, so nothing else can ever be relayed.
function cleanPayload(body) {
  if (!body || !Number.isInteger(body.updated_at)) return null;
  const out = { updated_at: body.updated_at };
  const fiveHour = cleanWindow(body.five_hour);
  const sevenDay = cleanWindow(body.seven_day);
  if (fiveHour) out.five_hour = fiveHour;
  if (sevenDay) out.seven_day = sevenDay;
  return out;
}

// A short label shown on the watch, e.g. "PC" or "MAC".
function cleanSource(value) {
  if (typeof value === "string" && /^[A-Za-z0-9_-]{1,12}$/.test(value)) return value.toUpperCase();
  return DEFAULT_SOURCE;
}

async function readSources(env) {
  const listed = await env.USAGE.list({ prefix: KEY_PREFIX });
  const sources = [];
  for (const key of listed.keys) {
    const stored = await env.USAGE.get(key.name);
    if (!stored) continue;
    try {
      sources.push({ source: key.name.slice(KEY_PREFIX.length), ...JSON.parse(stored) });
    } catch {
      // skip a corrupt entry rather than failing the whole response
    }
  }
  sources.sort((a, b) => (a.source < b.source ? -1 : a.source > b.source ? 1 : 0));
  return sources.slice(0, MAX_SOURCES);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    // Tolerate a relay URL saved with a trailing slash ("//v1/usage") or a trailing slash on the path.
    const path = url.pathname.replace(/\/{2,}/g, "/").replace(/\/+$/, "");
    if (path !== "/v1/usage") return json({ error: "not_found" }, 404);

    const auth = request.headers.get("Authorization") || "";
    const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";

    if (request.method === "PUT") {
      if (!tokenMatches(token, env.WRITE_TOKEN)) return json({ error: "unauthorized" }, 401);
      let body;
      try {
        body = await request.json();
      } catch {
        return json({ error: "bad_request" }, 400);
      }
      const payload = cleanPayload(body);
      if (!payload) return json({ error: "bad_request" }, 400);
      const source = cleanSource(body.source);
      await env.USAGE.put(KEY_PREFIX + source, JSON.stringify(payload), { expirationTtl: SNAPSHOT_TTL_SECONDS });
      return json({ ok: true, source });
    }

    if (request.method === "GET") {
      if (!tokenMatches(token, env.READ_TOKEN)) return json({ error: "unauthorized" }, 401);
      const sources = await readSources(env);
      if (sources.length === 0) return json({ error: "no_data" }, 404);
      const latest = sources.reduce((a, b) => (b.updated_at > a.updated_at ? b : a));
      const out = { updated_at: latest.updated_at };
      if (latest.five_hour) out.five_hour = latest.five_hour;
      if (latest.seven_day) out.seven_day = latest.seven_day;
      out.sources = sources;
      return json(out);
    }

    return json({ error: "method_not_allowed" }, 405);
  },
};
