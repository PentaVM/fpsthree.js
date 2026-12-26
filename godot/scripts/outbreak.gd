class_name Outbreak
extends Node3D
## The dead in rounds: they come in by what is boarded up, each round more of them and tougher; what is hit and
## killed pays, and money opens gates, buys guns off the walls and cartridges out of a chest. Every fifth round
## one comes that is worth ten.

const MOST := 40 # at once
const START := 500
const PRICE := {"g18": 500, "m9": 500, "deagle": 1100, "b93r": 800, "tti": 750, "p2011": 900, "uzi": 900, "mp5": 1000, "ump45": 1150, "vector": 1500, "evo": 1200,
	"rem31": 900, "maverick": 950, "r870": 1100, "m1014": 1700, "m16a2": 1200, "ak47": 1600, "rifle1": 1700, "ar15": 1700, "m4a1": 1600, "l119a2": 1800, "urgi": 1900, "ak105": 1700,
	"scarl": 1800, "g36c": 1600, "g36k": 1700, "l85a2": 1600, "aug": 1700, "sig556": 1650, "m14": 1900, "svd": 2200, "sr25": 2300, "m82": 3500}

## lines: wire from one place to another, and what is let into it: ["b", metres along, zone it lets into, zone behind (-1: none)] or
## ["g", metres along, cost, [zones], name]. guns: [id, near, the way to the wall].
const YARD := {
	"start": 0, "at": [31.0, 0.0, -5.5, 1.57],
	"lines": [
		[Vector2(6.35, -12.0), Vector2(6.35, -0.4), [["b", 4.9, 0, 1], ["g", 8.8, 750, [0, 1], "la calle central"]]],
		[Vector2(44.05, -12.0), Vector2(44.05, -0.4), [["b", 1.9, 0, 6], ["b", 5.2, 0, 6], ["g", 8.8, 750, [0, 6], "la calle este"]]],
		[Vector2(82.25, -12.0), Vector2(82.25, -0.4), [["b", 3.0, 6, -1], ["b", 8.4, 6, -1]]],
		[Vector2(6.35, 15.6), Vector2(6.35, 27.0), [["b", 2.6, 2, 1], ["g", 7.0, 1000, [1, 2], "la calle sur"]]],
		[Vector2(82.25, 15.6), Vector2(82.25, 27.0), [["b", 3.2, 2, -1], ["b", 8.2, 2, -1]]],
		[Vector2(-6.15, -28.0), Vector2(6.15, -28.0), [["b", 2.4, 1, 5], ["g", 6.15, 1500, [1, 5], "el muelle"], ["b", 9.9, 1, 5]]],
		[Vector2(-6.15, 43.0), Vector2(6.15, 43.0), [["b", 3.2, 1, -1], ["b", 9.1, 1, -1]]],
		[Vector2(-6.35, -12.0), Vector2(-6.35, -0.4), [["b", 3.0, 1, 3], ["g", 7.6, 1000, [1, 3], "la calle oeste"]]],
		[Vector2(-6.35, 15.6), Vector2(-6.35, 27.0), [["b", 2.6, 1, 4], ["g", 7.0, 1250, [1, 4], "la calle suroeste"]]],
		[Vector2(-82.25, -12.0), Vector2(-82.25, -0.4), [["b", 3.0, 3, -1], ["b", 8.4, 3, -1]]],
		[Vector2(-82.25, 15.6), Vector2(-82.25, 27.0), [["b", 3.2, 4, -1], ["b", 8.2, 4, -1]]],
		[Vector2(-82.25, -68.2), Vector2(-82.25, -28.0), [["b", 8.0, 5, -1], ["b", 20.0, 5, -1], ["b", 32.0, 5, -1]]],
		[Vector2(82.25, -68.2), Vector2(82.25, -28.0), [["b", 8.0, 5, -1], ["b", 20.0, 5, -1], ["b", 32.0, 5, -1]]],
	],
	"zones": {0: Rect2(6.35, -12, 37.7, 11.6), 6: Rect2(44.05, -12, 38.2, 11.6), 1: Rect2(-18.6, -28, 25, 71), 2: Rect2(6.35, 15.6, 75.9, 11.4), 3: Rect2(-82.25, -12, 75.9, 11.6), 4: Rect2(-82.25, 15.6, 75.9, 11.4), 5: Rect2(-82.25, -68, 164.5, 40)},
	"guns": [["mp5", Vector3(37, 0, -5), Vector3(0, 0, -1)], ["r870", Vector3(22, 0, -3), Vector3(0, 0, 1)], ["m16a2", Vector3(38, 0, -5), Vector3(0, 0, 1)],
		["deagle", Vector3(52, 0, -5), Vector3(0, 0, -1)], ["ak47", Vector3(64, 0, -5), Vector3(0, 0, 1)], ["evo", Vector3(75, 0, -5), Vector3(0, 0, -1)],
		["ump45", Vector3(-3, 0, 36), Vector3(-1, 0, 0)], ["m1014", Vector3(3, 0, 33), Vector3(1, 0, 0)], ["g36c", Vector3(3, 0, -20), Vector3(1, 0, 0)],
		["sig556", Vector3(40, 0, 20), Vector3(0, 0, 1)], ["l119a2", Vector3(60, 0, 20), Vector3(0, 0, -1)], ["vector", Vector3(15, 0, 20), Vector3(0, 0, 1)],
		["scarl", Vector3(-20, 0, -5), Vector3(0, 0, 1)], ["ak105", Vector3(-62, 0, -5), Vector3(0, 0, -1)], ["urgi", Vector3(-45, 0, 22), Vector3(0, 0, 1)], ["sr25", Vector3(-70, 0, 22), Vector3(0, 0, -1)],
		["m82", Vector3(-26, 0, -34), Vector3(0, 0, 1)], ["m14", Vector3(38, 0, -31), Vector3(0, 0, 1)]],
	"chest": [Vector3(5.88, 0, 8.0), -1.5708],
	"roofs": 0.2, # (how many of them throw themselves off the stacks)
}
## doorways: ["b"|"g", place, yaw (its -z away from the player's side), width, height, ...as above]
const HOSPITAL := {
	"start": 0, "at": [-9.0, -2.5, 25.5, 0.0],
	"doors": [
		["b", Vector3(-4.65, -2.6, 23.72), PI, 1.05, 2.05, 0, -1], ["b", Vector3(2.0, -2.6, 20.38), 0.0, 1.1, 2.05, 0, -1], ["b", Vector3(5.98, -2.6, 20.38), 0.0, 1.1, 2.05, 0, -1], ["b", Vector3(3.62, -2.6, 29.5), -PI / 2, 1.05, 2.05, 0, -1],
		["g", Vector3(9.28, -2.6, 21.95), -PI / 2, 1.0, 2.1, 750, [0, 1], "el pasillo este"],
		["g", Vector3(16.85, -2.6, 22.6), -PI / 2, 1.0, 2.1, 1000, [1, 2], "el ala sur"],
		["b", Vector3(21.55, -2.6, 23.72), PI, 1.05, 2.05, 2, -1],
		["g", Vector3(26.2, -2.6, 19.5), 0.0, 1.15, 2.1, 1250, [2, 3], "la escalera"],
		["g", Vector3(26.1, 1.3, 19.6), PI, 1.1, 2.1, 1500, [3, 4], "la planta alta"],
		["b", Vector3(24.45, 1.3, 28.4), PI / 2, 1.05, 2.05, 4, -1],
		["g", Vector3(16.9, 1.3, 22.6), PI / 2, 1.0, 2.1, 1750, [4, 5], "las habitaciones"],
		["b", Vector3(-11.4, 1.3, 23.72), PI, 1.05, 2.05, 5, -1], ["b", Vector3(-4.6, 1.3, 23.72), PI, 1.05, 2.05, 5, -1], ["b", Vector3(2.0, 1.3, 20.38), 0.0, 1.1, 2.05, 5, -1], ["b", Vector3(5.98, 1.3, 20.38), 0.0, 1.1, 2.05, 5, -1],
		["b", Vector3(6.7, 1.3, 23.72), PI, 1.1, 2.05, 5, -1],
	],
	"guns": [["mp5", Vector3(-10, -2.5, 27), Vector3(-1, 0, 0)], ["r870", Vector3(-0.6, -2.5, 22.2), Vector3(0, 0, 1)], ["m16a2", Vector3(7.6, -2.5, 22.2), Vector3(0, 0, 1)], ["evo", Vector3(13, -2.5, 22.4), Vector3(0, 0, 1)],
		["l119a2", Vector3(20, -2.5, 22), Vector3(0, 0, -1)], ["m1014", Vector3(26, -2.5, 29), Vector3(-1, 0, 0)], ["ak47", Vector3(26, -2.5, 16.5), Vector3(-1, 0, 0)],
		["vector", Vector3(26, 1.4, 29.5), Vector3(1, 0, 0)], ["scarl", Vector3(21, 1.4, 22), Vector3(0, 0, -1)], ["urgi", Vector3(13, 1.4, 22.4), Vector3(0, 0, 1)], ["sr25", Vector3(-2, 1.4, 22.2), Vector3(0, 0, 1)], ["m82", Vector3(2, 1.4, 27), Vector3(-1, 0, 0)]],
	"chest": [Vector3(26.0, -2.6, 32.6), PI],
}
## The house in the wood: they come from among the trees, in by its doors and its broken windows.
const FOREST := {
	"start": 0, "at": [-90.0, 10.0, 3.6, -1.57], "wood": [11.0, 24.0],
	"doors": [
		["b", Vector3(-86.82, 10.0, 1.48), -PI / 2, 1.05, 2.1, 0, -2],
		["b", Vector3(-86.75, 10.0, 5.995), -PI / 2, 1.76, 2.1, 0, -2, 0.84], ["b", Vector3(-86.75, 10.0, -1.0), -PI / 2, 0.84, 2.1, 0, -2, 0.84],
		["g", Vector3(-88.26, 10.0, -2.98), 0.0, 2.0, 2.15, 750, [0, 1], "el ala norte"],
		["g", Vector3(-93.74, 10.0, 4.5), PI / 2, 2.0, 2.15, 750, [0, 2], "el comedor"],
		["g", Vector3(-89.95, 10.0, 0.75), -PI / 2, 1.05, 2.1, 1000, [0, 3], "la planta alta"], ["g", Vector3(-98.2, 10.0, -6.62), 0.0, 1.15, 2.1, 1000, [1, 3], "la planta alta"],
		["b", Vector3(-86.75, 10.0, -4.5), -PI / 2, 1.8, 2.1, 1, -2, 0.84], ["b", Vector3(-92.765, 10.0, -15.03), 0.0, 1.76, 2.1, 1, -2, 0.84],
		["b", Vector3(-86.70, 10.0, -10.5), -PI / 2, 1.05, 2.1, 1, -1],
		["g", Vector3(-93.69, 10.0, -4.5), PI / 2, 1.05, 2.1, 1250, [1, 5], "el sótano"],
		["g", Vector3(-97.25, 10.0, -3.0), 0.0, 1.05, 2.1, 750, [1, 2], "el comedor"],
		["b", Vector3(-95.70, 10.0, -1.48), PI / 2, 1.05, 2.1, 1, 2],
		["b", Vector3(-100.28, 10.0, -2.94), 0.0, 1.05, 2.1, 2, -2], ["b", Vector3(-98.79, 10.0, 4.5), PI / 2, 0.84, 2.1, 2, -2, 0.84],
		["b", Vector3(-88.26, 13.0, 3.05), PI, 1.05, 2.1, 3, -1], ["b", Vector3(-90.77, 13.0, -1.5), -PI / 2, 1.05, 2.1, 3, -1],
		["b", Vector3(-88.27, 13.0, -9.01), 0.0, 1.05, 2.1, 3, -1], ["b", Vector3(-93.26, 13.0, -9.01), 0.0, 1.05, 2.1, 3, -1],
	],
	"guns": [["mp5", Vector3(-91.2, 10, 2.6), Vector3(-1, 0, 0)], ["r870", Vector3(-89.35, 10, -1.6), Vector3(1, 0, 0), "stand"], ["m16a2", Vector3(-87.2, 10, 3.0), Vector3(-1, 0, 0), "stand"],
		["ak47", Vector3(-88.8, 10, -5.0), Vector3(-1, 0, 0)], ["evo", Vector3(-95.0, 10, -12.4), Vector3(1, 0, 0), "stand"], ["m1014", Vector3(-98.3, 10, -5.9), Vector3(1, 0, 0), "stand"],
		["l119a2", Vector3(-94.4, 10, 7.2), Vector3(-1, 0, 0), "stand"], ["ump45", Vector3(-98.8, 10, -2.2), Vector3(0, 0, -1)],
		["urgi", Vector3(-94.8, 13, 1.0), Vector3(-1, 0, 0)], ["scarl", Vector3(-93.6, 13, -8.2), Vector3(0, 0, 1)], ["sr25", Vector3(-96.0, 13, 6.2), Vector3(-1, 0, 0)], ["sig556", Vector3(-92.8, 13, -4.2), Vector3(-1, 0, 0)], ["deagle", Vector3(-96.0, 13, 3.9), Vector3(0, 0, -1)],
		["m82", Vector3(-92.8, 7, -3.0), Vector3(0, 0, -1)], ["ak105", Vector3(-96.0, 7, -5.8), Vector3(-1, 0, 0)], ["m14", Vector3(-96.0, 7, -0.9), Vector3(0, 0, 1)]],
	"chest": [Vector3(-87.25, 10.0, -2.1), -PI / 2],
}
const LAYOUT := {"puerto": YARD, "hospital": HOSPITAL, "forest": FOREST}

