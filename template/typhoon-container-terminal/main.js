/*! Typhoon Container Port: Photoreal Chest Cam 1.1.0 | SkillBay Agent Skill | https://skillbay.dev/skills/typhoon-container-terminal | MIT License */
// Typhoon night at a container terminal, seen through a chest-mounted action
// cam. Wires the yard, the lights, the rain, the camera body and the walker
// together and runs them on the shared SkillBay stage clock. The headset
// (SkillBay's VR, with an Xbox pad) is at the end of this file.
import * as THREE from "three";
import { createStage, captureMode, reducedMotion, seeded, hashSeed, fontsReady } from "../_shared/stage.js";
import { addVrEntry } from "../_shared/xr.js";
import { BRIEF } from "./config.js";
import { makeAtlas } from "./boxes.js";
import { buildYard } from "./yard.js";
import { createMirror, buildGround, makeLabels } from "./ground.js";
import { buildMasts, buildCrane, buildQuay, buildSea, MASTS, QUAY_Z } from "./structures.js";
import { lightList, buildLights, lightUniforms, buildGlare } from "./lights.js";
import { createLamps } from "./lamps.js";
import { buildDoors } from "./doors.js";
import { progress, CAMOS } from "./challenges.js";
import { bakeAirLight } from "./airlight.js";
import { buildSky, bakeEnvironment, createLightning } from "./sky.js";
import { buildRain, buildSplashes, buildStreams } from "./rain.js";
import { buildProps } from "./props.js";
import { createSound } from "./sound.js";
import { createPost } from "./post.js";
import { createPlayer, SHOTS, walkThroughs } from "./player.js";
import { createActorMaterials } from "./actors.js";
import { loadRifleModel, setCamo } from "./rifle.js";
import { loadSoldierModel, createPlayerBody, shareSkeletons } from "./soldiermodel.js";
import { loadCharacterModel, createCharacter, characterModel } from "./character.js";
import { loadLocomotion } from "./locomotion.js";
import { loadGrenadeModels } from "./grenades.js";
import { createViewmodel, VM_LAYER, FOV_HIP, SCOPE_MAG } from "./viewmodel.js";
import { loadWeapons, WEAPON } from "./weapons.js";
import { createEffects } from "./effects.js";
import { createPhysProps } from "./physprops.js";
import { loadPhysics, createPhysics } from "./physics.js";
import { createGame } from "./game.js";
import { createHud } from "./hud.js";
import { createMinimap } from "./minimap.js";
import { createAimAssist } from "./aimassist.js";
import { createHaptics } from "./haptics.js";
import { createBench } from "./bench.js";
import { createSettingsMenu } from "./menu.js";
import { settings } from "./settings.js";
import { createGunSound } from "./gunsound.js";
import { detectQuality, drawsInSoftware, drawsOnCpu, renderScale, pixelBudget, linksFasterTwice } from "./quality.js";
import { buildHeightmap, bakeShadowMaps, SM } from "./hmshadow.js";
import { shadowCeiling, FT40, lensFill, LENS_K } from "./engine.js";

const params = new URLSearchParams(location.search);
const DEBUG = params.get("dbg"); // lookdev only: "raw" skips the camera body
const shotParam = params.has("shot") ? Math.max(1, Math.min(SHOTS.length, Number(params.get("shot")) || 1)) - 1 : null;
const canvas = document.getElementById("scene");
const ui = document.getElementById("ui");
const loader = document.getElementById("loader");

function fail() {
  loader.hidden = true;
  document.getElementById("fallback").hidden = false;
}

let renderer;
try {
  renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: false, // the scene target multisamples instead
    alpha: false,
    stencil: false,
    // the scene, the hands and the air are drawn into targets of their own;
    // the canvas only gets the finished picture laid over it, which needs no
    // depth (a full-size depth buffer less, and less memory traffic on a
    // phone's graphics). The raw lookdev view draws the scene on it.
    depth: DEBUG === "raw",
    powerPreference: "high-performance",
    preserveDrawingBuffer: captureMode,
  });
} catch {
  fail();
  throw new Error("WebGL unavailable");
}
const gl = renderer.getContext();
// lookdev only: ?cold=<anything> makes every shader's text new to the
// browser, so nothing comes out of its shader cache: how a first visit runs
if (params.has("cold")) {
  const source = gl.shaderSource.bind(gl);
  gl.shaderSource = (shader, text) => source(shader, `${text}\n// ${params.get("cold").replace(/[^\w.-]/g, "")}`);
}
const software = drawsInSoftware(gl);
const onCpu = drawsOnCpu(gl); // true in a capture as well, which is otherwise drawn as on a graphics card
const quality = detectQuality(gl);
renderer.setPixelRatio(1);
renderer.toneMapping = THREE.NoToneMapping;
// three.js's custom tone mapping, made the camera body's (post.js, the final
// pass), for the headset only (at the end of this file): the metered gain and
// the lift ahead of the curve come in as toneMappingExposure; then Hable's
// filmic curve to the body's white, the drift of the shadows, the saturation
// and the black level, and the page's dither against banding in the dark.
// FvAddTone is the same curve for light added over what is already there
// (glsl.js VR_ADD): its gain without the black level or the drift, which came
// off what lies under it. (Set before anything is compiled: only a program
// compiled with tone mapping reads either, and on this page those are a
// headset's.)
const BODY = { white: 5.5, lift: 1.6, shadows: [0.9, 1.03, 1.05], saturation: 1.1, black: 0.011 };
{
  const f = (v) => Number(v).toFixed(4);
  const HOOK = "vec3 CustomToneMapping( vec3 color ) { return color; }";
  const HABLE = /* glsl */ `
vec3 FvHable( vec3 color ) {
  vec3 x = max(color * toneMappingExposure, 0.0);
  const float A = 0.15, B = 0.5, C = 0.1, D = 0.2, E = 0.02, F = 0.3, W = ${f(BODY.white)};
  vec3 y = (x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F) - E / F;
  float wy = (W * (A * W + C * B) + D * E) / (W * (A * W + B) + D * F) - E / F;
  return y / wy;
}
vec3 FvAddTone( vec3 color ) {
  vec3 tm = FvHable(color);
  float l = dot(tm, vec3(0.2126, 0.7152, 0.0722));
  return max(mix(vec3(l), tm, ${f(BODY.saturation)}), 0.0) / (1.0 - ${f(BODY.black)});
}
vec3 CustomToneMapping( vec3 color ) {
  vec3 tm = FvHable(color);
  float l = dot(tm, vec3(0.2126, 0.7152, 0.0722));
  tm = mix(tm, tm * vec3(${BODY.shadows.map(f).join(", ")}), 1.0 - smoothstep(0.0, 0.35, l));
  tm = mix(vec3(l), tm, ${f(BODY.saturation)});
  tm = max(tm - ${f(BODY.black)}, 0.0) / (1.0 - ${f(BODY.black)});
  return clamp(tm + (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0, 0.0, 1.0);
}`;
  const PARS = THREE.ShaderChunk.tonemapping_pars_fragment;
  if (PARS.includes(HOOK)) THREE.ShaderChunk.tonemapping_pars_fragment = PARS.replace(HOOK, HABLE);
  else if (!PARS.includes("vec3 FvAddTone(")) console.warn("three.js changed its custom tone mapping: the headset's colours are off (main.js)");
}
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.shadowMap.autoUpdate = false;

const rand = seeded(hashSeed(BRIEF.port + BRIEF.storm));
// in a headset (the end of this file), the light in the air in front of an
// eye; on the page nothing is in front: everything shows through
const NO_AIR = new THREE.DataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1);
NO_AIR.needsUpdate = true;
const storm = Math.max(0, Math.min(1, BRIEF.storm_strength));
const windDir = new THREE.Vector2(0.34, 0.94).normalize(); // off the sea, inland
const windSpeed = 12 + storm * 18; // m/s at chest height in the gusts
// the storm's swell over a visit, about 0.6 (a lull) to 1.25 (a squall): two
// slow waves out of step, so it never repeats on a beat you can hear
const stormSwell = (t) => Math.max(0.55, Math.min(1.25, 0.86 + 0.26 * Math.sin(t * 0.041 + 0.6) + 0.13 * Math.sin(t * 0.113 + 2.1)));
let squall = false;
const windBase = new THREE.Vector3(windDir.x, 0, windDir.y).multiplyScalar(windSpeed * 0.75);
const uniforms = {
  uTime: { value: 0 },
  uWet: { value: 0.75 + storm * 0.25 },
  uRain: { value: 0.4 + storm * 0.6 },
  uWind: { value: windDir.clone().multiplyScalar(0.6 + storm) },
  uWindV: { value: windBase.clone() },
  uFlash: { value: 0 },
  uFlashDir: { value: new THREE.Vector3(0, 0.5, -1).normalize() },
  uRes: { value: new THREE.Vector2(1, 1) },
  uMirrorRes: { value: new THREE.Vector2(1, 1) },
  // the stacks' height map and the baked shadow maps of every flood
  tHM: { value: null },
  tCeil0: { value: null },
  tCeil1: { value: null },
  tCeil2: { value: null },
  tGnd0: { value: null },
  tGnd1: { value: null },
  tGnd2: { value: null },
  // the mast cookie and, per three.js light slot, the flood it carries
  tMastCookie: { value: null },
  uMastTan: { value: 1 },
  uTtChan: { value: new Int32Array(SM.lights) },
  // the camera's side (post.js fills these in): the picture's size, the
  // lens, where this frame's scene was shifted to, and the scene's depth and
  // fog for the rain, which is drawn on the picture itself
  uOut: { value: new THREE.Vector2(1, 1) },
  uLensK: { value: 0 },
  uLensA: { value: 16 / 9 },
  uJit: { value: new THREE.Vector2() },
  uFogJit: { value: new THREE.Vector2() },
  tSceneDepth: { value: null },
  tFog: { value: null },
  // where the camera was a frame ago (its view and projection in one)
  uPrevVP: { value: new THREE.Matrix4() },
  // lit glass (structures.js): the size in pixels of what is being drawn; the
  // least width a part is stretched to there and how much of its light is
  // drawn (both for the ground's mirror); whether small parts are left to
  // their patches on the picture, and the sizes (the part's short side, in
  // scene pixels) between which a patch gives way to the part's own pixels
  uTarget: { value: new THREE.Vector2(1, 1) },
  uLitMin: { value: 0 },
  uLitGain: { value: 1 },
  uLitPatches: { value: 0 },
  uLitSplit: { value: new THREE.Vector2(4, 9) },
  // the glow's first level: its size, and for the soft spots their strength,
  // their least radius there and how fast the rain dims them with distance
  uGlowRes: { value: new THREE.Vector2(8, 8) },
  uGlow: { value: new THREE.Vector3(params.has("glow") ? Number(params.get("glow")) : 1, Number(params.get("glowmin")) || 1.75, 0.0052) },
  // a small lamp's patch on the picture: how far the lens spreads a point of
  // light (picture pixels, set with the picture's size by post.js), its
  // strength, the light too faint to be worth a pixel, and whether a lamp
  // plainly behind something large is dropped at once (lookdev: ?lithide=0)
  uCore: { value: new THREE.Vector4(0.5, params.has("corek") ? Number(params.get("corek")) : 1, 0.004, params.get("lithide") === "0" ? 0 : 1) },
  // how much of each lit part shows: a table, sixteen pixels a part, and
  // which of the sixteen this draw fills (post.js keeps both)
  tLitShows: { value: null },
  uLitShowsRes: { value: new THREE.Vector2(64, 16) },
  uLitSlot: { value: new THREE.Vector2(0, 1) },
  uLitMove: { value: 0 },
  // how much of a scene pixel one sample of a pattern stands for (1 is all
  // of it), and the same as mip levels: under the build-up, patterns are
  // worked out finer than a scene pixel and the frames average them
  uFoot: { value: 1 },
  uBias: { value: 0 },
  // a headset's (the end of this file, glsl.js "in a headset"; on the page
  // these stay as set here and no program the page draws its picture with
  // reads them): the light in the air in front of the eye being drawn,
  // whether a drop keeps its own depth, how much of the dome's blur drops
  // passing close get, and whether the surfaces shade as cheaply as they can
  tFvAir: { value: NO_AIR },
  uFvEye: { value: 0 },
  uFvNear: { value: 1 },
  uFvLite: { value: 0 },
};
// how much of a lamp's own glass the wet ground mirrors (1 is all of its
// light; a little under it keeps the streak's core from clipping white)
const LIT_MIRROR = params.has("litmirror") ? Number(params.get("litmirror")) : 0.8;
// the least width lit glass is drawn at in the mirror, which is drawn once
// and never built up
const LIT_MIN_MIRROR = 2;
// (lookdev: ?foot= holds the pattern footprint; 1 is a whole scene pixel)
const heldFoot = params.has("foot") ? Math.max(0.2, Math.min(1, Number(params.get("foot")) || 1)) : null;

