class_name Hud
extends CanvasLayer
## The screen of the game (hud.js): health, rounds, the crosshair, hit markers, where the damage
## comes from, banners, the radar, and the controls: touch, keyboard and mouse, and gamepad.
## Everything is laid out in the web version's units and scaled to the screen.

const INK := Color("efe9df")
const DIM := Color(0.937, 0.914, 0.875, 0.62)
const AMBER := Color("f0a43a")
const GREEN := Color("9bd16b")
const RED := Color("e0503a")
const BTN := { # size, corner, offset from it, its name, square. In two arcs about the thumb on FIRE
	"fire": [86, "br", Vector2(20, 38), "Disparar"], "aim": [62, "br", Vector2(124, 28), "Apuntar"],
	"run": [52, "br", Vector2(122, 98), "Correr"], "reload": [52, "br", Vector2(82, 144), "Recargar"],
	"swap": [50, "br", Vector2(20, 148), "Otra arma"],
	"crouch": [50, "br", Vector2(194, 22), "Agacharse"], "frag": [50, "br", Vector2(192, 82), "Granada"],
	"smoke": [46, "br", Vector2(170, 146), "Humo"], "sight": [42, "br", Vector2(124, 192), "Cambiar mira"],
	"carry": [42, "br", Vector2(66, 208), "Posición del arma"], "beam": [42, "br", Vector2(20, 204), "Láser o linterna"],
	"use": [58, "br", Vector2(238, 138), "Puerta"],
	"pause": [38, "tr", Vector2(0, 0), "Pausa", true], "view": [38, "tr", Vector2(0, 46), "Cámara", true],
	"hit": [48, "br", Vector2(248, 72), "Golpe o cuchillo"], "jump": [52, "br", Vector2(250, 10), "Saltar o trepar"],
	"plate": [46, "br", Vector2(302, 60), "Poner placa"],
	"lean_l": [44, "bl", Vector2(6, 214), "Asomarse a la izquierda"], "lean_r": [44, "bl", Vector2(58, 214), "Asomarse a la derecha"]}
const STICK := 54.0
const LAYOUT := "user://botones2.json"

static var F: Font # Inter
static var FB: Font # Inter, bold
static var FT: Font # Archivo, heavy

var game: Game
var player: Player
var mobile := false
var touch := false
var menu: Menu
var post: ShaderMaterial
# what the hands ask of the gun
var aim := false
var firing := false
var _plate_flash := 0.0
var pulls := 0
var U := 1.0 # pixels a unit
var _dpi := 160 # (checks: --dpi=)
var _feel := 1.0 # a unit of the thumb's (a hundred and sixtieth of an inch), in these
var W := Vector2(1280, 720) # the screen, in units
var _pad := Vector4(14, 10, 14, 12) # left, top, right, bottom

var _root: Control
# (one over another, each drawn again only when what it shows is another thing: the words were shaped and the
# buttons rounded anew at every frame)
var _still_c: Page # health, plates, rounds, the wave
var _draw_c: Control # the crosshair, and what comes and goes
var _btn_c: Page # the buttons
var _over_c: Control # the thumb's stick, the buttons' editor
var _fps_c: Control # the frames a second
var _still_was := []
var _draw_was := []
var _btn_was := []
var _over_was := []
var _laid := [] # what all of it is laid out by
var _radar: ColorRect
var _radar_c: Control # who is about: drawn as the ground lies, some times a second, and turned and moved with it
var _radar_n: Control # where the north is
var _radar_me: Control
var _marks := PackedFloat32Array() # of each: where it is from him, in metres; what it is; how strong
var _marks_from := Vector2.ZERO # where he was then
var _marks_at := -1.0
var _radar_was := Vector4.INF
var _radar_m: ShaderMaterial
var _plan: Texture2D = null
var _aim_amt := 0.0
var _gap := 8.0
var _dot := false
var hot := false # a soldier is under the crosshair
var _hot := 0.0
var _mark_t := 0.0
var _mark_len := 0.22
var _mark := [false, false, false]
var _tag := ""
var _tag_head := false
var _tag_t := 0.0
var _streak := 0
var _kill_at := -9.0
var _t := 0.0
var _arcs := [] # [from, t, k, pulse]
var _vig := 0.0
var _sup := 0.0
var _hurt_was := -1.0 # (what the picture has been told of them)
var _sup_was := -1.0
var _toast := ""
var _toast_t := 0.0
var _banner := ["", ""]
var _banner_t := 0.0
var _use := ""
var _gun := {}
var _other := {}
var _fps := 0.0
var _fps_n := 0
var _fps_t := 0.0
var _flash_hud := 0.0
var _timed := false
var _cpu := 0.0
var _gpu := 0.0
var _pulse := 0.0
# touch
var _move := {} # { id, o, p }
var _look := {} # { id, p, t }
var _fire := {} # { id, p0, p, t, look }
var _lean := 0
var layout := {}
var editing := false
var _sel := ""
var _drag := {}

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS # (the buttons are moved with the game stopped)
	process_priority = 120 # (once everything else of this frame is settled)
	F = _font("inter", 550)
	FB = _font("inter", 700)
	FT = _font("archivo", 800)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dpi="):
			_dpi = int(a)
	touch = mobile # (a PC's touch screen: once it is touched)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_radar = ColorRect.new()
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_m = ShaderMaterial.new()
	_radar_m.shader = preload("res://shaders/radar.gdshader")
	_radar.material = _radar_m
	_root.add_child(_radar)
	_radar_c = _sheet(_draw_radar, _radar)
	_radar_me = _sheet(_draw_me, _radar)
	_radar_n = _sheet(_draw_north, _radar)
	_still_c = _page(_draw_still)
	_draw_c = _sheet(func() -> void: _draw_state(_draw_c, W * 0.5))
	_btn_c = _page(_draw_buttons)
	_over_c = _sheet(func() -> void: _draw_over(_over_c))
	_fps_c = _sheet(func() -> void: text(_fps_c, FB, _speed, Vector2(_pad.x, W.y - _pad.w), 11, GREEN))
	var d: Variant = Settings.read_json(LAYOUT)
	if d is Dictionary:
		layout = d
	menu = Menu.new()
	menu.hud = self
	add_child(menu)

func _sheet(what: Callable, on: Control = _root) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(what)
	on.add_child(c)
	return c

func _page(what: Callable) -> Page:
	var p := Page.new(what)
	_root.add_child(p)
	return p

## A sheet that is drawn once into a picture of its own and shown from there, dot for dot, till it says another thing:
## its hundred and fifty small drawings went to the card one by one at every frame.
class Page extends TextureRect:
	var _in := SubViewport.new()
	var _on := Control.new()

	func _init(what: Callable) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_in.transparent_bg = true
		_in.disable_3d = true
		_in.gui_disable_input = true
		_in.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_on.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_on.draw.connect(what.bind(_on))
		_in.add_child(_on)
		add_child(_in)
		texture = _in.get_texture()
		var m := CanvasItemMaterial.new() # (what is laid over nothing comes out already weighed by how much of it there is)
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		material = m

	func fit(px: Vector2i, u: float) -> void:
		if _in.size != px:
			_in.size = px
		size = Vector2(px)
		scale = Vector2.ONE / u
		_on.scale = Vector2.ONE * u

	func again() -> void:
		_on.queue_redraw()
		_in.render_target_update_mode = SubViewport.UPDATE_ONCE

static func _font(name: String, wght: int) -> Font:
	var v := FontVariation.new()
	var axis := "wdth" if name == "archivo" else "wght"
	var base: Font = load("res://fonts/%s-latin-%s-normal.woff2" % [name, axis])
	v.base_font = base
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	v.fallbacks = [load("res://fonts/%s-latin-ext-%s-normal.woff2" % [name, axis])]
	return v

