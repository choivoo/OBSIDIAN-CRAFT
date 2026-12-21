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

var tile_size := 16
var tile_images := {}                   # name -> Image
var tile_index := {}
var tile_array: Texture2DArray
var _icons := {}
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
	for k in ["blocks", "items", "recipes", "tags", "loot", "entities", "worldgen"]:
		p[k] = read_json(CORE_DIR + k + ".json")
	var meta: Dictionary = read_json(CORE_DIR + "atlas.json")
	var img: Image = (load("res://assets/textures/atlas.png") as Texture2D).get_image()
	if img == null:  # headless dummy renderer keeps no pixels
		img = Image.create_empty(int(meta.columns) * 16, 1024, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	var textures := {}
	var s := int(meta.tile)
	for i in meta.names.size():
		textures[meta.names[i]] = img.get_region(Rect2i(i % int(meta.columns) * s, i / int(meta.columns) * s, s, s))
	p.textures = textures
	return p

## Rebuilds every table. `palette` is the ordered block-name list stored in a
## world so numeric ids stay stable when add-ons are added or removed.
func load_packs(packs: Array, palette: Array = []) -> void:
	blocks.clear(); block_ids.clear(); items.clear(); item_order.clear(); recipes.clear(); recipe_by_id.clear()
	tags.clear(); loot.clear(); entities.clear(); _icons.clear(); extra_sounds.clear()
	tile_images = {}
	worldgen = _core.worldgen.duplicate(true)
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
		var wg: Dictionary = p.get("worldgen", {})
		if p.id != "core":
			for k in ["trees", "caves", "height"]:
				if wg.has(k): worldgen[k] = clampf(float(worldgen[k]) * float(wg[k]), 0.0, 3.0)
			worldgen.ores = worldgen.ores + wg.get("ores", [])
	tile_images.merge(resource_overrides, true)
	var names: Array[String] = ["air"]
	for n in palette:
		if n != "air": names.append(str(n))
	for n in order:
		if not names.has(n): names.append(n)
	for i in names.size():
		var n := names[i]
		var d: Dictionary
		if n == "air": d = {"id": "air", "name": "공기", "shape": "none", "hidden": true, "solid": false, "replace": true, "hardness": -1}
		elif defs.has(n): d = defs[n].duplicate()
		else:
			d = defs["missing"].duplicate()
			d.id = n
			d.name = "알 수 없는 블록 (%s)" % n
		d.num = i
		blocks.append(d)
		block_ids[n] = i
	for n in order:
		var b: Dictionary = blocks[block_ids[n]]
		var it := {"id": n, "name": b.name, "block": block_ids[n], "stack": 64, "category": b.get("category", "자연")}
		if b.has("fuel"): it.fuel = b.fuel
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

func _build_tables() -> void:
	var n := blocks.size()
	for a: PackedByteArray in [t_shape, t_opaque, t_opacity, t_light, t_solid, t_layer, t_fluid, t_level, t_replace, t_random_tick]:
		a.resize(n)
		a.fill(0)
	t_tex.resize(n * 6)
	t_box.resize(n * 6)
	tile_index.clear()
	for k in tile_images: tile_index[k] = tile_index.size()
	var shapes := {"none": Shape.NONE, "cube": Shape.CUBE, "cross": Shape.CROSS, "box": Shape.BOX, "fluid": Shape.FLUID}
	for i in n:
		var b := blocks[i]
		var sh: int = shapes.get(b.get("shape", "cube"), Shape.CUBE)
		b.shape_n = sh
		t_shape[i] = sh
		var cut: bool = b.get("cutout", false)
		var tr: bool = b.get("translucent", false)
		t_opaque[i] = 1 if sh == Shape.CUBE and not cut and not tr else 0
		t_layer[i] = Layer.TRANSLUCENT if tr else (Layer.CUTOUT if cut or sh == Shape.CROSS or sh == Shape.BOX else Layer.OPAQUE)
		t_opacity[i] = clampi(int(b.get("opacity", 15 if t_opaque[i] else 0)), 0, 15)
		t_light[i] = clampi(int(b.get("light", 0)), 0, 15)
		t_solid[i] = 1 if b.get("solid", sh == Shape.CUBE or sh == Shape.BOX) else 0
		t_replace[i] = 1 if b.get("replace", false) else 0
		t_fluid[i] = {"water": 1, "lava": 2}.get(b.get("fluid", ""), 0)
		t_level[i] = int(b.get("level", 0))
		t_random_tick[i] = 1 if b.has("grows") or b.id in ["grass", "dirt", "farmland"] or b.id.ends_with("_leaves") else 0
		var tex: Variant = b.get("tex", b.id)
		for f in 6:
			var tn: String
			if tex is String: tn = tex
			else: tn = tex.get("top" if f == 2 else ("bottom" if f == 3 else "side"), tex.get("side", "bedrock"))
			t_tex[i * 6 + f] = tile_index.get(tn, tile_index.get("bedrock", 0))
		var bx: Array = b.get("box", [0, 0, 0, 1, 1, 1])
		for k in 6: t_box[i * 6 + k] = clampf(float(bx[k]), 0.0, 1.0)

func _build_textures() -> void:
	if DisplayServer.get_name() == "headless": return
	tile_size = 16
	for k in tile_images: tile_size = clampi(maxi(tile_size, tile_images[k].get_width()), 16, 64)
	var imgs: Array[Image] = []
	for k in tile_images:
		var im: Image = tile_images[k].duplicate()
		if im.is_compressed(): im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		if im.get_width() != tile_size or im.get_height() != tile_size: im.resize(tile_size, tile_size, Image.INTERPOLATE_NEAREST)
		im.fix_alpha_edges()
		im.generate_mipmaps()
		imgs.append(im)
	tile_array = Texture2DArray.new()
	tile_array.create_from_images(imgs)

# ------------------------------------------------------------------ helpers
func bid(name: String) -> int: return block_ids.get(name, 0)
func bname(id: int) -> String: return blocks[id].id
func item(id: String) -> Dictionary: return items.get(id, {})
func item_name(id: String) -> String: return items.get(id, {}).get("name", id)
func matches(ingredient: String, id: String) -> bool:
	return tags.get(ingredient.substr(1), []).has(id) if ingredient.begins_with("#") else ingredient == id
func ingredient_name(k: String) -> String:
	if not k.begins_with("#"): return item_name(k)
	return {"planks": "아무 판자", "logs": "아무 통나무", "stone": "조약돌/심층암", "coal": "석탄/숯", "wool": "아무 양털"}.get(k.substr(1), k)
func ingredient_icon(k: String) -> Texture2D:
	return icon(tags[k.substr(1)][0] if k.begins_with("#") else k)

func can_harvest(block: int, tool_id: String) -> bool:
	var b := blocks[block]
	if int(b.get("tier", 0)) == 0: return true
	var it := item(tool_id)
	return it.get("tool", "") == b.get("tool", "") and int(it.get("tier", 0)) >= int(b.tier)

## Seconds needed to break a block; INF = unbreakable. Shared by client and server.
func break_time(block: int, tool_id: String, in_water := false) -> float:
	var b := blocks[block]
	var h := float(b.get("hardness", 1.0))
	if h < 0: return INF
	var speed := 1.0
	var it := item(tool_id)
	if it.get("tool", "") != "" and it.tool == b.get("tool", ""): speed = float(it.get("speed", 2.0))
	if in_water: speed *= 0.3
	return h * (1.5 if can_harvest(block, tool_id) else 4.0) / speed

func roll_loot(table: String, rng: RandomNumberGenerator) -> Array:
	var out := []
	for e: Dictionary in loot.get(table, []):
		if rng.randf() <= float(e.get("chance", 1.0)):
			var n := rng.randi_range(int(e.get("min", 1)), int(e.get("max", 1)))
			if n > 0 and items.has(e.item): out.append({"id": e.item, "n": n})
	return out

func block_drops(block: int, tool_id: String, rng: RandomNumberGenerator) -> Array:
	var b := blocks[block]
	if not can_harvest(block, tool_id): return []
	if b.has("loot") and tool_id == "shears" and b.get("cutout", false): return [{"id": b.id, "n": 1}]
	var out := []
	if b.has("loot"): out = roll_loot(b.loot, rng)
	var d: String = b.get("drop", b.id)
	if d != "" and items.has(d): out.append({"id": d, "n": 1})
	return out

func fuel_time(id: String) -> float: return float(items.get(id, {}).get("fuel", 0))
func smelt_recipe(id: String) -> Dictionary:
	for r: Dictionary in recipes:
		if r.station == "furnace":
			for k: String in r["in"]:
				if matches(k, id): return r
	return {}

# ------------------------------------------------------------------ icons
func icon(id: String) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var it := item(id)
	var im: Image
	if it.has("block"):
		var b: int = it.block
		if t_shape[b] == Shape.CROSS or b == 0: im = _tile(b, 4)
		elif t_shape[b] == Shape.BOX and (b == bid("door_x") or b == bid("torch")): im = _tile(b, 4)
		else: im = _iso(b)
	else: im = tile_images.get(it.get("texture", id), tile_images["missing" if tile_images.has("missing") else "bedrock"])
	var t := ImageTexture.create_from_image(im)
	_icons[id] = t
	return t

func _tile(b: int, f: int) -> Image: return tile_images[tile_images.keys()[t_tex[b * 6 + f]]]

func _iso(b: int) -> Image:
	var im := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var top := _tile(b, 2)
	var side := _tile(b, 4)
	var h := t_box[b * 6 + 4]
	var ts := float(top.get_width())
	var ss := float(side.get_width())
	for y in 32:
		for x in 32:
			var u := (x + 0.5 - 16.0) / 15.0
			var v := (y + 0.5) / 31.0 * 2.0 - 1.0 - (1.0 - h)
			var a := absf(u)
			if a > 1.0: continue
			var c := Color(0, 0, 0, 0)
			var tp := v + 1.0                      # diamond spans v in [-1, 0]
			if tp >= a * 0.5 and tp <= 1.0 - a * 0.5:
				c = top.get_pixel(int(clampf((tp + u * 0.5) * ts, 0, ts - 1)), int(clampf((tp - u * 0.5) * ts, 0, ts - 1)))
			elif tp > 1.0 - a * 0.5 and tp <= 1.0 - a * 0.5 + h:
				var q := (tp - (1.0 - a * 0.5)) + (1.0 - h)
				c = side.get_pixel(int(clampf((u + 1.0 if u < 0 else u) * ss, 0, ss - 1)), int(clampf(q * ss, 0, ss - 1)))
				var m := 0.8 if u < 0 else 0.6
				c = Color(c.r * m, c.g * m, c.b * m, c.a)
			if c.a > 0: im.set_pixel(x, y, c)
	return im
