extends Node
## Transport layer. WebSocket on every platform so browsers can join native hosts.
## Game messages are plain Arrays; objects are never decoded from the network.

signal joined                            # client: handshake accepted, server is sending world data
signal failed(reason: String)            # client: could not connect / kicked / lost
signal room_found(info: Dictionary)

const PORT := 24680
const DISCOVERY_PORT := 24681
const PROTO := 3
const MAX_MSGS_PER_SEC := 240

var server: GameServer                   # set when this process is authoritative
var client: Callable                     # receives messages for the local player
var room := {"name": "", "password": "", "max": 8, "public_host": ""}
var hosting := false
var welcome := {}                        # client: server info from the handshake
var is_remote := false
var bytes_in := 0

var _names := {}                         # pid -> hello state
var _rate := {}
var _udp: PacketPeerUDP
var _beacon := 0.0
var _hello := {}
var _dialed := ""
var _pending := {}                       # pid -> {hello, key, nonce} until the signature is checked
var _joining := false
var _listen: PacketPeerUDP
var _kick_reason := ""

func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_left)
	multiplayer.connected_to_server.connect(func() -> void: _hello_rpc.rpc_id(1, _hello))
	multiplayer.connection_failed.connect(func() -> void: _lost("서버에 연결할 수 없습니다."))
	multiplayer.server_disconnected.connect(func() -> void: _lost(_kick_reason if _kick_reason != "" else "서버와의 연결이 끊어졌습니다."))

static func _peer() -> WebSocketMultiplayerPeer:
	var p := WebSocketMultiplayerPeer.new()
	p.inbound_buffer_size = 1 << 22
	p.outbound_buffer_size = 1 << 22
	p.max_queued_packets = 8192
	p.handshake_timeout = 8.0
	return p

# ------------------------------------------------------------------ authoritative side
func attach(s: GameServer) -> void:
	server = s
	is_remote = false
	s.send = _send_to
	s.kick_cb = kick

func host(port: int, name_: String, password: String, max_players: int) -> Error:
	if OS.has_feature("web"): return ERR_UNAVAILABLE
	var p := _peer()
	var e := p.create_server(port)
	if e != OK: return e
	multiplayer.multiplayer_peer = p
	hosting = true
	room = {"name": name_, "password": password, "max": clampi(max_players, 2, 8), "port": port}
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	_udp.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	return OK

func _send_to(pid: int, msg: Array) -> void:
	if server and pid == server.local_pid:
		if client.is_valid(): client.call(msg)
	elif hosting and _names.has(pid): _to_client.rpc_id(pid, msg)

func kick(pid: int, reason: String) -> void:
	if not _names.has(pid) and not multiplayer.get_peers().has(pid): return
	_reject.rpc_id(pid, reason)
	if server: server.leave(pid)
	_names.erase(pid)
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if hosting and multiplayer.multiplayer_peer and multiplayer.get_peers().has(pid): multiplayer.multiplayer_peer.disconnect_peer(pid))

func _on_left(pid: int) -> void:
	_names.erase(pid)
	_pending.erase(pid)
	_rate.erase(pid)
	if server: server.leave(pid)

@rpc("any_peer", "call_remote", "reliable")
func _hello_rpc(h: Variant) -> void:
	if not hosting or server == null: return
	var pid := multiplayer.get_remote_sender_id()
	if _names.has(pid) or _pending.has(pid): return
	if not h is Dictionary or not h.get("name") is String or not h.get("skin") is Dictionary: return kick(pid, "잘못된 접속 요청입니다.")
	if h.get("proto") != PROTO: return kick(pid, "게임 버전이 서로 다릅니다.")
	if room.password != "" and h.get("password", "") != room.password: return kick(pid, "비밀번호가 틀렸습니다.")
	if server.players.size() >= room.max: return kick(pid, "방이 가득 찼습니다.")
	var key := CryptoKey.new()
	if not h.get("key") is String or h.key.length() > 900 or not h.key.begins_with("-----BEGIN PUBLIC KEY-----") or key.load_from_string(h.key, true) != OK: return kick(pid, "플레이어 신원 정보가 올바르지 않습니다.")
	_pending[pid] = {"key": key, "nonce": Crypto.new().generate_random_bytes(32)}
	_challenge.rpc_id(pid, _pending[pid].nonce)

## The signature covers a fresh nonce and the address the player dialed. A server never
## learns anything it could replay elsewhere, and one that sets --public-host also refuses
## logins relayed through another address.
static func _digest(nonce: PackedByteArray, dialed: String) -> PackedByteArray:
	return ("obsidian-craft-login|%s|%s" % [nonce.hex_encode(), dialed]).sha256_buffer()

