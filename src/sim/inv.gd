class_name Inv
## Inventory helpers. A slot is null or {"id": String, "n": int, "d": int (wear)}.

const MAIN := 36
static func make(id: String, n := 1) -> Dictionary: return {"id": id, "n": n, "d": 0}
static func empty(size: int) -> Array:
	var a := []
	a.resize(size)
	return a
static func cap(id: String) -> int: return maxi(1, int(Reg.item(id).get("stack", 64)))
static func same(a: Variant, b: Variant) -> bool: return a != null and b != null and a.id == b.id and a.d == b.d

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
				slots[i] = {"id": st.id, "n": k2, "d": st.get("d", 0)}
				left -= k2
	return left

static func count(slots: Array, ingredient: String) -> int:
	var n := 0
	for s: Variant in slots:
		if s != null and Reg.matches(ingredient, s.id): n += s.n
	return n
static func take(slots: Array, ingredient: String, n: int) -> void:
	for i in slots.size():
		if n <= 0: return
		if slots[i] != null and Reg.matches(ingredient, slots[i].id):
			var k := mini(n, slots[i].n)
			slots[i].n -= k
			n -= k
			if slots[i].n <= 0: slots[i] = null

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

static func sanitize(slots: Variant, size: int) -> Array:
	var out := empty(size)
	if not slots is Array: return out
	for i in mini(size, slots.size()):
		var s: Variant = slots[i]
		if s is Dictionary and s.get("id") is String and s.get("n") is int and s.n > 0:
			out[i] = {"id": s.id, "n": mini(s.n, 64), "d": int(s.get("d", 0))}
	return out
