class_name Machines
extends RefCounted
## Processing machines, storage, item automation and signals (server only).

const SIDES6 := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]
var sv: GameServer
var autos := {}                        # position -> kind
var timers := {}                       # position -> clock time when a pressed source releases
var delays := {}                       # inverter position -> [due, state]
var fired := {}                        # consumer position -> was powered
var queue := {}
var _quiet := false
var _n := 0

func _init(s: GameServer) -> void: sv = s
func at(p: Vector3i) -> int: return sv.world.get_blockv(p)
func put(p: Vector3i, id: int) -> void:
	if at(p) != id: sv.world.set_block(p.x, p.y, p.z, id)
func front(p: Vector3i) -> Vector3i: return Shapes.FDIR[Reg.blocks[at(p)].state & 3]

# ------------------------------------------------------------------ block entities
static func kind_of(be: Dictionary) -> String: return be.get("m", "furnace")
static func def_of(be: Dictionary) -> Dictionary: return Reg.machines.get(kind_of(be), {"inputs": 1, "fuel": true})
static func fuel_slot(be: Dictionary) -> int:
	var d := def_of(be)
	return int(d.inputs) if d.get("fuel", false) else -1
static func is_machine(be: Dictionary) -> bool: return be.t in ["furnace", "machine"]
static func fuel_value(d: Dictionary, id: String) -> float:
	var f: Variant = d.get("fuel", false)
	if f is String: return 60.0 if id == f else 0.0
	return Reg.fuel_time(id) if f else 0.0

## Creates (or returns) the storage behind a block. {} when it has none.
func ensure(b: Vector3i) -> Dictionary:
	if sv.block_ents.has(b): return sv.block_ents[b]
	var d := Reg.blocks[at(b)]
	var be := {}
	match d.get("use", ""):
		"furnace": be = {"t": "furnace", "s": Inv.empty(3), "burn": 0.0, "max": 1.0, "prog": 0.0}
		"machine":
			var m: Dictionary = Reg.machines.get(d.get("machine", ""), {})
			if m.is_empty(): return {}
			be = {"t": "machine", "m": d.machine, "s": Inv.empty(int(m.inputs) + (2 if m.get("fuel", false) else 1)), "burn": 0.0, "max": 1.0, "prog": 0.0}
		"chest":
			be = {"t": "chest", "s": Inv.empty(int(d.get("slots", 27)))}
			var n := Reg.bname(at(b))
			if n.begins_with("loot_") or d.get("loot", "").begins_with("loot_"):
				var r := RandomNumberGenerator.new()
				r.seed = WorldGenerator.hash2(int(sv.store.meta.seed) + b.x, b.y, b.z)
				for st: Dictionary in Reg.roll_loot(n if Reg.loot.has(n) else d.loot, r): be.s[r.randi() % be.s.size()] = {"id": st.id, "n": st.n, "d": 0}
				sv.block_ents[b] = be
				sv.world.set_block(b.x, b.y, b.z, Reg.bid("chest"))
		_: return {}
	sv.block_ents[b] = be
	return be

func spill(p: Vector3i) -> void:
	var be: Dictionary = sv.block_ents[p]
	sv.block_ents.erase(p)
	for st: Variant in be.get("s", []): if st != null: sv.mobs.drop(st, Vector3(p) + Vector3(.5, .5, .5))
	for q: GameServer.PState in sv.players.values(): if q.station_pos == p and q.station != "": sv.close_station(q)

## Offers one item to a container; true when it was accepted.
func insert(b: Vector3i, st: Dictionary) -> bool:
	var be := ensure(b)
	if be.is_empty() or not be.has("s") or be.has("owner"): return false
	var one := Inv.part(st, 1)
	var ok := false
	if is_machine(be):
		var d := def_of(be)
		var n := int(d.inputs)
		if Reg.machine_accepts(kind_of(be), st.id):
			for i in n: if Inv.same(be.s[i], one): return _done(b, Inv.add(be.s, one, i, i + 1) == 0)
			ok = Inv.add(be.s, one, 0, n) == 0
		elif fuel_value(d, st.id) > 0: ok = Inv.add(be.s, one, n, n + 1) == 0
	else: ok = Inv.add(be.s, one) == 0
	return _done(b, ok)