@rpc("any_peer", "call_remote", "reliable")
func _prove(sig: Variant, dialed: Variant) -> void:
	var pid := multiplayer.get_remote_sender_id()
	if not hosting or server == null or not _pending.has(pid): return
	var w: Dictionary = _pending[pid]
	_pending.erase(pid)
	if not sig is PackedByteArray or not dialed is String or sig.size() > 1024 or dialed.length() > 300 or not Crypto.new().verify(HashingContext.HASH_SHA256, _digest(w.nonce, dialed), sig, w.key): return kick(pid, "플레이어 신원을 확인하지 못했습니다.")
	if room.get("public_host", "") != "" and dialed != room.public_host: return kick(pid, "서버 주소가 다릅니다: " + room.public_host)
	if server.players.size() >= room.max: return kick(pid, "방이 가득 찼습니다.")
	var uuid := player_id(w.key)
	for b: Array in server.store.meta.get("bans", []):
		if b[0] == uuid: return kick(pid, "이 서버에서 차단되었습니다.")
	var need := Addons.describe()
	for old: GameServer.PState in server.players.values():        # same player reconnecting: drop the stale session
		if old.uuid == uuid:
			if old.pid == server.local_pid: return kick(pid, "이미 접속 중인 플레이어입니다.")
			kick(old.pid, "다른 곳에서 다시 접속했습니다.")
	_names[pid] = uuid
	_accept.rpc_id(pid, {"addons": need, "palette": server.store.meta.palette, "name": room.name})
	
## Sent by the client once its registry matches the server palette.
@rpc("any_peer", "call_remote", "reliable")
func _ready_rpc(name_: Variant, skin: Variant, view: Variant) -> void:
	var pid := multiplayer.get_remote_sender_id()
	if not hosting or not _names.has(pid) or server.players.has(pid) or not name_ is String or not skin is Dictionary or not view is int: return
	server.join(pid, _names[pid], name_, skin, view)

@rpc("any_peer", "call_remote", "reliable")
func _to_server(msg: Variant) -> void:
	var pid := multiplayer.get_remote_sender_id()
	if not hosting or not _names.has(pid): return
	var r: Array = _rate.get_or_add(pid, [0, 0])
	var now := Time.get_ticks_msec() / 1000
	if r[0] != now: r[0] = now; r[1] = 0
	r[1] += 1
	if r[1] > MAX_MSGS_PER_SEC:
		if r[1] == MAX_MSGS_PER_SEC + 1: kick(pid, "너무 많은 요청을 보냈습니다.")
		return
	server.handle(pid, msg)

# ------------------------------------------------------------------ client side
func join(address: String, password: String) -> void:
	close()
	_joining = true
	_kick_reason = ""
	is_remote = true
	address = address.strip_edges()
	if not address.contains("://"): address = "ws://" + address
	var rest := address.get_slice("://", 1)
	if not rest.get_slice("/", 0).contains(":") and address.begins_with("ws://"): address = "ws://%s:%d" % [rest, PORT]
	_hello = {"proto": PROTO, "key": Settings.identity().save_to_string(true), "name": Settings.g("name"), "skin": Settings.g("skin"), "password": password}
	_dialed = host_of(address)
	var p := _peer()
	var e := p.create_client(address)
	if e != OK: return _lost("주소가 올바르지 않습니다.")
	multiplayer.multiplayer_peer = p

## Public id of a key pair: safe to show, share and store.
static func player_id(key: CryptoKey) -> String: return key.save_to_string(true).strip_edges().sha256_text()
static func host_of(address: String) -> String: return address.get_slice("://", 1).get_slice("/", 0).to_lower()

@rpc("authority", "call_remote", "reliable")
func _challenge(nonce: PackedByteArray) -> void:
	if not _joining or nonce.size() != 32: return
	_prove.rpc_id(1, Crypto.new().sign(HashingContext.HASH_SHA256, _digest(nonce, _dialed), Settings.identity()), _dialed)

func ready_to_play(view: int) -> void: _ready_rpc.rpc_id(1, Settings.g("name"), Settings.g("skin"), view)

@rpc("authority", "call_remote", "reliable")
func _accept(info: Dictionary) -> void:
	welcome = info
	_joining = false
	joined.emit()
@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	_kick_reason = reason
	_lost(reason)
@rpc("authority", "call_remote", "reliable")
func _to_client(msg: Array) -> void:
	if client.is_valid(): client.call(msg)

func _lost(reason: String) -> void:
	if not is_remote: return
	close()
	failed.emit(reason)

## Client -> server, local or remote.
func request(msg: Array) -> void:
	if is_remote:
		if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: _to_server.rpc_id(1, msg)
	elif server: server.handle(server.local_pid, msg)

func close() -> void:
	if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	hosting = false
	is_remote = false
	server = null
	_names.clear()
	_pending.clear()
	_rate.clear()
	if _udp: _udp.close(); _udp = null

# ------------------------------------------------------------------ LAN discovery
func listen(on: bool) -> void:
	if _listen: _listen.close(); _listen = null
	if on and not OS.has_feature("web"):
		_listen = PacketPeerUDP.new()
		if _listen.bind(DISCOVERY_PORT) != OK: _listen = null

func _process(dt: float) -> void:
	if hosting and _udp and server:
		_beacon -= dt
		if _beacon <= 0:
			_beacon = 1.5
			_udp.put_packet(JSON.stringify({"oc": PROTO, "name": room.name, "port": room.port, "players": server.players.size(), "max": room.max, "lock": room.password != ""}).to_utf8_buffer())
	if _listen:
		while _listen.get_available_packet_count() > 0:
			var d: Variant = JSON.parse_string(_listen.get_packet().get_string_from_utf8())
			var ip := _listen.get_packet_ip()
			if d is Dictionary and d.get("oc") == PROTO:
				room_found.emit({"address": "%s:%d" % [ip, int(d.get("port", PORT))], "name": str(d.get("name", "")).left(40), "players": int(d.get("players", 0)), "max": int(d.get("max", 8)), "lock": bool(d.get("lock", false))})
