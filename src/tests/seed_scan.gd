extends SceneTree
## Finds interesting starting seeds: godot --headless --script src/tests/seed_scan.gd -- FROM COUNT
func _init() -> void: process_frame.connect(go, CONNECT_ONE_SHOT)
func go() -> void:
	var reg: Node = root.get_node("Reg")
	var a := OS.get_cmdline_user_args()
	for s in range(int(a[0]), int(a[0]) + int(a[1])):
		var g: RefCounted = load("res://src/world/generator.gd").new(s, reg.worldgen)
		var sp: Vector3i = g.find_spawn()
		var seen := {}
		var top := 0
		for r in range(0, 200, 16):
			for k in maxi(1, r / 12):
				var an := TAU * k / maxi(1, r / 12)
				var c: int = g.column(sp.x + int(cos(an) * r), sp.z + int(sin(an) * r))
				seen.get_or_add(reg.biomes[(c >> 8) & 255].id, r)
				top = maxi(top, c & 255)
		var out := {"seed": s, "spawn": reg.biomes[g.biome_at(sp.x, sp.z)].id, "n": seen.size(), "top": top, "biomes": seen}
		for k in ["village", "surface", "sky"]:
			var l: Dictionary = g.locate(k, sp.x, sp.z)
			if not l.is_empty(): out[k] = [l.kind if k != "village" else l.style, int(Vector2(l.x - sp.x, l.z - sp.z).length())]
		print("SEED ", JSON.stringify(out))
	quit()
