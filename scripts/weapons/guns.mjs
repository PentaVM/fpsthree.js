// The guns: where each comes from, how it sits in weapon space (lib.mjs) and
// what moves. Coordinates are metres in weapon space unless said otherwise:
// origin at the trigger on the bore's height, muzzle toward -z, +y up, +x the
// ejection side. Found against the ruler of the lookdev page (_guns.html).
//
// cfg.flip / rot / origin: the frame (lib.mjs weaponFrame; origin is in the
// frame before the shift). parts: per moving part, boxes its triangles'
// centres fall in. points: named spots the game uses. add: procedural pieces.
export const PACKS = {
  lpp: process.env.LPP || "template/_rawguns/lowpolypro.glb", // "Weapons Pack Lowpoly Pro" by 00amza, CC BY 4.0
  obur1: process.env.OBUR1 || "template/_rawguns/obur1.glb", // "Weapon Pack of 10/100 Part 1" by OBUR Games, CC BY 4.0
  obur2: process.env.OBUR2 || "template/_rawguns/obur2.glb", // "Weapon Pack of 10/100 Part 2" by OBUR Games, CC BY 4.0
  obur8: process.env.OBUR8 || "template/_rawguns/obur8.glb", // "Weapon Pack of 10/100 Part 8" by OBUR Games, CC BY 4.0
  rifle1: process.env.RIFLE1 || "template/_rawguns/rifle1.glb", // "FPS Guns 4K - Rifle 1" by Heart State Games, CC BY-ND 4.0
  rem31: process.env.REM31 || "template/_rawguns/remington31.glb", // "Shotgun Remington Model 31 in 3 types (Rigged)" by Black vizual, CC BY 4.0
};

const D2R = Math.PI / 180;
/** A box as an indexed primitive, centred at c, sides s (x, y, z), turned by q (THREE.Quaternion), all faces one uv. */
export function boxPrim(THREE, c, s, q, uv, mat) {
  const g = new THREE.BoxGeometry(s[0], s[1], s[2]);
  g.applyQuaternion(q);
  g.translate(c[0], c[1], c[2]);
  const n = g.attributes.position.count;
  const u = new Float32Array(n * 2);
  for (let i = 0; i < n; i++) (u[i * 2] = uv[0]), (u[i * 2 + 1] = uv[1]);
  return { pos: Float32Array.from(g.attributes.position.array), nrm: Float32Array.from(g.attributes.normal.array), uv: u, idx: Array.from(g.index.array), mat };
}
/** A flat disc facing +z (toward the shooter's eye when z is the bore), radius r, at c. */
export function discPrim(THREE, c, r, mat, facing = [0, 0, 1]) {
  const g = new THREE.CircleGeometry(r, 12);
  g.lookAt(new THREE.Vector3(...facing));
  g.translate(c[0], c[1], c[2]);
  const n = g.attributes.position.count;
  return { pos: Float32Array.from(g.attributes.position.array), nrm: Float32Array.from(g.attributes.normal.array), uv: new Float32Array(n * 2), idx: Array.from(g.index.array), mat };
}
export const SPECIAL = {
  white: { __special: { name: "sightWhite", color: [0.92, 0.92, 0.9, 1], metal: 0, rough: 0.45 } },
  tritium: { __special: { name: "sightTritium", color: [0.55, 1, 0.45, 1], metal: 0, rough: 0.4, emissive: [0.25, 0.9, 0.2] } },
};

/** A pistol magazine: the baseplate the model shows plus the body hidden in the grip, along the grip's slant. */
function pistolMag({ THREE, uvOf }, base, slant, len, w, depth) {
  const up = new THREE.Vector3(0, Math.cos(slant * D2R), -Math.sin(slant * D2R));
  const c = new THREE.Vector3(...base).addScaledVector(up, len / 2);
  const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), up);
  const { uv, mat } = uvOf(base);
  return { part: "mag", prim: boxPrim(THREE, c.toArray(), [w, len, depth], q, uv, mat) };
}

