class_name Sfx
extends Node
## Every sound: recordings made from the web game's synthesis (tools/bake-sounds.cjs) and
## from the physics of what the web never had (tools/bake-foley.py), placed in the yard.
## A sound falls with its distance and dulls with the air and the walls between; it
## arrives when it would, so a far shot's crack comes after its flash.

static var I: Sfx

const DIR := "res://sounds/"
const VOICES := 40
const FLAT := 16
const SPEED := 340.0
# a few quiet ones (the web game's mix lifts them through its compressor)
const BOOST := {"hit": 9.0, "hit_head": 9.0, "aim_on": 8.0, "aim_off": 8.0, "empty": 6.0, "gear": 6.0, "crouch_up": 6.0, "reload_release": 4.0,
	"reload_shell": 4.0, "reload_pumpBack": 3.0, "reload_pumpFwd": 3.0, "reload_draw": 6.0, "reload_slap": 3.0, "flip": 6.0, "pin": 6.0, "smoke_hiss": 6.0}

var _streams := {} # name -> [AudioStream, ...]
var _flat: Array[AudioStreamPlayer] = []
var _spatial: Array[AudioStreamPlayer3D] = []
var _fi := 0
var _si := 0
var _bed: AudioStreamPlayer
var _bed_lp: AudioEffectLowPassFilter
var _amb_t := 6.0
var _step := 0.0
var openness := 1.0 # 0 inside a shut container
var swell := 0.0
var rain := true # (weather.gd: on a dry day the storm's bed is no more than the wind and the sea, far off)
var _duck := 0.0
var _heart_t := 0.0

func _ready() -> void:
	I = self
	for i in AudioServer.bus_count: # (another map: none of the last one's echoes)
		while AudioServer.get_bus_effect_count(i) > 0:
			AudioServer.remove_bus_effect(i, 0)
	for b in ["Storm", "World", "Hands"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	_bed_lp = AudioEffectLowPassFilter.new()
	_bed_lp.cutoff_hz = 20500.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Storm"), _bed_lp)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)
	for f in ResourceLoader.list_directory(DIR):
		if f.ends_with(".wav"):
			var n := f.get_basename()
			var stem := n.rstrip("0123456789") if not n.begins_with("shot_") else n.left(-1)
			if stem == "":
				stem = n
			if not _streams.has(stem):
				_streams[stem] = []
			var s: AudioStream = load(DIR + f)
			_streams[stem].append(s)
			if n != stem:
				_streams[n] = [s]
	for i in FLAT:
		var p := AudioStreamPlayer.new()
		p.bus = "Hands"
		add_child(p)
		_flat.append(p)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "World"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED # (worked out here)
		p.max_db = 6.0
		p.panning_strength = 1.0
		p.attenuation_filter_db = 0.0
		add_child(p)
		_spatial.append(p)
	_bed = AudioStreamPlayer.new()
	_bed.stream = _streams["storm"][0]
	_bed.bus = "Storm"
	_bed.volume_db = -3.0
	add_child(_bed)
	_bed.play()

## In a migrated map: its own air in place of the storm, and as much echo as there is roof overhead.
var site: Site
var _echo: Array[AudioEffectReverb] = []
func walls(in_site: Site) -> void:
	site = in_site
	_bed.stream = _streams["woods" if site.kind["sound"] == "out" else "hollow"][0]
	_bed.play()
	for b in ["World", "Hands"]:
		var r := AudioEffectReverb.new()
		r.room_size = 0.42
		r.damping = 0.55
		r.spread = 0.9
		r.hipass = 0.12
		r.predelay_msec = 18.0
		r.predelay_feedback = 0.12
		r.wet = 0.24 if b == "World" else 0.15
		_echo.append(r)
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b), r)

func _in_site(dt: float) -> void:
	var out: bool = site.kind["sound"] == "out"
	var open := clampf(openness, 0.0, 1.0) if out else 0.0
	_bed_lp.cutoff_hz = lerpf(_bed_lp.cutoff_hz, 600.0 + 19900.0 * open * open if out else 20500.0, minf(1.0, dt * 4.0))
	_bed.volume_db = lerpf(_bed.volume_db, (-12.0 - (1.0 - open) * 7.0 if out else -13.0) - minf(_duck, 1.0) * 5.0, minf(1.0, dt * 4.0))
	for i in _echo.size():
		_echo[i].wet = lerpf(_echo[i].wet, (0.24 if i == 0 else 0.15) * (1.0 - open * 0.72), minf(1.0, dt * 4.0))
		_echo[i].room_size = lerpf(0.42 if not out else 0.26, 0.85, open)

static func volume(k: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(k, 0.0001)))

func _pick(name: String) -> AudioStream:
	var a: Array = _streams.get(name, [])
	return a.pick_random() if a.size() > 0 else null

## In the hands or the head: no place in the yard.
static func ui(name: String, db := 0.0, pitch := 1.0) -> void:
	if I == null:
		return
	var s := I._pick(name)
	if s == null:
		return
	var p := I._flat[I._fi % FLAT]
	I._fi += 1
	p.stream = s
	p.volume_db = db + float(BOOST.get(name, 0.0))
	p.pitch_scale = pitch
	p.play()