func _done(b: Vector3i, ok: bool) -> bool:
	if ok: sv._box_changed(b)
	return ok
func extract(b: Vector3i) -> Variant:
	var be: Dictionary = sv.block_ents.get(b, {})
	if be.is_empty() or not be.has("s") or be.has("owner"): return null
	var order := [be.s.size() - 1] if is_machine(be) else range(be.s.size())
	for i: int in order:
		if be.s[i] != null: return [i, Inv.part(be.s[i], 1)]
	return null
func _pop(b: Vector3i, i: int) -> void:
	var s: Array = sv.block_ents[b].s
	s[i].n -= 1
	if s[i].n <= 0: s[i] = null
	sv._box_changed(b)

# ------------------------------------------------------------------ processing
func process(dt: float) -> void:
	for b: Vector3i in sv.block_ents.keys():
		var f: Dictionary = sv.block_ents[b]
		if not is_machine(f) or not sv.world.is_loaded(b.x, b.z): continue
		var d := def_of(f)
		var n := int(d.inputs)
		var fs := fuel_slot(f)
		var out: int = f.s.size() - 1
		var burning: bool = f.get("burn", 0.0) > 0
		var any := false
		for i in n: any = any or f.s[i] != null
		var r := Reg.machine_recipe(kind_of(f), f.s.slice(0, n)) if any else {}
		var room: bool = not r.is_empty() and (f.s[out] == null or (f.s[out].id == r.out and not f.s[out].has("e") and f.s[out].n + int(r.count) <= Inv.cap(r.out)))
		if not burning and (not room or (fs >= 0 and f.s[fs] == null)):
			if f.prog > 0: f.prog = 0.0; sv._box_changed(b)
			if Reg.blocks[at(b)].get("lit_on", false) or at(b) == Reg.bid("furnace_lit"): _light(b, false)
			continue
		if burning: f.burn = maxf(0, f.burn - dt)
		if fs >= 0 and f.burn <= 0 and room and f.s[fs] != null and fuel_value(d, f.s[fs].id) > 0:
			f.burn = fuel_value(d, f.s[fs].id)
			f.max = f.burn
			if f.s[fs].id == "lava_bucket": f.s[fs] = Inv.make("bucket")
			else:
				f.s[fs].n -= 1
				if f.s[fs].n <= 0: f.s[fs] = null
		var on: bool = room and (fs < 0 or f.burn > 0)
		if on:
			f.prog += dt * Reg.machine_speed(kind_of(f), r) / float(r.get("time", 8))
			if f.prog >= 1:
				f.prog = 0.0
				for k: String in r["in"]:
					var left := int(r["in"][k])
					for i in n:
						if left > 0 and f.s[i] != null and Reg.matches(k, f.s[i].id):
							var c := mini(left, f.s[i].n)
							var id: String = f.s[i].id
							left -= c
							f.s[i].n -= c
							if f.s[i].n <= 0: f.s[i] = null
							if Inv.container_of(id) != "":
								if f.s[i] == null: f.s[i] = Inv.make("bucket")
								else: sv.mobs.drop(Inv.make("bucket", c), Vector3(b) + Vector3(.5, 1.1, .5))
				if f.s[out] == null: f.s[out] = Inv.make(r.out, int(r.count))
				else: f.s[out].n += int(r.count)
				f.xp = f.get("xp", 0.0) + float(r.get("xp", 0))
		else: f.prog = 0.0
		_light(b, f.burn > 0 if fs >= 0 else on)
		sv._box_changed(b)

func _light(b: Vector3i, on: bool) -> void:
	var id := at(b)
	if Reg.blocks[id].get("use", "") == "furnace": put(b, Reg.bid("furnace_lit" if on else "furnace"))
	else: put(b, Placement.lit(id, on))

# ------------------------------------------------------------------ signals
func on_block(p: Vector3i, old: int, id: int) -> void:
	var a: String = Reg.blocks[id].get("auto", "")
	if a != "": autos[p] = a
	else: autos.erase(p)
	if Reg.t_base[old] != Reg.t_base[id]: fired.erase(p); timers.erase(p); delays.erase(p)
	if _quiet: return
	if Reg.t_signal[id] or Reg.t_signal[old]: queue[p] = true

