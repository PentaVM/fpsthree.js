class_name Settings
extends RefCounted
## The player's settings (settings.js): graphics, view, controls and interface, kept in
## user://ajustes.json. The menu (menu.gd) edits them; whoever listens to `changed` applies them.

const PATH := "user://ajustes.json"

class Bus:
	extends RefCounted
	signal changed(key: String, value: Variant)

static var bus := Bus.new()
static var v := {}
static var kept := true # (checks run on the defaults and write nothing)

const GUNS_1 := [["ar15", "AR-15 SPR · 5,56 mm, mira 3,6× y silenciador", "Fusiles de asalto"], ["ak47", "AK-47 · 7,62 mm, mira de hierro", "Fusiles de asalto"],
	["rifle1", "AK Táctico · 7,62 mm, punto rojo", "Fusiles de asalto"], ["m4a1", "M4A1 · 5,56 mm, mira de asa", "Fusiles de asalto"],
	["l119a2", "L119A2 · 5,56 mm, miras abatibles, tres acabados", "Fusiles de asalto"], ["urgi", "M4 URGI · 5,56 mm, guardamanos Geissele", "Fusiles de asalto"],
	["ak105", "AK-105 SAG MK3 · 5,45 mm, cargadores y culatas", "Fusiles de asalto"],
	["m16a2", "M16A2 · 5,56 mm, ráfaga de 3", "Fusiles de asalto"], ["scarl", "FN SCAR-L · 5,56 mm, mira de diópter", "Fusiles de asalto"],
	["g36c", "HK G36C · 5,56 mm, diópter en el asa", "Fusiles de asalto"], ["g36k", "HK G36K · 5,56 mm, visor 3× del asa", "Fusiles de asalto"],
	["l85a2", "L85A2 · bullpup, diópter", "Fusiles de asalto"], ["aug", "Steyr AUG A3 · bullpup, visor 1,5×", "Fusiles de asalto"], ["sig556", "SIG 556 · 5,56 mm", "Fusiles de asalto"],
	["m14", "M14 EBR · 7,62 mm semiautomático", "Tiradores"], ["svd", "SVD Dragunov · 7,62 mm, visor 4×", "Tiradores"], ["sr25", "SR-25 · 7,62 mm, visor 4×", "Tiradores"], ["m82", "Barrett M82A1 · .50 BMG, visor 6×", "Tiradores"],
	["uzi", "Uzi · 9 mm", "Subfusiles"], ["mp5", "HK MP5 · 9 mm", "Subfusiles"], ["ump45", "HK UMP45 · .45 ACP", "Subfusiles"], ["vector", "KRISS Vector · .45 ACP, 1100 dpm", "Subfusiles"], ["evo", "CZ Scorpion EVO 3 · 9 mm", "Subfusiles"],
	["m1014", "M1014 · escopeta semiautomática", "Escopetas"], ["rem31", "Remington 31 · escopeta de corredera", "Escopetas"], ["r870", "Remington 870 · escopeta de corredera", "Escopetas"], ["maverick", "Maverick 88 · bombeo, empuñadura de pistola", "Escopetas"]]
const GUNS_2 := [["g18", "Glock 18 · 9 mm automática"], ["m9", "Beretta M9 · 9 mm"], ["deagle", "Desert Eagle · .50 AE"], ["b93r", "Beretta 93R · 9 mm, ráfaga de 3"], ["tti", "TTI Combat Master · 9 mm"], ["p2011", "2011 Combat Master · .45 ACP"]]

