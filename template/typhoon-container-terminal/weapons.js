// The arsenal. The AR-15 (rifle.js) is the rifle the game began with; the
// rest come from assets/weapons/<id>.glb, made by scripts/weapons/bake.mjs
// from the packs in CREDITS.md: each one already in weapon space (metres, the
// bore on the z axis, the muzzle toward -z, +y up, +x the ejection side, the
// origin at the trigger on the bore's height), split into its moving parts
// (body, mag, slide or bolt) with its points in the scene's extras.
//
// Iron sights. A gun without an optic is aimed down its own iron sights, and
// they are drawn here as the real gun's are (the models' own are a block of a
// few triangles with no notch or hole to look through): the rear aperture or
// notch and the front post, each where the model has its sight's base, the
// sight line through them parallel to the bore. Dots and tritium where the
// real sights have them.
import * as THREE from "three";
import { gltfLoader, ocularMaterial } from "./rifle.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);

/**
 * Each weapon. kind: rifle | pistol | shotgun. fire: auto | semi | burst.
 * rpm: rounds a minute; dmg: torso, head, limb; pellets: a shotgun's shot.
 * spread: the cone at the hip and at the sight (radians), recoil: the kick
 * (a share of the AR-15's), reload: seconds (tactical, from empty).
 * sights: the iron sights (see ironSights below; "model": the model's own, where it
 * has a real aperture to look through), sightLine: [rear, front] through those;
 * relief: the eye behind the rear sight; fpScale: its size in the hands (viewmodel.js).
 */
