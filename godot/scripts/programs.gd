class_name Programs
extends Node3D
## Every material asks the card for a program of its own for each kind of light that may fall on it: none, one
## lamp, several, a blast, the lightning. The engine makes each when it is first drawn, and until it is done draws the
## thing with one made for all of them, five or ten times as slow: a second or two of crawling at the first torch, the
## first blast, the first bolt. So they are all asked for here, behind the loading screen: a copy of one thing of each
## kind, a finger's width across, stands before the eye in each of those lights at once.

const APART := 2.5
const R := 0.9 # (how far each of these lamps reaches: its own copies and no others)
var _kept := []
var _cells: Array[Vector3] = [] # where each light is
var _lamps: Array[Light3D] = []

## frame: to wait for one; said: told how far it has come (0..1); most: seconds at the longest.
static func all(main: Node3D, frame: Callable, said: Callable, most := 20.0) -> void:
	var p := Programs.new()
	main.add_child(p)
	await p._go(main, frame, said, most)
	p.queue_free()

## What the card's driver has made of them is kept for the next start, that then takes a third as long. The engine wrote
## all of it again (170 MB) each time it had grown by three, in the middle of the game, with everything waiting meanwhile;
## and wrote a few bytes too many after it, for which it was not accepted at the next start and all was made anew. So it
## is written once, when all of them are made (before the game is shown, or when it is left), and cut where it ends.
## (project.godot: how much more there has to be for the engine to write it by itself. When the driver says that it holds
## less than before, the engine takes that for as much as a number can be: so it is more than any number it has.)
const CHUNK := "rendering/rendering_device/pipeline_cache/save_chunk_size_mb"
static func keep() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var often: float = ProjectSettings.get_setting(CHUNK, 3.0)
	ProjectSettings.set_setting(CHUNK, 0.0)
	# (it looks whether there is anything new when a program is made: this is one)
	var s := RDShaderSource.new()
	s.source_compute = "#version 450\nlayout(local_size_x = 1) in;\nlayout(push_constant, std430) uniform P { vec4 p; } u;\nlayout(set = 0, binding = 0, std430) buffer B { vec4 b; } o;\nvoid main() { o.b = u.p; }\n"
	var code := rd.shader_compile_spirv_from_source(s)
	if code and code.compile_error_compute == "":
		var sh := rd.shader_create_from_spirv(code)
		if sh.is_valid():
			var p := rd.compute_pipeline_create(sh)
			if p.is_valid():
				rd.free_rid(p)
			rd.free_rid(sh)
	ProjectSettings.set_setting(CHUNK, often)

## The kept file cut where what it holds ends; true once there is nothing more to do to it.
static var _was_long := -1
static func trim() -> bool:
	var at := ""
	if not DirAccess.dir_exists_absolute("user://vulkan"):
		return false
	for f in DirAccess.get_files_at("user://vulkan"):
		if f.begins_with("pipelines.%s." % RenderingServer.get_current_rendering_method()) and f.ends_with(".cache"):
			at = "user://vulkan/" + f
	if at == "":
		return false
	var f := FileAccess.open(at, FileAccess.READ)
	if f == null:
		return false
	var long := f.get_length()
	f.seek(4)
	var end := 48 + f.get_32() # (its header: what it is, how long, its sum, the card, the driver)
	f.close()
	if long < end or long != _was_long: # (being written)
		_was_long = long
		return false
	if long > end and long - end < 1 << 20:
		f = FileAccess.open(at, FileAccess.READ_WRITE)
		if f:
			f.resize(end)
			f.close()
			print("kept programs: %.1f MB, cut by %d bytes" % [end / 1048576.0, long - end])
	return true

## When it was written, and how long it is.
static func mark() -> String:
	var o := ""
	if DirAccess.dir_exists_absolute("user://vulkan"):
		for f in DirAccess.get_files_at("user://vulkan"):
			o += "%s %d %d " % [f, FileAccess.get_modified_time("user://vulkan/" + f), FileAccess.get_size("user://vulkan/" + f)]
	return o

