class_name WorldGenerator
extends RefCounted
## Data driven, deterministic terrain (generation 2). Every value depends only on
## (seed, config, coordinates), never on call order, so chunks can be produced on
## any thread. Biomes, structures and ores come from data/*.json and add-ons.

const VERSION := 2
const SEA := 48
const V_REGION := 15                  # village grid in chunks
const L_REGION := 8                   # landmark grid
const U_REGION := 6                   # underground grid
const S_REGION := 18                  # sky grid
const LT := 18                        # climate lookup resolution (temperature, humidity)
const LW := 10                        # ... weirdness
## Everyday biomes win ties so exotic ones stay special.
const COMMON := {"plains": .10, "forest": .10, "birch_forest": .06, "meadow": .05, "desert": .05, "taiga": .06, "snowy_plains": .05, "acacia_savanna": .05, "maple_forest": .04, "mahogany_jungle": .04, "steppe": .03, "swamp": .03, "mountains": .1, "ocean": .05}
const TREE_KINDS := ["oak", "birch", "pine", "maple", "cherry", "mahogany", "acacia", "mangrove", "palm", "willow", "ebony", "ghostwood", "emberwood",
	"big_oak", "tall_birch", "swamp_oak", "fruit_oak", "baobab", "giant_mahogany", "giant_pine", "giant_redcap", "giant_browncap", "giant_glowcap"]
const BIG := ["big_oak", "swamp_oak", "baobab", "giant_mahogany", "giant_pine", "giant_redcap", "giant_browncap", "giant_glowcap", "willow", "acacia", "mangrove", "palm", "spike", "spire", "boulder", "berg", "crater", "pool", "crystal", "bcolumn"]

var seed_: int
var type := "normal"
var flat := false
var cfg: Dictionary
var n_cont := FastNoiseLite.new()
var n_hill := FastNoiseLite.new()
var n_mount := FastNoiseLite.new()
var n_range := FastNoiseLite.new()
var n_temp := FastNoiseLite.new()
var n_humid := FastNoiseLite.new()
var n_weird := FastNoiseLite.new()
var n_river := FastNoiseLite.new()
var n_cave_a := FastNoiseLite.new()
var n_cave_b := FastNoiseLite.new()
var n_cavern := FastNoiseLite.new()
var ids := {}
var ores: Array = []
var bio: Array = []                   # prepared biome data (ids resolved)
var lut := {}                         # kind -> PackedByteArray biome index
var shape_lut := PackedColorArray()   # land: offset, hill, mount, flat
var tree_mul := 1.0
var cave_mul := 1.0
var height_mul := 1.0
var strata := PackedInt32Array()      # template column block
var landmarks := {}                   # biome index -> [[structure, weight]...]
var water_marks := {}
var under: Array = []
var sky: Array = []
var styles := {}                      # style -> {role: [structure]}
var style_of := {}                    # biome index -> style
var _tpl := {}                        # structure id -> decoded template
var _regions := {}
var _mx := Mutex.new()

static func create(meta: Dictionary) -> RefCounted:
	if int(meta.get("gen_version", 1)) < 2: return WorldGeneratorV1.new(int(meta.seed), meta.worldgen, meta.get("type", "normal"))
	return WorldGenerator.new(int(meta.seed), meta.worldgen, meta.get("type", "normal"))

func _init(world_seed: int, config: Dictionary, world_type := "normal") -> void:
	seed_ = world_seed
	cfg = config
	type = world_type
	flat = type == "flat"
	tree_mul = float(cfg.get("trees", 1.0))
	cave_mul = float(cfg.get("caves", 1.0))
	height_mul = float(cfg.get("height", 1.0)) * (1.5 if type == "amplified" else 1.0)
	_noise(n_cont, 1, 0.0016, 4)
	_noise(n_hill, 2, 0.0095, 3)
	_noise(n_mount, 3, 0.0052, 3, FastNoiseLite.FRACTAL_RIDGED)
	_noise(n_range, 10, 0.0019, 2)
	_noise(n_temp, 4, 0.00065, 2)
	_noise(n_humid, 5, 0.00075, 2)
	_noise(n_weird, 11, 0.0009, 2)
	_noise(n_river, 6, 0.0021, 2)
	_noise(n_cave_a, 7, 0.021, 1)
	_noise(n_cave_b, 8, 0.021, 1)
	_noise(n_cavern, 9, 0.014, 2)
	for b in Reg.block_ids: ids[b] = Reg.block_ids[b]
	for o: Dictionary in cfg.get("ores2", []) + cfg.get("ores", []).filter(func(q: Dictionary) -> bool: return str(q.get("block", "")).contains(":")):
		if ids.has(o.get("block", "")): ores.append(o)
	_prepare_biomes()
	_prepare_structures()
	strata.resize(Chunk.SIZE)
	for y in Chunk.H:
		for c in 256:
			var v := hash2(c, 5, 17) & 0xFFFF
			var id: int = ids.stone
			if y == 0 or (y == 1 and v & 1): id = ids.bedrock
			elif y <= 9 + v % 3: id = ids.voidrock
			elif y <= 26 + (v >> 4) % 3: id = ids.deepstone
			strata[(y << 8) | c] = id

func _noise(n: FastNoiseLite, salt: int, freq: float, oct: int, fractal := FastNoiseLite.FRACTAL_FBM) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = hash2(seed_, salt * 7919, 13) & 0x7FFFFFFF
	n.frequency = freq
	n.fractal_type = fractal if oct > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = oct

static func hash2(a: int, b: int, c: int) -> int: return WorldGeneratorV1.hash2(a, b, c)
func rnd(x: int, z: int, salt: int) -> int: return hash2(x * 31 + seed_, z, salt)

# ------------------------------------------------------------------ data preparation
func _weighted(list: Array) -> Array:
	var out := []
	for p: Variant in list:
		var n: String = p if p is String else p[0]
		var w := 1 if p is String else int(p[1])
		if ids.has(n): for i in w: out.append(ids[n])
	return out