const scene = new THREE.Scene();
const drops = new THREE.Scene(); // rain, splashes and roof streams: drawn after the lens, on the picture
// for every small lit part: a soft spot, drawn into the glow; a patch of light, drawn on the picture; and a point that watches how much of it shows
const glow = (scene.userData.glow = { spots: new THREE.Scene(), cores: new THREE.Scene(), watch: new THREE.Scene(), parts: 0 });
const camera = new THREE.PerspectiveCamera(104, 16 / 9, 0.06, 1500); // wide action-cam lens, before distortion

// The renderer and the checks drive the page from outside: a tool opens it,
// waits for it to load, then looks for window.__SKILLBAY__, often with a time
// limit of a few seconds. They run where the browser draws on the CPU, and
// there that look cannot get in once the yard's bakes and the first frame are
// under way: it waits behind every pixel of them, a quarter of a minute or
// more. So on such a browser the page finishes loading and leaves half a
// second for the first look before any of that work starts. (A page drawn on
// a graphics card starts at once.)
const firstLook = () =>
  new Promise((resolve) => {
    const go = () => setTimeout(resolve, 500);
    if (document.readyState === "complete") go();
    else addEventListener("load", go, { once: true });
    setTimeout(resolve, 5000);
  });

async function build() {
  setStep("Painting the boxes");
  if (onCpu) await firstLook();
  await fontsReady();
  const { tex: atlas, codes } = await makeAtlas(BRIEF.lines, rand);
  setStep("Raising the masts");
  const env = bakeEnvironment(renderer, uniforms);
  scene.background = null;
  const crane = buildCrane({ scene, env, uniforms });
  buildMasts({ scene, env, uniforms });
  buildQuay({ scene, env, uniforms });
  buildSea({ scene, env, uniforms });
  buildSky({ scene, uniforms });
  // lookdev only: ?lod=0 draws every outer box flat-walled, ?lod=999 none
  const yard = buildYard({ scene, atlas, codes, env, uniforms, lines: BRIEF.lines, rand, lodNear: params.has("lod") ? Number(params.get("lod")) : undefined });
  uniforms.tHM.value = buildHeightmap(yard.stacks);
  const props = buildProps({ scene, env, uniforms, rand });
  const mirror = createMirror(renderer, quality === "low" ? 0.3 : 0.4);
  const ground = buildGround({ scene, env, mirror, uniforms, labels: makeLabels(), renderer, quality });
  const list = lightList(crane.girderY);
  setStep("Casting the shadows");
  const shadowMaps = bakeShadowMaps({ renderer, stacks: yard.stacks, list, tHM: uniforms.tHM.value });
  shadowMaps.ceil.forEach((t, i) => (uniforms["tCeil" + i].value = t));
  shadowMaps.ground.forEach((t, i) => (uniforms["tGnd" + i].value = t));
  const lights = buildLights({ scene, list, quality, channels: uniforms.uTtChan.value });
  const lightU = lightUniforms(list);
  uniforms.tMastCookie.value = lightU.tMastCookie.value;
  uniforms.uMastTan.value = lightU.uMastTan.value;
  const air = bakeAirLight({ renderer, lightU, uniforms, quality });
  buildGlare({ scene, lightU, count: lightU.uLCount.value, tFvAir: uniforms.tFvAir });
  setStep("Turning on the rain");
  const rain = buildRain({ scene: drops, uniforms, lightU, rand, quality });
  if (params.has("rg")) rain.setGain(Number(params.get("rg")));
  const splash = buildSplashes({ scene: drops, uniforms, lightU, rand, quality });
  if (params.has("sg")) splash.mesh.material.uniforms.uGain.value = Number(params.get("sg"));
  const streams = buildStreams({ scene: drops, uniforms, lightU, stacks: yard.stacks, rand });
  const post = createPost({ renderer, quality, uniforms, lightU, air, glow });
  // twenty-foot boxes with doors that open, in the empty slots by the lanes (doors.js)
  const doors = buildDoors({ scene, env, uniforms, stacks: yard.stacks });
  const colliders = [...yard.colliders, ...crane.colliders, ...props.colliders, ...MASTS.map((m) => ({ x0: m.x - 0.9, x1: m.x + 0.9, z0: m.z - 0.9, z1: m.z + 0.9, h: 30 })), ...doors.colliders];
  const player = createPlayer({ camera, canvas, colliders, storm, calm: reducedMotion && !captureMode });
  if (shotParam !== null) player.setShot(shotParam);
  // lookdev only: ?shot=1&cam=x,y,z,lx,ly,lz frames any spot
  if (shotParam !== null && params.has("cam")) {
    const c = params.get("cam").split(",").map(Number);
    if (c.length === 6 && c.every(Number.isFinite)) player.setShot({ pos: c.slice(0, 3), look: c.slice(3), roll: 0 });
  }
  const lightning = createLightning({ rand, every: BRIEF.lightning_every, duration: 600 });
  const sound = createSound({ storm, rand: seeded(hashSeed(BRIEF.storm + " sound")) });
  // the game: the rifle and arms the camera carries, the soldiers, the screen
  setStep("Loading the rifle, the arms and the soldiers");
  const [physicsOk] = await Promise.all([loadPhysics(), loadRifleModel(), loadSoldierModel(), loadCharacterModel(), loadLocomotion(), loadGrenadeModels(), loadWeapons()]);
  if (!physicsOk) throw new Error("the physics engine (WebAssembly) did not start");
  // the guns carried (Ajustes → Arsenal)
  const loadout = [WEAPON[settings.get("primary")] ? settings.get("primary") : "ar15", WEAPON[settings.get("secondary")] ? settings.get("secondary") : "g18"];
  setStep("Equipping");
  const mats = createActorMaterials({ renderer, env, uniforms });
  scene.add(camera); // the viewmodel is the camera's child
  const gun = createGunSound();
  const fx = createEffects({ scene, camera, mats, sound: gun, uniforms });
  const vm = createViewmodel({ camera, mats, fx, weapon: loadout[0] });
  // (both kits made now: the grips are solved once, not at the first swap)
  vm.prepare(loadout);
  // the player's own body, under the chest camera: the legs and the vest you see looking down
  const body = createPlayerBody(mats);
  scene.add(body.root);
  // the player's own character, for the third-person view (character.js)
  const hero = characterModel() ? createCharacter(mats) : null;
  if (hero) (scene.add(hero.root), (hero.root.visible = false));
  hero?.setWeapon(loadout[0]);
  const hud = createHud({
    root: ui,
    player,
    onAim: (on) => {
      player.aiming = on;
    },
    onReload: () => world?.game.reload(),
    onRestart: () => world?.game.restart(),
    onPause: () => togglePause(),
    onCrouch: () => player.toggleCrouch(),
    onRun: () => (player.runLatched = !player.runLatched),
    onSwap: (slot) => world?.game.switchWeapon(slot),
    onSight: () => {
      // (only the AR-15 has an optic to change; the others are aimed down their iron sights)
      if (!vm.hasOptic) return hud.toast((vm.def.scope ? "VISOR " + String(vm.def.scope.mag).replace(".", ",") + "×" : "MIRA DE HIERRO") + " · " + vm.def.name.toUpperCase(), 1.2);
      settings.set("sight", vm.sight ? 0 : 1);
      hud.toast(vm.sight ? "MIRA HOLOGRÁFICA · telescópica al costado" : "MIRA TELESCÓPICA 3,6×", 1.4);
    },
    // F or the PUERTA button: the doors of a container within reach (true when there were some)
    onUse: () => {
      const pl = world?.player;
      if (!pl || pl.dead) return false;
      const d = world.doors.nearest(pl.position.x, pl.position.z);
      if (!d) return false;
      world.doors.toggle(d, world.game.state.time);
      return true;
    },
    onInspect: () => {
      if (world?.game.state.dead || !vm.inspect()) return;
      world.gun.gear(0.6, 0.1);
      setTimeout(() => world.gun.gear(0.5, -0.1), 1500);
    },
    onView: () => {
      if (!hero) return;
      settings.set("view", settings.get("view") ? 0 : 1);
      hud.toast(settings.get("view") ? "TERCERA PERSONA" : "PRIMERA PERSONA", 1.2);
    },
    onShoulder: () => settings.set("shoulder", -settings.get("shoulder")),
    onLean: (side) => (player.lean = side),
    onFrag: () => world?.game.throwGrenade?.("frag"),
    onSmoke: () => world?.game.throwGrenade?.("smoke"),
    onCarry: () => {
      settings.set("carry", (vm.carry + 1) % 4);
      hud.toast("POSICIÓN DEL ARMA: " + ["ALTA", "ESTÁNDAR", "COMPACTA", "BAJA (LISTA)"][vm.carry], 1.4);
    },
  });
  // the physics world (physics.js): the yard's solids as tall as they stand, the 20 ft boxes' roofs
  const physics = createPhysics({ solids: player.solids, roofs: doors.roofs, quayZ: QUAY_Z });
  // loose things down the lane from where the player starts: they fall, roll and fly when shot or walked into
  const loose = createPhysProps({
    scene, mats, physics, solids: player.solids, sound: gun,
    spots: [
      { kind: "cone", x: 34.5, z: -6.2, ry: 0.3 }, { kind: "cone", x: 33.8, z: -2.9, ry: 1.2 }, { kind: "cone", x: 31, z: -6.6, ry: 2 },
      { kind: "cone", x: 27.5, z: -2.6, ry: 0.7 }, { kind: "cone", x: 24, z: -6.4, ry: 2.6, down: true }, { kind: "cone", x: 20.5, z: -3.0, ry: 0.1 },
      { kind: "drum", x: 29.4, z: -2.5 }, { kind: "drum", x: 28.7, z: -2.2, ry: 1 }, { kind: "drum", x: 22, z: -2.2, ry: 0.4, down: true },
      { kind: "crate", x: 26.0, z: -3.0, ry: 0.15 }, { kind: "crate", x: 16, z: -6.8, ry: -0.4 }, { kind: "crate", x: 15.4, z: -2.4, ry: 0.9 },
      { kind: "can", x: 33, z: -7.1, ry: 0.5 }, { kind: "can", x: 18.5, z: -2.0, ry: 2.2 }, { kind: "can", x: 28.0, z: -6.2, ry: 1.4, down: true },
    ],
  });
  const haptics = createHaptics();
  // the mast heads can be shot out (lamps.js)
  const lamps = createLamps({ scene, list, lightU, lights, air, fx, sound: gun, onOut: () => (renderer.shadowMap.needsUpdate = true) });
  doors.bind(player.solids, gun);
  const game = createGame({ scene, camera, player, hud, sound: gun, vm, mats, fx, physics, props: loose, haptics, hero, lamps, doors, loadout });
  hud.setWeapon(WEAPON[loadout[0]], WEAPON[loadout[1]]);
  player.onSlide = () => gun.gear(1, 0);
  // the radar in the corner: the yard's walls from the soldiers' own path grid
  const minimap = createMinimap(ui, { nav: game.nav });
  const assist = createAimAssist({ player, game });
  // every light lights what is held as well (the hands' pass draws VM_LAYER only)
  scene.traverse((o) => o.isLight && o.layers.enable(VM_LAYER));
  shareSkeletons(scene);
  singlePassFlat(scene);
  return { atlas, env, crane, props, yard, codes, mirror, ground, list, shadowMaps, lights, rain, splash, streams, post, player, lightning, sound, colliders, vm, game, hud, gun, mats, fx, body, loose, minimap, assist, haptics, hero, lamps, doors, physics };
}

