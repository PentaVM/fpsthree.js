class_name Trail
extends RefCounted
## A start that does not come to its end puts itself right. Three pieces ask of the card's driver what the engine by itself
## does not, and a phone's may not stand one of them: the maps' own light (own_light.gd), pictures sent up in pieces
## (strips.gd) and those of guns and people read apart (skins.gd). The audit (audit.gd) is watched as they are. How far a start has come is written down as it goes, and
## Android (11 on) keeps an account of what took a game down: by both, the next start knows which it was and does without
## that one alone. Nothing of it is shown.

const PATH := "user://camino.json"
const BUILD := 9 # (one more with each one given out: what went before is judged anew)
const PIECES := ["luz", "tiras", "armas", "auditoria"] # (the likeliest first)

static var out := [] # those put aside
static var why := ""
static var _seen := 0
static var _late := "" # what was put into this one alone, over one that opened: the first to be suspected
static var _going := false
static var _step := ""

static func begin() -> void:
	if _going or not OS.has_feature("mobile") and not OS.get_cmdline_user_args().has("--trail"):
		return
	_going = true
	var d: Variant = Settings.read_json(PATH)
	var was: Dictionary = d if d is Dictionary else {}
	var same := int(was.get("build", 0)) == BUILD
	_seen = int(was.get("seen", 0))
	var after: bool = int(was.get("build", 0)) == 8 and was.get("done", false) # (0.7.1 opened here: what it does without stays so)
	_late = "auditoria" if after else (was.get("late", "") if same else "")
	if same or after:
		out = was.get("out", [])
		why = was.get("why", "")
	var falls := _falls()
	var late := falls.filter(func(f: Dictionary) -> bool: return f["when"] > _seen)
	for f: Dictionary in late:
		_seen = maxi(_seen, f["when"])
	var bad := late.filter(func(f: Dictionary) -> bool: return f["why"] == 5)
	if same and not was.get("done", true):
		if bad.is_empty() and not late.is_empty(): # (it was closed, not taken down)
			return
		_blame(String(was.get("at", "")), bad)
	elif not same and not after and (not bad.is_empty() or falls.is_empty()): # (one before this, that did not write down how far it came)
		_blame("", bad)

static func has(piece: String) -> bool:
	return not piece in out

static func at(step: String) -> void:
	_step = step
	if _going:
		_write(step, false)

## What is asked of the card by one of the pieces, while the game starts.
static func during(piece: String, does: Callable) -> Variant:
	var was := _step
	if was != "":
		at(piece)
	var r: Variant = does.call()
	if was != "":
		at(was)
	return r

static func done() -> void:
	_step = ""
	if _going:
		_write("listo", true)

static func _write(step: String, whole: bool) -> void:
	Settings.write_json(PATH, {"build": BUILD, "out": out, "why": why, "seen": _seen, "late": _late, "at": step, "done": whole})

static func _blame(step: String, bad: Array) -> void:
	var calls := calls_of(bad[0]["trace"]) if not bad.is_empty() else ""
	var who := step if step in PIECES else ""
	if _late != "" and not _late in out:
		who = _late
	elif calls.contains("llvm"): # (while it made a program)
		who = "luz"
	elif who == "" and calls.contains("adreno"): # (while it was told what to do)
		who = "tiras"
	if who == "" or who in out:
		var left := PIECES.filter(func(p: String) -> bool: return not p in out)
		who = left[0] if not left.is_empty() else ""
	if step == "" and _late == "" and not calls.contains("llvm"): # (of one that wrote nothing down there is no being sure: the two likeliest)
		out = ["luz", "tiras"]
	elif who != "":
		out.append(who)
	why = "%s | %s" % [step, calls.left(1500)]
	if DirAccess.dir_exists_absolute("user://vulkan"): # (what it kept of its programs may be half of them)
		for f in DirAccess.get_files_at("user://vulkan"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://vulkan/" + f))

static func _java(o: Variant, what: String, with := []) -> Variant:
	return o.callv(what, with) if o is Object else null

## How the last ones ended, the newest first.
static func _falls() -> Array:
	var o := []
	if not Engine.has_singleton("AndroidRuntime"):
		return o
	var c: Variant = _java(Engine.get_singleton("AndroidRuntime"), "getApplicationContext")
	var l: Variant = _java(_java(c, "getSystemService", ["activity"]), "getHistoricalProcessExitReasons", [_java(c, "getPackageName"), 0, 6])
	var all: Variant = _java(l, "toArray") # (its "get" would be the engine's own)
	for e: Variant in (all if all is Array else []):
		var r: Variant = _java(e, "getReason")
		var when: Variant = _java(e, "getTimestamp")
		var f := {"why": int(r) if r != null else 0, "when": int(when) if when != null else 0, "trace": PackedByteArray()}
		if f["why"] == 5:
			var s: Variant = _java(e, "getTraceInputStream")
			var b: Variant = _java(s, "readAllBytes")
			if b is PackedByteArray:
				f["trace"] = b
			_java(s, "close")
		o.append(f)
	return o

## The signal and the calls of the thread that fell (AOSP's tombstone.proto).
static func calls_of(b: PackedByteArray) -> String:
	var t := _fields(b)
	var o := PackedStringArray([_text(_fields(_one(t, 10)), 2)])
	for e: Variant in t.get(16, []):
		var q := _fields(e)
		if _one(q, 1) != _one(t, 6):
			continue
		var th := _fields(_one(q, 2))
		o.append(_text(th, 2))
		for r: Variant in (th.get(4, []) as Array).slice(0, 24):
			var f := _fields(r)
			var pc: Variant = _one(f, 1)
			o.append("%s:%x" % [_text(f, 6).get_file(), pc if pc is int else 0])
	return " ".join(o).to_lower()

## A message of that kind: number of each field -> all it has there (a number, or bytes).
static func _fields(b: Variant) -> Dictionary:
	var o := {}
	if not b is PackedByteArray:
		return o
	var p := b as PackedByteArray
	var i := [0]
	while i[0] < p.size():
		var k := _varint(p, i)
		var v: Variant = null
		match k & 7:
			0:
				v = _varint(p, i)
			1:
				i[0] += 8
			2:
				var n := _varint(p, i)
				if n < 0 or i[0] + n > p.size():
					return o
				v = p.slice(i[0], i[0] + n)
				i[0] += n
			5:
				i[0] += 4
			_:
				return o
		(o.get_or_add(k >> 3, []) as Array).append(v)
	return o

static func _varint(p: PackedByteArray, i: Array) -> int:
	var v := 0
	var s := 0
	while i[0] < p.size() and s < 64:
		var c := p[i[0]]
		i[0] += 1
		v |= (c & 127) << s
		s += 7
		if c < 128:
			break
	return v

static func _one(f: Dictionary, k: int) -> Variant:
	return f[k][-1] if f.has(k) else null

static func _text(f: Dictionary, k: int) -> String:
	var v: Variant = _one(f, k)
	return (v as PackedByteArray).get_string_from_utf8() if v is PackedByteArray else ""
