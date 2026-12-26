class_name Near
extends Node
## The pictures of a migrated map as large as the screen can show them from where one stands, and no larger: a
## house in the woods had a gigabyte of them on the card, all at their full size, of which a room and what is seen
## from its windows need a fifth. The map is loaded with small ones (tools/near.py: the same file without its
## largest copies) and each grows and shrinks by the copies that its own file has, those that the card would take
## at that distance: what is seen is, dot by dot, what it was. How near each has to be: tools/near.gd.

const PLAIN := ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture", "emission_texture"]
const AHEAD := 4.0 # (metres sooner than it is needed: a good half second at a run)
const AFTER := 9.0 # (and smaller again this much farther than that)
const SPARE := 192.0 # megabytes of larger ones than are needed that are kept: he comes back to the room he has just left, and
                     # each was read again, two thousand times in three minutes (those longest not needed go first)
const EVERY := 0.2 # seconds from one look around to the next
const AT_ONCE := 3 # on their way, while playing
const NEARER := 0.25 # (metres: what is touched is no nearer than that to the eye)

static var I: Near

var _main: Node
var _cut := PackedInt32Array() # how many times smaller its small one is (0: it has none)
var _side := PackedInt32Array() # texels, the short side of the full one
var _sets := PackedInt32Array()
var _rows := PackedFloat32Array()
var _who := PackedInt32Array() # which piece of the map each row is (-1: what is always there)
var _file := PackedStringArray() # where all of it is
var _small: Array[Texture2D] = []
var _on: Array = [] # for each, the materials it is on: [[material, by what name], ...]
var _now := PackedInt32Array() # how many times smaller than the full one is that there now
var _mb := PackedFloat32Array() # megabytes of the full one
var _idle := {} # those larger than need be -> since when
var _odd := PackedInt32Array() # what the last look found: those that are not as large as they are to be,
var _soon := PackedInt32Array() # and of each how many times smaller it may be soon,
var _keep := PackedInt32Array() # and to be kept
var _asked := {} # those to come -> how many times smaller
var _going := {} # those being read -> the task
var _come := {} # those read -> [the picture, how many times smaller]
var _lock := Mutex.new()
static var _one := Mutex.new()
var _task := -1
var _need := PackedFloat32Array() # what the last look found: texels needed soon, and to keep, one after the other
var _t := 0.0
var _next := 0.0
var _last := [] # what the last look was from
var _views := {} # what is seen from round the last few places
var _rooms := PackedVector3Array() # where the rooms' mirrors are, while they are drawn
var _frames := 0

static func has(world: Node3D) -> bool:
	return ResourceLoader.exists(world.scene_file_path.get_base_dir() + "/near.res")

## Says whether the map has any that can be small.
func setup(world: Node3D, main: Node) -> bool:
	I = self
	name = "Near"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = main
	var d: Resource = load(world.scene_file_path.get_base_dir() + "/near.res")
	var names: PackedStringArray = d.get_meta("names")
	_cut = d.get_meta("cut")
	_side = d.get_meta("side")
	_sets = d.get_meta("sets")
	_rows = d.get_meta("rows")
	_who = d.get_meta("who")
	var n := names.size()
	_file.resize(n)
	_small.resize(n)
	_mb.resize(n)
	_soon.resize(n)
	_keep.resize(n)
	_need.resize(n * 2)
	_now = _cut.duplicate()
	var by := {}
	for i in n:
		_on.append([])
		_file[i] = _whole(names[i]) if _cut[i] > 0 else ""
		if _file[i] != "":
			by[names[i]] = i
	if by.is_empty(): # (a map that came with its pictures whole)
		return false
	for p in world.find_children("*", "ReflectionProbe", true, false):
		_rooms.append((p as Node3D).global_transform * (p as ReflectionProbe).origin_offset)
	var done := {}
	for g: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		var mi := g as MeshInstance3D
		var me: Mesh = mi.mesh if mi else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D else null)
		for k in me.get_surface_count() if me else 0:
			var m := mi.get_active_material(k) if mi else me.surface_get_material(k)
			while m and not done.has(m):
				done[m] = true
				_take(m, by)
				m = m.next_pass
	return true

