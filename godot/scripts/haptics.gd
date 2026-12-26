class_name Haptics
extends RefCounted
## The phone's motor and the gamepad's (haptics.js): a tick a round, a firmer pulse for a hit, a
## double one for a kill, a thud by the damage taken, a long one at death.

static var _until := 0
static var _sent := PackedInt64Array() # (what the other thread was given: to be asked for once it is done)

static func _buzz(ms: int, amp: float, prio := 0) -> void:
	var k: float = Settings.v["vibration"]
	if k <= 0.0:
		return
	var t := Time.get_ticks_msec()
	if t < _until and prio < 1:
		return
	_until = t + ms
	if OS.has_feature("mobile"):
		# (it goes out of the game to ask the telephone, and waits for it: a thousandth and a half at each round)
		for i in range(_sent.size() - 1, -1, -1):
			if WorkerThreadPool.is_task_completed(_sent[i]):
				WorkerThreadPool.wait_for_task_completion(_sent[i])
				_sent.remove_at(i)
		_sent.append(WorkerThreadPool.add_task(Input.vibrate_handheld.bind(maxi(1, roundi(ms * (0.4 + 0.6 * k))), clampf(amp * (0.4 + 0.6 * k), 0.05, 1.0)), true, "buzz"))
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, amp * k * 0.7, amp * k * 0.5, ms / 1000.0 * 1.6)

static func fire(recoil := 1.0) -> void:
	_buzz(11 + int(5.0 * recoil), clampf(0.3 + 0.25 * recoil, 0.0, 1.0))

static func hit(kill: bool, head: bool) -> void:
	_buzz(48 if kill and head else (36 if kill else (24 if head else 18)), 0.8 if kill else 0.5, 1)

static func hurt(dmg: float) -> void:
	_buzz(mini(140, 40 + int(dmg * 6.0)), clampf(0.5 + dmg / 30.0, 0.0, 1.0), 1)

static func reload() -> void:
	_buzz(22, 0.45)

static func death() -> void:
	_buzz(400, 1.0, 1)
