class_name ItemUse
extends RefCounted
## What items do: tools on blocks, consumables, ranged weapons, fishing, taming, anvil and altar.

var sv: GameServer
func _init(s: GameServer) -> void: sv = s
func at(p: Vector3i) -> int: return sv.world.get_blockv(p)
func put(p: Vector3i, id: int) -> void: sv.world.set_block(p.x, p.y, p.z, id)
func snd(p: Vector3, s: String) -> void: sv.near(p, ["snd", s, p])

## Returns true when the item did something with the block.
func on_block(p: GameServer.PState, b: Vector3i, id: int, normal: Vector3i, held: String) -> bool:
	var it := Reg.item(held)
	var up := b + Vector3i.UP
	var n := Reg.bname(id)
	var c := Vector3(b) + Vector3(.5, .5, .5)
	match it.get("tool", ""):
		"hoe":
			if n in ["grass", "dirt", "path", "coarse_dirt", "podzol", "peat"] and at(up) == 0 and sv.can_build(p):
				put(b, Reg.bid("farmland")); snd(c, "dig_dirt0"); sv._wear(p)
				return true
		"shovel":
			if n in ["grass", "dirt", "podzol"] and at(up) == 0 and normal.y > 0 and sv.can_build(p):
				put(b, Reg.bid("path")); snd(c, "dig_dirt0"); sv._wear(p)
				return true
		"axe":
			var s := ""
			if n.ends_with("_log") and Reg.block_ids.has(n.trim_suffix("_log") + "_stripped_log"): s = n.trim_suffix("_log") + "_stripped_log"
			if s != "" and sv.can_build(p):
				put(b, Reg.with_state(Reg.bid(s), Reg.blocks[id].state)); snd(c, "dig_wood0"); sv._wear(p)
				return true
	if held in ["bucket", "water_bucket", "lava_bucket"]: sv._bucket(p, held); return true
	if it.has("rod"): return fish(p, float(it.rod))
	if held == "fertilizer": return fertilize(p, b, id)
	if it.get("water_can", false):
		var any := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for y in [0, 1]:
					var q := b + Vector3i(dx, y, dz)
					if sv.growth.has(q): sv.growth[q] -= 6.0; any = true
		sv.near(c, ["fx_at", "splash", c + Vector3(0, .7, 0)], 24)
		snd(c, "splash")
		sv._wear(p)
		p.use_cd = .6
		return true
	if it.get("lighter", false):
		if Reg.blocks[id].src.has("lit") and Reg.blocks[id].get("use", "") == "lamp": put(b, Placement.lit(id, true)); snd(c, "ember"); return true
		if n.ends_with("_leaves") or n in ["tall_grass", "cobweb", "vines", "dead_bush", "hay_bale"]:
			if sv.can_build(p): put(b, 0); snd(c, "ember"); sv.near(c, ["fx_at", "flame", c]); sv._wear(p)
			return true
		return false
	if it.get("wrench", false) and sv.can_build(p):
		var cnt := Shapes.count(Reg.blocks[id].src)
		if Reg.blocks[id].src.has("orient") or Reg.blocks[id].src.get("shape", "") in ["stairs", "gate"]:
			var st: int = Reg.blocks[id].state
			var ax: bool = Reg.blocks[id].src.get("orient", "") == "axis"
			put(b, Reg.with_state(id, (st + 1) % 3 if ax else ((st & ~3) | ((st + 1) & 3)) % cnt))
			snd(c, "equip")
			return true
		return false
	if held in ["vial", "bottle", "glass_bottle"]:
		var h := sv.world.raycast(sv.eye(p), sv.look(p), 5.5, true)
		if not h.is_empty() and Reg.t_fluid[h.id] == 1 and Reg.items.has("water_bottle"):
			sv._consume(p); sv.give(p, Inv.make("water_bottle")); snd(c, "splash")
			return true
	if it.has("spawn") or it.has("totem"):
		var t := b if Reg.t_replace[id] else b + normal
		return summon(p, it, Vector3(t) + Vector3(.5, .05, .5))
	if it.get("nametag", false) or it.get("net", false) or it.get("whistle", false) or it.has("scroll") or it.get("bag", false) or it.has("info") or it.has("staff") or it.has("throw"):
		on_air(p)
		return true
	return false

