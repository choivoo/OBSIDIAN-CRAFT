class_name ScriptHost
extends RefCounted
## Binds add-on scripts to the server through a permission-checked API.

const PERMISSIONS := {
	"chat": "채팅 메시지 보내기", "world.read": "블록·시간 읽기", "world.write": "블록 설치·날씨/시간 변경",
	"player": "플레이어 체력·아이템·위치 변경", "entity": "생물 소환", "storage": "월드에 애드온 데이터 저장"}
const EVENTS := ["world_load", "player_join", "player_leave", "block_break", "block_place", "item_use", "item_pickup", "entity_death", "player_death", "chat", "tick_second", "craft"]

var sv: GameServer
var runners: Array = []                  # [addon_id, OCScript]
var storage := {}                        # addon id -> {key: value}
var errors: Array[String] = []
var _firing := false

func _init(s: GameServer) -> void: sv = s

func add(addon_id: String, source: String, perms: Array) -> void:
	var sc := OCScript.new()
	sc.api = _api(addon_id, perms, sc)
	if sc.compile(source): runners.append([addon_id, sc])
	else: _report(addon_id, sc.error)

func fire(event: String, arg: Dictionary) -> void:
	if _firing or runners.is_empty(): return      # scripts never re-trigger scripts
	_firing = true
	for r: Array in runners.duplicate():
		var sc: OCScript = r[1]
		sc.fire(event, arg)
		if sc.error != "":
			_report(r[0], sc.error)
			runners.erase(r)                      # a failing script is stopped, the game goes on
	_firing = false

func _report(id: String, e: String) -> void:
	errors.append("%s: %s" % [id, e])
	push_warning("addon script %s: %s" % [id, e])
	sv.announce("[애드온 오류] %s — %s" % [id, e])

func _player(n: Variant) -> GameServer.PState:
	for p: GameServer.PState in sv.players.values():
		if p.name == n: return p
	return null
static func _cell(a: Array, i: int) -> Vector3i:
	for k in 3:
		if i + k >= a.size() or not (a[i + k] is int or a[i + k] is float): return Vector3i(0, -1, 0)
	return Vector3i(int(a[i]), int(a[i + 1]), int(a[i + 2]))

func _api(id: String, perms: Array, sc: OCScript) -> Dictionary:
	var A := {}
	var reg := func(perm: String, name: String, argc: int, f: Callable) -> void:
		A[name] = func(a: Array) -> Variant:
			if perm != "" and not perms.has(perm):
				sc.error = "권한 '%s' 없음 (%s)" % [perm, name]
				return null
			if a.size() < argc:
				sc.error = "%s: 인수 %d개 필요" % [name, argc]
				return null
			return f.call(a)
	reg.call("chat", "broadcast", 1, func(a: Array) -> Variant: sv.announce(str(a[0]).left(200)); return null)
	reg.call("chat", "tell", 2, func(a: Array) -> Variant:
		var p := _player(a[0])
		if p: sv.say(p, str(a[1]).left(200))
		return null)
	reg.call("world.read", "get_block", 3, func(a: Array) -> Variant: return Reg.bname(sv.world.get_blockv(_cell(a, 0))))
	reg.call("world.read", "time", 0, func(_a: Array) -> Variant: return sv.time)
	reg.call("world.read", "day", 0, func(_a: Array) -> Variant: return sv.day)
	reg.call("world.read", "players", 0, func(_a: Array) -> Variant: return sv.players.values().map(func(p: GameServer.PState) -> String: return p.name))
	reg.call("world.write", "set_block", 4, func(a: Array) -> Variant:
		if not Reg.block_ids.has(str(a[3])): return false
		var c := _cell(a, 0)
		return c.y >= 0 and sv.world.set_block(c.x, c.y, c.z, Reg.bid(str(a[3]))))
	reg.call("world.write", "set_time", 1, func(a: Array) -> Variant: sv.time = clampf(float(a[0]), 0, .999); sv.sync_time(); return null)
	reg.call("world.write", "set_weather", 1, func(a: Array) -> Variant: sv.set_weather(str(a[0])); return null)
	reg.call("player", "give", 3, func(a: Array) -> Variant:
		var p := _player(a[0])
		if p == null or not Reg.items.has(str(a[1])): return false
		sv.give(p, Inv.make(str(a[1]), clampi(int(a[2]), 1, 640)))
		return true)
	reg.call("player", "heal", 2, func(a: Array) -> Variant:
		var p := _player(a[0])
		if p and not p.dead: p.hp = clampf(p.hp + float(a[1]), 1, p.max_hp()); sv.send_stats(p)
		return null)
	reg.call("player", "player_pos", 1, func(a: Array) -> Variant:
		var p := _player(a[0])
		return [floori(p.pos.x), floori(p.pos.y), floori(p.pos.z)] if p else null)
	reg.call("player", "give_xp", 2, func(a: Array) -> Variant:
		var p := _player(a[0])
		if p: sv.give_xp(p, clampi(int(a[1]), 0, 1000))
		return null)
	reg.call("entity", "spawn", 4, func(a: Array) -> Variant:
		var c := _cell(a, 1)
		if sv.mobs.list.size() > 300 or c.y < 0: return false
		return sv.mobs.spawn(str(a[0]), Vector3(c) + Vector3(.5, 0, .5)) != null)
	reg.call("storage", "store", 2, func(a: Array) -> Variant:
		var d: Dictionary = storage.get_or_add(id, {})
		if d.size() < 256 or d.has(str(a[0])): d[str(a[0])] = a[1] if a[1] is int or a[1] is float or a[1] is bool else str(a[1]).left(1000)
		return null)
	reg.call("storage", "load", 1, func(a: Array) -> Variant: return storage.get(id, {}).get(str(a[0])))
	return A