func _take(m: Material, by: Dictionary) -> void:
	var names: Array = PLAIN
	if m is ShaderMaterial:
		names = (m.shader.get_shader_uniform_list() as Array).map(func(u: Dictionary) -> String: return u["name"]) if m.shader else []
	for u: String in names:
		var t: Variant = m.get_shader_parameter(u) if m is ShaderMaterial else m.get(u)
		if not t is Texture2D or not by.has(t.resource_path):
			continue
		var i: int = by[t.resource_path]
		_small[i] = t
		_mb[i] = float(t.get_width() * t.get_height()) * _cut[i] * _cut[i] * 4.0 / 3.0 / 1048576.0
		if Audit.on:
			Audit.called[t.get_instance_id()] = _file[i]
		_on[i].append([m, u])
		if u == "t_b" and m is ShaderMaterial:
			m.set_shader_parameter("t_fine", float(_cut[i]))

## The file with all of it, of a picture whose name now means the small one ("~": tools/near.py).
static func _whole(path: String) -> String:
	var c := ConfigFile.new()
	if c.load(path + ".import") != OK:
		return ""
	var f: String = c.get_value("remap", "path", "")
	if not f.ends_with("~.ctex"):
		return ""
	f = f.trim_suffix("~.ctex") + ".ctex"
	return f if FileAccess.file_exists(f) else ""

func _put(i: int, t: Texture2D, cut: int) -> void:
	_now[i] = cut
	_idle.erase(i)
	if Audit.on and t:
		Audit.called[t.get_instance_id()] = _file[i]
		Audit.note("Texturas cambiadas en la gráfica", Audit._bare(_file[i]) + "|1/%d" % cut)
	for q: Array in _on[i]:
		if q[0] is ShaderMaterial:
			q[0].set_shader_parameter(q[1], t)
			if q[1] == "t_b": # (leaves are kept as thick as they are by the size of their picture: map.gdshaderinc)
				q[0].set_shader_parameter("t_fine", float(cut))
		else:
			q[0].set(q[1], t)

func _process(dt: float) -> void:
	_t += dt
	_frames += 1
	if _frames > 60 + _rooms.size() * 16: # (a face of one each frame: seen.gd)
		_rooms.clear()
	if not _going.is_empty():
		_take_in()
	if not _asked.is_empty():
		_send(AT_ONCE)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_heed()
	if _t < _next:
		return
	_next = _t + EVERY
	var asks := [_where().snapped(Vector3(0.4, 0.4, 0.4)), _dot(), _rooms.size(), _back()]
	if asks == _last:
		return
	_last = asks
	_task = WorkerThreadPool.add_task(_look.bind(_where(), _dot(), _rooms, _back(), _now.duplicate()), false, "near")

func _where() -> Vector3:
	var c := _main.get_viewport().get_camera_3d()
	return c.global_position if c else _start()

func _start() -> Vector3:
	return (_main.get("world").spawn["pos"] as Vector3) + Vector3(0, 1.6, 0)

## Where he is about to be, if that is elsewhere: who has fallen gets up where he came in.
func _back() -> Vector3:
	var g: Variant = _main.get("game")
	return _start() if g and g.dead else Vector3.INF

## How wide a point of the screen is (radians), through the strongest sight he carries.
func _dot() -> float:
	var p: Variant = _main.get("player")
	var mag: float = maxf(1.0, p.vm.strongest()) if p and p.vm else 1.0
	return 2.0 * tan(deg_to_rad(ViewModel.FOV_HIP * 0.5)) / mag / maxf(Eye.I.size.y if Eye.I else 1080, 1.0)

## How large each has to be from there (on another thread: it is some thousands of boxes).
func _look(at: Vector3, dot: float, rooms: PackedVector3Array, back: Vector3, now: PackedInt32Array) -> void:
	var out := PackedFloat32Array()
	out.resize(_need.size())
	_from(at, dot, AHEAD, AFTER, out, _shown(at, AHEAD), _shown(at, AFTER))
	if back.is_finite():
		_from(back, dot, AHEAD, AFTER, out, _shown(back, AHEAD), _shown(back, AFTER))
	for p in rooms: # (a face of theirs is a quarter turn over so many points)
		_from(p, 2.0 / 128.0, 0.0, 0.0, out, PackedByteArray(), PackedByteArray())
	_need = out
	_odd.clear()
	for i in _file.size():
		if _file[i] == "":
			continue
		_soon[i] = _fit(i, out[i * 2])
		_keep[i] = _fit(i, out[i * 2 + 1])
		if _soon[i] < now[i] or _keep[i] > now[i]:
			_odd.append(i)

