class_name Bullets
extends Node3D
## Rounds as what they are: a mass at a speed, slowed by the air and pulled down by its
## weight, stepped along its way and tested against the yard, the loose things, the lamps,
## the soldiers' zones and the player. Thin steel lets a rifle round through, slowed and
## tumbling; a glancing one whines off. A tracer is seen where the round is.

static var I: Bullets

# muzzle speed (m/s), mass (kg), speed lost to the air per metre
const CAL := {"5.56": [900.0, 0.0040, 0.00105], "5.45": [900.0, 0.0034, 0.00100], "7.62": [790.0, 0.0088, 0.00085], ".50": [880.0, 0.0420, 0.00042],
	"9": [375.0, 0.0075, 0.0019], ".45": [265.0, 0.0149, 0.0014], "50": [440.0, 0.0194, 0.0021], "12": [400.0, 0.0035, 0.0075]}
const G := 9.81

class Round:
	var past := [] # (whom it has gone through)
	var p: Vector3
	var v: Vector3
	var v0 := 900.0
	var mass := 0.004
	var drag := 0.001
	var gone := 0.0 # metres flown
	var far := 160.0
	var owner: Node3D # null: the player
	var def := {}
	var dmg := [30.0, 90.0, 20.0]
	var keep := 1.0 # of its damage, after what it went through
	var pierced := false
	var pellet := 0
	var tracer := 0.0 # brightness
	var show_from: Vector3 # where the muzzle is drawn
	var near_told := false
	var hits := 0
	var skip: Array[RID] = []

var game: Node
var lamps: Lamps
var live: Array[Round] = []

func _ready() -> void:
	I = self

## The rise a sight gives the barrel, so the round crosses the line of sight at `zero` metres.
static func holdover(def: Dictionary, zero: float) -> float:
	var v: float = def.get("speed", CAL.get(def["caliber"], CAL["5.56"])[0])
	return 0.5 * G * zero / (v * v)

func shoot(p: Vector3, dir: Vector3, def: Dictionary, owner: Node3D, muzzle: Vector3, tracer := 0.0, pellet := 0, vel := Vector3.ZERO) -> Round:
	var c: Array = CAL.get(def.get("caliber", "5.56"), CAL["5.56"])
	var r := Round.new()
	r.p = p
	r.v0 = def.get("speed", c[0])
	r.v = dir * r.v0 + vel
	r.mass = c[1]
	r.drag = c[2]
	r.far = maxf(float(def.get("range", 160.0)) * 1.6, 120.0)
	r.owner = owner
	r.def = def
	r.dmg = def.get("dmg", r.dmg)
	r.pellet = pellet
	r.tracer = tracer
	r.show_from = muzzle
	live.append(r)
	_step(r, 1.0 / 60.0)
	return r

func clear() -> void:
	live.clear()

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	for i in range(live.size() - 1, -1, -1):
		var r := live[i]
		if r.far > 0.0:
			_step(r, dt)
		if r.tracer > 0.0:
			_show(r)
		if r.far <= 0.0:
			live.remove_at(i)

func _show(r: Round) -> void:
	# it leaves the muzzle as drawn and joins its true way over the first twenty metres
	var d := r.v.normalized()
	var u := clampf(r.gone / 22.0, 0.0, 1.0)
	var len := minf(r.gone, 7.0)
	var head := r.p
	var tail := head - d * len
	if u < 1.0:
		var start := r.show_from
		head = start.lerp(r.p, clampf(r.gone / 6.0, 0.15, 1.0))
		tail = start.lerp(tail, clampf((r.gone - len) / 22.0, 0.0, 1.0))
	var c := Vector3(1.0, 0.34, 0.1) if r.owner else Vector3(1.0, 0.24, 0.12)
	Fx.I.streak(head, head - tail, 0.011, c, 9.0 * r.tracer)