func _prepare_biomes() -> void:
	var kinds := {}
	for i in Reg.biomes.size():
		var b: Dictionary = Reg.biomes[i]
		var q := {"id": b.id, "kind": b.get("kind", "land"), "top": ids.get(b.get("top", "grass"), ids.grass), "fill": ids.get(b.get("fill", "dirt"), ids.dirt), "def": b,
			"plants": _weighted(b.get("plants", [])), "flowers": _weighted(b.get("flowers", [])), "extra": _weighted(b.get("extra", [])), "ceil": _weighted(b.get("ceil", [])), "strata": _weighted(b.get("strata", [])),
			"pd": int(b.get("plant_density", 0)), "fd": int(b.get("flower_density", 0)), "cd": int(b.get("ceil_density", 0)), "trees": [], "td": int(int(b.get("tree_density", 0)) * tree_mul),
			"patch": ids.get(b.get("patch", ""), 0), "patchn": int(b.get("patchn", 5)), "rock": ids.get(b.get("rock", ""), 0), "cold": b.get("cold", false), "feat": []}
		for t: Array in b.get("trees", []): for k in int(t[1]): q.trees.append(t[0])
		if b.get("spikes", false): q.feat.append(["spike", 40])
		if b.get("bergs", false): q.feat.append(["berg", 10])
		if b.has("spires"): q.feat.append(["spire", 25])
		if b.has("boulders"): q.feat.append(["boulder", int(b.boulders) * 6])
		if b.get("columns", false): q.feat.append(["bcolumn", 70])
		if b.has("crystals"): q.feat.append(["crystal", 30])
		if b.get("craters", false): q.feat.append(["crater", 14])
		if b.get("pools", false): q.feat.append(["pool", 40])
		bio.append(q)
		kinds.get_or_add(q.kind, []).append([i, float(b.get("t", 0)), float(b.get("h", 0)), float(b.get("w", 0)), COMMON.get(b.id, 0.0)])
	for k: String in kinds:
		var l := PackedByteArray()
		l.resize(LT * LT * LW)
		var list: Array = kinds[k]
		var land: bool = k == "land"
		if land: shape_lut.resize(l.size())
		for iw in LW:
			for ih in LT:
				for it in LT:
					var t := it * 2.0 / (LT - 1) - 1.0
					var h := ih * 2.0 / (LT - 1) - 1.0
					var w := iw * 2.0 / (LW - 1) - 1.0
					var best := INF
					var at := 0
					var sum := 0.0
					var acc := Color(0, 0, 0, 0)
					for e: Array in list:
						var d: float = (e[1] - t) * (e[1] - t) + (e[2] - h) * (e[2] - h) + (e[3] - w) * (e[3] - w) * .6
						if d - e[4] < best: best = d - e[4]; at = e[0]
						if land:
							var f := 1.0 / ((d + .01) * (d + .01))
							var bd: Dictionary = bio[e[0]].def
							acc += Color(float(bd.get("offset", 0)), float(bd.get("hill", 1)), float(bd.get("mount", 1)), float(bd.get("flat", 0))) * f
							sum += f
					var i := (iw * LT + ih) * LT + it
					l[i] = at
					if land: shape_lut[i] = acc / sum
		lut[k] = l

func _prepare_structures() -> void:
	var by_id := {}
	for i in bio.size(): by_id[bio[i].id] = i
	for s: Dictionary in Reg.structures.values():
		if s.get("place") == "village":
			styles.get_or_add(s.style, {}).get_or_add(s.role, []).append(s)
			for b: String in s.biomes: if by_id.has(b): style_of[by_id[b]] = s.style
			continue
		if s.get("place") == "under": under.append(s); continue
		if s.get("place") == "sky": sky.append(s); continue
		for b: String in s.get("biomes", []): if by_id.has(b): (water_marks if s.place == "water" else landmarks).get_or_add(by_id[b], []).append(s)

# ------------------------------------------------------------------ columns
func _climate(x: float, z: float) -> Vector3:
	return Vector3(clampf(n_temp.get_noise_2d(x, z) * 1.9, -1, 1), clampf(n_humid.get_noise_2d(x, z) * 1.9, -1, 1), clampf(n_weird.get_noise_2d(x, z) * 1.9, -1, 1))

func _pick(kind: String, c: Vector3) -> int:
	if not lut.has(kind): return 0
	return lut[kind][(roundi((c.z + 1) * .5 * (LW - 1)) * LT + roundi((c.y + 1) * .5 * (LT - 1))) * LT + roundi((c.x + 1) * .5 * (LT - 1))]

func _shape(c: Vector3) -> Color:
	var a := (c + Vector3.ONE) * .5 * Vector3(LT - 1.001, LT - 1.001, LW - 1.001)
	var i := (int(a.z) * LT + int(a.y)) * LT + int(a.x)
	var fx := a.x - int(a.x)
	var fy := a.y - int(a.y)
	var q0 := shape_lut[i].lerp(shape_lut[i + 1], fx).lerp(shape_lut[i + LT].lerp(shape_lut[i + LT + 1], fx), fy)
	i += LT * LT
	return q0.lerp(shape_lut[i].lerp(shape_lut[i + 1], fx).lerp(shape_lut[i + LT].lerp(shape_lut[i + LT + 1], fx), fy), a.z - int(a.z))

## Packed result: height | biome << 8 | crater lava << 16
func column(x: int, z: int) -> int:
	if flat: return 50
	if type == "sky": return 0
	var c := n_cont.get_noise_2d(x, z) * 1.9 + 0.2
	if type == "islands": c = n_cont.get_noise_2d(x * 2.6, z * 2.6) * 1.9 - 0.12
	var hill := n_hill.get_noise_2d(x, z)
	var cl := _climate(x, z)
	var sh := _shape(cl)
	var h: float
	if c < -0.12: h = SEA - 5.0 - minf(1.0, (-0.12 - c) * 1.7) * 26.0 + hill * 3.0
	elif c < 0.06: h = lerpf(SEA - 5.0, SEA + 3.0, smoothstep(-0.12, 0.06, c)) + hill * 1.5
	else: h = SEA + 3.0 + minf(1.0, (c - 0.06) * 1.3) * 8.0 + (hill * 6.5 * sh.g + sh.r) * height_mul * smoothstep(0.06, 0.2, c)
	var m := smoothstep(0.1, 0.62, n_range.get_noise_2d(x, z) * 1.5 + c * 0.25 - 0.06) * smoothstep(0.06, 0.3, c)
	if m > 0.0: h += m * sh.b * (14.0 + 46.0 * clampf(n_mount.get_noise_2d(x, z) * .5 + .5, 0, 1)) * height_mul
	var biome: int
	if m > 0.45: biome = _pick("mountain", cl)
	else: biome = _pick("land", cl)
	if c > 0.06 and sh.a > .02: h = lerpf(h, SEA + 0.7 + hill * 2.4 + sh.r * .6, sh.a * 0.9 * (1.0 - m))
	var r := absf(n_river.get_noise_2d(x, z))
	var river := false
	if c > -0.05 and r < 0.06 and m < 0.7:
		var k := smoothstep(0.06, 0.016, r)
		if h > SEA - 4: h = lerpf(h, SEA - 4.0, k)
		river = h < SEA
	var bd: Dictionary = bio[biome].def
	if bd.has("terrace") and h > SEA + 6:
		var st := float(bd.terrace)
		var q := (h - SEA) / st
		h = SEA + (floorf(q) + smoothstep(.55, .95, q - floorf(q))) * st
	if river: biome = _pick("river", cl)
	elif c < -0.03 and h < SEA:
		biome = _pick("ocean", cl)
		h = minf(h + float(bio[biome].def.get("offset", 0)) * smoothstep(-.12, -.35, c), SEA - 2.0)
	elif h >= SEA - 1 and h < SEA + 2.4 and c < 0.1 and c > -.06 and sh.a < .5: biome = _pick("beach", cl)
	if bd.has("crater") and h > 92 and m > .45:
		var raw := h
		h = maxf(74, 92 - (h - 92) * 2.2)
		if raw > 94: return clampi(int(h), 6, 111) | (biome << 8) | (1 << 16)
	if h > 100: h = 100 + (h - 100) * .45
	return clampi(int(h), 6, 113) | (biome << 8)

func height(x: int, z: int) -> int: return column(x, z) & 255
func biome_at(x: int, z: int) -> int: return (column(x, z) >> 8) & 255

func _villages_near(cx: int, cz: int) -> Array:
	var out := []
	if type == "sky" or flat and not cfg.get("flat_villages", true): return out
	for gz in range(floori((cz - 4) / float(V_REGION)), floori((cz + 4) / float(V_REGION)) + 1):
		for gx in range(floori((cx - 4) / float(V_REGION)), floori((cx + 4) / float(V_REGION)) + 1):
			var v := village_in(gx, gz)
			if not v.is_empty() and absi(v.x - cx * 16 - 8) < 72 and absi(v.z - cz * 16 - 8) < 72: out.append(v)
	return out

