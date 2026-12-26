extends CanvasLayer
## The first thing on the screen, at once: the game's name and how far it has come. Behind it the
## game is loaded on other threads and then shown to the graphics driver a few materials at a
## time. All of them together, on the first frame, was minutes of a dead screen on a phone, and
## nothing to tell it from a game that has hung.

var FILES := [Site.file_of(Settings.place()), "res://assets/character.glb", "res://assets/soldier.glb", "res://assets/fp_arms.glb", "res://assets/shades.res",
	"res://assets/guns/ar15.glb", "res://assets/guns/g18.glb", "res://assets/frag.glb", "res://assets/smoke.glb"] + Site.sheets(Settings.place()) + ["res://main.tscn"]
const BACK := Color(0.02, 0.016, 0.012)

var _view: Control
var _far := 0.0 # 0..1
var _shown := 0.0
var _what := "Cargando: " + Site.called(Settings.place())
var _held := [] # (what is loaded stays loaded until the game holds it)
var _t0 := Time.get_ticks_msec()
var _still := 0 # frames since the last step
var _undo := Callable()
var _half := false
var _told := false # (a check: say it all)
var _noted := ""
var _font: Font
var _bold: Font

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	for x in a:
		_told = _told or x.begins_with("--boot")
		if (x.begins_with("--shot") or x.begins_with("--test")) and not a.has("--boot") and not Settings.again: # (checks: straight in)
			get_tree().change_scene_to_file.call_deferred("res://main.tscn")
			return
	Engine.max_fps = 0
	_font = Hud._font("inter", 500)
	_bold = Hud._font("archivo", 800)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_draw_it)
	add_child(_view)
	_run()

func _process(dt: float) -> void:
	# (should the showing ever stop half way, the game is shown as it is: a slow frame is one frame)
	_still += 1
	if _undo.is_valid() and _still > 400:
		_undo.call()
		AudioServer.set_bus_mute(0, false)
		queue_free()
	if _view:
		_shown = move_toward(_shown, _far, maxf(dt * 0.6, (_far - _shown) * minf(1.0, dt * 6.0)))
		_view.queue_redraw()

func _draw_it() -> void:
	var s := _view.size
	_view.draw_rect(Rect2(Vector2.ZERO, s), BACK)
	var k := minf(s.x / 1280.0, s.y / 720.0)
	var x := s.x * 0.5 - 300.0 * k
	var y := s.y * 0.54
	_view.draw_string(_bold, Vector2(x, y - 34.0 * k), "OPERACIÓN TIFÓN", HORIZONTAL_ALIGNMENT_LEFT, -1, int(54 * k), Color(0.96, 0.92, 0.86))
	_view.draw_rect(Rect2(x, y, 600.0 * k, 3.0 * k), Color(1, 1, 1, 0.12))
	_view.draw_rect(Rect2(x, y, 600.0 * k * _shown, 3.0 * k), Color(1.0, 0.66, 0.3))
	_view.draw_string(_font, Vector2(x, y + 32.0 * k), _what, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * k), Color(0.96, 0.92, 0.86, 0.75))
	if _far > 0.0 or not Packs.bare():
		_view.draw_string(_font, Vector2(x, y + 32.0 * k), "%d %%" % roundi(_shown * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 600.0 * k, int(17 * k), Color(0.96, 0.92, 0.86, 0.75))
	if Time.get_ticks_msec() - _t0 > 9000:
		_view.draw_string(_font, Vector2(x, y + 60.0 * k), "La primera vez tarda más: los gráficos se preparan para este equipo", HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k), Color(0.96, 0.92, 0.86, 0.45))

func _frame() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _say(what: String, far: float) -> void:
	_what = what
	_far = far
	_still = 0
	Audit.step(what)
	if far >= 1.0:
		Trail.done()
	elif what != _noted:
		_noted = what
		Trail.at(what)
	if _told:
		print("boot %5d ms  %3d %%  %s" % [Time.get_ticks_msec() - _t0, roundi(far * 100.0), what])

