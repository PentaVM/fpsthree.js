class_name Ragdoll
extends RefCounted
## A fallen body (the web game's ragdoll.js on Jolt): twelve rigid bodies take the place
## of the pose, each where its bone was and moving as it was, joined as a body is joined:
## knees and elbows bend one way, hips and shoulders swing wide, the spine a little of each.
## The muscles let go over half a second, so he folds instead of dropping like a rag.
## The bones then follow the bodies; hands, feet and collarbones keep the pose they had.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
# flex: [toward, from, to]; side: [toward, from, to]; twist: [from, to] (radians, from his rest pose)
const JOINTS := {
	"waist": {"flex": [Z, -0.3, 0.75], "side": [X, -0.3, 0.3], "twist": [-0.35, 0.35]},
	"chest": {"flex": [Z, -0.25, 0.5], "side": [X, -0.25, 0.25], "twist": [-0.3, 0.3]},
	"neck": {"flex": [Z, -0.55, 0.85], "side": [X, -0.5, 0.5], "twist": [-0.9, 0.9]},
	"hipL": {"flex": [Z, -0.35, 1.9], "side": [X, -0.25, 0.9], "twist": [-0.5, 0.5]},
	"hipR": {"flex": [Z, -0.35, 1.9], "side": [-X, -0.25, 0.9], "twist": [-0.5, 0.5]},
	"knee": {"flex": [-Z, -0.02, 2.3], "side": [X, -0.06, 0.06], "twist": [-0.1, 0.1]},
	"shoulder": {"flex": [Z, -0.7, 1.5], "side": [Y, -1.6, 1.0], "twist": [-1.1, 1.1]},
	"elbow": {"flex": [Z, -0.05, 2.4], "side": [Y, -0.1, 0.1], "twist": [-0.8, 0.8]},
}
const MASS := {"pelvis": 12.0, "belly": 9.0, "chest": 19.0, "head": 5.5, "up": 2.6, "fore": 1.9, "thigh": 8.8, "shin": 4.6}

class Part:
	var name: String
	var bone: int
	var rb: RigidBody3D
	var q: Quaternion
	var pos: Vector3

var parts: Array[Part] = []
var by_name := {}
var pelvis: Part
var _rig: Rig
var _joints: Array[RID] = []
var _tone := [] # [joint, torque at full tone]
var _host: Node
var _settled := false
var age := 0.0

