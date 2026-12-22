class_name Mobs
extends RefCounted
## Creatures, dropped items and projectiles: simulation, AI and spawning.

class Ent:
	var id: int
	var type: String
	var def: Dictionary
	var pos: Vector3
	var vel: Vector3
	var yaw := 0.0
	var hp := 1.0
	var ground := false
	var wall := false
	var age := 0.0
	var think := 0.0
	var goal: Variant = null          # Vector3 or null
	var target := 0                   # player pid
	var prey := 0                     # creature id
	var anger := 0.0
	var cooldown := 0.0
	var special := 0.0                # cooldown of leaps, teleports, summons, slams
	var hurt_t := 0.0
	var love := 0.0
	var baby := 0.0
	var timer := 0.0                  # eggs, fuses
	var owner := ""                   # uuid of the tamer
	var sit := false
	var rider := 0                    # pid
	var title := ""
	var home := Vector3.ZERO
	var fx := {}
	var fx_t := 0.0
	var fx_by := 0
	var stack: Variant = null         # item entities
	var item := ""                    # item a projectile was made from
	var burn := false
	var no_pick := false
	var quality := 1.0
	var bite := 0.0
	var owner_pid := 0
	var dmg := 0.0
	var half := 0.3
	var height := 1.0
	var persistent := false

## gravity, applied effect, explosion power, impact radius
const PROJ := {
	"arrow": {"g": 14.0}, "fire_arrow": {"g": 14.0}, "ice_arrow": {"g": 14.0}, "poison_arrow": {"g": 14.0}, "blast_arrow": {"g": 14.0, "boom": 1.8}, "light_arrow": {"g": 9.0}, "crystal_arrow": {"g": 10.0}, "silver_arrow": {"g": 14.0, "holy": 5.0}, "warp_arrow": {"g": 14.0, "warp": true},
	"ember": {"g": 4.0, "fx": ["burning", 4, 0]}, "frost_orb": {"g": 5.0, "fx": ["slow", 6, 1]}, "spark_orb": {"g": 2.0, "chain": true}, "void_bolt": {"g": 0.0, "fx": ["weakness", 5, 0]}, "snowball": {"g": 12.0, "dmg": .5}, "egg": {"g": 12.0, "dmg": 0.0},
	"bomb": {"g": 13.0, "boom": 2.8}, "mega_bomb": {"g": 13.0, "boom": 4.6}, "smoke_bomb": {"g": 13.0, "smoke": true}, "warp_orb": {"g": 11.0, "warp": true}, "shuriken": {"g": 5.0}, "holy_water": {"g": 13.0, "holy": 12.0, "area": 3.0}, "splash": {"g": 13.0, "area": 3.5}, "bobber": {"g": 13.0}}

var sv: GameServer
var list := {}                          # eid -> Ent
var next_id := 1
var rng := RandomNumberGenerator.new()
var _spawn_t := 0.0
var _n := 0
var _pools := {}

func _init(server: GameServer) -> void:
	sv = server
	rng.randomize()

func new_id() -> int:
	next_id += 1
	return next_id

func spawn(type: String, pos: Vector3) -> Ent:
	if not Reg.entities.has(type): return null
	var e := Ent.new()
	e.id = new_id()
	e.type = type
	e.def = Reg.entities[type]
	e.pos = pos
	e.home = pos
	e.hp = float(e.def.get("hp", 10))
	e.half = float(e.def.get("width", 0.6)) * 0.5
	e.height = float(e.def.get("height", 1.0))
	e.yaw = rng.randf() * TAU
	e.timer = rng.randf_range(200, 500)
	list[e.id] = e
	return e

func drop(st: Dictionary, pos: Vector3, vel := Vector3.INF) -> Ent:
	if not Reg.items.has(st.id): return null
	for o: Ent in list.values():
		if o.type == "item" and Inv.same(o.stack, st) and o.pos.distance_squared_to(pos) < 1.0 and o.stack.n + st.n <= Inv.cap(st.id):
			o.stack.n += st.n
			sv.retrack(o.id)
			return o
	var e := Ent.new()
	e.id = new_id()
	e.type = "item"
	e.stack = Inv.part(st, st.n)
	e.pos = pos
	e.vel = vel if vel != Vector3.INF else Vector3(rng.randf_range(-1.5, 1.5), 3, rng.randf_range(-1.5, 1.5))
	e.half = 0.12
	e.height = 0.25
	list[e.id] = e
	return e

## owner_pid: player id, 0 = hostile creature, -1 = machine (hits everything).
func shoot(kind: String, pos: Vector3, vel: Vector3, owner_pid: int, dmg: float, item := "") -> Ent:
	var e := Ent.new()
	e.id = new_id()
	e.type = kind if PROJ.has(kind) else "arrow"
	e.pos = pos
	e.vel = vel
	e.owner_pid = owner_pid
	e.dmg = float(PROJ[e.type].get("dmg", dmg))
	e.item = item
	e.half = 0.1
	e.height = 0.2
	list[e.id] = e
	return e

func remove(e: Ent) -> void:
	if e.rider: sv.dismount_pid(e.rider)
	list.erase(e.id)

func tick(dt: float) -> void:
	_n += 1
	for e: Ent in list.values():
		if not list.has(e.id) or not sv.world.is_lit(floori(e.pos.x), floori(e.pos.z)): continue
		var near := sv.nearest_dist(e.pos)
		if near > 80.0: continue
		if near > 44.0 and (_n + e.id) % 3 != 0 and e.def.get("kind", "") != "boss": continue      # distant creatures think less often
		var step := dt * 3 if near > 44.0 and e.def.get("kind", "") != "boss" else dt
		e.age += step
		if e.type == "item": _item(e, step)
		elif e.type == "bobber": _bobber(e, dt)
		elif PROJ.has(e.type) and e.def.is_empty(): _projectile(e, step)
		else: _mob(e, step)
	_spawn_t -= dt
	if _spawn_t <= 0:
		_spawn_t = 1.0
		_spawning()
	if _n % 10 == 0: _bars()

