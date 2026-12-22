class_name Menu
extends Control
## The pause menu, the settings (menu.js), the arsenal and the challenges, the end of a game,
## and the performance test's result.

const INK := Color("e8efe4")
var hud: Hud
var open := false
var _t: Theme
var _page: Control
var _kind := "" # "pause", "settings", "death", "bench"
var _back := "pause" # where the settings return to
var _sec := "Gráficos"
var _list: Container
var bench: Bench

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t = Theme.new()
	_t.default_font = Hud.F
	theme = _t

# ---------------------------------------------------------------- the look
static func _box(bg: Color, edge := Color.TRANSPARENT, r := 8, m := Vector4(12, 8, 12, 8)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	if edge.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = edge
	s.content_margin_left = m.x
	s.content_margin_top = m.y
	s.content_margin_right = m.z
	s.content_margin_bottom = m.w
	return s

func _style() -> void:
	var t := _t
	var line := Color(INK, 0.28)
	t.default_font_size = 14
	t.set_color("font_color", "Label", INK)
	for ty in ["Button", "OptionButton"]:
		t.set_stylebox("normal", ty, _box(Color(INK, 0.06), line))
		t.set_stylebox("hover", ty, _box(Color(INK, 0.13), Color(INK, 0.5)))
		t.set_stylebox("pressed", ty, _box(Color(0.94, 0.643, 0.227, 0.3), Hud.AMBER))
		t.set_stylebox("focus", ty, _box(Color.TRANSPARENT, Color(INK, 0.5)))
		t.set_stylebox("disabled", ty, _box(Color(INK, 0.03), Color(INK, 0.12)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, ty, INK)
	t.set_stylebox("panel", "PopupMenu", _box(Color(0.08, 0.09, 0.095, 0.99), line))
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.94, 0.643, 0.227, 0.3), Color.TRANSPARENT, 4, Vector4(4, 2, 4, 2)))
	t.set_constant("v_separation", "PopupMenu", 12)
	t.set_color("font_separator_color", "PopupMenu", Hud.AMBER)
	var tr := _box(Color(INK, 0.16), Color.TRANSPARENT, 3, Vector4(0, 3, 0, 3))
	t.set_stylebox("slider", "HSlider", tr)
	var fill := _box(Hud.AMBER, Color.TRANSPARENT, 3, Vector4(0, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var g := _knob()
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", g)

static var _knob_t: Texture2D
static func _knob() -> Texture2D:
	if _knob_t == null:
		var n := 44
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
				img.set_pixel(x, y, Color(1.0, 0.86, 0.66, clampf(n * 0.5 - d, 0.0, 1.0)))
		var it := ImageTexture.create_from_image(img)
		it.set_size_override(Vector2i(22, 22))
		_knob_t = it
	return _knob_t

func _layout() -> void:
	# (as on the web: its units, scaled to the screen; type stays sharp through the content scale)
	scale = Vector2(hud.U, hud.U)
	size = hud.W

func _process(_dt: float) -> void:
	if open:
		_layout()

func _page_new(kind: String, dim: float) -> VBoxContainer:
	if _page:
		_page.queue_free()
	_style()
	_kind = kind
	open = true
	_layout()
	hud.let_go()
	var p := ColorRect.new()
	p.color = Color(0.02, 0.03, 0.04, dim)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(p)
	_page = p
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	c.add_child(v)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return v

func hide_all() -> void:
	if _page:
		_page.queue_free()
		_page = null
	open = false
	_kind = ""

static func label(s: String, size := 14, col := INK, f: Font = null, center := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if f:
		l.add_theme_font_override("font", f)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _btn(parent: Node, s: String, f: Callable, main := false, w := 250.0) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = Vector2(w, 40)
	b.add_theme_font_override("font", Hud.FB)
	if main:
		b.add_theme_stylebox_override("normal", _box(Color(0.608, 0.82, 0.42, 0.18), Hud.GREEN))
		b.add_theme_stylebox_override("hover", _box(Color(0.608, 0.82, 0.42, 0.32), Hud.GREEN))
	b.pressed.connect(func() -> void:
		Sfx.ui("ui", -6.0)
		f.call())
	parent.add_child(b)
	return b

# ---------------------------------------------------------------- the pause
func back() -> void:
	match _kind:
		"":
			pause()
		"settings":
			close_settings()
		"pause":
			resume()
		"bench":
			resume()

func pause() -> void:
	if bench and bench.on:
		bench.stop()
	hud.game.paused = true
	get_tree().paused = true
	var v := _page_new("pause", 0.72)
	var h := label("PAUSA", 38, INK, Hud.FT, true)
	v.add_child(h)
	var go := _btn(v, "Continuar", resume, true)
	_btn(v, "Ajustes", settings.bind("pause"))
	_btn(v, "Arsenal", func() -> void:
		_sec = "Arsenal"
		settings("pause"))
	_btn(v, "Reiniciar partida", func() -> void:
		resume()
		hud.game.restart())
	if not OS.has_feature("mobile"):
		_btn(v, "Pantalla completa (F11)", func() -> void:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN))
	_btn(v, "Salir del juego", func() -> void: get_tree().quit())
	go.grab_focus()

func resume() -> void:
	hide_all()
	get_tree().paused = false
	hud.game.paused = false
	if not hud.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------------------------------------------------------- the settings
func settings(from := "pause") -> void:
	_back = from
	_page_new("settings", 0.93)
	_page.get_child(0).queue_free()
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, int(maxf(hud._pad.x, hud._pad.z)) + 8)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 10)
	_page.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var t := label("AJUSTES", 20, INK, Hud.FT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	_btn(h, "Restablecer", func() -> void:
		Settings.reset()
		_rows(), false, 110)
	_btn(h, "Listo", close_settings, true, 90)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	v.add_child(tabs)
	for s in Settings.SECTIONS:
		var b := _btn(tabs, s, func() -> void:
			_sec = s
			_rows()
			for o in tabs.get_children():
				_tab_look(o, o.text == s), false, 60)
		_tab_look(b, s == _sec)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	_rows()

func _tab_look(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _box(Color(0.94, 0.643, 0.227, 0.22), Color(Hud.AMBER, 0.8), 18) if on else _box(Color(INK, 0.06), Color(INK, 0.25), 18))

func close_settings() -> void:
	match _back:
		"death":
			death(_rec, _shots)
		_:
			pause()

func _rows() -> void:
	for c in _list.get_children():
		c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 2 if size.x > 700 else 1
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(grid)
	for k in Settings.SPEC:
		if Settings.SPEC[k][1] == _sec:
			grid.add_child(_row(k))
	match _sec:
		"Gráficos":
			_note("Ultra usa el mismo motor gráfico en el móvil y en el PC: niebla volumétrica, reflejos y sombras de todos los focos. Si tu móvil no llega a buena velocidad, prueba «Alta». La calidad cambia al reiniciar el juego." + (" Ahora: %s." % ("Ultra" if RenderingServer.get_current_rendering_method() == "forward_plus" else "Alta")))
			var h := HBoxContainer.new()
			_list.add_child(h)
			_btn(h, "Prueba de rendimiento (20 s)", func() -> void:
				resume()
				bench.start())
			if _need_restart():
				_btn(h, "Reiniciar el juego ahora", func() -> void:
					Quality.write(Settings.v["quality"])
					OS.set_restart_on_exit(true)
					get_tree().quit(), true)
		"Interfaz":
			var h := HBoxContainer.new()
			_list.add_child(h)
			_btn(h, "Editar botones táctiles", func() -> void:
				hide_all()
				hud.edit_layout())
		"Controles":
			_note("Teclado: WASD mover · Mayús correr · C agacharse (corriendo: deslizarse) · clic derecho o Z apuntar · Q/E asomarse · G granada · H humo · F puerta o revisar el arma · R recargar · 1/2 o rueda cambiar de arma · V mira · B posición del arma · T cámara · X hombro · M minimapa · P pausa. Mando: gatillos apuntar y disparar · A puerta o correr · B agacharse · X recargar · Y arma · LB humo · RB granada · cruceta asomarse, cámara e inspección.")
		"Desafíos":
			_note("%d de %d completados. Lo que ganas se elige arriba." % [Progress.P["done"].size(), Progress.CHALLENGES.size()])
			var g := GridContainer.new()
			g.columns = 3 if size.x > 900 else 2
			g.add_theme_constant_override("h_separation", 14)
			g.add_theme_constant_override("v_separation", 8)
			_list.add_child(g)
			for c in Progress.CHALLENGES:
				g.add_child(_challenge(c))

func _need_restart() -> bool:
	return (Settings.v["quality"] == "ultra") != (RenderingServer.get_current_rendering_method() == "forward_plus")

func _note(s: String) -> void:
	var l := label(s, 12, Color(INK, 0.6))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(l)

func _panel(bg := Color(INK, 0.05)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(bg, Color.TRANSPARENT, 10))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p

func _challenge(c: Dictionary) -> Control:
	var o := Progress.of(c)
	var p := _panel(Color(0.608, 0.82, 0.42, 0.09) if o[2] else Color(INK, 0.05))
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(label(("Completado · " if o[2] else "") + c["name"], 14, Hud.GREEN if o[2] else INK, Hud.FB))
	var t := label(c["text"], 12, Color(INK, 0.7))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var b := ProgressBar.new()
	b.max_value = o[1]
	b.value = o[0]
	b.show_percentage = false
	b.custom_minimum_size.y = 5
	b.add_theme_stylebox_override("background", _box(Color(INK, 0.12), Color.TRANSPARENT, 3, Vector4.ZERO))
	b.add_theme_stylebox_override("fill", _box(Hud.GREEN if o[2] else Hud.AMBER, Color.TRANSPARENT, 3, Vector4.ZERO))
	v.add_child(b)
	v.add_child(label(("Desbloqueado: " if o[2] else "%d / %d · gana: " % [o[0], o[1]]) + Progress.reward_name(c), 11, Color(INK, 0.5)))
	return p

func _row(k: String) -> Control:
	var s: Array = Settings.SPEC[k]
	var p := _panel()
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := label(s[2], 14, Color(INK, 0.88))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	if s[3] == null: # a switch
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = Settings.v[k]
		b.text = "Sí" if Settings.v[k] else "No"
		b.custom_minimum_size = Vector2(64, 34)
		b.toggled.connect(func(on: bool) -> void:
			b.text = "Sí" if on else "No"
			Settings.put(k, on))
		h.add_child(b)
	elif s[3][0] is Array: # a list
		var b := OptionButton.new()
		b.custom_minimum_size = Vector2(minf(size.x * 0.3, 330.0), 34)
		b.clip_text = true
		b.get_popup().theme = _t
		b.get_popup().add_theme_font_size_override("font_size", roundi(14 * hud.U))
		var group := ""
		for c in s[3]:
			if c.size() > 2 and c[2] != group:
				group = c[2]
				b.add_separator(group)
			b.add_item(c[1])
			var i := b.item_count - 1
			b.set_item_metadata(i, c[0])
			if k in ["camo", "reticle"] and not Progress.unlocked(k, c[0]):
				b.set_item_disabled(i, true)
				b.set_item_text(i, c[1] + " (bloqueado)")
			if c[0] == Settings.v[k]:
				b.select(i)
		b.item_selected.connect(func(i: int) -> void:
			Settings.put(k, b.get_item_metadata(i))
			if k == "quality":
				_rows.call_deferred())
		h.add_child(b)
	else: # a slider with its value
		var o := label(Settings.show(k), 12, Hud.AMBER, Hud.FB)
		h.add_child(o)
		var sl := HSlider.new()
		sl.min_value = s[3][0]
		sl.max_value = s[3][1]
		sl.step = s[3][2]
		sl.value = Settings.v[k]
		sl.custom_minimum_size.y = 24
		sl.value_changed.connect(func(x: float) -> void:
			Settings.put(k, int(x) if s[0] is int else x)
			o.text = Settings.show(k))
		v.add_child(sl)
	return p

# ---------------------------------------------------------------- the end of a game
var _rec := {}
var _shots := 0

func death(rec: Dictionary, shots: int) -> void:
	_rec = rec
	_shots = shots
	var v := _page_new("death", 0.0)
	(_page as ColorRect).color = Color(0.08, 0, 0, 0.62)
	v.add_child(label("ABATIDO", 52, Color("e8503a"), Hud.FT, true))
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 10)
	v.add_child(g)
	var now: Dictionary = rec["game"]
	var b: Dictionary = rec["best"]
	var clock := func(s: float) -> String: return "%d:%02d" % [int(s) / 60, int(s) % 60]
	for c in [["wave", "OLEADA"], ["kills", "BAJAS"], ["headshots", "A LA CABEZA"], ["acc", "PRECISIÓN"], ["time", "TIEMPO CON VIDA"]]:
		var k: String = c[0]
		var beat: bool = rec["beat"].has(k)
		var p := _panel(Color(0.94, 0.643, 0.227, 0.16) if beat else Color(0, 0, 0, 0.35))
		p.custom_minimum_size.x = 104
		g.add_child(p)
		var q := VBoxContainer.new()
		p.add_child(q)
		var sh := func(x: Variant) -> String:
			if x == null:
				return "—"
			return clock.call(x) if k == "time" else ("%d %%" % int(x) if k == "acc" else str(int(x)))
		var col := Hud.AMBER if beat else INK
		q.add_child(label(sh.call(now.get(k)), 30, col, Hud.FT, true))
		q.add_child(label(c[1], 10, Color(INK, 0.62), Hud.FB, true))
		q.add_child(label("NUEVO RÉCORD" if beat else ("récord " + sh.call(b[k]) if b.has(k) else " "), 10, col if beat else Color(INK, 0.55), Hud.FB, true))
	var n: int = rec["beat"].size()
	v.add_child(label("Partida %d en este dispositivo" % int(b["games"]) + ("" if n == 0 else " · %d récord%s nuevo%s" % [n, "s" if n > 1 else "", "s" if n > 1 else ""]), 12, Color(INK, 0.62), null, true))
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 10)
	v.add_child(r)
	_btn(r, "Reintentar", func() -> void:
		hud.game.restart()
		if not hud.touch:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED, true, 170).grab_focus()
	_btn(r, "Arsenal", func() -> void:
		_sec = "Arsenal"
		settings("death"), false, 120)

