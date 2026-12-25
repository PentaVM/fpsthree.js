class_name Rig
extends RefCounted
## A skeleton posed in the model's own frame (y up, facing +z), as the web game's
## rig does (soldiermodel.js rig, armsrig.js): bones turned over their rest about
## the model's axes, and arms solved to hand frames with their fingers curled.
##
## A finger pose is 21 floats: four fingers' three joints, the thumb's three,
## five splays (the four fingers and the thumb at the knuckle), and the roll.

const CC := {
	"stem": "CC_Base_",
	"B": {
		"hip": "Hip_01", "waist": "Waist_033", "sp1": "Spine01_034", "sp2": "Spine02_035", "neck": "NeckTwist01_036", "head": "Head_038",
		"thighL": "L_Thigh_03", "calfL": "L_Calf_04", "footL": "L_Foot_05",
		"thighR": "R_Thigh_018", "calfR": "R_Calf_021", "footR": "R_Foot_022",
		"clavL": "L_Clavicle_049", "clavR": "R_Clavicle_073",
		"upL": "L_Upperarm_050", "upR": "R_Upperarm_074",
	},
	"arm": {
		"L": {"S": "L_Upperarm_050", "E": "L_Forearm_051", "H": "L_Hand_055",
			"fingers": [["L_Index1_059", "L_Index2_060", "L_Index3_061"], ["L_Mid1_056", "L_Mid2_057", "L_Mid3_058"], ["L_Ring1_062", "L_Ring2_063", "L_Ring3_064"], ["L_Pinky1_065", "L_Pinky2_066", "L_Pinky3_067"], ["L_Thumb1_068", "L_Thumb2_069", "L_Thumb3_070"]]},
		"R": {"S": "R_Upperarm_074", "E": "R_Forearm_077", "H": "R_Hand_081",
			"fingers": [["R_Index1_091", "R_Index2_092", "R_Index3_093"], ["R_Mid1_082", "R_Mid2_083", "R_Mid3_084"], ["R_Ring1_085", "R_Ring2_086", "R_Ring3_087"], ["R_Pinky1_094", "R_Pinky2_095", "R_Pinky3_096"], ["R_Thumb1_088", "R_Thumb2_089", "R_Thumb3_090"]]},
	},
}
const VALVE := {
	"stem": "ValveBiped.Bip01_",
	"B": {
		"hip": "Pelvis_00", "waist": "Spine_01", "sp1": "Spine1_02", "sp1b": "Spine2_03", "sp2": "Spine4_04", "neck": "Neck1_05", "head": "Head1_06",
		"thighL": "L_Thigh_075", "calfL": "L_Calf_076", "footL": "L_Foot_077", "toeL": "L_Toe0_078",
		"thighR": "R_Thigh_071", "calfR": "R_Calf_072", "footR": "R_Foot_073", "toeR": "R_Toe0_074",
		"clavL": "L_Clavicle_032", "clavR": "R_Clavicle_08",
		"upL": "L_UpperArm_033", "upR": "R_UpperArm_09",
		"wristL": "L_Wrist_053", "wristR": "R_Wrist_029", "ulnaL": "L_Ulna_052", "ulnaR": "R_Ulna_028",
	},
	"arm": {
		"L": {"S": "L_UpperArm_033", "E": "L_Forearm_034", "H": "L_Hand_035",
			"fingers": [["L_Finger1_046", "L_Finger11_047", "L_Finger12_048"], ["L_Finger2_043", "L_Finger21_044", "L_Finger22_045"], ["L_Finger3_040", "L_Finger31_041", "L_Finger32_042"], ["L_Finger4_037", "L_Finger41_038", "L_Finger42_039"], ["L_Finger0_049", "L_Finger01_050", "L_Finger02_051"]]},
		"R": {"S": "R_UpperArm_09", "E": "R_Forearm_010", "H": "R_Hand_011",
			"fingers": [["R_Finger1_022", "R_Finger11_023", "R_Finger12_024"], ["R_Finger2_019", "R_Finger21_020", "R_Finger22_021"], ["R_Finger3_016", "R_Finger31_017", "R_Finger32_018"], ["R_Finger4_013", "R_Finger41_014", "R_Finger42_015"], ["R_Finger0_025", "R_Finger01_026", "R_Finger02_027"]]},
	},
}