func _bars() -> void:
	for p: GameServer.PState in sv.players.values():
		var best: Ent = null
		for e: Ent in list.values(): if e.def.get("kind", "") == "boss" and e.pos.distance_to(p.pos) < 44 and (best == null or e.pos.distance_to(p.pos) < best.pos.distance_to(p.pos)): best = e
		if best: sv.to(p, ["boss", best.def.name, clampf(best.hp / float(best.def.hp), 0, 1), best.def.get("bar", "c050ff")]); p.boss = true
		elif p.boss: p.boss = false; sv.to(p, ["boss", "", 0.0, ""])

func _item(e: Ent, dt: float) -> void:
	var b := sv.world.get_block(floori(e.pos.x), floori(e.pos.y), floori(e.pos.z))
	var f := Reg.t_fluid[b]
	e.vel.y = e.vel.y + (-18.0 * dt if f == 0 else (1.5 - e.vel.y) * 0.2)
	if f == 2 and e.age > 0.5: remove(e); return
	if e.ground or f: e.vel = Vector3(e.vel.x * 0.7, e.vel.y, e.vel.z * 0.7)
	var r := VoxelPhysics.move(sv.world, e.pos, e.half, e.height, e.vel * dt)
	e.pos = r.pos
	e.ground = r.ground
	if r.ground: e.vel.y = 0; sv.machines.step_on(e.pos, "item")
	if e.age > 300 or e.pos.y < -20: remove(e); return
	if e.age < 0.6: return
	for p: GameServer.PState in sv.players.values():
		if p.dead: continue
		var d := p.pos.distance_squared_to(e.pos - Vector3(0, .5, 0))
		if d < 2.6:
			var left := Inv.add(p.inv, e.stack)
			if left < e.stack.n:
				sv.scripts.fire("item_pickup", {"player": p.name, "item": e.stack.id, "count": e.stack.n - left})
				sv.send_inv(p)
				sv.to(p, ["snd", "pop", p.pos])
				if left <= 0: remove(e); return
				e.stack.n = left
				sv.retrack(e.id)
		elif d < 49 and Fx.lvl(p, "magnet") > 0: e.vel += (p.pos + Vector3(0, .6, 0) - e.pos).normalized() * 40 * dt

func _bobber(e: Ent, dt: float) -> void:
	var p: GameServer.PState = sv.players.get(e.owner_pid)
	if p == null or p.dead or p.bobber != e.id or p.pos.distance_to(e.pos) > 32 or not Reg.item(sv._held(p)).has("rod"):
		if p and p.bobber == e.id: p.bobber = 0
		return remove(e)
	var f := Reg.t_fluid[sv.world.get_blockv(Vector3i(e.pos.floor()))]
	if f:
		e.vel = Vector3(e.vel.x * .8, 1.2 if Reg.t_fluid[sv.world.get_blockv(Vector3i((e.pos + Vector3(0, .15, 0)).floor()))] else 0.0, e.vel.z * .8)
		e.bite -= dt
		if e.bite <= 0:
			if e.timer <= 0: e.timer = rng.randf_range(5, 16) / e.quality / (1.25 if sv.weather != "clear" else 1.0)
			e.timer -= dt
			if e.timer <= 0:
				e.bite = 1.4
				e.vel.y = -3
				sv.near(e.pos, ["snd", "splash", e.pos])
				sv.near(e.pos, ["fx_at", "splash", e.pos])
				sv.to(p, ["toast", "입질이 왔습니다!"])
	else: e.vel.y -= 13 * dt; e.timer = 0
	var r := VoxelPhysics.move(sv.world, e.pos, .1, .2, e.vel * dt)
	e.pos = r.pos
	if r.ground: e.vel = Vector3.ZERO

func _projectile(e: Ent, dt: float) -> void:
	var k: Dictionary = PROJ[e.type]
	e.vel.y -= float(k.g) * dt
	var m := e.vel * dt
	var hit := sv.world.raycast(e.pos, m.normalized(), m.length())
	var blocked: bool = not hit.is_empty() and Reg.t_solid[hit.id]
	var seg_end: Vector3 = hit.point if blocked else e.pos + m
	for o: Ent in list.values():
		if o == e or o.def.is_empty() or (e.owner_pid == 0 and o.def.get("hostile", false)) or o.rider == e.owner_pid and o.rider != 0: continue
		if absf(o.pos.x - e.pos.x) > 6 or absf(o.pos.z - e.pos.z) > 6: continue
		if AABB(o.pos - Vector3(o.half + .1, 0, o.half + .1), Vector3(o.half * 2 + .2, o.height, o.half * 2 + .2)).intersects_segment(e.pos, seg_end) != null:
			e.pos = seg_end
			return _impact(e, k, o, null, {})
	for p: GameServer.PState in sv.players.values():
		if p.pid == e.owner_pid or p.dead or (e.owner_pid > 0 and not sv.rules.pvp): continue
		if AABB(p.pos - Vector3(.4, 0, .4), Vector3(.8, 1.8, .8)).intersects_segment(e.pos, seg_end) != null:
			e.pos = seg_end
			return _impact(e, k, null, p, {})
	e.yaw = atan2(-e.vel.x, -e.vel.z)
	if blocked:
		e.pos = hit.point - e.vel.normalized() * .2
		return _impact(e, k, null, null, hit)
	e.pos += m
	if e.age > 12 or e.pos.y < -20: remove(e)