# ---------------------------------------------------------------- the performance test's result
func result(r: Dictionary) -> void:
	hud.game.paused = true
	get_tree().paused = true
	var v := _page_new("bench", 0.78)
	v.add_child(label("PRUEBA DE RENDIMIENTO", 24, INK, Hud.FT, true))
	var g := HBoxContainer.new()
	g.alignment = BoxContainer.ALIGNMENT_CENTER
	g.add_theme_constant_override("separation", 26)
	v.add_child(g)
	for c in [["%d" % roundi(r["avg"]), "FPS de media"], ["%d" % roundi(r["low"]), "FPS en el 1 % peor"], ["%.1f ms" % r["ms"], "por imagen"]]:
		var q := VBoxContainer.new()
		g.add_child(q)
		q.add_child(label(c[0], 34, Hud.GREEN, Hud.FT, true))
		q.add_child(label(c[1], 11, Color(INK, 0.65), null, true))
	v.add_child(label("%s · %s" % [RenderingServer.get_video_adapter_name(), "Ultra" if RenderingServer.get_current_rendering_method() == "forward_plus" else "Alta"], 12, Color(INK, 0.6), null, true))
	v.add_child(label(r["advice"], 15, INK, null, true))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_btn(h, "Seguir jugando", func() -> void:
		resume()
		hud.game.restart(), true, 170)
	_btn(h, "Ajustes gráficos", func() -> void:
		_sec = "Gráficos"
		settings("pause"), false, 170)