func _init(rig: Rig, arm_l: Rig.Arm, arm_r: Rig.Arm, host: Node, vel := Vector3.ZERO) -> void:
	_rig = rig
	_host = host
	var B := rig.B
	var W := rig.wrapper.global_transform
	var mq := W.basis.orthonormalized().get_rotation_quaternion()
	var at := func(b: int) -> Vector3: return W * rig.frame(b).origin
	var turn := func(b: int) -> Quaternion: return (mq * rig.world_q(b) * rig.rest_w[b].inverse()).normalized()
	var part := func(name: String, b: int, mass: float, shapes: Array) -> Part:
		var P := Part.new()
		P.name = name
		P.bone = b
		P.pos = at.call(b)
		P.q = turn.call(b)
		var qi := P.q.inverse()
		var rb := RigidBody3D.new()
		rb.mass = mass
		rb.collision_layer = Phys.BODY
		rb.collision_mask = Phys.SOLID | Phys.PROP | Phys.PLAYER | Phys.NADE | Phys.GUN
		rb.linear_damp = 0.12
		rb.angular_damp = 1.1
		rb.continuous_cd = true
		rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.05
		rb.physics_material_override = pm
		rb.set_meta("ragdoll", self)
		rb.set_meta("part", name)
		for s in shapes:
			var cs := CollisionShape3D.new()
			match s[0]:
				"ball":
					var o := SphereShape3D.new()
					o.radius = s[2]
					cs.shape = o
					cs.position = qi * (s[1] - P.pos)
				"box":
					var o := BoxShape3D.new()
					o.size = s[2] * 2.0
					cs.shape = o
					cs.position = qi * (s[1] - P.pos)
				"cap":
					var a: Vector3 = qi * (s[1] - P.pos)
					var c: Vector3 = qi * (s[2] - P.pos)
					var o := CapsuleShape3D.new()
					o.radius = s[3]
					o.height = maxf(s[3] * 2.0 + 0.02, a.distance_to(c) + s[3] * 0.8)
					cs.shape = o
					cs.transform = Transform3D(Basis(Rig.arc(Y, (c - a).normalized())), (a + c) * 0.5)
			rb.add_child(cs)
		host.add_child(rb)
		rb.global_transform = Transform3D(Basis(P.q), P.pos)
		rb.linear_velocity = vel
		rb.reset_physics_interpolation()
		P.rb = rb
		parts.append(P)
		by_name[name] = P
		return P
	var hip: Vector3 = at.call(B["hip"])
	var waist: Vector3 = at.call(B["waist"])
	var sp2: Vector3 = at.call(B["sp2"])
	var head: Vector3 = at.call(B["head"])
	var th := {"L": at.call(B["thighL"]), "R": at.call(B["thighR"])}
	var ca := {"L": at.call(B["calfL"]), "R": at.call(B["calfR"])}
	var ft := {"L": at.call(B["footL"]), "R": at.call(B["footR"])}
	var arms := {"L": arm_l, "R": arm_r}
	var sh := {"L": at.call(arm_l.S), "R": at.call(arm_r.S)}
	var el := {"L": at.call(arm_l.E), "R": at.call(arm_r.E)}
	var ha := {"L": at.call(arm_l.H), "R": at.call(arm_r.H)}
	var qhip: Quaternion = turn.call(B["hip"])
	var qhead: Quaternion = turn.call(B["head"])
	pelvis = part.call("pelvis", B["hip"], MASS["pelvis"], [["cap", th["L"], th["R"], 0.12], ["cap", hip, waist, 0.13]])
	var belly: Part = part.call("belly", B["waist"], MASS["belly"], [["cap", waist, sp2, 0.125]])
	var chest: Part = part.call("chest", B["sp2"], MASS["chest"], [["cap", sp2, head - qhip * Y * 0.06, 0.14], ["cap", sh["L"], sh["R"], 0.075]])
	var skull: Part = part.call("head", B["head"], MASS["head"], [["ball", head + qhead * Vector3(0, 0.09, 0.02), 0.11]])
	var up := {}
	var fo := {}
	var tg := {}
	var sn := {}
	for s in ["L", "R"]:
		up[s] = part.call("up" + s, arms[s].S, MASS["up"], [["cap", sh[s], el[s], 0.05]])
		fo[s] = part.call("fo" + s, arms[s].E, MASS["fore"], [["cap", el[s], ha[s] + (ha[s] - el[s]) * 0.35, 0.045]])
		tg[s] = part.call("th" + s, B["thigh" + s], MASS["thigh"], [["cap", th[s], ca[s], 0.078]])
		var qf: Quaternion = turn.call(B["foot" + s])
		sn[s] = part.call("sh" + s, B["calf" + s], MASS["shin"], [["cap", ca[s], ft[s], 0.058], ["box", ft[s] + qf * Vector3(0, -0.045, 0.06), Vector3(0.05, 0.035, 0.11)]])
	var rd := func(a: int, b: int) -> Vector3: return (rig.rest_p[b] - rig.rest_p[a]).normalized()
	_join(pelvis, belly, waist, rd.call(B["waist"], B["sp2"]), JOINTS["waist"], 45.0)
	_join(belly, chest, sp2, rd.call(B["sp2"], B["head"]), JOINTS["chest"], 45.0)
	_join(chest, skull, head, rd.call(B["sp2"], B["head"]), JOINTS["neck"], 9.0)
	for s in ["L", "R"]:
		_join(pelvis, tg[s], th[s], rd.call(B["thigh" + s], B["calf" + s]), JOINTS["hip" + s], 38.0)
		_join(tg[s], sn[s], ca[s], rd.call(B["calf" + s], B["foot" + s]), JOINTS["knee"], 26.0)
		var t: Vector3 = rd.call(arms[s].S, arms[s].E)
		var droop := asin(clampf(-t.y, -1.0, 1.0))
		_join(chest, up[s], sh[s], t, JOINTS["shoulder"], 12.0, droop)
		_join(up[s], fo[s], el[s], rd.call(arms[s].E, arms[s].H), JOINTS["elbow"], 7.0)

func _join(p: Part, c: Part, w: Vector3, t: Vector3, spec: Dictionary, tone: float, side_off := 0.0) -> void:
	var j := tie(p.rb, Transform3D(Basis(p.q), p.pos), c.rb, Transform3D(Basis(c.q), c.pos), w, t, spec, tone, side_off)
	_joints.append(j)
	_tone.append([j, tone])