static func has(place: String) -> bool:
	return LAYOUT.has(place) and Horde.has("docker")

var game: Game
var player: Player
var hud: Hud
var horde: Horde
var plan := {}
var zombies: Array = []
var boards: Array = []
var gates: Array = []
var racks: Array = []
var chest: Barrier.Chest
var vests: Barrier.Vests
var free := Rules.open_mode() # all the map his from the start: no boards, no gates, nothing to buy
var _paid := 0
var zones := {} # those the player can be in
var level := 0
var money := START
var between := 6.0
var left := 0 # still to come this round
var boss_due := 0
var spawn_t := 0.0
var pops: Array = [] # [what it paid, how long ago, where on the screen]
var boss: Zombie = null
var near_use := {} # what F does now
var _asks := 0
var _frame := 0
var _mended := 0
var _pieces: Array = []
var _rubbish: Array = []
var _blocks: Array[AnimatableBody3D] = []
var _voice_at := 0.0
var _told_ammo := -9.0

func setup(g: Game) -> void:
	game = g
	player = g.player
	hud = g.hud
	plan = LAYOUT[Settings.place()]
	horde = Horde.new()
	horde.name = "Horde"
	add_child(horde)
	for i in MOST + 24:
		var z := Zombie.new()
		z.name = "Z%d" % i
		horde.add_child(z)
		z.setup(horde, self, g)
		z.position.y = -60.0
		zombies.append(z)
	for i in 14:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 0
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var c := CapsuleShape3D.new()
		c.radius = 0.27
		c.height = 1.7
		cs.shape = c
		cs.position.y = 0.87
		b.add_child(cs)
		horde.add_child(b)
		Phys.placed(b)
		b.position.y = -70.0
		_blocks.append(b)
	if free:
		restart()
		return
	for l: Array in plan.get("lines", []):
		_line(l)
	for d: Array in plan.get("doors", []):
		_door(d)
	if g.site and not gates.is_empty():
		var cut := g.site.gates(gates.map(func(q: Barrier.Gate) -> Array: return [q.at, q.basis.z, q.wide * 0.5]))
		for i in gates.size():
			gates[i].set_meta("strip", cut[i])
	for n: Array in plan.get("guns", []):
		_rack(n)
	var c: Array = plan["chest"]
	chest = Barrier.Chest.new()
	add_child(chest)
	chest.make(g.site.floor_at(c[0]) if g.site else c[0], c[1])
	# (the plates beside it, on the side where there is room)
	var along := Vector3(cos(c[1]), 0, -sin(c[1]))
	var ahead := Vector3(sin(c[1]), 0, cos(c[1]))
	for q: Vector3 in [along * 1.0, along * -1.0, along * 1.35, along * -1.35, along * 1.0 + ahead * 0.7, along * -1.0 + ahead * 0.7]:
		var o := chest.position + q
		var h := Phys.ray(self, o + Vector3(0, 1.2, 0), o - Vector3(0, 0.6, 0), Phys.WORLD)
		if h.is_empty() or absf(h["position"].y - chest.position.y) > 0.12 or not Phys.ray(self, chest.position + Vector3(0, 0.8, 0), o + q.normalized() * 0.33 + Vector3(0, 0.8, 0), Phys.WORLD).is_empty():
			continue
		vests = Barrier.Vests.new()
		add_child(vests)
		vests.make(h["position"], c[1])
		break
	var s: Array = plan["at"]
	var p := Vector3(s[0], s[1], s[2])
	g.world.spawn = {"pos": g.site.floor_at(p) if g.site else p, "yaw": s[3]}
	if g.site:
		chest.at = chest.position
	restart()