# key: [default, section, label, choices | [min, max, step, format]]
static var SPEC := {
	"map": ["puerto", "Escenario", "Mapa", [["puerto", "Puerto de contenedores"], ["hospital", "Hospital Old Wenderley"], ["forest", "Casa del bosque"]]],
	"mode": ["combate", "Escenario", "Modo de juego", [["combate", "Combate · oleadas de soldados"], ["zombies", "Zombis · dinero, puertas y armas en las paredes"], ["abierto", "Zombis libre · todo el mapa y todo tu arsenal"]]],
	"level": ["regular", "Escenario", "Dificultad", [["recluta", "Recluta · fallan más y hacen menos daño"], ["regular", "Regular · equilibrada"], ["veterano", "Veterano · precisos y rápidos"], ["realista", "Realista · pocos impactos te tumban"]]],
	"life": [100, "Escenario", "Tu vida", [[100, "100 · normal"], [200, "200 · resistente"], [300, "300 · duro"], [500, "500 · acorazado"]]],
	"hour": ["noche", "Escenario", "Hora", [["noche", "Noche"], ["dia", "Día"]]],
	"weather": ["lluvia", "Escenario", "Clima", [["lluvia", "Tormenta · con lluvia"], ["seco", "Despejado · sin lluvia"]]],
	"quality": ["ultra", "Rendimiento", "Motor gráfico", [["ultra", "Ultra · todo (Forward+)"], ["alta", "Alta · misma imagen, motor más ligero"]]],
	"resolution": [1.0, "Rendimiento", "Resolución de la escena", [0.5, 1.5, 0.05, "%"]],
	"gsr": [1.0, "Rendimiento", "Snapdragon GSR (superresolución)", [[1.0, "No · se dibuja a tamaño completo"], [0.77, "Ultra calidad · dibuja al 77 %"], [0.67, "Calidad · dibuja al 67 %"], [0.59, "Equilibrado · dibuja al 59 %"], [0.5, "Rendimiento · dibuja al 50 %"]]],
	"between": [0, "Rendimiento", "Generación de imágenes (ZeroFG)", [[0, "No · todas se dibujan"], [2, "×2 · crea una por cada dibujada"], [3, "×3 · crea dos por cada dibujada"]]],
	"dynamicRes": [false, "Rendimiento", "Resolución automática", null],
	"goal": [60, "Rendimiento", "FPS que debe sostener", [[60, "60"], [90, "90"], [120, "120"], [30, "30"]]],
	"edges": [4, "Rendimiento", "Suavizado de bordes", [[4, "4× · bordes limpios"], [2, "2× · más ligero"], [0, "Solo filtro (FXAA)"]]],
	"wetMirror": [true, "Rendimiento", "Reflejos del suelo mojado", null],
	"torchShadow": [true, "Rendimiento", "Sombras de la linterna", null],
	"maxFps": [0, "Rendimiento", "Límite de FPS", [[0, "El de la pantalla"], [30, "30"], [60, "60"], [90, "90"], [120, "120"]]],
	"fps": [false, "Rendimiento", "Mostrar FPS", null],
	"res": [1.0, "", "", null], # how much of the resolution the automatic one had to leave it at, for the next start
	"sharpen": [0.8, "Gráficos", "Nitidez", [0.0, 2.0, 0.05, "%"]],
	"brightness": [0.0, "Gráficos", "Brillo", [-1.0, 1.5, 0.05, "ev"]],
	"clarity": [0.25, "Gráficos", "Claridad (menos niebla y sombras más abiertas)", [0.0, 1.0, 0.05, "%"]],
	"bloom": [1.0, "Gráficos", "Resplandor de luces", [0.0, 2.0, 0.05, "%"]],
	"grain": [0.5, "Gráficos", "Grano del sensor", [0.0, 1.0, 0.05, "%"]],
	"wetLens": [0.4, "Gráficos", "Agua en la lente", [0.0, 1.0, 0.05, "%"]],
	"vignette": [0.6, "Gráficos", "Viñeta", [0.0, 1.0, 0.05, "%"]],
	"lens": [0.0, "Gráficos", "Distorsión de lente (cámara de pecho)", [0.0, 1.0, 0.05, "%"]],
	"scopeBlur": [1.0, "Gráficos", "Desenfoque alrededor de la mira", [0.0, 1.0, 0.05, "%"]],
	"primary": ["ar15", "Arsenal", "Arma principal", GUNS_1],
	"secondary": ["g18", "Arsenal", "Pistola", GUNS_2],
	"fit": [{}, "", "", null], # what each gun wears (mounts.gd): no row of its own
	"view": [1, "Vista y arma", "Cámara", [[1, "Tercera persona (dinámica)"], [0, "Primera persona"]]],
	"tpDist": [1.0, "Vista y arma", "Distancia de la cámara (3ª persona)", [0.7, 1.5, 0.05, "%"]],
	"shoulder": [1, "Vista y arma", "Hombro (3ª persona)", [[1, "Derecho"], [-1, "Izquierdo"]]],
	"fov": [104, "Vista y arma", "Campo de visión", [85, 115, 1, "°"]],
	"carry": [2, "Vista y arma", "Posición del arma", [[0, "Alta"], [1, "Estándar"], [2, "Compacta"], [3, "Baja (lista)"]]],
	"headBob": [1.0, "Vista y arma", "Movimiento de cámara", [0.0, 1.5, 0.05, "%"]],
	"weaponSway": [1.0, "Vista y arma", "Balanceo del arma", [0.0, 1.5, 0.05, "%"]],
	"sens": [1.0, "Controles", "Sensibilidad", [0.3, 2.5, 0.05, "x"]],
	"aimSens": [0.55, "Controles", "Sensibilidad apuntando", [0.2, 1.2, 0.05, "x"]],
	"invertY": [false, "Controles", "Invertir eje vertical", null],
	"aimAssist": [0.6, "Controles", "Asistencia de apuntado (táctil y mando)", [0.0, 1.0, 0.05, "%"]],
	"vibration": [0.7, "Controles", "Vibración", [0.0, 1.0, 0.05, "%"]],
	"gyro": [0, "Controles", "Giroscopio (móvil)", [[0, "No"], [1, "Solo al apuntar"], [2, "Siempre"]]],
	"gyroSens": [1.0, "Controles", "Sensibilidad del giroscopio", [0.3, 2.5, 0.05, "x"]],
	"touchCurve": [0.5, "Controles", "Aceleración táctil (giros rápidos)", [0.0, 1.0, 0.05, "%"]],
	"crouchToggle": [true, "Controles", "Agacharse alterna (en vez de mantener)", null],
	"sprintToggle": [false, "Controles", "Correr alterna (en vez de mantener)", null],
	"volume": [1.0, "Interfaz", "Volumen", [0.0, 1.0, 0.05, "%"]],
	"minimap": [true, "Interfaz", "Minimapa", null],
	"minimapSize": [1.0, "Interfaz", "Tamaño del minimapa", [0.7, 1.5, 0.05, "%"]],
	"minimapRotate": [true, "Interfaz", "Minimapa gira con la vista", null],
	"crosshair": [true, "Interfaz", "Retícula de cadera", null],
	"hudScale": [1.0, "Interfaz", "Tamaño de la interfaz", [0.6, 1.5, 0.05, "%"]],
	"hudOpacity": [0.9, "Interfaz", "Opacidad de los botones", [0.25, 1.0, 0.05, "%"]],
	"camo": ["none", "Desafíos", "Camuflaje del arma", []],
	"reticle": ["cross", "Desafíos", "Retícula de cadera", []],
}
# what each does, in the player's words: written under its name in the menu
const WHAT := {
	"map": "Dónde se juega. El puerto es abierto y grande; el hospital, pasillos a oscuras; la casa, un bosque con una cabaña en medio.",
	"mode": "Contra quién y con qué reglas. Se aplica al empezar en el mapa.",
	"level": "Puntería, daño y número de enemigos, y lo que tardas en recuperarte.",
	"life": "Los puntos de vida con los que empiezas. Más vida aguanta más impactos en cualquier modo.",
	"hour": "De noche hay focos, linterna y poca vista; de día, sol y te ven de lejos. La casa del bosque vuelve a empezar al cambiarla; el hospital está siempre a oscuras.",
	"weather": "Con tormenta hay lluvia, truenos, suelo mojado y menos vista. Despejado también es lo más ligero.",
	"quality": "«Alta» y «Ultra» dibujan el mismo juego con dos motores. En el móvil «Alta» va mucho más rápido; «Ultra» es el de PC. Entra al reiniciar.",
	"resolution": "Cuántos puntos se dibujan antes de llevarlos a la pantalla. Es lo que más pesa: al 80 % la gráfica trabaja un tercio menos y casi no se nota.",
	"gsr": "El escalador de Qualcomm: dibuja la escena más pequeña y la lleva a la pantalla rehaciendo los bordes. Es lo que más FPS da.",
	"between": "Crea imágenes entre dos dibujadas para que el movimiento sea más fluido. Solo trabaja cuando la gráfica no llega a los FPS de la pantalla. Añade un poco de retraso al mando.",
	"dynamicRes": "Si los FPS caen, baja la resolución lo justo y la vuelve a subir en cuanto puede. La imagen se reescala con un filtro que conserva los bordes.",
	"goal": "Los FPS que la resolución automática intenta no perder.",
	"edges": "Quita los dientes de sierra de los bordes. Menos es más ligero, sobre todo en móviles modestos.",
	"wetMirror": "El suelo mojado del puerto refleja contenedores, focos y soldados. Sin ellos se dibuja la escena una vez menos cuando llueve.",
	"torchShadow": "Lo que ilumina tu linterna proyecta sombra. Sin ellas la linterna pesa menos.",
	"maxFps": "Un tope calienta menos el móvil y gasta menos batería, y así los FPS no caen al rato de jugar.",
	"fps": "Enseña arriba los fotogramas por segundo y lo que tarda cada imagen.",
	"sharpen": "Realza los detalles finos. Muy alta marca los bordes.",
	"brightness": "Aclara u oscurece toda la imagen.",
	"clarity": "Menos niebla y sombras más abiertas: se ve más, con menos ambiente.",
	"bloom": "El halo de los focos, los disparos y las explosiones.",
	"grain": "El ruido fino de una cámara de verdad, más visible a oscuras.",
	"wetLens": "Gotas y regueros sobre el objetivo cuando llueve. A 0 no se dibujan y la imagen es algo más ligera.",
	"vignette": "Oscurece un poco las esquinas.",
	"lens": "Curva la imagen como una cámara de pecho.",
	"scopeBlur": "Al apuntar con visor, desenfoca lo que queda fuera de él.",
	"primary": "La primera arma con la que sales.",
	"secondary": "La que llevas en la funda.",
	"view": "Tercera persona ves a tu soldado; al apuntar la cámara se acerca. Primera persona, desde sus ojos.",
	"tpDist": "Lo lejos que queda la cámara de tu soldado.",
	"shoulder": "Sobre qué hombro mira la cámara. En partida se cambia con X.",
	"fov": "Cuánto abarca la vista. Más grados ven más a los lados y todo parece más lejos.",
	"carry": "Dónde sostienes el arma sin apuntar. Más baja tapa menos.",
	"headBob": "Cuánto se mueve la vista al andar y correr. A 0 marea menos.",
	"weaponSway": "Cuánto se mecen las manos y el arma al moverte y al girar.",
	"sens": "Lo rápido que gira la vista con el dedo, el ratón o el mando.",
	"aimSens": "Lo mismo mientras apuntas, respecto a la normal.",
	"invertY": "Arrastrar hacia arriba mira hacia abajo.",
	"aimAssist": "Frena un poco la mira al pasar sobre un enemigo. No afecta al ratón.",
	"vibration": "Fuerza de la vibración al disparar y al recibir.",
	"gyro": "Mueve la mira inclinando el teléfono.",
	"gyroSens": "Cuánto gira la vista al inclinar el teléfono.",
	"touchCurve": "Un gesto rápido gira más que uno lento con el mismo recorrido.",
	"crouchToggle": "Un toque te agacha y otro te levanta. Si no, solo mientras pulsas.",
	"sprintToggle": "Un toque empieza a correr y otro para. Si no, solo mientras pulsas.",
	"volume": "El de todo el juego.",
	"minimap": "El plano de la esquina, con los enemigos que se han dejado oír.",
	"minimapSize": "Lo grande que es ese plano.",
	"minimapRotate": "Arriba siempre es hacia donde miras. Si no, arriba es el norte.",
	"crosshair": "La marca del centro cuando no apuntas.",
	"hudScale": "Tamaño de botones, vida, munición y avisos.",
	"hudOpacity": "Lo visibles que son los botones táctiles.",
	"camo": "La pintura de tus armas. Se ganan con los desafíos de abajo.",
	"reticle": "La forma de la marca del centro. Se ganan con los desafíos.",
}
const SECTIONS := ["Escenario", "Rendimiento", "Gráficos", "Arsenal", "Vista y arma", "Controles", "Interfaz", "Desafíos"]