func summon(p: GameServer.PState, it: Dictionary, pos: Vector3) -> bool:
	var e := sv.mobs.spawn(it.get("spawn", it.get("totem", "")), pos)
	if e == null: return true
	e.persistent = true
	sv.near(pos, ["poof", pos])
	if it.has("totem"):
		sv.announce("%s이(가) %s을(를) 깨웠습니다!" % [p.name, e.def.name])
		snd(pos, "boss")
	sv._consume(p)
	return true

func fertilize(p: GameServer.PState, b: Vector3i, id: int) -> bool:
	var ok := false
	if sv.growth.has(b) and Reg.blocks[id].has("grows"):
		sv.growth[b] -= sv.rng.randf_range(40, 110)
		if sv.growth[b] <= 0: sv.growth.erase(b); sv._grow(b)
		ok = true
	elif Reg.bname(id).contains("grass") and Reg.t_opaque[id]:
		var pl: Dictionary = Reg.biomes[sv.world.biome_at(b.x, b.z)]
		var pool: Array = pl.get("flowers", []) + ["tall_grass", "tall_grass", "tall_grass"]
		for i in 10:
			var q := b + Vector3i(sv.rng.randi_range(-3, 3), 1, sv.rng.randi_range(-3, 3))
			var n := Reg.bid(pool[sv.rng.randi() % pool.size()])
			if at(q) == 0 and n and Placement.supported(sv.world, n, q): put(q, n); ok = true
	if ok:
		sv.near(Vector3(b), ["fx_at", "sparkle", Vector3(b) + Vector3(.5, 1, .5)], 32)
		sv._consume(p)
	return ok

func on_air(p: GameServer.PState) -> void:
	var h := sv._held(p)
	var it := Reg.item(h)
	if it.has("throw"):
		p.use_cd = .35
		sv.mobs.shoot(it.throw, sv.eye(p) + sv.look(p) * .5, sv.look(p) * 18 + Vector3(0, 1.5, 0), p.pid, float(it.get("damage", 5)), h)
		snd(p.pos, "bow")
		sv._consume(p)
	elif it.has("staff"):
		p.use_cd = .55
		if it.staff == "heal":
			for q: GameServer.PState in sv.players.values(): if q.pos.distance_to(p.pos) < 8: sv.fx.apply(q, "regen", 6, 1)
			for e: Mobs.Ent in sv.mobs.list.values(): if not e.def.is_empty() and not e.def.get("hostile", false) and e.pos.distance_to(p.pos) < 8: e.hp = minf(float(e.def.hp), e.hp + 4)
			p.use_cd = 3
		else: sv.mobs.shoot(it.staff, sv.eye(p) + sv.look(p) * .6, sv.look(p) * 24, p.pid, float(it.get("damage", 6)))
		snd(p.pos, "magic")
		sv._wear(p)
	elif it.has("armor_slot"):
		var s := int(it.armor_slot)
		var old: Variant = p.armor[s]
		p.armor[s] = p.inv[p.sel]
		p.inv[p.sel] = old
		snd(p.pos, "equip")
		sv.send_inv(p); sv.send_stats(p); sv.retrack(p.eid)
	elif it.has("rod"): fish(p, float(it.rod))
	elif it.has("spawn") or it.has("totem"): summon(p, it, p.pos + Vector3(sv.look(p).x, .2, sv.look(p).z) * 2.5)
	elif it.get("bag", false): sv._open(p, Vector3i(p.pos.floor()), "bag")
	elif it.get("whistle", false):
		p.use_cd = 1
		snd(p.pos, "howl")
		var n := 0
		for e: Mobs.Ent in sv.mobs.list.values():
			if e.owner == p.uuid and e.pos.distance_to(p.pos) < 200: e.pos = p.pos + Vector3(sv.rng.randf_range(-2, 2), .3, sv.rng.randf_range(-2, 2)); e.sit = false; e.vel = Vector3.ZERO; n += 1
		sv.say(p, "길들인 동물 %d마리를 불렀습니다." % n if n else "근처에 길들인 동물이 없습니다.")
	elif it.has("scroll"): scroll(p, it.scroll)
	elif it.has("info"):
		if it.info == "compass":
			var s: Vector3 = p.spawn if p.spawn != null else sv.world_spawn
			sv.say(p, "리스폰 지점: %s, %d블록" % [dir_name(s - p.pos), int(p.pos.distance_to(s))])
		else: sv.say(p, clock_text())
	elif h == "piggy_charm": sv.say(p, "선돼지의 기운이 느껴집니다. 꿀!")

