class_name WorldGeneratorV1
extends RefCounted
## First-generation terrain, kept unchanged so worlds created with it keep matching seams.
## Deterministic terrain. Every value depends only on (seed, worldgen config,
## coordinates), never on call order, so chunks can be produced on any thread.

const VERSION := 1
const SEA := 48
enum Biome { PLAINS, FOREST, MOUNTAINS, DESERT, SNOW, SWAMP, OCEAN, RIVER, BEACH }
const BIOME_KEYS := ["plains", "forest", "mountains", "desert", "snow", "swamp", "ocean", "river", "beach"]
const BIOME_NAMES := ["평원", "숲", "산악", "사막", "설원", "늪", "바다", "강", "해변"]
const REGION := 10                    # structure grid size in chunks

var seed_: int
var flat := false
var cfg: Dictionary
var n_cont := FastNoiseLite.new()
var n_hill := FastNoiseLite.new()
var n_mount := FastNoiseLite.new()
var n_temp := FastNoiseLite.new()
var n_humid := FastNoiseLite.new()
var n_river := FastNoiseLite.new()
var n_cave_a := FastNoiseLite.new()
var n_cave_b := FastNoiseLite.new()
var n_cavern := FastNoiseLite.new()
var ids := {}
var ores: Array = []
var tree_mul := 1.0
var cave_mul := 1.0
var height_mul := 1.0

func _init(world_seed: int, config: Dictionary, world_type := "normal") -> void:
	seed_ = world_seed
	cfg = config
	flat = world_type == "flat"
	tree_mul = float(cfg.get("trees", 1.0))
	cave_mul = float(cfg.get("caves", 1.0))
	height_mul = float(cfg.get("height", 1.0))
	_noise(n_cont, 1, 0.0016, 4)
	_noise(n_hill, 2, 0.011, 3)
	_noise(n_mount, 3, 0.0065, 4, FastNoiseLite.FRACTAL_RIDGED)
	_noise(n_temp, 4, 0.0021, 2)
	_noise(n_humid, 5, 0.0025, 2)
	_noise(n_river, 6, 0.0022, 2)
	_noise(n_cave_a, 7, 0.021, 1)
	_noise(n_cave_b, 8, 0.021, 1)
	_noise(n_cavern, 9, 0.014, 2)
	for b in Reg.block_ids: ids[b] = Reg.block_ids[b]
	for o: Dictionary in cfg.get("ores", []):
		if ids.has(o.get("block", "")): ores.append(o)

func _noise(n: FastNoiseLite, salt: int, freq: float, oct: int, fractal := FastNoiseLite.FRACTAL_FBM) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = hash2(seed_, salt * 7919, 13) & 0x7FFFFFFF
	n.frequency = freq
	n.fractal_type = fractal if oct > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = oct

static func hash2(a: int, b: int, c: int) -> int:
	var h := (a * 0x9E3779B1) ^ (b * 0x85EBCA77) ^ (c * 0xC2B2AE3D)
	h = (h ^ ((h >> 15) & 0x1FFFFFFFFFFFF)) * 0x2C1B3C6D
	h = (h ^ ((h >> 12) & 0xFFFFFFFFFFFFF)) * 0x297A2D39
	return (h ^ ((h >> 15) & 0x1FFFFFFFFFFFF)) & 0x7FFFFFFF
func rnd(x: int, z: int, salt: int) -> int: return hash2(x * 31 + seed_, z, salt)

