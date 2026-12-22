class_name Addons
## Add-on (.ocaddon) and resource-pack (.ocpack) management.
## Both are ZIP files with a manifest.json; see docs/ADDON_GUIDE.md.

const DIR := "user://addons"
const PACK_DIR := "user://resourcepacks"
const GAME_VERSION := "0.2.0"
const MAX_ZIP := 64 * 1024 * 1024
const MAX_FILES := 6000              # a pack that covers every tile and icon has about 2100

static var active: Array = []            # packs loaded for the current world

# ------------------------------------------------------------------ versions
static func parse_version(v: Variant) -> Array:
	var out := []
	var parts := str(v).split("-")[0].split("+")[0].split(".")
	if parts.size() != 3: return []
	for p in parts:
		if not p.is_valid_int() or int(p) < 0: return []
		out.append(int(p))
	return out
static func compare(a: Array, b: Array) -> int:
	for i in 3:
		if a[i] != b[i]: return 1 if a[i] > b[i] else -1
	return 0
## Supports "*", "1.2.3", ">=1.2.3", "<2.0.0", "^1.2.0" and space separated combinations.
static func satisfies(version: String, req: String) -> bool:
	var v := parse_version(version)
	if v.is_empty(): return false
	for r in req.split(" ", false):
		if r == "*": continue
		var op := ""
		for o in [">=", "<=", ">", "<", "^", "="]:
			if r.begins_with(o): op = o; break
		var t := parse_version(r.substr(op.length()))
		if t.is_empty(): return false
		var c := compare(v, t)
		var ok := false
		match op:
			"", "=": ok = c == 0
			">=": ok = c >= 0
			"<=": ok = c <= 0
			">": ok = c > 0
			"<": ok = c < 0
			"^": ok = c >= 0 and v[0] == t[0] and (t[0] > 0 or v[1] == t[1])
		if not ok: return false
	return true

# ------------------------------------------------------------------ manifests
static func validate_manifest(m: Variant) -> String:
	if not m is Dictionary: return "manifest.json 형식이 올바르지 않습니다."
	var id: Variant = m.get("id")
	if not id is String or not RegEx.create_from_string("^[a-z][a-z0-9_]{2,31}$").search(id): return "id는 영문 소문자로 시작하는 3~32자(a-z, 0-9, _)여야 합니다."
	if id == "core": return "예약된 id입니다."
	if not m.get("name") is String or m.name == "": return "name이 필요합니다."
	if parse_version(m.get("version", "")).is_empty(): return "version은 1.2.3 형식이어야 합니다."
	if not m.get("dependencies", {}) is Dictionary: return "dependencies는 객체여야 합니다."
	if not m.get("permissions", []) is Array: return "permissions는 배열이어야 합니다."
	for p: Variant in m.get("permissions", []):
		if not ScriptHost.PERMISSIONS.has(p): return "알 수 없는 권한: %s" % str(p)
	if m.has("game_version") and not satisfies(GAME_VERSION, str(m.game_version)): return "이 게임 버전(%s)과 호환되지 않습니다 (필요: %s)." % [GAME_VERSION, m.game_version]
	return ""

static func _open(path: String) -> Array:            # [ZIPReader, manifest, error]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return [null, {}, "파일을 열 수 없습니다."]
	if f.get_length() > MAX_ZIP: return [null, {}, "파일이 너무 큽니다."]
	f.close()
	var z := ZIPReader.new()
	if z.open(path) != OK: return [null, {}, "압축 파일을 열 수 없습니다."]
	if z.get_files().size() > MAX_FILES: return [null, {}, "파일 개수가 너무 많습니다."]
	if not z.file_exists("manifest.json"):
		if z.file_exists("pack_manifest.json") or z.file_exists("manifest.json.bak"): return [null, {}, "지원하지 않는 외부 형식입니다."]
		return [null, {}, "manifest.json이 없습니다."]
	var m: Variant = JSON.parse_string(z.read_file("manifest.json").get_string_from_utf8())
	if m is Dictionary and m.has("format_version") and m.has("header"): return [z, m, "BEDROCK"]
	return [z, m if m is Dictionary else {}, validate_manifest(m)]