## Until the last of them is made, and not only asked for. They are made by a few threads of the engine's pool, as many as
## it lends to work that can wait, one after another; when as many tasks of ours are all in hand at once, none of those
## threads has a program left. What was written (keep) while seven of them were still at it cost those seven: the driver
## gave them up, and what they were for was drawn with the slow one for the rest of the session. And whatever was not yet
## made then was not kept either, and was made again at every start.
static func done(frame: Callable, most := 40.0) -> void:
	var t0 := Time.get_ticks_msec()
	var n := int(ProjectSettings.get_setting("threading/worker_pool/max_threads", -1))
	if n <= 0:
		n = OS.get_processor_count()
	n = clampi(int(n * float(ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio", 0.3))), 1, maxi(1, n - 1))
	var job := {"in": 0, "over": false}
	var lock := Mutex.new()
	var ids := []
	for i in n:
		ids.append(WorkerThreadPool.add_task(func() -> void:
			lock.lock()
			job["in"] += 1
			if job["in"] >= n: # (the last one in lets them all go itself: what draws may be waiting for one of these threads)
				job["over"] = true
			lock.unlock()
			while not job["over"] and Time.get_ticks_msec() - t0 < most * 1000.0:
				OS.delay_msec(4), false, "all made"))
	while not job["over"] and Time.get_ticks_msec() - t0 < most * 1000.0:
		await frame.call()
	job["over"] = true
	for id: int in ids:
		while not WorkerThreadPool.is_task_completed(id):
			await frame.call()
		WorkerThreadPool.wait_for_task_completion(id)

static func made() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)

func _go(main: Node3D, frame: Callable, said: Callable, most: float) -> void:
	var t0 := Time.get_ticks_msec()
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	# one of each kind, and the lamps that are there put out
	var kinds := {}
	for n in main.find_children("*", "VisualInstance3D", true, false):
		if n is Light3D:
			if n.visible:
				_kept.append(n)
				n.visible = false
		elif n is GeometryInstance3D and not is_ancestor_of(n):
			_sort(n, kinds)
	var one: Array = []
	for k: String in kinds:
		one.append(kinds[k])
	_lights(main, c)
	var suns := [null]
	if main.site == null:
		suns = [main.weather._sun] if main.weather.day and main.weather._sun in _kept else ([null, main.storm._light] if main.weather.wet else [null])
	# (a few at a time: each is drawn once with the slow one)
	var many := 0
	var i := 0
	for sun: Variant in suns:
		if sun:
			sun.visible = true
		var from := 0
		while from < one.size():
			var here: Array[GeometryInstance3D] = []
			for g: GeometryInstance3D in one.slice(from, from + 6):
				if is_instance_valid(g):
					for at in _cells:
						here.append(_copy(g, at + Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), 0)))
			await frame.call()
			await frame.call()
			for g in here:
				g.queue_free()
			from += 6
			many += 6
			said.call(0.7 * many / float(one.size() * suns.size()))
			if Time.get_ticks_msec() - t0 > most * 700.0:
				break
		if sun:
			sun.visible = false
	for l: Variant in _kept:
		if is_instance_valid(l):
			l.visible = true
	for l in _lamps:
		l.queue_free()
	# and until the card has them
	var was := -1
	while Time.get_ticks_msec() - t0 < most * 1000.0:
		var now := made()
		if now == was:
			i += 1
			if i > 10:
				break
		else:
			i = 0
		was = now
		said.call(0.7 + 0.3 * (Time.get_ticks_msec() - t0) / (most * 1000.0))
		await frame.call()

