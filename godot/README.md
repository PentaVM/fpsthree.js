# Operación Tifón — versión Godot 4.8

El juego web (`template/typhoon-container-terminal/`) portado entero a Godot 4.8, con física Jolt y gráficos por encima de los de la web. Es el mismo juego en PC y en Android: mismas texturas, mallas, niebla, lluvia, sombras y física.

## Renderizador

Hay dos, y el juego elige antes de arrancar (`scripts/quality.gd`):

- **Ultra** (Forward+): niebla volumétrica, reflejos en pantalla, oclusión ambiental y suavizado temporal, en PC y en móvil.
- **Alta** (Mobile): la misma luz, lluvia, sombras, reflejo del suelo y humo. La niebla la suma `shaders/airgrid.gdshader` en una rejilla delante de la cámara, con la misma fórmula (`shaders/air.gdshaderinc`) que el volumen de Ultra. Como ese renderizador guarda la imagen en 10 bits, la luz se multiplica por la exposición antes de escribirla (`g_pre`, en `main.gd _expose`).

En un móvil, un arranque con Ultra que no llega a terminar deja escrito «Alta» para el siguiente. Las texturas van siempre a su tamaño original.

## Carpetas

- `world/`: el patio, exportado de la web con `node tools/export-world.cjs` (servidor de desarrollo en :5180) y precocinado en `world.scn`.
- `assets/`: modelos (`guns/`, `fp_arms.glb`, soldado, héroe), texturas y los atlas de humo.
- `data/`: `weapons.json` (arsenal: `tools/export-guns.cjs`) y `locomotion.json` (captura de movimiento de las piernas).
- `sounds/`: los sonidos sintetizados de la web grabados a WAV (`tools/bake-sounds.cjs`) y los nuevos hechos a partir de su física (`tools/bake-foley.py`).
- `shaders/`: los materiales. La base de contenedores y suelo sale de `tools/port-container.py` y `tools/port-ground.py`; después se retocaron a mano, así que no conviene regenerarlos sin comparar.
- `scripts/`: el juego. Cada archivo empieza explicando qué hace.

| Parte | Scripts |
| --- | --- |
| Arranque, entorno y exposición | `main`, `world`, `quality`, `meter`, `mirror` |
| Tiempo y aire | `storm`, `rain`, `air` |
| Cuerpos y animación | `rig`, `gait`, `legs`, `hero`, `soldier`, `own_body`, `viewmodel`, `looks` |
| Armas | `weapons`, `optics`, `bullets`, `muzzle_flash`, `armor`, `showcase` |
| Física | `phys`, `props`, `debris`, `doors`, `grenades`, `ragdoll`, `lamps` |
| Combate | `game`, `enemy`, `player`, `assist`, `fx`, `sfx`, `haptics` |
| Pantalla | `hud`, `menu`, `settings`, `progress`, `bench` |
| Comprobaciones | `checks` |

## Precocinado

`world/world.scn` es lo que se exporta: el patio con las mallas comprimidas por Godot y las texturas en WebP sin pérdida. Lo que en el patio estaba suelto (conos, palés, un bidón, un calzo) se recorta de las mallas fijas y `props.gd` lo devuelve como cuerpo físico. Hay que rehacerlo si cambia `world.gd`, y necesita un renderizador real (sin pantalla, Godot no guarda las instancias):

```
godot --path godot -s tools/bake_world.gd
```

`tools/bake-smoke.py` simula y graba los atlas del humo (`assets/smoke*`).

## Comprobaciones

Una imagen:

```
godot --path godot -- --shot=salida.png --frames=40 [--at=x,z,giro] [--cam] [--aim] [--crouch] [--noenemies] [--nohud]
```

Una prueba con guion, sin ventana (`checks.gd` las tiene todas):

```
godot --headless --path godot --fixed-fps 60 -- --test=combat
```

`combat`, `waves`, `nades`, `nades2`, `doors`, `doors2`, `arsenal`, `walk`, `slide`, `loose`, `darkness`, `hurtai`, `tpaim` y `robot` prueban las reglas del juego; `lookvm`, `lookhero`, `looksoldier`, `lookui` y `fxlook` dibujan y guardan imágenes.

`worker_pool/max_threads=24` en `project.godot` es necesario: con cuatro hilos, las tareas del renderizador se esperan unas a otras y el juego se queda congelado en el primer fotograma en primera persona.

## CI

`.github/workflows/android-apk.yml` (trabajo `godot`) exporta `operacion-tifon-godot.apk` y `operacion-tifon-godot-windows.exe` en cada push.
