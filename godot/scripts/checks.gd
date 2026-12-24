class_name Checks
extends Node
## Scripted checks of the game's rules, run from the command line (main.gd --test=<name>):
## each plays a small scene and prints what came of it.

var main: Node3D
var G: Game
var P: Player

func say(a: Variant, b: Variant = "", c: Variant = "", d: Variant = "", e: Variant = "") -> void:
	print(">> ", a, " ", b, " ", c, " ", d, " ", e)

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func run(name: String) -> void:
	G = main.game
	P = main.player
	G.held_back = true
	if main.args.has("boot"): # (as it is played: once the loading screen is gone)
		for c in get_tree().root.get_children():
			while is_instance_valid(c) and c is CanvasLayer and c.has_method("_warm"):
				await get_tree().process_frame
	await frames(3)
	await call(name)
	get_tree().quit()
	OS.kill(OS.get_process_id())

## The game kept open, told what to do from outside (tools/live.gd; not in what is given out).
func live() -> void:
	var l: Node = load("res://tools/live.gd").new()
	l.set("main", main)
	l.set("G", G)
	l.set("P", P)
	l.set("dir", main.args["live"])
	add_child(l)
	await l.call("run")

var _n := 0
func snap(name := "") -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var f := "/tmp/look_%s%s.png" % [main.args["test"], ("_" + name) if name else str(_n)]
	if main.args.has("out"):
		f = main.args["out"] + "_" + (name if name else str(_n)) + ".png"
	_n += 1
	get_viewport().get_texture().get_image().save_png(f)
	say("SNAP", f)

## The first person's hands and gun, a mesh at a time.
func lookvm() -> void:
	Settings.put("view", 0)
	main.hud.visible = false
	P.own_body.scale = Vector3.ONE * 0.0001
	P.own_body.process_mode = Node.PROCESS_MODE_DISABLED
	P.third = 0.0
	await frames(20)
	await snap("all")
	for n in String(main.args.get("only", "")).split(",", false):
		var on := P.vm.find_children(n, "MeshInstance3D", true, false)
		for m in P.vm.find_children("*", "MeshInstance3D", true, false):
			m.layers = ViewModel.VM_LAYERS if m in on else 0
		await frames(2)
		await snap(n)

func vmtree() -> void:
	Settings.put("view", 0)
	await frames(90)
	_vis(P.vm, 0)

func _vis(n: Node, k: int) -> void:
	if n is Node3D and not n.visible:
		return
	if n is MeshInstance3D and n.mesh:
		var a: AABB = n.global_transform * n.get_aabb()
		say("  ".repeat(k) + n.name, a.position - P.cam.global_position, a.size, n.mesh.get_surface_count(), n.get_parent().get_parent().name)
	elif n is Node3D:
		say("  ".repeat(k) + n.name, (n as Node3D).scale)
	for c in n.get_children():
		_vis(c, k + 1)

## --fit=sight:micro,at:0.5,muzzle:supp,grip:vert,side:laser on that gun
func _fit(gun: String) -> void:
	for e in String(main.args.get("fit", "")).split(",", false):
		var kv := e.split(":")
		Mounts.put(gun, kv[0], float(kv[1]) if kv[0] == "at" else (kv[1] == "1" if kv[0] == "up" else kv[1]))

func _first(gun := "") -> void:
	if gun != "":
		_fit(gun)
	Settings.put("view", 0)
	main.hud.visible = false
	P.own_body.visible = false
	if gun != "":
		Settings.put("secondary" if Weapons.def(gun)["slot"] == "secondary" else "primary", gun)
		G.loadout()
		if Weapons.def(gun)["slot"] == "secondary":
			G.switch_gun(1)
	P.third = 0.0
	await frames(24)

## The hands on the gun from close by, as a visitor sees them (not through the gun's own lens):
## --gun=ar15 --do=hip,aim,holo,reload40 --from=l,r,u,b,f --hand=L,R,G (which hand, or the whole gun)
func grip() -> void:
	var id: String = main.args.get("gun", "ar15")
	await _first(id)
	var c := Camera3D.new()
	c.fov = 30
	c.near = 0.02
	c.cull_mask = P.cam.cull_mask
	c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	main.add_child(c)
	for p: Array in [[Vector3(-0.6, 0.6, 0.4), 1.0], [Vector3(0.7, 0.3, 0.5), 0.8], [Vector3(0.1, -0.8, 0.0), 0.6], [Vector3(-0.2, 0.4, -0.9), 0.6]]:
		var l := OmniLight3D.new()
		l.omni_range = 4.0
		l.light_energy = p[1]
		l.set_meta("at", p[0])
		l.light_cull_mask = 0xFFFFFFFF
		c.add_child(l)
	var V: ViewModel = P.vm
	for d in String(main.args.get("do", "hip")).split(","):
		if id == "ar15":
			Mounts.put(id, "sight", "holo" if d == "holo" else "own")
		main.hud.aim = d in ["aim", "holo"]
		await frames(30)
		if d.begins_with("reload"): # reload40: at 40 % of it
			G.mag = 1
			G.reserve = 60
			G.reload()
			await frames(int(G.reload_len * 0.3 * float(d.trim_prefix("reload"))))
		var cam := P.cam
		P.set_process(false)
		P.set_physics_process(false)
		V.set_process(false)
		Looks.lens(0.0, Vector4.ZERO)
		c.make_current()
		say("camera", get_viewport().get_camera_3d() == c, V.visible)
		for hand in String(main.args.get("hand", "L")).split(","):
			var g := V.gun.global_transform
			var at := g * Vector3(0, 0, -0.1)
			if hand in ["L", "R"]:
				var arm := V.arm_l if hand == "L" else V.arm_r
				at = V.global_transform * V.rig.where(arm.fingers[1][0])
			var far := float(main.args.get("far", "0.62" if hand != "G" else "1.7"))
			for f in String(main.args.get("from", "l,r")).split(","):
				var o: Vector3 = {"l": Vector3(-1, 0.15, 0.1), "r": Vector3(1, 0.15, 0.1), "u": Vector3(-0.2, -1, 0.1), "o": Vector3(0.05, 1, 0.25), "b": Vector3(-0.25, 0.3, 1), "f": Vector3(-0.3, 0.1, -1), "lf": Vector3(-0.8, 0.2, -0.7), "lb": Vector3(-0.8, 0.3, 0.7), "rb": Vector3(0.8, 0.3, 0.7), "rf": Vector3(0.8, 0.2, -0.7)}[f]
				c.look_at_from_position(at + g.basis.orthonormalized() * o.normalized() * far, at, g.basis.y if f not in ["u", "o"] else -g.basis.z)
				for l in c.get_children():
					l.global_position = at + c.global_basis * (l.get_meta("at") as Vector3)
				await frames(2)
				await snap("%s_%s_%s" % [d, hand, f])
		cam.current = true
		P.set_process(true)
		P.set_physics_process(true)
		V.set_process(true)
	main.hud.aim = false

## Every gun's hands within the arms' reach, and no wrist bent past what one can: what falls short,
## in mm, and the wrists' bend, in degrees.
func reach() -> void:
	await _first("ar15")
	var V: ViewModel = P.vm
	for id: String in String(main.args.get("gun", ",".join(Weapons.ids))).split(","):
		var second: bool = Weapons.def(id)["slot"] == "secondary"
		_fit(id)
		Settings.put("secondary" if second else "primary", id)
		G.loadout()
		G.switch_gun(1 if second else 0)
		var out := [id]
		for d in ["hip", "aim", "reload"]:
			main.hud.aim = d == "aim"
			await frames(40)
			var most := {"L": 0.0, "R": 0.0}
			if d == "reload":
				G.mag = 1
				G.reserve = 60
				G.reload()
			for i in (int(G.reload_len * 30.0) if d == "reload" else 1):
				await frames(1)
				for s in ["L", "R"]:
					most[s] = maxf(most[s], V.short.get(s, 0.0) * 1000.0)
			out.append(d)
			for s in ["L", "R"]:
				var arm := V.arm_l if s == "L" else V.arm_r
				var fore := (V.rig.where(arm.H) - V.rig.where(arm.E)).normalized()
				var hand := (V.rig.where(arm.fingers[1][0]) - V.rig.where(arm.H)).normalized()
				out.append("%s %.0f mm %.0f°" % [s, most[s], rad_to_deg(fore.angle_to(hand))])
		say(" ".join(out))
	main.hud.aim = false

## The gun through its paces: --gun=ar15 --do=hip,aim,holo,reload,dry,frag,smoke,inspect,run,fire
func vmgun() -> void:
	var id: String = main.args.get("gun", "ar15")
	await _first(id)
	for d in String(main.args.get("do", "hip,aim")).split(","):
		match d:
			"hip":
				await snap("hip")
			"aim", "holo":
				if main.args.get("gun", "ar15") == "ar15" and not main.args.has("fit"):
					Mounts.put("ar15", "sight", "holo" if d == "holo" else "own")
				main.hud.aim = true
				await frames(30)
				await snap(d)
				main.hud.aim = false
				await frames(15)
			"reload", "dry":
				G.mag = 0 if d == "dry" else maxi(1, int(G.gun["mag"]) - 4)
				G.reserve = 60
				G.reload()
				var n := 6
				var len := G.reload_len
				for i in n:
					await frames(int(len * 30.0 / n))
					await snap("%s%d" % [d, i])
				await frames(12)
			"frag", "smoke":
				G.frag = 2
				G.smoke = 2
				G.throw_grenade(d)
				for i in 5:
					await frames(6)
					await snap("%s%d" % [d, i])
				await frames(12)
			"inspect":
				P.vm.inspect()
				for i in 4:
					await frames(20)
					await snap("inspect%d" % i)
				await frames(30)
			"run":
				P.force_move = Vector2(0, 1)
				P.run_latched = true
				await frames(30)
				await snap("run")
				P.force_move = Vector2.ZERO
				P.run_latched = false
				await frames(15)
			"fire":
				main.hud.firing = true
				main.hud.pulls += 1
				await frames(1)
				await snap("fire0")
				await frames(1)
				await snap("fire1")
				main.hud.firing = false
				await frames(15)

## The player's body: his own eyes looking down, and from behind in every pose.
func lookbody() -> void:
	main.hud.visible = false
	Settings.put("view", 0)
	P.third = 0.0
	P.pitch = -1.0
	await frames(20)
	say("own", P.own_body.visible, P.own_body.global_position, P.cam.global_position, P.pitch)
	var sk := P.own_body.skel
	for k in ["hip", "neck", "thighL", "footL", "legL"]:
		if P.hero.rig.B.has(k):
			say(k, sk.global_transform * sk.get_bone_global_pose(P.hero.rig.B[k]).origin, sk.get_bone_pose_scale(P.hero.rig.B[k]))
	await snap("down")
	P.force_move = Vector2(0, 1)
	P.run_latched = true
	P.pitch = -0.7
	await frames(20)
	await snap("downrun")
	P.pitch = 0.0
	await frames(10)
	await snap("run")
	P.force_move = Vector2.ZERO
	P.run_latched = false

## The character from a fixed camera that goes about him: --gun= --do=stand,aim,crouch,run,walk,lean,reload,frag,die
func lookhero() -> void:
	main.hud.visible = false
	Settings.put("view", 1)
	if main.args.has("gun"):
		var g: String = main.args["gun"]
		_fit(g)
		Settings.put("secondary" if Weapons.def(g)["slot"] == "secondary" else "primary", g)
		G.loadout()
		if Weapons.def(g)["slot"] == "secondary":
			G.switch_gun(1)
	var c := Camera3D.new()
	c.fov = 36
	c.cull_mask = P.cam.cull_mask
	main.add_child(c)
	c.current = true
	var close: bool = main.args.has("near") # the hands from close by: --near=l,r,u,lf
	if close:
		c.fov = 26
		for p: Array in [[Vector3(-0.6, 0.6, 0.4), 0.8], [Vector3(0.7, 0.3, 0.5), 0.7], [Vector3(0.1, -0.8, 0.0), 0.5]]:
			var l := OmniLight3D.new()
			l.omni_range = 4.0
			l.light_energy = p[1]
			l.position = p[0]
			l.light_cull_mask = 0xFFFFFFFF
			c.add_child(l)
	for d in String(main.args.get("do", "stand,aim")).split(","):
		main.hud.aim = d == "aim" or d == "aimcrouch"
		P.crouch_on = d.contains("crouch")
		P.force_move = {"walk": Vector2(0, 0.55), "run": Vector2(0, 1), "strafe": Vector2(0.55, 0), "back": Vector2(0, -0.55)}.get(d, Vector2.ZERO)
		P.run_latched = d == "run"
		P.lean_want = 1.0 if d == "lean" else 0.0
		if d == "reload":
			G.mag = 5
			G.reload()
		if d == "frag":
			G.throw_grenade("frag")
		if d == "die":
			G.hurt_player(500.0, P.global_position + Vector3(4, 0, 2))
		var n := 1
		if d in ["reload", "frag", "die", "walk", "run"]:
			n = 4
		await frames(30 if n == 1 else 8)
		for i in n:
			if close:
				var g: Node3D = P.hero.rifle
				for f in String(main.args["near"]).split(","):
					var o: Vector3 = {"l": Vector3(-1, 0.15, 0.1), "r": Vector3(1, 0.15, 0.1), "u": Vector3(-0.2, -1, 0.1), "lf": Vector3(-0.8, 0.2, -0.7), "rf": Vector3(0.8, 0.2, -0.7), "rb": Vector3(0.8, 0.3, 0.7)}[f]
					var at := g.global_transform * Vector3(0, -0.02, float(main.args.get("z", "-0.1")))
					c.look_at_from_position(at + g.global_basis.orthonormalized() * o.normalized() * float(main.args.get("far", "1.1")), at, g.global_basis.y if f != "u" else -g.global_basis.z)
					await frames(1)
					await snap("%s%d%s" % [d, i, f])
				await frames(10)
				continue
			for a in [0.6, -1.9]:
				var o := P.global_position + Vector3(0, 0.9, 0)
				if P.hero.dead:
					o = P.hero.ragdoll.where()
				c.look_at_from_position(o + Vector3(sin(P.yaw + a) * 3.4, 0.5, cos(P.yaw + a) * 3.4), o)
				await frames(1)
				await snap("%s%d%s" % [d, i, "a" if a > 0 else "b"])
			await frames(10 if d != "die" else 14)

func _aim_at(p: Vector3) -> void:
	if P.third > 0.5: # over the shoulder the camera's middle is the sight
		var q := p - P.cam.global_position
		var f := -P.cam.global_basis.z
		P.yaw += wrapf(atan2(-q.x, -q.z) - atan2(-f.x, -f.z), -PI, PI)
		P.pitch += atan2(q.y, Vector2(q.x, q.z).length()) - asin(f.y)
		return
	var d := p - P.eye()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = atan2(d.y, Vector2(d.x, d.z).length())

## Rounds into a soldier who stands still: what they do to him, and how he falls.
func combat() -> void:
	Settings.put("view", 0)
	P.third = 0.0
	var e: Enemy = G.debug_spawn(30, -4.6)
	e.frozen = true
	await frames(30)
	say("soldier", e.global_position, "alive", e.alive, e.hp)
	_aim_at(e.global_position + Vector3(0, 1.25, 0))
	main.hud.aim = true
	await frames(40)
	_aim_at(e.global_position + Vector3(0, 1.2, 0))
	await frames(15)
	for i in 12:
		main.hud.pulls += 1
		main.hud.firing = true
		await frames(5)
		main.hud.firing = false
		await frames(3)
		say("shot %d" % i, "hp %.0f" % e.hp, "alive %s downed %s" % [e.alive, e.downed], "hits %d of %d" % [G.stat["hits"], G.stat["shots"]], "mag %d" % G.mag)
		if not e.alive:
			break
	for i in 6:
		await frames(20)
		say("falls", e.dying, e.body.body_pos(), "bodies %s" % [get_tree().get_nodes_in_group("x").size()])
	say("result", G.stat)

## A whole fight with the player standing: do they come, see, shoot, take cover, and by what means?
func waves() -> void:
	G.held_back = false
	G.between = 0.1
	var modes := {}
	var did := {"over": 0, "slide": 0, "reload": 0, "butt": 0, "run": 0, "kneel": 0, "lean": 0}
	var was := {}
	var far := 0.0
	for t in int(main.args.get("n", "40")):
		for f in 60:
			await frames(1)
			for e in G.enemies:
				var now := [e.alive and e.over_t >= 0.0, e.alive and e.slid >= 0.0, e.alive and e.reload_t >= 0.0, e.alive and e.hit_t >= 0.0, e.alive and e.running, e.alive and e.kneels and e.crouch > 0.5, e.alive and absf(e.lean) > 0.5]
				var last: Array = was.get(e, [false, false, false, false, false, false, false])
				var k := 0
				for q: String in did:
					if now[k] and not last[k]:
						did[q] += 1
						if q == "over":
							say("over", e.over["from"], "to %s tall %.2f" % [e.over["to"], e.over["tall"]])
					k += 1
				was[e] = now
				if e.alive and G.site:
					var c: Vector3 = G.site.near(e.global_position)
					far = maxf(far, Vector2(c.x - e.global_position.x, c.z - e.global_position.z).length())
		G.hp = 100.0 if G.hp > 0 else G.hp
		if main.args.has("cull") and t % 6 == 5: # (some of them fall, so the waves go on)
			for e in G.enemies:
				if e.alive and randf() < 0.22:
					G.kill(e, Vector3.INF, Vector3.ZERO, false)
		for e in G.enemies:
			if e.alive:
				modes[e.mode] = modes.get(e.mode, 0) + 1
		if t % 5 == 4:
			var l := []
			for e in G.enemies:
				if e.alive:
					l.append("%s d%.0f v%.1f%s" % [e.mode, e.global_position.distance_to(P.global_position), Vector2(e.velocity.x, e.velocity.z).length(), " SEES" if e.sees else ""])
			say("t%d wave %d queue %d" % [t + 1, G.wave, G.queue], l, "hurt %.0f ago" % G.since_hit)
	say("modes", modes, "did %s" % did, "farthest off the ways %.2f" % far)

