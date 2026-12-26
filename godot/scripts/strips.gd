class_name Strips
extends Texture2DRD
## A large picture sent to the card in pieces. For one that is kept compressed the engine makes room, before sending it,
## for four times what it takes (rendering_device.cpp: a row of texels for each, where there is one for every four), in as
## many places at once as the phone has cores, and never gives that room back: eight times 128 megabytes, for pictures of
## 21. So it is cut in strips of at most eight megabytes of that room, each sent by itself, and the card puts them together:
## the same bytes, and what is left over at the end is a tenth. (the engine's own formats: .ctex, .ctexarray)

const SIDE := 1024 # one no larger goes whole, and so do the smaller copies of a larger one
const ROOM := 1 << 21 # texels in a strip
const KTX: PackedByteArray = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]
const AT := 36 # (where a file's first picture begins)
const SEEN_AS := { # (what is kept as colour is read both ways)
	RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK: RenderingDevice.DATA_FORMAT_ASTC_4x4_SRGB_BLOCK,
	RenderingDevice.DATA_FORMAT_BC7_UNORM_BLOCK: RenderingDevice.DATA_FORMAT_BC7_SRGB_BLOCK,
	RenderingDevice.DATA_FORMAT_ETC2_R8G8B8A8_UNORM_BLOCK: RenderingDevice.DATA_FORMAT_ETC2_R8G8B8A8_SRGB_BLOCK,
	RenderingDevice.DATA_FORMAT_ETC2_R8G8B8_UNORM_BLOCK: RenderingDevice.DATA_FORMAT_ETC2_R8G8B8_SRGB_BLOCK,
	RenderingDevice.DATA_FORMAT_BC3_UNORM_BLOCK: RenderingDevice.DATA_FORMAT_BC3_SRGB_BLOCK}

class Layers:
	extends Texture2DArrayRD
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			var r := texture_rd_rid
			texture_rd_rid = RID()
			Strips._let_go(r)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		var r := texture_rd_rid
		texture_rd_rid = RID()
		_let_go(r)

static func _let_go(r: RID) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd and r.is_valid():
		RenderingServer.call_on_render_thread(rd.free_rid.bind(r))

static func wanted() -> bool:
	if _stands < 0:
		var rd := RenderingServer.get_rendering_device()
		var can := RenderingServer.get_current_rendering_method() == "mobile" and rd != null
		if can and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
			can = rd.texture_is_format_supported_for_usage(THIRD, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT)
		_stands = int(can)
	return _stands == 1 and Trail.has("tiras")

## An ASTC picture is made to be seen in a third way that nobody uses. The engine leaves in each one it makes, with the way
## it is first seen, the place of something of its own that is gone the moment it is made (texture_create: `decode_mode`),
## and gives that to the card's driver when it is to be seen again in that same way: whatever is there by then. That took
## the game down at its start. Seen first in this way it leaves nothing, and in both of the others it is seen anew.
const THIRD := RenderingDevice.DATA_FORMAT_ASTC_4x4_SFLOAT_BLOCK
static var _stands := -1

## What the engine keeps of a picture of the project, where that is (its .import says).
static func file_of(path: String) -> String:
	var c := ConfigFile.new()
	return c.get_value("remap", "path", "") if c.load(path + ".import") == OK else ""

## A picture of 1/cut of the size of that in the file, from the copies of it that the file has: only they are read. In
## pieces if it is large, for `join` (from any thread); empty if it is kept in another way.
static func read(file: String, cut := 1, at := AT) -> Dictionary:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() < at + 104:
		return {}
	f.seek(at)
	var h := f.get_buffer(104) # (how it is kept, its size, its copies, its format, how long; the KTX2 file's own 80 from 24)
	if h.decode_u32(0) != 3 or h.slice(24, 36) != KTX:
		return {}
	var K := at + 24
	var all := h.decode_u32(64)
	var skip := 0
	while 1 << skip < cut:
		skip += 1
	if all - skip < 1:
		return {}
	var index := f.get_buffer(all * 24)
	var packed := h.decode_u32(68)
	var long := h.decode_u32(76)
	f.seek(K + h.decode_u32(72))
	var about := f.get_buffer(long)
	var side := Vector2i(h.decode_u32(44), h.decode_u32(48))
	var o := {"size": Vector2i(maxi(1, side.x >> skip), maxi(1, side.y >> skip)), "levels": all - skip, "parts": []}
	# from which copy on they go together
	var whole := skip
	if wanted() and packed in [0, 2]:
		while maxi(side.x, side.y) >> whole > SIDE and whole < all - 1:
			whole += 1
	var rest: Array[PackedByteArray] = []
	var longs: PackedInt64Array = []
	for i in range(whole, all):
		f.seek(K + index.decode_u64(i * 24))
		rest.append(f.get_buffer(index.decode_u64(i * 24 + 8)))
		longs.append(index.decode_u64(i * 24 + 16))
	var t := _picture(h, about, packed, side.x >> whole, side.y >> whole, rest, longs)
	if t == null:
		return {}
	o["parts"].append([t, all - whole, whole - skip, 0])
	for l in range(skip, whole):
		f.seek(K + index.decode_u64(l * 24))
		var b := f.get_buffer(index.decode_u64(l * 24 + 8))
		if packed == 2:
			b = b.decompress(index.decode_u64(l * 24 + 16), FileAccess.COMPRESSION_ZSTD)
		var w := side.x >> l
		var high := side.y >> l
		var row := (w + 3) / 4 * 16 # (sixteen texels in sixteen bytes, whatever is in them)
		if b.size() != row * ((high + 3) / 4):
			return {}
		var step := maxi(4, ROOM / w & ~3)
		for y in range(0, high, step):
			var much := mini(step, high - y)
			var s := b.slice(y / 4 * row, (y + much + 3) / 4 * row)
			t = _picture(h, about, 0, w, much, [s], [s.size()])
			if t == null:
				return {}
			o["parts"].append([t, 1, l - skip, y])
	return o

