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
	var cooldown := 0.0
	var hurt_t := 0.0
	var love := 0.0
	var baby := 0.0
	var stack: Variant = null         # item entities
	var owner_pid := 0
	var dmg := 0.0
	var half := 0.3
	var height := 1.0
	var persistent := false

var sv: GameServer
var list := {}                          # eid -> Ent
var next_id := 1
var rng := RandomNumberGenerator.new()
var _spawn_t := 0.0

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
	e.hp = float(e.def.get("hp", 10))
	e.half = float(e.def.get("width", 0.6)) * 0.5
	e.height = float(e.def.get("height", 1.0))
	e.yaw = rng.randf() * TAU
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
	e.stack = st.duplicate()
	e.pos = pos
	e.vel = vel if vel != Vector3.INF else Vector3(rng.randf_range(-1.5, 1.5), 3, rng.randf_range(-1.5, 1.5))
	e.half = 0.12
	e.height = 0.25
	list[e.id] = e
	return e

func shoot(kind: String, pos: Vector3, vel: Vector3, owner_pid: int, dmg: float) -> void:
	var e := Ent.new()
	e.id = new_id()
	e.type = kind
	e.pos = pos
	e.vel = vel
	e.owner_pid = owner_pid
	e.dmg = dmg
	e.half = 0.1
	e.height = 0.2
	list[e.id] = e

func tick(dt: float) -> void:
	for e: Ent in list.values():
		if not sv.world.is_lit(floori(e.pos.x), floori(e.pos.z)): continue
		if sv.nearest_dist(e.pos) > 72.0: continue
		e.age += dt
		if e.type == "item": _item(e, dt)
		elif e.type == "arrow" or e.type == "ember": _projectile(e, dt)
		else: _mob(e, dt)
	_spawn_t -= dt
	if _spawn_t <= 0:
		_spawn_t = 1.0
		_spawning()

func remove(e: Ent) -> void: list.erase(e.id)

func _item(e: Ent, dt: float) -> void:
	var b := sv.world.get_block(floori(e.pos.x), floori(e.pos.y), floori(e.pos.z))
	var f := Reg.t_fluid[b]
	e.vel.y = e.vel.y + (-18.0 * dt if f == 0 else (1.5 - e.vel.y) * 0.2)
	if f == 2 and e.age > 0.5: remove(e); return
	if e.ground or f: e.vel = Vector3(e.vel.x * 0.7, e.vel.y, e.vel.z * 0.7)
	var r := VoxelPhysics.move(sv.world, e.pos, e.half, e.height, e.vel * dt)
	e.pos = r.pos
	e.ground = r.ground
	if r.ground: e.vel.y = 0
	if e.age > 300 or e.pos.y < -20: remove(e); return
	if e.age < 0.6: return
	for p: GameServer.PState in sv.players.values():
		if not p.dead and p.pos.distance_squared_to(e.pos - Vector3(0, .5, 0)) < 2.6:
			var left := Inv.add(p.inv, e.stack)
			if left < e.stack.n:
				sv.scripts.fire("item_pickup", {"player": p.name, "item": e.stack.id, "count": e.stack.n - left})
				sv.send_inv(p)
				sv.to(p, ["snd", "pop", p.pos])
				if left <= 0: remove(e); return
				e.stack.n = left

func _projectile(e: Ent, dt: float) -> void:
	e.vel.y -= (14.0 if e.type == "arrow" else 4.0) * dt
	var m := e.vel * dt
	var hit := sv.world.raycast(e.pos, m.normalized(), m.length())
	var seg_end: Vector3 = hit.point if not hit.is_empty() and Reg.t_solid[hit.id] else e.pos + m
	for o: Ent in list.values():
		if o == e or o.def.is_empty() or (e.owner_pid == 0 and o.def.get("hostile", false)): continue
		if AABB(o.pos - Vector3(o.half + .1, 0, o.half + .1), Vector3(o.half * 2 + .2, o.height, o.half * 2 + .2)).intersects_segment(e.pos, seg_end) != null:
			damage(o, e.dmg, e.vel.normalized() * 5, e.owner_pid)
			remove(e)
			return
	for p: GameServer.PState in sv.players.values():
		if p.pid == e.owner_pid or p.dead or (e.owner_pid != 0 and not sv.rules.pvp): continue
		if AABB(p.pos - Vector3(.4, 0, .4), Vector3(.8, 1.8, .8)).intersects_segment(e.pos, seg_end) != null:
			sv.hurt(p, e.dmg, "투사체에 맞음", e.vel.normalized() * 4)
			remove(e)
			return
	e.yaw = atan2(-e.vel.x, -e.vel.z)
	if not hit.is_empty() and Reg.t_solid[hit.id]:
		if e.type == "arrow" and e.owner_pid != 0: drop(Inv.make("arrow"), hit.point - e.vel.normalized() * 0.2, Vector3.ZERO)
		remove(e)
		return
	e.pos += m
	if e.age > 12 or e.pos.y < -20: remove(e)