// trig: [y, z, under] (weapon space): where the trigger finger's pad goes (its middle, behind the
// blade, half way down it) and the guard bar's underside (the middle finger goes under it).
export const WEAPONS = [
  {
    id: "ar15", name: "AR-15 SPR", slot: "primary", kind: "rifle", fire: "auto", rpm: 630, mag: 30, reserve: 150,
    dmg: [34, 100, 20], range: 160, spread: [0.032, 0.0045], recoil: 1, sound: { kind: "suppressed" }, caliber: "5.56",
  },
  {
    id: "ak47", name: "AK-47", slot: "primary", kind: "rifle", fire: "auto", rpm: 600, mag: 30, reserve: 150,
    dmg: [40, 110, 24], range: 150, spread: [0.036, 0.006], recoil: 1.45, sound: { kind: "rifle", pitch: 0.82, body: 1.25 }, caliber: "7.62",
    // the notch at the back of the model's own tangent leaf (its block left out), the model's own post in its hood
    sights: { rear: "notch", front: "model" }, sightLine: [[0, 0.0727, -0.118], [0, 0.0586, -0.493]],
    trig: [-0.072, 0.0175, -0.094],
  },
  {
    id: "m4a1", name: "M4A1", slot: "primary", kind: "rifle", fire: "auto", rpm: 800, mag: 30, reserve: 180,
    dmg: [32, 96, 19], range: 150, spread: [0.032, 0.0045], recoil: 1.05, sound: { kind: "rifle", pitch: 1.05, body: 1 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.124, 0.036], [0, 0.1, -0.369]],
    trig: [-0.072, 0.0115, -0.098],
  },
  {
    id: "scarl", name: "FN SCAR-L", slot: "primary", kind: "rifle", fire: "auto", rpm: 625, mag: 30, reserve: 150,
    dmg: [35, 100, 21], range: 160, spread: [0.03, 0.0042], recoil: 1.0, sound: { kind: "rifle", pitch: 1.0, body: 1.05 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.1226, 0.07], [0, 0.1167, -0.333]],
    trig: [-0.089, 0.0115, -0.112],
  },
  {
    id: "m14", name: "M14 EBR", slot: "primary", kind: "rifle", fire: "semi", rpm: 700, mag: 20, reserve: 100,
    dmg: [58, 150, 36], range: 220, spread: [0.034, 0.0025], recoil: 1.9, sound: { kind: "rifle", pitch: 0.78, body: 1.45 }, caliber: "7.62",
    // the aperture on the model's rear drum (its own blade is left out), the model's own post between its ears
    sights: { rear: "aperture", front: "model" }, sightLine: [[0, 0.0875, -0.039], [0, 0.0419, -0.678]],
    trig: [-0.068, 0.01, -0.091],
  },
  {
    id: "m1014", name: "M1014", slot: "primary", kind: "shotgun", fire: "semi", rpm: 240, mag: 7, reserve: 42,
    dmg: [16, 30, 10], pellets: 9, range: 45, spread: [0.06, 0.04], choke: 0.045, recoil: 2.6, sound: { kind: "shotgun", pitch: 0.7, body: 1.8 }, caliber: "12",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0345, 0.023], [0, 0.037, -0.58]], relief: 0.16,
    trig: [-0.08, 0.0085, -0.102],
  },
  {
    // "Rifle 1": a modern AK with a red dot on its rail, a rail handguard and a foregrip
    id: "rifle1", name: "AK Táctico", slot: "primary", kind: "rifle", fire: "auto", rpm: 650, mag: 30, reserve: 150,
    dmg: [40, 110, 24], range: 170, spread: [0.034, 0.0038], recoil: 1.35, sound: { kind: "rifle", pitch: 0.86, body: 1.2 }, caliber: "7.62",
    sights: { rear: "model", front: "model", dot: true }, sightLine: [[0, 0.1018, -0.0096], [0, 0.1018, -0.1036]], relief: 0.07,
    trig: [-0.0072, -0.022, -0.0255],
  },
  {
    // pump action: each shot racked by the left hand on the forend (viewmodel.js)
    id: "rem31", name: "Remington 31", slot: "primary", kind: "shotgun", fire: "semi", action: "pump", rpm: 72, mag: 4, reserve: 32,
    dmg: [17, 32, 11], pellets: 9, range: 42, spread: [0.06, 0.034], choke: 0.04, recoil: 2.8, sound: { kind: "shotgun", pitch: 0.66, body: 1.95 }, caliber: "12",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.032, -0.02], [0, 0.0145, -0.79]], relief: 0.19, fpScale: 1.0, carryZ: 0.14, hands: { L: [0, -0.025, -0.05] },
    trig: [-0.0615, -0.029, -0.078],
  },
  // ---- OBUR Games: rifles and a pump gun
  {
    id: "m16a2", name: "M16A2", slot: "primary", kind: "rifle", fire: "burst", rpm: 800, mag: 30, reserve: 180,
    dmg: [36, 105, 21], range: 200, spread: [0.032, 0.0035], recoil: 0.95, sound: { kind: "rifle", pitch: 1.04, body: 1.05 }, caliber: "5.56",
    // (the model's carry handle has no sight of its own: the A2's aperture on its rear, the model's post)
    sights: { rear: "aperture", front: "model" }, sightLine: [[0, 0.0955, 0.042], [0, 0.0815, -0.437]],
  },
  {
    id: "g36c", name: "HK G36C", slot: "primary", kind: "rifle", fire: "auto", rpm: 750, mag: 30, reserve: 180,
    dmg: [33, 98, 20], range: 140, spread: [0.032, 0.0045], recoil: 0.9, sound: { kind: "rifle", pitch: 1.08, body: 0.95 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.078, 0.06], [0, 0.0735, -0.235]], relief: 0.08,
  },
  {
    id: "g36k", name: "HK G36K", slot: "primary", kind: "rifle", fire: "auto", rpm: 750, mag: 30, reserve: 180,
    dmg: [34, 100, 20], range: 170, spread: [0.031, 0.004], recoil: 0.9, sound: { kind: "rifle", pitch: 1.06, body: 1.0 }, caliber: "5.56",
    // (the handle's own 3× optic: its eyepiece at the handle's rear)
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.06, 0.086], [0, 0.06, -0.2366]], relief: 0.07,
    scope: { mag: 3, ocular: [0, 0.06, 0.0855], r: 0.011 },
  },
  {
    id: "l85a2", name: "L85A2", slot: "primary", kind: "rifle", fire: "auto", rpm: 700, mag: 30, reserve: 180,
    dmg: [35, 100, 21], range: 180, spread: [0.03, 0.0035], recoil: 0.9, sound: { kind: "rifle", pitch: 1.02, body: 1.0 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.09, 0.172], [0, 0.0885, -0.153]], relief: 0.07, carryZ: -0.08,
    hands: { L: [0, 0.04, 0] },
  },
  {
    id: "aug", name: "Steyr AUG A3", slot: "primary", kind: "rifle", fire: "auto", rpm: 680, mag: 30, reserve: 180,
    dmg: [34, 100, 20], range: 180, spread: [0.03, 0.0035], recoil: 0.95, sound: { kind: "rifle", pitch: 1.02, body: 1.05 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0685, 0.127], [0, 0.0685, -0.07]], relief: 0.07, carryZ: -0.08,
    scope: { mag: 1.5, ocular: [0, 0.0685, 0.125], r: 0.0095 }, hands: { L: [0, 0.04, 0] },
  },
  {
    id: "sig556", name: "SIG 556", slot: "primary", kind: "rifle", fire: "auto", rpm: 700, mag: 30, reserve: 180,
    dmg: [35, 100, 21], range: 170, spread: [0.031, 0.004], recoil: 1.0, sound: { kind: "rifle", pitch: 1.0, body: 1.05 }, caliber: "5.56",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.058, 0.045], [0, 0.0555, -0.455]], relief: 0.13,
  },
  {
    id: "r870", name: "Remington 870", slot: "primary", kind: "shotgun", fire: "semi", action: "pump", rpm: 75, mag: 6, reserve: 36,
    dmg: [17, 32, 11], pellets: 9, range: 44, spread: [0.06, 0.035], choke: 0.04, recoil: 2.7, sound: { kind: "shotgun", pitch: 0.68, body: 1.9 }, caliber: "12",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.017, -0.08], [0, 0.0165, -0.741]], relief: 0.19, carryZ: 0.1,
  },
  {
    id: "maverick", name: "Mossberg Maverick 88", slot: "primary", kind: "shotgun", fire: "semi", action: "pump", rpm: 70, mag: 6, reserve: 36,
    dmg: [17, 32, 11], pellets: 9, range: 40, spread: [0.065, 0.04], choke: 0.045, recoil: 2.9, sound: { kind: "shotgun", pitch: 0.72, body: 1.8 }, caliber: "12",
    // (a pistol grip, no stock: held out below the eye, aimed over the hand down the rib to the bead)
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.05, 0.02], [0, 0.0115, -0.606]], relief: 0.22, carryZ: 0.1,
  },
  // ---- OBUR Games: marksman rifles, scoped (the SVD and SR-25 models have none: one is mounted)
  {
    id: "svd", name: "SVD Dragunov", slot: "primary", kind: "rifle", fire: "semi", rpm: 300, mag: 10, reserve: 50,
    dmg: [78, 210, 46], range: 420, spread: [0.05, 0.0007], recoil: 2.0, sound: { kind: "rifle", pitch: 0.78, body: 1.55 }, caliber: "7.62",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.074, 0.062], [0, 0.074, -0.3]], relief: 0.075, carryZ: 0.06,
    scope: { mag: 4, ocular: [0, 0.074, 0.058], r: 0.0115, tube: { to: -0.31, R: [0.0185, 0.0125, 0.0175], rings: [-0.03, -0.16], base: 0.024 } },
  },
  {
    id: "sr25", name: "SR-25", slot: "primary", kind: "rifle", fire: "semi", rpm: 360, mag: 20, reserve: 80,
    dmg: [70, 190, 42], range: 400, spread: [0.048, 0.0008], recoil: 1.75, sound: { kind: "rifle", pitch: 0.82, body: 1.45 }, caliber: "7.62",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.07, 0.062], [0, 0.07, -0.27]], relief: 0.075,
    scope: { mag: 4, ocular: [0, 0.07, 0.058], r: 0.012, tube: { to: -0.275, R: [0.019, 0.0127, 0.0225], rings: [-0.0, -0.13], base: 0.038 } },
  },
  {
    id: "m82", name: "Barrett M82A1", slot: "primary", kind: "rifle", fire: "semi", rpm: 110, mag: 10, reserve: 30,
    dmg: [150, 420, 110], range: 600, spread: [0.07, 0.0006], recoil: 3.4, sound: { kind: "rifle", pitch: 0.58, body: 2.3 }, caliber: ".50",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.074, 0.064], [0, 0.074, -0.344]], relief: 0.08, carryZ: 0.08,
    scope: { mag: 6, ocular: [0, 0.074, 0.0625], r: 0.0165 },
  },
  // ---- OBUR Games: submachine guns (the model's own sights; the trigger found on the metal)
  {
    id: "uzi", name: "Uzi", slot: "primary", kind: "rifle", fire: "auto", rpm: 600, mag: 32, reserve: 160,
    dmg: [26, 75, 16], range: 60, spread: [0.038, 0.007], recoil: 0.75, sound: { kind: "pistol", pitch: 0.95, body: 1.05 }, caliber: "9",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.049, 0.172], [0, 0.0455, -0.141]], relief: 0.1,
  },
  {
    id: "mp5", name: "HK MP5", slot: "primary", kind: "rifle", fire: "auto", rpm: 800, mag: 30, reserve: 180,
    dmg: [27, 78, 17], range: 70, spread: [0.034, 0.005], recoil: 0.7, sound: { kind: "pistol", pitch: 1.0, body: 1.0 }, caliber: "9",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0605, 0.068], [0, 0.0575, -0.302]], relief: 0.06,
  },
  {
    id: "ump45", name: "HK UMP45", slot: "primary", kind: "rifle", fire: "auto", rpm: 600, mag: 25, reserve: 150,
    dmg: [33, 95, 20], range: 65, spread: [0.035, 0.0055], recoil: 0.85, sound: { kind: "pistol", pitch: 0.85, body: 1.2 }, caliber: ".45",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0653, 0.0746], [0, 0.0653, -0.2725]], relief: 0.08,
  },
  {
    id: "vector", name: "KRISS Vector", slot: "primary", kind: "rifle", fire: "auto", rpm: 1100, mag: 25, reserve: 150,
    dmg: [30, 88, 18], range: 60, spread: [0.036, 0.0055], recoil: 0.6, sound: { kind: "pistol", pitch: 0.9, body: 1.15 }, caliber: ".45",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.082, 0.004], [0, 0.0815, -0.23]], relief: 0.08,
  },
  {
    id: "evo", name: "CZ Scorpion EVO 3", slot: "primary", kind: "rifle", fire: "auto", rpm: 1150, mag: 30, reserve: 180,
    dmg: [26, 76, 16], range: 60, spread: [0.036, 0.0055], recoil: 0.65, sound: { kind: "pistol", pitch: 1.05, body: 0.95 }, caliber: "9",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0775, 0.06], [0, 0.0765, -0.172]], relief: 0.08,
  },
  {
    id: "g18", name: "Glock 18", slot: "secondary", kind: "pistol", fire: "auto", rpm: 1100, mag: 19, reserve: 95,
    dmg: [24, 70, 15], range: 70, spread: [0.04, 0.007], recoil: 0.7, sound: { kind: "pistol", pitch: 1.15, body: 0.8 }, magSlant: 17, caliber: "9",
    sights: { rear: "glock", front: "dot" },
    trig: [-0.055, 0.0145, -0.073],
  },
  {
    id: "m9", name: "Beretta M9", slot: "secondary", kind: "pistol", fire: "semi", rpm: 450, mag: 15, reserve: 90,
    dmg: [30, 90, 18], range: 70, spread: [0.035, 0.005], recoil: 0.75, sound: { kind: "pistol", pitch: 1.05, body: 0.9 }, magSlant: 15, caliber: "9",
    sights: { rear: "3dot", front: "dot" },
    trig: [-0.045, 0.011, -0.064],
  },
  {
    id: "deagle", name: "Desert Eagle", slot: "secondary", kind: "pistol", fire: "semi", rpm: 200, mag: 7, reserve: 42,
    dmg: [62, 160, 38], range: 90, spread: [0.045, 0.006], recoil: 2.2, sound: { kind: "pistol", pitch: 0.7, body: 1.6 }, magSlant: 8, caliber: "50",
    sights: { rear: "square", front: "post" },
    trig: [-0.066, 0.0145, -0.089],
  },
  // ---- OBUR Games: pistols
  {
    id: "b93r", name: "Beretta 93R", slot: "secondary", kind: "pistol", fire: "burst", rpm: 1100, mag: 20, reserve: 100,
    dmg: [28, 85, 17], range: 65, spread: [0.04, 0.0065], recoil: 0.8, sound: { kind: "pistol", pitch: 1.08, body: 0.85 }, magSlant: 15, caliber: "9",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0084, 0.038], [0, 0.0084, -0.0865]], relief: 0.45,
  },
  {
    id: "tti", name: "TTI Combat Master", slot: "secondary", kind: "pistol", fire: "semi", rpm: 500, mag: 17, reserve: 102,
    dmg: [30, 92, 18], range: 75, spread: [0.032, 0.0045], recoil: 0.7, sound: { kind: "pistol", pitch: 1.1, body: 0.85 }, magSlant: 17, caliber: "9",
    sights: { rear: "model", front: "model" }, sightLine: [[0, 0.0231, 0.0517], [0, 0.0192, -0.0882]], relief: 0.45,
  },
];
export const WEAPON = Object.fromEntries(WEAPONS.map((w) => [w.id, w]));
export const PRIMARIES = WEAPONS.filter((w) => w.slot === "primary").map((w) => w.id);
export const SECONDARIES = WEAPONS.filter((w) => w.slot === "secondary").map((w) => w.id);