func _impact(e: Ent, k: Dictionary, o: Ent, p: GameServer.PState, hit: Dictionary) -> void:
	list.erase(e.id)
	var it := Reg.item(e.item)
	var kb := e.vel.normalized() * 5
	var fx: Array = it.get("hit", k.get("fx", []))
	var shooter: GameServer.PState = sv.players.get(e.owner_pid)
	if o:
		if e.dmg > 0 or k.get("holy", 0.0) > 0: damage(o, e.dmg + (float(k.get("holy", 0)) if o.def.get("undead", false) else 0.0), kb, maxi(0, e.owner_pid))
		else: o.vel += kb
		if not fx.is_empty(): o.fx_by = maxi(0, e.owner_pid); sv.fx.apply_ent(o, fx[0], float(fx[1]), int(fx[2]))
		if e.burn: o.fx_by = maxi(0, e.owner_pid); sv.fx.apply_ent(o, "burning", 5)
	elif p:
		sv.hurt(p, e.dmg, "투사체에 맞음", kb * .8)
		if not fx.is_empty() and p.block_t <= 0: sv.fx.apply(p, fx[0], float(fx[1]), int(fx[2]))
	elif e.item != "" and k.g == 14.0 and not e.no_pick and not k.has("boom") and not k.has("warp") and e.owner_pid != 0: drop(Inv.make(e.item), e.pos, Vector3.ZERO)
	if k.has("boom"): explode(e.pos, float(k.boom), e.owner_pid)
	if k.has("chain"):
		sv.near(e.pos, ["fx_at", "spark", e.pos])
		for q: Ent in list.values(): if q != o and not q.def.is_empty() and q.pos.distance_to(e.pos) < 4 and (e.owner_pid != 0) == q.def.get("hostile", false): damage(q, e.dmg * .5, Vector3.ZERO, maxi(0, e.owner_pid))
	if k.has("smoke"):
		sv.near(e.pos, ["fx_at", "smoke", e.pos])
		for q: Ent in list.values(): if not q.def.is_empty() and q.pos.distance_to(e.pos) < 7 and q.def.kind != "boss": q.target = 0; q.anger = 0; q.think = 6; q.goal = null
		for q: GameServer.PState in sv.players.values(): if q.pos.distance_to(e.pos) < 5: sv.fx.apply(q, "stealth", 8)
	if k.has("warp") and shooter and not shooter.dead:
		var t := e.pos
		if hit.has("normal"): t = Vector3(hit.pos + hit.normal) + Vector3(.5, .02, .5)
		sv.near(shooter.pos, ["poof", shooter.pos])
		sv.teleport(shooter, sv._safe(t))
		sv.near(t, ["snd", "teleport", t])
	if k.has("area"):
		sv.near(e.pos, ["snd", "dig_glass0", e.pos])
		sv.near(e.pos, ["fx_at", "splash", e.pos])
		var f: Array = it.get("effect", [])
		for q: Ent in list.values():
			if q.def.is_empty() or q.pos.distance_to(e.pos) > float(k.area): continue
			if not f.is_empty(): sv.fx.apply_ent(q, f[0], float(f[1]) * .7, int(f[2]))
			elif q != o and q.def.get("undead", false): damage(q, float(k.get("holy", 0)), Vector3.ZERO, maxi(0, e.owner_pid))
		if not f.is_empty():
			for q: GameServer.PState in sv.players.values():
				if q.pos.distance_to(e.pos) < float(k.area) and (Reg.effects[f[0]].good or q.pid == e.owner_pid or sv.rules.pvp): sv.fx.apply(q, f[0], float(f[1]) * .7, int(f[2]))
	if e.type == "egg" and rng.randf() < .15:
		var c := spawn("chicken", e.pos)
		if c: c.baby = 240; c.persistent = true
	sv.near(e.pos, ["snd", "dig_wood0" if k.g == 14.0 else "ember", e.pos])

func explode(pos: Vector3, power: float, by: int) -> void:
	sv.near(pos, ["snd", "explode", pos])
	sv.near(pos, ["fx_at", "boom", pos])
	for q: Ent in list.values():
		var d := q.pos.distance_to(pos)
		if d < power * 1.8 and not q.def.is_empty(): damage(q, (1.0 - d / (power * 1.8)) * power * 7, (q.pos - pos).normalized() * 9, maxi(0, by))
	for q: GameServer.PState in sv.players.values():
		var d := (q.pos + Vector3(0, .9, 0)).distance_to(pos)
		if d < power * 1.8 and (q.pid == by or by <= 0 or sv.rules.pvp): sv.hurt(q, (1.0 - d / (power * 1.8)) * power * 5, "폭발에 휘말림", (q.pos - pos).normalized() * 9)
	if not sv.rules.grief: return
	var shooter: GameServer.PState = sv.players.get(by)
	if shooter and not sv.can_build(shooter): return
	var n := ceili(power)
	var c := Vector3i(pos.floor())
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			for z in range(-n, n + 1):
				var q := c + Vector3i(x, y, z)
				var dist := Vector3(x, y, z).length() + rng.randf() * .8
				var id := sv.world.get_blockv(q)
				if id == 0 or dist > power or Reg.t_fluid[id] or q.y < 1: continue
				var h := float(Reg.blocks[id].get("hardness", 1))
				if h < 0 or h > power * 1.6 * (1.4 - dist / power) or sv.block_ents.has(q): continue
				if rng.randf() < .35: sv._drops(id, q, "iron_pickaxe")
				sv.world.set_block(q.x, q.y, q.z, 0)

