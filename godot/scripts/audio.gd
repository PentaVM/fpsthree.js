extends Node
## The sound: the web game's synthesised sounds recorded to WAV
## (tools/bake-sounds.cjs): the storm's bed, the suppressed rifle, the
## soldiers' shots by distance, rounds off steel, hits, the reload's steps.

const DIR := "res://sounds/"
var _streams := {}
var _flat: Array[AudioStreamPlayer] = []
var _spatial: Array[AudioStreamPlayer3D] = []
var _fi := 0
var _si := 0
# a few quiet ones (the web game's mix lifts them through its compressor)
const BOOST := {"hit": 9.0, "hit_head": 9.0, "aim_on": 8.0, "aim_off": 8.0, "empty": 6.0, "gear": 6.0, "crouch_up": 6.0, "reload_release": 4.0}

func _ready() -> void:
	for f in DirAccess.get_files_at(DIR):
		var n := f.trim_suffix(".import")
		if n.ends_with(".wav") and not _streams.has(n.get_basename()):
			_streams[n.get_basename()] = load(DIR + n)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for i in 12:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED # (the recordings carry their distance)
		p.max_db = 6.0
		p.panning_strength = 0.8
		add_child(p)
		_spatial.append(p)
	var storm: AudioStreamWAV = _streams.get("storm")
	if storm:
		# (looped by its import settings: sounds/storm.wav.import)
		var bed := AudioStreamPlayer.new()
		bed.stream = storm
		bed.volume_db = -3.0
		add_child(bed)
		bed.play()

func _pick(name: String) -> AudioStream:
	if _streams.has(name):
		return _streams[name]
	# name1, name2...: one of them
	var opts := []
	for i in range(1, 5):
		if _streams.has(name + str(i)):
			opts.append(_streams[name + str(i)])
	return opts.pick_random() if opts.size() > 0 else null

func play(name: String, db := 0.0, pitch := 1.0) -> void:
	var s := _pick(name)
	if s == null:
		return
	var p := _flat[_fi % _flat.size()]
	_fi += 1
	p.stream = s
	p.volume_db = db + BOOST.get(name, 0.0)
	p.pitch_scale = pitch
	p.play()

func play_at(name: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	var s := _pick(name)
	if s == null:
		return
	var p := _spatial[_si % _spatial.size()]
	_si += 1
	p.stream = s
	p.global_position = pos
	p.volume_db = db + BOOST.get(name, 0.0)
	p.pitch_scale = pitch
	p.play()

## A soldier's shot from `dist` metres: the recording for about that far, and quieter on.
func enemy_shot(pos: Vector3, dist: float) -> void:
	var n := "enemy_near" if dist < 18.0 else ("enemy_mid" if dist < 50.0 else "enemy_far")
	var ref := 8.0 if dist < 18.0 else (30.0 if dist < 50.0 else 70.0)
	play_at(n, pos, clampf(-20.0 * log(maxf(dist, 2.0) / ref) / log(10.0) * 0.5, -12.0, 4.0), randf_range(0.95, 1.05))

## A reload's steps, at the web game's times scaled to this one's length.
func reload(len: float) -> void:
	var k := len / 2.35
	for st in [["reload_release", 0.42], ["reload_pouch", 0.78], ["reload_seat", 1.42]]:
		get_tree().create_timer(st[1] * k).timeout.connect(play.bind(st[0]))
