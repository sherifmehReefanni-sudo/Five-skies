// Run with: node --test test/
// sunnah.com route: allow list, key handling, edge cache, daily budget. Stubs only, no network.

import { test, beforeEach, afterEach } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";
import {
  SunnahBudget,
  parseSunnahRequest,
  secondsToUtcMidnight,
  SUNNAH_DAILY_SOFT_LIMIT,
} from "../src/sunnah.js";

const SUNNAH_KEY = "stub-sunnah-key-do-not-leak";
const APP_KEY = "stub-app-key-123";
const ORIGIN = "https://relay.example";

const realFetch = globalThis.fetch;
const realCaches = globalThis.caches;
let upstream;

function memoryStorage() {
  const map = new Map();
  return {
    async get(k) { return map.get(k); },
    async put(k, v) { map.set(k, structuredClone(v)); },
  };
}

function makeBudgetNamespace(now = () => Date.now()) {
  const budget = new SunnahBudget({ storage: memoryStorage() }, {});
  budget.now = now;
  let calls = 0;
  return {
    budget,
    get calls() { return calls; },
    idFromName(name) { return `id-${name}`; },
    get() {
      return {
        fetch: (input, init) => {
          calls++;
          return budget.fetch(new Request(typeof input === "string" ? input : input.url, init));
        },
      };
    },
  };
}

function memoryCache() {
  const map = new Map();
  return {
    map,
    async match(req) {
      const hit = map.get(req.url);
      return hit ? hit.clone() : undefined;
    },
    async put(req, res) { map.set(req.url, res.clone()); },
  };
}

function env(extra = {}) {
  return { APP_KEY, SUNNAH_API_KEY: SUNNAH_KEY, SUNNAH_BUDGET: makeBudgetNamespace(), ...extra };
}

function req(path, { method = "GET", appKey = APP_KEY } = {}) {
  const headers = appKey ? { "x-app-key": appKey } : {};
  return new Request(`${ORIGIN}${path}`, { method, headers });
}

beforeEach(() => {
  upstream = { calls: [], status: () => 200 };
  globalThis.fetch = async (input, init = {}) => {
    const url = typeof input === "string" ? input : input.url;
    if (!url.startsWith("https://api.sunnah.com/v1/")) throw new Error(`unexpected fetch to ${url}`);
    upstream.calls.push({ url, headers: { ...init.headers }, method: init.method });
    const status = upstream.status(url);
    return new Response(JSON.stringify(status === 200 ? { data: [], path: new URL(url).pathname } : { error: "x" }), {
      status,
      headers: { "content-type": "application/json", "set-cookie": "upstream=1", "x-amzn-requestid": "abc" },
    });
  };
  globalThis.caches = { default: memoryCache() };
});

afterEach(() => {
  globalThis.fetch = realFetch;
  globalThis.caches = realCaches;
});

test("allowed paths are forwarded with the key header and a canonical query", async () => {
  const cases = [
    ["/sunnah/v1/collections/bukhari", "collections/bukhari"],
    ["/sunnah/v1/collections/muslim/books?page=1&limit=100", "collections/muslim/books?limit=100&page=1"],
    ["/sunnah/v1/collections/bukhari/books/1/chapters?limit=100", "collections/bukhari/books/1/chapters?limit=100"],
    ["/sunnah/v1/collections/bukhari/books/60/hadiths?limit=100&page=2", "collections/bukhari/books/60/hadiths?limit=100&page=2"],
    ["/sunnah/v1/collections/muslim/hadiths/7a", "collections/muslim/hadiths/7a"],
    ["/sunnah/v1/collections/muslim/hadiths/8%20a", "collections/muslim/hadiths/8%20a"],
    ["/sunnah/v1/collections/muslim/hadiths/12%20a%2C%20b", "collections/muslim/hadiths/12%20a%2C%20b"],
    ["/sunnah/v1/collections/muslim/hadiths/%31", "collections/muslim/hadiths/1"],
    ["/sunnah/v1/hadiths/refs?refs=muslim:8%20a,bukhari:1", "hadiths/refs?refs=muslim:8+a,bukhari:1"],
    ["/sunnah/v1/collections/hisn/hadiths/1", "collections/hisn/hadiths/1"],
    ["/sunnah/v1/hadiths/refs?refs=bukhari:1,muslim:2", "hadiths/refs?refs=bukhari:1,muslim:2"],
  ];
  for (const [path, expected] of cases) {
    const res = await worker.fetch(req(path), env());
    assert.equal(res.status, 200, path);
    const last = upstream.calls.at(-1);
    assert.equal(last.url, `https://api.sunnah.com/v1/${expected}`);
    assert.equal(last.headers["X-API-Key"], SUNNAH_KEY);
    assert.equal(last.method, "GET");
  }
});