# ------------------------------------------------------------------- what is built
func _line(l: Array) -> void:
	var a: Vector2 = l[0]
	var b: Vector2 = l[1]
	var d := (b - a).normalized()
	var L := a.distance_to(b)
	var yaw := atan2(-d.y, d.x) # (its +x along the line)
	var from := 0.0
	var things: Array = l[2]
	var free := []
	for t: Array in things:
		var w := 1.5 if t[0] == "b" else 3.0
		var c := a + d * float(t[1])
		var q := Vector3(c.x, 0, c.y)
		if t[0] == "b":
			var zone: Rect2 = plan["zones"][t[2]]
			var n := Vector2(sin(yaw), cos(yaw)) # (its +z)
			var y := yaw if zone.has_point(c + n * 1.5) else yaw + PI
			var o := Barrier.Boards.new()
			add_child(o)
			o.make(self, q, y, w, 2.15, 0.0, true)
			o.inner = t[2]
			o.outer = t[3]
			boards.append(o)
		else:
			var o := Barrier.Gate.new()
			add_child(o)
			o.make(self, q, yaw, w, 2.3, t[2], t[3], t[4], true)
			gates.append(o)
		_fence(a + d * from, a + d * (float(t[1]) - w * 0.5 - 0.14))
		free.append([float(t[1]) - w * 0.5, float(t[1]) + w * 0.5, t[0], gates[-1] if t[0] == "g" else null])
		from = float(t[1]) + w * 0.5 + 0.14
	_fence(a + d * from, b)
	# the cells it stands on are closed to who walks, but for the ways through
	var s := 0.3
	while s < L:
		var p := a + d * s
		var c := game._cell(p.x, p.y)
		var through: Variant = null
		var is_in := false
		for f: Array in free:
			if s > f[0] + 0.1 and s < f[1] - 0.1:
				is_in = true
				through = f[3]
		if is_in and through:
			(through as Barrier.Gate).set_meta("cells", (through as Barrier.Gate).get_meta("cells", []) + [c])
		if not is_in or through:
			_shut(c, true)
		s += 0.3
	for f: Array in free: # (a cell the wire and the way share is the way's)
		s = float(f[0]) + 0.25
		while s < float(f[1]) - 0.2:
			var p := a + d * s
			if f[3] == null:
				_shut(game._cell(p.x, p.y), false)
			s += 0.2

func _shut(c: Vector2i, on: bool) -> void:
	if game._grid.is_in_boundsv(c):
		game._grid.set_point_solid(c, on)

## Is there a way through this gate?
func _ways(g: Barrier.Gate, on: bool) -> void:
	for c: Vector2i in g.get_meta("cells", []):
		_shut(c, not on)
	if g.has_meta("strip"):
		(g.get_meta("strip") as NavigationRegion3D).enabled = on

static var _panels := {}
func _fence(a: Vector2, b: Vector2) -> void:
	var L := a.distance_to(b)
	if L < 0.25:
		return
	var n := maxi(1, roundi(L / 3.0))
	var w := L / n
	var d := (b - a) / L
	var yaw := atan2(-d.y, d.x)
	const H := 2.35
	for i in n:
		var c := a + d * (w * (i + 0.5))
		var p := Node3D.new()
		p.position = Vector3(c.x, 0, c.y)
		p.rotation.y = yaw
		add_child(p)
		var z := Barrier.zinc()
		var x := w * 0.5 - 0.03
		for s: float in [-x, x]:
			Barrier.rod(p, Vector3(s, 0.05, 0), Vector3(s, H, 0), 0.021, z)
			Barrier.box(p, Vector3(0.24, 0.13, 0.62), Vector3(s, 0.065, 0), Barrier.stone())
		for y: float in [0.2, H - 0.02]:
			Barrier.rod(p, Vector3(-x, y, 0), Vector3(x, y, 0), 0.017, z)
		if w > 1.4:
			Barrier.rod(p, Vector3(-x, H * 0.55, 0), Vector3(x, H * 0.55, 0), 0.012, z)
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var key := "%.2f" % w
		if not _panels.has(key):
			var am := ArrayMesh.new()
			var A := q.get_mesh_arrays()
			var uv := PackedVector2Array()
			var v := PackedVector3Array()
			for k in 4:
				var t: Vector3 = A[Mesh.ARRAY_VERTEX][k]
				v.append(Vector3(t.x * 2.0 * x, 0.2 + (t.y + 0.5) * (H - 0.22), 0))
				uv.append(Vector2(v[k].x, v[k].y))
			A[Mesh.ARRAY_VERTEX] = v
			A[Mesh.ARRAY_TEX_UV] = uv
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, A)
			_panels[key] = am
		var mi := Props._mesh(p, _panels[key], Barrier.wire())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Barrier.solid(p, Vector3(w, 3.0, 0.1), Vector3(0, 1.5, 0), Phys.LIMIT | Phys.FENCE)
		Floods.follow(p, 1.9, 1.2, true)

func _door(d: Array) -> void:
	var p: Vector3 = d[1]
	var through := Vector3(sin(d[2]), 0, cos(d[2]))
	var foot := -INF # (the hull has a hole here and there: both sides of the sill are felt for)
	for k: float in [0.0, 0.45, -0.45]:
		foot = maxf(foot, game.site.floor_at(p + through * k + Vector3(0, 0.3, 0)).y - 0.02)
	p.y = foot
	if d.size() > 7 and d[0] == "b": # (a window: the floor he comes down on)
		p.y = game.site.floor_at(p - Vector3(-sin(d[2]), 0, -cos(d[2])) * 1.0).y - 0.02
	if game.doors is Hinged:
		(game.doors as Hinged).take_off(p, maxf(0.7, float(d[3]) * 0.5 + 0.2))
	if d[0] == "b":
		var sill: float = d[7] if d.size() > 7 else 0.0
		if sill > 0.0: # (a window: what is in it goes)
			var s := Vector3(cos(d[2]), 0, -sin(d[2])).abs() * float(d[3]) + through.abs() * 0.7
			game.site.open_up(AABB(p + Vector3(0, sill, 0) - s * 0.5, s + Vector3(0, float(d[4]) - sill, 0)))
		var o := Barrier.Boards.new()
		add_child(o)
		o.make(self, p, d[2], d[3], d[4], d[7] if d.size() > 7 else 0.0, false)
		o.inner = d[5]
		o.outer = d[6]
		boards.append(o)
	else:
		var o := Barrier.Gate.new()
		add_child(o)
		o.make(self, p, d[2], d[3], d[4], d[5], d[6], d[7], false)
		gates.append(o)

func _rack(n: Array) -> void:
	if not Weapons.ids.has(n[0]):
		return
	if n.size() > 3: # (on legs of its own)
		var s := Barrier.Rack.new()
		add_child(s)
		s.make(game.site.floor_at(n[1]) + Vector3(0, 1.3, 0), n[2], n[0], PRICE.get(n[0], 1500), true)
		racks.append(s)
		return
	var a: Vector3 = (game.site.floor_at(n[1]) if game.site else n[1] as Vector3) + Vector3(0, 1.45, 0)
	var h := Phys.ray(self, a, a + (n[2] as Vector3) * 9.0, Phys.WORLD)
	if h.is_empty():
		return
	var o := Barrier.Rack.new()
	add_child(o)
	var w: Vector3 = h["normal"]
	w.y = 0.0
	o.make((h["position"] as Vector3) + w.normalized() * 0.01, w.normalized(), n[0], PRICE.get(n[0], 1500))
	racks.append(o)