// Build every shader program twice (see linksFasterTwice in quality.js):
// draw a frame so each is linked and used, let them all go, and draw again,
// when the browser hands back the copies it stored a moment ago. About a
// quarter of a second on the laptop it was measured on, once, behind the
// loader. For the first frame nothing is culled, so a program is never
// first built (the slow way, and with a hitch) halfway through the walk.
function relinkShaders() {
  const materials = new Set(world.post.materials);
  const culled = [];
  for (const s of [scene, drops, glow.spots, glow.cores, glow.watch]) {
    s.traverse((o) => {
      for (const m of [].concat(o.material ?? [])) materials.add(m);
      if (o.frustumCulled) {
        o.frustumCulled = false;
        culled.push(o);
      }
    });
  }
  render(stage.time, 0);
  for (const m of materials) m.dispose(); // frees the programs; textures stay
  render(stage.time, 0);
  for (const o of culled) o.frustumCulled = true;
}

// Everything the game only shows later (the soldiers waiting off the field,
// the grenades in the hand's pool, the other gun, the body for the view from
// behind, the effects' pools) drawn once behind the loader, nothing culled:
// each shader program is built, each texture and buffer sent to the graphics
// card now, not the first time it comes into view (a hitch of a fraction of
// a second on a phone: the first soldier round a corner, the first grenade).
// The picture is then started afresh, as if that frame had not been drawn.
function warmUp() {
  const shown = [], culled = [], counted = [];
  // (not the lights: a light switched on is another program for everything it
  // lights; nor the body seen from behind unless that is the view: its 4096 px
  // atlas would take room on the card for nothing)
  const skip = new Set([...(settings.get("view") === 1 ? [] : [world.hero?.root])]);
  for (const s of [scene, drops]) {
    s.traverse((o) => {
      if (o.isLight) return;
      for (let a = o; a; a = a.parent) if (skip.has(a)) return;
      if (!o.visible) (o.visible = true), shown.push(o);
      if (o.isInstancedMesh && o.count === 0) (o.count = 1), counted.push(o);
      if (o.frustumCulled) (o.frustumCulled = false), culled.push(o);
    });
  }
  // the things only the hands' pass draws are drawn by the scene's pass too, once
  const vmLayer = camera.layers.mask;
  camera.layers.enableAll();
  render(stage.time, 0, 1);
  camera.layers.mask = vmLayer;
  for (const o of shown) o.visible = false;
  for (const o of culled) o.frustumCulled = true;
  for (const o of counted) o.count = 0;
  // textures no material shows yet (a pool's, a later effect's)
  scene.traverse((o) => {
    for (let a = o; a; a = a.parent) if (skip.has(a)) return;
    for (const m of [].concat(o.material ?? []))
      for (const v of [...Object.values(m), ...Object.values(m.uniforms ?? {}).map((u) => u.value)]) if (v?.isTexture && v.image && !v.isRenderTargetTexture) renderer.initTexture(v);
  });
  frame = 0;
  renderer.shadowMap.needsUpdate = true;
}

// A see-through material shown from both sides is drawn twice by three.js,
// its back faces and then its front ones, its program looked up again for
// each (every draw, every pass). On a flat card only one side ever faces the
// camera, so a single pass draws the very same pixels: the flash's cards and
// the yard's flat see-through cards are drawn so. (Not a solid shape such as
// a box, where the back faces under the front ones are part of the look.)
function singlePassFlat(root) {
  const flat = new Map();
  const n = new THREE.Vector3(), n0 = new THREE.Vector3();
  const isFlat = (g) => {
    const a = g?.attributes?.normal;
    if (!a || !a.count) return false;
    n0.fromBufferAttribute(a, 0);
    for (let i = 1; i < a.count; i++) if (n.fromBufferAttribute(a, i).dot(n0) < 0.99999) return false;
    return true;
  };
  root.traverse((o) => {
    if (!o.isMesh || o.isInstancedMesh || o.isSkinnedMesh) return;
    for (const m of [].concat(o.material ?? [])) {
      if (!m.transparent || m.side !== THREE.DoubleSide || m.forceSinglePass) continue;
      flat.set(m, (flat.get(m) ?? true) && isFlat(o.geometry));
    }
  });
  // (a material on anything but flat cards stays as it is)
  root.traverse((o) => {
    if (o.isMesh && (o.isInstancedMesh || o.isSkinnedMesh)) for (const m of [].concat(o.material ?? [])) flat.set(m, false);
  });
  for (const [m, ok] of flat) if (ok) m.forceSinglePass = true;
}

// An instanced pool with nothing in it (no casings yet, no smoke, no sparks)
// is still set up for drawing, in every pass of every frame; it is left out
// of the frame's pictures while it is empty, and shown again before the next
// frame's game runs (which may fill it).
let pools = null;
const emptied = [];
function hideEmpty() {
  pools ??= (() => {
    const list = [];
    for (const s of [scene, drops]) s.traverse((o) => o.isInstancedMesh && list.push(o));
    return list;
  })();
  for (const m of pools) if (m.visible && m.count === 0) (m.visible = false), emptied.push(m);
}
function showEmpty() {
  for (const m of emptied) m.visible = true;
  emptied.length = 0;
}

function setStep(text) {
  const el = document.getElementById("loader-step");
  if (el) el.textContent = text;
}

let world;
let vr = null; // the headset (the end of this file), once the page has its toolbar
let frame = 0;
const shotCam = new THREE.PerspectiveCamera();
const skew = new THREE.Vector2();
let size = { w: 0, h: 0, sw: 0, sh: 0 };
// How many pixels to draw. There are two sizes: the picture (the canvas,
// where the camera pass and the frame-to-frame build-up run) and the scene
// behind the lens, which is most of the cost. A budget caps the picture
// first: a 4K or ultrawide window would otherwise cost four times a
// laptop's. Then dynamic resolution, on the scene only, holds sixty frames a
// second: it starts a step below the picture's size, steps up after a calm
// spell, and after a spell of late frames draws fewer pixels, by as much as
// the lateness calls for (the cost follows the pixel count, the square of
// the scale). The picture keeps its size while the scene is no smaller than
// SCENE_SHARE of it, and the build-up fills in what a smaller scene leaves
// out; lower than that, the picture shrinks along. If going all the way
// down bought nothing, pixels are not what is slow (a hidden tab, a busy
// CPU, a 50 Hz screen), so it goes back up and stops trying. Captures and
// lookdev frames always draw the scene at the picture's size.
const fixedSize = captureMode || shotParam !== null;
const budget = params.has("mp") ? Number(params.get("mp")) * 1e6 : pixelBudget(quality);
const FLOOR = 0.55, STEP = 0.88, LATE = 1 / 52, CALM = 1 / 57.5, TARGET = 1 / 60;
// The scene is never under this share of the picture's size. The build-up has
// sixteen places to put a frame, and at the picture's centre the lens already
// shows each scene pixel twice as large: below about a third of the picture's
// sharpness there, a walk outruns it and the frames show as a grid of dots.
// When the scene has to go lower than this, the picture shrinks with it.
const SCENE_SHARE = 0.7;
// (lookdev: ?scale= holds the scene at that share of the picture's size)
const heldScale = params.has("scale") ? Math.max(0.25, Math.min(2, Number(params.get("scale")) || 1)) : null;
const gov = { scale: heldScale ?? 1, n: 0, sum: 0, skip: 1, calm: 0, wait: 3, sinceUp: 99, downs: 0, firstMean: 0, firstScale: 1, stuck: false };
function govern(dt) {
  if (fixedSize || heldScale !== null || !(dt > 0) || dt >= 0.25) return;
  // the player turned dynamic resolution off: the scene stays at its size
  if (!settings.get("dynamicRes")) {
    gov.scale = 1;
    return;
  }
  gov.n++;
  gov.sum += dt;
  if (gov.n < 40 && gov.sum < 1.2) return;
  const mean = gov.sum / gov.n;
  gov.n = gov.sum = 0;
  if (gov.skip > 0) {
    gov.skip--; // the targets were just rebuilt: let a window pass
    return;
  }
  gov.sinceUp++;
  if (mean > LATE) {
    gov.calm = 0;
    if (gov.stuck) return;
    if (gov.downs === 0) {
      gov.firstMean = mean;
      gov.firstScale = gov.scale;
    } else if (gov.scale <= FLOOR && mean > gov.firstMean * 0.9) {
      gov.stuck = true;
      gov.downs = 0;
      gov.scale = gov.firstScale;
      gov.skip = 1;
      return;
    }
    if (gov.scale > FLOOR) {
      // late again right after stepping up: wait longer before the next try
      if (gov.sinceUp <= 2) gov.wait = Math.min(gov.wait * 2, 96);
      gov.scale = Math.max(FLOOR, gov.scale * Math.min(STEP, Math.max(0.6, Math.sqrt(TARGET / mean))));
      gov.downs++;
      gov.skip = 1;
    }
  } else {
    gov.downs = 0;
    if (mean < CALM && ++gov.calm >= gov.wait && gov.scale < 1) {
      gov.scale = Math.min(1, gov.scale / STEP);
      gov.calm = 0;
      gov.sinceUp = 0;
      gov.skip = 1;
    }
  }
}
// The hands' picture: drawn at the canvas's full size every frame, with its
// own multisampling, never shaken, built up or bent by the lens (post.js
// composite). Linear light, premultiplied by coverage.
let vmRT = null;
function vmTarget(w, h) {
  if (!vmRT) {
    vmRT = new THREE.WebGLRenderTarget(w, h, { type: THREE.HalfFloatType, samples: quality === "low" ? 2 : 4, depthBuffer: true, stencilBuffer: false });
    vmRT.texture.generateMipmaps = false;
  } else vmRT.setSize(w, h);
}
function resize() {
  const dpr = captureMode ? 1 : Math.min(devicePixelRatio || 1, quality === "low" ? 1.25 : 2);
  const rect = canvas.getBoundingClientRect();
  const full = rect.width * dpr * rect.height * dpr;
  const cap = captureMode || !(full > budget) ? 1 : Math.sqrt(budget / full);
  const scale = renderScale(quality, software) * cap;
  // the player's scene resolution: above 100 % the scene is drawn larger than
  // the picture, which is what the lens's magnified centre (and a soldier far
  // down a lane) needs to stay sharp
  const gs = gov.scale * (fixedSize ? 1 : settings.get("resolution"));
  const pic = scale * Math.min(1, gs / SCENE_SHARE), sc = scale * gs;
  const w = Math.max(16, Math.round(rect.width * dpr * pic));
  const h = Math.max(16, Math.round(rect.height * dpr * pic));
  const sw = Math.max(16, Math.round(rect.width * dpr * sc)), sh = Math.max(16, Math.round(rect.height * dpr * sc));
  if (w === size.w && h === size.h && sw === size.sw && sh === size.sh) return;
  if (w !== size.w || h !== size.h) {
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    uniforms.uOut.value.set(w, h);
  }
  size = { w, h, sw, sh };
  vmTarget(w, h);
  uniforms.uRes.value.set(sw, sh);
  world.mirror.setSize(sw, sh);
  world.post.setSize(w, h, sw, sh);
}

