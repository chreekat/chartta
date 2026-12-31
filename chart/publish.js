// Uploads sheets' archives under their hashes, then the manifests that name
// them: `node publish.js <directory> [wrangler options]`, the directory as
// pipeline/ writes it, `<zoom>/<column>/<row>/`, each with a
// map.pmtiles and maybe a contours.pmtiles and an elevation.pmtiles.
// The options say which bucket: `--remote` for the one served, `--local` for
// the one `wrangler dev` serves.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream, existsSync, globSync, mkdtempSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { pipeline } from "node:stream/promises";

const [root, ...options] = process.argv.slice(2);
if (!root || !(options.includes("--remote") || options.includes("--local"))) {
  console.error("usage: node publish.js <directory> --remote|--local [wrangler options]");
  process.exit(2);
}

function put(name, file, type) {
  execFileSync(
    "wrangler",
    ["r2", "object", "put", `chart/${name}`, "--file", resolve(file), "--content-type", type, ...options],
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

const tmp = mkdtempSync(join(tmpdir(), "chart-"));
try {
  for (const map of globSync("*/*/*/map.pmtiles", { cwd: root }).sort()) {
    const sheet = dirname(map);
    const manifest = { map: await publishArchive(join(root, map)) };
    for (const kind of ["contours", "elevation"]) {
      const archive = join(root, sheet, `${kind}.pmtiles`);
      if (existsSync(archive)) manifest[kind] = await publishArchive(archive);
    }
    const file = join(tmp, "manifest.json");
    writeFileSync(file, JSON.stringify(manifest));
    put(`v1/sheets/${sheet}.json`, file, "application/json");
    console.log(JSON.stringify({ sheet, manifest }));
  }
} finally {
  rmSync(tmp, { recursive: true });
}