func clock_text() -> String:
	var m := int(fposmod(sv.time * 24.0 + 6.0, 24.0) * 60)
	return "%d일차 %02d:%02d" % [sv.day, m / 60, m % 60]
static func dir_name(d: Vector3) -> String: return ["남", "남동", "동", "북동", "북", "북서", "서", "남서"][posmod(roundi(atan2(d.x, d.z) / (PI / 4)), 8)] + "쪽"

func scroll(p: GameServer.PState, kind: String) -> void:
	p.use_cd = 1
	match kind:
		"recall":
			var s: Vector3 = p.spawn if p.spawn != null else sv.world_spawn
			sv.teleport(p, sv._safe(s) if sv.world.is_loaded(floori(s.x), floori(s.z)) else s)
			snd(p.pos, "teleport")
		"growth":
			var c := Vector3i(p.pos.floor())
			for q: Vector3i in sv.growth.keys(): if maxi(absi(q.x - c.x), absi(q.z - c.z)) <= 6 and absi(q.y - c.y) < 6: sv.growth[q] = sv.rng.randf_range(0, 1)
			snd(p.pos, "magic")
		"rain": sv.set_weather("rain" if sv.weather == "clear" else "clear"); snd(p.pos, "magic")
		"light":
			if not sv.can_build(p): return
			var n := 0
			for i in 200:
				var q := Vector3i(p.pos.floor()) + Vector3i(sv.rng.randi_range(-12, 12), sv.rng.randi_range(-5, 5), sv.rng.randi_range(-12, 12))
				if at(q) == 0 and Placement.holds_top(at(q + Vector3i.DOWN)) and sv.world.get_light(q.x, q.y, q.z) & 15 < 6 and sv.world.get_light(q.x, q.y, q.z) >> 4 < 10: put(q, Reg.bid("torch")); n += 1
				if n >= 14: break
			snd(p.pos, "magic")
		"seek":
			if not sv.world.gen.has_method("locate"): return sv.say(p, "이 월드에서는 두루마리가 반응하지 않습니다.")
			var best := {}
			var bd := INF
			for k in ["village", "surface", "under", "sky"]:
				var s: Dictionary = sv.world.gen.locate(k, int(p.pos.x), int(p.pos.z))
				if s.is_empty(): continue
				var d := Vector2(s.x - p.pos.x, s.z - p.pos.z).length()
				if d > 24 and d < bd: bd = d; best = s
			if best.is_empty(): return sv.say(p, "아무 반응이 없습니다.")
			var nm: String = "마을" if best.kind == "village" else best.s.name
			sv.say(p, "두루마리가 가리킵니다: %s — %s %d블록 (높이 %d)" % [nm, dir_name(Vector3(best.x, 0, best.z) - p.pos), int(bd), best.y])
	sv._consume(p)