## Packed result: height | biome << 8
func column(x: int, z: int) -> int:
	if flat: return 50
	var c := n_cont.get_noise_2d(x, z) * 1.9 + 0.18
	var hill := n_hill.get_noise_2d(x, z)
	var t := n_temp.get_noise_2d(x, z) * 1.8
	var w := n_humid.get_noise_2d(x, z) * 1.8
	var h: float
	if c < -0.12: h = SEA - 5.0 - minf(1.0, (-0.12 - c) * 1.6) * 22.0 + hill * 3.0
	elif c < 0.06: h = lerpf(SEA - 5.0, SEA + 3.0, smoothstep(-0.12, 0.06, c)) + hill * 1.5
	else: h = SEA + 3.0 + minf(1.0, (c - 0.06) * 1.3) * 9.0 + hill * 5.0 * height_mul
	var m := smoothstep(0.12, 0.55, n_mount.get_noise_2d(x * 0.45, z * 0.45) * 0.9 + c * 0.35 - 0.08)
	if c > 0.06 and m > 0.0: h += m * (18.0 + 30.0 * absf(n_mount.get_noise_2d(x, z))) * height_mul * smoothstep(0.06, 0.25, c)
	var biome := Biome.PLAINS
	if t > 0.38 and w < 0.15: biome = Biome.DESERT
	elif t < -0.42: biome = Biome.SNOW
	elif w > 0.42 and m < 0.1: biome = Biome.SWAMP
	elif w > 0.02: biome = Biome.FOREST
	if m > 0.42: biome = Biome.MOUNTAINS
	if biome == Biome.SWAMP and c > 0.06: h = lerpf(h, SEA + 0.6 + hill * 2.0, 0.85)
	var r := absf(n_river.get_noise_2d(x, z))
	if c > -0.05 and r < 0.045 and m < 0.6:
		var k := smoothstep(0.045, 0.012, r)
		if h > SEA - 4: h = lerpf(h, SEA - 4.0, k)
		if h < SEA: biome = Biome.RIVER
	if c < -0.03 and h < SEA: biome = Biome.OCEAN
	elif biome != Biome.RIVER and biome != Biome.SWAMP and h >= SEA - 1 and h < SEA + 2.2 and c < 0.09: biome = Biome.BEACH
	return clampi(int(h), 6, Chunk.H - 14) | (biome << 8)

func height(x: int, z: int) -> int: return column(x, z) & 255
func biome_at(x: int, z: int) -> int: return column(x, z) >> 8

## Fills a chunk. Returns {blocks, max_y, spawns}.
func generate(cx: int, cz: int) -> Dictionary:
	var b := PackedInt32Array()
	b.resize(Chunk.SIZE)
	var ox := cx * 16
	var oz := cz * 16
	var spawns := []
	if flat:
		for c in 256:
			b[c] = ids.bedrock
			for y in range(1, 47): b[(y << 8) | c] = ids.stone
			for y in range(47, 50): b[(y << 8) | c] = ids.dirt
			b[(50 << 8) | c] = ids.grass
		_structures(b, cx, cz, spawns)
		return {"blocks": b, "max_y": _max_y(b), "spawns": spawns, "biomes": biome_map(cx, cz)}
	var cols := PackedInt32Array()
	cols.resize(256)
	var stone: int = ids.stone
	var deep: int = ids.deepstone
	var voidr: int = ids.voidrock
	var water: int = ids.water
	var lava: int = ids.lava
	for z in 16:
		for x in 16:
			var wx := ox + x
			var wz := oz + z
			var cb := column(wx, wz)
			var c := (z << 4) | x
			cols[c] = cb
			var h := cb & 255
			var biome := cb >> 8
			var rv := rnd(wx, wz, 1)
			var top: int = ids.grass
			var fill: int = ids.dirt
			match biome:
				Biome.DESERT: top = ids.sand; fill = ids.sand
				Biome.BEACH: top = ids.sand; fill = ids.sand
				Biome.OCEAN: top = ids.sand if h > SEA - 12 else ids.gravel; fill = top
				Biome.RIVER: top = ids.clay if rv % 9 == 0 else ids.sand; fill = ids.dirt
				Biome.SNOW: top = ids.snow_grass
				Biome.SWAMP: top = ids.mud if h < SEA or rv % 5 == 0 else ids.grass; fill = ids.mud
				Biome.MOUNTAINS:
					if h > 86: top = ids.snow; fill = ids.snow
					elif h > 72 + rv % 4: top = stone; fill = stone
			if h < SEA and top == ids.grass: top = ids.dirt
			if h < SEA and top == ids.snow_grass: top = ids.dirt
			var d1 := 26 + rv % 3
			var d2 := 9 + (rv >> 4) % 3
			var depth := 3 + (rv >> 8) % 2
			var soil := h - depth
			b[c] = ids.bedrock
			for y in range(1, h + 1):
				var id := stone
				if y == h: id = top
				elif y > soil: id = fill if biome != Biome.DESERT or y > soil + 1 else ids.sandstone
				elif y <= d2: id = voidr if y > 1 + (rv >> 12) % 2 else ids.bedrock
				elif y <= d1: id = deep
				b[(y << 8) | c] = id
			for y in range(h + 1, SEA + 1): b[(y << 8) | c] = water
			if h < SEA and biome == Biome.SNOW or (biome == Biome.RIVER and n_temp.get_noise_2d(wx, wz) * 1.8 < -0.42): b[(SEA << 8) | c] = ids.ice
	_ores(b, cx, cz)
	if cave_mul > 0: _caves(b, cols, ox, oz, lava)
	_plants(b, cols, ox, oz)
	_trees(b, cx, cz)
	_structures(b, cx, cz, spawns)
	return {"blocks": b, "max_y": _max_y(b), "spawns": spawns, "biomes": biome_map(cx, cz)}