func damage(e: Ent, dmg: float, kb: Vector3, by_pid: int) -> void:
	if e.def.is_empty() or e.hurt_t > 0 or dmg <= 0: return
	if by_pid and e.owner != "" and sv.players.has(by_pid) and sv.players[by_pid].uuid == e.owner: return
	dmg *= 1.0 - minf(.6, float(e.def.get("armor", 0)) * .06)
	e.hp -= dmg
	e.hurt_t = 0.3
	e.sit = false
	e.vel += (Vector3(kb.x, 0, kb.z) + Vector3(0, 4.5 if kb != Vector3.ZERO else 0.0, 0)) * (1.0 - float(e.def.get("kb_resist", 0)))
	sv.near(e.pos, ["hurt", e.id])
	sv.near(e.pos, ["snd", "hurt", e.pos])
	var p: GameServer.PState = sv.players.get(by_pid)
	if p:
		if e.def.has("thorns") and e.pos.distance_to(p.pos) < 3: sv.hurt(p, float(e.def.thorns), e.def.name + "의 가시에 찔림")
		if e.def.has("damage") and e.def.kind != "passive": e.target = by_pid; e.anger = 25
		else:
			e.goal = e.pos + (e.pos - p.pos).normalized() * 10
			e.think = 4.0
		if e.def.get("pack", false) or e.def.kind == "npc":
			for o: Ent in list.values(): if (o.type == e.type or e.def.kind == "npc" and o.def.get("defends", false)) and o.owner == "" and o.pos.distance_to(e.pos) < 16 and o.def.has("damage"): o.target = by_pid; o.anger = 25
	if e.hp <= 0: _die(e, p)

func _die(e: Ent, p: GameServer.PState) -> void:
	var luck := 0
	if p: luck = Inv.eng(p.inv[p.sel], "loot") + Fx.lvl(p, "luck")
	if e.baby <= 0:
		for st: Dictionary in Reg.roll_loot(str(e.def.get("loot", "")), rng, luck): drop({"id": st.id, "n": st.n, "d": 0}, e.pos + Vector3(0, .4, 0))
	if p:
		sv.give_xp(p, int(e.def.get("xp", 2)))
		sv.scripts.fire("entity_death", {"entity": e.type, "player": p.name, "x": floori(e.pos.x), "y": floori(e.pos.y), "z": floori(e.pos.z)})
	if e.def.has("splits"):
		for i in 3: spawn(e.def.splits, e.pos + Vector3(rng.randf_range(-.5, .5), .2, rng.randf_range(-.5, .5)))
	if e.def.kind == "boss":
		sv.announce("%s을(를) 쓰러뜨렸습니다!%s" % [e.def.name, " (%s)" % p.name if p else ""])
		for q: GameServer.PState in sv.players.values(): if q.pos.distance_to(e.pos) < 40 and q != p: sv.give_xp(q, int(e.def.get("xp", 80)) / 2)
	if e.owner != "":
		for q: GameServer.PState in sv.players.values(): if q.uuid == e.owner: sv.say(q, "%s이(가) 쓰러졌습니다." % (e.title if e.title != "" else e.def.name))
	sv.near(e.pos, ["poof", e.pos])
	remove(e)

# ------------------------------------------------------------------ AI
func _find_player(e: Ent, r: float) -> int:
	var best := r
	var id := 0
	for p: GameServer.PState in sv.players.values():
		var q := p.pos.distance_to(e.pos)
		if Fx.lvl(p, "stealth") > 0: q *= 3.0
		if p.flags & 1: q *= 1.4
		if q < best and not p.dead and p.mode != "creative": best = q; id = p.pid
	return id
func _find_ent(e: Ent, r: float, f: Callable) -> int:
	var best := r
	var id := 0
	for o: Ent in list.values():
		if o == e or o.def.is_empty(): continue
		var q := o.pos.distance_to(e.pos)
		if q < best and f.call(o): best = q; id = o.id
	return id

func _wander(e: Ent, r: float) -> Vector3:
	var g := e.pos + Vector3(rng.randf_range(-r, r), 0, rng.randf_range(-r, r))
	if (e.def.kind == "npc" and not e.def.get("roams", false)) and g.distance_to(e.home) > 14: g = e.home
	return g

