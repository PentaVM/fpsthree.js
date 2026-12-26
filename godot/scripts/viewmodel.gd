class_name ViewModel
extends Node3D
## What the player sees of themselves in the first person (viewmodel.js): the soldier's
## sleeves and gloves on the whole gun. It hangs from the camera and is drawn through a lens
## of its own. The motion is springs, not clips: the gun trails a turn, bobs with the stride,
## kicks into the shoulder and climbs; the bolt cycles, the trigger is pulled, the dust cover
## flips. A reload is done by the left hand, step by step, and each step is told (`event`).

signal event(name: String)

const FOV_HIP := 62.0
const SCOPE_MAG := 3.6
const EYE_RELIEF := 0.085
const SWAP := 0.5 # s to change one sight for the other, the gun held low
const VM_LAYERS := 16
const PUMP := {"start": 0.14, "back": 0.29, "hold": 0.33, "home": 0.47, "T": 0.52}
const THROW_T := 1.1
const RELEASE := 0.616
const RT := {"x": -0.06, "y": 0.035, "z": -0.05, "roll": -0.4, "pitch": 0.12, "yaw": 0.45}
const RT_P := {"x": -0.025, "y": 0.04, "z": 0.06, "roll": -0.25, "pitch": 0.3, "yaw": 0.25}
const RT_S := {"x": -0.04, "y": 0.05, "z": -0.02, "roll": -0.75, "pitch": 0.12, "yaw": 0.3}
const RELOAD := {"tac": {"T": 2.35, "release": 0.42, "pouch": 0.78, "seat": 1.42, "back": 1.62, "slap": -1.0}, "dry": {"T": 2.75, "release": 0.42, "pouch": 0.78, "seat": 1.42, "back": 1.95, "slap": 1.72}}
const RELOAD_P := {"tac": {"T": 1.55, "release": 0.22, "pouch": 0.5, "seat": 1.02, "back": 1.2, "slap": -1.0}, "dry": {"T": 1.95, "release": 0.22, "pouch": 0.5, "seat": 1.02, "back": 1.62, "slap": 1.32}}
const SHELL := {"first": 0.38, "each": 0.52, "rack": 0.55, "out": 0.3}
const INSPECT := [[0.0, 0, 0, 0, 0, 0, 0], [0.55, -0.03, 0.03, 0.03, 0.1, -0.22, -0.7], [1.35, -0.028, 0.034, 0.035, 0.13, -0.28, -0.8],
	[2.0, -0.02, 0.03, 0.03, 0.16, 0.22, 0.55], [2.6, -0.015, 0.032, 0.032, 0.2, 0.26, 0.62], [3.05, -0.01, 0.055, 0.04, 0.42, 0.05, -0.08], [3.6, 0, 0, 0, 0, 0, 0]]
const POLE_R := Vector3(0.7, -1, 0.3)
const POLE_L := Vector3(-0.15, -1, -0.35)
const SHELL_HELD := Transform3D(Basis(Vector3(0.9807, 0.1159, -0.1574), Vector3(-0.0949, 0.9863, 0.1347), Vector3(0.1708, -0.1172, 0.9783)), Vector3(-0.0052, 0.0961, 0.0416))
const STRETCH := 0.965 # of an arm's length: how far it goes out before the shoulder follows
const CLEAR := 0.18 # m a sight put on the gun keeps from the eye at the hip
const PISTOL_ARM := 0.93
const POLE_THROW := Vector3(0.9, -0.35, 0.5)
const SPRINT := {"pos": Vector3(0.07, -0.12, -0.26), "yaw": 0.55, "pitch": -0.2, "roll": 0.3}
const SH_AIM := Vector3(0.02, -0.12, 0.03)
const P_HIP := {"pos": Vector3(0.075, -0.085, -0.41), "yaw": 0.0, "pitch": 0.0, "roll": -0.05, "sh": Vector3(0.0, -0.11, 0.06)}
const P_SH_AIM := Vector3(0.0, -0.12, -0.03)
const P_SPRINT := {"pos": Vector3(0.05, -0.17, -0.25), "yaw": 0.3, "pitch": -0.85, "roll": 0.25}

# yaw and pitch: how far from pointing at what the crosshair is on (the last one hangs low until it fires)
static var CARRIES := [_carry_at(Vector3(0.09, -0.08, -0.255), 0.0, 0.0, -0.055), _carry_at(Vector3(0.12, -0.155, -0.31), 0.0, 0.0, -0.085),
	_carry_at(Vector3(0.075, -0.11, -0.235), 0.0, 0.0, -0.12), _carry_at(Vector3(0.095, -0.135, -0.28), 0.3, -0.3, -0.14)]
static var THROW_KEYS := [
	[0.14, Rig.hand_frame(Vector3(-0.1, -1, -0.25), Vector3(-1, 0, 0.1), Vector3(0.17, -0.37, -0.2))],
	[0.3, Rig.hand_frame(Vector3(-0.3, 0.5, -1), Vector3(-1, 0.35, 0.1), Vector3(0.09, -0.11, -0.3))],
	[0.5, Rig.hand_frame(Vector3(0.1, 1, 0.3), Vector3(-0.35, 0.1, -1), Vector3(0.17, 0.01, -0.14))],
	[RELEASE, Rig.hand_frame(Vector3(-0.05, 0.3, -1), Vector3(0, -1, -0.25), Vector3(0.08, -0.02, -0.47))],
	[0.8, Rig.hand_frame(Vector3(-0.35, -0.6, -0.75), Vector3(-0.55, -0.15, 0.45), Vector3(-0.03, -0.27, -0.36))]]
static var BALL := Rig.pose([[1.0, 1.15, 0.8], [1.05, 1.2, 0.85], [1.1, 1.2, 0.85], [1.15, 1.2, 0.8]], [0.55, 0.5, 0.4], 0.55)

# ---- the butt and the knife: what is added to how the gun is held [t, x, y, z, pitch, yaw, roll]
const HIT_T := {"butt": 0.62, "stab": 0.74}
const HIT_AT := {"butt": 0.21, "stab": 0.28}
const BUTT := [[0.0, 0, 0, 0, 0, 0, 0], [0.12, 0.02, -0.02, 0.1, 0.3, 0.95, -0.2], [0.21, -0.27, 0.04, -0.17, 0.12, 2.1, 0.3], [0.31, -0.33, 0.03, -0.12, 0.1, 2.35, 0.35], [0.62, 0, 0, 0, 0, 0, 0]]
const ASIDE := [[0.0, 0, 0, 0, 0, 0, 0], [0.16, 0.07, -0.07, 0.05, 0.35, -0.25, -0.45], [0.42, 0.07, -0.08, 0.05, 0.35, -0.25, -0.45], [0.74, 0, 0, 0, 0, 0, 0]]
# the left hand with the blade out under its little finger: drawn off the chest, up, and down into him
static var BALL_L := Rig.pose([[1.25, 1.45, 0.9], [1.3, 1.5, 0.9], [1.3, 1.5, 0.9], [1.3, 1.45, 0.85]], [0.75, 0.7, 0.5], 0.75)
static func _stab_at(f: Vector3, b: Vector3, at: Vector3) -> Transform3D: # fingers' way, blade's way
	return Rig.hand_frame(f, b.cross(f), at)
static var STAB := [
	[0.09, _stab_at(Vector3(0.7, 0.35, -0.5), Vector3(-0.3, -0.85, -0.3), Vector3(-0.16, -0.32, -0.16))],
	[0.18, _stab_at(Vector3(0.25, 0.8, -0.55), Vector3(0.1, -0.45, -0.85), Vector3(-0.17, 0.03, -0.3))],
	[0.28, _stab_at(Vector3(0.3, -0.25, -0.9), Vector3(0.12, -0.82, -0.55), Vector3(-0.02, -0.09, -0.56))],
	[0.38, _stab_at(Vector3(0.35, -0.3, -0.88), Vector3(0.1, -0.86, -0.5), Vector3(-0.01, -0.13, -0.55))],
	[0.54, _stab_at(Vector3(0.6, 0.1, -0.7), Vector3(-0.1, -0.9, -0.35), Vector3(-0.17, -0.34, -0.2))]]