var skel: Skeleton3D
var model: Node3D # the model's root: its frame is "the model's frame"
var wrapper: Node3D # turns and scales the model into the character's root
var K: Transform3D # the skeleton in the model's frame
var Kq: Quaternion
var unit := 1.0 # metres per model unit
var B := {}
var parent := PackedInt32Array()
var rest_w: Array[Quaternion] = [] # a bone's turn at rest, in the model's frame
var rest_l: Array[Quaternion] = [] # ... in its parent's
var rest_p := PackedVector3Array() # its place at rest, in the model's frame
var rest_pos := PackedVector3Array() # ... in its parent's
var _names := {}
var _hip_up := Vector3.UP

static func squash(n: String) -> String:
	var o := ""
	for c in n.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			o += c
	return o

static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := find_skeleton(c)
		if s:
			return s
	return null

func _init(p_model: Node3D, p_wrapper: Node3D, scheme: Dictionary) -> void:
	model = p_model
	wrapper = p_wrapper
	unit = wrapper.transform.basis.get_scale().x if wrapper else 1.0
	skel = find_skeleton(model)
	var t := Transform3D.IDENTITY
	var n: Node = skel
	while n != model:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	K = t
	Kq = K.basis.get_rotation_quaternion()
	for i in skel.get_bone_count():
		_names[squash(skel.get_bone_name(i))] = i
		var g := K * skel.get_bone_global_rest(i)
		parent.append(skel.get_bone_parent(i))
		rest_w.append(g.basis.get_rotation_quaternion())
		rest_p.append(g.origin)
		rest_l.append(skel.get_bone_rest(i).basis.get_rotation_quaternion())
		rest_pos.append(skel.get_bone_rest(i).origin)
	for k in scheme["B"]:
		B[k] = bone(scheme["stem"] + scheme["B"][k])
	if B.get("hip", -1) >= 0:
		_hip_up = parent_rest(B["hip"]).basis.inverse() * Vector3.UP

func bone(name: String) -> int:
	return _names.get(squash(name), -1)

## The rest frame of a bone's parent, in the model's frame.
func parent_rest(b: int) -> Transform3D:
	return K * skel.get_bone_global_rest(parent[b]) if parent[b] >= 0 else K

## A bone as posed now, in the model's frame.
func frame(b: int) -> Transform3D:
	return K * skel.get_bone_global_pose(b)

func world_q(b: int) -> Quaternion:
	return Kq * skel.get_bone_global_pose(b).basis.get_rotation_quaternion() if b >= 0 else Kq

## A bone's place in the wrapper's parent's space, as posed now.
func where(b: int) -> Vector3:
	return wrapper.transform * (K * skel.get_bone_global_pose(b).origin)

## Turn a bone by an angle about an axis of the model, over its rest pose (and a second turn over that).
func rot_q(b: int, axis: Vector3, angle: float, axis2 := Vector3.ZERO, angle2 := 0.0) -> Quaternion:
	var pr := rest_w[parent[b]] if parent[b] >= 0 else Kq
	var q := Quaternion(axis, angle)
	if axis2 != Vector3.ZERO:
		q = Quaternion(axis2, angle2) * q
	return pr.inverse() * q * pr * rest_l[b]

func rot(b: int, axis: Vector3, angle: float, axis2 := Vector3.ZERO, angle2 := 0.0) -> void:
	skel.set_bone_pose_rotation(b, rot_q(b, axis, angle, axis2, angle2))

## A bone's turn in the model's frame, its parent's (as posed) given.
func set_w(b: int, q: Quaternion, parent_q: Quaternion) -> void:
	skel.set_bone_pose_rotation(b, (parent_q.inverse() * q).normalized())

func to_rest() -> void:
	for i in skel.get_bone_count():
		skel.set_bone_pose_rotation(i, rest_l[i])
		skel.set_bone_pose_position(i, rest_pos[i])

