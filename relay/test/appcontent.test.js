// Run with: npm test
// Stories route: key check, 404 with no content, ETag, 304, HEAD, reviewed header. No network.
// Placeholder strings only; no story text.

import { test, beforeEach, afterEach } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";
import deployedStories from "../src/stories.content.js";
import { handleAppContent, etagFor, etagMatches, __appContentTest, STORIES_PATH } from "../src/appcontent.js";

const APP_KEY = "stub-app-key-123";
const ORIGIN = "https://relay.example";

function sample(reviewed = false) {
  return JSON.stringify({
    version: 1,
    updated: "2026-12-02",
    reviewed,
    collections: [
      {
        id: "prophets",
        title: "Collection one",
        intro: "Intro one",
        items: [
          {
            id: "item-one",
            title: "Item one",
            subtitle: "Subtitle one",
            minutes: 1,
            sections: [
              {
                heading: "Heading one",
                paragraphs: [{ text: "Paragraph one", refs: [{ type: "quran", sura: 2, first: 30, last: 39 }] }],
              },
            ],
          },
        ],
      },
    ],
  });
}

function req(path = STORIES_PATH, { method = "GET", appKey = APP_KEY, headers = {} } = {}) {
  const all = { ...headers };
  if (appKey) all["x-app-key"] = appKey;
  return new Request(`${ORIGIN}${path}`, { method, headers: all });
}

const realFetch = globalThis.fetch;

beforeEach(() => {
  __appContentTest.reset();
  globalThis.fetch = async (input) => {
    throw new Error(`unexpected fetch to ${typeof input === "string" ? input : input.url}`);
  };
});

afterEach(() => {
  __appContentTest.reset();
  globalThis.fetch = realFetch;
});

test("the repository copy holds no stories", () => {
  assert.equal(deployedStories, null);
});

test("with nothing deployed the route answers 404 no_content as JSON", async () => {
  const res = await worker.fetch(req(), { APP_KEY });
  assert.equal(res.status, 404);
  assert.match(res.headers.get("content-type"), /^application\/json/);
  assert.equal(res.headers.get("cache-control"), "no-store");
  const body = await res.json();
  assert.equal(body.error, "no_content");
  assert.equal(typeof body.detail, "string");
});

test("the app key is needed, as on the other routes", async () => {
  __appContentTest.set(sample());
  const none = await worker.fetch(req(STORIES_PATH, { appKey: null }), { APP_KEY });
  assert.equal(none.status, 401);
  const wrong = await worker.fetch(req(STORIES_PATH, { appKey: "wrong" }), { APP_KEY });
  assert.equal(wrong.status, 401);
  assert.equal((await wrong.text()).includes("Paragraph one"), false);
});

test("a relay with no APP_KEY never serves stories", async () => {
  __appContentTest.set(sample());
  const res = await worker.fetch(req(STORIES_PATH, { appKey: null }), {});
  assert.equal(res.status, 503);
  assert.deepEqual(await res.json(), { error: "app_content_not_configured" });
});

test("deployed stories come back unchanged with an ETag and a short private cache header", async () => {
  const text = sample();
  __appContentTest.set(text);
  const res = await worker.fetch(req(), { APP_KEY });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), text);
  assert.equal(res.headers.get("etag"), await etagFor(text));
  assert.match(res.headers.get("etag"), /^"[0-9a-f]{32}"$/);
  assert.equal(res.headers.get("cache-control"), "private, max-age=300");
  assert.match(res.headers.get("content-type"), /^application\/json/);
  assert.equal(res.headers.get("x-stories-reviewed"), "false");
  assert.equal(res.headers.get("x-content-type-options"), "nosniff");
});

test("If-None-Match with the current ETag gives 304 and no body", async () => {
  const text = sample();
  __appContentTest.set(text);
  const etag = await etagFor(text);
  const same = await worker.fetch(req(STORIES_PATH, { headers: { "If-None-Match": etag } }), { APP_KEY });
  assert.equal(same.status, 304);
  assert.equal(await same.text(), "");
  assert.equal(same.headers.get("etag"), etag);
  const weak = await worker.fetch(req(STORIES_PATH, { headers: { "If-None-Match": `W/${etag}` } }), { APP_KEY });
  assert.equal(weak.status, 304);
  const other = await worker.fetch(req(STORIES_PATH, { headers: { "If-None-Match": '"0000"' } }), { APP_KEY });
  assert.equal(other.status, 200);
});

test("the ETag changes when the content changes", async () => {
  assert.notEqual(await etagFor(sample(false)), await etagFor(sample(true)));
});

test("HEAD gives the headers, the reviewed flag and no text", async () => {
  __appContentTest.set(sample(true));
  const res = await worker.fetch(req(STORIES_PATH, { method: "HEAD" }), { APP_KEY });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), "");
  assert.equal(res.headers.get("x-stories-reviewed"), "true");
  assert.ok(res.headers.get("etag"));
});

test("other methods, other paths and query strings are refused", async () => {
  __appContentTest.set(sample());
  const post = await worker.fetch(req(STORIES_PATH, { method: "POST" }), { APP_KEY });
  assert.equal(post.status, 405);
  for (const path of [
    "/app-content/",
    "/app-content/v1/",
    "/app-content/v1/stories",
    "/app-content/v1/stories.json/",
    "/app-content/v2/stories.json",
    "/app-content/v1/other.json",
    "/app-content/v1/stories.json?x=1",
  ]) {
    const res = await worker.fetch(req(path), { APP_KEY });
    assert.equal(res.status, 404, path);
    assert.deepEqual(await res.json(), { error: "not_found" }, path);
  }
});

test("content that is not version 1 JSON is treated as not deployed", async () => {
  const url = new URL(`${ORIGIN}${STORIES_PATH}`);
  for (const bad of [null, "", "   ", "not json", "[]", '{"version":2,"collections":[]}', '{"version":1}', 42]) {
    const res = await handleAppContent(req(), { APP_KEY }, url, bad);
    assert.equal(res.status, 404, String(bad));
    assert.equal((await res.json()).error, "no_content");
  }
});

test("etagMatches reads lists and the star", () => {
  assert.equal(etagMatches('"a", "b"', '"b"'), true);
  assert.equal(etagMatches("*", '"b"'), true);
  assert.equal(etagMatches('"a"', '"b"'), false);
  assert.equal(etagMatches("", '"b"'), false);
  assert.equal(etagMatches(null, '"b"'), false);
});