## Terrain height including the levelled ground around villages.
func surface(x: int, z: int, vs: Array) -> int:
	var cb := column(x, z)
	for v: Dictionary in vs:
		var d := Vector2(x - v.x, z - v.z).length()
		if d < 56:
			var h := cb & 255
			var k := smoothstep(56.0, 38.0, d)
			if h < SEA - 1: k *= .0
			cb = (cb & ~255) | int(round(lerpf(h, v.y, k)))
	return cb

func biome_map(cx: int, cz: int) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(256)
	for c in 256: o[c] = biome_at(cx * 16 + (c & 15), cz * 16 + (c >> 4))
	return o

# ------------------------------------------------------------------ chunk
## Fills a chunk. Returns {blocks, max_y, spawns, biomes}.
func generate(cx: int, cz: int) -> Dictionary:
	var ox := cx * 16
	var oz := cz * 16
	var spawns := []
	var bm := PackedByteArray()
	bm.resize(256)
	if type == "sky":
		var e := PackedInt32Array()
		e.resize(Chunk.SIZE)
		if cx == 0 and cz == 0: e[(64 << 8) | (8 << 4) | 8] = ids.grass
		return {"blocks": e, "max_y": 64, "spawns": spawns, "biomes": bm}
	var vs := _villages_near(cx, cz)
	var cols := PackedInt32Array()
	cols.resize(256)
	var hmin := 255
	for c in 256:
		var cb := surface(ox + (c & 15), oz + (c >> 4), vs)
		cols[c] = cb
		bm[c] = (cb >> 8) & 255
		hmin = mini(hmin, cb & 255)
	var low := maxi(3, hmin - 24)
	var b := strata.slice(0, low * 256)
	b.resize(Chunk.SIZE)
	var water: int = ids.water
	var stone: int = ids.stone
	for c in 256:
		var wx := ox + (c & 15)
		var wz := oz + (c >> 4)
		var cb := cols[c]
		var h := cb & 255
		var q: Dictionary = bio[bm[c]]
		var rv := rnd(wx, wz, 1)
		var top: int = q.top
		var fill: int = q.fill
		var pn: int = q.patchn
		if q.patch and (n_hill.get_noise_2d(wx * 5.0, wz * 5.0) > .28 or rv % (pn * 5) == 0): top = q.patch
		if q.kind == "mountain":
			var snow := int(q.def.get("snowline", 88)) + rv % 4 if not q.def.get("hot", false) else 200
			if h > snow: top = ids.snow; fill = ids.snow if h > snow + 4 else q.rock
			elif h > 74 + rv % 5 and q.rock: top = q.rock; fill = q.rock
		if h < SEA:
			if top == ids.grass or top == ids.snow_grass or top == ids.podzol or top == ids.mycel: top = ids.sand if q.kind == "river" or (rv >> 5) % 3 else ids.dirt
			if q.kind == "ocean" and (n_hill.get_noise_2d(wx * 3.0, wz * 3.0) > .3): top = ids.gravel if q.top != ids.gravel else ids.sand
			fill = top if fill == ids.dirt and q.kind != "river" else fill
		var soil := h - 3 - (rv >> 8) % 2
		var rock: int = q.rock
		var st: Array = q.strata
		for y in range(low, h + 1):
			var id: int
			if y == h: id = top
			elif y > soil: id = fill
			elif not st.is_empty() and y > SEA - 4: id = st[(y / 2 + hash2(y / 2, seed_, 3) % 2) % st.size()]
			elif rock and y > 34: id = rock
			else: id = strata[(y << 8) | c]
			b[(y << 8) | c] = id
		if not st.is_empty() and h > SEA + 4 and h % 6 != 0 and rv % 3: b[(h << 8) | c] = st[(h / 2) % st.size()]
		for y in range(h + 1, SEA + 1): b[(y << 8) | c] = water
		if h < SEA and q.cold: b[(SEA << 8) | c] = ids.ice
		if cb >> 16:
			for y in range(h + 1, 89): b[(y << 8) | c] = ids.lava
	_ores(b, cx, cz)
	if cave_mul > 0 and not flat: _caves(b, cols, cx, cz)
	_plants(b, cols, bm, ox, oz)
	_trees(b, cx, cz, vs)
	_structures(b, cx, cz, vs, spawns)
	return {"blocks": b, "max_y": _max_y(b), "spawns": spawns, "biomes": bm}

func _max_y(b: PackedInt32Array) -> int:
	var zero := PackedInt32Array()
	zero.resize(256)
	for y in range(Chunk.H - 1, -1, -1):
		if b.slice(y << 8, (y + 1) << 8) != zero: return y
	return 0

const CY := 1.45                      # caves are flatter than they are wide
func _volume(n: FastNoiseLite, cx: int, cz: int, layers: int) -> Array:
	var d: FastNoiseLite = n.duplicate()
	d.offset = Vector3(cx * 16, cz * 16, 0)
	var out := []
	for im: Image in d.get_image_3d(16, 16, layers, false, false):
		if im.get_format() != Image.FORMAT_L8: im.convert(Image.FORMAT_L8)
		out.append(im.get_data())
	return out

func cave_biome(x: int, z: int) -> int:
	return _pick("cave", Vector3(0, 0, clampf(n_weird.get_noise_2d(x * 2.0 + 5000, z * 2.0 - 3000) * 2.6, -1, 1)))

func _caves(b: PackedInt32Array, cols: PackedInt32Array, cx: int, cz: int) -> void:
	var hm := 0
	for c in 256: hm = maxi(hm, cols[c] & 255)
	var layers := int(hm * CY) + 2
	var va := _volume(n_cave_a, cx, cz, layers)
	var vb := _volume(n_cave_b, cx, cz, layers)
	var vc := _volume(n_cavern, cx, cz, int(42 * CY) + 2)
	var bed: int = ids.bedrock
	var lava: int = ids.lava
	var water: int = ids.water
	var ox := cx * 16
	var oz := cz * 16
	var cavern := int(127.5 + 127.5 * (.40 - .05 * (cave_mul - 1.0)))
	for y in range(2, hm + 1):
		var ly := int(y * CY)
		var a: PackedByteArray = va[ly]
		var e: PackedByteArray = vb[ly]
		var g: PackedByteArray = vc[ly] if y < 42 else PackedByteArray()
		var big := y < 42
		var need := cavern + (0 if y < 30 else (y - 30) * 4)
		var row := y << 8
		var t := int(ceil(9.0 * cave_mul))
		for c in 256:
			var open := false
			if absi(a[c] - 127) < t: open = absi(e[c] - 127) < t
			if not open and big: open = g[c] > need
			if not open: continue
			var h := cols[c] & 255
			if y > h or (h <= SEA + 1 and y > h - 6) or cols[c] >> 16: continue
			if y > h - 5 and (absi(a[c] - 127) > 5 or absi(e[c] - 127) > 5): continue
			var i := row | c
			if b[i] == bed: continue
			b[i] = (lava if y <= 6 else 0)
	# underground lakes and cave biomes
	var lake := n_range.get_noise_2d(ox * 3.0, oz * 3.0) > .12
	var cb := cave_biome(ox + 8, oz + 8)
	var q: Dictionary = bio[cb]
	var themed: bool = absf(n_weird.get_noise_2d(ox * 2.0 + 5000, oz * 2.0 - 3000)) > .14
	for c in 256:
		var h := (cols[c] & 255) - 8
		var r := rnd(ox + (c & 15), oz + (c >> 4), 77)
		if lake:
			for y in range(7, 13):
				var i := (y << 8) | c
				if b[i] == 0: b[i] = water
		if not themed and r % 23: continue
		for y in range(8, mini(h, 46)):
			var i := (y << 8) | c
			if b[i] != 0: continue
			var under_ := b[i - 256]
			if under_ != 0 and under_ != bed and under_ != lava and under_ != water and Reg.t_opaque[under_]:
				if themed:
					b[i - 256] = q.patch if q.patch and (r >> 6) % q.patchn == 0 else q.top
					var p := (r >> 9) % 100
					if p < q.pd and not q.plants.is_empty(): b[i] = q.plants[(r >> 16) % q.plants.size()]
				else:
					b[i - 256] = ids.moss
					b[i] = ids.glowshroom
			var above := b[i + 256]
			if themed and above != 0 and Reg.t_opaque[above] and b[i] == 0 and not q.ceil.is_empty() and ((r >> 4) + y * 7) % 100 < q.cd:
				var id: int = q.ceil[(r >> 12) % q.ceil.size()]
				var ln := 1 + (r >> 18) % 4 if Reg.t_shape[id] == Reg.Shape.CROSS else 1
				for k in ln:
					if b[i - k * 256] != 0: break
					b[i - k * 256] = id