# ------------------------------------------------------------------- the rounds
func restart() -> void:
	for z: Zombie in zombies:
		if z.row >= 0:
			z.bury()
	for p in _pieces + _rubbish:
		if is_instance_valid(p):
			_gone(p)
	_pieces.clear()
	_rubbish.clear()
	for b: Barrier.Boards in boards:
		b.whole()
	for g: Barrier.Gate in gates:
		g.unlock(false, true)
		_ways(g, false)
	zones = {plan["start"]: true}
	_paid = 0
	level = 0
	money = START
	between = 6.0
	left = 0
	boss = null
	pops.clear()
	near_use = {}
	hud.banner("LOS MUERTOS VIENEN", "Todo el mapa es tuyo: elige arma y aguanta" if free else "Refuerza las tablas, compra armas, abre el paso", 4.0)

func alive() -> int:
	var n := 0
	for z: Zombie in zombies:
		n += int(z.alive)
	return n

func _next() -> void:
	level += 1
	game.wave = level
	left = mini(180, roundi((5 + level * 3 + int(level * level * 0.35)) * float(Rules.now()["crowd"])))
	boss_due = 0
	if level % 5 == 0:
		boss_due = 1 + level / 15
	between = -1.0
	spawn_t = 0.6
	_mended = 0
	hud.banner("RONDA %d" % level, "Llega algo grande" if boss_due > 0 else ["", "Que no pasen", "Son más rápidos", "Aguanta", "Vienen soldados"][mini(level, 4)] if level < 5 else "", 3.0)
	Sfx.ui("round", 0.0)

func _cleared() -> void:
	between = 9.0
	game.top_up()
	game.frag = mini(3, game.frag + 1)
	game.smoke = mini(3, game.smoke + 1)
	pay(100 + 20 * level)
	game.give_plate(2 if free else 1)
	if free:
		game.fill_ammo()
	hud.banner("RONDA %d SUPERADA" % level, "Munición llena y dos placas más" if free else "Dos cargadores más para cada arma y una placa", 3.0)
	Sfx.ui("round_end", 0.0)

func run(dt: float) -> void:
	if between >= 0.0:
		between -= dt
		if between <= 0.0:
			_next()
	else:
		spawn_t -= dt
		var on := alive()
		if left + boss_due > 0 and spawn_t <= 0.0 and on < mini(MOST, 9 + level * 3):
			if _come():
				spawn_t = maxf(0.3, 1.9 - level * 0.13) * randf_range(0.6, 1.4)
			else:
				spawn_t = 0.25
		if left + boss_due <= 0 and on == 0:
			_cleared()

func _physics_process(_dt: float) -> void:
	_near_blocks()

func _process(dt: float) -> void:
	if game == null or game.paused:
		return
	dt = minf(dt, 0.05)
	_frame += 1
	_asks = 0
	var pp := player.global_position
	for i in zombies.size():
		var z: Zombie = zombies[i]
		if z.row < 0:
			continue
		z.step(dt, pp, i, _frame)
		if not z.alive and z.dead_t > Zombie.CORPSE_T:
			z.bury()
	for i in range(pops.size() - 1, -1, -1):
		pops[i][1] += dt
		if pops[i][1] > 1.1:
			pops.remove_at(i)
	if _frame % 6 == 0:
		_look_about()
	if _frame % 30 == 0:
		_sweep()
	if _frame % 7 == 3 and game.site and not boards.is_empty(): # (how far each way in is, on foot)
		var b: Barrier.Boards = boards[(_frame / 7) % boards.size()]
		if zones.has(b.inner):
			game.site.seek(b, b.at + b.out * (1.5 if b.sill <= 0.0 else -1.1), pp)
		else:
			b.away = INF
	if _frame % 7 == 0 and game.site and not boards.is_empty():
		var b: Barrier.Boards = boards[(_frame / 7 - 1) % boards.size()]
		var w: Variant = game.site.found(b)
		if w != null and zones.has(b.inner):
			b.away = Site.length(w)

## (checks, and what is drawn once behind the loading screen) one at p now, looking at the player.
func debug_spawn(p: Vector3, type := "walker", who := "") -> Zombie:
	var z := _idle()
	if z == null:
		return null
	var to := player.global_position - p
	z.activate(type, who if who != "" else String(Horde.NAMES[randi() % Horde.NAMES.size()]), p, atan2(-to.x, -to.z), maxi(level, 1))
	z.room = plan["start"]
	return z

## Behind the loading screen: a limb off, a head gone, one fallen, planks torn: whatever would first be drawn in a fight.
func rehearse(frame: Callable, men: Array, f: Vector3) -> void:
	for who: String in Horde.NAMES + ["soldier"]: # (each stopped the fight the first time it came)
		if Horde.has(who):
			horde.kind(who)
			await frame.call()
	if men.size() > 1:
		(men[0] as Zombie).wound(Vector3(0, 1.2, 0.1), 0.03)
		(men[0] as Zombie).sever(2, f, 1.0)
		(men[1] as Zombie).sever(1, f, 1.0)
		(men[1] as Zombie).die(men[1].eye(), f * 10.0)
	await frame.call()

# ------------------------------------------------------------------- where they come in
func _idle() -> Zombie:
	var old: Zombie = null
	var bs := -1.0
	for z: Zombie in zombies:
		if z.row < 0:
			return z
		if not z.alive and z.dead_t > 5.0:
			var s := z.dead_t + (0.0 if player.cam.is_position_in_frustum(z.global_position) else 1000.0)
			if s > bs:
				bs = s
				old = z
	if old:
		old.bury()
	return old

func _come() -> bool:
	var z := _idle()
	if z == null:
		return false
	var type := "walker"
	if boss_due > 0 and left < 3 + level:
		type = "boss"
	else:
		var r := randf()
		if level >= 4 and Horde.has("soldier") and r < minf(0.22, 0.05 * (level - 3)):
			type = "soldier"
		elif level >= 2 and r > 1.0 - minf(0.6, 0.13 * (level - 1)):
			type = "runner"
	var who: String = Horde.NAMES[randi() % Horde.NAMES.size()]
	if type == "soldier":
		who = "soldier"
	elif type == "boss":
		who = "fat" if randf() < 0.5 else "docker"
	elif type == "runner" and who == "fat":
		who = "girl"
	var pp := player.global_position
	# (now and then one that lay there all along gets up)
	if type == "walker" and level > 1 and randf() < 0.14:
		var q := _within(pp)
		if q != Vector3.INF:
			if z.activate(type, who, q, randf() * TAU, level, "rise"):
				left -= 1
				return true
	if (type == "walker" or type == "runner") and level > 1 and randf() < float(plan.get("roofs", 0.0)) and _off_a_roof(z, type, who, pp):
		left -= 1
		return true
	if free:
		return _from_anywhere(z, type, who, pp)
	var best: Barrier.Boards = null
	var bs := INF
	for b: Barrier.Boards in boards:
		if not zones.has(b.inner) or zones.has(b.outer):
			continue
		var d := b.away if game.site and b.away > 0.1 else b.at.distance_to(pp) + absf(b.at.y - pp.y) * 4.0
		var s := d * randf_range(0.5, 1.5) + (40.0 if d > 60.0 else 0.0)
		if s < bs:
			bs = s
			best = b
	if best == null:
		return false
	var open: Array = plan.get("wood", []) if best.outer == -2 else []
	for tries in 14 if open.is_empty() else 30:
		var deep := randf_range(1.4, 3.6) if game.site else randf_range(3.5, 9.0)
		if not open.is_empty(): # (from among the trees, not under his eyes)
			var a := randf_range(-1.1, 1.1)
			var far := randf_range(open[0], open[1])
			var g := game.site.near(best.at + best.out.rotated(Vector3.UP, a) * far)
			if g.distance_to(best.at) < open[0] * 0.6 or tries < 20 and player.cam.is_position_in_frustum(g + Vector3(0, 1, 0)) and Phys.ray(self, player.eye(), g + Vector3(0, 1.3, 0), Phys.SOLID).is_empty():
				continue
			if zombies.any(func(o: Zombie) -> bool: return o.alive and o.global_position.distance_squared_to(g) < 0.5):
				continue
			if way(g, best.at + best.out * 0.8).size() < 2 or not z.activate(type, who, g, atan2(best.out.x, best.out.z), level, "rise" if type == "walker" and randf() < 0.3 else ""):
				continue
			z.entry = best if best.sill > 0.0 else null
			return _came(z, type, who, best.inner)
		var p := best.at + best.out * deep + best.side * randf_range(-1.6, 1.6) * (1.0 if game.site else 2.2)
		if game.site:
			var q := game.site.near(p)
			if Vector2(q.x - p.x, q.z - p.z).length() > 0.7 or absf(q.y - p.y) > 1.0 or (q - best.at).dot(best.out) < 0.7:
				continue
			p = q
		else:
			p.y = 0.0
			if not game.free_at(p):
				continue
		var close := false
		for o: Zombie in zombies:
			close = close or (o.alive and o.global_position.distance_squared_to(p) < 0.4)
		if close:
			continue
		if not z.activate(type, who, p, atan2(best.out.x, best.out.z), level):
			return false
		return _came(z, type, who, best.inner)
	return false