// What the graphics card was asked for, for the checks: every shader must
// link and stay within sixteen texture units, the least WebGL 2 promises and
// all that Apple and most phone GPUs give.
let glSeen = null;
function glReport() {
  if (glSeen && glSeen.programs === renderer.info.programs.length) return glSeen;
  const SAMPLERS = new Set([gl.SAMPLER_2D, gl.SAMPLER_CUBE, gl.SAMPLER_2D_SHADOW, gl.SAMPLER_3D, gl.SAMPLER_2D_ARRAY, gl.SAMPLER_CUBE_SHADOW, gl.SAMPLER_2D_ARRAY_SHADOW]);
  let failed = 0, most = 0;
  for (const p of renderer.info.programs) {
    if (!gl.getProgramParameter(p.program, gl.LINK_STATUS)) {
      failed++;
      continue;
    }
    let n = 0;
    for (let i = gl.getProgramParameter(p.program, gl.ACTIVE_UNIFORMS) - 1; i >= 0; i--) {
      const u = gl.getActiveUniform(p.program, i);
      if (u && SAMPLERS.has(u.type)) n += u.size;
    }
    most = Math.max(most, n);
  }
  return (glSeen = { units: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS), programs: renderer.info.programs.length, failed, samplers: most });
}
// The baked ceiling map against the same rule worked out in plain maths, at
// a spread of spots on open ground: the worst difference in metres.
let mapError = null;
function shadowMapError(w) {
  if (mapError !== null) return mapError;
  const boxes = w.yard.stacks.filter((s) => s.tiers && s.height > 0).map((s) => ({ x0: s.x - FT40.L / 2, x1: s.x + FT40.L / 2, z0: s.z - FT40.W / 2, z1: s.z + FT40.W / 2, h: s.height }));
  const [nx, nz] = w.shadowMaps.size;
  const px = new Uint8Array(4);
  let worst = 0, read = 0;
  for (let k = 0; k < 400 && read < 60; k++) {
    // a fixed scatter over the map, half a cell off the grid lines
    const ix = Math.floor(((k * 0.6180339887) % 1) * nx), iz = Math.floor(((k * 0.7548776662) % 1) * nz);
    const x = SM.x0 + (ix + 0.5) * SM.cell, z = SM.z0 + (iz + 0.5) * SM.cell;
    // open ground only, a metre clear of any box: the map is exact there
    if (boxes.some((b) => x > b.x0 - 1 && x < b.x1 + 1 && z > b.z0 - 1 && z < b.z1 + 1)) continue;
    const i = read++ % w.list.length;
    renderer.readRenderTargetPixels(w.shadowMaps.targets.ceil[i >> 2], ix, iz, 1, 1, px);
    const lamp = w.list[i].pos;
    worst = Math.max(worst, Math.abs((px[i % 4] / 255) * SM.maxH - Math.min(SM.maxH, shadowCeiling(boxes, lamp, x, z))));
  }
  return (mapError = worst);
}

// A skeleton's bone matrices are worked out (and sent to the graphics card)
// once a frame, not again for each picture the frame draws of the scene (the
// ground's mirror, the shadows, the view, the hands): the bones do not move
// between those. skelFrame counts the frames (render() and the headset's).
let skelFrame = 0;
{
  const update = THREE.Skeleton.prototype.update;
  THREE.Skeleton.prototype.update = function () {
    if (this.frameDone === skelFrame) return;
    this.frameDone = skelFrame;
    update.call(this);
  };
}
// Likewise the scene's matrices: worked out by the frame's first picture of
// it, not again by each picture after (nothing moves between them; what does,
// the camera, is brought up to date where it moves).
scene.updateMatrixWorld = function (force) {
  if (!force && this.matrixDone === skelFrame) return;
  this.matrixDone = skelFrame;
  THREE.Object3D.prototype.updateMatrixWorld.call(this, force);
};
const DURATION = 24;
const stage = createStage({ duration: DURATION, loop: true, still: 9, onFrame: (t, dt) => render(t, dt) });

// draws: how many times a captured frame draws the scene (all of them, unless
// the caller only needs something on the canvas)
function render(t, dt, draws) {
  // (in a headset the runtime draws each eye itself: the end of this file)
  if (!world || vr?.presenting) return;
  skelFrame++;
  showEmpty();
  govern(dt);
  resize();
  // each lookdev frame is taken at its own moment so the lens water and the
  // gusts differ between them, as they would in real footage
  const time = shotParam !== null ? 6.0 + shotParam * 7.3 : t;
  const T = captureMode || shotParam !== null ? time : performance.now() / 1000;
  uniforms.uTime.value = T;
  if (shotParam === null && !captureMode) {
    const pl = world.player;
    world.assist.update(dt, { strength: settings.get("aimAssist"), aiming: pl.aiming, turning: pl.active || pl.speed > 0.3, eyeY: pl.eyeHeight });
  }
  bench?.update(dt);
  world.player.update(dt, time, DURATION);
  thirdPersonCamera(dt);
  camera.updateMatrixWorld();
  // the physics first (physics.js): the bodies the game poses this frame are where the last steps left them
  if (!world.game.paused) {
    world.physics.player(world.player.position);
    world.physics.step(dt);
  }
  world.game.update(dt);
  world.vm.update(dt, { aiming: world.player.aiming, speed: world.player.speed, phase: world.player.stepPhase, running: world.player.speed > 3.4, motion: world.player.motion, events: world.game.vmEvent, crouch: world.player.crouch });
  world.fx.update(dt, world.vm.cam);
  world.loose.update(dt, world.player.dead ? null : world.player);
  // at the riflescope's sight the world is seen through its glass: magnified
  // SCOPE_MAG times at the centre, and drawn nearly straight (the action
  // cam's barrel distortion is the chest camera's, not the scope's)
  {
    const a = THREE.MathUtils.smoothstep(world.vm.aimAmount, 0, 1);
    // the lens's bend: the chest camera's own at 100 % (settings.js), nearly
    // straight at 0; less bend is a sharper centre (fewer scene pixels spread
    // over it) and a narrower edge
    const lensK = captureMode || shotParam !== null ? LENS_K : 0.12 + (LENS_K - 0.12) * settings.get("lens");
    const k = lensK + (0.12 - lensK) * a;
    // running opens the view a little (the head goes forward, the eyes go wide)
    // (running no longer widens the view: it bent the yard about at speed)
    const run = 0;
    const fovHip = captureMode || shotParam !== null ? FOV_HIP : settings.get("fov");
    const centre = Math.tan(THREE.MathUtils.degToRad((fovHip + run * 7) / 2)) / lensFill(camera.aspect, LENS_K) * Math.pow(world.vm.magnification, -a);
    let fov = THREE.MathUtils.radToDeg(2 * Math.atan(centre * lensFill(camera.aspect, k)));
    // behind the body: a plain lens, a little wider running, closer in at the holographic sight
    let lk = k;
    if (tp.k > 0) {
      const e = THREE.MathUtils.smoothstep(tp.k, 0, 1);
      // aiming: zoomed by the sight on the gun (a riflescope most, a red dot a little)
      const zoom = 1 + (Math.min(world.vm.magnification, 4) * 0.16 + 0.12) * a;
      const tpFov = (settings.get("fov") * 0.56) / zoom;
      fov += (tpFov - fov) * e;
      lk += (0.02 - lk) * e; // a plain lens: nothing bends as it passes
    }
    uniforms.uLensK.value = lk;
    if (Math.abs(fov - camera.fov) > 1e-4) {
      camera.fov = fov;
      camera.updateProjectionMatrix();
    }
  }
  // the body under the camera: its chest where the camera is strapped
  {
    const b = world.body, pl = world.player;
    b.root.visible = shotParam === null && !pl.dead && tp.k < 0.02;
    if (b.root.visible) {
      const yaw = pl.yawSmooth;
      // the camera rides on the chest's front, a hand's breadth ahead of the spine
      const back = 0.07;
      b.root.position.set(camera.position.x + Math.sin(yaw) * back, 0, camera.position.z + Math.cos(yaw) * back);
      b.root.rotation.y = yaw;
      b.update(dt, { speed: pl.speed, phase: pl.stepPhase, lean: pl.crouch * 0.25, aim: world.vm.aimAmount, crouch: pl.crouch });
    }
  }
  updateHero(dt);
  {
    const pl = world.player, d = pl.dead ? null : world.doors.nearest(pl.position.x, pl.position.z);
    world.hud.setUse(d ? (d.want > 0.5 ? "CERRAR PUERTA" : "ABRIR PUERTA") : null);
  }
  // the rifle and hands drawn over the picture belong to the first-person view
  world.vm.root.visible = tp.k < 0.12;
  // a figure out of sight (a soldier not yet on the field, the body of the
  // other view) is not posed in the world's matrices: 233 parts each
  for (const e of world.game.enemies) e.sol.root.matrixWorldAutoUpdate = e.sol.root.visible;
  for (const f of [world.hero?.root, world.body.root]) if (f) f.matrixWorldAutoUpdate = f.visible;
  hideEmpty();
  camera.updateMatrixWorld(true);
  if (world.lights.update(camera.position)) renderer.shadowMap.needsUpdate = true;
  world.yard.update(camera.position, { steady: fixedSize });
  // no flashes for people who asked for reduced motion
  const fl = world.lightning.at(T);
  if (reducedMotion && !captureMode) fl.v = 0;
  uniforms.uFlash.value = fl.v * storm;
  uniforms.uFlashDir.value.copy(fl.dir);
  world.lights.flash.intensity = fl.v * 1.4 * storm;
  // the storm swells and slackens: squalls of heavier rain and wind, then lulls
  const sk = stormSwell(T);
  uniforms.uRain.value = Math.min(1.25, (0.4 + storm * 0.6) * sk);
  // (the drift uniforms scale with time in the shaders: the wind's speed
  // stays put there, or the rain would jump; the gusts carry the swell)
  world.player.windK = sk;
  world.post.storm?.(sk);
  world.game.weather(fl.v * storm, sk);
  const played = world.game.state.time - world.game.state.startedAt;
  if (sk > 1.12 && !squall && played > 30) (squall = true), world.hud.toast("LA TORMENTA ARRECIA", 1.6);
  else if (sk > 1.12 && played <= 30) squall = true; // (a squall already blowing at the start is no news)
  else if (sk < 0.95) squall = false;
  world.rain.update(camera.position);
  world.splash.update(camera.position);
  if (world.sound.started) {
    const p = camera.position;
    // open ground (apron, quay) gets the full wind; the stacks shelter you
    const openness = p.z < -32 ? 1 : Math.abs(p.x) < 6 ? 0.7 : 0.35;
    world.sound.update(T, { gust: world.player.gust, speed: world.player.speed, stepPhase: world.player.stepPhase, strikes: world.lightning.strikes, openness, quiet: world.player.crouch });
  }
  // the ground's mirror first, unshifted: what the ground shows of it is
  // blurred far beyond a pixel, so a shift would only add noise
  uniforms.uTarget.value.set(world.mirror.rt.width, world.mirror.rt.height);
  uniforms.uLitGain.value = LIT_MIRROR;
  uniforms.uLitMin.value = LIT_MIN_MIRROR;
  uniforms.uLitPatches.value = 0;
  uniforms.uFoot.value = 1;
  uniforms.uBias.value = 0;
  world.mirror.render(scene, camera, [world.ground]);
  uniforms.uTarget.value.set(size.sw, size.sh);
  uniforms.uLitGain.value = 1;
  uniforms.uLitMin.value = 0;
  // (the raw view has no picture to put the patches on)
  uniforms.uLitPatches.value = DEBUG === "raw" ? 0 : 1;
  // the picture's centre shows each scene pixel lensFill times larger, and
  // the build-up fills that in from frames drawn a part of a pixel apart:
  // patterns are computed that much finer, so the frames have something
  // finer than a scene pixel to add up
  const foot = heldFoot ?? (world.post.builds ? Math.max(0.4, Math.min(1, size.sh / (size.h * lensFill(camera.aspect, uniforms.uLensK.value)))) : 1);
  uniforms.uFoot.value = foot;
  uniforms.uBias.value = Math.log2(foot);
  if (DEBUG === "raw") {
    renderer.setRenderTarget(null);
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = Number(params.get("exp") || 0.5);
    renderer.render(scene, camera);
    return;
  }
  // camera motion for blur and rolling shutter. A lookdev frame has no
  // previous frame, so it borrows the motion of a walking chest mount.
  let prevVP = null;
  if (shotParam !== null) {
    shotCam.copy(camera);
    // a chest camera never holds still: about 25 degrees a second of sway
    shotCam.rotateY(0.009);
    shotCam.rotateX(-0.006);
    shotCam.position.y -= 0.012;
    shotCam.updateMatrixWorld();
    prevVP = new THREE.Matrix4().multiplyMatrices(shotCam.projectionMatrix, shotCam.matrixWorldInverse);
  }
  // (no rolling-shutter skew and no motion blur: the picture stays sharp while turning)
  skew.set(0, 0);
  // at the riflescope's sight the world round the eyepiece is out of focus
  {
    const vm = world.vm, at = THREE.MathUtils.smoothstep(vm.aimAmount, 0.55, 1) * vm.scopeShare * (1 - tp.k);
    world.post.scopeBlur(shotParam === null ? settings.get("scopeBlur") * at : 0, vm.scopeRadius());
  }
  world.post.render(scene, drops, camera, Math.max(dt, 1 / 60), frame++, frame === 1, prevVP, skew, draws);
  if (shotParam === null && !captureMode) frameHud(dt);
  renderHeld();
}