func biome_map(cx: int, cz: int) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(256)
	for c in 256: o[c] = biome_at(cx * 16 + (c & 15), cz * 16 + (c >> 4))
	return o

func _max_y(b: PackedInt32Array) -> int:
	for y in range(Chunk.H - 1, -1, -1):
		var s := y << 8
		for i in range(s, s + 256):
			if b[i] != 0: return y
	return 0

func _caves(b: PackedInt32Array, cols: PackedInt32Array, ox: int, oz: int, lava: int) -> void:
	var thr := 0.075 * cave_mul
	var bed: int = ids.bedrock
	var moss: int = ids.moss
	for c in 256:
		var h := cols[c] & 255
		var wet := h <= SEA + 1
		var x := ox + (c & 15)
		var z := oz + (c >> 4)
		for y in range(2, h - 6 if wet else h + 1):
			var i := (y << 8) | c
			if b[i] == bed: continue
			var a := absf(n_cave_a.get_noise_3d(x, y * 1.5, z))
			var open := false
			var t := thr * (1.0 if y < h - 5 else 0.6)
			if a < t: open = absf(n_cave_b.get_noise_3d(x, y * 1.5, z)) < t
			if not open and y < 30: open = n_cavern.get_noise_3d(x, y * 2.2, z) > 0.52 - 0.05 * (cave_mul - 1.0)
			if open:
				b[i] = lava if y <= 6 else 0
	# mossy cave floors with glowing mushrooms
	for k in 10:
		var r := rnd(ox + k, oz, 77)
		var c := r & 255
		for y in range(12, mini(44, (cols[c] & 255) - 6)):
			var i := (y << 8) | c
			if b[i] == 0 and b[i - 256] != 0 and b[i - 256] != bed and b[i - 256] != lava:
				b[i - 256] = moss
				if (r >> 9) & 1: b[i] = ids.glowshroom
				break

func _ores(b: PackedInt32Array, cx: int, cz: int) -> void:
	var stone: int = ids.stone
	var deep: int = ids.deepstone
	var k := 0
	for o: Dictionary in ores:
		k += 1
		var id: int = ids[o.block]
		# only the variants that existed when generation 1 shipped, so old worlds stay identical
		var did: int = ids.get("deep_" + str(o.block), id) if o.block in ["coal_ore", "crystal_ore", "ember_ore", "gold_ore", "iron_ore"] else id
		var lo := int(o.get("min", 4))
		var hi := int(o.get("max", 64))
		for v in int(o.get("veins", 4)):
			var r := rnd(cx * 57 + v, cz, 100 + k)
			var x := r & 15
			var z := (r >> 4) & 15
			var y := lo + (r >> 8) % maxi(1, hi - lo)
			for s in int(o.get("size", 5)):
				var r2 := hash2(r, s, k)
				var i := (clampi(y, 1, Chunk.H - 1) << 8) | (z << 4) | x
				if b[i] == stone: b[i] = id
				elif b[i] == deep: b[i] = did
				match r2 % 6:
					0: x = mini(15, x + 1)
					1: x = maxi(0, x - 1)
					2: z = mini(15, z + 1)
					3: z = maxi(0, z - 1)
					4: y += 1
					5: y -= 1