func boot(g: Game) -> void:
	game = g
	if g.site:
		_radar_m.set_shader_parameter("range", 20.0)
		return
	# the yard's walls, a pixel a cell
	var n := g.grid_size()
	var img := Image.create(n.x, n.y, true, Image.FORMAT_RGBA8)
	for j in n.y:
		for i in n.x:
			if g.blocked(i, j):
				var edge := not (g.blocked(i - 1, j) and g.blocked(i + 1, j) and g.blocked(i, j - 1) and g.blocked(i, j + 1))
				img.set_pixel(i, j, Color8(196, 204, 196, 235) if edge else Color8(120, 128, 124, 150))
			else:
				img.set_pixel(i, j, Color8(150, 158, 152, 0))
	img.generate_mipmaps()
	_radar_m.set_shader_parameter("walls", ImageTexture.create_from_image(img))
	_radar_m.set_shader_parameter("area", Vector4(Game.X0, Game.Z0, n.x * Game.CELL, n.y * Game.CELL))

func playing() -> bool:
	return not menu.open and not editing

# ------------------------------------------------------------------- what the game tells
func aim_off() -> void:
	aim = false

func toast(text: String, seconds := 1.6) -> void:
	_toast = text
	_toast_t = seconds

func banner(text: String, sub := "", seconds := 2.6) -> void:
	_banner = [text, sub]
	_banner_t = seconds

func suppress(a: float) -> void:
	_sup = minf(1.0, _sup + a)

func set_weapon(d: Dictionary, other: Dictionary) -> void:
	_gun = d
	_other = other

func set_use(label: String) -> void:
	_use = label

func frame(aim_amt: float, gap: float, dot: bool) -> void:
	_aim_amt = aim_amt
	_gap = gap
	_dot = dot

func hit_marker(kill: bool, head: bool, armour := false) -> void:
	if _mark_t > 0.0 and _mark[0] and not kill and _mark_t > 0.3:
		return # (a kill's marker is not wiped by the next pellet)
	_mark = [kill, head, armour]
	_mark_len = 0.5 if kill else (0.3 if head else 0.22)
	_mark_t = _mark_len
	if kill:
		_streak = _streak + 1 if _t - _kill_at < 4.0 else 1
		_kill_at = _t
		_tag = "TIRO A LA CABEZA" if head else "BAJA"
		_tag_head = head
		_tag_t = 1.3

func damage(from: Vector3, amount: float) -> void:
	_vig = minf(1.0, _vig + amount / 30.0)
	for a in _arcs:
		if a[0].distance_to(from) < 3.0:
			a[0] = from
			a[1] = 2.2
			a[2] = minf(1.0, a[2] * 0.5 + amount / 14.0)
			a[3] = 1.0
			return
	_arcs.append([from, 2.2, minf(1.0, amount / 14.0), 1.0])

## The same, stopped by a plate: he knows where it came from, and does not bleed.
func armour(from: Vector3, amount: float) -> void:
	_vig = minf(1.0, _vig + amount / 160.0)
	_arcs.append([from, 1.4, minf(1.0, amount / 22.0), 1.0, true])
	_plate_flash = 1.0

func show_death(rec: Dictionary, shots: int) -> void:
	menu.death(rec, shots)

func hide_death() -> void:
	_vig = 0.0
	_arcs.clear()
	menu.hide_all()

# ------------------------------------------------------------------- the frame
func _process(dt: float) -> void:
	if game == null:
		return
	if get_tree().paused:
		dt = 0.0
	var vp := get_viewport().get_visible_rect().size
	if touch:
		var dpi := _glass(vp) if OS.has_feature("mobile") else _dpi
		# (a phone in the hand: things no larger than a thumb needs, and the yard behind them)
		var thumb := clampf(dpi / 160.0, vp.y / 480.0, vp.y / 370.0)
		U = thumb * 0.7
		_feel = U / thumb
	else:
		U = maxf(1.0, vp.y / 900.0)
		_feel = 1.0
	var laid := [vp, U, _safe, _full]
	if laid != _laid:
		_laid = laid
		W = vp / U
		_root.scale = Vector2(U, U)
		_root.size = W
		_draw_c.size = W
		_pad = Vector4(14, 10, 14, 12)
		if OS.has_feature("mobile"):
			_pad.x = maxf(_pad.x, _safe.position.x / U)
			_pad.y = maxf(_pad.y, _safe.position.y / U)
			_pad.z = maxf(_pad.z, (_full.x - _safe.end.x) / U)
			_pad.w = maxf(_pad.w, (_full.y - _safe.end.y) / U)
		for p: Page in [_still_c, _btn_c]:
			p.fit(Vector2i(vp), U)
		for c: Control in [_radar_me, _radar_n, _radar_c, _over_c, _fps_c]:
			c.queue_redraw()
	_t += dt
	_pulse += dt
	_mark_t = maxf(0.0, _mark_t - dt)
	_tag_t = maxf(0.0, _tag_t - dt)
	_banner_t = maxf(-0.3, _banner_t - dt)
	_toast_t = maxf(-0.3, _toast_t - dt)
	_vig = maxf(0.0, _vig - dt * 0.7)
	_plate_flash = maxf(0.0, _plate_flash - dt * 4.0)
	_sup = maxf(0.0, _sup - dt * 1.4)
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i][1] -= dt
		_arcs[i][3] = maxf(0.0, _arcs[i][3] - dt * 4.0)
		if _arcs[i][1] <= 0.0:
			_arcs.remove_at(i)
	_fps_n += 1
	var tick := Time.get_ticks_usec() # (by the clock itself: the engine's own step is held where the pictures come late)
	if tick - _fps_t >= 500000:
		_fps = _fps_n * 1e6 / (tick - _fps_t)
		_fps_n = 0
		_fps_t = tick
		_say_speed()
	var hp := game.hp / game.full_hp
	var hurt := minf(1.0, _vig * 0.9 + ((0.3 - hp) * 1.8 if hp < 0.3 else 0.0))
	if hurt != _hurt_was:
		_hurt_was = hurt
		post.set_shader_parameter("hurt", hurt)
	if _sup != _sup_was:
		_sup_was = _sup
		post.set_shader_parameter("suppress", _sup)
	_hot = move_toward(_hot, float(hot), 0.15)
	_place_radar()
	_time()
	_lay()

## What the telephone says of its screen: asked four times a second and when the picture's size is another (each of
## these goes out of the game to ask, and they change only when he turns the phone over).
var _safe := Rect2i()
var _full := Vector2.ZERO
var _glass_at := -1000
var _glass_vp := Vector2.ZERO
func _glass(vp: Vector2) -> int:
	var now := Time.get_ticks_msec()
	if vp != _glass_vp or now - _glass_at > 250:
		_glass_vp = vp
		_glass_at = now
		_dpi = DisplayServer.screen_get_dpi()
		_safe = DisplayServer.get_display_safe_area()
		_full = Vector2(DisplayServer.screen_get_size())
	return _dpi

func _hud_k() -> float:
	return Settings.v["hudScale"]

func rect(name: String) -> Rect2:
	var b: Array = BTN[name]
	var k := _hud_k()
	var L: Dictionary = layout.get(name, {})
	var s: float = b[0] * k * float(L.get("s", 1.0))
	var o: Vector2 = b[2] * k
	var p: Vector2
	match b[1]:
		"br":
			p = Vector2(W.x - _pad.z - o.x - b[0] * k, W.y - _pad.w - o.y - b[0] * k)
		"tr":
			# (beside the radar)
			p = Vector2(W.x - _pad.z - o.x - b[0] * k - ((_radar_size() + 8.0) if touch and Settings.v["minimap"] else 0.0), _pad.y + o.y)
		"bl":
			p = Vector2(_pad.x + o.x, W.y - _pad.w - o.y - b[0] * k)
		_:
			p = Vector2(_pad.x + o.x, _pad.y + o.y)
	p += Vector2.ONE * (b[0] * k - s) * 0.5 + Vector2(float(L.get("dx", 0.0)), float(L.get("dy", 0.0)))
	return Rect2(p, Vector2(s, s))

