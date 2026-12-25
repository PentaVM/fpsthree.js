# Operación Tifón — versión Godot 4.8

El juego web (`template/typhoon-container-terminal/`) portado entero a Godot 4.8, con física Jolt y gráficos por encima de los de la web. Es el mismo juego en PC y en Android: mismas texturas, mallas, niebla, lluvia, sombras y física.

## Renderizador

Hay dos, y el juego elige antes de arrancar (`scripts/quality.gd`):

- **Ultra** (Forward+): el de PC. Dibuja la misma imagen que Alta (mismo aire, MSAA 4×, mismos reflejos), en PC y en móvil.
- **Alta** (Mobile): la misma luz, lluvia, sombras, reflejo del suelo y humo. La niebla la suma `shaders/haze.gdshader` en una imagen pequeña (288×40: cuatro distancias), con la misma fórmula (`shaders/air.gdshaderinc`) que el volumen de Ultra, y cada material la pone en su `FOG` (`shaders/haze.gdshaderinc`): nada lee la profundidad de la pantalla, y así el móvil dibuja toda la escena en una pasada. La escena se dibuja en su propia imagen (`scripts/eye.gd`) y el acabado (`shaders/post.gdshader`) la lee tal cual, sin copiarla. `tools/limits.py` comprueba que ningún material pida más de lo que admite la gráfica de un móvil. Como ese renderizador guarda la imagen en 10 bits, la luz se multiplica por la exposición antes de escribirla (`g_pre`, en `main.gd _expose`). Además calcula la luz en 16 bits: un foco de miles a un metro se sale por arriba (una pared azul salía roja) y su caída se pierde por abajo, así que ahí se le da menos fuerza y una caída algo más suave que dan la misma luz a las distancias que hay (`weigh.gd`).

En PC se empieza con Ultra y en un móvil con Alta (Ultra se elige en Ajustes). Un arranque con Ultra que no llega a terminar en un móvil deja escrito «Alta» para el siguiente. Las texturas van siempre a su tamaño original.

## Hora y clima

`weather.gd` tiene los cuatro momentos (noche o día, con lluvia o sin ella) y se cambian en la pausa sin recargar. De cada uno salen la luz del aire, el sol, el agua del suelo y de los materiales (`g_day`, `g_sun`, `g_wet`), cuánta niebla cuelga y a qué gris apunta la exposición. De día el sol tiene sus propias sombras: `tools/shade.gd` guarda aparte los triángulos del patio que él ve. En seco no se dibujan ni la lluvia ni el espejo del suelo. `--set=hour:dia,weather:seco` arranca en uno, y `--test=skies` pasa de uno a otro jugando.

## Lo que hace barato el cuadro

La imagen no baja nunca de calidad; lo que se quita es trabajo repetido.

- **Las sombras del patio están guardadas.** Ni las farolas ni el patio se mueven, así que lo que cada foco ve de él es un mapa de profundidad de 2048² (el tamaño de su sombra), calculado al precocinar (`tools/shade.gd`) y puesto con un cuadrado (`shaders/shade.gdshader`). Cada cuadro se dibuja encima solo lo que se mueve. Las luces que van y vienen (disparos, explosiones, la lámpara de trabajo, los rayos) usan mallas lisas del patio, troceadas cada 12 m.
- **Lo que se mueve proyecta una malla simple** (`assets/shades.res`, de `tools/bake_shade.gd`): el personaje a menos de 6 mm de su silueta y las armas a menos de 3 mm.
- **Las piezas de un mismo cuerpo son una malla** (`meld.gd`): tablas, cantoneras, barras de las puertas.
- **Cada pieza conoce sus focos.** Al precocinar se mira en esos mapas a qué piezas llega cada foco (`tools/lit.gd`) y solo esas lo calculan; lo que se mueve lo pregunta sobre la marcha (`floods.gd`). `--allfloods` quita ese filtro, para comparar.
- **Los mapas de las farolas declaran todo lo que abarcan** (`custom_aabb`). El motor descarta lo que no puede dar sombra a la vista, y por su tamaño real quitaba los de los focos que quedan detrás de la cámara: su luz atravesaba los contenedores.
- **El acero pintado va junto**: el color, el brillo y el metal viajan en cada vértice, y 215 piezas son 35.
- **Niveles de detalle** (`lods.gd`): cada malla conserva todos sus triángulos y solo se salta los que añaden menos de medio píxel.
- **La lluvia se ilumina por vértice** (`shaders/drops.gdshaderinc`) con las cuentas del motor y los mismos mapas de sombra. `--test=dropcal` compara las dos luces. Las gotas se eligen por celdas a la vista y las salpicaduras y los anillos se leen de `world/crowns.res` y `world/rings.res` (`tools/bake_rain.gd`); el espejo del suelo dibuja un patio aparte de una docena de piezas (`tools/bake_mirror.gd`). `--test=wet` mide lo que cuesta la tormenta.
- **El cielo del espejo es otro recurso `Sky`** que el de la cámara: compartido, el motor recalculaba su luz ambiental entera en cada cuadro.

