class_name Inv
## Inventory helpers. A slot is null or {"id", "n", "d": wear, "e"?: {engraving: level}, "nm"?: custom name}.

const MAIN := 36
static func make(id: String, n := 1) -> Dictionary: return {"id": id, "n": n, "d": 0}
static func empty(size: int) -> Array:
	var a := []
	a.resize(size)
	return a
static func cap(id: String) -> int: return maxi(1, int(Reg.item(id).get("stack", 64)))
static func same(a: Variant, b: Variant) -> bool:
	return a != null and b != null and a.id == b.id and a.get("d", 0) == b.get("d", 0) and a.get("e") == b.get("e") and a.get("nm") == b.get("nm")
## Copy of a stack with another amount (keeps wear, engravings and names).
static func part(st: Dictionary, n: int) -> Dictionary:
	var o := st.duplicate(true)
	o.n = n
	if not o.has("d"): o.d = 0
	return o
static func eng(st: Variant, k: String) -> int: return int(st.e.get(k, 0)) if st != null and st.has("e") else 0

## Adds a stack; returns how many did not fit.
static func add(slots: Array, st: Dictionary, from := 0, to := -1) -> int:
	if to < 0: to = slots.size()
	var left: int = st.n
	var c := cap(st.id)
	for pass_ in 2:
		for i in range(from, to):
			if left <= 0: return 0
			if pass_ == 0 and same(slots[i], st) and slots[i].n < c:
				var k := mini(left, c - slots[i].n)
				slots[i].n += k
				left -= k
			elif pass_ == 1 and slots[i] == null:
				var k2 := mini(left, c)
				slots[i] = part(st, k2)
				left -= k2
	return left

static func count(slots: Array, ingredient: String) -> int:
	var n := 0
	for s: Variant in slots:
		if s != null and Reg.matches(ingredient, s.id): n += s.n
	return n
static func take(slots: Array, ingredient: String, n: int) -> Array:
	var got := []
	for i in slots.size():
		if n <= 0: break
		if slots[i] != null and Reg.matches(ingredient, slots[i].id):
			var k := mini(n, slots[i].n)
			got.append([slots[i].id, k])
			slots[i].n -= k
			n -= k
			if slots[i].n <= 0: slots[i] = null
	return got

## Buckets survive crafting and smelting.
static func container_of(id: String) -> String:
	if id in ["water_bucket", "lava_bucket"] or Reg.item(id).get("leaves", "") == "bucket": return "bucket"
	return ""

## How many times a recipe can be made. Handles overlapping tag/item ingredients by simulation.
static func craftable(slots: Array, r: Dictionary, limit := 64) -> int:
	var best := limit
	for k: String in r["in"]: best = mini(best, count(slots, k) / int(r["in"][k]))
	if best > 0 and r["in"].size() > 1:
		var sim := slots.duplicate(true)
		for i in best:
			for k: String in r["in"]:
				if count(sim, k) < int(r["in"][k]): return i
				take(sim, k, int(r["in"][k]))
	return best

static func sort(slots: Array, from: int, to: int) -> void:
	var all := []
	for i in range(from, to):
		if slots[i] != null: all.append(slots[i])
		slots[i] = null
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := Reg.item_order.find(a.id)
		var y := Reg.item_order.find(b.id)
		return x < y or x == y and a.n > b.n)
	for s: Dictionary in all: add(slots, s, from, to)

static func clean(s: Variant) -> Variant:
	if not (s is Dictionary and s.get("id") is String and s.get("n") is int and s.n > 0): return null
	var o := {"id": s.id, "n": mini(s.n, 64), "d": int(s.get("d", 0))}
	if s.get("e") is Dictionary:
		var e := {}
		for k: Variant in s.e: if Reg.engravings.has(k): e[k] = clampi(int(s.e[k]), 1, int(Reg.engravings[k].max))
		if not e.is_empty(): o.e = e
	if s.get("nm") is String and s.nm != "": o.nm = s.nm.left(24)
	return o
static func sanitize(slots: Variant, size: int) -> Array:
	var out := empty(size)
	if not slots is Array: return out
	for i in mini(size, slots.size()): out[i] = clean(slots[i])
	return out
