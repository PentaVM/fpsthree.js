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
var _sec := "Rendimiento"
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

## (Once. Each thing set in it tells every control under it to look at itself again, shape its letters and take its
## place: a tenth of a second for the page of the settings here and a whole one on a phone, at every page opened or closed.)
var _styled := false
func _style() -> void:
	if _styled:
		return
	_styled = true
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

## The page of the settings, once built, is kept as it was for as long as it would say the same: it was a quarter of a
## second to build it at every opening.
var _kept: Control
var _kept_as := []
func _says() -> Array:
	return [_sec, size, hud.U, hud._pad, hud.touch, hash(Settings.v), hash(Progress.P), Eye.I.size if Eye.I else Vector2i.ZERO, hud.game.site != null if hud.game else false]

func _put_by() -> void:
	if _page == null:
		return
	if _kind == "settings" and _sec != "Arsenal" and _shows == _says(): # (no other than it was built from)
		if _kept != _page and is_instance_valid(_kept):
			_kept.queue_free()
		_kept = _page
		_kept.visible = false
		_kept_as = _shows
	else:
		if _kept == _page:
			_kept = null
		_page.queue_free()
	_page = null
var _shows := [] # (what the page before him was built from)

## Built behind the loading screen, so that not even the first opening waits for it.
func warm(frame: Callable) -> void:
	if not hud.touch or open:
		return
	settings()
	for i in 3:
		await frame.call()
	hide_all()

func _page_new(kind: String, dim: float) -> VBoxContainer:
	_put_by()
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
	_put_by()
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
	b.custom_minimum_size = Vector2(w, 42 if hud.touch else 38)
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
		"audit":
			if not Audit.I.writing and not Audit.I.running:
				resume()

func pause() -> void:
	if Audit.on and Audit.I.running:
		Audit.I.stop()
	if bench and bench.on:
		bench.stop()
	hud.game.paused = true
	get_tree().paused = true
	var v := _page_new("pause", 0.72)
	var h := label("PAUSA", 38, INK, Hud.FT, true)
	v.add_child(h)
	var go := _btn(v, "Continuar", resume, true)
	if Audit.on:
		_btn(v, "AUDITORÍA", func() -> void: audit())
	# the hour and the weather, there and then: the yard behind changes as they are touched
	var sky := HBoxContainer.new()
	sky.add_theme_constant_override("separation", 6)
	sky.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(sky)
	# (a map of its own light has it baked: another hour is that map from the start again, where it has one)
	var here: String = hud.game.site.get_meta("id") if hud.game.site else ""
	for k in ["hour", "weather"] if here == "" else (["hour"] if Site.KINDS[here].has("day") else []):
		var pair := []
		for e in [["noche", "Noche"], ["dia", "Día"]] if k == "hour" else [["lluvia", "Lluvia"], ["seco", "Sin lluvia"]]:
			var b := _btn(sky, e[1], func() -> void:
				Settings.put(k, e[0])
				for o in pair:
					_tab_look(o[0], o[1] == e[0])
				if here != "" and _elsewhere():
					preload("res://scripts/main.gd").go_to(get_tree()), false, 40)
			b.add_theme_font_size_override("font_size", 13)
			pair.append([b, e[0]])
			_tab_look(b, Settings.v[k] == e[0])
	_btn(v, "Ajustes", settings.bind("pause"))
	_btn(v, "Arsenal", func() -> void:
		_sec = "Arsenal"
		settings("pause"))
	_btn(v, "Reiniciar partida", func() -> void:
		resume()
		hud.game.restart())
	if not (OS.has_feature("mobile") or hud.mobile):
		_btn(v, "Pantalla completa (F11)", func() -> void:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN))
	_btn(v, "Salir del juego", func() -> void: preload("res://scripts/main.gd").leave(get_tree()))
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
	if is_instance_valid(_kept) and _kept != _page and _kept_as == _says():
		_put_by()
		_page = _kept
		_shows = _kept_as
		_page.visible = true
		_kind = "settings"
		open = true
		hud.let_go()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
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

