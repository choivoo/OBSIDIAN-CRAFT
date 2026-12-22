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
	var glow := false
	var shadow: MeshInstance3D
	var sy := 0.0
	var st := 0.0
	var flags := 0.0

var world: World
var sky: SkyView
var list := {}
static var _meshes := {}
static var _skin_tex: Texture2D
static var _pats := {}
static var _shadow_mat: StandardMaterial3D
var _fog := []
## Extra scale and colour of glowing projectiles.
const ORBS := {"ember": ["ff9a3c", .28], "frost_orb": ["9fe4ff", .26], "spark_orb": ["fff37a", .24], "void_bolt": ["a050ff", .26], "bobber": ["e04040", .16]}

static func make_material() -> ShaderMaterial:
	if _skin_tex == null:
		_skin_tex = load("res://assets/textures/skins.png")
		var names: Array = Reg.read_json("res://data/skins.json").patterns
		for i in names.size(): _pats[names[i]] = i
	var m := ShaderMaterial.new()
	m.shader = load("res://src/client/entity.gdshader")
	m.set_shader_parameter("skins", _skin_tex)
	return m

## One mesh out of several boxes: [[size, offset, colour, colour2, pattern]].
static func boxes_mesh(list_: Array) -> ArrayMesh:
	var key := var_to_str(list_)
	if _meshes.has(key): return _meshes[key]
	if _pats.is_empty(): make_material()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var vs := PackedVector3Array(); var ns := PackedVector3Array(); var uv := PackedVector2Array(); var u2 := PackedVector2Array()
	var cs := PackedColorArray(); var ix := PackedInt32Array()
	for b: Array in list_:
		var h: Vector3 = b[0] * .5
		var c: Color = b[2]
		var d: Color = b[3]
		var off := Vector2(posmod(hash(b[1]), 13), posmod(hash(b[0]), 11)) / 16.0
		for f in 6:
			var n := Vector3.ZERO
			n[f / 2] = 1.0 if f % 2 == 0 else -1.0
			var u := Vector3(0, 0, -n.x) if f < 2 else (Vector3(1, 0, 0) if f < 4 else Vector3(n.z, 0, 0))
			var v := Vector3(0, 1, 0) if f < 2 or f > 3 else Vector3(0, 0, -n.y)
			var o := vs.size()
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				vs.append(b[1] + (n + u * q.x + v * q.y) * h)
				ns.append(n)
				uv.append(off + Vector2((q.x + 1) * absf(u.dot(h)), (1 - q.y) * absf(v.dot(h))))
				u2.append(Vector2(_pats.get(b[4], 0) + 16 * int(d.r * 255), int(d.g * 255) * 256 + int(d.b * 255)))
				cs.append(c * (1.05 if q.y > 0 else .88))
			ix.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
	a[Mesh.ARRAY_VERTEX] = vs; a[Mesh.ARRAY_NORMAL] = ns; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_COLOR] = cs; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_meshes[key] = m
	return m

static func box_mesh(size: Vector3, color: Color, pat := "plain") -> ArrayMesh: return boxes_mesh([[size, Vector3.ZERO, color, color.darkened(.35), pat]])

