class_name Audit
extends Node
## The audit: writes down all that the game reads, draws and works out, from the moment it opens, to be copied from the
## menu and looked into. In a build made for it (tools/audit.py) it comes to be before anything else, and each
## function of the game tells it when it begins and ends; in any other, nothing here runs.
##
## What there is in it: each file read and how many times; each second of the session; each pass of the card, its time
## and the processor's; each function, how many times it was called and what it took; each shader, material, mesh and
## picture drawn, how many times an image; what there is in the card's memory; the threads; and what each thing costs,
## by putting it away for a moment.

static var I: Audit
static var on := false
static var deep := false ## each function too
static var main_id := 0
static var _lock := Mutex.new()

# ---------------------------------------------------------------- each function
static var names := PackedStringArray()
static var calls := PackedInt64Array()
static var own := PackedFloat64Array() # microseconds, without what it calls
static var whole := PackedFloat64Array() # and with it
static var most := PackedFloat64Array()
static var aside := {} # on other threads: which -> [calls, microseconds]
static var child := PackedFloat64Array()
static var depth := 0
static var lost := 0.0 # microseconds that all this took, to be taken away
static var extra := 0.0 # and what of each call it cannot see

## One call. It lives as long as the function that made it: its end is the function's.
class Span:
	extends RefCounted
	var i: int
	var d := 0
	var t := 0
	var l := 0.0

	func _init(id: int) -> void:
		var a := Time.get_ticks_usec()
		if OS.get_thread_caller_id() != Audit.main_id:
			i = -1 - id
			t = a
			return
		i = id
		d = mini(Audit.depth, 254)
		Audit.depth = d + 1
		Audit.child[d + 1] = 0.0
		l = Audit.lost
		t = Time.get_ticks_usec()
		Audit.lost += t - a

	func _notification(what: int) -> void:
		if what != NOTIFICATION_PREDELETE:
			return
		var b := Time.get_ticks_usec()
		if i < 0:
			Audit._lock.lock()
			var q: Array = Audit.aside.get_or_add(-1 - i, [0, 0.0])
			q[0] += 1
			q[1] += b - t
			Audit._lock.unlock()
			return
		var all := maxf(0.0, b - t - (Audit.lost - l))
		Audit.whole[i] += all
		Audit.own[i] += maxf(0.0, all - Audit.child[d + 1])
		Audit.calls[i] += 1
		if all > Audit.most[i]:
			Audit.most[i] = all
		Audit.depth = d
		Audit.child[d] += all
		Audit.lost += Time.get_ticks_usec() - b + Audit.extra

static func _clean() -> void:
	calls.fill(0)
	own.fill(0.0)
	whole.fill(0.0)
	most.fill(0.0)
	_lock.lock()
	aside = {}
	_lock.unlock()

func _empty() -> void:
	pass

func _filled(id: int) -> void:
	var _s: RefCounted = Audit.Span.new(id) if Audit.deep else null

## What a call costs that its own clock cannot see.
func _tune() -> void:
	var id := names.size() - 1
	var n := 3000
	deep = false
	var a := Time.get_ticks_usec()
	for k in n:
		_empty()
	var bare := float(Time.get_ticks_usec() - a)
	deep = true
	extra = 0.0
	var was := lost
	a = Time.get_ticks_usec()
	for k in n:
		_filled(id)
	extra = maxf(0.0, (Time.get_ticks_usec() - a - bare - (lost - was) - whole[id]) / n)
	deep = false
	_clean()

# ---------------------------------------------------------------- each file read
## Stands before the engine's own readers, takes note, and lets them do it.
class Ear:
	extends ResourceFormatLoader
	func _recognize_path(_p: String, _t: StringName) -> bool:
		return true
	func _handles_type(_t: StringName) -> bool:
		return false
	func _get_recognized_extensions() -> PackedStringArray:
		return PackedStringArray()
	func _get_resource_type(_p: String) -> String:
		return ""
	func _exists(p: String) -> bool:
		Audit._read(p, 1)
		return false
	func _load(p: String, _from: String, _sub: bool, _mode: int) -> Variant:
		Audit._read(p, 0)
		return ERR_FILE_UNRECOGNIZED

static var files := {} # path -> [times read, times asked for, when first (ms), what it took (ms, until the next on that thread), on the game's own thread]
static var _on_thread := {} # thread -> [path, when]
static var _new_files := PackedStringArray() # in this frame

static func _read(p: String, asked: int) -> void:
	var now := Time.get_ticks_usec()
	var th := OS.get_thread_caller_id()
	_lock.lock()
	var q: Array = files.get_or_add(p, [0, 0, now / 1000, 0.0, 0])
	q[asked] += 1
	if asked == 0:
		if th == main_id:
			q[4] += 1
		var was: Variant = _on_thread.get(th)
		if was and now - was[1] < 2000000:
			files[was[0]][3] += (now - was[1]) / 1000.0
		_on_thread[th] = [p, now]
		_new_files.append(p)
	_lock.unlock()

# ---------------------------------------------------------------- whatever else has to be told
static var told := {} # kind -> {what -> [times, ms, megabytes]}
static var tale: Array = [] # [ms, kind, what, ms it took]

static var called := {} # picture -> its file, for those made while playing (near.gd)

static func note(kind: String, what: String, ms := 0.0, mb := 0.0) -> void:
	if not on:
		return
	_lock.lock()
	var k: Dictionary = told.get_or_add(kind, {})
	var q: Array = k.get_or_add(what, [0, 0.0, 0.0])
	q[0] += 1
	q[1] += ms
	q[2] += mb
	if tale.size() < 4000:
		tale.append([Time.get_ticks_msec(), kind, what, ms])
	_lock.unlock()

class Ears:
	extends Logger
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _e: bool, type: int, _b: Array[ScriptBacktrace]) -> void:
		Audit.note("Avisos y errores del motor", "%s %s (%s:%d %s)" % [["error", "aviso", "script", "shader"][clampi(type, 0, 3)], (rationale if rationale else code).left(160), file.get_file(), line, function])

# ---------------------------------------------------------------- the session
const ROW := 12 # when, whole, card, drawing (processor), game, physics, its steps, all of drawing with its wait, the rest, draws, triangles, new programs
var playing := false # (a level is there and shown)
var _main: Node
var _rd: RenderingDevice
var _vps: Array[RID] = []
var _vp_names := {}
var _phase := "sesión"
var _rows := {} # phase -> [rows]
var _secs: Array = [] # a line for each second
var _acc := PackedFloat64Array()
var _sec_t := 0
var _hitch: Array = []
var _where := {} # phase -> {picture and kind -> [frames, draws, triangles, the most draws]}
var _passes := {} # phase -> {pass -> [times, card ms, its most, processor ms, its most]}
var _fn := {} # phase -> [calls, own, whole, most, aside, frames]
var _drawn := {} # phase -> what was seen drawn
var _queue: Array = [] # [when it was put, how long it waited]: a task behind all the programs that the card is still to make
var _ask := -1
var _asked_at := 0
var _began := 0 # (by the task)
var _last := 0
var _pre := 0
var _post := 0
var _step := 0
var _steps := 0
var _pf := 0
var _phys := 0.0
var _game := 0.0
var _draw := 0.0
var _rest := 0.0
var _pipes := PackedInt64Array()
var _was_own := PackedFloat64Array()
var _was_calls := PackedInt64Array()
var _mid := 16.0
var _looks := 0
var _self := 0.0 # ms that this itself took
var _cache := "" # how the programs kept from other days were found
var _t0 := 0
var _marks := {} # the card's own clock, by name
var _marked := {}
var _made_steps: Array = [] # [what of the start, when]
var _phase_from := {}
var _threads: Array = [] # [when, {thread -> [name, ms]}]
var _states: Array = [] # heat, clocks...

func _enter_tree() -> void:
	I = self
	name = "Auditor"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100000
	main_id = OS.get_thread_caller_id()
	var f := FileAccess.open("res://data/audit.json", FileAccess.READ)
	if f == null: # (not a build made for it)
		return
	Trail.begin()
	if not Trail.has("auditoria"):
		return
	Trail.at("auditoria")
	on = true
	_t0 = Time.get_ticks_msec()
	names = PackedStringArray(JSON.parse_string(f.get_as_text()))
	names.append("(prueba)")
	var n := names.size()
	calls.resize(n)
	own.resize(n)
	whole.resize(n)
	most.resize(n)
	child.resize(256)
	_tune()
	_ear = Ear.new()
	_ears = Ears.new()
	ResourceLoader.add_resource_format_loader(_ear, true)
	OS.add_logger(_ears)
	_kept()

var _ear: Ear
var _ears: Ears

func _exit_tree() -> void:
	if on: # (the engine would let go of them after the scripts they are made of)
		ResourceLoader.remove_resource_format_loader(_ear)
		OS.remove_logger(_ears)
		on = false
	if _ask >= 0:
		WorkerThreadPool.wait_for_task_completion(_ask)
		_ask = -1

func _ready() -> void:
	set_process(on)
	if not on:
		return
	_rd = RenderingServer.get_rendering_device()
	_pipes = _programs()
	_acc.resize(ROW + 4)
	get_tree().process_frame.connect(func() -> void:
		_pf = Time.get_ticks_usec()
		_phys = (_pf - _step) / 1000.0 if _step > 0 else 0.0)
	get_tree().physics_frame.connect(func() -> void:
		if _step == 0:
			_step = Time.get_ticks_usec()
		_steps += 1)
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_pre = Time.get_ticks_usec()
		_game = (_pre - _pf) / 1000.0)
	RenderingServer.frame_post_draw.connect(_drawn_one)

static func _programs() -> PackedInt64Array:
	var o := PackedInt64Array()
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		o.append(RenderingServer.get_rendering_info(k))
	return o