# ---- a plate into the vest: the gun aside in the right hand, the left down for it, up with it, and home
const PLATE_T := 1.45
const PLATE_AT := 1.02 # it is in
const HELD_ASIDE := [[0.0, 0, 0, 0, 0, 0, 0], [0.22, 0.05, -0.05, 0.07, 0.62, -0.5, -0.5], [1.1, 0.05, -0.06, 0.07, 0.6, -0.5, -0.52], [1.45, 0, 0, 0, 0, 0, 0]]
static func _plate_at(at: Vector3, tip: float, turn := 0.0) -> Transform3D: # where the plate is, seen from the eye: its face from him, its top up
	return Transform3D(Basis(Vector3.UP, PI + turn) * Basis(Vector3.RIGHT, tip), at)
static var PLATE := [
	[0.26, _plate_at(Vector3(-0.3, -0.62, -0.2), 0.5, 0.5)],
	[0.55, _plate_at(Vector3(-0.06, -0.15, -0.5), -0.1, 0.35)],
	[0.7, _plate_at(Vector3(-0.055, -0.15, -0.44), -0.12, 0.1)],
	[0.88, _plate_at(Vector3(-0.02, -0.25, -0.24), 0.1, 0.0)],
	[1.02, _plate_at(Vector3(-0.01, -0.46, -0.2), 0.12, 0.0)],
	[1.12, _plate_at(Vector3(-0.01, -0.47, -0.2), 0.12, 0.0)]]
# (the hand holds it by its edge: the fingers over its outer face, the thumb on the near one)
static var ON_PLATE := Rig.hand_frame(Vector3(-0.95, 0.3, -0.08), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, 0.0))
static var HOLD_PLATE := Rig.pose([[0.18, 0.22, 0.12], [0.16, 0.22, 0.12], [0.18, 0.24, 0.14], [0.22, 0.26, 0.16]], [0.75, 0.35, 0.2], 0.9)

static func _carry_at(pos: Vector3, yaw: float, pitch: float, roll: float) -> Dictionary:
	var sh := pos - Vector3(0.075, -0.11, -0.235) + Vector3(0.0, -0.1, 0.12)
	sh.y = minf(sh.y, -0.1)
	sh.z = maxf(sh.z, 0.1)
	return {"pos": pos, "yaw": yaw, "pitch": pitch, "roll": roll, "sh": sh}

var arms: Node3D
var wrapper: Node3D
var rig: Rig
var arm_l: Rig.Arm
var arm_r: Rig.Arm
var _mid: Vector3
var _hand_bones := {}
var _cuffs := {}
var _holds := 0.0 # the left hand closed on a magazine
var _loose := 0.0 # the left arm away from a pistol: its shoulder where it hangs
var short := {} # how far an arm's reach falls from what its hand holds, m
var _sleeves := {} # by the hand's scale
var _sleeve_mi: MeshInstance3D
var _sleeve_from: Mesh
var _kits := {}
var K := {} # the kit in the hands
var gun: Node3D
var parts := {}
var fov := FOV_HIP
var aim := 0.0
var stray := Vector2.ZERO # how far the barrel points from what the crosshair is on (up, left; rad)
var _near := 0.1 # one over how far off that is
var _up := 0.0 # raised to fire
var _swap := 1.0 # one sight for the other: 0 .. 1, over SWAP; the change is made half way
var carry := 0
var lowered := false
var sway := 1.0

var _nades := {}
var _sprint := 0.0
var _flash_t := 0.0
var _reload := -1.0
var _plan := {}
var _stage := 0
var _empty := false
var _inspect := -1.0
var _low := 0.0
var _dry := 0.0
var _bolt := 0.0
var _bolt_t := 1.0
var _dust := 0.0
var _trigger := 0.0
var _last_yaw := INF
var _last_pitch := 0.0
var _in_row := 0
var _since := 9.0
var _t := 0.0
var _draw := 0.0
var _crouch := 0.0
var _rack := 0.0
var _pump_t := -1.0
var _pump := 0.0
var _tip := 0.0
var _cancel := -1.0
var _cancel_tip := 0.0
var _out_from := Transform3D.IDENTITY
var _pending := ""
var _holster := 0.0
var _throw := -1.0
var _throw_kind := "frag"
var _mc := Transform3D.IDENTITY
var _cy := {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "sh": Vector3.ZERO}
var _kp := Vector3.ZERO
var _kpv := Vector3.ZERO
var _kr := Vector3.ZERO
var _krv := Vector3.ZERO
var _lag := Vector3.ZERO
var _ip := Vector3.ZERO
var _ipv := Vector3.ZERO
var _ir := Vector3.ZERO
var _irv := Vector3.ZERO
var _drop_t := -1.0
var _hit := -1.0 # a blow with the butt or the knife: how long since it began
var _hit_kind := "butt"
var _knife: Node3D
var _plating := -1.0
var _plate: Node3D
var over := 0.0 # climbing over something: 0..1..0
var ledge := Vector3.ZERO # and where its edge is (world)
var _over := 0.0
var _drop_v := Vector3.ZERO
var _drop_w := Vector3.ZERO

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _seg(u: float, a: float, b: float) -> float:
	return clampf((u - a) / (b - a), 0.0, 1.0)

static func _smooth(x: float, a: float, b: float) -> float:
	return _ease(clampf((x - a) / (b - a), 0.0, 1.0))

static func fov_for(mag: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(FOV_HIP / 2.0)) / mag))

func _ready() -> void:
	Weapons.boot()
	arms = Skins.model("res://assets/fp_arms.glb").instantiate()
	add_child(arms)
	var scene := arms.find_child("Sketchfab_Scene", true, false) as Node3D
	wrapper = scene.get_parent() as Node3D
	rig = Rig.new(scene, wrapper, Rig.CC)
	arm_l = _arm("L")
	arm_r = _arm("R")
	_mid = (rig.rest_p[rig.B["upL"]] + rig.rest_p[rig.B["upR"]]) * 0.5
	for mi in arms.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers = VM_LAYERS
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 4.0
		if m.skin:
			m.custom_aabb = AABB(Vector3(-400, -400, -400), Vector3(800, 800, 800))
		Looks.body(m, true)
	var c: Dictionary = CARRIES[0]
	for k in _cy:
		_cy[k] = c[k]

func _arm(side: String) -> Rig.Arm:
	var a := rig.make_arm(Rig.CC, side)
	var h := "h" + side + "_"
	var ch := []
	var fp := []
	for f in ["index-finger", "middle-finger", "ring-finger", "pinky-finger"]:
		ch.append(["phalanx-proximal", "phalanx-intermediate", "phalanx-distal"].map(func(n: String) -> int: return rig.bone(h + f + "-" + n)))
		fp.append(rig.bone(h + f + "-metacarpal"))
	var th := ["thumb-metacarpal", "thumb-phalanx-proximal", "thumb-phalanx-distal"].map(func(n: String) -> int: return rig.bone(h + n))
	var wrist := rig.bone(h + "wrist")
	a.fingers = ch
	a.thumb = th
	a.fparents = fp + [wrist]
	a.thumb_ax = (rig.rest_p[th[2]] - rig.rest_p[th[0]]).cross(a.n0).normalized()
	_hand_bones[side] = [wrist, rig.skel.get_bone_rest(wrist).basis.get_scale()]
	var cuff := arms.find_child("cuff-" + side, true, false) as Node3D
	if cuff:
		_cuffs[side] = [cuff, cuff.scale]
	return a

## The sleeves came three times as wide at the wrist as the wrist in them, which seemed to float
## there apart from its arm. They close on the glove, whatever its size in this gun's hands.
func _snug(k: float) -> void:
	var key := snappedf(k, 0.01)
	if not _sleeves.has(key):
		_sleeves[key] = _sleeve(key)
	if _sleeve_mi:
		_sleeve_mi.mesh = _sleeves[key]