func _mob(e: Ent, dt: float) -> void:
	var d := e.def
	var w := sv.world
	var kind: String = d.get("kind", "passive")
	var hostile: bool = d.get("hostile", false) and e.owner == ""
	e.hurt_t = maxf(0, e.hurt_t - dt)
	e.cooldown = maxf(0, e.cooldown - dt)
	e.special = maxf(0, e.special - dt)
	e.love = maxf(0, e.love - dt)
	e.baby = maxf(0, e.baby - dt)
	e.anger = maxf(0, e.anger - dt)
	if not e.fx.is_empty():
		sv.fx.tick_ent(e, dt)
		if not list.has(e.id): return
	var bx := floori(e.pos.x)
	var by := floori(e.pos.y)
	var bz := floori(e.pos.z)
	var feet := w.get_block(bx, by, bz)
	var fluid := Reg.t_fluid[feet]
	if fluid == 2 and not d.get("glow", false) and not d.get("fireproof", false) and e.hurt_t <= 0: damage(e, 3, Vector3.ZERO, 0)
	if d.get("sun_burn", false) and e.hurt_t <= 0 and sv.daylight() > 0.6 and w.get_light(bx, mini(by + 1, 127), bz) >> 4 == 15 and fluid == 0: damage(e, 2, Vector3.ZERO, 0)
	if not list.has(e.id): return
	if e.rider:
		var r: GameServer.PState = sv.players.get(e.rider)
		if r and r.mount == e.id: e.vel = (r.pos - e.pos) / dt; e.pos = r.pos; e.yaw = r.yaw; return
		e.rider = 0
	if e.sit: e.vel = Vector3(0, e.vel.y, 0)
	if d.has("lays") and e.baby <= 0:
		e.timer -= dt
		if e.timer <= 0: e.timer = rng.randf_range(240, 500); drop(Inv.make(d.lays), e.pos + Vector3(0, .3, 0))
	if d.get("regen", 0) and _n % 20 == 0: e.hp = minf(float(d.hp), e.hp + float(d.regen))
	var fly: bool = d.get("flies", false)
	var swim: bool = kind == "aquatic" or d.get("in_water", false)
	var speed := float(d.get("speed", 1.5))
	if e.fx.has("slow"): speed *= .7 - .15 * e.fx.slow[1]
	if e.fx.has("speed"): speed *= 1.25
	speed *= 1.0 - float(Reg.blocks[feet].get("slow", 0)) * .8
	e.think -= dt
	if e.think <= 0 and not e.sit: _decide(e, hostile, kind)
	if not list.has(e.id): return
	# --- pursue and attack
	var tp := Vector3.INF
	var p: GameServer.PState = sv.players.get(e.target)
	if p and (p.dead or p.mode == "creative" or p.pos.distance_to(e.pos) > (48 if kind == "boss" else 28)): e.target = 0; p = null
	var o: Ent = list.get(e.prey)
	if o and o.pos.distance_to(e.pos) > 24: e.prey = 0; o = null
	if p: tp = p.pos
	elif o: tp = o.pos
	if tp != Vector3.INF and not e.sit:
		var to := tp - e.pos
		var flat := Vector2(to.x, to.z).length()
		speed *= 1.0 if d.has("ranged") else 1.15
		e.goal = tp
		var reach := e.half + 0.95
		if d.has("ranged"):
			if flat < (12.0 if kind == "boss" else 7.0) and _sees(e, tp): e.goal = null if not fly else e.pos + Vector3(-to.z, 0, to.x).normalized() * 3; e.yaw = lerp_angle(e.yaw, atan2(-to.x, -to.z), .4)
			if flat < 22 and e.cooldown <= 0 and _sees(e, tp):
				e.cooldown = 2.4 if kind != "boss" else (1.1 if e.hp < float(d.hp) * .5 else 1.8)
				var from := e.pos + Vector3(0, e.height * .8, 0) + Vector3(to.x, 0, to.z).normalized() * e.half
				var aim := tp + Vector3(0, 1.1, 0) - from
				var g := float(PROJ.get(d.ranged, PROJ.arrow).g)
				for i in (3 if kind == "boss" else 1):
					var sp := 15.0
					var t := aim.length() / sp
					shoot(d.ranged, from, (aim.normalized() * sp + Vector3(0, g * t * .5, 0)).rotated(Vector3.UP, [0.0, .22, -.22][i]), 0 if hostile else (p.pid if p == null else 0), float(d.get("damage", 2)) * (.6 if kind == "boss" else 1.0) * _hard())
				sv.near(e.pos, ["snd", "bow" if d.ranged == "arrow" else "ember", e.pos])
		if flat < reach and absf(to.y) < maxf(1.6, e.height) and e.cooldown <= 0 and (not d.has("ranged") or kind == "boss"):
			e.cooldown = 1.0
			_strike(e, p, o, to)
			if not list.has(e.id): return
		elif e.special <= 0 and flat < 12: _special(e, p, tp, flat)
		if not list.has(e.id): return
	# --- movement
	var want := Vector3.ZERO
	if e.goal != null and not e.sit:
		var g: Vector3 = e.goal
		var to2 := g - e.pos
		if not fly and not (swim and fluid): to2.y = 0
		if to2.length() < 0.6 or tp != Vector3.INF and Vector2(to2.x, to2.z).length() < e.half + .45: e.goal = null
		else:
			want = to2.normalized() * speed
			e.yaw = lerp_angle(e.yaw, atan2(-to2.x, -to2.z), minf(1, dt * 8))
			if not hostile and e.ground and not fly and not swim and not d.get("swims", false) and e.owner == "":      # stay away from cliffs and fluids
				var a := e.pos + Vector3(want.x, 0, want.z).normalized() * 0.9
				var fall := 0
				while fall < 4 and Reg.t_solid[w.get_block(floori(a.x), by - 1 - fall, floori(a.z))] == 0: fall += 1
				if fall >= 4 or Reg.t_fluid[w.get_block(floori(a.x), by - 1, floori(a.z))]: e.goal = null; want = Vector3.ZERO
	if fly:
		var below := e.pos.y - w.top_y(bx, bz)
		if want == Vector3.ZERO or tp == Vector3.INF: want.y += clampf((3.0 if kind != "boss" else 7.0) - below, -1, 1) * .9 if not d.get("cave", false) else sin(e.age * 2) * .4
		elif tp != Vector3.INF and d.has("ranged"): want.y = clampf(tp.y + (4.0 if kind != "boss" else 8.0) - e.pos.y, -3, 3)
		e.vel = e.vel.lerp(want, minf(1, dt * 3))
		if fluid: e.vel.y = 2
	elif swim and fluid:
		if want == Vector3.ZERO: want.y = sin(e.age + e.id) * .25
		if Reg.t_fluid[w.get_block(bx, floori(e.pos.y + e.height * .6 + want.y * .3), bz)] == 0: want.y = -.6
		var a := Vector3i((e.pos + Vector3(want.x, 0, want.z).normalized() * (e.half + .5)).floor())
		if want.length() > .5 and Reg.t_fluid[w.get_blockv(a)] == 0 and tp == Vector3.INF: e.goal = null; want.x = 0; want.z = 0
		e.vel = e.vel.lerp(want, minf(1, dt * 4))
	else:
		if swim and kind == "aquatic" and e.hurt_t <= 0 and _n % 30 == 0: damage(e, 1, Vector3.ZERO, 0)
		if not list.has(e.id): return
		var k := minf(1.0, dt * (10.0 if e.ground else 3.0))
		if (d.get("hops", false) or swim and e.ground) and e.ground and want != Vector3.ZERO: e.vel.y = 6.5
		e.vel.x = lerpf(e.vel.x, want.x, k)
		e.vel.z = lerpf(e.vel.z, want.z, k)
		if fluid: e.vel.y = lerpf(e.vel.y, 2.4, minf(1, dt * 5))
		else: e.vel.y = maxf(e.vel.y - 26.0 * dt, -3.0 if d.get("slow_fall", false) or e.fx.has("slow_fall") else -40.0)
		if e.wall and want != Vector3.ZERO:
			if d.get("climbs", false): e.vel.y = 3.0
			elif e.ground: e.vel.y = 8.2
	var before := e.vel.y
	if d.get("phases", false): e.pos += e.vel * dt; return
	var r := VoxelPhysics.move(w, e.pos, e.half, e.height, e.vel * dt, 0.55, e.ground)
	e.pos = r.pos
	e.wall = r.wall
	if r.ground:
		if before < -15 and not e.ground and not fly: damage(e, (-before - 13) * .8, Vector3.ZERO, 0)
		var under := w.get_block(floori(e.pos.x), floori(e.pos.y - .1), floori(e.pos.z))
		e.vel.y = 14.0 if Reg.blocks[under].get("auto", "") == "jump_pad" else 0.0
		sv.machines.step_on(e.pos, "living")
	elif r.ceil: e.vel.y = 0
	e.ground = r.ground
	if e.wall and d.get("breaks_doors", false) and tp != Vector3.INF and sv.rules.grief and rng.randf() < .01:
		var q := Vector3i((e.pos + Vector3(-sin(e.yaw), .5, -cos(e.yaw)) * .9).floor())
		var id := w.get_blockv(q)
		if Reg.blocks[id].get("src", {}).get("shape", "") == "door" and Reg.blocks[id].get("tool", "") != "pickaxe": sv.near(Vector3(q), ["brk", q, id, 0]); w.set_block(q.x, q.y, q.z, 0)
	if e.pos.y < -10: remove(e)