// ---- the third-person view: a camera over the shoulder, behind the body,
// following it with a little lag, pulled in by walls, wider when running and
// closer at the holographic sight. The riflescope is looked through: at its
// sight the view goes to the eye (first person) and comes back after.
const tp = { k: 0, pivot: new THREE.Vector3(), have: false, side: 1, pull: 3, aimAt: new THREE.Vector3() };
const _f = new THREE.Vector3(), _r = new THREE.Vector3(), _s = new THREE.Vector3(), _c = new THREE.Vector3(), _fp = new THREE.Vector3();
function thirdPersonCamera(dt) {
  const pl = world.player, vm = world.vm;
  const third = !!world.hero && settings.get("view") === 1 && shotParam === null && !captureMode;
  // (aiming stays behind the body: the view closes in over the shoulder and zooms, the
  // crosshair stays up; the sights are looked through in first person only)
  const want = third ? 1 : 0;
  tp.k += (want - tp.k) * (1 - Math.exp(-dt / (want ? 0.14 : 0.08)));
  if (Math.abs(want - tp.k) < 0.002) tp.k = want;
  pl.thirdPerson = tp.k > 0.5;
  if (tp.k <= 0) return void (tp.have = false);
  _fp.copy(camera.position);
  const q = camera.quaternion;
  _f.set(0, 0, -1).applyQuaternion(q);
  const yaw = pl.yawSmooth;
  _r.set(Math.cos(yaw), 0, -Math.sin(yaw));
  // the pivot: over the shoulders, after the body
  const y = pl.eyeHeight + 0.24;
  if (!tp.have) (tp.pivot.set(pl.position.x, y, pl.position.z), (tp.have = true), (tp.pull = 3));
  const kx = 1 - Math.exp(-dt / 0.045), ky = 1 - Math.exp(-dt / 0.09);
  tp.pivot.x += (pl.position.x - tp.pivot.x) * kx;
  tp.pivot.z += (pl.position.z - tp.pivot.z) * kx;
  tp.pivot.y += (y - tp.pivot.y) * ky;
  const aimK = THREE.MathUtils.smoothstep(vm.aimAmount, 0, 1);
  const run = pl.motion?.run ?? 0;
  tp.side += (settings.get("shoulder") - tp.side) * (1 - Math.exp(-dt / 0.12));
  const lean = pl.leanAmount;
  const dist = ((2.15 + run * 0.3 - pl.crouch * 0.3) * settings.get("tpDist") * (1 - aimK * 0.36)) + (pl.dead ? 1.4 : 0);
  // well over the shoulder, so the gun in his hands shows on the right of the picture
  // (aiming, closer in over it: the rifle shouldered under the cheek, past the head's line)
  const side = tp.side * (0.9 - aimK * 0.22) + lean * 0.42;
  const game = world.game;
  // the shoulder point (not through a wall), then back along the view
  _s.copy(tp.pivot).addScaledVector(_r, side);
  _s.y += 0.14 - aimK * 0.06;
  {
    const t = game.rayWall(tp.pivot.x, tp.pivot.z, _r.x * Math.sign(side || 1), _r.z * Math.sign(side || 1), Math.abs(side) + 0.2);
    if (t < Math.abs(side) + 0.2) _s.copy(tp.pivot).addScaledVector(_r, Math.sign(side) * Math.max(0, t - 0.2)).setY(_s.y);
  }
  const bx = -_f.x, bz = -_f.z, h = Math.hypot(bx, bz);
  let d = dist;
  if (h > 1e-3) {
    const t = game.rayWall(_s.x, _s.z, bx / h, bz / h, dist * h + 0.3);
    d = Math.min(d, Math.max(0.15, (t - 0.25) / h));
  }
  if (-_f.y < 0 && _s.y - _f.y * d < 0.2) d = Math.max(0.15, (_s.y - 0.2) / _f.y);
  // pulled in at once, out again slowly
  tp.pull = d < tp.pull ? d : tp.pull + (d - tp.pull) * (1 - Math.exp(-dt / 0.3));
  _c.copy(_s).addScaledVector(_f, -tp.pull);
  camera.position.lerpVectors(_fp, _c, THREE.MathUtils.smoothstep(tp.k, 0, 1));
  // lookdev only: window.__tpLook = { a, d, h, ty } orbits the character
  const L = DEBUG || params.has("tplook") ? window.__tpLook : null;
  if (L) {
    camera.position.set(pl.position.x + Math.sin(pl.yaw + L.a) * L.d, L.h, pl.position.z + Math.cos(pl.yaw + L.a) * L.d);
    camera.lookAt(pl.position.x, L.ty, pl.position.z);
  }
}

/** The character under the third-person camera: where the body is, what it does. */
function updateHero(dt) {
  const h = world.hero, pl = world.player;
  if (!h) return;
  const show = tp.k > 0.02 && shotParam === null && tp.pull > 0.45;
  h.root.visible = show;
  if (!show && !pl.dead) return;
  if (pl.dead && !h.dead) h.die(new THREE.Vector3(Math.random() - 0.5, 0, 1));
  if (!pl.dead && h.dead) h.reset();
  h.root.position.set(pl.position.x, 0, pl.position.z);
  if (!pl.dead) h.root.rotation.y = pl.yawSmooth;
  // what the crosshair is on: the first wall along the view, or far off
  _f.set(0, 0, -1).applyQuaternion(camera.quaternion);
  if (window.__tpLook) _f.set(-Math.sin(pl.yaw) * Math.cos(pl.pitch), Math.sin(pl.pitch), -Math.cos(pl.yaw) * Math.cos(pl.pitch));
  const o = window.__tpLook ? _s.set(pl.position.x, pl.eyeHeight + 0.1, pl.position.z) : camera.position;
  const hz = Math.hypot(_f.x, _f.z);
  let t = 60;
  if (hz > 1e-3) t = Math.min(60, world.game.rayWall(o.x, o.z, _f.x / hz, _f.z / hz, 60 * hz, null, o.y, _f.y / hz) / hz);
  if (_f.y < -1e-3) t = Math.min(t, -o.y / _f.y);
  tp.aimAt.copy(o).addScaledVector(_f, Math.max(t, tp.pull + 3));
  const g = world.game.state, m = pl.motion;
  h.update(dt, {
    speed: pl.speed, fwd: m.fwd, side: m.side, aim: world.vm.aimAmount, pitch: pl.pitch, crouch: pl.crouch, run: m.run,
    aimAt: tp.aimAt, reload: g.reloadT >= 0 ? Math.min(1, g.reloadT / g.reloadLen) : -1, lean: pl.leanAmount, slide: pl.slideAmount,
    throw: world.game.throwing, throwKind: g.throwKind,
  });
}

// The rifle and the hands, in a pass of their own, laid over the picture.
const clearColor = new THREE.Color();
const flashAt = new THREE.Vector2(), flashP = new THREE.Vector3();
function renderHeld() {
  const vm = world.vm;
  if (!vmRT || !vm.root.visible) return;
  renderer.getClearColor(clearColor);
  const clearAlpha = renderer.getClearAlpha();
  renderer.setRenderTarget(vmRT);
  renderer.setClearColor(0x000000, 0);
  renderer.clear();
  // the material patches' screen-space terms, for a picture this size and unshaken
  uniforms.uTarget.value.set(size.w, size.h);
  uniforms.uLitPatches.value = 0;
  uniforms.uFoot.value = 1;
  uniforms.uBias.value = 0;
  const auto = scene.matrixWorldAutoUpdate;
  scene.matrixWorldAutoUpdate = false; // all moved already this frame
  renderer.render(scene, vm.cam);
  scene.matrixWorldAutoUpdate = auto;
  renderer.setClearColor(clearColor, clearAlpha);
  // the flash's glow in the lens, where the muzzle is on the picture
  const f = vm.flash;
  if (f > 0) {
    vm.muzzle.getWorldPosition(flashP);
    camera.worldToLocal(flashP).applyMatrix4(vm.cam.projectionMatrix);
    flashAt.set(flashP.x * 0.5 + 0.5, flashP.y * 0.5 + 0.5);
  }
  const aim = vm.aimAmount;
  world.post.composite(vmRT.texture, {
    scope: THREE.MathUtils.smoothstep(aim, 0.55, 1) * vm.scopeShare,
    scopeR: vm.scopeRadius(),
    flash: f > 0 ? { glow: f * 1.2, at: flashAt } : null,
  });
}