func eat(p: GameServer.PState) -> void:
	var it := Reg.item(sv._held(p))
	if p.use_cd > 0 or not (it.has("food") or it.has("heal") or it.has("engrave")): return
	if it.has("engrave"): return
	var hungry: bool = p.food < 20 or it.get("drink", false) or it.has("effect") or it.has("heal") or p.mode == "creative"
	if not hungry: return
	p.use_cd = .8
	p.food = minf(20, p.food + float(it.get("food", 0)))
	p.sat = minf(p.food, p.sat + float(it.get("sat", 0)))
	p.hp = minf(p.max_hp(), p.hp + float(it.get("heal", 0)))
	if it.has("effect"): sv.fx.apply(p, it.effect[0], float(it.effect[1]), int(it.effect[2]))
	if it.has("cures"): sv.fx.cure(p, it.cures)
	snd(p.pos, "eat")
	sv._consume(p)
	if it.has("leaves") and p.mode != "creative": sv.give(p, Inv.make(it.leaves))
	sv.send_stats(p)

func shoot(p: GameServer.PState, power: float) -> void:
	var st: Variant = p.inv[p.sel]
	var it := Reg.item(sv._held(p))
	if not it.get("bow", false) or p.use_cd > 0: return
	power = clampf(power, .1, 1.0)
	if it.get("crossbow", false) and power < .95: return
	var slot := -1
	for i in p.inv.size(): if p.inv[i] != null and Reg.item(p.inv[i].id).has("ammo"): slot = i; break
	var ammo := "arrow"
	if slot >= 0: ammo = p.inv[slot].id
	elif p.mode != "creative": return sv.say(p, "화살이 없습니다.")
	if p.mode != "creative" and not (Inv.eng(st, "infinity") and ammo == "arrow"):
		p.inv[slot].n -= 1
		if p.inv[slot].n <= 0: p.inv[slot] = null
		sv.send_inv(p)
	p.use_cd = maxf(.22, .5 / float(it.get("draw", 1)))
	var a := Reg.item(ammo)
	var dmg := ((2 + 7 * power) * float(it.get("power", 1)) + float(a.get("bonus", 0))) * (1.0 + .2 * Inv.eng(st, "power"))
	var v := sv.look(p) * (12 + 28 * power) * (1.0 + .15 * (float(it.get("power", 1)) - 1))
	var from := sv.eye(p) + sv.look(p) * .5
	for k in (3 if Inv.eng(st, "multishot") else 1):
		var e := sv.mobs.shoot(a.get("ammo", "arrow"), from, v.rotated(Vector3.UP, [0.0, .14, -.14][k]), p.pid, dmg, ammo)
		e.burn = Inv.eng(st, "flame") > 0
		e.age = 0.0 if k == 0 and not Inv.eng(st, "infinity") else .001
		e.no_pick = k > 0 or Inv.eng(st, "infinity") > 0 or p.mode == "creative"
	snd(p.pos, "bow")
	sv._wear(p)

# ------------------------------------------------------------------ fishing
func fish(p: GameServer.PState, quality: float) -> bool:
	p.use_cd = .4
	var e: Mobs.Ent = sv.mobs.list.get(p.bobber)
	if e == null:
		e = sv.mobs.shoot("bobber", sv.eye(p) + sv.look(p) * .5, sv.look(p) * 14 + Vector3(0, 2, 0), p.pid, 0)
		e.quality = quality * (1.0 + .4 * Inv.eng(p.inv[p.sel], "lure"))
		p.bobber = e.id
		snd(p.pos, "bow")
		return true
	p.bobber = 0
	snd(e.pos, "reel")
	if e.bite > 0:
		var table := "fishing"
		var luck := Fx.lvl(p, "luck")
		if Reg.t_fluid[at(Vector3i(e.pos.floor()))] == 2: table = "fishing_lava"
		elif sv.rng.randf() < .05 + .04 * luck + .06 * Inv.eng(p.inv[p.sel], "treasure"): table = "fishing_treasure"
		elif Reg.biomes[sv.world.biome_at(floori(e.pos.x), floori(e.pos.z))].kind == "ocean": table = "fishing_sea"
		var st := pick_weighted(table)
		if st != "":
			var d := sv.mobs.drop(Inv.make(st), e.pos + Vector3(0, .4, 0), (p.pos - e.pos) * 1.1 + Vector3(0, 6, 0))
			if d: d.age = .3
			sv.give_xp(p, sv.rng.randi_range(1, 4))
			p.exh += .3
		sv._wear(p)
	sv.mobs.remove(e)
	return true
