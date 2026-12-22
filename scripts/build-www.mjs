#!/usr/bin/env node
// Builds www/: the game as the dev server serves it, for Capacitor (the
// Android app) or any static host. The modules (the game, the shared stage
// and the parts of three.js it uses) are bundled and minified by esbuild into
// main.js and a few chunks loaded when needed (the headset's runtime):
// about 1.5 MB instead of three's whole 16 MB tree.
//   /                 template/typhoon-container-terminal/ (pages, styles, models)
//   /main.js          the bundle, and chunk-*.js
//   /vendor/fonts/    Archivo and Inter variable fonts + fonts.css
// (?nobundle: node scripts/build-www.mjs --nobundle copies the modules as
// they are, with three under /vendor/three/, as before)
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const root = fileURLToPath(new URL("..", import.meta.url));
const out = join(root, "www");
const nm = join(root, "node_modules");
const bundle = !process.argv.includes("--nobundle");
const game = join(root, "template", "typhoon-container-terminal");
await rm(out, { recursive: true, force: true });
await mkdir(join(out, "vendor", "fonts", "files"), { recursive: true });
const skip = (src) => !/[\\/]_[^\\/]*\.(html|js)$/.test(src) && !(bundle && /\.js$/.test(src)); // lookdev pages start with _
await cp(game, out, { recursive: true, filter: skip });
if (bundle) {
  const { build } = await import("esbuild");
  await build({
    entryPoints: [join(game, "main.js")],
    bundle: true,
    splitting: true,
    format: "esm",
    target: ["chrome100", "safari16"],
    minify: true,
    legalComments: "inline",
    outdir: out,
    chunkNames: "chunk-[hash]",
    logLevel: "warning",
  });
  // the page no longer needs the import map
  const page = join(out, "index.html");
  await writeFile(page, (await readFile(page, "utf8")).replace(/\s*<script type="importmap">.*?<\/script>/s, ""));
} else {
  await mkdir(join(out, "vendor", "three"), { recursive: true });
  await cp(join(root, "template", "_shared"), join(out, "_shared"), { recursive: true });
  await cp(join(nm, "three", "build"), join(out, "vendor", "three"), { recursive: true });
  await cp(join(nm, "three", "examples", "jsm"), join(out, "vendor", "three", "addons"), { recursive: true });
  await mkdir(join(out, "vendor", "rapier"), { recursive: true });
  await cp(join(nm, "@dimforge", "rapier3d-compat", "rapier.mjs"), join(out, "vendor", "rapier", "rapier.mjs"));
}
let css = "/* Archivo Variable and Inter Variable (@fontsource-variable), SIL Open Font License 1.1 */\n";
for (const [pkg, file] of [["archivo", "wdth.css"], ["archivo", "wdth-italic.css"], ["inter", "wght.css"], ["inter", "wght-italic.css"]])
  css += (await readFile(join(nm, "@fontsource-variable", pkg, file), "utf8")).replaceAll("url(./files/", "url(/vendor/fonts/files/") + "\n";
await writeFile(join(out, "vendor", "fonts", "fonts.css"), css);
// only the font files the styles name (not every axis and subset the packages ship)
for (const [, file] of css.matchAll(/url\(\/vendor\/fonts\/files\/([^)]+)\)/g)) {
  const pkg = file.startsWith("archivo") ? "archivo" : "inter";
  await cp(join(nm, "@fontsource-variable", pkg, "files", file), join(out, "vendor", "fonts", "files", file));
}
await cp(join(root, "CREDITS.md"), join(out, "CREDITS.md"));
console.log("www/ ready");
