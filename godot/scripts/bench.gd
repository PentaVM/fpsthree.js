class_name Bench
extends Node
## The performance test: twenty seconds walking the map with soldiers in it, every frame timed as the
## game is really played, the card's time and the processor's each on its own; then a few seconds
## standing still with each costly thing put away in turn, to know what it takes. All of it goes into
## a report to be sent.

var length := 20.0
const EACH := 1.1 # (seconds each thing stays put away)
var on := false
var game: Game
var player: Player
var hud: Hud
var main: Node
var report := ""
var _t := 0.0
var _path := PackedVector3Array()
var _i := 0
var _last := 0
var _rows: Array[PackedFloat32Array] = [] # a frame each: whole, card, drawing (processor), game, physics
var _slow: Array = [] # the slowest: ms, when, card, processor, new pipelines
var _made := 0
var _vps: Array[RID] = []
var _draws := 0.0
var _tris := 0.0
var _parts: Array = [] # name, how to put it away, how to bring it back
var _k := -1
var _k_t := 0.0
var _card := PackedFloat32Array()
var _costs: Array = []
var _base := 0.0
var _from := 0
var _game := 0.0
var _steps := 0 # when the frame's first step of the physics began
var _physics := 0.0 # and what all of them took

func _ready() -> void: # (the engine's own count of the game's time has the wait for the screen in it)
	get_tree().process_frame.connect(func() -> void:
		_from = Time.get_ticks_usec()
		_physics = (_from - _steps) / 1000.0 if _steps > 0 else 0.0
		_steps = 0)
	# (the engine tells the worst step of each second, and not what they take)
	get_tree().physics_frame.connect(func() -> void:
		if _steps == 0:
			_steps = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void: _game = (Time.get_ticks_usec() - _from) / 1000.0)

func _route() -> bool:
	for k in 40:
		var a := randf() * TAU
		var d := randf_range(45, 75)
		var p := player.global_position + Vector3(cos(a) * d, 0, sin(a) * d)
		_path = game.find_path(player.global_position, p)
		var len := 0.0
		for i in range(1, _path.size()):
			len += _path[i].distance_to(_path[i - 1])
		if len > (14.0 if game.site and k > 25 else 35.0):
			return true
	return false

func start() -> void:
	game.restart()
	if not _route():
		return
	game.held_back = true
	if not game.undead:
		for u in [0.3, 0.5, 0.7, 0.95]:
			var q := _path[clampi(roundi(u * (_path.size() - 1)), 1, _path.size() - 1)]
			game.debug_spawn(q.x + (0.0 if game.site else 2.0), q.z, q.y)
	_vps = main.eye.all()
	for v in _vps:
		RenderingServer.viewport_set_measure_render_time(v, true)
	on = true
	_t = 0.0
	_i = 1
	_k = -1
	_rows.clear()
	_slow.clear()
	_costs.clear()
	_draws = 0.0
	_tris = 0.0
	_made = _pipelines()
	_last = Time.get_ticks_usec()

func stop() -> void:
	if _k >= 0 and _k < _parts.size():
		_parts[_k][2].call()
	_k = -1
	for v in _vps:
		RenderingServer.viewport_set_measure_render_time(v, false)
	on = false
	player.force_move = Vector2.ZERO
	game.held_back = false

static func _pipelines() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(k)
	return n

func _gpu() -> float:
	var g := 0.0
	for v in _vps:
		g += RenderingServer.viewport_get_measured_render_time_gpu(v)
	return g

func _process(dt: float) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	_t += dt
	game.hp = game.full_hp
	if _k >= 0:
		_apart(dt)
		return
	hud.toast("PRUEBA DE RENDIMIENTO · %d s" % ceili(length - _t), 0.2)
	if _t > 1.0: # (the first second warms up)
		var cpu := RenderingServer.get_frame_setup_time_cpu()
		for v in _vps:
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(v)
			_draws += RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) + RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			_tris += RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) + RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var row := PackedFloat32Array([ms, _gpu(), cpu, _game, _physics])
		_rows.append(row)
		var made := _pipelines()
		_slow.append([ms, _t, row[1], row[2] + row[3] + row[4], made - _made])
		_made = made
		_slow.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		_slow.resize(mini(_slow.size(), 5))
	else:
		_made = _pipelines()
	var p := Vector2(player.global_position.x, player.global_position.z)
	if p.distance_to(Enemy.flat(_path[_i])) < 1.2:
		_i += 1
		if _i >= _path.size():
			_path.reverse()
			_i = 1
	var to := Enemy.flat(_path[_i]) - p
	var y := atan2(-to.x, -to.y)
	player.yaw += wrapf(y - player.yaw, -PI, PI) * minf(1.0, dt * 3.0)
	player.pitch = lerpf(player.pitch, 0.0, minf(1.0, dt * 2.0))
	player.force_move = Vector2(0, 1)
	if _t >= length + 1.0:
		player.force_move = Vector2.ZERO
		_things()
		_k = 0
		_k_t = 0.0
		_card.clear()

