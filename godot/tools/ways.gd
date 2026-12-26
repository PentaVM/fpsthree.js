extends SceneTree
## The ways of a migrated map in fewer pieces: the same ground, its triangles that lie in one plane made one piece as
## long as it has no hollow corner. Each search goes over all of them, and a wood had seventeen thousand.
##   godot --headless --path godot -s tools/ways.gd -- forest hospital
## It leaves maps/<id>/ways.res, that the map takes in place of its own (scripts/site.gd).

const OFF := [0.004, 0.012, 0.03, 0.05, 0.08, 0.12] # metres that a corner may be off the plane, the flattest first
const BENT := 0.0015 # (of a straight line: the sine of the angle)

var v: PackedVector3Array
var p := {} # each piece -> its corners, all the same way round
var at := {} # each side (its two corners) -> the pieces it is of
var next := 0

func _init() -> void:
	for id in OS.get_cmdline_user_args():
		var w: Node = (load("res://maps/%s/map.scn" % id) as PackedScene).instantiate()
		var nm := (w.get_node("Ways") as NavigationRegion3D).navigation_mesh
		var had := nm.get_polygon_count()
		_few(nm)
		var o := NavigationMesh.new()
		o.cell_size = nm.cell_size
		o.cell_height = nm.cell_height
		var to := {}
		var out := PackedVector3Array()
		var ps := []
		for q: PackedInt32Array in p.values():
			var r := PackedInt32Array()
			for i in q:
				if not to.has(i):
					to[i] = out.size()
					out.append(v[i])
				r.append(to[i])
			ps.append(r)
		o.vertices = out
		for r: PackedInt32Array in ps:
			o.add_polygon(r)
		print("ways of %s: %d pieces of %d, %d corners of %d, the ground %.1f m2 of %.1f: %s" % [id, ps.size(), had, out.size(), nm.vertices.size(), _ground(o), _ground(nm), error_string(ResourceSaver.save(o, "res://maps/%s/ways.res" % id, ResourceSaver.FLAG_COMPRESS))])
		w.free()
	quit()

static func _ground(m: NavigationMesh) -> float:
	var s := 0.0
	for i in m.get_polygon_count():
		s += absf(_area(m.vertices, m.get_polygon(i)))
	return s

static func _area(c: PackedVector3Array, q: PackedInt32Array) -> float:
	var s := 0.0
	for i in q.size():
		var a := c[q[i]]
		var b := c[q[(i + 1) % q.size()]]
		s += a.x * b.z - b.x * a.z
	return s * 0.5

func _few(nm: NavigationMesh) -> void:
	v = nm.vertices
	p.clear()
	at.clear()
	next = 0
	for i in nm.get_polygon_count():
		var q := nm.get_polygon(i)
		if _area(v, q) < 0.0:
			q.reverse()
		_add(q)
	for off: float in OFF:
		for turn in 6:
			var n := 0
			for k: Vector2i in at.keys():
				if at.has(k) and at[k].size() == 2 and _one(at[k][0], at[k][1], off):
					n += 1
			n += _straight()
			if n == 0:
				break

func _add(q: PackedInt32Array) -> void:
	p[next] = q
	for i in q.size():
		at.get_or_add(_side(q[i], q[(i + 1) % q.size()]), []).append(next)
	next += 1

func _drop(i: int) -> void:
	var q: PackedInt32Array = p[i]
	for k in q.size():
		var s := _side(q[k], q[(k + 1) % q.size()])
		at[s].erase(i)
		if at[s].is_empty():
			at.erase(s)
	p.erase(i)

static func _side(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))

## Two of them made one, if what comes of it is as flat as that and has no hollow corner.
func _one(ia: int, ib: int, off: float) -> bool:
	var a: PackedInt32Array = p[ia]
	var b: PackedInt32Array = p[ib]
	# the sides they share have to follow one another
	var shared := []
	for i in a.size():
		var s := _side(a[i], a[(i + 1) % a.size()])
		shared.append(at[s].has(ib))
	var many := shared.count(true)
	var first := -1
	for i in a.size():
		if shared[i] and not shared[(i + a.size() - 1) % a.size()]:
			if first >= 0:
				return false
			first = i
	if first < 0:
		return false
	var o := PackedInt32Array()
	for i in a.size() - many + 1: # from where it ends round to where it begins
		o.append(a[(first + many + i) % a.size()])
	var j := b.find(a[first])
	for i in b.size() - many - 1:
		o.append(b[(j + 1 + i) % b.size()])
	if o.size() < 3 or o.size() > 32:
		return false
	for i in o.size():
		var x := v[o[i]]
		var y := v[o[(i + 1) % o.size()]]
		var z := v[o[(i + 2) % o.size()]]
		var d := Vector2(y.x - x.x, y.z - x.z)
		var e := Vector2(z.x - y.x, z.z - y.z)
		if d.cross(e) < -BENT * 0.2 * d.length() * e.length() or d.dot(e) < -0.999 * d.length() * e.length():
			return false
	# the plane through all its corners
	var n := Vector3.ZERO
	var m := Vector3.ZERO
	for i in o.size():
		var x := v[o[i]]
		var y := v[o[(i + 1) % o.size()]]
		n += Vector3((x.y - y.y) * (x.z + y.z), (x.z - y.z) * (x.x + y.x), (x.x - y.x) * (x.y + y.y))
		m += x / o.size()
	if absf(n.y) < 1e-6:
		return false
	for i in o:
		var d := v[i] - m
		if absf(d.dot(n) / n.y) > off:
			return false
	if absf(_area(v, o) - _area(v, a) - _area(v, b)) > 1e-3:
		return false
	_drop(ia)
	_drop(ib)
	_add(o)
	return true

## Corners in the middle of a straight side, of all that have them.
func _straight() -> int:
	var of := {}
	for i: int in p:
		for k: int in p[i]:
			of.get_or_add(k, []).append(i)
	var n := 0
	for k: int in of:
		var who: Array = of[k]
		if who.size() > 2:
			continue
		var ends := []
		var ok := true
		for i: int in who:
			var q: PackedInt32Array = p[i]
			var j := q.find(k)
			var a := q[(j + q.size() - 1) % q.size()]
			var b := q[(j + 1) % q.size()]
			if q.size() < 4 or not ends.is_empty() and ends[0] != _side(a, b):
				ok = false
				break
			ends.append(_side(a, b))
			var x := v[k] - v[a]
			var y := v[b] - v[k]
			var d := Vector2(x.x, x.z)
			var e := Vector2(y.x, y.z)
			if absf(d.cross(e)) > BENT * d.length() * e.length() or d.dot(e) <= 0.0 or absf(lerpf(v[a].y, v[b].y, d.length() / (d.length() + e.length())) - v[k].y) > 0.02:
				ok = false
				break
		if not ok:
			continue
		if who.size() == 1 and not (at[_side(k, ends[0].x)].size() == 1 and at[_side(k, ends[0].y)].size() == 1):
			continue
		if at.has(ends[0]):
			continue
		for i: int in who:
			var q: PackedInt32Array = p[i]
			_drop(i)
			q.remove_at(q.find(k))
			p[i] = q
			for l in q.size():
				at.get_or_add(_side(q[l], q[(l + 1) % q.size()]), []).append(i)
		n += 1
	return n
