class_name Seen
extends Node
## What the walls of a map hide, known beforehand (tools/bake_seen.gd): from each metre and a half of it, which
## of its pieces can be seen, and which other places. The engine worked that out anew each frame, on the
## processor, and on a phone it was the dearest thing in it. Now it is looked up, when the eye goes from one
## place to the next.

static var I: Seen
var _lo := Vector3.ZERO
var _c := 1.0
var _cy := 1.0
var _nx := 0
var _ny := 0
var _nz := 0
var _p := 0 # pieces
var _pb := 0 # bytes a place
var _cb := 0
var _who := PackedInt32Array() # which row each place has (-1: nobody stands there)
var _sees := PackedByteArray()
var _air := PackedByteArray()
var _rid: Array[RID] = []
var _parts := {} # a piece now drawn as several (Herds) → those
var _now := PackedByteArray() # what is shown
var _floor := PackedByteArray() # those that are never hidden
var _row := -2
var _spot := -2 # (the place itself, where nobody can stand and so nothing was written down)
var _wait := 40 # (frames: the rooms' mirrors are drawn first, a face of one each frame, with all there is)
var off := false

## The pieces, always in the same order.
static func pieces(w: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if not w.has_node("Still"): # (the yard: what is drawn of it, and not what only throws its shadow)
		for g in w.get_children():
			if g is GeometryInstance3D and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not g.has_meta("made"):
				out.append(g)
		return out
	for g in w.get_node("Still").find_children("*", "GeometryInstance3D", true, false):
		if not g.has_meta("made"):
			out.append(g)
	return out

## The ground under it all: a hole in it is seen from everywhere, and it costs next to nothing behind a wall.
static func ground(g: Node) -> bool:
	return String(g.name).begins_with("LAND")

static func box(g: GeometryInstance3D) -> AABB:
	if g.custom_aabb.size != Vector3.ZERO:
		return g.custom_aabb
	return g.multimesh.get_aabb() if g is MultiMeshInstance3D else g.get_aabb()

static func whole(n: Node3D, top: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p and p != top:
		if p is Node3D:
			t = p.transform * t
		p = p.get_parent()
	return top.transform * t

static func has(world: Node3D) -> bool:
	return FileAccess.file_exists(world.scene_file_path.get_base_dir() + "/seen.bin")

func setup(world: Node3D) -> bool:
	var f := FileAccess.open_compressed(world.scene_file_path.get_base_dir() + "/seen.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	var k := _part(f).to_float32_array()
	var n := _part(f).to_int32_array()
	_who = _part(f).to_int32_array()
	_sees = _part(f, 1)
	_air = _part(f, 1)
	var all := pieces(world)
	if all.size() != n[3]: # (made for another state of the map)
		push_warning("seen.bin: %d pieces there, %d here" % [n[3], all.size()])
		return false
	_lo = Vector3(k[0], k[1], k[2])
	_c = k[3]
	_cy = k[4]
	_nx = n[0]
	_ny = n[1]
	_nz = n[2]
	_p = n[3]
	_pb = (_p + 7) / 8
	_cb = (_who.size() + 7) / 8
	_floor.resize(_pb)
	for i in all.size():
		# (what the yard has given up to what moves, and the lamps' glow, that has its own say, are left alone)
		var own: bool = all[i].is_queued_for_deletion() or not all[i].visible or (all[i].material_override is ShaderMaterial and all[i].material_override.shader.resource_path.ends_with("halo.gdshader"))
		_rid.append(RID() if own else all[i].get_instance())
		if ground(all[i]):
			_floor[i >> 3] |= 1 << (i & 7)
	process_priority = 100 # (after whoever moves the eye: what it hides is where the eye is now, not where it was)
	_wait += world.find_children("*", "ReflectionProbe", true, false).size() * 16
	_now.resize(_pb)
	_now.fill(255)
	I = self
	return true

func _part(f: FileAccess, size := 4) -> PackedByteArray:
	return f.get_buffer(f.get_32() * size)

func _place(p: Vector3) -> int:
	var x := floori((p.x - _lo.x) / _c)
	var y := floori((p.y - _lo.y) / _cy)
	var z := floori((p.z - _lo.z) / _c)
	return -1 if x < 0 or y < 0 or z < 0 or x >= _nx or y >= _ny or z >= _nz else (y * _nz + z) * _nx + x

## The row of the place p is in, or of the nearest one beside it.
func _at(p: Vector3) -> int:
	var i := _place(p)
	if i >= 0 and _who[i] >= 0:
		return _who[i]
	var best := -1
	var far := 1e9
	for y in [0, -1, 1]:
		for x in [0, -1, 1]:
			for z in [0, -1, 1]:
				var q := p + Vector3(x * _c, y * _cy, z * _c)
				i = _place(q)
				if i >= 0 and _who[i] >= 0:
					var m := (Vector3(floorf((q.x - _lo.x) / _c) + 0.5, floorf((q.y - _lo.y) / _cy) + 0.5, floorf((q.z - _lo.z) / _c) + 0.5) * Vector3(_c, _cy, _c) + _lo).distance_squared_to(p)
					if m < far:
						far = m
						best = _who[i]
	return best

## The rooms' mirrors have been drawn: from now on, only what is seen.
func begin() -> void:
	_wait = 0

## The pieces seen from anywhere within r metres of p, a bit each (none: it is not known, take them all).
func around(p: Vector3, r: float) -> PackedByteArray:
	if off or _at(p) < 0:
		return PackedByteArray()
	var o := PackedInt64Array()
	o.resize((_pb + 7) / 8)
	var done := {}
	var a := (p - Vector3(r, 2.5, r) - _lo) / Vector3(_c, _cy, _c)
	var b := (p + Vector3(r, 2.5, r) - _lo) / Vector3(_c, _cy, _c)
	for y in range(maxi(0, floori(a.y)), mini(_ny - 1, floori(b.y)) + 1):
		for z in range(maxi(0, floori(a.z)), mini(_nz - 1, floori(b.z)) + 1):
			for x in range(maxi(0, floori(a.x)), mini(_nx - 1, floori(b.x)) + 1):
				var row := _who[(y * _nz + z) * _nx + x]
				if row < 0 or done.has(row):
					continue
				done[row] = true
				var from := row * _pb
				var whole := _pb >> 3
				for k in whole:
					o[k] |= _sees.decode_s64(from + k * 8)
				for k in range(whole * 8, _pb):
					o[whole] |= _sees[from + k] << ((k & 7) * 8)
	return o.to_byte_array()

## May anything of a thing at p, r metres round, be seen from where the eye is now?
func sees(p: Vector3, r := 0.6) -> bool:
	if _row < 0 or _air.is_empty(): # (a map in the open keeps no list of places: it would be larger than the map)
		return true
	var a := (p - Vector3(r, r, r) - _lo) / Vector3(_c, _cy, _c)
	var b := (p + Vector3(r, r, r) - _lo) / Vector3(_c, _cy, _c)
	if a.x < 0.0 or a.y < 0.0 or a.z < 0.0 or b.x >= _nx or b.y >= _ny or b.z >= _nz:
		return true
	var from := _row * _cb
	for y in range(int(a.y), int(b.y) + 1):
		for z in range(int(a.z), int(b.z) + 1):
			for x in range(int(a.x), int(b.x) + 1):
				var i := (y * _nz + z) * _nx + x
				if _air[from + (i >> 3)] >> (i & 7) & 1:
					return true
	return false

func shown(piece: int) -> bool:
	return _now[piece >> 3] >> (piece & 7) & 1

func stands_for(piece: int, r: Array[RID]) -> void:
	if r.size() == 1 and r[0] == _rid[piece]:
		_parts.erase(piece)
	else:
		_parts[piece] = r

func _process(_dt: float) -> void:
	if _wait > 0:
		_wait -= 1
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Where nobody can stand (in a wall, over a roof) the eye may look through what the nearest place cannot: there, all that
	# is seen from any place about it.
	var at := cam.global_position
	var spot := _place(at)
	var row := -1 if off or spot < 0 else _who[spot]
	if row < 0 and not off: # (over somebody's head: as from where he stands)
		var under := _place(at - Vector3(0, _cy, 0))
		if under >= 0:
			row = _who[under]
	if row == _row and (row >= 0 or spot == _spot):
		return
	_row = row
	_spot = spot
	var some := PackedByteArray()
	if row >= 0:
		some = _sees.slice(row * _pb, (row + 1) * _pb)
	elif not off:
		some = around(at, _c * 1.5)
	for i in _pb:
		var want := 255 if some.is_empty() else some[i] | _floor[i]
		var is_now := _now[i]
		if want == is_now:
			continue
		var d := want ^ is_now
		_now[i] = want
		for k in 8:
			if d >> k & 1 and i * 8 + k < _p and _rid[i * 8 + k].is_valid():
				if _parts.has(i * 8 + k):
					for r: RID in _parts[i * 8 + k]:
						RenderingServer.instance_set_visible(r, want >> k & 1)
				else:
					RenderingServer.instance_set_visible(_rid[i * 8 + k], want >> k & 1)