# ------------------------------------------------------------------ install / list / remove
## Returns "" or an error message. An installed add-on with the same id is updated.
static func install(path: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.make_dir_recursive_absolute(PACK_DIR)
	var o := _open(path)
	if o[2] == "BEDROCK": return Bedrock.import_textures(o[0], o[1])
	if o[2] != "": return o[2]
	var m: Dictionary = o[1]
	var pack: bool = m.get("type", "addon") == "resourcepack"
	if not pack:
		var c := load_content(path)
		if c.has("error"): return c.error
	var dst := (PACK_DIR if pack else DIR).path_join(m.id + (".ocpack" if pack else ".ocaddon"))
	var data := FileAccess.get_file_as_bytes(path)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null: return "저장할 수 없습니다."
	f.store_buffer(data)
	f.close()
	return ""

static func installed(packs := false) -> Array:
	var out := []
	var dir := PACK_DIR if packs else DIR
	for fn in DirAccess.get_files_at(dir):
		if not fn.ends_with(".ocpack" if packs else ".ocaddon"): continue
		var o := _open(dir.path_join(fn))
		var m: Dictionary = o[1]
		m.path = dir.path_join(fn)
		m.error = o[2]
		if not m.has("id"): m.id = fn.get_basename()
		if not m.has("name"): m.name = m.id
		out.append(m)
	return out
static func uninstall(id: String, packs := false) -> void:
	var p := (PACK_DIR if packs else DIR).path_join(id + (".ocpack" if packs else ".ocaddon"))
	if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

## Dependency resolution: returns {order: [manifest...], errors: [String...]}.
static func resolve(ids: Array, available: Array) -> Dictionary:
	var by := {}
	for m: Dictionary in available:
		if m.get("error", "") == "": by[m.id] = m
	var order := []
	var errors: Array[String] = []
	var state := {}
	var visit := func(self_: Callable, id: String, from: String) -> bool:
		if state.get(id) == 2: return true
		if state.get(id) == 3: return false
		if state.get(id) == 1: errors.append("순환 의존성: %s" % id); return false
		if not by.has(id):
			errors.append("애드온 '%s' 없음%s" % [id, " (%s에 필요)" % from if from != "" else ""])
			return false
		state[id] = 1
		var ok := true
		var deps: Dictionary = by[id].get("dependencies", {})
		for d: String in deps:
			if by.has(d) and not satisfies(by[d].version, str(deps[d])):
				errors.append("%s에는 %s %s 버전이 필요합니다 (설치됨: %s)" % [id, d, deps[d], by[d].version])
				ok = false
			elif not self_.call(self_, d, id): ok = false
		state[id] = 2 if ok else 3
		if ok: order.append(by[id])
		return ok
	for id: String in ids: visit.call(visit, id, "")
	return {"order": order, "errors": errors}

# ------------------------------------------------------------------ content
## Reads and namespaces a pack: every id it defines becomes "<addon id>:<name>".
static func load_content(path: String) -> Dictionary:
	var o := _open(path)
	if o[2] != "": return {"error": o[2]}
	var z: ZIPReader = o[0]
	var m: Dictionary = o[1]
	var id: String = m.id
	var out := {"id": id, "name": m.name, "version": m.version, "permissions": m.get("permissions", []), "scripts": [], "textures": {}, "sounds": {}}
	var types := {"blocks": TYPE_ARRAY, "items": TYPE_ARRAY, "recipes": TYPE_ARRAY, "entities": TYPE_ARRAY, "loot": TYPE_DICTIONARY, "tags": TYPE_DICTIONARY, "worldgen": TYPE_DICTIONARY, "machines": TYPE_DICTIONARY, "biomes": TYPE_ARRAY, "structures": TYPE_ARRAY}
	for k: String in types:
		if not z.file_exists(k + ".json"): continue
		var v: Variant = JSON.parse_string(z.read_file(k + ".json").get_string_from_utf8())
		if typeof(v) != types[k]: return {"error": "%s.json 형식 오류" % k}
		out[k] = v
	var own := {}
	for k in ["blocks", "items", "entities", "biomes", "structures"]:
		for d: Variant in out.get(k, []):
			if not d is Dictionary or not d.get("id") is String or not RegEx.create_from_string("^[a-z0-9_]{1,40}$").search(d.id): return {"error": "%s.json: 잘못된 id %s" % [k, str(d.get("id") if d is Dictionary else d)]}
			if not d.get("name") is String: return {"error": "%s.json: '%s'에 name이 없습니다" % [k, d.id]}
			own[d.id] = true
	for t: String in out.get("loot", {}): own[t] = true
	for t: String in out.get("machines", {}): own[t] = true
	for b: Dictionary in out.get("blocks", []): if b.get("station") is String: own[b.station] = true
	for f in z.get_files():
		if f.begins_with("textures/") and f.ends_with(".png"):
			var im := Image.new()
			if im.load_png_from_buffer(z.read_file(f)) != OK or im.get_width() > 128 or im.get_height() > 128 or im.get_width() != im.get_height(): return {"error": "텍스처 오류 (정사각형 PNG, 최대 128px): " + f}
			own[f.get_file().get_basename()] = true
			out.textures[id + ":" + f.get_file().get_basename()] = im
		elif f.begins_with("sounds/") and f.ends_with(".wav"): out.sounds[id + ":" + f.get_file().get_basename()] = AudioStreamWAV.load_from_buffer(z.read_file(f))
		elif f.begins_with("sounds/") and f.ends_with(".ogg"): out.sounds[id + ":" + f.get_file().get_basename()] = AudioStreamOggVorbis.load_from_buffer(z.read_file(f))
		elif f.begins_with("scripts/") and f.ends_with(".ocs"): out.scripts.append(z.read_file(f).get_string_from_utf8())
	for s in out.sounds: own[s.get_slice(":", 1)] = true
	var q := func(n: Variant) -> Variant:
		if not n is String: return n
		if n.begins_with("#"): return "#" + id + ":" + n.substr(1) if out.get("tags", {}).has(n.substr(1)) else n
		return id + ":" + n if own.has(n) and not n.contains(":") else n
	for b: Dictionary in out.get("blocks", []):
		if not b.has("tex"): b.tex = b.id
		if b.tex is String: b.tex = q.call(b.tex)
		elif b.tex is Dictionary:
			for f: String in b.tex: b.tex[f] = q.call(b.tex[f])
		if b.has("box") and (not b.box is Array or b.box.size() != 6): return {"error": "blocks.json: '%s' box는 숫자 6개여야 합니다" % b.id}
		for k in ["drop", "loot", "toggles", "grows", "machine", "station"]:
			if b.has(k) and b[k] is String and b[k] != "": b[k] = q.call(b[k])
		b.id = id + ":" + b.id
	for it: Dictionary in out.get("items", []):
		it.texture = q.call(it.get("texture", it.id))
		if it.has("places"): it.places = q.call(it.places)
		it.id = id + ":" + it.id
	for e: Dictionary in out.get("entities", []):
		if not e.get("parts") is Array or e.parts.is_empty(): return {"error": "entities.json: '%s'에 parts가 없습니다" % e.id}
		for pt: Variant in e.parts:
			if not pt is Dictionary or not pt.get("size") is Array or not pt.get("pos") is Array or pt.size.size() != 3 or pt.pos.size() != 3: return {"error": "entities.json: '%s' parts 오류" % e.id}
		for k in ["loot", "food", "sound"]:
			if e.has(k): e[k] = q.call(e[k])
		if not e.has("loot"): e.loot = q.call(e.id)
		e.id = id + ":" + e.id
	var n := 0
	for r: Variant in out.get("recipes", []):
		if not r is Dictionary or not r.get("out") is String or not r.get("in") is Dictionary or r["in"].is_empty(): return {"error": "recipes.json: %d번째 조합법 오류" % (n + 1)}
		r.out = q.call(r.out)
		r.count = clampi(int(r.get("count", 1)), 1, 64)
		r.station = q.call(str(r.get("station", "hand")))
		if not r.station.contains(":") and not Reg.core_stations().has(r.station): return {"error": "recipes.json: 알 수 없는 station '%s'" % r.station}
		if r.has("pattern"):
			if not r.pattern is Array or r.pattern.size() > 3 or not r.get("key") is Dictionary: return {"error": "recipes.json: '%s' pattern/key 오류" % r.out}
			for k: String in r.key: r.key[k] = q.call(r.key[k])
		var ing := {}
		for k: String in r["in"]: ing[q.call(k)] = clampi(int(r["in"][k]), 1, 64)
		r["in"] = ing
		r.id = "%s:r%d" % [id, n]
		n += 1
	var lt := {}
	for t: String in out.get("loot", {}):
		if not out.loot[t] is Array: return {"error": "loot.json: '%s' 오류" % t}
		for e: Variant in out.loot[t]:
			if not e is Dictionary or not e.get("item") is String: return {"error": "loot.json: '%s' 오류" % t}
			e.item = q.call(e.item)
		lt[id + ":" + t] = out.loot[t]
	out.loot = lt
	var tg := {}
	for t: String in out.get("tags", {}): tg[(id + ":" + t) if not Reg.tags.has(t) else t] = out.tags[t].map(q)
	out.tags = tg
	for o2: Variant in out.get("worldgen", {}).get("ores", []):
		if not o2 is Dictionary: return {"error": "worldgen.json 오류"}
		o2.block = q.call(o2.get("block", ""))
		o2.veins = clampi(int(o2.get("veins", 4)), 0, 40)
		o2.size = clampi(int(o2.get("size", 4)), 1, 40)
	var err := _load_world_content(out, id, q)
	if err != "": return {"error": err}
	for src: String in out.scripts:
		var sc := OCScript.new()
		if not sc.compile(src): return {"error": "스크립트 오류 — " + sc.error}
	return out

## Machines, biomes and structures. Returns "" or an error message.
static func _load_world_content(out: Dictionary, id: String, q: Callable) -> String:
	var mc := {}
	for k: String in out.get("machines", {}):
		var m: Variant = out.machines[k]
		if not m is Dictionary or not m.get("name") is String or not m.get("recipes") is Array or m.recipes.is_empty(): return "machines.json: '%s'에는 name과 recipes가 필요합니다" % k
		m.inputs = clampi(int(m.get("inputs", 1)), 1, 9)
		m.fuel = q.call(m.fuel) if m.get("fuel") is String else bool(m.get("fuel", true))
		m.speed = clampf(float(m.get("speed", 1)), .05, 20)
		m.recipes = m.recipes.map(q)
		mc[id + ":" + k] = m
	out.machines = mc
	for b: Dictionary in out.get("biomes", []):
		b.kind = b.get("kind", "land")
		if not b.kind in Reg.core_biome_kinds(): return "biomes.json: '%s' kind는 %s 중 하나여야 합니다" % [b.id, ", ".join(Reg.core_biome_kinds())]
		for k in ["top", "fill", "patch", "rock"]: if b.has(k): b[k] = q.call(b[k])
		for k in ["plants", "flowers", "extra", "ceil", "strata"]:
			if not b.has(k): continue
			if not b[k] is Array: return "biomes.json: '%s' %s는 배열이어야 합니다" % [b.id, k]
			b[k] = b[k].map(func(e: Variant) -> Variant: return [q.call(e[0]), int(e[1])] if e is Array and e.size() == 2 else q.call(e))
		for t: Variant in b.get("trees", []): if not t is Array or t.size() != 2: return "biomes.json: '%s' trees는 [이름, 비중] 목록이어야 합니다" % b.id
		for k in ["t", "h", "w"]: b[k] = clampf(float(b.get(k, 0)), -1, 1)
		if not b.has("tint"): b.tint = [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0], [1.0, 1.0, 1.0]]
		b.id = id + ":" + b.id
	for s: Dictionary in out.get("structures", []):
		if not s.get("place", "surface") in ["surface", "water", "under", "sky"]: return "structures.json: '%s' place 오류" % s.id
		s.place = s.get("place", "surface")
		if s.place in ["surface", "water"] and (not s.get("biomes") is Array or s.biomes.is_empty()): return "structures.json: '%s'에 biomes가 필요합니다" % s.id
		s.biomes = s.get("biomes", []).map(q)
		if s.has("foundation"): s.foundation = q.call(s.foundation)
		if s.has("loot"): s.loot = q.call(s.loot)
		if s.has("layers"):                 # readable form: bottom-up layers of text rows
			if not s.layers is Array or s.layers.is_empty() or not s.get("key") is Dictionary: return "structures.json: '%s' layers/key 오류" % s.id
			var pal := ["", "air"]
			var idx := {" ": 0, ".": 1}
			for ch: String in s.key: idx[ch] = pal.size(); pal.append(q.call(s.key[ch]))
			var d: int = (s.layers[0] as Array).size() if s.layers[0] is Array else 0
			var w: int = str(s.layers[0][0]).length() if d else 0
			var data := []
			for ly: Variant in s.layers:
				if not ly is Array or ly.size() != d: return "structures.json: '%s' 층마다 행 수가 같아야 합니다" % s.id
				for row: Variant in ly:
					if str(row).length() != w: return "structures.json: '%s' 행 길이가 다릅니다: \"%s\"" % [s.id, row]
					for ch in str(row):
						if not idx.has(ch): return "structures.json: '%s' key에 없는 문자 '%s'" % [s.id, ch]
						data.append(idx[ch]); data.append(1)
			s.size = [w, s.layers.size(), d]
			s.palette = pal
			s.data = data
			s.erase("layers")
		if not s.get("size") is Array or s.size.size() != 3 or not s.get("data") is Array or not s.get("palette") is Array: return "structures.json: '%s'에 layers가 필요합니다" % s.id
		if int(s.size[0]) < 1 or int(s.size[1]) < 1 or int(s.size[2]) < 1 or int(s.size[0]) > 48 or int(s.size[2]) > 48 or int(s.size[1]) > 60: return "structures.json: '%s' 크기는 최대 48×60×48입니다" % s.id
		var cells := 0
		for i in range(0, s.data.size() - 1, 2):
			if int(s.data[i]) < 0 or int(s.data[i]) >= s.palette.size() or int(s.data[i + 1]) < 1: return "structures.json: '%s' data 오류" % s.id
			cells += int(s.data[i + 1])
		if cells != int(s.size[0]) * int(s.size[1]) * int(s.size[2]): return "structures.json: '%s' 데이터 크기 불일치" % s.id
		var ents := []
		for e: Variant in s.get("entities", []):
			if not e is Array or e.size() != 4: return "structures.json: '%s' entities는 [id, x, y, z]여야 합니다" % s.id
			ents.append([q.call(e[0]), int(e[1]), int(e[2]), int(e[3])])
		s.entities = ents
		s.weight = clampi(int(s.get("weight", 5)), 1, 100)
		s.id = id + ":" + s.id
	return ""