func nades() -> void:
	var e: Enemy = G.debug_spawn(31, -5.5)
	e.frozen = true
	await frames(20)
	P.pitch = 0.05
	G.throw_grenade("frag")
	var hp := G.hp
	for i in 20:
		await frames(15)
		say("t%.2f" % (i * 0.25), "live %d" % G.nades.live.size(), "enemy hp %.0f alive %s" % [e.hp, e.alive], "player %.0f" % G.hp, G.frag)
	G.throw_grenade("smoke")
	await frames(300)
	say("smoke clouds", G.nades.clouds.size(), G.nades.smoke_blocks(P.eye(), P.eye() + Vector3(-20, 0, 0)))
	say("stat", G.stat, hp)

func doors() -> void:
	P.respawn(Vector3(49.2, 0, 0.845), -PI / 2)
	await frames(10)
	var b := G.doors.nearest(P.global_position)
	say("near", b != null, "open", b and G.doors.is_open(b))
	for i in 3:
		G.use()
		await frames(110)
		say("used: open", G.doors.is_open(b), "openness", G.doors.openness(Vector3(53.5, 0, 0.845)), "angle %.2f" % G.doors._angle(b.leaves[0]))
	if not G.doors.is_open(b):
		G.use()
		await frames(110)
	P.force_move = Vector2(0, 1)
	await frames(100)
	say("walked in to", P.global_position, "inside", G.doors.inside(P.global_position) != null)
	P.force_move = Vector2.ZERO
	G.use()
	await frames(110)
	say("shut behind", not G.doors.is_open(b), G.doors.openness(P.global_position))
	P.yaw = PI / 2
	P.force_move = Vector2(0, 1)
	await frames(120)
	say("against the shut leaves", P.global_position)

## Every gun: taken, fired, emptied, reloaded.
func arsenal() -> void:
	var ids: Array = Weapons.ids
	var from := int(main.args.get("from", 0))
	for i in range(from, mini(ids.size(), from + int(main.args.get("n", 7)))):
		var id: String = ids[i]
		var sec: bool = Weapons.def(id)["slot"] == "secondary"
		Settings.put("secondary" if sec else "primary", id)
		G.loadout()
		if sec:
			G.switch_gun(1)
		await frames(80)
		var m0 := G.mag
		main.hud.firing = true
		main.hud.pulls += 1
		await frames(25)
		main.hud.firing = false
		var shot := m0 - G.mag
		await frames(60)
		G.mag = 0
		main.hud.pulls += 1
		var t := 0
		while G.mag == 0 and t < 600:
			await frames(1)
			t += 1
		while G.reload_t >= 0.0 and t < 900:
			await frames(1)
			t += 1
		say(id, G.gun["fire"], "shot %d" % shot, "reload %.2f s -> mag %d of %s, reserve %d" % [t / 60.0, G.mag, G.gun["mag"], G.reserve])

func walk() -> void:
	for d in [Vector2(0, 0.6), Vector2(0, 1), Vector2(0.6, 0)]:
		P.respawn(Vector3(40, 0, -4.6), PI / 2)
		P.force_move = d
		P.run_latched = d.y > 0.9
		await frames(120)
		say("walk", d, P.global_position, "speed %.2f floor %s" % [P.speed, P.is_on_floor()])
	P.force_move = Vector2(0, 1)
	await frames(30)
	say("slide", P.try_slide(), P.global_position)
	await frames(60)
	say("after", P.global_position, P.crouch)
	P.respawn(Vector3(0, 0, -60), 0)
	P.force_move = Vector2(0, 1)
	P.run_latched = true
	await frames(180)
	say("to the quay's end", P.global_position)

## Every gun on the arsenal's turntable, from its left (--guns=a,b --yaw=radians --size=WxH).
func rack() -> void:
	main.world.visible = false
	var u := (main.args.get("size", "900x320") as String).split("x")
	var show := Showcase.new(1.0)
	var top := CanvasLayer.new()
	top.layer = 100
	main.add_child(top)
	top.add_child(show)
	show.size = Vector2(int(u[0]), int(u[1]))
	Weapons.boot()
	var fits: PackedStringArray = (main.args.get("fit", "") as String).split(";") # (several ways to wear it, one after another)
	for id: String in (main.args["guns"] as String).split(",") if main.args.has("guns") else PackedStringArray(Weapons.ids):
		for i in fits.size():
			Mounts.strip(id)
			main.args["fit"] = fits[i]
			if fits[i] != "":
				_fit(id)
			show.show_gun(id)
			show._idle = -99.0
			show._yaw = float(main.args.get("yaw", "0"))
			show._tilt = float(main.args.get("tilt", "0"))
			await frames(4)
			await RenderingServer.frame_post_draw
			show.texture.get_image().save_png("%s_%s%s.png" % [main.args.get("out", "/tmp/rack"), id, "" if i == 0 else "_%d" % i])
			say("SNAP", id)

## At the eye through each sight a gun may wear: --guns=a,b --sights=micro,tube (all) --fit= --hip (from the hip too)
func sights() -> void:
	await _first("ar15")
	for id: String in (main.args["guns"] as String).split(",") if main.args.has("guns") else PackedStringArray(Weapons.ids):
		var second: bool = Weapons.def(id)["slot"] == "secondary"
		Mounts.strip(id)
		_fit(id)
		Settings.put("secondary" if second else "primary", id)
		G.loadout()
		G.slot = 1 if second else 0
		G._take(true)
		var all := Mounts.choices(id, "sight").map(func(c: Array) -> String: return c[0])
		for s: String in (main.args["sights"] as String).split(",") if main.args.has("sights") else PackedStringArray(all):
			if s not in all:
				continue
			Mounts.put(id, "sight", s)
			if main.args.has("at"):
				Mounts.put(id, "at", float(main.args["at"]))
			P.vm.refit(true)
			P.vm._swap = 1.0
			P.vm._draw = 1.0
			if main.args.has("hip"):
				main.hud.aim = false
				await frames(20)
				await snap("%s_%s_hip" % [id, s])
			main.hud.aim = true
			P.vm.aim = 1.0
			await frames(14)
			var L: Dictionary = P.vm.K["line"]
			say("%s %s eye %.0f mm behind, short L %.0f R %.0f mm" % [id, s, float(L["dist"]) * 1000.0, float(P.vm.short.get("L", 0.0)) * 1000.0, float(P.vm.short.get("R", 0.0)) * 1000.0])
			await snap("%s_%s" % [id, s])
	main.hud.aim = false

## The fight behind the loading screen leaves all as it was: health, count, records, and the yard's things.
func rehearsal() -> void:
	G.held_back = false
	var tell := func() -> Dictionary:
		var at := Vector3.ZERO
		for b in main.get_node("Props").bodies:
			at += b.global_position
		return {"hp": G.hp, "stat": G.stat.duplicate(), "saved": Progress.P.duplicate(true), "ammo": [G.mag, G.reserve], "nades": [G.nades.live.size(), G.nades.clouds.size()],
			"props": at.snappedf(0.05), "player": P.global_position.snappedf(0.02), "wave": G.wave, "alive": G.alive(), "dead": G.dead, "held": G.held_back, "third": P.third, "rounds": Bullets.I.live.size()}
	G.between = 99.0 # (no wave of its own meanwhile)
	await frames(120) # (all come to rest first)
	var a: Dictionary = tell.call()
	await G.rehearse(func() -> void:
		for i in 60: # (a second to each: a slow machine)
			await get_tree().process_frame)
	var b: Dictionary = tell.call()
	for k: String in a:
		say("%-7s %s" % [k, "the same" if str(a[k]) == str(b[k]) else "CHANGED %s -> %s" % [a[k], b[k]]])

func nades2() -> void:
	var e: Enemy = G.debug_spawn(33, -4.6)
	e.frozen = true
	await frames(20)
	P.pitch = -0.35
	G.throw_grenade("frag")
	for i in 16:
		await frames(15)
		var at := []
		for n in G.nades.live:
			at.append(n.rb.global_position if "rb" in n else n)
		say("t%.2f" % (i * 0.25), at, "enemy %s hp %.0f alive %s" % [e.global_position, e.hp, e.alive], "player %.0f" % G.hp)
	say("stat", G.stat)

func doors2() -> void:
	P.respawn(Vector3(49.2, 0, 0.845), -PI / 2)
	await frames(10)
	var b := G.doors.nearest(P.global_position)
	say("box at", b.at, "centre", b.c)
	G.use()
	await frames(100)
	P.force_move = Vector2(0, 1)
	await frames(150)
	P.force_move = Vector2.ZERO
	say("in at", P.global_position)
	var n := G.doors.nearest(P.global_position)
	say("nearest from in there", n == b, "want", b.want)
	P.yaw = PI / 2
	P.force_move = Vector2(0, 1)
	await frames(60)
	P.force_move = Vector2.ZERO
	say("back to", P.global_position, G.doors.nearest(P.global_position) == b)
	G.use()
	await frames(120)
	say("shut", not G.doors.is_open(b), b.want, [G.doors._angle(b.leaves[0]), G.doors._angle(b.leaves[1])])
	P.force_move = Vector2(0, 1)
	await frames(100)
	say("against the shut leaves", P.global_position)

func slide() -> void:
	P.respawn(Vector3(40, 0, -4.6), PI / 2)
	P.force_move = Vector2(0, 1)
	P.run_latched = true
	await frames(90)
	var x := P.global_position.x
	say("slide", P.try_slide(), P.speed)
	for i in 6:
		await frames(10)
		say("  ", "%.2f m, speed %.1f, crouch %.2f, slide %.2f" % [x - P.global_position.x, P.speed, P.crouch, P.slide_k()])

