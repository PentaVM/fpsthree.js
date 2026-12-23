class_name Gait
extends RefCounted
## The legs from motion capture (the web game's locomotion.js): data/locomotion.json
## holds cycles in leg lengths; blended by speed and way, warped to the way, crouched.
## Any skeleton plays them through its own leg IK (Legs in legs.gd).

class Clip:
	var speed := 0.0
	var dur := 1.0
	var n := 32
	var hip: PackedVector3Array
	var hq: PackedVector4Array
	var cq: PackedVector4Array
	var dq: PackedVector4Array
	var a := {} # "L"/"R": the ankle
	var f := {}
	var b := {}
	var p := {}
	var h := {} # each ankle's middle place over the cycle

class Foot:
	var a := Vector3.ZERO
	var f4 := Vector4.ZERO
	var f := Quaternion.IDENTITY
	var b := 0.0
	var p := Vector3.ZERO

class Pose:
	var hip := Vector3.ZERO
	var hq4 := Vector4.ZERO
	var cq4 := Vector4.ZERO
	var dq4 := Vector4.ZERO
	var hq := Quaternion.IDENTITY
	var cq := Quaternion.IDENTITY
	var dq := Quaternion.IDENTITY
	var L := Foot.new()
	var R := Foot.new()
	var w := 0.0
	var yaw := 0.0
	var speed := 0.0
	var phase := 0.0
	var move := 0.0

static var DATA := {}

static func _load() -> void:
	if not DATA.is_empty():
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/locomotion.json"))
	var n := int(j["n"])
	for k in j["clips"]:
		var c: Dictionary = j["clips"][k]
		var o := Clip.new()
		o.speed = c["speed"]
		o.dur = c["dur"]
		o.n = n
		o.hip = _v3(c["hip"])
		o.hq = _v4(c["hq"])
		o.cq = _v4(c["cq"])
		o.dq = _v4(c["dq"])
		for s in ["L", "R"]:
			o.a[s] = _v3(c["a" + s])
			o.f[s] = _v4(c["f" + s])
			o.b[s] = PackedFloat32Array(c["b" + s])
			o.p[s] = _v3(c["p" + s])
			var m := Vector3.ZERO
			for v in o.a[s]:
				m += v
			o.h[s] = m / n
		DATA[k] = o

static func _v3(a: Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	for i in a.size() / 3:
		o.append(Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2]))
	return o

static func _v4(a: Array) -> PackedVector4Array:
	var o := PackedVector4Array()
	for i in a.size() / 4:
		var v := Vector4(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3])
		if i > 0 and o[i - 1].dot(v) < 0.0:
			v = -v # (kept on one hemisphere through the cycle)
		o.append(v)
	return o

static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

var sets := {}
var phase := 0.0
var idle_t := 0.0
var back := 0.0
var back_on := false
var vx := 0.0
var vz := 0.0
var warp := 0.0
var out := Pose.new()

func _init(leg_len: float) -> void:
	_load()
	var mps := func(c: Clip) -> float: return c.speed * leg_len
	var A := func(c: Clip, v: float) -> Dictionary:
		var r: float = v / mps.call(c)
		var cad := pow(r, 0.18 if r < 1.0 else 0.45)
		return {"c": c, "v": v, "rate": cad / c.dur, "k": r / cad}
	var C := DATA
	sets = {
		"fwd": [A.call(C["walk"], mps.call(C["walk"])), A.call(C["walk"], 2.1), A.call(C["jog"], 3.0), A.call(C["jog"], mps.call(C["jog"]))],
		"back": [A.call(C["back"], mps.call(C["back"])), A.call(C["back"], 1.7), A.call(C["jogback"], 2.9), A.call(C["jogback"], mps.call(C["jogback"]))],
		"cfwd": [A.call(C["cwalk"], mps.call(C["cwalk"]))],
		"cback": [A.call(C["cback"], mps.call(C["cback"]))],
	}