func emits(p: Vector3i, to: Vector3i) -> bool:
	var id := at(p)
	if not Reg.t_signal[id] in [1, 4]: return false
	var b := Reg.blocks[id]
	match b.signal:
		"source":
			match b.src.get("shape", ""):
				"button", "lever": return b.state >= 6
				"plate": return b.state == 1
			return b.get("lit_on", false)
		"inverter": return b.get("lit_on", false) and to != p - front(p)
	return false
func powered(p: Vector3i) -> bool:
	for d: Vector3i in SIDES6:
		var q := p + d
		if emits(q, p): return true
		var id := at(q)
		if Reg.t_signal[id] == 2 and Placement.is_lit(id): return true
	return false

func _wires_near(p: Vector3i) -> Array:
	var out := []
	for d: Vector3i in SIDES6: if Reg.t_signal[at(p + d)] == 2: out.append(p + d)
	for d: Vector3i in Fluids.SIDES:
		for y: Vector3i in [Vector3i.UP, Vector3i.DOWN]: if Reg.t_signal[at(p + d + y)] == 2: out.append(p + d + y)
	return out

func _update(p: Vector3i) -> void:
	var seen := {}
	var touched := {p: true}
	for w: Vector3i in _wires_near(p) + ([p] if Reg.t_signal[at(p)] == 2 else []):
		if seen.has(w): continue
		var net := [w]
		seen[w] = true
		var on := false
		var i := 0
		while i < net.size() and net.size() < 512:
			var c: Vector3i = net[i]
			i += 1
			for d: Vector3i in SIDES6: on = on or emits(c + d, c)
			for q: Vector3i in _wires_near(c): if not seen.has(q): seen[q] = true; net.append(q)
		_quiet = true
		for c: Vector3i in net:
			if Placement.is_lit(at(c)) != on: put(c, Placement.lit(at(c), on))
			touched[c] = true
		_quiet = false
	var done := {}
	for c: Vector3i in touched:
		for d: Vector3i in SIDES6 + [Vector3i.ZERO]:
			if not done.has(c + d): done[c + d] = true; _eval(c + d)

func _eval(q: Vector3i) -> void:
	var id := at(q)
	var k := Reg.t_signal[id]
	if k == 4:
		var inp := q - front(q)
		var on := emits(inp, q) or Reg.t_signal[at(inp)] == 2 and Placement.is_lit(at(inp))
		if Placement.is_lit(id) == on: delays[q] = [sv.clock + .1, not on]
	if k != 3: return
	var on := powered(q)
	var was: bool = fired.get(q, false)
	fired[q] = on
	var b := Reg.blocks[id]
	if b.src.get("shape", "") in ["door", "trapdoor", "gate"]:
		if on != was and Placement.is_open(id) != on: toggle(q)
	elif b.src.has("lit"):
		if on != was: put(q, Placement.lit(id, on))
	elif on and not was: trigger(q, b)

## Opens / closes doors (both halves), hatches and gates.
func toggle(b: Vector3i) -> void:
	var id := at(b)
	put(b, Placement.toggled(id))
	if Reg.blocks[id].src.get("shape", "") == "door":
		var o := b + (Vector3i.DOWN if Reg.blocks[id].state & 8 else Vector3i.UP)
		if Reg.t_base[at(o)] == Reg.t_base[id]: put(o, Placement.toggled(at(o)))
	sv.near(Vector3(b), ["snd", "door", Vector3(b)])

func press(p: Vector3i, secs: float) -> void:
	var id := at(p)
	var b := Reg.blocks[id]
	var on: bool = b.state >= 6 if b.src.get("shape", "") == "button" else b.state == 1
	timers[p] = sv.clock + secs
	if not on:
		put(p, Placement.toggled(id))
		sv.near(Vector3(p), ["snd", "click", Vector3(p)])

