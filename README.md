# Operación Tifón — tirador en primera persona

Una terminal de contenedores de noche, en pleno tifón, vista desde una cámara de pecho (lente gran angular,
lluvia sobre la imagen, niebla volumétrica, suelo mojado reflectante). Llevas un AR-15 con silenciador, mira
telescópica (aumento 3,6×, retícula iluminada) y mira holográfica, con tus propios brazos y cuerpo de soldado
(o cualquiera de las otras 28 armas del **Arsenal**: fusiles, tiradores con visor, subfusiles, escopetas y pistolas),
y te enfrentas a oleadas de soldados con IA que te buscan por el patio y te disparan. Vida para ti y para
ellos; recompensas entre oleadas.

El fusil y las manos se dibujan en un pase propio, nítido y sin desenfoque de movimiento; la escena tampoco
lleva desenfoque al girar. Cada disparo mueve el cerrojo, expulsa un casquillo (el cartucho del propio
modelo) que rebota y suena en el suelo, y deja su impacto según la superficie: chispas, polvo de pintura y
agujero en el acero de los contenedores; agua, gravilla y cráter en el suelo; neblina y gotas de sangre en
los cuerpos. Trazadoras cada cuatro balas. Recarga táctica (con bala en recámara, 30+1) o en vacío (con
golpe al retén del cerrojo), con el cargador vacío cayendo al suelo.

Las manos agarran el fusil de verdad: los vértices del propio guante hacen de hitbox, la palma se apoya
sobre la empuñadura y el guardamanos hasta tocarlos, y cada falange se cierra hasta topar con la malla del
arma (el índice entra en el guardamonte y se apoya en el gatillo). El fusil va alto en pantalla y responde
al movimiento con muelles: inercia al girar y al acelerar, cabeceo con cada paso, balanceo en reposo,
animación al sacarlo y postura de carrera. La cámara también se inclina al girar y al moverse de lado,
cabecea al frenar, se hunde con cada pisada, tiembla con cada disparo y con cada herida, y abre el campo
de visión al correr.

Puedes agacharte (C, o el botón AGACHAR): bajas el pecho, vas más lento, disparas más agrupado y eres un
blanco más pequeño. Correr tiene botón propio en el móvil (CORRER) y Mayús en el teclado. Con V (o MIRA)
la telescópica se abate al costado en su montura y apuntas por la holográfica, sin aumento; con B (o ARMA)
cambias la posición del arma: alta, estándar, compacta o baja. Al apuntar con la telescópica, el mundo
alrededor del ocular se ve desenfocado, no negro. Un minimapa (M) muestra los muros del patio y a los
enemigos: rojo si te ven, naranja si te buscan.

En Pausa → Ajustes se configuran los gráficos (calidad, resolución de la escena, resolución dinámica,
nitidez, distorsión de lente (apagada por defecto), brillo, claridad, grano, agua en la lente, viñeta, resplandor, desenfoque de
la mira), la vista y el arma (campo de visión, posición, mira, movimiento de cámara, balanceo), los
controles (sensibilidades, invertir eje, agacharse/correr alternos, asistencia de apuntado, giroscopio,
curva de respuesta táctil) y la interfaz (minimapa, retícula, tamaño y opacidad, FPS). Se guardan en el
dispositivo.

**Asistencia de apuntado** (mando y táctil; con ratón se desactiva): la vista se frena al pasar sobre un
enemigo visible, sigue un poco al blanco mientras giras y, al entrar en la mira, la centra hacia el pecho.
Su fuerza se ajusta (0 la apaga). El **giroscopio** puede mover la vista solo al apuntar o siempre.

El sonido es sintetizado: disparo suprimido con cola de eco en los contenedores, disparos enemigos con
retumbo, chasquido supersónico y silbido de las balas que pasan cerca (la vista se oscurece un instante
cuando te tiran encima), ruido del equipo al correr, al apuntar, al cambiar de mira y al agacharte, y
pisadas más suaves agachado.

**Enemigos**: la mayoría pelea desde cobertura (corren al costado de un contenedor fuera de tu línea de
tiro, esperan, se asoman a disparar una o dos ráfagas y vuelven), algunos flanquean por tu costado
(desde la oleada 2) y otros cargan de frente (desde la oleada 3). Un herido se repliega a una cobertura
más lejana, y el primero que te ve avisa por radio a los demás. Los soldados lejanos (o pequeños en la
pantalla) se dibujan con una versión ligera del modelo, con una décima parte de los triángulos.

