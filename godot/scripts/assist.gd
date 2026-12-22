class_name Assist
extends Node
## The aim assist for thumbs and sticks (aimassist.js): the view slows as it crosses a soldier
## in the open, follows him a little while the player moves or turns, and closes on him as the
## sight comes up. Never for a mouse.

var game: Game
var player: Player
var hud: Hud
var _t := 0.0
var _clear := {}
var _aim := false
var _snap := 0.0
var _err := Vector2.ZERO
var _yaw := 0.0

func setup(g: Game, p: Player, h: Hud) -> void:
	game = g
	player = p
	hud = h

func _process(dt: float) -> void:
	if game == null:
		return
	player.assist_slow = 1.0
	player.assist_turn = Vector2.ZERO
	var strength: float = Settings.v["aimAssist"]
	var turning := absf(wrapf(player.yaw - _yaw, -PI, PI)) / maxf(dt, 0.001)
	_yaw = player.yaw
	if strength <= 0.0 or player.mouse or player.dead or not hud.playing():
		_aim = player.aiming
		return
	_t -= dt
	var check := _t <= 0.0
	if check:
		_t = 0.1
	var o := player.eye()
	# (over the shoulder the sight's line is the camera's, not the eye's)
	var from := o
	var look := Vector2(player.yaw, player.pitch)
	if player.third > 0.5:
		var f := -player.cam.global_basis.z
		from = player.cam.global_position
		look = Vector2(atan2(-f.x, -f.z), asin(clampf(f.y, -1.0, 1.0)))
	var best := {}
	var ba := INF
	for e in game.enemies:
		if not e.alive:
			_clear.erase(e)
			continue
		var d: float = e.global_position.distance_to(player.global_position)
		if d < 1.2 or d > 90.0:
			continue
		if check:
			_clear[e] = Phys.ray(player, o, e.eye(), Phys.SOLID).is_empty() and not game.nades.smoke_blocks(o, e.eye())
		if not _clear.get(e, false):
			continue
		var at: Vector3 = e.global_position + Vector3(0, lerpf(1.3, 1.46, clampf(d / 40.0, 0.0, 1.0)) * (0.35 if e.downed else 1.0), 0)
		var to := at - from
		var y := wrapf(atan2(-to.x, -to.z) - look.x, -PI, PI)
		var p := atan2(to.y, Vector2(to.x, to.z).length()) - look.y
		var a := Vector2(y * cos(player.pitch), p).length()
		if a < ba:
			ba = a
			best = {"y": y, "p": p, "r": atan(0.42 / d) + 0.012}
	var raised := player.aiming and not _aim
	_aim = player.aiming
	if best.is_empty():
		_snap = 0.0
		return
	var ads := player.aiming
	var r1: float = best["r"] * (1.6 if ads else 2.2)
	if ba < r1:
		player.assist_slow = 1.0 - strength * (0.55 if ads else 0.42) * (1.0 - ba / r1)
	var r2: float = best["r"] * (4.0 if ads else 5.5)
	if ba < r2 and (player.moving_speed() > 0.3 or turning > 0.02):
		var k: float = strength * (5.5 if ads else 3.2) * (1.0 - ba / r2) * dt
		player.assist_turn = Vector2(best["y"], best["p"] * 0.8) * minf(k, 1.0)
	if raised and ba < maxf(0.16, best["r"] * 6.0):
		_snap = 0.14
		_err = Vector2(best["y"], best["p"]) * (0.55 + 0.35 * strength)
	if _snap > 0.0:
		var s := minf(_snap, dt) / 0.14
		_snap -= dt
		player.assist_turn += _err * s