test("anything outside the allow list is 404 and never reaches sunnah.com", async () => {
  const bad = [
    "/sunnah/v1/collections",
    "/sunnah/v1/collections/abudawud",
    "/sunnah/v1/collections/bukhari/books/1",
    "/sunnah/v1/collections/bukhari/books/1/chapters/1.00",
    "/sunnah/v1/hadiths",
    "/sunnah/v1/hadiths/random",
    "/sunnah/v1/hadiths/urns?urns=1",
    "/sunnah/v1/hadiths/refs",
    "/sunnah/v1/hadiths/refs?refs=abudawud:1",
    "/sunnah/v1/hadiths/refs?refs=" + Array.from({ length: 11 }, (_, i) => `bukhari:${i + 1}`).join(","),
    "/sunnah/v1/collections/bukhari/books?limit=101",
    "/sunnah/v1/collections/bukhari/books?limit=0",
    "/sunnah/v1/collections/bukhari/books?page=1001",
    "/sunnah/v1/collections/bukhari/books?other=1",
    "/sunnah/v1/collections/bukhari/books?limit=1&limit=2",
    "/sunnah/v1/collections/bukhari/hadiths/1?limit=1",
    "/sunnah/v1/collections/bukhari/hadiths/..%2F..%2Fx",
    "/sunnah/v1/collections/bukhari/hadiths/%2520a",
    "/sunnah/v1/collections/bukhari/hadiths/8%20",
    "/sunnah/v1/collections/bukhari/hadiths/%20%208",
    "/sunnah/v1/collections/bukhari/hadiths/8%2Ba",
    "/sunnah/v1/collections/bukhari/hadiths/8%2F1",
    "/sunnah/v1/collections/bukhari/hadiths/%E0%A4",
    "/sunnah/v1/collections/bukhari//hadiths/1",
    "/sunnah/v1/collections/bukhari/hadiths/1/",
    "/sunnah/v1/collections/BUKHARI",
    "/sunnah/v2/collections/bukhari",
    "/sunnah/v1/collections/bukhari/hadiths/1234567890123456789012345",
  ];
  for (const path of bad) {
    const res = await worker.fetch(req(path), env());
    assert.equal(res.status, 404, path);
  }
  assert.equal(upstream.calls.length, 0);
});

test("the app key is still required and only GET and HEAD pass", async () => {
  let res = await worker.fetch(req("/sunnah/v1/collections/bukhari", { appKey: "" }), env());
  assert.equal(res.status, 401);
  res = await worker.fetch(req("/sunnah/v1/collections/bukhari", { method: "POST" }), env());
  assert.equal(res.status, 405);
  assert.equal(upstream.calls.length, 0);
});

test("missing key or budget binding answers 503 and calls nobody", async () => {
  let res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), env({ SUNNAH_API_KEY: "" }));
  assert.equal(res.status, 503);
  res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), env({ SUNNAH_BUDGET: undefined }));
  assert.equal(res.status, 503);
  assert.equal(upstream.calls.length, 0);
});

test("answers are cached for 7 days and a cache hit spends no budget", async () => {
  const e = env();
  let res = await worker.fetch(req("/sunnah/v1/collections/bukhari/books?page=1&limit=100"), e);
  assert.equal(res.status, 200);
  assert.match(res.headers.get("cache-control"), /max-age=604800/);
  res = await worker.fetch(req("/sunnah/v1/collections/bukhari/books?limit=100&page=1"), e);
  assert.equal(res.status, 200);
  assert.equal(upstream.calls.length, 1, "second call came from the cache (same canonical query)");
  assert.equal(e.SUNNAH_BUDGET.calls, 1);
});

test("no upstream header except content type reaches the app, and the key never appears", async () => {
  const res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), env());
  assert.equal(res.headers.get("set-cookie"), null);
  assert.equal(res.headers.get("x-amzn-requestid"), null);
  const text = await res.text();
  assert.ok(!text.includes(SUNNAH_KEY));
  for (const [, value] of res.headers) assert.ok(!value.includes(SUNNAH_KEY));
  for (const key of globalThis.caches.default.map.keys()) assert.ok(!key.includes(SUNNAH_KEY) && !key.includes(APP_KEY));
});