Los marcadores de impacto distinguen cuerpo, cabeza y baja ("TIRO A LA CABEZA", rachas ×2, ×3…), con su
sonido. En el móvil el juego **vibra** al disparar, acertar, recibir daño, recargar y morir (Ajustes →
Controles → Vibración). En Ajustes → Gráficos, la **prueba de rendimiento** recorre el patio 20 s con
soldados, mide los FPS medios y del 1 % más lento y la resolución dinámica, y recomienda (y aplica) la
calidad o resolución adecuada para tu móvil.

**Más detalles**: F (o tocar el contador de munición) revisa el arma; sin balas ni reserva el arma se baja y
el gatillo hace clic en seco hasta la próxima oleada. Los arcos rojos de daño siguen apuntando al tirador
mientras giras. Al morir, la pantalla final muestra oleada, bajas, tiros a la cabeza, precisión y tiempo,
con tus récords en este dispositivo. En Ajustes → Interfaz se pueden **mover y redimensionar los botones
táctiles**; en Gráficos hay **perfiles rápidos** (Rendimiento, Equilibrado, Máxima). El juego se pausa y
silencia solo al salir de la app o cambiar de ventana.

**Tercera persona dinámica** (por defecto; `T` o el botón 3ª/1ª cambia): la cámara va bien a la derecha y
un poco por encima del hombro del personaje (el modelo del jugador, con todos sus triángulos), para que el
arma se vea a la derecha de la imagen. Choca con los contenedores sin atravesarlos y cambia de hombro con
`X`. **Al apuntar sigue en tercera persona**: se acerca sobre el hombro y hace zoom según la mira del arma
(más con la telescópica, menos con la holográfica o las de hierro), y la retícula se cierra con un punto
rojo al centro; las balas van a donde está la retícula. La cámara ya no se balancea con los pasos ni
abre el campo de visión al correr, y usa una lente recta: nada se deforma al moverse rápido. Una luz de
relleno suave solo sobre el personaje (como la de un camarógrafo) hace que se vea contra las farolas.

**Brazos del personaje**: el codo es una bisagra de verdad (el brazo gira en el plano hombro-codo-muñeca)
y el giro de la mano se reparte a lo largo del antebrazo, así que hombros, codos y muñecas ya no se
"parten". Con el fusil los codos salen del cuerpo como en un agarre real (el del gatillo a unos 45°,
el de apoyo bajo el guardamanos y con la mano adelantada). Con pistola, los dos pulgares van hacia
delante por el lado izquierdo del armazón, debajo de la corredera, y los dedos de apoyo envuelven los de
la mano de tiro. El personaje se mueve con **animaciones de captura de movimiento** (ver abajo), se
agacha, se asoma, se desliza, recarga, lanza granadas y cae al morir; los disparos salen de su fusil.

*Cómo se anima el personaje* (`locomotion.js` + `character.js`, como en los shooters en tercera persona):

- **Piernas, cadera y balanceo** salen de clips de captura de movimiento: reposo, caminar, trotar,
  agachado quieto y agachado caminando (Quaternius, CC0) y caminar hacia atrás (base de datos de mocap de
  la CMU). Se convirtieron al esqueleto del personaje en unidades de largo de pierna (`assets/locomotion.json`)
  y se aplican con **IK de dos huesos** en cada pierna: los pies no patinan.
- **Blend space por velocidad y dirección:** las zancadas se mezclan en fase según la velocidad; hacia
  atrás usa sus propios clips. Para los costados se gira la cadera y el resto lo hacen las zancadas
  (*orientation warping*). Parado, si giras mucho la cámara, el personaje da pasos para girar
  (*turn in place*).
- **Capa superior aparte** (como un *layered blend per bone* + *aim offset*): el pecho apunta hacia la mira,
  la columna reparte el giro, el hombro de apoyo se adelanta, las clavículas se suben, y la cabeza baja y
  se inclina sobre la culata. La culata va en el hueco del hombro y la mejilla sobre ella, con el ojo
  detrás del ocular de la mira.
- **Posiciones del fusil:** listo bajo (*low ready*) al estar quieto, al hombro al apuntar o disparar
  (vuelve a bajar 0,9 s después), cruzado en el pecho al correr (*port arms*), y recarga con el cargador
  frente al pecho.