- **La luz del cielo es propia** (`shaders/skylight.gdshaderinc`): cada hora y clima tiene su cielo ya difuminado en un cuadro (`world/sky_*.res`, `tools/bake_skylight.gd`) y el material lo lee una vez, en lugar de los tres mapas del motor. La suciedad y el óxido salen de tablas (`tools/bake_wear.py`).
- **Lo que no se puede ver desde aquí no se manda** (`seen.gd`): cada mapa trae, celda a celda, qué piezas se alcanzan a ver desde ella (`tools/bake_seen.gd`, `seen.bin`).
- **Un foco alumbra un redondel de su mapa cuadrado** (`floods.gd _round`): en las esquinas no hay luz, y la profundidad guardada del patio ya no se pone allí. Es una sexta parte menos cada vez que algo se mueve bajo un foco.
- **Lo que llevan los soldados no carga con lo de la primera persona** (`shaders/worn.gdshader`): sin la lente propia ni el corte de la mira telescópica (un `discard`), la gráfica sabe antes de pintar qué queda tapado detrás de ellos. Los dos comparten `shaders/gear.gdshaderinc`.
- **El suelo solo lee lo que se ve**: los anillos y las ondas donde hay agua, y el desgaste donde hay pintura.
- **A un material se le habla solo cuando algo cambia** (`looks.gd lens`): cada aviso reescribe todos sus números en la gráfica.
- **La resolución cede antes que la fluidez** (`main.gd _govern`): si el móvil no llega a los FPS elegidos, la escena se dibuja algo más pequeña (nunca por debajo del 60 %) y el acabado la agranda con un filtro bicúbico; la interfaz va siempre entera. Se apaga en Ajustes › Rendimiento.
- **Un combate no rehace el patio.** Las piezas de un cuerpo caído se sueldan en una malla (`meld.gd`), los disparos no vuelven a dibujar las sombras de las farolas, y los casquillos, las chispas, el humo y la sangre los mueve la gráfica (`shaders/fly.gdshaderinc`), con la luz de su sitio ya pesada (`lit.gd`, `shaders/six.gdshaderinc`). `--test=strain` mide un combate por fases, y `--test=still` compara un mismo cuadro de antes y después.
- **El fogonazo dura uno o dos cuadros** (`muzzle_flash.gd`): según el calibre, y casi todos los disparos enseñan poco. Alumbra el patio, y al arma y las manos solo les llega un reflejo. El gas de cada tiro se va en un tercio de segundo, y de la boca caliente sube un hilo de humo cuando acaba la ráfaga. `--test=burst --gun=m4a1 --aim --foe=6` dibuja una ráfaga y lo que queda de ella, y `--test=foeshot` los tiros de un soldado.
- **Lo que arde no pasa del blanco** (`g_full`): la curva de Forward+ trabaja en dieciséis bits y devuelve negro o rojo puro de lo que brilla cientos de veces más, y el motor ligero recorta canal a canal y lo tiñe de verde. Y `PROJECTION_MATRIX[1][1]` llega negativa a los sombreadores: para medir un píxel, `abs()`.
- **Un ensayo tras la pantalla de carga** (`game.gd rehearse`) dispara, revienta y mata una vez cada cosa, para que el controlador gráfico compile entonces lo que si no pararía el primer tiroteo. `--test=rehearsal` comprueba que no toca la vida, las bajas, los récords ni las cosas del patio.
- **PC y Android dibujan la misma imagen**: el mismo aire, MSAA 4× y el espejo del suelo. PC ya no suaviza en el tiempo (borraba la lluvia y el relieve de los contenedores), ni usa niebla volumétrica del motor ni reflejos de pantalla. `--cap`, `--ssr` y `--ssao` cambian el tope del resplandor o los devuelven, para comparar.

