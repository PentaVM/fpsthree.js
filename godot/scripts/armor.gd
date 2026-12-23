class_name Armor
extends RefCounted
## A soldier's helmet and plates (the web game's armor.js): what they stop, what gets
## through, the plate that gives way after two rifle rounds, the helmet knocked off.

const CLASS := {"9": "pistol", ".45": "pistol", "12": "shot", "50": "magnum", "5.56": "rifle", "5.45": "rifle", "7.62": "heavy", ".50": "anti"}
# helmet: chance through, damage kept; plate: wear a stopped round does, damage kept once it is broken
const HELMET := {"pistol": [0.0, 0.0], "shot": [0.0, 0.0], "magnum": [0.35, 0.7], "rifle": [1.0, 0.85], "heavy": [1.0, 0.9], "anti": [1.0, 1.0]}
const PLATE := {"pistol": [0.1, 0.6], "shot": [0.04, 0.0], "magnum": [0.3, 0.7], "rifle": [1.0, 0.8], "heavy": [1.5, 0.85], "anti": [9.0, 1.0]}
const BLUNT := {"pistol": 0.1, "shot": 0.1, "magnum": 0.18, "rifle": 0.25, "heavy": 0.3, "anti": 0.4}
const PLATE_LIFE := 2.0
const KNOCK := {"pistol": [0.12, 0.0], "shot": [0.05, 0.0], "magnum": [0.3, 0.4], "rifle": [0.0, 0.35], "heavy": [0.0, 0.45], "anti": [0.0, 0.9]}

var helmet := true
var plates := [0.0, 0.0]

static func cls(caliber: String) -> String:
	return CLASS.get(caliber, "rifle")

## A round on him. part: the zone's capsule; normal: out from the zone where it hit; fwd: his facing.
## Returns {} where he is bare, or { kind, stopped, keep, knock (the helmet flies), cracked }.
func take(part: String, normal: Vector3, fwd: Vector3, caliber: String) -> Dictionary:
	var c := cls(caliber)
	if part == "head":
		if not helmet:
			return {}
		if (normal.dot(fwd) > 0.45 and normal.y < 0.3) or normal.y < -0.3:
			return {} # the face and the jaw are open
		var stopped: bool = randf() >= HELMET[c][0]
		var knock: bool = randf() < KNOCK[c][0 if stopped else 1]
		if knock:
			helmet = false
		return {"kind": "helmet", "stopped": stopped, "keep": BLUNT[c] if stopped else HELMET[c][1], "knock": knock}
	if part == "chest":
		var f := normal.x * fwd.x + normal.z * fwd.z
		if absf(f) < 0.5:
			return {}
		var i := 0 if f > 0.0 else 1
		if plates[i] >= PLATE_LIFE:
			if PLATE[c][1] > 0.0:
				return {"kind": "plate", "stopped": false, "keep": PLATE[c][1], "broken": true}
			return {"kind": "plate", "stopped": true, "keep": BLUNT[c], "broken": true}
		plates[i] += PLATE[c][0]
		if c == "anti":
			return {"kind": "plate", "stopped": false, "keep": 1.0, "cracked": true}
		return {"kind": "plate", "stopped": true, "keep": BLUNT[c], "cracked": plates[i] >= PLATE_LIFE}
	return {}
