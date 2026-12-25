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
var _l: Leg
var _r: Leg
var _hip := 0
# the pelvis's turn over its rest, and that turn whole, in the model's frame, as apply left them
var hq := Quaternion.IDENTITY
var hw := Quaternion.IDENTITY

class Leg:
	var T := 0
	var C := 0
	var F := 0
	var toe := -1
	var f1: Basis
	var f2: Basis
	var off: Vector3
	# (a rig may hang each on a bone of its own between it and the last: that one's turn over it)
	var tT: Quaternion
	var tC: Quaternion
	var tF: Quaternion
	var rT: Quaternion # their turns at rest
	var rC: Quaternion
	var rF: Quaternion
	var rtoe: Quaternion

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
	_hip = B["hip"]
	_l = _made("L")
	_r = _made("R")

func _made(s: String) -> Leg:
	var r := rig
	var g := Leg.new()
	g.T = r.B["thigh" + s]
	g.C = r.B["calf" + s]
	g.F = r.B["foot" + s]
	g.toe = r.B.get("toe" + s, -1)
	g.f1 = _basis((r.rest_p[g.C] - r.rest_p[g.T]).normalized(), Vector3(0, 0, 1)).inverse()
	g.f2 = _basis((r.rest_p[g.F] - r.rest_p[g.C]).normalized(), Vector3(0, 0, 1)).inverse()
	g.off = r.rest_p[g.T] - r.rest_p[_hip]
	g.tT = _between(_hip, g.T)
	g.tC = _between(g.T, g.C)
	g.tF = _between(g.C, g.F)
	g.rT = r.rest_w[g.T]
	g.rC = r.rest_w[g.C]
	g.rF = r.rest_w[g.F]
	if g.toe >= 0:
		g.rtoe = r.rest_w[g.toe]
	return g

func _between(a: int, b: int) -> Quaternion:
	return (rig.rest_w[a].inverse() * rig.rest_w[rig.parent[b]]).normalized()

## The hips and both legs set from a pose; leaves the pelvis's turn in hq and hw.
func apply(P: Gait.Pose) -> void:
	hq = P.hq
	hw = hq * rig.rest_w[_hip]
	var pos := Vector3(P.hip.x * leg_u, ankle_y + P.hip.y * leg_u, P.hip.z * leg_u) - hq * pelvis_off
	rig.set_w(_hip, hw, pp_q)
	rig.skel.set_bone_pose_position(_hip, pp_inv * pos)
	_leg(_l, P.L, hq, hw, pos)
	_leg(_r, P.R, hq, hw, pos)

func _leg(g: Leg, o: Gait.Foot, pq: Quaternion, pw: Quaternion, pos: Vector3) -> void:
	var tp := pq * g.off + pos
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
	var qt := (_basis((kp - tp).normalized(), pv) * g.f1).get_rotation_quaternion() * g.rT
	rig.set_w(g.T, qt, pw * g.tT)
	var qk := (_basis((ap - kp).normalized(), pv) * g.f2).get_rotation_quaternion() * g.rC
	rig.set_w(g.C, qk, qt * g.tC)
	var qf := o.f * g.rF
	rig.set_w(g.F, qf, qk * g.tF)
	if g.toe >= 0:
		var side := o.f * Vector3.RIGHT
		rig.set_w(g.toe, Quaternion(side, o.b) * o.f * g.rtoe, qf)

static func blend(P: Gait.Pose, Q: Gait.Pose, k: float) -> void:
	P.hip = P.hip.lerp(Q.hip, k)
	P.hq = P.hq.normalized().slerp(Q.hq.normalized(), k)
	for e in [[P.L, Q.L], [P.R, Q.R]]:
		e[0].a = e[0].a.lerp(e[1].a, k)
		e[0].f = e[0].f.normalized().slerp(e[1].f.normalized(), k)
		e[0].b += (e[1].b - e[0].b) * k
		e[0].p = e[0].p.lerp(e[1].p, k).normalized()
