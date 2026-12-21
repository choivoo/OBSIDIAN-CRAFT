class_name SkyView
extends Node3D
## Sky dome, day/night colours, fog and precipitation.

var renderer: WorldRenderer
var mat := ShaderMaterial.new()
var rain := CPUParticles3D.new()
var fog := Color.WHITE
var brightness := 1.0
var _clock := 0.0
var _flash := 0.0
var _dome := MeshInstance3D.new()

func _ready() -> void:
	mat.shader = load("res://src/client/sky.gdshader")
	mat.render_priority = -128
	var s := SphereMesh.new()
	s.radius = 300
	s.height = 600
	s.radial_segments = 24
	s.rings = 12
	_dome.mesh = s
	_dome.material_override = mat
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)
	rain.emitting = false
	rain.amount = 350
	rain.lifetime = 0.9
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(12, 1, 12)
	rain.direction = Vector3.DOWN
	rain.spread = 2
	rain.position = Vector3(0, 12, 0)
	rain.local_coords = false
	var bm := BoxMesh.new()
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.vertex_color_use_as_albedo = true
	bm.material = pm
	rain.mesh = bm
	add_child(rain)

func flash() -> void: _flash = 1.0

func update(dt: float, cam: Vector3, t: float, weather: String, view: int, medium: int, snow: bool, exposed: bool) -> void:
	_clock += dt
	_flash = maxf(0, _flash - dt * 3)
	global_position = cam
	var day := DayCycle.daylight(t)
	var wet := weather != "clear"
	var dusk := clampf(1.0 - absf(sin(t * TAU)) * 3.2, 0, 1)
	var top := Color("0a0a1e").lerp(Color("3f7fd8"), day)
	var hor := Color("14142c").lerp(Color("a9cdf2"), day)
	hor = hor.lerp(Color("f08a4a"), dusk * 0.6)
	top = top.lerp(Color("5a4a8a"), dusk * 0.4)
	if wet:
		var g := Color("5a6472") * maxf(day, .12)
		top = top.lerp(g, .8)
		hor = hor.lerp(g * 1.15, .8)
		day *= 0.72
	if _flash > 0:
		day = maxf(day, _flash)
		hor = hor.lerp(Color.WHITE, _flash * .5)
	brightness = day
	fog = hor
	var f1 := view * 16.0 - 6.0
	var f0 := f1 * 0.62
	if medium == 1: fog = Color("1b3f86") * (0.3 + day * .7); f0 = 1.0; f1 = 22.0
	elif medium == 2: fog = Color("d8480c"); f0 = 0.0; f1 = 3.0
	for kv: Array in [["top_color", top if medium == 0 else fog], ["horizon", fog], ["sun_dir", Vector3(cos(t * TAU), sin(t * TAU), 0)], ["night", clampf(1.0 - day * 2.0, 0, 1) if not wet else 0.0],
			["cloud", (1.0 if not wet else 0.0) if medium == 0 else 0.0], ["clock", _clock], ["cloud_color", Color(.95, .97, 1).lerp(hor, .25) * (0.25 + day * .75)]]: mat.set_shader_parameter(kv[0], kv[1])
	for kv: Array in [["day", day], ["fog_color", fog], ["fog_start", f0], ["fog_end", f1], ["clock", _clock], ["sky_tint", Color.WHITE.lerp(Color("ffb27a"), dusk * .5).lerp(Color("8fa6ff"), clampf(1 - day * 2, 0, 1) * .5)]]: renderer.param(kv[0], kv[1])
	var on: bool = wet and exposed and medium == 0 and Settings.g("particles")
	if rain.emitting != on: rain.emitting = on
	(rain.mesh as BoxMesh).size = Vector3(.07, .07, .07) if snow else Vector3(.02, .6, .02)
	rain.color = Color(1, 1, 1, .9) if snow else Color(.6, .7, .95, .5)
	rain.initial_velocity_min = 4.0 if snow else 18.0
	rain.initial_velocity_max = rain.initial_velocity_min * 1.2
	rain.lifetime = 2.6 if snow else .9
	rain.gravity = Vector3.ZERO
	Sfx.rain(wet and exposed and not snow)
