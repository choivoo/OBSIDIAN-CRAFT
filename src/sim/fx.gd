class_name Fx
extends RefCounted
## Status effects: timed ones ({id: [seconds, level]}) plus passives from accessories and armour sets.

const INSTANT := ["healing", "harming", "saturation"]
var sv: GameServer
func _init(s: GameServer) -> void: sv = s

static func lvl(p: GameServer.PState, id: String) -> int:
	return (int(p.fx[id][1]) + 1 if p.fx.has(id) else 0) + int(p.pas.get(id, 0))

func apply(p: GameServer.PState, id: String, secs: float, amp := 0) -> void:
	if p.dead or not Reg.effects.has(id): return
	match id:
		"healing": p.hp = minf(p.max_hp(), p.hp + 4 * (amp + 1)); return sv.send_stats(p)
		"harming": p.hurt_cd = 0; return sv.hurt(p, 4 * (amp + 1), "저주의 물약", Vector3.ZERO, true)
		"saturation": p.food = minf(20, p.food + 4 * (amp + 1)); p.sat = minf(p.food, p.sat + 4); return sv.send_stats(p)
	if p.mode == "creative" and not Reg.effects[id].good: return
	if id in ["burning"] and lvl(p, "fire_resist") > 0 or id == "freezing" and lvl(p, "warm") > 0: return
	if p.fx.has(id) and p.fx[id][1] > amp: return
	if id == "burning":
		for a: Variant in p.armor: secs *= 1.0 - .25 * Inv.eng(a, "fireproof")
	p.fx[id] = [maxf(secs, p.fx[id][0] if p.fx.has(id) and p.fx[id][1] == amp else 0.0), amp]
	send(p)

func cure(p: GameServer.PState, what: String) -> void:
	for k: String in p.fx.keys(): if what == "*" and not Reg.effects[k].good or k == what: p.fx.erase(k)
	send(p)

func send(p: GameServer.PState) -> void:
	var o := {}
	for k: String in p.fx: o[k] = p.fx[k].duplicate()
	sv.to(p, ["fx", o, p.pas.duplicate()])

func refresh_passive(p: GameServer.PState) -> void:
	var o := {}
	var sets := {}
	for i in p.armor.size():
		if p.armor[i] == null: continue
		var it := Reg.item(p.armor[i].id)
		for k: String in it.get("passive", {}): o[k] = int(o.get(k, 0)) + int(it.passive[k])
		if it.has("set"): sets[it.set] = int(sets.get(it.set, 0)) + 1
		var sw := Inv.eng(p.armor[i], "swift")
		if sw: o.speed = int(o.get("speed", 0)) + sw
	for s: String in sets:
		if sets[s] >= 4: for k: String in Reg.armor_sets.get(s, {}): o[k] = int(o.get(k, 0)) + int(Reg.armor_sets[s][k])
	if o != p.pas:
		p.pas = o
		send(p)

func tick_player(p: GameServer.PState, dt: float) -> void:
	var ended := false
	for k: String in p.fx.keys():
		p.fx[k][0] -= dt
		if p.fx[k][0] <= 0: p.fx.erase(k); ended = true
	if ended: send(p)
	p.fx_t += dt
	if p.fx_t < 1.0: return
	p.fx_t -= 1.0
	p.fx_n += 1
	var r := lvl(p, "regen")
	if r > 0 and p.hp < p.max_hp() and (r > 1 or p.fx_n % 2 == 0): p.hp = minf(p.max_hp(), p.hp + maxf(1, r - 1)); sv.send_stats(p)
	if p.fx.has("poison") and p.hp > 1: p.hurt_cd = 0; sv.hurt(p, minf(p.hp - 1, .5 * lvl(p, "poison")), "중독됨", Vector3.ZERO, true)
	if p.fx.has("burning"):
		var wet := Reg.t_fluid[sv.world.get_blockv(Vector3i((p.pos + Vector3(0, .3, 0)).floor()))] == 1
		if wet or lvl(p, "fire_resist") > 0: p.fx.erase("burning"); send(p)
		else: p.hurt_cd = 0; sv.hurt(p, 1, "불에 탐", Vector3.ZERO, true)
	if p.fx.has("freezing") and p.fx_n % 2 == 0: p.hurt_cd = 0; sv.hurt(p, 1, "얼어붙음", Vector3.ZERO, true)

# ---- creatures
func apply_ent(e: Mobs.Ent, id: String, secs: float, amp := 0) -> void:
	if e.def.is_empty(): return
	if e.def.get("undead", false):
		if id == "healing": return sv.mobs.damage(e, 6 * (amp + 1), Vector3.ZERO, 0)
		if id in ["harming", "poison"]: return
	match id:
		"healing": e.hp = minf(float(e.def.hp), e.hp + 6 * (amp + 1)); return
		"harming": return sv.mobs.damage(e, 6 * (amp + 1), Vector3.ZERO, 0)
	if id == "burning" and (e.def.get("fireproof", false) or e.def.get("glow", false)): return
	e.fx[id] = [secs, amp]
	sv.retrack(e.id)
func tick_ent(e: Mobs.Ent, dt: float) -> void:
	for k: String in e.fx.keys():
		e.fx[k][0] -= dt
		if e.fx[k][0] <= 0: e.fx.erase(k); sv.retrack(e.id)
	e.fx_t += dt
	if e.fx_t < 1.0: return
	e.fx_t -= 1.0
	if e.fx.has("burning"):
		e.hurt_t = 0
		sv.mobs.damage(e, 1.5, Vector3.ZERO, e.fx_by)
	if e.fx.has("poison") and e.hp > 1.5: e.hurt_t = 0; sv.mobs.damage(e, 1, Vector3.ZERO, e.fx_by)
	if e.fx.has("regen"): e.hp = minf(float(e.def.hp), e.hp + 1)