func _step(r: Round, dt: float) -> void:
	var left := dt
	var guard := 0
	while left > 1e-5 and r.far > 0.0 and guard < 6:
		guard += 1
		var sp := r.v.length()
		if sp < 60.0:
			r.far = 0.0
			return
		var d := r.v / sp
		var L := minf(sp * left, maxf(r.far - r.gone, 0.01))
		var hit := _first(r, d, L)
		var t: float = hit.get("t", L)
		if r.owner:
			_near(r, d, t)
		r.p += d * t
		r.gone += t
		var spent := t / sp
		left -= maxf(spent, 1e-5)
		r.v *= exp(-r.drag * t)
		r.v.y -= G * spent
		if hit.is_empty():
			if r.gone >= r.far or r.p.y < -4.0:
				r.far = 0.0
			return
		_land(r, d, hit)

## What the round meets first in the next L metres.
func _first(r: Round, d: Vector3, L: float) -> Dictionary:
	var out := {}
	var best := L
	var q := PhysicsRayQueryParameters3D.create(r.p, r.p + d * L, Phys.SOLID | Phys.LOOSE, r.skip)
	var w := get_world_3d().direct_space_state.intersect_ray(q)
	if not w.is_empty():
		best = r.p.distance_to(w["position"])
		out = {"t": best, "kind": "thing", "w": w}
	if lamps and r.owner == null and r.p.y + d.y * L > 30.0:
		var la := lamps.raycast(r.p, d, best)
		if la.size() > 0:
			best = la[1]
			out = {"t": best, "kind": "lamp", "head": la[0]}
	for e in game.enemies:
		if not e.alive or e == r.owner or e in r.past:
			continue
		var c: Vector3 = e.global_position + Vector3(0, 0.95, 0) - r.p
		var along := c.dot(d)
		if along < -1.3 or along > best + 1.3 or c.length_squared() - along * along > 1.6:
			continue
		var h: Dictionary = e.body.hit_test(r.p, d, best)
		if not h.is_empty():
			best = h["t"]
			out = {"t": best, "kind": "soldier", "e": e, "h": h}
	if r.owner and not game.dead:
		var b: Array = game.player.hit_body()
		var t := Soldier.ray_capsule(r.p, d, b[0], b[1], b[2])
		if t >= 0.0 and t < best:
			out = {"t": t, "kind": "player"}
	return out

## A round of his passing close to the player's head.
func _near(r: Round, d: Vector3, t: float) -> void:
	if r.near_told:
		return
	var eye: Vector3 = game.player.eye()
	var c := eye - r.p
	var along := c.dot(d)
	if along < 0.0 or along > t:
		return
	var off := sqrt(maxf(0.0, c.length_squared() - along * along))
	if off < 1.9:
		r.near_told = true
		game.near_miss(r.p + d * along, off)

func _push(r: Round) -> float:
	# momentum, and what the gas and the wound's work add to it in the game's scale
	return (14.0 + 12.0 * float(r.def.get("recoil", 1.0))) / sqrt(float(r.def.get("pellets", 1))) * r.keep

func _land(r: Round, d: Vector3, hit: Dictionary) -> void:
	var p := r.p
	match hit["kind"]:
		"player":
			game.hit_player(r, d)
			r.far = 0.0
		"lamp":
			game.lamp_hit(hit["head"], p)
			r.far = 0.0
		"soldier":
			if r.owner == null:
				game.hit_soldier(hit["e"], hit["h"], r, d)
				# (the dead wear nothing that stops a rifle's round: it goes on, slower, into whoever is behind)
				if game.undead and r.past.size() < 3 and r.pellet == 0 and 0.5 * r.mass * r.v.length_squared() > 1100.0 and (hit["e"] as Zombie).type != "boss":
					r.past.append(hit["e"])
					r.keep *= 0.62
					r.v *= 0.78
					r.p += d * 0.05
					return
			else:
				Fx.I.impact(p, -d, "body", d)
			r.far = 0.0
		"thing":
			_thing(r, d, hit["w"])

func _loud(r: Round) -> bool:
	return r.pellet < 2