build()
  .then((w) => {
    world = w;
    window.__game = w.game;
    window.__world = w;
    if (DEBUG) window.__tt = { world, camera, scene, drops, renderer, uniforms };
    // what the automated checks read: the walker, the yard and the camera body
    window.__SKILLBAY__.study = () => ({
      quality,
      software,
      engaged: w.player.engaged,
      position: [w.player.position.x, w.player.position.z],
      yaw: w.player.yaw,
      eye: camera.position.y,
      clearHere: w.player.clear(w.player.position.x, w.player.position.z),
      stacks: w.yard.stacks.length,
      aStack: (({ x, z }) => [x, z])(w.yard.stacks.find((s) => s.tiers > 0)),
      // a stack on the lane side of block A, east of the aisle, away from the mast
      laneStack: (({ x, z }) => [x, z])(w.yard.stacks.find((s) => s.block === 0 && s.row === 5 && s.side > 0 && s.bay > 0 && s.tiers > 0)),
      boxes: w.yard.count,
      lod: w.yard.lod(),
      codes: w.codes.map((c) => `${c.owner}${c.serial}${c.check}`),
      lights: w.lights.lights.length,
      shadowPool: w.lights.shadowCount,
      flash: uniforms.uFlash.value,
      sound: { started: w.sound.started, muted: w.sound.muted },
      size: [size.w, size.h],
      // the scene behind the lens, and how many times a frame draws it
      sceneSize: [size.sw, size.sh],
      sub: w.post.sub,
      scale: gov.scale,
      frame,
      gl: glReport(),
      shadowMapError: shadowMapError(w),
      act(a) {
        if (a?.place) w.player.place(a.place[0], a.place[1]);
        if (a?.face !== undefined) w.player.face(a.face);
        if (a?.engage) w.player.engage();
        if (a?.clear) return w.player.clear(a.clear[0], a.clear[1]);
        // every solid as { cx, cz, hx, hz, ry }: the headset's check walks into one
        if (a?.solids) return w.colliders.map((b) => ({ cx: b.cx ?? (b.x0 + b.x1) / 2, cz: b.cz ?? (b.z0 + b.z1) / 2, hx: b.hx ?? (b.x1 - b.x0) / 2, hz: b.hz ?? (b.z1 - b.z0) / 2, ry: b.ry || 0 }));
        // surface points at body height a walker could pass through: must be none (takes seconds)
        if (a?.walkThroughs) return walkThroughs({ scene, clear: (x, z) => w.player.clear(x, z) });
        return true;
      },
    });
    renderer.shadowMap.needsUpdate = true;
    resize();
    // The first frame builds the programs and puts something on the canvas.
    // Where the browser draws on the CPU a captured frame takes most of a
    // minute (eight draws of the scene), and whatever drives a capture seeks
    // before it looks, so there one draw is enough.
    if ((params.get("warm") ?? (onCpu ? "0" : "1")) !== "0" && !captureMode && shotParam === null) warmUp();
    if (linksFasterTwice(gl)) relinkShaders();
    else render(stage.time, 0, onCpu ? 1 : undefined);
    loader.hidden = true;
    setupUI();
    stage.markReady();
    stage.play();
    settle();
  })
  .catch((err) => {
    console.error(err);
    fail();
  });

addEventListener("resize", () => {
  if (!world) return;
  stage.render();
  settle();
});

// A picture that is going to be held (reduced motion, a paused page that was
// resized) would be built from a single frame's samples. A few more frames
// drawn on the spot make a still as clean as the moving picture. Not where
// the browser draws on the CPU: a frame takes seconds there.
function settle() {
  if (stage.playing || fixedSize || software || !world.post.builds) return;
  for (let i = 0; i < 12; i++) render(stage.time, 0);
}

// Reduced motion: the page holds a still and draws only while the visitor is
// walking or looking, then stops again.
let calmRaf = 0, calmLast = 0, calmUntil = 0;
function calmFrame(now) {
  const dt = Math.min(0.1, (now - calmLast) / 1000);
  calmLast = now;
  render(stage.time, dt);
  if (world.player.active) calmUntil = now + 400;
  calmRaf = now < calmUntil ? requestAnimationFrame(calmFrame) : 0;
}
function kickCalm() {
  if (!reducedMotion || captureMode || !world?.player.engaged) return;
  calmUntil = performance.now() + 400;
  if (!calmRaf) {
    calmLast = performance.now();
    calmRaf = requestAnimationFrame(calmFrame);
  }
}
for (const type of ["keydown", "mousemove", "touchstart", "touchmove", "gamepadconnected"]) addEventListener(type, kickCalm, { passive: true });
// A gamepad sends no events while it is held: under reduced motion, which
// draws only while someone moves, the page looks at it a few times a second.
if (reducedMotion && !captureMode && shotParam === null)
  setInterval(() => {
    if (!world || vr?.presenting || calmRaf || !navigator.getGamepads) return;
    for (const pad of navigator.getGamepads()) {
      if (!pad || !(pad.axes.some((v) => Math.abs(v) > 0.15) || pad.buttons[0]?.pressed)) continue;
      calmUntil = calmLast = performance.now();
      calmUntil += 400;
      calmRaf = requestAnimationFrame(calmFrame);
      return;
    }
  }, 200);

function togglePause() {
  if (!world) return;
  if (menu?.open) return menu.close();
  if (stage.playing) {
    stage.pause();
    world.game.pause(true);
    pauseEl.hidden = false;
    if (document.pointerLockElement) document.exitPointerLock();
  } else {
    pauseEl.hidden = true;
    world.game.pause(false);
    stage.play();
  }
}
let pauseEl, menu, bench;

// ---- the player's settings, applied to everything they touch
function applySettings() {
  if (!world) return;
  const S = settings.all;
  world.haptics.configure({ strength: S.vibration });
  world.post.look({ ev: S.brightness, sharpen: S.sharpen, grain: S.grain, wet: S.wetLens, vignette: S.vignette, clarity: S.clarity, bloom: S.bloom });
  world.player.configure({ sens: S.sens, aimSens: S.aimSens, invertY: S.invertY, bob: S.headBob, crouchToggle: S.crouchToggle, sprintToggle: S.sprintToggle, gyro: S.gyro, gyroSens: S.gyroSens });
  world.vm.sway = S.weaponSway;
  world.vm.sight = S.sight;
  world.vm.carry = S.carry;
  // a new arsenal: taken up at once (between lives it is all the same)
  const lo = [WEAPON[S.primary] ? S.primary : "ar15", WEAPON[S.secondary] ? S.secondary : "g18"];
  const was = world.game.loadout;
  if (lo[0] !== was[0] || lo[1] !== was[1]) {
    world.vm.prepare(lo);
    world.game.setLoadout(lo);
    world.hud.setWeapon(WEAPON[lo[0]], WEAPON[lo[1]]);
  }
  // what the challenges unlocked, if it is still won on this device
  world.hud.configure({ crosshair: S.crosshair, scale: S.hudScale, opacity: S.hudOpacity, fps: S.fps, curve: S.touchCurve, reticleStyle: progress.unlocked("reticle", S.reticle) ? S.reticle : "cross" });
  setCamo(progress.unlocked("camo", S.camo) ? CAMOS[S.camo] : null);
  world.minimap.configure({ show: S.minimap, size: S.minimapSize, rotate: S.minimapRotate });
  world.hud.setView?.(S.view === 1 && !!world.hero);
}
settings.on(() => applySettings());
addEventListener("keydown", (e) => {
  if (!world || e.repeat || e.target?.closest?.(".settings")) return;
  if (e.code === "KeyM") settings.set("minimap", !settings.get("minimap"));
});

// ---- each frame, after the picture: the radar and the stance line
let stanceKey = "";
const was = { aim: false, crouch: false, sight: -1, step: 0 };
function frameHud(dt) {
  const pl = world.player, vm = world.vm, gun = world.gun;
  // the kit's sounds, as the body changes what it does
  if (was.sight >= 0 && was.sight !== vm.sight) gun.flip();
  was.sight = vm.sight;
  if (pl.aiming !== was.aim && !pl.dead) gun.aim(pl.aiming);
  was.aim = pl.aiming;
  if (pl.crouching !== was.crouch) gun.crouch(pl.crouching);
  was.crouch = pl.crouching;
  const cyc = Math.floor(pl.stepPhase / Math.PI);
  if (cyc !== was.step && pl.speed > 3.4) gun.gear(0.7, (cyc & 1) ? 0.2 : -0.2);
  else if (cyc !== was.step && pl.crouch > 0.5 && pl.speed > 0.4) gun.gear(0.3);
  was.step = cyc;
  world.minimap.update(dt, { x: pl.position.x, z: pl.position.z, yaw: pl.yawSmooth }, world.game.enemies, pl.dead);
  const run = pl.runLatched || (pl.speed > 3.4 && !pl.aiming);
  const key = `${pl.crouching}|${run}|${vm.sight}|${vm.carry}|${vm.hasOptic}|${vm.def?.id}`;
  if (key !== stanceKey) {
    stanceKey = key;
    world.hud.setStance({ crouch: pl.crouching, run, sight: vm.sight, carry: vm.carry, iron: !vm.hasOptic, scope: vm.def?.scope?.mag ?? 0 });
  }
}

function setupUI() {
  if (captureMode || shotParam !== null) {
    ui.hidden = true;
    return;
  }
  const tools = document.createElement("div");
  tools.className = "tools";
  tools.innerHTML = `<button class="pause" id="sound" type="button" aria-pressed="false">Sonido</button>`;
  ui.append(tools);
  pauseEl = document.createElement("div");
  pauseEl.className = "hud-pause";
  pauseEl.hidden = true;
  pauseEl.innerHTML = `<div><h2>PAUSA</h2><div class="menu"><button type="button" class="go">Continuar</button><button type="button" class="ghost set">Ajustes</button><button type="button" class="ghost again">Reiniciar partida</button></div>
<p class="keys">WASD mover · Mayús correr · C agacharse · clic derecho apuntar · V cambiar de mira · B posición del arma · F revisar el arma · R recargar · M minimapa</p></div>`;
  pauseEl.querySelector(".go").addEventListener("click", () => togglePause());
  pauseEl.querySelector(".set").addEventListener("click", () => menu.show());
  pauseEl.querySelector(".again").addEventListener("click", () => {
    togglePause();
    world.game.restart();
  });
  // in the Windows app (desktop/preload.cjs): fullscreen and quit
  if (window.tifonDesktop) {
    const m = pauseEl.querySelector(".menu");
    m.insertAdjacentHTML("beforeend", `<button type="button" class="ghost full">Pantalla completa (F11)</button><button type="button" class="ghost quit">Salir del juego</button>`);
    m.querySelector(".full").addEventListener("click", () => window.tifonDesktop.toggleFullscreen());
    m.querySelector(".quit").addEventListener("click", () => window.tifonDesktop.quit());
  }
  ui.append(pauseEl);
  bench = world.bench = createBench({ ui, world, quality, govScale: () => gov.scale, onEnd: () => {} });
  // the app to the background (another app, the screen off, the window left):
  // the game pauses and goes quiet; back, the sound returns and the pause menu waits
  let hiddenMute = null;
  const away = () => {
    if (bench.active) bench.abort();
    if (stage.playing && !menu?.open) togglePause();
  };
  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      away();
      if (!hiddenMute) {
        hiddenMute = { s: world.sound.muted, g: world.gun.muted };
        if (world.sound.started) world.sound.setMuted(true);
        world.gun.setMuted(true);
      }
    } else if (hiddenMute) {
      if (world.sound.started) world.sound.setMuted(hiddenMute.s);
      world.gun.setMuted(hiddenMute.g);
      hiddenMute = null;
    }
  });
  addEventListener("blur", away);
  menu = createSettingsMenu(ui, {
    onBench() {
      // from the pause menu's settings: out of the menus, into the yard, walking
      menu.close();
      if (!stage.playing) togglePause();
      if (document.pointerLockElement) document.exitPointerLock();
      bench.start();
    },
    onEditLayout() {
      // the buttons over the paused game, then back to the pause menu
      menu.close();
      pauseEl.hidden = true;
      world.hud.editLayout(() => (pauseEl.hidden = !(stage.playing === false)));
    },
  });
  applySettings();
  const soundBtn = document.getElementById("sound");
  const syncSound = () => {
    const on = world.sound.started && !world.sound.muted;
    soundBtn.textContent = on ? "Sonido: sí" : "Sonido: no";
    soundBtn.setAttribute("aria-pressed", String(on));
  };
  const startAudio = () => {
    if (!world.sound.started) world.sound.start();
    world.gun.start();
    syncSound();
  };
  // browsers start audio only on a gesture: the first touch, key or click
  for (const type of ["pointerdown", "keydown", "touchstart"]) addEventListener(type, startAudio, { once: true, passive: true });
  soundBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    const mute = world.sound.started && !world.sound.muted;
    if (!world.sound.started) startAudio();
    world.sound.setMuted(mute);
    world.gun.setMuted(mute);
    syncSound();
  });
  syncSound();
  // the headset: its button goes first in the toolbar (the end of this file)
  vr = attachVr({
    renderer,
    scene,
    drops,
    camera,
    uniforms,
    world,
    mount: ui.querySelector(".tools"),
    litMirror: [LIT_MIRROR, LIT_MIN_MIRROR],
    enter() {
      if (document.pointerLockElement) document.exitPointerLock();
      world.player.engage();
      syncSound();
    },
    // back on the page where the head was: the targets are sized again, the
    // shadows drawn again and the picture starts afresh, as after a cut
    leave(x, z, yaw) {
      world.player.place(x, z);
      world.player.face(yaw);
      size = { w: 0, h: 0, sw: 0, sh: 0 };
      frame = 0;
      renderer.shadowMap.needsUpdate = true;
      if (!stage.playing) stage.render();
      kickCalm();
    },
  });
}

