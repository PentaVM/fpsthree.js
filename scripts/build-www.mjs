#!/usr/bin/env node
// Builds www/: the game exactly as the dev server serves it, as plain files,
// for Capacitor (the Android app) or any static host.
//   /                 template/typhoon-container-terminal/
//   /_shared/         template/_shared/
//   /vendor/three/    three's build/ (and addons/ = examples/jsm/)
//   /vendor/fonts/    Archivo and Inter variable fonts + fonts.css
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const root = fileURLToPath(new URL("..", import.meta.url));
const out = join(root, "www");
const nm = join(root, "node_modules");
await rm(out, { recursive: true, force: true });
await mkdir(join(out, "vendor", "three"), { recursive: true });
await mkdir(join(out, "vendor", "fonts", "files"), { recursive: true });
const skip = (src) => !/[\\/]_[^\\/]*\.(html|js)$/.test(src); // lookdev pages start with _
await cp(join(root, "template", "typhoon-container-terminal"), out, { recursive: true, filter: skip });
await cp(join(root, "template", "_shared"), join(out, "_shared"), { recursive: true });
await cp(join(nm, "three", "build"), join(out, "vendor", "three"), { recursive: true });
await cp(join(nm, "three", "examples", "jsm"), join(out, "vendor", "three", "addons"), { recursive: true });
let css = "/* Archivo Variable and Inter Variable (@fontsource-variable), SIL Open Font License 1.1 */\n";
for (const [pkg, file] of [["archivo", "wdth.css"], ["archivo", "wdth-italic.css"], ["inter", "wght.css"], ["inter", "wght-italic.css"]])
  css += (await readFile(join(nm, "@fontsource-variable", pkg, file), "utf8")).replaceAll("url(./files/", "url(/vendor/fonts/files/") + "\n";
await writeFile(join(out, "vendor", "fonts", "fonts.css"), css);
for (const pkg of ["archivo", "inter"]) await cp(join(nm, "@fontsource-variable", pkg, "files"), join(out, "vendor", "fonts", "files"), { recursive: true });
await cp(join(root, "CREDITS.md"), join(out, "CREDITS.md"));
console.log("www/ ready");