test("sunnah.com 404 becomes not_found and is cached for a day", async () => {
  upstream.status = () => 404;
  const e = env();
  let res = await worker.fetch(req("/sunnah/v1/collections/muslim/hadiths/99999"), e);
  assert.equal(res.status, 404);
  assert.deepEqual(await res.json(), { error: "not_found" });
  assert.match(res.headers.get("cache-control"), /max-age=86400/);
  res = await worker.fetch(req("/sunnah/v1/collections/muslim/hadiths/99999"), e);
  assert.equal(res.status, 404);
  assert.equal(upstream.calls.length, 1);
});

test("a refused key becomes 502 upstream_auth_failed and is not cached", async () => {
  upstream.status = () => 403;
  const e = env();
  let res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), e);
  assert.equal(res.status, 502);
  assert.equal((await res.json()).error, "upstream_auth_failed");
  res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), e);
  assert.equal(upstream.calls.length, 2);
});

test("above the daily soft limit the relay answers from cache only", async () => {
  const e = env();
  // Warm one entry, then use up the day.
  await worker.fetch(req("/sunnah/v1/collections/bukhari"), e);
  const storage = e.SUNNAH_BUDGET.budget.state.storage;
  const day = new Date().toISOString().slice(0, 10);
  await storage.put("day", { day, count: SUNNAH_DAILY_SOFT_LIMIT });

  let res = await worker.fetch(req("/sunnah/v1/collections/bukhari"), e);
  assert.equal(res.status, 200, "cached answer still served");
  res = await worker.fetch(req("/sunnah/v1/collections/muslim"), e);
  assert.equal(res.status, 503);
  assert.equal((await res.json()).error, "daily_limit");
  assert.ok(Number(res.headers.get("retry-after")) >= 60);
  assert.equal(upstream.calls.length, 1);
});

test("the budget resets on a new UTC day", async () => {
  let now = Date.UTC(2026, 11, 1, 23, 59, 0);
  const ns = makeBudgetNamespace(() => now);
  await ns.budget.state.storage.put("day", { day: "2026-12-01", count: SUNNAH_DAILY_SOFT_LIMIT });
  let r = await (await ns.get().fetch("https://budget/take", { method: "POST" })).json();
  assert.equal(r.ok, false);
  assert.equal(r.reason, "daily");
  assert.equal(r.retryAfter, 60);
  now = Date.UTC(2026, 11, 2, 0, 0, 5);
  r = await (await ns.get().fetch("https://budget/take", { method: "POST" })).json();
  assert.equal(r.ok, true);
  assert.equal(r.count, 1);
});

test("at most 2 calls a second go to sunnah.com", async () => {
  let now = 1_000_000;
  const ns = makeBudgetNamespace(() => now);
  const take = async () => (await ns.get().fetch("https://budget/take", { method: "POST" })).json();
  assert.equal((await take()).ok, true);
  assert.equal((await take()).ok, true);
  const third = await take();
  assert.equal(third.ok, false);
  assert.equal(third.reason, "second");
  now += 1001;
  assert.equal((await take()).ok, true);
});

test("a busy second makes the relay wait once, then answer 429", async () => {
  const e = env();
  const budget = e.SUNNAH_BUDGET.budget;
  budget.now = () => 5_000_000; // frozen clock: the second never ends
  await worker.fetch(req("/sunnah/v1/collections/bukhari"), e);
  await worker.fetch(req("/sunnah/v1/collections/muslim"), e);
  const res = await worker.fetch(req("/sunnah/v1/collections/hisn"), e);
  assert.equal(res.status, 429);
  assert.equal(res.headers.get("retry-after"), "1");
  assert.equal(upstream.calls.length, 2);
});

test("parse helpers", () => {
  assert.equal(parseSunnahRequest("not a url"), null);
  assert.deepEqual(parseSunnahRequest(`${ORIGIN}/sunnah/v1/collections/bukhari/books?page=02&limit=5`), {
    sub: "collections/bukhari/books",
    query: "?limit=5&page=2",
  });
  assert.equal(secondsToUtcMidnight(Date.UTC(2026, 0, 1, 12, 0, 0)), 12 * 3600);
});

test("the Quran Foundation routes are unchanged by the sunnah route", async () => {
  const res = await worker.fetch(req("/content/api/v4/hadiths/1"), env());
  assert.equal(res.status, 404);
});
