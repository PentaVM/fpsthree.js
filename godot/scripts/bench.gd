class_name Bench
extends Node
## The performance test (bench.js): twenty seconds walking the yard with soldiers in it, the
## time of every frame measured as the game is really played.

const LENGTH := 20.0
var on := false
var game: Game
var player: Player
var hud: Hud
var _t := 0.0
var _path := PackedVector3Array()
var _i := 0
var _ms := PackedFloat32Array()
var _last := 0

func _route() -> bool:
	for k in 40:
		var a := randf() * TAU
		var d := randf_range(45, 75)
		var p := player.global_position + Vector3(cos(a) * d, 0, sin(a) * d)
		_path = game.find_path(player.global_position, p)
		var len := 0.0
		for i in range(1, _path.size()):
			len += _path[i].distance_to(_path[i - 1])
		if len > 35.0:
			return true
	return false

func start() -> void:
	game.restart()
	if not _route():
		return
	game.held_back = true
	for u in [0.3, 0.5, 0.7, 0.95]:
		var q := _path[clampi(roundi(u * (_path.size() - 1)), 1, _path.size() - 1)]
		game.debug_spawn(q.x + (0.0 if game.site else 2.0), q.z, q.y)
	on = true
	_t = 0.0
	_i = 1
	_ms.clear()
	_last = Time.get_ticks_usec()

func stop() -> void:
	on = false
	player.force_move = Vector2.ZERO
	game.held_back = false

func _process(dt: float) -> void:
	if not on:
		return
	var now := Time.get_ticks_usec()
	_t += dt
	if _t > 1.0: # (the first second warms up)
		_ms.append((now - _last) / 1000.0)
	_last = now
	game.hp = game.full_hp
	hud.toast("PRUEBA DE RENDIMIENTO · %d s" % ceili(LENGTH - _t), 0.2)
	var p := Vector2(player.global_position.x, player.global_position.z)
	if p.distance_to(Enemy.flat(_path[_i])) < 1.2:
		_i += 1
		if _i >= _path.size():
			_path.reverse()
			_i = 1
	var to := Enemy.flat(_path[_i]) - p
	var y := atan2(-to.x, -to.y)
	player.yaw += wrapf(y - player.yaw, -PI, PI) * minf(1.0, dt * 3.0)
	player.pitch = lerpf(player.pitch, 0.0, minf(1.0, dt * 2.0))
	player.force_move = Vector2(0, 1)
	if _t >= LENGTH + 1.0:
		stop()
		_ms.sort()
		var sum := 0.0
		for m in _ms:
			sum += m
		var n := maxi(1, _ms.size())
		var low := 0.0
		var k := maxi(1, n / 100)
		for i in k:
			low += _ms[n - 1 - i]
		var avg := 1000.0 * n / maxf(sum, 0.001)
		var advice := "Va muy fluido: puedes subir la resolución de la escena por encima del 100 %."
		if avg < 28.0:
			advice = "Va justo. Prueba la calidad «Alta» o baja un poco la resolución de la escena."
		elif avg < 50.0:
			advice = "Se puede jugar bien. Con la calidad «Alta» ganarías fluidez."
		hud.menu.result({"avg": avg, "low": 1000.0 * k / maxf(low, 0.001), "ms": sum / n, "advice": advice})