static func player_parts(s: Dictionary, armor: Array) -> Array:
	var ac := func(i: int, base: String) -> String:
		if armor.size() <= i or armor[i] == "": return base
		var it := Reg.item(str(armor[i]))
		return it.get("color", {"leather": "a8693c", "iron": "dfe3e7", "obsidian": "5a3d9c"}.get(str(armor[i]).get_slice("_", 0), base))
	var on := func(i: int) -> bool: return armor.size() > i and armor[i] != ""
	s = SkinEditor.clean(s)
	var helm: bool = on.call(0)
	var sleeve: String = ac.call(1, s.shirt)
	var wear: String = s.wear
	# indices 0-7 (body, head, two hair boxes, arms, legs) are used by the armour rules below
	var out := [
		{"size": [.48, .72, .26], "pos": [0, 1.06, 0], "color": sleeve, "color2": s.accent, "pat": wear}, {"size": [.44, .44, .44], "pos": [0, 1.64, 0], "color": s.skin, "anim": "head"},
		{"size": [.47, .14, .47], "pos": [0, 1.84, 0], "color": ac.call(0, s.hair), "anim": "head", "pat": "plates" if helm else "fur"}, {"size": [.47, .3, .12], "pos": [0, 1.7, .19], "color": ac.call(0, s.hair), "anim": "head", "pat": "plates" if helm else "fur"},
		{"size": [.19, .7, .22], "pos": [.35, 1.06, 0], "color": sleeve, "color2": s.accent, "anim": "arm_a", "pat": wear}, {"size": [.19, .7, .22], "pos": [-.35, 1.06, 0], "color": sleeve, "color2": s.accent, "anim": "arm_b", "pat": wear},
		{"size": [.21, .7, .23], "pos": [.12, .36, 0], "color": ac.call(2, s.pants), "anim": "leg_a", "pat": "cloth"}, {"size": [.21, .7, .23], "pos": [-.12, .36, 0], "color": ac.call(2, s.pants), "anim": "leg_b", "pat": "cloth"}]
	var hd := func(size: Array, pos: Array, color: String, pat := "plain") -> void: out.append({"size": size, "pos": pos, "color": color, "anim": "head", "pat": pat})
	for x: float in [.1, -.1]:
		hd.call([.11, .08, .02], [x, 1.66, -.222], "f4f4f8")
		hd.call([.06, .08, .02], [x * .85, 1.66, -.226], s.eyes)
	for x: float in [.35, -.35]: out.append({"size": [.17, .13, .2], "pos": [x, .68, -.0], "color": s.skin, "anim": "arm_a" if x > 0 else "arm_b", "with": 4 if x > 0 else 5})
	if not on.call(3): for x: float in [.12, -.12]: out.append({"size": [.225, .13, .26], "pos": [x, .07, -.012], "color": s.shoes, "anim": "leg_a" if x > 0 else "leg_b", "with": 6 if x > 0 else 7})
	if not helm:
		match s.style:
			"long": hd.call([.48, .5, .13], [0, 1.52, .2], s.hair, "fur"); hd.call([.06, .4, .3], [.23, 1.58, .06], s.hair, "fur"); hd.call([.06, .4, .3], [-.23, 1.58, .06], s.hair, "fur")
			"tail": hd.call([.14, .14, .12], [0, 1.76, .3], s.accent); hd.call([.12, .42, .1], [0, 1.52, .34], s.hair, "fur")
			"spiky": for q: Array in [[.12, .02, .16], [-.1, .1, .2], [.02, -.14, .18], [-.14, -.1, .13], [.15, .16, .12]]: hd.call([.1, q[2], .1], [q[0], 1.9 + q[2] * .5, q[1]], s.hair, "fur")
			"none":
				out[2].color = s.skin; out[2].size = [.44, .06, .44]; out[2].pos = [0, 1.83, 0]; out[2].pat = "plain"
				out[3].color = s.skin; out[3].size = [.44, .3, .06]; out[3].pat = "plain"
	match s.extra:
		"pig":
			hd.call([.2, .14, .08], [0, 1.54, -.25], Color.from_string(s.skin, Color.PINK).darkened(.08).to_html(false))
			for x: float in [.05, -.05]: hd.call([.04, .06, .02], [x, 1.54, -.29], "8a4050")
			if not helm: for x: float in [.16, -.16]: hd.call([.13, .13, .06], [x, 1.91, -.12], Color.from_string(s.skin, Color.PINK).darkened(.12).to_html(false))
		"glasses":
			for x: float in [.1, -.1]:
				for q: Array in [[.15, .02, .06], [.15, .02, -.06]]: hd.call([q[0], q[1], .02], [x, 1.66 + q[2], -.24], "202028")
				for q: float in [.07, -.07]: hd.call([.02, .13, .02], [x + q, 1.66, -.24], "202028")
			hd.call([.06, .02, .02], [0, 1.68, -.24], "202028")
		"hat": if not helm: hd.call([.7, .05, .7], [0, 1.9, 0], s.accent, "cloth"); hd.call([.44, .2, .44], [0, 2.0, 0], s.accent, "cloth"); hd.call([.45, .06, .45], [0, 1.95, 0], s.shoes)
		"pack": if not on.call(5): out.append({"size": [.38, .48, .18], "pos": [0, 1.12, .22], "color": "8a5a30", "color2": s.accent, "pat": "patch"}); out.append({"size": [.4, .12, .2], "pos": [0, 1.36, .22], "color": "6a4020", "pat": "cloth"})
		"horns": if not helm: for x: float in [.2, -.2]: hd.call([.08, .1, .08], [x, 1.94, -.08], "e8dcc0", "stripes"); hd.call([.06, .14, .06], [x * 1.25, 2.04, -.08], "f4ecd8")
		"beard": hd.call([.36, .16, .06], [0, 1.47, -.23], s.hair, "fur"); hd.call([.22, .12, .06], [0, 1.36, -.22], s.hair, "fur")
	if on.call(1): for i in [0, 4, 5]: out[i].pat = "plates"
	if on.call(2): for i in [6, 7]: out[i].pat = "plates"
	if on.call(3): for x: float in [.12, -.12]: out.append({"size": [.23, .2, .27], "pos": [x, .1, -.01], "color": ac.call(3, "555555"), "anim": "leg_a" if x > 0 else "leg_b", "pat": "plates", "with": 6 if x > 0 else 7})
	if on.call(5): out.append({"size": [.5, .95, .05], "pos": [0, .92, .18], "color": ac.call(5, "8a2040"), "pat": "cloth"})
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
	v.mat = make_material()
	add_child(v.node)
	var it := Reg.item(extra.get("item", ""))
	if type == "item" and it.has("block") and Reg.t_shape[it.block] in [Reg.Shape.CUBE, Reg.Shape.BOX] and sky:
		var m := MeshInstance3D.new()
		m.mesh = sky.renderer.block_mesh(it.block)
		m.scale = Vector3.ONE * .26
		m.position.y = .25
		v.node.add_child(m)
	elif type == "item" or (Mobs.PROJ.has(type) and not ORBS.has(type) and not type.ends_with("arrow")):
		var s := Sprite3D.new()
		s.texture = Reg.icon(extra.get("item", "stone"))
		s.pixel_size = 0.38 / s.texture.get_width()
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if type == "item" else BaseMaterial3D.BILLBOARD_ENABLED
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.position.y = .25 if type == "item" else .1
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		v.node.add_child(s)
	elif Mobs.PROJ.has(type):
		var m := MeshInstance3D.new()
		if ORBS.has(type): m.mesh = box_mesh(Vector3.ONE * float(ORBS[type][1]), Color(ORBS[type][0]), "glow")
		else: m.mesh = boxes_mesh([[Vector3(.045, .045, .6), Vector3.ZERO, Color("8a6640"), Color("5a4020"), "plain"], [Vector3(.09, .09, .1), Vector3(0, 0, -.32), Color(str(Reg.item(extra.get("item", "")).get("color", "c8ccd4"))), Color.WHITE, "plain"], [Vector3(.14, .02, .14), Vector3(0, 0, .26), Color.WHITE, Color.WHITE, "plain"], [Vector3(.02, .14, .14), Vector3(0, 0, .26), Color.WHITE, Color.WHITE, "plain"]])
		m.material_override = v.mat
		v.node.add_child(m)
		v.glow = ORBS.has(type) and type != "bobber"
	else:
		var def: Dictionary = Reg.entities.get(type, {})
		var parts: Array = player_parts(extra.get("skin", {}), extra.get("armor", [])) if type == "player" else def.get("parts", [])
		v.half = .35 if type == "player" else float(def.get("width", .8)) * .5
		v.height = 1.8 if type == "player" else float(def.get("height", 1))
		build_parts(v.node, parts, def.get("animations", {}), v.mat, v.parts)
		v.glow = def.get("glow", false)
		if Settings.g("shadows"): _add_shadow(v)
		var fx: Array = extra.get("fx", [])
		v.mat.set_shader_parameter("tint", Vector3(1.5, .75, .45) if fx.has("burning") else (Vector3(.6, .85, 1.3) if fx.has("slow") or fx.has("freezing") else (Vector3(.7, 1.2, .6) if fx.has("poison") else Vector3.ONE)))
		if fx.has("glowing"): v.glow = true
		if extra.get("baby", false): v.node.scale = Vector3(.55, .55, .55)
		if type == "player" or extra.has("title"):
			var l := Label3D.new()
			l.text = name_ if type == "player" else extra.title
			l.font = Kit.font()
			l.font_size = 40
			l.pixel_size = .006
			l.position.y = 2.15 if type == "player" else v.height + .3
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			v.node.add_child(l)
			if type == "player" and extra.get("held", "") != "":
				var h := Sprite3D.new()
				h.texture = Reg.icon(extra.held)
				h.pixel_size = .5 / h.texture.get_width()
				h.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				h.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
				h.rotation = Vector3(-.5, PI / 2, 0)
				h.position = Vector3(0, -.62, -.25)
				for e: Array in v.parts: if e[2] == "arm_a": e[0].add_child(h); break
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