## With all the map open: from wherever he does not look, some way off by the way they walk.
func _from_anywhere(z: Zombie, type: String, who: String, pp: Vector3) -> bool:
	var p := Vector3.INF
	if game.site:
		p = game.out_of_sight(null, pp, 22.0)
	else:
		for tries in 40:
			var a := randf() * TAU
			var q := pp + Vector3(cos(a), 0, sin(a)) * randf_range(17.0, 36.0)
			q = Vector3(clampf(q.x, Game.X0 + 4, Game.X1 - 4), 0.0, clampf(q.z, Game.Z0 + 2, Game.Z1 - 2))
			if q.distance_to(pp) < 14.0 or not game.free_at(q) or tries < 30 and (player.cam.is_position_in_frustum(q + Vector3(0, 1, 0)) and game.line_clear(q, pp)):
				continue
			if zombies.any(func(o: Zombie) -> bool: return o.alive and o.global_position.distance_squared_to(q) < 0.8) or way(q, pp).size() < 2:
				continue
			p = q
			break
	if p == Vector3.INF or not z.activate(type, who, p, atan2(-(pp.x - p.x), -(pp.z - p.z)), level, "rise" if type == "walker" and randf() < 0.12 else ""):
		return false
	return _came(z, type, who, plan["start"])

func _came(z: Zombie, type: String, who: String, room: int) -> bool:
	z.room = room
	if type == "boss":
		boss_due -= 1
		boss = z
		hud.banner("EL ESTIBADOR" if who == "docker" else "EL CARNICERO", "Apunta a la cabeza", 3.0)
		voice(z, "boss")
	else:
		left -= 1
	return true

## One lets himself fall from the edge of a stack not far from the player; and gets up, if his legs still hold him.
func _off_a_roof(z: Zombie, type: String, who: String, pp: Vector3) -> bool:
	for tries in 10:
		var a := randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var w := Phys.ray(self, pp + Vector3(0, 1.5, 0), pp + Vector3(0, 1.5, 0) + d * 22.0, Phys.WORLD)
		if w.is_empty() or absf(w["normal"].y) > 0.1 or pp.distance_to(w["position"]) < 5.0:
			continue
		var n: Vector3 = w["normal"]
		var p: Vector3 = w["position"] - n * 0.35
		var top := Phys.ray(self, Vector3(p.x, 24.0, p.z), Vector3(p.x, 1.0, p.z), Phys.WORLD)
		if top.is_empty() or top["position"].y < 2.3 or top["position"].y > 8.2 or top["normal"].y < 0.9:
			continue
		var foot := Vector3(p.x, 0, p.z) + n * 1.3
		if not game.free_at(foot) or not free and not zones.keys().any(func(k: int) -> bool: return (plan["zones"][k] as Rect2).has_point(Vector2(foot.x, foot.z))):
			continue
		if not z.activate(type, who, top["position"], atan2(-n.x, -n.z), level):
			return false
		z.velocity = n * randf_range(1.6, 2.4) + Vector3(0, 0.4, 0)
		z.bend(n, 1.4)
		voice(z, "near")
		z.drop(z.global_position + Vector3(0, 1.4, 0), n * 14.0)
		if top["position"].y > 4.0 and randf() < 0.3: # (a leg is broken)
			z.downed = true
		return true
	return false

## Somewhere the player can be, that he does not see now.
func _within(pp: Vector3) -> Vector3:
	var asked := 0
	for tries in 12:
		var p: Vector3
		if game.site:
			var all := game.site.places()
			if all.is_empty():
				return Vector3.INF
			p = all[randi() % all.size()]
			if absf(p.y - pp.y) > 1.5:
				continue
		else:
			var z: Rect2 = plan["zones"][zones.keys()[randi() % zones.size()]] if not free else Rect2(pp.x - 30.0, pp.z - 30.0, 60.0, 60.0)
			p = Vector3(randf_range(z.position.x, z.end.x), 0, randf_range(z.position.y, z.end.y))
			if not game.free_at(p):
				continue
		var d := p.distance_to(pp)
		if d < 9.0 or d > 45.0 or player.cam.is_position_in_frustum(p + Vector3(0, 0.8, 0)):
			continue
		if game.site: # (the way there last, and of one place alone: it is what takes long)
			if _reached(p):
				return p
			asked += 1
			if asked > 2:
				break
			continue
		return p
	return Vector3.INF

## Is there a way from p to the player by which no boards and no shut gate stand?
func _reached(p: Vector3) -> bool:
	var w := way(p, player.global_position)
	if w.size() < 2:
		return false
	for i in range(1, w.size()):
		for b: Barrier in boards + gates.filter(func(g: Barrier.Gate) -> bool: return not g.open):
			var o: Vector3 = b.position
			var n: Vector3 = b.basis.z
			var s0 := (w[i - 1] - o).dot(n)
			var s1 := (w[i] - o).dot(n)
			if s0 * s1 < 0.0:
				var c := w[i - 1].lerp(w[i], s0 / (s0 - s1))
				if absf((c - o).dot(b.basis.x)) < 1.0 and absf(c.y - o.y) < 1.2:
					return false
	return true

# ------------------------------------------------------------------- what they ask
func may_ask() -> bool:
	_asks += 1
	return _asks <= 2

func pos() -> Vector3:
	return player.global_position

func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	return game.find_path(from, to)

## Nothing between that stops who walks?
func straight(a: Vector3, b: Vector3) -> bool:
	var up := Vector3(0, 0.7, 0)
	var d := b - a
	var s := Vector3(-d.z, 0, d.x).normalized() * 0.24
	for k: float in [-1.0, 1.0]:
		if not Phys.ray(self, a + up + s * k, b + up + s * k, Phys.walls | Phys.FENCE | Phys.LIMIT).is_empty():
			return false
	return true

func boards_at(p: Vector3, d: Vector3) -> Barrier.Boards:
	for b: Barrier.Boards in boards:
		if b.meets(p, d):
			return b
	return null

func apart(z: Zombie) -> Vector3:
	var me := z.global_position
	var o := Vector3.ZERO
	for q: Zombie in zombies:
		if q == z or not q.alive:
			continue
		var d := me - q.global_position
		var w := 0.62 * (z.size + q.size) * 0.5
		if absf(d.x) >= w or absf(d.z) >= w or q.state == "down": # (almost all of them are out of reach: asked first)
			continue
		d.y *= 0.3
		var l := d.length()
		if l < w and l > 1e-4:
			d.y = 0.0
			o += d / l * (w - l) * 5.0
	return o.limit_length(1.6)

## The dead are in his way: he does not walk through them, he works past them.
func hold(me: Vector3, v: Vector3) -> Vector3:
	for z: Zombie in zombies:
		if not z.alive or z.state == "down" or z.state == "rise":
			continue
		var d := me - z.global_position
		var r := (0.62 if not z.downed else 0.45) * z.size
		if absf(d.x) >= r or absf(d.z) >= r or absf(d.y) > 1.4:
			continue
		d.y = 0.0
		var l := d.length()
		if l < r and l > 1e-3:
			var n := d / l
			v -= n * minf(0.0, v.dot(n)) * 0.9
			v += n * (r - l) * 3.0
	return v