func pick_weighted(table: String) -> String:
	var l: Array = Reg.loot.get(table, [])
	var sum := 0.0
	for e: Dictionary in l: sum += float(e.get("chance", 1))
	var r := sv.rng.randf() * sum
	for e: Dictionary in l:
		r -= float(e.get("chance", 1))
		if r <= 0: return e.item
	return ""

# ------------------------------------------------------------------ creatures
func on_ent(p: GameServer.PState, e: Mobs.Ent) -> void:
	var h := sv._held(p)
	var it := Reg.item(h)
	var d := e.def
	if it.get("nametag", false) and not d.get("boss", false):
		e.title = str(p.inv[p.sel].get("nm", "친구")).left(24)
		e.persistent = true
		sv.retrack(e.id)
		return sv._consume(p)
	if it.get("net", false) and not d.get("boss", false) and d.kind != "npc" and Reg.items.has("spawn_" + e.type) and e.owner in ["", p.uuid]:
		if not d.get("hostile", false) or e.hp < float(d.hp) * .4:
			sv.near(e.pos, ["poof", e.pos])
			sv.mobs.remove(e)
			sv._wear(p)
			return sv.give(p, Inv.make("spawn_" + e.type))
		return sv.say(p, "몬스터는 체력을 줄인 뒤에 잡을 수 있습니다.")
	if d.has("trades"):
		sv.to(p, ["snd", d.get("sound", "hum"), e.pos])
		p.station = "trade"
		p.station_ent = e.id
		return sv.to(p, ["open", "trade", {"name": e.title if e.title != "" else d.name, "trades": d.trades, "talk": (d.get("talks", ["좋은 물건이 있습니다."]) as Array).pick_random()}])
	if d.has("talks"):
		sv.to(p, ["snd", d.get("sound", "hum"), e.pos])
		return sv.say(p, "<%s> %s" % [d.name, d.talks[sv.rng.randi() % d.talks.size()]])
	if h == "shears" and d.has("shear") and e.cooldown <= 0:
		e.cooldown = 180.0
		sv.mobs.drop(Inv.make(d.shear, sv.rng.randi_range(1, 3)), e.pos + Vector3(0, 1, 0))
		return sv._wear(p)
	if h == "bucket" and d.get("milk", false) and e.baby <= 0:
		sv._consume(p)
		snd(e.pos, d.get("sound", ""))
		return sv.give(p, Inv.make("milk_bucket"))
	if h == "" and d.get("stew", false) and e.cooldown <= 0:
		e.cooldown = 120.0
		return sv.give(p, Inv.make("mushroom_stew"))
	if h != "" and h == d.get("tame", "-") and e.owner == "":
		sv._consume(p)
		if sv.rng.randf() < .4 + .1 * Fx.lvl(p, "luck"):
			e.owner = p.uuid
			e.persistent = true
			e.target = 0
			sv.near(e.pos, ["heart", e.pos + Vector3(0, e.height, 0)])
			sv.retrack(e.id)
			sv.say(p, "%s을(를) 길들였습니다!" % d.name)
		else: sv.near(e.pos, ["poof", e.pos + Vector3(0, e.height * .5, 0)])
		return
	if h != "" and h in [d.get("food", "-"), d.get("tame", "-")]:
		if e.hp < float(d.hp): e.hp = minf(float(d.hp), e.hp + 6); sv.near(e.pos, ["heart", e.pos + Vector3(0, e.height, 0)]); return sv._consume(p)
		if h == d.get("food", "-") and e.baby <= 0 and e.love <= 0:
			e.love = 30.0
			e.persistent = true
			sv.near(e.pos, ["heart", e.pos + Vector3(0, e.height, 0)])
			return sv._consume(p)
		if e.baby > 0: e.baby *= .8; return sv._consume(p)
	if e.owner == p.uuid:
		if d.has("ride") and e.rider == 0 and not p.flags & 1: return sv.mount(p, e)
		e.sit = not e.sit
		e.goal = null
		sv.say(p, "%s: %s" % [e.title if e.title != "" else d.name, "기다립니다" if e.sit else "따라옵니다"])
	elif d.has("ride"): sv.say(p, "길들이면 탈 수 있습니다. 좋아하는 먹이: " + Reg.item_name(d.get("tame", "")))
	elif d.has("tame"): sv.say(p, "%s이(가) 좋아하는 먹이: %s" % [d.name, Reg.item_name(d.tame)])