## Quick profiles (menu.js): only what weighs on the frame rate; the look stays as the player left it.
const PROFILES := [
	["Máximos FPS", {"resolution": 1.0, "gsr": 0.5, "between": 2, "dynamicRes": true, "edges": 2, "wetMirror": false, "torchShadow": false, "scopeBlur": 0.0, "wetLens": 0.0}],
	["Rendimiento", {"resolution": 1.0, "gsr": 0.59, "between": 2, "dynamicRes": true, "edges": 4, "wetMirror": true, "torchShadow": false, "scopeBlur": 1.0, "wetLens": 0.0}],
	["Equilibrado", {"resolution": 1.0, "gsr": 0.67, "between": 2, "dynamicRes": true, "edges": 4, "wetMirror": true, "torchShadow": true, "scopeBlur": 1.0, "wetLens": 0.4}],
	["Calidad fija", {"resolution": 1.0, "gsr": 1.0, "between": 0, "dynamicRes": false, "edges": 4, "wetMirror": true, "torchShadow": true, "scopeBlur": 1.0, "wetLens": 0.4}],
	["Máxima", {"resolution": 1.25, "gsr": 1.0, "between": 0, "dynamicRes": false, "edges": 4, "wetMirror": true, "torchShadow": true, "scopeBlur": 1.0, "wetLens": 0.4}],
]
func _profiles() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	_list.add_child(h)
	h.add_child(label("Perfil rápido", 14))
	for p: Array in PROFILES:
		var b := _btn(h, p[0], func() -> void:
			for k: String in p[1]:
				Settings.put(k, p[1][k])
			_rows(), false, 60)
		b.add_theme_font_size_override("font_size", 13)
		_tab_look(b, p[1].keys().all(func(k: String) -> bool: return Settings.v[k] is bool and Settings.v[k] == p[1][k] or not Settings.v[k] is bool and is_equal_approx(float(Settings.v[k]), float(p[1][k]))))

func _rows() -> void:
	_shows = _says()
	for c in _list.get_children():
		c.queue_free()
	if _sec == "Rendimiento":
		_note("Un perfil cambia de golpe las opciones de esta página. «Equilibrado» se ve como «Calidad fija» y solo baja la resolución cuando hace falta para sostener los FPS.")
		_profiles()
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
		"Arsenal":
			if not Packs.armed():
				_packs("Las cuatro armas y los accesorios de los mods van en archivos aparte. Añádelos aquí una sola vez.")
			_guns()
		"Escenario":
			if not Packs.has(Settings.v["map"]):
				_packs("«%s» va en archivos aparte. Añádelos aquí una sola vez." % Site.called(Settings.v["map"]))
			elif _elsewhere():
				var h := HBoxContainer.new()
				_list.add_child(h)
				_btn(h, ("Ir a «%s» ahora" % Site.called(Settings.v["map"])) + (" · de día" if Site.by_day(Settings.v["map"]) else "") + {"zombies": " · zombis", "abierto": " · zombis libre"}.get(Settings.v["mode"], ""), func() -> void: preload("res://scripts/main.gd").go_to(get_tree()), true)
			if Settings.v["mode"] == "zombies":
				_note("Zombis: empiezas con la pistola. Cada impacto y cada baja pagan; con el dinero compras las armas colgadas en las paredes (con los accesorios que les pongas en el Arsenal), abres verjas y llenas la munición. Rompen las tablas para entrar: acércate y pulsa «Usar» para clavarlas de nuevo. Los lentos solo caen seguro de un tiro en la cabeza." if Outbreak.has(Settings.v["map"]) else "Este mapa todavía no tiene modo zombis: se jugará en combate.")
			if Settings.v["mode"] == "abierto":
				_note("Zombis libre: todo el mapa abierto desde el principio, sin verjas, sin tablas y sin comprar nada. Llevas las dos armas del Arsenal y puedes cambiarlas cuando quieras desde esta pausa. Llegan por todas partes y cada ronda son más.")
			_note("Tu blindaje: hasta tres placas puestas, cada una para 50 de daño antes de que te quiten vida. Ponte otra con la tecla 4, el botón de la placa en pantalla o X en el mando con el arma llena. Las sueltan los caídos y te dan más al acabar cada oleada. La dificultad cambia la puntería y el daño del enemigo, cuántos vienen y lo que tardas en recuperarte.")
			if hud.game.site:
				_note("%s. %s" % [hud.game.site.kind["what"], "La hora se cambia aquí y el mapa vuelve a empezar; el clima solo cuenta en el puerto." if Site.KINDS[hud.game.site.get_meta("id")].has("day") else "Es un edificio cerrado: la hora y el clima no cuentan aquí."])
			else:
				_note("La hora y el clima cambian al momento, también en plena partida. De día los focos están apagados y los soldados te ven de lejos en todo el patio; de noche, donde rompas un foco te verán peor. Sin lluvia todos ven más lejos.")
		"Rendimiento":
			var ey: Eye = Eye.I
			if ey:
				_note("Ahora: motor %s · escena a %d × %d de una pantalla de %d × %d." % ["Ultra" if RenderingServer.get_current_rendering_method() == "forward_plus" else "Alta", ey.size.x, ey.size.y, get_window().size.x, get_window().size.y])
			_note("La prueba recorre el mapa 20 segundos y dice qué te frena y qué quitar. Si algo va lento, haz la prueba y comparte el informe.")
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
			_note("Teclado: WASD mover · Mayús correr · Espacio saltar, trepar y pasar por encima · C agacharse (corriendo: deslizarse) · clic derecho o Z apuntar · Q/E asomarse · rueda pulsada, botón lateral, 4 o J: ponerte una placa · 3 o N: culatazo, o cuchillo por la espalda y a los caídos · G granada · H humo · F puerta o revisar el arma · R recargar · 1/2 o rueda cambiar de arma · V cambia entre las dos últimas miras · L láser o linterna · B posición del arma · T cámara · X hombro · M minimapa · P pausa. Mando: gatillos apuntar y disparar · A puerta o saltar · B agacharse · X recargar · Y arma · LB humo · RB granada · cruceta asomarse, mira y láser o linterna · palanca derecha pulsada: golpe · izquierda pulsada: correr · Atrás: cámara.")
		"Desafíos":
			_note("%d de %d completados. Lo que ganas se elige arriba." % [Progress.P["done"].size(), Progress.CHALLENGES.size()])
			var g := GridContainer.new()
			g.columns = 3 if size.x > 900 else 2
			g.add_theme_constant_override("h_separation", 14)
			g.add_theme_constant_override("v_separation", 8)
			_list.add_child(g)
			for c in Progress.CHALLENGES:
				g.add_child(_challenge(c))

