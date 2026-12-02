// App content route for the Five Skies relay: GET /app-content/v1/stories.json
// Text written for the app (stories, history, lessons, how-tos). It is not in the public
// repository: see stories.content.js. The route answers only when the relay has an APP_KEY
// and the request carried it (index.js checks the key before calling this).
//
// Answers:
//   200 with the JSON, an ETag, a short private cache header and X-Stories-Reviewed: true|false
//   304 when If-None-Match names the current ETag
//   404 {"error":"no_content"} when no content is deployed
// HEAD gives the same headers with no body, so the app can learn "reviewed" without the text.

import DEPLOYED_STORIES from "./stories.content.js";

export const APP_CONTENT_PREFIX = "/app-content/";
export const STORIES_PATH = "/app-content/v1/stories.json";
export const STORIES_CACHE_SECONDS = 300;
export const REVIEWED_HEADER = "X-Stories-Reviewed";

let override; // tests only
const prepared = new Map(); // text -> { etag, reviewed }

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

/** Strong ETag for a text: the first 32 hex characters of its SHA-256, in quotes. */
export async function etagFor(text) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  const hex = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
  return `"${hex.slice(0, 32)}"`;
}

/** True when an If-None-Match header names this ETag (or is "*"). Weak tags match too. */
export function etagMatches(header, etag) {
  if (typeof header !== "string" || !header.trim()) return false;
  return header.split(",").some((part) => {
    const tag = part.trim().replace(/^W\//, "");
    return tag === "*" || tag === etag;
  });
}

/** The stories text to serve, or null. Only a non-empty string that parses to a version 1 object counts. */
async function prepare(text) {
  if (typeof text !== "string" || !text.trim()) return null;
  if (prepared.has(text)) return prepared.get(text);
  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch {
    parsed = null;
  }
  const usable = parsed && typeof parsed === "object" && parsed.version === 1 && Array.isArray(parsed.collections);
  const entry = usable ? { etag: await etagFor(text), reviewed: parsed.reviewed === true } : null;
  prepared.clear();
  prepared.set(text, entry);
  return entry;
}

/** Handles one /app-content/ request after the app key check. `content` is for tests. */
export async function handleAppContent(request, env, url, content) {
  if (url.pathname !== STORIES_PATH || url.search) {
    return json(404, { error: "not_found" });
  }
  // Unlike the other routes, this one never answers without a key set on the relay.
  if (!env || !env.APP_KEY) {
    return json(503, { error: "app_content_not_configured" });
  }
  const text = content !== undefined ? content : override !== undefined ? override : DEPLOYED_STORIES;
  const entry = await prepare(text);
  if (!entry) {
    return json(404, { error: "no_content", detail: "No stories are deployed on this relay yet." });
  }
  const headers = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": `private, max-age=${STORIES_CACHE_SECONDS}`,
    ETag: entry.etag,
    [REVIEWED_HEADER]: entry.reviewed ? "true" : "false",
    "X-Content-Type-Options": "nosniff",
  };
  if (etagMatches(request.headers.get("if-none-match"), entry.etag)) {
    return new Response(null, { status: 304, headers });
  }
  return new Response(request.method === "HEAD" ? null : text, { status: 200, headers });
}

// Test hooks only. Not reachable over HTTP.
export const __appContentTest = {
  set(text) {
    override = text;
  },
  reset() {
    override = undefined;
    prepared.clear();
  },
};