## Two bodies, each turned from its rest pose as its transform says, joined at w: t the way the limb points at rest.
static func tie(p: RigidBody3D, px: Transform3D, c: RigidBody3D, cx: Transform3D, w: Vector3, t: Vector3, spec: Dictionary, tone: float, side_off := 0.0) -> RID:
	var fl: Array = spec["flex"]
	var sd: Array = spec["side"]
	var a := t.cross(fl[0]).normalized() # the hinge: turns t toward flex
	var tw := (t - a * a.dot(t)).normalized()
	var z := tw.cross(a)
	var frame := Basis(tw, a, z)
	var side_sign := signf(z.cross(tw).dot(sd[0]))
	if side_sign == 0.0:
		side_sign = 1.0
	var j := PhysicsServer3D.joint_create()
	var la := Transform3D(frame, px.affine_inverse() * w)
	var lb := Transform3D(frame, cx.affine_inverse() * w)
	PhysicsServer3D.joint_make_generic_6dof(j, p.get_rid(), la, c.get_rid(), lb)
	PhysicsServer3D.joint_disable_collisions_between_bodies(j, true)
	var lim := func(ax: int, lo: float, hi: float) -> void:
		# (Godot measures the first body against the second: the range is mirrored)
		PhysicsServer3D.generic_6dof_joint_set_flag(j, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT, true)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT, -hi)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT, -lo)
		PhysicsServer3D.generic_6dof_joint_set_flag(j, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT, true)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT, 0.0)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT, 0.0)
		PhysicsServer3D.generic_6dof_joint_set_flag(j, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_MOTOR, true)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
		PhysicsServer3D.generic_6dof_joint_set_param(j, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_FORCE_LIMIT, tone)
	lim.call(Vector3.AXIS_X, spec["twist"][0], spec["twist"][1])
	lim.call(Vector3.AXIS_Y, fl[1], fl[2])
	var s0: float = sd[1] + side_off
	var s1: float = sd[2] + side_off
	if side_sign > 0.0:
		lim.call(Vector3.AXIS_Z, s0, s1)
	else:
		lim.call(Vector3.AXIS_Z, -s1, -s0)
	return j

## The muscles letting go: call every physics step or frame.
func relax(dt: float) -> void:
	if age > 0.9:
		return
	age += dt
	var k := clampf(1.0 - age / 0.75, 0.0, 1.0)
	k = 0.05 + 0.95 * k * k
	for e in _tone:
		for ax in 3:
			PhysicsServer3D.generic_6dof_joint_set_param(e[0], ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_FORCE_LIMIT, e[1] * k)

## The bones take the bodies' places.
func pose() -> void:
	if parts.is_empty():
		return
	relax(_host.get_process_delta_time())
	var asleep := true
	for P in parts:
		if not P.rb.sleeping:
			asleep = false
			break
	if asleep and _settled:
		return
	_settled = asleep
	var skel := _rig.skel
	var sk_inv := skel.global_transform.affine_inverse()
	var sc := skel.global_transform.basis.get_scale().x
	for P in parts:
		var t := P.rb.get_global_transform_interpolated()
		var bq := (t.basis.orthonormalized().get_rotation_quaternion() * _rig.rest_w[P.bone]).normalized()
		skel.set_bone_global_pose(P.bone, sk_inv * Transform3D(Basis(bq).scaled(Vector3.ONE * sc), t.origin))

func push(name: String, j: Vector3) -> void:
	if by_name.has(name):
		by_name[name].rb.sleeping = false
		by_name[name].rb.apply_central_impulse(j)

## Push the part nearest a world point (N s).
func hit(point: Vector3, j: Vector3) -> void:
	var best: Part = null
	var bd := INF
	for P in parts:
		var d := P.rb.global_position.distance_squared_to(point)
		if d < bd:
			bd = d
			best = P
	if best:
		best.rb.sleeping = false
		best.rb.apply_impulse(j, point - best.rb.global_position)

func where() -> Vector3:
	return pelvis.rb.global_position if parts.size() > 0 else Vector3.ZERO

func dispose() -> void:
	for j in _joints:
		PhysicsServer3D.free_rid(j)
	_joints.clear()
	_tone.clear()
	for P in parts:
		P.rb.queue_free()
	parts.clear()
	by_name.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for j in _joints:
			PhysicsServer3D.free_rid(j)
