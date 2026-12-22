class_name EntityViews
extends Node3D
## Visual replicas of server entities with interpolation and simple animation.

## Built-in part animations; add-ons may define more under "animations".
const ANIMS := {
	"leg_a": {"axis": "x", "amp": 38, "speed": 7, "when": "walk", "phase": 0, "pivot": "top"}, "leg_b": {"axis": "x", "amp": 38, "speed": 7, "when": "walk", "phase": 180, "pivot": "top"},
	"arm_a": {"axis": "x", "amp": 28, "speed": 7, "when": "walk", "phase": 180, "pivot": "top"}, "arm_b": {"axis": "x", "amp": 28, "speed": 7, "when": "walk", "phase": 0, "pivot": "top"},
	"head": {"axis": "x", "amp": 3, "speed": 1.5, "when": "always", "phase": 0, "pivot": "center"}, "squash": {"axis": "scale", "amp": 0.1, "speed": 5, "when": "always", "phase": 0, "pivot": "center"},
	"tail": {"axis": "y", "amp": 16, "speed": 3, "when": "always", "phase": 0, "pivot": "front"}, "fin": {"axis": "y", "amp": 14, "speed": 6, "when": "always", "phase": 0, "pivot": "front"},
	"wing_a": {"axis": "z", "amp": 42, "speed": 11, "when": "always", "phase": 0, "pivot": "left"}, "wing_b": {"axis": "z", "amp": 42, "speed": 11, "when": "always", "phase": 180, "pivot": "right"},
	"bob": {"axis": "up", "amp": 0.04, "speed": 2.5, "when": "always", "phase": 0, "pivot": "center"}, "ear": {"axis": "z", "amp": 9, "speed": 2, "when": "always", "phase": 0, "pivot": "center"},
	"trunk": {"axis": "x", "amp": 14, "speed": 1.4, "when": "always", "phase": 0, "pivot": "top"}}

class View:
	var id: int
	var type: String
	var name := ""
	var node: Node3D
	var mat: ShaderMaterial
	var parts: Array = []                # [Node3D, anim dict]
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var yaw := 0.0
	var to_yaw := 0.0
	var pitch := 0.0
	var speed := 0.0
	var phase := 0.0
	var t := 1.0
	var fresh := true
	var flash := 0.0
	var swing := 0.0
	var arm: Node3D
	var half := 0.4
	var height := 1.0
	var extra := {}

var world: World
var sky: SkyView
var list := {}
static var _meshes := {}
var _shader: Shader = load("res://src/client/entity.gdshader")

static func box_mesh(size: Vector3, color: Color) -> ArrayMesh:
	var key := [size, color]
	if _meshes.has(key): return _meshes[key]
	var bm := BoxMesh.new()
	bm.size = size
	var arr := bm.get_mesh_arrays()
	var cols := PackedColorArray()
	for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
		var c := color.srgb_to_linear() * (1.06 if v.y > 0 else 0.86)
		c.a = 1
		cols.append(c)
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m
	return m

static func player_parts(s: Dictionary, armor: Array) -> Array:
	var ac := func(i: int, base: String) -> String:
		if armor.size() <= i or armor[i] == "": return base
		return {"leather": "a8693c", "iron": "dfe3e7", "obsidian": "5a3d9c"}.get(str(armor[i]).get_slice("_", 0), base)
	var sk: String = s.get("skin", "d8a880")
	var out := [
		{"size": [.48, .72, .26], "pos": [0, 1.06, 0], "color": ac.call(1, s.get("shirt", "6b3fb0"))}, {"size": [.44, .44, .44], "pos": [0, 1.64, 0], "color": sk, "anim": "head"},
		{"size": [.47, .14, .47], "pos": [0, 1.84, 0], "color": ac.call(0, s.get("hair", "3a2418")), "anim": "head"}, {"size": [.47, .3, .12], "pos": [0, 1.7, .19], "color": ac.call(0, s.get("hair", "3a2418")), "anim": "head"},
		{"size": [.19, .7, .22], "pos": [.35, 1.06, 0], "color": ac.call(1, s.get("shirt", "6b3fb0")), "anim": "arm_a"}, {"size": [.19, .7, .22], "pos": [-.35, 1.06, 0], "color": ac.call(1, s.get("shirt", "6b3fb0")), "anim": "arm_b"},
		{"size": [.21, .7, .23], "pos": [.12, .36, 0], "color": ac.call(2, s.get("pants", "2f3550")), "anim": "leg_a"}, {"size": [.21, .7, .23], "pos": [-.12, .36, 0], "color": ac.call(2, s.get("pants", "2f3550")), "anim": "leg_b"}]
	for x: float in [.1, -.1]:
		out.append({"size": [.07, .08, .02], "pos": [x, 1.66, -.225], "color": "1a1a20", "anim": "head"})
	return out