func _shown(name: String) -> bool:
	if editing:
		return true
	if not touch:
		return name == "pause"
	if name == "beam":
		return game != null and game.beam.kind() != ""
	return _use != "" if name == "use" else true

# ------------------------------------------------------------------- drawing
func text(c: Control, f: Font, s: String, p: Vector2, size: float, col: Color, al := 0, shadow := true) -> float: # al: 0 left, 1 centre, 2 right
	var n := maxi(1, roundi(size * U)) # drawn at the screen's own resolution
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x / U
	var q := p - Vector2(w * 0.5 * al, 0)
	c.draw_set_transform(q, 0.0, Vector2.ONE / U)
	if shadow:
		c.draw_string(f, Vector2(0, 1.2 * U), s, HORIZONTAL_ALIGNMENT_LEFT, -1, n, Color(0, 0, 0, 0.75 * col.a))
	c.draw_string(f, Vector2.ZERO, s, HORIZONTAL_ALIGNMENT_LEFT, -1, n, col)
	c.draw_set_transform(Vector2.ZERO)
	return w

## Which sheets are to be drawn again.
func _lay() -> void:
	var on := not menu.open or editing
	_still_c.visible = on and not editing
	_draw_c.visible = on and not editing
	_btn_c.visible = on
	_over_c.visible = on
	_fps_c.visible = on and _timed
	if not on:
		return
	if not editing:
		var now := _state_now()
		if now.is_empty() or now != _draw_was:
			_draw_was = now
			_draw_c.queue_redraw()
		var still := _still_now()
		if still != _still_was:
			_still_was = still
			_still_c.again()
	var btn := _buttons_now()
	if editing or btn != _btn_was:
		_btn_was = btn
		_btn_c.again()
	var over := [editing, touch, _move.get("o"), _move.get("p")]
	if editing or over != _over_was:
		_over_was = over
		_over_c.queue_redraw()

## All that the crosshair and what comes and goes are drawn by; nothing, while something of it is moving.
func _state_now() -> Array:
	if _mark_t > 0.0 or _tag_t > 0.0 or not _arcs.is_empty() or _hot > 0.0 and _hot < 1.0:
		return []
	return [W, touch, game.dead, Settings.v["crosshair"], Settings.v["reticle"], snappedf(_aim_amt, 0.01) if _aim_amt < 0.65 else 1.0, snappedf(_gap, 0.1), _dot, _hot, _use,
		_banner[0] if _banner_t > -0.3 else "", _banner[1], minf(_banner_t, 0.0), _toast if _toast_t > -0.3 else "", minf(_toast_t, 0.0),
		touch or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not Input.get_connected_joypads().is_empty()]

func _draw_buttons(c: Control) -> void:
	if game == null:
		return
	if touch or editing:
		for n in BTN:
			if _shown(n):
				_button(c, n)
	elif _shown("pause"):
		_button(c, "pause")

## All that the buttons are drawn by.
func _buttons_now() -> Array:
	var S := Settings.v
	var o := [touch, editing, _sel, W, U, _pad, S["hudOpacity"], S["hudScale"]]
	if touch or editing:
		o.append_array([S["minimap"], S["minimapSize"], S["view"], firing, aim, player.run_latched, player.crouching(), Mounts.build(player.vm.weapon())["sight"],
			game.beam.on, game.beam.kind(), _lean, game.frag, game.smoke, game.spare, _use])
	return o

func _draw_over(c: Control) -> void:
	if game == null:
		return
	if touch or editing:
		_draw_stick(c)
	if editing:
		_draw_editor(c)

## Which of the two holds the other back: weighed at every frame, and said twice a second.
var _speed := ""
func _time() -> void:
	var on: bool = Settings.v["fps"]
	if not on and not _timed:
		return
	var vr: Array[RID] = Eye.I.all() if Eye.I else [get_viewport().get_viewport_rid()]
	if on != _timed:
		_timed = on
		for v in vr:
			RenderingServer.viewport_set_measure_render_time(v, on)
		_say_speed()
		return
	var mine := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var g := 0.0
	for v in vr:
		mine += RenderingServer.viewport_get_measured_render_time_cpu(v)
		g += RenderingServer.viewport_get_measured_render_time_gpu(v)
	_cpu = lerpf(_cpu, mine, 0.05)
	_gpu = lerpf(_gpu, g, 0.05)

func _say_speed() -> void:
	if _timed:
		var b := Between.I
		var of := " (%d dibujados + %d creados)" % [roundi(_fps / b.ways), roundi(_fps - _fps / b.ways)] if b and b.on else ""
		_speed = "%d FPS%s  ·  procesador %.1f ms  ·  gráficos %.1f ms" % [roundi(_fps), of, _cpu, _gpu]
		_fps_c.queue_redraw()

## All that the still part of it is drawn by.
func _still_now() -> Array:
	var u := game.undead
	var o := [touch, W, U, _pad, Settings.v["hudScale"], game.hp, game.full_hp, game.plate, _plate_flash, game.wave, game.alive() + game.queue,
		_gun.get("mag"), _gun.get("name"), game.reload_t >= 0.0, game.mag, game.reserve]
	if not touch:
		o.append_array([game.spare, game.smoke, game.frag, player.run_latched or (player.speed > 3.4 and not player.aiming), player.crouching(), player.vm.weapon(),
			Mounts.sight_name(player.vm.weapon()), player.vm.carry])
	if u:
		o.append_array([u.left, u.boss_due, u.free, u.money, _t if u.pops.size() > 0 else -1.0])
		if u.boss and is_instance_valid(u.boss) and u.boss.alive:
			o.append_array([u.boss.hp, u.boss.full, u.boss.kind.body.title])
	return o

