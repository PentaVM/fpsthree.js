# Operación Tifón — tirador en primera persona

Una terminal de contenedores de noche, en pleno tifón, vista desde una cámara de pecho (lente gran angular,
lluvia sobre la imagen, niebla volumétrica, suelo mojado reflectante). Tienes un AR-15 con mira holográfica,
brazos con mangas largas y guantes, y te enfrentas a oleadas de soldados con IA que te buscan por el patio y
te disparan. Vida para ti y para ellos; recompensas entre oleadas.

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
| Apuntar | clic derecho (mantener) o `Q` (alternar) |
| Recargar | `R` |
| Pausa | `P` o botón II |

Mando: palanca izquierda mueve, derecha mira, `LT` corre.

## Controles táctiles (móvil / APK)

Horizontal. **Pulgar izquierdo**: palanca flotante en la mitad izquierda (empújala al borde para correr).
**Pulgar derecho**: arrastra para mirar; **FUEGO** dispara (mantén y arrastra el mismo pulgar para seguir
apuntando mientras disparas); **APUNTAR** alterna mira; **RECARGAR**; **II** pausa.

## Parámetros útiles (URL)

`?quality=high|medium|low` (por defecto `high`; en móvil el gobernador de resolución ajusta solo los píxeles),
`?tex=2048|1024` (resolución de las texturas procedurales de ropa/guantes, 4096 por defecto).

## APK de Android

No se puede compilar un APK sin el Android SDK, así que el repositorio incluye todo lo necesario:

```bash
npm install
npm run android:prepare      # www/ + proyecto Android (Capacitor) con horizontal e inmersivo
# con Android Studio: abre android/ y Run ▸ ejecutar en el móvil
# o por línea de comandos (JDK 17 + Android SDK): cd android && ./gradlew assembleDebug
```

O, sin instalar nada: sube el repositorio a GitHub y ejecuta el flujo **Actions ▸ Android APK**; el `.apk`
queda como artefacto (`app-debug.apk`; se instala copiándolo al móvil).

## Estructura

- `template/typhoon-container-terminal/` el juego: `main.js` (render y cableado), `game.js` (combate, IA, oleadas),
  `viewmodel.js` + `armsrig.js` (fusil y brazos en pantalla), `soldier.js` + `soldiermodel.js` (enemigos),
  `hud.js` (interfaz y controles táctiles), `gunsound.js` (disparos sintetizados), `assets/*.glb` (modelos).
- `scripts/` servidor de desarrollo y `build-www.mjs`.

Créditos y licencias de los modelos: ver `CREDITS.md`.
