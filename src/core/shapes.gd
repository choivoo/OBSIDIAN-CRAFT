class_name Shapes
## Block geometry. A block definition is expanded into numbered states
## (orientation, open/closed, lit, growth stage). State 0 keeps the plain id,
## the others are stored as "id#n". Front of an unrotated model is +z.

const P := 0.0625
const FRONT := [4, 1, 5, 0]                       # face index that is the front for facing 0..3
const FDIR := [Vector3i(0, 0, 1), Vector3i(-1, 0, 0), Vector3i(0, 0, -1), Vector3i(1, 0, 0)]
## Connected shapes: [centre, arm +x, arm -x, arm +z, arm -z] (each arm is a list of boxes)
const CONN := {
	1: [[[.375, 0, .375, .625, 1, .625]], [[.625, .375, .4375, 1, .5625, .5625], [.625, .75, .4375, 1, .9375, .5625]], [[0, .375, .4375, .375, .5625, .5625], [0, .75, .4375, .375, .9375, .5625]],
		[[.4375, .375, .625, .5625, .5625, 1], [.4375, .75, .625, .5625, .9375, 1]], [[.4375, .375, 0, .5625, .5625, .375], [.4375, .75, 0, .5625, .9375, .375]]],
	2: [[[.25, 0, .25, .75, 1, .75]], [[.75, 0, .3125, 1, .875, .6875]], [[0, 0, .3125, .25, .875, .6875]], [[.3125, 0, .75, .6875, .875, 1]], [[.3125, 0, 0, .6875, .875, .25]]],
	3: [[[.4375, 0, .4375, .5625, 1, .5625]], [[.5625, 0, .4375, 1, 1, .5625]], [[0, 0, .4375, .4375, 1, .5625]], [[.4375, 0, .5625, .5625, 1, 1]], [[.4375, 0, 0, .5625, 1, .4375]]]}
const CDIR := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

static func rot(b: Array, f: int) -> Array:
	var o := b.duplicate()
	for i in f & 3:
		o = [1.0 - o[5], o[1], o[0], 1.0 - o[2], o[4], o[3]]
	return o

static func count(d: Dictionary) -> int:
	if d.has("stages"): return int(d.stages)
	var n := 1
	match d.get("shape", "cube"):
		"stairs", "sign", "trapdoor": n = 8
		"slab": n = 3
		"gate": n = 4
		"door": n = 16
		"button", "lever": n = 12
		"plate": n = 2
		"torch": n = 5
		"panel": n = 4
		_:
			match d.get("orient", ""):
				"axis": n = 3
				"facing": n = 4
	return n * 2 if d.has("lit") else n