// ---------------------------------------------------------------- loading
const PROTOS = new Map();
/** Load the baked guns (the AR-15 is rifle.js's). */
export async function loadWeapons(ids = WEAPONS.map((w) => w.id), base = "./assets/weapons/") {
  await Promise.all(
    ids.filter((id) => id !== "ar15" && !PROTOS.has(id)).map(async (id) => {
      const gltf = await gltfLoader.loadAsync(base + id + ".glb");
      const root = gltf.scene.getObjectByName("gun");
      const ex = root.userData;
      const parts = {};
      // (each mesh with its place under the gun's root: the part's node and the mesh's own
      // de-quantizing scale and offset)
      root.updateMatrixWorld(true);
      const toRoot = root.matrixWorld.clone().invert();
      for (const node of root.children) {
        const meshes = [];
        node.traverse((o) => o.isMesh && meshes.push(o));
        parts[node.name] = meshes.map((m) => ({ geo: m.geometry, mat: m.material, at: toRoot.clone().multiply(m.matrixWorld) }));
      }
      const P = {};
      for (const [k, v] of Object.entries(ex.points || {})) P[k] = Array.isArray(v) ? V(...v) : v;
      // where a model's own sights are kept, the line through their aperture and post
      const sl = WEAPON[id].sightLine;
      if (sl) (P.rear = V(...sl[0])), (P.front = V(...sl[1]));
      // the magazine's centre and top (a dropped one turns about its centre)
      const box = new THREE.Box3();
      for (const p of parts.mag || []) {
        p.geo.computeBoundingBox();
        box.union(p.geo.boundingBox.clone().applyMatrix4(p.at));
      }
      PROTOS.set(id, { id, parts, P, magCenter: box.isEmpty() ? V(0, -0.1, 0) : box.getCenter(V(0, 0, 0)), magBox: box });
    }),
  );
}
export const weaponProto = (id) => PROTOS.get(id);
export const weaponLoaded = (id) => id === "ar15" || PROTOS.has(id);