func damage(e: Ent, dmg: float, kb: Vector3, by_pid: int) -> void:
	if e.def.is_empty() or e.hurt_t > 0: return
	e.hp -= dmg
	e.hurt_t = 0.35
	e.vel += (Vector3(kb.x, 0, kb.z) + Vector3(0, 4.5, 0)) * (1.0 - float(e.def.get("kb_resist", 0)))
	sv.near(e.pos, ["hurt", e.id])
	sv.near(e.pos, ["snd", "hurt", e.pos])
	if by_pid and sv.players.has(by_pid):
		if e.def.get("hostile", false) or e.def.has("damage"): e.target = by_pid
		else:
			var away: Vector3 = (e.pos - sv.players[by_pid].pos).normalized() * 10
			e.goal = e.pos + away
			e.think = 4.0
	if e.hp <= 0:
		if e.baby <= 0:
			for st: Dictionary in Reg.roll_loot(str(e.def.get("loot", "")), rng): drop({"id": st.id, "n": st.n, "d": 0}, e.pos + Vector3(0, .4, 0))
		if by_pid and sv.players.has(by_pid):
			sv.give_xp(sv.players[by_pid], int(e.def.get("xp", 2)))
			sv.scripts.fire("entity_death", {"entity": e.type, "player": sv.players[by_pid].name, "x": floori(e.pos.x), "y": floori(e.pos.y), "z": floori(e.pos.z)})
		sv.near(e.pos, ["poof", e.pos])
		remove(e)

