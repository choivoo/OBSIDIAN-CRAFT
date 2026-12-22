extends Node
## User settings, persisted at user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const PRESETS := {
	"낮음": {"view": 4, "smooth": false, "fps": 30, "scale": 0.7, "particles": false, "shadows": false},
	"중간": {"view": 6, "smooth": true, "fps": 60, "scale": 0.85, "particles": true, "shadows": true},
	"높음": {"view": 9, "smooth": true, "fps": 0, "scale": 1.0, "particles": true, "shadows": true},
}
var data := {
	"name": "모험가", "token": "", "key": "", "preset": "중간", "view": 6, "smooth": true, "fps": 60, "scale": 1.0, "particles": true, "shadows": true, "auto_quality": true, "pad_sens": 1.0,
	"fov": 75.0, "sens": 1.0, "touch_sens": 1.0, "invert_y": false, "volume": 0.8, "music": 0.5, "ui_scale": 1.0,
	"touch": "자동", "show_fps": false, "auto_jump": false, "view_bob": true, "resource_packs": [], "servers": [],
	"skin": {"skin": "d8a880", "hair": "3a2418", "shirt": "6b3fb0", "pants": "2f3550"},
}

func _ready() -> void:
	if OS.has_feature("mobile"):
		data.merge({"preset": "낮음", "auto_jump": true}, true)
		data.merge(PRESETS["낮음"], true)
	elif OS.has_feature("web"): data.view = 5
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in data:
			var v: Variant = cfg.get_value("s", k, data[k])
			if typeof(v) == typeof(data[k]): data[k] = v
	if data.token == "":
		data.token = Crypto.new().generate_random_bytes(16).hex_encode()
		save()
	apply.call_deferred()

## Key pair that proves who this player is on servers; created on first multiplayer use.
var _key: CryptoKey
func identity() -> CryptoKey:
	if _key: return _key
	_key = CryptoKey.new()
	if data.key != "" and _key.load_from_string(data.key) == OK: return _key
	_key = Crypto.new().generate_rsa(2048)
	data.key = _key.save_to_string()
	save()
	return _key

func g(k: String) -> Variant: return data[k]
func put(k: String, v: Variant) -> void:
	data[k] = v
	save()
	apply()
func set_preset(p: String) -> void:
	data.preset = p
	data.merge(PRESETS[p], true)
	save()
	apply()
func save() -> void:
	var cfg := ConfigFile.new()
	for k in data: cfg.set_value("s", k, data[k])
	cfg.save(PATH)
func is_touch() -> bool:
	return data.touch == "켜기" or (data.touch == "자동" and (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")))
func apply() -> void:
	Engine.max_fps = int(data.fps)
	var vp := get_viewport()
	vp.scaling_3d_scale = float(data.scale)
	get_window().content_scale_factor = float(data.ui_scale)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(data.volume))))
	changed.emit()