## Out in the yard. ref: metres at which it is as loud as recorded; far: past it, unheard.
static func at(name: String, pos: Vector3, db := 0.0, pitch := 1.0, ref := 6.0, far := 200.0) -> void:
	if I == null:
		return
	var cam := I.get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	if d > far:
		return
	var s := I._pick(name)
	if s == null:
		return
	var vol := db + float(BOOST.get(name, 0.0)) - 20.0 * log(maxf(d, ref) / ref) / log(10.0)
	if vol < -52.0:
		return
	# a wall between takes the edge off it
	var hidden := d > 3.0 and not Phys.ray(cam, cam.global_position, pos + (cam.global_position - pos).normalized() * 0.4, Phys.walls).is_empty()
	var go := func() -> void:
		var p: AudioStreamPlayer3D = null
		for k in VOICES: # a free voice, or the oldest
			var c := I._spatial[(I._si + k) % VOICES]
			if not c.playing:
				p = c
				I._si += k + 1
				break
		if p == null:
			p = I._spatial[I._si % VOICES]
			I._si += 1
		p.stream = s
		p.global_position = pos
		p.volume_db = vol - (5.0 if hidden else 0.0)
		p.attenuation_filter_cutoff_hz = clampf((3200.0 if hidden else 20500.0) - d * 90.0, 900.0, 20500.0)
		p.attenuation_filter_db = -24.0
		p.pitch_scale = pitch
		p.play()
	if d > 25.0:
		I.get_tree().create_timer(d / SPEED).timeout.connect(go)
	else:
		go.call()

## The player's own shot: the gun's recording, and the yard's answer off the stacks.
static func own_shot(id: String, quiet := false) -> void:
	if quiet:
		# (what is left of a shot behind a suppressor was recorded on the AR-15: lower and longer the more powder)
		var big: float = {"9": 0.0, "45": 0.25, "5.56": 0.3, "5.45": 0.3, "7.62": 0.6, "50": 0.75, "12": 0.9}.get(String(Weapons.def(id)["caliber"]).trim_prefix("."), 0.3)
		ui("own_shot", -2.0 if id == "ar15" else lerpf(-4.5, 0.5, big), randf_range(0.97, 1.03) * (1.0 if id == "ar15" else lerpf(1.16, 0.82, big)))
		return
	ui("shot_" + ("m4a1" if id == "ar15" else id), 2.0, randf_range(0.97, 1.03))
	ui("tail_yard", -13.0 if not Fx.site else -21.0, randf_range(0.92, 1.05))
	I._duck = 1.0

## A soldier's shot: the recording for about that far, and quieter on.
static func enemy_shot(pos: Vector3) -> void:
	var cam := I.get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(pos) if cam else 10.0
	if d < 18.0:
		at("enemy_near", pos, 1.0, randf_range(0.95, 1.05), 9.0)
	elif d < 50.0:
		at("enemy_mid", pos, 1.0, randf_range(0.95, 1.05), 30.0)
	else:
		at("enemy_far", pos, 1.0, randf_range(0.95, 1.05), 70.0)

static func explosion(pos: Vector3) -> void:
	var cam := I.get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(pos) if cam else 10.0
	at("explosion_near" if d < 26.0 else "explosion_far", pos, 5.0, randf_range(0.94, 1.04), 10.0 if d < 26.0 else 45.0, 400.0)
	at("tail_yard", pos, -4.0, 0.7, 14.0, 400.0)
	I._duck = 1.6 if d < 20.0 else 0.6

## dist km: near ones crack, far ones roll.
static func thunder(dist: float) -> void:
	var n := "thunder1" if dist < 3.5 else ("thunder2" if dist < 7.0 else "thunder3")
	I.get_tree().create_timer(minf(dist, 9.0) / 0.34 * 0.35).timeout.connect(func() -> void:
		if I:
			ui(n, -2.0 - dist * 0.9, randf_range(0.9, 1.08)))

static func step(pos: Vector3, running: bool, loud := 1.0, own := false) -> void:
	var n := "run_step" if running else "step"
	if I and I.site: # (dry, each floor by its own sound)
		n = {"wood": "step_wood", "earth": "step_earth"}.get(I.site.under(pos), "step_dry")
		loud *= 1.5 if running else 1.0
	at(n, pos, linear_to_db(maxf(0.05, loud)) - (7.0 if own else 3.0), randf_range(0.92, 1.1), 2.2, 30.0)
	if own and randf() < 0.45:
		ui("rattle", -20.0 + (6.0 if running else 0.0), randf_range(0.9, 1.1))

func _process(dt: float) -> void:
	_duck = maxf(0.0, _duck - dt * 1.6)
	if site:
		_in_site(dt)
		return
	var open := clampf(openness, 0.0, 1.0)
	_bed_lp.cutoff_hz = lerpf(_bed_lp.cutoff_hz, 700.0 + 19800.0 * open * open if rain else 420.0, minf(1.0, dt * 5.0))
	_bed.volume_db = lerpf(_bed.volume_db, (-3.0 if rain else -15.0) - (1.0 - open) * 5.0 + swell * 4.0 - minf(_duck, 1.0) * 5.0, minf(1.0, dt * 6.0))
	_amb_t -= dt
	if _amb_t <= 0.0: # the stacks working in the wind
		_amb_t = randf_range(5.0, 15.0) / (1.0 + swell)
		var cam := get_viewport().get_camera_3d()
		if cam:
			var a := randf() * TAU
			var r := randf_range(12.0, 40.0)
			at(["creak", "creak", "boom"].pick_random(), cam.global_position + Vector3(cos(a) * r, randf_range(0, 6), sin(a) * r), -9.0 + swell * 4.0, randf_range(0.8, 1.15), 10.0)

## The heart, when he is badly hurt.
func heartbeat(dt: float, hp: float) -> void:
	if hp > 38.0 or hp <= 0.0:
		_heart_t = 0.0
		return
	_heart_t -= dt
	if _heart_t <= 0.0:
		_heart_t = lerpf(0.52, 0.95, hp / 38.0)
		ui("heart", lerpf(-2.0, -14.0, hp / 38.0))