func _hard() -> float: return [0.0, 0.6, 1.0, 1.5][sv.difficulty]

func _strike(e: Ent, p: GameServer.PState, o: Ent, to: Vector3) -> void:
	var d := e.def
	var kb := Vector3(to.x, 0, to.z).normalized() * (6.0 if not d.get("charges", false) else 11.0)
	if d.has("explodes"):
		remove(e)
		return explode(e.pos + Vector3(0, .5, 0), float(d.explodes), 0)
	if p:
		sv.hurt(p, float(d.get("damage", 2)) * (_hard() if d.get("hostile", false) else 1.0), d.name + "에게 당함", kb, false, e)
		if d.has("effect") and p.block_t <= 0: sv.fx.apply(p, d.effect[0], float(d.effect[1]), int(d.effect[2]))
	elif o:
		damage(o, float(d.get("damage", 3)), kb, 0)
		if d.has("effect") and list.has(o.id): sv.fx.apply_ent(o, d.effect[0], float(d.effect[1]), int(d.effect[2]))
	sv.near(e.pos, ["swing", e.id])

func _special(e: Ent, p: GameServer.PState, tp: Vector3, flat: float) -> void:
	var d := e.def
	e.special = 4.0
	if d.get("leaps", false) or d.get("charges", false):
		if e.ground and flat > 2.5:
			var v := (tp - e.pos).normalized() * (9.0 if d.get("leaps", false) else 12.0)
			e.vel = Vector3(v.x, 6.5 if d.get("leaps", false) else 2.0, v.z)
	elif d.get("teleports", false):
		var q := tp + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
		q.y = floorf(q.y) + .05
		if not VoxelPhysics.overlaps(sv.world, q, e.half, e.height): sv.near(e.pos, ["poof", e.pos]); e.pos = q; sv.near(q, ["snd", "teleport", q]); sv.retrack(e.id)
	elif d.get("kind", "") == "boss":
		var low := e.hp < float(d.hp) * .5
		e.special = 6.0 if low else 9.0
		if d.has("summons") and rng.randf() < .6:
			var n := 0
			for o: Ent in list.values(): if o.type == d.summons and o.pos.distance_to(e.pos) < 24: n += 1
			for i in clampi(6 - n, 0, 3 if low else 2):
				var s := spawn(d.summons, e.pos + Vector3(rng.randf_range(-3, 3), .5, rng.randf_range(-3, 3)))
				if s and p: s.target = p.pid; sv.near(s.pos, ["poof", s.pos])
			sv.near(e.pos, ["snd", "boss", e.pos])
		elif flat < 7:                       # ground slam
			sv.near(e.pos, ["snd", "explode", e.pos])
			sv.near(e.pos, ["fx_at", "slam", e.pos])
			for q: GameServer.PState in sv.players.values():
				if q.pos.distance_to(e.pos) < 7: sv.hurt(q, float(d.get("damage", 8)) * .7 * _hard(), d.name + "의 충격파", (q.pos - e.pos).normalized() * 11 + Vector3(0, 3, 0), false, e)

