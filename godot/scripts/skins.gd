class_name Skins
extends RefCounted
## The pictures of the guns, of the people and of what they carry. A gun in another finish had those of its own on the card
## too, that nobody saw (sixty megabytes), and so had the one at the belt until it was drawn. A model comes with stand-ins
## in their place; the pictures themselves are read, whole, on another thread, once somebody wears them, and till then (a
## fifth of a second) it has a smaller copy of each, from the same file.

const FIRST := 512 # texels a side of that copy

static var _real := {} # path -> the picture, for as long as anybody has it (a WeakRef)
static var _due := {} # material (its id) -> {by what name: path}, of those that wait for theirs
static var _on := {} # material (its id) -> the ids of the things that wear it
static var _going := {} # path -> the task that reads it
static var _come := {} # path -> what it has read
static var _lock := Mutex.new()
static var _ticks := false

## A model whose pictures are only names.
static func model(path: String) -> PackedScene:
	var held := stand(path)
	var m: PackedScene = load(path)
	held.clear()
	return m

## Stand-ins for the pictures of a model about to be loaded (to be kept until it is).
static func stand(path: String) -> Array:
	var held := []
	if not Trail.has("armas") or ResourceLoader.has_cached(path):
		return held
	for d in ResourceLoader.get_dependencies(path):
		var p := d.get_slice("::", 2) if d.contains("::") else d
		if p.get_extension() in ["webp", "png", "jpg"] and not ResourceLoader.has_cached(p):
			var t := PlaceholderTexture2D.new()
			t.take_over_path(p)
			held.append(t)
	return held

## The name alone of a picture.
static func named(path: String) -> Texture2D:
	if not Trail.has("armas") or ResourceLoader.has_cached(path):
		return load(path)
	var t := PlaceholderTexture2D.new()
	t.take_over_path(path)
	return t

## A picture on a material, or the promise of it.
static func put(m: Material, name: String, t: Texture2D) -> void:
	if not t is PlaceholderTexture2D or t.resource_path == "":
		_give(m, name, t)
		return
	var p := t.resource_path
	var r: Texture2D = _real[p].get_ref() if _real.has(p) else null
	if r:
		_give(m, name, r)
		return
	_give(m, name, _few(p))
	var id := m.get_instance_id()
	if not _due.has(id):
		_due[id] = {}
	_due[id][name] = p
	if not _ticks:
		_ticks = true
		(Engine.get_main_loop() as SceneTree).process_frame.connect(_tick)

static func _give(m: Material, name: String, t: Texture2D) -> void:
	if m is ShaderMaterial:
		m.set_shader_parameter(name, t)
	else:
		m.set(name, t)

## Who puts it on (looks.gd _swap).
static func worn(m: Material, by: Node3D) -> void:
	var id := m.get_instance_id()
	if _due.has(id):
		if not _on.has(id):
			_on[id] = PackedInt64Array()
		var l: PackedInt64Array = _on[id]
		if not l.has(by.get_instance_id()):
			l.append(by.get_instance_id())
			_on[id] = l

static var _small := {} # path -> the smaller copy, while somebody waits
static func _few(p: String) -> Texture2D:
	var r: Texture2D = _small[p].get_ref() if _small.has(p) else null
	if r == null:
		r = _at_most(Strips.file_of(p))
		if r == null: # (one kept in another way: as it is, now)
			r = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		_small[p] = weakref(r)
	return r

## A picture of no more than FIRST texels a side (null: the file is kept in another way).
static func _at_most(file: String) -> Texture2D:
	var f := FileAccess.open(file, FileAccess.READ) if file != "" else null
	if f == null or f.get_length() < 140:
		return null
	f.seek(60 + 20)
	var long := maxi(f.get_32(), f.get_32())
	f.close()
	var cut := 1
	while long > FIRST * cut and cut < 64:
		cut *= 2
	var o := Strips.read(file, cut)
	return o["parts"][0][0] if o and o["parts"].size() == 1 else null

## A gun at the belt: until it is shown, or about to be, its pictures can wait.
static var _belts := {}
static func belt(holder: Node3D) -> void:
	_belts[holder.get_instance_id()] = true

static func _at_belt(g: Node, soon: Node) -> bool:
	for i: int in _belts:
		var b := instance_from_id(i) as Node3D
		if b and b != soon and not b.visible and b.is_ancestor_of(g):
			return true
	return false

## Whether somebody wears it now (one who is gone has become a part of something else: meld.gd).
static func _worn(id: int, soon: Node) -> bool:
	var m: Material = instance_from_id(id) as Material
	for i in _on.get(id, PackedInt64Array()):
		var g := instance_from_id(i) as MeshInstance3D
		if g == null:
			return true
		for k in g.get_surface_override_material_count():
			if g.get_active_material(k) == m:
				if not _at_belt(g, soon):
					return true
				break
	return false

static func _tick() -> void:
	if not _going.is_empty():
		_take_in()
	if not _due.is_empty() and Engine.get_process_frames() % 3 == 0:
		ask()

## Those that are worn, and those of what is about to be shown, begin to be read.
static func ask(soon: Node = null) -> void:
	for i: int in _belts.keys():
		if not is_instance_id_valid(i):
			_belts.erase(i)
	for id: int in _due.keys():
		if not is_instance_id_valid(id):
			_due.erase(id)
			_on.erase(id)
			continue
		if not _worn(id, soon):
			continue
		for name: String in _due[id]:
			var p: String = _due[id][name]
			if not _going.has(p):
				_going[p] = WorkerThreadPool.add_task(_read.bind(p), true, "skins")

static func _read(p: String) -> void:
	var o := Strips.read(Strips.file_of(p)) if Strips.wanted() else {}
	if o.is_empty():
		var t: Texture2D = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		o = {"size": t.get_size(), "parts": [[t]]} if t else {}
	_lock.lock()
	_come[p] = o
	_lock.unlock()

static func _take_in() -> void:
	_lock.lock()
	var got := _come
	_come = {}
	_lock.unlock()
	for p: String in got:
		WorkerThreadPool.wait_for_task_completion(_going[p])
		_going.erase(p)
		var t := Strips.join(got[p])
		_small.erase(p)
		if Audit.on and t:
			Audit.called[t.get_instance_id()] = p
		_real[p] = weakref(t)
		for id: int in _due.keys():
			var m := instance_from_id(id) as Material
			if m == null:
				continue
			for name: String in (_due[id] as Dictionary).keys():
				if _due[id][name] == p:
					if t:
						_give(m, name, t)
					_due[id].erase(name)
			if _due[id].is_empty():
				_due.erase(id)
				_on.erase(id)

## Waits until all that is worn has its own (behind the curtain: boot.gd).
static func settle(frame: Callable) -> void:
	ask()
	while not _going.is_empty():
		await frame.call()
		_take_in()
