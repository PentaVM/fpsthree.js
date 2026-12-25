class_name Gait
extends RefCounted
## The legs from motion capture (the web game's locomotion.js): data/locomotion.json
## holds cycles in leg lengths; blended by speed and way, warped to the way, crouched.
## Any skeleton plays them through its own leg IK (Legs in legs.gd).

class Track: # one foot's, over a cycle
	var a: PackedVector3Array # the ankle
	var f: PackedVector4Array
	var b: PackedFloat32Array
	var p: PackedVector3Array
	var h := Vector3.ZERO # the ankle's middle place

class Clip:
	var speed := 0.0
	var dur := 1.0
	var n := 32
	var hip: PackedVector3Array
	var hq: PackedVector4Array
	var cq: PackedVector4Array
	var dq: PackedVector4Array
	var L := Track.new()
	var R := Track.new()

class Pace: # a clip played at a speed of its own
	var c: Clip
	var v := 0.0
	var rate := 0.0
	var k := 1.0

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
		for s: String in ["L", "R"]:
			var t := o.L if s == "L" else o.R
			t.a = _v3(c["a" + s])
			t.f = _v4(c["f" + s])
			t.b = PackedFloat32Array(c["b" + s])
			t.p = _v3(c["p" + s])
			var m := Vector3.ZERO
			for v in t.a:
				m += v
			t.h = m / n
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

var _fwd: Array[Pace] = []
var _back: Array[Pace] = []
var _cfwd: Array[Pace] = []
var _cback: Array[Pace] = []
var _idle: Clip
var _cidle: Clip
# what of them plays now, and how much: two at most of each of the four
var _n := 0
var _c: Array[Clip] = []
var _w := PackedFloat64Array()
var _k := PackedFloat64Array()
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
	_fwd = [_pace("walk", 0.0, leg_len), _pace("walk", 2.1, leg_len), _pace("jog", 3.0, leg_len), _pace("jog", 0.0, leg_len)]
	_back = [_pace("back", 0.0, leg_len), _pace("back", 1.7, leg_len), _pace("jogback", 2.9, leg_len), _pace("jogback", 0.0, leg_len)]
	_cfwd = [_pace("cwalk", 0.0, leg_len)]
	_cback = [_pace("cback", 0.0, leg_len)]
	_idle = DATA["idle"]
	_cidle = DATA["cidle"]
	_c.resize(8)
	_w.resize(8)
	_k.resize(8)

## v: m/s, or 0 for the speed it was made at.
static func _pace(name: String, v: float, leg_len: float) -> Pace:
	var o := Pace.new()
	o.c = DATA[name]
	var own := o.c.speed * leg_len
	o.v = v if v > 0.0 else own
	var r := o.v / own
	var cad := pow(r, 0.18 if r < 1.0 else 0.45)
	o.rate = cad / o.c.dur
	o.k = r / cad
	return o

func _take(c: Clip, w: float, k: float) -> void:
	_c[_n] = c
	_w[_n] = w
	_k[_n] = k
	_n += 1

## The clips of a set that make up a speed, w among them; returns the cycles a second.
func _weigh(st: Array[Pace], speed: float, w: float) -> float:
	var n := st.size()
	var low := st[0]
	if speed <= low.v or speed >= st[n - 1].v:
		var e := low if speed <= low.v else st[n - 1]
		var r := speed / e.v
		var cad := pow(maxf(r, 0.05), 0.55 if r < 1.0 else 0.45)
		_take(e.c, w, e.k * (r / cad))
		return e.rate * cad
	for i in n - 1:
		var a := st[i]
		var b := st[i + 1]
		if speed >= a.v and speed <= b.v:
			var u := (speed - a.v) / (b.v - a.v)
			_take(a.c, w * (1.0 - u), a.k)
			_take(b.c, w * u, b.k)
			return (1.0 - u) * a.rate + u * b.rate
	return 0.0

