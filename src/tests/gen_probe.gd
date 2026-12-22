extends SceneTree
## Generation smoke / timing probe: godot --headless --script src/tests/gen_probe.gd
func _init() -> void: process_frame.connect(go, CONNECT_ONE_SHOT)
func go() -> void:
	var reg: Node = root.get_node("Reg")
	print("blocks ", reg.blocks.size(), " layers ", reg.tile_order.size(), " missing ", reg.missing_textures)
	var t := Time.get_ticks_usec()
	var g: RefCounted = load("res://src/world/generator.gd").new(20240, reg.worldgen)
	print("init ms ", (Time.get_ticks_usec() - t) / 1000)
	print("spawn ", g.find_spawn())
	var used := {}
	t = Time.get_ticks_usec()
	var n := 0
	for i in 64:
		var r: Dictionary = g.generate((i * 37) % 101 - 50, (i * 53) % 97 - 48)
		n += 1
		for b in r.biomes: used[b] = true
	print("ms/chunk ", (Time.get_ticks_usec() - t) / 1000.0 / n, " biomes ", used.size())
	var hist := {}
	for z in range(-3000, 3000, 40):
		for x in range(-3000, 3000, 40):
			var b: int = g.biome_at(x, z)
			hist[b] = hist.get(b, 0) + 1
	var l := []
	for b in hist: l.append("%s %d" % [reg.biomes[b].id, hist[b]])
	print(hist.size(), " ", l)
	var kinds := {}
	for z in range(-24, 24):
		for x in range(-24, 24):
			for f in [g.landmark_in(x, z), g.under_in(x, z), g.sky_in(x, z), g.village_in(x, z)]:
				if not f.is_empty(): kinds[f.kind + (f.style if f.kind == "village" else "")] = kinds.get(f.kind + (f.style if f.kind == "village" else ""), 0) + 1
	print(kinds.size(), " ", kinds)
	quit()
