// Uploads a region's archives under their hashes, then the manifest that
// names them: `node publish.js <region> <map> <elevation> [wrangler options]`.
// The options say which bucket: `--remote` for the one served, `--local` for
// the one `wrangler dev` serves.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream, mkdtempSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pipeline } from "node:stream/promises";

const [region, map, elevation, ...options] = process.argv.slice(2);
if (!elevation || !(options.includes("--remote") || options.includes("--local"))) {
  console.error("usage: node publish.js <region> <map> <elevation> --remote|--local [wrangler options]");
  process.exit(2);
}

function put(name, file, type) {
  execFileSync(
    "wrangler",
    ["r2", "object", "put", `chart/${name}`, "--file", file, "--content-type", type, ...options],
    { stdio: ["ignore", "ignore", "inherit"], cwd: import.meta.dirname },
  );
}

// Uploads an archive, and returns what the manifest says of it.
async function publishArchive(file) {
  const hash = createHash("sha256");
  await pipeline(createReadStream(file), hash);
  const sha256 = hash.digest("hex");
  put(`v1/o/${sha256}`, file, "application/vnd.pmtiles");
  return { path: `/v1/o/${sha256}`, sha256, size: statSync(file).size };
}

const manifest = { map: await publishArchive(map), elevation: await publishArchive(elevation) };
const dir = mkdtempSync(join(tmpdir(), "chart-"));
try {
  const file = join(dir, "manifest.json");
  writeFileSync(file, JSON.stringify(manifest));
  put(`v1/${region}/manifest.json`, file, "application/json");
} finally {
  rmSync(dir, { recursive: true });
}
console.log(JSON.stringify({ region, manifest }));
