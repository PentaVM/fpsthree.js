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
  - `hud.gd`: mira, munición y controles táctiles.

Precocinado (lo que se exporta al APK y al .exe):

- `world/world.scn`: el patio con las mallas comprimidas por Godot y las texturas en WebP sin pérdida. Pesa 19,5 MB frente a los 37 MB de los datos en bruto. Se genera con un renderizador real (en modo sin pantalla Godot no guarda las instancias):
  `godot --path godot -s tools/bake_world.gd`
- `anims/hero.res`: las animaciones comprimidas (176 KB frente a 4,4 MB de JSON). Se generan con `godot --headless --path godot -- --bakeanims`.

CI (`.github/workflows/android-apk.yml`, trabajo `godot`) exporta `operacion-tifon-godot.apk` y `operacion-tifon-godot-windows.exe` en cada push.

Comprobación sin ventana:

```
godot --path godot -- --shot=out.png --frames=40 [--aim] [--crouch] [--walk=x,y] [--pitch=r] [--mobile]
```