func _run() -> void:
	AudioServer.set_bus_mute(0, true) # (no rain to hear before there is one to see)
	await _frame()
	await _frame()
	Trail.begin()
	if Packs.bare(): # (an update alone, on a device that never had the whole game)
		_ask_data()
		return
	if Packs.to_keep():
		print("kept: ", await Packs.keep(get_tree(), func(k: float) -> void: _say("Guardando los datos del juego: las próximas actualizaciones ocuparán muy poco", k)))
		_shown = 0.0
		_say("Cargando: " + Site.called(Settings.place()), 0.0)
	for k in ["primary", "secondary"]: # (what he comes with, on those threads too)
		var gun := "res://assets/guns/%s.glb" % Settings.kept_one(k)
		if not gun in FILES and ResourceLoader.exists(gun):
			FILES.insert(6, gun)
	var names := [] # (the pictures of guns and people, by name alone: skins.gd)
	for f: String in FILES:
		if f.ends_with(".glb"):
			names.append_array(Skins.stand(f))
	for f: String in FILES:
		ResourceLoader.load_threaded_request(f, "", true)
	for i in FILES.size():
		var part := []
		while ResourceLoader.load_threaded_get_status(FILES[i], part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_far = (i + (part[0] if part.size() > 0 else 0.0)) / FILES.size() * 0.4
			await get_tree().process_frame
		_held.append(ResourceLoader.load_threaded_get(FILES[i]))
		_say("Cargando: " + Site.called(Settings.place()), (i + 1.0) / FILES.size() * 0.4)
	names.clear()
	_say("Montando el escenario", 0.42)
	await _frame()
	var vp := get_viewport()
	vp.disable_3d = true
	var main: Node3D = (_held.back() as PackedScene).instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	_held.clear() # (it has all it needs: the light of a map, that it has put together its own way, was here twice)
	await _warm(main, main.eye)
	AudioServer.set_bus_mute(0, false)
	for x in OS.get_cmdline_user_args(): # (a check of this start alone: --boot=<picture>)
		if x.begins_with("--boot="):
			visible = false
			for i in 25: # (as it comes on, and once it has settled)
				await _frame()
				if i % 12 == 0:
					print("boot frame %d: meter %s light %s exposure %s" % [i, main.meter.value if main.meter else 0.0, main._lum, main.env.tonemap_exposure])
					_keep(get_viewport(), x.trim_prefix("--boot=").get_basename() + ("" if i == 0 else "_%d" % i) + ".png")
			get_tree().quit()
			return
	queue_free()

func _keep(of: Viewport, path: String) -> void:
	var i := of.get_texture().get_image()
	if i: # (none without a screen)
		i.save_png(path)

func _ask_data() -> void:
	var n := int(Packs.data()["n"])
	_what = "Esto es solo la actualización: instala antes el juego completo o elige sus datos (datos-%d)" % n
	_t0 = Time.get_ticks_msec() + (1 << 40)
	var b := Button.new()
	b.text = "Elegir el archivo de datos"
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 22)
	b.custom_minimum_size = Vector2(380, 60)
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 70)
	add_child(b)
	b.pressed.connect(func() -> void:
		b.disabled = true
		Packs.ask(get_tree(), func(say: String, _done: bool) -> void:
			_what = say
			b.disabled = false
			if not Packs.bare():
				b.queue_free()
				_what = "Datos listos: cierra el juego y vuelve a abrirlo"))