func _plants(b: PackedInt32Array, cols: PackedInt32Array, ox: int, oz: int) -> void:
	for c in 256:
		var h := cols[c] & 255
		var biome := cols[c] >> 8
		var r := rnd(ox + (c & 15), oz + (c >> 4), 5)
		var i := ((h + 1) << 8) | c
		if b[i] != 0:
			continue
		var g := b[i - 256]
		if g == ids.grass:
			var p := r % 100
			if p < (22 if biome == Biome.PLAINS else 12): b[i] = ids.tall_grass
			elif p < 25: b[i] = [ids.flower_red, ids.flower_yellow, ids.flower_blue][(r >> 8) % 3]
			elif p == 26 and biome == Biome.FOREST: b[i] = ids.mushroom
		elif g == ids.snow_grass:
			if r % 14 == 0: b[i] = ids.frost_grass
		elif g == ids.mud and h >= SEA:
			if r % 9 == 0: b[i] = ids.mushroom if (r >> 6) % 3 == 0 else ids.reed
		elif g == ids.sand and biome == Biome.DESERT:
			if r % 90 == 0:
				for y in 2 + (r >> 8) % 2: b[i + y * 256] = ids.cactus
			elif r % 90 == 1: b[i] = ids.dead_bush
		elif g == ids.sand and biome == Biome.BEACH and h <= SEA + 1 and r % 40 == 0: b[i] = ids.reed

# -------------------------------------------------------------------- trees
func _put(b: PackedInt32Array, cx: int, cz: int, x: int, y: int, z: int, id: int, soft: bool) -> void:
	if (x >> 4) != cx or (z >> 4) != cz or y < 1 or y >= Chunk.H: return
	var i := (y << 8) | ((z & 15) << 4) | (x & 15)
	if soft and b[i] != 0 and Reg.t_replace[b[i]] == 0 and Reg.t_shape[b[i]] != Reg.Shape.CROSS: return
	b[i] = id

func _trees(b: PackedInt32Array, cx: int, cz: int) -> void:
	for nz in range(cz - 1, cz + 2):
		for nx in range(cx - 1, cx + 2):
			for k in 9:
				var r := rnd(nx * 11 + k, nz, 31)
				var x := nx * 16 + (r & 15)
				var z := nz * 16 + ((r >> 4) & 15)
				if x < cx * 16 - 3 or z < cz * 16 - 3 or x > cx * 16 + 18 or z > cz * 16 + 18: continue
				var cb := column(x, z)
				var h := cb & 255
				if h <= SEA: continue
				var chance := 0
				match cb >> 8:
					Biome.FOREST: chance = 85
					Biome.PLAINS: chance = 7
					Biome.SNOW: chance = 38
					Biome.SWAMP: chance = 30
					Biome.MOUNTAINS: chance = 22 if h < 70 else 0
				if (r >> 8) % 100 >= int(chance * tree_mul): continue
				var kind := "oak"
				if cb >> 8 == Biome.SNOW or cb >> 8 == Biome.MOUNTAINS: kind = "pine"
				elif (r >> 16) % 4 == 0: kind = "birch"
				if _cave_at(x, h, z): continue
				for t: Array in tree_blocks(kind, r): _put(b, cx, cz, x + t[0], h + 1 + t[1], z + t[2], ids[t[3]], t[4])

