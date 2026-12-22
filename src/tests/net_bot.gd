extends Node
## One networked player for tools/test_net.sh. Talks to a separate server process
## through the real WebSocket protocol; the bots coordinate through game chat.
## roles: a (operator, places / drops), b (observes / picks up), badpass, badproto, forged (wrong signature),
## full (ninth player), c0..c7 (crowd: everybody sees everybody and every block)
var role := ""
var inv: Array = []
var pos := Vector3.ZERO
var chunks := 0
var blocks := {}
var ents := {}
var land := {}
var where := {}
var chats: Array[String] = []
var box: Array = []
var opened := false
var kicked := ""
var ok_all := true

func check(c: bool, what: String) -> void:
	print("%s [%s] %s" % ["PASS" if c else "FAIL", role, what])
	ok_all = ok_all and c
func until(f: Callable, limit := 12.0) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < limit * 1000:
		if f.call(): return true
		await get_tree().create_timer(.05).timeout
	return false
func heard(prefix: String) -> String:
	for i in range(chats.size() - 1, -1, -1):
		var at := chats[i].find("> " + prefix)
		if at >= 0: return chats[i].substr(at + 2)
	return ""
func has(id: String) -> int: return inv.reduce(func(s: int, x: Variant) -> int: return s + (x.n if x != null and x.id == id else 0), 0)
func say(t: String) -> void:
	await get_tree().create_timer(.8).timeout
	Net.request(["chat", t])
func _ready() -> void: run.call_deferred()
func on_msg(m: Array) -> void:
	match m[0]:
		"welcome": pos = m[1].pos; Net.set_meta("spawn", pos.floor() + Vector3(.5, 0, .5))
		"chunk":
			chunks += 1
			var data := WorldStore.unpack_blocks(m[2])
			if data.size() != Chunk.SIZE: check(false, "청크 손상")
			land[m[1]] = data
		"blocks": for i in range(0, m[1].size() - 3, 4): blocks[Vector3i(m[1][i], m[1][i + 1], m[1][i + 2])] = m[1][i + 3]
		"inv": inv = m[1]
		"chat": chats.append(m[1])
		"tp":
			print("[OC] tp from ", pos, " to ", m[1], " ahead ", _what(pos), " / ", _what(pos + Vector3.UP), " t=", Time.get_ticks_msec())
			pos = m[1]
		"e+": ents[m[1]] = m[2]
		"es": for i in range(0, m[1].size() - 6, 7): where[int(m[1][i])] = Vector3(m[1][i + 1], m[1][i + 2], m[1][i + 3])
		"e-": for i: int in m[1]: ents.erase(i)
		"open":
			opened = true
			box = m[2].get("s", [])
		"box": box = m[1].get("s", [])
func _what(v: Vector3) -> Array:
	var out := []
	for dx: float in [-.25, .25]: for dz: float in [-.25, .25]:
		var c := Vector3i((v + Vector3(dx, .1, dz)).floor())
		var d: PackedInt32Array = land.get(Vector2i(c.x >> 4, c.z >> 4), PackedInt32Array())
		out.append(Reg.bname(blocks.get(c, d[(c.y << 8) | ((c.z & 15) << 4) | (c.x & 15)])) if not d.is_empty() else "?")
	return out
func connect_(pw := "pw") -> bool:
	kicked = ""
	inv = []
	Net.client = on_msg
	Net.join("127.0.0.1:%s" % App.args.port, pw)
	if role == "badproto": Net._hello.proto = 999
	if role == "forged": Net._hello.key = FileAccess.get_file_as_string(App.args.victim)       # claims somebody else's id
	return await until(func() -> bool: return kicked != "" or not inv.is_empty(), 15)
func run() -> void:
	role = App.args.role
	Settings.data.name = {"a": "가람", "b": "나래"}.get(role, "손님")
	if App.args.has("key"): Settings.data.key = FileAccess.get_file_as_string(App.args.key)
	Net.joined.disconnect(App._on_joined)       # no real client scene in this test
	Net.failed.disconnect(App._on_failed)
	Net.joined.connect(func() -> void: Addons.apply([], Net.welcome.palette); Net.ready_to_play(3))
	Net.failed.connect(func(r: String) -> void: kicked = r)
	await connect_("wrong" if role == "badpass" else "pw")
	match role:
		"badpass": check(kicked.contains("비밀번호"), "틀린 비밀번호 거부: " + kicked)
		"badproto": check(kicked.contains("버전"), "다른 버전 거부: " + kicked)
		"forged": check(kicked.contains("신원"), "다른 사람 신원 도용 거부: " + kicked)
		"full": check(kicked.contains("가득"), "정원 초과 거부: " + kicked)
		"a": await role_a()
		"b": await role_b()
	if role.length() == 2 and role[0] == "c": await crowd(int(role[1]))
	get_tree().quit(0 if ok_all else 1)