## The hips lowered by metres from their rest.
func hip_drop(m: float) -> void:
	skel.set_bone_pose_position(B["hip"], rest_pos[B["hip"]] + _hip_up * (-m / unit))

# ---------------------------------------------------------------- arms
class Arm:
	var S := -1
	var E := -1
	var W := -1
	var H := -1
	var fingers := [] # four chains of bones
	var thumb := []
	var fparents := [] # what each chain (and the thumb) hangs on, when not the hand itself
	var n0: Vector3 # the palm's way at rest, the model's frame
	var f0: Vector3 # the fingers'
	var frame0: Quaternion # x the thumb's side, y the fingers, z the palm
	# what solve asks of the rest pose each time, which never changes (set_palm)
	var frame0_inv: Quaternion
	var off: Vector3 # the hand from its wrist
	var se: Vector3 # from the shoulder to the elbow, from there to the wrist: their ways
	var ew: Vector3
	var near := 0.0 # the least and the most the arm reaches
	var most := 0.0
	var up := -1 # what the shoulder hangs from
	var qs: Quaternion
	var qe: Quaternion
	var qw: Quaternion
	var qh: Quaternion
	# as solve left it, in the model's frame: the reach it was asked for, and the one it had
	var asked := 0.0
	var had := 0.0
	var thumb_ax := Vector3.ZERO
	var sign := 1.0
	var l1 := 0.0
	var l2 := 0.0
	var hinge := false
	var up_inv: Quaternion
	var fore_inv: Quaternion
	var last_pose := PackedFloat32Array()

static func basis_q(x: Vector3, y: Vector3, z: Vector3) -> Quaternion:
	return Basis(x, y, z).orthonormalized().get_rotation_quaternion()

static func arc(a: Vector3, b: Vector3) -> Quaternion:
	if a.dot(b) < -0.99999:
		var ax := a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP).normalized()
		return Quaternion(ax, PI)
	return Quaternion(a, b)

func make_arm(scheme: Dictionary, side: String) -> Arm:
	var a: Dictionary = scheme["arm"][side]
	var stem: String = scheme["stem"]
	var arm := Arm.new()
	arm.sign = 1.0 if side == "L" else -1.0
	arm.S = bone(stem + a["S"])
	arm.E = bone(stem + a["E"])
	arm.H = bone(stem + a["H"])
	arm.W = arm.H
	var ch := []
	for c in a["fingers"]:
		ch.append(c.map(func(n: String) -> int: return bone(stem + n)))
	arm.fingers = ch.slice(0, 4)
	arm.thumb = ch[4]
	# the hand's own frame at rest: fingers toward the knuckles, the palm's normal from the thumb's side
	var f0 := (rest_p[arm.fingers[1][0]] - rest_p[arm.H]).normalized()
	var t := rest_p[arm.thumb[0]] - rest_p[arm.fingers[1][0]]
	t = (t - f0 * t.dot(f0)).normalized()
	set_palm(arm, (-t if arm.sign > 0 else t).cross(f0), f0)
	return arm

func set_palm(arm: Arm, n0: Vector3, f0: Vector3) -> void:
	arm.n0 = n0.normalized()
	arm.f0 = f0.normalized()
	arm.frame0 = basis_q(arm.f0.cross(arm.n0), arm.f0, arm.n0)
	arm.l1 = rest_p[arm.E].distance_to(rest_p[arm.S])
	arm.l2 = rest_p[arm.W].distance_to(rest_p[arm.E])
	arm.frame0_inv = arm.frame0.inverse()
	arm.off = rest_p[arm.H] - rest_p[arm.W]
	arm.se = (rest_p[arm.E] - rest_p[arm.S]).normalized()
	arm.ew = (rest_p[arm.W] - rest_p[arm.E]).normalized()
	arm.near = absf(arm.l1 - arm.l2) + arm.l1 * 0.02
	arm.most = (arm.l1 + arm.l2) * 0.998
	arm.up = parent[arm.S]
	arm.qs = rest_w[arm.S]
	arm.qe = rest_w[arm.E]
	arm.qw = rest_w[arm.W]
	arm.qh = rest_w[arm.H]

