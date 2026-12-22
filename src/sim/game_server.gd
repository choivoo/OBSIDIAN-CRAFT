class_name GameServer
extends Node
## Authoritative game simulation. The local player (pid 1) and remote peers use
## exactly the same message protocol; nothing here touches rendering or input.

const TICK := 0.05
const REACH := 6.5
const V3 := TYPE_VECTOR3
const V3I := TYPE_VECTOR3I
const I := TYPE_INT
const F := TYPE_FLOAT
const S := TYPE_STRING
const B := TYPE_BOOL
## Expected argument types for every client message; anything else is dropped.
const SIG := {
	"move": [V3, F, F, I], "dig": [V3I], "dig_stop": [], "break": [V3I], "use": [V3I, V3I, V3], "use_air": [], "eat": [], "shoot": [F], "use_ent": [I], "attack": [I],
	"sel": [I], "click": [S, I, I, B], "close": [], "craft": [S, I], "chat": [S], "respawn": [], "drop": [B], "creative": [S, I], "edit": [S, S], "wake": [], "swing": [], "ping": [I],
	"station": [S, I, I, S], "trade": [I], "warp": [I], "sign": [V3I, S], "sort": [S], "dismount": [], "elev": [I], "fill": [S]}

class PState:
	var pid := 0
	var uuid := ""
	var name := ""
	var eid := 0
	var skin := {}
	var pos := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var flags := 0
	var hp := 20.0
	var food := 20.0
	var sat := 5.0
	var air := 10.0
	var xp := 0
	var exh := 0.0
	var inv: Array = Inv.empty(36)
	var armor: Array = Inv.empty(6)     # head, chest, legs, feet, ring/amulet, cape
	var grid: Array = Inv.empty(9)      # crafting grid (first 4 without a workbench)
	var fx := {}
	var pas := {}
	var fx_t := 0.0
	var fx_n := 0
	var vault: Array = Inv.empty(27)    # void chest
	var bag: Array = Inv.empty(18)
	var marks: Array = []               # known waypoints [pos, name]
	var mount := 0
	var bobber := 0
	var last_hit := 0
	var hit_t := 0.0
	var block_t := 0.0                  # > 0 while a shield is raised
	var boss := false
	var chill := 0.0
	var station_ent := 0
	var signs := {}
	var cursor: Variant = null
	var sel := 0
	var mode := "survival"
	var spawn: Variant = null
	var fall_y := 0.0
	var dead := false
	var sleeping := false
	var station := ""                  # "", workbench, station, box, trade, waypoint, bag, vault
	var station_pos := Vector3i.ZERO
	var known := {}                    # eid -> true
	var sent := {}                     # chunk key -> true (remote peers)
	var view := 6
	var dig_pos: Variant = null
	var dig_at := 0.0
	var move_budget := 4.0
	var last_move := 0.0
	var attack_cd := 0.0
	var use_cd := 0.0
	var use_credit := 4.0                   # 8 uses per second on average; jitter may deliver a few at once
	var hurt_cd := 0.0
	var regen := 0.0
	var starve := 0.0
	var sel1: Variant = null
	var sel2: Variant = null
	var clip := {}
	var undo: Array = []
	var chat_t := 0.0
	var grace := 0.0                   # movement checks relaxed after teleports / knockback
	func level() -> int: return int(sqrt(xp / 7.0))
	func max_hp() -> float: return 20.0 + minf(10, level() / 5 * 2)
	func armor_points() -> float:
		var a := 0.0
		for s: Variant in armor:
			if s != null: a += float(Reg.item(s.id).get("armor", 0))
		return a
	func dig_bonus() -> float: return Reg.dig_bonus(Inv.eng(inv[sel], "efficiency"), Fx.lvl(self, "haste"))

var world := World.new()
var store: WorldStore
var players := {}                          # pid -> PState
var mobs: Mobs
var fluids: Fluids
var edit: WorldEdit
var scripts: ScriptHost
var machines: Machines
var items: ItemUse
var fx: Fx
var block_ents := {}                       # Vector3i -> {t, s, ...}
var growth := {}                           # Vector3i -> seconds left
var decay := {}                            # leaves awaiting a support check
var spawners := {}
var populated := {}
var saved_players := {}
var rules := {"pvp": false, "keep_inventory": false, "mobs": true, "grief": true}
var difficulty := 2
var time := 0.05
var day := 1
var weather := "clear"
var weather_left := 400.0
var world_spawn := Vector3(8, 80, 8)
var clock := 0.0                           # seconds since start
var local_pid := 1                         # 0 for a dedicated server
var send: Callable                         # (pid, message)
var kick_cb: Callable
var rng := RandomNumberGenerator.new()
var _acc := 0.0
var _n := 0
var _autosave := 60.0
var _changes := {}                         # batched block updates for this tick
var tick_us := 0

# ------------------------------------------------------------------ lifecycle
func setup(s: WorldStore) -> void:
	store = s
	var m := store.meta
	Addons.apply(m.get("addons", []), m.get("palette", []))
	m.palette = Reg.blocks.map(func(b: Dictionary) -> String: return b.id)
	if m.get("worldgen", {}).is_empty(): m.worldgen = Reg.worldgen.duplicate(true)
	rng.randomize()
	time = m.get("time", .05)
	day = m.get("day", 1)
	weather = m.get("weather", "clear")
	difficulty = m.get("difficulty", 2)
	rules.merge(m.get("rules", {}), true)
	world.store = store
	if not m.has("gen_version"): m.gen_version = 1
	world.gen = WorldGenerator.create(m)
	world_spawn = Vector3(world.gen.find_spawn()) + Vector3(.5, 0, .5)
	if m.has("spawn"): world_spawn = m.spawn
	add_child(world)
	mobs = Mobs.new(self)
	fluids = Fluids.new(world)
	edit = WorldEdit.new(self)
	scripts = ScriptHost.new(self)
	machines = Machines.new(self)
	items = ItemUse.new(self)
	fx = Fx.new(self)
	world.block_changed.connect(_on_block)
	world.chunk_loaded.connect(_on_chunk)
	var st: Variant = store.read("state.dat")
	if st is Dictionary:
		block_ents = st.get("block_ents", {})
		growth = st.get("growth", {})
		populated = st.get("populated", {})
		scripts.storage = st.get("storage", {})
		mobs.restore(st.get("ents", []))
	var ps: Variant = store.read("players.dat")
	if ps is Dictionary: saved_players = ps
	for a: Dictionary in Addons.active:
		for src: String in a.scripts: scripts.add(a.id, src, a.permissions)
	scripts.fire("world_load", {"day": day})

func save() -> Error:
	for p: PState in players.values(): saved_players[p.uuid] = _dump(p)
	var m := store.meta
	m.merge({"time": time, "day": day, "weather": weather, "difficulty": difficulty, "rules": rules, "played": int(Time.get_unix_time_from_system()), "spawn": world_spawn}, true)
	world.save_modified()
	var e1 := store.write("state.dat", {"block_ents": block_ents, "growth": growth, "populated": populated, "storage": scripts.storage, "ents": mobs.save()})
	var e2 := store.write("players.dat", saved_players)
	var e3 := store.flush()
	return e1 if e1 != OK else (e2 if e2 != OK else e3)

func shutdown() -> void:
	save()
	world.close()

static func _dump(p: PState) -> Dictionary:
	return {"name": p.name, "pos": p.pos, "yaw": p.yaw, "hp": p.hp, "food": p.food, "sat": p.sat, "xp": p.xp, "inv": p.inv.duplicate(true), "armor": p.armor.duplicate(true),
		"grid": p.grid.duplicate(true), "vault": p.vault.duplicate(true), "bag": p.bag.duplicate(true), "marks": p.marks.duplicate(true), "fx": p.fx.duplicate(true), "cursor": p.cursor, "sel": p.sel, "mode": p.mode, "spawn": p.spawn, "dead": p.dead}

# ------------------------------------------------------------------ players
func is_op(p: PState) -> bool: return p.pid == local_pid or store.meta.get("ops", []).has(p.uuid)

## Player ids are derived from the secret token, so nobody can impersonate by name.
func join(pid: int, uuid: String, pname: String, skin: Dictionary, view: int) -> PState:
	var p := PState.new()
	p.pid = pid
	p.uuid = uuid
	pname = pname.strip_edges().replace("\n", "").left(16)
	if pname == "": pname = "모험가"
	var base := pname
	var k := 2
	while players.values().any(func(o: PState) -> bool: return o.name == pname):
		pname = "%s_%d" % [base, k]
		k += 1
	p.name = pname
	p.eid = mobs.new_id()
	p.skin = SkinEditor.clean(skin)
	p.view = clampi(view, 2, 10)
	p.mode = store.meta.get("mode", "survival")
	p.pos = world_spawn
	if players.size() > 0 and store.meta.get("type", "") != "sky":        # do not stack newcomers on one spot
		var around := world_spawn + Vector3.RIGHT.rotated(Vector3.UP, players.size() * 1.3) * 1.6
		if world.is_loaded(floori(around.x), floori(around.z)) and not VoxelPhysics.overlaps(world, around, .3, 1.8) and VoxelPhysics.overlaps(world, around - Vector3(0, 1.0, 0), .3, .9): p.pos = around
	if saved_players.has(uuid):
		var d: Dictionary = saved_players[uuid]
		p.pos = d.pos
		p.yaw = d.yaw
		p.hp = d.hp
		p.food = d.food
		p.sat = d.sat
		p.xp = d.xp
		p.inv = Inv.sanitize(d.inv, 36)
		p.armor = Inv.sanitize(d.armor, 6)
		p.vault = Inv.sanitize(d.get("vault", []), 27)
		p.bag = Inv.sanitize(d.get("bag", []), 18)
		p.marks = d.get("marks", [])
		p.fx = d.get("fx", {})
		for st: Variant in Inv.sanitize(d.get("grid", []), 9) + [Inv.clean(d.get("cursor"))]: if st != null: Inv.add(p.inv, st)
		p.sel = d.sel
		p.mode = d.mode
		p.spawn = d.spawn
		p.dead = d.dead
	elif p.mode == "creative": Inv.add(p.inv, Inv.make("edit_wand"), 8, 9)
	p.fall_y = p.pos.y
	p.grace = 3.0
	players[pid] = p
	to(p, ["welcome", {"eid": p.eid, "pos": p.pos, "yaw": p.yaw, "name": p.name, "mode": p.mode, "sel": p.sel, "op": is_op(p), "world": store.meta.name, "seed": store.meta.seed if is_op(p) else 0}])
	sync_time(p)
	send_inv(p)
	send_stats(p)
	fx.refresh_passive(p)
	fx.send(p)
	if p.dead: to(p, ["dead", "쓰러져 있습니다"])
	announce("%s님이 접속했습니다." % p.name)
	_player_list()
	scripts.fire("player_join", {"player": p.name})
	return p