func role_a() -> void:
	check(kicked == "" and inv.size() == 36, "접속 " + kicked)
	check(await until(func() -> bool: return chunks >= 9), "청크 수신 %d" % chunks)
	check(await until(func() -> bool: return ents.values().has("player")), "다른 플레이어 보임")
	for x in ["oak_planks 10", "chest 1"]: Net.request(["chat", "/give " + x])
	check(await until(func() -> bool: return has("oak_planks") == 10 and has("chest") == 1), "관리자 지급")
	var slot := -1
	for i in 36: if inv[i] != null and inv[i].id == "chest": slot = i
	Net.request(["sel", slot])
	var f := Vector3i(pos.floor()) + Vector3i(2, -1, 0)
	var c := f + Vector3i.UP
	Net.request(["use", f, Vector3i.UP, Vector3(f) + Vector3(.5, 1, .5)])
	check(await until(func() -> bool: return Reg.bname(blocks.get(c, 0)) == "chest"), "상자 설치 확인")
	await say("CHEST %d %d %d" % [c.x, c.y, c.z])
	Net.request(["use", c, Vector3i.UP, Vector3(c) + Vector3(.5, 1, .5)])
	check(await until(func() -> bool: return opened and box.size() == 27), "상자 열기")
	for i in 36: if inv[i] != null and inv[i].id == "oak_planks": Net.request(["click", "inv", i, 0, true])
	check(await until(func() -> bool: return box[0] != null and box[0].n == 10 and has("oak_planks") == 0), "상자에 넣기")
	await say("FILLED")
	check(await until(func() -> bool: return heard("READY") != "", 20), "상대 준비")
	Net.request(["chat", "GO"])
	for i in 6: Net.request(["click", "box", 0, 0, true])           # both players grab the same stack
	await get_tree().create_timer(1.5).timeout
	await say("COUNT_A %d" % has("oak_planks"))
	check(await until(func() -> bool: return heard("COUNT_B") != ""), "상대 결과")
	var n := has("oak_planks") + int(heard("COUNT_B").get_slice(" ", 1))
	check(n == 10, "동시에 꺼내도 복제·손실 없음 (합계 %d)" % n)
	Net.request(["close"])
	Net.request(["chat", "/give diamond_none 1"])
	Net.request(["chat", "/give iron_ingot 7"])
	await until(func() -> bool: return has("iron_ingot") == 7)
	for i in 36: if inv[i] != null and inv[i].id == "iron_ingot": Net.request(["sel", i])
	Net.request(["move", pos, -PI / 2, 0.0, 0])
	Net.request(["drop", true])
	check(await until(func() -> bool: return has("iron_ingot") == 0 or ents.values().has("item")), "아이템 버리기")
	Net.request(["move", pos + Vector3(-60, 0, 0), 0.0, 0.0, 0])    # teleport hack must be refused
	var was := pos
	await get_tree().create_timer(1.0).timeout
	check(pos.distance_to(was) < 1.5, "순간이동 핵 거부")
	await until(func() -> bool: return heard("PICK") != "", 15)
	var mine := has("iron_ingot")
	var theirs := int(heard("PICK").get_slice(" ", 1))
	check(mine + theirs == 7, "버린 아이템 총량 유지 (%d + %d)" % [mine, theirs])
	Net.close()
	await get_tree().create_timer(1.2).timeout
	await connect_()
	check(kicked == "" and has("iron_ingot") == mine, "재접속 후 인벤토리 유지")
	await say("BYE")
	await get_tree().create_timer(.5).timeout