## The pieces that may be seen from there or a little farther on: what is behind the walls can stay small.
func _shown(at: Vector3, r: float) -> PackedByteArray:
	var s := _main.get("seen") as Seen
	if s == null:
		return PackedByteArray()
	var key := [s.off, (at / 0.75).floor(), r]
	if not _views.has(key):
		if _views.size() > 11:
			_views.clear()
		_views[key] = s.around(((at / 0.75).floor() + Vector3(0.5, 0.5, 0.5)) * 0.75, r + 0.6)
	return _views[key]

func _from(at: Vector3, dot: float, ahead: float, after: float, out: PackedFloat32Array, now: PackedByteArray, later: PackedByteArray) -> void:
	var i := 0
	var o := 0
	var r := -1
	while i < _sets.size():
		var n := _sets[i]
		var many := _sets[i + 1 + n]
		var soon := 0.0
		var keep := 0.0
		for q in many:
			r += 1
			var w := _who[r]
			if w >= 0 and not later.is_empty() and later[w >> 3] >> (w & 7) & 1 == 0:
				o += 7
				continue
			var x := maxf(absf(at.x - _rows[o]) - _rows[o + 3], 0.0)
			var y := maxf(absf(at.y - _rows[o + 1]) - _rows[o + 4], 0.0)
			var z := maxf(absf(at.z - _rows[o + 2]) - _rows[o + 5], 0.0)
			var d := sqrt(x * x + y * y + z * z)
			var k := _rows[o + 6] / dot
			if w < 0 or now.is_empty() or now[w >> 3] >> (w & 7) & 1:
				soon = maxf(soon, k / maxf(d - ahead, NEARER))
			keep = maxf(keep, k / maxf(d - after, NEARER))
			o += 7
		for q in n:
			var w := _sets[i + 1 + q] * 2
			out[w] = maxf(out[w], soon)
			out[w + 1] = maxf(out[w + 1], keep)
		i += n + 2

## How many times smaller than the full one it may be, to have so many texels.
func _fit(i: int, texels: float) -> int:
	var c := _cut[i]
	while c > 1 and _side[i] < texels * c:
		c >>= 1
	return c

func _heed() -> void:
	for i: int in _asked.keys(): # (no longer needed)
		if not _going.has(i) and _soon[i] >= _now[i]:
			_asked.erase(i)
	var was := _idle
	_idle = {}
	var spare := 0.0
	for i in _odd:
		if _soon[i] < _now[i]:
			_asked[i] = _soon[i]
		elif _keep[i] > _now[i] and _file[i] != "":
			_idle[i] = was.get(i, _t)
			spare += _more(i)
	if spare <= SPARE:
		return
	var old := _idle.keys()
	old.sort_custom(func(a: int, b: int) -> bool: return _idle[a] < _idle[b])
	for i: int in old:
		if spare <= SPARE * 0.8:
			break
		spare -= _more(i)
		if _keep[i] == _cut[i]:
			_put(i, _small[i], _cut[i])
		else:
			_asked[i] = _keep[i]

## Megabytes that it takes over what it has to.
func _more(i: int) -> float:
	return _mb[i] / (_now[i] * _now[i]) - _mb[i] / (_keep[i] * _keep[i])

## The next of them to be read: first those farthest from what they should be.
func _send(most: int) -> void:
	while _going.size() < most:
		var who := -1
		var worst := 0.0
		for i: int in _asked:
			if not _going.has(i):
				var w := float(_now[i]) / float(_asked[i])
				if w > worst:
					worst = w
					who = i
		if who < 0:
			return
		_going[who] = WorkerThreadPool.add_task(_read.bind(who, _file[who], _asked[who]), true, "near") # (before the programs the engine makes ready)

func _take_in() -> void:
	if _going.is_empty():
		return
	_lock.lock()
	var got := _come
	_come = {}
	_lock.unlock()
	for i: int in got:
		WorkerThreadPool.wait_for_task_completion(_going[i])
		_going.erase(i)
		var t: Texture2D = got[i][0]
		if t == null:
			push_warning("not to be read: " + _file[i])
			_file[i] = ""
			_asked.erase(i)
			continue
		if _asked.get(i, 0) == got[i][1]:
			_asked.erase(i)
		_put(i, t, got[i][1])