// ---------------------------------------------------------------- iron sights
const SIGHT_MATS = new Map();
function sightMats(mats) {
  if (SIGHT_MATS.has(mats)) return SIGHT_MATS.get(mats);
  // blued or parkerized steel: dark, with a sheen that shows the edges
  const steel = new THREE.MeshStandardMaterial({ color: 0x2a2b2e, metalness: 0.6, roughness: 0.46 });
  const white = new THREE.MeshStandardMaterial({ color: 0xe8e8e2, metalness: 0, roughness: 0.5, emissive: 0x2a2a28 });
  const trit = new THREE.MeshStandardMaterial({ color: 0x9cff6a, metalness: 0, roughness: 0.35, emissive: 0x58ff30, emissiveIntensity: 1.2 });
  const dot = new THREE.MeshBasicMaterial({ color: 0xff2a1a, toneMapped: false });
  const m = { steel: mats?.adopt ? mats.adopt(steel) : steel, white, trit, dot };
  SIGHT_MATS.set(mats, m);
  return m;
}
const boxG = (w, h, d, x, y, z) => new THREE.BoxGeometry(w, h, d).translate(x, y, z);
/** A plate in the x-y plane with a round hole: an aperture. r the hole's radius, R the plate's outer radius. */
function apertureG(r, R, depth) {
  const s = new THREE.Shape();
  s.absarc(0, 0, R, 0, Math.PI * 2, false);
  const h = new THREE.Path();
  h.absarc(0, 0, r, 0, Math.PI * 2, true);
  s.holes.push(h);
  return new THREE.ExtrudeGeometry(s, { depth, bevelEnabled: false, curveSegments: 28 }).translate(0, 0, -depth / 2);
}
/** A blade with a notch cut in its top: U (round bottom) or square. w the blade, nw the notch's width, nd its depth. */
function notchG(w, h, nw, nd, depth, round) {
  const s = new THREE.Shape();
  s.moveTo(-w / 2, -h);
  s.lineTo(w / 2, -h);
  s.lineTo(w / 2, 0);
  s.lineTo(nw / 2, 0);
  if (round) {
    s.lineTo(nw / 2, -nd + nw / 2);
    s.absarc(0, -nd + nw / 2, nw / 2, 0, Math.PI, true);
  } else {
    s.lineTo(nw / 2, -nd);
    s.lineTo(-nw / 2, -nd);
  }
  s.lineTo(-nw / 2, 0);
  s.lineTo(-w / 2, 0);
  s.lineTo(-w / 2, -h);
  return new THREE.ExtrudeGeometry(s, { depth, bevelEnabled: false, curveSegments: 10 }).translate(0, 0, -depth / 2);
}
/** The outline of a notch, as a white line painted round it on the blade's back (a Glock's U). */
function notchOutlineG(nw, nd, t, round) {
  const s = new THREE.Shape();
  const o = nw / 2 + t;
  s.moveTo(-o, 0);
  s.lineTo(-o, -nd - t + (round ? nw / 2 : 0));
  if (round) s.absarc(0, -nd + nw / 2, o, Math.PI, 0, false);
  else s.lineTo(o, -nd - t);
  s.lineTo(o, 0);
  s.lineTo(nw / 2, 0);
  if (round) {
    s.lineTo(nw / 2, -nd + nw / 2);
    s.absarc(0, -nd + nw / 2, nw / 2, 0, Math.PI, true);
  } else {
    s.lineTo(nw / 2, -nd);
    s.lineTo(-nw / 2, -nd);
  }
  s.lineTo(-nw / 2, 0);
  s.lineTo(-o, 0);
  return new THREE.ShapeGeometry(s, 10);
}
const dotG = (r) => new THREE.CircleGeometry(r, 16);