func leave(pid: int) -> void:
	var p: PState = players.get(pid)
	if p == null: return
	close_station(p)
	unmount(p)
	saved_players[p.uuid] = _dump(p)
	players.erase(pid)
	announce("%s님이 나갔습니다." % p.name)
	_player_list()
	scripts.fire("player_leave", {"player": p.name})

func _player_list() -> void:
	var l := players.values().map(func(q: PState) -> Array: return [q.name, q.mode, is_op(q)])
	for p: PState in players.values(): to(p, ["players", l])

func to(p: PState, msg: Array) -> void: send.call(p.pid, msg)
func say(p: PState, text: String) -> void: to(p, ["chat", text])
func announce(text: String) -> void:
	for p: PState in players.values(): say(p, text)
func near(pos: Vector3, msg: Array, r := 48.0) -> void:
	for p: PState in players.values():
		if p.pos.distance_squared_to(pos) < r * r: to(p, msg)
func nearest_dist(pos: Vector3) -> float:
	var b := INF
	for p: PState in players.values(): b = minf(b, p.pos.distance_to(pos))
	return b
func send_inv(p: PState) -> void:
	var out: Variant = null
	if p.grid.any(func(g: Variant) -> bool: return g != null):
		var r := grid_match(p)
		if not r.is_empty(): out = Inv.make(r.out, int(r.count))
	to(p, ["inv", p.inv.duplicate(true), p.armor.duplicate(true), p.cursor.duplicate(true) if p.cursor != null else null, p.grid.duplicate(true), out])
	if fx: fx.refresh_passive(p)
func send_stats(p: PState) -> void: to(p, ["stats", p.hp, p.max_hp(), p.food, p.air, p.xp, p.armor_points()])
func sync_time(p: PState = null) -> void:
	for q: PState in ([p] if p else players.values()): to(q, ["time", time, day, weather])
func daylight() -> float: return DayCycle.daylight(time) * (0.7 if weather != "clear" else 1.0)
func retrack(eid: int) -> void:
	for p: PState in players.values(): p.known.erase(eid)

func give(p: PState, st: Dictionary) -> void:
	var left := Inv.add(p.inv, st)
	if left > 0: mobs.drop(Inv.part(st, mini(left, 64)), p.pos + Vector3(0, 1, 0))
	send_inv(p)
func give_xp(p: PState, n: int) -> void:
	if n <= 0: return
	for a: Variant in p.armor + [p.inv[p.sel]]:
		if Inv.eng(a, "mending") and a.d > 0 and n > 0: a.d = maxi(0, a.d - n * 2); n = maxi(0, n - 1)
	var l := p.level()
	p.xp += n
	to(p, ["snd", "level" if p.level() > l else "xp", p.pos])
	if p.level() > l and p.level() % 5 == 0: say(p, "레벨 %d 달성! 최대 체력이 %d이(가) 되었습니다." % [p.level(), int(p.max_hp())])
	send_stats(p)

func teleport(p: PState, pos: Vector3) -> void:
	p.pos = pos
	p.fall_y = pos.y
	p.grace = 2.0
	to(p, ["tp", pos])

func hurt(p: PState, dmg: float, why: String, kb := Vector3.ZERO, pierce := false, src: Mobs.Ent = null) -> void:
	if p.dead or p.mode == "creative" or dmg <= 0 or p.hurt_cd > 0: return
	if not pierce:
		var held: Variant = p.inv[p.sel]
		if p.block_t > 0 and held != null and kb != Vector3.ZERO and look(p).dot(kb.normalized()) < -.2:
			dmg *= 1.0 - float(Reg.item(held.id).get("shield", 0))
			kb *= .3
			near(p.pos, ["snd", "shield", p.pos])
			_wear(p, 1 + int(dmg))
		var prot := 0
		for a: Variant in p.armor: prot += Inv.eng(a, "protection")
		dmg *= 1.0 - minf(0.8, p.armor_points() * 0.035)
		dmg *= 1.0 - minf(.4, prot * .04) - minf(.4, .15 * Fx.lvl(p, "resistance"))
		if src and src.def.get("undead", false) and Fx.lvl(p, "ward"): dmg *= .75
		for i in 4:
			var a: Variant = p.armor[i]
			if a == null: continue
			if src and mobs.list.has(src.id) and Inv.eng(a, "thorns") and rng.randf() < .3 * Inv.eng(a, "thorns"): mobs.damage(src, 2, Vector3.ZERO, p.pid)
			if rng.randf() < 0.6 / (1 + Inv.eng(a, "unbreaking")):
				a.d += 1
				if a.d >= int(Reg.item(a.id).get("durability", 100)): p.armor[i] = null; to(p, ["snd", "break_tool", p.pos])
				send_inv(p)
	if dmg < .05: return
	if src: p.last_hit = src.id; p.hit_t = 12
	p.hp -= dmg
	p.hurt_cd = 0.45
	p.exh += 0.1
	p.sleeping = false
	to(p, ["ouch", kb])
	near(p.pos, ["hurt", p.eid])
	if p.hp <= 0: _die(p, why)
	send_stats(p)

func _die(p: PState, why: String) -> void:
	p.hp = 0
	p.dead = true
	p.fx.clear()
	fx.send(p)
	unmount(p)
	close_station(p)
	if not rules.keep_inventory:
		for a: Array in [p.inv, p.armor]:
			for i in a.size():
				if a[i] != null: mobs.drop(a[i], p.pos + Vector3(0, 1, 0)); a[i] = null
		p.xp = p.xp / 2
		send_inv(p)
	announce("%s: %s" % [p.name, why])
	to(p, ["dead", why])
	scripts.fire("player_death", {"player": p.name, "reason": why})

func _safe(pos: Vector3) -> Vector3:
	for i in 60:
		if not VoxelPhysics.overlaps(world, pos, .3, 1.8): return pos
		pos.y += 1
	return pos

# ------------------------------------------------------------------ tick
var _stat: Array[int] = []
func _process(dt: float) -> void:
	_acc = minf(_acc + dt, 0.25)
	while _acc >= TICK:
		_acc -= TICK
		var t := Time.get_ticks_usec()
		tick()
		tick_us = Time.get_ticks_usec() - t
		if App.args.has("stats"):                   # dedicated server: --stats prints the load every 5 s
			_stat.append(tick_us)
			if _stat.size() >= int(5.0 / TICK):
				_stat.sort()
				print("tick p50 %.1f ms p99 %.1f ms max %.1f ms, players %d" % [_stat[_stat.size() / 2] / 1000.0, _stat[_stat.size() * 99 / 100] / 1000.0, _stat[-1] / 1000.0, players.size()])
				_stat.clear()

func tick() -> void:
	clock += TICK
	_n += 1
	time += TICK / DayCycle.DAY_SECONDS
	if time >= 1: time -= 1; day += 1
	var tk := []
	for p: PState in players.values(): tk.append([Vector2i(floori(p.pos.x) >> 4, floori(p.pos.z) >> 4), p.view + 1])
	if tk.is_empty() and local_pid == 0: tk.append([Vector2i(int(world_spawn.x) >> 4, int(world_spawn.z) >> 4), 2])
	world.tickets = tk
	for p: PState in players.values(): _tick_player(p, TICK)
	mobs.tick(TICK)
	fluids.step()
	if _n % 20 == 0: _second()
	machines.tick()
	_flush_blocks()
	if _n % 2 == 0:
		for p: PState in players.values(): _sync_ents(p)
	for p: PState in players.values():
		if p.pid != local_pid: _stream(p)
	if _n % 100 == 0: sync_time()
	_autosave -= TICK
	if _autosave <= 0:
		_autosave = 60.0
		save()

func _tick_player(p: PState, dt: float) -> void:
	for k in ["attack_cd", "use_cd", "hurt_cd", "grace", "hit_t", "block_t"]: p.set(k, maxf(0, p.get(k) - dt))
	p.use_credit = minf(4, p.use_credit + dt / .12)
	if p.hit_t <= 0: p.last_hit = 0
	var cap_ := 26.0 if p.mode == "creative" else (9.0 * (1.0 + .2 * Fx.lvl(p, "speed")) if p.mount == 0 else 14.0)
	p.move_budget = minf(p.move_budget + cap_ * dt, cap_ * 1.2)
	if p.dead or not world.is_loaded(floori(p.pos.x), floori(p.pos.z)): return
	fx.tick_player(p, dt)
	if p.dead: return
	if p.mount and not p.mount == -1 and not mobs.list.has(p.mount): unmount(p)
	machines.step_on(p.pos, "player")
	var x := floori(p.pos.x)
	var z := floori(p.pos.z)
	var head := world.get_block(x, floori(p.pos.y + 1.6), z)
	var feet := world.get_block(x, floori(p.pos.y + .2), z)
	if p.pos.y < -15:
		p.hurt_cd = 0
		if p.mode == "creative": teleport(p, _safe(world_spawn))
		else: hurt(p, 100, "세계 밖으로 떨어짐", Vector3.ZERO, true)
		return
	if p.mode == "creative": return
	var before := [p.hp, p.food, p.air]
	if Reg.t_fluid[head] == 1 and Fx.lvl(p, "water_breathing") == 0:
		p.air -= dt * 0.66
		if p.air <= 0: p.air = 0; hurt(p, 2 if p.hurt_cd <= 0 and _n % 20 == 0 else 0, "익사함", Vector3.ZERO, true)
	else: p.air = minf(10, p.air + dt * 4)
	if (Reg.t_fluid[feet] == 2 or Reg.t_fluid[head] == 2) and Fx.lvl(p, "fire_resist") == 0:
		hurt(p, 4, "용암에 빠짐")
		if p.dead: return
		if not p.fx.has("burning"): fx.apply(p, "burning", 5)
	_climate(p, dt, x, z, feet)
	for d: Vector3 in [Vector3(.35, .5, 0), Vector3(-.35, .5, 0), Vector3(0, .5, .35), Vector3(0, .5, -.35), Vector3(0, -.05, 0)]:
		var c := world.get_blockv(Vector3i((p.pos + d).floor()))
		if Reg.blocks[c].has("contact_damage") and (Reg.blocks[c].get("contact", "") != "floor" or d.y < 0 and not p.flags & 1 and Fx.lvl(p, "fire_resist") == 0): hurt(p, float(Reg.blocks[c].contact_damage), Reg.blocks[c].name + "에 찔림"); break
	if p.exh >= 4:
		p.exh -= 4
		if p.sat > 0: p.sat = maxf(0, p.sat - 1)
		elif difficulty > 0: p.food = maxf(0, p.food - 1)
	if p.food >= 16 and p.hp < p.max_hp():
		p.regen += dt
		if p.regen > 3: p.regen = 0; p.hp = minf(p.max_hp(), p.hp + 1); p.exh += 2.5
	elif p.food <= 0:
		p.starve += dt
		if p.starve > 4:
			p.starve = 0
			if p.hp > 1 or difficulty >= 3: hurt(p, 1, "굶어 쓰러짐", Vector3.ZERO, true)
	if before[0] != p.hp or before[1] != p.food or int(before[2] * 2) != int(p.air * 2): send_stats(p)