func _ores(b: PackedInt32Array, cx: int, cz: int) -> void:
	var stone: int = ids.stone
	var deep: int = ids.deepstone
	var k := 0
	for o: Dictionary in ores:
		k += 1
		var id: int = ids[o.block]
		var did: int = ids.get("deep_" + str(o.block), id)
		var lo := int(o.get("min", 4))
		var hi := int(o.get("max", 64))
		for v in int(o.get("veins", 4)):
			var r := rnd(cx * 57 + v, cz, 100 + k)
			var x := r & 15
			var z := (r >> 4) & 15
			var y := lo + (r >> 8) % maxi(1, hi - lo)
			for s in int(o.get("size", 5)):
				var i := (clampi(y, 1, Chunk.H - 1) << 8) | (z << 4) | x
				if b[i] == stone: b[i] = id
				elif b[i] == deep: b[i] = did
				match ((r * 1103515245 + s * 12345 + (r >> 3) * (s + 7)) >> 7 & 0xFFFF) % 6:
					0: x = mini(15, x + 1)
					1: x = maxi(0, x - 1)
					2: z = mini(15, z + 1)
					3: z = maxi(0, z - 1)
					4: y += 1
					5: y -= 1

func _plants(b: PackedInt32Array, cols: PackedInt32Array, bm: PackedByteArray, ox: int, oz: int) -> void:
	var water: int = ids.water
	for c in 256:
		var h := cols[c] & 255
		var q: Dictionary = bio[bm[c]]
		var i := ((h + 1) << 8) | c
		var r := rnd(ox + (c & 15), oz + (c >> 4), 5)
		var p := r % 100
		if b[i] == water:
			var depth := SEA - h
			if q.def.get("corals", false) and depth > 1 and p < 34:
				var col: String = ["red", "blue", "yellow", "pink", "purple", "orange"][int(n_hill.get_noise_2d((ox + (c & 15)) * 6.0, (oz + (c >> 4)) * 6.0) * 9 + 60) % 6]
				if p < 22: for y in mini(1 + (r >> 8) % 3, depth - 1): b[i + y * 256] = ids["coral_" + col]
				else: b[i] = ids["coral_fan_" + col]
			elif p < q.pd and not q.plants.is_empty():
				var id: int = q.plants[(r >> 8) % q.plants.size()]
				if Reg.blocks[id].get("soil", "") == "seabed" or id == ids.kelp or id == ids.seagrass:
					var n := 1 if id != ids.kelp else mini(2 + (r >> 14) % 9, depth - 1)
					for y in n: b[i + y * 256] = id
			if q.def.get("lily", false) and depth > 0 and (r >> 10) % 9 == 0: b[((SEA + 1) << 8) | c] = ids.lily_pad
			continue
		if b[i] != 0 or h < SEA or b[i - 256] == 0 or Reg.t_opaque[b[i - 256]] == 0: continue
		var id := 0
		if p < q.pd and not q.plants.is_empty(): id = q.plants[(r >> 8) % q.plants.size()]
		elif p < q.pd + q.fd and not q.flowers.is_empty():
			id = q.flowers[int(absf(n_hill.get_noise_2d((ox + (c & 15)) * 3.0, (oz + (c >> 4)) * 3.0)) * 37 + (r >> 8) % 2) % q.flowers.size()]
		elif p == 99 and not q.extra.is_empty(): id = q.extra[(r >> 8) % q.extra.size()]
		elif q.cold and b[i - 256] != ids.ice: id = ids.snow_layer if p < 70 or q.td > 0 else 0
		if id == 0 or not _soil_ok(id, b[i - 256]): continue
		if Reg.blocks[id].get("soil", "") == "water": continue
		b[i] = id
		if id == ids.cactus or id == ids.bamboo or id == ids.reed:
			for y in range(1, 2 + (r >> 9) % (3 if id != ids.bamboo else 8)): b[i + y * 256] = id

var _soils := {}
func _soil_ok(id: int, under_: int) -> bool:
	match str(Reg.blocks[id].get("soil", "")):
		"sand": return Reg.bname(under_).contains("sand")
		"farmland": return false
		"seabed", "water": return false
	return true

# -------------------------------------------------------------------- trees and terrain features
func _put(b: PackedInt32Array, cx: int, cz: int, x: int, y: int, z: int, id: int, soft: bool) -> void:
	if (x >> 4) != cx or (z >> 4) != cz or y < 1 or y >= Chunk.H: return
	var i := (y << 8) | ((z & 15) << 4) | (x & 15)
	if soft and b[i] != 0 and Reg.t_replace[b[i]] == 0 and Reg.t_shape[b[i]] != Reg.Shape.CROSS: return
	b[i] = id

func _trees(b: PackedInt32Array, cx: int, cz: int, vs: Array) -> void:
	for nz in range(cz - 1, cz + 2):
		for nx in range(cx - 1, cx + 2):
			for k in 11:
				var r := rnd(nx * 11 + k, nz, 31)
				var x := nx * 16 + (r & 15)
				var z := nz * 16 + ((r >> 4) & 15)
				var mx := maxi(maxi(cx * 16 - x, x - cx * 16 - 15), maxi(cz * 16 - z, z - cz * 16 - 15))
				if mx > 8: continue
				var cb := surface(x, z, vs)
				var h := cb & 255
				var q: Dictionary = bio[(cb >> 8) & 255]
				var kind := ""
				var roll := (r >> 8) % 100
				if k < 9:
					if h < SEA + (0 if q.def.get("lily", false) else 1) or q.trees.is_empty() or roll >= q.td: continue
					kind = q.trees[(r >> 16) % q.trees.size()]
				else:
					if q.feat.is_empty(): continue
					var f: Array = q.feat[(r >> 16) % q.feat.size()]
					if roll >= f[1]: continue
					kind = f[0]
					if h < SEA and kind != "berg": continue
				if mx > 3 and not BIG.has(kind): continue
				var near_v := false
				for v: Dictionary in vs: near_v = near_v or Vector2(x - v.x, z - v.z).length() < 44
				if near_v or cb >> 16 or _cave_at(x, h, z): continue
				if h + 22 > Chunk.H and kind.begins_with("giant"): continue
				for t: Array in (tree_blocks(kind, r) if k < 9 else feature_blocks(kind, r, q)):
					if t[3] == "": continue
					var id: int = ids.get(t[3], 0)
					_put(b, cx, cz, x + t[0], (h if kind != "berg" else SEA) + 1 + t[1], z + t[2], id, t[4])