func _mob(e: Ent, dt: float) -> void:
	var d := e.def
	var w := sv.world
	var hostile: bool = d.get("hostile", false)
	e.hurt_t = maxf(0, e.hurt_t - dt)
	e.cooldown = maxf(0, e.cooldown - dt)
	e.love = maxf(0, e.love - dt)
	e.baby = maxf(0, e.baby - dt)
	var bx := floori(e.pos.x)
	var by := floori(e.pos.y)
	var bz := floori(e.pos.z)
	var feet := w.get_block(bx, by, bz)
	var fluid := Reg.t_fluid[feet]
	if fluid == 2 and not d.get("glow", false) and e.hurt_t <= 0: damage(e, 3, Vector3.ZERO, 0)
	if d.get("sun_burn", false) and e.hurt_t <= 0 and sv.daylight() > 0.6 and w.get_light(bx, mini(by + 1, 127), bz) >> 4 == 15 and fluid == 0:
		damage(e, 2, Vector3.ZERO, 0)
	if not list.has(e.id): return
	e.think -= dt
	var speed := float(d.get("speed", 1.5))
	if hostile:
		if e.think <= 0:
			e.think = 0.5
			e.target = 0
			var best := 18.0
			for p: GameServer.PState in sv.players.values():
				var q := p.pos.distance_to(e.pos)
				if q < best and not p.dead and p.mode != "creative": best = q; e.target = p.pid
			if e.target == 0 and rng.randf() < 0.15: e.goal = e.pos + Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7))
			if rng.randf() < 0.02: sv.near(e.pos, ["snd", d.get("sound", ""), e.pos])
		if e.target and sv.players.has(e.target):
			var p: GameServer.PState = sv.players[e.target]
			var to: Vector3 = p.pos - e.pos
			var flat := Vector2(to.x, to.z).length()
			e.goal = p.pos
			if d.has("ranged"):
				if flat < 7: e.goal = null; e.yaw = atan2(-to.x, -to.z)
				if flat < 15 and e.cooldown <= 0 and _sees(e, p):
					e.cooldown = 2.4
					var from := e.pos + Vector3(0, e.height * .8, 0)
					var aim := p.pos + Vector3(0, 1.2, 0) - from
					shoot(d.ranged, from, (aim.normalized() + Vector3(0, aim.length() * .01, 0)) * 13.0, 0, float(d.get("damage", 2)))
					sv.near(e.pos, ["snd", "ember", e.pos])
			elif flat < e.half + 0.9 and absf(to.y) < maxf(1.6, e.height) and e.cooldown <= 0:
				e.cooldown = 1.0
				var mul: float = [0.0, 0.6, 1.0, 1.5][sv.difficulty]
				sv.hurt(p, float(d.get("damage", 2)) * mul, d.name + "에게 당함", Vector3(to.x, 0, to.z).normalized() * 6)
	else:
		if e.think <= 0:
			e.think = rng.randf_range(2, 6)
			e.goal = e.pos + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6)) if rng.randf() < 0.55 else null
			if rng.randf() < 0.12: sv.near(e.pos, ["snd", d.get("sound", ""), e.pos])
			if e.love > 0:
				for o: Ent in list.values():
					if o != e and o.type == e.type and o.love > 0 and o.pos.distance_to(e.pos) < 7:
						e.goal = o.pos
						e.think = 0.5
						if o.pos.distance_to(e.pos) < 1.6:
							e.love = 0
							o.love = 0
							var kid := spawn(e.type, e.pos)
							kid.baby = 240.0
							kid.persistent = true
							break
			elif d.has("food"):
				for p: GameServer.PState in sv.players.values():
					var h: Variant = p.inv[p.sel]
					if h != null and h.id == d.food and p.pos.distance_to(e.pos) < 8: e.goal = p.pos; e.think = 0.4
	var want := Vector2.ZERO
	if e.goal != null:
		var g: Vector3 = e.goal
		var to2 := Vector2(g.x - e.pos.x, g.z - e.pos.z)
		if to2.length() < 0.6: e.goal = null
		else:
			want = to2.normalized() * speed
			e.yaw = lerp_angle(e.yaw, atan2(-to2.x, -to2.y), minf(1, dt * 8))
			# passive creatures avoid walking off cliffs or into fluids
			if not hostile and e.ground:
				var a := e.pos + Vector3(want.x, 0, want.y).normalized() * 0.9
				var drop_ := 0
				while drop_ < 4 and Reg.t_solid[w.get_block(floori(a.x), by - 1 - drop_, floori(a.z))] == 0: drop_ += 1
				if drop_ >= 4 or Reg.t_fluid[w.get_block(floori(a.x), by - 1, floori(a.z))]: e.goal = null; want = Vector2.ZERO
	var k := minf(1.0, dt * (10.0 if e.ground else 3.0))
	if d.get("hops", false) and e.ground and want != Vector2.ZERO: e.vel.y = 6.5
	e.vel.x = lerpf(e.vel.x, want.x, k)
	e.vel.z = lerpf(e.vel.z, want.y, k)
	if fluid: e.vel.y = lerpf(e.vel.y, 2.4, dt * 5)
	else: e.vel.y = maxf(e.vel.y - 26.0 * dt, -3.0 if d.get("slow_fall", false) else -40.0)
	if e.wall and want != Vector2.ZERO:
		if d.get("climbs", false): e.vel.y = 3.0
		elif e.ground: e.vel.y = 8.2
	var before := e.vel.y
	var r := VoxelPhysics.move(w, e.pos, e.half, e.height, e.vel * dt, 0.55, e.ground)
	e.pos = r.pos
	e.wall = r.wall
	if r.ground:
		if before < -15 and not e.ground: damage(e, (-before - 13) * .8, Vector3.ZERO, 0)
		e.vel.y = 0
	elif r.ceil: e.vel.y = 0
	e.ground = r.ground
	if e.pos.y < -10: remove(e)

func _sees(e: Ent, p: GameServer.PState) -> bool:
	var a := e.pos + Vector3(0, e.height * .8, 0)
	var b := p.pos + Vector3(0, 1.4, 0)
	var h := sv.world.raycast(a, (b - a).normalized(), a.distance_to(b))
	return h.is_empty() or not Reg.t_opaque[h.id]