func _cave_at(x: int, y: int, z: int) -> bool:
	var t := 0.075 * cave_mul * 0.6
	return absf(n_cave_a.get_noise_3d(x, y * 1.5, z)) < t and absf(n_cave_b.get_noise_3d(x, y * 1.5, z)) < t

## Relative block list [dx, dy, dz, block, soft]; also used by growing saplings.
static func tree_blocks(kind: String, r: int) -> Array:
	var out := []
	var leaf := kind + "_leaves"
	var th := 4 + (r >> 20) % 3
	if kind == "pine":
		th = 6 + (r >> 20) % 4
		for y in range(2, th + 2):
			var rad := 0 if y == th + 1 else (1 if (th - y) % 2 == 0 else 2)
			for dx in range(-rad, rad + 1):
				for dz in range(-rad, rad + 1):
					if rad > 0 and absi(dx) == rad and absi(dz) == rad: continue
					out.append([dx, y, dz, leaf, true])
	else:
		for y in range(th - 2, th + 2):
			var rad := 2 if y < th else 1
			for dx in range(-rad, rad + 1):
				for dz in range(-rad, rad + 1):
					if absi(dx) == rad and absi(dz) == rad and (y == th + 1 or hash2(r, dx * 5 + dz, y) % 2 == 0): continue
					out.append([dx, y, dz, leaf, true])
	for y in th: out.append([0, y, 0, kind + "_log", false])
	return out

# --------------------------------------------------------------- structures
## Candidate structures whose region is close enough to touch this chunk.
func structures_near(cx: int, cz: int) -> Array:
	var out := []
	var rx := floori(float(cx) / REGION)
	var rz := floori(float(cz) / REGION)
	for gz in range(rz - 1, rz + 2):
		for gx in range(rx - 1, rx + 2):
			for k in 3:
				var s := structure_in(gx, gz, k)
				if not s.is_empty() and absi(s.x - cx * 16 - 8) < 48 and absi(s.z - cz * 16 - 8) < 48: out.append(s)
	return out

func structure_in(gx: int, gz: int, k: int) -> Dictionary:
	var r := rnd(gx, gz, 500 + k)
	var x := (gx * REGION + 1 + r % (REGION - 2)) * 16 + 8
	var z := (gz * REGION + 1 + (r >> 6) % (REGION - 2)) * 16 + 8
	var cb := column(x, z)
	var h := cb & 255
	var biome := cb >> 8
	match k:
		0:
			if (r >> 12) % 100 < 60 and (biome == Biome.PLAINS or biome == Biome.DESERT or biome == Biome.SNOW or biome == Biome.FOREST) and h > SEA + 1 and h < 66:
				return {"kind": "village", "x": x, "y": h, "z": z, "r": r, "biome": biome}
		1:
			if (r >> 12) % 100 < 70 and h > SEA: return {"kind": "ruin", "x": x, "y": h, "z": z, "r": r, "biome": biome}
		2:
			return {"kind": "dungeon", "x": x, "y": 12 + (r >> 12) % 16, "z": z, "r": r, "biome": biome, "boss": (r >> 18) % 4 == 0}
	return {}

func _structures(b: PackedInt32Array, cx: int, cz: int, spawns: Array) -> void:
	for s: Dictionary in structures_near(cx, cz):
		match s.kind:
			"village": _village(b, cx, cz, s, spawns)
			"ruin": _ruin(b, cx, cz, s)
			"dungeon": _dungeon(b, cx, cz, s, spawns)

