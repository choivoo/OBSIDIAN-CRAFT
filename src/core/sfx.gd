extends Node
## Sound playback with small voice pools. Add-ons may override or add sounds.

var _cache := {}
var _flat: Array[AudioStreamPlayer] = []
var _pos: Array[AudioStreamPlayer3D] = []
var _fi := 0
var _pi := 0
var _music := AudioStreamPlayer.new()
var _rain := AudioStreamPlayer.new()
var _music_wait := 6.0
var night := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	for i in 6:
		var p := AudioStreamPlayer.new(); add_child(p); _flat.append(p)
	for i in 14:
		var p := AudioStreamPlayer3D.new(); p.unit_size = 6.0; p.max_distance = 40.0; add_child(p); _pos.append(p)
	add_child(_music)
	add_child(_rain)
	Settings.changed.connect(func() -> void: _music.volume_db = linear_to_db(maxf(0.0001, float(Settings.g("music")))))

func stream(n: String) -> AudioStream:
	if Reg.extra_sounds.has(n): return Reg.extra_sounds[n]
	if not _cache.has(n):
		var p := "res://assets/sounds/%s.wav" % n
		_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _cache[n]
func ui(n := "click", vol := 0.0) -> void:
	var s := stream(n)
	if s == null or _flat.is_empty(): return
	_fi = (_fi + 1) % _flat.size()
	_flat[_fi].stream = s
	_flat[_fi].volume_db = vol
	_flat[_fi].play()
## Jukebox: 0 = silence, 1 / 2 = track.
func play_music(i: int) -> void:
	if _flat.is_empty(): return
	_music.stop()
	_music_wait = 90.0
	if i > 0:
		_music.stream = stream(["music_day", "music_night"][i - 1])
		_music.volume_db = linear_to_db(maxf(.15, float(Settings.g("music"))))
		_music.play()
func note(pos: Vector3, i: int) -> void: at("note", pos, pow(2.0, (i - 12) / 12.0), true)
func at(n: String, pos: Vector3, pitch := 1.0, exact := false) -> void:
	var s := stream(n)
	if s == null or _pos.is_empty(): return
	_pi = (_pi + 1) % _pos.size()
	var p := _pos[_pi]
	p.stream = s
	p.pitch_scale = pitch * (1.0 if exact else randf_range(0.92, 1.08))
	p.global_position = pos
	p.play()
func block(kind: String, id: int, pos: Vector3) -> void:
	at("%s_%s%d" % [kind, Reg.blocks[id].get("sound", "stone"), randi() % 2], pos)
func rain(on: bool) -> void:
	if on and not _rain.playing and _rain.is_inside_tree():
		_rain.stream = stream("rain"); _rain.play()
	elif not on: _rain.stop()
func _process(dt: float) -> void:
	if _flat.is_empty() or _music.playing: return
	_music_wait -= dt
	if _music_wait <= 0:
		_music_wait = randf_range(60, 150)
		_music.stream = stream("music_night" if night else "music_day")
		_music.volume_db = linear_to_db(maxf(0.0001, float(Settings.g("music"))))
		_music.play()