func _cave_at(x: int, y: int, z: int) -> bool:
	if flat: return false
	return absf(n_cave_a.get_noise_3d(x, z, int(y * CY))) < .06 * cave_mul and absf(n_cave_b.get_noise_3d(x, z, int(y * CY))) < .06 * cave_mul

## Non-tree decorations. Same cell format as tree_blocks(); "air" carves.
func feature_blocks(kind: String, r: int, q: Dictionary) -> Array:
	var out := []
	match kind:
		"spike", "berg", "spire":
			var ht := 5 + (r >> 20) % 12
			var id := "packed_ice" if kind != "spire" else ("obsidian" if r % 3 else "voidrock")
			var rad := 1.2 + ht * .16
			if kind == "berg": ht = 4 + (r >> 20) % 6; rad = 4.5
			for y in range(-5 if kind == "berg" else -2, ht):
				var rr := rad * (1.0 - maxf(0, y) / float(ht))
				for dx in range(-5, 6):
					for dz in range(-5, 6):
						if dx * dx + dz * dz <= rr * rr + .3: out.append([dx, y, dz, id if (dx + dz + y) % 5 else ("blue_ice" if kind != "spire" else id), false])
		"boulder":
			var rr := 1.6 + (r >> 20) % 3 * .6
			var id: String = "mossy_cobble" if q.top == ids.grass else ("basalt" if q.def.get("hot", false) else "stone")
			for y in range(-1, 4):
				for dx in range(-3, 4):
					for dz in range(-3, 4):
						if dx * dx + dz * dz + y * y * 1.3 <= rr * rr: out.append([dx, y, dz, id, false])
		"bcolumn":
			for i in 9:
				var v := hash2(r, i, 7)
				for y in 1 + v % 7: out.append([v % 7 - 3, y, (v >> 5) % 7 - 3, "basalt", false])
		"crystal":
			var g: String = ["ruby", "sapphire", "topaz", "emerald", "amethyst"][(r >> 18) % 5]
			for i in 7:
				var v := hash2(r, i, 9)
				var n := 1 + v % (5 if i == 0 else 3)
				var px := v / 7 % 5 - 2 if i else 0
				var pz := v / 37 % 5 - 2 if i else 0
				for y in n: out.append([px, y, pz, "crystal_block" if (v >> 9) % 3 == 0 else g + "_block", false])
				out.append([px, n, pz, g + "_cluster", true])
		"crater":
			var rr := 4 + (r >> 20) % 3
			for dx in range(-rr, rr + 1):
				for dz in range(-rr, rr + 1):
					var d := sqrt(dx * dx + dz * dz)
					if d > rr: continue
					var dep := int((1.0 - d * d / (rr * rr)) * 3)
					for y in dep: out.append([dx, -1 - y, dz, "air", false])
					for y in 4: out.append([dx, y, dz, "air", false])
					if d > rr - 1: out.append([dx, 0, dz, "tuff", false])
		"pool":
			for dx in range(-4, 5):
				for dz in range(-4, 5):
					var d := sqrt(dx * dx + dz * dz) + (hash2(r, dx, dz) % 10) * .08
					if d < 2.6:
						out.append([dx, -1, dz, "water", false])
						out.append([dx, -2, dz, "magma" if hash2(r, dx, dz) % 4 == 0 else "sulfur", false])
						for y in 3: out.append([dx, y, dz, "air", false])
					elif d < 3.8: for y in range(-3, 0): out.append([dx, y, dz, "sulfur" if hash2(r, dz, dx) % 3 else "limestone", false])
	return out

static func _disc(out: Array, cx: int, y: int, cz: int, rad: float, id: String, r := 0) -> void:
	var n := ceili(rad)
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var d := dx * dx + dz * dz
			if d <= rad * rad + .4 and not (r and d > (rad - 1) * (rad - 1) and hash2(r, (cx + dx) * 31 + y, cz + dz) % 5 == 0): out.append([cx + dx, y, cz + dz, id, true])
static func _blob(out: Array, cx: int, cy: int, cz: int, rad: float, hgt: float, id: String, r: int) -> void:
	for y in range(-ceili(hgt), ceili(hgt) + 1):
		var k := 1.0 - (y * y) / (hgt * hgt + .3)
		if k > 0: _disc(out, cx, cy + y, cz, rad * sqrt(k), id, r + y + 9)
static func _limb(out: Array, a: Vector3, b: Vector3, id: String) -> void:
	var n := int(maxf(maxf(absf(b.x - a.x), absf(b.y - a.y)), absf(b.z - a.z))) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n).round()
		out.append([int(p.x), int(p.y), int(p.z), id, false])