func _village(b: PackedInt32Array, cx: int, cz: int, s: Dictionary, spawns: Array) -> void:
	var wood: String = {Biome.SNOW: "pine", Biome.FOREST: "birch"}.get(s.biome, "oak")
	# paths along both axes
	for d in range(-26, 27):
		for w in range(-1, 2):
			for axis in 2:
				var x: int = s.x + (d if axis == 0 else w)
				var z: int = s.z + (w if axis == 0 else d)
				if (x >> 4) != cx or (z >> 4) != cz: continue
				var h := height(x, z)
				if h <= SEA: continue
				_put(b, cx, cz, x, h, z, ids.path, false)
				_put(b, cx, cz, x, h + 1, z, 0, false)
	# central well with a lantern
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var edge := absi(dx) == 2 or absi(dz) == 2
			for dy in range(-3, 5):
				var id := 0
				if dy <= 0: id = ids.cobble if edge or dy == -3 else ids.water
				elif dy <= 3 and absi(dx) == 2 and absi(dz) == 2: id = ids[wood + "_log"]
				elif dy == 4: id = ids[wood + "_slab"]
				_put(b, cx, cz, s.x + dx, s.y + dy, s.z + dz, id, false)
	_put(b, cx, cz, s.x, s.y + 3, s.z, ids.lantern, false)
	var spots := [[-9, -9], [9, -9], [-9, 9], [9, 9], [-20, 7], [20, -7], [7, 20], [-7, -20]]
	for k in spots.size():
		var r := hash2(s.r, k, 3)
		if k > 3 and r % 3 == 0: continue
		var hx: int = s.x + spots[k][0]
		var hz: int = s.z + spots[k][1]
		var hy := height(hx, hz)
		if hy <= SEA or absi(hy - s.y) > 7: continue
		if k == 1: _farm(b, cx, cz, hx, hy, hz)
		else: _house(b, cx, cz, hx, hy, hz, wood, r, s.biome, spawns)

func _house(b: PackedInt32Array, cx: int, cz: int, hx: int, hy: int, hz: int, wood: String, r: int, biome: int, spawns: Array) -> void:
	var wall: int = ids.sandstone if biome == Biome.DESERT else ids[wood + "_planks"]
	var post: int = ids[wood + "_log"]
	var south := r % 2 == 0
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var ax := absi(dx)
			var az := absi(dz)
			if ax <= 3 and az <= 3:
				for dy in range(-6, 1): _put(b, cx, cz, hx + dx, hy + dy, hz + dz, ids.cobble, false)
				for dy in range(1, 5):
					var id := 0
					if ax == 3 and az == 3: id = post
					elif ax == 3 or az == 3:
						id = wall
						if dy == 2 and (ax == 0 or az == 0): id = ids.glass
					if dx == 0 and dz == (3 if south else -3) and dy <= 2: id = ids.door_x
					_put(b, cx, cz, hx + dx, hy + dy, hz + dz, id, false)
			# stepped roof
			var m := maxi(ax, az)
			for lay in 5:
				if m == 4 - lay or (lay == 0 and m == 4): _put(b, cx, cz, hx + dx, hy + 5 + lay, hz + dz, ids[wood + "_planks"] if lay < 4 else post, false)
				elif m < 4 - lay and lay < 4: _put(b, cx, cz, hx + dx, hy + 5 + lay, hz + dz, 0, false)
	var back := -2 if south else 2
	_put(b, cx, cz, hx - 2, hy + 1, hz + back, ids.bed, false)
	_put(b, cx, cz, hx + 2, hy + 1, hz + back, [ids.workbench, ids.furnace, ids.bookshelf][(r >> 4) % 3], false)
	if (r >> 7) % 2 == 0: _put(b, cx, cz, hx + 1, hy + 1, hz + back, ids.loot_chest_village, false)
	_put(b, cx, cz, hx - 2, hy + 3, hz - back, ids.lantern, false)
	if (hx >> 4) == cx and (hz >> 4) == cz: spawns.append(["villager", Vector3(hx + 0.5, hy + 1, hz + 0.5)])

func _farm(b: PackedInt32Array, cx: int, cz: int, hx: int, hy: int, hz: int) -> void:
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var edge := absi(dx) == 4 or absi(dz) == 4
			for dy in range(-4, 0): _put(b, cx, cz, hx + dx, hy + dy, hz + dz, ids.dirt, false)
			for dy in range(1, 6): _put(b, cx, cz, hx + dx, hy + dy, hz + dz, 0, false)
			if edge: _put(b, cx, cz, hx + dx, hy, hz + dz, ids.oak_log, false)
			elif dx == 0: _put(b, cx, cz, hx + dx, hy, hz + dz, ids.water, false)
			else:
				_put(b, cx, cz, hx + dx, hy, hz + dz, ids.farmland, false)
				_put(b, cx, cz, hx + dx, hy + 1, hz + dz, ids[("wheat_" if dx < 0 else "yam_") + str(1 + absi(dx * dz) % 3)], false)

