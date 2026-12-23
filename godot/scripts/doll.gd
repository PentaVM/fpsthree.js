class_name Doll
extends RefCounted
## One of the dead as he falls (Ragdoll's joints on the crowd's bones): a body for each part of him that is
## still his, from the pose he had. Asleep, he is let go of and stays as he lies.

const X := Vector3.RIGHT
const Y := Vector3.UP
const OF := [0, 1, 2, 2, 2, 3, 3, 2, 4, 5, 5, 5, 5, 5, 2, 6, 7, 7, 7, 7, 7, 8, 9, 9, 9, 10, 11, 11, 11] # which body each bone goes with
const NAMES := ["pelvis", "belly", "chest", "head", "upL", "foL", "upR", "foR", "thL", "shL", "thR", "shR"]
const AT := [0, 1, 2, 5, 8, 9, 15, 16, 21, 22, 25, 26] # the bone each is hung from
const MASS := [12.0, 9.0, 19.0, 5.5, 2.6, 1.9, 2.6, 1.9, 8.8, 4.6, 8.8, 4.6]

var rb: Array[RigidBody3D] = []
var age := 0.0
var still := 0.0
var _keep: Array[Transform3D] = [] # each bone as its body holds it
var _joints: Array[RID] = []
var _tone := []

func _init(z: Node3D, k: Horde.Kind, bones: Array, lost: int, vel: Vector3, host: Node) -> void:
	var R := k.body.rest
	var W := z.global_transform
	var sc := W.basis.get_scale().x
	var xf: Array[Transform3D] = []
	rb.resize(12)
	for i in 12:
		var b: int = AT[i]
		var m: Transform3D = W * (bones[b] as Transform3D)
		xf.append(Transform3D(m.basis.orthonormalized(), m * R[b]))
		if (i == 3 and lost & 1 << 1) or (i == 5 and lost & 1 << 2) or (i == 7 and lost & 1 << 4) or (i == 9 and lost & 1 << 6) or (i == 11 and lost & 1 << 8):
			continue
		var r := RigidBody3D.new()
		r.mass = MASS[i] * sc * sc * sc
		r.collision_layer = Phys.BODY
		r.collision_mask = Phys.SOLID | Phys.PROP | Phys.PLAYER | Phys.NADE | Phys.GUN | Phys.FENCE
		r.linear_damp = 0.12
		r.angular_damp = 1.3
		r.continuous_cd = true
		r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var pm := PhysicsMaterial.new()
		pm.friction = 0.85
		pm.bounce = 0.03
		r.physics_material_override = pm
		r.set_meta("ragdoll", self)
		r.set_meta("part", NAMES[i])
		r.set_meta("zombie", z)
		for s: Array in _shapes(i, R, k.body.tall, lost):
			var cs := CollisionShape3D.new()
			var a: Vector3 = (s[0] - R[b]) * sc
			var c: Vector3 = (s[1] - R[b]) * sc
			var rad: float = s[2] * sc
			if a.distance_to(c) < 0.02:
				cs.shape = SphereShape3D.new()
				cs.shape.radius = rad
				cs.position = a
			else:
				cs.shape = CapsuleShape3D.new()
				cs.shape.radius = rad
				cs.shape.height = maxf(rad * 2.0 + 0.02, a.distance_to(c) + rad * 0.8)
				cs.transform = Transform3D(Basis(Rig.arc(Y, (c - a).normalized())), (a + c) * 0.5)
			r.add_child(cs)
		host.add_child(r)
		r.global_transform = xf[i]
		r.linear_velocity = vel
		r.reset_physics_interpolation()
		rb[i] = r
	for b in Horde.BONES:
		_keep.append(xf[OF[b]].affine_inverse() * W * (bones[b] as Transform3D))
	var J := Ragdoll.JOINTS
	var j := func(p: int, c: int, to: int, spec: String, tone: float, side := 0.0) -> void:
		if rb[p] == null or rb[c] == null:
			return
		var b: int = AT[c]
		var q := Ragdoll.tie(rb[p], xf[p], rb[c], xf[c], xf[c].origin, (R[to] - R[b]).normalized(), J[spec], tone, side)
		_joints.append(q)
		_tone.append([q, tone])
	j.call(0, 1, Horde.SP2, "waist", 45.0)
	j.call(1, 2, Horde.NECK, "chest", 45.0)
	if rb[3]:
		var q := Ragdoll.tie(rb[2], xf[2], rb[3], xf[3], xf[3].origin, (R[Horde.HEAD] - R[Horde.NECK]).normalized(), J["neck"], 7.0)
		_joints.append(q)
		_tone.append([q, 7.0])
	for s in 2:
		var arm: int = [Horde.ARM_L, Horde.ARM_R][s]
		var th: int = [Horde.THIGH_L, Horde.THIGH_R][s]
		var up: int = [4, 6][s]
		var le: int = [8, 10][s]
		j.call(0, le, th + 1, ["hipL", "hipR"][s], 34.0)
		j.call(le, le + 1, th + 2, "knee", 22.0)
		var t := (R[arm + 1] - R[arm]).normalized()
		j.call(2, up, arm + 1, "shoulder", 10.0, asin(clampf(-t.y, -1.0, 1.0)))
		j.call(up, up + 1, arm + 2, "elbow", 6.0)

