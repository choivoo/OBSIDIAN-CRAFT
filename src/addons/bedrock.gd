class_name Bedrock
## Partial import of external Bedrock-format RESOURCE packs: only block/item PNG
## textures whose names map to an Obsidian Craft tile. Behaviour packs, geometry,
## animations, scripts, sounds and worlds are NOT supported and are refused.

const MAP := {
	"stone": "stone", "dirt": "dirt", "sand": "sand", "gravel": "gravel", "clay": "clay", "bedrock": "bedrock", "obsidian": "obsidian", "cobblestone": "cobble",
	"grass_top": "grass_top", "grass_side_carried": "grass_side", "snow": "snow", "ice": "ice", "glass": "glass", "brick": "bricks", "stonebrick": "stone_bricks", "stonebrick_mossy": "mossy_bricks",
	"log_oak": "oak_log", "log_oak_top": "oak_log_top", "log_birch": "birch_log", "log_birch_top": "birch_log_top", "log_spruce": "pine_log", "log_spruce_top": "pine_log_top",
	"planks_oak": "oak_planks", "planks_birch": "birch_planks", "planks_spruce": "pine_planks", "leaves_oak_opaque": "oak_leaves", "coal_ore": "coal_ore", "iron_ore": "iron_ore", "gold_ore": "gold_ore",
	"iron_block": "iron_block", "gold_block": "gold_block", "coal_block": "coal_block", "bookshelf": "bookshelf", "sandstone_top": "sandstone", "crafting_table_top": "workbench_top", "furnace_top": "furnace_top",
	"wool_colored_white": "wool_white", "wool_colored_red": "wool_red", "wool_colored_orange": "wool_orange", "wool_colored_yellow": "wool_yellow", "wool_colored_green": "wool_green",
	"wool_colored_blue": "wool_blue", "wool_colored_purple": "wool_purple", "wool_colored_black": "wool_black", "wool_colored_pink": "wool_pink", "wool_colored_cyan": "wool_cyan",
	"stick": "stick", "coal": "coal", "iron_ingot": "iron_ingot", "gold_ingot": "gold_ingot", "bread": "bread", "apple": "apple", "leather": "leather", "feather": "feather", "string": "string", "bone": "bone"}

## Converts to a native .ocpack; returns "" or an error message.
static func import_textures(z: ZIPReader, m: Dictionary) -> String:
	var res := false
	for mod: Variant in m.get("modules", []):
		if mod is Dictionary and mod.get("type") == "resources": res = true
	if not res: return "Bedrock 비헤이비어 팩/스크립트는 지원하지 않습니다. (지원: 리소스 팩의 블록·아이템 PNG 텍스처만)"
	var found := {}
	for f in z.get_files():
		if f.ends_with(".png") and (f.contains("textures/blocks/") or f.contains("textures/items/")):
			var n: String = MAP.get(f.get_file().get_basename(), "")
			if n != "": found[n] = f
	if found.is_empty(): return "변환할 수 있는 텍스처가 없습니다."
	var header: Dictionary = m.header if m.header is Dictionary else {}
	var name_ := str(header.get("name", "Bedrock 팩")).left(40)
	var id := "bedrock_" + str(header.get("uuid", name_)).md5_text().left(8)
	DirAccess.make_dir_recursive_absolute(Addons.PACK_DIR)
	var out := ZIPPacker.new()
	if out.open(Addons.PACK_DIR.path_join(id + ".ocpack")) != OK: return "저장할 수 없습니다."
	out.start_file("manifest.json")
	out.write_file(JSON.stringify({"id": id, "type": "resourcepack", "name": name_ + " (변환됨)", "version": "1.0.0", "description": "텍스처 %d개 변환" % found.size()}).to_utf8_buffer())
	out.close_file()
	for n: String in found:
		out.start_file("textures/%s.png" % n)
		out.write_file(z.read_file(found[n]))
		out.close_file()
	out.close()
	return ""
