// Serves the bucket's objects at their own names, from the edge's cache,
// to whoever shows a key.
import { WorkerEntrypoint } from "cloudflare:workers";

// What every request meets: the check of its key, never cached.
export default {
  async fetch(request, env, ctx) {
    const who = holder(request.headers.get("Authorization"), JSON.parse(env.KEYS));
    const { pathname, origin } = new URL(request.url);
    const response = await answer(request, who, origin + pathname, ctx);
    const cache = response.headers.get("CF-Cache-Status");
    console.log(JSON.stringify({ who, path: pathname, status: response.status, cache }));
    return response;
  },
};

// The bucket's objects, behind the edge's cache (wrangler.jsonc).
export class Objects extends WorkerEntrypoint {
  async fetch(request) {
    const { pathname } = new URL(request.url);
    const control = cacheControl(pathname);
    // Cloudflare's cache takes the Range off and cuts the whole object itself;
    // `wrangler dev` has no such cache, and leaves it to this.
    const range = request.headers.has("Range");
    const object = control && (await this.env.CHART.get(pathname.slice(1), range ? { range: request.headers } : {}));
    if (!object) return new Response(null, { status: 404, headers: { "Cache-Control": "no-store" } });
    return responseOf(object, control, range);
  }
}

// Whose key an Authorization header shows, of `keys` by name; null for none.
function holder(authorization, keys) {
  const found = Object.entries(keys).find(([, key]) => authorization === `Bearer ${key}`);
  return found ? found[0] : null;
}

// The Cache-Control of what is served at a path; null where nothing is.
function cacheControl(pathname) {
  if (/^\/v1\/o\/[0-9a-f]{64}$/.test(pathname)) return "public, max-age=31536000, immutable";
  if (/^\/v1\/sheets\/\d+\/\d+\/\d+\.json$/.test(pathname)) return "public, max-age=60";
  return null;
}

async function answer(request, who, url, ctx) {
  if (who === null) return new Response(null, { status: 401, headers: { "WWW-Authenticate": "Bearer" } });
  if (request.method !== "GET") return new Response(null, { status: 405, headers: { Allow: "GET" } });
  // Neither the key nor a query goes along: everyone shares one cached copy,
  // and a request that shows a key would pass the cache by.
  const range = request.headers.get("Range");
  return ctx.exports.Objects.fetch(new Request(url, { headers: range ? { Range: range } : {} }));
}

function responseOf(object, control, partial) {
  const headers = new Headers({ "Cache-Control": control, ETag: object.httpEtag, "Accept-Ranges": "bytes" });
  object.writeHttpMetadata(headers);
  if (!partial) {
    headers.set("Content-Length", object.size);
    return new Response(object.body, { headers });
  }
  const { offset, length } = object.range;
  headers.set("Content-Length", length);
  headers.set("Content-Range", `bytes ${offset}-${offset + length - 1}/${object.size}`);
  return new Response(object.body, { status: 206, headers });
}