// ---------------------------------------------------------------- the headset
// The purple VR button in the toolbar's first slot (shown only by a browser
// that can open an immersive session: Safari on Apple Vision Pro, the Quest
// browser, a desktop browser with a PC headset) and the adapter that hands
// the yard to SkillBay's shared runtime (../_shared/xr-runtime.js). The
// runtime walks it as it walks every SkillBay scene: the head looks; an Xbox
// pad's left stick walks where the head faces and the right stick turns in
// steps; with no pad, a pinch held and pointed walks slowly. A step never
// goes through a stack, a machine or anything else solid (player.js stepTo).
//
// In a headset the eyes are the camera, so none of the camera body is drawn
// there: no bent lens, no grain, no water on the dome, no glow, no frames
// built up over time. The yard and its light are the page's own (one way of
// drawing for both): the same materials, floods, baked and live shadows, the
// same light in the rain and spray and the same rain, under the camera
// body's tone curve and its lagged exposure.
//   - Each eye draws straight into the headset's picture: an eye of Apple
//     Vision Pro is 4493 by 3604 pixels, drawn coarser toward its edges, and
//     no target of the page's own could be that large. Every material tone
//     maps itself there with the camera body's curve (BODY and the hook near
//     the top of this file, and glsl.js "in a headset").
//   - The light in the air: before the eyes, each eye's depth is drawn small
//     and the page's own march runs from it (post.js airFor); every surface
//     lays it over itself.
//   - The exposure: a small picture of what the head faces and its air,
//     metered and lagged as the page's is (post.js meterFor), read back a
//     few times a second without waiting for it.
//   - Once a frame for both eyes: the ground's mirror, and with it the
//     shadows of the floods nearest the head when that set changes, and the
//     boxes near the head drawn in full when that set changes (yard.js). The
//     rain falls round the head; each eye's own depth hides what is behind
//     the scene.
// The runtime's rules for a headset's frame hold: everything that is not the
// headset's picture is drawn in update(), an eye only draws, and nothing is
// made in a frame.
const VR_NEAR = 0.05; // m, a headset's near plane
const AIR_MOST = 640; // pixels across an eye's air is worked out at: a quarter of an eye, at most this
const MIRROR_MOST = 512; // pixels high the ground's mirror is drawn at in a headset, at most
const METER = [128, 80]; // the small picture the exposure is metered from
const METER_EVERY = 4; // frames between meterings (the exposure lags by seconds anyway)
const PASS_VERT = /* glsl */ `varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }`;

/** A camera that sees as `src` does (the runtime's eyes and its `both`). */
function lensLike(dst, src, near, far) {
  dst.position.copy(src.position);
  dst.quaternion.copy(src.quaternion);
  dst.scale.set(1, 1, 1);
  dst.projectionMatrix.copy(src.projectionMatrix);
  dst.projectionMatrixInverse.copy(src.projectionMatrix).invert();
  dst.near = near;
  dst.far = far;
  dst.updateMatrixWorld(true);
}

// what draws no depth (glass, glare, the sky, anything blended or see-through):
// left out of an eye's small depth, which the air is marched to
const drawsDepth = (m) => m && !m.transparent && m.depthWrite !== false && m.blending === THREE.NormalBlending && m.visible !== false;

/**
 * ctx: { renderer, scene, drops, camera, uniforms, world (build()), mount
 * (the toolbar), litMirror: [gain, least width], enter(), leave(x, z, yaw) }.
 * Returns { presenting }.
 */
