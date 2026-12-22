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
	await frames(3)
	await call(name)
	get_tree().quit()
	OS.kill(OS.get_process_id())

var _n := 0
func snap(name := "") -> void:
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

func _first(gun := "") -> void:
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

## The gun through its paces: --gun=ar15 --do=hip,aim,holo,reload,dry,frag,smoke,inspect,run,fire
func vmgun() -> void:
	var id: String = main.args.get("gun", "ar15")
	await _first(id)
	for d in String(main.args.get("do", "hip,aim")).split(","):
		match d:
			"hip":
				await snap("hip")
			"aim", "holo":
				Settings.put("sight", 1 if d == "holo" else 0)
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
		Settings.put("secondary" if Weapons.def(g)["slot"] == "secondary" else "primary", g)
		G.loadout()
		if Weapons.def(g)["slot"] == "secondary":
			G.switch_gun(1)
	var c := Camera3D.new()
	c.fov = 36
	c.cull_mask = P.cam.cull_mask
	main.add_child(c)
	c.current = true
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
			for a in [0.6, -1.9]:
				var o := P.global_position + Vector3(0, 0.9, 0)
				if P.hero.dead:
					o = P.hero.ragdoll.where()
				c.look_at_from_position(o + Vector3(sin(P.yaw + a) * 3.4, 0.5, cos(P.yaw + a) * 3.4), o)
				await frames(1)
				await snap("%s%d%s" % [d, i, "a" if a > 0 else "b"])
			await frames(10 if d != "die" else 14)

func _aim_at(p: Vector3) -> void:
	var d := p - P.eye()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = atan2(d.y, Vector2(d.x, d.z).length())

## Rounds into a soldier who stands still: what they do to him, and how he falls.
func combat() -> void:
	Settings.put("view", 0)
	P.third = 0.0
	var e := G.debug_spawn(30, -4.6)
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

## A whole fight with the player standing: do they come, see, shoot, take cover?
func waves() -> void:
	G.held_back = false
	G.between = 0.1
	var modes := {}
	for t in 40:
		await frames(60)
		G.hp = 100.0 if G.hp > 0 else G.hp
		for e in G.enemies:
			if e.alive:
				modes[e.mode] = modes.get(e.mode, 0) + 1
		if t % 5 == 4:
			var l := []
			for e in G.enemies:
				if e.alive:
					l.append("%s d%.0f v%.1f%s" % [e.mode, e.global_position.distance_to(P.global_position), e.speed, " SEES" if e.sees else ""])
			say("t%d wave %d queue %d" % [t + 1, G.wave, G.queue], l, "hurt %.0f ago" % G.since_hit)
	say("modes", modes)

func nades() -> void:
	var e := G.debug_spawn(31, -5.5)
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

func nades2() -> void:
	var e := G.debug_spawn(33, -4.6)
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
				main.get_viewport().use_taa = false
				undo = func() -> void: main.get_viewport().use_taa = true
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

## What burns, in the yard's own light: --do=fire,fpfire,blast,smoke,strike,enemy
func fxlook() -> void:
	main.get_node("Storm").still = true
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
			"blast":
				G.nades.throw("frag", P.global_position + Vector3(-9, 0.4, 1.5), Vector3.ZERO)
				(G.nades.live[-1]).t = 99.0
				for i in 5:
					await frames([1, 1, 2, 4, 8][i])
					await snap("%s%d" % [d, i])
			"smoke":
				G.nades.throw("smoke", P.global_position + Vector3(-9, 0.4, 1.5), Vector3.ZERO)
				(G.nades.live[-1]).t = 99.0
				for i in 3:
					await frames(12)
					await snap("%s%d" % [d, i])
			"strike":
				main.get_node("Storm").still = false
				main.get_node("Storm").strike()
				for i in 3:
					await frames(2)
					await snap("%s%d" % [d, i])
				main.get_node("Storm").still = true
			"enemy":
				var e := G.debug_spawn(P.global_position.x - 7.0, P.global_position.z - 1.0)
				e.frozen = true
				await frames(6)
				await snap(d)
	say("meter", main.meter.value if main.meter else 0.0, main.env.tonemap_exposure)

## A soldier from a fixed camera: --do=frozen,hunt,crouch,wound,down,die,arm
func looksoldier() -> void:
	main.hud.visible = false
	var c := Camera3D.new()
	c.fov = 36
	c.cull_mask = P.cam.cull_mask
	main.add_child(c)
	c.current = true
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.scale = Vector3(6, 1, 6)
	fl.position = Vector3(30, 0, -4.6)
	main.add_child(fl)
	for d in String(main.args.get("do", "frozen")).split(","):
		var e := G.debug_spawn(30, -4.6)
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
			await frames(1)
			await snap("%s%d" % [d, i])
			if d == "down":
				c.look_at_from_position(o + Vector3(3.5, 0.1, 0), o)
				await frames(1)
				await snap("%s%ds" % [d, i])
		say(d, e.global_position, e.mode, e.alive)
		e.queue_free()
		G.enemies.erase(e)
		await frames(3)