## The elbow a hinge: the forearm folds one way only (fwd at rest).
func use_hinge(arm: Arm, fwd := Vector3(0, 0, 1)) -> Arm:
	var x0 := (rest_p[arm.E] - rest_p[arm.S]).normalized()
	var y0 := (fwd - x0 * fwd.dot(x0)).normalized()
	var z0 := x0.cross(y0)
	var xf := (rest_p[arm.W] - rest_p[arm.E]).normalized()
	var zf := (z0 - xf * z0.dot(xf)).normalized()
	arm.hinge = true
	arm.up_inv = basis_q(x0, y0, z0).inverse()
	arm.fore_inv = basis_q(xf, zf.cross(xf), zf).inverse()
	return arm

## Poses one arm: hand (x the thumb's side, y the fingers, z the palm's normal, at the
## hand bone) and pole (where the elbow points) in the space to_model maps into the
## model's frame. Leaves the reach wanted and the reach had in the arm (asked, had).
func solve(arm: Arm, to_model: Transform3D, shoulder: Vector3, hand: Transform3D, pole: Vector3, pose: PackedFloat32Array) -> void:
	var m := to_model * hand
	var rd := m.basis.orthonormalized().get_rotation_quaternion() * arm.frame0_inv
	var wrist_pos := m.origin - rd * arm.off
	var sp := to_model * shoulder
	var pole_p := to_model * pole
	var d0 := wrist_pos - sp
	var d := d0.length()
	var dir := d0 / maxf(d, 1e-6)
	var dd := clampf(d, arm.near, arm.most)
	var l1 := arm.l1
	var a := (l1 * l1 - arm.l2 * arm.l2 + dd * dd) / (2.0 * dd)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pv := pole_p - sp
	pv -= dir * pv.dot(dir)
	if pv.length_squared() < 1e-8:
		pv = Vector3(0, -1, 0) + dir * dir.y
	pv = pv.normalized()
	var elbow := sp + dir * a + pv * h
	var wrist := sp + dir * dd
	var parent_q := world_q(arm.up)
	var qh := (rd * arm.qh).normalized()
	if arm.hinge:
		var x := (elbow - sp).normalized()
		var yb := wrist - sp
		yb -= x * yb.dot(x)
		if yb.length_squared() < 1e-6 * d * d:
			yb = -pv + x * pv.dot(x)
		yb = yb.normalized()
		var z := x.cross(yb)
		var qs := basis_q(x, yb, z) * arm.up_inv * arm.qs
		set_w(arm.S, qs, parent_q)
		var xf := (wrist - elbow).normalized()
		var qe := basis_q(xf, z.cross(xf), z) * arm.fore_inv * arm.qe
		set_w(arm.E, qe, qs)
		set_w(arm.H, qh, qe)
	else:
		var qs := arc(arm.se, (elbow - sp).normalized()) * arm.qs
		set_w(arm.S, qs, parent_q)
		var dir_ew := (wrist - elbow).normalized()
		var arc_e := arc(arm.ew, dir_ew)
		var nf := arc_e * arm.n0
		var nh := rd * arm.n0
		nf = (nf - dir_ew * nf.dot(dir_ew)).normalized()
		nh = (nh - dir_ew * nh.dot(dir_ew)).normalized()
		var roll := atan2(dir_ew.dot(nf.cross(nh)), nf.dot(nh))
		var qe := Quaternion(dir_ew, roll * pose[20]) * arc_e * arm.qe
		set_w(arm.E, qe, qs)
		if arm.H != arm.W:
			var qw := rd * arm.qw
			set_w(arm.W, qw, qe)
			set_w(arm.H, qh, qw)
		else:
			set_w(arm.H, qh, qe)
	curl(arm, pose)
	arm.asked = d
	arm.had = dd