func trade(p: GameServer.PState, idx: int) -> void:
	var e: Mobs.Ent = sv.mobs.list.get(p.station_ent)
	if p.station != "trade" or e == null or e.pos.distance_to(p.pos) > 8: return sv.close_station(p)
	var ts: Array = e.def.get("trades", [])
	if idx < 0 or idx >= ts.size(): return
	var t: Array = ts[idx]
	if Inv.count(p.inv, t[0]) < int(t[1]): return sv.to(p, ["toast", "재료가 부족합니다."])
	Inv.take(p.inv, t[0], int(t[1]))
	sv.give(p, Inv.make(t[2], int(t[3])))
	sv.give_xp(p, 1)
	snd(e.pos, "trade")

# ------------------------------------------------------------------ anvil & altar
static func can_engrave(id: String, k: String) -> bool:
	var it := Reg.item(id)
	if float(it.get("durability", 0)) <= 0 or not Reg.engravings.has(k): return false
	for on: String in Reg.engravings[k].on:
		match on:
			"any": return true
			"sword": if it.get("tool", "") == "sword" or it.has("kind") or it.get("tool", "") == "axe": return true
			"tool": if it.get("tool", "") in ["pickaxe", "axe", "shovel", "hoe"]: return true
			"armor": if it.has("armor"): return true
			"bow": if it.get("bow", false): return true
			"rod": if it.has("rod"): return true
	return false