## The gun chosen, on a turntable, what it wears and what it does.
var _shown_gun := "primary"

func _guns() -> void:
	var id: String = Settings.v["secondary" if _shown_gun == "secondary" else "primary"]
	if not Weapons.ids.has(id):
		id = "g18" if _shown_gun == "secondary" else "ar15"
	if not Weapons.data.has(id):
		id = "ar15"
	var d := Weapons.def(id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_list.add_child(h)
	var p := _panel(Color(0.35, 0.4, 0.44, 0.22))
	p.size_flags_stretch_ratio = 1.7
	h.add_child(p)
	var w := Showcase.new(hud.U)
	w.custom_minimum_size.y = clampf(size.y - 235.0, 150.0, 460.0)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(w)
	w.show_gun(id)
	var q := _panel()
	h.add_child(q)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	q.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := label(d["name"], 20, INK, Hud.FT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var other := "primary" if _shown_gun == "secondary" else "secondary"
	_btn(top, "Ver la pistola" if other == "secondary" else "Ver la principal", func() -> void:
		_shown_gun = other
		_rows.call_deferred(), false, 110)
	var tabs := HBoxContainer.new()
	v.add_child(tabs)
	var in_it := VBoxContainer.new()
	in_it.add_theme_constant_override("separation", 5)
	v.add_child(in_it)
	var fill := func() -> void:
		for c in in_it.get_children():
			c.queue_free()
		if _sheet:
			_figures(id, in_it)
		else:
			_fits(id, in_it, w)
		for b: Button in tabs.get_children():
			_tab_look(b, (b.text == "Ficha") == _sheet)
	for s: String in ["Accesorios", "Ficha"]:
		_btn(tabs, s, func() -> void:
			_sheet = s == "Ficha"
			fill.call(), false, 90)
	fill.call()

var _sheet := false # what is shown beside it: the figures, or what it wears

## What the gun wears (mounts.gd): a list for each place that offers anything, and where the sight stands.
func _fits(id: String, v: VBoxContainer, w: Showcase) -> void:
	var tall := 38 if hud.touch else 30
	var again := func() -> void:
		for c in v.get_children():
			c.queue_free()
		w.refit()
		_fits(id, v, w)
	var row := func(s: String) -> HBoxContainer:
		var r := HBoxContainer.new()
		v.add_child(r)
		var a := label(s, 13, Color(INK, 0.85))
		a.custom_minimum_size.x = 84
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(a)
		return r
	for slot: String in Mounts.SLOTS:
		var all := Mounts.choices(id, slot)
		if all.size() > 1:
			var r: HBoxContainer = row.call(Mounts.SLOT_NAMES[slot])
			var b := OptionButton.new()
			b.name = slot
			b.custom_minimum_size.y = tall
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.fit_to_longest_item = false
			b.clip_text = true
			b.get_popup().theme = _t
			b.get_popup().add_theme_font_size_override("font_size", roundi(14 * hud.U))
			for c: Array in all:
				b.add_item(c[1])
				b.set_item_metadata(b.item_count - 1, c[0])
				if c[0] == Mounts.build(id)[slot]:
					b.select(b.item_count - 1)
			b.item_selected.connect(func(i: int) -> void:
				Mounts.put(id, slot, b.get_item_metadata(i))
				again.call_deferred()
				_focus.call_deferred(v, slot))
			r.add_child(b)
		var at := Mounts.at_now(id)
		if slot == "sight" and at >= 0.0:
			var r: HBoxContainer = row.call("Posición")
			var sl := HSlider.new()
			sl.min_value = 0.0
			sl.max_value = 1.0
			sl.step = 0.05
			sl.value = at
			sl.custom_minimum_size.y = tall
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.tooltip_text = "Más cerca o más lejos del ojo"
			r.add_child(sl)
			var o := label("", 12, Hud.AMBER, Hud.FB)
			o.custom_minimum_size.x = 92
			o.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			r.add_child(o)
			var far := func() -> void:
				var f := Mounts.build(id)
				var s := Mounts.span(id, f["sight"])
				var cm := (Mounts.place(id, f) - float(s[2])) * float(Weapons.data[id]["scale"]) * -100.0
				o.text = "en su sitio" if absf(cm) < 0.3 else ("%.0f cm %s" % [maxf(absf(cm), 1.0), "adelante" if cm > 0.0 else "atrás"])
			far.call()
			sl.value_changed.connect(func(x: float) -> void:
				Mounts.put(id, "at", x)
				w.refit()
				far.call())
	var f := Mounts.build(id)
	var k := Mounts.worth(id)
	var said: PackedStringArray = ["Tus disparos se oyen a %d m" % int(k["heard"])]
	if not is_equal_approx(k["recoil"], 1.0):
		said.append("retroceso %+d %%" % roundi((float(k["recoil"]) - 1.0) * 100.0))
	if not is_equal_approx(k["hip"], 1.0):
		said.append("dispersión sin apuntar %+d %%" % roundi((float(k["hip"]) - 1.0) * 100.0))
	var n := " · ".join(said) + "."
	if f["muzzle"] == "supp" and Mounts.hides(id):
		n += " El silenciador tapa sus miras: necesita el punto rojo."
	if f["side"] != "own":
		n += " " + ({"laser": "Láser", "both": "Láser y linterna"}.get(Mounts.shines(f), "Linterna")) + (": se enciende y se apaga con su botón." if hud.touch else ": se enciende y se apaga con L.")
	if Mounts.mod(f, "sight").has("mag"):
		n += " " + ("El botón de mira" if hud.touch else "Cambiar de mira") + (" pasa al punto de encima, y vuelve." if Mounts.mod(f, "sight").has("top") else " aparta el aumento, y lo vuelve a poner.")
	var l := label(n, 12, Color(INK, 0.6))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	if (Settings.v["fit"] as Dictionary).has(id):
		_btn(v, "Dejarla como de fábrica", func() -> void:
			Mounts.strip(id)
			again.call_deferred(), false, 110)

## (the rows were made anew: a pad stays on the one it was on)
func _focus(v: Node, slot: String) -> void:
	for r in v.get_children():
		var b := r.get_node_or_null(slot) as Control
		if b and not r.is_queued_for_deletion():
			b.grab_focus()

## What the gun does.
func _figures(id: String, v: VBoxContainer) -> void:
	var d := Weapons.def(id)
	var k := Mounts.worth(id)
	var fire := {"auto": "Automática", "semi": "Semiautomática", "burst": "Ráfaga de 3"}
	var how: String = {"pump": "Corredera", "bolt": "Cerrojo"}.get(d.get("action", ""), fire.get(d["fire"], ""))
	var cal := String(d["caliber"])
	cal = {"12": "Calibre 12", "45": ".45 ACP", "50": ".50"}.get(cal, cal if cal.begins_with(".") else cal + " mm")
	v.add_child(label("%s · %s · cargador de %d + %d" % [cal.replace(".", ",") if cal.ends_with("mm") else cal, how, Mounts.rounds(id), int(d["reserve"])], 12, Color(INK, 0.65)))
	var n: int = d.get("pellets", 1)
	for e in [["Daño", d["dmg"][0] * n, 160.0, ("%d × %d" % [n, int(d["dmg"][0])]) if n > 1 else str(int(d["dmg"][0]))],
			["A la cabeza", d["dmg"][1] * n, 300.0, ("%d × %d" % [n, int(d["dmg"][1])]) if n > 1 else str(int(d["dmg"][1]))],
			["Cadencia", d["rpm"], 1200.0, "%d dpm" % int(d["rpm"])],
			["Alcance", d["range"], 260.0, "%d m" % int(d["range"])],
			["Precisión", 0.012 / maxf(d["spread"][1], 0.001), 4.0, ""],
			["Sin apuntar", 0.018 / maxf(float(d["spread"][0]) * float(k["hip"]), 0.001), 1.6, ""],
			["Control", 1.0 / maxf(float(d["recoil"]) * float(k["recoil"]), 0.2), 1.6, ""],
			["Se oye a", k["heard"], 90.0, "%d m" % int(k["heard"])]]:
		var r := HBoxContainer.new()
		v.add_child(r)
		var a := label(e[0], 12, Color(INK, 0.8))
		a.custom_minimum_size.x = 84
		r.add_child(a)
		var b := ProgressBar.new()
		b.max_value = 1.0
		b.step = 0.001
		b.value = clampf(float(e[1]) / float(e[2]), 0.04, 1.0)
		b.show_percentage = false
		b.custom_minimum_size.y = 6
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_stylebox_override("background", _box(Color(INK, 0.12), Color.TRANSPARENT, 3, Vector4.ZERO))
		b.add_theme_stylebox_override("fill", _box(Hud.AMBER, Color.TRANSPARENT, 3, Vector4.ZERO))
		r.add_child(b)
		var o := label(e[3], 12, Hud.AMBER, Hud.FB)
		o.custom_minimum_size.x = 62
		o.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(o)

## Another map than the one there is was chosen.
func _elsewhere() -> bool:
	return Settings.v["map"] != (String(hud.game.site.get_meta("id")) if hud.game.site else "puerto") or (hud.game.site and Site.by_day(Settings.v["map"]) != hud.game.site.get_meta("day", false)) or (Settings.v["mode"] if Rules.dead_mode() and Outbreak.has(Settings.v["map"]) else "combate") != ("combate" if hud.game.undead == null else ("abierto" if hud.game.undead.free else "zombies"))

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
	var tall := 42 if hud.touch else 34
	var p := _panel()
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := label(s[2], 14, Color(INK, 0.88))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if Settings.WHAT.has(k): # (its name, and under it what it does)
		var both := VBoxContainer.new()
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		both.add_theme_constant_override("separation", 1)
		both.add_child(l)
		var w := label(Settings.WHAT[k], 11, Color(INK, 0.55))
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		both.add_child(w)
		h.add_child(both)
	else:
		h.add_child(l)
	if s[3] == null: # a switch
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = Settings.v[k]
		b.text = "Sí" if Settings.v[k] else "No"
		b.custom_minimum_size = Vector2(64, tall)
		b.toggled.connect(func(on: bool) -> void:
			b.text = "Sí" if on else "No"
			Settings.put(k, on))
		h.add_child(b)
	elif s[3][0] is Array: # a list
		var b := OptionButton.new()
		b.custom_minimum_size = Vector2(minf(size.x * (0.26 if size.x > 700 else 0.5), 330.0), tall)
		b.fit_to_longest_item = false
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 96
		b.get_popup().theme = _t
		b.get_popup().add_theme_font_size_override("font_size", roundi(14 * hud.U))
		var group := ""
		for c in s[3]:
			if k in ["primary", "secondary"] and not Weapons.ids.has(c[0]):
				continue
			if c.size() > 2 and c[2] != group:
				group = c[2]
				b.add_separator(group)
			b.add_item(c[1])
			var i := b.item_count - 1
			b.set_item_metadata(i, c[0])
			if k in ["camo", "reticle"] and not Progress.unlocked(k, c[0]):
				b.set_item_disabled(i, true)
				b.set_item_text(i, c[1] + " (bloqueado)")
			if k == "map" and not Packs.has(c[0]):
				b.set_item_text(i, c[1] + " (aparte)")
			if c[0] == Settings.v[k]:
				b.select(i)
		b.item_selected.connect(func(i: int) -> void:
			Settings.put(k, b.get_item_metadata(i))
			if k in ["quality", "primary", "secondary", "map", "mode", "hour"]:
				if k in ["primary", "secondary"]:
					_shown_gun = k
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
		sl.custom_minimum_size.y = 32 if hud.touch else 24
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
	for c in [["round", "RONDA"] if now.has("round") else ["wave", "OLEADA"], ["kills", "BAJAS"], ["headshots", "A LA CABEZA"], ["acc", "PRECISIÓN"], ["time", "TIEMPO CON VIDA"]]:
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
	var row := func(list: Array, big: int, col: Color) -> void:
		var g := HBoxContainer.new()
		g.alignment = BoxContainer.ALIGNMENT_CENTER
		g.add_theme_constant_override("separation", 26)
		v.add_child(g)
		for c: Array in list:
			var q := VBoxContainer.new()
			q.add_theme_constant_override("separation", 0)
			g.add_child(q)
			q.add_child(label(c[0], big, col, Hud.FT, true))
			q.add_child(label(c[1], 11, Color(INK, 0.65), null, true))
	row.call([["%d" % roundi(r["avg"]), "FPS de media"], ["%d" % roundi(r["low"]), "FPS en el 1 % peor"], ["%.1f ms" % r["ms"], "por imagen"]], 32, Hud.GREEN)
	row.call([["%.1f ms" % r["gpu"], "la gráfica"], ["%.1f ms" % (r["game"] + r["physics"]), "el juego (procesador)"], ["%.1f ms" % r["draw"], "preparar el dibujo"], ["%d MB" % r["vram"], "memoria de vídeo"], ["%d" % r["draws"], "dibujos"], ["%.2f M" % (r["tris"] / 1e6), "triángulos"]], 18, INK)
	var most: float = 0.01
	for c: Array in r["costs"]:
		most = maxf(most, c[1])
	if not (r["costs"] as Array).is_empty():
		v.add_child(label("Lo que se lleva cada cosa en la gráfica", 12, Color(INK, 0.65), null, true))
		var t := GridContainer.new()
		t.columns = 3
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		t.add_theme_constant_override("h_separation", 10)
		t.add_theme_constant_override("v_separation", 1)
		v.add_child(t)
		for c: Array in r["costs"]:
			t.add_child(label(c[0], 12, INK))
			var holder := Control.new()
			holder.custom_minimum_size = Vector2(150, 14)
			var bar := ColorRect.new()
			bar.color = Hud.AMBER
			bar.position = Vector2(0, 5)
			bar.size = Vector2(maxf(1.0, 150.0 * c[1] / most), 5)
			holder.add_child(bar)
			t.add_child(holder)
			t.add_child(label("%.2f ms" % c[1], 12, INK))
	v.add_child(label("%s · %s" % [RenderingServer.get_video_adapter_name(), "Ultra" if RenderingServer.get_current_rendering_method() == "forward_plus" else "Alta"], 12, Color(INK, 0.6), null, true))
	v.add_child(label(r["advice"], 14, INK, null, true))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_btn(h, "Seguir jugando", func() -> void:
		resume()
		hud.game.restart(), true, 170)
	var copy: Button
	copy = _btn(h, "Copiar informe", func() -> void:
		DisplayServer.clipboard_set(bench.report)
		copy.text = "Copiado: pégalo en el chat", false, 210)
	_btn(h, "Ajustes gráficos", func() -> void:
		_sec = "Gráficos"
		settings("pause"), false, 170)

# ---------------------------------------------------------------- the audit (scripts/audit.gd)
func audit(wait := "") -> void:
	hud.game.paused = true
	get_tree().paused = true
	var a := Audit.I
	var old := a.report == "" and FileAccess.file_exists("user://auditoria.txt")
	if old:
		a.report = FileAccess.get_file_as_string("user://auditoria.txt")
	var v := _page_new("audit", 0.86)
	v.add_child(label("AUDITORÍA", 26, INK, Hud.FT, true))
	var say := label("", 14, Color(INK, 0.8), null, true)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.custom_minimum_size.x = 620
	v.add_child(say)
	if wait != "":
		say.text = wait
		return
	var full_ := a.report != ""
	say.text = ("Registro de la última vez" if old else "Registro listo") + ": %d KB en %d líneas. Cópialo y pégalo en el chat, o guárdalo como archivo y adjúntalo." % [a.report.length() / 1024, a.report.count("\n") + 1] if full_ else "Desde que abriste el juego se anota todo: cada archivo y textura que se lee y cuántas veces, cada paso de la gráfica y del procesador. La auditoría completa añade dos paseos, un combate y lo que cuesta cada cosa por separado: unos 3 minutos sin tocar nada."
	if full_:
		var o := a.parts()
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		v.add_child(row)
		for i in o.size():
			_btn(row, "Copiar registro" if o.size() == 1 else "Copiar parte %d de %d" % [i + 1, o.size()], func() -> void:
				DisplayServer.clipboard_set(o[i])
				say.text = ("Copiado (%d KB)" % (o[i].length() / 1024) + (": pégalo en el chat." if o.size() == 1 else ", parte %d de %d: pégala en el chat y vuelve a por la siguiente." % [i + 1, o.size()])) if DisplayServer.clipboard_get().length() >= o[i].length() - 2 else "El teléfono no ha querido copiar algo tan largo: usa «Guardar como archivo» y adjúntalo al chat.", true, 230)
		_btn(v, "Guardar como archivo", func() -> void:
			var e := DisplayServer.file_dialog_show("Guardar el registro", "", "auditoria.txt", false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.txt"]), func(ok: bool, files: PackedStringArray, _i: int) -> void:
				if ok and not files.is_empty():
					var f := FileAccess.open(files[0], FileAccess.WRITE)
					if f:
						f.store_string(a.report)
						f.close()
						say.text = "Guardado."
					else:
						say.text = "No se pudo guardar (error %d). Usa «Copiar»." % FileAccess.get_open_error())
			if e != OK:
				say.text = "Este equipo no deja elegir dónde guardarlo. Usa «Copiar».", false, 230)
	_btn(v, "Hacer la auditoría completa" + (" otra vez" if full_ else ""), func() -> void:
		resume()
		a.full(), not full_, 300)
	_btn(v, "Dejar de anotar las funciones" if a.deep else "Anotar también cada función mientras juego", func() -> void:
		a.record(not a.deep)
		resume(), false, 330)
	_btn(v, "Registro de lo que llevo jugado", func() -> void:
		audit("Escribiendo el registro: puede tardar un minuto…")
		var was := a.deep
		a.record(false)
		await a.write()
		if was:
			a.record(true)
		audit(), false, 300)
	_btn(v, "Volver al juego", resume, false, 230)

func _packs(what: String) -> void:
	_note(what)
	var told := label("", 13, Hud.AMBER)
	told.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var h := HBoxContainer.new()
	_list.add_child(h)
	_btn(h, "Añadir paquetes", func() -> void:
		Packs.ask(get_tree(), func(say: String, _done: bool) -> void:
			if is_instance_valid(told):
				told.text = say), true)
	_list.add_child(told)