const tan = { classify: (h, s, v) => (s > 0.12 && h > 20 && h < 60 && v > 0.25 ? "polymer" : null) };
const box = (...b) => ({ box: b });

export const GUNS = [
  // ---------------------------------------------------------------- pistols
  {
    id: "g18",
    oldSights: [[[-0.02, 0.0165, 0.055], [0.02, 0.035, 0.075]], [[-0.02, 0.0165, -0.1], [0.02, 0.035, -0.085]]],
    pack: "lpp",
    node: "ThirdPersonG18",
    flip: [1, 0],
    rot: [0.14, 0, 0],
    origin: [0.002, 0.0247, -0.005],
    parts: {
      mag: box([[-0.05, -0.17, 0.04], [0.05, -0.148, 0.09]]),
      slide: box([[-0.05, -0.0105, -0.2], [0.05, 0.1, 0.081]]),
    },
    add: (k) => [pistolMag(k, [0, -0.151, 0.0648], 17, 0.13, 0.021, 0.03)],
    points: { muzzle: [0, 0, -0.104], eject: [0.01, 0.0113, -0.0037], rear: [0, 0.0213, 0.0648], front: [0, 0.019, -0.0934], grip: [0, -0.0893, 0.0516] },
  },
  {
    id: "m9",
    oldSights: [[[-0.02, 0.0135, 0.035], [0.02, 0.035, 0.056]], [[-0.02, 0.0085, -0.122], [0.02, 0.035, -0.105]]],
    pack: "lpp",
    node: "ThirdPersonM9",
    rot: [0.2, 0, 0],
    origin: [0.001, 0.0231, -0.0137],
    parts: {
      mag: box([[-0.05, -0.13, 0.035], [0.05, -0.11, 0.08]]),
      slide: box([[-0.05, -0.0085, -0.2], [0.05, 0.1, 0.075]]),
    },
    add: (k) => [pistolMag(k, [0, -0.113, 0.058], 15, 0.12, 0.021, 0.032)],
    points: { muzzle: [0, 0, -0.13], eject: [0.01, 0.0087, -0.0193], rear: [0, 0.0185, 0.0457], front: [0, 0.0126, -0.1143], grip: [0, -0.0654, 0.058] },
  },
  {
    id: "deagle",
    oldSights: [[[-0.02, 0.0205, 0.058], [0.02, 0.045, 0.08]], [[-0.02, 0.0205, -0.162], [0.02, 0.045, -0.145]]],
    pack: "lpp",
    node: "ThirdPersonDesertEagle",
    flip: [1, 1],
    rot: [0.34, 0, 0],
    origin: [0, 0.0331, -0.006],
    tex: { classes: { bright: { metal: 0.95, rough: 0.27 } } },
    parts: {
      mag: box([[-0.05, -0.18, 0.015], [0.05, -0.155, 0.1]]),
      slide: box([[-0.05, -0.033, -0.25], [0.05, 0.1, 0.11]]),
    },
    add: (k) => [pistolMag(k, [0, -0.158, 0.058], 8, 0.135, 0.024, 0.04)],
    points: { muzzle: [0, 0, -0.164], eject: [0.012, 0.0097, -0.036], rear: [0, 0.023, 0.068], front: [0, 0.0258, -0.153], grip: [0, -0.0966, 0.0448] },
  },
  // ---------------------------------------------------------------- rifles
  {
    id: "ak47",
    oldSights: [[[-0.012, 0.0668, -0.1225], [0.012, 0.08, -0.1145]]],
    pack: "lpp",
    node: "ThirdPersonAK47",
    flip: [0, 1],
    rot: [0.16, 0, 0],
    origin: [0.0008, 0.0102, 0.136],
    parts: { mag: box([[-0.045, -0.32, -0.2], [0.045, -0.045, -0.02]]) },
    points: { muzzle: [0, 0, -0.518], eject: [0.025, 0.007, -0.089], rear: [0, 0.0626, -0.163], front: [0, 0.0737, -0.491], grip: [0, -0.111, 0.0956], support: [0, -0.035, -0.229], butt: [0, -0.075, 0.345] },
  },
  {
    id: "m4a1",
    pack: "lpp",
    node: "ThirdPersonM4A1",
    flip: [1, 0],
    origin: [0.0029, -0.0171, 0.065],
    parts: { mag: box([[-0.035, -0.33, -0.13], [0.035, -0.095, -0.03]]) },
    points: { muzzle: [0, 0, -0.559], eject: [0.02, 0.0274, -0.0675], rear: [0, 0.112, 0.036], front: [0, 0.1, -0.369], grip: [0, -0.126, 0.0825], support: [0, -0.03, -0.2325], butt: [0, -0.02, 0.27] },
  },
  {
    id: "scarl",
    pack: "lpp",
    node: "ThirdPersonSCARL",
    rot: [0.055, 0, 0],
    origin: [0.0006, -0.012, 0.091],
    tex: tan,
    parts: {
      mag: box([[-0.035, -0.33, -0.135], [0.035, -0.086, -0.03]]),
      bolt: box([[0.015, -0.01, -0.172], [0.06, 0.02, -0.115]]),
    },
    points: { muzzle: [0, 0, -0.523], eject: [0.03, 0.0093, -0.07], rear: [0, 0.1137, 0.07], front: [0, 0.112, -0.333], grip: [0, -0.138, 0.07], support: [0, -0.035, -0.27], butt: [0, -0.05, 0.356], boltTravel: [0, 0, 0.075] },
  },
  {
    id: "m14",
    oldSights: [[[-0.012, 0.0815, -0.044], [0.012, 0.1, -0.034]]],
    pack: "lpp",
    node: "ThirdPersonM14",
    flip: [1, 0],
    origin: [-0.0006, -0.009, 0.2034],
    tex: tan,
    parts: {
      mag: box([[-0.04, -0.21, -0.185], [0.04, -0.04, -0.09]]),
      bolt: box([[0.008, 0.017, -0.104], [0.06, 0.053, -0.072]]),
    },
    points: { muzzle: [0, 0, -0.7665], eject: [0.015, 0.045, -0.135], rear: [0, 0.0937, -0.0376], front: [0, 0.048, -0.677], grip: [0, -0.102, 0.0744], support: [0, -0.055, -0.31], butt: [0, -0.032, 0.356], boltTravel: [0, 0, 0.09] },
  },
  // ---------------------------------------------------------------- shotguns
  {
    id: "m1014",
    pack: "lpp",
    node: "ThirdPersonM1014",
    flip: [1, 0],
    rot: [0.092, 0, 0],
    origin: [0, 0.023, 0.1004],
    parts: { bolt: box([[0.015, -0.014, -0.128], [0.06, 0.01, -0.097]]) },
    points: { muzzle: [0, 0, -0.6245], eject: [0.03, 0, -0.0967], rear: [0, 0.034, 0.023], front: [0, 0.042, -0.58], grip: [0, -0.1396, 0.093], support: [0, -0.0465, -0.2504], butt: [0, -0.14, 0.394], loadPort: [0, -0.065, -0.072], boltTravel: [0, 0, 0.07] },
  },
  // ---------------------------------------------------------------- Rifle 1 (a modern AK: red dot, rail handguard, foregrip)
  {
    id: "rifle1",
    pack: "rifle1",
    node: "Rifle_1",
    flip: [0, 0],
    origin: [0, -0.0204, 0.143],
    crease: false, // (its own normals: a 4K model, smoothed as it was made)
    maxTex: 2048,
    parts: {
      // the red dot's lenses are mirror-bright discs: left out, the tube is looked through
      oldSights: { nodes: ["Scope_Rear_Lens", "Scope_Front_Lens", "Scope_Pointer_Plane"] },
      // the rounds on top of the magazine go with it
      mag: { nodes: ["Magazine1", "Bullet"] },
      bolt: { nodes: ["Receiver_Bolt"] },
    },
    points: { muzzle: [0, 0, -0.5813], eject: [0.02, 0.035, -0.11], rear: [0, 0.1018, -0.0096], front: [0, 0.1018, -0.1036], grip: [0, -0.0377, 0.059], support: [0, -0.008, -0.205], butt: [0, -0.01, 0.305], boltTravel: [0, 0, 0.07], dot: [-0.0013, 0.1018, -0.052] },
  },
  // ---------------------------------------------------------------- Remington Model 31 (pump, bead sight)
  {
    id: "rem31",
    pack: "rem31",
    node: "remington_01_6",
    scale: 0.15701,
    flip: [0, 1],
    rot: [0.0571, -0.0006, 0],
    origin: [0.0002, 0.0261, 0.189],
    crease: false,
    maxTex: 2048,
    parts: {
      // the forend slides along the magazine tube (the barrel over it stays)
      bolt: (c, a, b, d) =>
        c.z > -0.525 && c.z < -0.3 && c.y < 0.016 && c.y > -0.07 && Math.abs(c.x) < 0.035 &&
        ![a, b, d].every((v) => Math.abs(v.x) < 0.0125 && v.y > -0.007),
    },
    points: { muzzle: [0, 0, -0.7994], eject: [0.025, 0, -0.131], rear: [0, 0.032, -0.02], front: [0, 0.0145, -0.79], grip: [0, -0.06, 0.071], support: [0, -0.03, -0.335], butt: [0, -0.07, 0.41], loadPort: [0, -0.055, -0.09], boltTravel: [0, 0, 0.085] },
  },

  // ---------------------------------------------------------------- OBUR Games packs (flat-shaded, their own colours)
  {
    id: "b93r",
    pack: "obur1",
    node: "Baretta_93_R",
    scale: 0.01686,
    flip: [0, 1],
    rot: [0.3917, -0.0039, 0],
    origin: [0.0004, 0.0361, 0.0074],
    crease: false,
    parts: {
      mag: box([[-0.05, -0.1369, 0.0309], [0.05, -0.0961, 0.0865]]),
      slide: box([[-0.05, -0.0133, -0.0933], [0.05, 0.1, 0.0773]]),
    },
    add: (k) => [pistolMag(k, [0, -0.0982, 0.0525], 15, 0.075, 0.021, 0.03)],
    points: { muzzle: [0, 0, -0.1159], eject: [0.012, 0.0022, -0.0108], rear: [0, 0.0084, 0.038], front: [0, 0.0084, -0.0865], grip: [0, -0.0701, 0.0445] },
  },
  {
    id: "tti",
    pack: "obur1",
    node: "Tarran_Tactical",
    scale: 0.016042,
    flip: [0, 1],
    rot: [0.3, -0.011, 0],
    origin: [0.001, 0.0135, -0.0128],
    crease: false,
    parts: {
      mag: box([[-0.05, -0.1176, 0.0517], [0.05, -0.0997, 0.1094]]),
      slide: box([[-0.05, -0.0109, -0.104], [0.05, 0.1, 0.0851]]),
    },
    add: (k) => [pistolMag(k, [0, -0.1015, 0.0806], 17, 0.08, 0.021, 0.03)],
    points: { muzzle: [0, 0, -0.1034], eject: [0.012, 0.0146, 0.0061], rear: [0, 0.0231, 0.0517], front: [0, 0.0192, -0.0882], grip: [0, -0.0669, 0.0711] },
  },
  {
    id: "uzi",
    pack: "obur1",
    node: "UZI",
    scale: 0.02531,
    flip: [0, 1],
    rot: [0.098, -0.012, 0],
    origin: [0.0016, 0.0101, -0.0462],
    crease: false,
    parts: {
      mag: box([[-0.05, -0.25, 0.0138], [0.05, -0.1207, 0.0635]]),
      bolt: box([[-0.04, 0.0254, -0.0765], [0.04, 0.0483, -0.049]]),
    },
    points: { muzzle: [0, 0, -0.2486], eject: [0.015, 0.0193, -0.0168], rear: [0, 0.0407, 0.1652], front: [0, 0.0384, -0.1392], grip: [0, -0.0856, 0.052], support: [0, -0.0282, -0.101], butt: [0, -0.0725, 0.3848], boltTravel: [0, 0, 0.05] },
  },
  {
    id: "mp5",
    pack: "obur2",
    node: "HK_MP5",
    scale: 0.026878,
    flip: [0, 1],
    rot: [0.0229, 0.0035, 0],
    origin: [0.0003, 0.0157, 0.0467],
    crease: false,
    parts: { mag: box([[-0.05, -0.2183, -0.1662], [0.05, -0.0537, -0.0642]]) },
    points: { muzzle: [0, 0, -0.3498], eject: [0.015, 0.0261, -0.0576], rear: [0, 0.0483, 0.0609], front: [0, 0.0475, -0.3012], grip: [0, -0.1097, 0.0724], support: [0, -0.029, -0.2057], butt: [0, -0.0397, 0.344] },
  },
  {
    id: "ump45",
    pack: "obur2",
    node: "UMP45",
    scale: 0.024478,
    flip: [0, 1],
    rot: [-0.0134, 0.0014, 0],
    origin: [0.0003, 0.0079, 0.0912],
    crease: false,
    parts: { mag: box([[-0.05, -0.2526, -0.1784], [0.05, -0.0401, -0.0811]]) },
    points: { muzzle: [0, 0, -0.3268], eject: [0.015, 0.0005, -0.0835], rear: [0, 0.0653, 0.0746], front: [0, 0.0653, -0.2725], grip: [0, -0.1009, 0.0641], support: [0, -0.0255, -0.2255], butt: [0, -0.032, 0.3544] },
  },
  {
    id: "vector",
    pack: "obur8",
    node: "KrissVector",
    scale: 0.021707,
    flip: [0, 1],
    rot: [0.0378, 0.0059, 0],
    origin: [-0.0003, 0.0126, 0.097],
    crease: false,
    parts: { mag: box([[-0.05, -0.2495, -0.144], [0.05, -0.107, -0.0285]]) },
    points: { muzzle: [0, 0, -0.315], eject: [0.015, 0.0325, -0.15], rear: [0, 0.0753, 0.0023], front: [0, 0.0753, -0.2302], grip: [0, -0.041, 0.0398], support: [0, -0.0635, -0.1237], butt: [0, -0.0598, 0.2865] },
  },
  {
    id: "m16a2",
    pack: "obur2",
    node: "Colt_M16A2",
    scale: 0.0262,
    flip: [0,  1],
    rot: [0.1028,  0.0095,  0],
    origin: [-0.0017,  0.0214,  0.2282],
    crease: false,
    parts: { mag: box([[-0.05,  -0.2339,  -0.1985],  [0.05,  -0.0896,  -0.0427]]) },
    points: { grip: [0,  -0.1185,  0.0762], support: [0,  -0.0285,  -0.2331], rear: [0,  0.0719,  0.0381], front: [0,  0.0777,  -0.4408], eject: [0.015,  0.0084,  -0.0715], butt: [0,  -0.0377,  0.4247], muzzle: [0,  0,  -0.5735] },
  },
  {
    id: "g36c",
    pack: "obur8",
    node: "G36C",
    scale: 0.021265,
    flip: [0,  1],
    rot: [0.0659,  -0.0024,  0],
    origin: [0.001,  0.0079,  0.0474],
    crease: false,
    parts: { mag: box([[-0.05,  -0.201,  -0.1588],  [0.05,  -0.0631,  -0.0543]]) },
    points: { grip: [0,  -0.084,  0.0627], support: [0,  -0.0213,  -0.2048], rear: [0,  0.0732,  0.046], front: [0,  0.0874,  -0.2508], eject: [0.015,  0.008,  -0.0794], butt: [0,  -0.0422,  0.3135], muzzle: [0,  0,  -0.3929] },
  },
  {
    id: "aug",
    pack: "obur2",
    node: "STEYR_AUG_A3",
    scale: 0.020988,
    flip: [0,  1],
    rot: [0.1042,  -0.0015,  0],
    origin: [0.0019,  0.0235,  0.0289],
    crease: false,
    parts: { oldSights: box([[-0.016, 0.054, 0.122], [0.016, 0.084, 0.135]], [[-0.0095, 0.06, -0.085], [0.0095, 0.081, -0.05]]), mag: box([[-0.05,  -0.2085,  0.1061],  [0.05,  -0.0608,  0.2169]]) },
    points: { grip: [0,  -0.0931,  0.06], support: [0,  -0.0793,  -0.1615], rear: [0,  0.073,  0.1292], front: [0,  0.073,  -0.0831], eject: [0.015,  0.0084,  0.1015], butt: [0,  -0.0516,  0.3784], muzzle: [0,  0,  -0.4061] },
  },
  {
    id: "sig556",
    pack: "obur2",
    node: "SIG556",
    scale: 0.023324,
    flip: [0,  1],
    rot: [0.0531,  0.0082,  0],
    origin: [-0.0025,  0.0108,  0.1801],
    crease: false,
    parts: { mag: box([[-0.05,  -0.2153,  -0.147],  [0.05,  -0.0574,  -0.049]]) },
    points: { grip: [0,  -0.1118,  0.0653], support: [0,  -0.0301,  -0.245], rear: [0,  0.0515,  0.0436], front: [0,  0.0624,  -0.4574], eject: [0.015,  0.008,  -0.0817], butt: [0,  -0.0628,  0.3267], muzzle: [0,  0,  -0.6044] },
  },
  {
    id: "r870",
    pack: "obur2",
    node: "Remington870",
    scale: 0.028343,
    flip: [0,  1],
    rot: [0.0777,  0.0042,  0],
    origin: [-0.0015,  0.0236,  0.2053],
    crease: false,
    parts: { bolt: box([[-0.04,  -0.0549,  -0.4047],  [0.04,  -0.0037,  -0.1792]]) },
    points: { grip: [0,  -0.0671,  0.0768], support: [0,  -0.0305,  -0.2889], rear: [0,  0.0121,  -0.0756], front: [0,  0.0097,  -0.746], eject: [0.015,  0.0024,  -0.0756], butt: [0,  -0.0854,  0.3023], muzzle: [0,  0,  -0.7521], loadPort: [0,  -0.0488,  -0.0756], boltTravel: [0,  0,  0.085] },
  },
  {
    id: "g36k",
    pack: "obur1",
    node: "G36_K",
    scale: 0.023396,
    flip: [0, 1],
    rot: [0.0766, 0.0051, 0],
    origin: [-0.0014, 0.0109, 0.1052],
    crease: false,
    parts: { mag: box([[-0.05, -0.1898, -0.1441], [0.05, -0.0636, -0.0547]]) },
    points: { grip: [0, -0.0835, 0.0437], support: [0, -0.004, -0.2863], rear: [0, 0.0607, 0.0795], front: [0, 0.0756, -0.2366], eject: [0.015, 0.006, -0.0875], butt: [0, -0.0437, 0.335], muzzle: [0, 0, -0.5149] },
  },
  {
    id: "l85a2",
    pack: "obur2",
    node: "L85A2",
    scale: 0.020662,
    flip: [0, 1],
    rot: [0.0624, -0.0007, 0],
    origin: [-0.0009, 0.0075, -0.0502],
    crease: false,
    parts: { mag: box([[-0.05, -0.1847, 0.1351], [0.05, -0.0726, 0.216]]) },
    points: { grip: [0, -0.0726, 0.0616], support: [0, -0.0128, -0.1222], rear: [0, 0.0901, 0.1673], front: [0, 0.0929, -0.159], eject: [0.015, -0.0128, 0.1535], butt: [0, -0.0174, 0.4016], muzzle: [0, 0, -0.3768] },
  },
  {
    id: "evo",
    pack: "obur8",
    node: "CZ_Scorpion_Evo",
    scale: 0.022149,
    flip: [0, 1],
    rot: [-0.0165, 0.0081, 0],
    origin: [0.0028, -0.0052, 0.0859],
    crease: false,
    parts: { mag: box([[-0.05, -0.2069, -0.1403], [0.05, -0.0635, -0.0709]]) },
    points: { grip: [0, -0.0832, 0.0646], support: [0, -0.0162, -0.1875], rear: [0, 0.0689, 0.0583], front: [0, 0.0768, -0.1797], eject: [0.015, 0.0216, -0.0772], butt: [0, -0.032, 0.3325], muzzle: [0, 0, -0.3231] },
  },
  {
    id: "maverick",
    pack: "obur1",
    node: "Maverick_88",
    scale: 0.019744,
    flip: [0, 1],
    rot: [0.0881, 0.0142, 0],
    origin: [-0.0063, 0.0365, 0.1646],
    crease: false,
    parts: { bolt: box([[-0.04, -0.0491, -0.4347], [0.04, -0.0131, -0.2466]]) },
    points: { grip: [0, -0.085, 0.0477], support: [0, -0.0307, -0.3411], rear: [0, 0.0086, -0.0986], front: [0, 0.0128, -0.6078], eject: [0.015, -0.0056, -0.0986], butt: [0, -0.0307, 0.0711], muzzle: [0, 0, -0.6211], loadPort: [0, -0.0449, -0.0986], boltTravel: [0, 0, 0.08] },
  },
  // ---------------------------------------------------------------- OBUR: semi-automatic marksman rifles (scoped)
  {
    id: "svd",
    pack: "obur2",
    node: "SVD_Drogunov",
    scale: 0.02666,
    flip: [0,  1],
    rot: [0.0577,  0,  0],
    origin: [0,  0.0189,  0.302],
    crease: false,
    parts: { mag: box([[-0.05,  -0.1238,  -0.1778],  [0.05,  -0.016,  -0.084]]) },
    points: { grip: [0,  -0.079,  0.049], support: [0,  -0.0118,  -0.315], rear: [0,  0.026,  -0.203], front: [0,  0.047,  -0.784], eject: [0.015,  0.005,  -0.105], butt: [0,  -0.065,  0.322], muzzle: [0,  0,  -0.896] },
  },
  {
    id: "sr25",
    pack: "obur8",
    node: "SR_25_Apply",
    scale: 0.025721,
    flip: [0,  1],
    rot: [0.0747,  0.0019,  0],
    origin: [-0.0004,  0.0074,  0.2169],
    crease: false,
    parts: { mag: box([[-0.05,  -0.1685,  -0.1202],  [0.05,  -0.0694,  -0.0335]]) },
    points: { grip: [0,  -0.1004,  0.0805], support: [0,  -0.0198,  -0.2788], rear: [0,  0.0384,  -0.0062], front: [0,  0.0384,  -0.3283], eject: [0.015,  -0.0012,  -0.031], butt: [0,  -0.0384,  0.3903], muzzle: [0,  0,  -0.6814] },
  },
  {
    id: "m82",
    pack: "obur8",
    node: "Barret_M82A1",
    scale: 0.026593,
    flip: [0,  1],
    rot: [0.0284,  -0.0021,  0],
    origin: [0.0004,  -0.0062,  0.2683],
    crease: false,
    parts: { mag: box([[-0.05,  -0.169,  -0.215],  [0.05,  -0.0747,  -0.0595]]) },
    points: { grip: [0,  -0.1243,  0.0529], support: [0,  -0.0251,  -0.311], rear: [0,  0.0791,  0.0529], front: [0,  0.0791,  -0.344], eject: [0.015,  0.008,  -0.1125], butt: [0,  -0.0168,  0.3589], muzzle: [0,  0,  -1.0801] },
  },
];