func _sleeve(k: float) -> Mesh:
	for mi: MeshInstance3D in arms.find_children("*", "MeshInstance3D", true, false):
		if mi.skin and not String(mi.name).begins_with("hand"):
			_sleeve_mi = mi
			break
	if _sleeve_from == null:
		_sleeve_from = _sleeve_mi.mesh
	var skin := _sleeve_mi.skin
	var o := ArrayMesh.new()
	for s in _sleeve_from.get_surface_count():
		var a := _sleeve_from.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / v.size()
		for side in ["L", "R"]:
			var arm := arm_l if side == "L" else arm_r
			var to := Transform3D.IDENTITY # from the mesh to the body at rest: one for the whole forearm
			var mine := {}
			for i in skin.get_bind_count():
				var b := skin.get_bind_bone(i)
				if b < 0:
					b = rig.skel.find_bone(skin.get_bind_name(i))
				if rig.skel.get_bone_name(b).contains("CC_Base_%s_ForearmTwist" % side):
					mine[i] = true
					to = rig.K * rig.skel.get_bone_global_rest(b) * skin.get_bind_pose(i)
			var back := to.affine_inverse()
			var e: Vector3 = rig.rest_p[arm.E]
			var ax: Vector3 = rig.rest_p[arm.H] - e
			var long := ax.length()
			ax /= long
			# its middle, slice after slice
			var mid := PackedVector3Array()
			var cnt := PackedInt32Array()
			mid.resize(15)
			cnt.resize(15)
			var at := {}
			for i in v.size():
				var w := 0.0
				for q in per:
					if mine.has(bones[i * per + q]):
						w += weights[i * per + q]
				if w < 0.5:
					continue
				var p := to * v[i] - e
				var t := p.dot(ax) / long
				at[i] = [p - ax * (t * long), t]
				var c := clampi(int(t * 10.0) + 3, 0, 14)
				mid[c] += at[i][0]
				cnt[c] += 1
			for c in 15:
				mid[c] = mid[c] / cnt[c] if cnt[c] > 5 else Vector3.ZERO
			for i: int in at:
				var t: float = at[i][1]
				var x := clampf(t * 10.0 + 2.5, 0.0, 13.0)
				var c := mid[int(x)].lerp(mid[int(x) + 1], fposmod(x, 1.0)) if cnt[int(x) + 1] > 5 else mid[int(x)]
				var f := _smooth(t, 0.15, 0.97)
				var r := lerpf(lerpf(1.0, 0.82, _smooth(t, -0.3, 0.3)), 0.5 * k, f)
				var off: Vector3 = at[i][0]
				v[i] = back * (e + ax * (t * long) + c * (1.0 - f) + (off - c) * r)
		a[Mesh.ARRAY_VERTEX] = v
		_longer(a, skin)
		o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, _sleeve_from.surface_get_format(s) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		o.surface_set_material(s, _sleeve_from.surface_get_material(s))
	o.custom_aabb = _sleeve_from.custom_aabb if _sleeve_from is ArrayMesh else AABB()
	return o

## The sleeves were cut a hand's breadth above the elbow, and on a gun held far out the cut came into
## sight: they go on to the shoulder.
func _longer(a: Array, skin: Skin) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	var same := {} # (one name for the corners that stand in one place)
	var name_of := PackedInt32Array()
	for p in v:
		var k := p.snappedf(0.001)
		if not same.has(k):
			same[k] = same.size()
		name_of.append(same[k])
	var edges := {}
	for t in range(0, ix.size(), 3):
		for q: Array in [[0, 1], [1, 2], [2, 0]]:
			var x := name_of[ix[t + q[0]]]
			var y := name_of[ix[t + q[1]]]
			var k := Vector2i(mini(x, y), maxi(x, y))
			edges[k] = null if edges.has(k) else Vector2i(ix[t + q[0]], ix[t + q[1]])
	# from the mesh to the body at rest, for each upper arm
	var by := {}
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = rig.skel.find_bone(skin.get_bind_name(i))
		var n := rig.skel.get_bone_name(b)
		for side in ["L", "R"]:
			if n.contains("CC_Base_%s_Upperarm" % side):
				var arm := arm_l if side == "L" else arm_r
				var to: Transform3D = rig.K * rig.skel.get_bone_global_rest(b) * skin.get_bind_pose(i)
				var up: Vector3 = rig.rest_p[arm.S] - rig.rest_p[arm.E]
				by[i] = to.basis.inverse() * (up.normalized() * 0.3)
	var twin := {}
	var from := PackedInt32Array()
	for k: Vector2i in edges:
		if edges[k] == null:
			continue
		var e: Vector2i = edges[k]
		var new := []
		for i in [e.x, e.y]:
			if not twin.has(i):
				var off := Vector3.ZERO
				var w := 0.0
				for q in per:
					if by.has(bones[i * per + q]):
						off += by[bones[i * per + q]] * weights[i * per + q]
						w += weights[i * per + q]
				if w < 0.5:
					break
				twin[i] = v.size()
				v.append(v[i] + off / w)
				for q in per:
					bones.append(bones[i * per + q])
					weights.append(weights[i * per + q])
				from.append(i)
			new.append(twin[i])
		if new.size() == 2:
			ix.append_array([e.y, e.x, new[0], e.y, new[0], new[1]])
	for f: int in a.size(): # (all else as at the corner it goes on from)
		if a[f] == null or f in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			continue
		var x: Variant = a[f]
		var n: int = x.size() / (v.size() - from.size())
		for i in from:
			for q in n:
				x.append(x[i * n + q])
		a[f] = x
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = ix
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights

func _hand_scale(k: float) -> void:
	_snug(k)
	for s in _hand_bones:
		rig.skel.set_bone_pose_scale(_hand_bones[s][0], _hand_bones[s][1] * k)
	for s in _cuffs:
		_cuffs[s][0].scale = _cuffs[s][1] * k

func _place(at: Vector3) -> void:
	wrapper.position = at - wrapper.transform.basis * _mid

## An arm to its hand. A shoulder comes forward for what the arm alone does not reach (a long
## handguard), and falls back behind a pistol held out, whose arms go nearly straight.
func _solve(side: String, hand: Transform3D, pole: Vector3, pose: PackedFloat32Array, loose := 0.0) -> void:
	var arm := arm_l if side == "L" else arm_r
	var sk := rig.skel
	sk.set_bone_pose_position(arm.S, rig.rest_pos[arm.S])
	var s := rig.where(arm.S)
	var wx := wrapper.transform
	var wrist := hand.origin
	if arm.H != arm.W: # (the hand turns about a wrist that is not its own joint)
		var rd := (wx.basis.orthonormalized().inverse() * hand.basis.orthonormalized()).get_rotation_quaternion() * arm.frame0_inv
		wrist -= wx.basis * (rd * arm.off)
	var full := (arm.l1 + arm.l2) * rig.unit
	var d := s.distance_to(wrist)
	var by := maxf(0.0, d - full * STRETCH)
	if K["kind"] == "pistol":
		by += minf(0.0, d - full * PISTOL_ARM) * (1.0 - loose)
	if absf(by) > 1e-4:
		var to_s := (wx * rig.K * sk.get_bone_global_pose(arm.up)).affine_inverse()
		sk.set_bone_pose_position(arm.S, to_s * (s + (wrist - s) * (by / maxf(d, 1e-4))))
	rig.solve(arm, wx.affine_inverse(), rig.where(arm.S), hand, pole, pose)
	short[side] = (arm.asked - arm.had) * rig.unit

# ---------------------------------------------------------------- the guns
func _held(n: Node3D) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers = VM_LAYERS
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 4.0

func _mag_holder(kit: Dictionary, p: Dictionary) -> Node3D:
	var h := Node3D.new()
	if kit["kind"] == "shotgun":
		var c := Debris.case_visual("12")
		c.position.y = 0.03
		h.add_child(c)
		Looks.hold(h)
	elif p["mag"]:
		var m := (p["mag"] as Node3D).duplicate() as Node3D
		m.position -= kit["magCenter0"]
		m.visible = true
		h.add_child(m)
	h.scale = Vector3.ONE * kit["scale"]
	h.visible = false
	add_child(h)
	_held(h)
	return h

func prepare(ids: Array) -> void:
	for id in ids:
		_kit(id)

## Those he carries stay, and that in his hands; the rest is let go.
func keep(ids: Array) -> void:
	for id: String in _kits.keys():
		var kit: Dictionary = _kits[id]
		if id in ids or is_same(kit, K) or id == _pending:
			continue
		_kits.erase(id)
		for n in ["gun", "spare", "falling"]:
			if kit[n]:
				(kit[n] as Node).queue_free()

## How many times larger the strongest sight of those he carries shows things.
func strongest() -> float:
	var o := 1.0
	for kit: Dictionary in _kits.values():
		o = maxf(o, float(kit["line"]["mag"]))
	return o