func lost(z: Zombie) -> void:
	# (whoever has fallen out of the ways is put back on them; whoever nobody has seen for long comes in anew)
	if z.type == "boss" or z.state != "walk":
		return
	z.set_meta("lost", int(z.get_meta("lost", 0)) + 1)
	if int(z.get_meta("lost")) > 9 and z.global_position.distance_to(player.global_position) > 14.0 and not player.cam.is_position_in_frustum(z.global_position + Vector3(0, 1, 0)):
		z.set_meta("lost", 0)
		z.bury()
		left += 1

func _near_blocks() -> void:
	if game == null:
		return
	var pp := player.global_position
	var near := []
	for z: Zombie in zombies:
		if z.alive:
			var d := z.global_position.distance_squared_to(pp)
			if d < 30.0 and not z.state in ["down", "melt", "lie"]:
				near.append([d, z])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _blocks.size():
		var b := _blocks[i]
		if i < near.size():
			b.collision_layer = Phys.SOLDIER
			b.global_position = (near[i][1] as Zombie).global_position
		elif b.collision_layer != 0:
			b.collision_layer = 0
			b.global_position = Vector3(0, -70 - i * 3, 0)

# ------------------------------------------------------------------- what is done to them
const TEAR := {"9": 0.7, ".45": 0.95, "50": 1.5, "5.56": 1.05, "5.45": 1.05, "7.62": 1.35, ".50": 5.0, "12": 1.0}
const HOLE := {"9": 0.020, ".45": 0.025, "50": 0.030, "5.56": 0.024, "5.45": 0.024, "7.62": 0.031, ".50": 0.055, "12": 0.017}
const POP := {"9": 0.12, ".45": 0.3, "50": 0.75, "5.56": 0.45, "5.45": 0.45, "7.62": 0.75, ".50": 1.0, "12": 0.5}

func hit(z: Zombie, h: Dictionary, r: Bullets.Round, d: Vector3) -> void:
	if not z.alive:
		return
	var cal: String = r.def["caliber"]
	var n: int = r.def.get("pellets", 1)
	var zone: String = h["zone"]
	var table: Array = Soldier.ZONES.get(zone, [2, 0.7])
	var dmg: float = float(r.dmg[table[0]]) * float(table[1]) * randf_range(0.9, 1.1) * r.keep
	if n > 1:
		dmg *= clampf(1.3 - r.gone / float(r.def["range"]), 0.2, 1.0)
	else:
		dmg *= clampf(r.v.length_squared() / (r.v0 * r.v0) * 0.6 + 0.45, 0.4, 1.0)
	var p: Vector3 = h["point"]
	if r.pellet == 0 or not r.def.has("pellets"):
		game.stat["hits"] += 1
	var stopped := false
	if zone == "head" and z.helmet > 0.0 and cal != ".50":
		z.helmet -= dmg
		stopped = true
		dmg *= 0.12
		if z.helmet <= 0.0:
			z.helmet = 0.0
			if z.kind.body.cuts.any(func(q: Array) -> bool: return q[3] == 10):
				z.sever(10, d, 2.0)
	elif zone in ["chest", "belly"] and z.plate > 0.0 and cal != ".50":
		z.plate -= dmg
		stopped = randf() < 0.75
		dmg *= 0.3
	if stopped:
		Fx.I.impact(p, h["normal"], "armor", d, 1.0 if n == 1 else 0.5, false)
		if r.pellet < 3:
			Sfx.at("impact_metal", p, 0.0, randf_range(1.05, 1.3), 6.0, 90.0)
	else:
		Fx.I.impact(p, -d, "head" if zone == "head" else "body", d)
		if r.pellet < 3:
			Sfx.at("impact_body", p, 0.0, randf_range(0.92, 1.08), 6.0, 90.0)
		z.wound(h["at"], float(HOLE.get(cal, 0.024)) * randf_range(0.85, 1.2) / z.size)
	strike(z, h, dmg, d, {"tear": float(TEAR.get(cal, 1.0)) if not stopped else 0.0, "pop": float(POP.get(cal, 0.3)) if not stopped else 0.0, "push": (13.0 + 11.0 * float(r.def["recoil"])) / sqrt(float(n)), "pierced": r.pierced, "pay": r.pellet == 0, "armour": stopped})

## A blow of any kind, once it is known what it does.
func strike(z: Zombie, h: Dictionary, dmg: float, d: Vector3, how: Dictionary) -> void:
	var zone: String = h["zone"]
	var head := zone == "head" or zone == "neck"
	var cut: int = h["cut"]
	if cut >= 2 and float(how["tear"]) > 0.0:
		var c := z.limb_hurt(cut, dmg * float(how["tear"]))
		if c > 0:
			z.sever(c, d, randf_range(2.0, 4.5))
	if not head:
		dmg *= float(z.spec["body"])
	z.hp -= dmg
	z.sees = true
	z.last_seen = player.global_position
	z.repath = minf(z.repath, 0.2)
	var down := z.hp <= 0.0
	var knocked := false
	if down and not head and z.type != "boss" and not how.get("blast", false) and not how.get("sure", false) and z._rises < 2 and randf() < float(z.spec["again"]):
		down = false
		knocked = true
		z._rises += 1
		z.hp = z.full * 0.35
	var k := clampf(dmg / 45.0, 0.25, 1.6) * (0.35 if z.type == "boss" else 1.0)
	if not down and not knocked:
		z.bend(d, k, not zone in ["thigh", "shin", "foot"])
		z.stagger = maxf(z.stagger, 0.12 + 0.3 * k if z.type != "boss" else 0.0)
		z.shove += Vector3(d.x, 0, d.z) * 0.9 * k
		if dmg > 55.0 and z.state == "walk" and not z.downed and z.type != "boss" and randf() < 0.4:
			z.state = "back"
			z._play("back", 0.1, 1.2)
	hud.hit_marker(down, head, how.get("armour", false) and not down)
	Sfx.ui("kill" if down else ("hit_head" if head else "hit"), -4.0)
	Haptics.hit(down, head)
	if how.get("pay", true):
		pay(10)
	var j := d * float(how["push"])
	if down:
		if head and randf() < float(how["pop"]) and z.type != "boss" and zone == "head":
			burst(z, d)
		game.kill(z, h["point"], j, head)
		if head:
			game.stat["headshots"] += 1
		if how.get("pierced", false):
			game.stat["wallbangs"] += 1
		if player.slide_k() > 0.2:
			game.stat["slideKills"] += 1
		pay(int(z.spec["pay"]) + (50 if head else 0) + int(how.get("bonus", 0)), p2d(z))
		voice(z, "die")
		if z == boss:
			boss = null
			hud.toast("HA CAÍDO", 2.0)
	elif knocked:
		z.drop(h["point"], j)

## A blow with the butt or the knife (game.gd strike): i, the how manieth of those it reaches.
func smite(z: Zombie, p: Vector3, d: Vector3, kind: String, i: int, low: bool, behind: bool) -> void:
	var boss_k := 0.25 if z.type == "boss" else 1.0
	if low and z.doll: # (on the ground: the blade through the head)
		var q := z.doll.rb[3].global_position if z.doll.rb[3] else p
		for k in 2:
			Fx.I.impact(q, (Vector3(0, 0.8, 0) + Fx.rv(-0.5, 0.5)).normalized(), "head", Vector3.DOWN, 0.8)
		z.hp -= 160.0 + 40.0 * game.wave
		hud.hit_marker(z.hp <= 0.0, false, false)
		Haptics.hit(z.hp <= 0.0, false)
		pay(10)
		if z.hp <= 0.0:
			_done(z, 70)
		return
	var sure := kind == "stab" and (behind or low) and z.type != "boss"
	var dmg := 9999.0 if sure else (90.0 + 8.0 * game.wave if kind == "butt" else 235.0 + 18.0 * game.wave) * (1.0 if i == 0 else 0.35)
	var at := Vector3(p.x, z.global_position.y + (0.3 if low else 1.5) * z.size, p.z) - d * 0.12
	if kind == "stab":
		gore(at, -d, 0.6)
	z.bend(d, 1.7 * boss_k)
	z.shove += d * (3.4 if kind == "butt" else 1.0) * (1.0 if i == 0 else 0.7) * boss_k
	strike(z, {"zone": "chest", "cut": 0, "point": at}, dmg, d, {"tear": 0.0, "pop": 0.0, "push": 34.0 if kind == "butt" else 8.0, "sure": sure, "bonus": 70})
	if z.alive and kind == "butt" and z.state == "walk" and not z.downed and z.type != "boss":
		z.stagger = maxf(z.stagger, 0.9)
		if i == 0 and randf() < 0.35:
			z.drop(at, d * 40.0) # (off his feet)
		else:
			z.state = "back"
			z._play("back", 0.08, 1.35)
	elif z.alive and kind == "butt" and z.type != "boss" and z.state in ["strike", "tear"]:
		z.state = "back"
		z._play("back", 0.08, 1.35)