## What a frame asks of the card: draws, triangles, and each viewport's own time (add --gpu-profile
## before the "--" for the time of every pass).
func prof() -> void:
	var vps := {"main": main.eye.get_viewport_rid()}
	if main.mirror:
		vps["mirror"] = main.mirror.get_viewport_rid()
	for v: RID in vps.values():
		RenderingServer.viewport_set_measure_render_time(v, true)
	await frames(int(main.args.get("first", "8")))
	for n: String in vps:
		var v: RID = vps[n]
		var row := {}
		for t in [["seen", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE], ["shadow", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]]:
			row[t[0]] = [RenderingServer.viewport_get_render_info(v, t[1], RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME), RenderingServer.viewport_get_render_info(v, t[1], RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(v, t[1], RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]
		say(n, "objects/draws/triangles", row, "cpu %.2f gpu %.1f ms" % [RenderingServer.viewport_get_measured_render_time_cpu(v), RenderingServer.viewport_get_measured_render_time_gpu(v)])
	say("frame", "setup %.2f ms" % RenderingServer.get_frame_setup_time_cpu(), "vram %.0f MB (textures %.0f)" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])

## The game's own time a frame, without the picture (headless): --foes=<n> soldiers near and awake,
## then with each part stopped in turn.
func cpu() -> void:
	G.held_back = true
	for i in int(main.args.get("foes", "6")):
		G.debug_spawn(P.global_position.x - 8.0 - 3.0 * i, P.global_position.z + (2.0 if i % 2 else -2.0))
	if main.args.has("dead"): # (as many of the dead after him)
		var o: Outbreak = G.undead
		while main.site.places().is_empty():
			await frames(10)
		for i in int(main.args["dead"]):
			var at: Vector3 = main.site.places()[i * 7 % main.site.places().size()]
			o.debug_spawn(at, ["walker", "runner"][i % 2], String(Horde.NAMES[i % 7]))
	await frames(30)
	var each := int(main.args.get("each", "60"))
	var kept := {}
	for k: String in ["all", "enemies", "Player", "Game", "Game/Outbreak", "Hud", "Fx", "Props", "Doors", "Lamps", "Air", "Mirror", "Storm", "Assist", "Grenades", "Bullets", "Debris", "Sfx", "main"]:
		var off: Array[Node] = []
		if k == "enemies":
			for e in G.enemies:
				off.append(e)
		elif k == "main":
			main.set_process(false)
		elif k != "all":
			if not main.has_node(k):
				continue
			off.append(main.get_node(k))
		for n in off:
			kept[n] = n.process_mode
			n.process_mode = Node.PROCESS_MODE_DISABLED
		await frames(4)
		var took := PackedFloat32Array()
		for i in each:
			G.hp = G.full_hp
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			took.append((Time.get_ticks_usec() - t0) / 1000.0)
		took.sort()
		say(k, "without it a frame takes %.2f ms (worst %.2f)" % [took[each / 2], took[each - 1]])
		for n in off:
			n.process_mode = kept[n]
		main.set_process(true)

## What a fight costs: the frame at rest, with the dead on the ground (--dead=<n>), firing at the yard and
## firing over the dead, each measured for --each frames. Headless it tells the game's own time; drawn, the
## card's too, and with --out= it keeps a picture of each.
func strain() -> void:
	var vps := {"main": main.eye.get_viewport_rid()}
	if main.mirror:
		vps["mirror"] = main.mirror.get_viewport_rid()
	for v: RID in vps.values():
		RenderingServer.viewport_set_measure_render_time(v, true)
	var each := int(main.args.get("each", "8"))
	var fps := float(main.args.get("rate", "30"))
	var measure := func(what: String) -> void:
		var p := 0.0
		var top := 0.0
		var gpu := {"main": 0.0, "mirror": 0.0}
		var cpu := {"main": 0.0, "mirror": 0.0}
		var left := [0, 0, 0]
		print("== ", what)
		for i in each:
			G.hp = G.full_hp
			G.mag = maxi(G.mag, 20)
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			var a := (Time.get_ticks_usec() - t0) / 1000.0
			p += a
			top = maxf(top, a)
			for n: String in vps:
				gpu[n] += RenderingServer.viewport_get_measured_render_time_gpu(vps[n])
				cpu[n] += RenderingServer.viewport_get_measured_render_time_cpu(vps[n])
		var row := {}
		for n: String in vps:
			var r := []
			for t in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
				r.append(RenderingServer.viewport_get_render_info(vps[n], t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
				r.append(RenderingServer.viewport_get_render_info(vps[n], t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			row[n] = r
		left = [Fx.I.puffs.size(), Fx.I.bits.size(), Fx.I.sparks.size()]
		say(what, "frame %.2f (worst %.2f) ms" % [p / each, top], "gpu %.0f + %.0f cpu %.2f + %.2f ms" % [gpu["main"] / each, gpu["mirror"] / each, cpu["main"] / each, cpu["mirror"] / each], "draws/tris %s" % row, "smoke, drops, sparks %s bodies awake %d, pipelines made %s" % [left, _awake(), _compiled()])
		if main.args.has("out"):
			await snap(what)
	var dt := 1.0 / fps
	for k: String in String(main.args.get("off", "")).split(",", false):
		if k == "enemies":
			for e in G.enemies:
				e.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			main.get_node(k).process_mode = Node.PROCESS_MODE_DISABLED
	await frames(int(main.args.get("first", "8")))
	var f0 := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	var side := Vector3(-f0.z, 0, f0.x)
	var at := func(m: float, s: float, h: float) -> Vector3: return P.global_position + f0 * m + side * s + Vector3(0, h, 0)
	if not main.args.has("list"):
		await measure.call("rest")
	if main.args.has("yard"): # (fired at the yard first)
		_aim_at(at.call(9.0, float(main.args.get("yard", "0")), 0.1))
		main.hud.firing = true
		await frames(int(1.6 / dt))
		await measure.call("fire")
		main.hud.firing = false
		_aim_at(at.call(9.0, 0.0, 1.0))
	var foes := []
	if main.args.get("dead", "5") == "0":
		return
	for i in int(main.args.get("dead", "5")):
		var q: Vector3 = at.call(3.2 + 1.5 * i, -1.3 if i % 2 else 1.1, 0.0)
		var e: Enemy = G.debug_spawn(q.x, q.z)
		e.frozen = true
		foes.append(e)
	await frames(4)
	for e: Enemy in foes:
		for k in 3: # (as three rounds would leave him)
			Fx.I.impact(e.global_position + Vector3(0, 1.2, 0), -f0, "body", f0)
		G.kill(e, e.global_position + Vector3(0, 1.3, 0), f0 * 25.0, false)
	await frames(int(0.4 / dt))
	await measure.call("falling")
	await frames(int(float(main.args.get("lie", "1.6")) / dt))
	await measure.call("dead")
	if main.args.has("list"):
		await seen()
		return
	_aim_at(at.call(7.0, 0.3, 0.1))
	main.hud.firing = true
	await frames(int(1.6 / dt))
	await measure.call("fireover")
	main.hud.firing = false

## Pipelines built so far, by what asked for them (the last two stop the frame that needs them).
func _compiled() -> Array:
	return [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION].map(func(k: int) -> int: return RenderingServer.get_rendering_info(k))

func _awake() -> int:
	var n := 0
	for rb: RigidBody3D in main.find_children("*", "RigidBody3D", true, false):
		n += int(not rb.sleeping and not rb.freeze)
	return n

## Who throws a shadow, and with how many triangles.
func casters() -> void:
	var rows := []
	var sum := 0
	for g: GeometryInstance3D in main.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not g.is_visible_in_tree():
			continue
		var m: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
		if m == null:
			continue
		var t := 0
		for i in m.get_surface_count():
			var a := m.surface_get_arrays(i)
			t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
		var c: int = g.multimesh.instance_count if g is MultiMeshInstance3D else 1
		sum += t * c
		rows.append([t * c, c, t, m.get_surface_count(), str(main.get_path_to(g)), (g.global_transform * g.get_aabb()).size.snapped(Vector3.ONE * 0.1)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	say("casters", rows.size(), sum)
	for r: Array in rows.slice(0, int(main.args.get("n", "45"))):
		say(r)

## Do the drops get from the lamps (drops.gdshaderinc) what the engine gives any surface there? A
## sheet a metre and a half over the yard, lit by the one and by the other.
func dropcal() -> void:
	var src := """shader_type spatial;
render_mode %s cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;
varying vec3 v_l;
varying vec3 v_p;
vec3 phase(vec3 got, float c) { return got; }
#include "res://shaders/drops.gdshaderinc"
void vertex() { v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { %s }
%s"""
	var sv := SubViewport.new()
	sv.size = Vector2i(320, 160)
	sv.use_hdr_2d = true
	sv.positional_shadow_atlas_size = 8192
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var cam := Camera3D.new()
	cam.fov = 37.0
	cam.cull_mask = 1 << 31 | 0xFFA00 # (and the floods' maps of the yard: tools/shade.gd)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	cam.environment = e
	sv.add_child(cam)
	cam.look_at_from_position(Vector3(20, 90, 0), Vector3(20, 0, 0), Vector3.FORWARD)
	cam.far = 200.0
	cam.current = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 60)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.layers = 1 << 31
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(20, 1.5, 0)
	add_child(mi)
	var rain: Rain = main.get_node("Rain")
	for l in main.world.find_children("*", "SpotLight3D", true, false):
		l.layers |= 1 << 31
	var im := []
	for k: int in [1, 0]:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = src % ["unshaded," if k else "", "ALBEDO = lamps(v_p, vec3(0.0, -1.0, 0.0)) * 0.02;" if k else "ALBEDO = vec3(0.02);", "" if k else "void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION; }"]
		for u in ["floods", "cookie", "lamp_count", "lamp_at", "lamp_col", "lamp_turn", "lamp_cone"]:
			m.set_shader_parameter(u, rain._mats[0].get_shader_parameter(u))
		mi.material_override = m
		await frames(5)
		im.push_front(sv.get_texture().get_image())
	im[0].convert(Image.FORMAT_RGBF)
	im[1].convert(Image.FORMAT_RGBF)
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for y in 160:
		for x in 320:
			var p: Color = im[0].get_pixel(x, y)
			var q: Color = im[1].get_pixel(x, y)
			a += Vector3(p.r, p.g, p.b)
			b += Vector3(q.r, q.g, q.b)
	say("engine %s ours %s ratio %s" % [a / 51200.0, b / 51200.0, b / a])
	for q in [[160, 80], [100, 70], [220, 70], [60, 20], [160, 140]]:
		say(q, im[0].get_pixel(q[0], q[1]), im[1].get_pixel(q[0], q[1]))
	for i in 2:
		im[i].adjust_bcs(6.0, 1.0, 1.0)
		im[i].convert(Image.FORMAT_RGB8)
		im[i].save_png(String(main.args["out"]) + "_%d.png" % i)

## What the eye and the ground's mirror draw, the heaviest first.
func seen() -> void:
	for c: Camera3D in [P.cam, main.mirror.cam]:
		var rows := {}
		var sum := 0
		var n := 0
		for g: GeometryInstance3D in main.find_children("*", "GeometryInstance3D", true, false):
			if not g.is_visible_in_tree() or (g.layers & c.cull_mask) == 0 or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var m: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
			if m == null:
				continue
			var b: AABB = g.global_transform * g.get_aabb()
			if c.get_frustum().any(func(q: Plane) -> bool: return q.distance_to(b.get_support(-q.normal)) > 0.0):
				continue
			var t := 0
			for i in m.get_surface_count():
				var a := m.surface_get_arrays(i)
				t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
			if g is MultiMeshInstance3D:
				t *= g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
			sum += t
			n += 1
			var k := str(main.get_path_to(g))
			if k.begins_with("World/"):
				var mt := g.material_override
				k = "World " + (String(mt.shader.resource_path).get_file() if mt is ShaderMaterial else str(mt.resource_name if mt else "")) + (" multi" if g is MultiMeshInstance3D else "")
			var r: Array = rows.get(k, [0, 0, k])
			r[0] += t
			r[1] += 1
			rows[k] = r
		say(c.get_parent().name, n, "things", sum, "triangles")
		var all := rows.values()
		all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for r: Array in all.slice(0, int(main.args.get("n", "16"))):
			say(r)

## Which part of the game costs a pass: parts stopped one after another, a mark printed before each.
func proftrace() -> void:
	await frames(6)
	for k in String(main.args.get("do", "main,Storm,Air,Mirror,mirror,Lamps,Player,Game,Rain,meter")).split(","):
		say("OFF", k)
		match k:
			"main": main.set_process(false)
			"mirror": main.mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
			"meter": P.cam.compositor = null
			"unshadowed":
				for l in main.world.find_children("*", "Light3D", true, false):
					l.shadow_enabled = false
			"rain": main.get_node("Rain").visible = false
			"lights":
				for l in main.world.find_children("*", "Light3D", true, false):
					l.visible = false
			"world": main.world.visible = false
			"ground": main.world.ground_mat.shader = load("res://shaders/glass.gdshader")
			"none": pass
			_: main.get_node(k).process_mode = Node.PROCESS_MODE_DISABLED
		await frames(int(main.args.get("each", "3")))
	say("frame")

## One start, many pictures: --seq=base,nomirror,nossr,nofog,... (each toggles off, is taken, and is put back)
func seq() -> void:
	main.get_node("Post").visible = not main.args.has("nopost")
	var fr := int(main.args.get("each", "4"))
	await frames(int(main.args.get("first", "6")))
	for k in String(main.args.get("seq", "base")).split(","):
		var e: Environment = main.env
		var undo := func() -> void: pass
		match k:
			"nomirror":
				main.world.ground_mat.set_shader_parameter("mirror_on", 0.0)
				undo = func() -> void: main.world.ground_mat.set_shader_parameter("mirror_on", 1.0)
			"nossr":
				e.ssr_enabled = false
				undo = func() -> void: e.ssr_enabled = true
			"nofog":
				e.volumetric_fog_enabled = false
				undo = func() -> void: e.volumetric_fog_enabled = true
			"nohalo":
				for h in main.get_node("Lamps").heads:
					h.halo.visible = false
				undo = func() -> void:
					for h in main.get_node("Lamps").heads:
						h.halo.visible = true
			"noglow":
				e.glow_enabled = false
				undo = func() -> void: e.glow_enabled = true
			"notaa":
				main.eye.use_taa = false
				undo = func() -> void: main.eye.use_taa = true
			"noao":
				e.ssao_enabled = false
				undo = func() -> void: e.ssao_enabled = true
			"norain":
				main.get_node("Rain").visible = false
				undo = func() -> void: main.get_node("Rain").visible = true
		await frames(fr)
		await snap(k)
		undo.call()
	say("meter", main.meter.value if main.meter else 0.0, main.env.tonemap_exposure)

## The same smoke, drops, sparks and stains every time, held still, and what they cost to draw:
## --do=near (a long burst's smoke before the lens),cloud,stain
func still() -> void:
	main.hud.visible = false
	main.storm.still = true
	Settings.put("view", 0)
	P.third = 0.0
	await frames(6)
	var vp: RID = main.eye.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var f := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	var side := Vector3(-f.z, 0, f.x)
	Fx.I.process_mode = Node.PROCESS_MODE_DISABLED
	for d in String(main.args.get("do", "none,near,cloud,stain")).split(","):
		seed(7)
		Fx.I.clear()
		var o := P.eye()
		match d:
			"near":
				for i in 22:
					Fx.I.muzzle_smoke(o + f * randf_range(0.7, 1.1) + side * randf_range(0.0, 0.3) + Vector3(0, randf_range(-0.12, 0.12), 0), 1.0)
					Fx.I.puffs[-1].age = Fx.I.puffs[-1].life * i / 22.0
			"cloud":
				for i in 30:
					var q := Fx.I.puff(o + f * randf_range(4, 9) + side * randf_range(-4, 4) + Vector3(0, randf_range(-1.5, 1.5), 0), Vector3.ZERO, 0.6, randf_range(2.4, 4.2), Vector3(0.5, 0.48, 0.46), 0.8, 6.0)
					q.age = randf_range(0.5, 4.0)
			"clean", "stain":
				P.pitch = -0.75
				if d == "clean":
					await frames(2)
					o = P.eye()
				for i in (60 if d == "stain" else 0):
					Fx.I.decal(Fx.K_BLOOD, Vector3(o.x, 0, o.z) + f * randf_range(0.9, 2.6) + side * randf_range(-1.1, 1.1), Vector3.UP, randf_range(0.1, 0.28))
				if d == "stain":
					Fx.I.pool(Vector3(o.x, 0, o.z) + f * 1.9)
				Fx.I._decal_mat.set_shader_parameter("now", Fx.I._t + 20.0)
		Fx.I._do_puffs(0.0)
		await frames(3)
		var g := 0.0
		for i in 3:
			await get_tree().process_frame
			g += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 3.0
		say(d, "gpu %.0f ms" % g)
		await snap(d)

## What burns, in the yard's own light: --do=fire,fpfire,blast,smoke,strike,enemy
## (--no=spark,drop,smoke6,streak,decal: without those of the effects' layers)
func fxlook() -> void:
	main.get_node("Storm").still = true
	for n in String(main.args.get("no", "")).split(",", false):
		for c in Fx.I.get_children():
			if c is MultiMeshInstance3D and (c.material_override as ShaderMaterial).shader.resource_path.ends_with("/%s.gdshader" % n):
				c.visible = false
	if main.args.has("no"):
		main.hud.visible = false
	await frames(5)
	for d in String(main.args.get("do", "fire,blast,strike")).split(","):
		match d:
			"fire", "fpfire":
				if d == "fpfire":
					Settings.put("view", 0)
					P.third = 0.0
					await frames(4)
				main.hud.firing = true
				main.hud.pulls += 1
				for i in 3:
					await frames(1)
					await snap("%s%d" % [d, i])
				main.hud.firing = false
				await frames(4)
			"fpaim", "fpinspect", "fpreload", "fpnade", "fpdown":
				Settings.put("view", 0)
				P.third = 0.0
				if main.args.has("gun"):
					G.vm.set_weapon(String(main.args["gun"]), true)
				main.hud.aim = d == "fpaim"
				await frames(4)
				match d:
					"fpinspect": G.vm.inspect()
					"fpreload": G.vm.start_reload(true)
					"fpnade": G.vm.throw_grenade("frag")
					"fpdown": P.pitch = -0.9
				for i in 2:
					await frames(8 if d != "fpaim" else 6)
					await snap("%s%d" % [d, i])
				main.hud.aim = false
				P.pitch = 0.0
			"blast":
				G.nades.throw("frag", P.global_position + Vector3(-9, 0.4, 1.5), Vector3.ZERO)
				(G.nades.live[-1]).t = 99.0
				for i in 5:
					await frames([1, 1, 2, 4, 8][i])
					await snap("%s%d" % [d, i])
			"smoke":
				G.nades.throw("smoke", P.global_position + Vector3(-9, 0.4, 1.5), Vector3.ZERO)
				(G.nades.live[-1]).t = 99.0
				for i in 4:
					await frames([3, 5, 10, 12][i])
					await snap("%s%d" % [d, i])
			"strike":
				main.get_node("Storm").still = false
				main.get_node("Storm").strike()
				for i in 3:
					await frames(2)
					await snap("%s%d" % [d, i])
				main.get_node("Storm").still = true
			"enemy":
				var e: Enemy = G.debug_spawn(P.global_position.x - 7.0, P.global_position.z - 1.0)
				e.frozen = true
				await frames(6)
				await snap(d)
	say("meter", main.meter.value if main.meter else 0.0, main.env.tonemap_exposure)

## A soldier from a fixed camera: --do=frozen,hunt,crouch,wound,down,die,arm
func looksoldier() -> void:
	main.hud.visible = false
	main.storm.still = true # (no bolt to dazzle the camera between two pictures to be compared)
	var c := Camera3D.new()
	c.fov = 36
	c.compositor = P.cam.compositor # (its own light meter, or it keeps the first frame's reading)
	c.cull_mask = P.cam.cull_mask
	main.add_child(c)
	c.current = true
	if main.args.has("bare"): # (a floor to stand on, only where the yard's own is not there)
		var fl := MeshInstance3D.new()
		fl.mesh = PlaneMesh.new()
		fl.scale = Vector3(6, 1, 6)
		fl.position = Vector3(30, 0, -4.6)
		main.add_child(fl)
	for d in String(main.args.get("do", "frozen")).split(","):
		var e: Enemy = G.debug_spawn(30, -4.6)
		e.frozen = d != "hunt"
		var n := 3
		if d == "die":
			await frames(12)
			e.die(e.global_position + Vector3(0, 1.3, 0), Vector3(-38, 6, 8))
			n = 6
		if d == "down":
			await frames(12)
			e.go_down()
			n = 6
		for i in n:
			await frames(10)
			var o := e.global_position + Vector3(0, 0.9, 0)
			if d in ["die", "down"]:
				o = Vector3(e.global_position.x, 0.6, e.global_position.z)
			c.look_at_from_position(o + Vector3(2.6, 0.5, 2.4), o)
			main.lum_now()
			await frames(1)
			await snap("%s%d" % [d, i])
			say("light", main._lum, "metered", main.meter.value, "exposure %s" % main.env.tonemap_exposure)
			if d == "down":
				c.look_at_from_position(o + Vector3(3.5, 0.1, 0), o)
				await frames(1)
				await snap("%s%ds" % [d, i])
		say(d, e.global_position, e.mode, e.alive)
		e.queue_free()
		G.enemies.erase(e)
		await frames(3)

## The hour and the weather changed while playing: --do=<hour>_<weather>,...
func skies() -> void:
	main.hud.visible = false
	await frames(10)
	for d in String(main.args.get("do", "dia_seco,noche_lluvia,dia_lluvia,noche_seco")).split(","):
		Settings.put("hour", d.get_slice("_", 0))
		Settings.put("weather", d.get_slice("_", 1))
		await frames(int(main.args.get("each", "26")))
		say("%s lum %.2f exposure %.3f pre %.3f mirror %s" % [d, main._lum, main.env.tonemap_exposure, main.pre, main.mirror.render_target_update_mode])
		await snap("sky_" + d)

## The HUD and every page of the menu: --do=hud,pause,<a section>,death,edit
func lookui() -> void:
	var U: Hud = main.hud
	var M: Menu = U.menu
	G.paused = false
	if main.args.has("fit"):
		_fit(main.args.get("gun", "ar15"))
	M._sheet = main.args.has("sheet")
	await frames(8)
	for d in String(main.args.get("do", "hud,pause,all,death")).split(","):
		match d:
			"hud":
				U.banner("OLEADA 3", "6 enemigos", 3.0)
				U.toast("Granada de humo")
				U.damage(P.global_position + Vector3(4, 0, 2), 30.0)
				U.hit_marker(false, true)
				var e: Enemy = G.debug_spawn(P.global_position.x - 12, P.global_position.z + 1)
				e.frozen = true
				await frames(6)
			"pause":
				M.pause()
			"death":
				U.show_death(Progress.save_game({"wave": 4, "kills": 17, "headshots": 5, "shots": 160, "hits": 61, "time": 312.0}), 160)
			"edit":
				M.hide_all()
				U.edit_layout()
			"all":
				for s in Settings.SECTIONS:
					M._sec = s
					M.settings()
					await frames(4)
					await snap("ui_" + s.to_ascii_buffer().hex_encode().left(8))
				continue
			_ when d in Settings.SECTIONS:
				M._sec = d
				M.settings()
		await frames(4)
		await snap("ui_" + d)

## Rounds into each part of a soldier that is let act: what they do to him after.
func hurtai() -> void:
	for part in [["thigh", 1.0], ["forearm", -1.0], ["arm", 1.0]]:
		var e: Enemy = G.debug_spawn(20, -4.6)
		await frames(20)
		for i in 3:
			e.wound(part[0], part[1], 18.0)
		say(part[0], "W", {"L": e.body.W["legL"], "R": e.body.W["legR"], "aL": e.body.W["armL"], "aR": e.body.W["armR"], "un": e.body.W["unarmed"]}, e.mode, e.role)
		var modes := {}
		var far := 0.0
		var from := e.global_position
		var shots: int = e.bursts
		for t in 12:
			await frames(60)
			G.hp = 100.0
			modes[e.mode] = modes.get(e.mode, 0) + 1
			far = maxf(far, e.global_position.distance_to(from))
		say("  12 s later", modes, "moved %.1f" % far, "speed %.1f" % e.speed, "bursts %d gun loose %s" % [e.bursts - shots, e.body._loose_gun])
		e.alive = false
		e.bury()
		await frames(5)

## The floodheads shot out one by one, then a new game after a death.
func darkness() -> void:
	var at := P.global_position
	say("light", "%.2f" % G.lamps.light_at(at), "heads", G.lamps.heads.size())
	for h in G.lamps.heads:
		var p := Vector3(h.pos.x, Lamps.MAST_H - 0.6, h.pos.z)
		var o := p + Vector3(12, -14, 3)
		var c := G.lamps.raycast(o, (p - o).normalized(), 60.0)
		for i in 3:
			G.lamp_hit(h, p)
		await frames(50)
		say("out", h.i, "found by a ray %s" % (not c.is_empty() and c[0] == h), "light %.2f" % G.lamps.light_at(at), "energy %.3f" % h.light.light_energy)
	say("dark", G.lamps.dark(), "stat", G.stat["lightsOut"])
	G.held_back = false
	for i in 3:
		G.between = 0.1
		await frames(240)
		G.hurt_player(500.0, at + Vector3(5, 1, 0))
		await frames(200)
		say("dead", G.dead, "page", main.hud.menu._kind, "enemies %d" % G.alive())
		G.restart()
		await frames(30)
		say("again", G.hp, "dead %s wave %d" % [G.dead, G.wave], "mag %d" % G.mag, "lamps out %d page '%s' at %s" % [G.lamps.dark(), main.hud.menu._kind, P.global_position])

## Played by itself: runs, turns, shoots what it sees, throws, opens doors. For errors.
func robot() -> void:
	G.held_back = false
	G.between = 0.1
	var U: Hud = main.hud
	Settings.put("view", int(main.args.get("view", "0")))
	P.third = float(Settings.v["view"])
	var secs := int(main.args.get("n", "60"))
	for t in secs * 6:
		await frames(10)
		if G.dead:
			await frames(150)
			say("died in wave", G.wave, "at %d s" % (t / 6), G.stat["kills"])
			G.restart()
			continue
		var best: Enemy = null
		for e in G.enemies:
			if e.alive and (best == null or e.global_position.distance_to(P.global_position) < best.global_position.distance_to(P.global_position)):
				best = e
		if best and best.global_position.distance_to(P.global_position) < 45.0 and best.sees:
			_aim_at(best.global_position + Vector3(0, 0.4 if best.downed else 1.2, 0))
			P.force_move = Vector2.ZERO
			U.aim = true
			U.firing = t % 3 != 0
			U.pulls += 1
		else:
			U.aim = false
			U.firing = false
			var path := G.find_path(P.global_position, best.global_position if best else Vector3(randf_range(-40, 40), 0, -4))
			if path.size() > 1:
				var k := mini(2, path.size() - 1)
				if G.site:
					k = 1
					while k < path.size() - 1 and Enemy.flat(path[k] - P.global_position).length() < 0.4:
						k += 1
				var d := Enemy.flat(path[k] - P.global_position)
				P.yaw = atan2(-d.x, -d.y)
				P.pitch = 0.0
			P.force_move = Vector2(0, 1)
		if t % 50 == 20:
			G.throw_grenade("frag" if t % 100 < 50 else "smoke")
		if t % 40 == 11:
			G.reload()
		if t % 45 == 30:
			G.switch_gun()
		if t % 35 == 5:
			G.use()
		if t % 60 == 59 and G.site:
			for e in G.enemies:
				if e.alive:
					say("   foe", e.mode, "at %s, %.1f m, sees %s" % [e.global_position.snapped(Vector3.ONE * 0.1), e.global_position.distance_to(P.global_position), e.sees], "bursts %d" % e.bursts)
		if t % 60 == 59:
			say("t%d wave %d" % [(t + 1) / 6, G.wave], "kills %d hits %d/%d" % [G.stat["kills"], G.stat["hits"], G.stat["shots"]], "hp %.0f" % G.hp, "at %s" % P.global_position, "nodes %d obj %d" % [get_tree().get_node_count(), Performance.get_monitor(Performance.OBJECT_COUNT)])

## Over the shoulder: does a round land where the camera's middle points, near and far?
func tpaim() -> void:
	Settings.put("view", 1)
	P.third = 1.0
	for aim in [false, true]:
		for x in [35.0, 28.0, 10.0, -15.0]:
			var e: Enemy = G.debug_spawn(x, -4.6)
			e.frozen = true
			main.hud.aim = aim
			await frames(50)
			for k in 4:
				var d := e.global_position + Vector3(0, 1.2, 0) - P.cam.global_position
				var f := -P.cam.global_basis.z
				P.yaw += wrapf(atan2(-d.x, -d.z) - atan2(-f.x, -f.z), -PI, PI)
				P.pitch += atan2(d.y, Vector2(d.x, d.z).length()) - asin(f.y)
				await frames(12)
			var tgt := e.global_position + Vector3(0, 1.2, 0)
			var q := (tgt - P.cam.global_position)
			say("  off by %.3f m" % (q - (-P.cam.global_basis.z) * q.dot(-P.cam.global_basis.z)).length(), "vm.aim %.2f" % G.vm.aim, "x %.3f y %.3f" % [q.dot(P.cam.global_basis.x), q.dot(P.cam.global_basis.y)], "ray", Phys.ray(P, P.cam.global_position + q.normalized() * 2.6, tgt, Phys.SOLID).get("position", "clear"))
			var h0: int = G.stat["hits"]
			var s0: int = G.stat["shots"]
			var hp0 := e.hp
			for i in 4:
				main.hud.pulls += 1
				main.hud.firing = true
				await frames(2)
				main.hud.firing = false
				await frames(40)
				if not e.alive:
					break
			say("aim %s at %.0f m" % [aim, e.global_position.distance_to(P.global_position)], "hits %d of %d" % [G.stat["hits"] - h0, G.stat["shots"] - s0], "hp %.0f to %.0f" % [hp0, e.hp])
			e.alive = false
			e.bury()
			await frames(4)
			G.mag = 30

## What lies loose in the yard: it rests where it was put, and a round moves each kind.
func loose() -> void:
	var props := main.get_node("Props") as Props
	var from := []
	for b in props.bodies:
		from.append(b.global_position)
	await frames(240)
	var asleep := 0
	for i in props.bodies.size():
		var b := props.bodies[i]
		asleep += int(b.sleeping)
		var d: float = b.global_position.distance_to(from[i])
		if d > 0.12 or b.global_position.y < 0.03:
			say("moved", b.get_meta("prop"), from[i], "%.2f m" % d, b.global_position)
	say("bodies", props.bodies.size(), "asleep", asleep)
	var done := {}
	for i in range(props.bodies.size() - 1, -1, -1):
		var b := props.bodies[i]
		var kind: String = b.get_meta("prop")
		if done.has(kind):
			continue
		done[kind] = true
		var at := b.global_position
		var eye := at + Vector3(2.5, 1.2, 2.0)
		var hit := Phys.ray(P, eye, at, 0xFFFF)
		Bullets.I.shoot(eye, (at + Vector3(0, 0.05, 0) - eye).normalized(), G.gun, null, eye)
		await frames(90)
		say("shot", kind, hit.get("collider", null) == b, "went %.2f m" % b.global_position.distance_to(at))

## The laser and the light where they shine: --gun= --side=laser,light --view=0,1 (first, third)
func beams() -> void:
	var gun: String = main.args.get("gun", "ar15")
	var second: bool = Weapons.def(gun)["slot"] == "secondary"
	Settings.put("secondary" if second else "primary", gun)
	G.loadout()
	if second:
		G.switch_gun(1)
	main.hud.visible = false
	for v in String(main.args.get("view", "0,1")).split(","):
		Settings.put("view", int(v))
		for s in String(main.args.get("side", "laser,light")).split(","):
			Mounts.put(gun, "side", s)
			P.vm.refit(true)
			await frames(int(main.args.get("each", 40)))
			var a := P.aim_point()
			if main.args.has("wall"):
				P.yaw += 0.5
				await frames(20)
			# the barrel as it is seen, against the way from its mouth to the laser's spot
			for d in ["hip", "aim", "carry 1", "carry 2"] if s == "laser" else []:
				main.hud.aim = d == "aim"
				P.vm.carry = int(d.get_slice(" ", 1)) if " " in d else 0
				for i in 5:
					await frames(8)
				var m := P.vm.to_world(P.vm.parts["muzzle"], P.cam).origin
				var b := P.vm.to_world(P.vm.parts["root"], P.cam).origin
				if P.third > 0.5:
					m = P.hero.muzzle.global_position
					b = m + P.hero.rifle.global_basis.z
				say("%s %s: barrel to spot %.2f°, laser to barrel %.2f°, spot from the crosshair %.2f°" % [gun, d, rad_to_deg((m - b).angle_to(G.beam.spot - m)), rad_to_deg((m - b).angle_to(G.beam.spot - G.beam._mats[1].get_shader_parameter("from"))), rad_to_deg((G.beam.spot - P.cam.global_position).angle_to(-P.cam.global_basis.z))])
			P.vm.carry = Settings.v["carry"]
			main.hud.aim = false
			say("%s %s view %s: spot %s aim %s, %.1f mrad off" % [gun, s, v, G.beam.spot, a, (G.beam.spot - P.cam.global_position).angle_to(a - P.cam.global_position) * 1000.0])
			await snap("%s_%s%s" % [gun, s, v])

## Everything on every gun, one thing after another, in both views, fired and reloaded with it; the
## other sight and back; and what the settings keep.
func fits() -> void:
	var n := 0
	for id: String in Weapons.ids:
		if main.args.has("guns") and not id in String(main.args["guns"]).split(","):
			continue
		var second: bool = Weapons.def(id)["slot"] == "secondary"
		Mounts.strip(id)
		Settings.put("secondary" if second else "primary", id)
		G.loadout()
		G.slot = 1 if second else 0
		G._take(true)
		var bad := []
		for slot: String in Mounts.SLOTS:
			for c: Array in Mounts.choices(id, slot):
				Mounts.put(id, slot, c[0])
				Settings.put("view", n % 2)
				await frames(22)
				var f := Mounts.build(id)
				var till := Time.get_ticks_msec() + 5000 # (a piece worn for the first time is read from the disk meanwhile)
				while (P.vm.parts["fit"] != f or P.hero.gun["parts"]["fit"] != f) and Time.get_ticks_msec() < till:
					await frames(4)
				for w: Dictionary in [P.vm.parts, P.hero.gun["parts"]]:
					if w["fit"] != f:
						bad.append("%s %s: wears %s" % [slot, c[0], w["fit"]])
					for s: String in Mounts.SLOTS.slice(0, 6) + ["well"]:
						var on: bool = f[s] != "own"
						if (w["on"].get(s, []).size() > 0) != on:
							bad.append("%s %s: %d pieces" % [s, f[s], w["on"].get(s, []).size()])
					if (w.get("lamp") != null) != (f["side"] != "own"):
						bad.append("lamp")
					if w.get("mag0") and (w["mag"].mesh == w["mag0"]) != (f["mag"] == "own"):
						bad.append("mag")
				if slot == "mag" and Mounts.rounds(id) != int(Mounts.mod(f, "mag").get("n", Weapons.def(id)["mag"])):
					bad.append("rounds")
				if f[slot] != c[0] and not (slot == "sight" and Mounts.hides(id)):
					bad.append("%s %s became %s" % [slot, c[0], f[slot]])
				if G.beam.shining() != (f["side"] != "own"):
					bad.append("beam")
				n += 1
		# shot and reloaded with all of it on
		var m0 := G.mag
		main.hud.firing = true
		main.hud.pulls += 1
		await frames(12)
		main.hud.firing = false
		if G.mag >= m0:
			bad.append("did not fire")
		G.reload()
		await frames(20)
		var was: Dictionary = Mounts.build(id).duplicate()
		main.hud.flip_sight()
		await frames(16)
		if Mounts.choices(id, "sight").size() > 1 and Mounts.build(id)["sight"] == was["sight"] and Mounts.build(id)["up"] == was["up"]:
			bad.append("no other sight")
		main.hud.flip_sight()
		await frames(16)
		if Mounts.build(id)["sight"] != was["sight"] or Mounts.build(id)["up"] != was["up"]:
			bad.append("not back: %s, %s" % [was["sight"], Mounts.build(id)["sight"]])
		say(id, "ok" if bad.is_empty() else bad, Mounts.worth(id))
	var kept: Dictionary = (Settings.v["fit"] as Dictionary).duplicate(true)
	say("%d changes; kept as text and back: %s" % [n, JSON.parse_string(JSON.stringify(kept)) == JSON.parse_string(JSON.stringify(Settings.v["fit"]))])
	say("nodes", get_tree().get_node_count(), "orphans", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

## A string of shots and what is left of it: --gun= --fit= --view=0|1 --aim --shots=12 --hour= --weather= --foe=6
## (only what is kept is drawn: the flash of a few shots, between two, and so long after the last)
class Last extends Node:
	var then: Callable
	func _process(_dt: float) -> void:
		then.call()

func burst() -> void:
	var id: String = main.args.get("gun", "m4a1")
	var view := int(main.args.get("view", "0"))
	for k in ["hour", "weather"]:
		if main.args.has(k):
			Settings.put(k, main.args[k])
	_fit(id)
	main.hud.visible = false
	Settings.put("view", view)
	Settings.put("secondary" if Weapons.def(id)["slot"] == "secondary" else "primary", id)
	G.loadout()
	if Weapons.def(id)["slot"] == "secondary":
		G.switch_gun(1)
	main.hud.aim = main.args.has("aim")
	if main.args.has("foe"): # (somebody to hit, that many metres off)
		var at := P.global_position - Vector3(sin(P.yaw), 0, cos(P.yaw)) * float(main.args["foe"])
		G.debug_spawn(at.x, at.z).frozen = true
	var draw := func(on: bool) -> void: RenderingServer.render_loop_enabled = on
	draw.call(false)
	await frames(50)
	draw.call(true)
	await frames(3)
	await snap("0")
	draw.call(false)
	var want := int(main.args.get("shots", "12"))
	var from: int = G.stat["shots"]
	var st := {"fired": 0, "was": 0, "lit": 0, "due": "", "gap": false}
	var w := Last.new()
	w.process_priority = 1000 # (once the guns have fired, and before the frame is drawn)
	w.then = func() -> void:
		var fl: MuzzleFlash = P.hero.gun["flash"] if P.third > 0.5 else P.vm.K["flash"]
		st["fired"] = G.stat["shots"] - from
		st["lit"] += int(fl.visible)
		if st["fired"] != st["was"]:
			st["was"] = st["fired"]
			if st["fired"] in [1, 2, 3, want - 1]:
				st["due"] = "shot%d" % st["fired"]
		elif st["fired"] == want - 1 and not fl.visible and not st["gap"]:
			st["gap"] = true
			st["due"] = "between"
		if st["due"] != "":
			draw.call(true)
	add_child(w)
	var t := 0
	main.hud.firing = true
	while st["fired"] < want and t < 900:
		if G.gun["fire"] != "auto" and t % 3 == 0:
			main.hud.pulls += 1
		await frames(1)
		t += 1
		if st["due"] != "":
			var n: String = st["due"]
			st["due"] = ""
			get_viewport().get_texture().get_image().save_png("%s_%s.png" % [main.args.get("out", "/tmp/burst"), n])
			draw.call(false)
	main.hud.firing = false
	w.queue_free()
	say(id, "%d shots in %d frames, flash seen in %d, puffs %d" % [st["fired"], t, st["lit"], Fx.I.puffs.size()])
	var at := 0.0
	for s in [0.2, 0.6, 1.2, 2.2]:
		await frames(roundi((s - at) * 60.0))
		at = s
		var cover := 0.0
		for o: Fx.Puff in Fx.I.puffs:
			cover += o.a * (1.0 - o.age / o.life)
		if s != 2.2:
			draw.call(true)
			await snap("after%.1f" % s)
			draw.call(false)
		say("  %.1f s after: puffs %d, thick %.2f" % [s, Fx.I.puffs.size(), cover])
	draw.call(true)

## A soldier's shots as you see them, from --far=12 m: he fights, and three of them are kept.
func foeshot() -> void:
	main.hud.visible = false
	Settings.put("view", 0)
	var far := float(main.args.get("far", "12"))
	RenderingServer.render_loop_enabled = false
	var f := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	var at := P.global_position + f * far
	var e: Enemy = G.debug_spawn(at.x, at.z)
	var st := {"shots": 0, "was": false, "due": false}
	var w := Last.new()
	w.process_priority = 1000
	w.then = func() -> void:
		G.hp = 100.0
		var on: bool = e.body.flash.visible
		if on and not st["was"]:
			st["shots"] += 1
			if st["shots"] in [1, 2, 6]:
				st["due"] = true
				RenderingServer.render_loop_enabled = true
		st["was"] = on
	add_child(w)
	var n := 0
	for i in 900:
		await frames(1)
		if st["due"]:
			st["due"] = false
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [main.args.get("out", "/tmp/foe"), n])
			RenderingServer.render_loop_enabled = false
			n += 1
			say("shot", st["shots"], "from %.1f m" % e.global_position.distance_to(P.global_position), "puffs", Fx.I.puffs.size())
			if n == 3:
				break
	w.queue_free()

## A migrated map, walked: from its start to places all through it by the ways, as a body, not as a
## point. Says what could not be reached, and where he stood stuck. (--places=n, --shots: pictures)
func tour() -> void:
	G.held_back = true
	var w: Site = main.site
	while not w.ready_ways():
		await get_tree().physics_frame
	await frames(20)
	say("start", w.spawn["pos"], "nearest way", w.near(w.spawn["pos"]), NavigationServer3D.map_get_random_point(w._map, 1, true))
	var t0 := Time.get_ticks_msec()
	var all := w.places()
	say("places", all.size(), "found in", Time.get_ticks_msec() - t0, "ms")
	var floors := {}
	for p in all:
		var k := roundi(p.y * 2.0) / 2.0
		floors[k] = floors.get(k, 0) + 1
	say("heights", floors)
	var ok := 0
	var n := int(main.args.get("places", "12"))
	seed(5)
	for i in n:
		var to := all[randi() % all.size()]
		if i % 2:
			for k in 30: # (and to other floors)
				if absf(to.y - P.global_position.y) > 2.0:
					break
				to = all[randi() % all.size()]
		var t1 := Time.get_ticks_usec()
		var way := G.find_path(P.global_position, to)
		t1 = Time.get_ticks_usec() - t1
		if way.is_empty():
			say("walk %d" % i, to.snapped(Vector3.ONE * 0.1), "NO WAY from", P.global_position, "%d us" % t1)
			P.respawn(w.floor_at(to), P.yaw)
			continue
		var j := 1
		var still := 0.0
		var last := P.global_position
		var time := 0.0
		var worst := 0.0
		while j < way.size() and time < 90.0:
			var d := Enemy.flat(way[j] - P.global_position)
			if d.length() < 0.35:
				j += 1
				continue
			P.yaw = atan2(-d.x, -d.y)
			P.pitch = 0.0
			P.force_move = Vector2(0, 1)
			P.run_latched = true
			await get_tree().physics_frame
			time += get_physics_process_delta_time()
			if P.global_position.distance_to(last) > 0.25:
				last = P.global_position
				still = 0.0
			still += get_physics_process_delta_time()
			worst = maxf(worst, still)
			if still > 0.6 and G.doors and int(still * 60.0) % 45 == 0: # (a door in the way)
				G.use()
			if still > 4.0:
				break
		P.force_move = Vector2.ZERO
		var got := P.global_position.distance_to(to) < 1.0
		ok += int(got)
		say("walk %d" % i, "%.1f m in %.1f s, found in %d us" % [Site.length(way), time, t1], to.snapped(Vector3.ONE * 0.1), "ARRIVED" if got else "STUCK at %s before %s" % [P.global_position.snapped(Vector3.ONE * 0.01), way[mini(j, way.size() - 1)].snapped(Vector3.ONE * 0.01)], "still %.1f" % worst)
		if main.args.has("shots"):
			P.run_latched = false
			await frames(int(main.args["shots"]))
			await snap("%d" % i)
		if not got:
			for k in P.get_slide_collision_count():
				var c := P.get_slide_collision(k)
				say("   hits", (c.get_collider() as Node).name, c.get_collider_shape_index(), "n %s at %s" % [c.get_normal().snapped(Vector3.ONE * 0.01), c.get_position().snapped(Vector3.ONE * 0.01)])
			P.respawn(w.floor_at(to), P.yaw)
	say("arrived", ok, "of", n)

## What stops a walker at one place: --at=x,z,yaw,y --to=x,y,z
func snag() -> void:
	G.held_back = true
	var w: Site = main.site
	while not w.ready_ways():
		await get_tree().physics_frame
	var to := _v3(main.args["to"])
	say("way", w.path(P.global_position, to))
	P.floor_block_on_wall = not main.args.has("slip")
	for i in 90:
		var d := Enemy.flat(to - P.global_position)
		P.yaw = atan2(-d.x, -d.y)
		P.force_move = Vector2(0, 1)
		P.run_latched = main.args.has("run")
		await get_tree().physics_frame
		if i % 15 == 14:
			say(i, P.global_position, "v %s floor %s wall %s" % [P.velocity.snapped(Vector3.ONE * 0.01), P.is_on_floor(), P.is_on_wall()])
			for k in P.get_slide_collision_count():
				var c := P.get_slide_collision(k)
				say("   hits", (c.get_collider() as Node).name, c.get_collider_shape_index(), "n %s at %s" % [c.get_normal().snapped(Vector3.ONE * 0.01), c.get_position().snapped(Vector3.ONE * 0.01)])
	var o := P.global_position
	var f := Enemy.flat(to - o).normalized()
	for h in [0.05, 0.15, 0.25, 0.35, 0.45, 0.6, 0.9, 1.3, 1.7]:
		var r := Phys.ray(P, o + Vector3(0, h, 0), o + Vector3(f.x * 1.2, h, f.y * 1.2), Phys.WORLD | Phys.HULL)
		say("ahead at", h, "%.2f %s" % [(r["position"] as Vector3).distance_to(o + Vector3(0, h, 0)), r["normal"]] if not r.is_empty() else "clear")
	for a in range(0, 9):
		var q := o + Vector3(f.x, 0, f.y) * a * 0.12
		say("floor +%.2f" % (a * 0.12), Phys.ray(P, q + Vector3(0, 1.0, 0), q - Vector3(0, 1.5, 0), Phys.WORLD | Phys.HULL).get("position"))

static func _v3(s: String) -> Vector3:
	var a := s.split_floats(",")
	return Vector3(a[0], a[1], a[2])

## Places to take a picture from: on each floor, those from which one sees the farthest without seeing a wall at once.
func views() -> void:
	G.held_back = true
	var w: Site = main.site
	while not w.ready_ways():
		await get_tree().physics_frame
	await frames(10)
	var got := []
	var bx := PackedFloat64Array([-1e9, -1e9, 1e9, 1e9])
	if main.args.has("box"): # --box=x0,z0,x1,z1
		bx = (main.args["box"] as String).split_floats(",")
	var all := Array(w.places())
	if main.args.has("box"):
		for i in 400:
			all.append(w.near(Vector3(randf_range(bx[0], bx[2]), randf_range(w.box.position.y, w.box.end.y), randf_range(bx[1], bx[3]))))
	for p: Vector3 in all:
		if p.x < bx[0] or p.z < bx[1] or p.x > bx[2] or p.z > bx[3]:
			continue
		var e := p + Vector3(0, 1.6, 0)
		var best := 0.0
		var way := 0.0
		for a in 24:
			var yaw := TAU * a / 24.0
			var sum := 0.0
			var least := 99.0
			for k in 9:
				var y2 := yaw + (k - 4) * 0.17
				var r := Phys.ray(P, e, e + Vector3(sin(y2) * 12.0, -0.6, cos(y2) * 12.0), Phys.WORLD)
				var d: float = (r["position"] as Vector3).distance_to(e) if not r.is_empty() else 12.0
				sum += d
				least = minf(least, d)
			if least > (0.7 if main.args.has("box") else 1.3) and sum / 9.0 > best:
				best = sum / 9.0
				way = yaw
		if best > 0.0:
			got.append([w.roofed(e), roundi(p.y), best, e, e + Vector3(sin(way) * 4.0, -0.35, cos(way) * 4.0)])
	got.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	var seen := {}
	for g: Array in got:
		var k := "%s %d" % [g[0], g[1]]
		var near := false
		for q: Vector3 in seen.get(k, []):
			near = near or q.distance_to(g[3]) < (2.5 if main.args.has("box") else 5.0)
		if near or seen.get(k, []).size() >= (40 if main.args.has("box") else 3):
			continue
		seen[k] = seen.get(k, []) + [g[3]]
		say("view", "in" if g[0] else "out", "floor %d, sees %.1f" % [g[1], g[2]], "%.1f,%.1f,%.1f,%.1f,%.1f,%.1f" % [g[3].x, g[3].y, g[3].z, g[4].x, g[4].y, g[4].z])

## The floor's heights in a box, seen from y1 down to y0: --box=x0,z0,x1,z1 --y=y1,y0 --step=0.2
func heights() -> void:
	G.held_back = true
	await frames(3)
	var b := (main.args["box"] as String).split_floats(",")
	var y := (main.args["y"] as String).split_floats(",")
	var st := float(main.args.get("step", "0.2"))
	var head := "        "
	var x := b[0]
	while x <= b[2]:
		head += "%6.1f" % x
		x += st
	print(">> ", head)
	var z := b[1]
	while z <= b[3]:
		var l := "%7.1f " % z
		x = b[0]
		while x <= b[2]:
			var r := Phys.ray(P, Vector3(x, y[0], z), Vector3(x, y[1], z), Phys.HULL)
			l += "%6.2f" % (r["position"] as Vector3).y if not r.is_empty() else "   .  "
			x += st
		print(">> ", l)
		z += st

## The rounds of the dead played by themselves: --n=seconds --god (nothing kills him) --head=0..1 (how often he aims there) --rich
func undead() -> void:
	var o := G.undead
	if o == null:
		say("no such mode here", Settings.place())
		return
	say("built", "boards %d gates %d racks %d of %d" % [o.boards.size(), o.gates.size(), o.racks.size(), o.plan["guns"].size()], "at %s" % P.global_position, "kit %s" % [G.kit])
	for r: Barrier.Rack in o.racks:
		say("  rack", r.id, "at %s" % r.at.snapped(Vector3.ONE * 0.1), "%d" % r.cost)
	var ways := []
	for b: Barrier.Boards in o.boards:
		var p := b.at + b.out * 2.0
		ways.append("%d/%d:%d" % [b.inner, b.outer, G.find_path(p, P.global_position).size()])
	say("ways in", " ".join(ways))
	G.held_back = false
	o.between = 0.5
	if main.args.has("rich"):
		o.money = 50000
	if main.args.has("round"):
		o.level = int(main.args["round"]) - 1
	var U: Hud = main.hud
	Settings.put("view", int(main.args.get("view", "0")))
	P.third = float(Settings.v["view"])
	var secs := int(main.args.get("n", "120"))
	var god: bool = main.args.has("god")
	var heads := float(main.args.get("head", "0.6"))
	var goal: Barrier = null
	var aim_head := true
	var seen := {}
	var most := 0
	var worst := 0.0
	for t in secs * 10:
		await frames(6)
		if god:
			G.hp = 100.0
			if G.mag + G.reserve < 10:
				G.fill_ammo()
		if G.dead:
			say("died in round", o.level, "at %d s" % (t / 10), "kills %d" % G.stat["kills"])
			await frames(150)
			G.restart()
			continue
		var best: Zombie = null
		var bd := INF
		for z: Zombie in o.zombies:
			if z.row >= 0:
				seen[z.state + ("+" if z.downed else "")] = int(seen.get(z.state + ("+" if z.downed else ""), 0)) + 1
			if z.alive and z.state != "down":
				var d := z.global_position.distance_to(P.global_position)
				if d < bd and Phys.ray(P, P.eye(), z.eye(), Phys.SOLID).is_empty():
					bd = d
					best = z
		if G.site:
			var c := G.site.near(P.global_position)
			if Vector2(c.x - P.global_position.x, c.z - P.global_position.z).length() > 1.0:
				say("  OUT", P.global_position, "way", c)
		most = maxi(most, o.alive())
		worst = maxf(worst, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		U.firing = false
		if best and bd < 30.0:
			if main.args.has("near") and bd < 2.0 and t % 10 == 0:
				say("   near", "%s%s %.2f" % [best.state, "+" if best.downed else "", bd], "hp %.0f hits %d/%d" % [best.hp, G.stat["hits"], G.stat["shots"]], "mag %d+%d pitch %.2f" % [G.mag, G.reserve, P.pitch], "head %s" % (best.global_transform * (best.bones()[Horde.HEAD] * best.kind.body.rest[Horde.HEAD]) - P.eye()))
			if t % 8 == 0:
				aim_head = randf() < heads
			var B := best.bones()
			_aim_at(best.global_transform * (B[Horde.HEAD if aim_head else Horde.CHEST] * (best.kind.body.rest[Horde.HEAD if aim_head else Horde.CHEST] + Vector3(0, 0.08, 0))))
			U.aim = true
			U.firing = t % 2 == 0
			U.pulls += int(t % 2 == 0)
		else:
			U.aim = false
		# ---- where he goes: to what he can pay
		P.force_move = Vector2.ZERO
		if goal == null or not is_instance_valid(goal) or (goal is Barrier.Gate and (goal as Barrier.Gate).open):
			goal = null
			var gd := INF
			for q: Barrier in o.gates.filter(func(x: Barrier.Gate) -> bool: return not x.open and x.cost <= o.money and x.zones.any(func(k: int) -> bool: return o.zones.has(k))) + o.racks.filter(func(x: Barrier.Rack) -> bool: return not G.kit.has(x.id) and x.cost <= o.money and G.kit.size() < 2):
				var w := G.find_path(P.global_position, q.position - Vector3(0, 1.4 if q is Barrier.Rack else 0.0, 0) + q.basis.z * (0.9 if q is Barrier.Rack else signf((P.global_position - q.position).dot(q.basis.z))))
				var d := Site.length(w) if w.size() > 1 else INF
				if d < gd:
					gd = d
					goal = q
		if goal and (best == null or bd > 6.0 or god):
			var w := G.find_path(P.global_position, goal.position - Vector3(0, 1.4 if goal is Barrier.Rack else 0.0, 0) + goal.basis.z * (0.9 if goal is Barrier.Rack else signf((P.global_position - goal.position).dot(goal.basis.z))))
			var k := 1
			while k < w.size() - 1 and Enemy.flat(w[k] - P.global_position).length() < 0.6:
				k += 1
			var d := Enemy.flat((w[k] if w.size() > 1 else goal.position) - P.global_position)
			if best == null or bd > 12.0:
				P.yaw = atan2(-d.x, -d.y)
				P.pitch = 0.0
			var a := P.yaw - atan2(-d.x, -d.y)
			P.force_move = Vector2(sin(a), cos(a)) if not U.aim else Vector2(sin(a), cos(a)) * 0.6
			if not o.near_use.is_empty() and o.near_use["it"] == goal and int(o.near_use["cost"]) <= o.money:
				G.use()
				say("  bought", goal.name if goal is Barrier.Gate else (goal as Barrier.Rack).id, "left %d" % o.money, "zones %s" % [o.zones.keys()], "kit %s" % [G.kit])
				goal = null
		elif t % 5 == 0 and not o.near_use.is_empty() and o.near_use["what"] == "boards":
			G.use()
		if t % 130 == 90 and best and bd > 7.0:
			G.throw_grenade("frag")
		if t % 60 == 30:
			G.switch_gun()
		if t % 100 == 99:
			var st := {}
			for z: Zombie in o.zombies:
				if z.row >= 0:
					st[z.type + ":" + z.state] = int(st.get(z.type + ":" + z.state, 0)) + 1
			say("t%d round %d" % [(t + 1) / 10, o.level], "money %d kills %d heads %d hits %d/%d hp %.0f" % [o.money, G.stat["kills"], G.stat["headshots"], G.stat["hits"], G.stat["shots"], G.hp], "left %d alive %d" % [o.left, o.alive()], "%s" % st, "at %s nodes %d ms %.1f" % [P.global_position.snapped(Vector3.ONE * 0.1), get_tree().get_node_count(), worst])
			worst = 0.0
			if main.args.has("where"):
				for z: Zombie in o.zombies:
					if z.alive and o.alive() < 3:
						say("     ", z.type, "%s at %s" % [z.state, z.global_position.snapped(Vector3.ONE * 0.1)], "way %d/%d to %s" % [z.way_i, z.way.size(), z.target.snapped(Vector3.ONE * 0.1)], "adrift %.0f" % z.adrift)
				say("     ", "goal", goal.position if goal else "none", "use %s" % [o.near_use])
	say("states seen", seen, "most at once %d" % most)

## The mode in pictures: at the boards, a gate, a gun on its wall, a crowd that comes, what is left of them.
func undeadshow() -> void:
	var o := G.undead
	Settings.put("view", 0)
	P.third = 0.0
	var want := String(main.args.get("only", "gate,rack,boards,crowd,close,gore,roof")).split(",")
	var eye := func(at: Vector3, to: Vector3) -> void:
		P.respawn(at, 0.0)
		await frames(2)
		_aim_at(to)
		await frames(int(main.args.get("wait", "10")))
	if "gate" in want:
		var g: Barrier.Gate = o.gates[1]
		await eye.call(g.at + Vector3(-3.4, 0, -1.2), g.at + Vector3(0, 1.1, -1.5))
		await snap("gate")
	if "rack" in want:
		var r: Barrier.Rack = o.racks[1 if G.site else 0]
		await eye.call(r.at - Vector3(0, 1.4, 0) + r.basis.z * 1.7, r.at)
		await snap("rack")
	var b: Barrier.Boards = o.boards[1]
	if "boards" in want:
		for i in 4:
			var z := o.debug_spawn(b.at + b.out * (0.75 + 0.7 * (i / 2)) + b.side * (0.35 if i % 2 else -0.4), "walker", ["docker", "clerk", "girl", "fat"][i])
			z.yaw = atan2(b.out.x, b.out.z)
			z.repath = 9.0
		b.tear(o.zombies[0])
		b.tear(o.zombies[0])
		await eye.call(b.at - b.out * 2.3 + b.side * 0.5, b.at + Vector3(0, 1.25, 0))
		await frames(30)
		await snap("boards")
		o.restart()
	if "crowd" in want:
		var k := 0
		for x in 6:
			for y in 3:
				var z := o.debug_spawn(Vector3(24.0 - x * 2.3 - y * 0.6, 0, -2.0 - y * 2.1), ["walker", "runner", "walker", "soldier", "walker"][k % 5], "soldier" if k % 5 == 3 else String(Horde.NAMES[k % 7]))
				k += 1
		await eye.call(Vector3(30, 0, -5), Vector3(20, 1.2, -4.5))
		await frames(20)
		await snap("crowd")
		o.restart()
	if "close" in want:
		for i in 3:
			o.debug_spawn(Vector3(27.6 - 0.5 * (i % 2), 0, -5.7 + i * 0.95), ["walker", "soldier", "walker"][i], ["jacket", "soldier", "office"][i])
		await eye.call(Vector3(30, 0, -5), Vector3(27.5, 1.45, -4.8))
		await snap("close")
		o.restart()
	if "gore" in want:
		for i in 4:
			var z := o.debug_spawn(Vector3(27.2 + 0.6 * (i % 2), 0, -6.6 + i * 1.1), "walker", ["shirt", "docker", "girl", "soldier"][i])
			z.frozen = i < 2
			if i == 0:
				z.sever(2, Vector3(-1, 0, 0.4), 3.0)
				z.wound(Vector3(0.05, 1.25, 0.12), 0.024)
			elif i == 1:
				z.wound(Vector3(0.03, 1.62, 0.1), 0.026)
				z.wound(Vector3(-0.08, 1.15, 0.12), 0.026)
				z.wound(Vector3(0.1, 1.0, 0.12), 0.024)
			elif i == 2:
				o.burst(z, Vector3.LEFT)
				z.die(z.eye(), Vector3(-14, 0, 3))
			else:
				z.sever(10, Vector3(-1, 0.2, 0.5), 3.0)
				z.sever(8, Vector3(-1, 0, 0), 3.0)
		await eye.call(Vector3(30.2, 0, -5), Vector3(27.3, 0.9, -5.0))
		await frames(40)
		await snap("gore")
	if "roof" in want:
		o.restart()
		o.level = 3
		P.respawn(Vector3(30, 0, -5), 0.0)
		await frames(4)
		var z := o._idle()
		for i in 30:
			if o._off_a_roof(z, "walker", "docker", P.global_position):
				break
		_aim_at(z.global_position)
		await frames(26)
		_aim_at(z.global_position)
		await frames(1)
		await snap("roof")
	if "ward" in want: # (a migrated map: whatever is there)
		for b2: Barrier.Boards in [o.boards[0], o.boards[1]]:
			for i in 3:
				var z := o.debug_spawn(G.site.near(b2.at + b2.out * (0.8 + 0.6 * i) + b2.side * (0.3 if i % 2 else -0.3)), "walker", ["clerk", "docker", "office"][i])
				z.yaw = atan2(b2.out.x, b2.out.z)
			b2.tear(o.zombies[0])
			await eye.call(G.site.floor_at(b2.at - b2.out * 2.2 + Vector3(0, 0.5, 0)), b2.at + Vector3(0, 1.3, 0))
			await snap("ward%d" % o.boards.find(b2))
			o.restart()
		var g2: Barrier.Gate = o.gates[0]
		for i in 7:
			o.debug_spawn(G.site.near(g2.at - g2.basis.z * signf((P.global_position - g2.at).dot(g2.basis.z)) * -1.0 * (1.5 + i * 0.8) + g2.basis.x * (0.35 if i % 2 else -0.35)), ["walker", "runner", "soldier"][i % 3], ["shirt", "jacket", "soldier"][i % 3])
		if G.site.kind["name"].begins_with("Casa"):
			o.restart()
			var win: Barrier.Boards = o.boards[1]
			for q: Array in win.planks:
				q[2] = 0.0
				(q[0] as Node3D).visible = false
			for i in 3:
				var z := o.debug_spawn(G.site.near(win.at + win.out * (0.9 + 0.8 * i) + win.side * (0.5 if i % 2 else -0.45)), "runner", ["clerk", "docker", "girl"][i])
				z.yaw = atan2(win.out.x, win.out.z)
				z.entry = win
			await eye.call(G.site.floor_at(win.at - win.out * 3.6 + win.side * 0.9 + Vector3(0, 0.4, 0)), win.at + Vector3(0, 1.3, 0))
			await snap("window")
			await frames(14)
			await snap("window2")
		await eye.call(G.site.floor_at(g2.at + Vector3(0, 0.6, 0) + g2.basis.z * signf((P.global_position - g2.at).dot(g2.basis.z)) * 0.3), g2.at + g2.basis.z * signf((P.global_position - g2.at).dot(g2.basis.z)) * 5.0 + Vector3(0, 1.4, 0))
		await snap("hall")
	if "boss" in want:
		o.restart()
		var z := o.debug_spawn(Vector3(26.0, 0, -5), "boss", "fat")
		o.boss = z
		o.money = 3240
		o.debug_spawn(Vector3(24.5, 0, -3), "runner", "shirt")
		await eye.call(Vector3(30.2, 0, -5), Vector3(26, 1.4, -5.0))
		await snap("boss")

## Are the ways in whole? From outside every board to where he starts, with all gates open; and who is stuck where.
func undeadways() -> void:
	var o := G.undead
	await frames(20)
	for g: Barrier.Gate in o.gates:
		o.open(g)
	for k in 40: # (they are put together anew on another thread)
		await get_tree().create_timer(0.1, true, false, true).timeout
	for b: Barrier.Boards in o.boards:
		for off: float in [1.5]:
			var p := b.at + b.out * off
			var w := G.find_path(p, P.global_position)
			var e := w[w.size() - 1].distance_to(P.global_position) if w.size() else -1.0
			say("board %d/%d" % [b.inner, b.outer], "at %s off %.0f" % [b.at.snapped(Vector3.ONE * 0.1), off], "points %d ends %.1f m short" % [w.size(), e], "starts %.1f m away" % (w[0].distance_to(p) if w.size() else -1.0))
	for g: Barrier.Gate in o.gates:
		var w := G.find_path(g.at + g.basis.z * 1.0, g.at - g.basis.z * 1.0)
		say("gate %s" % [g.zones], "%.1f m to cross open" % (Site.length(w) if w.size() > 1 else -1.0))

## One dead man near a place where the player stands: does he get there, does he bite, can he be hit? --at=x,y,z --from=x,y,z --low
func undeadone() -> void:
	var o := G.undead
	await frames(20)
	var f := func(k: String, d: Vector3) -> Vector3:
		if not main.args.has(k):
			return d
		var a: PackedFloat64Array = String(main.args[k]).split_floats(",")
		return Vector3(a[0], a[1], a[2])
	var at: Vector3 = f.call("at", P.global_position)
	P.respawn(at, 0.0)
	await frames(20)
	say("player", P.global_position, "nearest way", G.site.near(P.global_position) if G.site else "")
	for y: float in [0.2, 0.5, 0.8, 1.1, 1.4, 1.7]:
		var row := ""
		for k in 16:
			var d := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
			var a := P.global_position + Vector3(0, y, 0)
			var h := Phys.ray(P, a, a + d * 3.0, Phys.WORLD)
			row += "%5.2f" % (a.distance_to(h["position"]) if not h.is_empty() else 9.0)
		say("round him at %.1f" % y, row)
	var hh := Phys.ray(P, P.global_position + Vector3(1.6, 1.5, 0), P.global_position + Vector3(0, 1.3, 0), Phys.SOLID)
	if not hh.is_empty():
		var cb := hh["collider"] as CollisionObject3D
		var ow: Object = cb.shape_owner_get_owner(cb.shape_find_owner(hh["shape"]))
		say("between", cb.name, ow, "layer %d" % cb.collision_layer, hh["position"])
	var z := o.debug_spawn(f.call("from", at + Vector3(-3, 0, 0)), "walker", "docker")
	if main.args.has("low"):
		z.sever(6, Vector3.RIGHT, 1.0)
		z.sever(8, Vector3.RIGHT, 1.0)
	for i in int(main.args.get("n", "20")):
		await frames(30)
		G.hp = 100.0
		var hp := z.hp
		if main.args.has("shoot"):
			_aim_at(z.global_transform * (z.bones()[Horde.HEAD] * z.kind.body.rest[Horde.HEAD]))
			main.hud.aim = true
			await frames(3)
			main.hud.pulls += 1
			main.hud.firing = true
			await frames(2)
			main.hud.firing = false
		say("%s%s" % [z.state, "+" if z.downed else ""], "at %s" % z.global_position.snapped(Vector3.ONE * 0.01), "flat %.2f" % Vector2(z.global_position.x - P.global_position.x, z.global_position.z - P.global_position.z).length(), "way %d/%d to %s sees %s" % [z.way_i, z.way.size(), z.target.snapped(Vector3.ONE * 0.1), z.sees], "wall %s hp %.0f>%.0f eye %s head %s" % [z._wall_n, hp, z.hp, z.eye().snapped(Vector3.ONE * 0.01), (z.global_transform * (z.bones()[Horde.HEAD] * z.kind.body.rest[Horde.HEAD])).snapped(Vector3.ONE * 0.01)])

## Can the walls be got through? From every place he is pushed each way for a while; whoever ends far from any way has leaked.
## --box=x0,z0,x1,z1 only there, --run
func leaks() -> void:
	var w := G.site
	while not w.ready_ways():
		await frames(2)
	var spots := Array(w.places())
	if main.args.has("box"):
		var b: PackedFloat64Array = String(main.args["box"]).split_floats(",")
		spots = spots.filter(func(p: Vector3) -> bool: return p.x > b[0] and p.x < b[2] and p.z > b[1] and p.z < b[3])
	var bad := {}
	var n := 0
	for p: Vector3 in spots:
		for k in 8:
			P.respawn(p, k * TAU / 8.0 + 0.3)
			P.force_move = Vector2(0.35 if k % 2 else -0.35, 1)
			P.in_run = main.args.has("run")
			var last := p
			for i in 24:
				await frames(6)
				if main.args.has("jump") and i % 3 == 1:
					P.jump()
				var q := P.global_position
				var c := w.near(q)
				var off := Vector2(c.x - q.x, c.z - q.z).length()
				if absf(c.y - q.y) > 2.2 or off > 0.35 and not Phys.ray(P, q + Vector3(0, 1.3, 0), Vector3(c.x, q.y + 1.3, c.z), Phys.HULL).is_empty() and not Phys.ray(P, q + Vector3(0, 0.6, 0), Vector3(c.x, q.y + 0.6, c.z), Phys.HULL).is_empty():
					var key := "%d,%d,%d" % [roundi(q.x), roundi(q.y), roundi(q.z)]
					if not bad.has(key):
						bad[key] = 0
						var h := Phys.ray(P, last + Vector3(0, 0.9, 0), q + Vector3(0, 0.9, 0), Phys.WORLD)
						say("out at %s" % q.snapped(Vector3.ONE * 0.01), "from %s" % last.snapped(Vector3.ONE * 0.01), "way %.2f off, %.2f under" % [Vector2(c.x - q.x, c.z - q.z).length(), c.y - q.y], "wall between %s" % (h.get("position", "none")), "started %s" % p.snapped(Vector3.ONE * 0.1))
					bad[key] += 1
					break
				last = q
			n += 1
	P.force_move = Vector2.ZERO
	say("places", spots.size(), "walks %d" % n, "leaks at %d spots" % bad.size())

## The holes in a wall, by rays through it: --wall=x|z,where,from,to,floor
func wallscan() -> void:
	for w: String in String(main.args["wall"]).split(";"):
		var a := w.split(",")
		var along := Vector3(0, 0, 1) if a[0] == "x" else Vector3(1, 0, 0)
		var n := Vector3(1, 0, 0) if a[0] == "x" else Vector3(0, 0, 1)
		var c := n * float(a[1]) + Vector3(0, float(a[4]), 0)
		say("WALL", w)
		var y := 2.4
		while y > 0.05:
			var row := ""
			var u := float(a[2])
			while u < float(a[3]):
				var p := c + along * u + Vector3(0, y, 0)
				var h := Phys.ray(P, p + n * 0.45, p - n * 0.45, Phys.WORLD)
				var h2 := Phys.ray(P, p + n * 0.45, p - n * 0.45, Phys.HULL)
				row += ("." if h2.is_empty() else "h") if h.is_empty() else (("g" if h2.is_empty() else "G") if Site.made(h) == "glass" else "#")
				u += 0.1
			print(">> %.1f %s" % [y, row])
			y -= 0.15

## Where a round would go through what is seen: rays from wherever one can stand, against the drawn faces and against
## the solid ones. Says what was drawn there, the most first. --n=rays from each place
func gaps() -> void:
	var w := G.site
	while not w.ready_ways():
		await frames(2)
	const SEEN := 1 << 20
	var who := {}
	for g: GeometryInstance3D in w.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or not (g is MeshInstance3D or g is MultiMeshInstance3D):
			continue
		var me: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh
		var ats: Array = [g.global_transform] if g is MeshInstance3D else range(g.multimesh.instance_count).map(func(i: int) -> Transform3D: return g.global_transform * g.multimesh.get_instance_transform(i))
		for i in me.get_surface_count():
			var m := (g.get_active_material(i) if g is MeshInstance3D else me.surface_get_material(i)) as ShaderMaterial
			var a := me.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var f := PackedVector3Array()
			if a[Mesh.ARRAY_INDEX]:
				for k: int in a[Mesh.ARRAY_INDEX]:
					f.append(v[k])
			else:
				f = v
			var c := ConcavePolygonShape3D.new()
			c.backface_collision = true
			c.set_faces(f)
			var b := StaticBody3D.new()
			b.collision_layer = SEEN
			b.collision_mask = 0
			who[b] = "%s · %s · %s" % [g.name, m.resource_name if m else "?", m.shader.resource_path.get_file() if m and m.shader else "?"]
			w.add_child(b)
			for t: Transform3D in ats:
				var cs := CollisionShape3D.new()
				cs.shape = c
				b.add_child(cs)
				cs.global_transform = t
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rnd := RandomNumberGenerator.new()
	rnd.seed = int(main.args.get("seed", "5"))
	var miss := {}
	var all := 0
	var n := int(main.args.get("n", "24"))
	var places := w.places()
	for p: Vector3 in places:
		var from := w.floor_at(p + Vector3(0, 0.3, 0)) + Vector3(0, 1.5, 0)
		for k in n:
			var d := Vector3(rnd.randfn(), rnd.randfn() * 0.45, rnd.randfn()).normalized()
			var h := Phys.ray(P, from, from + d * 60.0, SEEN)
			if h.is_empty():
				continue
			all += 1
			var at: Vector3 = h["position"]
			var s := Phys.ray(P, from, at + d * 0.35, Phys.SOLID)
			if s.is_empty():
				var id: String = who[h["collider"]]
				if not miss.has(id):
					miss[id] = [0, []]
				miss[id][0] += 1
				if miss[id][1].size() < 3:
					miss[id][1].append(at.snapped(Vector3.ONE * 0.1))
			elif not s["collider"] is RigidBody3D:
				# and a round itself, sent that way: what it goes on through, and how far beyond it ends
				var r := Bullets.I.shoot(from, d, G.gun, null, from)
				for i in 40:
					if r.far > 0.0:
						Bullets.I._step(r, 0.02)
				Bullets.I.live.erase(r)
				var on := from.distance_to(r.p) - from.distance_to(s["position"])
				if on > 0.2 and (r.p - from).normalized().dot(d) > 0.995:
					var id: String = "THROUGH " + Site.made(s) + " " + who[h["collider"]]
					if not miss.has(id):
						miss[id] = [0, []]
					miss[id][0] += 1
					if miss[id][1].size() < 3:
						miss[id][1].append([at.snapped(Vector3.ONE * 0.1), snappedf(on, 0.1)])
	var ks := miss.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return miss[a][0] > miss[b][0])
	say("rays %d places %d" % [all, places.size()], "through", ks.reduce(func(t: int, k: String) -> int: return t + miss[k][0], 0))
	for k: String in ks.slice(0, int(main.args.get("top", "60"))):
		say("gap", miss[k][0], k, miss[k][1])

## Free walls to hang a gun on: --y=floor heights,... ; each found: where one would stand, the way to the wall.
func freewalls() -> void:
	var w := G.site
	while not w.ready_ways():
		await frames(2)
	var got := []
	var stands := Array(w.places())
	if main.args.has("box"): # x0,z0,x1,z1,floor;floor
		var b := String(main.args["box"]).split(",")
		stands = []
		for y: String in b[4].split(";"):
			var x := float(b[0])
			while x < float(b[2]):
				var z := float(b[1])
				while z < float(b[3]):
					var q := w.near(Vector3(x, float(y), z))
					if Vector2(q.x - x, q.z - z).length() < 0.2 and absf(q.y - float(y)) < 0.6:
						stands.append(q)
					z += 0.4
				x += 0.4
	for p: Vector3 in stands:
		var f := w.floor_at(p + Vector3(0, 0.3, 0))
		for n: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var sd := Vector3(-n.z, 0, n.x)
			var d0 := -1.0
			var ok := true
			for y: float in [1.0, 1.25, 1.5, 1.75]:
				for x0: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
					var x := x0 * float(main.args.get("half", "0.65"))
					var a := f + Vector3(0, y, 0) + sd * x
					var h := Phys.ray(P, a, a + n * 4.0, Phys.WORLD | Phys.DOOR)
					if h.is_empty() or absf(h["normal"].dot(n)) < 0.9 or Site.made(h) == "glass" or (h["collider"] as CollisionObject3D).collision_layer & Phys.DOOR:
						ok = false
						break
					var d: float = a.distance_to(h["position"])
					if d0 < 0.0:
						d0 = d
					if absf(d - d0) > 0.05 or d < 0.5:
						ok = false
						break
				if not ok:
					break
			if ok:
				var at := f + n * d0
				if not got.any(func(q: Vector3) -> bool: return q.distance_to(at) < 1.0):
					got.append(at)
					say("free", "stand %s" % f.snapped(Vector3.ONE * 0.1), "to %s" % n, "wall %s" % at.snapped(Vector3.ONE * 0.1))

## The blow with the butt and the knife, a moment at a time. --ids=ar15,g18 --third
func blow() -> void:
	G.held_back = true
	for id: String in String(main.args.get("ids", "ar15")).split(","):
		G.take_gun(id)
		G.switch_t = 0.0
		G.vm._draw = 1.0
		await frames(12)
		for kind: String in String(main.args.get("kinds", "butt,stab")).split(","):
			G.hit_kind = kind
			G.vm.hit(kind)
			for t: float in ([0.12, 0.21, 0.3] if kind == "butt" else [0.1, 0.18, 0.28, 0.45]):
				G.vm._hit = t - 0.001
				G.hit_t = t
				G._landed = true
				await get_tree().process_frame
				G.vm._hit = t - 0.001
				G.hit_t = t
				await get_tree().process_frame
				await snap("%s_%s_%02d" % [id, kind, roundi(t * 100.0)])
			G.vm._hit = -1.0
			G.hit_t = -1.0
			await frames(3)

func _slab(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var q := BoxShape3D.new()
	q.size = size
	c.shape = q
	b.add_child(c)
	b.collision_layer = Phys.WORLD | (Phys.HULL if G.site else 0)
	var m := MeshInstance3D.new()
	var x := BoxMesh.new()
	x.size = size
	m.mesh = x
	b.add_child(m)
	main.add_child(b)
	b.global_position = at + Vector3(0, size.y * 0.5, 0)
	return b

## Over walls, onto boxes, and not where nobody could. (dry)
func vault() -> void:
	G.held_back = true
	await frames(20)
	var p0 := P.global_position
	var f := P.facing()
	var r := Vector3(-f.z, 0, f.x)
	var turn := Basis(Vector3.UP, P.yaw)
	for q: Array in [[0.9, 0.3, "low wall", "over"], [0.6, 0.6, "crate", "over"], [1.2, 0.9, "deep wall", "over"], [1.0, 3.0, "table", "on"], [1.7, 0.3, "high wall", "on"], [1.9, 3.0, "stack", "on"], [2.2, 3.0, "too high", "no"], [0.3, 0.4, "kerb", "no"], [0.9, 0.3, "under a lid", "no"]]:
		P.respawn(p0, P.yaw)
		var b := _slab(p0 + f * (1.6 + q[1] * 0.5), Vector3(3, q[0], q[1]))
		b.global_basis = turn
		var lid: StaticBody3D = null
		if q[2] == "under a lid":
			lid = _slab(p0 + f * 1.75 + Vector3(0, 1.3, 0), Vector3(3, 0.3, 3))
			lid.global_basis = turn
		await frames(4)
		P.force_move = Vector2(0, 1)
		P.in_run = bool(main.args.has("run"))
		await frames(26)
		P.jump()
		var did: Dictionary = P._over.duplicate() if P.busy() else {}
		var most := 0.0
		for i in 80:
			await frames(1)
			most = maxf(most, P.global_position.y - p0.y)
		P.force_move = Vector2.ZERO
		await frames(10)
		var d := P.global_position - p0
		say(q[2], "h %.1f deep %.1f want %s did %s" % [q[0], q[1], q[3], ("on" if did["on"] else "over") if not did.is_empty() else "no"], "went %.2f up at most %.2f, %.2f ahead, %.2f aside, ends at %.2f" % [did.get("T", 0.0), most, d.dot(f), d.dot(r), d.y])
		b.queue_free()
		if lid:
			lid.queue_free()
		await frames(3)

## A blow against one before him: --back for one who looks the other way.
func punch() -> void:
	G.held_back = true
	await frames(20)
	for q: Array in [["ar15", 0.0, "walker"], ["ar15", PI, "walker"], ["g18", 0.0, "walker"], ["ar15", 0.0, "runner"], ["ar15", 0.0, "boss"]]:
		G.take_gun(q[0])
		await frames(40)
		var at := P.global_position + P.facing() * 1.3
		var e: Node3D = G.undead.debug_spawn(at, q[2]) if G.undead else G.debug_spawn(at.x, at.z, at.y)
		await frames(2)
		e.set("yaw", P.yaw + PI + float(q[1]))
		e.set("sees", q[1] == 0.0)
		var money: int = G.undead.money if G.undead else 0
		for n in 6:
			if not e.get("alive"):
				break
			G.strike()
			var h0: float = e.get("hp")
			await frames(48)
			say(q, G.hit_kind, "hp %.0f -> %.0f state %s alive %s dist %.2f money %d" % [h0, e.get("hp"), e.get("state"), e.get("alive"), P.global_position.distance_to(e.global_position), G.undead.money - money if G.undead else 0])
		if e.get("alive"):
			e.call("die")
		await frames(10)

## How he carries himself, a soldier (and the player's own body, --hero) in each of his states, drawn alone.
func drill() -> void:
	G.held_back = true
	var room := Node3D.new()
	main.add_child(room)
	room.global_position = Vector3(0, 60, 0)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.12
	sun.rotation = Vector3(-0.9, 0.6, 0)
	room.add_child(sun)
	var sun2 := DirectionalLight3D.new()
	sun2.light_energy = 0.05
	sun2.rotation = Vector3(-0.3, -2.2, 0)
	room.add_child(sun2)
	var men := []
	var states := [["idle", 0, 0, 0, {}], ["walk", 2.4, 0, 0, {}], ["run a", 5, 0, 0, {"run": 1.0}], ["run b", 5, 0, 0, {"run": 1.0}], ["aim", 0, 0, 1, {}], ["aim walk", 1.8, 0, 1, {}], ["strafe", 0, 1.8, 1, {}],
		["crouch", 0, 0, 1, {"crouch": 1.0}], ["crouch go", 1.6, 0, 0.0, {"crouch": 1.0}], ["lean r", 0, 0, 1, {"lean": 1.0}], ["lean l", 0, 0, 1, {"lean": -1.0}], ["slide", 4, 0, 0, {"slide": 1.0}], ["slide aim", 4, 0, 1, {"slide": 1.0}], ["tuck", 0, 0, 0, {"tuck": 1.0}], ["reload a", 0, 0, 0, {"reload": 0.17}], ["reload b", 0, 0, 0, {"reload": 0.45}], ["reload c", 0, 0, 0, {"reload": 0.74}]]
	var hero: bool = main.args.has("hero")
	for i in states.size():
		var h: Node3D
		if hero:
			h = Hero.new()
			room.add_child(h)
		else:
			h = Soldier.new()
			room.add_child(h)
			h.call("setup", i)
		h.position = Vector3((i % 9) * 1.5 - 6.0, 0, 3.2 * (i / 9))
		h.rotation.y = -PI / 2 if not main.args.has("front") else PI
		men.append(h)
	var cam := Camera3D.new()
	cam.cull_mask = 0xFFFFF
	room.add_child(cam)
	cam.fov = 40
	cam.position = Vector3(0, 6.5, 14.0)
	cam.look_at(room.global_position + Vector3(0, 0.55, 1.2))
	cam.make_current()
	for n in 75:
		for i in men.size():
			var q: Array = states[i]
			var dt := 0.02 if q[0] != "run b" else 0.0225
			if hero:
				var o: Dictionary = {"fwd": float(q[1]), "side": float(q[2]), "aim": float(q[3])}
				o.merge(q[4])
				men[i].update(dt, o)
			else:
				men[i].update(dt, q[1], q[2], q[3], 0.0, q[4])
		cam.make_current()
		await frames(1)
	await snap()
	if main.args.has("near"):
		for k: String in String(main.args["near"]).split(","):
			var m: Node3D = men[int(k)]
			cam.position = m.position + Vector3(0.35, 1.5, 2.6)
			cam.look_at(m.global_position + Vector3(0, 1.0, 0))
			await frames(3)
			await snap("near" + k)

## A soldier made to go over a wall, then into a slide, then to strike whoever stands there.
func hop() -> void:
	G.held_back = true
	await frames(10)
	var f := P.facing()
	var p0 := P.global_position
	var e: Enemy = G.debug_spawn(p0.x + f.x * 6.0, p0.z + f.z * 6.0, p0.y)
	e.role = "rush"
	var b := _slab(p0 + f * 3.5, Vector3(3, 1.0, 0.3))
	b.global_basis = Basis(Vector3.UP, P.yaw)
	await frames(2)
	e.goal = p0 + f * 1.2
	e.hop = -f
	e.path = PackedVector3Array([e.global_position, p0 + f * 4.25])
	e.path_i = 1
	e.cover = e.goal
	e.peek = e.goal
	e.mode = "toCover"
	e.mode_t = 0.0
	for i in 60:
		await frames(5)
		if i % 2 == 0 or e.over_t >= 0.0:
			say("t %.2f" % (i / 12.0), "dist %.2f y %.2f" % [e.global_position.distance_to(p0), e.global_position.y - p0.y], "over %.2f hit %.2f" % [e.over_t, e.hit_t], "mode %s v %.1f run %s" % [e.mode, Vector2(e.velocity.x, e.velocity.z).length(), e.running], "hp %.0f" % G.hp)

## A plate put into the vest, a moment at a time (--ids; --set=view:1 for the body), and then the screen as it is.
func plates() -> void:
	G.held_back = true
	G.hud.visible = true
	for id: String in String(main.args.get("ids", "ar15")).split(","):
		G.take_gun(id)
		G.switch_t = 0.0
		G.vm._draw = 1.0
		await frames(12)
		G.plate = 60.0
		G.spare = 3
		for t: float in [0.18, 0.4, 0.58, 0.74, 0.9, 1.0]:
			G.vm.plate_up()
			for k in 3:
				G.vm._plating = t - 0.001
				G.plate_t = t
				G._set_in = true
				await get_tree().process_frame
			await snap("%s_%02d" % [id, roundi(t * 100.0)])
		G.stop_plate()
	await frames(20)
	G.drop_plate(P.global_position + P.facing() * 1.6)
	P.pitch = -0.6
	await frames(20)
	await snap("ground")

## Soldiers in the light of the map they fight in, about the player: --at=x,y,z --yaw=
func men() -> void:
	G.held_back = true
	Settings.put("view", 0)
	P.third = 0.0
	await frames(6)
	if main.args.has("at"):
		var a: PackedFloat64Array = String(main.args["at"]).split_floats(",")
		P.respawn(Vector3(a[0], a[1], a[2]), float(main.args.get("yaw", "0")))
	await frames(6)
	var f := P.facing()
	var r := Vector3(-f.z, 0, f.x)
	var states := [[4.2, -1.3, {"run": 1.0}, 5.0, 0.0], [5.0, 0.2, {"crouch": 1.0}, 0.0, 1.0], [6.4, 1.6, {"lean": 1.0}, 0.0, 1.0], [3.4, 1.2, {"reload": 0.45}, 0.0, 0.0]]
	var all := []
	for q: Array in states:
		var p: Vector3 = P.global_position + f * q[0] + r * q[1]
		if G.site:
			p = G.site.floor_at(p + Vector3(0, 0.4, 0))
		var e: Enemy = G.debug_spawn(p.x, p.z, p.y)
		e.frozen = true
		e.set_process(false)
		all.append(e)
	for i in int(main.args.get("wait", "50")):
		for k in all.size():
			var e: Enemy = all[k]
			var q: Array = states[k]
			var o: Dictionary = (q[2] as Dictionary).duplicate()
			o["aim_at"] = P.eye()
			var to := P.global_position - e.global_position
			e.body.global_transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z) + (0.9 if k == 0 else 0.0)), e.global_position)
			e.body.update(0.02, q[3], 0.0, q[4], 0.0, o)
		await frames(1)
	await snap()

## The same views with and without leaving out what is hidden: what each draws, and whether any point of the
## picture is another. --n=<views> --seed=
func hides() -> void:
	G.held_back = true
	G.hud.visible = false
	Settings.put("view", 0)
	P.third = 0.0
	await frames(10)
	if main.seen:
		main.seen._wait = 0
	var v: Viewport = main.eye
	var vps := [v.get_viewport_rid()]
	if main.mirror:
		vps.append(main.mirror.get_viewport_rid())
	seed(int(main.args.get("seed", "3")))
	var spots: PackedVector3Array = G.site.places() if G.site else PackedVector3Array()
	var tot := [0.0, 0.0, 0.0, 0.0]
	var worst := 0.0
	G.vm.visible = false
	for i in int(main.args.get("foes", "0")): # (some of them about, wherever they happen to be)
		var q: Vector3 = spots[randi() % spots.size()] if G.site else Vector3(randf_range(-60, 60), 0, randf_range(-30, 30))
		var e: Enemy = G.debug_spawn(q.x, q.z, q.y)
		if e:
			e.frozen = true
	for i in int(main.args.get("n", "20")):
		if main.args.has("near"): # (only spots near this one: x,y,z,far)
			var c: PackedFloat64Array = String(main.args["near"]).split_floats(",")
			spots = PackedVector3Array(Array(spots).filter(func(q: Vector3) -> bool: return q.distance_to(Vector3(c[0], c[1], c[2])) < c[3]))
		var p := Vector3.ZERO
		if G.site:
			p = spots[randi() % spots.size()]
		else:
			var way := G.find_path(P.global_position, Vector3(randf_range(-60, 60), 0, randf_range(-40, 40)))
			if way.is_empty():
				continue
			p = way[-1]
		P.respawn(p, randf() * TAU)
		P.pitch = randf_range(-0.25, 0.3)
		await frames(3)
		Engine.time_scale = 0.001
		var pics: Array[Image] = []
		var row := []
		for on: bool in [false, true, false]:
			if main.seen:
				main.seen.off = not on
			else:
				v.use_occlusion_culling = on
			await frames(2)
			await RenderingServer.frame_post_draw
			pics.append(v.get_texture().get_image())
			var d := 0
			var t := 0
			for r: RID in vps:
				d += RenderingServer.viewport_get_render_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				t += RenderingServer.viewport_get_render_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			row.append_array([d, t])
		Engine.time_scale = 1.0
		var off := func(a: Image, b: Image) -> Array:
			var x := a.get_data()
			var y := b.get_data()
			var step := x.size() / (a.get_width() * a.get_height())
			var n := 0
			var top := 0
			for k in range(0, x.size() - 2, step * 3):
				var e := maxi(absi(x[k] - y[k]), maxi(absi(x[k + 1] - y[k + 1]), absi(x[k + 2] - y[k + 2])))
				top = maxi(top, e)
				if e > 10:
					n += 1
			return [n, top]
		var noise: Array = off.call(pics[0], pics[2])
		var got: Array = off.call(pics[1], pics[2])
		for k in 4:
			tot[k] += row[k]
		worst = maxf(worst, got[0] - noise[0])
		say("%d at %s" % [i, p.snapped(Vector3.ONE * 0.1)], "yaw %.2f" % P.yaw, "draws %d > %d  triangles %d > %d" % [row[0], row[2], row[1], row[3]], "points changed %d (most %d), of itself %d (%d)" % [got[0], got[1], noise[0], noise[1]])
		if got[0] > noise[0] + 30 and main.args.has("out"):
			pics[1].save_png("%s_%d_on.png" % [main.args["out"], i])
			pics[2].save_png("%s_%d_off.png" % [main.args["out"], i])
	say("whole", "draws %.0f %%" % (100.0 * tot[2] / tot[0]), "triangles %.0f %%" % (100.0 * tot[3] / tot[1]), "worst %d" % worst)

## The performance test, whole, and its page.
func bench() -> void:
	main.bench.length = float(main.args.get("n", "20"))
	main.bench.start()
	say("started", main.bench.on)
	var t0 := Time.get_ticks_msec()
	while main.bench.on:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 20000:
			t0 = Time.get_ticks_msec()
			say("  at", "%.1f s, part %d of %d, card %d, place %s" % [main.bench._t, main.bench._k, main.bench._parts.size(), main.bench._card.size(), P.global_position.snapped(Vector3.ONE * 0.1)])
	print(main.bench.report)
	await frames(4)
	await snap("bench")

## What the pictures now loaded take in the card's memory, by folder and the largest first.
func pics() -> void:
	await frames(4)
	var by := {}
	var tot := 0.0
	var rows := []
	var dirs := ["res://"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for n in DirAccess.get_directories_at(d):
			if not n.begins_with("."):
				dirs.append(d.path_join(n))
		for f in DirAccess.get_files_at(d):
			var p := d.path_join(f.trim_suffix(".import"))
			if not f.ends_with(".import") or not ResourceLoader.has_cached(p):
				continue
			var t := load(p) as Texture2D
			if t:
				var raw := "compress/mode=0" in FileAccess.get_file_as_string(d.path_join(f))
				var mb := t.get_width() * t.get_height() * 4.0 / 3.0 * (4.0 if raw else 1.0) / 1048576.0
				tot += mb
				by[d] = float(by.get(d, 0.0)) + mb
				rows.append([mb, p, t.get_width(), t.get_height()])
	for k: String in by:
		if by[k] > 1.0:
			say("%7.1f MB  %s" % [by[k], k])
	say("whole", tot, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0)
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for r: Array in rows.slice(0, int(main.args.get("n", "40"))):
		say("%7.1f MB  %s  %dx%d" % r)

## The dead and one who stands up on things, and a runner with a low wall in his way.
func perch() -> void:
	G.held_back = true
	var root := StaticBody3D.new()
	root.collision_layer = Phys.WORLD
	main.add_child(root)
	var base := P.global_position
	var f := P.facing()
	var block := func(at: Vector3, size: Vector3) -> void:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		c.shape = b
		c.position = at + Vector3(0, size.y / 2, 0)
		c.basis = Basis(Vector3.UP, P.yaw)
		root.add_child(c)
	for q: Array in [["walker", 1.2, 1.2], ["walker", 1.9, 1.0], ["runner", 1.9, 1.2], ["runner", 2.6, 1.2], ["runner", -1.0, 0.0]]:
		for c in root.get_children():
			c.free()
		var h: float = q[1]
		if h > 0.0:
			block.call(base, Vector3(q[2] * 2, h, q[2] * 2))
			P.respawn(base + Vector3(0, h + 0.05, 0), P.yaw)
		else:
			block.call(base + f * 3.0, Vector3(7.0, 1.0, 0.3))
			P.respawn(base, P.yaw)
		await frames(20)
		G.hp = G.full_hp
		G.plate = 0.0
		var at := base + f * 6.0
		var z: Zombie = G.undead.debug_spawn(Vector3(at.x, base.y, at.z), q[0])
		var seen := {}
		var top := 0.0
		var hurt := -1.0
		for i in 600:
			await get_tree().process_frame
			seen[z.state] = int(seen.get(z.state, 0)) + 1
			top = maxf(top, z.global_position.y - base.y)
			if G.hp < G.full_hp and hurt < 0.0:
				hurt = i / 60.0
				break
			if G.dead:
				break
		say(q, "hurt him at %.1f s, highest %.2f, apart %.2f, states %s" % [hurt, top, z.global_position.distance_to(P.global_position), seen])
		z.die()
		z.bury()
		await frames(10)

## Down the bank at the map's edge and back: --at=x,y,z --yaw=
func astray() -> void:
	G.held_back = true
	while not G.site.ready_ways():
		await frames(2)
	var a: PackedFloat64Array = String(main.args["at"]).split_floats(",")
	P.respawn(Vector3(a[0], a[1], a[2]), float(main.args["yaw"]))
	P.force_move = Vector2(0, 1)
	P.in_run = true
	for i in 24:
		await frames(20)
		var c: Vector3 = G.site.near(P.global_position)
		say(P.global_position.snapped(Vector3.ONE * 0.1), "off %.1f under %.1f astray %.2f" % [Vector2(c.x - P.global_position.x, c.z - P.global_position.z).length(), c.y - P.global_position.y, G._astray])

## Maps and guns in files of their own, taken in as from the menu: --pack=<file>;<file>
func addpacks() -> void:
	var now := func() -> void: say("whole", Packs.CALLED.keys().map(func(k: String) -> String: return "%s %s lacks %s" % [k, Packs._whole(k), Packs.missing(k)]))
	now.call()
	await Packs.take(String(main.args["pack"]).split(";"), get_tree(), func(what: String, done: bool) -> void:
		if done or not "%" in what:
			say(what, done))
	now.call()

## What each part of the picture takes of the card, standing still: each put away by itself. --at=x,z,yaw,y --only=
func split() -> void:
	var v: RID = main.eye.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v, true)
	var vp: Viewport = main.eye
	var probes := G.site.find_children("*", "ReflectionProbe", false, false) if G.site else []
	var lamps := G.site.find_children("*", "Light3D", false, false) if G.site else []
	var show := func(a: Array, on: bool) -> void:
		for n in a:
			n.visible = on
	var parts := {
		"base": [func() -> void: pass, func() -> void: pass],
		"lamps": [show.bind(lamps, false), show.bind(lamps, true)],
		"lampshadows": [func() -> void: lamps.map(func(l: Light3D) -> void:
			l.set_meta("sh", l.shadow_enabled)
			l.shadow_enabled = false), func() -> void: lamps.map(func(l: Light3D) -> void: l.shadow_enabled = l.get_meta("sh"))],
		"probes": [show.bind(probes, false), show.bind(probes, true)],
		"torch": [func() -> void: G.beam.on = false, func() -> void: G.beam.on = true],
		"torchshadow": [func() -> void: G.beam._light.shadow_enabled = false, func() -> void: G.beam._light.shadow_enabled = true],
		"gun": [func() -> void: P.vm.visible = false, func() -> void: P.vm.visible = true],
		"msaa": [func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: vp.msaa_3d = Viewport.MSAA_4X],
		"glow": [func() -> void: main.env.glow_enabled = false, func() -> void: main.env.glow_enabled = true],
		"meter": [func() -> void: P.cam.compositor.compositor_effects[0].enabled = false, func() -> void: P.cam.compositor.compositor_effects[0].enabled = true],
		"shading": [func() -> void: vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED, func() -> void: vp.debug_draw = Viewport.DEBUG_DRAW_DISABLED],
		"map": [func() -> void: G.site.get_node("Still").visible = false, func() -> void: G.site.get_node("Still").visible = true],
		"herds": [func() -> void: G.site.find_children("*", "MultiMeshInstance3D", true, false).map(func(h: Node3D) -> void: h.visible = false), func() -> void: G.site.find_children("*", "MultiMeshInstance3D", true, false).map(func(h: Node3D) -> void: h.visible = true)],
		"all lights": [func() -> void:
			show.call(lamps, false)
			show.call(probes, false)
			G.beam.on = false, func() -> void:
			show.call(lamps, true)
			show.call(probes, true)
			G.beam.on = true],
	}
	G.held_back = true
	await frames(int(main.args.get("first", "6")))
	for k: String in (String(main.args["only"]).split(",") if main.args.has("only") else parts.keys()):
		parts[k][0].call()
		await frames(3)
		var g := INF # (the least of some: what else the machine does only adds to it)
		for i in int(main.args.get("each", "4")):
			await frames(1)
			g = minf(g, RenderingServer.viewport_get_measured_render_time_gpu(v))
		var r := func(t: int, w: int) -> int: return RenderingServer.viewport_get_render_info(v, t, w)
		say(k, "gpu %.0f ms" % g, "draws %d + %d" % [r.call(0, 2), r.call(1, 2)], "thousands of triangles %d + %d" % [r.call(0, 1) / 1000, r.call(1, 1) / 1000])
		parts[k][1].call()

## What the storm takes of the card: the port as it rains, then each part of it put away in turn, then dry.
func wet() -> void:
	G.held_back = true
	var vps := [main.eye.get_viewport_rid(), main.mirror.get_viewport_rid()]
	for v: RID in vps:
		RenderingServer.viewport_set_measure_render_time(v, true)
	var rain: Node3D = main.get_node("Rain")
	var layers := rain.find_children("*", "MultiMeshInstance3D", false, false)
	var parts := {"all": [func() -> void: pass, func() -> void: pass],
		"no mirror": [func() -> void: main.mirror.on(false), func() -> void: main.mirror.on(true)],
		"no rain in the air": [func() -> void: rain.visible = false, func() -> void: rain.visible = true],
		"no lens": [func() -> void: main._post_m.set_shader_parameter("wet", 0.0), func() -> void: main.wet_lens()],
		"lightning": [func() -> void: main.storm._light.visible = true, func() -> void: main.storm._light.visible = false],
		"dry": [func() -> void: Settings.put("weather", "seco"), func() -> void: Settings.put("weather", "lluvia")]}
	for i in layers.size():
		parts["no layer %d (%d)" % [i, layers[i].multimesh.instance_count]] = [func() -> void: layers[i].visible = false, func() -> void: layers[i].visible = true]
	await frames(int(main.args.get("first", "8")))
	for k: String in parts:
		parts[k][0].call()
		await frames(4)
		var g := [INF, INF]
		var t := INF
		for i in int(main.args.get("each", "4")):
			var t0 := Time.get_ticks_usec()
			await frames(1)
			t = minf(t, (Time.get_ticks_usec() - t0) / 1000.0)
			for j in 2:
				g[j] = minf(g[j], RenderingServer.viewport_get_measured_render_time_gpu(vps[j]))
		var r := func(j: int, w: int) -> int: return RenderingServer.viewport_get_render_info(vps[j], 0, w)
		say(k, "frame %.0f ms" % t, "picture %.0f, mirror %.0f" % g, "draws %d + %d" % [r.call(0, 2), r.call(1, 2)], "thousands of triangles %d + %d" % [r.call(0, 1) / 1000, r.call(1, 1) / 1000])
		parts[k][1].call()

## What it takes the processor to choose the cells of rain, and how many drops are then drawn.
func cells() -> void:
	await frames(5)
	var rain: Rain = main.get_node("Rain")
	rain.set_process(false)
	for all in [false, true]:
		for pitch: float in [0.0, -0.6, 0.6]:
			var t := 0
			var most := 0
			var n := 0
			for i in 60:
				P.cam.global_basis = Basis.from_euler(Vector3(pitch, i * TAU / 60.0, 0))
				rain._fov = 0.0
				rain._all = not all
				Lit._I._dark = not all
				var t0 := Time.get_ticks_usec()
				rain._process(0.0)
				var u := Time.get_ticks_usec() - t0
				t += u
				most = maxi(most, u)
				n += rain.shown
			say("all" if all else "lit", pitch, "%.2f ms, %.2f at most" % [t / 60000.0, most / 1000.0], "%d drops" % (n / 60), rain.decks.map(func(d: Rain.Deck) -> int: return d.mm.visible_instance_count))

## Pictures by the player's own eyes, gun in hand: --see="x,y,z, to x,y,z, light|laser|both|off; ..." --to=file
func eyes() -> void:
	await frames(6)
	if main.args.has("side"): # (what hangs from the gun's side, of what it takes)
		var id: String = G.gun["id"]
		say("side", id, Mounts.choices(id, "side").map(func(c: Array) -> String: return c[0]))
		Mounts.put(id, "side", main.args["side"])
		await frames(4)
	var k := 0
	for t in String(main.args["see"]).split(";", false):
		var w := t.split(",")
		var c := Array(w.slice(0, 6)).map(func(x: String) -> float: return float(x))
		var a := Vector3(c[0], c[1], c[2])
		P.respawn(main.site.floor_at(a) if main.site else a, 0.0)
		await frames(2)
		var d := (Vector3(c[3], c[4], c[5]) - P.cam.global_position).normalized()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.y)
		var how := w[6].strip_edges() if w.size() > 6 else "light"
		G.beam.on = how != "off"
		G.beam.only = "" if how == "both" else how
		main.hud.aim = w.size() > 7
		await frames(int(main.args.get("n", "14")))
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(String(main.args["to"]) + "_%d.png" % k)
		say("eyes", "%d %s" % [k, how], "%.4f" % main.env.tonemap_exposure, main.meter.value, main._asked())
		k += 1

## The yard under a stroke of lightning that stays. --shot= --cam=
func flash() -> void:
	main.storm.still = true
	await frames(6)
	main.storm._dir = Vector3(0.5, 0.6, -0.6).normalized()
	main.storm.held = 1.0
	await frames(6)
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(String(main.args["to"]))
	say("flash", main.storm.power)

## What the wet ground's mirror draws: each of the layers it sees by itself, and what in it is most.
func mirrored() -> void:
	G.held_back = true
	var v: RID = main.mirror.get_viewport_rid()
	var cam: Camera3D = main.mirror.cam
	var mask := cam.cull_mask
	await frames(8)
	for b in 32:
		if mask & (1 << b):
			cam.cull_mask = 1 << b
			await frames(3)
			say("layer %d" % (b + 1), "draws %d, thousands of triangles %d" % [RenderingServer.viewport_get_render_info(v, 0, 2), RenderingServer.viewport_get_render_info(v, 0, 1) / 1000])
	cam.cull_mask = mask
	var by := {}
	for g: Node in main.find_children("*", "GeometryInstance3D", true, false):
		if g.is_visible_in_tree() and g.layers & mask and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			var me: Mesh = g.multimesh.mesh if g is MultiMeshInstance3D else (g.mesh if g is MeshInstance3D else null)
			var n := 0
			if me:
				for s in me.get_surface_count():
					var d := RenderingServer.mesh_get_surface(me.get_rid(), s)
					n += (d["index_count"] if d.get("index_count", 0) else d["vertex_count"]) / 3
				if g is MultiMeshInstance3D:
					n *= g.multimesh.instance_count
			var k := String(main.get_path_to(g)).get_slice("/", 0)
			if not by.has(k):
				by[k] = [0, 0]
			by[k][0] += 1
			by[k][1] += n
	say("all there is", by)

## Can a soldier do with his body all that the player can: his speeds, his leap, his slide, down low, up onto
## what the player stands on and down from it again.
func peer() -> void:
	await frames(20)
	var p0 := P.global_position
	var f := P.facing()
	var r := Vector3(-f.z, 0, f.x)
	var fresh := func(at: Vector3) -> Enemy:
		for e in G.enemies:
			if e.alive:
				G.kill(e, Vector3.INF, Vector3.ZERO, false)
		var e: Enemy = G.debug_spawn(at.x, at.z, at.y)
		e.jump_cd = 99.0
		e.slide_cd = 99.0
		return e
	say("speeds", "walk %.2f = %.2f, run %.2f = %.2f, crouched %.2f = %.2f, step %.2f = %.2f, climbs %.2f = %.2f, leap %.2f = %.2f" % [Enemy.WALK, Player.WALK, Enemy.RUN, Player.RUN, Enemy.CROUCH_WALK, Player.CROUCH_WALK, Enemy.STEP, Player.STEP, Enemy.VAULT, Player.REACH, Enemy.JUMP, Player.JUMP])
	var e: Enemy = fresh.call(p0 + f * 9.0)
	G.held_back = true
	e.jump(r)
	var most := 0.0
	var a := e.global_position
	for i in 60:
		await frames(1)
		most = maxf(most, e.global_position.y - a.y)
		if i > 10 and e.is_on_floor():
			say("leap", "%.2f m up, %.2f aside in %.2f s" % [most, (e.global_position - a).dot(r), i / 60.0])
			break
	for h: float in [1.2, 1.9]:
		P.respawn(p0, P.yaw)
		var b := _slab(p0 + f * 1.0, Vector3(3.4, h, 3.4))
		await frames(4)
		P.global_position = p0 + f * 1.0 + Vector3(0, h + 0.02, 0)
		e = fresh.call(p0 + f * 10.0)
		e.role = "rush"
		e.last_seen = P.global_position
		var up := -1.0
		for i in 900:
			await frames(1)
			G.hp = G.full_hp
			e.mag = 30
			e.sees = false # (he is to come, not to stand off and fire)
			e.see_t = 9.0
			e.last_seen = P.global_position
			e.last_seen_at = G.time
			if up < 0.0 and e.global_position.y > p0.y + h - 0.1:
				up = i / 60.0
				break
		var there := e.global_position
		# and the player down again, on the far side
		P.global_position = p0 - f * 6.0
		var down := -1.0
		for i in 600:
			await frames(1)
			G.hp = G.full_hp
			e.sees = false
			e.see_t = 9.0
			e.last_seen = P.global_position
			e.last_seen_at = G.time
			if e.global_position.y < p0.y + 0.3:
				down = i / 60.0
				break
		say("up onto %.1f m" % h, "in %.1f s, at %.2f; down again in %.1f s" % [up, there.y - p0.y, down], "hop %s %s %s" % [e.hop, e.up_there, e.mode])
		b.queue_free()
		await frames(3)
	P.respawn(p0, P.yaw)
	e = fresh.call(p0 + f * 14.0)
	e.role = "rush"
	for i in 90:
		await frames(1)
		e.sees = false
		e.see_t = 9.0
	var v := e.speed
	a = e.global_position
	e.slide()
	var low := 9.0
	for i in 52:
		await frames(1)
		low = minf(low, e._cap.height)
	say("runs at %.2f" % v, "slides %.2f m, down to %.2f m" % [a.distance_to(e.global_position), low])
	var jumps := 0
	var slides := 0
	var seen := {}
	e.jump_cd = 0.0
	e.slide_cd = 0.0
	for i in 1800: # (and by himself, in half a minute under the player's gun)
		await frames(1)
		G.hp = G.full_hp
		e.hp = 100.0
		P.yaw = atan2(-(e.global_position.x - P.global_position.x), -(e.global_position.z - P.global_position.z))
		if e._air > 0.12 and e._air < 0.15:
			jumps += 1
		if e.slid >= 0.0 and e.slid < 1.5 / 60.0:
			slides += 1
		seen[e.mode + (" sees" if e.sees else "") + (" run" if e.running else "")] = seen.get(e.mode + (" sees" if e.sees else "") + (" run" if e.running else ""), 0) + 1
	var dd := P.global_position.distance_to(e.global_position)
	say("at the end", "%.1f m off, in sights %s, on the floor %s, crouch %.1f, jump_cd %.1f" % [dd, e._in_sights(dd), e.is_on_floor(), e.crouch, e.jump_cd])
	say("by himself in 30 s, %s" % e.role, "leaps %d slides %d" % [jumps, slides], seen)
