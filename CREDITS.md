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

**Atención, CC BY-SA 4.0 (fusil):** exige dar crédito (arriba) y que las adaptaciones *del modelo* se compartan
bajo la misma licencia. Si publicas el juego, mantén este archivo y la atribución dentro del juego/tienda.

## Software

- three.js 0.186.1, MIT (© three.js authors).
- Archivo Variable e Inter Variable (@fontsource-variable), SIL Open Font License 1.1.
- Capacitor (empaquetado Android), MIT.
- Código del juego original: © SkillBay, MIT (ver `LICENSE`).