func role_b() -> void:
	check(kicked == "", "접속 " + kicked)
	check(await until(func() -> bool: return heard("CHEST") != "", 30), "상자 위치 수신")
	var v := heard("CHEST").split(" ")
	var c := Vector3i(int(v[1]), int(v[2]), int(v[3]))
	check(await until(func() -> bool: return Reg.bname(blocks.get(c, 0)) == "chest"), "상대가 놓은 블록 동기화")
	Net.request(["chat", "/give stone 64"])
	await get_tree().create_timer(.5).timeout
	check(has("stone") == 0, "관리자 아닌 플레이어의 명령 거부")
	check(await until(func() -> bool: return heard("FILLED") != "", 20), "상자 채움 대기")
	Net.request(["use", c, Vector3i.UP, Vector3(c) + Vector3(.5, 1, .5)])
	check(await until(func() -> bool: return opened and box.size() == 27 and box[0] != null and box[0].n == 10), "상자 내용 공유")
	await say("READY")
	await until(func() -> bool: return heard("GO") != "", 10)
	for i in 6: Net.request(["click", "box", 0, 0, true])
	await get_tree().create_timer(1.5).timeout
	await say("COUNT_B %d" % has("oak_planks"))
	Net.request(["close"])
	await until(func() -> bool: return ents.values().has("item"), 15)
	await get_tree().create_timer(1.0).timeout
	for i in 90:                                                    # walk over to the dropped stack
		var to := pos
		for id: int in ents: if ents[id] == "item": to = where.get(id, pos)
		if absf(to.x - pos.x) > .4: to = Vector3(to.x if absf(pos.z - c.z) > 1.8 else pos.x, 0, c.z + 2.6)   # around the chest
		pos = pos.move_toward(Vector3(to.x, pos.y, to.z), .3)
		Net.request(["move", pos, 0.0, 0.0, 0])
		await get_tree().create_timer(.08).timeout
		if has("iron_ingot") > 0: break
	await say("PICK %d" % has("iron_ingot"))
	check(await until(func() -> bool: return heard("BYE") != "", 20), "상대 재접속 확인")

## Eight players at once behind a proxy that delays every packet.
func crowd(me: int) -> void:
	if inv.is_empty(): return check(false, "접속 실패 " + kicked)
	var total := int(App.args.get("count", "8"))
	var others := func() -> int: return ents.values().count("player")
	check(await until(func() -> bool: return others.call() == total - 1, 30), "모두 보임 %d" % others.call())
	print("[OC] crowd ready")
	Net.request(["chat", "/give stone 20"])
	check(await until(func() -> bool: return has("stone") >= 20, 10), "지급")
	for i in 36: if inv[i] != null and inv[i].id == "stone": Net.request(["sel", i])
	# everybody walks to an own lane, then builds a row there
	var home: Vector3 = Net.get_meta("spawn")
	var goal := Vector3(roundf(home.x / 8) * 8 - 10.5 + me * 3, home.y, roundf(home.z / 8) * 8 + 5.5)
	for i in 80:
		var d := goal - pos
		d.y = 0
		if d.length() < .3: break
		pos += d.limit_length(.35)
		Net.request(["move", pos, 0.0, 0.0, 0])
		await get_tree().create_timer(.1).timeout
	var mine := []
	var seen := func(c: Vector3i) -> String:
		var d: PackedInt32Array = land.get(Vector2i(c.x >> 4, c.z >> 4), PackedInt32Array())
		return Reg.bname(blocks.get(c, d[(c.y << 8) | ((c.z & 15) << 4) | (c.x & 15)])) if not d.is_empty() else "?"
	for i in 12:                              # an own lane of 2 x 4 cells; plants cannot be built over
		var c := Vector3i(goal.floor()) + Vector3i(i % 3 - 1, 0, 1 + i / 3)
		if mine.size() == 5 or seen.call(c) != "air": continue
		mine.append(c)
		Net.request(["use", c + Vector3i.DOWN, Vector3i.UP, Vector3(c) + Vector3(.5, 0, .5)])
		await get_tree().create_timer(.4).timeout
	check(await until(func() -> bool: return mine.all(func(c: Vector3i) -> bool: return blocks.get(c, 0) == Reg.bid("stone")), 10), "내 블록 %d/5" % mine.filter(func(c: Vector3i) -> bool: return blocks.get(c, 0) == Reg.bid("stone")).size())
	var built := func() -> int: return blocks.values().count(Reg.bid("stone"))
	for c: Vector3i in mine: if blocks.get(c, 0) != Reg.bid("stone"): print("[OC] missing ", c, " ", seen.call(c), " me ", pos, " near ", where.values().filter(func(v: Vector3) -> bool: return v.distance_to(Vector3(c)) < 2.5))
	check(await until(func() -> bool: return built.call() == total * 5, 20), "모든 사람의 블록 일치 %d/%d" % [built.call(), total * 5])
	var t := Time.get_ticks_msec()
	Net.request(["chat", "PING%d" % me])
	check(await until(func() -> bool: return heard("PING%d" % me) != "", 10), "왕복 지연 %d ms" % (Time.get_ticks_msec() - t))
	await get_tree().create_timer(4).timeout