## The engine reads its own kind of file, from memory: these copies of a picture, or a part of one.
static func _picture(h: PackedByteArray, about: PackedByteArray, packed: int, w: int, high: int, copies: Array[PackedByteArray], longs: PackedInt64Array) -> Texture2D:
	w = maxi(1, w)
	high = maxi(1, high)
	var n := copies.size()
	# what goes before it in a PortableCompressedTexture2D: kept as Basis Universal, its format, its copies, its size
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u16(0, PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL)
	out.encode_u32(4, h.decode_u32(12))
	out.encode_u32(8, n)
	out.encode_u32(12, w)
	out.encode_u32(16, high)
	out.append_array(h.slice(20, 104))
	var O := 24 # (where the KTX2 file begins now)
	out.encode_u32(O + 20, w)
	out.encode_u32(O + 24, high)
	out.encode_u32(O + 40, n)
	out.encode_u32(O + 44, packed)
	out.encode_u32(O + 48, 80 + n * 24)
	out.encode_u32(O + 52, about.size())
	out.encode_u32(O + 56, 0) # (of what is said of it in words, nothing)
	out.encode_u32(O + 60, 0)
	var index := out.size()
	out.resize(index + n * 24)
	out.append_array(about)
	while packed == 0 and (out.size() - O) % 16 != 0:
		out.append(0)
	for i in range(n - 1, -1, -1): # (the smallest first, as they are in the file)
		out.encode_u64(index + i * 24, out.size() - O)
		out.encode_u64(index + i * 24 + 8, copies[i].size())
		out.encode_u64(index + i * 24 + 16, longs[i])
		out.append_array(copies[i])
	var t := PortableCompressedTexture2D.new()
	t.set("_data", out)
	return t if t.get_width() == w and t.get_height() == high else null

## The pieces made one (on the game's own thread).
static func join(p: Dictionary) -> Texture2D:
	if p.is_empty():
		return null
	if p["parts"].size() == 1:
		return p["parts"][0][0]
	var rid := _room(p, 0)
	if not rid.is_valid():
		return null
	_lay(p, rid, 0)
	var t := Strips.new()
	t.texture_rd_rid = rid
	return t

## How many megabytes the card is to move to make it one.
static func weight(p: Dictionary) -> float:
	return p["size"].x * p["size"].y * 4.0 / 3.0 / 1048576.0 if not p.is_empty() and p["parts"].size() > 1 else 0.0

static func _room(p: Dictionary, layers: int) -> RID:
	var rd := RenderingServer.get_rendering_device()
	var like := rd.texture_get_format(RenderingServer.texture_get_rd_texture((p["parts"][0][0] as Texture2D).get_rid()))
	var f := RDTextureFormat.new()
	f.format = SEEN_AS.get(like.format, like.format) # (made as colour it is seen both ways; made as data, as data alone)
	f.width = p["size"].x
	f.height = p["size"].y
	f.mipmaps = p["levels"]
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	if layers > 0:
		f.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
		f.array_layers = layers
	if SEEN_AS.has(like.format):
		f.add_shareable_format(like.format)
		f.add_shareable_format(SEEN_AS[like.format])
	var first := RDTextureView.new()
	if like.format == RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK:
		f.add_shareable_format(THIRD)
		first.format_override = THIRD
	return rd.texture_create(f, first)

static func _lay(p: Dictionary, on: RID, layer: int) -> void:
	var rd := RenderingServer.get_rendering_device()
	for q: Array in p["parts"]:
		var t: Texture2D = q[0]
		var from := RenderingServer.texture_get_rd_texture(t.get_rid())
		for m: int in q[1]:
			rd.texture_copy(from, on, Vector3.ZERO, Vector3(0, q[3], 0), Vector3(maxi(1, t.get_width() >> m), maxi(1, t.get_height() >> m), 1), m, q[2] + m, 0, layer)

## A pile of pictures of the project (a .ctexarray), six at a time on all threads; as the engine loads it, if it cannot be.
static func layers(path: String) -> Texture:
	return Trail.during("tiras", _layers.bind(path))

static func _layers(path: String) -> Texture:
	var file := file_of(path) if wanted() else ""
	var f := FileAccess.open(file, FileAccess.READ) if file != "" else null
	if f == null or f.get_buffer(4) != "GSTL".to_ascii_buffer():
		return load(path)
	f.seek(8)
	var n := f.get_32()
	var ats: PackedInt64Array = []
	var at := AT
	for i in n:
		ats.append(at)
		f.seek(at + 16)
		at += 20 + f.get_32()
	var rid := RID()
	for from in range(0, n, 6):
		var got := []
		got.resize(mini(6, n - from))
		var all := WorkerThreadPool.add_group_task(func(i: int) -> void: got[i] = read(file, 1, ats[from + i]), got.size(), -1, true, "strips")
		WorkerThreadPool.wait_for_group_task_completion(all)
		for i in got.size():
			if (got[i] as Dictionary).is_empty():
				_let_go(rid)
				return load(path)
			if not rid.is_valid():
				rid = _room(got[i], n)
			_lay(got[i], rid, from + i)
	var t := Layers.new()
	t.texture_rd_rid = rid
	return t