func p2d(z: Zombie) -> Vector3:
	return z.eye()

func burst(z: Zombie, d: Vector3) -> void:
	z.sever(1, d, 0.0, false)
	var p: Vector3 = z.global_transform * (z.bones()[Horde.HEAD] * z.kind.body.rest[Horde.HEAD])
	for i in 3:
		Fx.I.impact(p + Fx.rv(-0.06, 0.06), (Vector3(0, 0.8, 0) + d * 0.5 + Fx.rv(-0.5, 0.5)).normalized(), "head", d, 1.4)
	Sfx.at("gore", p, 2.0, randf_range(0.9, 1.1), 5.0, 60.0)

## What falls with a round in it is still hit: a downed one may be finished there.
func hit_body(b: RigidBody3D, r: Bullets.Round, d: Vector3, p: Vector3) -> void:
	var z: Zombie = b.get_meta("zombie") if b.has_meta("zombie") else null
	if z == null or not is_instance_valid(z) or z.doll == null:
		return
	var part: String = b.get_meta("part")
	var head := part == "head"
	if head and randf() < float(POP.get(r.def["caliber"], 0.3)) * 0.8:
		var q := z.doll.rb[3].global_position
		z.lost |= 1 << 1
		z._put()
		z.doll.rb[3].collision_layer = 0
		z.doll.rb[3].collision_mask = 0
		for i in 3:
			Fx.I.impact(q, (Vector3(0, 0.8, 0) + Fx.rv(-0.5, 0.5)).normalized(), "head", d, 1.3)
		Sfx.at("gore", q, 2.0, randf_range(0.9, 1.1), 5.0, 60.0)
	if not z.alive:
		return
	z.hp -= float(r.dmg[1 if head else 0]) * r.keep * (1.0 if head else 0.6)
	game.stat["hits"] += 1
	if r.pellet == 0:
		pay(10)
	if z.hp <= 0.0 or z.lost & 2:
		z.hp = 0.0
		if head:
			game.stat["headshots"] += 1
		_done(z, 50 if head else 0)
		hud.hit_marker(true, head, false)
		Sfx.ui("kill", -4.0)
	else:
		hud.hit_marker(false, head, false)
		Sfx.ui("hit", -4.0)

## One who lies there does not get up again.
func _done(z: Zombie, more: int) -> void:
	game.stat["kills"] += 1
	if randf() < (0.35 if z.type == "soldier" else (1.0 if z.type == "boss" else 0.03)):
		game.drop_plate(z.global_position)
	if free: # (with nobody to sell him rounds, every third of them has some on him)
		_paid += 1
		if _paid % 3 == 0:
			game.reserve = mini(int(game.gun["reserve"]), game.reserve + Mounts.rounds(game.gun["id"]))
	z.hp = 0.0
	z.alive = false
	z.dying = true
	z.dead_t = 0.0
	pay(int(z.spec["pay"]) + more, z.global_position)

func blast(p: Vector3) -> void:
	for z: Zombie in zombies:
		if not z.alive or z.state == "down":
			continue
		var c := z.global_position + Vector3(0, 0.95 * z.size, 0)
		var d := c.distance_to(p)
		if d > 8.5 or not Phys.ray(self, p + Vector3(0, 0.15, 0), c, Phys.SOLID).is_empty():
			continue
		var dmg := 330.0 * pow(1.0 - d / 8.5, 1.25)
		var w := (c - p)
		w = w.normalized() if w.length() > 0.05 else Vector3.UP
		if d < 4.0: # (what was nearest it goes first)
			for cut: int in [6, 8, 2, 4, 7, 9]:
				if randf() < 0.42 * (1.0 - d / 4.0) + 0.05 and z.type != "boss":
					z.sever(cut, (w + Fx.rv(-0.4, 0.4)).normalized(), randf_range(4.0, 9.0))
		var had := z.hp
		strike(z, {"zone": "chest", "cut": 0, "point": c}, dmg, w, {"tear": 0.0, "pop": 0.0, "push": 0.0, "blast": true, "pay": false})
		if had > 0.0 and not z.alive:
			game.stat["nadeKills"] += 1
			if z.doll:
				for r in z.doll.rb:
					if r:
						r.linear_velocity += w * 5.0 * (1.0 - d / 8.5) + Vector3(0, 2.0, 0)

func gore(p: Vector3, d: Vector3, k := 1.0) -> void:
	for i in 2:
		Fx.I.impact(p, (d + Fx.rv(-0.6, 0.6) + Vector3(0, 0.4, 0)).normalized(), "head", d, 1.2 * k)
	if k > 0.9:
		Fx.I.pool(p)
	Sfx.at("gore", p, -1.0, randf_range(0.92, 1.12), 5.0, 60.0)

## A limb on its own: the same body, only that of it, on a body of its own.
const LIMB := {1: [5, 6], 2: [8, 9, 10, 11, 12, 13], 3: [10, 11, 12, 13], 4: [15, 16, 17, 18, 19, 20], 5: [17, 18, 19, 20], 6: [21, 22, 23, 24], 7: [22, 23, 24], 8: [25, 26, 27, 28], 9: [26, 27, 28], 10: [5]}
const TIP := {1: 5, 2: 10, 3: 12, 4: 17, 5: 19, 6: 23, 7: 24, 8: 27, 9: 28, 10: 5}
func piece(z: Zombie, cut: int, B: Array, had: int, d: Vector3, j: float) -> void:
	var row := horde.take(self)
	while row < 0 or _pieces.size() > 22:
		var ok := false
		for q in _pieces:
			if is_instance_valid(q):
				_pieces.erase(q)
				_gone(q)
				ok = true
				break
		if not ok:
			break
		if row < 0:
			row = horde.take(self)
	if row < 0:
		return
	var W := z.global_transform
	var R := z.kind.body.rest
	var c: Array = z.kind.body.cuts.filter(func(q: Array) -> bool: return q[3] == cut)[0]
	var m0: Transform3D = W * (B[c[2]] as Transform3D)
	var a := m0 * (c[0] as Vector3)
	var tb: int = TIP[cut]
	var e: Vector3 = (W * (B[tb] as Transform3D)) * (R[tb] + (Vector3(0, 0.12, 0.02) if cut in [1, 10] else Vector3.ZERO))
	var rb := RigidBody3D.new()
	rb.mass = {1: 5.0, 2: 3.0, 3: 0.8, 4: 3.0, 5: 0.8, 6: 6.0, 7: 1.4, 8: 6.0, 9: 1.4, 10: 1.3}[cut]
	rb.collision_layer = Phys.BODY
	rb.collision_mask = Phys.SOLID | Phys.PROP | Phys.FENCE
	rb.angular_damp = 1.2
	rb.continuous_cd = true
	rb.set_meta("ragdoll", true)
	rb.set_meta("row", row)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.08
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var X := Transform3D(m0.basis.orthonormalized(), (a + e) * 0.5)
	var inv := X.affine_inverse()
	if cut in [1, 10]:
		cs.shape = SphereShape3D.new()
		cs.shape.radius = 0.11 * z.size
	else:
		cs.shape = CapsuleShape3D.new()
		cs.shape.radius = (0.045 if cut < 6 else 0.06) * z.size
		cs.shape.height = maxf(a.distance_to(e) + 0.06, cs.shape.radius * 2.0 + 0.02)
		cs.transform.basis = Basis(Rig.arc(Vector3.UP, inv.basis * (e - a).normalized()))
	rb.add_child(cs)
	horde.add_child(rb)
	rb.global_transform = X
	for i in range(2, Horde.OWN):
		horde.put(row, i, 0, 0, 0, 0)
	horde.put(row, 0, 0, 0, 0, 1.0)
	horde.put(row, 1, z._seed, float(had & ~(1 << cut)), 0.0, float(cut))
	for b in Horde.BONES:
		horde.put_bone(row, b, inv * W * (B[b] as Transform3D))
	var mi := MeshInstance3D.new()
	mi.custom_aabb = AABB(Vector3.ONE * -0.75, Vector3.ONE * 1.5)
	mi.mesh = z.kind.body.mesh
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, z.kind.mats[s])
	mi.set_instance_shader_parameter("row", row)
	rb.add_child(mi)
	rb.linear_velocity = z.velocity + (d + Vector3(0, 0.7, 0) + Fx.rv(-0.3, 0.3)) * j * 0.6
	rb.angular_velocity = Fx.rv(-9.0, 9.0)
	Floods.follow(rb, 0.6)
	_pieces.append(rb)