## Cold biomes chill anyone who is soaked or caught outside at night without warm gear.
func _climate(p: PState, dt: float, x: int, z: int, feet: int) -> void:
	var cold: bool = Reg.biomes[world.biome_at(x, z)].get("cold", false)
	var exposed := Reg.t_fluid[feet] == 1 or (DayCycle.is_night(time) or weather != "clear") and p.pos.y > world.top_y(x, z)
	var l := world.get_light(x, clampi(floori(p.pos.y + 1), 0, 127), z) & 15
	if cold and exposed and l < 8 and Fx.lvl(p, "warm") == 0: p.chill += dt * (3.0 if Reg.t_fluid[feet] == 1 else 1.0)
	else: p.chill = maxf(0, p.chill - dt * 5)
	if p.chill > 50:
		p.chill = 38
		to(p, ["toast", "몸이 얼어붙습니다! 불 가까이 가거나 따뜻한 옷·음식을 찾으세요."])
		fx.apply(p, "freezing", 4)

func _second() -> void:
	weather_left -= 1
	if weather_left <= 0: set_weather("clear" if weather != "clear" else ("storm" if rng.randf() < .25 else "rain"))
	if weather == "storm" and rng.randf() < .06:
		for p: PState in players.values(): to(p, ["thunder"])
		if rng.randf() < .3 and not players.is_empty():
			var q: PState = players.values().pick_random()
			var lx := floori(q.pos.x) + rng.randi_range(-30, 30)
			var lz := floori(q.pos.z) + rng.randi_range(-30, 30)
			if world.is_lit(lx, lz):
				var lp := Vector3(lx + .5, world.top_y(lx, lz) + 1, lz + .5)
				near(lp, ["fx_at", "bolt", lp], 80)
				for e: Mobs.Ent in mobs.list.values(): if not e.def.is_empty() and e.pos.distance_to(lp) < 3: mobs.damage(e, 8, Vector3.ZERO, 0)
				for o: PState in players.values(): if o.pos.distance_to(lp) < 3: hurt(o, 6 if Fx.lvl(o, "grounded") == 0 else 1, "벼락에 맞음", Vector3.ZERO, true)
	if store.meta.get("type", "") == "sky" and world.is_loaded(8, 8) and world.get_block(8, 64, 8) == 0: world.set_block(8, 64, 8, Reg.bid("dirt"))
	for p: PState in players.values(): _send_signs(p)
	# growth (crops, saplings, grass spreading)
	for pos: Vector3i in growth.keys():
		if not world.is_lit(pos.x, pos.z): continue
		var spd := 1.0
		if Reg.blocks[world.get_blockv(pos)].get("soil", "") == "farmland": spd = 2.0 if Reg.blocks[world.get_blockv(pos + Vector3i.DOWN)].has("farm") or _watered(pos + Vector3i.DOWN) else 0.7
		growth[pos] -= spd
		if growth[pos] <= 0: growth.erase(pos); _grow(pos)
	for i in mini(24, decay.size()):
		var pos: Vector3i = decay.keys()[0]
		decay.erase(pos)
		_decay(pos)
	# sleeping
	var awake := players.values().filter(func(q: PState) -> bool: return not q.sleeping and not q.dead)
	if not players.is_empty() and awake.is_empty() and players.values().any(func(q: PState) -> bool: return q.sleeping):
		if time > 0.45: day += 1
		time = 0.0
		if weather != "clear": set_weather("clear")
		for p: PState in players.values(): p.sleeping = false; to(p, ["wake"])
		announce("좋은 아침입니다! %d일차" % day)
		sync_time()
	scripts.fire("tick_second", {"time": time, "day": day})

func set_weather(w: String) -> void:
	if not w in ["clear", "rain", "storm"]: return
	weather = w
	weather_left = rng.randf_range(300, 900) if w == "clear" else rng.randf_range(120, 320)
	sync_time()

func _watered(p: Vector3i) -> bool:
	if weather != "clear" and world.top_y(p.x, p.z) <= p.y + 1: return true
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			if Reg.t_fluid[world.get_block(p.x + dx, p.y, p.z + dz)] == 1: return true
	return false

func _grow(pos: Vector3i) -> void:
	var id := world.get_blockv(pos)
	var b := Reg.blocks[id]
	if b.id == "dirt":
		if Reg.t_opaque[world.get_blockv(pos + Vector3i.UP)] or Reg.t_fluid[world.get_blockv(pos + Vector3i.UP)]: return
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					if world.get_blockv(pos + Vector3i(dx, dy, dz)) == Reg.bid("grass"): world.set_block(pos.x, pos.y, pos.z, Reg.bid("grass")); return
		return
	if not b.has("grows"):
		if b.has("src") and b.src.has("stem") and b.state == int(b.src.stages) - 1:
			growth[pos] = rng.randf_range(90, 200)
			for d: Vector3i in Fluids.SIDES:
				if world.get_blockv(pos + d) == Reg.bid(b.src.stem): return
			var d: Vector3i = Fluids.SIDES[rng.randi() % 4]
			var fruit := Reg.bid(b.src.stem)
			if world.get_blockv(pos + d) == 0 and Placement.holds_top(world.get_blockv(pos + d + Vector3i.DOWN)): world.set_block(pos.x + d.x, pos.y, pos.z + d.z, fruit)
		return
	var l := world.get_light(pos.x, pos.y, pos.z)
	if maxi(l & 15, l >> 4) < 8: growth[pos] = 30.0; return
	var g: String = b.grows
	if g.begins_with("tree_"):
		var cells := WorldGenerator.tree_blocks(g.substr(5), rng.randi() & 0x7FFFFFFF)
		for t: Array in cells:
			if not t[4] and t[1] > 0:
				var o := world.get_blockv(pos + Vector3i(t[0], t[1], t[2]))
				if o != 0 and Reg.t_opaque[o]: growth[pos] = 60.0; return
		for t: Array in cells:
			var q := pos + Vector3i(t[0], t[1], t[2])
			var o := world.get_blockv(q)
			if not t[4] or o == 0 or Reg.t_replace[o]: world.set_block(q.x, q.y, q.z, Reg.bid(t[3]))
	elif Reg.block_ids.has(g): world.set_block(pos.x, pos.y, pos.z, Reg.bid(g))

func _decay(pos: Vector3i) -> void:
	var id := world.get_blockv(pos)
	if not Reg.bname(id).ends_with("_leaves"): return
	var seen := {pos: 0}
	var q := [pos]
	while not q.is_empty():
		var c: Vector3i = q.pop_front()
		for d: Vector3i in World.DIRS:
			var n := c + d
			if seen.has(n): continue
			var nm := Reg.bname(world.get_blockv(n))
			if nm.ends_with("_log") or nm == "giant_stem": return
			if nm.ends_with("_leaves") and seen[c] < 4: seen[n] = seen[c] + 1; q.append(n)
	_drops(id, pos, "")
	world.set_block(pos.x, pos.y, pos.z, 0)
	for d: Vector3i in World.DIRS:
		if Reg.bname(world.get_blockv(pos + d)).ends_with("_leaves"): decay[pos + d] = true

# ------------------------------------------------------------------ world events
func _on_chunk(k: Vector2i, spawns: Array) -> void:
	var c: Chunk = world.chunks[k]
	var spawner := Reg.bid("spawner")
	for i: int in c.special:
		var id := c.blocks[i]
		var pos := Vector3i(k.x * 16 + (i & 15), i >> 8, k.y * 16 + ((i >> 4) & 15))
		if id == spawner: spawners[pos] = true
		elif Reg.blocks[id].has("auto"): machines.autos[pos] = Reg.blocks[id].auto
		elif Reg.blocks[id].has("grows") and not growth.has(pos): growth[pos] = rng.randf_range(60, 200)
	c.special = PackedInt32Array()
	if populated.has(k): return
	populated[k] = true
	for s: Array in spawns:
		var e := mobs.spawn(s[0], s[1])
		if e: e.persistent = true

func _on_block(x: int, y: int, z: int, old: int, id: int) -> void:
	var p := Vector3i(x, y, z)
	_changes[p] = id
	var b := Reg.blocks[id]
	machines.on_block(p, old, id)
	if b.has("grows") or b.has("src") and b.src.has("stem"): growth[p] = rng.randf_range(70, 150) if not str(b.get("grows", "")).begins_with("tree_") else rng.randf_range(120, 300)
	elif b.id == "dirt": growth[p] = rng.randf_range(40, 120)
	else: growth.erase(p)
	if id == Reg.bid("spawner"): spawners[p] = true
	if block_ents.has(p) and (Reg.blocks[old].get("use", "") != b.get("use", "") or Reg.blocks[old].get("machine", "") != b.get("machine", "")): _spill(p)
	if Reg.bname(old).ends_with("_log") and not Reg.bname(id).ends_with("_log"):
		for dx in range(-3, 4):
			for dy in range(-2, 4):
				for dz in range(-3, 4):
					if Reg.bname(world.get_block(x + dx, y + dy, z + dz)).ends_with("_leaves"): decay[p + Vector3i(dx, dy, dz)] = true
	_check_support.call_deferred(p)

func _spill(p: Vector3i) -> void:
	if block_ents[p].get("t", "") == "sign": for q: PState in players.values(): q.signs.erase(p); to(q, ["sign", p, ""])
	machines.spill(p)

