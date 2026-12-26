# Versiones

## Las completas (con el hospital, la casa del bosque y las armas de los mods)

Aquí está su código, pero no esos mapas ni esas armas: son de mods de otros autores (ver `CREDITS.md`) y este
repositorio es público.

| Versión | Código | Fecha | Cómo se sabe |
| --- | --- | --- | --- |
| 0.7.7 | El de «What is not seen is not drawn…» | 26/12/2026 | **Completa**. Revisión entera de lo que se dibuja. El puerto: las piezas grandes partidas, versiones de lejos hechas con un programa propio (`godot/tools/lods`), nada de lo que tapan los contenedores, ni el cuerpo propio cuando no se ve, ni el AR-15 con vértices repetidos: de 834.000 a 409.000 vértices por imagen en el mismo sitio. El bosque: los árboles de cerca se dibujan por separado, los de lejos conservan su copa con menos triángulos y de una sola vez: de 2.102.000 a 1.635.000. ZeroFG con un paso final más barato, encendido una vez en los teléfonos, y con sus dos imágenes declaradas en los formatos en que se leen (en la 0.7.6 faltaba, contra la norma de Vulkan). El arranque ya no aparta la luz propia por una caída que no es suya; la física va a 40 Hz cuando el teléfono no llega; el menú no se congela. Comprobada con una gráfica simulada y la capa de validación de Vulkan; en el teléfono, sin probar |
| 0.7.6 | El de «Snapdragon GSR and pictures made between…» | 26/12/2026 | **Completa**. La escena se dibuja más pequeña y la lleva a la pantalla Snapdragon GSR 1; entre dos imágenes dibujadas se crea otra con el flujo denso de ZeroFG 1.3, pasado al motor (las dos, en Ajustes › Rendimiento). La cámara ya no atraviesa paredes; el suelo no se oculta nunca; las imágenes vuelven a esperar a la pantalla, como en la 0.7.3. Vista en imagen con una gráfica simulada; en el teléfono, sin probar |
| 0.7.5 | El de «The men, the guns and the steel…» | 26/12/2026 | La 0.7.4 con esos diez materiales reparados. Comprobada en imagen contra la 0.7.3 en los tres mapas, también con la media precisión de la gráfica del móvil |
| 0.7.4 | El de «The card no longer waits…» | 26/12/2026 | **Completa**, no hace falta tener ninguna antes. Las imágenes ya no esperan a la pantalla; los programas de la gráfica se acaban antes de guardarlos (siete se perdían y lo suyo salía cinco veces más caro); los materiales de los tres mapas, con media precisión donde no se nota; menos triángulos propios de lejos; menos trabajo inútil. **Defectuosa**: diez materiales no compilaban o tomaban otros valores (soldados, armas, brazos, metal y pintura en blanco o en negro) |
| 0.7.3 | El de «What brought 0.7 down…» | 26/12/2026 | La 0.7 entera, con el fallo del arranque reparado (`strips.gd`): vuelven la luz propia y las texturas por tiras. La caché de programas de la gráfica ya no se guarda mal |
| 0.7.2 | El de «The audit is back…» | 26/12/2026 | La 0.7.1 con el botón AUDITORÍA de vuelta, que en la 0.7.1 se quitó por error |
| 0.7.1 | El de «A start that falls…» | 26/12/2026 | La 0.7, que se cerraba al abrir en el teléfono, con un arranque que aparta la pieza que falla |
| 0.7 | El de «Phone: light of the maps…» | 26/12/2026 | Hecha con él, a partir del registro de la 0.6 en el teléfono; lleva también el registro |
| 0.6 | El de «Audit: all that the game…» | 26/12/2026 | Hecha con él, con cada función marcada por `godot/tools/audit.py`: el juego es el de la 0.5, y apunta todo lo que lee, dibuja y calcula |
| 0.5 | El de «Memory: a map's pictures…» | 26/12/2026 | Hecha con él; mitad de memoria de vídeo en la casa del bosque |
| 0.4 | `f48f4b7` (apk-52) | 25/12/2026 | Hecha con él |
| 0.3 | `cbf433a` (apk-49) | 24/12/2026 | Comprobado: los 68 scripts del APK de Drive son los de este commit |
| 0.2 | `31d6607` (apk-46) | 24/12/2026 | Por la fecha: ese APK ya no está para compararlo |
| 0.1 | `22a2671` | 23/12/2026 | Por la fecha: ese APK ya no está para compararlo |