## Everything state `s` changes compared to the definition.
static func state(d: Dictionary, s: int) -> Dictionary:
	var o := {}
	var tex: Variant = d.get("tex", d.id)
	if d.has("stages"):
		o.tex = "%s_%d" % [tex if tex is String else d.id, s]
		o.shape = d.get("shape", "cross")
		if s < int(d.stages) - 1:
			o.grows = "%s#%d" % [d.id, s + 1]
			o.loot = ""
			o.drop = d.get("seed", "")
		else:
			o.drop = ""
			if d.has("regrow"): o.regrow = "%s#%d" % [d.id, int(d.regrow)]
		o.faces = [o.tex, o.tex, o.tex, o.tex, o.tex, o.tex]
		return o
	if d.has("lit"):
		var half := count(d) / 2
		if s >= half:
			o = d.lit.duplicate()
			if o.has("tex"): tex = o.tex
			o.lit_on = true
			s -= half
	var f := s & 3
	var bx := []
	var up := 0.0
	match d.get("shape", "cube"):
		"stairs":
			if s < 4: bx = [[0, 0, 0, 1, .5, 1], rot([0, .5, 0, 1, 1, .5], f)]
			else: bx = [[0, .5, 0, 1, 1, 1], rot([0, 0, 0, 1, .5, .5], f)]
		"slab":
			if s == 2: o.shape = "cube"; o.count = 2
			else: bx = [[0, 0, 0, 1, .5, 1] if s == 0 else [0, .5, 0, 1, 1, 1]]
		"gate":
			var open := s > 1
			bx = [[0, .3125, .4375, .125, 1, .5625], [.875, .3125, .4375, 1, 1, .5625]]
			if open: bx += [[0, .375, .5625, .125, .5625, 1], [0, .75, .5625, .125, .9375, 1], [.875, .375, .5625, 1, .5625, 1], [.875, .75, .5625, 1, .9375, 1]]
			else: bx += [[.125, .375, .4375, .875, .5625, .5625], [.125, .75, .4375, .875, .9375, .5625], [.4375, .5625, .4375, .5625, .75, .5625]]
			for i in bx.size(): bx[i] = rot(bx[i], s & 1)
			o.solid = not open
		"door":
			bx = [rot([0, 0, 0, 1, 1, .1875], f + (1 if s & 4 else 0))]
			if s & 8 and tex is Dictionary: tex = tex.get("upper", tex.get("side"))
			elif tex is Dictionary: tex = tex.get("side")
		"trapdoor": bx = [[0, 0, 0, 1, .1875, 1] if s < 4 else rot([0, 0, 0, 1, 1, .1875], f)]
		"button", "lever":
			var on := s >= 6
			var a := s % 6
			var h := P if on else P * 2
			if d.shape == "button": bx = [[.3125, 0, .375, .6875, h, .625] if a == 0 else ([.3125, 1 - h, .375, .6875, 1, .625] if a == 1 else rot([.3125, .375, 0, .6875, .625, h], a - 2))]
			else:
				var k := .1875 if on else 0.0
				if a < 2:
					bx = [[.3125, 0, .25, .6875, .1875, .75], [.4375, .1875, .25 + k * 2, .5625, .6875, .375 + k * 2]]
					if a == 1: for i in 2: bx[i] = [bx[i][0], 1 - bx[i][4], bx[i][2], bx[i][3], 1 - bx[i][1], bx[i][5]]
				else: bx = [rot([.3125, .25, 0, .6875, .75, .1875], a - 2), rot([.4375, .25 + k * 2, .1875, .5625, .375 + k * 2, .6875], a - 2)]
			o.solid = false
			o.attach = a
		"plate":
			bx = [[P, 0, P, 1 - P, P * (1 if s == 0 else .5), 1 - P]]
			o.solid = false
		"torch":
			var tb: Array = d.get("boxes", [[.4375, 0, .4375, .5625, .625, .5625]])[0]
			if s == 0: bx = [tb]
			else:
				var fd: Vector3i = FDIR[s - 1]
				var off := Vector3(-fd.x * (tb[2] - .02), .1875, -fd.z * (tb[2] - .02))
				bx = [[tb[0] + off.x, tb[1] + off.y, tb[2] + off.z, tb[3] + off.x, tb[4] + off.y, tb[5] + off.z, off.x, off.y, off.z]]
				o.attach = s + 1
			o.solid = false
		"panel":
			bx = [rot(d.get("boxes", [[0, 0, 0, 1, 1, P]])[0], f)]
			o.attach = f + 2
			o.solid = d.get("solid", false)
		"sign":
			if s < 4: bx = [rot([0, .5, .4375, 1, 1, .5625], f), [.4375, 0, .4375, .5625, .5, .5625]]
			else: bx = [rot([0, .25, 0, 1, .75, .125], f)]; o.attach = f + 2
			o.solid = false
		"fence", "wall", "pane":
			o.conn = {"fence": 1, "wall": 2, "pane": 3}[d.shape]
			bx = CONN[o.conn][0] + ([] if o.conn == 2 else CONN[o.conn][1] + CONN[o.conn][2])
		"box": bx = d.get("boxes", [d.get("box", [0, 0, 0, 1, 1, 1])])
		"flat": bx = [[0, 0, 0, 1, float(d.get("height", P)), 1]]; o.solid = d.get("solid", false)
	if d.get("shape", "cube") == "box" and d.get("orient", "") == "facing":
		bx = bx.map(func(b: Array) -> Array: return rot(b, f))
	if not bx.is_empty():
		o.shape = "box"
		o.model = bx
		if d.shape != "box" or d.has("boxes"):
			var lo := Vector3.ONE
			var hi := Vector3.ZERO
			for b: Array in bx:
				lo = lo.min(Vector3(b[0], b[1], b[2]))
				hi = hi.max(Vector3(b[3], b[4], b[5]))
			o.box = [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z]
	# --- face textures
	var side: String = tex if tex is String else tex.get("side", "missing")
	var top: String = tex if tex is String else tex.get("top", side)
	var bot: String = tex if tex is String else tex.get("bottom", top)
	var faces := [side, side, top, bot, side, side]
	if d.get("orient", "") == "axis" and s > 0:
		var r := side + "~r"
		faces = [top, bot, r, r, r, r] if s == 1 else [r, r, side, side, top, bot]
	elif tex is Dictionary and tex.has("front"): faces[FRONT[f if d.get("orient", "") == "facing" else 0]] = tex.front
	o.faces = faces
	return o

## State index after turning the block `k` quarter turns (0 -> 1 = front +z -> front -x).
static func rotate(d: Dictionary, s: int, k: int) -> int:
	if k & 3 == 0 or d.has("stages"): return s
	var base := 0
	if d.has("lit"):
		var half := count(d) / 2
		if s >= half: base = half; s -= half
	match d.get("shape", "cube"):
		"stairs", "door", "trapdoor", "panel", "sign": s = (s & ~3) | ((s + k) & 3)
		"gate": s ^= k & 1
		"torch": if s > 0: s = 1 + ((s - 1 + k) & 3)
		"button", "lever":
			var a := s % 6
			if a > 1: s = s - a + 2 + ((a - 2 + k) & 3)
		_:
			match d.get("orient", ""):
				"axis": if s > 0 and k & 1: s = 3 - s
				"facing": s = (s + k) & 3
	return base + s