/**
 * The sights for a weapon, in its space: rear and front placed so that the
 * sight line (the aperture's centre, or the notch's top, to the post's tip)
 * runs through def.points.rear and .front. Returns a group whose userData.eye
 * is where the eye goes (on the line, behind the rear sight) and
 * userData.hide lists the boxes of the model's own sights to leave out.
 */
export function ironSights(def, P, mats, top = () => null) {
  const M = sightMats(mats);
  const g = new THREE.Group();
  g.name = "sights";
  const add = (geo, mat, name) => {
    const m = new THREE.Mesh(geo, mat);
    m.name = name;
    g.add(m);
    return m;
  };
  const S = def.sights, rear = P.rear, front = P.front;
  const pistol = def.kind === "pistol";
  // ---- rear ("model": the model's own, kept)
  if (S.rear === "model") {
  } else if (S.rear === "aperture" || S.rear === "ghost") {
    const ghost = S.rear === "ghost";
    const r = ghost ? 0.0032 : 0.0021, R = ghost ? 0.0052 : 0.0058;
    const ap = add(apertureG(r, R, ghost ? 0.0022 : 0.0035), M.steel, "rearAperture");
    ap.position.copy(rear);
    // the post the aperture stands on, down to the receiver (into it a little: no gap)
    const st = top(rear.x, rear.z), sy = Math.min(st != null && st > rear.y - R - 0.02 ? st : rear.y - R - 0.012, rear.y - R) - 0.002, sh = rear.y - R + 0.001 - sy;
    add(boxG(0.0055, sh, 0.0032, rear.x, sy + sh / 2, rear.z), M.steel, "rearStem");
    // protective ears either side
    for (const sx of [-1, 1]) add(boxG(0.0022, 0.016, 0.006, rear.x + sx * (R + 0.0032), rear.y - 0.002, rear.z), M.steel, "rearEar");
  } else {
    const round = S.rear === "glock" || S.rear === "notch";
    const nw = pistol ? 0.0036 : 0.0026, nd = pistol ? 0.0028 : 0.0024;
    const w = pistol ? 0.019 : 0.016, h = pistol ? 0.0055 : 0.006;
    // the blade down to the slide or receiver under it (into it a little: no gap)
    const base = top(rear.x, rear.z);
    const gap = base == null ? Infinity : rear.y - base;
    const hh = gap > h + 0.008 ? h : Math.max(h, gap + 0.0015); // (far below: it stands on something else, a leaf)
    const blade = add(notchG(w, hh, nw, nd, 0.004, round), M.steel, "rearNotch");
    blade.position.copy(rear);
    if (S.rear === "glock") {
      const o = add(notchOutlineG(nw, nd, 0.0011, true), M.white, "rearOutline");
      o.position.copy(rear).add(V(0, 0, 0.00205));
    } else if (S.rear === "3dot") {
      for (const sx of [-1, 1]) {
        const d = add(dotG(0.0012), M.white, "rearDot");
        d.position.copy(rear).add(V(sx * (nw / 2 + 0.0026), -nd + 0.0006, 0.00205));
      }
    }
  }
  // ---- front: the post's tip is P.front
  if (S.dot) {
    // a red dot sight: the dot where the model's emitter shows it, lit, seen down the tube
    const dot = add(dotG(0.0011), M.dot, "redDot");
    dot.position.copy(P.dot ?? rear.clone().lerp(front, 0.5));
    dot.position.z -= 0.0005;
  }
  if (S.front === "model") {
    g.userData.eye = rear.clone();
    return g;
  }
  // the post above its base, down to what it stands on
  const fb = top(front.x, front.z);
  const fh0 = pistol ? 0.0055 : 0.009, fh = fb == null || front.y - fb > fh0 + 0.012 ? fh0 : Math.max(0.003, front.y - fb + 0.0015);
  const fw = pistol ? 0.0032 : S.front === "post-tritium" ? 0.003 : 0.0022;
  add(boxG(fw, fh, pistol ? 0.006 : 0.0025, front.x, front.y - fh / 2, front.z), M.steel, "frontPost");
  if (S.front === "dot" || S.front === "post-tritium") {
    const d = add(dotG(S.front === "dot" ? 0.0011 : 0.0009), S.front === "dot" ? M.white : M.trit, "frontDot");
    d.position.set(front.x, front.y - (S.front === "dot" ? 0.0016 : 0.0014), front.z + (pistol ? 0.00305 : 0.0013));
  }
  if (S.front === "post-ears" || S.front === "post-tritium") {
    for (const sx of [-1, 1]) add(boxG(0.0022, 0.013, 0.007, front.x + sx * 0.0068, front.y - 0.004, front.z), M.steel, "frontEar");
  }
  if (S.front === "hooded") {
    // the AK's: a hood round the post, open at the top
    const hood = add(apertureG(0.0068, 0.0078, 0.012), M.steel, "frontHood");
    hood.position.set(front.x, front.y - 0.0012, front.z);
  }
  g.userData.eye = rear.clone();
  return g;
}

