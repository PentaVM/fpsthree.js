# Créditos y licencias

Este juego se basa en **Typhoon Container Port: Photoreal Chest Cam 1.1.0** (SkillBay, licencia MIT):
el entorno (terminal de contenedores, luces, lluvia, niebla volumétrica, cámara de pecho y todo el
postproceso) es de ese proyecto. Se le añadieron: jugabilidad, enemigos con IA, HUD y controles táctiles,
y se quitaron el paseo automático, la tarjeta de título, el modo captura y las notas de muestra.

## Modelos 3D (archivos en `template/typhoon-container-terminal/assets/`)

| Archivo | Modelo | Autor | Licencia |
|---|---|---|---|
| `ar15.glb` | [Ar15, free to use.](https://sketchfab.com/3d-models/ar15-free-to-use-bc9465e0a2744d6f9131f8e062dc29af) | [BlueOxel](https://sketchfab.com/BlueOxel) | **CC BY-SA 4.0** |
| `arms.glb` | [Gloves for fps game](https://sketchfab.com/3d-models/gloves-for-fps-game-3b321da343714e9597e3e86af8a0a7a6) | [bobeer](https://sketchfab.com/bobeer) | CC BY 4.0 |
| `soldier.glb` | [Soldier Full Tactical Gear](https://sketchfab.com/3d-models/soldier-full-tactical-gear-850593a8c7114c188395ba1849a66eb9) | [DanlyVostok](https://sketchfab.com/1799danly) | CC BY 4.0 |

Cambios hechos a los modelos al cargarlos (no se modificaron los archivos): el fusil se reescala a metros,
se funden sus mallas por material, se ocultan el silenciador, el visor trasero y las balas sueltas, y se separa
el cargador; los brazos y el soldado se posan por código (IK de brazos, zancada de piernas, curvado de dedos).
Las animaciones del soldado no se usan.

**Atención, CC BY-SA 4.0 (fusil):** exige dar crédito (arriba) y que las adaptaciones *del modelo* se compartan
bajo la misma licencia. Si publicas el juego, mantén este archivo y la atribución dentro del juego/tienda.

## Software

- three.js 0.186.1, MIT (© three.js authors).
- Archivo Variable e Inter Variable (@fontsource-variable), SIL Open Font License 1.1.
- Capacitor (empaquetado Android), MIT.
- Código del juego original: © SkillBay, MIT (ver `LICENSE`).
