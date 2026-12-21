class_name Lighting
## Thread-safe light computation on raw arrays (static, no shared state).

## Stage 1: sunlight columns + emitters, flood-filled inside one chunk.
static func compute(blocks: PackedInt32Array, max_y: int, opacity: PackedByteArray, emit: PackedByteArray) -> PackedByteArray:
	var light := PackedByteArray()
	light.resize(Chunk.SIZE)
	light.fill(0xF0)
	var top := PackedInt32Array()
	top.resize(256)
	var sky_q := PackedInt32Array()
	var blk_q := PackedInt32Array()
	for c in 256:
		var y := max_y
		var i := (y << 8) | c
		while y >= 0 and opacity[blocks[i]] == 0:
			var e := emit[blocks[i]]
			if e > 0:
				light[i] = 0xF0 | e
				blk_q.append(i)
			y -= 1
			i -= 256
		top[c] = y
		while i >= 0:
			var e2 := emit[blocks[i]]
			light[i] = e2
			if e2 > 1: blk_q.append(i)
			i -= 256
	for c in 256:
		var t := top[c]
		var x := c & 15
		var z := c >> 4
		if t < Chunk.H - 1:                       # directly lit cell above the first blocker feeds downward
			sky_q.append(((t + 1) << 8) | c)
		for d in 4:                               # sunlit cells beside a deeper shaded column
			var nx := x + (1 if d == 0 else (-1 if d == 1 else 0))
			var nz := z + (1 if d == 2 else (-1 if d == 3 else 0))
			if nx < 0 or nz < 0 or nx > 15 or nz > 15: continue
			var nt := top[(nz << 4) | nx]
			for y in range(t + 2, mini(nt, Chunk.H - 1) + 1): sky_q.append((y << 8) | c)
	flood(blocks, light, opacity, sky_q, true)
	flood(blocks, light, opacity, blk_q, false)
	return light

static func flood(blocks: PackedInt32Array, light: PackedByteArray, opacity: PackedByteArray, q: PackedInt32Array, sky: bool) -> void:
	var head := 0
	var shift := 4 if sky else 0
	var keep := 0x0F if sky else 0xF0
	while head < q.size():
		var i := q[head]
		head += 1
		var l := (light[i] >> shift) & 15
		if l < 2: continue
		var x := i & 15
		var z := (i >> 4) & 15
		for d in 6:
			var j: int
			match d:
				0:
					if x == 15: continue
					j = i + 1
				1:
					if x == 0: continue
					j = i - 1
				2:
					if z == 15: continue
					j = i + 16
				3:
					if z == 0: continue
					j = i - 16
				4:
					j = i + 256
					if j >= Chunk.SIZE: continue
				_:
					j = i - 256
					if j < 0: continue
			var o := opacity[blocks[j]]
			if o >= 15: continue
			var nl := l - maxi(1, o)
			if d == 5 and sky and l == 15 and o == 0: nl = 15
			if nl > ((light[j] >> shift) & 15):
				light[j] = (light[j] & keep) | (nl << shift)
				q.append(j)

## Stage 2: pull light in from the four side neighbours, then flood again.
static func merge(blocks: PackedInt32Array, light: PackedByteArray, max_y: int, nb: Array, opacity: PackedByteArray) -> void:
	var sq := PackedInt32Array()
	var bq := PackedInt32Array()
	for d in 4:
		var nl: PackedByteArray = nb[d]
		if nl.is_empty(): continue
		for y in max_y + 1:
			var base := y << 8
			for k in 16:
				var i: int
				var j: int
				match d:
					0: i = base | (k << 4) | 15; j = base | (k << 4)
					1: i = base | (k << 4); j = base | (k << 4) | 15
					2: i = base | 240 | k; j = base | k
					_: i = base | k; j = base | 240 | k
				var v := nl[j]
				if v == 0: continue
				var o := opacity[blocks[i]]
				if o >= 15: continue
				o = maxi(o, 1)
				var c := light[i]
				var s := (v >> 4) - o
				var b := (v & 15) - o
				if s > (c >> 4):
					c = (c & 15) | (s << 4)
					light[i] = c
					sq.append(i)
				if b > (c & 15):
					light[i] = (c & 0xF0) | b
					bq.append(i)
	flood(blocks, light, opacity, sq, true)
	flood(blocks, light, opacity, bq, false)
