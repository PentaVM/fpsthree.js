class_name Legs
extends RefCounted
## Two-bone leg IK that plays a Gait pose on a rig (character.js solveLeg): the ankle
## where the clip puts it, the knee toward the clip's, the foot and toes turned as they are.

var rig: Rig
var gait: Gait
var Lt := 0.0
var Lc := 0.0
var leg_u := 0.0 # hip joint to ankle, model units
var ankle_y := 0.0
var pelvis_off := Vector3.ZERO
var pp_q: Quaternion # the pelvis's parent, as it stands
var pp_inv: Transform3D
var parts := {}

static func _basis(d: Vector3, fwd: Vector3) -> Basis:
	var z := (fwd - d * fwd.dot(d)).normalized()
	return Basis(d.cross(z), d, z)

func _init(r: Rig) -> void:
	rig = r
	var B := r.B
	Lt = r.rest_p[B["calfL"]].distance_to(r.rest_p[B["thighL"]])
	Lc = r.rest_p[B["footL"]].distance_to(r.rest_p[B["calfL"]])
	leg_u = Lt + Lc
	ankle_y = (r.rest_p[B["footL"]].y + r.rest_p[B["footR"]].y) / 2.0
	pelvis_off = (r.rest_p[B["thighL"]] + r.rest_p[B["thighR"]]) * 0.5 - r.rest_p[B["hip"]]
	gait = Gait.new(leg_u * r.unit)
	var pm := r.parent_rest(B["hip"])
	pp_q = pm.basis.get_rotation_quaternion()
	pp_inv = pm.affine_inverse()
	for s in ["L", "R"]:
		var T: int = B["thigh" + s]
		var C: int = B["calf" + s]
		var F: int = B["foot" + s]
		var d1 := (r.rest_p[C] - r.rest_p[T]).normalized()
		var d2 := (r.rest_p[F] - r.rest_p[C]).normalized()
		parts[s] = {"T": T, "C": C, "F": F, "toe": B.get("toe" + s, -1),
			"f1": _basis(d1, Vector3(0, 0, 1)).inverse(), "f2": _basis(d2, Vector3(0, 0, 1)).inverse(),
			"off": r.rest_p[T] - r.rest_p[B["hip"]],
			# (a rig may hang each on a bone of its own between it and the last: that one's turn over it)
			"tT": _between(B["hip"], T), "tC": _between(T, C), "tF": _between(C, F)}

func _between(a: int, b: int) -> Quaternion:
	return (rig.rest_w[a].inverse() * rig.rest_w[rig.parent[b]]).normalized()

## The hips and both legs set from a pose; returns the pelvis's turn [over its rest, in the model's frame].
func apply(P: Gait.Pose) -> Array:
	var hip: int = rig.B["hip"]
	var pelvis_w := P.hq * rig.rest_w[hip]
	var pos := Vector3(P.hip.x * leg_u, ankle_y + P.hip.y * leg_u, P.hip.z * leg_u) - P.hq * pelvis_off
	rig.set_w(hip, pelvis_w, pp_q)
	rig.skel.set_bone_pose_position(hip, pp_inv * pos)
	_leg("L", P.L, P.hq, pelvis_w, pos)
	_leg("R", P.R, P.hq, pelvis_w, pos)
	return [P.hq, pelvis_w]

func _leg(s: String, o: Gait.Foot, pq: Quaternion, pw: Quaternion, pos: Vector3) -> void:
	var g: Dictionary = parts[s]
	var tp: Vector3 = pq * g["off"] + pos
	var ap := Vector3(o.a.x * leg_u, ankle_y + o.a.y * leg_u, o.a.z * leg_u)
	var u := ap - tp
	var d := u.length()
	u /= maxf(d, 1e-6)
	d = clampf(d, absf(Lt - Lc) + leg_u * 0.015, leg_u * 0.9995)
	var a := (Lt * Lt - Lc * Lc + d * d) / (2.0 * d)
	var h := sqrt(maxf(Lt * Lt - a * a, 0.0))
	var pv := o.p - u * o.p.dot(u)
	pv = Vector3(0, 0, 1) if pv.length_squared() < 1e-8 else pv.normalized()
	var kp := tp + u * a + pv * h
	ap = tp + u * d
	var qt: Quaternion = (_basis((kp - tp).normalized(), pv) * g["f1"]).get_rotation_quaternion() * rig.rest_w[g["T"]]
	rig.set_w(g["T"], qt, pw * g["tT"])
	var qk: Quaternion = (_basis((ap - kp).normalized(), pv) * g["f2"]).get_rotation_quaternion() * rig.rest_w[g["C"]]
	rig.set_w(g["C"], qk, qt * g["tC"])
	var qf: Quaternion = o.f * rig.rest_w[g["F"]]
	rig.set_w(g["F"], qf, qk * g["tF"])
	if g["toe"] >= 0:
		var side := o.f * Vector3.RIGHT
		rig.set_w(g["toe"], Quaternion(side, o.b) * o.f * rig.rest_w[g["toe"]], qf)

static func blend(P: Gait.Pose, Q: Gait.Pose, k: float) -> void:
	P.hip = P.hip.lerp(Q.hip, k)
	P.hq = P.hq.normalized().slerp(Q.hq.normalized(), k)
	for e in [[P.L, Q.L], [P.R, Q.R]]:
		e[0].a = e[0].a.lerp(e[1].a, k)
		e[0].f = e[0].f.normalized().slerp(e[1].f.normalized(), k)
		e[0].b += (e[1].b - e[0].b) * k
		e[0].p = e[0].p.lerp(e[1].p, k).normalized()
