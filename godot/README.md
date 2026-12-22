# Operación Tifón — versión Godot 4.8

Port del juego web (`template/typhoon-container-terminal/`) a Godot 4.8.

- `world/`: el patio exportado del juego web con `node tools/export-world.cjs` (con el servidor de desarrollo en :5180). Incluye mallas, instancias, texturas, luces, colisiones y el punto de aparición.
- `shaders/`: los materiales del juego web portados a Godot. Los de contenedores y suelo se generan con `tools/port-container.py` y `tools/port-ground.py`.
- `anims/hero.json`: las animaciones procedurales del personaje web, grabadas a 30 fps con `node tools/bake-anims.cjs`. Esto también exporta `assets/hero_rifle.glb`.
- `scripts/`:
  - `main.gd`: entorno, cielo, niebla, exposición y arranque.
  - `world.gd`: construye el patio.
  - `mirror.gd`: reflejo del suelo mojado.
  - `player.gd`: movimiento, cámara al hombro y rifle.
  - `hero.gd`: cuerpo y árbol de animación.
  - `hud.gd`: mira, munición, avisos de oleada, marcador de impacto, daño, muerte y controles táctiles.
  - `game.gd`: oleadas, aparición fuera de vista, navegación A* sobre una rejilla del patio (`AStarGrid2D`), disparos enemigos con la fórmula de acierto de la web, vida y regeneración.
  - `enemy.gd`: el soldado. Usa los clips grabados de la web (`tools/bake-soldier.cjs`) y tiene zonas de impacto por hueso (cabeza, cuello, pecho, vientre, pelvis, brazos, piernas). Cojea con una pierna herida, a veces cae herido al suelo y sigue disparando, y al morir cae y suelta el rifle.

- `sounds/`: los sonidos sintetizados del juego web (`gunsound.js`, `sound.js`), grabados a WAV con `node tools/bake-sounds.cjs`. Incluyen la tormenta, el rifle con supresor, los disparos enemigos según la distancia, los rebotes, los impactos, la recarga y la confirmación de impacto.
- Sin reducciones: las texturas van a su tamaño original, el 3D se dibuja a la resolución completa de la pantalla (también en el móvil) y el reflejo del suelo también.

Precocinado (lo que se exporta al APK y al .exe):

- `world/world.scn`: el patio con las mallas comprimidas por Godot y las texturas en WebP sin pérdida (19,5 MB frente a 37 MB en bruto, sin perder ni un píxel). Se genera con un renderizador real (en modo sin pantalla Godot no guarda las instancias):
  `godot --path godot -s tools/bake_world.gd`
- `anims/hero.res` y `anims/soldier.res`: las animaciones comprimidas (176 KB y 99 KB frente a 7 MB de JSON). Se generan con `godot --headless --path godot -- --bakeanims`.

CI (`.github/workflows/android-apk.yml`, trabajo `godot`) exporta `operacion-tifon-godot.apk` y `operacion-tifon-godot-windows.exe` en cada push.

Comprobación sin ventana:

```
godot --path godot -- --shot=out.png --frames=40 [--aim] [--crouch] [--walk=x,y] [--pitch=r] [--fire] [--mobile] [--enemyat=x,z [--freeze]] [--noenemies]
```