func add(id: int, type: String, name_: String, extra: Dictionary) -> void:
	var old: View = list.get(id)
	remove(id, false)
	var v := View.new()
	v.id = id
	v.type = type
	v.name = name_
	v.extra = extra
	v.node = Node3D.new()
	v.mat = ShaderMaterial.new()
	v.mat.shader = _shader
	add_child(v.node)
	if type == "item":
		var s := Sprite3D.new()
		s.texture = Reg.icon(extra.item)
		s.pixel_size = 0.36 / s.texture.get_width()
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.position.y = .25
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		v.node.add_child(s)
	elif type in ["arrow", "ember"]:
		var m := MeshInstance3D.new()
		m.mesh = box_mesh(Vector3(.05, .05, .6) if type == "arrow" else Vector3(.28, .28, .28), Color("8a6640") if type == "arrow" else Color("ff9a3c"))
		m.material_override = v.mat
		v.node.add_child(m)
	else:
		var def: Dictionary = Reg.entities.get(type, {})
		var parts: Array = player_parts(extra.get("skin", {}), extra.get("armor", [])) if type == "player" else def.get("parts", [])
		v.half = .35 if type == "player" else float(def.get("width", .8)) * .5
		v.height = 1.8 if type == "player" else float(def.get("height", 1))
		build_parts(v.node, parts, def.get("animations", {}), v.mat, v.parts)
		if extra.get("baby", false): v.node.scale = Vector3(.55, .55, .55)
		if type == "player":
			var l := Label3D.new()
			l.text = name_
			l.font = Kit.font()
			l.font_size = 40
			l.pixel_size = .006
			l.position.y = 2.15
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			v.node.add_child(l)
			if extra.get("held", "") != "":
				var h := Sprite3D.new()
				h.texture = Reg.icon(extra.held)
				h.pixel_size = .5 / h.texture.get_width()
				h.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				h.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
				h.rotation = Vector3(-.5, PI / 2, 0)
				h.position = Vector3(0, -.62, -.25)
				v.parts[4][0].add_child(h)
	if old:
		v.from = old.node.position
		v.to = old.to
		v.fresh = false
		v.node.position = old.node.position
		v.node.rotation = old.node.rotation
		v.yaw = old.yaw
		v.to_yaw = old.to_yaw
	v.node.visible = not v.fresh
	list[id] = v

static func build_parts(root: Node3D, parts: Array, custom: Dictionary, mat: Material, out: Array) -> void:
	for p: Dictionary in parts:
		var sz := Vector3(p.size[0], p.size[1], p.size[2]).clamp(Vector3.ONE * .01, Vector3.ONE * 8)
		var pos := Vector3(p.pos[0], p.pos[1], p.pos[2])
		var an: Dictionary = custom.get(p.get("anim", ""), ANIMS.get(p.get("anim", ""), {}))
		var piv := Vector3(0, sz.y * .5, 0) if an.get("pivot", "") == "top" else (Vector3(0, -sz.y * .5, 0) if an.get("pivot", "") == "bottom" else Vector3.ZERO)
		var n := Node3D.new()
		n.position = pos + piv
		var m := MeshInstance3D.new()
		m.mesh = box_mesh(sz, Color.from_string(str(p.get("color", "ff00ff")), Color.MAGENTA))
		m.material_override = mat
		m.position = -piv
		n.add_child(m)
		root.add_child(n)
		out.append([n, an])

func remove(id: int, clear := true) -> void:
	if list.has(id):
		list[id].node.queue_free()
		if clear: list.erase(id)
func clear() -> void:
	for id: int in list.keys(): remove(id)