## Manos y miras

- **Cada arma tiene su agarre** en `data/weapons.json` (`grip` y `poses`): dónde va cada mano y cuánto dobla cada falange, calculado contra la malla del arma para que los dedos la toquen sin atravesarla. `R` empuña, `L` sujeta el guardamanos, la empuñadura vertical o la otra mano, y `mag`/`Lmag` cogen el cargador o el cartucho. La tercera persona usa los mismos (`hero.gd _hands_on`).
- **El hombro acompaña** (`viewmodel.gd _solve`): se adelanta si el brazo no llega y se atrasa con la pistola extendida. La manga se ciñe al guante (`_sleeve`).
- **El punto de una mira cuelga del infinito** (`shaders/optic.gdshader`): su sitio en la pantalla depende de hacia dónde apunta el arma, no del cristal. 
- **Desde la cadera el cañón apunta a lo que hay bajo la retícula** (`viewmodel.gd`, `_near` y `stray`): el cañón, el láser y las balas van al mismo sitio.
- `--test=reach` dice si algún brazo se queda corto en cada arma. `--test=grip --gun=g18 --do=hip,aim,reload50 --hand=L,R --from=l,r,u` y `--test=lookhero --near=l,r,u` enseñan las manos de cerca, y `--test=vmgun` la vista del jugador.

## Accesorios

En Ajustes › Arsenal cada arma se monta por piezas: mira (la suya, abatibles, punto rojo mini o de tubo, holográfica, telescópica) y a qué altura del riel va, silenciador, empuñadura vertical y láser o linterna.

- `scripts/mounts.gd` es quien sabe qué admite cada arma, lo pone (`dress`), calcula la línea de puntería de cada mira (`line`) y lo que cambia al disparar (`worth`). Se guarda en `fit`, solo lo que difiere de fábrica.
- `data/mounts.json` dice dónde va cada cosa en cada arma. Lo mide sobre las mallas `tools/mounts.py`, que también separa en un nodo aparte la mira que se quita (`optic`, `irons`); se puede repetir sin estropear nada.
- `assets/guns/parts.glb` son las piezas, modeladas y horneadas por `tools/parts.py` con Blender (`pip install bpy numpy`). La holográfica y la telescópica son las de la AR-15.
- `scripts/beam.gd` es el láser y la linterna: salen del arma tal como se ve, en las dos vistas, y van a donde va el cañón. Se encienden con L. De noche la linterna te delata.
- Con silenciador los soldados te oyen a 45 m en vez de a 90.
- `--test=fits` monta todo en todas las armas y mira que cada vista lo lleve; `--test=sights` dibuja lo que se ve por cada mira; `--test=beams` mide el ángulo entre el cañón y el láser; `--test=rack` dibuja el arma en el arsenal. `--fit=sight:micro,at:0.5,muzzle:supp,grip:vert,side:laser` monta el arma de la prueba.

## Mapas