Se sigue desde la 0.7.7. La 0.7.4 es completa y sirve de base de las actualizaciones pequeñas que vengan después. De la 0.4 a la 0.7.3 son actualizaciones pequeñas: necesitan tener instalada la 0.3.

## Las públicas

Cada una es una descarga de este repositorio, hecha con el código del commit que se indica. La apk-41 no existe.

| Descarga | Código | Fecha | Juego | Qué trajo |
| --- | --- | --- | --- | --- |
| [apk-52](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-52) | `f48f4b7` | 25/12/2026 | Godot | Less asked of the card and of the processor for the same picture: the floods' maps, the men, the floor |
| [apk-51](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-51) | `ee5810c` | 25/12/2026 | Godot | Less done over again at every frame: the screen, the men, the smoke, the floods' shadows |
| [apk-50](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-50) | `5d146b8` | 24/12/2026 | Godot | Godot: packs of an older game left beside the new one no longer put their maps in the way |
| [apk-49](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-49) | `cbf433a` | 24/12/2026 | Godot | Godot: walls that were lit as if they faced away, right again |
| [apk-48](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-48) | `6b6ebed` | 24/12/2026 | Godot | Godot: the game's own icon on the phone, on Windows and while it starts |
| [apk-47](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-47) | `a442c0f` | 24/12/2026 | Godot | Un fogonazo del ensayo quedaba encendido; lo que no alcanza a nada visible no se pregunta; datos: texturas globales |
| [apk-46](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-46) | `31d6607` | 24/12/2026 | Godot | A torch that stays on this side of the wall, and a laser that tells at seventy metres |
| [apk-45](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-45) | `aabe3e6` | 23/12/2026 | Godot | Maps and guns in several files, added together from the menu |
| [apk-44](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-44) | `475b021` | 23/12/2026 | Godot | Zombies, difficulties, plates and soldiers who move as the player does |
| [apk-43](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-43) | `28103d7` | 23/12/2026 | Godot | Muzzle flash and smoke: short, by calibre, off the gun and out of the way; sparks, tracers and drops drawn at last |
| [apk-42](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-42) | `f85e10e` | 23/12/2026 | Godot | The web APK's build tries again when a download fails |
| [apk-40](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-40) | `f64a489` | 23/12/2026 | Godot | The rehearsed fight leaves the player whole: its grenade no longer goes off, and a check for it |
| [apk-39](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-39) | `74fbca2` | 23/12/2026 | Godot | Sights to see through on PC and Android, shells between two fingers, every gun within the arms' reach |
| [apk-38](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-38) | `a6504bc` | 22/12/2026 | Godot | Godot: the phone's renderer no longer runs out of its sixteen bits: no red walls or cyan water under a strong flood, and the far ones reach the ground |
| [apk-37](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-37) | `80041da` | 22/12/2026 | Godot | Godot: day and night, rain or dry; phone interface like the desktop's; lamps, steel and detail made cheaper; aim polished |
| [apk-36](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-36) | `7fd3fe0` | 22/12/2026 | Godot | Godot: the mirror's materials readied with the rest, the eye settled behind the loading screen |
| [apk-35](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-35) | `48792ff` | 22/12/2026 | Godot | Godot: finer splashes, lightning that lights the shadows too, blast smoke in lobes |
| [apk-34](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-34) | `d5bf511` | 22/12/2026 | Godot | Godot: full port of the web game, same picture on phone and PC, physics on everything loose |
| [apk-33](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-33) | `d84a0b7` | 22/12/2026 | Godot | Godot: the sound, and nothing scaled down |
| [apk-32](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-32) | `1a81ffd` | 22/12/2026 | Godot | Godot: the rain |
| [apk-31](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-31) | `96d8057` | 22/12/2026 | Godot | Godot: hostile soldiers, waves and the fight |
| [apk-30](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-30) | `abf1389` | 22/12/2026 | Godot | Godot: bake the yard and the clips into native resources |
| [apk-29](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-29) | `e7fbf5e` | 22/12/2026 | Godot | Port to Godot 4.8: the yard, the player and a Godot APK/exe in CI |
| [apk-28](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-28) | `689fa9b` | 22/12/2026 | web | Third-person camera and arms, wounded on the ground, low-obstacle shots |
| [apk-27](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-27) | `7533544` | 22/12/2026 | web | Wounds that change what enemies do |
| [apk-26](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-26) | `c1ddbf9` | 22/12/2026 | web | Enemy helmet and plates that stop rounds by calibre |
| [apk-25](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-25) | `643357b` | 22/12/2026 | web | Enemy hit zones on the bones and hit reactions |
| [apk-24](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-24) | `aba378b` | 22/12/2026 | web | Real physics engine (Rapier) and enemy ragdolls |
| [apk-23](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-23) | `c0b58fa` | 21/12/2026 | web | README: el arsenal completo (29 armas por grupo), cambio de arma y estructura al día |
| [apk-22](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-22) | `bd29800` | 20/12/2026 | web | Add G36K, L85A2, CZ Scorpion EVO 3 and Maverick 88 from the OBUR packs |
| [apk-21](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-21) | `92f35c3` | 20/12/2026 | web | Rendimiento nativo en Android y Windows, sin buffer de profundidad en el lienzo |
| [apk-20](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-20) | `7a59537` | 20/12/2026 | web | Tiradores SVD, SR-25 y M82 con visor; Arsenal por categorías; créditos de las armas nuevas |
| [apk-19](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-19) | `39014eb` | 20/12/2026 | web | OBUR rifles: M16A2 (burst), G36C, AUG A3 (scope), SIG 556, Remington 870 (pump) |
| [apk-18](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-18) | `65a6bdc` | 20/12/2026 | web | Lanzamiento de granada en primera persona |
| [apk-17](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-17) | `2630333` | 20/12/2026 | web | Manos articuladas en primera persona: dedos con 3 falanges, índice en el gatillo, agarres resueltos sobre el arma |
| [apk-16](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-16) | `8cf8249` | 20/12/2026 | web | Arsenal: 8 armas nuevas con mira de hierro real, escala real y agarre de pistola |
| [apk-15](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-15) | `b8f274b` | 20/12/2026 | web | Third person: mocap locomotion, realistic rifle stance and grenade throw |
| [apk-14](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-14) | `4de4d77` | 20/12/2026 | web | Ignorar la carpeta de descargas de las versiones |
| [apk-13](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-13) | `624eb64` | 20/12/2026 | web | Tercera persona dinámica, granadas y nivel medio (salvo enemigos y pistola) |
| [apk-12](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-12) | `6cb0de7` | 20/12/2026 | web | The rest of the basic tier: damage arcs that track, weapon inspect, out-of-ammo, end screen with records, editable touch layout, quick profiles, auto-pause |
| [apk-11](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-11) | `a6ffa2c` | 19/12/2026 | web | Windows version: the game in an Electron window, a portable .exe in every release |
| [apk-10](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-10) | `554dc5a` | 19/12/2026 | web | Cover AI, far LOD for soldiers, carries that hold the handguard, haptics, hit markers, performance test |
| [apk-9](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-9) | `a60f082` | 19/12/2026 | web | Reload polish, smoother look, steadier frame rate, better controls, aim assist and sound |
| [apk-8](https://github.com/PentaVM/fpsthree.js/releases/tag/apk-8) | `37f9bb1` | 19/12/2026 | web | Publish every APK build as a GitHub release |