func _ruin(b: PackedInt32Array, cx: int, cz: int, s: Dictionary) -> void:
	for dx in range(-5, 6):
		for dz in range(-5, 6):
			var r := hash2(s.r, dx * 13 + 7, dz)
			var ax := absi(dx)
			var az := absi(dz)
			if r % 5 != 0:
				for dy in range(-2, 1): _put(b, cx, cz, s.x + dx, s.y + dy, s.z + dz, ids.mossy_bricks if r % 3 else ids.stone_bricks, false)
			var top := 0
			if (ax == 5 and az == 5) or (ax == 2 and az == 5) or (ax == 5 and az == 2): top = 2 + r % 5
			elif ax == 5 or az == 5: top = r % 3 - 1
			for dy in range(1, 8):
				if dy <= top: _put(b, cx, cz, s.x + dx, s.y + dy, s.z + dz, ids.obsidian_bricks if (r >> dy) % 7 == 0 else (ids.mossy_bricks if (r >> dy) % 2 else ids.stone_bricks), false)
				elif ax < 5 and az < 5: _put(b, cx, cz, s.x + dx, s.y + dy, s.z + dz, 0, false)
	_put(b, cx, cz, s.x, s.y + 1, s.z, ids.loot_chest_ruin, false)
	_put(b, cx, cz, s.x + 2, s.y + 1, s.z, ids.lantern, false)

func _dungeon(b: PackedInt32Array, cx: int, cz: int, s: Dictionary, spawns: Array) -> void:
	var rad := 7 if s.boss else 5
	var hh := 7 if s.boss else 5
	for dx in range(-rad, rad + 1):
		for dz in range(-rad, rad + 1):
			var r := hash2(s.r, dx * 17 + 3, dz)
			for dy in hh + 1:
				var shell := absi(dx) == rad or absi(dz) == rad or dy == 0 or dy == hh
				var id := 0
				if shell:
					id = ids.obsidian_bricks if s.boss and (r + dy) % 3 == 0 else (ids.mossy_bricks if (r >> dy) % 3 == 0 else ids.deep_bricks)
					if dz == 0 and absi(dx) == rad and dy > 0 and dy < 3: id = 0
				elif absi(dx) == rad - 2 and absi(dz) == rad - 2: id = ids.deep_bricks if dy != 2 else ids.lantern
				_put(b, cx, cz, s.x + dx, s.y + dy, s.z + dz, id, false)
	_put(b, cx, cz, s.x, s.y + 1, s.z + rad - 1, ids.loot_chest_dungeon, false)
	_put(b, cx, cz, s.x + 1, s.y + 1, s.z - rad + 1, ids.loot_chest_dungeon, false)
	if s.boss:
		if (s.x >> 4) == cx and (s.z >> 4) == cz: spawns.append(["golem", Vector3(s.x + 0.5, s.y + 1, s.z + 0.5)])
	else: _put(b, cx, cz, s.x, s.y + 1, s.z, ids.spawner, false)

## Deterministic land search near the origin.
func find_spawn() -> Vector3i:
	for r in range(0, 160):
		for k in (1 if r == 0 else 8):
			var a := TAU * k / 8.0
			var x := int(cos(a) * r * 12) + 8
			var z := int(sin(a) * r * 12) + 8
			var cb := column(x, z)
			if (cb & 255) > SEA + 1 and (cb & 255) < 72 and not _cave_at(x, cb & 255, z): return Vector3i(x, (cb & 255) + 2, z)
	return Vector3i(8, 100, 8)