## Called for everything standing on a cell: "player", "living" or "item".
func step_on(pos: Vector3, who: String) -> void:
	var p := Vector3i((pos + Vector3(0, .05, 0)).floor())
	var k: String = Reg.blocks[at(p)].get("plate", "")
	if k == "": return
	if k == "any" or k == who or (k == "living" and who == "player"): press(p, .6)

# ------------------------------------------------------------------ triggered devices
func trigger(p: Vector3i, b: Dictionary) -> void:
	match b.get("auto", b.get("use", "")):
		"dropper", "dispenser":
			var be := ensure(p)
			var pick := []
			for i in be.s.size(): if be.s[i] != null: pick.append(i)
			if pick.is_empty(): return
			var i: int = pick[sv.rng.randi() % pick.size()]
			var st := Inv.part(be.s[i], 1)
			var dir := Vector3(front(p))
			var from := Vector3(p) + Vector3(.5, .5, .5) + dir * .75
			var it := Reg.item(st.id)
			_pop(p, i)
			if b.auto == "dispenser" and it.has("ammo"): sv.mobs.shoot(it.ammo, from, dir * 24 + Vector3(0, 2, 0), -1, 5)
			elif b.auto == "dispenser" and it.has("throw"): sv.mobs.shoot(it.throw, from, dir * 16 + Vector3(0, 2, 0), -1, 5, st.id)
			else: sv.mobs.drop(st, from, dir * 4 + Vector3(0, 1, 0))
			sv.near(Vector3(p), ["snd", "bow" if b.auto == "dispenser" else "pop", Vector3(p)])
		"breaker":
			var t := p + front(p)
			var id := at(t)
			if id == 0 or Reg.t_fluid[id] or float(Reg.blocks[id].get("hardness", 1)) < 0 or sv.block_ents.has(t): return
			for st: Dictionary in Reg.block_drops(id, "steel_pickaxe" if Reg.blocks[id].get("tool", "") == "pickaxe" else "steel_axe", sv.rng):
				var left := Inv.add(ensure(p).s, Inv.make(st.id, st.n))
				if left > 0: sv.mobs.drop(Inv.make(st.id, left), Vector3(t) + Vector3(.5, .5, .5))
			sv.near(Vector3(t), ["brk", t, id, 0])
			put(t, 0)
			sv._box_changed(p)
		"placer":
			var t := p + front(p)
			var cur := at(t)
			if cur != 0 and not Reg.t_replace[cur]: return
			var be := ensure(p)
			for i in be.s.size():
				if be.s[i] == null: continue
				var it := Reg.item(be.s[i].id)
				var id: int = it.get("block", Reg.bid(it.places) if it.has("places") else -1)
				if id < 0 or not Placement.supported(sv.world, id, t) or Reg.blocks[id].src.get("shape", "") == "door": continue
				if sv.blocked(t, id): return
				put(t, id)
				_pop(p, i)
				sv.near(Vector3(t), ["put", t, id, 0])
				return
		"note": sv.near(Vector3(p), ["note", Vector3(p) + Vector3(.5, .5, .5), int(sv.block_ents.get(p, {}).get("note", 0))])
		"bell": ring(p)

func ring(p: Vector3i) -> void:
	sv.near(Vector3(p), ["snd", "bell", Vector3(p)])
	for e: Mobs.Ent in sv.mobs.list.values():
		if e.def.get("hostile", false) and e.pos.distance_to(Vector3(p)) < 32: sv.fx.apply_ent(e, "glowing", 12)