// ---------------------------------------------------------------- a gun
/**
 * A gun for the hands or the soldiers: a group in weapon space whose userData
 * has muzzle and eject (points), mag (a part that comes out), slide (a
 * pistol's slide or a rifle's bolt handle: back by travel at each shot),
 * trigger, round (the next round; there is none drawn on these models: an
 * empty object), sights, and P (the points).
 */
/**
 * A riflescope for a gun whose model has none: eyepiece bell, tube and objective bell turned
 * about the sight's axis (ocular at the back, toward -z), on two rings down to the gun's top.
 * tube: { to (the objective's front z), R: [eyepiece, tube, objective] radii, rings: [z, z], base (y) }.
 */
function scopeTube(S, mats) {
  const T = S.tube, [x, y, z0] = S.ocular, L = z0 + 0.004 - T.to, [rE, rT, rO] = T.R;
  const prof = [
    [rE * 0.82, 0], [rE, 0.002], [rE, 0.045], [rT * 1.08, 0.075], [rT, 0.085],
    [rT, L - 0.1], [rO * 0.9, L - 0.07], [rO, L - 0.055], [rO, L - 0.002], [rO * 0.86, L],
  ].map(([r, t]) => new THREE.Vector2(r, t));
  const lathe = new THREE.LatheGeometry(prof, 28).rotateX(-Math.PI / 2).translate(x, y, z0 + 0.004);
  const m = new THREE.MeshStandardMaterial({ name: "scopeBody", color: 0x17181a, roughness: 0.42, metalness: 0.55, side: THREE.DoubleSide });
  const mat = mats?.adopt ? mats.adopt(m) : m;
  const out = new THREE.Group();
  out.name = "scope";
  out.add(new THREE.Mesh(lathe, mat));
  // the objective's glass: dark, a little blue
  const gm = new THREE.MeshStandardMaterial({ name: "scopeGlass", color: 0x0b1420, roughness: 0.08, metalness: 0.9 });
  const glass = new THREE.Mesh(new THREE.CircleGeometry(rO * 0.86, 24), mats?.adopt ? mats.adopt(gm) : gm);
  glass.position.set(x, y, T.to + 0.004);
  glass.rotation.y = Math.PI;
  out.add(glass);
  // the rings and their bases
  for (const rz of T.rings) {
    const h = y - rT - T.base + 0.002;
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(rT + 0.0035, rT + 0.0035, 0.014, 20).rotateX(Math.PI / 2), mat);
    ring.position.set(x, y, rz);
    const foot = new THREE.Mesh(new THREE.BoxGeometry(0.016, h, 0.018), mat);
    foot.position.set(x, T.base + h / 2 - 0.002, rz);
    out.add(ring, foot);
  }
  return out;
}

