extends Node
## Block / item / recipe / loot / entity registry. Core content and add-ons go
## through the same path: a "pack" dictionary merged by load_packs().

signal content_loaded

const CORE_DIR := "res://data/"
enum Shape { NONE, CUBE, CROSS, BOX, FLUID }
enum Layer { OPAQUE, CUTOUT, TRANSLUCENT }

var blocks: Array[Dictionary] = []      # numeric id -> definition
var block_ids := {}                     # string id -> numeric id
var items := {}                         # string id -> definition (blocks included)
var item_order: Array[String] = []
var recipes: Array = []
var recipe_by_id := {}
var by_station := {}                   # station -> recipes
var tags := {}
var loot := {}
var entities := {}
var worldgen := {}
var extra_sounds := {}

# Flat lookup tables used in hot loops / worker threads (never mutated in game).
var t_shape := PackedByteArray()
var t_opaque := PackedByteArray()
var t_opacity := PackedByteArray()
var t_light := PackedByteArray()
var t_solid := PackedByteArray()
var t_layer := PackedByteArray()
var t_fluid := PackedByteArray()        # 0 none, 1 water, 2 lava
var t_level := PackedByteArray()
var t_tex := PackedInt32Array()         # id*6+face -> texture layer
var t_box := PackedFloat32Array()       # id*6 -> x0 y0 z0 x1 y1 z1
var t_replace := PackedByteArray()
var t_random_tick := PackedByteArray()
var t_signal := PackedByteArray()       # 0 none, 1 source, 2 wire, 3 consumer, 4 inverter
var t_special := PackedByteArray()      # needs attention when a chunk loads (growth, automation, spawners)
var t_conn := PackedByteArray()         # 0 none, 1 fence, 2 wall, 3 pane
var t_ctm := PackedByteArray()          # connected texture (16 consecutive layers)
var t_tint := PackedByteArray()         # 0 none, 1 grass, 2 foliage, 3 water
var t_flag := PackedFloat32Array()      # shader flag: kind + 8 * (animation frames - 1)
var t_base := PackedInt32Array()        # state id -> id of state 0
var models: Array = []                  # id -> PackedFloat32Array, 9 floats per box, or null
var machines := {}
var biomes: Array = []
var anims := {}
var effects := {}
var armor_sets := {}
var structures := {}
var engravings := {}

var tile_size := 16
var tile_images := {}                   # name -> Image
var tile_index := {}
var tile_array: Texture2DArray
var _icons := {}
var _icon_index := {}
var _icon_cols := 1
var _icon_size := 32
var _icon_sheet: Texture2D
var _core := {}
var resource_overrides := {}            # active resource packs: name -> Image

func _ready() -> void:
	_core = _load_core()
	load_packs([])

func read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return null
	return JSON.parse_string(f.get_as_text())