func supported(id: int, p: Vector3i) -> bool: return Placement.supported(world, id, p)

func _check_support(p: Vector3i) -> void:
	for q: Vector3i in [p, p + Vector3i.UP, p + Vector3i.DOWN, p + Vector3i(1, 0, 0), p + Vector3i(-1, 0, 0), p + Vector3i(0, 0, 1), p + Vector3i(0, 0, -1)]:
		var id := world.get_blockv(q)
		if id == 0 or not world.is_loaded(q.x, q.z): continue
		if not supported(id, q):
			_drops(id, q, "")
			world.set_block(q.x, q.y, q.z, 0)
		elif Reg.blocks[id].get("gravity", false) and not (q == Vector3i(8, 64, 8) and store.meta.get("type", "") == "sky"):
			var y := q.y
			while y > 0:
				var u := world.get_block(q.x, y - 1, q.z)
				if u != 0 and not Reg.t_replace[u]: break
				y -= 1
			if y < q.y:
				world.set_block(q.x, q.y, q.z, 0)
				world.set_block(q.x, y, q.z, id)
	var b := Reg.bname(world.get_blockv(p))
	if b.begins_with("door_"): return
	for d: Vector3i in [Vector3i.UP, Vector3i.DOWN]:             # orphaned door halves
		var o := world.get_blockv(p + d)
		if Reg.bname(o).begins_with("door_") and not Reg.bname(world.get_blockv(p + d * 2)).begins_with("door_"): world.set_block(p.x, p.y + d.y, p.z, 0)

func _drops(id: int, p: Vector3i, tool_id: String, fortune := 0, silk := false) -> void:
	for st: Dictionary in Reg.block_drops(id, tool_id, rng, fortune, silk): mobs.drop({"id": st.id, "n": st.n, "d": 0}, Vector3(p) + Vector3(.5, .3, .5))

func _flush_blocks() -> void:
	if _changes.is_empty(): return
	for p: PState in players.values():
		if p.pid == local_pid: continue
		var out := PackedInt32Array()
		for c: Vector3i in _changes:
			if p.sent.has(Vector2i(c.x >> 4, c.z >> 4)): out.append_array([c.x, c.y, c.z, _changes[c]])
		if out.size() > 0: to(p, ["blocks", out])
	_changes.clear()

## Bulk edits re-send whole chunks to remote peers.
func broadcast_bulk(cells: Array) -> void:
	var ks := {}
	for c: Array in cells: ks[Vector2i(c[0].x >> 4, c[0].z >> 4)] = true
	for p: PState in players.values():
		for k: Vector2i in ks: p.sent.erase(k)

func _stream(p: PState) -> void:
	var c := Vector2i(floori(p.pos.x) >> 4, floori(p.pos.z) >> 4)
	var r := p.view + 2
	var best: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := c + Vector2i(dx, dz)
			if p.sent.has(k): continue
			var ch: Chunk = world.chunks.get(k)
			if ch and not ch.blocks.is_empty(): best.append([dx * dx + dz * dz, k])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(3, best.size()):
		var k: Vector2i = best[i][1]
		p.sent[k] = true
		to(p, ["chunk", k, WorldStore.pack_blocks(world.chunks[k].blocks), world.chunks[k].biomes])
	if _n % 20 == 0:
		for k: Vector2i in p.sent.keys():
			if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r + 2:
				p.sent.erase(k)
				to(p, ["unchunk", k])

# ------------------------------------------------------------------ entity replication
func _sync_ents(p: PState) -> void:
	var data := PackedFloat32Array()
	var seen := {}
	for e: Mobs.Ent in mobs.list.values():
		if e.pos.distance_squared_to(p.pos) > 4096: continue
		seen[e.id] = true
		if not p.known.has(e.id):
			var ex := {"baby": e.baby > 0}
			if e.title != "": ex.title = e.title
			if e.owner != "": ex.tame = true
			if not e.fx.is_empty(): ex.fx = e.fx.keys()
			if e.item != "": ex.item = e.item; ex.n = 1
			if e.stack != null: ex.item = e.stack.id; ex.n = e.stack.n
			to(p, ["e+", e.id, e.type, "", ex])
		var mv := Vector2(e.vel.x, e.vel.z).length()
		data.append_array([e.id, e.pos.x, e.pos.y, e.pos.z, e.yaw, 0.0, mv])
	for q: PState in players.values():
		if q == p or q.dead or q.pos.distance_squared_to(p.pos) > 9216 or Fx.lvl(q, "stealth") > 0 and q.pos.distance_to(p.pos) > 6: continue
		seen[q.eid] = true
		var held: Variant = q.inv[q.sel]
		var hid: String = held.id if held != null else ""
		if not p.known.has(q.eid) or p.known[q.eid] is String and p.known[q.eid] != hid:
			to(p, ["e+", q.eid, "player", q.name, {"skin": q.skin, "held": hid, "armor": q.armor.map(func(a: Variant) -> String: return a.id if a != null else "")}])
			p.known[q.eid] = hid
		data.append_array([q.eid, q.pos.x, q.pos.y, q.pos.z, q.yaw, q.pitch, float(q.flags & 3) + (4.0 if q.block_t > 0 else 0.0)])
	var gone := PackedInt32Array()
	for k: int in p.known.keys():
		if not seen.has(k): gone.append(k); p.known.erase(k)
	for k: int in seen:
		if not p.known.has(k): p.known[k] = true
	if gone.size() > 0: to(p, ["e-", gone])
	if data.size() > 0: to(p, ["es", data])

# ------------------------------------------------------------------ client messages
func handle(pid: int, msg: Variant) -> void:
	var p: PState = players.get(pid)
	if p == null or not msg is Array or msg.is_empty() or not msg[0] is String or not SIG.has(msg[0]): return
	var sig: Array = SIG[msg[0]]
	if msg.size() != sig.size() + 1: return
	for i in sig.size():
		var v: Variant = msg[i + 1]
		if typeof(v) != sig[i]: return
		if v is float and not is_finite(v): return
		if v is Vector3 and not v.is_finite(): return
		if v is String and v.length() > 256: return
	if p.dead and not msg[0] in ["respawn", "chat", "ping"]: return
	match msg[0]:
		"move": _move(p, msg[1], msg[2], msg[3], msg[4])
		"dig":
			p.dig_pos = msg[1]
			p.dig_at = clock
		"dig_stop": p.dig_pos = null
		"break": _break(p, msg[1])
		"use": _use(p, msg[1], msg[2], msg[3])
		"use_air": _use_air(p)
		"eat": items.eat(p)
		"shoot": items.shoot(p, msg[1])
		"use_ent":
			var te: Mobs.Ent = mobs.list.get(msg[1])
			if te and not te.def.is_empty() and te.pos.distance_to(p.pos) <= REACH + te.half and p.use_cd <= 0:
				p.use_cd = .3
				items.on_ent(p, te)
		"station": if _station_ok(p): items.anvil(p, msg[1], msg[2], msg[3], msg[4])
		"trade": items.trade(p, msg[1])
		"warp": _warp(p, msg[1])
		"sign": _set_sign(p, msg[1], msg[2])
		"sort": _sort(p, msg[1])
		"dismount": unmount(p)
		"elev": _elevator(p, signi(msg[1]))
		"fill": _fill_grid(p, msg[1])
		"attack": _attack(p, msg[1])
		"sel":
			p.sel = clampi(msg[1], 0, 8)
		"click": _click(p, msg[1], msg[2], msg[3], msg[4])
		"close": close_station(p)
		"craft": _craft(p, msg[1], msg[2])
		"chat": _chat(p, msg[1])
		"respawn": _respawn(p)
		"drop":
			var h: Variant = p.inv[p.sel]
			if h != null:
				var n: int = h.n if msg[1] else 1
				_throw(p, Inv.part(h, n))
				h.n -= n
				if h.n <= 0: p.inv[p.sel] = null
				send_inv(p)
		"creative":
			if p.mode == "creative" and Reg.items.has(msg[1]):
				if msg[2] < 0: p.cursor = null
				elif msg[2] == 0: p.cursor = Inv.make(msg[1], Inv.cap(msg[1]))
				else: p.inv[clampi(msg[2] - 1, 0, 35)] = Inv.make(msg[1], Inv.cap(msg[1]))
				send_inv(p)
		"edit": edit.run(p, msg[1], msg[2])
		"wake": p.sleeping = false
		"swing": near(p.pos, ["swing", p.eid])
		"ping": to(p, ["pong", msg[1]])

func _throw(p: PState, st: Dictionary) -> void:
	var dir := look(p)
	var e := mobs.drop(st, p.pos + Vector3(0, 1.4, 0) + dir * .4, dir * 6 + Vector3(0, 1.5, 0))
	if e: e.age = -1.2
static func look(p: PState) -> Vector3: return Vector3(-sin(p.yaw) * cos(p.pitch), sin(p.pitch), -cos(p.yaw) * cos(p.pitch))
static func eye(p: PState) -> Vector3: return p.pos + Vector3(0, 1.62, 0)
func _reach(p: PState, b: Vector3i) -> bool: return eye(p).distance_to(Vector3(b) + Vector3(.5, .5, .5)) <= REACH

