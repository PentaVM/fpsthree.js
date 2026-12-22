extends CanvasLayer
## The HUD: the crosshair (a red dot when aiming), health and rounds, and on a
## phone the touch controls: a stick on the left, looking by dragging on the
## right, and buttons for firing, aiming, reloading, crouching and running.

var player: Node
var game: Node
var _status: Label
var _banner: Label
var _banner_sub: Label
var _banner_t := 0.0
var _hit_t := 0.0
var _hit_kill := false
var _hit_head := false
var _hurt_t := 0.0
var _hurt_dir := 0.0
var _death: Control
var _death_text: Label
var mobile := false
var _root: Control
var _ammo: Label
var _hp: ProgressBar
var _fps: Label
var _cross: Control
# touch
var _stick_id := -1
var _stick_c := Vector2.ZERO
var _stick_v := Vector2.ZERO
var _look_id := -1
var _look_last := Vector2.ZERO
var _btns := {} # name -> Rect2
var _held := {} # touch index -> button name
const STICK_R := 90.0

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	_root.add_child(_cross)
	_ammo = Label.new()
	_ammo.add_theme_font_size_override("font_size", 30)
	_ammo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.position = Vector2(-220, -70)
	_ammo.size = Vector2(200, 50)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_ammo)
	_hp = ProgressBar.new()
	_hp.max_value = 100
	_hp.show_percentage = false
	_hp.position = Vector2(20, 18)
	_hp.size = Vector2(220, 10)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.36, 0.85, 0.45)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	_hp.add_theme_stylebox_override("fill", fg)
	_hp.add_theme_stylebox_override("background", bg)
	_root.add_child(_hp)
	_fps = Label.new()
	_fps.position = Vector2(20, 34)
	_fps.add_theme_font_size_override("font_size", 14)
	_fps.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_root.add_child(_fps)
	_status = Label.new()
	_status.position = Vector2(20, 52)
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_root.add_child(_status)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-300, 90)
	_banner.size = Vector2(600, 60)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 44)
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_root.add_child(_banner)
	_banner_sub = Label.new()
	_banner_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_sub.position = Vector2(-300, 145)
	_banner_sub.size = Vector2(600, 30)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 20)
	_banner_sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_root.add_child(_banner_sub)
	_death = ColorRect.new()
	(_death as ColorRect).color = Color(0.25, 0, 0, 0.55)
	_death.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.visible = false
	_root.add_child(_death)
	_death_text = Label.new()
	_death_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death_text.add_theme_font_size_override("font_size", 30)
	_death.add_child(_death_text)
	if mobile:
		var t := Control.new()
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.draw.connect(_draw_touch.bind(t))
		_root.add_child(t)
		set_meta("touch", t)

func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var u := clampf(s.y / 720.0, 0.6, 2.0) * 1.0
	var r := 62.0 * u
	_btns = {
		"fire": Rect2(s.x - 170 * u, s.y - 300 * u, r * 2.1, r * 2.1),
		"aim": Rect2(s.x - 330 * u, s.y - 190 * u, r * 1.6, r * 1.6),
		"reload": Rect2(s.x - 150 * u, s.y - 150 * u, r * 1.3, r * 1.3),
		"crouch": Rect2(s.x - 300 * u, s.y - 330 * u, r * 1.3, r * 1.3),
		"run": Rect2(40 * u, s.y - 360 * u, r * 1.3, r * 1.3),
	}

func banner(title: String, sub: String) -> void:
	_banner.text = title
	_banner_sub.text = sub
	_banner_t = 3.0

func set_status(t: String) -> void:
	_status.text = t

func hit_marker(head: bool, kill := false) -> void:
	_hit_t = 0.25 if not kill else 0.45
	_hit_kill = kill
	_hit_head = head

## Hit by a round from `from`: the screen's edge reddens on that side.
func hurt(from: Vector3) -> void:
	_hurt_t = 0.6
	var cam: Camera3D = player.cam
	var d := from - cam.global_position
	var r := cam.global_basis.x
	var f := -cam.global_basis.z
	_hurt_dir = atan2(d.dot(r), d.dot(f))
	if mobile:
		Input.vibrate_handheld(60)

func death(wave: int, kills: int, heads: int) -> void:
	_death.visible = true
	_death_text.text = "HAS MUERTO\n\nOleada %d · Bajas %d · A la cabeza %d\n\n%s para volver a empezar" % [wave, kills, heads, "Toca" if mobile else "Haz clic"]