func anvil(p: GameServer.PState, op: String, a: int, b: int, text: String) -> void:
	var where := sv.craft_station(p)
	if not where in ["anvil", "altar"] or a < 0 or a > 35 or p.inv[a] == null: return
	var st: Dictionary = p.inv[a]
	var it := Reg.item(st.id)
	var dur := int(it.get("durability", 0))
	var fail := func(m: String) -> void: sv.to(p, ["toast", m])
	var pay := func(xp: int) -> bool:
		if p.mode == "creative": return true
		if p.xp < xp: fail.call("경험치가 부족합니다. (필요 %d, 보유 %d)" % [xp, p.xp]); return false
		p.xp -= xp
		sv.send_stats(p)
		return true
	match [where, op]:
		["anvil", "repair"]:
			if dur <= 0 or st.d <= 0: return fail.call("수리할 필요가 없습니다.")
			for i in 36:
				if i != a and p.inv[i] != null and p.inv[i].id == st.id and not st.has("e") == not p.inv[i].has("e") and p.inv[i].d > 0:
					st.d = maxi(0, st.d - (dur - p.inv[i].d) - dur / 10)
					p.inv[i] = null
					snd(p.pos, "anvil")
					return sv.send_inv(p)
			var mat: String = it.get("mat", "")
			if mat == "" or Inv.count(p.inv, mat) < 1: return fail.call("수리 재료가 필요합니다: " + (Reg.ingredient_name(mat) if mat != "" else "같은 장비"))
			if not pay.call(5): return
			Inv.take(p.inv, mat, 1)
			st.d = maxi(0, st.d - ceili(dur * .3))
		["anvil", "engrave"]:
			if b < 0 or b > 35 or b == a or p.inv[b] == null or not Reg.item(p.inv[b].id).has("engrave"): return fail.call("각인서를 골라 주세요.")
			var g: Array = Reg.item(p.inv[b].id).engrave
			var k: String = g[0]
			if not can_engrave(st.id, k): return fail.call("이 장비에는 새길 수 없습니다.")
			var cur := Inv.eng(st, k)
			var nl := int(g[1]) if cur < int(g[1]) else (cur + 1 if cur == int(g[1]) else cur)
			nl = mini(nl, int(Reg.engravings[k].max))
			if nl <= cur: return fail.call("이미 같거나 높은 각인이 있습니다.")
			if (st.get("e", {}) as Dictionary).size() >= 5 and cur == 0: return fail.call("각인은 5종류까지 가능합니다.")
			if not pay.call(15 * nl): return
			if not st.has("e"): st.e = {}
			st.e[k] = nl
			p.inv[b].n -= 1
			if p.inv[b].n <= 0: p.inv[b] = null
		["anvil", "rename"]:
			text = text.strip_edges().left(24)
			if not pay.call(3): return
			if text == "": st.erase("nm")
			else: st.nm = text
		["altar", "random"]:
			if dur <= 0: return fail.call("장비에만 각인할 수 있습니다.")
			if Inv.count(p.inv, "amethyst_dust") < 3: return fail.call("자수정 가루 3개가 필요합니다.")
			var books := 0
			for dx in range(-3, 4):
				for dz in range(-3, 4):
					for dy in 3: if Reg.blocks[at(p.station_pos + Vector3i(dx, dy, dz))].has("bookshelf") or Reg.bname(at(p.station_pos + Vector3i(dx, dy, dz))) == "bookshelf": books += 1
			var opts := []
			for k: String in Reg.engravings: if can_engrave(st.id, k) and Inv.eng(st, k) < int(Reg.engravings[k].max): opts.append(k)
			if opts.is_empty() or (st.get("e", {}) as Dictionary).size() >= 5: return fail.call("더 새길 수 있는 각인이 없습니다.")
			if not pay.call(30): return
			Inv.take(p.inv, "amethyst_dust", 3)
			var k: String = opts[sv.rng.randi() % opts.size()]
			var lv := 1 + (1 if sv.rng.randf() < minf(.6, books * .05 + int(it.get("enchantable", 0)) * .1) else 0) + (1 if sv.rng.randf() < minf(.3, books * .02) else 0)
			if not st.has("e"): st.e = {}
			st.e[k] = clampi(maxi(lv, Inv.eng(st, k) + 1), 1, int(Reg.engravings[k].max))
			fail.call("%s %d 각인을 얻었습니다!" % [Reg.engravings[k].name, st.e[k]])
			snd(p.pos, "magic")
		["altar", "extract"]:
			if not st.has("e") or Inv.count(p.inv, "book") < 1: return fail.call("각인된 장비와 책이 필요합니다.")
			if not pay.call(10): return
			var k: String = st.e.keys()[0]
			var tome := "tome_%s_%d" % [k, st.e[k]]
			st.e.erase(k)
			if st.e.is_empty(): st.erase("e")
			Inv.take(p.inv, "book", 1)
			if Reg.items.has(tome): sv.give(p, Inv.make(tome))
			snd(p.pos, "magic")
		_: return
	if where == "anvil": snd(p.pos, "anvil")
	sv.fx.refresh_passive(p)
	sv.send_inv(p)