## Loads the add-ons a world uses. Missing ones are reported, not fatal: their
## blocks turn into placeholders and return once the add-on is installed again.
static func apply(ids: Array, palette: Array) -> Array[String]:
	apply_resource_packs()
	var r := resolve(ids, installed())
	var packs := []
	var errors: Array[String] = r.errors
	for m: Dictionary in r.order:
		var c := load_content(m.path)
		if c.has("error"): errors.append("%s: %s" % [m.id, c.error])
		else: packs.append(c)
	active = packs
	Reg.load_packs(packs, palette)
	return errors
static func describe() -> Array: return active.map(func(a: Dictionary) -> Array: return [a.id, a.version])

# ------------------------------------------------------------------ resource packs
static func apply_resource_packs() -> void:
	Reg.resource_overrides = {}
	for id: Variant in Settings.g("resource_packs"):
		var path := PACK_DIR.path_join(str(id) + ".ocpack")
		if not FileAccess.file_exists(path): continue
		var o := _open(path)
		if o[2] != "": continue
		var z: ZIPReader = o[0]
		for f in z.get_files():
			if not f.begins_with("textures/") or not f.ends_with(".png"): continue
			var im := Image.new()
			if im.load_png_from_buffer(z.read_file(f)) == OK and im.get_width() <= 128:
				var n := f.trim_prefix("textures/").get_basename()
				if im.get_height() != im.get_width(): im.crop(im.get_width(), im.get_width())
				Reg.resource_overrides[n] = im