## The file where the engine keeps the programs that the card has made: whether it was fit to be used today.
func _kept() -> void:
	var d := DirAccess.open("user://vulkan")
	if d == null:
		_cache = "ninguna guardada"
		return
	var o := PackedStringArray()
	for n in d.get_files():
		if n.ends_with(".cache"):
			o.append(_fit("user://vulkan/" + n))
	_cache = "; ".join(o) if o else "ninguna guardada"

static func _fit(p: String) -> String:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null or f.get_length() < 48:
		return "%s vacía" % p.get_file()
	var h := f.get_buffer(48)
	var said := h.decode_u32(4)
	var is_there := f.get_length() - 48
	return "%s %.1f MB, %s" % [p.get_file(), f.get_length() / 1048576.0, "se puede usar" if said == is_there else "RECHAZADA POR EL MOTOR (dice %d bytes y tiene %d): se compila todo otra vez" % [said, is_there]]

func _drawn_one() -> void:
	_post = Time.get_ticks_usec()
	_draw = (_post - _pre) / 1000.0
	if _rd == null:
		return
	var n := _rd.get_captured_timestamps_count()
	if n < 2:
		return
	var here := ""
	var into: Dictionary = _passes.get_or_add(_phase, {})
	var g := _rd.get_captured_timestamp_gpu_time(0)
	var c := _rd.get_captured_timestamp_cpu_time(0)
	var what := _rd.get_captured_timestamp_name(0)
	for i in range(1, n):
		var g2 := _rd.get_captured_timestamp_gpu_time(i)
		var c2 := _rd.get_captured_timestamp_cpu_time(i)
		if what.begins_with("vp_begin"):
			here = _vp_names.get(what.get_slice("_", 2).to_int(), "otra") + " · "
		elif what.begins_with("aud_"):
			_marks[what] = (g2 - g) / 1000000.0
		var q: Array = into.get_or_add(here + what, [0, 0.0, 0.0, 0.0, 0.0])
		var a := (g2 - g) / 1000000.0
		var b := (c2 - c) / 1000.0
		if a < 0.0 or a > 5000.0:
			a = 0.0
		q[0] += 1
		q[1] += a
		q[2] = maxf(q[2], a)
		q[3] += b
		q[4] = maxf(q[4], b)
		if what.begins_with("vp_end"):
			here = ""
		g = g2
		c = c2
		what = _rd.get_captured_timestamp_name(i)

func _gpu() -> float:
	var g := 0.0
	for v in _vps:
		var a := RenderingServer.viewport_get_measured_render_time_gpu(v)
		if a > 0.0 and a < 5000.0:
			g += a
	return g