## Every material before the driver, a few a frame, with the bar moving in between.
func _warm(main: Node3D, vp: SubViewport) -> void:
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var was := get_tree().paused
	get_tree().paused = true
	var mirror: SubViewport = main.mirror
	var mm := mirror.render_target_update_mode if mirror else 0
	if mirror:
		mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var steps := {} # what a drawing needs that no other did -> the things that need it
	var lights := []
	for n in main.find_children("*", "VisualInstance3D", true, false):
		if n.is_queued_for_deletion():
			continue
		if n is Light3D and n.visible:
			lights.append(n)
			n.visible = false
		elif n is ReflectionProbe: # (once all is as it will be: site.gd)
			n.visible = false
		elif n is GeometryInstance3D and (n.visible or n.get_parent() is Fx): # (what flies about is hidden while there is none)
			var k := _key(n)
			if not steps.has(k):
				steps[k] = []
			steps[k].append(n)
			n.visible = false
	# the sky and what is done to the whole picture, one by one
	var env: Environment = main.env
	var parts := {}
	for q in [["background_mode", Environment.BG_COLOR], ["ambient_light_source", Environment.AMBIENT_SOURCE_COLOR], ["reflected_light_source", Environment.REFLECTION_SOURCE_DISABLED],
			["glow_enabled", false], ["fog_enabled", false], ["ssr_enabled", false], ["ssao_enabled", false]]:
		if env.get(q[0]) != q[1]:
			parts[q[0]] = env.get(q[0])
			env.set(q[0], q[1])
	if main.near: # (the game stands still and nothing of it is drawn yet: all its materials at once would stop everything)
		_say("Cargando las texturas de cerca", 0.44)
		await main.near.settle()
	_undo = func() -> void:
		for q: String in parts:
			env.set(q, parts[q])
		for k: String in steps:
			for g: Variant in steps[k]:
				if is_instance_valid(g):
					g.visible = true
		for l: Variant in lights:
			if is_instance_valid(l):
				l.visible = true
		if mirror:
			mirror.render_target_update_mode = mm
		if main.site:
			for p: ReflectionProbe in main.site.mirrors:
				p.visible = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_tree().paused = was
	_say("Preparando la imagen", 0.44)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _frame()
	if main.own:
		await main.own.find()
	for q: String in parts:
		_say("Preparando el cielo y el aire", _far + 0.005)
		env.set(q, parts[q])
		await _frame()
	# (the wet ground's mirror from here on: every material is another program there, and all of
	# them on one frame at the end was the longest stop of the start)
	if mirror:
		mirror.render_target_update_mode = mm
	await _frame()
	var i := 0
	var at_once := 1
	var ks := steps.keys()
	while i < ks.size():
		var t := Time.get_ticks_msec()
		for j in mini(at_once, ks.size() - i):
			for g: Variant in steps[ks[i]]: # (some may be gone since)
				if is_instance_valid(g):
					g.visible = true
			i += 1
		_say("Preparando los materiales · %d de %d" % [i, ks.size()], 0.48 + 0.36 * i / ks.size())
		await _frame()
		if i > ks.size() / 2 and not _half:
			_half = true
			for x in OS.get_cmdline_user_args():
				if x.begins_with("--boot="):
					_keep(vp, x.trim_prefix("--boot=").get_basename() + "_half.png")
		t = Time.get_ticks_msec() - t
		at_once = clampi(at_once * 2 if t < 60 else at_once / 2, 1, 16)
	_say("Encendiendo las luces", 0.88)
	for l: Variant in lights:
		if is_instance_valid(l):
			l.visible = true
	await _frame()
	_say("Mojando el suelo" if main.site == null else "Asentando el polvo", 0.94)
	await _frame()
	if main.site:
		await main.site.reflect(vp, main.game.beam, _frame)
	# behind the curtain still: what a fight shows; then the fog fills in, and the eye takes in the light that is really there
	# (it was dazzled by the half-dressed yard, and would come out of it before the player's eyes)
	get_tree().paused = was
	if main.herds: # (before the programs are asked for: it has some of its own)
		main.herds.now()
	_say("Ensayando el combate", 0.97)
	await main.game.rehearse(_frame, func() -> void: await Programs.all(main, _frame, func(k: float) -> void: _say("Preparando las luces", 0.97 + 0.03 * k)))
	if main.site: # (where one can walk to: asked for in the middle of a fight, it stopped it for half a second)
		for n in 30:
			if not main.site.places().is_empty():
				break
			await _frame()
	if main.seen:
		main.seen.begin()
	if main.near:
		main.near.begin()
	await Skins.settle(_frame)
	if main.hud and main.hud.menu:
		await main.hud.menu.warm(_frame)
	await Programs.done(func() -> void:
		_say("Terminando los programas de la gráfica", 0.999)
		await _frame())
	if main.between:
		await main.between.open(_frame)
	_say("Listo", 1.0)
	Programs.keep()
	main._trim()
	var t0 := Time.get_ticks_msec()
	for n in 24:
		main.lum_now()
		await _frame()
		if n >= 9 and Time.get_ticks_msec() - t0 > 1500:
			break

static func _key(g: GeometryInstance3D) -> String:
	var m: Mesh = null
	if g is MeshInstance3D:
		m = g.mesh
	elif g is MultiMeshInstance3D and g.multimesh:
		m = g.multimesh.mesh
	if m == null:
		return "none"
	var out := "%s %d %d" % ["many" if g is MultiMeshInstance3D else ("bones" if g is MeshInstance3D and g.skin else "one"), g.cast_shadow, m.get_surface_count()]
	for s in m.get_surface_count():
		var mat: Material = g.material_override
		if mat == null and g is MeshInstance3D:
			mat = g.get_surface_override_material(s)
		if mat == null:
			mat = m.surface_get_material(s)
		# (one shader is one program, whatever its colours; the engine's own materials differ by what they turn on)
		out += " %d:%d" % [(mat as ShaderMaterial).shader.get_rid().get_id() if mat is ShaderMaterial and mat.shader else (mat.get_rid().get_id() if mat else 0), m.surface_get_format(s) if m is ArrayMesh else 0]
	return out