## Boxes that move together share one node and one mesh to keep draw calls low.
static func build_parts(root: Node3D, parts: Array, custom: Dictionary, mat: Material, out: Array) -> void:
	var groups := {}
	for i in parts.size():
		var p: Dictionary = parts[i]
		var sz := Vector3(p.size[0], p.size[1], p.size[2]).clamp(Vector3.ONE * .01, Vector3.ONE * 8)
		var pos := Vector3(p.pos[0], p.pos[1], p.pos[2])
		var name_ := str(p.get("anim", ""))
		var an: Dictionary = custom.get(name_, ANIMS.get(name_, {}))
		var piv := Vector3.ZERO
		match an.get("pivot", "center"):
			"top": piv.y = sz.y * .5
			"bottom": piv.y = -sz.y * .5
			"front": piv.z = -sz.z * .5
			"left": piv.x = -sz.x * .5
			"right": piv.x = sz.x * .5
		var key: String = name_ if an.is_empty() or an.get("pivot", "center") == "center" or name_ == "tail" else "%s%d" % [name_, int(p.get("with", i))]
		if not groups.has(key): groups[key] = [pos + piv, an, name_, []]
		var c := Color.from_string(str(p.get("color", "ff00ff")), Color.MAGENTA)
		groups[key][3].append([sz, pos - groups[key][0], c, Color.from_string(str(p.get("color2", "")), c.darkened(.35)), str(p.get("pat", "plain"))])
	for g: Array in groups.values():
		var n := Node3D.new()
		n.position = g[0]
		n.set_meta("y", g[0].y)
		var m := MeshInstance3D.new()
		m.mesh = boxes_mesh(g[3])
		m.material_override = mat
		n.add_child(m)
		root.add_child(n)
		out.append([n, g[1], g[2]])

