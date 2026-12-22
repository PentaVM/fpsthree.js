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

CI (`.github/workflows/android-apk.yml`, trabajo `godot`) exporta `operacion-tifon-godot.apk` y `operacion-tifon-godot-windows.exe` en cada push.

Comprobación sin ventana:

```
godot --path godot -- --shot=out.png --frames=40 [--aim] [--crouch] [--walk=x,y] [--pitch=r] [--mobile]
```
