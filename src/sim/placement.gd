class_name Placement
extends RefCounted
## Orientation, attachment, support and multi-block rules for block states.

static func facing(yaw: float) -> int: return posmod(4 - roundi(yaw / (PI / 2)), 4)
static func wall_facing(n: Vector3i) -> int: return Shapes.FDIR.find(n)

## State for a new block, or -1 if it cannot be attached there.
static func state_for(d: Dictionary, normal: Vector3i, point: Vector3, yaw: float) -> int:
	var f := facing(yaw)
	var high := normal.y < 0 or (normal.y == 0 and point.y - floorf(point.y) > .5)
	match d.get("shape", "cube"):
		"stairs", "trapdoor": return f + (4 if high and d.shape == "stairs" else 0)
		"slab": return 1 if high else 0
		"gate": return f & 1
		"door": return f
		"button", "lever": return 0 if normal.y > 0 else (1 if normal.y < 0 else 2 + wall_facing(normal))
		"torch": return 0 if normal.y > 0 else (-1 if normal.y < 0 else 1 + wall_facing(normal))
		"panel": return wall_facing(normal) if normal.y == 0 else f
		"sign": return f if normal.y != 0 else 4 + wall_facing(normal)
	match d.get("orient", ""):
		"axis": return 0 if normal.y != 0 else (1 if normal.x != 0 else 2)
		"facing": return (f + 2) & 3 if d.get("auto", "") in ["conveyor", "breaker", "placer", "harvester", "fan"] else f
	return 0

static func holds(id: int) -> bool: return Reg.t_opaque[id] == 1 or (Reg.t_solid[id] == 1 and Reg.t_shape[id] == Reg.Shape.CUBE)
static func holds_top(id: int) -> bool:
	if holds(id) or Reg.t_conn[id] in [1, 2]: return true
	return Reg.t_shape[id] == Reg.Shape.BOX and Reg.t_solid[id] == 1 and Reg.t_box[id * 6 + 4] > .99

const GROUND := ["grass", "dirt", "snow_grass", "mud", "moss", "farmland", "clay", "podzol", "mycel", "coarse_dirt", "peat", "lush_moss", "spore_soil", "crystal_soil", "ash", "planter", "path"]

static func supported(w: World, id: int, p: Vector3i) -> bool:
	var b := Reg.blocks[id]
	var under := w.get_blockv(p + Vector3i.DOWN)
	var sh: String = b.src.get("shape", "cube") if b.has("src") else ""
	match sh:
		"door":
			if b.state & 8: return Reg.t_base[under] == Reg.t_base[id] and Reg.blocks[under].state & 8 == 0
			return holds_top(under) and Reg.t_base[w.get_blockv(p + Vector3i.UP)] == Reg.t_base[id]
		"plate": return holds_top(under)
		"button", "lever", "torch", "panel", "sign":
			var a := int(b.get("attach", 0))
			if a == 0: return holds_top(under)
			if a == 1: return holds(w.get_blockv(p + Vector3i.UP))
			return Reg.t_solid[w.get_blockv(p - Shapes.FDIR[a - 2])] == 1
	if b.get("climb", false) and b.get("cutout", false) and sh != "cube":
		if Reg.t_solid[under] or under == id: return true
		for d: Vector3i in Fluids.SIDES: if Reg.t_opaque[w.get_blockv(p + d)]: return true
		return false
	if b.base in ["vines", "glow_vines"]:
		if Reg.t_solid[w.get_blockv(p + Vector3i.UP)] or w.get_blockv(p + Vector3i.UP) == id: return true
		for d: Vector3i in Fluids.SIDES: if Reg.t_solid[w.get_blockv(p + d)]: return true
		return false
	var soil: String = b.get("soil", "")
	if soil == "": return true
	var u := Reg.bname(under)
	match soil:
		"any": return holds_top(under)
		"ground": return u in GROUND or u.contains("grass") and Reg.t_opaque[under] == 1
		"farmland": return u == "farmland" or u == "planter"
		"sand": return u.contains("sand") and Reg.t_opaque[under] == 1 or u == b.base
		"stack": return u in GROUND or u == b.base or u.contains("sand")
		"water": return Reg.t_level[under] == 8 or u == "ice"
		"seabed": return Reg.t_opaque[under] == 1 or under == id
	return true

static func toggled(id: int) -> int:
	var b := Reg.blocks[id]
	match b.src.get("shape", ""):
		"door", "trapdoor": return Reg.with_state(id, b.state ^ 4)
		"gate": return Reg.with_state(id, b.state ^ 2)
		"button", "lever": return Reg.with_state(id, (b.state + 6) % 12)
		"plate": return Reg.with_state(id, b.state ^ 1)
	return lit(id, not is_lit(id))
static func is_open(id: int) -> bool:
	var b := Reg.blocks[id]
	match b.src.get("shape", ""):
		"door", "trapdoor": return b.state & 4 != 0
		"gate": return b.state & 2 != 0
	return is_lit(id)
static func is_lit(id: int) -> bool: return Reg.blocks[id].get("lit_on", false)
static func lit(id: int, on: bool) -> int:
	var b := Reg.blocks[id]
	if not b.src.has("lit") or is_lit(id) == on: return id
	var half: int = Shapes.count(b.src) / 2
	return Reg.with_state(id, b.state + (half if on else -half))