func _move(p: PState, pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	p.yaw = wrapf(yaw, -PI, PI)
	p.pitch = clampf(pitch, -1.57, 1.57)
	p.flags = flags
	if flags & 8 and Reg.item(_held(p)).has("shield"): p.block_t = .25
	if p.sleeping or p.mount == -1: return
	var d := pos - p.pos
	var hd := Vector2(d.x, d.z).length()
	if p.pid != local_pid and p.grace <= 0:
		p.move_budget -= hd
		var up_bad: bool = d.y > 1.6 + .3 * Fx.lvl(p, "jump") and p.mode != "creative"
		if p.move_budget < 0 or up_bad or absf(d.y) > 12 or (VoxelPhysics.overlaps(world, pos, .25, 1.6) and not VoxelPhysics.overlaps(world, p.pos, .25, 1.6)):
			p.move_budget = maxf(p.move_budget, 1.0)
			to(p, ["tp", p.pos])
			return
	elif p.grace > 0 and p.pid != local_pid and hd > 6: return
	p.pos = pos
	var id := world.get_block(floori(pos.x), floori(pos.y + .1), floori(pos.z))
	if p.mount > 0 and mobs.list.has(p.mount): mobs.list[p.mount].pos = pos; mobs.list[p.mount].yaw = p.yaw
	if p.mode == "creative" or p.mount > 0 or Fx.lvl(p, "slow_fall") or Reg.t_fluid[id] or Reg.blocks[id].get("climb", false): p.fall_y = pos.y; return
	p.exh += hd * (0.05 if flags & 2 else 0.008)
	p.fall_y = maxf(p.fall_y, pos.y)
	if p.fall_y - pos.y > 0.01 and VoxelPhysics.overlaps(world, pos - Vector3(0, .12, 0), .3, .1):
		var h := p.fall_y - pos.y
		p.fall_y = pos.y
		var ub := Reg.blocks[world.get_block(floori(pos.x), floori(pos.y - .2), floori(pos.z))]
		h -= 1.5 * Fx.lvl(p, "jump")
		if ub.has("bounce") or ub.get("auto", "") == "jump_pad": h = 0
		elif ub.get("soft_fall", false): h *= .3
		for a: Variant in p.armor: h *= 1.0 - .15 * Inv.eng(a, "feather")
		if h > 3.5 and p.grace <= 0:
			p.hurt_cd = 0
			hurt(p, floorf(h - 3), "너무 높은 곳에서 떨어짐", Vector3.ZERO, true)

func can_build(p: PState) -> bool: return p.mode != "adventure"

func _wear(p: PState, n := 1) -> void:
	var h: Variant = p.inv[p.sel]
	if h == null or p.mode == "creative": return
	var dur := int(Reg.item(h.id).get("durability", 0))
	if dur <= 0: return
	for i in n: if rng.randf() < 1.0 / (1 + Inv.eng(h, "unbreaking")): h.d += 1
	if h.d >= dur:
		p.inv[p.sel] = null
		to(p, ["snd", "break_tool", p.pos])
	send_inv(p)

func _held(p: PState) -> String: return p.inv[p.sel].id if p.inv[p.sel] != null else ""

func _break(p: PState, b: Vector3i) -> void:
	var id := world.get_blockv(b)
	var bad := func() -> void: to(p, ["blocks", PackedInt32Array([b.x, b.y, b.z, world.get_blockv(b)])])
	if id == 0 or Reg.t_fluid[id] or not _reach(p, b): return bad.call()
	if not can_build(p): say(p, "모험 모드에서는 블록을 부술 수 없습니다."); return
	var tool_id := _held(p)
	if tool_id == "edit_wand" and p.mode == "creative":
		p.sel1 = b
		return to(p, ["sel", p.sel1, p.sel2])
	if p.mode != "creative":
		var need := Reg.break_time(id, tool_id, Reg.t_fluid[world.get_blockv(Vector3i(eye(p).floor()))] == 1, p.dig_bonus())
		if need == INF: return bad.call()
		if need > 0.05 and (p.dig_pos != b or clock - p.dig_at < need * 0.8 - 0.15): return bad.call()
		p.dig_pos = null
		p.exh += 0.02
	near(Vector3(b), ["brk", b, id, p.eid])
	world.set_block(b.x, b.y, b.z, 0)
	if p.mode != "creative":
		_drops(id, b, tool_id, Inv.eng(p.inv[p.sel], "fortune") + Fx.lvl(p, "luck"), Inv.eng(p.inv[p.sel], "silk") > 0)
		if Reg.can_harvest(id, tool_id): give_xp(p, int(Reg.blocks[id].get("xp", 0)))
		if float(Reg.blocks[id].get("hardness", 0)) > 0: _wear(p)
	if store.meta.get("type", "") == "sky": _sky_block(p, b)
	if id == Reg.bid("ice") and p.mode != "creative": world.set_block(b.x, b.y, b.z, Reg.bid("water"))
	scripts.fire("block_break", {"player": p.name, "block": Reg.bname(id), "x": b.x, "y": b.y, "z": b.z})

func _consume(p: PState, n := 1) -> void:
	if p.mode == "creative": return
	var h: Variant = p.inv[p.sel]
	h.n -= n
	if h.n <= 0: p.inv[p.sel] = null
	send_inv(p)

func _use(p: PState, b: Vector3i, normal: Vector3i, _point: Vector3) -> void:
	if not _reach(p, b) or absi(normal.x) + absi(normal.y) + absi(normal.z) > 1 or p.use_cd > 0 or p.use_credit < 1: return
	p.use_credit -= 1
	var id := world.get_blockv(b)
	var held := _held(p)
	if held == "edit_wand" and p.mode == "creative":
		p.sel2 = b
		return to(p, ["sel", p.sel1, p.sel2])
	var use: String = Reg.blocks[id].get("use", "")
	if use != "" and not (p.flags & 1 and held != "") and not (use in ["lamp", "pick"] and (Reg.item(held).get("lighter", false) or held in ["fertilizer", "shears"])): return _interact(p, b, id, use, normal)
	if held == "": return
	if items.on_block(p, b, id, normal, held): return
	scripts.fire("item_use", {"player": p.name, "item": held, "x": b.x, "y": b.y, "z": b.z})
	if normal == Vector3i.ZERO: return
	var it := Reg.item(held)
	var put := -1
	if it.has("block"): put = it.block
	elif it.has("places"): put = Reg.bid(it.places)
	if put < 0:
		if not (it.has("food") or it.has("bow")): items.on_air(p)
		return
	if not can_build(p): return say(p, "모험 모드에서는 블록을 놓을 수 없습니다.")
	var src: Dictionary = Reg.blocks[put].src
	var t := b if Reg.t_replace[id] and Reg.t_fluid[id] == 0 else b + normal
	if src.get("shape", "") == "slab":                       # merge two halves into a full block
		for q: Vector3i in [b, t]:
			var c := world.get_blockv(q)
			if Reg.t_base[c] != put or Reg.blocks[c].state == 2: continue
			var hi: bool = Reg.blocks[c].state == 1
			if q == b and not (normal.y == (-1 if hi else 1)): continue
			var full := Reg.with_state(put, 2)
			if blocked(q, full): return
			world.set_block(q.x, q.y, q.z, full)
			near(Vector3(q), ["put", q, full, p.eid])
			return _consume(p)
	var cur := world.get_blockv(t)
	var in_water: bool = Reg.blocks[put].get("water", false)
	if t.y < 1 or t.y >= Chunk.H or not world.is_loaded(t.x, t.z) or (cur != 0 and not Reg.t_replace[cur]): return
	if in_water and Reg.t_level[cur] != 8: return to(p, ["toast", "물속에만 놓을 수 있습니다."])
	if held == "door_x":
		if world.get_blockv(t + Vector3i.UP) != 0 or t.y > 126: return
		if absf(sin(p.yaw)) > absf(cos(p.yaw)): put = Reg.bid("door_z")
	var door: bool = src.get("shape", "") == "door"
	if not src.is_empty() and not it.has("places"):
		var st := Placement.state_for(src, normal, _point, p.yaw)
		if st < 0: return
		put = Reg.with_state(put, st)
	if door:
		if t.y > 126 or world.get_blockv(t + Vector3i.UP) != 0 or not Placement.holds_top(world.get_blockv(t + Vector3i.DOWN)): return
	elif not supported(put, t):
		if Reg.blocks[put].has("soil"): to(p, ["toast", "이곳에는 놓을 수 없습니다."])
		return
	if blocked(t, put): return
	world.set_block(t.x, t.y, t.z, put)
	if door: world.set_block(t.x, t.y + 1, t.z, Reg.with_state(put, Reg.blocks[put].state + 8))
	if held == "door_x": world.set_block(t.x, t.y + 1, t.z, put)
	if Reg.blocks[put].get("absorb", false):
		for dx in range(-3, 4): for dy in range(-3, 4): for dz in range(-3, 4):
			var q := t + Vector3i(dx, dy, dz)
			if Reg.t_fluid[world.get_blockv(q)] == 1: world.set_block(q.x, q.y, q.z, 0)
	if Reg.blocks[put].get("private", false): block_ents[t] = {"t": "chest", "s": Inv.empty(int(Reg.blocks[put].get("slots", 27))), "owner": p.uuid}
	if Reg.blocks[put].get("use", "") == "sign": to(p, ["open", "sign", {"pos": t, "text": ""}])
	near(Vector3(t), ["put", t, put, p.eid])
	_consume(p)
	scripts.fire("block_place", {"player": p.name, "block": Reg.bname(put), "x": t.x, "y": t.y, "z": t.z})

## Would a solid block here overlap a player or creature?
func blocked(t: Vector3i, put: int) -> bool:
	if not Reg.t_solid[put]: return false
	for bb: AABB in ([AABB(Vector3(t), Vector3.ONE)] if Reg.t_shape[put] == Reg.Shape.CUBE else world.block_boxes(put, t)):
		for q: PState in players.values():
			if not q.dead and AABB(q.pos - Vector3(.28, -.05, .28), Vector3(.56, 1.7, .56)).intersects(bb): return true
		for e: Mobs.Ent in mobs.list.values():
			if not e.def.is_empty() and AABB(e.pos - Vector3(e.half, 0, e.half), Vector3(e.half * 2, e.height, e.half * 2)).intersects(bb): return true
	return false

func _bucket(p: PState, held: String) -> void:
	if not can_build(p): return
	var h := world.raycast(eye(p), look(p), 5.5, held == "bucket")
	if h.is_empty(): return
	var t: Vector3i = h.pos
	if held == "bucket":
		var f := Reg.t_fluid[h.id]
		if f == 0: return
		world.set_block(t.x, t.y, t.z, 0)
		if p.mode != "creative":
			_consume(p)
			give(p, Inv.make("water_bucket" if f == 1 else "lava_bucket"))
	else:
		if not Reg.t_replace[h.id]: t += h.normal
		var cur := world.get_blockv(t)
		if cur != 0 and not Reg.t_replace[cur]: return
		world.set_block(t.x, t.y, t.z, Reg.bid("water" if held == "water_bucket" else "lava"))
		if p.mode != "creative": p.inv[p.sel] = Inv.make("bucket"); send_inv(p)
	near(Vector3(t), ["snd", "splash", Vector3(t)])

func _interact(p: PState, b: Vector3i, id: int, use: String, normal := Vector3i.UP) -> void:
	var c := Vector3(b) + Vector3(.5, .5, .5)
	var d := Reg.blocks[id]
	match use:
		"workbench": _open(p, b, "workbench")
		"station": _open(p, b, "station")
		"chest", "furnace", "machine":
			var be := machines.ensure(b)
			if be.is_empty(): return
			if be.has("owner") and be.owner != p.uuid and not is_op(p): return to(p, ["toast", "잠겨 있는 금고입니다."])
			if use == "chest": near(c, ["snd", "chest", c])
			_open(p, b, "box")
		"door":
			var nid := Reg.bid(d.toggles)
			for dy in [-1, 0, 1]:
				var q := b + Vector3i(0, dy, 0)
				if world.get_blockv(q) == id: world.set_block(q.x, q.y, q.z, nid)
			near(c, ["snd", "door", c])
		"toggle": machines.toggle(b)
		"lamp":
			world.set_block(b.x, b.y, b.z, Placement.lit(id, not Placement.is_lit(id)))
			near(c, ["snd", "click", c])
		"button": machines.press(b, float(d.get("hold", 1)))
		"lever":
			world.set_block(b.x, b.y, b.z, Placement.toggled(id))
			near(c, ["snd", "click", c])
		"invert":
			var be: Dictionary = block_ents.get_or_add(b, {"t": "sensor", "s": []})
			be.inv = not be.get("inv", false)
			to(p, ["toast", "밤에 신호를 냅니다." if be.inv else "낮에 신호를 냅니다."])
		"pick":
			if not Reg.is_ripe(id): return
			_drops(id, b, "")
			world.set_block(b.x, b.y, b.z, Reg.after_harvest(id))
			near(c, ["snd", "dig_grass0", c])
		"note":
			var be: Dictionary = block_ents.get_or_add(b, {"t": "note", "s": [], "note": 0})
			be.note = (int(be.note) + 1) % 25
			near(c, ["note", c, be.note])
		"jukebox":
			var be: Dictionary = block_ents.get_or_add(b, {"t": "jukebox", "s": [], "on": 0})
			be.on = (int(be.on) + 1) % 3
			near(c, ["music", int(be.on)])
			to(p, ["toast", ["음악을 껐습니다.", "낮의 노래", "밤의 노래"][be.on]])
		"bell": machines.ring(b)
		"trash":
			if p.inv[p.sel] == null: return to(p, ["toast", "버릴 아이템을 손에 들고 사용하세요."])
			p.inv[p.sel] = null
			near(c, ["snd", "machine", c])
			send_inv(p)
		"void_chest": _open(p, b, "vault")
		"clock": say(p, items.clock_text())
		"barometer": say(p, "현재 %s · 약 %d분 뒤 날씨가 바뀝니다." % [{"clear": "맑음", "rain": "비/눈", "storm": "폭풍"}[weather], ceili(weather_left / 60)])
		"sink":
			var h := _held(p)
			if h in ["bucket", "vial"]: _consume(p); give(p, Inv.make({"bucket": "water_bucket", "vial": "water_bottle"}[h])); near(c, ["snd", "splash", c])
			else: to(p, ["toast", "양동이나 빈 병을 들고 사용하세요."])
		"sit":
			if p.mount: return
			for q: PState in players.values(): if q.mount == -1 and Vector3i(q.pos.floor()) == b: return
			p.mount = -1
			p.pos = Vector3(b) + Vector3(.5, .35, .5)
			p.fall_y = p.pos.y
			to(p, ["mount", -1, 0.0, 0.0, p.pos])
		"sign": if can_build(p): to(p, ["open", "sign", {"pos": b, "text": block_ents.get(b, {}).get("text", "")}])
		"waypoint":
			var known := p.marks.any(func(m: Array) -> bool: return m[0] == b)
			if not known:
				p.marks.append([b, "이정표 %d (%d, %d)" % [p.marks.size() + 1, b.x, b.z]])
				near(c, ["snd", "level", c])
			p.marks = p.marks.slice(-32)
			p.station_pos = b
			p.station = "waypoint"
			to(p, ["open", "waypoint", {"marks": p.marks.duplicate(true), "here": b}])
		"bed":
			p.spawn = Vector3(b) + Vector3(.5, .6, .5)
			if not DayCycle.is_night(time) and weather != "storm": return say(p, "리스폰 지점을 설정했습니다. 잠은 밤에만 잘 수 있습니다.")
			for e: Mobs.Ent in mobs.list.values():
				if e.def.get("hostile", false) and e.pos.distance_to(p.pos) < 9: return say(p, "근처에 몬스터가 있어 잠들 수 없습니다.")
			p.sleeping = true
			to(p, ["sleep"])
			if players.size() > 1: announce("%s님이 잠들었습니다 (%d/%d)" % [p.name, players.values().filter(func(q: PState) -> bool: return q.sleeping).size(), players.size()])
		"warpstone":
			var s: Vector3 = p.spawn if p.spawn != null else world_spawn
			if Vector3(b).distance_to(s) < 6: return say(p, "이미 리스폰 지점 근처입니다.")
			teleport(p, _safe(s) if world.is_loaded(floori(s.x), floori(s.z)) else s + Vector3(0, .5, 0))
			to(p, ["snd", "teleport", s])

# ---- riding and sitting (mount: creature id, -1 = seat)
func mount(p: PState, e: Mobs.Ent) -> void:
	unmount(p)
	p.mount = e.id
	e.rider = p.pid
	e.sit = false
	p.pos = e.pos
	p.fall_y = e.pos.y
	to(p, ["mount", e.id, float(e.def.ride), e.height * .72, e.pos])
	say(p, "웅크리기 키로 내립니다.")
func unmount(p: PState) -> void:
	if p.mount == 0: return
	if mobs.list.has(p.mount): mobs.list[p.mount].rider = 0
	p.mount = 0
	p.fall_y = p.pos.y
	to(p, ["mount", 0, 0.0, 0.0, p.pos])
func dismount_pid(pid: int) -> void: if players.has(pid): unmount(players[pid])

func _warp(p: PState, i: int) -> void:
	if p.station != "waypoint" or Reg.blocks[world.get_blockv(p.station_pos)].get("use", "") != "waypoint" or not _reach(p, p.station_pos): return
	if i < 0 or i >= p.marks.size(): return
	var m: Vector3i = p.marks[i][0]
	if world.is_loaded(m.x, m.z) and Reg.blocks[world.get_blockv(m)].get("use", "") != "waypoint":
		p.marks.remove_at(i)
		return to(p, ["toast", "그 이정표는 사라졌습니다."])
	close_station(p)
	near(p.pos, ["poof", p.pos])
	teleport(p, Vector3(m) + Vector3(.5, 1.05, .5))
	to(p, ["snd", "teleport", p.pos])

func _elevator(p: PState, dir: int) -> void:
	var b := Vector3i((p.pos - Vector3(0, .1, 0)).floor())
	if Reg.blocks[world.get_blockv(b)].get("auto", "") != "elevator" or p.use_cd > 0 or dir == 0: return
	p.use_cd = .3
	var y := b.y + dir * 2
	while y > 0 and y < Chunk.H - 2:
		if Reg.blocks[world.get_block(b.x, y, b.z)].get("auto", "") == "elevator" and not VoxelPhysics.overlaps(world, Vector3(b.x + .5, y + 1.01, b.z + .5), .3, 1.8):
			teleport(p, Vector3(b.x + .5, y + 1.01, b.z + .5))
			return near(p.pos, ["snd", "teleport", p.pos])
		y += dir

func _set_sign(p: PState, b: Vector3i, text: String) -> void:
	if not _reach(p, b) or not can_build(p) or Reg.blocks[world.get_blockv(b)].get("use", "") != "sign": return
	block_ents[b] = {"t": "sign", "s": [], "text": text.strip_edges().left(80)}
	for q: PState in players.values(): q.signs.erase(b)
	for q: PState in players.values(): _send_signs(q)
func _send_signs(p: PState) -> void:
	for b: Vector3i in block_ents:
		if block_ents[b].get("t", "") == "sign" and not p.signs.has(b) and Vector3(b).distance_to(p.pos) < 40:
			p.signs[b] = true
			to(p, ["sign", b, block_ents[b].text])
	for b: Vector3i in p.signs.keys(): if Vector3(b).distance_to(p.pos) > 52: p.signs.erase(b); to(p, ["sign", b, ""])

func _sort(p: PState, where: String) -> void:
	if where == "inv": Inv.sort(p.inv, 9, 36); send_inv(p)
	elif where == "box" and _station_ok(p):
		var s := _slots(p)
		if p.station == "box" and Machines.is_machine(block_ents.get(p.station_pos, {"t": ""})): return
		Inv.sort(s, 0, s.size())
		_box_changed(p.station_pos)

## One-block sky world: the block at the origin grows back, moving through themed phases.
const PHASES := [
	[0, "초원", ["grass", "dirt", "oak_log", "oak_log", "oak_leaves", "clay", "gravel", "sand"], ["cow", "pig", "sheep", "chicken"]],
	[60, "지하", ["stone", "cobble", "coal_ore", "copper_ore", "tin_ore", "iron_ore", "granite", "dirt"], ["shade", "crawler", "bat"]],
	[180, "얼음 땅", ["snow", "packed_ice", "pine_log", "stone", "silver_ore", "iron_ore", "coal_ore"], ["snow_fox", "penguin", "shade"]],
	[320, "바다", ["sand", "clay", "limestone", "coral_blue", "sponge", "gold_ore", "marble", "water"], ["drowned", "crab"]],
	[480, "밀림", ["mahogany_log", "moss", "melon", "pumpkin", "mud", "emerald_ore", "podzol"], ["parrot", "snake"]],
	[660, "사막", ["sand", "sandstone", "red_sand", "gold_ore", "topaz_ore", "cactus", "terracotta"], ["camel", "husk"]],
	[860, "불의 땅", ["basalt", "magma", "ember_ore", "ruby_ore", "sulfur", "obsidian"], ["emberling", "magma_slime"]],
	[1080, "심연", ["deepstone", "voidrock", "crystal_ore", "sapphire_ore", "mythril_ore", "amethyst_ore", "obsidian"], ["cave_spider", "void_walker"]]]
func _sky_block(p: PState, b: Vector3i) -> void:
	if b != Vector3i(8, 64, 8): return
	var n := int(store.meta.get("sky_count", 0)) + 1
	store.meta.sky_count = n
	var ph: Array = PHASES[0]
	for q: Array in PHASES:
		if n >= q[0]: ph = q
		if n == q[0] and n > 0: announce("새로운 단계: %s" % q[1])
	var opts: Array = ph[2].filter(func(i: String) -> bool: return Reg.block_ids.has(i))
	if n > 300 and rng.randf() < .3:
		var o: Array = PHASES[rng.randi() % PHASES.size()]
		if n >= o[0]: opts = o[2].filter(func(i: String) -> bool: return Reg.block_ids.has(i))
	var id := Reg.bid(opts[rng.randi() % opts.size()])
	if n % 25 == 0: id = Reg.bid(["loot_chest_village", "loot_chest_ruin", "loot_chest_dungeon"][clampi(n / 250, 0, 2)])
	world.set_block.call_deferred(b.x, b.y, b.z, id)
	if p.pos.y < 64.9 and p.pos.y > 62 and Vector2(p.pos.x - 8.5, p.pos.z - 8.5).length() < 1: teleport.call_deferred(p, p.pos + Vector3(0, 1, 0))
	if n % 12 == 0:
		var m: String = ph[3][rng.randi() % ph[3].size()]
		if Reg.entities.has(m) and (difficulty > 0 or not Reg.entities[m].get("hostile", false)): mobs.spawn.call_deferred(m, Vector3(8.5, 65.1, 8.5))

func _open(p: PState, b: Vector3i, kind: String) -> void:
	if p.station != "": close_station(p)
	p.station = kind
	p.station_pos = b
	to(p, ["open", kind, _station_data(p)])
	send_inv(p)

## Which recipe station the player is using ("" = none).
func craft_station(p: PState) -> String:
	if p.station == "workbench": return "workbench"
	if p.station == "station": return Reg.blocks[world.get_blockv(p.station_pos)].get("station", "")
	return ""
func _slots(p: PState) -> Array:
	match p.station:
		"box": return block_ents[p.station_pos].s if block_ents.has(p.station_pos) and block_ents[p.station_pos].has("s") else []
		"vault": return p.vault
		"bag": return p.bag
	return []
func _station_data(p: PState) -> Dictionary:
	match p.station:
		"box":
			var d: Dictionary = block_ents.get(p.station_pos, {}).duplicate(true)
			d.name = Reg.blocks[world.get_blockv(p.station_pos)].name
			d.erase("owner")
			return d
		"vault": return {"t": "chest", "name": "공허 상자", "s": p.vault.duplicate(true)}
		"bag": return {"t": "chest", "name": "가방", "s": p.bag.duplicate(true)}
		"station": return {"station": craft_station(p), "name": Reg.blocks[world.get_blockv(p.station_pos)].name}
	return {}
func _box_changed(b: Vector3i) -> void:
	for q: PState in players.values():
		if q.station == "box" and q.station_pos == b or q.station in ["vault", "bag"]: to(q, ["box", _station_data(q)])

func close_station(p: PState) -> void:
	if p.station != "": to(p, ["closed"])
	p.station = ""
	var back := []
	if p.cursor != null: back.append(p.cursor); p.cursor = null
	for i in 9: if p.grid[i] != null: back.append(p.grid[i]); p.grid[i] = null
	for st: Dictionary in back: give(p, st)

func _station_ok(p: PState) -> bool:
	if p.station == "": return false
	if p.station == "bag": return true
	var use: String = Reg.blocks[world.get_blockv(p.station_pos)].get("use", "")
	var ok: bool = {"box": ["chest", "furnace", "machine"], "vault": ["void_chest"]}.get(p.station, [p.station]).has(use)
	if not ok or not _reach(p, p.station_pos):
		close_station(p)
		return false
	return true

# ---- crafting grid
func grid_match(p: PState) -> Dictionary:
	var big := p.station == "workbench"
	return Reg.grid_recipe(p.grid if big else p.grid.slice(0, 4), 3 if big else 2, "workbench" if big else "hand")
func _take_craft(p: PState, shift: bool) -> void:
	for t in 64 if shift else 1:
		var r := grid_match(p)
		if r.is_empty(): break
		var st := Inv.make(r.out, int(r.count))
		if shift:
			if Inv.add(p.inv.duplicate(true), st) > 0: break
			Inv.add(p.inv, st)
		elif p.cursor == null: p.cursor = st
		elif Inv.same(p.cursor, st) and p.cursor.n + st.n <= Inv.cap(st.id): p.cursor.n += st.n
		else: break
		for i in 9:
			if p.grid[i] == null: continue
			var c := Inv.container_of(p.grid[i].id)
			p.grid[i].n -= 1
			if p.grid[i].n <= 0: p.grid[i] = Inv.make(c) if c != "" else null
			elif c != "": give(p, Inv.make(c))
		scripts.fire("craft", {"player": p.name, "item": r.out, "count": int(r.count)})
	to(p, ["snd", "pop", p.pos])
	send_inv(p)

## Recipe book: lays the ingredients of a recipe into the grid.
func _fill_grid(p: PState, rid: String) -> void:
	var r: Dictionary = Reg.recipe_by_id.get(rid, {})
	var w := 3 if p.station == "workbench" else 2
	if r.is_empty() or not (r.station == "hand" or r.station == "workbench" and w == 3): return
	for i in 9: if p.grid[i] != null: var st: Dictionary = p.grid[i]; p.grid[i] = null; give(p, st)
	var cells := []
	if r.has("pattern"):
		for y in r.pattern.size(): for x in str(r.pattern[y]).length(): if r.pattern[y][x] != " ": cells.append([y * w + x, r.key[r.pattern[y][x]], x < w and y < w])
	else:
		var need := []
		for k: String in r["in"]: for n in int(r["in"][k]): need.append(k)
		if need.size() > w * w: return
		var at_ := range(w * w)
		for t in 30:                     # loose recipes: find a layout no shaped recipe claims
			var probe := Inv.empty(w * w)
			for i in need.size(): probe[at_[i]] = Inv.make(need[i] if not need[i].begins_with("#") else str(Reg.tags[need[i].substr(1)][0]))
			if Reg.grid_recipe(probe, w, "workbench" if w == 3 else "hand") == r: break
			at_.shuffle()
		for i in need.size(): cells.append([at_[i], need[i], true])
	for c: Array in cells:
		if not c[2]: continue
		var got := Inv.take(p.inv, c[1], 1)
		if not got.is_empty(): p.grid[c[0]] = Inv.make(got[0][0])
	send_inv(p)

# ---- inventory clicks. button: 0 = whole stack, 1 = half / single
func _click(p: PState, where: String, i: int, button: int, shift: bool) -> void:
	var slots: Array
	var box := where == "box"
	match where:
		"inv": slots = p.inv
		"armor": slots = p.armor
		"grid": slots = p.grid
		"craft": return _take_craft(p, shift)
		"box":
			if not p.station in ["box", "vault", "bag"] or not _station_ok(p): return
			slots = _slots(p)
		"out":
			if p.cursor != null:
				var n: int = p.cursor.n if button == 0 else 1
				_throw(p, Inv.part(p.cursor, n))
				p.cursor.n -= n
				if p.cursor.n <= 0: p.cursor = null
				send_inv(p)
			return
		_: return
	if i < 0 or i >= slots.size() or where == "grid" and p.station != "workbench" and i > 3: return
	if where == "inv" and p.station == "bag" and slots[i] != null and Reg.item(slots[i].id).get("bag", false): return
	var s: Variant = slots[i]
	var mbe: Dictionary = block_ents.get(p.station_pos, {}) if p.station == "box" else {}
	var mach := not mbe.is_empty() and Machines.is_machine(mbe)
	var furnace_out := box and mach and i == slots.size() - 1
	if furnace_out and s != null:
		var f: Dictionary = block_ents[p.station_pos]
		give_xp(p, int(ceil(f.get("xp", 0.0))))
		f.xp = 0.0
	if shift:
		if s == null: return
		var left := int(s.n)
		if box: left = Inv.add(p.inv, s)
		elif where == "armor": left = Inv.add(p.inv, s)
		elif where == "grid": left = Inv.add(p.inv, s)
		elif p.station in ["box", "vault", "bag"] and _station_ok(p):
			var bs := _slots(p)
			if mach:
				var md := Machines.def_of(mbe)
				var ni := int(md.inputs)
				if Reg.machine_accepts(Machines.kind_of(mbe), s.id):
					var seen := -1
					for k in ni: if Inv.same(bs[k], s): seen = k
					left = Inv.add(bs, s, seen, seen + 1) if seen >= 0 else Inv.add(bs, s, 0, ni)
				elif Machines.fuel_value(md, s.id) > 0: left = Inv.add(bs, s, ni, ni + 1)
			else: left = Inv.add(bs, s)
		elif Reg.item(s.id).has("armor_slot") and p.station == "" and p.armor[int(Reg.item(s.id).armor_slot)] == null:
			p.armor[int(Reg.item(s.id).armor_slot)] = s
			left = 0
		else: left = Inv.add(p.inv, s, 9, 36) if i < 9 else Inv.add(p.inv, s, 0, 9)
		if left <= 0: slots[i] = null
		else: s.n = left
	elif p.cursor == null:
		if s == null: return
		if button == 0: p.cursor = s; slots[i] = null
		else:
			var k: int = (s.n + 1) / 2
			p.cursor = Inv.part(s, k)
			s.n -= k
			if s.n <= 0: slots[i] = null
	elif furnace_out:
		if Inv.same(s, p.cursor) and s.n + p.cursor.n <= Inv.cap(s.id): p.cursor.n += s.n; slots[i] = null
	else:
		var c: Dictionary = p.cursor
		if where == "armor" and int(Reg.item(c.id).get("armor_slot", -1)) != i: return
		if s == null or Inv.same(s, c):
			var have: int = 0 if s == null else s.n
			var k := mini(c.n if button == 0 else 1, (1 if where == "armor" else Inv.cap(c.id)) - have)
			if k <= 0: return
			slots[i] = Inv.part(c, have + k)
			c.n -= k
			if c.n <= 0: p.cursor = null
		else:
			if where == "armor" and c.n > 1: return
			slots[i] = c
			p.cursor = s
	send_inv(p)
	if where == "armor" or shift: send_stats(p); retrack(p.eid)
	if p.station in ["box", "vault", "bag"]: _box_changed(p.station_pos)

func _craft(p: PState, rid: String, times: int) -> void:
	var r: Dictionary = Reg.recipe_by_id.get(rid, {})
	if r.is_empty(): return
	if r.station != "hand" and not (_station_ok(p) and craft_station(p) == r.station): return
	times = Inv.craftable(p.inv, r, clampi(times, 1, 64))
	for t in times:
		for k: String in r["in"]:
			for g: Array in Inv.take(p.inv, k, int(r["in"][k])): if Inv.container_of(g[0]) != "": give(p, Inv.make("bucket", g[1]))
		var left := Inv.add(p.inv, Inv.make(r.out, int(r.count)))
		if left > 0: mobs.drop({"id": r.out, "n": left, "d": 0}, p.pos + Vector3(0, 1, 0))
	if times > 0:
		send_inv(p)
		to(p, ["snd", "pop", p.pos])
		scripts.fire("craft", {"player": p.name, "item": r.out, "count": int(r.count) * times})

func _use_air(p: PState) -> void:
	if p.use_cd > 0: return
	p.use_cd = 0.12
	var h := _held(p)
	if h in ["bucket", "water_bucket", "lava_bucket"]: return _bucket(p, h)
	items.on_air(p)
	if h != "": scripts.fire("item_use", {"player": p.name, "item": h, "x": floori(p.pos.x), "y": floori(p.pos.y), "z": floori(p.pos.z)})

func _attack(p: PState, eid: int) -> void:
	if p.attack_cd > 0: return
	var st: Variant = p.inv[p.sel]
	var it := Reg.item(_held(p))
	p.attack_cd = float(it.get("cooldown", .3)) * .9
	p.exh += 0.1
	var dmg := float(it.get("damage", 1)) + 1.2 * Inv.eng(st, "sharp") + 2.0 * Fx.lvl(p, "strength") - 1.5 * Fx.lvl(p, "weakness")
	if p.pos.y < p.fall_y - 0.4: dmg *= 1.4
	var reach := float(it.get("reach", 5.5))
	near(p.pos, ["swing", p.eid])
	var kb := float(it.get("kb", 6)) + 4.0 * Inv.eng(st, "knock")
	var e: Mobs.Ent = mobs.list.get(eid)
	if e != null:
		if e.def.is_empty() or e.pos.distance_to(p.pos) > reach + e.half or e.id == p.mount: return
		p.last_hit = e.id
		p.hit_t = 12
		if it.get("kind", "") == "dagger" and Vector3(-sin(e.yaw), 0, -cos(e.yaw)).dot((e.pos - p.pos).normalized()) > .5: dmg *= 1.8
		var hits := [[e, 1.0]]
		if it.has("area") or it.get("sweep", false):
			for o: Mobs.Ent in mobs.list.values(): if o != e and not o.def.is_empty() and o.owner == "" and (o.def.get("hostile", false) or o.type == e.type) and o.pos.distance_to(e.pos) < 2.6: hits.append([o, .6])
		for h: Array in hits:
			var q: Mobs.Ent = h[0]
			var x: float = dmg * h[1]
			if q.def.get("undead", false): x += 2.5 * Inv.eng(st, "smite") + (3.0 if it.get("holy", false) else 0.0) + 2.0 * Fx.lvl(p, "ward")
			var had := q.hp
			mobs.damage(q, 1000.0 if p.mode == "creative" else x, (q.pos - p.pos).normalized() * kb, p.pid)
			if Inv.eng(st, "leech") and q.hp < had: p.hp = minf(p.max_hp(), p.hp + .5 * Inv.eng(st, "leech")); send_stats(p)
			if Inv.eng(st, "flame") and mobs.list.has(q.id): q.fx_by = p.pid; fx.apply_ent(q, "burning", 3 * Inv.eng(st, "flame"))
		_wear(p)
		return
	if not rules.pvp: return
	for q: PState in players.values():
		if q.eid == eid and q != p and q.pos.distance_to(p.pos) < reach:
			hurt(q, dmg, "%s에게 쓰러짐" % p.name, (q.pos - p.pos).normalized() * kb)
			if Inv.eng(st, "flame"): fx.apply(q, "burning", 3 * Inv.eng(st, "flame"))
			_wear(p)

func _respawn(p: PState) -> void:
	if not p.dead: return
	p.dead = false
	p.hp = p.max_hp()
	p.food = 20
	p.sat = 5
	p.air = 10
	var s: Vector3 = world_spawn
	if p.spawn != null:
		s = p.spawn
		var bp := Vector3i((s - Vector3(0, .5, 0)).floor())
		if world.is_loaded(bp.x, bp.z) and Reg.blocks[world.get_blockv(bp)].get("use", "") != "bed":
			say(p, "침대가 사라져 월드 시작 지점에서 부활합니다.")
			p.spawn = null
			s = world_spawn
	teleport(p, _safe(s) if world.is_loaded(floori(s.x), floori(s.z)) else s)
	to(p, ["alive"])
	send_stats(p)

# ------------------------------------------------------------------ chat & commands
func find(n: String) -> PState:
	for q: PState in players.values():
		if q.name.to_lower() == n.to_lower(): return q
	return null

func _chat(p: PState, text: String) -> void:
	text = text.strip_edges().replace("\n", " ").left(200)
	if text == "" : return
	if text.begins_with("/"): return command(p, text.substr(1).split(" ", false))
	if clock < p.chat_t: return say(p, "채팅이 너무 빠릅니다.")
	p.chat_t = clock + 0.7
	announce("<%s> %s" % [p.name, text])
	scripts.fire("chat", {"player": p.name, "text": text})

const HELP := "명령어: /모드 [생존|크리에이티브|모험] [이름] · /시간 [낮|밤] · /날씨 [맑음|비|폭풍] · /이동 x y z|이름 · /지급 아이템 [개수] · /난이도 0-3 · /규칙 [pvp|인벤유지|몬스터|지형파괴] [켜기|끄기] · /추방 이름 · /차단 이름 · /차단해제 이름 · /관리자 이름 · /이어받기 이름 · /시작점 · /저장 · /목록"
func command(p: PState, a: PackedStringArray) -> void:
	if a.is_empty(): return
	var c := a[0]
	var arg := a[1] if a.size() > 1 else ""
	if c in ["도움말", "help"]: return say(p, HELP)
	if c in ["목록", "list"]: return say(p, "접속자: " + ", ".join(players.values().map(func(q: PState) -> String: return q.name)))
	if not is_op(p): return say(p, "이 명령어를 사용할 권한이 없습니다.")
	match c:
		"모드", "mode":
			var m: String = {"생존": "survival", "크리에이티브": "creative", "모험": "adventure"}.get(arg, arg)
			var q := find(a[2]) if a.size() > 2 else p
			if not m in ["survival", "creative", "adventure"] or q == null: return say(p, "사용법: /모드 생존|크리에이티브|모험 [이름]")
			q.mode = m
			q.fall_y = q.pos.y
			to(q, ["mode", m])
			_player_list()
			say(p, "%s님의 게임 모드를 변경했습니다." % q.name)
		"시간", "time":
			time = {"낮": .1, "day": .1, "밤": .6, "night": .6}.get(arg, clampf(float(arg), 0, .999))
			sync_time()
		"날씨", "weather": set_weather({"맑음": "clear", "비": "rain", "폭풍": "storm"}.get(arg, arg))
		"이동", "tp":
			if a.size() >= 4: teleport(p, Vector3(float(a[1]), clampf(float(a[2]), 1, 200), float(a[3])))
			elif find(arg): teleport(p, find(arg).pos)
		"지급", "give":
			var id := arg
			if not Reg.items.has(id):
				for k: String in Reg.items:
					if Reg.items[k].name.replace(" ", "") == arg: id = k; break
			if not Reg.items.has(id): return say(p, "알 수 없는 아이템: " + arg)
			give(p, Inv.make(id, clampi(int(a[2]) if a.size() > 2 else 1, 1, 640)))
		"난이도", "difficulty":
			difficulty = clampi(int(arg), 0, 3)
			announce("난이도: " + ["평화로움", "쉬움", "보통", "어려움"][difficulty])
		"규칙", "rule":
			var k: String = {"pvp": "pvp", "인벤유지": "keep_inventory", "몬스터": "mobs", "지형파괴": "grief"}.get(arg, "")
			if k == "" or a.size() < 3: return say(p, str(rules))
			rules[k] = a[2] in ["켜기", "on", "true"]
			announce("규칙 %s = %s" % [arg, "켜짐" if rules[k] else "꺼짐"])
		"추방", "kick", "차단", "ban":
			var q := find(arg)
			if q == null or q.pid == local_pid: return say(p, "대상을 찾을 수 없습니다.")
			if c in ["차단", "ban"]: store.meta.bans.append([q.uuid, q.name])
			kick_cb.call(q.pid, "서버에서 " + ("차단" if c in ["차단", "ban"] else "추방") + "되었습니다.")
		"차단해제", "pardon":
			store.meta.bans = store.meta.bans.filter(func(x: Array) -> bool: return x[1] != arg)
			say(p, "차단 해제: " + arg)
		"관리자", "op":
			var q := find(arg)
			if q == null: return say(p, "대상을 찾을 수 없습니다.")
			if store.meta.ops.has(q.uuid): store.meta.ops.erase(q.uuid)
			else: store.meta.ops.append(q.uuid)
			to(q, ["op", is_op(q)])
			announce("%s님 관리자 권한: %s" % [q.name, "부여" if is_op(q) else "해제"])
		"이어받기", "claim":                             # move a 0.2 player's saved data to their new identity
			var q := find(arg)
			if q == null: return say(p, "사용법: /이어받기 이름 (접속 중인 플레이어)")
			for id: String in saved_players:
				if id != q.uuid and saved_players[id].name == q.name and not players.values().any(func(o: PState) -> bool: return o.uuid == id):
					var pid := q.pid
					saved_players[q.uuid] = saved_players[id]
					saved_players.erase(id)
					for be: Dictionary in block_ents.values(): if be.get("owner", "") == id: be.owner = q.uuid
					if store.meta.ops.has(id): store.meta.ops.append(q.uuid)
					for e: Mobs.Ent in mobs.list.values(): if e.owner == id: e.owner = q.uuid
					q.uuid = "claimed"                      # so that leaving does not overwrite the restored data
					kick_cb.call(pid, "이전 기록을 이어받았습니다. 다시 접속하세요.")
					saved_players.erase("claimed")
					return say(p, "%s님의 이전 기록을 옮겼습니다." % arg)
			say(p, "이전 기록이 없습니다: " + arg)
		"시작점", "setspawn":
			world_spawn = p.pos
			say(p, "월드 시작 지점을 변경했습니다.")
		"저장", "save": say(p, "저장 완료" if save() == OK else "저장 실패!")
		_: say(p, "알 수 없는 명령어입니다. /도움말")