func _load_core() -> Dictionary:
	var p := {"id": "core"}
	for k in ["blocks", "items", "recipes", "tags", "loot", "entities", "worldgen", "machines", "biomes", "effects", "engravings", "armor_sets"]:
		p[k] = read_json(CORE_DIR + k + ".json")
	p.structures = read_json(CORE_DIR + "structures.json")
	var meta: Dictionary = read_json(CORE_DIR + "atlas.json")
	var img: Image = (load("res://assets/textures/atlas.png") as Texture2D).get_image()
	if img == null:  # headless dummy renderer keeps no pixels
		img = Image.create_empty(int(meta.columns) * 16, 4096, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	var textures := {}
	var s := int(meta.tile)
	for i in meta.names.size():
		textures[meta.names[i]] = img.get_region(Rect2i(i % int(meta.columns) * s, i / int(meta.columns) * s, s, s))
	p.textures = textures
	anims = meta.get("anims", {})
	var ic: Dictionary = read_json(CORE_DIR + "icons.json")
	_icon_cols = int(ic.columns)
	_icon_size = int(ic.size)
	for i in ic.names.size(): _icon_index[ic.names[i]] = i
	return p

## Rebuilds every table. `palette` is the ordered block-name list stored in a
## world so numeric ids stay stable when add-ons are added or removed.
func load_packs(packs: Array, palette: Array = []) -> void:
	blocks.clear(); block_ids.clear(); items.clear(); item_order.clear(); recipes.clear(); recipe_by_id.clear(); by_station.clear()
	tags.clear(); loot.clear(); entities.clear(); _icons.clear(); extra_sounds.clear()
	tile_images = {}
	worldgen = _core.worldgen.duplicate(true)
	machines = _core.machines.duplicate(true)
	biomes = _core.biomes.duplicate(true)
	effects = _core.effects
	engravings = _core.engravings
	armor_sets = _core.armor_sets
	structures = {}
	var defs := {}
	var order: Array[String] = []
	for p: Dictionary in [_core] + packs:
		for b: Dictionary in p.get("blocks", []):
			defs[b.id] = b
			order.append(b.id)
		tile_images.merge(p.get("textures", {}), true)
		extra_sounds.merge(p.get("sounds", {}), true)
		loot.merge(p.get("loot", {}), true)
		for t in p.get("tags", {}):
			var cur: Array = tags.get(t, [])
			tags[t] = cur + p.tags[t]
		for e: Dictionary in p.get("entities", []): entities[e.id] = e
		for s: Dictionary in p.get("structures", []): structures[s.id] = s
		var wg: Dictionary = p.get("worldgen", {})
		if p.id != "core":
			for k in ["trees", "caves", "height"]:
				if wg.has(k): worldgen[k] = clampf(float(worldgen[k]) * float(wg[k]), 0.0, 3.0)
			worldgen.ores = worldgen.ores + wg.get("ores", [])
			machines.merge(p.get("machines", {}), false)
			for bm: Dictionary in p.get("biomes", []): biomes.append(bm)
	tile_images.merge(resource_overrides, true)
	var names: Array[String] = ["air"]
	var seen := {"air": true}
	var full: Array = palette.duplicate()
	full.append_array(order)
	for n in order:
		for s in range(1, Shapes.count(defs[n])): full.append("%s#%d" % [n, s])
	for n: Variant in full:
		if not seen.has(n):
			seen[n] = true
			names.append(str(n))
	for i in names.size():
		var n := names[i]
		var base := n.get_slice("#", 0)
		var st := int(n.get_slice("#", 1)) if n.contains("#") else 0
		var d: Dictionary
		if n == "air": d = {"id": "air", "name": "공기", "shape": "none", "hidden": true, "solid": false, "replace": true, "hardness": -1}
		elif defs.has(base) and st < Shapes.count(defs[base]):
			d = defs[base].duplicate()
			d.merge(Shapes.state(defs[base], st), true)
			d.id = n
			if st > 0:
				d.hidden = true
				if not d.has("drop"): d.drop = base
		else:
			d = defs["missing"].duplicate()
			d.id = n
			d.name = "알 수 없는 블록 (%s)" % n
			base = n
		d.num = i
		d.src = defs.get(base, {})
		d.base = base
		d.state = st
		blocks.append(d)
		block_ids[n] = i
	for i in blocks.size():
		var d := blocks[i]
		if d.state == 0:
			var ids := PackedInt32Array([i])
			for s in range(1, Shapes.count(defs[d.base]) if defs.has(d.base) else 1): ids.append(block_ids["%s#%d" % [d.base, s]])
			d.states = ids
	for n in order:
		var b: Dictionary = blocks[block_ids[n]]
		var it := {"id": n, "name": b.name, "block": block_ids[n], "stack": 64, "category": b.get("category", "자연")}
		for k in ["fuel", "desc", "food", "places"]: if b.has(k): it[k] = b[k]
		if b.get("hidden", false): it.hidden = true
		_add_item(it)
	for p: Dictionary in [_core] + packs:
		for it: Dictionary in p.get("items", []): _add_item(it.duplicate())
		for r: Dictionary in p.get("recipes", []): _add_recipe(r)
	_build_tables()
	_build_textures()
	content_loaded.emit()

func _add_item(it: Dictionary) -> void:
	it.stack = int(it.get("stack", 64))
	if not it.has("category"): it.category = "재료" if not it.has("food") else "음식"
	if not items.has(it.id): item_order.append(it.id)
	items[it.id] = it

func _add_recipe(r: Dictionary) -> void:
	if not items.has(r.get("out", "")): return
	for k: String in r["in"]:
		if not (tags.has(k.substr(1)) if k.begins_with("#") else items.has(k)): return
	recipes.append(r)
	recipe_by_id[r.id] = r
	by_station.get_or_add(r.station, []).append(r)

## Names add-ons may refer to, whichever packs are active.
func core_stations() -> Array:
	var d := {"hand": 1, "workbench": 1}
	for r: Dictionary in _core.recipes: d[r.station] = 1
	return d.keys()
func core_biome_kinds() -> Array:
	var d := {}
	for b: Dictionary in _core.biomes: d[b.get("kind", "land")] = 1
	return d.keys()

func d_shape(b: Dictionary) -> String: return b.src.get("shape", "cube") if b.has("src") else "cube"
func _build_tables() -> void:
	var n := blocks.size()
	for a: PackedByteArray in [t_shape, t_opaque, t_opacity, t_light, t_solid, t_layer, t_fluid, t_level, t_replace, t_random_tick, t_conn, t_ctm, t_tint, t_signal, t_special]:
		a.resize(n)
		a.fill(0)
	t_tex.resize(n * 6)
	t_box.resize(n * 6)
	t_flag.resize(n)
	t_base.resize(n)
	models.clear()
	models.resize(n)
	tile_index.clear()
	tile_order.clear()
	missing_textures.clear()
	_use_tile("missing")
	var shapes := {"none": Shape.NONE, "cube": Shape.CUBE, "cross": Shape.CROSS, "box": Shape.BOX, "fluid": Shape.FLUID}
	for i in n:
		var b := blocks[i]
		var sh: int = shapes.get(b.get("shape", "cube"), Shape.CUBE)
		b.shape_n = sh
		t_shape[i] = sh
		t_base[i] = block_ids.get(b.base, i)
		var cut: bool = b.get("cutout", false)
		var tr: bool = b.get("translucent", false)
		t_opaque[i] = 1 if sh == Shape.CUBE and not cut and not tr else 0
		t_layer[i] = Layer.TRANSLUCENT if tr else (Layer.CUTOUT if cut or sh == Shape.CROSS or sh == Shape.BOX else Layer.OPAQUE)
		t_opacity[i] = 15 if t_opaque[i] else clampi(int(b.get("opacity", 0)), 0, 15)
		t_light[i] = clampi(int(b.get("light", 0)), 0, 15)
		t_solid[i] = 1 if b.get("solid", sh == Shape.CUBE or sh == Shape.BOX) else 0
		t_replace[i] = 1 if b.get("replace", false) else 0
		t_fluid[i] = {"water": 1, "lava": 2}.get(b.get("fluid", ""), 0)
		t_level[i] = int(b.get("level", 0))
		t_random_tick[i] = 1 if b.has("grows") or b.id == "dirt" or b.id.ends_with("_leaves") else 0
		t_signal[i] = {"source": 1, "wire": 2, "consumer": 3, "inverter": 4}.get(b.get("signal", ""), 0)
		if d_shape(b) in ["door", "trapdoor", "gate"] and t_signal[i] == 0: t_signal[i] = 3
		t_special[i] = 1 if b.has("grows") or b.has("auto") or b.base == "spawner" or b.has("spawner") else 0
		t_conn[i] = int(b.get("conn", 0))
		t_ctm[i] = 1 if b.get("ctm", false) else 0
		t_tint[i] = {"grass": 1, "foliage": 2, "water": 3}.get(b.get("tint", ""), 0)
		var faces: Array = b.get("faces", ["missing", "missing", "missing", "missing", "missing", "missing"])
		var frames := 1
		for f in 6:
			t_tex[i * 6 + f] = _use_tile(faces[f], t_ctm[i] == 1)
			frames = maxi(frames, int(anims.get(faces[f], 1)))
		var kind := 0
		if t_fluid[i] == 1: kind = 2
		elif t_light[i] > 0 and not b.get("dim", false): kind = 1
		elif b.get("sway", sh == Shape.CROSS): kind = 3
		t_flag[i] = kind + 8 * (frames - 1)
		var bx: Array = b.get("box", [0, 0, 0, 1, 1, 1])
		for k in 6: t_box[i * 6 + k] = clampf(float(bx[k]), 0.0, 1.0)
		if sh == Shape.BOX:
			var m := PackedFloat32Array()
			for q: Array in b.get("model", [bx]):
				for k in 9: m.append(float(q[k]) if k < q.size() else 0.0)
			models[i] = m

var tile_order: Array[String] = []      # texture layer -> tile name
var missing_textures: Array[String] = []

## Gives a tile (and its animation frames / connected variants) a texture layer.
func _use_tile(name_: String, ctm := false) -> int:
	var key := name_ + ("~c" if ctm else "")
	if tile_index.has(key): return tile_index[key]
	if not tile_images.has(name_.get_slice("~", 0)):
		if not missing_textures.has(name_): missing_textures.append(name_)
		return 0
	var at := tile_order.size()
	tile_index[key] = at
	if ctm:
		for m in 16: tile_order.append("%s~c%d" % [name_, m])
		return at
	tile_order.append(name_)
	for k in range(1, int(anims.get(name_, 1))): tile_order.append("%s@%d" % [name_, k])
	return at

## Image of a tile name including derived ones: "~r" rotated, "~cN" connected.
func tile_image(name_: String) -> Image:
	var base := name_.get_slice("~", 0)
	var im: Image = tile_images.get(base, tile_images.get(base.get_slice("@", 0), tile_images["missing"]))
	im = im.duplicate()
	if im.is_compressed(): im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	var ex := name_.get_slice("~", 1) if name_.contains("~") else ""
	if ex == "r": im.rotate_90(CLOCKWISE)
	elif ex.begins_with("c"):
		# remove the frame on sides that touch the same block (bits: left, right, bottom, top)
		var m := int(ex.substr(1))
		var s := im.get_width()
		var e := maxi(1, s / 16)
		var src := im.duplicate()
		for q in s:
			for w in e:
				if m & 1 and q >= e and q < s - e: im.set_pixel(w, q, src.get_pixel(e + 1, q))
				if m & 2 and q >= e and q < s - e: im.set_pixel(s - 1 - w, q, src.get_pixel(s - e - 2, q))
				if m & 4 and q >= e and q < s - e: im.set_pixel(q, s - 1 - w, src.get_pixel(q, s - e - 2))
				if m & 8 and q >= e and q < s - e: im.set_pixel(q, w, src.get_pixel(q, e + 1))
	return im

func _build_textures() -> void:
	if DisplayServer.get_name() == "headless": return
	tile_size = 16
	for k in tile_order: tile_size = clampi(maxi(tile_size, tile_image(k).get_width()), 16, max_tile) if not resource_overrides.is_empty() else 16
	var imgs: Array[Image] = []                     # pages of 4x4 tiles, see block_common.gdshaderinc
	var n := 0
	for k in tile_order:
		var im := tile_image(k)
		if im.get_width() != tile_size or im.get_height() != tile_size: im.resize(tile_size, tile_size, Image.INTERPOLATE_NEAREST)
		if im.get_format() != Image.FORMAT_RGBA8:
			im = im.duplicate()
			im.convert(Image.FORMAT_RGBA8)
		if n % 16 == 0: imgs.append(Image.create_empty(tile_size * 4, tile_size * 4, false, Image.FORMAT_RGBA8))
		imgs[-1].blit_rect(im, Rect2i(0, 0, tile_size, tile_size), Vector2i(n % 4, n / 4 % 4) * tile_size)
		n += 1
	for pg in imgs: pg.generate_mipmaps()
	tile_array = Texture2DArray.new()
	tile_array.create_from_images(imgs)

var max_tile := 64                      # lowered on memory-limited devices

# ------------------------------------------------------------------ helpers
func bid(name: String) -> int: return block_ids.get(name, 0)
## Name without the state suffix; sname() keeps it.
func bname(id: int) -> String: return blocks[id].base
func sname(id: int) -> String: return blocks[id].id
func with_state(id: int, s: int) -> int:
	var st: PackedInt32Array = blocks[t_base[id]].states
	return st[s] if s >= 0 and s < st.size() else st[0]
func item(id: String) -> Dictionary: return items.get(id, {})
func item_name(id: String) -> String: return items.get(id, {}).get("name", id)
func matches(ingredient: String, id: String) -> bool:
	return tags.get(ingredient.substr(1), []).has(id) if ingredient.begins_with("#") else ingredient == id
func ingredient_name(k: String) -> String:
	if not k.begins_with("#"): return item_name(k)
	return worldgen.get("tag_names", {}).get(k.substr(1), "아무 " + item_name(tags.get(k.substr(1), [""])[0]))
func ingredient_icon(k: String) -> Texture2D:
	return icon(tags[k.substr(1)][0] if k.begins_with("#") else k)

func can_harvest(block: int, tool_id: String) -> bool:
	var b := blocks[block]
	if int(b.get("tier", 0)) == 0: return true
	var it := item(tool_id)
	return it.get("tool", "") == b.get("tool", "") and int(it.get("tier", 0)) >= int(b.tier)

## Seconds needed to break a block; INF = unbreakable. Shared by client and server.
func break_time(block: int, tool_id: String, in_water := false, bonus := 1.0) -> float:
	var b := blocks[block]
	var h := float(b.get("hardness", 1.0))
	if h < 0: return INF
	var speed := 1.0
	var it := item(tool_id)
	if it.get("tool", "") != "" and it.tool == b.get("tool", ""): speed = float(it.get("speed", 2.0))
	if in_water: speed *= 0.3
	speed *= bonus
	return h * (1.5 if can_harvest(block, tool_id) else 4.0) / speed

func roll_loot(table: String, rng: RandomNumberGenerator, luck := 0) -> Array:
	var out := []
	for e: Dictionary in loot.get(table, []):
		if rng.randf() <= float(e.get("chance", 1.0)) * (1.0 + luck * .25):
			var n := rng.randi_range(int(e.get("min", 1)), int(e.get("max", 1)))
			if n > 0 and items.has(e.item): out.append({"id": e.item, "n": n})
	return out

## Digging speed multiplier from the "efficiency" engraving and haste.
static func dig_bonus(eff: int, haste: int) -> float: return (1.0 + eff * .35) * (1.0 + haste * .25)
func is_ripe(id: int) -> bool:
	var b := blocks[id]
	return b.base in ["wheat_3", "yam_3"] or (b.has("src") and b.src.has("stages") and not b.src.has("stem") and b.state == int(b.src.stages) - 1)
func after_harvest(id: int) -> int:
	var b := blocks[id]
	if b.base == "wheat_3": return bid("wheat_0")
	if b.base == "yam_3": return bid("yam_0")
	return with_state(id, int(b.src.get("regrow", 0)))
func machine_speed(kind: String, r: Dictionary) -> float:
	var m: Dictionary = machines.get(kind, {})
	return float(m.get("speed", 1.0))

func block_drops(block: int, tool_id: String, rng: RandomNumberGenerator, fortune := 0, silk := false) -> Array:
	var b := blocks[block]
	if b.has("src") and b.src.get("shape", "") == "door" and b.state & 8: return []
	if not can_harvest(block, tool_id): return []
	if silk and items.has(b.base) and not items[b.base].get("hidden", false) and not b.has("stages"): return [{"id": b.base, "n": int(b.get("count", 1))}]
	if b.get("loot", "") != "" and tool_id == "shears" and (b.get("cutout", false) or b.get("shearable", false)): return [{"id": b.base, "n": 1}]
	var out := []
	if b.get("loot", "") != "": out = roll_loot(b.loot, rng, fortune)
	var d: String = b.get("drop", b.base)
	if d != "" and items.has(d): out.append({"id": d, "n": int(b.get("count", 1)) + (rng.randi_range(0, fortune) if fortune and d != b.base and b.id.contains("_ore") else 0)})
	return out

func fuel_time(id: String) -> float: return float(items.get(id, {}).get("fuel", 0))
func smelt_recipe(id: String) -> Dictionary: return machine_recipe("furnace", [{"id": id, "n": 64}])

## First recipe of a machine satisfied by its input slots ({} if none).
func machine_recipe(kind: String, slots: Array) -> Dictionary:
	var m: Dictionary = machines.get(kind, {})
	var have := 0
	for s: Variant in slots: if s != null: have += 1
	if have == 0: return {}
	for st: String in m.get("recipes", [kind]):
		for r: Dictionary in by_station.get(st, []):
			if r["in"].size() != have or m.has("group") and r.get("group", "") != m.group: continue
			var ok := true
			for k: String in r["in"]:
				var n := 0
				for s: Variant in slots: if s != null and matches(k, s.id): n += s.n
				if n < int(r["in"][k]): ok = false; break
			if ok: return r
	return {}
func machine_accepts(kind: String, id: String) -> bool:
	for st: String in machines.get(kind, {}).get("recipes", [kind]):
		for r: Dictionary in by_station.get(st, []):
			if machines[kind].has("group") and r.get("group", "") != machines[kind].group: continue
			for k: String in r["in"]: if matches(k, id): return true
	return false

## Shaped / shapeless match of a w x w crafting grid. Returns the recipe or {}.
## Best match wins: shaped before shapeless, exact items before tags.
func grid_recipe(grid: Array, w: int, station: String) -> Dictionary:
	var x0 := 9
	var x1 := -1
	var y0 := 9
	var y1 := -1
	var cnt := 0
	for i in grid.size():
		if grid[i] != null:
			cnt += 1
			x0 = mini(x0, i % w); x1 = maxi(x1, i % w); y0 = mini(y0, i / w); y1 = maxi(y1, i / w)
	if cnt == 0: return {}
	var best := {}
	var score := -1
	for st: String in (["hand"] if station == "hand" else ["hand", station]):
		for r: Dictionary in by_station.get(st, []):
			var ok := true
			var sc := 0
			if r.has("pattern"):
				var pt: Array = r.pattern
				if pt.size() != y1 - y0 + 1 or str(pt[0]).length() != x1 - x0 + 1: continue
				ok = _shape_ok(grid, w, x0, y0, r, false) or _shape_ok(grid, w, x0, y0, r, true)
				sc = 2
			else:
				var total := 0
				for k: String in r["in"]: total += int(r["in"][k])
				if total != cnt: continue
				for k: String in r["in"]:
					var n := 0
					for s: Variant in grid: if s != null and matches(k, s.id): n += 1
					if n != int(r["in"][k]): ok = false; break
			if not ok: continue
			if not str(r["in"].keys()).contains("#"): sc += 1
			if sc > score: score = sc; best = r
	return best
func _shape_ok(grid: Array, w: int, x0: int, y0: int, r: Dictionary, mirror: bool) -> bool:
	for y in r.pattern.size():
		var row: String = r.pattern[y]
		for x in row.length():
			var c := row[row.length() - 1 - x if mirror else x]
			var s: Variant = grid[(y + y0) * w + x + x0]
			if (s == null) != (c == " ") or (s != null and not matches(r.key[c], s.id)): return false
	return true

# ------------------------------------------------------------------ icons
func icon(id: String) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var t: Texture2D
	if _icon_index.has(id) and not _overridden(id):
		if _icon_sheet == null: _icon_sheet = load("res://assets/textures/icons.png")
		var a := AtlasTexture.new()
		a.atlas = _icon_sheet
		var i: int = _icon_index[id]
		a.region = Rect2(i % _icon_cols * _icon_size, i / _icon_cols * _icon_size, _icon_size, _icon_size)
		a.filter_clip = true
		t = a
	else: t = ImageTexture.create_from_image(render_icon(id))
	_icons[id] = t
	return t

func _overridden(id: String) -> bool:
	if resource_overrides.is_empty(): return false
	var it := item(id)
	if resource_overrides.has(it.get("texture", id)): return true
	if it.has("block"):
		for f in 6: if resource_overrides.has(tile_order[t_tex[it.block * 6 + f]]): return true
	return false

## Runtime icon for add-on content and resource-pack overrides.
func render_icon(id: String) -> Image:
	var it := item(id)
	if not it.has("block"): return tile_images.get(it.get("texture", id), tile_images["missing"])
	var b: int = it.block
	if t_shape[b] == Shape.CROSS or b == 0 or blocks[b].get("flat_icon", false) or blocks[b].has("conn") and t_conn[b] == 3: return _tile(b, 4)
	return _iso(b)

func _tile(b: int, f: int) -> Image: return tile_image(tile_order[t_tex[b * 6 + f]])

## Orthographic ray cast through the block model, seen from (+x, +y, +z).
func _iso(b: int) -> Image:
	var im := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var bs: PackedFloat32Array = models[b] if models[b] != null else PackedFloat32Array([0, 0, 0, 1, 1, 1, 0, 0, 0])
	var tx := []
	for f in 6: tx.append(_tile(b, f))
	var r := Vector3(1, 0, -1) * 0.7071
	var u := Vector3(-1, 2, -1) * 0.40825
	var d := Vector3(-1, -1, -1) * 0.57735
	for py in 32:
		for px in 32:
			var o := Vector3(.5, .5, .5) - d * 4 + r * ((px + .5) / 32 - .5) * 1.5 + u * (.5 - (py + .5) / 32) * 1.72
			var best := INF
			var col := Color(0, 0, 0, 0)
			for k in range(0, bs.size(), 9):
				var tn := -INF
				var tf := INF
				var ax := 0
				for a in 3:
					var t0 := (bs[k + 3 + a] - o[a]) / d[a]
					if t0 > tn: tn = t0; ax = a
					tf = minf(tf, (bs[k + a] - o[a]) / d[a])
				if tn >= tf or tn >= best: continue
				var h := o + d * tn - Vector3(bs[k + 6], bs[k + 7], bs[k + 8])
				var im2: Image = tx[ax * 2]
				var s := im2.get_width()
				var uv := Vector2(1 - h.z, 1 - h.y) if ax == 0 else (Vector2(h.x, h.z) if ax == 1 else Vector2(h.x, 1 - h.y))
				var c := im2.get_pixel(clampi(int(uv.x * s), 0, s - 1), clampi(int(uv.y * s), 0, s - 1))
				if c.a < .1: continue
				best = tn
				var m: float = [.62, 1.0, .82][ax]
				col = Color(c.r * m, c.g * m, c.b * m, maxf(c.a, .75))
			if col.a > 0: im.set_pixel(px, py, col)
	return im

## Bounding boxes used for collision / picking, in block space.
func boxes(id: int, mask := 0, collide := false) -> Array[AABB]:
	var out: Array[AABB] = []
	var c := t_conn[id]
	var m: Variant = models[id]
	if c > 0:
		var top := 1.5 if collide and c < 3 else 1.0
		for g in 5:
			if g == 0 or mask & (1 << (g - 1)):
				for q: Array in Shapes.CONN[c][g]: out.append(AABB(Vector3(q[0], 0 if collide else q[1], q[2]), Vector3(q[3] - q[0], (top if collide else q[4] - q[1]), q[5] - q[2])))
	elif m != null:
		for k in range(0, m.size(), 9):
			var a := Vector3(m[k], m[k + 1], m[k + 2])
			out.append(AABB(a, Vector3(m[k + 3], m[k + 4], m[k + 5]) - a))
	else: out.append(AABB(Vector3.ZERO, Vector3.ONE))
	return out

## Does a connected shape of kind `c` join onto neighbour `n`?
func joins(c: int, n: int) -> bool: return t_opaque[n] == 1 or t_conn[n] == c or (t_conn[n] > 0 and c != 3 and t_conn[n] != 3) or blocks[n].get("joins", false)
