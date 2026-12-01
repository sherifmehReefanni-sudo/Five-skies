// sunnah.com route for the Five Skies relay (HANDOFF H1 to H3, H10, H15).
// The app calls /sunnah/v1/<path>; the relay adds the X-API-Key it keeps as the secret
// SUNNAH_API_KEY and forwards GET only, to a short allow list of paths.
// Our promise to sunnah.com (issue #4540): at most 2 requests a second and 5,000 a day,
// for all users together. Answers are edge cached for 7 days; a Durable Object counts
// calls to sunnah.com; above 4,000 in a UTC day the relay answers from cache only.

export const SUNNAH_PREFIX = "/sunnah/v1/";
export const SUNNAH_BASE = "https://api.sunnah.com/v1/";

// Collections the app may read. Others answer 404 here.
export const SUNNAH_COLLECTIONS = ["bukhari", "muslim", "hisn", "nawawi40"];

export const SUNNAH_CACHE_SECONDS = 7 * 24 * 3600;
// A missing hadith is remembered for a day so repeated lookups do not spend the budget.
export const SUNNAH_NOT_FOUND_CACHE_SECONDS = 24 * 3600;
export const SUNNAH_DAILY_SOFT_LIMIT = 4000;
export const SUNNAH_PER_SECOND = 2;
export const SUNNAH_MAX_REFS = 10;

const SEGMENT = "[A-Za-z0-9]{1,16}";
const COLLECTION = "([a-z0-9]{1,24})";

// Path patterns after /sunnah/v1/ and the query keys each one accepts.
const ROUTES = [
  { re: new RegExp(`^collections/${COLLECTION}$`), query: [] },
  { re: new RegExp(`^collections/${COLLECTION}/books$`), query: ["limit", "page"] },
  { re: new RegExp(`^collections/${COLLECTION}/books/${SEGMENT}/chapters$`), query: ["limit", "page"] },
  { re: new RegExp(`^collections/${COLLECTION}/books/${SEGMENT}/hadiths$`), query: ["limit", "page"] },
  { re: new RegExp(`^collections/${COLLECTION}/hadiths/${SEGMENT}$`), query: [] },
  { re: /^hadiths\/refs$/, query: ["refs"] },
];

// Hadith numbers as sunnah.com sends them (F1 probe): digits and letters, and in Sahih Muslim
// also spaces and commas ("8 a", "12 a, b"). First and last characters are a letter or digit.
export const HADITH_NUMBER = /^[A-Za-z0-9](?:[A-Za-z0-9 ,]{0,22}[A-Za-z0-9])?$/;
// In refs a comma separates refs, so a number there has no comma.
const REF = /^([a-z0-9]{1,24}):([A-Za-z0-9](?:[A-Za-z0-9 ]{0,22}[A-Za-z0-9])?)$/;

function json(status, body, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      ...extraHeaders,
    },
  });
}

/**
 * Checks the request path and query. Returns { sub, query } with a rebuilt, canonical query
 * (sorted, only allowed keys), or null when anything is outside the allow list.
 */
export function parseSunnahRequest(rawUrl) {
  let url;
  try {
    url = new URL(rawUrl);
  } catch {
    return null;
  }
  // Raw form must already be plain: no encoding tricks, no dot segments, no doubled slashes.
  const rawPath = rawUrl.replace(/^[a-z][a-z0-9+.-]*:\/\/[^/]*/i, "").split("?")[0];
  if (rawPath !== url.pathname) return null;
  if (!url.pathname.startsWith(SUNNAH_PREFIX)) return null;
  let sub = url.pathname.slice(SUNNAH_PREFIX.length);
  if (sub.includes("//") || sub.endsWith("/")) return null;

  // One hadith by number: the last segment may be percent-encoded (space, comma). Decode it once,
  // check it, and encode it again in one canonical form for sunnah.com and the cache key.
  let checkSub = sub;
  const parts = sub.split("/");
  if (parts.length === 4 && parts[0] === "collections" && parts[2] === "hadiths") {
    let number;
    try {
      number = decodeURIComponent(parts[3]);
    } catch {
      return null;
    }
    if (!HADITH_NUMBER.test(number)) return null;
    sub = `collections/${parts[1]}/hadiths/${encodeURIComponent(number)}`;
    checkSub = `collections/${parts[1]}/hadiths/0`;
  }
  if (!/^[A-Za-z0-9/]+$/.test(checkSub)) return null;

  const route = ROUTES.find((r) => r.re.test(checkSub));
  if (!route) return null;
  const match = checkSub.match(route.re);
  if (match && match[1] && !SUNNAH_COLLECTIONS.includes(match[1])) return null;

  const params = new URLSearchParams();
  const seen = new Set();
  for (const [key, value] of url.searchParams) {
    if (!route.query.includes(key) || seen.has(key)) return null;
    seen.add(key);
    if (key === "limit" || key === "page") {
      if (!/^\d{1,4}$/.test(value)) return null;
      const n = Number(value);
      if (key === "limit" && (n < 1 || n > 100)) return null;
      if (key === "page" && (n < 1 || n > 1000)) return null;
      params.set(key, String(n));
    } else if (key === "refs") {
      const refs = value.split(",");
      if (refs.length < 1 || refs.length > SUNNAH_MAX_REFS) return null;
      for (const ref of refs) {
        const m = ref.match(REF);
        if (!m || !SUNNAH_COLLECTIONS.includes(m[1])) return null;
      }
      params.set(key, refs.join(","));
    }
  }
  if (route.query.includes("refs") && !params.has("refs")) return null;
  params.sort();
  const query = params.toString();
  return { sub, query: query ? `?${query.replace(/%2C/gi, ",").replace(/%3A/gi, ":")}` : "" };
}