func _thing(r: Round, d: Vector3, w: Dictionary) -> void:
	var p := r.p
	var n: Vector3 = w["normal"]
	var c: Object = w["collider"]
	var close := p.distance_to(game.player.eye()) < 60.0
	if c is RigidBody3D:
		var b := c as RigidBody3D
		var kind: String = b.get_meta("hit", "body")
		b.sleeping = false
		var push := _push(r)
		if b.has_meta("ragdoll"):
			push *= 0.6
		elif b.has_meta("door"):
			push *= 1.4
		elif b.has_meta("prop"):
			push *= 0.22
		else:
			push *= 0.08 + 0.04 * b.mass
		b.apply_impulse(d * push, p - b.global_position)
		if game.undead and r.owner == null and b.has_meta("zombie"):
			game.undead.hit_body(b, r, d, p)
		if close:
			Fx.I.impact(p, n if kind != "body" else -d, kind, d, 1.0, false)
		if _loud(r):
			Sfx.at({"metal": "impact_metal", "body": "impact_body", "wood": "impact_ground", "plastic": "impact_ground"}.get(kind, "impact_metal"), p, -2.0, randf_range(0.92, 1.1), 5.0, 90.0)
		# thin things let it through, slowed
		if r.hits < 3 and r.mass / maxf(float(r.def.get("pellets", 1)), 1.0) > 0.0035 and kind != "body":
			r.hits += 1
			r.keep *= 0.7
			r.v *= 0.85
			r.skip = r.skip.duplicate()
			r.skip.append(w["rid"])
			r.p += d * 0.01
			return
		r.far = 0.0
		return
	var ground := n.y > 0.7 and p.y < 0.4
	var of := "ground" if ground else "metal"
	if game.site: # (each of its shapes knows what it is made of)
		var hit := w["collider"] as CollisionObject3D
		of = hit.shape_owner_get_owner(hit.shape_find_owner(w["shape"])).get_meta("of", "metal")
		if of == "earth":
			of = "ground"
		ground = of == "ground"
	var cosi := -d.dot(n)
	# a glancing round whines away
	if of != "glass" and of != "plastic" and cosi < (0.1 if ground else 0.24) and r.hits < 3 and randf() < 0.75:
		r.hits += 1
		if close:
			Fx.I.impact(p, n, of, d)
		r.v = (d.bounce(n) + Fx.rv(-0.07, 0.07)).normalized() * r.v.length() * randf_range(0.45, 0.65)
		r.keep *= 0.35
		r.p += n * 0.01
		r.tracer = maxf(r.tracer, 0.35)
		r.show_from = p
		if _loud(r):
			Sfx.at("ricochet", p, 0.0, randf_range(0.88, 1.12), 7.0, 120.0)
		return
	if close:
		Fx.I.impact(p, n, of, d)
	if _loud(r):
		Sfx.at("impact_ground" if ground else ("impact_wood" if of == "wood" else "impact_metal"), p, -1.0, randf_range(0.9, 1.1), 6.0, 90.0)
	if of == "glass" and r.hits < 6: # (a pane takes little from it)
		r.hits += 1
		r.keep *= 0.95
		r.v *= 0.97
		r.p = p + d * 0.02
		return
	if not ground and not r.pierced and (n.y < 0.5 or game.site) and game.pierces(w):
		# a box is two skins of thin steel with air between: through its width, not its length
		# (in a migrated map, only what is no thicker than a board, and out right behind it)
		var back: Dictionary = game.through(p, d, 0.06 / maxf(cosi, 0.3)) if game.site else Phys.ray(self, p + d * 3.4, p + d * 0.02, Phys.WORLD)
		if not back.is_empty() and (game.site or back["shape"] == w["shape"]) and float(r.def.get("pellets", 1)) < 2.0:
			var ex: Vector3 = back["position"]
			if close:
				Fx.I.impact(ex, back["normal"], of, d)
			r.pierced = true
			r.keep *= 0.55
			r.v *= 0.74
			r.v += Fx.rv(-1, 1) * 9.0
			r.gone += p.distance_to(ex)
			r.p = ex + d * (0.001 if game.site else 0.02)
			return
	r.far = 0.0