func sync(d: PackedFloat32Array) -> void:
	for i in range(0, d.size() - 6, 7):
		var v: View = list.get(int(d[i]))
		if v == null: continue
		var p := Vector3(d[i + 1], d[i + 2], d[i + 3])
		if v.fresh or v.node.position.distance_to(p) > 8: v.from = p; v.node.position = p; v.yaw = d[i + 4]
		else: v.from = v.node.position
		v.fresh = false
		v.node.visible = true
		v.to = p
		v.to_yaw = d[i + 4]
		v.pitch = d[i + 5]
		v.speed = d[i + 6]
		v.t = 0

func hurt(id: int) -> void:
	if list.has(id): list[id].flash = 1.0
func swing(id: int) -> void:
	if list.has(id): list[id].swing = 1.0

func _process(dt: float) -> void:
	for v: View in list.values():
		v.t = minf(1.0, v.t + dt / 0.11)
		v.node.position = v.from.lerp(v.to, v.t)
		v.yaw = lerp_angle(v.yaw, v.to_yaw, minf(1, dt * 14))
		v.node.rotation.y = v.yaw
		v.flash = maxf(0, v.flash - dt * 4)
		v.swing = maxf(0, v.swing - dt * 4)
		if v.type == "item":
			v.node.get_child(0).position.y = .3 + sin(Time.get_ticks_msec() * .003 + v.id) * .06
			continue
		var moved := Vector2(v.to.x - v.from.x, v.to.z - v.from.z).length() / 0.1
		v.phase += dt * (moved if v.t < 1 else 0.0)
		animate(v.parts, v.phase, minf(1, moved / 2.0) if v.t < 1 else 0.0, v.pitch, v.swing)
		var p := v.node.position
		var l := world.get_light(floori(p.x), clampi(floori(p.y + v.height * .6), 0, 127), floori(p.z))
		var br := maxf(pow((l >> 4) / 15.0, 2) * sky.brightness, pow((l & 15) / 15.0, 2))
		var glow: bool = Reg.entities.get(v.type, {}).get("glow", false) or v.type == "ember"
		v.mat.set_shader_parameter("light", 1.0 if glow else .06 + br * .94)
		v.mat.set_shader_parameter("flash", v.flash)
		for k in ["fog_color", "fog_start", "fog_end"]: v.mat.set_shader_parameter(k, sky.renderer.mats[0].get_shader_parameter(k))

static func animate(parts: Array, phase: float, walk: float, pitch: float, swing_: float) -> void:
	var now := Time.get_ticks_msec() * .001
	var arms := 0
	for e: Array in parts:
		var a: Dictionary = e[1]
		if a.is_empty(): continue
		var ph := phase * float(a.get("speed", 5)) * .35 if a.get("when", "walk") == "walk" else now * float(a.get("speed", 5))
		var amp := float(a.get("amp", 20)) * (walk if a.get("when", "walk") == "walk" else 1.0)
		var s := sin(ph + deg_to_rad(float(a.get("phase", 0))))
		var n: Node3D = e[0]
		match a.get("axis", "x"):
			"scale": n.scale = Vector3(1 + s * amp, 1 - s * amp, 1 + s * amp)
			"y": n.rotation.y = deg_to_rad(s * amp)
			"z": n.rotation.z = deg_to_rad(s * amp)
			_: n.rotation.x = deg_to_rad(s * amp)
		if a == ANIMS["head"]: n.rotation.x += pitch * .5
		if a == ANIMS["arm_a"] and swing_ > 0: n.rotation.x += sin(swing_ * PI) * 1.6

## Closest entity hit by a ray: [eid, distance] or [].
func pick(from: Vector3, dir: Vector3, max_d: float) -> Array:
	var best := []
	for v: View in list.values():
		if v.type in ["item", "arrow", "ember"]: continue
		var hit: Variant = AABB(v.node.position - Vector3(v.half + .1, 0, v.half + .1), Vector3(v.half * 2 + .2, v.height + .1, v.half * 2 + .2)).intersects_segment(from, from + dir * max_d)
		if hit != null and (best.is_empty() or from.distance_to(hit) < best[1]): best = [v.id, from.distance_to(hit)]
	return best