func _draw_still(c: Control) -> void:
	if game == null:
		return
	var mid := W * 0.5
	var k := _hud_k()
	# ---- health and the wave
	var o := Vector2(_pad.x, _pad.y + 6 * k)
	var f := clampf(game.hp / game.full_hp, 0.0, 1.0)
	if touch:
		k *= 0.86
	var bw := minf(W.x * 0.34, 220.0) * k
	var col := GREEN if f > 0.5 else (Color("e0b24a") if f > 0.25 else RED)
	_pill(c, Rect2(o + Vector2(0, 5) * k, Vector2(bw, 9 * k)), Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.16))
	if f > 0.0:
		_pill(c, Rect2(o + Vector2(0, 5) * k, Vector2(maxf(bw * f, 9 * k), 9 * k)), col)
	text(c, FT, str(ceili(maxf(0.0, game.hp))), o + Vector2(bw + 10 * k, 17 * k), 20 * k, INK)
	# (over it his plates, one by one, and those he carries)
	var pw := (bw - 2 * 4 * k) / Game.WORN
	var steel := Color("9cc4e8").lerp(Color.WHITE, _plate_flash)
	for i in Game.WORN:
		var r := Rect2(o + Vector2(i * (pw + 4 * k), -5 * k), Vector2(pw, 6 * k))
		c.draw_rect(r, Color(0, 0, 0, 0.5))
		var g := clampf(game.plate / Game.PLATE - i, 0.0, 1.0)
		if g > 0.0:
			c.draw_rect(Rect2(r.position, Vector2(r.size.x * g, r.size.y)), steel)
		c.draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)
	if not touch:
		text(c, FB, "+%d" % game.spare + ("  [4]" if game.plate < Game.WORN * Game.PLATE - 1.0 and game.spare > 0 else ""), o + Vector2(bw + 10 * k, 1 * k), 10 * k, steel if game.spare > 0 else DIM)
	var w := text(c, FB, ("RONDA %d" if game.undead else "OLEADA %d") % maxi(game.wave, 1), o + Vector2(0, 38 * k), 12 * k, INK)
	if game.undead:
		_draw_undead(c, mid, o, k, w)
	text(c, FB, "Hostiles: %d" % (game.alive() + game.queue + (game.undead.left + game.undead.boss_due if game.undead else 0)), o + Vector2(w + 12 * k, 38 * k), 12 * k, DIM)
	# ---- the rounds
	var low := maxi(1, roundi(float(_gun.get("mag", 30)) * 0.27))
	var state := "RECARGANDO" if game.reload_t >= 0.0 else ("SIN BALAS · RECARGA" if game.mag == 0 else "")
	var name: String = String(_gun.get("name", "")).to_upper()
	var magc := AMBER if game.mag <= low else INK
	var ms := str(game.mag)
	var rs := "/ %d" % game.reserve
	var mw := FT.get_string_size(ms, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x * k
	var rw := FT.get_string_size(rs, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x * k
	var tw := mw + 5 * k + rw
	var x := mid.x - tw * 0.5 if touch else W.x - _pad.z - tw
	var y := W.y - _pad.w - 15 * k
	text(c, FT, ms, Vector2(x, y), 34 * k, magc)
	text(c, FT, rs, Vector2(x + mw + 5 * k, y), 16 * k, Color(INK, 0.7))
	var al := 1 if touch else 2
	var ax := mid.x if touch else W.x - _pad.z
	text(c, FB, state, Vector2(ax, y + 14 * k), 11 * k, AMBER, al)
	text(c, FB, name, Vector2(ax, y - 33 * k), (11.5 if touch else 10.0) * k, Color(INK, 0.75), al)
	# ---- the stance and the sight
	var run := player.run_latched or (player.speed > 3.4 and not player.aiming)
	var st := "AGACHADO" if player.crouching() else ("CORRIENDO" if run else "DE PIE")
	var si := Mounts.sight_name(player.vm.weapon()).to_upper()
	si += " · " + ["ALTA", "ESTÁNDAR", "COMPACTA", "BAJA"][player.vm.carry]
	if not touch:
		text(c, FB, si, Vector2(ax, y - 48 * k), 10 * k, DIM, al)
		text(c, FB, st, Vector2(ax, y - 62 * k), 10 * k, INK, al)
		_grenades(c, Vector2(ax, y - 80 * k), k)
	# (with a thumb, the buttons say the rest)

func _draw_state(c: Control, mid: Vector2) -> void:
	# ---- the crosshair
	if Settings.v["crosshair"] and not game.dead:
		_reticle(c, mid)
	# ---- what the round did
	if _mark_t > 0.0:
		var u := _mark_t / _mark_len
		var s := 1.0 + 0.55 * u * u
		var mc := Color.WHITE
		if _mark[0]:
			mc = Color("ffb02e") if _mark[1] else Color("ff5a3c")
		elif _mark[1]:
			mc = Color("ffd34a")
		elif _mark[2]:
			mc = Color("8fc3ff")
		mc.a = minf(1.0, u * 3.0)
		var len := 13.0 if _mark[0] else (12.0 if _mark[1] else (7.0 if _mark[2] else 10.0))
		for a in 4:
			var d := Vector2.from_angle(PI / 4 + a * PI / 2)
			c.draw_line(mid + d * 9.0 * s, mid + d * (9.0 + len) * s, Color(0, 0, 0, mc.a * 0.6), 4.0, true)
			c.draw_line(mid + d * 9.0 * s, mid + d * (9.0 + len) * s, mc, 3.0 if _mark[0] or _mark[1] else 2.0, true)
	if _tag_t > 0.0:
		var a := minf(1.0, _tag_t * 4.0)
		var ty := mid.y + 46.0 + (1.0 - minf(1.0, (1.3 - _tag_t) * 5.0)) * 6.0
		var s := _tag + (" ×%d" % _streak if _streak > 1 else "")
		text(c, FB, s, Vector2(mid.x, ty), 12, Color(Color("ffc23a") if _tag_head else Color("ff7a5c"), a), 1)
	# ---- where the damage comes from
	var y0 := player.yaw
	for a in _arcs:
		var d: Vector3 = a[0] - player.global_position
		var ang := atan2(d.x * cos(y0) - d.z * sin(y0), -d.x * sin(y0) - d.z * cos(y0))
		var r: float = W.y * 0.34 * (0.85 + 0.3 * a[2] + 0.18 * a[3])
		var al2: float = clampf(a[1], 0.0, 1.0) * (0.55 + 0.45 * a[2])
		for i in 6:
			var half := 0.20 * (1.0 - i * 0.1)
			c.draw_arc(mid, r - i * 3.2, ang - PI / 2 - half, ang - PI / 2 + half, 24, Color(Color(0.6, 0.78, 0.95) if a.size() > 4 else Color(1.0, 0.16, 0.08), al2 * (1.0 - i / 6.0) * 0.75), 3.4, true)
	# ---- the messages
	if _banner_t > -0.3:
		var a := clampf((_banner_t + 0.3) / 0.3, 0.0, 1.0)
		var bs := clampf(W.x * 0.05, 24.0, 44.0)
		text(c, FT, _banner[0], Vector2(mid.x, W.y * 0.22 + bs), bs, Color(INK, a), 1)
		text(c, F, _banner[1], Vector2(mid.x, W.y * 0.22 + bs + 22), 14, Color(DIM, DIM.a * a), 1)
	if _toast_t > -0.3:
		text(c, FB, _toast, Vector2(mid.x, W.y * 0.67), 14, Color(INK, clampf((_toast_t + 0.3) / 0.3, 0.0, 1.0)), 1)
	if _use != "" and not touch:
		var tx := text(c, FB, _use, Vector2(mid.x + 14, W.y * 0.63), 13, Color("f2efe6"), 1)
		var kr := Rect2(mid.x + 14 - tx * 0.5 - 28, W.y * 0.63 - 14, 20, 19)
		c.draw_rect(kr, Color(1, 1, 1, 0.7), false, 1.0)
		text(c, FB, "F", Vector2(kr.get_center().x, W.y * 0.63), 13, INK, 1)
	if not touch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and Input.get_connected_joypads().is_empty():
		text(c, F, "WASD mover · Mayús correr · Espacio saltar o trepar · C agacharse · Q/E asomarse · botón derecho apuntar · 1/2 arma · F puerta", Vector2(mid.x, W.y - 30), 12, DIM, 1)
		text(c, F, "Clic para capturar el ratón · 3 o rueda golpe · 4 placa · G granada · H humo · T cámara", Vector2(mid.x, W.y - 14), 12, DIM, 1)

## The rounds of the dead: the money, what came in and went out of it just now, and the big one's life.
func _draw_undead(c: Control, mid: Vector2, o: Vector2, k: float, _w: float) -> void:
	var u := game.undead
	var gold := Color("f0c35a")
	var mw := 0.0 if u.free else text(c, FT, str(u.money), o + Vector2(0, 68 * k), 25 * k, gold)
	for e: Array in u.pops if not u.free else []:
		var a := clampf(1.1 - float(e[1]), 0.0, 1.0)
		var t := 1.0 - a * a
		var q := o + Vector2(mw + (14.0 + 34.0 * t) * k, (66.0 + float(e[2]) * 13.0 * t) * k)
		text(c, FT, "%+d" % int(e[0]), q, 15 * k, Color(gold if e[0] > 0 else Color("ff6b52"), minf(1.0, a * 2.0)))
	if u.boss and is_instance_valid(u.boss) and u.boss.alive:
		var bw := minf(W.x * 0.42, 420.0)
		var r := Rect2(mid.x - bw * 0.5, _pad.y + 24 * k, bw, 7 * k)
		text(c, FB, "EL ESTIBADOR" if u.boss.kind.body.title != "fat" else "EL CARNICERO", Vector2(mid.x, _pad.y + 18 * k), 12 * k, INK, 1)
		_pill(c, r, Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.16))
		var f := clampf(u.boss.hp / u.boss.full, 0.0, 1.0)
		if f > 0.0:
			_pill(c, Rect2(r.position, Vector2(maxf(bw * f, r.size.y), r.size.y)), RED)

func _grenades(c: Control, p: Vector2, k: float) -> void:
	# two small drawings: a round frag and a smoke can, each with its count
	var x := p.x
	for e in [[game.smoke, false], [game.frag, true]]:
		x -= text(c, FB, str(e[0]), Vector2(x, p.y), 12 * k, DIM if e[0] > 0 else Color(DIM, 0.25), 2) + 4 * k
		var q := Vector2(x - 5 * k, p.y - 4.5 * k)
		var col := Color(DIM, DIM.a if e[0] > 0 else 0.25)
		if e[1]:
			c.draw_circle(q, 4.4 * k, col, true, -1, true)
			c.draw_line(q + Vector2(0, -4) * k, q + Vector2(3, -7) * k, col, 1.8 * k, true)
		else:
			c.draw_rect(Rect2(q - Vector2(3, 4.5) * k, Vector2(6, 9.5) * k), col)
			c.draw_line(q + Vector2(0, -4) * k, q + Vector2(3, -7) * k, col, 1.8 * k, true)
		x -= 24 * k

func _pill(c: Control, r: Rect2, fill: Color, edge := Color.TRANSPARENT) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(int(minf(r.size.y, r.size.x) * 0.5))
	s.anti_aliasing_size = 1.0 / U
	s.corner_detail = 10
	if edge.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = edge
	c.draw_style_box(s, r)

func _tick(c: Control, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	c.draw_line(a, b, Color(0, 0, 0, col.a * 0.8), w + 2.0, true)
	c.draw_line(a, b, col, w, true)

func _reticle(c: Control, m: Vector2) -> void:
	var a := clampf(1.0 - _aim_amt * 1.6, 0.0, 1.0) * 0.9
	if a <= 0.01:
		return
	var col := Color(0.96, 0.95, 0.92, 0.95 * a).lerp(Color(1.0, 0.29, 0.2, a), _hot)
	var z := 1.3 if touch else 1.0 # (a phone's units are smaller)
	var g := _gap
	var style: String = Settings.v["reticle"]
	if not Progress.unlocked("reticle", style):
		style = "cross"
	match style:
		"dot":
			c.draw_circle(m, 3.3, Color(0, 0, 0, 0.5 * a), true, -1, true)
			c.draw_circle(m, 2.5, Color("ff4b33", a), true, -1, true)
			return
		"ring":
			c.draw_arc(m, g + 4.0, 0, TAU, 48, Color(0, 0, 0, 0.45 * a), 2.8, true)
			c.draw_arc(m, g + 4.0, 0, TAU, 48, col, 1.5, true)
			c.draw_circle(m, 1.5, col, true, -1, true)
		"chevron":
			for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var q: Vector2 = m + s * (g + 9.0)
				_tick(c, q, q - Vector2(s.x * 9.0, 0), 2.0, col)
				_tick(c, q, q - Vector2(0, s.y * 9.0), 2.0, col)
		_:
			var l := (14.0 if style == "fine" else 9.0) * z
			var w := (1.0 if style == "fine" else 2.0) * z
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_tick(c, m + d * g, m + d * (g + l), w, col)
	if _dot:
		c.draw_circle(m, 2.0, Color("ff4b33", a), true, -1, true)

# ------------------------------------------------------------------- the radar
func _radar_size() -> float:
	return 150.0 * float(Settings.v["minimapSize"]) * _hud_k() * (0.78 if touch else 1.0)

func _place_radar() -> void:
	var on: bool = Settings.v["minimap"] and not game.dead and not menu.open and not editing
	_radar.visible = on
	if not on:
		return
	var s := _radar_size()
	if _radar.size.x != s:
		_radar.size = Vector2(s, s)
		_radar_m.set_shader_parameter("px", s * U)
		for c: Control in [_radar_me, _radar_n, _radar_c]:
			c.queue_redraw()
	_radar.position = Vector2(W.x - _pad.z - s, _pad.y if touch else _pad.y + 48)
	if _t - _marks_at > 1.0 / 15.0 or _t < _marks_at:
		_marks_at = _t
		_look_about()
	if game.site and Engine.get_process_frames() % 8 == 0: # (the floor he is on)
		var plan: Array = game.site.plan(player.global_position.y)
		if plan.size() > 0 and _plan != plan[0]:
			_plan = plan[0]
			_radar_m.set_shader_parameter("walls", plan[0])
			_radar_m.set_shader_parameter("area", plan[1])
	var turn: float = player.yaw if Settings.v["minimapRotate"] else 0.0
	var at := Vector2(player.global_position.x, player.global_position.z)
	var now := Vector4(at.x, at.y, turn, player.yaw)
	if now == _radar_was:
		return
	_radar_was = now
	_radar_m.set_shader_parameter("at", at)
	_radar_m.set_shader_parameter("turn", turn)
	_radar_m.set_shader_parameter("look", turn - player.yaw)
	var o := Vector2(s, s) * 0.5
	_radar_c.position = o + ((_marks_from - at) * _ppm()).rotated(turn)
	_radar_c.rotation = turn
	_radar_me.position = o
	_radar_me.rotation = turn - player.yaw
	_radar_n.position = o + Vector2.from_angle(-PI / 2 + turn) * (o.x - 9.0) + Vector2(0, 3.5)

func _ppm() -> float:
	return _radar.size.x * 0.5 / (20.0 if game.site else 42.0)

## Who is about, as it is drawn: where from him, and 0 fallen, 1 there, 2 there and sees him; what is left of it, or
## of the flash of his shot.
func _look_about() -> void:
	var now := PackedFloat32Array()
	var me := player.global_position
	var floors := game.site != null
	for e in game.enemies:
		if not e.alive and not e.dying:
			continue
		var w: Vector3 = e.global_position if e.alive else e.body.body_pos()
		if floors and absf(w.y - me.y) > 2.2: # (on another floor)
			continue
		if e.alive:
			now.append_array([w.x - me.x, w.z - me.z, 2.0 if e.sees else 1.0, maxf(e.flash_t, 0.0)])
		elif e.dead_t < 3.0:
			now.append_array([w.x - me.x, w.z - me.z, 0.0, 1.0 - e.dead_t / 3.0])
	var pulses := false
	for i in range(2, now.size(), 4):
		pulses = pulses or now[i] == 2.0
	if now != _marks or pulses:
		_marks = now
		_marks_from = Vector2(me.x, me.z)
		_radar_was = Vector4.INF
		_radar_c.queue_redraw()

## A full round, from one picture of it: worked out side by side at each drawing, a dozen of them took a millisecond.
static var _round: ImageTexture
static func _disc(c: Control, p: Vector2, r: float, col: Color) -> void:
	if _round == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				im.set_pixel(x, y, Color(1, 1, 1, clampf((28.0 - Vector2(x - 31.5, y - 31.5).length()) / 2.6 + 0.5, 0.0, 1.0)))
		_round = ImageTexture.create_from_image(im)
	var s := r * 32.0 / 28.0
	c.draw_texture_rect(_round, Rect2(p.x - s, p.y - s, s * 2.0, s * 2.0), false, col)

func _draw_radar() -> void:
	var c := _radar_c
	var r := _radar.size.x * 0.5
	var ppm := _ppm()
	var up := -c.rotation # (a cross stands straight, however the ground is turned)
	for i in range(0, _marks.size(), 4):
		var p := Vector2(_marks[i], _marks[i + 1]) * ppm
		var kind := _marks[i + 2]
		var k := _marks[i + 3]
		var out := p.length() > r - 7.0
		if out:
			p = p.normalized() * (r - 7.0)
		if kind == 0.0:
			var x := Vector2(3.2, 3.2).rotated(up)
			c.draw_line(p - x, p + x, Color("9a9a92", k * 0.7), 1.6, true)
			x = Vector2(-x.y, x.x)
			c.draw_line(p - x, p + x, Color("9a9a92", k * 0.7), 1.6, true)
			continue
		if k > 0.0:
			c.draw_arc(p, 5.0 + (1.0 - k) * 10.0, 0, TAU, 24, Color("dfe8ff", k * 0.9), 1.5, true)
		var col := Color("ff4b33") if kind == 2.0 else AMBER
		if out:
			var d := p.normalized()
			var n := Vector2(-d.y, d.x)
			c.draw_colored_polygon(PackedVector2Array([p + d * 5.0, p - d * 3.0 - n * 4.0, p - d * 3.0 + n * 4.0]), Color(col, 0.85))
			continue
		if kind == 2.0:
			_disc(c, p, 7.0, Color(col, 0.35 + 0.3 * sin(_pulse * 9.0)))
		_disc(c, p, 4.4, Color(0, 0, 0, 0.7))
		_disc(c, p, 3.6, col)

func _draw_me() -> void:
	var arrow := PackedVector2Array([Vector2(0, -6.5), Vector2(4.7, 5.2), Vector2(0, 2.5), Vector2(-4.7, 5.2)])
	_radar_me.draw_colored_polygon(arrow, Color("e9f2dc"))
	arrow.append(arrow[0])
	_radar_me.draw_polyline(arrow, Color(0, 0, 0, 0.75), 1.2, true)

func _draw_north() -> void:
	text(_radar_n, FT, "N", Vector2.ZERO, 10, AMBER, 1)

# ------------------------------------------------------------------- the touch controls
func _button(c: Control, name: String) -> void:
	var r := rect(name)
	var b: Array = BTN[name]
	var on := false
	var a: float = Settings.v["hudOpacity"]
	match name:
		"fire":
			on = firing
		"aim":
			on = aim
		"run":
			on = player.run_latched
		"crouch":
			on = player.crouching()
		"sight":
			on = Mounts.build(player.vm.weapon())["sight"] != "own"
		"beam":
			on = game.beam.on
		"lean_l":
			on = _lean < 0
		"lean_r":
			on = _lean > 0
		"frag":
			a *= 1.0 if game.frag > 0 else 0.45
		"smoke":
			a *= 1.0 if game.smoke > 0 else 0.45
	if editing:
		a = 1.0
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.94, 0.643, 0.227, 0.42 * a) if on else Color(0.039, 0.035, 0.031, 0.30 * a)
	s.border_color = Color(0.94, 0.643, 0.227, (0.9 if on else 0.8) * a) if on or name == "use" else Color(0.94, 0.925, 0.886, 0.30 * a)
	s.set_border_width_all(1)
	s.set_corner_radius_all(10 if b.size() > 4 else int(r.size.x * 0.5))
	s.corner_detail = 16
	s.anti_aliasing_size = 1.0 / U
	if editing:
		s.border_color = AMBER if name == _sel else Color(GREEN, 0.8)
	c.draw_style_box(s, r)
	_icon(c, name, r.get_center(), r.size.x / float(b[0]), Color(INK, a))
	if name in ["frag", "smoke"]:
		var q := Vector2(r.end.x - 6, r.position.y + 6)
		c.draw_circle(q, 8, Color(AMBER, 0.92 * a), true, -1, true)
		text(c, FT, str(game.frag if name == "frag" else game.smoke), q + Vector2(0, 3.6), 10, Color("111111"), 1, false)
	if editing and name == _sel:
		text(c, FB, b[3], Vector2(r.get_center().x, r.position.y - 6), 11, AMBER, 1)

## What each button does, drawn: the view is not covered in words.
func _icon(c: Control, name: String, m: Vector2, k: float, ink: Color) -> void:
	var at := func(x: float, y: float) -> Vector2: return m + Vector2(x, y) * k
	var line := func(p: Array, w := 2.0) -> void:
		var v := PackedVector2Array()
		for i in range(0, p.size(), 2):
			v.append(m + Vector2(p[i], p[i + 1]) * k)
		c.draw_polyline(v, ink, w * k, true)
	var full := func(p: Array) -> void:
		var v := PackedVector2Array()
		for i in range(0, p.size(), 2):
			v.append(m + Vector2(p[i], p[i + 1]) * k)
		c.draw_colored_polygon(v, ink)
	match name:
		"fire": # a cartridge
			c.draw_set_transform(m, PI * 0.25, Vector2.ONE * k)
			var tip := PackedVector2Array()
			for i in 13:
				var u := i / 12.0
				tip.append(Vector2(-4.6 * cos(u * PI), -7.0 - 11.0 * sin(u * PI)))
			c.draw_colored_polygon(tip, ink)
			c.draw_rect(Rect2(-6.0, -4.5, 12.0, 17.0), ink)
			c.draw_rect(Rect2(-6.8, 15.0, 13.6, 3.0), ink)
			c.draw_set_transform(Vector2.ZERO)
		"aim":
			c.draw_arc(m, 11.0 * k, 0, TAU, 40, ink, 2.0 * k, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				c.draw_line(m + d * 6.5 * k, m + d * 16.0 * k, ink, 2.0 * k, true)
			c.draw_circle(m, 1.8 * k, ink, true, -1, true)
		"reload":
			c.draw_arc(m, 10.5 * k, -PI * 0.36, PI * 1.32, 40, ink, 2.4 * k, true)
			var e := m + Vector2.from_angle(-PI * 0.36) * 10.5 * k
			c.draw_colored_polygon(PackedVector2Array([e + Vector2(-6.5, -4.0) * k, e + Vector2(3.5, -5.5) * k, e + Vector2(1.5, 5.0) * k]), ink)
		"run":
			for d in [-7.0, 0.0, 7.0]:
				line.call([d - 3.5, -7.5, d + 3.5, 0.0, d - 3.5, 7.5], 2.4)
		"crouch": # down, or up again
			var s := -1.0 if player.crouching() else 1.0
			line.call([-8.5, -6.0 * s, 0.0, 2.0 * s, 8.5, -6.0 * s], 2.6)
			line.call([-8.5, 9.0 * s, 8.5, 9.0 * s], 2.6)
		"sight": # a red dot's window
			line.call([-8.5, 6.5, -8.5, -4.0, -5.5, -7.5, 5.5, -7.5, 8.5, -4.0, 8.5, 6.5, -8.5, 6.5], 1.8)
			c.draw_circle(at.call(0.0, -0.5), 2.0 * k, Color("ff5a3c", ink.a), true, -1, true)
		"carry": # the gun, higher or lower
			line.call([-9.0, 0.0, 9.0, 0.0], 2.6)
			full.call([0.0, -10.0, 4.2, -4.6, -4.2, -4.6])
			full.call([0.0, 10.0, -4.2, 4.6, 4.2, 4.6])
		"beam": # a lamp and what it throws
			c.draw_rect(Rect2(at.call(-10.0, -3.0), Vector2(9.0, 6.0) * k), ink)
			full.call([-1.0, -3.0, 2.5, -6.0, 2.5, 6.0, -1.0, 3.0])
			for d in [-1.0, 0.0, 1.0]:
				line.call([5.5, d * 4.0, 10.5, d * 7.5], 1.8)
		"swap":
			for d in [-1.0, 1.0]:
				line.call([-9.0, d * 4.4, 9.0, d * 4.4], 2.0)
				line.call([4.6 * d, d * 4.4 - 4.0, 9.0 * d, d * 4.4, 4.6 * d, d * 4.4 + 4.0], 2.0)
		"frag":
			c.draw_circle(at.call(-1.0, 3.0), 8.0 * k, ink, true, -1, true)
			c.draw_rect(Rect2(at.call(-3.5, -8.5), Vector2(5.0, 4.5) * k), ink)
			line.call([-3.0, -8.0, 4.5, -8.0, 9.0, -1.5], 2.0)
		"smoke":
			c.draw_rect(Rect2(at.call(-5.0, -4.5), Vector2(10.0, 15.0) * k), ink)
			c.draw_rect(Rect2(at.call(-2.5, -8.5), Vector2(5.0, 3.0) * k), ink)
			line.call([-2.0, -8.5, 4.5, -8.5, 8.5, -2.5], 1.8)
		"use": # a door, ajar
			var shut := _use.begins_with("CERRAR")
			line.call([-9.0, 11.0, -9.0, -11.0, 9.0, -11.0, 9.0, 11.0], 2.0)
			if shut:
				full.call([-9.0, -11.0, 0.0, -7.0, 0.0, 14.0, -9.0, 11.0])
			else:
				c.draw_rect(Rect2(at.call(-6.0, -8.0), Vector2(12.0, 19.0) * k), Color(ink, ink.a * 0.55))
				c.draw_circle(at.call(3.2, 2.0), 1.5 * k, ink, true, -1, true)
		"hit": # a knife
			c.draw_set_transform(m, -PI * 0.25, Vector2.ONE * k)
			c.draw_colored_polygon(PackedVector2Array([Vector2(-2.0, -3.0), Vector2(8.0, -3.0), Vector2(14.0, 0.5), Vector2(8.0, 3.2), Vector2(-2.0, 3.2)]), ink)
			c.draw_rect(Rect2(-4.4, -5.0, 2.0, 10.0), ink)
			c.draw_rect(Rect2(-13.0, -2.4, 8.0, 5.0), ink)
			c.draw_set_transform(Vector2.ZERO)
		"jump": # up and over a wall
			line.call([-10.0, 9.0, -1.0, 9.0, -1.0, 1.0, 9.0, 1.0], 2.2)
			line.call([-8.0, 2.0, -4.0, -6.0, 5.0, -7.0], 2.2)
			full.call([4.0, -11.5, 10.5, -6.8, 4.0, -2.5])
		"plate": # a plate, and how many he carries
			full.call([-6.0, -11.0, 6.0, -11.0, 9.5, -5.0, 9.5, 10.0, -9.5, 10.0, -9.5, -5.0])
			text(c, FT, str(game.spare), at.call(0.0, 6.0), 14.0 * k, Color(0.05, 0.05, 0.05, ink.a), 1, false)
		"lean_l", "lean_r":
			var d := -1.0 if name == "lean_l" else 1.0
			line.call([-3.5 * d, -7.5, 4.0 * d, 0.0, -3.5 * d, 7.5], 2.4)
		"pause":
			c.draw_rect(Rect2(at.call(-5.0, -6.5), Vector2(3.2, 13.0) * k), ink)
			c.draw_rect(Rect2(at.call(1.8, -6.5), Vector2(3.2, 13.0) * k), ink)
		"view":
			text(c, FB, "1ª" if Settings.v["view"] == 1 else "3ª", m + Vector2(0, 4.6 * k), 12.5 * k, ink, 1, false)

func _draw_stick(c: Control) -> void:
	if not _move.is_empty():
		var o: Vector2 = _move["o"]
		c.draw_circle(o, STICK, Color(0.04, 0.035, 0.03, 0.22), true, -1, true)
		c.draw_arc(o, STICK, 0, TAU, 64, Color(0.94, 0.925, 0.886, 0.3), 1.5, true)
		var v: Vector2 = _move["p"] - o
		c.draw_circle(o + v.limit_length(STICK) * 0.8, 22, Color(0.94, 0.925, 0.886, 0.45), true, -1, true)

func _press(name: String) -> void:
	match name:
		"aim":
			aim = not aim
		"reload":
			game.reload()
		"run":
			player.toggle_run()
		"crouch":
			player.toggle_crouch()
		"sight":
			flip_sight()
		"beam":
			game.beam.flip()
		"carry":
			Settings.put("carry", (int(Settings.v["carry"]) + 1) % 4)
		"swap":
			game.switch_gun()
		"pause":
			menu.pause()
		"view":
			Settings.put("view", 1 - int(Settings.v["view"]))
		"frag", "smoke":
			game.throw_grenade(name)
		"hit":
			game.strike()
		"plate":
			game.plate_up()
		"jump":
			player.jump()
		"lean_l", "lean_r":
			var s := -1 if name == "lean_l" else 1
			_lean = 0 if _lean == s else s
			player.lean_want = _lean
		"use":
			game.use()

func flip_sight() -> void:
	var id := player.vm.weapon()
	if Mounts.flip(id):
		toast(Mounts.sight_name(id).to_upper(), 1.1)

func _hit(p: Vector2) -> String:
	var best := ""
	var bd := INF
	for n in BTN:
		if not _shown(n):
			continue
		var r := rect(n)
		var d := r.get_center().distance_to(p) / (r.size.x * 0.5)
		if d < 1.16 and d < bd:
			bd = d
			best = n
	return best

func let_go() -> void:
	_move = {}
	_look = {}
	_fire = {}
	firing = false
	player.in_move = Vector2.ZERO
	player.in_run = false
	player.lean_want = _lean if touch else 0

func _touch(e: InputEventScreenTouch) -> void:
	var p := e.position / U
	if not e.pressed:
		if _move.get("id", -1) == e.index:
			_move = {}
			player.in_move = Vector2.ZERO
			player.in_run = false
		if _look.get("id", -1) == e.index:
			_look = {}
		if _fire.get("id", -1) == e.index:
			_fire = {}
			firing = false
		return
	player.mouse = false
	var b := _hit(p)
	if b == "fire":
		if _fire.is_empty():
			_fire = {"id": e.index, "p0": p, "p": p, "t": Time.get_ticks_usec(), "look": false}
			firing = true
			pulls += 1
	elif b != "":
		_press(b)
	elif p.x < W.x * 0.44:
		if _move.is_empty():
			_move = {"id": e.index, "o": p, "p": p}
	elif absf(p.x - W.x * 0.5) < 70.0 and p.y > W.y - 84.0:
		player.vm.inspect() # (a tap on the rounds: a look over the gun)
	elif _look.is_empty():
		_look = {"id": e.index, "p": p, "t": Time.get_ticks_usec()}

func _slide(e: InputEventScreenDrag) -> void:
	var p := e.position / U
	if _move.get("id", -1) == e.index:
		var v: Vector2 = p - _move["o"]
		if v.length() > STICK: # the stick follows the thumb past its rim
			_move["o"] += v.normalized() * (v.length() - STICK)
			v = p - _move["o"]
		_move["p"] = p
		var k := minf(1.0, v.length() / STICK)
		var m := 0.0 if k < 0.12 else (k - 0.12) / 0.88
		player.in_move = v.normalized() * m * Vector2(1, -1)
		player.in_run = k > 0.97 and player.in_move.y > 0.75
		return
	for s in [_look, _fire]:
		if s.get("id", -1) != e.index:
			continue
		if s.has("look") and not s["look"]: # the thumb on FIRE turns the view once it has left the button's middle
			if p.distance_to(s["p0"]) * _feel >= 14.0:
				s["look"] = true
				s["p"] = p
			return
		var d: Vector2 = (p - s["p"]) * _feel
		var now := Time.get_ticks_usec()
		var dt := clampf((now - int(s["t"])) / 1e6, 0.004, 0.05)
		var gain: float = 1.0 + Settings.v["touchCurve"] * clampf((d.length() / dt - 350.0) / 900.0, 0.0, 1.6)
		gain *= lerpf(0.7, 1.0, clampf(d.length() / dt / 110.0, 0.0, 1.0)) # (a slow thumb is a careful one)
		player.in_look += d * 0.52 * 2.2 * gain
		s["p"] = p
		s["t"] = now

# ------------------------------------------------------------------- every device
func _input(e: InputEvent) -> void:
	if game == null:
		return
	if editing:
		_edit_input(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			return
		if e.keycode == KEY_ESCAPE or e.physical_keycode == KEY_P:
			menu.back()
			get_viewport().set_input_as_handled()
			return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		menu.back()
		return
	if menu.open:
		return
	if e is InputEventScreenTouch:
		touch = true
		_touch(e)
	elif e is InputEventScreenDrag:
		_slide(e)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif e is InputEventMouseMotion:
		touch = mobile
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			player.mouse = true
			player.in_look += e.screen_relative
	elif e is InputEventMouseButton:
		_mouse(e)
	elif e is InputEventKey:
		_key(e)
	elif e is InputEventJoypadButton:
		_joy(e)
	elif e is InputEventJoypadMotion:
		_axis(e)

var _wheel := 0
func _mouse(e: InputEventMouseButton) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if rect("pause").has_point(e.position / U):
				menu.pause()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			firing = e.pressed
			pulls += int(e.pressed)
		MOUSE_BUTTON_RIGHT:
			aim = e.pressed
		MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2:
			if e.pressed:
				game.strike()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed and Time.get_ticks_msec() - _wheel > 250:
				_wheel = Time.get_ticks_msec()
				game.switch_gun()

func _key(e: InputEventKey) -> void:
	if e.echo:
		return
	var k := e.physical_keycode
	if not e.pressed:
		match k:
			KEY_Q, KEY_E:
				player.lean_want = 0.0
			KEY_C, KEY_CTRL:
				player.crouch_held = false
		return
	match k:
		KEY_SPACE:
			player.jump()
		KEY_3, KEY_N:
			game.strike()
		KEY_4, KEY_J:
			game.plate_up()
		KEY_R:
			game.reload()
		KEY_Z:
			aim = not aim
		KEY_Q:
			player.lean_want = -1.0
		KEY_E:
			player.lean_want = 1.0
		KEY_T:
			_press("view")
		KEY_X:
			Settings.put("shoulder", -int(Settings.v["shoulder"]))
		KEY_G:
			game.throw_grenade("frag")
		KEY_H:
			game.throw_grenade("smoke")
		KEY_V:
			flip_sight()
		KEY_B:
			_press("carry")
		KEY_L:
			game.beam.flip()
		KEY_M:
			Settings.put("minimap", not Settings.v["minimap"])
		KEY_1:
			game.switch_gun(0)
		KEY_2:
			game.switch_gun(1)
		KEY_F:
			if not game.use():
				player.vm.inspect()
		KEY_C, KEY_CTRL:
			if not player.try_slide():
				if Settings.v["crouchToggle"]:
					player.crouch_on = not player.crouch_on
				else:
					player.crouch_held = true
		KEY_SHIFT:
			if Settings.v["sprintToggle"]:
				player.toggle_run()

func _joy(e: InputEventJoypadButton) -> void:
	player.mouse = false
	if not e.pressed:
		if e.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			player.lean_want = 0.0
		return
	match e.button_index:
		JOY_BUTTON_A:
			if not game.use():
				player.jump()
		JOY_BUTTON_B:
			player.toggle_crouch()
		JOY_BUTTON_X: # (with nothing to reload, a plate)
			if game.mag >= Mounts.rounds(game.gun["id"]) or game.reserve <= 0 or game.plate_t >= 0.0:
				game.plate_up()
			else:
				game.reload()
		JOY_BUTTON_Y:
			game.switch_gun()
		JOY_BUTTON_LEFT_SHOULDER:
			game.throw_grenade("smoke")
		JOY_BUTTON_RIGHT_SHOULDER:
			game.throw_grenade("frag")
		JOY_BUTTON_RIGHT_STICK:
			game.strike()
		JOY_BUTTON_LEFT_STICK:
			player.toggle_run()
		JOY_BUTTON_DPAD_LEFT:
			player.lean_want = -1.0
		JOY_BUTTON_DPAD_RIGHT:
			player.lean_want = 1.0
		JOY_BUTTON_DPAD_UP:
			flip_sight()
		JOY_BUTTON_DPAD_DOWN:
			game.beam.flip()
		JOY_BUTTON_BACK:
			_press("view")

var _trig := [false, false]
func _axis(e: InputEventJoypadMotion) -> void:
	if absf(e.axis_value) > 0.3:
		player.mouse = false
	var i := 0 if e.axis == JOY_AXIS_TRIGGER_LEFT else (1 if e.axis == JOY_AXIS_TRIGGER_RIGHT else -1)
	if i < 0:
		return
	var on := e.axis_value > (0.35 if _trig[i] else 0.5)
	if on == _trig[i]:
		return
	_trig[i] = on
	if i == 0:
		aim = on
	else:
		firing = on
		pulls += int(on)

# ------------------------------------------------------------------- moving the buttons
const ED := [["−", "minus"], ["+", "plus"], ["Restablecer", "reset"], ["Listo", "done"]]

func edit_layout() -> void:
	editing = true
	_sel = ""

func _ed_rects() -> Array:
	var out := []
	var x := W.x * 0.5 - 154.0
	for e in ED:
		var w := 44.0 if e[0].length() == 1 else (108.0 if e[0].length() > 6 else 84.0)
		out.append(Rect2(x, _pad.y + 26, w, 34))
		x += w + 8.0
	return out

func _draw_editor(c: Control) -> void:
	text(c, FB, "BOTONES TÁCTILES · arrastra para mover; toca uno y usa − / + para el tamaño", Vector2(W.x * 0.5, _pad.y + 16), 11, INK, 1)
	var rs := _ed_rects()
	for i in ED.size():
		_pill(c, rs[i], Color(0.05, 0.06, 0.06, 0.9), GREEN if i == 3 else Color(INK, 0.4))
		text(c, FB, ED[i][0], rs[i].get_center() + Vector2(0, 5), 14, INK, 1, false)

func _edit_input(e: InputEvent) -> void:
	var p := Vector2.INF
	var down := false
	if e is InputEventScreenTouch or (e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION):
		p = e.position / U
		down = e.pressed
		if not down:
			_drag = {}
			return
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION):
		if not _drag.is_empty() and _sel != "":
			var L: Dictionary = layout[_sel]
			var q: Vector2 = _drag["o"] + e.position / U - _drag["p"]
			L["dx"] = roundf(q.x)
			L["dy"] = roundf(q.y)
		return
	else:
		return
	var rs := _ed_rects()
	for i in rs.size():
		if rs[i].has_point(p):
			match ED[i][1]:
				"reset":
					layout = {}
					_sel = ""
				"done":
					editing = false
					Settings.write_json(LAYOUT, layout)
					menu.pause()
				_:
					if _sel != "":
						var L: Dictionary = layout.get_or_add(_sel, {})
						L["s"] = clampf(float(L.get("s", 1.0)) * (1.12 if ED[i][1] == "plus" else 1.0 / 1.12), 0.6, 1.8)
			return
	_sel = _hit(p)
	if _sel != "":
		var L: Dictionary = layout.get_or_add(_sel, {})
		_drag = {"p": p, "o": Vector2(float(L.get("dx", 0.0)), float(L.get("dy", 0.0)))}