func _weigh(st: Array, speed: float) -> Dictionary:
	var ws := PackedFloat32Array()
	var ks := PackedFloat32Array()
	for a in st:
		ws.append(0.0)
		ks.append(a["k"])
	var rate := 0.0
	var n := st.size()
	if speed <= st[0]["v"] or speed >= st[n - 1]["v"]:
		var i := 0 if speed <= st[0]["v"] else n - 1
		var r: float = speed / st[i]["v"]
		var cad := pow(maxf(r, 0.05), 0.55 if r < 1.0 else 0.45)
		ws[i] = 1.0
		rate = st[i]["rate"] * cad
		ks[i] = st[i]["k"] * (r / cad)
	else:
		for i in n - 1:
			var a: float = st[i]["v"]
			var b: float = st[i + 1]["v"]
			if speed >= a and speed <= b:
				var u := (speed - a) / (b - a)
				ws[i] = 1.0 - u
				ws[i + 1] = u
				rate = (1.0 - u) * st[i]["rate"] + u * st[i + 1]["rate"]
				break
	return {"ws": ws, "rate": rate, "ks": ks}

static func _addq(acc: Vector4, arr: PackedVector4Array, i0: int, i1: int, u: float, w: float) -> Vector4:
	var a := arr[i0]
	var b := arr[i1]
	if a.dot(b) < 0.0:
		b = -b
	var v := a + (b - a) * u
	return acc + v * (-w if acc.dot(v) < 0.0 else w)

func _foot(o: Foot, c: Clip, s: String, i0: int, i1: int, u: float, w: float, k: float) -> void:
	var a: PackedVector3Array = c.a[s]
	var h: Vector3 = c.h[s]
	var at := a[i0].lerp(a[i1], u)
	o.a += Vector3(h.x + (at.x - h.x) * minf(k, 1.15), at.y, h.z + (at.z - h.z) * k) * w
	o.f4 = _addq(o.f4, c.f[s], i0, i1, u, w)
	var b: PackedFloat32Array = c.b[s]
	o.b += (b[i0] + (b[i1] - b[i0]) * u) * w
	var p: PackedVector3Array = c.p[s]
	o.p += p[i0].lerp(p[i1], u) * w

func _add(c: Clip, ph: float, w: float, k := 1.0) -> void:
	if w <= 1e-4:
		return
	var x := fposmod(ph, 1.0) * c.n
	var i0 := int(x) % c.n
	var i1 := (i0 + 1) % c.n
	var u := x - floorf(x)
	out.hip += c.hip[i0].lerp(c.hip[i1], u) * w
	# a stride cut short stands taller: less of the knees' bend it was made with
	out.hip.y += clampf(1.0 - k, 0.0, 0.6) * 0.1 * w
	out.hq4 = _addq(out.hq4, c.hq, i0, i1, u, w)
	out.cq4 = _addq(out.cq4, c.cq, i0, i1, u, w)
	out.dq4 = _addq(out.dq4, c.dq, i0, i1, u, w)
	_foot(out.L, c, "L", i0, i1, u, w, k)
	_foot(out.R, c, "R", i0, i1, u, w, k)
	out.w += w

static func _nq(v: Vector4) -> Quaternion:
	return Quaternion(v.x, v.y, v.z, v.w).normalized() if v.length_squared() > 1e-9 else Quaternion.IDENTITY