## Relative block list [dx, dy, dz, block, soft]; also used by growing saplings.
static func tree_blocks(kind: String, r: int) -> Array:
	var out := []
	var wood: String = {"big_oak": "oak", "swamp_oak": "oak", "fruit_oak": "oak", "tall_birch": "birch", "baobab": "acacia", "giant_mahogany": "mahogany", "giant_pine": "pine"}.get(kind, kind)
	var leaf := wood + "_leaves"
	var lg := wood + "_log"
	var v := (r >> 20) & 255
	var th := 4 + v % 3
	var ang := (r >> 9) % 8 * TAU / 8
	match kind:
		"pine", "giant_pine":
			var big := kind == "giant_pine"
			th = 15 + v % 6 if big else 7 + v % 5
			for y in range(5 if big else 2, th + 2):
				var from_top := th + 1 - y
				var rad := 0.0 if from_top == 0 else minf(1.0 + from_top * (.16 if big else .28), 4.0 if big else 2.6) - (1.0 if from_top % 2 == 0 else 0.0)
				_disc(out, 0, y, 0, maxf(rad, 1.0 if from_top > 0 else 0.0), leaf)
			for y in th:
				out.append([0, y, 0, lg, false])
				if big and y < th - 6: for d: Array in [[1, 0], [0, 1], [1, 1]]: out.append([d[0], y, d[1], lg, false])
		"mahogany", "giant_mahogany":
			var big := kind == "giant_mahogany"
			th = 16 + v % 7 if big else 8 + v % 5
			_blob(out, 0, th, 0, 5.0 if big else 3.2, 2.0, leaf, r)
			for i in 3 if big else 1:
				var a := ang + i * 2.1
				var e := Vector3(cos(a) * 4, th - 5 - i * 2, sin(a) * 4)
				_blob(out, int(e.x), int(e.y) + 1, int(e.z), 2.4, 1.2, leaf, r + i)
				_limb(out, Vector3(0, e.y - 2, 0), e, lg)
			for y in range(-1, th):
				out.append([0, y, 0, lg, false])
				if big: for d: Array in [[1, 0], [0, 1], [1, 1]]: out.append([d[0], y, d[1], lg, false])
			for i in 6 if big else 3:
				var a := hash2(r, i, 5)
				var px := a % 7 - 3
				var pz := (a >> 4) % 7 - 3
				for y in 2 + (a >> 8) % 4: out.append([px, th - 3 - y, pz, "vines", true])
		"acacia", "baobab":
			var big := kind == "baobab"
			th = 9 + v % 4 if big else 5 + v % 3
			for i in 4 if big else 2:
				var a := ang + i * (TAU / 4 if big else 2.6)
				var e := Vector3(cos(a) * (4 if big else 2.4), th + i % 2, sin(a) * (4 if big else 2.4))
				_disc(out, int(e.x), int(e.y), int(e.z), 2.5 if big or i else 3.2, leaf, r + i)
				_disc(out, int(e.x), int(e.y) + 1, int(e.z), 1.4, leaf, r + i)
				_limb(out, Vector3(0, th - 3, 0), e - Vector3(0, 1, 0), lg)
			for y in range(-1, th - 2):
				out.append([0, y, 0, lg, false])
				if big: for d: Array in [[1, 0], [0, 1], [-1, 0], [0, -1]]: out.append([d[0], y, d[1], lg, false])
		"palm":
			th = 6 + v % 4
			var tip := Vector3(cos(ang) * 2.2, th, sin(ang) * 2.2)
			for i in 8:
				var a := i * TAU / 8
				for d in range(1, 5 if i % 2 == 0 else 3): out.append([int(tip.x) + roundi(cos(a) * d), th + (0 if d < 3 else -1 - (d - 3)) + (1 if d == 1 else 0), int(tip.z) + roundi(sin(a) * d), leaf, true])
			out.append([int(tip.x), th + 1, int(tip.z), leaf, true])
			for y in th + 1:
				var k := pow(float(y) / th, 2)
				out.append([int(tip.x * k), y, int(tip.z * k), lg, false])
				if y > 1 and int(tip.x * k) != int(tip.x * pow(float(y - 1) / th, 2)): out.append([int(tip.x * pow(float(y - 1) / th, 2)), y, int(tip.z * k), lg, false])
		"willow", "swamp_oak":
			th = 5 + v % 3
			_blob(out, 0, th, 0, 3.6, 2.2, leaf, r)
			for i in 14 if kind == "willow" else 7:
				var a := i * TAU / 14 if kind == "willow" else i * TAU / 7
				var ln := 2 + hash2(r, i, 3) % 4
				for y in ln: out.append([roundi(cos(a) * 3.5), th - 1 - y, roundi(sin(a) * 3.5), leaf if kind == "willow" else "vines", true])
			for y in range(-1, th): out.append([0, y, 0, lg, false])
		"mangrove":
			th = 6 + v % 3
			_blob(out, 0, th + 1, 0, 3.0, 1.8, leaf, r)
			for i in 4: _limb(out, Vector3(cos(ang + i * TAU / 4) * 2.4, -3, sin(ang + i * TAU / 4) * 2.4), Vector3(0, 3, 0), lg)
			for y in range(2, th + 1): out.append([0, y, 0, lg, false])
		"cherry":
			th = 5 + v % 2
			for i in 3:
				var a := ang + i * 2.1
				var e := Vector3(cos(a) * 2.2, th + i % 2, sin(a) * 2.2)
				_blob(out, int(e.x), int(e.y), int(e.z), 2.4, 1.3, leaf, r + i)
				_limb(out, Vector3(0, th - 2, 0), e, lg)
			for y in range(0, th - 1): out.append([0, y, 0, lg, false])
		"ebony", "big_oak":
			th = 7 + v % 3
			_blob(out, 0, th + 1, 0, 3.0, 2.0, leaf, r)
			for i in 3:
				var a := ang + i * 2.1
				var e := Vector3(cos(a) * 3, th - 1 - i % 2, sin(a) * 3)
				_blob(out, int(e.x), int(e.y) + 1, int(e.z), 2.2, 1.4, leaf, r + i)
				_limb(out, Vector3(0, th - 4, 0), e, lg)
			for y in range(-1, th + 1): out.append([0, y, 0, lg, false])
			if kind == "ebony": for d: Array in [[1, 0], [-1, 0], [0, 1], [0, -1]]: out.append([d[0], 0, d[1], lg, false])
		"ghostwood", "emberwood":
			th = 7 + v % 4
			_blob(out, 0, th, 0, 2.2, 2.4, leaf, r)
			_disc(out, 0, th - 3, 0, 1.2, leaf, r)
			_limb(out, Vector3(0, th - 4, 0), Vector3(cos(ang) * 2, th - 2, sin(ang) * 2), lg)
			for y in th: out.append([0, y, 0, lg, false])
		"giant_redcap", "giant_browncap", "giant_glowcap":
			th = 5 + v % 5
			var cap_: String = {"giant_redcap": "giant_red_cap", "giant_browncap": "giant_brown_cap", "giant_glowcap": "giant_glow_cap"}[kind]
			if kind == "giant_browncap":
				_disc(out, 0, th, 0, 3.4, cap_)
			else:
				_disc(out, 0, th + 1, 0, 1.6, cap_)
				for y in 3: for t: Array in _ring(th - y, 2.6): out.append([t[0], t[1], t[2], cap_, true])
				_disc(out, 0, th, 0, 1.6, cap_)
			for y in th: out.append([0, y, 0, "giant_stem", false])
		_:
			if kind == "tall_birch": th = 8 + v % 4
			elif kind == "maple": th = 5 + v % 3
			for y in range(th - 2, th + 2):
				var rad := 2 if y < th else 1
				for dx in range(-rad, rad + 1):
					for dz in range(-rad, rad + 1):
						if absi(dx) == rad and absi(dz) == rad and (y == th + 1 or hash2(r, dx * 5 + dz, y) % 2 == 0): continue
						out.append([dx, y, dz, leaf, true])
			if kind == "maple": _disc(out, 0, th - 3, 0, 1.3, leaf)
			for y in th: out.append([0, y, 0, lg, false])
	return out
static func _ring(y: int, rad: float) -> Array:
	var out := []
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var d := dx * dx + dz * dz
			if d <= rad * rad + .4 and d > (rad - 1) * (rad - 1) + .4: out.append([dx, y, dz])
	return out

# --------------------------------------------------------------- structures
## Region results are cached; the values are pure functions of the seed.
func _cached(kind: String, gx: int, gz: int, make: Callable) -> Dictionary:
	var k := [kind, gx, gz]
	_mx.lock()
	var v: Variant = _regions.get(k)
	_mx.unlock()
	if v != null: return v
	var d: Dictionary = make.call()
	_mx.lock()
	if _regions.size() > 4000: _regions.clear()
	_regions[k] = d
	_mx.unlock()
	return d