export function createGun(id, mats, { shadows = false, sights = true } = {}) {
  const def = WEAPON[id], pr = PROTOS.get(id);
  if (!pr) throw new Error("weapon not loaded: " + id);
  const g = new THREE.Group();
  g.name = id;
  const P = pr.P;
  const pivot = (name, at) => {
    const outer = new THREE.Group(), inner = new THREE.Group();
    outer.name = name;
    outer.position.copy(at);
    inner.position.copy(at).negate();
    outer.add(inner);
    g.add(outer);
    return { outer, inner };
  };
  const groups = { body: { outer: g, inner: g }, mag: pivot("mag", pr.magCenter), slide: pivot("slide", V(0, 0, 0)) };
  for (const [name, list] of Object.entries(pr.parts)) {
    const to = name === "mag" ? groups.mag : name === "slide" || name === "bolt" ? groups.slide : name === "oldSights" ? null : groups.body;
    if (!to) continue;
    for (const p of list) {
      // (a sight tube the eye looks down from inside: its walls seen from within too)
      if (def.doubleSide) p.mat.side = THREE.DoubleSide;
      const m = new THREE.Mesh(p.geo, mats?.adopt ? mats.adopt(p.mat) : p.mat);
      p.at.decompose(m.position, m.quaternion, m.scale);
      m.castShadow = shadows;
      to.inner.add(m);
    }
  }
  const at = (name, p, parent = g) => {
    const o = new THREE.Object3D();
    o.name = name;
    o.position.copy(p);
    parent.add(o);
    g.userData[name] = o;
    return o;
  };
  at("muzzle", P.muzzle);
  at("eject", P.eject);
  g.userData.mag = groups.mag.outer;
  g.userData.slide = groups.slide.outer;
  g.userData.trigger = new THREE.Object3D();
  g.userData.round = new THREE.Object3D();
  g.userData.P = P;
  g.userData.def = def;
  if (def.scope?.tube) g.add(scopeTube(def.scope, mats));
  if (def.scope) {
    // a telescopic sight: the eyepiece carries the reticle and, drawn first and writing depth,
    // hides the tube's insides at the sight (the world behind it is zoomed: viewmodel.js)
    const lens = ocularMaterial();
    lens.uniforms.uR.value = def.scope.r;
    const eye = new THREE.Mesh(new THREE.CircleGeometry(def.scope.r, 40), lens);
    eye.position.set(...def.scope.ocular);
    eye.renderOrder = -10;
    g.add(eye);
    g.userData.lens = lens;
  }
  if (sights && def.sights) {
    // the top of the gun under a point (gun units): where a sight's base stands
    g.updateMatrixWorld(true);
    const solid = [];
    g.traverse((o) => o.isMesh && solid.push(o));
    const rc = new THREE.Raycaster();
    rc.layers.enableAll();
    const top = (x, z) => {
      let best = null;
      for (const dx of [-0.002, 0, 0.002]) {
        rc.set(V(x + dx, 0.3, z), V(0, -1, 0));
        const h = rc.intersectObjects(solid, false)[0];
        if (h && h.point.y > (best ?? -1)) best = h.point.y;
      }
      return best;
    };
    const s = ironSights(def, P, mats, top);
    // a pistol's sights ride on its slide
    (def.kind === "pistol" ? groups.slide.outer : g).add(s);
    g.userData.sights = s;
  }
  return g;
}

/** A loose magazine of a weapon (its own mesh, centred), for a reload or a drop. */
export function createGunMagazine(id, mats) {
  const pr = PROTOS.get(id);
  const g = new THREE.Group();
  for (const p of pr.parts.mag || []) {
    const m = new THREE.Mesh(p.geo, mats?.adopt ? mats.adopt(p.mat) : p.mat);
    p.at.decompose(m.position, m.quaternion, m.scale);
    m.position.sub(pr.magCenter);
    g.add(m);
  }
  g.userData.round = new THREE.Object3D();
  return g;
}