func _decide(e: Ent, hostile: bool, kind: String) -> void:
	var d := e.def
	e.think = rng.randf_range(.4, .6) if hostile else rng.randf_range(2, 5)
	if rng.randf() < (.02 if hostile else .1) and d.get("sound", "") != "": sv.near(e.pos, ["snd", d.sound, e.pos])
	if e.love > 0:
		for o: Ent in list.values():
			if o != e and o.type == e.type and o.love > 0 and o.pos.distance_to(e.pos) < 8:
				e.goal = o.pos
				e.think = 0.5
				if o.pos.distance_to(e.pos) < e.half * 2 + .8:
					e.love = 0
					o.love = 0
					var kid := spawn(e.type, e.pos)
					kid.baby = 240.0
					kid.persistent = true
					kid.owner = e.owner
					sv.near(e.pos, ["heart", e.pos + Vector3(0, e.height, 0)])
				return
	if e.owner != "":
		e.think = .4
		for q: GameServer.PState in sv.players.values():
			if q.uuid != e.owner: continue
			var dist := q.pos.distance_to(e.pos)
			if d.has("damage") and q.last_hit and list.has(q.last_hit) and list[q.last_hit].owner == "" and dist < 20: e.prey = q.last_hit; return
			if dist > 28 and sv.world.is_lit(floori(q.pos.x), floori(q.pos.z)): e.pos = q.pos + Vector3(rng.randf_range(-2, 2), .2, rng.randf_range(-2, 2)); sv.retrack(e.id)
			elif dist > 4: e.goal = q.pos
			elif rng.randf() < .1: e.goal = _wander(e, 3)
			return
		e.goal = null
		return
	if hostile:
		var t := _find_player(e, 40.0 if kind == "boss" else 18.0)
		if t or e.anger <= 0: e.target = t
		if e.target == 0 and e.prey == 0:
			if rng.randf() < .1: e.prey = _find_ent(e, 12, func(o: Ent) -> bool: return o.def.get("kind", "") == "npc" or o.owner != "")
			if rng.randf() < .2: e.goal = _wander(e, 7)
		if d.has("id") and e.type == "shade" and _find_ent(e, 7, func(o: Ent) -> bool: return o.def.get("scares", []).has(e.type)): e.target = 0; e.goal = _wander(e, 12)
		return
	if e.anger > 0: e.think = .5; return
	e.target = 0
	e.prey = 0
	if d.get("defends", false):
		e.think = 1
		e.prey = _find_ent(e, 16, func(o: Ent) -> bool: return o.def.get("hostile", false) and o.owner == "")
		if e.prey: return
	if d.has("hunts") and rng.randf() < .15:
		e.prey = _find_ent(e, 14, func(o: Ent) -> bool: return d.hunts.has(o.type) and o.owner == "")
		if e.prey: return
	if d.get("heals", false):
		for q: GameServer.PState in sv.players.values(): if q.pos.distance_to(e.pos) < 8 and not q.fx.has("regen"): sv.fx.apply(q, "regen", 8)
	if d.get("flees", false):
		for q: GameServer.PState in sv.players.values():
			if not q.dead and not q.flags & 1 and q.pos.distance_to(e.pos) < 6 and sv._held(q) != d.get("food", "-") and sv._held(q) != d.get("tame", "-"):
				e.goal = e.pos + (e.pos - q.pos).normalized() * 9
				e.think = 1.5
				return
	for q: GameServer.PState in sv.players.values():
		var h := sv._held(q)
		if h != "" and (h == d.get("food", "-") or h == d.get("tame", "-")) and q.pos.distance_to(e.pos) < 9: e.goal = q.pos; e.think = 0.4; return
	e.goal = _wander(e, 6 if kind != "flying" else 10) if rng.randf() < 0.6 else null
	if e.goal != null and (kind == "aquatic" or kind == "flying"): e.goal.y += rng.randf_range(-2, 2)

func _sees(e: Ent, to: Vector3) -> bool:
	var a := e.pos + Vector3(0, e.height * .8, 0)
	var b := to + Vector3(0, 1.2, 0)
	var h := sv.world.raycast(a, (b - a).normalized(), a.distance_to(b))
	return h.is_empty() or not Reg.t_opaque[h.id]

# ------------------------------------------------------------------ spawning
static func category(d: Dictionary) -> String:
	if d.get("kind", "passive") == "aquatic" or d.get("in_water", false): return "water"
	if d.get("cave", false) and not d.get("hostile", false): return "cave"
	return "hostile" if d.get("hostile", false) else "day"

func _pool(cat: String, biome: String) -> Array:
	var key := cat + biome
	if _pools.has(key): return _pools[key]
	var out := []
	for d: Dictionary in Reg.entities.values():
		if int(d.get("weight", 0)) <= 0 or category(d) != cat: continue
		var bs: Array = d.get("biomes", [])
		if bs.is_empty() or bs.has(biome): out.append(d)
	_pools[key] = out
	return out

func _spawning() -> void:
	var cnt := {"hostile": 0, "day": 0, "water": 0, "cave": 0}
	for e: Ent in list.values():
		if e.def.is_empty(): continue
		var far := sv.nearest_dist(e.pos)
		var boss: bool = e.def.get("kind", "") == "boss"
		if e.def.get("hostile", false) and not boss and e.owner == "":
			if far > 70 or (far > 36 and rng.randf() < 0.03 and not e.persistent) or sv.difficulty == 0: remove(e); continue
		elif not e.persistent and e.owner == "" and not boss and category(e.def) != "day" and far > 64: remove(e); continue
		if far < 80: cnt[category(e.def)] += 1
	if not sv.rules.mobs or sv.players.is_empty(): return
	var np := sv.players.size()
	var cap := {"hostile": 16 * np, "day": 14 + 6 * np, "water": 10 + 4 * np, "cave": 4 * np}
	for p: GameServer.PState in sv.players.values():
		for a in 5:
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(20, 46)
			var x := floori(p.pos.x + cos(ang) * dist)
			var z := floori(p.pos.z + sin(ang) * dist)
			if not sv.world.is_lit(x, z): continue
			var top := sv.world.top_y(x, z)
			var cy := _cave_floor(x, z, clampi(int(p.pos.y) + rng.randi_range(-14, 14), 3, maxi(4, top - 3)))
			if Reg.t_fluid[sv.world.get_block(x, top + 1, z)] == 1:
				if cnt.water < cap.water and rng.randf() < .3: cnt.water += _spawn_at(x, rng.randi_range(top + 1, maxi(top + 1, WorldGenerator.SEA - 1)), z, "water")
				continue
			if cnt.hostile < cap.hostile and sv.difficulty > 0: cnt.hostile += _spawn_at(x, top + 1 if rng.randf() < 0.5 or cy < 0 else cy, z, "hostile")
			if cnt.cave < cap.cave and cy > 0 and rng.randf() < .1: cnt.cave += _spawn_at(x, cy, z, "cave")
			if cnt.day < cap.day and rng.randf() < 0.14: cnt.day += _spawn_at(x, top + 1, z, "day")
	# dungeon spawners
	for pos: Vector3i in sv.spawners.keys():
		if not sv.world.is_lit(pos.x, pos.z): continue
		var b := Reg.blocks[sv.world.get_blockv(pos)]
		if b.base != "spawner": sv.spawners.erase(pos); continue
		if sv.difficulty == 0 or rng.randf() > 0.15 or sv.nearest_dist(Vector3(pos)) > 14: continue
		var kinds: Array = ["shade", "crawler", "emberling"]
		if sv.world.gen.has_method("structures_near"):
			for s: Dictionary in sv.world.gen.structures_near(pos.x >> 4, pos.z >> 4):
				if s.s.has("spawner") and pos.x >= s.x0 and pos.x < s.x0 + s.w and pos.z >= s.z0 and pos.z < s.z0 + s.d and absi(pos.y - s.y) < 20: kinds = s.s.spawner
		var n := 0
		for e: Ent in list.values(): if e.def.get("hostile", false) and e.pos.distance_to(Vector3(pos)) < 12: n += 1
		if n < 4:
			var q := Vector3(pos) + Vector3(rng.randi_range(-3, 3) + .5, 0, rng.randi_range(-3, 3) + .5)
			if not VoxelPhysics.overlaps(sv.world, q, .4, 1.8):
				spawn(kinds[rng.randi() % kinds.size()], q)
				sv.near(q, ["poof", q])