## What can be put away without the rest changing.
func _things() -> void:
	var eye := func(n: Node3D) -> Array: return [func() -> void: n.visible = false, func() -> void: n.visible = true]
	_parts = [["", func() -> void: pass, func() -> void: pass]]
	if main.mirror:
		_parts.append(["Reflejos del suelo mojado", func() -> void: main.mirror.on(false), func() -> void: main.mirror.on(true)])
	for q: Array in [["Air", "Niebla y haces de luz"], ["Rain", "Lluvia"], ["Props", "Objetos sueltos"]]:
		var n := main.get_node_or_null(String(q[0])) as Node3D
		if n and n.visible:
			_parts.append([q[1]] + eye.call(n))
	var men: Array = game.enemies.filter(func(e: Node3D) -> bool: return e.visible)
	if not men.is_empty():
		_parts.append(["Soldados", func() -> void:
			for e: Node3D in men:
				e.visible = false, func() -> void:
			for e: Node3D in men:
				e.visible = true])
	if game.vm.visible:
		_parts.append(["Tus manos y tu arma"] + eye.call(game.vm))
	_parts.append(["Interfaz", func() -> void: hud.visible = false, func() -> void: hud.visible = true])

func _apart(dt: float) -> void:
	hud.toast("MIDIENDO CADA EFECTO · %d de %d" % [_k + 1, _parts.size()], 0.2)
	if _k_t == 0.0:
		_parts[_k][1].call()
	_k_t += dt
	if _k_t > EACH * 0.45: # (the card's clock runs a few frames late)
		_card.append(_gpu())
	if _k_t < EACH or _card.size() < 4:
		return
	_parts[_k][2].call()
	_card.sort()
	var mid := _card[_card.size() / 2]
	if _k == 0:
		_base = mid
	else:
		_costs.append([_parts[_k][0], maxf(0.0, _base - mid)])
	_k += 1
	_k_t = 0.0
	_card.clear()
	if _k >= _parts.size():
		_k = -1
		_done()

func _done() -> void:
	stop()
	var n := maxi(1, _rows.size())
	var sum := [0.0, 0.0, 0.0, 0.0, 0.0]
	var all := PackedFloat32Array()
	for r in _rows:
		all.append(r[0])
		for i in 5:
			sum[i] += r[i] / n
	all.sort()
	var k := maxi(1, all.size() / 100)
	var low := 0.0
	for i in mini(k, all.size()):
		low += all[all.size() - 1 - i]
	var avg: float = 1000.0 / maxf(sum[0], 0.001)
	var hz := maxf(0.0, DisplayServer.screen_get_refresh_rate())
	if is_nan(hz):
		hz = 0.0
	var cpu: float = maxf(sum[3] + sum[4], sum[2]) # (the game and the drawing of the frame before go side by side)
	var by := "screen"
	if sum[1] > sum[0] * 0.8:
		by = "card"
	elif sum[3] + sum[4] + sum[2] > sum[0] * 0.75:
		by = "cpu"
	_costs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var advice := {
		"card": "Limita la gráfica: la resolución de la escena es lo que más cambia los FPS aquí.",
		"cpu": "Limita el procesador: bajar la resolución no daría más FPS.",
		"screen": "Ni la gráfica ni el procesador van al límite: los FPS los pone la pantalla."}[by] as String
	var out := {"avg": avg, "low": 1000.0 * k / maxf(low, 0.001), "ms": sum[0], "gpu": sum[1], "draw": sum[2], "game": sum[3], "physics": sum[4], "cpu": cpu,
		"draws": _draws / n, "tris": _tris / n, "costs": _costs, "slow": _slow, "advice": advice, "hz": hz,
		"vram": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		"tex": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		"buf": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
		"ram": _own()}
	_write(out, all)
	hud.menu.result(out)

