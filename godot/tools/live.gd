extends Node
## The game kept open and told what to do from outside: a map that takes half a minute to load is loaded once, and
## each picture, each change of a shader and each measure after it costs only itself.
##     godot --path . -- --test=live --live=<folder>          (a check: scripts/checks.gd)
## Whoever wants something leaves <folder>/ask.gd, the body of a function (the names below are at hand); what it says
## ends up in <folder>/said.txt, whose last line is "--". tools/live.sh does both.

var main: Node3D
var G: Game
var P: Player
var dir := ""
var _said := PackedStringArray()

func say(a: Variant, b: Variant = "", c: Variant = "", d: Variant = "", e: Variant = "", f: Variant = "") -> void:
	_said.append(" ".join([a, b, c, d, e, f].map(func(x: Variant) -> String: return str(x))).strip_edges())

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## The picture as it is, `n` frames from now.
func shot(name: String, n := 2) -> void:
	await frames(n)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")

## The player stands at (x, z), or (x, y, z), and looks at that.
func stand(at: Vector3, to: Vector3) -> void:
	P.respawn(at, atan2(at.x - to.x, at.z - to.z))
	var eye := at + Vector3(0, 1.6, 0)
	P.pitch = atan2(to.y - eye.y, Vector2(to.x - eye.x, to.z - eye.z).length())
	P.velocity = Vector3.ZERO

var _eye: Camera3D
func look(at: Vector3, to: Vector3, fov := 62.0) -> void:
	if _eye == null:
		_eye = Camera3D.new()
		_eye.cull_mask = P.cam.cull_mask
		_eye.near = 0.05
		_eye.far = 900.0
		_eye.compositor = P.cam.compositor
		add_child(_eye)
	_eye.fov = fov
	_eye.look_at_from_position(at, to, Vector3.UP if absf((to - at).normalized().y) < 0.99 else Vector3.RIGHT)
	_eye.current = true

func eyes() -> void: # (the player's own again)
	P.cam.current = true

## The files as they are on the disk now: shaders (and what they include), scripts.
func fresh(files: Array) -> void:
	for f: String in files:
		var r := load(f)
		var t := FileAccess.get_file_as_string(ProjectSettings.globalize_path(f))
		if r is Shader or r is ShaderInclude:
			r.code = t
		elif r is GDScript:
			r.source_code = t
			say(f, "reload", (r as GDScript).reload(true))
	for f: String in files:
		if f.ends_with("inc"): # (whoever includes it)
			for s in _all_shaders("res://shaders"):
				var r: Shader = load(s)
				var c := r.code
				if c.contains(".gdshaderinc"):
					r.code = c + " "
					r.code = c

func _all_shaders(d: String) -> Array:
	var o := []
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gdshader") and ResourceLoader.has_cached(d + "/" + f):
			o.append(d + "/" + f)
	for k in DirAccess.get_directories_at(d):
		o += _all_shaders(d + "/" + k)
	return o

## What a frame costs now: the middle of n of them, in ms: the drawing on the "card", the drawing's own work, the whole.
func cost(n := 9, skip := 2) -> Array:
	var vs: Array[RID] = main.eye.all()
	for v in vs:
		RenderingServer.viewport_set_measure_render_time(v, true)
	await frames(skip)
	var a := [[], [], []]
	for i in n:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		var g := 0.0
		var c := 0.0
		for v in vs:
			g += RenderingServer.viewport_get_measured_render_time_gpu(v)
			c += RenderingServer.viewport_get_measured_render_time_cpu(v)
		a[0].append(g)
		a[1].append(c)
		a[2].append((Time.get_ticks_usec() - t) / 1000.0)
	var o := []
	for x: Array in a:
		x.sort()
		o.append(snappedf(x[x.size() / 2], 0.01))
	return o

func asked() -> String:
	return main._asked()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var ask := dir + "/ask.gd"
	print(">> live ", Time.get_ticks_msec())
	FileAccess.open(dir + "/ready", FileAccess.WRITE).store_string("1")
	while true:
		if not FileAccess.file_exists(ask):
			await get_tree().process_frame
			continue
		var t := FileAccess.get_file_as_string(ask)
		DirAccess.remove_absolute(ask)
		_said.clear()
		var s := GDScript.new()
		var body := "\t" + "\n\t".join(t.split("\n"))
		s.source_code = "extends RefCounted\nvar L: Node\nvar main: Node3D\nvar G: Game\nvar P: Player\nfunc say(a: Variant, b: Variant = \"\", c: Variant = \"\", d: Variant = \"\", e: Variant = \"\", f: Variant = \"\") -> void:\n\tL.say(a, b, c, d, e, f)\nfunc go() -> void:\n" + body + "\n\tawait L.frames(1)\n"
		var t0 := Time.get_ticks_msec()
		if s.reload() == OK:
			var o: RefCounted = s.new()
			for k: String in ["main", "G", "P"]:
				o.set(k, get(k))
			o.set("L", self)
			await o.call("go")
		else:
			say("could not read it:\n" + s.source_code)
		say("--", Time.get_ticks_msec() - t0, "ms")
		var f := FileAccess.open(dir + "/said.part", FileAccess.WRITE)
		f.store_string("\n".join(_said) + "\n")
		f.close()
		DirAccess.rename_absolute(dir + "/said.part", dir + "/said.txt")

## As at a true start: what a fight shows, and every program for every light (scripts/programs.gd). What it took, in ms.
func warm(most := 20.0) -> int:
	var t := Time.get_ticks_msec()
	var frame := func() -> void:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	await G.rehearse(frame, func() -> void: await Programs.all(main, frame, func(_k: float) -> void: pass, most))
	return Time.get_ticks_msec() - t