static func _shapes(i: int, R: PackedVector3Array, tall: float, lost: int) -> Array:
	match i:
		0: return [[R[Horde.THIGH_L], R[Horde.THIGH_R], 0.115], [R[Horde.HIP], R[Horde.SP1], 0.125]]
		1: return [[R[Horde.SP1], R[Horde.SP2], 0.12]]
		2: return [[R[Horde.SP2], R[Horde.NECK] - Vector3(0, 0.05, 0), 0.135], [R[Horde.ARM_L] * Vector3(0.8, 1, 1), R[Horde.ARM_R] * Vector3(0.8, 1, 1), 0.07]]
		3: return [[R[Horde.HEAD] + Vector3(0, 0.08, 0.02), R[Horde.HEAD] + Vector3(0, 0.08, 0.02), 0.105]]
		4: return [[R[Horde.ARM_L], R[Horde.ARM_L].lerp(R[Horde.FORE_L], 0.45 if lost & 1 << 2 else 1.0), 0.048]]
		5: return [[R[Horde.FORE_L], R[Horde.HAND_L] if lost & 1 << 3 else R[Horde.TIP_L], 0.04]]
		6: return [[R[Horde.ARM_R], R[Horde.ARM_R].lerp(R[Horde.FORE_R], 0.45 if lost & 1 << 4 else 1.0), 0.048]]
		7: return [[R[Horde.FORE_R], R[Horde.HAND_R] if lost & 1 << 5 else R[Horde.TIP_R], 0.04]]
		8: return [[R[Horde.THIGH_L], R[Horde.THIGH_L].lerp(R[Horde.CALF_L], 0.6 if lost & 1 << 6 else 1.0), 0.075]]
		10: return [[R[Horde.THIGH_R], R[Horde.THIGH_R].lerp(R[Horde.CALF_R], 0.6 if lost & 1 << 8 else 1.0), 0.075]]
	var c := Horde.CALF_L if i == 9 else Horde.CALF_R
	var o := [[R[c], R[c + 1], 0.055]]
	if not lost & (1 << 7 if i == 9 else 1 << 9):
		o.append([R[c + 1] + Vector3(0, -0.045, -0.03), R[c + 2] + Vector3(0, 0.0, 0.05), 0.035])
	return o

## The bones, seen from `from`: true while anything of him still moves.
func pose(dt: float, h: Horde, row: int, from: Vector3) -> bool:
	age += dt
	if age < 1.0:
		var k := clampf(1.0 - age / 0.6, 0.0, 1.0)
		k = 0.04 + 0.96 * k * k
		for e in _tone:
			for ax in 3:
				PhysicsServer3D.generic_6dof_joint_set_param(e[0], ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_FORCE_LIMIT, e[1] * k)
	var moves := false
	var at: Array[Transform3D] = []
	for r in rb:
		if r == null:
			at.append(Transform3D.IDENTITY)
			continue
		moves = moves or not r.sleeping
		var t := r.get_global_transform_interpolated()
		t.origin -= from
		at.append(t)
	still = 0.0 if moves else still + dt
	if moves or still < 0.1:
		for b in Horde.BONES:
			h.put_bone(row, b, at[OF[b]] * _keep[b])
	return moves

## Where each bone is now, in the world.
func bones() -> Array:
	var o := []
	for b in Horde.BONES:
		o.append(rb[OF[b]].global_transform * _keep[b] if rb[OF[b]] else rb[2].global_transform * _keep[b])
	return o

func where() -> Vector3:
	return rb[0].get_global_transform_interpolated().origin if rb.size() > 0 else Vector3.ZERO

func hit(point: Vector3, j: Vector3) -> void:
	var best: RigidBody3D = null
	var bd := INF
	for r in rb:
		if r and r.global_position.distance_squared_to(point) < bd:
			bd = r.global_position.distance_squared_to(point)
			best = r
	if best:
		best.sleeping = false
		best.apply_impulse(j, point - best.global_position)

func dispose() -> void:
	for j in _joints:
		PhysicsServer3D.free_rid(j)
	_joints.clear()
	_tone.clear()
	for r in rb:
		if r:
			r.queue_free()
	rb.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for j in _joints:
			PhysicsServer3D.free_rid(j)