static func _addq(acc: Vector4, arr: PackedVector4Array, i0: int, i1: int, u: float, w: float) -> Vector4:
	var a := arr[i0]
	var b := arr[i1]
	if a.dot(b) < 0.0:
		b = -b
	var v := a + (b - a) * u
	return acc + v * (-w if acc.dot(v) < 0.0 else w)

static func _foot(o: Foot, t: Track, i0: int, i1: int, u: float, w: float, k: float) -> void:
	var h := t.h
	var at := t.a[i0].lerp(t.a[i1], u)
	o.a += Vector3(h.x + (at.x - h.x) * minf(k, 1.15), at.y, h.z + (at.z - h.z) * k) * w
	o.f4 = _addq(o.f4, t.f, i0, i1, u, w)
	var b := t.b[i0]
	o.b += (b + (t.b[i1] - b) * u) * w
	o.p += t.p[i0].lerp(t.p[i1], u) * w

static func _clear(o: Foot) -> void:
	o.a = Vector3.ZERO
	o.f4 = Vector4.ZERO
	o.b = 0.0
	o.p = Vector3.ZERO

static func _done(o: Foot, iw: float) -> void:
	o.a *= iw
	o.f = _nq(o.f4)
	o.b *= iw
	o.p = o.p.normalized() if o.p.length_squared() > 1e-9 else Vector3(0, 0, 1)

static func _swing(o: Foot, hx: float, c: float, s: float, q: Quaternion) -> void:
	var x := o.a.x - hx
	var z := o.a.z
	o.a = Vector3(hx + x * c + z * s, o.a.y, -x * s + z * c)
	o.f = q * o.f
	o.p = q * o.p

static func _round(o: Foot, q: Quaternion) -> void:
	o.a = q * o.a
	o.f = q * o.f
	o.p = q * o.p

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
	_foot(out.L, c.L, i0, i1, u, w, k)
	_foot(out.R, c.R, i0, i1, u, w, k)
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
	var rate := 0.0
	var wsum := 0.0
	var to := maxf(speed, 0.05) / side_k
	_n = 0
	var w := (1.0 - back) * (1.0 - crouch)
	if w > 1e-4:
		rate += _weigh(_fwd, to, w) * w
		wsum += w
	w = back * (1.0 - crouch)
	if w > 1e-4:
		rate += _weigh(_back, to, w) * w
		wsum += w
	w = (1.0 - back) * crouch
	if w > 1e-4:
		rate += _weigh(_cfwd, to, w) * w
		wsum += w
	w = back * crouch
	if w > 1e-4:
		rate += _weigh(_cback, to, w) * w
		wsum += w
	rate /= wsum if wsum > 0.0 else 1.0
	phase = fposmod(phase + rate * dt, 1.0)
	idle_t += dt
	out.hip = Vector3.ZERO
	out.hq4 = Vector4.ZERO
	out.cq4 = Vector4.ZERO
	out.dq4 = Vector4.ZERO
	out.w = 0.0
	_clear(out.L)
	_clear(out.R)
	if m > 1e-4:
		for i in _n:
			_add(_c[i], phase, _w[i] * m, _k[i] * side_k)
	if m < 0.999:
		_add(_idle, idle_t / _idle.dur, (1.0 - m) * (1.0 - crouch))
		_add(_cidle, idle_t / _cidle.dur, (1.0 - m) * crouch)
	var iw := 1.0 / (out.w if out.w > 0.0 else 1.0)
	out.hip *= iw
	out.hq = _nq(out.hq4)
	out.cq = _nq(out.cq4)
	out.dq = _nq(out.dq4)
	_done(out.L, iw)
	_done(out.R, iw)
	if absf(stride_turn) > 1e-3:
		var c := cos(stride_turn)
		var s := sin(stride_turn)
		var yq2 := Quaternion(Vector3.UP, stride_turn * 0.45)
		_swing(out.L, 0.11, c, s, yq2)
		_swing(out.R, -0.11, c, s, yq2)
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
	_round(P.L, yq)
	_round(P.R, yq)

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