- El puerto es `world/`. Los demás son un `maps/<id>/map.scn` que hace `tools/bake_map.gd` con lo que saca `tools/unreal/` del mod: geometría por celdas, luz horneada de Unreal, sólidos, malla de caminos y sitios de enemigos. `scripts/site.gd` los presenta al juego y su tabla `KINDS` dice cómo se expone cada uno. `tools/bake_occ.gd` guarda las caras que tapan la vista (`occ.res`): lo que queda detrás no se dibuja.
- La cadena es `tools/unreal/maps.py` → `lamps.py` (la luz de cada lámpara, y cuánta queda de la del cielo de noche) → `thin.py` (menos triángulos donde no se nota) → `tools/bake_map.gd` → importar. `bake_map.gd` necesita un controlador gráfico: con `--headless` las sondas del aire se guardan vacías y todo lo que se mueve (armas, manos, soldados) sale negro.
- De noche solo alumbra lo que tiene lámpara: `KINDS` dice cuánto se abre el ojo (`ev`) y lo mínimo que se distingue (`least`). La linterna (`beam.gd`) baja cuando ilumina algo cercano, también si son hojas (`site.gd leaves`). `--test=eyes --see="x,y,z,ax,ay,az,light;…" --to=<archivo>` fotografía lo que ve el jugador (`light`, `laser`, `both`, `off`).
- **El día de la casa del bosque** lo calcula `tools/unreal/day.py` (con `day.cpp`, un trazador propio): el sol está donde la luna, así que sus sombras horneadas son las mismas, y el cielo y los rebotes se siguen rayo a rayo hasta dentro de las habitaciones. `tools/bake_day.gd` lo deja en `maps/<id>/day*.res`; solo se carga la luz de la hora elegida (`site.gd at_hour`, `_dawn`). Lo que se mueve tapa ese sol con una cuenta por píxel (`_men`).
- Sus archivos no están en el repositorio (ver `CREDITS.md`). Lo que falta, falta: `Packs.has`, `Weapons.boot` y `Mounts.boot` solo ofrecen lo que hay.
- `tools/trim.py maps/<id>…` quita de los mapas los decimales que nadie puede ver (menos de medio por ciento en la luz horneada, medio milímetro en las colisiones).
- Godot guarda la orientación de cada punto (normal y tangente) como un solo giro, y si las dos no están a escuadra hasta la cienmilésima, una de cada tres caras alineadas con los ejes se ilumina como si mirara al revés. `tools/square.gd` y `tools/square.py` las ponen a escuadra: lo usan `bake_map.gd` y `parts.py`, y hay que usarlo en cualquier malla nueva que traiga sus tangentes.
- `tools/tight.py` aprieta una copia del proyecto sin perder nada, para que el juego entero quepa en un APK de menos de 2 GB.
- `tools/packs.py` los guarda, junto con las armas de los mods, en paquetes `.pck` de menos de 400 MB, y `scripts/packs.gd` los abre: al lado del `.exe`, o añadidos desde Ajustes › Escenario o Arsenal. Un mapa o las armas solo aparecen cuando están todas sus partes.

## Actualizaciones pequeñas

Lo que pesa (texturas, mapas, sonidos) casi nunca cambia. `tools/update.py` lo separa del juego:

- **Android**: el primer APK entero lleva la lista de lo que hay que guardar (`packs/datos.json`), y al abrirse por primera vez el juego lo copia a su propia carpeta (`packs.gd keep`), que sobrevive a las actualizaciones. Los siguientes APK salen sin lo que no haya cambiado: unas decenas de MB.
- **Windows**: el `.exe` va aparte de `operacion-tifon-datos-1.pck`, que se deja a su lado; al actualizar solo se cambia el `.exe`. Un juego entero solo abre sus propios datos: los paquetes antiguos que queden en la carpeta no estorban.
- Lo que el juego trae consigo manda siempre sobre los datos guardados, así que un archivo cambiado viaja en la actualización y basta. Si faltan los datos, la pantalla de carga los pide.

## Modos, dificultad y blindaje

- `scripts/rules.gd` tiene las cuatro dificultades y los modos (`combate`, `zombies`, `abierto`). `life` (100 a 500) vale para todos.
- `scripts/outbreak.gd` lleva las rondas de zombis: dinero, verjas, tablas, armas de pared, arcón, y su variante con el mapa abierto y arsenal libre. `barrier.gd` son esas cosas; `zombie.gd`, cada uno; `horde.gd` y `crowd_body.gd` los dibujan juntos con la animación en texturas; `doll.gd` los tira al suelo.
- Placas (`plate.gd`, `game.gd`): tres puestas de 50 y cinco de repuesto. Culatazo y cuchillo en `knife.gd`, salto de obstáculos en `vault.gd`: el jugador, los soldados y los zombis corredores usan la misma regla.

## Arranque

`boot.gd` pone la pantalla de carga en el primer cuadro, carga en otros hilos y va enseñando los materiales al controlador gráfico unos pocos por cuadro. Con `-- --boot=salida.png` se prueba ese arranque solo. La exportación precompila los sombreadores (`shader_baker` en `export_presets.cfg`), y eso exige una pantalla y un controlador de verdad: con `--headless` se exportan sin precompilar.

## Carpetas

