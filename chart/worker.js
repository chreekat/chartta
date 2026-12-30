// Serves the bucket's objects at their own names, from the edge's cache,
// to whoever shows a key.

export default {
  async fetch(request, env, ctx) {
    const who = holder(request.headers.get("Authorization"), JSON.parse(env.KEYS));
    const { pathname, origin } = new URL(request.url);
    const { response, cache } = await answer(request, who, pathname, origin, env, ctx);
    console.log(JSON.stringify({ who, path: pathname, status: response.status, cache }));
    return response;
  },
};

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

async function answer(request, who, pathname, origin, env, ctx) {
  const plain = (status, headers) => ({ response: new Response(null, { status, headers }), cache: null });
  if (who === null) return plain(401, { "WWW-Authenticate": "Bearer" });
  if (request.method !== "GET") return plain(405, { Allow: "GET" });
  const control = cacheControl(pathname);
  if (control === null) return plain(404);

  // Neither the key nor a query is part of the cache's key: everyone shares
  // one copy.
  const url = origin + pathname;
  const range = request.headers.get("Range");
  const cached = await caches.default.match(new Request(url, { headers: range ? { Range: range } : {} }));
  if (cached) return { response: cached, cache: "hit" };

  const name = pathname.slice(1);
  const object = await env.CHART.get(name, range ? { range: request.headers } : {});
  if (object === null) return plain(404);
  ctx.waitUntil(fill(url, name, control, env));
  return { response: responseOf(object, control, range !== null), cache: "miss" };
}

// Caches the whole object. It reads the bucket again, as a copy split off
// the client's response would be held in memory at the client's pace.
async function fill(url, name, control, env) {
  const object = await env.CHART.get(name);
  if (object !== null) await caches.default.put(url, responseOf(object, control, false));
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