## vx, vz: the body's velocity in the model's frame (m/s: +z ahead, +x the left).
func update(dt: float, p_vx: float, p_vz: float, crouch := 0.0) -> Pose:
	var kv := 1.0 - exp(-dt / 0.09)
	vx += (p_vx - vx) * kv
	vz += (p_vz - vz) * kv
	var speed := sqrt(vx * vx + vz * vz)
	var ang := atan2(vx, vz) # 0 ahead, +pi/2 the left
	if speed > 0.3:
		if not back_on and absf(ang) > 1.92:
			back_on = true
		elif back_on and absf(ang) < 1.4:
			back_on = false
	back += ((1.0 if back_on else 0.0) - back) * (1.0 - exp(-dt / 0.11))
	var off := clampf(wrapf(ang - PI, -PI, PI), -1.95, 1.95) if back > 0.5 else clampf(ang, -1.95, 1.95)
	var hip_part := 0.62
	var m := _smooth(0.05, 0.7, speed)
	warp += (off * hip_part * m - warp) * (1.0 - exp(-dt / 0.13))
	var stride_turn := (off - off * hip_part) * m
	var side_k := 1.0 - 0.22 * absf(sin(off - warp))
	var plan := []
	var rate := 0.0
	var wsum := 0.0
	for e in [["fwd", (1.0 - back) * (1.0 - crouch)], ["back", back * (1.0 - crouch)], ["cfwd", (1.0 - back) * crouch], ["cback", back * crouch]]:
		var w: float = e[1]
		if w <= 1e-4:
			continue
		var r := _weigh(sets[e[0]], maxf(speed, 0.05) / side_k)
		plan.append([sets[e[0]], w, r])
		rate += r["rate"] * w
		wsum += w
	rate /= wsum if wsum > 0.0 else 1.0
	phase = fposmod(phase + rate * dt, 1.0)
	idle_t += dt
	out.hip = Vector3.ZERO
	out.hq4 = Vector4.ZERO
	out.cq4 = Vector4.ZERO
	out.dq4 = Vector4.ZERO
	out.w = 0.0
	for o in [out.L, out.R]:
		o.a = Vector3.ZERO
		o.f4 = Vector4.ZERO
		o.b = 0.0
		o.p = Vector3.ZERO
	if m > 1e-4:
		for e in plan:
			var st: Array = e[0]
			var r: Dictionary = e[2]
			for i in st.size():
				_add(st[i]["c"], phase, e[1] * r["ws"][i] * m, r["ks"][i] * side_k)
	if m < 0.999:
		_add(DATA["idle"], idle_t / DATA["idle"].dur, (1.0 - m) * (1.0 - crouch))
		_add(DATA["cidle"], idle_t / DATA["cidle"].dur, (1.0 - m) * crouch)
	var iw := 1.0 / (out.w if out.w > 0.0 else 1.0)
	out.hip *= iw
	out.hq = _nq(out.hq4)
	out.cq = _nq(out.cq4)
	out.dq = _nq(out.dq4)
	for o in [out.L, out.R]:
		o.a *= iw
		o.f = _nq(o.f4)
		o.b *= iw
		o.p = o.p.normalized() if o.p.length_squared() > 1e-9 else Vector3(0, 0, 1)
	if absf(stride_turn) > 1e-3:
		var c := cos(stride_turn)
		var s := sin(stride_turn)
		var yq2 := Quaternion(Vector3.UP, stride_turn * 0.45)
		for o in [out.L, out.R]:
			var hx := 0.11 if o == out.L else -0.11
			var x: float = o.a.x - hx
			var z: float = o.a.z
			o.a.x = hx + x * c + z * s
			o.a.z = -x * s + z * c
			o.f = yq2 * o.f
			o.p = yq2 * o.p
	if absf(warp) > 1e-4:
		turn(out, warp)
	out.yaw = warp
	out.speed = speed
	out.phase = phase
	out.move = m
	return out

## A pose turned about the feet's ground point (radians about +y).
static func turn(P: Pose, a: float) -> void:
	if absf(a) < 1e-5:
		return
	var yq := Quaternion(Vector3.UP, a)
	P.hip = yq * P.hip
	P.hq = yq * P.hq
	for o in [P.L, P.R]:
		o.a = yq * o.a
		o.f = yq * o.f
		o.p = yq * o.p

static func _q(axis: Vector3, a: float) -> Quaternion:
	return Quaternion(axis, a)

## A slide: down on the hip, leaning back, the left leg out ahead, the right folded under.
static func sliding() -> Pose:
	var o := Pose.new()
	o.hip = Vector3(0.02, 0.3, -0.05)
	o.hq = _q(Vector3.RIGHT, -0.55) * _q(Vector3.UP, 0.25)
	o.L.a = Vector3(0.16, 0.05, 0.92)
	o.L.f = _q(Vector3.RIGHT, -0.35)
	o.L.p = Vector3(0.2, 1, 0.2).normalized()
	o.R.a = Vector3(-0.02, 0.03, -0.12)
	o.R.f = _q(Vector3.RIGHT, 0.9) * _q(Vector3.UP, 0.4)
	o.R.b = -0.6
	o.R.p = Vector3(-0.5, -0.2, 1).normalized()
	return o

## The knees up, over a wall.
static func tucked() -> Pose:
	var o := Pose.new()
	o.hip = Vector3(0.0, 0.92, -0.05)
	o.hq = _q(Vector3.RIGHT, 0.25)
	o.L.a = Vector3(0.1, 0.62, 0.16)
	o.L.f = _q(Vector3.RIGHT, 0.35)
	o.L.p = Vector3(0.15, 0.3, 1).normalized()
	o.R.a = Vector3(-0.12, 0.42, -0.3)
	o.R.f = _q(Vector3.RIGHT, 0.8)
	o.R.p = Vector3(-0.2, 0.1, 1).normalized()
	return o