func village_in(gx: int, gz: int) -> Dictionary: return _cached("v", gx, gz, _make_village.bind(gx, gz))
func _make_village(gx: int, gz: int) -> Dictionary:
	var r := rnd(gx, gz, 500)
	if (r >> 12) % 100 >= 72: return {}
	var x := (gx * V_REGION + 4 + r % (V_REGION - 8)) * 16 + 8
	var z := (gz * V_REGION + 4 + (r >> 6) % (V_REGION - 8)) * 16 + 8
	var cb := column(x, z)
	var style: String = style_of.get((cb >> 8) & 255, "")
	var h := cb & 255
	if style == "" or h > 84 or h < SEA + 1: return {}
	var sum := h
	for d: Vector2i in [Vector2i(24, 0), Vector2i(-24, 0), Vector2i(0, 24), Vector2i(0, -24), Vector2i(20, 20), Vector2i(-20, -20), Vector2i(20, -20), Vector2i(-20, 20)]:
		var q := height(x + d.x, z + d.y)
		if q < SEA - 1 or absi(q - h) > 11: return {}
		sum += q
	h = maxi(SEA + 1, sum / 9)
	var st: Dictionary = styles[style]
	var ps := []
	var add := func(s: Dictionary, dx: int, dz: int, rot: int) -> void: ps.append(_place(s, x + dx, h + 1, z + dz, rot, hash2(r, dx * 97 + 5, dz)))
	add.call(st.center[r % st.center.size()], 0, 0, 0)
	var jobs: Array = st.get("job", []).duplicate()
	for i in range(jobs.size() - 1, 0, -1):
		var j := hash2(r, i, 3) % (i + 1)
		var t: Variant = jobs[i]; jobs[i] = jobs[j]; jobs[j] = t
	var plan := jobs.slice(0, 4) + [st.farm[0], st.farm[1 % st.farm.size()], st.market[0], st.tower[0]]
	while plan.size() < 13: plan.append(st.house[hash2(r, plan.size(), 9) % st.house.size()])
	for i in range(plan.size() - 1, 0, -1):
		var j := hash2(r, i, 4) % (i + 1)
		var t: Variant = plan[i]; plan[i] = plan[j]; plan[j] = t
	# lots along both roads: [dx, dz, quarter turns so the front faces the road]
	var lots := [[13, -9, 0], [-13, -9, 0], [13, 9, 2], [-13, 9, 2], [27, -9, 0], [-27, -9, 0], [27, 9, 2], [-27, 9, 2], [9, 23, 1], [-9, 23, 3], [9, -23, 1], [-9, -23, 3], [9, 36, 1], [-9, 36, 3], [9, -36, 1], [-9, -36, 3]]
	for i in lots.size():
		if i >= plan.size(): break
		var l: Array = lots[i]
		add.call(plan[i], l[0], l[1], l[2])
	for d: Array in [[20, 2], [-20, -2], [2, 15], [-2, -15], [2, 30], [-2, -30]]:
		if st.has("lamp"): add.call(st.lamp[0], d[0], d[1], 0)
	return {"kind": "village", "x": x, "y": h, "z": z, "r": r, "style": style, "pieces": ps}

## Instance of a template centred on (x, z); y is the first level above ground.
func _place(s: Dictionary, x: int, y: int, z: int, rot: int, r: int) -> Dictionary:
	var sz: Array = s.size
	var w := int(sz[0]) if rot % 2 == 0 else int(sz[2])
	var d := int(sz[2]) if rot % 2 == 0 else int(sz[0])
	return {"s": s, "x0": x - w / 2, "y0": y - int(s.get("base", 0)), "z0": z - d / 2, "w": w, "h": int(sz[1]), "d": d, "rot": rot, "r": r, "x": x, "y": y, "z": z, "kind": s.id}

func _choose(list: Array, r: int) -> Dictionary:
	var sum := 0
	for s: Dictionary in list: sum += int(s.get("weight", 5))
	if sum <= 0: return {}
	var p := r % sum
	for s: Dictionary in list:
		p -= int(s.get("weight", 5))
		if p < 0: return s
	return {}

func landmark_in(gx: int, gz: int) -> Dictionary: return _cached("l", gx, gz, _make_landmark.bind(gx, gz))
func _make_landmark(gx: int, gz: int) -> Dictionary:
	var r := rnd(gx, gz, 501)
	if (r >> 12) % 100 >= 78: return {}
	var x := (gx * L_REGION + 2 + r % (L_REGION - 4)) * 16 + 8
	var z := (gz * L_REGION + 2 + (r >> 6) % (L_REGION - 4)) * 16 + 8
	var cb := column(x, z)
	var h := cb & 255
	var bi := (cb >> 8) & 255
	if cb >> 16: return {}
	var wet := h < SEA - 2
	var s := _choose((water_marks if wet else landmarks).get(bi, []), hash2(r, 7, 7))
	if s.is_empty(): return {}
	for v: Dictionary in _villages_near(x >> 4, z >> 4): if Vector2(v.x - x, v.z - z).length() < 76: return {}
	if not wet:
		var hf := int(s.size[0]) / 2
		var lo := h
		var hi := h
		for d: Vector2i in [Vector2i(hf, hf), Vector2i(-hf, hf), Vector2i(hf, -hf), Vector2i(-hf, -hf)]:
			var q := height(x + d.x, z + d.y)
			lo = mini(lo, q); hi = maxi(hi, q)
		if hi - lo > 11 or lo < SEA - 1: return {}
		h = (h + lo) / 2
	if h + int(s.size[1]) - int(s.get("base", 0)) >= Chunk.H - 1: return {}
	return _place(s, x, h + 1, z, (r >> 20) % 4, r)

func under_in(gx: int, gz: int) -> Dictionary: return _cached("u", gx, gz, _make_under.bind(gx, gz))
func _make_under(gx: int, gz: int) -> Dictionary:
	var r := rnd(gx, gz, 502)
	var s := _choose(under, hash2(r, 3, 1))
	if s.is_empty() or (r >> 12) % 100 >= 85: return {}
	var x := (gx * U_REGION + 1 + r % (U_REGION - 2)) * 16 + 8
	var z := (gz * U_REGION + 1 + (r >> 6) % (U_REGION - 2)) * 16 + 8
	var dp: Array = s.get("depth", [10, 30])
	var y := int(dp[0]) + (r >> 16) % maxi(1, int(dp[1]) - int(dp[0]))
	if y + int(s.size[1]) > height(x, z) - 5: y = int(dp[0])
	if y + int(s.size[1]) > height(x, z) - 3: return {}
	return _place(s, x, y, z, (r >> 20) % 4, r)

func sky_in(gx: int, gz: int) -> Dictionary: return _cached("s", gx, gz, _make_sky.bind(gx, gz))
func _make_sky(gx: int, gz: int) -> Dictionary:
	var r := rnd(gx, gz, 503)
	var s := _choose(sky, hash2(r, 3, 1))
	if s.is_empty() or (r >> 12) % 100 >= 45: return {}
	var x := (gx * S_REGION + 2 + r % (S_REGION - 4)) * 16 + 8
	var z := (gz * S_REGION + 2 + (r >> 6) % (S_REGION - 4)) * 16 + 8
	if height(x, z) > 72: return {}
	return _place(s, x, 126 - int(s.size[1]) + int(s.get("base", 0)), z, (r >> 20) % 4, r)

## Every structure of one kind touching the area; used by generation, tests and the locator item.
func structures_near(cx: int, cz: int, reach := 24) -> Array:
	var out := []
	for a: Array in [[L_REGION, landmark_in], [U_REGION, under_in], [S_REGION, sky_in]]:
		var n: int = a[0]
		var e := reach / 16 + 1
		for gz in range(floori((cz - e) / float(n)), floori((cz + e) / float(n)) + 1):
			for gx in range(floori((cx - e) / float(n)), floori((cx + e) / float(n)) + 1):
				var s: Dictionary = a[1].call(gx, gz)
				if not s.is_empty(): out.append(s)
	return out