func _kit(id: String) -> Dictionary:
	if _kits.has(id):
		return _kits[id]
	var kit: Dictionary = Weapons.data[id].duplicate()
	kit["id"] = id
	kit["grip"] = kit["grip"].duplicate()
	kit["poses"] = kit["poses"].duplicate()
	var p := Weapons.make(id, true, true)
	var g := Node3D.new()
	g.name = "vm_" + id
	var inner: Node3D = p["root"]
	inner.scale = Vector3.ONE * kit["scale"]
	inner.position = Vector3(0, 0, kit["def"].get("carryZ", 0.0)) if not kit["ar"] else Vector3.ZERO
	g.add_child(inner)
	kit["gun"] = g
	kit["parts"] = p
	var flash := MuzzleFlash.new()
	flash.size = 1.1 / kit["scale"]
	flash.power = MuzzleFlash.of(kit["def"])
	flash.vm = true
	p["muzzle"].add_child(flash)
	kit["flash"] = flash
	_dress(kit)
	kit["home"] = Transform3D(Basis.IDENTITY, kit["magCenter"])
	kit["spare"] = _mag_holder(kit, p)
	kit["falling"] = _mag_holder(kit, p) if kit["kind"] != "shotgun" else null
	kit["plans"] = RELOAD_P if kit["kind"] == "pistol" else RELOAD
	kit["rt"] = RT_P if kit["kind"] == "pistol" else (RT_S if kit["kind"] == "shotgun" else RT)
	for n in ["trigger", "dust", "slide", "bolt", "scope", "hammer"]:
		if p[n]:
			kit[n + "0"] = (p[n] as Node3D).transform
	g.visible = false
	add_child(g)
	_held(g)
	Skins.belt(g)
	_kits[id] = kit
	var key := snappedf(kit["scale"], 0.01)
	if not _sleeves.has(key): # (while loading, not as the gun is drawn)
		_sleeves[key] = _sleeve(key)
	return kit

## Puts on a gun what it is to wear (mounts.gd): the eye's place behind its sight and the left hand go with it.
func _dress(kit: Dictionary) -> void:
	var id: String = kit["id"]
	var had: String = kit["parts"].get("fit", {}).get("mag", "own")
	if not Mounts.dress(kit["parts"], _held):
		return
	var fit: Dictionary = kit["parts"]["fit"]
	if fit["mag"] != had:
		_held(kit["gun"])
		for n in ["spare", "falling"]: # (the one that comes, the one that goes: of the same kind)
			if kit.has(n) and kit[n]:
				kit[n].queue_free()
				kit[n] = _mag_holder(kit, kit["parts"])
	kit["line"] = Mounts.line(id, fit)
	kit["kick"] = float(Weapons.data[id]["recoil"]) * float(Mounts.worth(id)["recoil"])
	var h := Mounts.hold(id, fit)
	kit["grip"]["L"] = h["L"]
	kit["poses"]["L"] = h["pose"]
	kit["flash"].hush(Mounts.quiet(id))

## The player has built a gun anew: at once behind the menu, with the gun held low while playing.
func refit(now: bool) -> void:
	for kit: Dictionary in _kits.values():
		if now or not is_same(kit, K):
			_dress(kit)
	if not now and not K.is_empty() and K["parts"]["fit"] != Mounts.build(K["id"]) and _swap >= 0.5:
		_swap = 0.0

func _use(id: String) -> void:
	var kit := _kit(id)
	_dress(kit)
	_swap = 1.0
	if not K.is_empty():
		K["gun"].visible = false
		K["spare"].visible = false
		if K["falling"]:
			K["falling"].visible = false
	K = kit
	gun = kit["gun"]
	parts = kit["parts"]
	gun.visible = true
	_hand_scale(kit["scale"])
	_reload = -1.0
	_empty = false
	_bolt = 0.0
	_rack = 0.0
	_pump = 0.0
	_pump_t = -1.0
	_drop_t = -1.0
	_plan = kit["plans"]["tac"]
	_round(true)

func _round(on: bool) -> void:
	if parts.get("round"):
		parts["round"].visible = on

func set_weapon(id: String, instant := false) -> float:
	if not K.is_empty() and K["id"] == id and _pending == "":
		return 0.0
	if K.is_empty() or instant:
		_pending = ""
		_use(id)
		if instant:
			_draw = 1.0
		return 0.0
	_pending = id
	Skins.ask(_kit(id)["gun"]) # (while the other goes down)
	_reload = -1.0
	_inspect = -1.0
	return 0.22 + float(_kit(id)["drawT"])

func weapon() -> String:
	return _pending if _pending != "" else K["id"]

func reloading() -> bool:
	return _reload >= 0.0

func magnification() -> float:
	return K["line"]["mag"]

func scope_share() -> float:
	return float(K["line"]["scope"])

func _eye() -> Vector2: # the eyepiece: radius, relief
	return Vector2(K["line"]["r"], K["line"]["relief"])

## The eyepiece's radius on the picture (share of its half height) at the sight.
func scope_radius() -> float:
	var e := _eye()
	return (e.x * 0.93 / e.y) / tan(deg_to_rad(fov / 2.0))

## A point of the gun as drawn, where it stands in the world (this lens is not the world's).
func to_world(n: Node3D, cam: Camera3D) -> Transform3D:
	var v := cam.global_transform.affine_inverse() * n.global_transform
	var k := tan(deg_to_rad(cam.fov / 2.0)) / tan(deg_to_rad(fov / 2.0))
	v.origin = Vector3(v.origin.x * k, v.origin.y * k, v.origin.z)
	return cam.global_transform * v

func fire(last := false, lit := true) -> void:
	var a := aim
	_in_row = _in_row + 1 if _since < 0.25 else 0
	_since = 0.0
	var r: float = K["kick"]
	var pist: bool = K["kind"] == "pistol"
	var h := (1.0 - a * 0.55) * sqrt(r) * (0.75 if pist else 1.0)
	var hr := (1.0 - a * 0.55) * r * (1.25 if pist else 1.0)
	_kpv += Vector3((randf() - 0.5) * 0.1, 0.12 + randf() * 0.05, 0.55 + randf() * 0.15) * h
	var climb := minf(1.0, _in_row / 6.0)
	_krv += Vector3(1.4 + randf() * 0.6, (randf() - 0.5) * (0.5 + climb * 0.9), (randf() - 0.5) * 1.6) * hr
	if K["def"].get("action", "") == "pump":
		_pump_t = -1.0 if last else 0.0
	else:
		_bolt_t = 0.0
	_dust = maxf(_dust, 0.0001)
	_trigger = 1.0
	_flash_t = MuzzleFlash.LIFE
	K["flash"].shot(lit)
	if last:
		_empty = true
		_round(false)
	_inspect = -1.0

func inspect() -> bool:
	if _reload >= 0.0 or aim > 0.2 or _inspect >= 0.0 or _draw < 1.0:
		return false
	_inspect = 0.0
	return true

func throw_grenade(kind: String) -> void:
	_throw = 0.0
	_throw_kind = kind
	_inspect = -1.0

func hit(kind: String) -> void:
	_hit = 0.0
	_hit_kind = kind
	_inspect = -1.0
	if kind == "stab" and _knife == null:
		_knife = _new(Knife.model())

func plate_up() -> void:
	_plating = 0.0
	_inspect = -1.0
	if _plate == null:
		_plate = _new(Plate.model())

func _new(n: Node3D) -> Node3D:
	add_child(n)
	_held(n)
	Looks.hold(n)
	return n

## What he takes up only now and then, made before he does (game.gd rehearse).
func at_hand() -> void:
	if _knife == null:
		_knife = _new(Knife.model())
	if _plate == null:
		_plate = _new(Plate.model())
	for n: Node3D in [_knife, _plate]:
		n.visible = false

func stop_plate() -> void:
	if _plating >= 0.0:
		_plating = -1.0
		_draw = minf(_draw, 0.55) # (back to the gun as one who takes it up again)

static func _keys(k: Array, t: float) -> PackedFloat32Array:
	var i := 1
	while i < k.size() - 1 and k[i][0] < t:
		i += 1
	var u := _ease(_seg(t, k[i - 1][0], k[i][0]))
	var v := PackedFloat32Array()
	for j in range(1, 7):
		v.append(lerpf(k[i - 1][j], k[i][j], u))
	return v