function attachVr(ctx) {
  const { renderer, scene, drops, camera, uniforms, world } = ctx;
  const { post, player, mirror, lights } = world;
  const state = { presenting: false, air: false };
  const FAR = camera.far;

  // ---- made once: nothing below is made in a frame
  const eyeCam = new THREE.PerspectiveCamera();
  const bothCam = new THREE.PerspectiveCamera();
  const tiny = new THREE.WebGLRenderTarget(1, 1);
  const depthOnly = new THREE.MeshBasicMaterial({ colorWrite: false, side: THREE.DoubleSide });
  const half = (w, h) => new THREE.WebGLRenderTarget(w, h, { type: THREE.HalfFloatType, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, depthBuffer: false });
  const withDepth = (w, h, opts = {}) => {
    const t = new THREE.WebGLRenderTarget(w, h, { depthBuffer: true, depthTexture: new THREE.DepthTexture(w, h), ...opts });
    t.depthTexture.type = THREE.UnsignedIntType;
    return t;
  };
  // an eye's depth and air, sized by the headset (sizeAir)
  let depthRT = null, airRaw = null;
  const air = [null, null];
  let aw = 0, ah = 0;
  // the exposure's own small picture of what the head faces, its depth and its air
  const meterRT = withDepth(METER[0], METER[1], { type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter });
  const meterRaw = half(METER[0], METER[1]), meterAir = half(METER[0], METER[1]);
  // the lagged exposure, packed into two bytes so that any browser reads it back
  const packRT = new THREE.WebGLRenderTarget(1, 1, { minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter, depthBuffer: false });
  const pack = new THREE.ShaderMaterial({
    uniforms: { tAdapt: { value: null } },
    vertexShader: PASS_VERT,
    fragmentShader: /* glsl */ `
uniform sampler2D tAdapt;
varying vec2 vUv;
void main() {
  float v = floor(clamp((texture2D(tAdapt, vec2(0.5)).r + 24.0) / 48.0, 0.0, 1.0) * 65535.0 + 0.5);
  float hi = floor(v / 256.0);
  gl_FragColor = vec4(hi / 255.0, (v - hi * 256.0) / 255.0, 0.0, 1.0);
}`,
    depthTest: false,
    depthWrite: false,
  });
  const packed = new Uint8Array(4);
  const exposure = () => post.gainFor(((packed[0] * 256 + packed[1]) / 65535) * 48 - 24) * BODY.lift;
  let reading = false;
  const readBack = () => {
    if (reading || !renderer.readRenderTargetPixelsAsync) return;
    reading = true;
    renderer
      .readRenderTargetPixelsAsync(packRT, 0, 0, 1, 1, packed)
      .then(() => state.presenting && (renderer.toneMappingExposure = exposure()))
      .catch(() => {})
      .finally(() => (reading = false));
  };

  // ---- what a session changes, and what it keeps
  const hidden = []; // made at start: what draws no depth
  const wasVisible = [];
  const dropMats = [];
  const groundOnly = [world.ground];
  const saved = {};
  const flash = { v: 0, dir: null };
  const sound = { gust: 0, speed: 0, stepPhase: 0, strikes: world.lightning.strikes, openness: 1 };
  const yardArgs = { steady: false };
  const stepOut = [0, 0];
  let vrFrame = 0, metered = 0, since = 0;
  let lastX = 0, lastZ = 0, speed = 0, stride = 0;
  let level = 1, shadowsDue = true;
  const lever = { air: false, mirror: false };
  const rainFull = world.rain.meshes.map((m) => m.geometry.instanceCount);
  const splashFull = world.splash.mesh.geometry.instanceCount;
  const [litMirrorGain, litMirrorMin] = ctx.litMirror;

  const sizeAir = (w, h) => {
    const nw = Math.max(64, Math.min(AIR_MOST, Math.round(w / 4))), nh = Math.max(36, Math.round((nw * h) / w));
    if (nw === aw && nh === ah) return;
    aw = nw;
    ah = nh;
    if (!depthRT) {
      depthRT = withDepth(aw, ah);
      airRaw = half(aw, ah);
      air[0] = half(aw, ah);
      air[1] = half(aw, ah);
    } else for (const t of [depthRT, airRaw, air[0], air[1]]) t.setSize(aw, ah);
  };
  const sizeMirror = (eyeH) => {
    const e = bothCam.projectionMatrix.elements;
    const mh = Math.max(64, Math.min(MIRROR_MOST, Math.round(eyeH / 4)));
    const mw = Math.round(mh * (e[5] / e[0]));
    if (mirror.rt.width !== mw || mirror.rt.height !== mh) mirror.rt.setSize(mw, mh);
  };
  // the ground's mirror for both eyes; three.js draws the floods' shadow maps
  // first when they are due, before anything is drawn into the headset's picture
  const drawMirror = () => {
    uniforms.uTarget.value.set(mirror.rt.width, mirror.rt.height);
    uniforms.uLitGain.value = litMirrorGain;
    uniforms.uLitMin.value = litMirrorMin;
    uniforms.uLitPatches.value = 0;
    uniforms.uFoot.value = 1;
    uniforms.uBias.value = 0;
    mirror.render(scene, bothCam, groundOnly);
  };
  // the shadow maps alone (the bench's "no mirror"): a draw of one pixel
  const drawShadows = () => {
    renderer.setRenderTarget(tiny);
    renderer.render(scene, camera);
  };
  // an eye's depth at the air's size: what draws depth, and nothing else
  const drawDepth = (cam) => {
    for (let i = 0; i < hidden.length; i++) {
      wasVisible[i] = hidden[i].visible;
      hidden[i].visible = false;
    }
    scene.overrideMaterial = depthOnly;
    renderer.setRenderTarget(depthRT);
    renderer.clear();
    renderer.render(scene, cam);
    scene.overrideMaterial = null;
    for (let i = 0; i < hidden.length; i++) hidden[i].visible = wasVisible[i];
  };
  // the exposure, from a small picture of what the head faces and its air
  const meter = () => {
    uniforms.uTarget.value.set(METER[0], METER[1]);
    renderer.setRenderTarget(meterRT);
    renderer.clear();
    renderer.render(scene, bothCam);
    post.airFor(bothCam, meterRT.depthTexture, meterRaw, meterAir, vrFrame);
    pack.uniforms.tAdapt.value = post.meterFor(meterRT, meterAir, since).texture;
    since = 0;
    post.draw(pack, packRT);
  };
  // what the page's camera body sets for its own picture, as an eye needs it
  const forEyes = (w, h) => {
    uniforms.uTarget.value.set(w, h);
    uniforms.uOut.value.set(w, h);
    uniforms.uLensA.value = w / h;
    uniforms.uLitGain.value = 1;
    uniforms.uLitMin.value = 0;
    uniforms.uLitPatches.value = 0;
    uniforms.uFoot.value = 1;
    uniforms.uBias.value = 0;
    uniforms.uJit.value.set(0, 0);
    uniforms.uFogJit.value.set(0, 0);
  };
  // the menu's places (the pad's X): the lookdev shots, where a body may stand
  const places = SHOTS.filter((sh) => player.clear(sh.pos[0], sh.pos[2])).map((sh) => ({
    label: sh.name,
    x: sh.pos[0],
    z: sh.pos[2],
    yaw: Math.atan2(-(sh.look[0] - sh.pos[0]), -(sh.look[2] - sh.pos[2])),
  }));

  const adapter = () => {
    // the button's click: the sound may start now, and plays in the headset
    if (!world.sound.started) world.sound.start();
    return {
      renderer,
      title: BRIEF.port,
      near: VR_NEAR,
      far: FAR,
      // Full draws all of it. Lower: fewer steps through the air, less rain;
      // from half way down the cheapest shading (glsl.js uFvLite); at the
      // lightest level no air and no far rain. No level compiles anything.
      detail: (k) => {
        level = k;
        uniforms.uFvLite.value = k < 0.5 ? 1 : 0;
        world.rain.meshes.forEach((m, i) => (m.geometry.instanceCount = Math.round(rainFull[i] * (i === 0 ? 0.4 + 0.6 * k : k))));
        world.splash.mesh.geometry.instanceCount = Math.round(splashFull * (0.3 + 0.7 * k));
      },
      detail0: 1,
      levers: {
        "no air": (on) => (lever.air = on),
        "no rain": (on) => {
          for (const m of world.rain.meshes) m.visible = !on;
        },
        "no mirror": (on) => (lever.mirror = on),
        "cheap shading": (on) => on && (uniforms.uFvLite.value = 1),
      },
      places,
      body: () => ({ x: player.position.x, z: player.position.z, yaw: player.yaw, floor: 0 }),
      move: (x0, z0, x1, z1) => player.stepTo(x0, z0, x1, z1, stepOut),
      canStand: (x, z, from) => {
        if (!player.free(x, z)) return false;
        // and the way there passes through nothing
        const [hx, hz] = from ?? [x, z];
        const n = Math.ceil(Math.hypot(x - hx, z - hz) / 0.2);
        for (let i = 1; i < n; i++) if (player.clearance(hx + ((x - hx) * i) / n, hz + ((z - hz) * i) / n) < 0) return false;
        return true;
      },
      inWall: (x, z) => player.clearance(x, z) < 0,
      start: () => {
        state.presenting = true;
        ctx.enter();
        saved.toneMapping = renderer.toneMapping;
        saved.exposure = renderer.toneMappingExposure;
        saved.lensK = uniforms.uLensK.value;
        saved.lensA = uniforms.uLensA.value;
        saved.steps = post.vol.uniforms.uSteps.value;
        saved.mirror = [mirror.rt.width, mirror.rt.height];
        renderer.toneMapping = THREE.CustomToneMapping;
        // up now, not at its first use in an eye (the lightest level has no air)
        renderer.initTexture(NO_AIR);
        // the page's exposure as it stands: the headset opens with it
        pack.uniforms.tAdapt.value = post.exposure.texture;
        post.draw(pack, packRT);
        try {
          renderer.readRenderTargetPixels(packRT, 0, 0, 1, 1, packed);
          renderer.toneMappingExposure = exposure();
        } catch {
          renderer.toneMappingExposure = BODY.lift;
        }
        // what draws no depth, as it stands now
        hidden.length = wasVisible.length = 0;
        scene.traverse((o) => {
          if (!(o.isMesh || o.isPoints || o.isLine || o.isSprite)) return;
          if (o.isMesh && [].concat(o.material).every(drawsDepth)) return;
          hidden.push(o);
          wasVisible.push(o.visible);
        });
        // the rain keeps its depth (glsl.js DROPS_VERT): each eye's depth hides it
        dropMats.length = 0;
        drops.traverse((o) => o.material && dropMats.push(o.material));
        for (const m of dropMats) m.depthTest = true;
        uniforms.uFvEye.value = 1;
        // no lens: what goes through its formula comes out as it went in
        uniforms.uLensK.value = 1e-6;
        uniforms.uPrevVP.value.set(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        shadowsDue = true;
        vrFrame = metered = since = 0;
      },
      warm: (target) => {
        renderer.toneMapping = THREE.CustomToneMapping;
        renderer.setRenderTarget(target);
        return Promise.all([renderer.compileAsync(scene, camera), renderer.compileAsync(drops, camera)]);
      },
      // behind the first frame, into one pixel of the headset's picture:
      // everything off it once (the eyes' depth and air, the mirror with the
      // shadows, the metering), then the yard with nothing left out by its
      // view, then the rain
      prime: (i, target, kit, view) => {
        if (i === 0) {
          lensLike(bothCam, view.both, VR_NEAR, FAR);
          sizeAir(...view.size);
          sizeMirror(view.size[1]);
          renderer.shadowMap.needsUpdate = true;
          drawMirror();
          forEyes(...view.size);
          meter();
          for (let e = 0; e < 2; e++) {
            lensLike(eyeCam, view.eyes[e] ?? view.camera, VR_NEAR, FAR);
            drawDepth(eyeCam);
            post.airFor(eyeCam, depthRT.depthTexture, airRaw, air[e], 0);
          }
          shadowsDue = false;
          renderer.setRenderTarget(target);
          return true;
        }
        lensLike(eyeCam, view.eyes[0] ?? view.camera, VR_NEAR, FAR);
        if (i === 1) {
          const culled = [];
          scene.traverse((o) => o.frustumCulled && (culled.push(o), (o.frustumCulled = false)));
          uniforms.tFvAir.value = air[0].texture;
          renderer.render(scene, eyeCam);
          for (const o of culled) o.frustumCulled = true;
          return true;
        }
        renderer.render(drops, eyeCam);
        return false;
      },
      update: (dt, view) => {
        vrFrame++;
        skelFrame++;
        since += dt;
        const h = view.head;
        // the page's camera stands where the head is: the floods' ranking,
        // the boxes drawn in full and the sound go by it
        camera.position.copy(h);
        camera.quaternion.copy(view.quaternion);
        camera.updateMatrixWorld();
        const T = performance.now() / 1000;
        uniforms.uTime.value = T;
        // how fast the visitor goes, for the footsteps
        const moved = Math.hypot(h.x - lastX, h.z - lastZ);
        lastX = h.x;
        lastZ = h.z;
        if (dt > 0 && vrFrame > 1) speed += (Math.min(6, moved / dt) - speed) * (1 - Math.exp(-dt / 0.35));
        stride += dt * 1.85 * Math.PI * 2 * Math.min(1, speed / 1.2);
        if (lights.update(h)) shadowsDue = true;
        // the boxes near the head drawn in full (yard.js): a changed set sends
        // its instance buffers with the first draw of the yard below
        const boxesMoved = world.yard.update(h, yardArgs);
        // lightning, softer than on a screen: it fills all of a headset's
        // view (and none for those who asked for reduced motion)
        world.lightning.at(T, flash);
        const fl = reducedMotion ? 0 : flash.v * 0.6 * storm;
        uniforms.uFlash.value = fl;
        uniforms.uFlashDir.value.copy(flash.dir);
        lights.flash.intensity = fl * 1.4;
        world.rain.update(h);
        world.splash.update(h);
        if (world.sound.started) {
          sound.gust = player.gustAt(T);
          sound.speed = speed;
          sound.stepPhase = stride;
          // open ground (apron, quay) gets the full wind; the stacks shelter you
          sound.openness = h.z < -32 ? 1 : Math.abs(h.x) < 6 ? 0.7 : 0.35;
          world.sound.update(T, sound);
        }
        // once for both eyes: the ground's mirror, and the shadows when due
        lensLike(bothCam, view.both, VR_NEAR, FAR);
        const [w, hh] = view.size;
        sizeMirror(hh);
        renderer.shadowMap.needsUpdate = shadowsDue;
        if (!lever.mirror) drawMirror();
        else if (shadowsDue) drawShadows();
        shadowsDue = false;
        forEyes(w, hh);
        post.vol.uniforms.uSteps.value = Math.round(8 + 8 * level);
        sizeAir(w, hh);
        if (vrFrame - metered >= METER_EVERY || vrFrame === 1) {
          metered = vrFrame;
          meter();
          readBack();
          uniforms.uTarget.value.set(w, hh);
        }
        // the air in front of each eye (none at the lightest level)
        state.air = level > 0.2 && !lever.air;
        if (state.air) {
          for (let i = 0; i < 2 && i < view.eyes.length; i++) {
            lensLike(eyeCam, view.eyes[i], VR_NEAR, FAR);
            drawDepth(eyeCam);
            post.airFor(eyeCam, depthRT.depthTexture, airRaw, air[i], vrFrame);
          }
        } else if (boxesMoved && lever.mirror) {
          // the mirror and the eyes' depth draw the yard whole (it is never
          // culled): with neither, its moved boxes go up here, not in an eye
          drawDepth(bothCam);
        }
        // the dome's blur on drops passing close is the camera's: a little of it
        uniforms.uFvNear.value = 0.3 * level;
      },
      // an eye only draws: its target and viewport are set; nothing is
      // cleared, set or uploaded here
      drawEye: (cam, _, i) => {
        uniforms.tFvAir.value = state.air && air[i] ? air[i].texture : NO_AIR;
        lensLike(eyeCam, cam, VR_NEAR, FAR);
        renderer.render(scene, eyeCam);
        renderer.render(drops, eyeCam);
      },
      end: (view) => {
        state.presenting = false;
        renderer.toneMapping = saved.toneMapping;
        renderer.toneMappingExposure = saved.exposure;
        uniforms.uLensK.value = saved.lensK;
        uniforms.uLensA.value = saved.lensA;
        uniforms.uFvEye.value = 0;
        uniforms.uFvNear.value = 1;
        uniforms.uFvLite.value = 0;
        uniforms.tFvAir.value = NO_AIR;
        post.vol.uniforms.uSteps.value = saved.steps;
        for (const m of dropMats) m.depthTest = false;
        for (const m of world.rain.meshes) m.visible = true;
        mirror.rt.setSize(...saved.mirror);
        const head = view?.head ?? camera.position;
        ctx.leave(head.x, head.z, view?.yaw ?? player.yaw);
      },
    };
  };

  const entry = addVrEntry({
    mount: ctx.mount,
    className: "pause",
    adapter,
    card: {
      title: "Walk the yard in VR",
      text: "Look around with your head. Walk with a gamepad's left stick and turn with the right, or pinch, hold and point where to walk.",
    },
  });
  // test hook (left out of a download package): the adapter's state and sizes, to walk it without a headset
  if (globalThis.SKILLBAY_XR_HOOKS !== false) window.__FV_VR__ = { entry, state, sizes: () => ({ air: [aw, ah], mirror: [mirror.rt.width, mirror.rt.height], hidden: hidden.length }), exposure: () => renderer.toneMappingExposure };
  return state;
}
