// Uploads sheets' archives under their hashes, then the manifests that name
// them: `node publish.js <directory> [wrangler options]`, the directory as
// pipeline/ writes it, `<zoom>/<column>/<row>/`, each with a
// map.pmtiles and maybe a contours.pmtiles and an elevation.pmtiles, and a
// credits.json that says whose the data of each is. None goes without.
// The options say which bucket: `--remote` for the one served, `--local` for
// the one `wrangler dev` serves.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream, existsSync, globSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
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

// The archives of a sheet, each with its credits.
function archivesOf(sheet) {
  const credits = JSON.parse(readFileSync(join(root, sheet, "credits.json")));
  return ["map", "contours", "elevation"]
    .map((kind) => ({ kind, file: join(root, sheet, `${kind}.pmtiles`), credits: credits[kind] }))
    .filter(({ file }) => existsSync(file))
    .map((archive) => {
      if (!archive.credits?.length) throw new Error(`${archive.file}: nobody is credited`);
      return archive;
    });
}

// Uploads an archive, and returns what the manifest says of it.
async function publishArchive({ file, credits }) {
  const hash = createHash("sha256");
  await pipeline(createReadStream(file), hash);
  const sha256 = hash.digest("hex");
  put(`v1/o/${sha256}`, file, "application/vnd.pmtiles");
  return { path: `/v1/o/${sha256}`, sha256, size: statSync(file).size, credits };
}

const sheets = globSync("*/*/*/map.pmtiles", { cwd: root })
  .sort()
  .map(dirname)
  .map((sheet) => ({ sheet, archives: archivesOf(sheet) }));
const tmp = mkdtempSync(join(tmpdir(), "chart-"));
try {
  for (const { sheet, archives } of sheets) {
    const manifest = {};
    for (const archive of archives) manifest[archive.kind] = await publishArchive(archive);
    const file = join(tmp, "manifest.json");
    writeFileSync(file, JSON.stringify(manifest));
    put(`v1/sheets/${sheet}.json`, file, "application/json");
    console.log(JSON.stringify({ sheet, manifest }));
  }
} finally {
  rmSync(tmp, { recursive: true });
}