func _knife_hand(t: float, from: Transform3D) -> Transform3D:
	var keys := [[0.0, from]] + STAB + [[HIT_T["stab"], from]]
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var u := clampf((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
	u = u * u if keys[i + 1][0] == HIT_AT["stab"] else _ease(u)
	return Rig.mix_x(keys[i][1], keys[i + 1][1], u)

func dry_click() -> void:
	_trigger = 1.0
	_dry = 1.0
	_krv.x += 0.25
	_inspect = -1.0

func start_reload(dry := false, shells := 1) -> float:
	if _reload >= 0.0 or _pending != "":
		return -1.0
	_reload = 0.0
	_stage = 0
	_cancel = -1.0
	if K["kind"] == "shotgun":
		var n := maxi(1, shells)
		var ins := []
		for i in n:
			ins.append(SHELL["first"] + i * SHELL["each"])
		var last: float = ins[n - 1]
		var rack: float = last + SHELL["rack"] if dry or _empty else -1.0
		_plan = {"shotgun": true, "ins": ins, "last": last, "rack": rack, "slap": rack, "release": -1.0, "seat": -1.0, "T": (rack + 0.3 if rack > 0.0 else last + 0.12) + SHELL["out"]}
	else:
		_plan = K["plans"]["dry"] if dry or _empty else K["plans"]["tac"]
	return _plan["T"]

func cancel_reload() -> void:
	if _reload < 0.0:
		return
	_out_from = _mc
	_cancel_tip = _tip
	_cancel = 0.0
	_reload = -1.0

func draw_up() -> void:
	_draw = 0.0

func refill() -> void:
	_reload = -1.0
	_empty = false
	_bolt = 0.0
	_round(true)

# ---------------------------------------------------------------- the left hand's work
static func _bow(t: Transform3D, k: float, x: float, y: float, z: float) -> Transform3D:
	t.origin += Vector3(x, y, z) * sin(PI * k)
	return t

static var POUCH := Transform3D(Basis.from_euler(Vector3(0.5, 0.3, 0.4), EULER_ORDER_XYZ), Vector3(-0.16, -0.36, 0.12))

func _mag_at(dy: float, dz: float, tilt: float) -> Transform3D:
	var c: Vector3 = K["magCenter"]
	var a: Vector3 = K["magAxis"]
	return Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(c.x, c.y - dy * a.y, c.z - dy * a.z - dz))

## Returns [hand (gun space), new magazine, is it seen].
func _reload_pose(u: float, to_gun: Transform3D) -> Array:
	var P := _plan
	var g: Dictionary = K["grip"]
	var home: Transform3D = K["home"]
	# (a pistol's goes into the hand that holds it: the other slides down to its end)
	var low := Vector3(0, -0.05 * K["scale"], 0) if K["kind"] == "pistol" else Vector3.ZERO
	var on_mag: Transform3D = (home * (g["mag"] as Transform3D)).translated(low)
	var hand: Transform3D
	var mag := home
	if u < P["release"]:
		return [Rig.mix_x(g["L"], on_mag, _ease(_seg(u, 0.05, P["release"] - 0.04))), mag, false]
	if u < P["pouch"]:
		var k := _ease(_seg(u, P["release"], P["pouch"]))
		return [_bow(Rig.mix_x(on_mag, to_gun * POUCH, k), k, -0.035, -0.02, 0.02), mag, false]
	if u < P["seat"]:
		var k1 := _ease(_seg(u, P["pouch"], P["seat"] - 0.22))
		var k2 := _ease(_seg(u, P["seat"] - 0.22, P["seat"]))
		var under := _mag_at(0.1, 0.0, 0.0) if K["kind"] == "pistol" else _mag_at(0.11, 0.015, 0.22)
		var inv: Transform3D = (g["mag"] as Transform3D).affine_inverse()
		mag = _bow(Rig.mix_x(to_gun * POUCH * inv, under, k1), k1, -0.05, -0.025, -0.02)
		if k2 > 0.0:
			mag = Rig.mix_x(under, home, k2)
		return [(mag * (g["mag"] as Transform3D)).translated(low * _ease(_seg(u, P["seat"] - 0.14, P["seat"] - 0.02))), mag, true]
	if P["slap"] > 0.0 and u < P["back"]:
		var k := _ease(_seg(u, P["seat"] + 0.05, P["slap"]))
		var k2 := _ease(_seg(u, P["slap"] + 0.02, P["back"]))
		hand = _bow(Rig.mix_x(on_mag, K["slap"], k), k, -0.02, 0.012, 0.0)
		if K["kind"] == "pistol":
			var pull := sin(PI * _seg(u, P["slap"], P["slap"] + 0.2))
			hand.origin.z += K["travel"] * K["scale"] * pull
			_rack = pull
		if k2 > 0.0:
			hand = _bow(Rig.mix_x(K["slap"], g["L"], k2), k2, -0.03, -0.02, 0.0)
		return [hand, mag, false]
	var from: Transform3D = K["slap"] if P["slap"] > 0.0 else on_mag
	if P["slap"] < 0.0:
		from.origin.y -= 0.007 * sin(PI * _seg(u, P["seat"] + 0.03, P["seat"] + 0.17))
	var k := _ease(_seg(u, P["back"] - 0.15 if P["slap"] > 0.0 else P["seat"] + 0.17, P["back"] + (0.25 if P["slap"] > 0.0 else 0.12)))
	return [_bow(Rig.mix_x(from, g["L"], k), k, -0.025, -0.03, 0.0), mag, false]

func _shell_pose(u: float, to_gun: Transform3D) -> Array:
	var P := _plan
	var g: Dictionary = K["grip"]
	# where the shell goes, and the hand that holds it there between its thumb and two fingers
	var in_hand := SHELL_HELD
	in_hand.origin *= K["scale"]
	var was := Transform3D(Basis.IDENTITY, Vector3(0.004, 0.083, 0.018)) * in_hand.affine_inverse()
	var port: Transform3D = (K["portHand"] as Transform3D) * was
	var vest := to_gun * POUCH * was
	var ins: Array = P["ins"]
	var E: float = SHELL["each"]
	var show := false
	var hand := port
	if u < ins[0] - E * 0.6:
		hand = Rig.mix_x(g["L"], vest, _ease(_seg(u, 0.03, ins[0] - E * 0.6)))
	elif u < P["last"] + 0.12:
		var i := 0
		while i < ins.size() - 1 and u > ins[i] + 0.12:
			i += 1
		var t: float = ins[i]
		if u < t:
			var k := _ease(_seg(u, t - E * 0.6, t))
			hand = _bow(Rig.mix_x(vest, port, k), k, -0.04, -0.01, 0.01)
			show = true
		else:
			var k := _seg(u, t, t + 0.12)
			hand.origin.y += 0.018 * sin(PI * minf(1.0, k * 1.6))
			hand.origin.z -= 0.01 * k
			show = k < 0.35
			if i < ins.size() - 1:
				var k2 := _ease(_seg(u, t + 0.12, ins[i + 1] - E * 0.6))
				if k2 > 0.0:
					hand = Rig.mix_x(port, vest, k2)
					show = false
	elif P["rack"] > 0.0 and u < P["rack"] + 0.3:
		var k := _ease(_seg(u, P["last"] + 0.12, P["rack"]))
		hand = _bow(Rig.mix_x(port, K["slap"], k), k, 0.02, 0.03, 0.0)
		var pull := sin(PI * _seg(u, P["rack"] - 0.02, P["rack"] + 0.16))
		hand.origin.z += K["travel"] * K["scale"] * pull
		_rack = maxf(_rack, pull)
	else:
		var from: Transform3D = K["slap"] if P["rack"] > 0.0 else port
		var k := _ease(_seg(u, P["rack"] + 0.3 if P["rack"] > 0.0 else P["last"] + 0.12, P["T"]))
		hand = _bow(Rig.mix_x(from, g["L"], k), k, -0.02, -0.02, 0.0)
	return [hand, hand * in_hand, show]

func _throw_hand(t: float, from: Transform3D) -> Transform3D:
	var keys := [[0.0, from]] + THROW_KEYS + [[THROW_T, from]]
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var u := clampf((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
	u = u * u * u if keys[i + 1][0] == RELEASE else _ease(u)
	return Rig.mix_x(keys[i][1], keys[i + 1][1], u)

func _nade(kind: String) -> Node3D:
	if not _nades.has(kind):
		var g := Grenades.model(kind)
		g.visible = false
		add_child(g)
		_held(g)
		Looks.hold(g)
		_nades[kind] = g
	return _nades[kind]

func _tell(name: String) -> void:
	event.emit(name)

func _step(name: String, i: int, t: float) -> void:
	if _stage >= i or _reload < t:
		return
	_stage = i
	_tell(name)
	match name:
		"release":
			_kpv.y += 0.25
			_krv.z += 0.5
			_drop_mag()
		"seat":
			_kpv.y += 0.7
			_krv.x += 1.1
			_krv.z -= 0.4
			_round(true)
		"slap":
			_kpv.x += 0.45
			_krv.z -= 1.2
			_krv.y += 0.4
			_bolt_t = 0.5
			_empty = false
			_bolt = 0.0

func _drop_mag() -> void:
	var f: Node3D = K["falling"]
	if f == null or parts["mag"] == null:
		return
	f.transform = gun.transform * K["home"]
	f.scale = Vector3.ONE * K["scale"]
	f.visible = true
	_drop_v = gun.quaternion * Vector3(-0.15, -0.9, 0.2)
	_drop_w = Vector3(2.0 + randf(), (randf() - 0.5) * 2.0, 1.5)
	_drop_t = 0.0

# ---------------------------------------------------------------- every frame
## o: { aiming, speed, phase, running, crouch, fwd, side, accel }
func update(dt: float, cam: Camera3D, o: Dictionary) -> void:
	_t += dt
	_since += dt
	var ar: bool = K["ar"]
	var speed: float = o["speed"]
	var phase: float = o["phase"]
	# one sight for the other: down with this one, up with that one
	if _swap < 1.0:
		var was := _swap
		_swap = minf(1.0, _swap + dt / SWAP)
		if was < 0.5 and _swap >= 0.5:
			_dress(K)
	var swap := sin(_swap * PI) if _swap < 1.0 else 0.0
	var want := 1.0 if o["aiming"] and _reload < 0.0 and _sprint < 0.3 and swap < 0.3 and _hit < 0.0 and _plating < 0.0 and over < 0.5 else 0.0
	aim = move_toward(aim, want, dt / (0.21 if want > 0.0 else 0.17))
	var a := _ease(aim)
	var run := 1.0 if o["running"] and speed > 3.0 and _reload < 0.0 and _hit < 0.0 and _plating < 0.0 and over < 0.5 else 0.0
	_sprint += (run - _sprint) * (1.0 - exp(-dt / 0.14))
	fov = lerpf(FOV_HIP, K["line"]["fov"], a)
	for g: Array in parts["glass"].get("own" if parts["fit"]["sight"] == "own" else "sight", []):
		var kind: String = g[0]
		var on := 1.0
		if kind == "scope":
			on = _smooth(aim, 0.5, 1.0)
		elif kind == "holo":
			on = _smooth(aim, 0.45, 1.0)
		elif kind == "lens":
			on = 0.0
		if g.size() < 3: # (what it was last told: only another is told)
			g.append(on)
		elif g[2] == on:
			continue
		g[2] = on
		g[1].set_shader_parameter("aim", on)
	# the carry
	var c: Dictionary = P_HIP if K["kind"] == "pistol" else CARRIES[carry]
	var ck := 1.0 - exp(-dt / 0.16)
	for n in _cy:
		_cy[n] = _cy[n].lerp(c[n], ck) if _cy[n] is Vector3 else lerpf(_cy[n], c[n], ck)
	_crouch += (o["crouch"] - _crouch) * (1.0 - exp(-dt / 0.12))
	# how fast the view turns: the gun trails it
	var e := cam.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	if _last_yaw == INF:
		_last_yaw = e.y
		_last_pitch = e.x
	var dy := wrapf(e.y - _last_yaw, -PI, PI)
	var dp := e.x - _last_pitch
	_last_yaw = e.y
	_last_pitch = e.x
	var inv := 1.0 / dt if dt > 0.0 else 0.0
	var lt := Vector3(clampf(-dp * inv * 0.03, -0.09, 0.09), clampf(-dy * inv * 0.035, -0.11, 0.11), clampf(dy * inv * 0.02, -0.06, 0.06)) * (1.0 - a * 0.75)
	_lag = _lag.lerp(lt, 1.0 - exp(-dt / 0.06))
	var ak := 1.0 - a * 0.7
	var inw := Vector3(-o["side"] * 0.009, -absf(o["fwd"]) * 0.0025 - absf(o["side"]) * 0.0015, o["fwd"] * 0.005 - o["accel"] * 0.0016) * ak
	var inr := Vector3(o["accel"] * 0.004, 0, o["side"] * 0.028) * ak
	var n := maxi(1, ceili(dt / 0.008))
	var h := dt / n
	for i in n:
		_spring_kick(h)
		var w1 := 2.1 * TAU
		_ipv += (_ip - inw) * (-w1 * w1 * h) - _ipv * (2.0 * 0.45 * w1 * h)
		_ip += _ipv * h
		var w2 := 1.8 * TAU
		_irv += (_ir - inr) * (-w2 * w2 * h) - _irv * (2.0 * 0.5 * w2 * h)
		_ir += _irv * h
	# a switch: the one in the hands goes down first
	if _pending != "":
		_holster = minf(1.0, _holster + dt / 0.22)
		if _holster >= 1.0:
			_use(_pending)
			_pending = ""
			_holster = 0.0
			_draw = 0.0
			ar = K["ar"]
	_draw = minf(1.0, _draw + dt / float(K["drawT"]))
	var dr := maxf(1.0 - _ease(_draw), maxf(_ease(_holster) if _pending != "" else 0.0, _ease(swap) * 0.8))
	# hip to sight, sprint, stride, breath
	var S: Dictionary = P_SPRINT if K["kind"] == "pistol" else SPRINT
	var qp: Vector3 = K["line"]["pos"]
	var q_pitch: float = K["line"]["pitch"]
	var hp: Vector3 = _cy["pos"]
	hp.z = minf(hp.z, -CLEAR - float(K["line"].get("back", -1.0)))
	var pos: Vector3 = hp.lerp(qp, a)
	# from the hip the barrel points at what the crosshair is on, as its laser and its rounds do
	_near = lerpf(_near, 1.0 / clampf(o.get("far", 12.0), 2.5, 80.0), 1.0 - exp(-dt / 0.1))
	_up = move_toward(_up, 1.0 if _since < 0.9 else 0.0, dt / (0.08 if _since < 0.9 else 0.3))
	var rest := Vector2(lerpf(atan(-hp.y * _near / (1.0 + hp.z * _near)), q_pitch, a), lerpf(atan(hp.x * _near / (1.0 + hp.z * _near)), 0.0, a))
	var off := (1.0 - a) * (1.0 - _ease(_up))
	var pitch: float = rest.x + float(_cy["pitch"]) * off
	var yaw: float = rest.y + float(_cy["yaw"]) * off
	var roll: float = lerpf(_cy["roll"], 0.0, a)
	var sp := _ease(_sprint)
	pos = pos.lerp(S["pos"], sp)
	pitch = lerpf(pitch, S["pitch"], sp)
	yaw = lerpf(yaw, S["yaw"], sp)
	roll = lerpf(roll, S["roll"], sp)
	var move := minf(1.0, speed / 2.3)
	var amp := move * (1.0 - a * 0.8) * (1.0 + sp * 0.8) * sway
	if sp > 0.01:
		var pump := sin(phase * 0.5) * sp * sway
		var beat := absf(sin(phase * 0.5)) * sp * sway
		pos += Vector3(pump * 0.022, beat * 0.016 - 0.008 * sp, -beat * 0.012)
		yaw += pump * 0.09
		roll += pump * 0.12
		pitch += beat * 0.05
	if _crouch > 0.001:
		var cr := _crouch * (1.0 - a)
		pos.y -= 0.012 * cr
		pos.z += 0.015 * cr
		roll -= 0.06 * cr
		pitch += 0.03 * cr
	pos.x += sin(phase * 0.5) * 0.009 * amp
	pos.y += -absf(cos(phase * 0.5)) * 0.011 * amp + 0.004 * amp
	var land := pow(maxf(0.0, -cos(phase)), 6.0) * amp
	pos.y -= land * 0.005
	pitch -= land * 0.012
	roll += sin(phase * 0.5) * 0.025 * amp
	yaw += sin(phase * 0.5) * 0.012 * amp
	var br := (1.0 - a * 0.75) * (1.0 - move)
	pitch += sin(_t * 1.3) * 0.006 * br + sin(_t * 0.47) * 0.003 * (1.0 - 0.6 * a)
	yaw += sin(_t * 0.9 + 1.3) * 0.004 * br
	pos.y += sin(_t * 1.3) * 0.0015 * br
	pos += _kp * 0.075
	pitch += _kr.x * 0.06 + _lag.x
	yaw += _kr.y * 0.03 + _lag.y
	roll += _kr.z * 0.03 + _lag.z
	pos.x += _lag.y * 0.09 * (1.0 - a * 0.8)
	pos.y += _lag.x * 0.07 * (1.0 - a * 0.8)
	pos += _ip
	pitch += _ir.x
	roll += _ir.z
	var idle := (1.0 - move) * (1.0 - a * 0.8)
	pos.x += (sin(_t * 0.61) * 0.6 + sin(_t * 1.37 + 2.0) * 0.4) * 0.0018 * idle
	roll += sin(_t * 0.43 + 1.0) * 0.006 * idle
	pos.y -= dr * 0.2
	pos.x += dr * 0.04
	pitch -= dr * 0.7
	roll += dr * 0.6
	yaw += dr * 0.3
	# ---- the reload
	var mag_show := true
	var spare_show := false
	var rt: Dictionary = K["rt"]
	if _reload >= 0.0:
		_reload += dt
		var u := _reload
		var R := _plan
		var ti := _seg(u, 0.0, 0.34)
		var tin := 1.0 - pow(1.0 - ti, 3.0) * (1.0 + 2.2 * ti) + sin(PI * ti) * 0.06 if ti < 1.0 else 1.0
		_tip = minf(1.08, tin) * (1.0 - _ease(_seg(u, R["T"] - 0.5, R["T"])))
		pos += Vector3(rt["x"], rt["y"], rt["z"]) * _tip
		roll += rt["roll"] * _tip
		pitch += rt["pitch"] * _tip
		yaw += rt["yaw"] * _tip
		pos.y += 0.006 * maxf(0.0, 1.0 - absf(u - R["seat"]) / 0.06)
		var slap := maxf(0.0, 1.0 - absf(u - R["slap"]) / 0.05) if R["slap"] > 0.0 else 0.0
		pos.x += 0.006 * slap
		roll -= 0.05 * slap
		if R.has("shotgun"):
			var ins: Array = R["ins"]
			while _stage < ins.size() and u >= ins[_stage] + 0.04:
				_stage += 1
				_tell("shell")
				_kpv.y += 0.3
				_krv.x += 0.4
			if R["rack"] > 0.0 and _stage == ins.size() and u >= R["rack"] + 0.12:
				_stage += 1
				_tell("slap")
				_kpv.z += 0.4
				_krv.z -= 0.6
				_empty = false
				_bolt = 0.0
		else:
			_step("release", 1, R["release"])
			_step("pouch", 2, R["pouch"])
			_step("seat", 3, R["seat"])
			if R["slap"] > 0.0:
				_step("slap", 4, R["slap"])
			mag_show = u >= R["seat"] or u < R["release"]
		if u >= R["T"]:
			_reload = -1.0
			_tell("done")
	if _cancel >= 0.0:
		_cancel += dt
		var k := _cancel_tip * (1.0 - _ease(_seg(_cancel, 0.0, 0.22)))
		pos += Vector3(rt["x"], rt["y"], rt["z"]) * k
		roll += rt["roll"] * k
		pitch += rt["pitch"] * k
		yaw += rt["yaw"] * k
		if _cancel > 0.22:
			_cancel = -1.0
	# ---- a look at it
	if _inspect >= 0.0:
		_inspect += dt
		if _inspect >= INSPECT[-1][0] or a > 0.15 or sp > 0.3 or _reload >= 0.0:
			_inspect = -1.0
		else:
			var i := 1
			while i < INSPECT.size() - 1 and INSPECT[i][0] < _inspect:
				i += 1
			var k := _ease(_seg(_inspect, INSPECT[i - 1][0], INSPECT[i][0]))
			var v := []
			for j in range(1, 7):
				v.append(lerpf(INSPECT[i - 1][j], INSPECT[i][j], k))
			pos += Vector3(v[0], v[1], v[2])
			pitch += v[3]
			yaw += v[4]
			roll += v[5]
	# ---- nothing left to fire: it hangs low
	_low += ((1.0 - a if lowered else 0.0) - _low) * (1.0 - exp(-dt / 0.35))
	pos.y -= 0.025 * _low
	pos.z += 0.02 * _low
	pitch -= 0.3 * _low
	yaw += 0.18 * _low
	roll -= 0.12 * _low
	# ---- a grenade: the gun drops away in the left hand
	var thw := 0.0
	if _throw >= 0.0:
		_throw += dt
		if _throw >= THROW_T:
			_throw = -1.0
			for g in _nades.values():
				g.visible = false
		else:
			thw = _ease(minf(1.0, _throw / 0.2)) * (1.0 - _ease(maxf(0.0, (_throw - 0.86) / (THROW_T - 0.86))))
			pos += Vector3(-0.06, -0.1, 0.02) * thw
			pitch -= 0.38 * thw
			yaw += 0.2 * thw
			roll += 0.35 * thw
	# ---- a blow: the gun swung round butt first, or held aside while the other hand has the knife
	if _hit >= 0.0:
		_hit += dt
		if _hit >= HIT_T[_hit_kind]:
			_hit = -1.0
		else:
			var v := _keys(BUTT if _hit_kind == "butt" else ASIDE, _hit)
			pos += Vector3(v[0], v[1], v[2])
			pitch += v[3]
			yaw += v[4]
			roll += v[5]
	if _plating >= 0.0:
		_plating += dt
		if _plating >= PLATE_T:
			_plating = -1.0
		else:
			var v := _keys(HELD_ASIDE, _plating)
			pos += Vector3(v[0], v[1], v[2])
			pitch += v[3]
			yaw += v[4]
			roll += v[5]
	# ---- over a wall: the gun up and out of the way in the right, the left on the edge
	_over = move_toward(_over, over, dt / 0.13)
	var ov := _ease(_over)
	pos += Vector3(0.05, -0.05, 0.08) * ov
	pitch += 0.55 * ov
	yaw -= 0.15 * ov
	roll -= 0.5 * ov
	# ---- a pump gun worked after the shot
	_pump = 0.0
	if _pump_t >= 0.0:
		var t0 := _pump_t
		_pump_t += dt
		var t := _pump_t
		if _reload >= 0.0 or t >= PUMP["T"]:
			_pump_t = -1.0
		else:
			if t0 < PUMP["back"] and t >= PUMP["back"]:
				_tell("pumpBack")
			if t0 < PUMP["home"] and t >= PUMP["home"]:
				_tell("pumpFwd")
			if t < PUMP["start"]:
				_pump = 0.0
			elif t < PUMP["back"]:
				_pump = _ease(_seg(t, PUMP["start"], PUMP["back"]))
			elif t < PUMP["hold"]:
				_pump = 1.0
			elif t < PUMP["home"]:
				_pump = 1.0 - _ease(_seg(t, PUMP["hold"], PUMP["home"]))
			var w := sin(PI * _seg(t, PUMP["start"], PUMP["T"]))
			roll -= 0.06 * w * (1.0 - aim * 0.6)
			pitch -= 0.025 * _pump
			pos.z += 0.008 * _pump
	_dry = maxf(0.0, _dry - dt * 6.0)
	pitch += _dry * _dry * 0.012

	stray = Vector2(pitch, yaw) - rest
	var rm := Transform3D(Basis(Rig.eul(pitch, yaw, roll)), pos)
	gun.transform = rm
	# ---- its own parts
	_bolt_t = minf(1.0, _bolt_t + dt / 0.075)
	var cyc := _bolt_t / 0.4 if _bolt_t < 0.4 else (1.0 - (_bolt_t - 0.4) / 0.6 if _bolt_t < 1.0 else 0.0)
	_bolt = 1.0 if _empty and _bolt_t >= 0.4 else cyc
	_trigger = maxf(0.0, _trigger - dt / 0.06)
	if ar:
		parts["bolt"].position.z = K["bolt0"].origin.z + 0.068 * _bolt
		parts["trigger"].transform = K["trigger0"] * Transform3D(Basis(Vector3.RIGHT, -0.25 * _trigger))
		if _dust > 0.0:
			_dust = minf(1.0, _dust + dt / 0.05)
		parts["dust"].transform = K["dust0"] * Transform3D(Basis(Vector3.BACK, -1.9 * _ease(_dust)))
	else:
		if parts["slide"]:
			parts["slide"].position.z = K["slide0"].origin.z + K["travel"] * maxf(_bolt, maxf(_rack, _pump))
		if parts["trigger"]: # (a 1911's goes straight back, a rifle's turns)
			parts["trigger"].transform = K["trigger0"] * (Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0024 * _trigger)) if K["kind"] == "pistol" else Transform3D(Basis(Vector3.RIGHT, -0.22 * _trigger)))
		if parts["dust"]: # (modelled open: shut until the first shot)
			if _dust > 0.0:
				_dust = minf(1.0, _dust + dt / 0.05)
			parts["dust"].transform = K["dust0"] * Transform3D(Basis(Vector3.BACK, 2.95 * (1.0 - _ease(_dust))))
		if parts["hammer"]: # (falls as it fires; the slide cocks it on its way back)
			parts["hammer"].transform = K["hammer0"] * Transform3D(Basis(Vector3.RIGHT, -0.85 * (1.0 - _seg(_bolt_t, 0.08, 0.3)) if _bolt_t < 0.3 else 0.0))
	K["flash"].show_for(_flash_t)
	_flash_t = maxf(0.0, _flash_t - dt)
	if not visible: # (over the shoulder nobody sees these arms)
		_rack = 0.0
		return
	# ---- the arms
	var sh: Vector3 = (_cy["sh"] as Vector3).lerp(P_SH_AIM if K["kind"] == "pistol" else SH_AIM, a)
	sh.y -= 0.03 * sp
	_place(sh)
	var KP: Dictionary = K["poses"]
	var right: Transform3D = rm * K["grip"]["R"]
	if _throw >= 0.0:
		var t := _throw
		var th := _throw_hand(t, right)
		var fist := Rig.mix_pose(Rig.CURL_OPEN, BALL, _ease(_seg(t, 0.1, 0.2)))
		var p := Rig.mix_pose(KP["R"], fist, _ease(minf(1.0, t / 0.1))) if t < RELEASE else Rig.mix_pose(Rig.CURL_OPEN, KP["R"], _ease(maxf(0.0, (t - 0.85) / (THROW_T - 0.85))))
		_solve("R", th, POLE_R.lerp(POLE_THROW, thw), p, thw)
		var g := _nade(_throw_kind)
		g.visible = t > 0.12 and t < RELEASE
		if g.visible:
			var s: float = K["scale"]
			g.transform = th * Transform3D(Basis.IDENTITY, Vector3(0.006, 0.045, 0.038) * s)
			g.scale = Vector3.ONE * s
	else:
		_solve("R", right, POLE_R, Rig.mix_pose(KP["R"], KP["Rfire"], _trigger))
	_rack = 0.0
	_loose = move_toward(_loose, 1.0 if _reload >= 0.0 else 0.0, dt / 0.25)
	var ls := _ease(_loose)
	if _reload >= 0.0:
		var to_gun := rm.affine_inverse()
		var shot: bool = _plan.has("shotgun")
		var r := _shell_pose(_reload, to_gun) if shot else _reload_pose(_reload, to_gun)
		_mc = r[0]
		spare_show = r[2]
		var on: bool = (spare_show or _reload < _plan["last"]) if shot else (_reload > _plan["release"] - 0.1 and _reload < _plan["seat"] + 0.05)
		# from the gun to the magazine by way of an open hand
		_holds = move_toward(_holds, 1.0 if on else 0.0, dt / 0.16)
		var hk := _ease(_holds)
		_solve("L", rm * _mc, POLE_L, Rig.mix_pose(Rig.mix_pose(KP["L"], KP["Lmag"], hk), Rig.CURL_OPEN, sin(PI * hk) * 0.6), ls)
		if spare_show:
			K["spare"].transform = rm * r[1]
			K["spare"].scale = Vector3.ONE * K["scale"]
	elif _hit >= 0.0 and _hit_kind == "stab":
		var t := _hit
		var kh := _knife_hand(t, rm * (K["grip"]["L"] as Transform3D))
		var shut := _ease(_seg(t, 0.03, 0.09)) * (1.0 - _ease(_seg(t, 0.54, 0.7)))
		_solve("L", kh, POLE_L.lerp(Vector3(-0.9, -0.5, 0.1), shut), Rig.mix_pose(KP["L"], BALL_L, shut), shut)
		_knife.visible = t > 0.07 and t < 0.56
		var s: float = K["scale"]
		_knife.transform = kh * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.086, 0.03) * s)
		_knife.scale = Vector3.ONE * s
	elif _plating >= 0.0:
		var t := _plating
		var on_gun := rm * (K["grip"]["L"] as Transform3D)
		var s: float = K["scale"]
		var i := 0
		while i < PLATE.size() - 2 and t > PLATE[i + 1][0]:
			i += 1
		var x := Rig.mix_x(PLATE[i][1], PLATE[i + 1][1], _ease(clampf((t - PLATE[i][0]) / (PLATE[i + 1][0] - PLATE[i][0]), 0.0, 1.0)))
		var edge := x * Transform3D(ON_PLATE.basis, Vector3(0.185, -0.055, 0.03))
		var k := _ease(_seg(t, 0.0, PLATE[0][0])) * (1.0 - _ease(_seg(t, PLATE[5][0], PLATE_T)))
		_solve("L", Rig.mix_x(on_gun, edge, k), POLE_L.lerp(Vector3(-0.9, -0.6, 0.15), k), Rig.mix_pose(KP["L"], HOLD_PLATE, k), k)
		_plate.visible = t > PLATE[0][0] and t < PLATE_AT + 0.03
		_plate.transform = x
	elif _over > 0.0:
		# (flat on the edge, fingers over it)
		var inv_c := cam.global_transform.affine_inverse()
		var fw := cam.global_transform.basis.z
		fw = -Vector3(fw.x, 0, fw.z).normalized()
		var on := Rig.hand_frame(inv_c.basis * (fw + Vector3(0, -0.1, 0)), inv_c.basis * Vector3(0, -1, -0.05), inv_c * (ledge - fw * 0.07 + Vector3(0, 0.035, 0)))
		_solve("L", Rig.mix_x(rm * (K["grip"]["L"] as Transform3D), on, ov), POLE_L.lerp(Vector3(-1, -0.3, 0.2), ov), Rig.mix_pose(KP["L"], Rig.CURL_OPEN, ov), ov)
	elif _cancel >= 0.0:
		_holds = 0.0
		_solve("L", rm * Rig.mix_x(_out_from, K["grip"]["L"], _ease(_seg(_cancel, 0.0, 0.22))), POLE_L, KP["L"], ls)
	else:
		_solve("L", rm * (K["grip"]["L"] as Transform3D).translated(Vector3(0, 0, K["travel"] * K["scale"] * _pump)), POLE_L, KP["L"], ls)
	if _plate and _plating < 0.0:
		_plate.visible = false
	if _knife and (_hit < 0.0 or _hit_kind != "stab"):
		_knife.visible = false
	if parts["mag"]:
		parts["mag"].visible = mag_show
	K["spare"].visible = spare_show
	# ---- the old magazine falls: out of sight it goes on in the world
	if _drop_t >= 0.0:
		var f: Node3D = K["falling"]
		_drop_t += dt
		_drop_v.y -= 9.8 * dt
		f.position += _drop_v * dt
		f.rotate_object_local(_drop_w.normalized(), _drop_w.length() * dt)
		if _drop_t > 0.3:
			f.visible = false
			_drop_t = -1.0
			var xf := to_world(f, cam)
			Debris.I.magazine(parts["mag"], xf, cam.global_transform.basis * _drop_v)
	# ---- its lens, and the cone of the scope through what stands ahead of it
	var cut := Vector4.ZERO
	if scope_share() > 0.5 and aim > 0.5:
		var ev: Vector3 = rm * (K["line"]["eye"] as Vector3)
		cut = Vector4(ev.x, ev.y, ev.z, _eye().x * 0.97 * _smooth(aim, 0.5, 0.9))
	Looks.lens(fov, cut)

func _spring_kick(h: float) -> void:
	var w := 4.2 * TAU
	_kpv += _kp * (-w * w * h) - _kpv * (2.0 * w * h)
	_kp += _kpv * h
	w = 3.4 * TAU
	_krv += _kr * (-w * w * h) - _krv * (2.0 * w * h)
	_kr += _krv * h
