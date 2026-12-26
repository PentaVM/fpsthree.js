# Créditos y licencias

Este juego se basa en **Typhoon Container Port: Photoreal Chest Cam 1.1.0** (SkillBay, licencia MIT):
el entorno (terminal de contenedores, luces, lluvia, niebla volumétrica, cámara de pecho y todo el
postproceso) es de ese proyecto. Se le añadieron: jugabilidad, enemigos con IA, HUD y controles táctiles, objetos con física,
y se quitaron el paseo automático, la tarjeta de título, el modo captura y las notas de muestra.

## Modelos 3D (archivos en `template/typhoon-container-terminal/assets/`)

| Archivo | Modelo | Autor | Licencia |
|---|---|---|---|
| `ar15.glb` | [Ar15, free to use.](https://sketchfab.com/3d-models/ar15-free-to-use-bc9465e0a2744d6f9131f8e062dc29af) | [BlueOxel](https://sketchfab.com/BlueOxel) | **CC BY-SA 4.0** |
| `soldier.glb` | [Soldier Full Tactical Gear](https://sketchfab.com/3d-models/soldier-full-tactical-gear-850593a8c7114c188395ba1849a66eb9) | [DanlyVostok](https://sketchfab.com/1799danly) | CC BY 4.0 |
| `character.glb` | [CODMW2 - Custom Velikan gmod/garry's mod](https://sketchfab.com/3d-models/codmw2-custom-velikan-gmodgarrys-mod-26055dbe945549d5afdd4c421a73cc82) | [Someone](https://sketchfab.com/phamnguyenduyhieu9680) | CC BY 4.0 (según la página del modelo) |
| `frag.glb` | [Grenade](https://sketchfab.com/3d-models/grenade-0d3ae94a74b747c7b725479acdd4fea2) | [DJMaesen](https://sketchfab.com/bumstrum) | CC BY 4.0 |
| `smoke.glb` | [M18 Smoke Grenade](https://sketchfab.com/3d-models/m18-smoke-grenade-46343925ad0e47cf927e66da7953c372) | [Vanillatography](https://sketchfab.com/vanillatography) | CC BY 4.0 |
| `weapons/*.glb` (AK-47, M4A1, SCAR-L, M14, M1014, Glock 18, Beretta M9, Desert Eagle) | [Weapons Pack Lowpoly Pro](https://sketchfab.com/3d-models/weapons-pack-lowpoly-pro-094a428a5dc54bb1a7a06eabae6b7f87) | [00amza](https://sketchfab.com/00amza) | CC BY 4.0 |
| `weapons/rem31.glb` | Shotgun Remington Model 31 | Black vizual | CC BY 4.0 |
| `weapons/rifle1.glb` | FPS Guns 4K – Rifle 1 | Heart State Games | CC BY-ND 4.0 (ver nota abajo) |
| `weapons/*.glb` (Beretta 93R, TTI Combat Master, Uzi, MP5, UMP45, Vector, CZ Scorpion EVO 3, M16A2, G36C, G36K, L85A2, AUG A3, SIG 556, Remington 870, Maverick 88, SVD, SR-25, M82) | Weapon Pack of 10/100, partes 1, 2 y 8 | OBUR Games | CC BY 4.0 |
| `hands/left.glb`, `hands/right.glb` | generic-hand de [WebXR Input Profiles](https://github.com/immersive-web/webxr-input-profiles) | Immersive Web Working Group | MIT (`hands/LICENSE-webxr-input-profiles.md`) |

Cambios hechos a los modelos:

- **En los archivos:** las texturas se recomprimieron de PNG/JPEG a WebP (calidad 88, mapas de normales 94,
  misma resolución 1024 px) y se fusionaron las texturas duplicadas; la geometría, los huesos y los
  materiales no cambian. Se hizo con gltf-transform (`textureCompress`, `dedup`).
- **Al cargarlos (código):** el fusil se reescala a metros y se funden sus mallas por material; se separan
  el cargador, el cerrojo, la palanca de carga, el gatillo, la tapa guardapolvo, la mira telescópica y el
  silenciador para animarlos; el silenciador se ensancha a 40 mm de diámetro; el ocular de la mira lleva
  una retícula dibujada por shader; el cartucho del modelo se usa entero (la bala en los labios del cargador) y cortado en
  la boca de la vaina (casquillos expulsados). Los brazos del jugador son las mangas y guantes del
  soldado (`soldier.glb`), posados con IK y con los dedos cerrados contra la malla del fusil (los vértices
  del guante hacen de colisión); su cuerpo es el mismo soldado sin cabeza, brazos ni pecho.
  Los enemigos se posan por código (IK de brazos, zancada, dedos) y al morir caen como ragdoll (física). Las animaciones del
  soldado no se usan. A `soldier.glb` se le añadió una versión simplificada para la distancia (mallas
  `LOD_*`: una por material, unidas y simplificadas con meshoptimizer, sobre el mismo esqueleto).
- **Personaje del jugador (`character.glb`, tercera persona):** se juntaron sus 18 materiales en un solo
  atlas de texturas (4096 px, WebP) y sus mallas en una, sobre el mismo esqueleto; **no se redujo ningún
  triángulo** (141 313). Se comprimió con meshoptimizer. Se posa por código (IK de piernas y brazos, sin
  sus animaciones). *Ojo:* el modelo parece un recurso de un videojuego comercial subido por un tercero;
  la licencia CC BY de la página puede no ser válida. Si vas a publicar el juego, conviene cambiarlo.
- **Granadas (`frag.glb`, `smoke.glb`):** texturas a WebP 1024 px; la de fragmentación pasó de material
  especular/brillo a metal/rugosidad; de la de humo (tres granadas en el original) se dejó una.

- **Armas (`weapons/*.glb`):** cada arma se sacó de su paquete, se llevó a metros y a un mismo sistema de
  ejes (cañón en −z, origen en el gatillo) y se partió en piezas animables (corredera o cerrojo, guardamanos
  de bombeo, cargador, gatillo). **No se quitó ningún triángulo** y **las texturas son las originales sin
  modificar** (mapa de color y valores de material del paquete). A las armas que no traen mira en el modelo
  se les añadió la mira de hierro de la real (AK, M14, pistolas del pack Lowpoly, alza de dioptría del M16A2);
  las demás usan las del propio modelo. Los fusiles de tirador (SVD, SR-25, M82), el AUG y el G36K (visor del asa) usan un ocular con
  retícula dibujada por shader; al SVD y al SR-25, que no traen el tubo de la mira, se les añade uno por código.
  Comprimidas con meshoptimizer. Scripts: `scripts/weapons/bake.mjs` y `scripts/weapons/guns.mjs`.
  *Rifle 1* tiene licencia CC BY-ND (sin obras derivadas): el autor del proyecto indicó que puede usarse
  modificado; si vas a publicar el juego, confírmalo con Heart State Games o quítalo.
  En la versión Godot se separó además en un nodo aparte la mira que el arsenal deja quitar (AK Táctico, G36K,
  AUG, M82, M4A1, SCAR-L, L85A2, Vector y EVO), sin tocar sus triángulos.
- **Accesorios (`godot/assets/guns/parts.glb`):** rieles, miras abatibles, puntos rojos, silenciadores, empuñadura
  vertical, láser y linterna son propios, modelados por código (`godot/tools/parts.py`).
- **Manos:** la malla y el esqueleto de la mano genérica de WebXR (articulaciones de los cinco dedos y la
  muñeca) se colocan en las muñecas del soldado; el guante se pinta por código.

## Zombis (`godot/crowd/`, versión Godot)

| Qué | Fuente | Licencia |
|---|---|---|
| Cuerpos, piel, pelo y ropa | [MakeHuman](http://www.makehumancommunity.org/) y sus paquetes de recursos, montados y desgastados por `tools/crowd/` | CC0 1.0 |
| Andares, golpes y caídas | [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu/), en la conversión de [dm_control](https://github.com/google-deepmind/dm_control) (Apache 2.0) | Uso libre. *"The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."* |
| Voces, roturas y pasos | Tomas CC0 de [ESC-50](https://github.com/karolpiczak/ESC-50) (Freesound: lolamadeus, felix.blume, sirplus, trentbh, mffm, toiletrolltube, kd_jack, tgfcoder, dlovere, JarredGibb, 1pjladd2, stijnjobse, RutgerMuller, aroth4), tratadas por código, y síntesis propia | CC0 1.0 |

## Mods de *Ready or Not* (no están en este repositorio)

El juego sabe usar dos mapas y cuatro armas con sus accesorios sacados de mods de *Ready or Not* (VOID
Interactive). Sus archivos **no se incluyen aquí**: son obra de sus autores y no consta su permiso para
redistribuirlos. `tools/unreal/` solo trae los conversores. Sin esos archivos el juego funciona igual, sin
esos mapas ni esas armas. Antes de publicar una versión que los lleve hay que pedir permiso a cada autor.

| Mod | Archivo | Qué da |
|---|---|---|
| Forest House | `pakchunk99-Mod_Forest_House.pak` | Mapa «Casa del bosque» |
| Hospital Old Wenderley | `pakchunk99-Mods_Hospital.pak` | Mapa «Hospital Old Wenderley» |
| L119A2 (negro, verde y arena) | `pakchunk99-Mods_L119A2_*_P.pak` | L119A2 y sus tres acabados |
| M4 URGI | `pakchunk99-Mods_URGIM4_P.pak` | M4 URGI |
| SAG MK3 AK-105 (YU) | `pakchunk999-YU_SAG_MK3_AK105_P.pak` | AK-105 y la mayoría de accesorios |
| 2011 Combat Master | `pakchunk99-Mods_2011_P.pak` | Pistola 2011 |

## Animaciones (`template/typhoon-container-terminal/assets/locomotion.json`)

Se convirtieron (retarget) al esqueleto de `character.glb` y se guardaron como posiciones de cadera,
pies y rodillas e incrementos de rotación de pelvis y pecho. En el juego se aplican con IK.

| Clips | Fuente | Licencia |
|---|---|---|
| Idle_Loop, Walk_Loop, Jog_Fwd_Loop (también al revés, para trotar hacia atrás), Crouch_Idle_Loop, Crouch_Fwd_Loop (también al revés) | [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html), [Quaternius](https://quaternius.com) | CC0 1.0 (dominio público) |
| Caminar hacia atrás (toma 69_34, cuadros 120–520) | [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu/), conversión a BVH de cgspeed (Bruce Hahne) | Uso libre, también comercial; no se permite revender los datos en bruto. *"The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."* |

**Atención, CC BY-SA 4.0 (fusil):** exige dar crédito (arriba) y que las adaptaciones *del modelo* se compartan
bajo la misma licencia. Si publicas el juego, mantén este archivo y la atribución dentro del juego/tienda.

## Software

- three.js 0.186.1, MIT (© three.js authors).
- Rapier (`@dimforge/rapier3d-compat` 0.19.3), motor de física, Apache 2.0 (© Dimforge EURL).
- Archivo Variable e Inter Variable (@fontsource-variable), SIL Open Font License 1.1.
- Capacitor (empaquetado Android), MIT.
- [Snapdragon Game Super Resolution 1](https://github.com/SnapdragonGameStudios/snapdragon-gsr), BSD-3-Clause
  (© 2023–2025 Qualcomm Innovation Center, Inc.): el escalado de `godot/shaders/post.gdshader`, pasado al lenguaje del
  motor. Texto: `godot/licenses/Snapdragon-GSR-LICENSE.txt`.
- ZeroFG — frame generation for mobile GPUs, https://github.com/ZeroFGLabs/ZeroFG. Copyright 2026 hy300leosquizz and the
  ZeroFG contributors. Version: 1.3.0. Used under: Apache-2.0 (`godot/licenses/ZeroFG-LICENSE.txt`). Local changes: el flujo
  denso reescrito en cinco pasos para el motor (`godot/shaders/between/`, `godot/scripts/between.gd`; los cambios, en `common.txt`).
- Código del juego original: © SkillBay, MIT (ver `LICENSE`).