## Each light in a place of its own: none; one lamp, two (with the pattern of a lens, as all that move or stand by the
## yard have); the same and a blast's.
func _lights(main: Node3D, c: Camera3D) -> void:
	var f := -c.global_basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var side := Vector3(-f.z, 0, f.x)
	var eye := c.global_position
	var glass := preload("res://world/noise_cells.res")
	var plans := [[0, 0, true], [1, 0, true], [2, 0, true], [0, 1, true], [1, 1, true], [2, 1, true]]
	if main.site == null and main.weather.day: # (its floods are out: there is a torch, the lamp of a container, a blast)
		plans = [[0, 0, true], [1, 0, true], [0, 1, true], [1, 1, true]]
	elif main.site == null: # (two of the yard's floods have a plain glass)
		plans += [[1, 0, false], [2, 0, false], [1, 1, false], [2, 1, false]]
	for i in plans.size():
		var at := eye + f * 9.0 + side * ((i % 4) - 1.5) * APART + Vector3(0, 0.6 + (i / 4) * APART - (0.0 if main.site == null else 1.2), 0)
		_cells.append(at)
		for j in int(plans[i][0]):
			var l := SpotLight3D.new()
			l.spot_range = R
			l.spot_angle = 60.0
			l.shadow_enabled = true
			l.light_projector = glass if plans[i][2] else null
			_lamp(l, at - f * 0.5 + side * 0.1 * j)
			l.look_at(at)
		if plans[i][1]:
			var o := OmniLight3D.new()
			o.omni_range = R
			o.shadow_enabled = true
			_lamp(o, at - f * 0.4)

func _lamp(l: Light3D, at: Vector3) -> void:
	l.light_energy = 0.01
	l.light_cull_mask = OwnLight.falls(l.light_cull_mask)
	add_child(l)
	l.global_position = at
	_lamps.append(l)

static func _sort(g: GeometryInstance3D, kinds: Dictionary) -> void:
	var m: Mesh = null
	if g is MeshInstance3D:
		m = g.mesh
	elif g is MultiMeshInstance3D and g.multimesh:
		m = g.multimesh.mesh
	if m == null or m.get_surface_count() == 0 or (g.custom_aabb.size.length() > 60.0 and not g is MultiMeshInstance3D):
		return
	var how := "%s %d %d %d" % ["many" if g is MultiMeshInstance3D else ("bones" if g.skin else "one"), int(g.cast_shadow), int(g.global_basis.determinant() < 0.0), int(g.layers & 0xFFFFF)]
	if g is MultiMeshInstance3D:
		how += " %s%s" % [g.multimesh.use_colors, g.multimesh.use_custom_data]
	for s in m.get_surface_count():
		var mat: Material = g.material_override
		if mat == null and g is MeshInstance3D:
			mat = g.get_surface_override_material(s)
		if mat == null:
			mat = m.surface_get_material(s)
		var k := "%s %d %d" % [how, (mat as ShaderMaterial).shader.get_rid().get_id() if mat is ShaderMaterial and mat.shader else (mat.get_rid().get_id() if mat else 0), m.surface_get_format(s) if m is ArrayMesh else 0]
		if not kinds.has(k):
			kinds[k] = g

func _copy(g: GeometryInstance3D, at: Vector3) -> GeometryInstance3D:
	var n: GeometryInstance3D
	var box := g.get_aabb()
	if g is MultiMeshInstance3D:
		n = MultiMeshInstance3D.new()
		n.multimesh = g.multimesh
		box = g.multimesh.get_aabb()
	else:
		n = MeshInstance3D.new()
		n.mesh = g.mesh
		for s in g.mesh.get_surface_count():
			n.set_surface_override_material(s, g.get_surface_override_material(s))
	n.material_override = g.material_override
	n.layers = g.layers
	n.cast_shadow = g.cast_shadow
	add_child(n)
	if g is MeshInstance3D and g.skin:
		n.skin = g.skin
		var sk := g.get_node_or_null(g.skeleton)
		if sk:
			n.skeleton = n.get_path_to(sk)
	var k := 0.05 / maxf(box.size.length(), 0.01)
	n.global_transform = Transform3D(Basis.from_scale(Vector3(-k if g.global_basis.determinant() < 0.0 else k, k, k)), at)
	n.global_position = at - n.global_basis * box.get_center()
	return n