func _gone(p: Node) -> void:
	if p.has_meta("row"):
		horde.give_back(p.get_meta("row"))
	p.queue_free()

func rubbish(rb: RigidBody3D) -> void:
	_rubbish.append(rb)
	if _rubbish.size() > 26:
		_gone(_rubbish.pop_front())

## Every half second: rubbish that is gone, and whoever was left far behind, unseen, comes in anew where the player is now.
func _sweep() -> void:
	for z: Zombie in zombies:
		if not z.alive or z.type == "boss" or z.state != "walk":
			z.adrift = 0.0
			continue
		var me := z.global_position
		var far := me.distance_to(pos())
		for k in range(z.way_i, z.way.size()):
			far = maxf(far, 0.0) + (z.way[k].distance_to(z.way[k - 1]) if k > z.way_i else 0.0)
		if far > (34.0 if not free else 60.0) and not (player.cam.is_position_in_frustum(me + Vector3(0, 1, 0)) and Phys.ray(self, player.eye(), z.eye(), Phys.SOLID).is_empty()):
			z.adrift += 0.5
			if z.adrift > 7.0:
				z.bury()
				left += 1
		else:
			z.adrift = 0.0
	_pieces = _pieces.filter(func(q: Variant) -> bool: return is_instance_valid(q))
	_rubbish = _rubbish.filter(func(q: Variant) -> bool: return is_instance_valid(q))

# ------------------------------------------------------------------- money, and what it buys
func pay(n: int, _at := Vector3.INF) -> void:
	money += n
	if free:
		return
	if pops.size() > 0 and pops[-1][1] < 0.12:
		pops[-1][0] += n
		pops[-1][1] = 0.0
	else:
		pops.append([n, 0.0, randf_range(-1.0, 1.0)])

func _spend(n: int) -> bool:
	if money < n:
		Sfx.ui("empty", -2.0, 0.8)
		hud.toast("TE FALTAN %d" % (n - money), 1.2)
		return false
	money -= n
	pops.append([-n, 0.0, randf_range(-1.0, 1.0)])
	Sfx.ui("buy", 0.0)
	return true

func _look_about() -> void:
	near_use = {}
	var eye := player.eye()
	if free:
		return
	for r: Barrier in racks + [chest]:
		(r.get("lamp") as SpotLight3D).visible = eye.distance_squared_to(r.get("at")) < 625.0
	if game.dead:
		return
	var pp := player.global_position
	var f := player.facing()
	var bd := INF
	# (of two within reach, the one he looks at)
	var by := func(at: Vector3, d: float) -> float:
		var q := Vector3(at.x - pp.x, 0, at.z - pp.z)
		return d - 1.1 * f.dot(q.normalized())
	for r: Barrier.Rack in racks:
		var to := r.at - pp
		if absf(to.y - 1.4) > 1.0:
			continue
		to.y = 0.0
		var d := to.length()
		if d < 1.9 and f.dot(to.normalized()) > 0.45 and by.call(r.at, d) < bd:
			bd = by.call(r.at, d)
			var mine: bool = game.kit.has(r.id)
			near_use = {"what": "rack", "it": r, "cost": r.cost / 2 if mine else r.cost, "say": ("MUNICIÓN %s · %d" if mine else "COMPRAR %s · %d") % [String(Weapons.def(r.id)["name"]).to_upper(), r.cost / 2 if mine else r.cost]}
	for g: Barrier.Gate in gates:
		if g.open:
			continue
		var d := Vector2(g.at.x - pp.x, g.at.z - pp.z).length()
		if d < 1.7 + g.wide * 0.3 and absf(g.at.y - pp.y) < 1.4 and by.call(g.at, d) < bd:
			bd = by.call(g.at, d)
			near_use = {"what": "gate", "it": g, "cost": g.cost, "say": "ABRIR %s · %d" % [g.name_of.to_upper(), g.cost]}
	for b: Barrier.Boards in boards:
		if b.left() >= Barrier.PLANKS or not zones.has(b.inner) or b.mending:
			continue
		var d := b.at.distance_to(pp)
		if d < 1.9 and by.call(b.at, d) < bd:
			bd = by.call(b.at, d)
			near_use = {"what": "boards", "it": b, "cost": 0, "say": "REPARAR TABLAS"}
	var dc := chest.at.distance_to(pp)
	if vests:
		var dv := vests.at.distance_to(pp)
		if dv < 1.7 and by.call(vests.at, dv) < bd and by.call(vests.at, dv) < (by.call(chest.at, dc) if dc < 1.7 else INF):
			near_use = {"what": "plate", "it": vests, "cost": vests.cost, "say": "COMPRAR PLACA · %d" % vests.cost}
			return
	if dc < 1.7 and by.call(chest.at, dc) < bd:
		near_use = {"what": "chest", "it": chest, "cost": chest.cost, "say": "LLENAR MUNICIÓN · %d" % chest.cost}

func use() -> bool:
	if near_use.is_empty():
		return false
	var it: Object = near_use["it"]
	var cost: int = near_use["cost"]
	match near_use["what"]:
		"boards":
			(it as Barrier.Boards).mending = true
			Haptics.reload()
		"gate":
			if _spend(cost):
				open(it as Barrier.Gate)
		"chest":
			if game.full_ammo():
				hud.toast("YA VAS LLENO", 1.0)
			elif _spend(cost):
				game.fill_ammo()
				Sfx.ui("reload_draw")
		"plate":
			if game.spare >= Game.SPARE:
				hud.toast("NO TE CABEN MÁS PLACAS", 1.0)
			elif _spend(cost):
				game.give_plate()
				Sfx.ui("gear", 0.0, 1.1)
				if game.plate < 1.0:
					game.plate_up()
		"rack":
			var id: String = (it as Barrier.Rack).id
			if game.kit.has(id):
				if game.full_ammo(id):
					hud.toast("YA VAS LLENO", 1.0)
				elif _spend(cost):
					game.fill_ammo(id)
					Sfx.ui("reload_draw")
			elif _spend(cost):
				game.take_gun(id)
	near_use = {}
	return true

func open(g: Barrier.Gate) -> void:
	g.unlock(true)
	_ways(g, true)
	for z: int in g.zones:
		zones[z] = true
	hud.toast("PASO ABIERTO: " + g.name_of.to_upper(), 1.8)
	for z: Zombie in zombies:
		z.repath = minf(z.repath, randf())

func mended(_b: Barrier.Boards) -> void:
	if _mended < 60:
		_mended += 10
		pay(10)

# ------------------------------------------------------------------- their voices
func voice(z: Zombie, kind: String) -> void:
	if game.time < _voice_at and kind == "idle":
		return
	_voice_at = game.time + 0.35
	var high := 1.18 if z.kind.body.title in ["girl", "office"] else 1.0
	var pitch := (0.72 if z.type == "boss" else 1.0) * high * lerpf(0.88, 1.12, fmod(z._seed * 5.3, 1.0)) * randf_range(0.96, 1.04)
	Sfx.at({"idle": "z_idle", "near": "z_near", "strike": "z_strike", "die": "z_die", "boss": "z_boss"}[kind], z.eye(), 0.0 if kind != "boss" else 6.0, pitch, 4.0 if kind != "boss" else 14.0, 60.0)