static var again := false # (this is not the first ground of this run: what was chosen in the menu counts, not the command line)

## The map to play on: as the command line says, or as it was chosen; the yard, if that one is not here.
static func place() -> String:
	Packs.gather()
	var p := _place()
	return p if Packs.has(p) else "puerto"

## One of them as it was kept, before any is read (boot.gd).
static func kept_one(k: String) -> String:
	var d: Variant = read_json(PATH)
	return d[k] if d is Dictionary and d.get(k) is String else SPEC[k][0]

static func _place() -> String:
	if not again:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--map="):
				return a.trim_prefix("--map=")
	if v.has("map"):
		return v["map"]
	var d: Variant = read_json(PATH)
	return d["map"] if d is Dictionary and d.get("map") is String else SPEC["map"][0]

static func boot(mobile: bool) -> void:
	SPEC["camo"][3].clear()
	SPEC["reticle"][3].clear()
	for k in Progress.CAMOS:
		SPEC["camo"][3].append([k, Progress.CAMOS[k]["name"]])
	for k in Progress.RETICLES:
		SPEC["reticle"][3].append([k, Progress.RETICLES[k]])
	if mobile: # (the same picture from the renderer made for phones; Ultra is there to be chosen)
		SPEC["quality"][0] = "alta"
		SPEC["gsr"][0] = 0.67
		SPEC["between"][0] = 2
		SPEC["dynamicRes"][0] = true # (sixty frames first: a phone's points are too small to miss a few of them)
	for k in SPEC:
		v[k] = SPEC[k][0]
	if not kept:
		return
	var d: Variant = read_json(PATH)
	if d is Dictionary:
		for k in SPEC:
			if not d.has(k):
				continue
			var def: Variant = SPEC[k][0]
			var x: Variant = d[k]
			if def is bool and x is bool or def is String and x is String or def is Dictionary and x is Dictionary:
				v[k] = x
			elif (def is float or def is int) and (x is float or x is int):
				v[k] = int(x) if def is int else float(x)
		if d.get("sight") is float and d["sight"] == 1.0 and not d.has("fit"): # (until apk-40 only the AR-15 had two)
			v["fit"] = {"ar15": {"sight": "holo"}}
		# apk-34 and 35 put every phone on Ultra, and some never got to draw a frame: once, they all go
		# back to the lighter renderer. What is chosen from here on stays.
		if mobile and int(d.get("since", 0)) < 36:
			v["quality"] = "alta"
			write_json(PATH, kept_as())
		if mobile and int(d.get("since", 0)) < 47: # (it was off unless asked for, and now it is on unless refused)
			v["dynamicRes"] = true
			write_json(PATH, kept_as())
		if mobile and int(d.get("since", 0)) < 48: # (what was refused was the dear one, that gave back little)
			v["between"] = 2
			write_json(PATH, kept_as())

static func kept_as() -> Dictionary:
	var d := v.duplicate()
	d["since"] = 48
	return d

static func read_json(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(p))

static func write_json(p: String, d: Variant) -> void:
	if not kept:
		return
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

static func put(k: String, x: Variant) -> void:
	if not SPEC.has(k) or v[k] == x:
		return
	v[k] = x
	write_json(PATH, kept_as())
	bus.changed.emit(k, x)

static func reset() -> void:
	for k in SPEC:
		put(k, SPEC[k][0])

static func show(k: String) -> String:
	var x: float = v[k]
	match SPEC[k][3][3]:
		"%":
			return "%d %%" % roundi(x * 100.0)
		"ev":
			return ("%+.2f EV" % x).replace(".", ",")
		"x":
			return ("%.2f×" % x).replace(".", ",")
	return "%d°" % roundi(x)