func _cave_floor(x: int, z: int, y: int) -> int:
	for i in 12:
		if y - i < 2: return -1
		if sv.world.get_block(x, y - i, z) == 0 and Reg.t_solid[sv.world.get_block(x, y - i - 1, z)]: return y - i
	return -1
func _dark(x: int, y: int, z: int) -> bool:
	if y >= Chunk.H: return false
	var l := sv.world.get_light(x, y, z)
	return (l & 15) < 5 and (l >> 4) * sv.daylight() < 5.0

## Tries to spawn one group; returns how many creatures appeared.
func _spawn_at(x: int, y: int, z: int, cat: String) -> int:
	if y < 2 or y >= Chunk.H - 2: return 0
	var pos := Vector3(x + .5, y, z + .5)
	var here := sv.world.get_block(x, y, z)
	var w := sv.world
	if cat == "water": if Reg.t_fluid[here] != 1: return 0
	elif here and Reg.t_shape[here] != Reg.Shape.CROSS: return 0
	var under := w.get_block(x, y - 1, z)
	if cat != "water" and not Reg.t_solid[under]: return 0
	var top_name := Reg.bname(under)
	if cat == "day" and (top_name.ends_with("_leaves") or top_name.ends_with("_log") or top_name.ends_with("_cap")): return 0   # not on treetops
	var surface := y > w.top_y(x, z)
	var dark := _dark(x, y, z)
	var pool := _pool(cat, Reg.biomes[w.biome_at(x, z)].id)
	var opts := []
	var total := 0
	for d: Dictionary in pool:
		if d.has("min_depth") and y > int(d.min_depth): continue
		if d.get("day", false) and sv.daylight() < .5 or d.get("night", false) and sv.daylight() > .5: continue
		if d.get("rare", false) and rng.randf() > .08: continue
		if cat == "hostile" and not dark and not (d.get("day", false) and surface): continue
		if cat == "day" and not (surface and (sv.daylight() > .4 or d.get("night", false))): continue
		if cat == "water" and d.get("hostile", false) and sv.difficulty == 0: continue
		total += int(d.weight)
		opts.append([total, d])
	if total == 0: return 0
	if cat == "hostile" and sv.machines.repelled(pos): return 0
	var r := rng.randi() % total
	for e: Array in opts:
		if r >= e[0]: continue
		var d: Dictionary = e[1]
		if cat != "water" and VoxelPhysics.overlaps(w, pos, float(d.width) * .5, float(d.height)): return 0
		var n := 1
		if d.get("pack", false) or cat == "water" and not d.get("hostile", false): n = rng.randi_range(2, 4)
		elif cat == "day" and d.kind == "passive" and not d.get("rare", false): n = rng.randi_range(1, 3)
		for i in n: spawn(d.id, pos + Vector3(0, 0.02, 0))
		return n
	return 0

# ------------------------------------------------------------------ persistence
func save() -> Array:
	var out := []
	for e: Ent in list.values():
		if e.type == "item": out.append({"t": "item", "p": e.pos, "s": e.stack, "a": e.age})
		elif not e.def.is_empty() and (not e.def.get("hostile", false) or e.def.kind == "boss" or e.owner != "" or e.persistent):
			var o := {"t": e.type, "p": e.pos, "h": e.hp, "b": e.baby, "m": e.home}
			if e.owner != "": o.o = e.owner; o.i = e.sit
			if e.title != "": o.n = e.title
			if e.persistent: o.k = true
			out.append(o)
	return out
func restore(a: Array) -> void:
	for d: Dictionary in a:
		if d.t == "item":
			var st: Variant = Inv.clean(d.s)
			if st == null: continue
			var e := drop(st, d.p, Vector3.ZERO)
			if e: e.age = d.a
		else:
			var m := spawn(d.t, d.p)
			if m == null: continue
			m.hp = d.h
			m.baby = d.get("b", 0.0)
			m.home = d.get("m", d.p)
			m.owner = d.get("o", "")
			m.sit = d.get("i", false)
			m.title = d.get("n", "")
			m.persistent = d.get("k", false)