## The fingers curled about the palm. (A finger's turn on its knuckle does not depend
## on the hand's own: worked out only when the pose changes.)
func curl(arm: Arm, pose: PackedFloat32Array) -> void:
	if pose == arm.last_pose:
		return
	arm.last_pose = pose.duplicate()
	var axis := arm.f0.cross(arm.n0).normalized()
	var qh := rest_w[arm.H]
	for i in 5:
		var chain: Array = arm.fingers[i] if i < 4 else arm.thumb
		var pq := rest_w[arm.fparents[i]] if arm.fparents.size() > 0 else qh
		var ax := axis if i < 4 or arm.thumb_ax == Vector3.ZERO else arm.thumb_ax
		var side := Quaternion(arm.n0, pose[15 + i])
		var cum := 0.0
		for j in chain.size():
			cum += pose[i * 3 + j]
			var wq := (side * Quaternion(ax, cum) * rest_w[chain[j]]).normalized()
			set_w(chain[j], wq, pq)
			pq = wq

## A pose from the web's { fingers: [[a,b,c] x4], thumb: [a,b,c], splay: [x5] | none, roll }.
static func pose(fingers: Array, thumb: Array, roll := 0.55, splay := []) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for f in fingers:
		for j in 3:
			o.append(f[j])
	for j in 3:
		o.append(thumb[j])
	for j in 5:
		o.append(splay[j] if j < splay.size() else 0.0)
	o.append(roll)
	return o

static func mix_pose(a: PackedFloat32Array, b: PackedFloat32Array, k: float) -> PackedFloat32Array:
	if k <= 0.0:
		return a
	if k >= 1.0:
		return b
	var o := a.duplicate()
	for i in 20:
		o[i] += (b[i] - a[i]) * k
	return o

## A hand frame: fingers (metacarpals) along y, the palm's normal along z, at the hand bone.
static func hand_frame(fingers: Vector3, palm: Vector3, at: Vector3) -> Transform3D:
	var y := fingers.normalized()
	var z := (palm - y * palm.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)

static func mix_x(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	return Transform3D(Basis(a.basis.orthonormalized().get_rotation_quaternion().slerp(b.basis.orthonormalized().get_rotation_quaternion(), k)), a.origin.lerp(b.origin, k))

## three.js Euler(x, y, z, "YXZ").
static func eul(x: float, y: float, z: float) -> Quaternion:
	return Quaternion(Vector3.UP, y) * Quaternion(Vector3.RIGHT, x) * Quaternion(Vector3.BACK, z)

# ---------------------------------------------------------------- hands on the AR-15 (soldiermodel.js)
static var GRIP_R := hand_frame(Vector3(0.0, -0.4, -0.92), Vector3(-1, 0.05, 0.1), Vector3(0.03, -0.06, 0.112))
static var GRIP_L := hand_frame(Vector3(0.86, 0.12, -0.5), Vector3(0.12, 1, 0.1), Vector3(-0.06, -0.068, -0.27))
static var GRIP_LNEAR := hand_frame(Vector3(0.86, 0.12, -0.5), Vector3(0.12, 1, 0.1), Vector3(-0.06, -0.068, -0.17))
static var CURL_R := pose([[0.1, 0.25, 0.2], [1.15, 1.45, 0.9], [1.2, 1.5, 0.9], [1.25, 1.45, 0.85]], [0.35, 0.5, 0.3])
static var CURL_RFIRE := pose([[0.35, 0.75, 0.45], [1.15, 1.45, 0.9], [1.2, 1.5, 0.9], [1.25, 1.45, 0.85]], [0.35, 0.5, 0.3])
static var CURL_L := pose([[0.75, 1.0, 0.6], [0.85, 1.1, 0.65], [0.9, 1.15, 0.7], [0.95, 1.1, 0.65]], [0.05, 0.15, 0.1])
static var CURL_LMAG := pose([[0.9, 1.0, 0.6], [1.0, 1.1, 0.7], [1.05, 1.15, 0.7], [1.1, 1.1, 0.7]], [0.4, 0.4, 0.3])
static var CURL_OPEN := pose([[0.2, 0.25, 0.15], [0.25, 0.3, 0.2], [0.3, 0.35, 0.2], [0.35, 0.35, 0.2]], [0.1, 0.1, 0.1])