## The megabytes that the whole game holds (a finished game does not count its own; the system does).
static func _own() -> float:
	var own := OS.get_static_memory_usage() / 1048576.0
	if own < 1.0 and OS.has_feature("linuxbsd") or OS.has_feature("android"):
		own = _said("/proc/%d/status" % OS.get_process_id(), "VmRSS")
	return own

## What the system says of its memory, in megabytes (0: it does not say).
static func _said(file: String, what: String) -> float:
	var out := []
	if OS.execute("cat", [file], out) != 0 or out.is_empty():
		return 0.0
	for l in String(out[0]).split("\n"):
		if l.begins_with(what + ":"):
			return l.get_slice(":", 1).strip_edges().to_float() / 1024.0
	return 0.0

## The same in plain words, for whoever is to look into it: nothing in it but the machine and the numbers.
func _write(r: Dictionary, all: PackedFloat32Array) -> void:
	var l := PackedStringArray()
	var at := func(u: float) -> float: return all[clampi(int(u * all.size()), 0, all.size() - 1)] if all.size() else 0.0
	var vs: Vector2i = main.get_viewport().get_visible_rect().size
	l.append("PRUEBA DE RENDIMIENTO · %s · %s" % [Site.called(Settings.place()), Settings.v["mode"]])
	var has := maxf(0.0, float(OS.get_memory_info()["physical"]) / 1048576.0)
	var free := maxf(0.0, float(OS.get_memory_info()["available"]) / 1048576.0)
	if OS.has_feature("android"): # (there the engine does not ask)
		has = _said("/proc/meminfo", "MemTotal")
		free = _said("/proc/meminfo", "MemAvailable")
	l.append("Equipo: %s %s · %s × %d · RAM %d MB (libres %d)" % [OS.get_name(), OS.get_model_name(), OS.get_processor_name(), OS.get_processor_count(), int(has), int(free)])
	l.append("Gráfica: %s · %s · %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), RenderingServer.get_current_rendering_method()])
	if not Trail.out.is_empty():
		l.append("Apartado en este equipo: %s · %s" % [", ".join(Trail.out), Trail.why])
	l.append("Pantalla: %d×%d a %.0f Hz · ventana %d×%d · escena al %.0f %%" % [DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y, r["hz"], get_window().size.x, get_window().size.y, 100.0 * main.eye.size.y / maxi(1, get_window().size.y)])
	l.append("FPS: media %.1f · 1 %% peor %.1f · imagen %.2f ms (mitad %.2f, 95 %% %.2f, 99 %% %.2f, peor %.2f)" % [r["avg"], r["low"], r["ms"], at.call(0.5), at.call(0.95), at.call(0.99), at.call(1.0)])
	l.append("Gráfica %.2f ms · procesador: dibujar %.2f, juego %.2f, física %.2f ms" % [r["gpu"], r["draw"], r["game"], r["physics"]])
	l.append("Dibujos %d · triángulos %d · memoria de vídeo %d MB (texturas %d, geometría %d, resto %d) · RAM del juego %d MB" % [int(r["draws"]), int(r["tris"]), int(r["vram"]), int(r["tex"]), int(r["buf"]), int(r["vram"] - r["tex"] - r["buf"]), int(r["ram"])])
	if main.near:
		var w: Vector2 = main.near.weight()
		l.append("Texturas del mapa: %d MB cargadas de %d" % [int(w.x), int(w.y)])
	l.append("Quieto, la gráfica tarda %.2f ms. Lo que se lleva cada cosa:" % _base)
	for c: Array in r["costs"]:
		l.append("  %s: %.2f ms" % c)
	l.append("Las imágenes más lentas:")
	for s: Array in r["slow"]:
		l.append("  %.1f ms a los %.1f s (gráfica %.1f, procesador %.1f, efectos preparados %d)" % s)
	report = "\n".join(l)
	var f := FileAccess.open("user://informe.txt", FileAccess.WRITE)
	if f:
		f.store_string(report)