## Closest structure of a kind ("village", "surface", "under", "sky") around a position.
func locate(kind: String, x: int, z: int) -> Dictionary:
	var n: int = {"village": V_REGION, "under": U_REGION, "sky": S_REGION}.get(kind, L_REGION)
	var f: Callable = {"village": village_in, "under": under_in, "sky": sky_in}.get(kind, landmark_in)
	var gx := floori(x / 16.0 / n)
	var gz := floori(z / 16.0 / n)
	var best := {}
	var bd := INF
	for rad in 6:
		for dz in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dz)) != rad: continue
				var s: Dictionary = f.call(gx + dx, gz + dz)
				if s.is_empty(): continue
				var d := Vector2(s.x - x, s.z - z).length()
				if d < bd: bd = d; best = s
		if not best.is_empty() and rad > 0: break
	return best

func _structures(b: PackedInt32Array, cx: int, cz: int, vs: Array, spawns: Array) -> void:
	if not flat:
		for s: Dictionary in structures_near(cx, cz): _stamp(b, cx, cz, s, spawns)
	for v: Dictionary in vs:
		_roads(b, cx, cz, v, vs)
		for s: Dictionary in v.pieces: _stamp(b, cx, cz, s, spawns)

func _roads(b: PackedInt32Array, cx: int, cz: int, v: Dictionary, vs: Array) -> void:
	var path: int = ids.path
	match v.style:
		"desert": path = ids.sandstone
		"savanna": path = ids.coarse_dirt
		"snow": path = ids.gravel
		"swamp": path = ids.oak_planks
		"hanok": path = ids.stone_bricks
	for c in 256:
		var x: int = cx * 16 + (c & 15)
		var z: int = cz * 16 + (c >> 4)
		var dx := absi(x - v.x)
		var dz := absi(z - v.z)
		if not ((dz <= 1 and dx < 34) or (dx <= 1 and dz < 43)): continue
		if mini(dx, dz) == 1 and hash2(x, z, 8) % 7 == 0: continue
		var h := surface(x, z, vs) & 255
		if h < SEA: b[(SEA << 8) | c] = ids.oak_planks; b[((SEA + 1) << 8) | c] = 0; continue
		b[(h << 8) | c] = path
		for y in range(h + 1, h + 4): b[(y << 8) | c] = 0

func _template(s: Dictionary) -> Dictionary:
	_mx.lock()
	var t: Variant = _tpl.get(s.id)
	if t == null:
		var cells := PackedInt32Array()
		var dt: Array = s.data
		cells.resize(int(s.size[0]) * int(s.size[1]) * int(s.size[2]))
		var i := 0
		for k in range(0, dt.size(), 2):
			var val := int(dt[k])
			for n in int(dt[k + 1]):
				if i < cells.size(): cells[i] = val
				i += 1
		var pals := []
		for rot in 4:
			var pal := PackedInt32Array()
			for n: Variant in s.palette:
				var nm := str(n)
				if n == null or nm == "": pal.append(-1); continue
				if nm == "air": pal.append(0); continue
				var bid: int = ids.get(nm.get_slice("#", 0), -1)
				if bid >= 0:
					var st := int(nm.get_slice("#", 1)) if nm.contains("#") else 0
					bid = Reg.with_state(bid, Shapes.rotate(Reg.blocks[bid].src, st, rot))
				pal.append(bid)
			pals.append(pal)
		t = {"cells": cells, "pals": pals}
		_tpl[s.id] = t
	_mx.unlock()
	return t

func _stamp(b: PackedInt32Array, cx: int, cz: int, p: Dictionary, spawns: Array) -> void:
	var x0: int = maxi(p.x0, cx * 16)
	var x1: int = mini(p.x0 + p.w - 1, cx * 16 + 15)
	var z0: int = maxi(p.z0, cz * 16)
	var z1: int = mini(p.z0 + p.d - 1, cz * 16 + 15)
	if x0 > x1 or z0 > z1: return
	var s: Dictionary = p.s
	var t := _template(s)
	var cells: PackedInt32Array = t.cells
	var pal: PackedInt32Array = t.pals[p.rot]
	var w := int(s.size[0])
	var d := int(s.size[2])
	var rot: int = p.rot
	var found: int = ids.get(str(s.get("foundation", "")), 0)
	var base := int(s.get("base", 0))
	var wet: bool = s.get("place", "") == "water"
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var rx: int = x - p.x0
			var rz: int = z - p.z0
			var u := rx
			var v := rz
			match rot:                    # inverse of (x, z) -> (-z, x)
				1: u = rz; v = d - 1 - rx
				2: u = w - 1 - rx; v = d - 1 - rz
				3: u = w - 1 - rz; v = rx
			var c := ((z & 15) << 4) | (x & 15)
			var ci := v * w + u
			var lowest := -1
			for ty in p.h:
				var val := pal[cells[ci]]
				ci += w * d
				if val < 0: continue
				var y: int = p.y0 + ty
				if lowest < 0 and val > 0 and Reg.t_opaque[val]: lowest = y
				if y < 1 or y >= Chunk.H: continue
				if val == 0 and wet and y <= SEA: val = ids.water
				b[(y << 8) | c] = val
			if found > 0 and lowest >= 0 and lowest <= p.y0 + base:
				for y in range(lowest - 1, maxi(1, lowest - 14), -1):
					var o := b[(y << 8) | c]
					if o != 0 and Reg.t_opaque[o]: break
					b[(y << 8) | c] = found
	for e: Array in s.get("entities", []):
		var ex := float(e[1]) + .5
		var ez := float(e[3]) + .5
		var q := Vector2(ex, ez)
		match rot:
			1: q = Vector2(d - ez, ex)
			2: q = Vector2(w - ex, d - ez)
			3: q = Vector2(ez, w - ex)
		var pos := Vector3(p.x0 + q.x, p.y0 + float(e[2]) + .02, p.z0 + q.y)
		if floori(pos.x) >> 4 == cx and floori(pos.z) >> 4 == cz: spawns.append([e[0], pos])

## Deterministic search for gentle, dry land near the origin.
func find_spawn() -> Vector3i:
	if type == "sky": return Vector3i(8, 65, 8)
	if flat: return Vector3i(8, 51, 8)
	var alt := Vector3i(8, 100, 8)
	for r in range(0, 200):
		for k in (1 if r == 0 else 8):
			var a := TAU * k / 8.0 + r * .3
			var x := int(cos(a) * r * 10) + 8
			var z := int(sin(a) * r * 10) + 8
			var cb := column(x, z)
			var h := cb & 255
			if h <= SEA + 1 or h > 76 or cb >> 16 or _cave_at(x, h, z): continue
			if alt.y == 100: alt = Vector3i(x, h + 1, z)
			var ok := true
			for d: Vector2i in [Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5), Vector2i(12, 0), Vector2i(-12, 0), Vector2i(0, 12), Vector2i(0, -12)]:
				var q := height(x + d.x, z + d.y)
				if absi(q - h) > (2 if d.length() < 6 else 5) or q < SEA: ok = false; break
			var def: Dictionary = bio[(cb >> 8) & 255].def
			if ok and (r > 120 or (def.get("tree_density", 0) > 0 and absf(float(def.get("t", 0))) < .5)): return Vector3i(x, h + 1, z)
	return alt