# ------------------------------------------------------------------ periodic work
func tick() -> void:
	_n += 1
	if not queue.is_empty():
		var c := 0
		for p: Vector3i in queue.keys():
			queue.erase(p)
			if sv.world.is_loaded(p.x, p.z): _update(p)
			c += 1
			if c > 40: break
	for p: Vector3i in timers.keys():
		if sv.clock >= timers[p]:
			timers.erase(p)
			var b := Reg.blocks[at(p)]
			if b.get("signal", "") == "source" and (b.src.get("shape", "") == "button" and b.state >= 6 or b.src.get("shape", "") == "plate" and b.state == 1): put(p, Placement.toggled(at(p)))
	for p: Vector3i in delays.keys():
		if sv.clock >= delays[p][0]:
			var on: bool = delays[p][1]
			delays.erase(p)
			if Reg.t_signal[at(p)] == 4: put(p, Placement.lit(at(p), on))
	if _n % 4 == 0: process(GameServer.TICK * 4)
	var k := _n % 20
	for p: Vector3i in autos.keys():
		if not sv.world.is_lit(p.x, p.z): continue
		var a: String = autos[p]
		match a:
			"conveyor", "fan", "vacuum": if _n % 2 == 0: _move_things(p, a)
			"hopper": if _n % 8 == 0: _hopper(p)
			"clock": if k == 0: put(p, Placement.toggled(at(p)))
			"day_sensor":
				if k == 1:
					var inv_: bool = sv.block_ents.get(p, {}).get("inv", false)
					put(p, Placement.lit(at(p), (sv.daylight() > .5) != inv_))
			"motion_sensor": if _n % 10 == 0: put(p, Placement.lit(at(p), _anyone(p)))
			_: if k == (p.x * 7 + p.z * 3) % 20 and k >= 0 or k == posmod(p.x * 7 + p.z * 3, 20): _slow(p, a)

func _anyone(p: Vector3i) -> bool:
	var c := Vector3(p) + Vector3(.5, .5, .5)
	for q: GameServer.PState in sv.players.values(): if not q.dead and q.pos.distance_to(c) < 6: return true
	for e: Mobs.Ent in sv.mobs.list.values(): if not e.def.is_empty() and e.pos.distance_to(c) < 6: return true
	return false

func _move_things(p: Vector3i, a: String) -> void:
	var c := Vector3(p) + Vector3(.5, .5, .5)
	match a:
		"vacuum":
			var be := ensure(p)
			for e: Mobs.Ent in sv.mobs.list.values():
				if e.type != "item" or e.age < 1: continue
				var d := e.pos.distance_to(c)
				if d > 8: continue
				if d < 1.4:
					var left := Inv.add(be.s, e.stack)
					if left == 0: sv.mobs.remove(e)
					elif left < e.stack.n: e.stack.n = left; sv.retrack(e.id)
					sv._box_changed(p)
				else: e.vel += (c - e.pos).normalized() * 1.6
		_:
			var f := Vector3(front(p))
			var box := AABB(Vector3(p) + Vector3(0, .5, 0), Vector3(1, .9, 1))
			var v := f * 1.8
			if a == "fan":
				if powered(p): return
				box = AABB(Vector3(p), Vector3.ONE).merge(AABB(Vector3(p) + f * 6, Vector3.ONE))
				v = f * 5
			for e: Mobs.Ent in sv.mobs.list.values():
				if e.pos.distance_squared_to(c) < 49 and box.has_point(e.pos + Vector3(0, .1, 0)):
					e.vel.x = lerpf(e.vel.x, v.x, .6) if f.x else e.vel.x * .7 + (c.x - e.pos.x) * .5
					e.vel.z = lerpf(e.vel.z, v.z, .6) if f.z else e.vel.z * .7 + (c.z - e.pos.z) * .5
			if a == "fan":
				for q: GameServer.PState in sv.players.values(): if box.has_point(q.pos + Vector3(0, .5, 0)): sv.to(q, ["push", v * .35])

func _hopper(p: Vector3i) -> void:
	var be := ensure(p)
	var up := p + Vector3i.UP
	if Reg.blocks[at(up)].get("use", "") in ["chest", "machine", "furnace"]:
		var got: Variant = extract(up)
		if got != null and Inv.add(be.s, got[1]) == 0: _pop(up, got[0])
	elif Reg.t_opaque[at(up)] == 0:
		for e: Mobs.Ent in sv.mobs.list.values():
			if e.type == "item" and e.pos.distance_squared_to(Vector3(up) + Vector3(.5, .1, .5)) < .8:
				var left := Inv.add(be.s, e.stack)
				if left == 0: sv.mobs.remove(e)
				else: e.stack.n = left
				sv._box_changed(p)
	if Reg.blocks[at(p + Vector3i.DOWN)].get("use", "") in ["chest", "machine", "furnace"]:
		for i in be.s.size():
			if be.s[i] != null and insert(p + Vector3i.DOWN, be.s[i]): _pop(p, i); return

