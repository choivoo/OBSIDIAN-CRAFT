class_name WorldStore
extends RefCounted
## On-disk world. Every file is written atomically with a SHA-256 checksum and
## the previous version kept as .bak; damaged files fall back to that copy.

const ROOT := "user://worlds"
const BACKUPS := "user://backups"
const MAGIC := "OCW1"
const FORMAT := 1
const REGION := 8

var dir: String
var meta := {}
var recovered: Array[String] = []           # files restored from .bak
var damaged: Array[String] = []             # files lost completely
var _regions := {}
var _dirty := {}

func _init(world_id: String) -> void: dir = ROOT.path_join(world_id)

# ------------------------------------------------------------------ checked files
static func write_checked(path: String, data: Variant) -> Error:
	var raw := var_to_bytes(data)
	var body := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null: return FileAccess.get_open_error()
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(raw.size())
	f.store_buffer(_sha(body))
	f.store_buffer(body)
	var err := f.get_error()
	f.close()
	if err != OK: return err
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path)

static func _sha(b: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	if b.size() > 0: h.update(b)
	return h.finish()

static func read_one(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 41: return null
	if f.get_buffer(4).get_string_from_ascii() != MAGIC: return null
	var n := f.get_32()
	var sum := f.get_buffer(32)
	var body := f.get_buffer(f.get_length() - 40)
	if n > 512 * 1024 * 1024 or _sha(body) != sum: return null
	var raw := body.decompress(n, FileAccess.COMPRESSION_ZSTD)
	return bytes_to_var(raw) if raw.size() == n else null

func read(name: String) -> Variant:
	var p := dir.path_join(name)
	var v: Variant = read_one(p)
	if v != null: return v
	var b: Variant = read_one(p + ".bak")
	if b != null:
		recovered.append(name)
		return b
	if FileAccess.file_exists(p): damaged.append(name)
	return null
func write(name: String, v: Variant) -> Error: return write_checked(dir.path_join(name), v)

# ------------------------------------------------------------------ chunks
static func pack_blocks(b: PackedInt32Array) -> PackedByteArray: return b.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD)
static func unpack_blocks(p: PackedByteArray) -> PackedInt32Array:
	var raw := p.decompress(Chunk.SIZE * 4, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != Chunk.SIZE * 4: return PackedInt32Array()
	var b := raw.to_int32_array()
	var n := Reg.blocks.size()
	for i in b.size():
		if b[i] < 0 or b[i] >= n: b[i] = 0
	return b

func _region(k: Vector2i) -> Dictionary:
	var r := Vector2i(floori(float(k.x) / REGION), floori(float(k.y) / REGION))
	if not _regions.has(r):
		var v: Variant = read("r.%d.%d.dat" % [r.x, r.y])
		_regions[r] = v if v is Dictionary else {}
	return _regions[r]
func get_chunk(k: Vector2i) -> PackedByteArray: return _region(k).get(k, PackedByteArray())
func put_chunk(k: Vector2i, blocks: PackedInt32Array) -> void:
	_region(k)[k] = pack_blocks(blocks)
	_dirty[Vector2i(floori(float(k.x) / REGION), floori(float(k.y) / REGION))] = true
func flush() -> Error:
	for r: Vector2i in _dirty.keys():
		var e := write("r.%d.%d.dat" % [r.x, r.y], _regions[r])
		if e != OK: return e
		_dirty.erase(r)
	return write("level.dat", meta)

# ------------------------------------------------------------------ world list
static func list() -> Array:
	var out := []
	for d in DirAccess.get_directories_at(ROOT):
		var s := WorldStore.new(d)
		var m: Variant = s.read("level.dat")
		if m is Dictionary: out.append({"id": d, "meta": m, "recovered": not s.recovered.is_empty()})
		else: out.append({"id": d, "meta": {"name": d, "broken": true, "played": 0}, "recovered": false})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.meta.get("played", 0) > b.meta.get("played", 0))
	return out

static func new_id(name: String) -> String:
	var base := ""
	for ch in name.to_lower():
		base += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return "%s_%s" % [base.left(24), Crypto.new().generate_random_bytes(4).hex_encode()]

static func create(name: String, seed_text: String, mode: String, opts := {}) -> WorldStore:
	var s := WorldStore.new(new_id(name))
	DirAccess.make_dir_recursive_absolute(s.dir)
	var sd := int(seed_text) if seed_text.is_valid_int() else (hash(seed_text) if seed_text != "" else randi())
	s.meta = {"format": FORMAT, "gen_version": WorldGenerator.VERSION, "name": name, "seed": sd, "mode": mode, "type": opts.get("type", "normal"),
		"difficulty": opts.get("difficulty", 2), "created": int(Time.get_unix_time_from_system()), "played": int(Time.get_unix_time_from_system()),
		"time": 0.05, "day": 1, "weather": "clear", "addons": opts.get("addons", []), "palette": [], "worldgen": {}, "ops": [], "bans": [], "rules": {"pvp": false, "keep_inventory": false, "mobs": true}}
	s.write("level.dat", s.meta)
	return s

static func open(id: String) -> WorldStore:
	var s := WorldStore.new(id)
	var m: Variant = s.read("level.dat")
	if not m is Dictionary or int(m.get("format", 0)) > FORMAT: return null
	s.meta = m
	return s

static func rename(id: String, name: String) -> void:
	var s := open(id)
	if s:
		s.meta.name = name
		s.write("level.dat", s.meta)

static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for f in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path): remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)
static func delete(id: String) -> void:
	if id != "" and not id.contains("/") and not id.contains(".."): remove_tree(ROOT.path_join(id))