- **Granada:** el fusil pasa a la mano izquierda, apuntando al suelo junto a la cadera. La derecha saca la
  granada del portagranadas, la lleva atrás por encima del hombro con el torso girado y la suelta por
  arriba (sale a los 0,62 s). El brazo sigue el gesto cruzando el cuerpo y la mano vuelve a la empuñadura
  (1,1 s en total).

**Granadas** (`G` o GRANADA; `H` o HUMO): dos de cada al empezar y una más de cada por oleada superada
(máximo 3). La de fragmentación rebota, rueda y estalla a los 2,9 s con fogonazo, metralla, polvo y onda
expansiva (también te hiere a ti). La de humo suelta una nube densa durante 9 s que tapa la vista: los
soldados no te ven ni te disparan a través de ella.

**Arsenal** (Pausa → Ajustes → Arsenal): llevas un arma principal y una pistola, y en partida cambias entre
ellas con `1`/`2`, la rueda del ratón o el botón ⇄. Cada arma tiene su cadencia, daño, dispersión, retroceso,
cargador, sonido y modo de fuego (automático, semiautomático, ráfaga de 3 o corredera), y se ve con sus
triángulos y texturas originales, a escala real respecto de las manos. Las miras de hierro son las del propio
modelo (la línea de mira pasa por sus aberturas); las que tienen óptica apuntan por ella.

| Grupo | Armas |
|---|---|
| Fusiles de asalto | AR-15 SPR (telescópica 3,6× y holográfica, supresor), AK-47, AK Táctico (punto rojo), M4A1, M16A2 (ráfaga de 3), FN SCAR-L, HK G36C, HK G36K (visor 3× del asa), L85A2 (bullpup), Steyr AUG A3 (bullpup, visor 1,5×), SIG 556 |
| Tiradores | M14 EBR, SVD Dragunov (visor 4×), SR-25 (visor 4×), Barrett M82A1 (.50 BMG, visor 6×) |
| Subfusiles | Uzi, HK MP5, HK UMP45, KRISS Vector, CZ Scorpion EVO 3 |
| Escopetas | M1014 (semiautomática), Remington 31, Remington 870 y Mossberg Maverick 88 (corredera: se acciona tras cada disparo) |
| Pistolas | Glock 18 (automática), Beretta M9, Desert Eagle, Beretta 93R (ráfaga de 3), TTI Combat Master |

Las pistolas se recargan con corredera y las escopetas cartucho a cartucho. Las manos son articuladas (tres
falanges por dedo): el índice entra en el guardamonte sobre el gatillo y la mano de apoyo se cierra sobre el
guardamanos, o sobre la mano de tiro en las pistolas. En primera persona, al lanzar una granada la mano
derecha suelta el arma, saca la granada del chaleco y la lanza por arriba mientras el arma baja en la izquierda.

**Movimiento**: `Q`/`E` (o ◀ ▶) para **asomarte** por una esquina; agacharte corriendo hace un
**deslizamiento**. **Balas que atraviesan**: el acero de un contenedor es fino, una bala lo cruza de lado a
lado (no a lo largo) y llega con algo más de la mitad del daño. **Reflectores**: tres disparos a la cabeza
de un mástil la apagan (chispas, cristal, chisporroteo); esa zona queda a oscuras y los soldados ven
mucho menos lejos ahí. **Tormenta dinámica**: rachas y calmas que cambian la lluvia, la niebla y el viento;
un relámpago marca a todos los soldados en el radar. **Contenedores con puertas** junto a los pasillos (`F`
o el botón PUERTA para abrir o cerrar): dentro está oscuro, y con las puertas cerradas nadie te ve,
aunque las balas siguen atravesando la chapa; un soldado que llega a una puerta cerrada la abre.

**Desafíos** (Pausa → Ajustes → Desafíos): diez retos que se acumulan entre partidas (bajas, tiros a la
cabeza, granadas, bajas a través de contenedores, reflectores, deslizamientos, oleada 5, precisión, bajas
desde dentro de un contenedor…) desbloquean **camuflajes del fusil** (Tormenta, Óxido, Naval, Arena,
Tifón, Oro) y **retículas** (Punto, Círculo, Cruz fina, Ángulos). Se guardan en el dispositivo.