func _slow(p: Vector3i, a: String) -> void:
	var c := Vector3(p) + Vector3(.5, .5, .5)
	match a:
		"harvester":
			var be := ensure(p)
			var f := front(p)
			for dx in range(-4, 5):
				for dz in range(-4, 5):
					var q := p + f * 5 + Vector3i(dx, 0, dz)
					for y in [0, 1, -1]:
						var id := at(q + Vector3i(0, y, 0))
						if not Reg.is_ripe(id): continue
						for st: Dictionary in Reg.block_drops(id, "", sv.rng):
							var left := Inv.add(be.s, Inv.make(st.id, st.n))
							if left > 0: sv.mobs.drop(Inv.make(st.id, left), Vector3(q) + Vector3(.5, .3, .5))
						put(q + Vector3i(0, y, 0), Reg.after_harvest(id))
						sv._box_changed(p)
		"sprinkler":
			for dx in range(-4, 5):
				for dz in range(-4, 5):
					for y in [0, 1, 2, -1]:
						var q := p + Vector3i(dx, y, dz)
						if sv.growth.has(q): sv.growth[q] -= 1.0
			sv.near(c, ["fx_at", "splash", c + Vector3(0, .6, 0)], 24)
		"beacon": for q: GameServer.PState in sv.players.values(): if q.pos.distance_to(c) < 16 and not q.fx.has("regen"): sv.fx.apply(q, "regen", 6)
		"mob_trap":
			if powered(p): return
			for e: Mobs.Ent in sv.mobs.list.values(): if not e.def.is_empty() and AABB(Vector3(p) + Vector3(-.2, .9, -.2), Vector3(1.4, .5, 1.4)).has_point(e.pos + Vector3(0, .1, 0)): sv.mobs.damage(e, 4, Vector3.ZERO, 0)
		"trough":
			var be := ensure(p)
			for i in be.s.size():
				if be.s[i] == null: continue
				for e: Mobs.Ent in sv.mobs.list.values():
					if e.def.get("food", "-") == be.s[i].id and e.pos.distance_to(c) < 10 and e.love <= 0 and e.baby <= 0 and e.cooldown <= 0 and _crowd(e) < 12:
						e.love = 30; e.cooldown = 240; e.persistent = true
						sv.near(e.pos, ["heart", e.pos + Vector3(0, e.height, 0)])
						_pop(p, i)
						return
		"fish_trap":
			var wet := 0
			for d: Vector3i in SIDES6: if Reg.t_fluid[at(p + d)] == 1: wet += 1
			if wet >= 2 and sv.rng.randf() < .025: _gain(p, "fishing_sea" if Reg.biomes[sv.world.biome_at(p.x, p.z)].kind == "ocean" else "fishing")
		"quarry": if sv.rng.randf() < .25 and Inv.add(ensure(p).s, Inv.make("cobble")) == 0: sv._box_changed(p)
		"hive":
			if sv.rng.randf() > .02 or sv.daylight() < .4: return
			for i in 30:
				var q := p + Vector3i(sv.rng.randi_range(-6, 6), sv.rng.randi_range(-3, 2), sv.rng.randi_range(-6, 6))
				if Reg.blocks[at(q)].get("flower", false) or Reg.bname(at(q)).begins_with("flower_"):
					if Inv.add(ensure(p).s, Inv.make("honeycomb")) == 0: sv._box_changed(p)
					return
func _gain(p: Vector3i, table: String) -> void:
	var be := ensure(p)
	for st: Dictionary in Reg.roll_loot(table, sv.rng):
		if Inv.add(be.s, Inv.make(st.id, st.n)) == 0: sv._box_changed(p)
		return
func _crowd(e: Mobs.Ent) -> int:
	var n := 0
	for o: Mobs.Ent in sv.mobs.list.values(): if o.type == e.type and o.pos.distance_to(e.pos) < 14: n += 1
	return n

func repelled(pos: Vector3) -> bool:
	for p: Vector3i in autos:
		if autos[p] == "repeller" and pos.distance_to(Vector3(p)) < float(Reg.blocks[at(p)].get("radius", 24)): return true
	return false