/** Seconds from `now` (ms) to the next UTC midnight, at least 60. */
export function secondsToUtcMidnight(now) {
  const d = new Date(now);
  const next = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + 1);
  return Math.max(60, Math.ceil((next - now) / 1000));
}

/**
 * Durable Object that counts calls to sunnah.com for every relay instance together.
 * One object (name "budget"). POST /take answers {ok:true} or {ok:false, reason, retryAfter}.
 * Uses the fetch handler and key-value storage only, so it needs no runtime imports.
 */
export class SunnahBudget {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.recent = [];
    this.now = () => Date.now();
  }

  async fetch(request) {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    const now = this.now();
    const day = new Date(now).toISOString().slice(0, 10);
    const stored = (await this.state.storage.get("day")) || { day, count: 0 };
    const today = stored.day === day ? stored : { day, count: 0 };
    if (today.count >= SUNNAH_DAILY_SOFT_LIMIT) {
      return json(200, { ok: false, reason: "daily", retryAfter: secondsToUtcMidnight(now) });
    }
    this.recent = this.recent.filter((t) => now - t < 1000);
    if (this.recent.length >= SUNNAH_PER_SECOND) {
      return json(200, { ok: false, reason: "second", retryAfter: 1 });
    }
    this.recent.push(now);
    today.count += 1;
    await this.state.storage.put("day", today);
    return json(200, { ok: true, count: today.count });
  }
}

async function takeBudget(env) {
  const ns = env.SUNNAH_BUDGET;
  const stub = ns.get(ns.idFromName("budget"));
  const res = await stub.fetch("https://budget/take", { method: "POST" });
  return res.json();
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function getCache() {
  return typeof caches !== "undefined" && caches && caches.default ? caches.default : null;
}

/** Handles one /sunnah/v1/ request after the app key check. */
export async function handleSunnah(request, env, ctx, url, now = () => Date.now()) {
  const parsed = parseSunnahRequest(request.url);
  if (!parsed) return json(404, { error: "not_found" });

  if (!env.SUNNAH_API_KEY || !env.SUNNAH_BUDGET) {
    console.error("sunnah route not configured");
    return json(503, { error: "sunnah_not_configured" });
  }

  const cache = getCache();
  // Cache key: canonical path and query only; never the app key or the sunnah.com key.
  const cacheKey = new Request(`${url.origin}${SUNNAH_PREFIX}${parsed.sub}${parsed.query}`, { method: "GET" });
  if (cache) {
    const hit = await cache.match(cacheKey);
    if (hit) return hit;
  }

  let budget;
  try {
    budget = await takeBudget(env);
    if (!budget.ok && budget.reason === "second") {
      await sleep(700);
      budget = await takeBudget(env);
    }
  } catch {
    console.error("sunnah budget unavailable");
    return json(503, { error: "daily_limit" }, { "Retry-After": "300" });
  }
  if (!budget.ok) {
    if (budget.reason === "daily") {
      return json(503, { error: "daily_limit" }, { "Retry-After": String(budget.retryAfter ?? secondsToUtcMidnight(now())) });
    }
    return json(429, { error: "rate_limited" }, { "Retry-After": "1" });
  }

  let upstream;
  try {
    upstream = await fetch(`${SUNNAH_BASE}${parsed.sub}${parsed.query}`, {
      method: "GET",
      headers: { "X-API-Key": env.SUNNAH_API_KEY, Accept: "application/json" },
    });
  } catch {
    console.error("sunnah.com request failed");
    return json(502, { error: "upstream_unreachable" });
  }

  if (upstream.status === 401 || upstream.status === 403) {
    console.error(`sunnah.com refused the key: ${upstream.status}`);
    return json(502, { error: "upstream_auth_failed" });
  }
  if (upstream.status === 404) {
    const res = json(404, { error: "not_found" }, { "Cache-Control": `public, max-age=${SUNNAH_NOT_FOUND_CACHE_SECONDS}` });
    if (cache) {
      const put = cache.put(cacheKey, res.clone()).catch(() => {});
      if (ctx && typeof ctx.waitUntil === "function") ctx.waitUntil(put);
      else await put;
    }
    return res;
  }
  if (upstream.status === 429) {
    return json(429, { error: "rate_limited" }, { "Retry-After": "60" });
  }
  if (upstream.status !== 200) {
    return json(502, { error: "upstream_error", status: upstream.status });
  }

  // Only the body and content type come from sunnah.com. No other upstream header is copied.
  const body = request.method === "HEAD" ? null : await upstream.arrayBuffer();
  const res = new Response(body, {
    status: 200,
    headers: {
      "Content-Type": upstream.headers.get("content-type") || "application/json",
      "Cache-Control": `public, max-age=${SUNNAH_CACHE_SECONDS}`,
      "X-Content-Type-Options": "nosniff",
    },
  });
  if (cache && request.method === "GET") {
    const put = cache.put(cacheKey, res.clone()).catch(() => {});
    if (ctx && typeof ctx.waitUntil === "function") ctx.waitUntil(put);
    else await put;
  }
  return res;
}