# ------------------------------------------------------------------ export / import / backup
static func export_to(id: String, path: String) -> Error:
	var z := ZIPPacker.new()
	var e := z.open(path)
	if e != OK: return e
	z.start_file("obsidian_craft_world.json")
	z.write_file(JSON.stringify({"format": FORMAT, "game": "Obsidian Craft"}).to_utf8_buffer())
	z.close_file()
	var src := ROOT.path_join(id)
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".tmp") or f.ends_with(".bak"): continue
		z.start_file("world/" + f)
		var fp := src.path_join(f)
		if f.ends_with(".dat") and read_one(fp) == null and read_one(fp + ".bak") != null: fp += ".bak"      # never archive a damaged copy
		z.write_file(FileAccess.get_file_as_bytes(fp))
		z.close_file()
	return z.close()

## Returns [world_id, error message]. Everything is validated before it becomes visible.
static func import_from(path: String) -> Array:
	var z := ZIPReader.new()
	if z.open(path) != OK: return ["", "압축 파일을 열 수 없습니다."]
	var files := z.get_files()
	if not files.has("obsidian_craft_world.json") or not files.has("world/level.dat"): return ["", "옵시디언 크래프트 월드 파일이 아닙니다."]
	var info: Variant = JSON.parse_string(z.read_file("obsidian_craft_world.json").get_string_from_utf8())
	if not info is Dictionary or int(info.get("format", 99)) > FORMAT: return ["", "더 새로운 버전에서 만든 월드입니다."]
	var id := new_id("import")
	var dst := ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dst)
	for f in files:
		if not f.begins_with("world/") or f.ends_with("/"): continue
		var n := f.trim_prefix("world/")
		if not (n == "level.dat" or n == "state.dat" or n == "players.dat" or n == "thumb.png" or (n.begins_with("r.") and n.ends_with(".dat"))) or n.contains("/") or n.contains("\\"): continue
		var out := FileAccess.open(dst.path_join(n), FileAccess.WRITE)
		out.store_buffer(z.read_file(f))
		out.close()
	z.close()
	for f in DirAccess.get_files_at(dst):
		if f.ends_with(".dat") and read_one(dst.path_join(f)) == null:
			remove_tree(dst)
			return ["", "월드 파일이 손상되었습니다: " + f]
	return [id, ""]

## Bundle of several worlds, optionally with the add-ons they use.
static func export_many(ids: Array, path: String, with_addons := true) -> Error:
	var z := ZIPPacker.new()
	if z.open(path) != OK: return ERR_CANT_CREATE
	var addons := {}
	var err := OK
	for id: String in ids:
		var tmp := "user://bundle_part.tmp"
		if export_to(id, tmp) != OK: err = FAILED; break
		z.start_file("worlds/%s.ocworld" % id)
		if z.write_file(FileAccess.get_file_as_bytes(tmp)) != OK: err = FAILED
		z.close_file()
		DirAccess.remove_absolute(tmp)
		var m: Variant = WorldStore.new(id).read("level.dat")
		if m is Dictionary: for a: String in m.get("addons", []): addons[a] = true
	if with_addons:
		for a: String in addons:
			var p := Addons.DIR.path_join(a + ".ocaddon")
			if not FileAccess.file_exists(p): continue
			z.start_file("addons/%s.ocaddon" % a)
			z.write_file(FileAccess.get_file_as_bytes(p))
			z.close_file()
	z.close()
	return err
static func import_many(path: String) -> Array:          # [count, errors]
	var z := ZIPReader.new()
	var errors: Array[String] = []
	if z.open(path) != OK: return [0, ["파일을 열 수 없습니다."] as Array[String]]
	var n := 0
	for f in z.get_files():
		var world := f.begins_with("worlds/") and f.ends_with(".ocworld")
		if not world and not (f.begins_with("addons/") and f.ends_with(".ocaddon")): continue
		var tmp := "user://bundle_part.ocworld" if world else "user://bundle_part.ocaddon"
		var o := FileAccess.open(tmp, FileAccess.WRITE)
		if o == null: errors.append("저장 공간이 부족합니다."); break
		o.store_buffer(z.read_file(f))
		o.close()
		if world:
			var r := import_from(tmp)
			if r[1] == "": n += 1
			else: errors.append("%s: %s" % [f.get_file(), r[1]])
		elif not FileAccess.file_exists(Addons.DIR.path_join(f.get_file())):      # never replaces an installed add-on
			var e := Addons.install(tmp)
			if e != "": errors.append("%s: %s" % [f.get_file(), e])
		DirAccess.remove_absolute(tmp)
	z.close()
	return [n, errors]

static func backup(id: String) -> String:
	var d := BACKUPS.path_join(id)
	DirAccess.make_dir_recursive_absolute(d)
	var p := d.path_join(Time.get_datetime_string_from_system().replace(":", "-") + ".ocworld")
	if export_to(id, p) != OK: return ""
	var all := backups(id)
	while all.size() > 5: DirAccess.remove_absolute(d.path_join(all.pop_back()))
	return p
static func backups(id: String) -> Array:
	var a := Array(DirAccess.get_files_at(BACKUPS.path_join(id)))
	a.sort()
	a.reverse()
	return a
## Validates the backup by importing it first, then swaps it in place of the world.
static func restore(id: String, file: String) -> String:
	var r := import_from(BACKUPS.path_join(id).path_join(file))
	if r[1] != "": return r[1]
	remove_tree(ROOT.path_join(id))
	return "" if DirAccess.rename_absolute(ROOT.path_join(r[0]), ROOT.path_join(id)) == OK else "복원에 실패했습니다."
