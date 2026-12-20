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
  Los enemigos se posan por código (IK de brazos, zancada, dedos, caída al morir). Las animaciones del
  soldado no se usan. A `soldier.glb` se le añadió una versión simplificada para la distancia (mallas
  `LOD_*`: una por material, unidas y simplificadas con meshoptimizer, sobre el mismo esqueleto).
- **Personaje del jugador (`character.glb`, tercera persona):** se juntaron sus 18 materiales en un solo
  atlas de texturas (4096 px, WebP) y sus mallas en una, sobre el mismo esqueleto; **no se redujo ningún
  triángulo** (141 313). Se comprimió con meshoptimizer. Se posa por código (IK de piernas y brazos, sin
  sus animaciones). *Ojo:* el modelo parece un recurso de un videojuego comercial subido por un tercero;
  la licencia CC BY de la página puede no ser válida. Si vas a publicar el juego, conviene cambiarlo.
- **Granadas (`frag.glb`, `smoke.glb`):** texturas a WebP 1024 px; la de fragmentación pasó de material
  especular/brillo a metal/rugosidad; de la de humo (tres granadas en el original) se dejó una.

- **Armas (`weapons/*.glb`, del pack Lowpoly Pro):** cada arma se sacó del pack, se llevó a metros y a un
  mismo sistema de ejes (cañón en −z, origen en el gatillo) y se partió en piezas animables (corredera o
  cerrojo, cargador, gatillo). **No se quitó ningún triángulo:** se recalcularon las normales con bordes vivos
  para que el modelo low-poly no se vea facetado, y se generaron mapas de normales y de metal/rugosidad a
  partir de su textura de color. A las armas que no traen mira en el modelo se les añadió la mira de hierro
  de la real (muesca y poste con capuchón de la AK, dioptría y poste con orejas de la M14, miras de tres
  puntos o de punto en caja de las pistolas); el M4A1, la SCAR-L y la M1014 usan las del propio modelo.
  Comprimidas con meshoptimizer. Script: `scripts/weapons/bake.mjs`.
- **Modelos recibidos y no usados en esta versión:** *FPS Guns 4K – Rifle 1* (Heart State Games, **CC BY-ND 4.0**:
  solo puede usarse sin modificar, y el juego necesita partirlo en piezas para animarlo), *Shotgun Remington
  Model 31* (Black vizual, CC BY 4.0) y *Weapon Pack of 10/100* partes 1, 2 y 8 (OBUR Games, CC BY 4.0). Si se
  incorporan, hay que añadirlos a esta tabla.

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
- Archivo Variable e Inter Variable (@fontsource-variable), SIL Open Font License 1.1.
- Capacitor (empaquetado Android), MIT.
- Código del juego original: © SkillBay, MIT (ver `LICENSE`).