**Física real** ([Rapier](https://rapier.rs), en WebAssembly, a 60 pasos por segundo): los contenedores,
pilas, mástiles, techos y el muelle son sólidos de su altura real. Por el patio hay conos, bidones, cajas y
garrafas con masa, rebote, fricción y vuelco, que chocan entre ellos y contra los muros: se derriban a tiros,
salen volando con las granadas y se empujan al andar. Las granadas rebotan y ruedan contra todo lo que hay.

**Ragdoll**: al morir, cada enemigo pasa a ser un cuerpo físico de 12 piezas (pelvis, abdomen, pecho, cabeza,
brazos, antebrazos, muslos y espinillas, unos 85 kg en total) unidas por articulaciones con su rango real:
rodillas y codos que solo doblan hacia un lado, caderas y hombros con más giro hacia delante que hacia atrás,
cuello y columna con poco juego. El impacto que lo mata empuja la parte exacta alcanzada (con más fuerza
cuanto más pesado es el calibre) y conserva la velocidad que llevaba si iba corriendo; cae doblando las rodillas, se queda
apoyado contra un contenedor, rueda por el suelo. Las granadas lanzan los cuerpos, las balas los mueven, y su
fusil cae aparte como un objeto más. Los cuerpos se quedan 45 s (o hasta que el soldado hace falta para la
siguiente oleada: se recicla primero el que lleva más tiempo y está fuera de la vista).

**Zonas de impacto**: cada enemigo lleva 17 cápsulas pegadas a sus huesos (cabeza, cuello, pecho y hombros,
abdomen, pelvis, brazos, antebrazos, muslos, espinillas y pies) que siguen su postura de verdad: si se asoma
solo el hombro, solo le das en el hombro, y los antebrazos tapan el pecho cuando apunta. El daño depende de
la zona: cabeza como la cabeza del arma, cuello ×0,8 de ese daño, pecho ×1,08 del daño al torso, abdomen
×0,95, pelvis ×0,9, brazos ×0,9 y antebrazos ×0,75 del daño a extremidades, muslos ×1,05, espinillas ×0,85 y
pies ×0,6.

**Reacción al impacto**: ningún impacto pasa sin efecto, y depende de la zona, del lado y del calibre. En el
pecho se echa atrás y gira hacia el lado alcanzado; en el abdomen o la pelvis se dobla; en un brazo le hace
girar y baja el fusil; en una pierna cae sobre esa rodilla un momento; en la cabeza (si sobrevive) le da un
latigazo. Los calibres pesados (escopetas, tiradores, .50) lo ponen de rodillas. Mientras se recupera no
dispara, va más lento y retrocede un paso por el golpe; un impacto en el brazo le obliga a volver a apuntar.
Las granadas que no matan lo aturden y le doblan las rodillas.

**Casco y chaleco**: el casco (nivel IIIA) cubre la parte de arriba, la nuca y los lados de la cabeza, no la
cara; el chaleco lleva una placa delante y otra detrás (nivel III) sobre el pecho, no en los hombros, los
costados ni el abdomen. Lo que paran depende del calibre:

| Munición | Casco | Placa | Placa rota |
|---|---|---|---|
| Pistola 9 mm y .45 | la para | la para | pasa (60 % del daño) |
| Escopeta (perdigones) | la para | la para | la para |
| .50 AE (Desert Eagle) | pasa 1 de cada 3 (70 %) | la para | pasa (70 %) |
| Fusil 5.56 | pasa (85 %) | la para y se agrieta | pasa (80 %) |
| Fusil 7.62 | pasa (90 %) | la para y se agrieta más | pasa (85 %) |
| .50 BMG (M82) | pasa | la atraviesa y la rompe | pasa |

Lo que se para salta en chispas con un golpe metálico y aun así hace daño contuso (entre un 10 % y un 40 %) y
lo echa atrás; la marca de impacto sale azul. Cada placa aguanta unas dos balas de fusil antes de romperse
(aviso «PLACA ROTA»). Un impacto en el casco puede arrancárselo: sale volando como objeto físico y desde
entonces la cabeza queda al descubierto.

**Heridas que se quedan**: lo que no lo mata le cambia el resto del combate.
- **Pierna**: cojea (la pierna herida casi no dobla, apoya poco en ella y el cuerpo se le va hacia ese lado),
  ya no corre y va más lento; deja de flanquear o de cargar y pelea desde cubierto.
- **Brazo izquierdo** (el que sujeta el guardamanos): le cuelga y dispara con una mano, más bajo y mucho
  menos preciso.
- **Brazo derecho** (el del gatillo): le tiembla, apunta más despacio y falla más; si recibe bastante
  (dos balas de fusil o una pesada) **suelta el fusil**, que cae al suelo como objeto físico, y se va a
  cubierto sujetándose el brazo; desarmado ya no dispara, se queda agachado y huye a otra cobertura si
  lo encuentras cerca. Sigue contando como hostil: hay que ir a por él.
- **Poca vida** (menos de 35): se mueve agachado y despacio, encogido.

**Herido en el suelo**: un disparo que lo mataría (no en la cabeza ni en el cuello, ni a través de una
pared) a veces (30 %) lo tira al suelo vivo: queda sentado hacia atrás, apoyado en la mano izquierda, con
el fusil en la derecha. Pide refuerzos por radio (los demás van a por ti), se arrastra hacia atrás hasta
una cobertura si tiene una a menos de 6 m, y desde el suelo dispara ráfagas cortas con una sola mano
(menos precisas). Cualquier bala lo remata; si no, se desangra en 35–55 s.

**Disparos y objetos bajos**: las balas ya no chocan con una pared invisible sobre los conos, barreras
o cubos: cada obstáculo tiene su altura real, y una bala pasa por encima o pega en su tapa. Los enemigos
también te ven por encima de ellos, salvo que estés agachado detrás de una barrera.

## Jugar en el ordenador

```bash
npm install
npm run dev          # http://127.0.0.1:5173/
```

| Acción | Teclado y ratón |
|---|---|
| Mover / correr | `W A S D` · `Shift` |
| Mirar | ratón (clic en la pantalla para capturarlo) |
| Disparar | clic izquierdo o `Espacio` (mantener = ráfaga) |
| Apuntar | clic derecho (mantener) o `Z` (alternar) |
| Recargar | `R` |
| Agacharse / deslizarse | `C` o `Ctrl` (corriendo = deslizamiento) |
| Asomarse | `Q` / `E` (mantener) |
| Granada / humo | `G` / `H` |
| Arma principal / pistola | `1` / `2` o rueda del ratón |
| Abrir puerta · revisar el arma | `F` |
| Tercera / primera persona · cambiar de hombro | `T` · `X` |
| Mira · posición del arma · minimapa | `V` · `B` · `M` |
| Pausa | `P` o botón II |

Mando: palanca izquierda mueve, derecha mira, `LT` corre.

## Controles táctiles (móvil / APK)

Horizontal. **Pulgar izquierdo**: palanca flotante en la mitad izquierda (empújala al borde para correr).
**Pulgar derecho**: arrastra para mirar; **FUEGO** dispara (mantén y arrastra el mismo pulgar para seguir
apuntando mientras disparas); **APUNTAR** alterna mira; **RECARGAR**; **II** pausa. También: **CORRER**,
**AGACHAR** (corriendo = deslizarse), **GRANADA** y **HUMO** (con las que te quedan), **⇄** cambia entre el arma
principal y la pistola, **◀ ▶** asomarse, **3ª/1ª** cambia la cámara, y **ABRIR/CERRAR** aparece junto a la puerta de un contenedor.

## Parámetros útiles (URL)

`?quality=high|medium|low` (por defecto `high`; en móvil el gobernador de resolución ajusta solo los píxeles),
`?grain=0..1` (grano del sensor, 0,45 por defecto), `?wet=0..1` (agua sobre la lente, 0,3 por defecto),
`?blur=1` (vuelve a activar el desenfoque de movimiento de la cámara).

## Windows

Descarga `operacion-tifon-windows.exe` de la última release
(https://github.com/PentaVM/fpsthree.js/releases/latest/download/operacion-tifon-windows.exe) y ábrelo: es
portable, no se instala. Si Windows SmartScreen avisa (la app no está firmada), pulsa «Más información» →
«Ejecutar de todas formas». Se abre a pantalla completa (F11 alterna ventana) y usa la tarjeta gráfica
dedicada si la hay. En Pausa están «Pantalla completa» y «Salir del juego». Los ajustes se guardan entre
partidas.

Es el mismo juego (`www/`) dentro de una ventana de Electron (`desktop/`). Para compilarlo:

```bash
npm ci
npm run desktop:prepare          # www/ → desktop/www
cd desktop && npm ci
npm start                        # probarlo en el ordenador
npm run dist:win                 # dist/operacion-tifon-windows.exe (también compila desde Linux)
```

La GitHub Action compila el APK y el `.exe` en cada push y los publica juntos en una release.

## APK de Android

No se puede compilar un APK sin el Android SDK, así que el repositorio incluye todo lo necesario:

```bash
npm install
npm run android:prepare      # www/ + proyecto Android (Capacitor) con horizontal e inmersivo
# con Android Studio: abre android/ y Run ▸ ejecutar en el móvil
# o por línea de comandos (JDK 17 + Android SDK): cd android && ./gradlew assembleDebug
```

O, sin instalar nada: sube el repositorio a GitHub y ejecuta el flujo **Actions ▸ Android APK** (se lanza
solo al subir a `main` o a ramas `penta/**`); el `.apk` queda como artefacto (`app-debug.apk`; se instala
copiándolo al móvil).

`www/` va empaquetado con esbuild (el juego y la parte de three.js que usa, minificados: ~1,1 MB de JS en
vez de los 16 MB de three.js completos) y los modelos llevan texturas WebP (13 MB en vez de 43 MB).

## Estructura

- `template/typhoon-container-terminal/` el juego: `main.js` (render y cableado), `game.js` (combate, IA, oleadas),
  `viewmodel.js` + `armsrig.js` + `grasp.js` (fusil y brazos en pantalla, agarre con colisión, recarga), `rifle.js` (el AR-15 y su mira),
  `soldiermodel.js` (enemigos, cuerpo del jugador y brazos), `effects.js` (casquillos, cargadores, chispas,
  humo, sangre, impactos, trazadoras), `physics.js` (el mundo físico, Rapier), `ragdoll.js` (los cuerpos de los caídos), `hitzones.js` (zonas de impacto), `armor.js` (casco y placas), `physprops.js` (objetos con física), `minimap.js` (minimapa), `settings.js` + `menu.js` (ajustes), `aimassist.js` (asistencia de apuntado), `haptics.js` (vibración), `bench.js` (prueba de rendimiento), `player.js` (movimiento y
  cámara dinámica), `actors.js` (materiales y fogonazos), `hud.js` (interfaz y controles
  táctiles), `gunsound.js` (disparos sintetizados), `assets/*.glb` (modelos).
- `locomotion.js` + `assets/locomotion.json` (animaciones de captura de movimiento del personaje),
  `character.js` (el personaje en tercera persona: IK de piernas, postura de tiro, recarga, lanzamiento).
- `weapons.js` + `assets/weapons/*.glb` (el arsenal: las 29 armas de la tabla de arriba, con su cadencia, daño,
  retroceso, modo de fuego, sonido, mira y visor). La lista del menú Arsenal está en `settings.js`.
  `grenades.js` (granadas), `challenges.js` + `records.js` (desafíos y récords), `doors.js` (puertas de los
  contenedores) y `lamps.js` (reflectores que se apagan).
- `_vm.html` admite `&w=<arma>` (p. ej. `&w=m9&reload=0.9`) y `&shells=n` (recarga de escopeta);
  `_guns.html` (solo desarrollo) muestra las armas con sus piezas y miras.
- `_rag.html` (solo desarrollo): un soldado y un contenedor para probar el ragdoll:
  `__drop({ J: [0, 0, 25], at: "chest" | "head" | "legs", vel, blast })`, `__run(s)` y `__view("side")`;
  y las zonas y reacciones de un soldado vivo: `__stand({ aim })`, `__zones(true)` (las dibuja),
  `__shoot([x, y, z], [x, y, z], k, calibre)`, `__live(s)`, `__look("side")`, `__wound({ legL, armL, armR,
  low, unarmed })` y `__walk(s, velocidad)`.
- `_char.html` (solo desarrollo): el personaje aislado, con `__sim({fwd, side, aim, crouch, run, throw…}, s)`
  y `__view(...)` / `__game(...)` para verlo desde cualquier ángulo o desde la cámara del juego.
- `_vm.html` (solo desarrollo): el fusil y las manos aislados, desde cualquier ángulo y en cualquier momento
  de la recarga (`?view=side&reload=1.2`).
- `scripts/` servidor de desarrollo y `build-www.mjs`; `scripts/anim/retarget.mjs` regenera `locomotion.json`
  desde los clips originales (instrucciones en su cabecera); `scripts/weapons/bake.mjs` saca las armas de
  sus paquetes originales y genera `assets/weapons/` (`node scripts/weapons/bake.mjs`). Los paquetes no van en el
  repositorio: se buscan en `template/_rawguns/` o en la ruta de las variables `LPP`, `OBUR1`, `OBUR2`, `OBUR8`,
  `RIFLE1` y `REM31`; `scripts/weapons/guns.mjs` dice de qué paquete sale cada arma, cómo se coloca y qué piezas
  se mueven.

Créditos y licencias de los modelos: ver `CREDITS.md`.