func _add_shadow(v: View) -> void:
	if _shadow_mat == null:
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var g := GradientTexture2D.new()
		g.width = 32; g.height = 32
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(.5, .5)
		g.fill_to = Vector2(.5, 0)
		g.gradient = Gradient.new()
		g.gradient.set_color(0, Color(0, 0, 0, .5))
		g.gradient.set_color(1, Color(0, 0, 0, 0))
		_shadow_mat.albedo_texture = g
	v.shadow = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * clampf(v.half * 2.6, .5, 5)
	v.shadow.mesh = q
	v.shadow.material_override = _shadow_mat
	add_child(v.shadow)
func _place_shadow(v: View, near: bool) -> void:
	var p := v.node.position
	v.shadow.visible = near
	if not near: return
	var y := floori(p.y + .05)
	for i in 5:
		var id := world.get_block(floori(p.x), y - i, floori(p.z))
		if Reg.t_solid[id] and i > 0 or id and Reg.t_shape[id] == Reg.Shape.BOX and Reg.t_solid[id]:
			var top := y - i + (Reg.t_box[id * 6 + 4] if Reg.t_shape[id] == Reg.Shape.BOX else 1.0)
			if top > p.y + .3: continue
			v.shadow.position = Vector3(p.x, top + .015 + v.id % 7 * .001, p.z)
			v.shadow.transparency = clampf((p.y - top) / 5.0, 0, 1)
			return
	v.shadow.visible = false

func remove(id: int, clear := true) -> void:
	if list.has(id):
		list[id].node.queue_free()
		if list[id].shadow: list[id].shadow.queue_free()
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
		v.flags = d[i + 6]
		v.t = 0

func hurt(id: int) -> void:
	if list.has(id): list[id].flash = 1.0