func _input(e: InputEvent) -> void:
	if game and game.dead and game.dead_t > 2.0 and ((e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed)):
		_death.visible = false
		game.restart()
		get_viewport().set_input_as_handled()
		return
	if not mobile or player == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_layout()
			for n in _btns:
				if _btns[n].grow(12).has_point(e.position):
					_held[e.index] = n
					_press(n, true)
					get_viewport().set_input_as_handled()
					return
			var s := get_viewport().get_visible_rect().size
			if e.position.x < s.x * 0.4 and _stick_id < 0:
				_stick_id = e.index
				_stick_c = e.position
				_stick_v = Vector2.ZERO
			elif _look_id < 0:
				_look_id = e.index
				_look_last = e.position
		else:
			if _held.has(e.index):
				_press(_held[e.index], false)
				_held.erase(e.index)
			if e.index == _stick_id:
				_stick_id = -1
				_stick_v = Vector2.ZERO
			if e.index == _look_id:
				_look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == _stick_id:
			_stick_v = ((e.position - _stick_c) / STICK_R).limit_length(1.0)
		elif e.index == _look_id:
			player.look((e.position - _look_last) * 0.0042 * (1.0 - 0.45 * player.aim))
			_look_last = e.position
		elif _held.get(e.index, "") == "fire":
			# firing while dragging the same thumb steers the look
			player.look(e.relative * 0.0042 * (1.0 - 0.45 * player.aim))

func _press(n: String, down: bool) -> void:
	match n:
		"fire":
			player.firing = down
		"aim":
			if down:
				player.aiming = not player.aiming
		"reload":
			if down:
				player.reload()
		"crouch":
			if down:
				player.crouching = not player.crouching
		"run":
			if down:
				player.running = not player.running

func _process(_dt: float) -> void:
	if player == null:
		return
	if mobile:
		player.move_input = Vector2(_stick_v.x, -_stick_v.y)
		if player.running and _stick_v.length() < 0.1:
			player.running = false
		get_meta("touch").queue_redraw()
	_ammo.text = "%d / %d" % [player.mag, player.reserve]
	if mobile:
		# on a phone the buttons take the bottom right: the rounds go up top
		_ammo.position = Vector2(get_viewport().get_visible_rect().size.x - 230, 14)
	_hp.value = player.health
	_fps.text = "%d FPS" % Engine.get_frames_per_second()
	_cross.queue_redraw()
	_banner_t -= _dt
	_banner.modulate.a = clampf(_banner_t, 0.0, 1.0)
	_banner_sub.modulate.a = _banner.modulate.a
	_hit_t -= _dt
	_hurt_t -= _dt

func _draw_cross() -> void:
	if player == null:
		return
	var c := _cross.get_viewport_rect().size * 0.5
	# a hit: the marker's four ticks (red for a kill)
	if _hit_t > 0.0:
		var hc := Color(1, 0.2, 0.15, 1) if _hit_kill else Color(1, 1, 1, 0.95)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_cross.draw_line(c + d * 7.0, c + d * (15.0 if _hit_head else 12.0), hc, 2.0)
	# hurt: a red arc at the edge toward the shooter
	if _hurt_t > 0.0:
		var s := _cross.get_viewport_rect().size
		var rr := minf(s.x, s.y) * 0.42
		var a0 := _hurt_dir - PI / 2.0
		_cross.draw_arc(c, rr, a0 - 0.35, a0 + 0.35, 24, Color(0.9, 0.05, 0.03, 0.7 * minf(1.0, _hurt_t / 0.3)), 10.0)
	var a: float = player.aim
	var gap: float = lerpf(14.0, 6.0, a) + player.spread * 14.0
	var col := Color(1, 1, 1, 0.85 * (1.0 - a))
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_cross.draw_line(c + d * gap, c + d * (gap + 9.0), col, 2.0)
	# aiming: the red dot
	if a > 0.05:
		_cross.draw_circle(c, 3.2, Color(1, 0.12, 0.1, a))
		_cross.draw_arc(c, 5.0, 0, TAU, 24, Color(1, 0.2, 0.15, 0.35 * a), 1.0)

func _draw_touch(t: Control) -> void:
	_layout()
	var font := ThemeDB.fallback_font
	var labels := {"fire": "FUEGO", "aim": "MIRA", "reload": "R", "crouch": "AGACH.", "run": "CORRER"}
	for n in _btns:
		var r: Rect2 = _btns[n]
		var on: bool = _held.values().has(n) or (n == "aim" and player.aiming) or (n == "crouch" and player.crouching) or (n == "run" and player.running)
		t.draw_circle(r.get_center(), r.size.x * 0.5, Color(1, 1, 1, 0.28 if on else 0.12))
		t.draw_arc(r.get_center(), r.size.x * 0.5, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
		var fs := 18
		var w := font.get_string_size(labels[n], HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		t.draw_string(font, r.get_center() + Vector2(-w * 0.5, 6), labels[n], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))
	if _stick_id >= 0:
		t.draw_circle(_stick_c, STICK_R, Color(1, 1, 1, 0.1))
		t.draw_circle(_stick_c + _stick_v * STICK_R, 34, Color(1, 1, 1, 0.3))