# ------------------------------------------------------------------ spawning
func _spawning() -> void:
	var hostile := 0
	var passive := 0
	for e: Ent in list.values():
		if e.def.is_empty(): continue
		var far := sv.nearest_dist(e.pos)
		if e.def.get("hostile", false):
			if e.type != "golem" and (far > 70 or (far > 36 and rng.randf() < 0.03) or sv.difficulty == 0): remove(e)
			else: hostile += 1
		elif far < 80: passive += 1
	if not sv.rules.mobs or sv.players.is_empty(): return
	var np := sv.players.size()
	for p: GameServer.PState in sv.players.values():
		for a in 4:
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(20, 44)
			var x := floori(p.pos.x + cos(ang) * dist)
			var z := floori(p.pos.z + sin(ang) * dist)
			if not sv.world.is_lit(x, z): continue
			if hostile < 14 * np and sv.difficulty > 0:
				var top := sv.world.top_y(x, z)
				var y := top + 1 if rng.randf() < 0.5 else _cave_floor(x, z, clampi(int(p.pos.y) + rng.randi_range(-14, 14), 3, maxi(4, top - 3)))
				if y > 0 and _dark(x, y, z) and _spawn_at(x, y, z, true): hostile += 1
			if passive < 10 + 6 * np and sv.daylight() > 0.5 and rng.randf() < 0.12:
				var y2 := sv.world.top_y(x, z) + 1
				if sv.world.get_block(x, y2 - 1, z) in [Reg.bid("grass"), Reg.bid("snow_grass"), Reg.bid("mud")]: _spawn_at(x, y2, z, false); passive += 1
	# dungeon spawners
	for pos: Vector3i in sv.spawners.keys():
		if sv.world.is_lit(pos.x, pos.z) and sv.world.get_blockv(pos) != Reg.bid("spawner"): sv.spawners.erase(pos); continue
		if sv.difficulty == 0 or rng.randf() > 0.15 or sv.nearest_dist(Vector3(pos)) > 14: continue
		var n := 0
		for e: Ent in list.values():
			if e.def.get("hostile", false) and e.pos.distance_to(Vector3(pos)) < 12: n += 1
		if n < 4:
			var q := Vector3(pos) + Vector3(rng.randi_range(-3, 3) + .5, 0, rng.randi_range(-3, 3) + .5)
			if not VoxelPhysics.overlaps(sv.world, q, .4, 1.8):
				spawn(["shade", "crawler", "emberling"][rng.randi() % 3], q)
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

func _spawn_at(x: int, y: int, z: int, hostile: bool) -> bool:
	var pos := Vector3(x + .5, y, z + .5)
	if sv.world.get_block(x, y, z) and Reg.t_shape[sv.world.get_block(x, y, z)] != Reg.Shape.CROSS: return false
	if not Reg.t_solid[sv.world.get_block(x, y - 1, z)]: return false
	var bk: String = WorldGenerator.BIOME_KEYS[sv.world.gen.biome_at(x, z)]
	var pool := []
	var total := 0
	for d: Dictionary in Reg.entities.values():
		if d.get("hostile", false) != hostile or int(d.get("weight", 0)) <= 0: continue
		var bs: Array = d.get("biomes", [])
		if not bs.is_empty() and not bs.has(bk): continue
		if d.has("min_depth") and y > int(d.min_depth): continue
		if d.has("sun_burn") and sv.daylight() > .6 and sv.world.get_light(x, y, z) >> 4 > 8: continue
		total += int(d.weight)
		pool.append([total, d.id, d])
	if total == 0: return false
	var r := rng.randi() % total
	for e: Array in pool:
		if r < e[0]:
			var d: Dictionary = e[2]
			if VoxelPhysics.overlaps(sv.world, pos, float(d.width) * .5, float(d.height)): return false
			var n := 1 if hostile or e[1] == "sunpig" else rng.randi_range(1, 3)
			for i in n: spawn(e[1], pos + Vector3(0, 0.02, 0))
			return true
	return false

# ------------------------------------------------------------------ persistence
func save() -> Array:
	var out := []
	for e: Ent in list.values():
		if e.type == "item": out.append({"t": "item", "p": e.pos, "s": e.stack, "a": e.age})
		elif not e.def.is_empty() and (not e.def.get("hostile", false) or e.type == "golem"): out.append({"t": e.type, "p": e.pos, "h": e.hp, "b": e.baby})
	return out
func restore(a: Array) -> void:
	for d: Dictionary in a:
		if d.t == "item":
			var e := drop(d.s, d.p, Vector3.ZERO)
			if e: e.age = d.a
		else:
			var m := spawn(d.t, d.p)
			if m: m.hp = d.h; m.baby = d.get("b", 0.0)