func swing(id: int) -> void:
	if list.has(id): list[id].swing = 1.0

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	var far := float(Settings.g("view")) * 16.0 * .75
	_fog = [sky.renderer.mats[0].get_shader_parameter("fog_color"), sky.renderer.mats[0].get_shader_parameter("fog_start"), sky.renderer.mats[0].get_shader_parameter("fog_end")] if sky else []
	for v: View in list.values():
		v.t = minf(1.0, v.t + dt / 0.11)
		v.node.position = v.from.lerp(v.to, v.t)
		var p := v.node.position
		var dist := p.distance_to(eye)
		v.node.visible = not v.fresh and dist < far and not (v.type == "player" and Vector2(p.x - eye.x, p.z - eye.z).length() < .55 and absf(p.y - eye.y) < 2.2)
		if v.shadow: _place_shadow(v, v.node.visible and dist < 28)
		if not v.node.visible: continue
		v.yaw = lerp_angle(v.yaw, v.to_yaw, minf(1, dt * 14))
		v.node.rotation.y = v.yaw
		v.flash = maxf(0, v.flash - dt * 4)
		v.swing = maxf(0, v.swing - dt * 4)
		if v.type == "item":
			var c: Node3D = v.node.get_child(0)
			c.position.y = .3 + sin(Time.get_ticks_msec() * .003 + v.id) * .06
			if c is MeshInstance3D: c.rotation.y = Time.get_ticks_msec() * .0012 + v.id
			continue
		if v.type.ends_with("arrow") and v.from != v.to: v.node.rotation.x = atan2(v.to.y - v.from.y, Vector2(v.to.x - v.from.x, v.to.z - v.from.z).length())
		var moved := Vector2(v.to.x - v.from.x, v.to.z - v.from.z).length() / 0.1
		v.phase += dt * (moved if v.t < 1 else 0.0)
		if dist < 48: animate(v.parts, v.phase, minf(1, moved / 2.0) if v.t < 1 else 0.0, v.pitch, v.swing, int(v.flags) & 4 != 0 and v.type == "player")
		v.st -= dt                       # light and fog change slowly: refresh a few times per second
		if v.flash > 0: v.mat.set_shader_parameter("flash", v.flash)
		if v.st > 0: continue
		v.st = .12
		var l := world.get_light(floori(p.x), clampi(floori(p.y + v.height * .6), 0, 127), floori(p.z))
		var br := maxf(pow((l >> 4) / 15.0, 2) * sky.brightness, pow((l & 15) / 15.0, 2))
		v.mat.set_shader_parameter("light", 1.0 if v.glow else maxf(sky.gamma, .06 + br * .94))
		v.mat.set_shader_parameter("flash", v.flash)
		v.mat.set_shader_parameter("fog_color", _fog[0])
		v.mat.set_shader_parameter("fog_start", _fog[1])
		v.mat.set_shader_parameter("fog_end", _fog[2])

static func animate(parts: Array, phase: float, walk: float, pitch: float, swing_: float, block := false) -> void:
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
			"up": n.position.y = float(n.get_meta("y", n.position.y)) + s * amp
			"y": n.rotation.y = deg_to_rad(s * amp)
			"z": n.rotation.z = deg_to_rad(s * amp)
			_: n.rotation.x = deg_to_rad(s * amp)
		if e[2] == "head": n.rotation.x += pitch * .5
		if e[2] == "arm_a" and swing_ > 0: n.rotation.x += sin(swing_ * PI) * 1.6
		if e[2] == "arm_b" and block: n.rotation.x += 1.2

## Closest entity hit by a ray: [eid, distance] or [].
func pick(from: Vector3, dir: Vector3, max_d: float) -> Array:
	var best := []
	for v: View in list.values():
		if v.type == "item" or v.parts.is_empty() or v.fresh: continue
		var hit: Variant = AABB(v.node.position - Vector3(v.half + .1, 0, v.half + .1), Vector3(v.half * 2 + .2, v.height + .1, v.half * 2 + .2)).intersects_segment(from, from + dir * max_d)
		if hit != null and (best.is_empty() or from.distance_to(hit) < best[1]): best = [v.id, from.distance_to(hit)]
	return best
