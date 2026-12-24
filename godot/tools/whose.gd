extends SceneTree
## Whose time it is: which function of the game takes how much of a frame. This is the other end of the engine's own
## debugger. Start it, then the game with --remote-debug tcp://127.0.0.1:6050, and for as long as the file <go> is
## there, every function is timed; when it goes, the list is written.
##     --headless --script tools/whose.gd -- <go file> <list file> [port]

var _names := {}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var srv := TCPServer.new()
	srv.listen(int(a[2]) if a.size() > 2 else 6050, "127.0.0.1")
	while not srv.is_connection_available():
		OS.delay_msec(50)
	var link := srv.take_connection()
	var p := PacketPeerStream.new()
	p.input_buffer_max_size = 1 << 24
	p.stream_peer = link
	var on := false
	var frames := 0
	var sum := {}
	var whole := [0.0, 0.0, 0.0, 0.0]
	var steps := {} # (of the drawing: name, its ms)
	var order := []
	var drawn := 0
	while true:
		link.poll()
		if link.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		var want := FileAccess.file_exists(a[0])
		if want and not on:
			on = true
			frames = 0
			sum = {}
			whole = [0.0, 0.0, 0.0, 0.0]
			steps = {}
			order = []
			drawn = 0
			p.put_var(["profiler:servers", 1, [true, [512, false]]])
			p.put_var(["profiler:visual", 1, [true, []]])
		var got := 0
		while p.get_available_packet_count() > 0:
			var m: Variant = p.get_var()
			got += 1
			if not m is Array or m.size() < 3:
				continue
			var d: Array = m[2] if m[2] is Array else []
			match String(m[0]):
				"debug_enter":
					p.put_var(["continue", m[1], []])
				"servers:function_signature":
					_names[int(d[1])] = String(d[0])
				"visual:profile_frame":
					drawn += 1
					var last := 0.0
					var name := ""
					for j in range(2, d.size(), 3): # (each says when it began: it lasts until the next)
						if name != "":
							if not steps.has(name):
								steps[name] = 0.0
								order.append(name)
							steps[name] += float(d[j + 1]) - last
						name = String(d[j]).strip_edges()
						last = float(d[j + 1])
				"servers:profile_frame", "servers:profile_total":
					if m[0] == "servers:profile_total" or not on:
						continue
					frames += 1
					for i in 4:
						whole[i] += float(d[1 + i])
					var k := 6
					var n := int(d[k])
					k += 1
					for i in n: # (the engine's own parts: name, how many values, then name and time)
						var many := int(d[k + 1])
						k += 2 + many
					n = int(d[k])
					k += 1
					for i in n / 5:
						var s: Array = sum.get_or_add(int(d[k]), [0, 0.0, 0.0])
						s[0] += int(d[k + 1])
						s[1] += float(d[k + 2])
						s[2] += float(d[k + 3])
						k += 5
		if on and not want:
			on = false
			p.put_var(["profiler:servers", 1, [false, []]])
			p.put_var(["profiler:visual", 1, [false, []]])
			var rows := []
			for id: int in sum:
				rows.append([sum[id][1] / frames * 1000.0, sum[id][2] / frames * 1000.0, float(sum[id][0]) / frames, _names.get(id, str(id))])
			rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var o := "%d frames · ms a frame: whole %.2f, game %.2f, physics %.2f (of it, the engine %.2f)\n%8s %8s %8s  function\n" % [frames, whole[0] / frames * 1000.0, whole[1] / frames * 1000.0, whole[2] / frames * 1000.0, whole[3] / frames * 1000.0, "own", "with all", "calls"]
			for r: Array in rows:
				if r[1] > 0.02:
					o += "%8.3f %8.3f %8.1f  %s\n" % r
			o += "drawing, on the processor (%d frames):\n" % drawn
			for n: String in order:
				if steps[n] / drawn > 0.01:
					o += "%8.3f  %s\n" % [steps[n] / drawn, n]
			var f := FileAccess.open(a[1], FileAccess.WRITE)
			f.store_string(o)
			f.close()
		if got == 0:
			OS.delay_msec(2)
	quit()