- `world/`: el patio, exportado de la web con `node tools/export-world.cjs` (servidor de desarrollo en :5180) y precocinado en `world.scn`.
- `assets/`: modelos (`guns/`, `fp_arms.glb`, soldado, héroe), texturas y los atlas de humo.
- `data/`: `weapons.json` (arsenal: `tools/export-guns.cjs`) y `locomotion.json` (captura de movimiento de las piernas).
- `sounds/`: los sonidos sintetizados de la web grabados a WAV (`tools/bake-sounds.cjs`) y los nuevos hechos a partir de su física (`tools/bake-foley.py`).
- `shaders/`: los materiales. La base de contenedores y suelo sale de `tools/port-container.py` y `tools/port-ground.py`; después se retocaron a mano, así que no conviene regenerarlos sin comparar.
- `scripts/`: el juego. Cada archivo empieza explicando qué hace.

| Parte | Scripts |
| --- | --- |
| Arranque, entorno y exposición | `boot`, `main`, `world`, `quality`, `meter`, `mirror`, `weigh` |
| Luz y detalle | `floods`, `lods`, `spark`, `seen`, `eye`, `programs` |
| Tiempo y aire | `weather`, `storm`, `rain`, `air` |
| Cuerpos y animación | `rig`, `gait`, `legs`, `hero`, `soldier`, `own_body`, `viewmodel`, `looks` |
| Armas | `weapons`, `mounts`, `beam`, `optics`, `bullets`, `muzzle_flash`, `armor`, `showcase` |
| Física | `phys`, `props`, `meld`, `debris`, `doors`, `grenades`, `ragdoll`, `lamps` |
| Combate | `game`, `enemy`, `player`, `assist`, `fx`, `sfx`, `haptics` |
| Mapas | `site`, `packs`, `hinged` |
| Zombis | `outbreak`, `zombie`, `horde`, `crowd_body`, `doll`, `barrier`, `rules` |
| Pantalla | `hud`, `menu`, `settings`, `progress`, `bench` |
| Comprobaciones | `checks` |

## Precocinado

`world/world.scn` es lo que se exporta: el patio con las mallas comprimidas por Godot y las texturas en WebP sin pérdida. Lo que en el patio estaba suelto (conos, palés, un bidón, un calzo) se recorta de las mallas fijas y `props.gd` lo devuelve como cuerpo físico. Hay que rehacerlo si cambia `world.gd`, y necesita un renderizador real (sin pantalla, Godot no guarda las instancias):

```
godot --path godot -s tools/bake_world.gd
godot --headless --path godot -s tools/bake_shade.gd   # solo si cambian el personaje, el soldado o un arma
```

`tools/bake-smoke.py` simula y graba los atlas del humo (`assets/smoke*`).

## Comprobaciones

Una imagen:

```
godot --path godot -- --shot=salida.png --frames=40 [--at=x,z,giro] [--cam] [--aim] [--crouch] [--noenemies] [--nohud] [--set=clave:valor,…] [--touch --mobile --dpi=225]
```

Una prueba con guion, sin ventana (`checks.gd` las tiene todas):

```
godot --headless --path godot --fixed-fps 60 -- --test=combat
```

`undead`, `perch` (zombis), `vault`, `drill`, `hop` (cuerpos), `leaks` (nadie se sale del mapa), `hides` (lo mismo con y sin descartar lo tapado) y `bench` (la prueba de rendimiento) prueban lo nuevo. `combat`, `waves`, `nades`, `nades2`, `doors`, `doors2`, `arsenal`, `walk`, `slide`, `loose`, `darkness`, `hurtai`, `tpaim` y `robot` prueban las reglas del juego; `lookvm`, `lookhero`, `looksoldier`, `lookui`, `skies` y `fxlook` dibujan y guardan imágenes. `seen`, `casters`, `cpu`, `strain`, `prof` y `proftrace` (estas dos con `--gpu-profile`) miden el coste.

Para mirar y medir sin volver a arrancar, `tools/live.gd` deja el juego abierto (`--test=live --live=<carpeta>`): ejecuta lo que se le deje en `ask.gd` y recarga los sombreadores al vuelo (`L.look`, `L.shot`, `L.fresh`, `L.cost`). `tools/price.gd` cuenta lo que cuesta cada material en una gráfica Adreno de verdad (con el compilador de Mesa), y `tools/whose.gd`, quién se lleva los píxeles de un cuadro.

`worker_pool/max_threads=24` en `project.godot` es necesario: con cuatro hilos, las tareas del renderizador se esperan unas a otras y el juego se queda congelado en el primer fotograma en primera persona.

## CI

`.github/workflows/android-apk.yml` (trabajo `godot`) exporta `operacion-tifon-godot.apk` y `operacion-tifon-godot-windows.exe` en cada push.