func _read(i: int, file: String, cut: int) -> void:
	var from := Time.get_ticks_usec()
	var t := smaller(file, cut)
	if Audit.on and t:
		Audit.note("Texturas leídas otra vez mientras se juega", Audit._bare(file), (Time.get_ticks_usec() - from) / 1000.0, t.get_width() * t.get_height() * 4.0 / 3.0 / 1048576.0)
	_lock.lock()
	_come[i] = [t, cut]
	_lock.unlock()

## A picture of 1/cut of the size of that in a .ctex, from the copies of it that the file has: only they are read.
static func smaller(file: String, cut: int) -> Texture2D:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() < 140:
		return null
	var h := f.get_buffer(140) # (the engine's own 56, four of how it is kept, the KTX2 file's 80)
	if h.decode_u32(36) != 3 or h.slice(60, 72) != PackedByteArray([0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]):
		return null
	var K := 60 # (where the KTX2 file begins)
	var all := h.decode_u32(K + 40)
	var skip := 0
	while 1 << skip < cut:
		skip += 1
	var n := all - skip
	if n < 1:
		return null
	var index := f.get_buffer(all * 24)
	var say := h.decode_u32(K + 48)
	var say_n := h.decode_u32(K + 52)
	f.seek(K + say)
	var about := f.get_buffer(say_n)
	var size := Vector2i(maxi(1, h.decode_u32(K + 20) >> skip), maxi(1, h.decode_u32(K + 24) >> skip))
	# what goes before it in a PortableCompressedTexture2D: kept as Basis Universal, its format, its copies, its size
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u16(0, PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL)
	out.encode_u32(4, h.decode_u32(48))
	out.encode_u32(8, n)
	out.encode_u32(12, size.x)
	out.encode_u32(16, size.y)
	out.append_array(h.slice(56, 140))
	var O := 24 # (where the KTX2 file begins now)
	out.encode_u32(O + 20, size.x)
	out.encode_u32(O + 24, size.y)
	out.encode_u32(O + 40, n)
	out.encode_u32(O + 48, 80 + n * 24)
	out.encode_u32(O + 52, say_n)
	out.encode_u32(O + 56, 0) # (of what is said of it in words, nothing)
	out.encode_u32(O + 60, 0)
	out.append_array(index.slice(skip * 24))
	out.append_array(about)
	for i in range(n - 1, -1, -1): # (the smallest first, as they are in the file)
		var at := index.decode_u64((i + skip) * 24)
		var long := index.decode_u64((i + skip) * 24 + 8)
		out.encode_u64(O + 80 + i * 24, out.size() - O)
		f.seek(K + at)
		var b := f.get_buffer(long)
		if b.size() != long:
			return null
		out.append_array(b)
	var t := PortableCompressedTexture2D.new()
	# (the largest one after another: each thread that sends one keeps for good the room it took to send it)
	var big := maxi(size.x, size.y) > 2048
	if big:
		_one.lock()
	t.set("_data", out)
	if big:
		_one.unlock()
	return t if t.get_width() == size.x else null

## The rooms' mirrors have been drawn: from now on, what he sees.
func begin() -> void:
	_rooms.clear()

## All that is needed from where he stands, before anything is shown (boot.gd).
func settle() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_look(_where(), _dot(), _rooms, Vector3.INF, _now)
	_heed()
	while not (_asked.is_empty() and _going.is_empty()):
		_send(maxi(2, OS.get_processor_count() - 2))
		await get_tree().process_frame
		_take_in()

## How many megabytes of them there are now, and how many there would be of them whole (bench.gd).
func weight() -> Vector2:
	var o := Vector2.ZERO
	for i in _file.size():
		if _file[i] != "" and _small[i]:
			var one := float(_small[i].get_width() * _small[i].get_height()) * _cut[i] * _cut[i] * 4.0 / 3.0 / 1048576.0
			o += Vector2(one / (_now[i] * _now[i]), one)
	return o

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for i: int in _going:
		WorkerThreadPool.wait_for_task_completion(_going[i])
	_going.clear()
	if I == self:
		I = null