## The pictures drawn for a frame, by name.
func _pictures() -> void:
	if is_instance_valid(_main) and _vps.size() > 1 and _secs.size() % 10: # (looking for them among all the nodes is not free)
		for v in _vps:
			RenderingServer.viewport_set_measure_render_time(v, true)
		return
	var now: Array[RID] = [get_tree().root.get_viewport_rid()]
	var called := {get_tree().root.get_viewport_rid().get_id(): "ventana"}
	if is_instance_valid(_main):
		for v: SubViewport in _main.find_children("*", "SubViewport", true, false):
			if v.render_target_update_mode != SubViewport.UPDATE_DISABLED:
				now.append(v.get_viewport_rid())
				called[v.get_viewport_rid().get_id()] = String(v.name)
	for v in now: # (bench.gd leaves them unmeasured when it is done)
		RenderingServer.viewport_set_measure_render_time(v, true)
	_vps = now
	_vp_names = called

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	depth = 0
	var ms := (now - _last) / 1000.0 if _last else 0.0
	_last = now
	# (while he just plays, one picture in six is asked about; of the rest its time alone is new. A late one is, always)
	_light += 1
	if not deep and not running and playing and _light % 6 and _last_row.size() == ROW and ms < maxf(30.0, _mid * 1.6) and now - _sec_t < 1000000:
		var r := _last_row.duplicate()
		r[0] = now / 1000000.0
		r[1] = ms
		r[11] = 0.0
		(_rows.get_or_add(_phase, []) as Array).append(r)
		_mid += (minf(ms, 200.0) - _mid) * 0.02
		for i in ROW:
			_acc[i] += r[i]
		_acc[ROW] = maxf(_acc[ROW], ms)
		_acc[ROW + 1] += 1
		_was_phys = _phys
		_was_steps = _steps
		_step = 0
		_steps = 0
		_waits(now)
		_self += (Time.get_ticks_usec() - now) / 1000.0
		_selfs += 1
		return
	# (the frame before: its physics and its game were timed before it was drawn)
	var fresh := PackedStringArray()
	_lock.lock()
	fresh = _new_files
	_new_files = PackedStringArray()
	_lock.unlock()
	var p := _programs()
	var made := PackedInt64Array()
	made.resize(5)
	var many := 0
	for i in 5:
		made[i] = p[i] - _pipes[i]
		many += made[i]
	_pipes = p
	var cpu := RenderingServer.get_frame_setup_time_cpu()
	var draws := 0
	var tris := 0
	var where: Dictionary = _where.get_or_add(_phase, {})
	for v in _vps:
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(v)
		for t in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
			var a := RenderingServer.viewport_get_render_info(v, t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			if a == 0:
				continue
			var b := RenderingServer.viewport_get_render_info(v, t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			draws += a
			tris += b
			var q: Array = where.get_or_add(v.get_id() * 4 + t, [0, 0, 0, 0])
			q[0] += 1
			q[1] += a
			q[2] += b
			q[3] = maxi(q[3], a)
	_rest = maxf(0.0, ms - _was_phys - _was_game - _draw)
	var row := PackedFloat32Array([now / 1000000.0, ms, _gpu(), cpu, _was_game, _was_phys, _was_steps, _draw, _rest, draws, tris, many])
	_last_row = row
	if ms > 0.0 and ms < 20000.0:
		(_rows.get_or_add(_phase, []) as Array).append(row)
		_mid += (minf(ms, 200.0) - _mid) * 0.02
		if ms > maxf(30.0, _mid * 1.6):
			_slow(row, made, fresh)
	for i in ROW:
		_acc[i] += row[i]
	_acc[ROW] = maxf(_acc[ROW], ms)
	_acc[ROW + 1] += 1
	_acc[ROW + 2] += fresh.size()
	if now - _sec_t >= 1000000:
		_second(now)
	if deep:
		_was_own = own.duplicate()
		_was_calls = calls.duplicate()
	_was_phys = _phys
	_was_steps = _steps
	_step = 0
	_steps = 0
	_waits(now)
	_self += (Time.get_ticks_usec() - now) / 1000.0
	_selfs += 1

var _light := 0
var _last_row := PackedFloat32Array()
var _selfs := 0
var _was_phys := 0.0
var _was_game := 0.0
var _was_steps := 0

## How long whatever is put behind the programs still to be made has to wait: none left, no wait.
func _waits(now: int) -> void:
	_was_game = _game
	if _ask >= 0:
		if WorkerThreadPool.is_task_completed(_ask):
			WorkerThreadPool.wait_for_task_completion(_ask)
			_ask = -1
			_queue.append([_asked_at / 1000, (_began - _asked_at) / 1000.0])
	elif _queue.is_empty() or now - _asked_at > (1000000 if _queue[-1][1] > 30.0 else 2500000):
		_asked_at = Time.get_ticks_usec()
		_ask = WorkerThreadPool.add_task(func() -> void: _began = Time.get_ticks_usec(), false, "audit")

## Nothing is left to be compiled, or as much as `most` seconds have gone by.
func _settled(frames := 6, most_s := 8.0) -> void:
	var from := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
	while Time.get_ticks_usec() - from < most_s * 1e6:
		var t := Time.get_ticks_usec()
		var gone := [false]
		var id := WorkerThreadPool.add_task(func() -> void: gone[0] = true, false, "audit")
		while not WorkerThreadPool.is_task_completed(id):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(id)
		if Time.get_ticks_usec() - t < 2 * _mid * 1000.0 + 20000.0:
			return

func _slow(row: PackedFloat32Array, made: PackedInt64Array, fresh: PackedStringArray) -> void:
	var top: Array = []
	if deep and _was_own.size() == own.size():
		for i in own.size():
			var d := own[i] - _was_own[i]
			if d > 200.0:
				top.append([d / 1000.0, i, calls[i] - _was_calls[i]])
		top.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		top.resize(mini(top.size(), 9))
	var beside := PackedStringArray()
	_lock.lock()
	for i in range(tale.size() - 1, maxi(-1, tale.size() - 40), -1):
		if tale[i][0] < row[0] * 1000.0 - row[1] - 5.0:
			break
		if beside.size() < 6:
			beside.append("%s: %s" % [tale[i][1], tale[i][2]])
	_lock.unlock()
	_hitch.append([_phase, row, made, fresh.slice(0, 6), fresh.size(), top, beside])
	if _hitch.size() > 400:
		_hitch.sort_custom(func(a: Array, b: Array) -> bool: return a[1][1] > b[1][1])
		_hitch.resize(160)

func _second(now: int) -> void:
	_sec_t = now
	var m := get_tree().current_scene
	if m and m.get("bench") != null and m != _main:
		_main = m
	if is_instance_valid(_main) and _phase == "sesión":
		playing = true
	_pictures()
	var n := maxf(1.0, _acc[ROW + 1])
	var i := func(k: int) -> float: return Performance.get_monitor(k)
	_secs.append([now / 1000000.0, _phase, n, _acc[1] / n, _acc[ROW], _acc[2] / n, _acc[3] / n, _acc[4] / n, _acc[5] / n, _acc[6] / n, _acc[7] / n, _acc[9] / n, _acc[10] / n, _acc[11], _acc[ROW + 2],
		i.call(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, i.call(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, i.call(Performance.OBJECT_COUNT), i.call(Performance.OBJECT_RESOURCE_COUNT), i.call(Performance.OBJECT_NODE_COUNT),
		i.call(Performance.PHYSICS_3D_ACTIVE_OBJECTS), i.call(Performance.PHYSICS_3D_COLLISION_PAIRS), _queue[-1][1] if _queue else 0.0, _eye_at(), text("/proc/self/statm").get_slice(" ", 1).to_int() * PAGE / 1048576.0])
	_acc.fill(0.0)
	# (what is drawn, looked at seldom where it would be felt)
	_looks += 1
	if not _phase.begins_with("arranque") and _phase != "medir por partes" and (playing or _phase != "sesión") and (deep or _looks % (3 if _phase == "paseo" else 30) == 0):
		_inventory()
	if _secs.size() % 10 == 1:
		_states.append([now / 1000000.0] + _state())

const PAGE := 4096
func _eye_at() -> Vector3:
	var c := get_viewport().get_camera_3d()
	return c.global_position if c else Vector3.ZERO

## boot.gd: a step of the start.
static func step(what: String) -> void:
	if not on:
		return
	var s: Array = I._made_steps
	var k := what.get_slice(" · ", 0)
	if s.is_empty() or s[-1][0] != k:
		s.append([k, Time.get_ticks_msec(), _programs()])
		I._phase = "arranque: " + k
	if k == "Listo":
		I._phase = "sesión"
		I.playing = true

# ---------------------------------------------------------------- what is drawn
var _pieces := {} # piece -> [[mesh, surface, triangles, material], ...], how many of it
var _meshes := {} # mesh -> [name, kind, [vertices of each surface]]
var _mats := {} # material -> [name, shader, [pictures]]
var _texs := {} # picture -> [name, w, h, format, megabytes, its place in the card]
var _lists := {} # each shader's pictures

func _of(g: GeometryInstance3D) -> Array:
	var id := g.get_instance_id()
	if _pieces.has(id) and _pieces[id][2] == (g.material_override.get_instance_id() if g.material_override else 0):
		return _pieces[id]
	var me: Mesh = null
	var many := 1
	if g is MeshInstance3D:
		me = g.mesh
	elif g is MultiMeshInstance3D and g.multimesh:
		me = g.multimesh.mesh
		many = g.multimesh.instance_count
	var o := []
	for s in me.get_surface_count() if me else 0:
		var m: Material = g.material_override
		if m == null and g is MeshInstance3D:
			m = g.get_active_material(s)
		if m == null:
			m = me.surface_get_material(s)
		var n := 0
		if me is ArrayMesh:
			n = me.surface_get_array_index_len(s) if me.surface_get_array_index_len(s) > 0 else me.surface_get_array_len(s)
		elif me is PrimitiveMesh:
			n = (me.get_mesh_arrays()[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if me.get_mesh_arrays()[Mesh.ARRAY_INDEX] else 0
		var mid := me.get_instance_id()
		if not _meshes.has(mid):
			_meshes[mid] = [me.resource_name if me.resource_name else me.resource_path.get_file(), me.get_class(), []]
		if (_meshes[mid][2] as Array).size() <= s:
			_meshes[mid][2].append(me.surface_get_array_len(s) if me is ArrayMesh else 0)
		o.append([mid, s, n / 3, _mat(m)])
	_pieces[id] = [o, many, g.material_override.get_instance_id() if g.material_override else 0]
	return _pieces[id]

func _mat(m: Material) -> int:
	if m == null:
		return 0
	var id := m.get_instance_id()
	if _mats.has(id):
		return id
	var pics := []
	var first := ""
	var kind := "del motor"
	if m is ShaderMaterial and m.shader:
		var s: Shader = m.shader
		kind = s.resource_path.get_file() if not s.resource_path.contains("::") else _defines(s)
		if kind == "":
			kind = "propio"
		if not _lists.has(s):
			_lists[s] = (s.get_shader_uniform_list() as Array).map(func(u: Dictionary) -> String: return u["name"])
		for u: String in _lists[s]:
			var t: Variant = m.get_shader_parameter(u)
			if t is Texture:
				pics.append(u)
				if first == "" and t is Texture2D and t.resource_path != "":
					first = _bare(t.resource_path).get_basename()
	elif m is BaseMaterial3D:
		for i in BaseMaterial3D.TEXTURE_MAX:
			var t: Texture2D = m.get_texture(i)
			if t:
				pics.append(i)
				if first == "" and t.resource_path != "":
					first = _bare(t.resource_path).get_basename()
	_mats[id] = [(first if first else m.resource_path.get_file().get_slice("::", 1)), kind, pics]
	return id

## What a shader kept inside a map is, by what it turns on.
static func _defines(s: Shader) -> String:
	var o := PackedStringArray()
	for l in s.code.left(600).split("\n"):
		if l.begins_with("#define "):
			o.append(l.trim_prefix("#define ").strip_edges())
		elif l.contains("#include"):
			o.append(l.get_file().trim_suffix("\"").get_basename())
	return "+".join(o)

func _sent(t: Texture) -> int:
	var id := t.get_instance_id()
	if not _texs.has(id):
		var n := _bare(t.resource_path)
		if called.has(id):
			n = _bare(called[id])
		elif n == "" and t is Texture2D:
			n = "%s %s" % [t.get_class(), t.resource_name]
		var w := 0
		var h := 0
		if t is Texture2D:
			w = t.get_width()
			h = t.get_height()
		elif t is TextureLayered:
			w = t.get_width()
			h = t.get_height()
		_texs[id] = [n if n else t.get_class(), w, h]
	return id

## A picture's own name, the same for the file it comes from and the one the engine made of it.
static var _hash := RegEx.create_from_string("-[0-9a-f]{32}(~)?\\.\\w+$")
static func _bare(p: String) -> String:
	return _hash.sub(p, "").get_file() if p else ""

func _scenario() -> RID:
	var w := get_viewport().find_world_3d()
	return w.scenario if w else RID()

## What the engine has before the eye now (behind walls it knows of, no).
func _before() -> Array[GeometryInstance3D]:
	var o: Array[GeometryInstance3D] = []
	var c := get_viewport().get_camera_3d()
	if c == null:
		return o
	for id in RenderingServer.instances_cull_convex(c.get_frustum(), _scenario()):
		var g := instance_from_id(id) as GeometryInstance3D
		if g and g.is_visible_in_tree() and g.layers & c.cull_mask and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			o.append(g)
	return o

func _inventory() -> void:
	var into: Dictionary = _drawn.get_or_add(_phase, {"n": 0, "pieces": 0, "shader": {}, "mat": {}, "mesh": {}, "tex": {}})
	into["n"] += 1
	var texs := {}
	for g in _before():
		into["pieces"] += 1
		var q := _of(g)
		for s: Array in q[0]:
			var tris: int = s[2] * q[1]
			var m: Array = _mats.get(s[3], ["(sin material)", "(ninguno)", []])
			_add(into["shader"], m[1], 1, tris)
			_add(into["mat"], s[3], 1, tris)
			_add(into["mesh"], [s[0], s[1]], q[1], tris)
			var own_ := instance_from_id(s[3]) as Material if s[3] else null
			for t: Variant in m[2]:
				# (its pictures come and go: scripts/near.gd)
				var now: Variant = null
				if own_ is ShaderMaterial:
					now = own_.get_shader_parameter(t)
				elif own_ is BaseMaterial3D:
					now = own_.get_texture(t)
				if now is Texture:
					var id := _sent(now)
					texs[id] = texs.get(id, 0) + 1
	for id: int in texs:
		_add(into["tex"], id, texs[id], 0)

static func _add(d: Dictionary, k: Variant, n: int, tris: int) -> void:
	var q: Array = d.get_or_add(k, [0, 0, 0])
	q[0] += 1
	q[1] += n
	q[2] += tris

# ---------------------------------------------------------------- what the system says
## A file of the system, as the engine reads its own (its other way is closed to them on a phone).
static var may_ask := false # (another program made for each: only when nothing is being measured)
static func text(path: String) -> String:
	var f := FileAccess.open("user://" + "../".repeat(14) + path.trim_prefix("/"), FileAccess.READ)
	if f == null:
		if not may_ask or OS.get_name() != "Android":
			return ""
		var said := []
		OS.execute("cat", [path.replace("/self/", "/%d/" % OS.get_process_id())], said)
		return said[0] if said else ""
	var o := PackedByteArray()
	while o.size() < 12 << 20:
		var b := f.get_buffer(65536)
		o.append_array(b)
		if b.size() < 65536:
			break
	return o.get_string_from_utf8()

static func _field(t: String, what: String) -> float:
	for l in t.split("\n"):
		if l.begins_with(what + ":"):
			return l.get_slice(":", 1).strip_edges().to_float()
	return 0.0

var _power: Variant = null
var _no_java := false
func _state() -> Array:
	var hz := PackedStringArray()
	for i in OS.get_processor_count():
		var v := text("/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq" % i).strip_edges()
		hz.append(str(v.to_int() / 1000) if v else "?")
	var card := PackedStringArray()
	for f in ["gpuclk", "devfreq/cur_freq", "gpu_busy_percentage", "temp", "thermal_pwrlevel", "max_gpuclk"]:
		var v := text("/sys/class/kgsl/kgsl-3d0/" + f).strip_edges()
		if v:
			card.append("%s %s" % [f, v])
	var heat := ""
	if Engine.has_singleton("AndroidRuntime") and not _no_java:
		if _power == null:
			var c: Variant = _java(Engine.get_singleton("AndroidRuntime"), "getApplicationContext")
			_power = _java(c, "getSystemService", ["power"]) if c else null
			_no_java = _power == null
		if _power:
			heat = "calor %s (0 nada, 3 grave) · margen %s · ahorro de energía %s" % [_java(_power, "getCurrentThermalStatus"), _java(_power, "getThermalHeadroom", [0]), _java(_power, "isPowerSaveMode")]
	return [",".join(hz), " ".join(card), heat]

## (one by one: where the phone has not one of them, only that is lost)
func _java(o: Variant, what: String, with := []) -> Variant:
	return o.callv(what, with)

## What each thread of the game has taken of the processor so far.
func _by_thread() -> Dictionary:
	var o := {}
	if OS.get_name() != "Android" and OS.get_name() != "Linux":
		return o
	var me := OS.get_process_id()
	for i in range(1, 32769) if me <= 32768 else range(me, me + 60000):
		var s := FileAccess.open("user://" + "../".repeat(14) + "proc/self/task/%d/stat" % i, FileAccess.READ)
		if s:
			var l := s.get_line()
			var r := l.rfind(")")
			var f := l.substr(r + 2).split(" ")
			o[i] = [l.substr(l.find("(") + 1, r - l.find("(") - 1), (f[11].to_int() + f[12].to_int()) * 10.0]
	return o

## In the background, for it asks for each number there may be.
func _count_threads() -> void:
	var t := Thread.new()
	t.start(_by_thread)
	while t.is_alive():
		await get_tree().process_frame
	_threads.append([Time.get_ticks_msec(), t.wait_to_finish(), _phase])

# ---------------------------------------------------------------- how strong the card is just now
const ALU := """#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) buffer B { vec4 v[]; };
void main() {
	vec4 a = vec4(gl_GlobalInvocationID.x & 1023u, 1.1, 2.2, 3.3) * 1e-3;
	for (int i = 0; i < 512; i++) {
		a = a * vec4(1.0001, 0.9999, 1.0002, 0.9998) + a.yzwx * 1e-4;
		a = a * vec4(0.9998, 1.0001, 0.9999, 1.0002) + a.wxyz * 1e-4;
		a = a * vec4(1.0002, 0.9998, 1.0001, 0.9999) + a.zwxy * 1e-4;
		a = a * vec4(0.9999, 1.0002, 0.9998, 1.0001) + a.yxwz * 1e-4;
	}
	v[gl_GlobalInvocationID.x & 63u] = a;
}
"""
const LOOPS := 131072 # threads of it, each of 512 x 4 sums of four products: 1.07 thousand million of them
var _strong: Array = []

func _strength() -> void:
	if _rd == null:
		return
	var src := RDShaderSource.new()
	src.source_compute = ALU
	var sp := _rd.shader_compile_spirv_from_source(src)
	if sp.compile_error_compute != "":
		note("Avisos y errores del motor", "prueba de la gráfica: " + sp.compile_error_compute)
		return
	var sh := _rd.shader_create_from_spirv(sp)
	var pipe := _rd.compute_pipeline_create(sh)
	var buf := _rd.storage_buffer_create(1024)
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = 0
	u.add_id(buf)
	var set0 := _rd.uniform_set_create([u], sh, 0)
	var mb := 32
	var a := _rd.storage_buffer_create(mb << 20)
	var b := _rd.storage_buffer_create(mb << 20)
	var got := [INF, INF]
	for k in 4:
		_marks.clear()
		_rd.capture_timestamp("aud_alu")
		var l := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(l, pipe)
		_rd.compute_list_bind_uniform_set(l, set0, 0)
		_rd.compute_list_dispatch(l, LOOPS / 64, 1, 1)
		_rd.compute_list_end()
		_rd.capture_timestamp("aud_copy")
		_rd.buffer_copy(a, b, 0, 0, mb << 20)
		_rd.capture_timestamp("aud_end")
		for i in 6:
			await get_tree().process_frame
		got[0] = minf(got[0], _marks.get("aud_alu", INF))
		got[1] = minf(got[1], _marks.get("aud_copy", INF))
	for r in [pipe, set0, buf, a, b, sh]:
		if (r as RID).is_valid():
			_rd.free_rid(r)
	_strong.append([_phase, got[0], got[1], LOOPS * 512.0 * 4.0 * 4.0 / got[0] / 1e6 if got[0] < INF else 0.0, mb / 1024.0 / got[1] * 1000.0 if got[1] < INF else 0.0])

# ---------------------------------------------------------------- the full audit
var running := false
var pace := 1.0 # (checks: shorter walks, and only some of the things apart)
var _path := PackedVector3Array()
var _i := 0
var _cost: Array = []

func _begin(what: String, each := false) -> void:
	_end()
	_phase = what
	_phase_from[what] = Time.get_ticks_msec()
	_clean()
	_was_own = PackedFloat64Array()
	deep = each

func _end() -> void:
	if deep:
		deep = false
		_fn[_phase] = [calls.duplicate(), own.duplicate(), whole.duplicate(), most.duplicate(), aside.duplicate(true), (_rows.get(_phase, []) as Array).size()]

## Each function while he plays too, or not.
func record(yes: bool) -> void:
	if running:
		return
	if yes and not deep:
		_begin("jugando", true)
	elif not yes and deep:
		_end()
		_phase = "sesión"

func _say(t: String) -> void:
	_main.hud.toast("AUDITORÍA · " + t, 0.6)

func full() -> void:
	if running or not is_instance_valid(_main):
		return
	record(false)
	running = true
	var game: Variant = _main.game
	var player: Variant = _main.player
	game.restart()
	_begin("reposo")
	var bench_on: Node = _main.bench
	bench_on.on = true # (the resolution stays as it is, and the menu knows that something is being measured)
	bench_on.set_process(false)
	_say("midiendo la fuerza de la gráfica")
	await _settled(10, 20.0)
	await _strength()
	_count_threads()
	# the same walk each time
	seed(20260)
	bench_on.call("_route")
	_path = bench_on.get("_path")
	game.held_back = true
	if not game.undead:
		for u in [0.3, 0.5, 0.7, 0.95]:
			var q := _path[clampi(roundi(u * (_path.size() - 1)), 1, _path.size() - 1)]
			game.debug_spawn(q.x, q.z, q.y)
	var start: Vector3 = player.global_position
	var turned: float = player.yaw
	for k in 2:
		_begin("paseo" if k == 0 else "paseo con funciones", k == 1)
		_i = 1
		player.global_position = start
		await _walk(18.0 * pace, "paseo %d de 2" % (k + 1))
		if not running:
			return _over()
	_begin("combate", true)
	await _fight(12.0 * pace)
	if not running:
		return _over()
	_begin("medir por partes")
	game.restart() # (what the fight left behind would come and go while it measures)
	game.held_back = true
	player.global_position = start
	player.yaw = turned
	player.pitch = 0.0
	await _apart()
	if not running:
		return _over()
	_begin("final")
	await _count_threads()
	await _strength()
	_end()
	_over()
	_main.hud.menu.audit("Escribiendo el registro: puede tardar un minuto…")
	await write()
	await _edges()
	_main.hud.menu.audit()

## The last: without the smoothing of edges the card needs all its programs again, and if the phone had no room for
## them the rest is written already.
const EDGES := "Suavizado MSAA | (no se llegó a medir)"
func _edges() -> void:
	var eye: Variant = _main.eye
	var was: int = eye.msaa_3d
	if was == Viewport.MSAA_DISABLED:
		return
	_main.hud.menu.audit("Una última medida: el suavizado de bordes…")
	_phase = "sin MSAA"
	running = true
	await _settled(4, 3.0)
	var a := await _measure()
	eye.msaa_3d = Viewport.MSAA_DISABLED
	await _settled(6, 20.0)
	var b := await _measure()
	eye.msaa_3d = was
	await _settled(4, 3.0)
	running = false
	_phase = "sesión"
	report = report.replace(EDGES, "Suavizado MSAA (con el menú delante) | %.2f → %.2f = %.2f | %.2f → %.2f | %.1f → %.1f" % [a[0], b[0], a[0] - b[0], a[1], b[1], a[2], b[2]])
	_store()

func _store() -> void:
	var f := FileAccess.open("user://auditoria.txt", FileAccess.WRITE)
	if f:
		f.store_string(report)

func stop() -> void:
	running = false

func _over() -> void:
	_end()
	deep = false
	_phase = "sesión"
	running = false
	if is_instance_valid(_main):
		var game: Variant = _main.game
		_main.player.force_move = Vector2.ZERO
		_main.hud.firing = false
		_main.bench.on = false
		_main.bench.set_process(true)
		game.held_back = false

func _walk(seconds: float, said: String) -> void:
	var player: Variant = _main.player
	var t0 := Time.get_ticks_msec()
	while running and Time.get_ticks_msec() - t0 < seconds * 1000.0:
		_say("%s · %d s" % [said, ceili(seconds - (Time.get_ticks_msec() - t0) / 1000.0)])
		_main.game.hp = _main.game.full_hp
		var p := Vector2(player.global_position.x, player.global_position.z)
		if _path.size() > 1:
			if p.distance_to(Vector2(_path[_i].x, _path[_i].z)) < 1.2:
				_i += 1
				if _i >= _path.size():
					_path.reverse()
					_i = 1
			var to := Vector2(_path[_i].x, _path[_i].z) - p
			var y := atan2(-to.x, -to.y)
			player.yaw += wrapf(y - player.yaw, -PI, PI) * minf(1.0, get_process_delta_time() * 3.0)
			player.pitch = lerpf(player.pitch, 0.0, minf(1.0, get_process_delta_time() * 2.0))
			player.force_move = Vector2(0, 1)
		await get_tree().process_frame
	player.force_move = Vector2.ZERO

func _fight(seconds: float) -> void:
	var game: Variant = _main.game
	var player: Variant = _main.player
	var f := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	for i in 5:
		var a := (i - 2) * 0.35
		var q: Vector3 = player.global_position + f.rotated(Vector3.UP, a) * (7.0 + i * 2.0)
		game.debug_spawn(q.x, q.z, q.y)
	game.held_back = false
	var t0 := Time.get_ticks_msec()
	var thrown := 0
	while running and Time.get_ticks_msec() - t0 < seconds * 1000.0:
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		_say("combate · %d s" % ceili(seconds - t))
		game.hp = game.full_hp
		game.reserve = maxi(game.reserve, 200)
		var best: Node3D = null
		for e: Node3D in game.enemies:
			if is_instance_valid(e) and e.is_inside_tree() and e.get("alive") and (best == null or e.global_position.distance_squared_to(player.global_position) < best.global_position.distance_squared_to(player.global_position)):
				best = e
		if best:
			var to: Vector3 = best.global_position + Vector3(0, 1.1, 0) - player.eye()
			player.yaw += wrapf(atan2(-to.x, -to.z) - player.yaw, -PI, PI) * minf(1.0, get_process_delta_time() * 5.0)
			player.pitch += (atan2(to.y, Vector2(to.x, to.z).length()) - player.pitch) * minf(1.0, get_process_delta_time() * 5.0)
		_main.hud.firing = fmod(t, 1.6) < 1.0
		if t > 3.0 + thrown * 4.0 and thrown < 2:
			thrown += 1
			game.nades.throw("frag", player.eye() + f * 0.6, f * 9.0 + Vector3(0, 3, 0))
		await get_tree().process_frame
	_main.hud.firing = false
	game.held_back = true

## Standing still, each thing put away for a moment.
func _apart() -> void:
	var list := _things()
	var base := await _measure()
	var bases := [base]
	for i in list.size():
		if not running:
			return
		if pace < 0.2 and i % 5:
			continue
		_say("cada cosa por separado · %d de %d" % [i + 1, list.size()])
		if i % 4 == 3:
			base = await _measure()
			bases.append(base)
		list[i][1].call()
		await _settled(5, list[i][3] if list[i].size() > 3 else 4.0)
		var m := await _measure()
		list[i][2].call()
		await _settled(4, 3.0)
		_cost.append([list[i][0], base, m])
	_cost.append(["(sin quitar nada, al acabar)", base, await _measure()])

## The middle of some frames: card, drawing (processor), whole.
func _measure() -> Array:
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	var c := PackedFloat32Array()
	var t0 := Time.get_ticks_msec()
	while a.size() < 14 and Time.get_ticks_msec() - t0 < 4000:
		_main.game.hp = _main.game.full_hp
		await get_tree().process_frame
		a.append(_gpu())
		var r: Array = _rows.get(_phase, [])
		if not r.is_empty():
			b.append(r[-1][3])
			c.append(r[-1][1])
	for q in [a, b, c]:
		q.sort()
	return [a[a.size() / 2] if a else 0.0, b[b.size() / 2] if b else 0.0, c[c.size() / 2] if c else 0.0]

static func _show(ids: Array, yes: bool) -> void:
	for id: int in ids:
		var g := instance_from_id(id) as VisualInstance3D
		if g:
			RenderingServer.instance_set_visible(g.get_instance(), yes)

func _things() -> Array:
	var o := []
	var R := RenderingServer
	var hide := func(list: Array, called: String) -> void:
		var ids := list.map(func(g: VisualInstance3D) -> int: return g.get_instance_id()) # (some are gone by the time it is their turn)
		if not ids.is_empty():
			o.append([called, _show.bind(ids, false), _show.bind(ids, true)])
	var eye: Variant = _main.eye
	var env: Environment = _main.env
	var game: Variant = _main.game
	# the light and its shadow
	for l: Light3D in _main.find_children("*", "Light3D", true, false):
		if not l.is_visible_in_tree() or l.light_energy <= 0.0:
			continue
		var called := "Luz %s" % l.name
		hide.call([l], called)
		if l.shadow_enabled:
			o.append([called + ": solo su sombra", func() -> void:
				if is_instance_valid(l):
					R.light_set_shadow(l.get_base(), false), func() -> void:
				if is_instance_valid(l):
					R.light_set_shadow(l.get_base(), true)])
		if l.light_projector:
			o.append([called + ": solo su dibujo (proyector)", func() -> void:
				if is_instance_valid(l):
					R.light_set_projector(l.get_base(), RID()), func() -> void:
				if is_instance_valid(l):
					R.light_set_projector(l.get_base(), l.light_projector.get_rid())])
	if _main.site:
		hide.call(_main.site.mirrors, "Reflejos de las habitaciones (%d)" % _main.site.mirrors.size())
	# each kind of material before the eye
	var by := {}
	var all := _before()
	for g in all:
		var q := _of(g)
		var k: String = _mats[q[0][0][3]][1] if not q[0].is_empty() and _mats.has(q[0][0][3]) else "(otros)"
		(by.get_or_add(k, []) as Array).append(g)
	for k: String in by:
		hide.call(by[k], "Material %s (%d piezas)" % [k, by[k].size()])
	hide.call(all, "Todas las piezas a la vez (%d)" % all.size())
	if _main.has_node("Post"):
		o.append(["Acabado final (post)", func() -> void: _main.get_node("Post").visible = false, func() -> void: _main.get_node("Post").visible = true])
	o.append(["Interfaz", func() -> void: _main.hud.visible = false, func() -> void: _main.hud.visible = true])
	for q: Array in [["fog_enabled", "Niebla"], ["volumetric_fog_enabled", "Niebla con volumen"], ["ssao_enabled", "Sombras de rincones (SSAO)"], ["ssr_enabled", "Reflejos de pantalla (SSR)"], ["ssil_enabled", "Luz de pantalla (SSIL)"], ["adjustment_enabled", "Ajustes de color"]]:
		if env.get(q[0]):
			o.append([q[1], func() -> void: env.set(q[0], false), func() -> void: env.set(q[0], true)])
	var glow := env.glow_enabled
	if glow:
		o.append(["Resplandor (glow)", func() -> void: env.glow_enabled = false, func() -> void: env.glow_enabled = true])
	var cam := get_viewport().get_camera_3d()
	if cam and cam.compositor:
		var was := cam.compositor
		o.append(["Medidor de luz", func() -> void: cam.compositor = null, func() -> void: cam.compositor = was])
	var bg := env.background_mode
	if bg == Environment.BG_SKY:
		o.append(["Cielo", func() -> void: env.background_mode = Environment.BG_COLOR, func() -> void: env.background_mode = bg])
	var aa: Variant = eye.screen_space_aa
	o.append(["Suavizado FXAA", func() -> void: eye.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED, func() -> void: eye.screen_space_aa = aa])
	var bias: Variant = eye.texture_mipmap_bias
	o.append(["Texturas: con copias diminutas", func() -> void: eye.texture_mipmap_bias = 6.0, func() -> void: eye.texture_mipmap_bias = bias])
	var an: Variant = eye.anisotropic_filtering_level
	o.append(["Texturas: sin filtro anisótropo", func() -> void: eye.anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED, func() -> void: eye.anisotropic_filtering_level = an])
	var lod: Variant = eye.mesh_lod_threshold
	o.append(["Mallas: con las más simples", func() -> void: eye.mesh_lod_threshold = 40.0, func() -> void: eye.mesh_lod_threshold = lod])
	var k0: float = eye.get("_k")
	o.append(["Resolución a la mitad", func() -> void: eye.sized(k0 * 0.5), func() -> void: eye.sized(k0)])
	o.append(["Toda la escena 3D", func() -> void: eye.render_target_update_mode = SubViewport.UPDATE_DISABLED, func() -> void: eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS])
	o.append(["El juego en pausa (procesador)", func() -> void: get_tree().paused = true, func() -> void: get_tree().paused = false])
	game.held_back = true
	return o

# ---------------------------------------------------------------- the card's memory, piece by piece
## The engine does not say what it keeps for itself; but it numbers all in order, and asked by number it answers.
func _textures() -> Array:
	var o := []
	if _rd == null:
		return o
	var who := {}
	for id: int in _texs:
		var t := instance_from_id(id) as Texture
		for srgb in [false, true] if t else []:
			var r := RenderingServer.texture_get_rd_texture(t.get_rid(), srgb)
			if r.is_valid():
				who[r.get_id()] = _texs[id][0]
	for id: int in called:
		var t := instance_from_id(id) as Texture2D
		if t:
			for srgb in [false, true]:
				var r := RenderingServer.texture_get_rd_texture(t.get_rid(), srgb)
				if r.is_valid():
					who[r.get_id()] = _bare(called[id])
	for p: String in files:
		var t := ResourceLoader.get_cached_ref(p) as Texture if ResourceLoader.has_cached(p) else null
		if t:
			for srgb in [false, true]:
				var r := RenderingServer.texture_get_rd_texture(t.get_rid(), srgb)
				if r.is_valid():
					who[r.get_id()] = _bare(p)
	var s := _rd.sampler_create(RDSamplerState.new())
	var last := s.get_id() >> 32 # (the number of the newest)
	_rd.free_rid(s)
	var by_index := {}
	var top := 0
	for id: int in who:
		by_index[id & 0xFFFFFFFF] = id
		top = maxi(top, id & 0xFFFFFFFF)
	# (put one after the other, each has a number between those of its neighbours; where one was taken away
	# another may have come much later: those are looked for among all, while there is time)
	var after := {} # place -> the number of the next one known
	var next := last
	for i in range(top, -1, -1):
		after[i] = next
		if by_index.has(i) and by_index[i] >> 32 < next:
			next = by_index[i] >> 32
	var t0 := Time.get_ticks_msec()
	var v := 0
	var none: Array[int] = []
	var pause_ := t0
	var idle := 0
	var i := 0
	while (i <= top or idle < 200) and Time.get_ticks_msec() - t0 < 25000:
		var got := by_index.get(i, -1) as int
		if got < 0:
			got = _find(i, v + 1, after.get(i, last))
		if got >= 0:
			if got >> 32 > v and got >> 32 <= after.get(i, last):
				v = got >> 32
			_take(o, got, who)
			idle = 0
		else:
			none.append(i)
			idle += 1
		i += 1
		if Time.get_ticks_msec() - pause_ > 200:
			await get_tree().process_frame
			pause_ = Time.get_ticks_msec()
	var first := Time.get_ticks_msec() - t0
	t0 = Time.get_ticks_msec()
	var left := 0
	for g in none:
		if g > i - idle:
			break
		if Time.get_ticks_msec() - t0 > 40000:
			left += 1
			continue
		var got := _find(g, 1, last)
		if got >= 0:
			_take(o, got, who)
		if Time.get_ticks_msec() - pause_ > 200:
			await get_tree().process_frame
			pause_ = Time.get_ticks_msec()
	_unfound = "%d sitios, el último conocido %d, vacíos %d, %d sin mirar del todo, %d números, %d + %d ms" % [i, top, none.size(), left, last, first, Time.get_ticks_msec() - t0]
	return o

var _unfound := ""

func _find(at: int, from: int, to: int) -> int:
	var rd := _rd
	for k in range(from, to + 1):
		if rd.texture_is_valid(rid_from_int64(k << 32 | at)):
			return k << 32 | at
	return -1

func _take(o: Array, id: int, who: Dictionary) -> void:
	var r := rid_from_int64(id)
	if _rd.texture_is_shared(r):
		return
	var f := _rd.texture_get_format(r)
	var kind: String = _formats()[f.format] if f.format < _formats().size() else str(f.format)
	o.append([_bytes(kind, f), "%d×%d%s%s%s %s" % [f.width, f.height, "×%d" % f.depth if f.depth > 1 else "", " ×%d capas" % f.array_layers if f.array_layers > 1 else "", " ×%d muestras" % (1 << f.samples) if f.samples > 0 else "", kind] + (" (%d copias)" % f.mipmaps if f.mipmaps > 1 else ""), who.get(id, "(del motor)")])

static var _named := PackedStringArray()
static func _formats() -> PackedStringArray:
	if _named.is_empty():
		for n in ClassDB.class_get_enum_constants("RenderingDevice", "DataFormat"):
			_named.append(n.trim_prefix("DATA_FORMAT_"))
	return _named

static func _bytes(kind: String, f: RDTextureFormat) -> float:
	var one := 0.0 # bits a point
	if kind.begins_with("ASTC"):
		var b := kind.get_slice("_", 1).split("x")
		one = 128.0 / (b[0].to_int() * b[1].to_int())
	elif kind.begins_with("BC1") or kind.begins_with("BC4") or kind.begins_with("ETC2_R8G8B8_") or kind.begins_with("ETC2_R8G8B8A1") or kind.begins_with("EAC_R11_"):
		one = 4.0
	elif kind.begins_with("BC") or kind.begins_with("ETC2") or kind.begins_with("EAC"):
		one = 8.0
	else:
		for m in RegEx.create_from_string("[RGBAXDSE](\\d+)").search_all(kind.replace("SFLOAT", "").replace("SRGB", "")):
			one += m.get_string(1).to_int()
	return one / 8.0 * f.width * f.height * f.depth * f.array_layers * (1 << f.samples) * (4.0 / 3.0 if f.mipmaps > 1 else 1.0) / 1048576.0

# ---------------------------------------------------------------- all of it, written
var report := ""
var writing := false

func write() -> void:
	may_ask = true
	writing = true
	_states.append([Time.get_ticks_msec() / 1000.0] + _state())
	var l := PackedStringArray()
	_head(l)
	await get_tree().process_frame
	_seconds(l)
	_costs(l)
	_pass_list(l)
	await get_tree().process_frame
	_functions(l)
	_hitches(l)
	await get_tree().process_frame
	_drawn_list(l)
	await get_tree().process_frame
	await _memory(l)
	_nodes(l)
	await get_tree().process_frame
	_file_list(l)
	_rest_of_it(l)
	may_ask = false
	writing = false
	report = "\n".join(l)
	_store()

static func _mean(rows: Array, k: int) -> float:
	var s := 0.0
	for r: PackedFloat32Array in rows:
		s += r[k]
	return s / maxi(1, rows.size())

static func _at(rows: Array, k: int, u: float) -> float:
	var a := PackedFloat32Array()
	for r: PackedFloat32Array in rows:
		a.append(r[k])
	a.sort()
	return a[clampi(int(u * a.size()), 0, a.size() - 1)] if a else 0.0

func _head(l: PackedStringArray) -> void:
	# (nothing of the game is named in here: it would all be read with this, before the start)
	var set_v: Dictionary = load("res://scripts/settings.gd").get("v")
	var spec: Dictionary = load("res://scripts/settings.gd").get("SPEC")
	l.append("AUDITORÍA · Operación Tifón %s · %s · %s · %s" % [ProjectSettings.get_setting("application/config/version", ""), load("res://scripts/site.gd").called(load("res://scripts/settings.gd").place()), set_v["mode"], set_v["hour"]])
	var mem := text("/proc/meminfo")
	l.append("Equipo: %s %s · %s × %d · RAM %d MB (libres %d)" % [OS.get_name(), OS.get_model_name(), OS.get_processor_name(), OS.get_processor_count(), int(_field(mem, "MemTotal") / 1024.0), int(_field(mem, "MemAvailable") / 1024.0)])
	if not Trail.out.is_empty():
		l.append("Apartado en este equipo: %s · %s" % [", ".join(Trail.out), Trail.why])
	l.append("Gráfica: %s · %s · %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), RenderingServer.get_current_rendering_method()])
	var eye: Vector2i = _main.eye.size if is_instance_valid(_main) else Vector2i.ZERO
	l.append("Pantalla %s a %.0f Hz · ventana %s · escena %s" % [DisplayServer.screen_get_size(), DisplayServer.screen_get_refresh_rate(), get_window().size, eye])
	l.append("Programas de la gráfica guardados de otras veces, al abrir: " + _cache)
	if DirAccess.dir_exists_absolute("user://vulkan"):
		for n in DirAccess.get_files_at("user://vulkan"):
			if n.ends_with(".cache"):
				l.append("  ahora: " + _fit("user://vulkan/" + n))
	l.append("Programas pedidos: interfaz %d, malla %d, material %d, al dibujar %d, a medida %d" % Array(_programs()))
	var set_ := PackedStringArray()
	for k: String in set_v:
		if spec.has(k):
			set_.append("%s=%s" % [k, set_v[k]])
	l.append("Ajustes: " + " ".join(set_))
	for s: Array in _strong:
		l.append("Fuerza de la gráfica (%s): cálculo %.2f ms = %.0f mil millones de productos/s; copiar 32 MB %.2f ms = %.1f GB/s" % [s[0], s[1], s[3], s[2], s[4]])
	l.append("Medir una función cuesta %.2f µs que no se ven, ya restados · la propia auditoría: %.2f ms por imagen" % [extra, _self / maxi(1, _selfs)])
	l.append("\n## ARRANQUE (paso, cuándo empezó en ms, programas pedidos hasta entonces: malla/material/dibujar/a medida)")
	for s: Array in _made_steps:
		l.append("%s | %d | %d/%d/%d/%d" % [s[0], s[1], s[2][1], s[2][2], s[2][3], s[2][4]])
	l.append("\n## CÓMO FUE CADA PARTE (imágenes, FPS; ms: media/mitad/99 %/peor; gráfica media/peor; dibujar en el procesador; juego; física y pasos por imagen; dibujar con su espera; resto; dibujos; miles de triángulos; programas nuevos)")
	for p: String in _rows:
		var r: Array = _rows[p]
		if r.is_empty():
			continue
		l.append("%s | %d, %.1f | %.1f/%.1f/%.1f/%.1f | %.1f/%.1f | %.2f | %.2f | %.2f ×%.1f | %.1f | %.1f | %d | %d | %d" % [p, r.size(), 1000.0 / maxf(0.01, _mean(r, 1)), _mean(r, 1), _at(r, 1, 0.5), _at(r, 1, 0.99), _at(r, 1, 1.0), _mean(r, 2), _at(r, 2, 1.0), _mean(r, 3), _mean(r, 4), _mean(r, 5), _mean(r, 6), _mean(r, 7), _mean(r, 8), int(_mean(r, 9)), int(_mean(r, 10) / 1000.0), int(_mean(r, 11) * r.size())])
	l.append("\n## DIBUJOS POR IMAGEN, DÓNDE (parte: qué = de media, lo más, miles de triángulos)")
	for p: String in _where:
		var o := PackedStringArray()
		for k: int in _where[p]:
			var w: Array = _where[p][k]
			o.append("%s %s = %.0f, %d, %.0f" % [_vp_names.get(k / 4, "otra"), ["a la vista", "sombras", "interfaz"][k % 4], float(w[1]) / w[0], w[3], w[2] / 1000.0 / w[0]])
		if o:
			l.append(p + ": " + " · ".join(o))
	l.append("\n## COLA DE PROGRAMAS POR COMPILAR (segundo: lo que esperó en ms una tarea puesta al final)")
	var q := PackedStringArray()
	for w: Array in _queue:
		q.append("%.0f:%.0f" % [w[0] / 1000.0, w[1]])
	l.append(" ".join(q))
	l.append("\n## ESTADO DEL TELÉFONO (segundo | MHz de cada núcleo | gráfica | calor)")
	for s: Array in _states:
		l.append("%.0f | %s | %s | %s" % s)

func _seconds(l: PackedStringArray) -> void:
	l.append("\n## SEGUNDO A SEGUNDO (s parte | imágenes media/peor ms | gráfica | dibujar juego física×pasos espera | dibujos kTri | programas archivos | vídeo/texturas MB | objetos recursos nodos | cuerpos pares | cola ms | dónde | RAM MB)")
	var every := maxi(1, ceili(_secs.size() / 260.0))
	var was := ""
	for i in range(0, _secs.size(), every):
		var s: Array = _secs[i]
		l.append("%.0f%s|%d %.0f/%.0f|%.1f|%.1f %.1f %.1f×%.1f %.1f|%d %d|%d %d|%d/%d|%d %d %d|%d %d|%.0f|%.0f,%.0f,%.0f|%d" % [s[0], "" if s[1] == was else " " + s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], s[12] / 1000.0, s[13], s[14], s[15], s[16], s[17], s[18], s[19], s[20], s[21], s[22], s[23].x, s[23].y, s[23].z, s[24]])
		was = s[1]

func _costs(l: PackedStringArray) -> void:
	if _cost.is_empty():
		return
	l.append("\n## LO QUE CUESTA CADA COSA, QUITÁNDOLA (gráfica: antes → sin ella = ahorro | dibujar en el procesador | imagen entera, ms)")
	for c: Array in _cost:
		l.append("%s | %.2f → %.2f = %.2f | %.2f → %.2f | %.1f → %.1f" % [c[0], c[1][0], c[2][0], c[1][0] - c[2][0], c[1][1], c[2][1], c[1][2], c[2][2]])
	l.append(EDGES)

func _pass_list(l: PackedStringArray) -> void:
	for p: String in _passes:
		if p.begins_with("arranque") and p != "arranque: Listo":
			continue
		var frames: int = maxi(1, (_rows.get(p, []) as Array).size())
		l.append("\n## PASOS DE LA GRÁFICA · %s (paso | veces por imagen | gráfica ms por imagen, peor | procesador ms por imagen, peor)" % p)
		var ks: Array = _passes[p].keys()
		ks.sort_custom(func(a: String, b: String) -> bool: return _passes[p][a][1] + _passes[p][a][3] > _passes[p][b][1] + _passes[p][b][3])
		for k: String in ks:
			var q: Array = _passes[p][k]
			if q[1] / frames > 0.004 or q[3] / frames > 0.004 or q[2] > 1.0:
				l.append("%s | %.2f | %.3f, %.2f | %.3f, %.2f" % [k, float(q[0]) / frames, q[1] / frames, q[2], q[3] / frames, q[4]])

func _functions(l: PackedStringArray) -> void:
	for p: String in _fn:
		var q: Array = _fn[p]
		var n: int = maxi(1, q[5])
		var sum := 0.0
		var times := 0
		var ks: Array = []
		for i in names.size():
			if q[0][i] > 0:
				ks.append(i)
				sum += q[1][i]
				times += q[0][i]
		ks.sort_custom(func(a: int, b: int) -> bool: return q[1][a] > q[1][b])
		l.append("\n## FUNCIONES · %s (%d imágenes; todas juntas %.2f ms y %d llamadas por imagen) (función | veces por imagen | suyo ms por imagen | con lo que llama | la vez peor ms)" % [p, n, sum / n / 1000.0, times / n])
		for i: int in ks:
			l.append("%s | %.2f | %.3f | %.3f | %.2f" % [names[i], float(q[0][i]) / n, q[1][i] / n / 1000.0, q[2][i] / n / 1000.0, q[3][i] / 1000.0])
		for i: int in q[4]:
			l.append("[otro hilo] %s | %.2f | %.3f" % [names[i], float(q[4][i][0]) / n, q[4][i][1] / n / 1000.0])

func _hitches(l: PackedStringArray) -> void:
	_hitch.sort_custom(func(a: Array, b: Array) -> bool: return a[1][1] > b[1][1])
	l.append("\n## TIRONES (%d; los 60 peores) (segundo parte: ms | gráfica dibujar juego física×pasos espera resto | programas malla/material/dibujar/a medida | archivos | funciones | además)" % _hitch.size())
	var o := _hitch.filter(func(h: Array) -> bool: return not h[0].begins_with("arranque")).slice(0, 60)
	for h: Array in o:
		var r: PackedFloat32Array = h[1]
		var fn := PackedStringArray()
		for f: Array in h[5]:
			fn.append("%s %.1f ms ×%d" % [names[f[1]], f[0], f[2]])
		l.append("%.1f %s: %.0f | %.1f %.1f %.1f %.1f×%d %.1f %.1f | %d/%d/%d/%d | %d %s | %s | %s" % [r[0], h[0], r[1], r[2], r[3], r[4], r[5], int(r[6]), r[7], r[8], h[2][1], h[2][2], h[2][3], h[2][4], h[4], " ".join(Array(h[3]).map(func(s: String) -> String: return s.get_file())), "; ".join(fn), "; ".join(h[6])])

func _drawn_list(l: PackedStringArray) -> void:
	# (all the phases of the game together: what is drawn does not depend on what is being measured)
	var n := 0
	var pieces := 0
	var by := {"shader": {}, "mat": {}, "mesh": {}, "tex": {}}
	for p: String in _drawn:
		if p == "medir por partes" and _drawn.size() > 1:
			continue
		n += _drawn[p]["n"]
		pieces += _drawn[p]["pieces"]
		for k: String in by:
			for id: Variant in _drawn[p][k]:
				var q: Array = by[k].get_or_add(id, [0, 0, 0])
				for i in 3:
					q[i] += _drawn[p][k][id][i]
	n = maxi(1, n)
	var frames := 0
	for p: String in _rows:
		if not p.begins_with("arranque"):
			frames += (_rows[p] as Array).size()
	l.append("\n## LO QUE SE DIBUJA (mirado %d veces; %d piezas de media ante los ojos)" % [n, pieces / n])
	var sorted := func(d: Dictionary, i: int) -> Array:
		var ks := d.keys()
		ks.sort_custom(func(a: Variant, b: Variant) -> bool: return d[a][i] > d[b][i])
		return ks
	l.append("### SHADERS (cuál | dibujos por imagen | miles de triángulos por imagen, sin reducir por distancia)")
	for k: String in sorted.call(by["shader"], 1):
		l.append("%s | %.1f | %.1f" % [k, float(by["shader"][k][1]) / n, by["shader"][k][2] / 1000.0 / n])
	l.append("### MATERIALES (cuál, shader | dibujos por imagen | miles de triángulos)")
	for k: int in sorted.call(by["mat"], 1):
		var m: Array = _mats.get(k, ["(sin material)", "", []])
		l.append("%s, %s | %.2f | %.1f" % [m[0], m[1], float(by["mat"][k][1]) / n, by["mat"][k][2] / 1000.0 / n])
	l.append("### MALLAS (cuál | copias por imagen | miles de triángulos por imagen | triángulos y vértices de una)")
	var few := PackedStringArray()
	for k: Array in sorted.call(by["mesh"], 2):
		var me: Array = _meshes[k[0]]
		var called_ := (me[0] as String).replace("map.scn::", "").replace("Sketchfab_Scene_", "").replace("ArrayMesh_", "")
		var q: Array = by["mesh"][k]
		if q[2] / 1000.0 / n < 0.25:
			few.append("%s.%d %.1f×%d" % [called_ if called_ else me[1], k[1], float(q[1]) / n, q[2] / maxi(1, q[1])])
			continue
		l.append("%s.%d | %.2f | %.2f | %d %d" % [called_ if called_ else me[1], k[1], float(q[1]) / n, q[2] / 1000.0 / n, q[2] / maxi(1, q[1]), me[2][k[1]]])
	l.append("Las demás (copias por imagen × triángulos de una): " + " · ".join(few))
	_tex_use = {}
	for k: int in by["tex"]:
		var q: Array = by["tex"][k]
		var u: Array = _tex_use.get_or_add(_texs[k][0], [0.0, 0, 0])
		u[0] += float(q[1]) / n
		u[1] = maxi(u[1], 100 * q[0] / n)
		u[2] += int(float(q[1]) / n * frames)

var _tex_use := {} # name -> [draws that read it an image, of each 100 images in how many, draws in all]

## A path without what they all share.
static func _short(p: String) -> String:
	return p.trim_prefix("res://").replace(".godot/imported/", "~").replace("maps/", "")

func _memory(l: PackedStringArray) -> void:
	var tex := await _textures()
	var sum := 0.0
	for t: Array in tex:
		sum += t[0]
	l.append("\n## MEMORIA DE LA GRÁFICA: %d MB (texturas %d, geometría y datos %d) · en la lista de abajo %d texturas y %d MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, tex.size(), int(sum)])
	if _rd:
		l.append("Según el dispositivo: texturas %d, búferes %d, total %d MB · copias en la última imagen:%s" % [_rd.get_memory_usage(RenderingDevice.MEMORY_TEXTURES) / 1048576, _rd.get_memory_usage(RenderingDevice.MEMORY_BUFFERS) / 1048576, _rd.get_memory_usage(RenderingDevice.MEMORY_TOTAL) / 1048576, _rd.get_perf_report()])
	l.append("### TEXTURAS, TODO DE CADA UNA (cuál | tamaño y formato | MB en la gráfica | dibujos que la leen por imagen | en cuántas de cada 100 imágenes | dibujos que la leyeron en toda la sesión | veces leída del archivo | vuelta a leer jugando: veces, ms | cambiada en la gráfica: a qué parte de su tamaño × veces)")
	l.append("(buscadas: %s)" % _unfound)
	_lock.lock()
	var reads := {}
	for p: String in files:
		if p.get_extension() in ["ctex", "webp", "png", "res"]:
			var k := _bare(p)
			reads[k] = maxi(reads.get(k, 0), files[p][0])
	var again: Dictionary = (told.get("Texturas leídas otra vez mientras se juega", {}) as Dictionary).duplicate(true)
	var put := {}
	for w: String in told.get("Texturas cambiadas en la gráfica", {}):
		(put.get_or_add(w.get_slice("|", 0), []) as Array).append("%s×%d" % [w.get_slice("|", 1), told["Texturas cambiadas en la gráfica"][w][0]])
	_lock.unlock()
	var same := {}
	for t: Array in tex:
		var q: Array = same.get_or_add(t[2] if t[2] != "(del motor)" else "(del motor) " + t[1], [0, 0.0, {}])
		q[0] += 1
		q[1] += t[0]
		var f: String = t[1].replace("_UNORM_BLOCK", "").replace("_PACK32", "").replace("_UNORM", "").replace(" copias)", "c)")
		var kind: String = f.get_slice(" (", 0).get_slice(" ", f.get_slice(" (", 0).get_slice_count(" ") - 1)
		var size: String = f.get_slice(" (", 0).trim_suffix(" " + kind)
		if size.get_slice("×", 0) == size.get_slice("×", 1).get_slice(" ", 0):
			size = size.get_slice("×", 0) + "²" + size.substr(size.get_slice("×", 0).length() * 2 + 1)
		(q[2].get_or_add(kind + ("" if f.contains("c)") else " sin copias"), []) as Array).append(size)
	for k: String in _tex_use:
		if not same.has(k):
			same[k] = [1, 0.0, {"(no hallada)": []}]
	var ks := same.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return same[a][1] > same[b][1])
	var small := [0, 0.0]
	for k: String in ks:
		var q: Array = same[k]
		var u: Array = _tex_use.get(k, [0.0, 0, 0])
		if q[1] < 0.02 and u[2] == 0:
			small[0] += q[0]
			small[1] += q[1]
			continue
		var g: Array = again.get(k, [0, 0.0])
		var how := PackedStringArray()
		for f: String in q[2]:
			var z: Array = q[2][f]
			var times := {}
			for a: String in z:
				times[a] = times.get(a, 0) + 1
			how.append("+".join(times.keys().map(func(a: String) -> String: return a + ("(×%d)" % times[a] if times[a] > 1 else ""))) + " " + f)
		var row := "%s | %s | %.2f | %.1f | %d | %d | %d | %s | %s" % [k if not k.begins_with("(del motor)") else "(del motor)", ", ".join(how), q[1], u[0], u[1], u[2], reads.get(k, 0), "%d, %.0f" % [g[0], g[1]] if g[0] else "", " ".join(put.get(k, []))]
		l.append(row.trim_suffix(" |  | "))
	l.append("%d pequeñas sin usar | %.2f MB" % small)
	# the processor's
	var st := text("/proc/self/status")
	l.append("\n## MEMORIA DEL PROCESADOR: residente %d MB (lo más %d) · del motor %.0f MB · hilos %d" % [_field(st, "VmRSS") / 1024, _field(st, "VmHWM") / 1024, OS.get_static_memory_usage() / 1048576.0, _field(st, "Threads")])
	l.append("### (MB residentes | MB suyos | de qué)")
	var by := {}
	var name_ := ""
	for q in text("/proc/self/smaps").split("\n"):
		if q == "":
			continue
		var c := q.unicode_at(0)
		if (c >= 48 and c <= 57) or (c >= 97 and c <= 102): # (the head of one)
			var f := q.split(" ", false, 5)
			name_ = f[5].strip_edges() if f.size() > 5 else "(sin nombre)"
			if name_.begins_with("/") and not name_.begins_with("/dev"):
				name_ = name_.get_file()
			elif name_.begins_with("[anon:"):
				name_ = name_.get_slice("-", 0)
		elif q.begins_with("Rss:"):
			(by.get_or_add(name_, [0.0, 0.0]) as Array)[0] += q.to_int() / 1024.0
		elif q.begins_with("Private_Dirty:") or q.begins_with("Private_Clean:"):
			(by.get_or_add(name_, [0.0, 0.0]) as Array)[1] += q.to_int() / 1024.0
	ks = by.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return by[a][0] > by[b][0])
	for k: String in ks:
		if by[k][0] > 0.7:
			l.append("%.1f | %.1f | %s" % [by[k][0], by[k][1], k])
	if _threads.size() > 1:
		var a: Dictionary = _threads[0][1]
		var b: Dictionary = _threads[-1][1]
		var span: float = maxf(1.0, _threads[-1][0] - _threads[0][0])
		l.append("\n## HILOS (de cada 100 de un núcleo, en los %.0f s medidos | en toda la sesión s | cuál)" % (span / 1000.0))
		var o := []
		for id: int in b:
			o.append([(b[id][1] - (a[id][1] if a.has(id) else 0.0)) / span * 100.0, b[id][1] / 1000.0, b[id][0]])
		o.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
		for q: Array in o:
			if q[1] > 0.05:
				l.append("%.1f | %.1f | %s" % q)

func _nodes(l: PackedStringArray) -> void:
	var by := {}
	var geo := {}
	var still := [0, 0]
	var todo: Array = [get_tree().root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		var s := n.get_script() as Script
		var k: String = n.get_class() + (" " + (s.get_global_name() if s.get_global_name() else s.resource_path.get_file()) if s else "")
		var q: Array = by.get_or_add(k, [0, 0, 0, 0])
		q[0] += 1
		q[1] += 1 if n.is_processing() else 0
		q[2] += 1 if n.is_physics_processing() else 0
		q[3] += 1 if n.is_processing_internal() or n.is_physics_processing_internal() else 0
		if n is GeometryInstance3D:
			var p := _of(n)
			still[0] += 1
			for g: Array in p[0]:
				still[1] += int(g[2] * p[1])
				var me := instance_from_id(g[0]) as ArrayMesh
				if me and not geo.has([g[0], g[1]]):
					var f: int = me.surface_get_format(g[1])
					var v: int = me.surface_get_array_len(g[1])
					var R := RenderingServer
					geo[[g[0], g[1]]] = [v * (R.mesh_surface_get_format_vertex_stride(f, v) + R.mesh_surface_get_format_normal_tangent_stride(f, v) + R.mesh_surface_get_format_attribute_stride(f, v) + R.mesh_surface_get_format_skin_stride(f, v)) + me.surface_get_array_index_len(g[1]) * R.mesh_surface_get_format_index_stride(f, v), v]
	var ks := by.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return by[a][1] + by[a][2] + by[a][3] > by[b][1] + by[b][2] + by[b][3] if by[a][1] + by[a][2] + by[a][3] != by[b][1] + by[b][2] + by[b][3] else by[a][0] > by[b][0])
	var bytes := 0.0
	var verts := 0
	for k: Array in geo:
		bytes += geo[k][0]
		verts += geo[k][1]
	l.append("\n## NODOS (clase | cuántos | con _process | con _physics_process | con trabajo propio del motor)")
	for k: String in ks:
		l.append("%s | %d | %d | %d | %d" % [k, by[k][0], by[k][1], by[k][2], by[k][3]])
	l.append("Piezas 3D %d con %d mil triángulos en total · mallas distintas %d, %d mil vértices, %.0f MB · materiales %d · shaders %d" % [still[0], still[1] / 1000, geo.size(), verts / 1000, bytes / 1048576.0, _mats.size(), _lists.size()])
	l.append("\n## CONTADORES DEL MOTOR")
	var o := PackedStringArray()
	var called := ClassDB.class_get_enum_constants("Performance", "Monitor")
	for i in called.size() - 1:
		var v := Performance.get_monitor(i)
		if v != 0.0:
			o.append("%s=%s" % [called[i], String.num(v, 4)])
	l.append(" ".join(o))

func _file_list(l: PackedStringArray) -> void:
	_lock.lock()
	var all := files.duplicate(true)
	_lock.unlock()
	var kinds := {}
	var often := []
	var once := {}
	for p: String in all:
		var q: Array = all[p]
		var k: Array = kinds.get_or_add(p.get_extension(), [0, 0, 0.0])
		if q[0] > 0:
			k[0] += 1
		k[1] += q[0]
		k[2] += q[3]
		if q[0] > 1 or q[1] > 3 or q[3] > 25.0:
			often.append(p)
		elif q[0] == 1:
			(once.get_or_add(p.get_base_dir(), []) as Array).append(p)
	l.append("\n## ARCHIVOS LEÍDOS (tipo | cuántos distintos | lecturas | ms hasta el siguiente en su hilo)")
	for k: String in kinds:
		l.append("%s | %d | %d | %.0f" % [k, kinds[k][0], kinds[k][1], kinds[k][2]])
	l.append("### Los leídos más de una vez, muy consultados o lentos (archivo | veces leído, en el hilo del juego | consultas | primera vez s | ms)")
	often.sort_custom(func(a: String, b: String) -> bool: return all[a][3] > all[b][3])
	for p: String in often:
		l.append("%s | %d, %d | %d | %.1f | %.0f" % [_short(p), all[p][0], all[p][4], all[p][1], all[p][2] / 1000.0, all[p][3]])
	l.append("### Los demás, leídos una vez (carpeta: archivos)")
	for d: String in once:
		if d.contains(".godot/imported"):
			l.append("%s: %d (los que el motor hizo de los de las otras carpetas)" % [_short(d), (once[d] as Array).size()])
			continue
		l.append("%s: %s" % [_short(d) if d != "res://" else "/", " ".join((once[d] as Array).map(func(p: String) -> String: return p.get_file().get_slice("-", 0) if p.contains("imported") else p.get_file()))])

func _rest_of_it(l: PackedStringArray) -> void:
	_lock.lock()
	var all := told.duplicate(true)
	_lock.unlock()
	for k: String in all:
		if k.begins_with("Texturas"): # (with the pictures)
			var sum := [0, 0.0, 0.0]
			for w: String in all[k]:
				for i in 3:
					sum[i] += all[k][w][i]
			l.append("\n%s: %d veces, %.0f ms, %.0f MB (el detalle, en la tabla de texturas)" % [k, sum[0], sum[1], sum[2]])
			continue
		var ks: Array = all[k].keys()
		ks.sort_custom(func(a: String, b: String) -> bool: return all[k][a][0] > all[k][b][0])
		l.append("\n## %s (qué | veces | ms | MB)" % k.to_upper())
		for w: String in ks:
			l.append("%s | %d | %.1f | %.2f" % [_short(w), all[k][w][0], all[k][w][1], all[k][w][2]])
	l.append("\nFIN DEL REGISTRO")

## How much of it can be copied at once (a phone's clipboard refuses more).
const PART := 200000
func parts() -> PackedStringArray:
	var o := PackedStringArray()
	var b := ""
	for q in report.split("\n"):
		if b.length() + q.length() > PART:
			o.append(b)
			b = ""
		b += q + "\n"
	o.append(b)
	return o
