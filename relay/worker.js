// Claude on Garmin - relay (Cloudflare Worker).
//
// Holds one small JSON document: the latest usage snapshot pushed by the PC.
//   PUT /v1/usage   Authorization: Bearer <WRITE_TOKEN>   (from pc/push-usage.ps1)
//   GET /v1/usage   Authorization: Bearer <READ_TOKEN>    (from the watch)
//
// Bindings required:
//   USAGE        KV namespace
//   WRITE_TOKEN  secret
//   READ_TOKEN   secret

const JSON_HEADERS = { "Content-Type": "application/json", "Cache-Control": "no-store" };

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
      await env.USAGE.put("usage", JSON.stringify(payload));
      return json({ ok: true });
    }

    if (request.method === "GET") {
      if (!tokenMatches(token, env.READ_TOKEN)) return json({ error: "unauthorized" }, 401);
      const stored = await env.USAGE.get("usage");
      if (!stored) return json({ error: "no_data" }, 404);
      return new Response(stored, { headers: JSON_HEADERS });
    }

    return json({ error: "method_not_allowed" }, 405);
  },
};
