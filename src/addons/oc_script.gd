class_name OCScript
extends RefCounted
## "OCScript": a tiny sandboxed language for add-ons. It is interpreted here and
## can only call functions from the `api` table handed in by the host - there is
## no path from a script to GDScript, the file system, the OS or the network.
##
##   on block_break(e) {
##     if e.block == "stone" and random(1, 10) == 1 { give(e.player, "coal", 1) }
##   }
## Statements: let, assignment, if/else, while, for x in list, return, fn, on.

const MAX_STEPS := 20000
const MAX_DEPTH := 32
const MAX_STR := 4096
const MAX_LIST := 2000

var error := ""
var handlers := {}                       # event -> [ [param, body] ]
var functions := {}                      # name -> [params, body]
var globals := {}
var api := {}                            # name -> Callable(args: Array) -> Variant
var _toks: Array = []
var _p := 0
var _steps := 0
var _depth := 0
var _ret: Variant = null

func compile(src: String) -> bool:
	error = ""
	_toks = _lex(src)
	_p = 0
	while error == "" and _peek()[0] != "eof":
		var t := _peek()
		if t[1] == "on" or t[1] == "fn":
			_p += 1
			var name: String = _next()[1]
			var ps := []
			_expect("(")
			while error == "" and _peek()[1] != ")":
				ps.append(_next()[1])
				if _peek()[1] == ",": _p += 1
			_expect(")")
			var body := _block()
			if t[1] == "fn": functions[name] = [ps, body]
			else:
				if not handlers.has(name): handlers[name] = []
				handlers[name].append([ps[0] if ps.size() > 0 else "e", body])
		elif t[1] == "let":
			_p += 1
			var n: String = _next()[1]
			_expect("=")
			globals[n] = ["lazy", _expr()]
		else: _fail("최상위에는 on, fn, let 만 올 수 있습니다: '%s'" % t[1], t[2])
	if error == "":
		_steps = 0
		for g: String in globals: globals[g] = _eval(globals[g][1], [{}])
	return error == ""

func fire(event: String, arg: Dictionary) -> void:
	for h: Array in handlers.get(event, []):
		_steps = 0
		_depth = 0
		error = ""
		_exec(h[1], [{h[0]: arg}])
		if error != "": return

# ------------------------------------------------------------------ lexer
func _lex(s: String) -> Array:
	var out := []
	var i := 0
	var line := 1
	while i < s.length():
		var c := s[i]
		if c == "\n": line += 1; i += 1; continue
		if c in [" ", "\t", "\r", ";"]: i += 1; continue
		if c == "#" or s.substr(i, 2) == "//":
			while i < s.length() and s[i] != "\n": i += 1
			continue
		if c == "\"":
			var j := i + 1
			var b := ""
			while j < s.length() and s[j] != "\"":
				if s[j] == "\\" and j + 1 < s.length():
					j += 1
					b += "\n" if s[j] == "n" else s[j]
				else: b += s[j]
				j += 1
			if j >= s.length(): _fail("닫히지 않은 문자열", line)
			out.append(["str", b, line])
			i = j + 1
			continue
		if c >= "0" and c <= "9":
			var j := i
			while j < s.length() and ((s[j] >= "0" and s[j] <= "9") or s[j] == "."): j += 1
			out.append(["num", s.substr(i, j - i), line])
			i = j
			continue
		if c.is_valid_identifier():
			var j := i
			while j < s.length() and (s[j].is_valid_identifier() or (s[j] >= "0" and s[j] <= "9")): j += 1
			out.append(["id", s.substr(i, j - i), line])
			i = j
			continue
		var two := s.substr(i, 2)
		if two in ["==", "!=", "<=", ">="]: out.append(["op", two, line]); i += 2; continue
		if c in "+-*/%<>=(){}[],.:": out.append(["op", c, line]); i += 1; continue
		_fail("알 수 없는 문자 '%s'" % c, line)
		break
	out.append(["eof", "", line])
	return out

func _fail(m: String, line: int) -> void:
	if error == "": error = "%d행: %s" % [line, m]
func _peek() -> Array: return _toks[mini(_p, _toks.size() - 1)]
func _next() -> Array:
	var t := _peek()
	_p += 1
	return t
func _expect(v: String) -> void:
	var t := _next()
	if t[1] != v or t[0] == "str": _fail("'%s' 이(가) 필요한 위치에 '%s'" % [v, t[1]], t[2])
func _is(v: String) -> bool: return _peek()[1] == v and _peek()[0] != "str"

# ------------------------------------------------------------------ parser -> nested arrays
func _block() -> Array:
	_expect("{")
	var out := []
	while error == "" and not _is("}"):
		if _peek()[0] == "eof": _fail("'}' 누락", _peek()[2]); break
		out.append(_stmt())
	_p += 1
	return out

func _stmt() -> Array:
	var t := _peek()
	match t[1] if t[0] == "id" else "":
		"let":
			_p += 1
			var n: String = _next()[1]
			_expect("=")
			return ["let", n, _expr()]
		"if":
			_p += 1
			var c := _expr()
			var a := _block()
			var b := []
			if _is("else"):
				_p += 1
				b = [_stmt()] if _is("if") else _block()
			return ["if", c, a, b]
		"while":
			_p += 1
			var c2 := _expr()
			return ["while", c2, _block()]
		"for":
			_p += 1
			var v: String = _next()[1]
			_expect("in")
			var l := _expr()
			return ["for", v, l, _block()]
		"return":
			_p += 1
			return ["return", ["lit", null] if _is("}") else _expr()]
	var e := _expr()
	if _is("="):
		_p += 1
		return ["set", e, _expr()]
	return ["expr", e]

const PREC := {"or": 1, "and": 2, "==": 3, "!=": 3, "<": 4, ">": 4, "<=": 4, ">=": 4, "+": 5, "-": 5, "*": 6, "/": 6, "%": 6}
func _expr(min_p := 1) -> Array:
	_depth += 1
	if _depth > 200: _fail("식이 너무 복잡합니다", _peek()[2])
	var l := _unary()
	while error == "" and _peek()[0] != "str" and PREC.has(_peek()[1]) and PREC[_peek()[1]] >= min_p:
		var op: String = _next()[1]
		l = ["bin", op, l, _expr(PREC[op] + 1)]
	_depth -= 1
	return l
func _unary() -> Array:
	if error != "": return ["lit", null]
	if _is("-"): _p += 1; return ["neg", _unary()]
	if _is("not"): _p += 1; return ["not", _unary()]
	var t := _next()
	var e: Array
	match t[0]:
		"num": e = ["lit", float(t[1]) if "." in t[1] else int(t[1])]
		"str": e = ["lit", t[1]]
		"id":
			if t[1] in ["true", "false", "null"]: e = ["lit", {"true": true, "false": false, "null": null}[t[1]]]
			elif _is("("): e = ["call", t[1], _args(")")]
			else: e = ["var", t[1]]
		_:
			if t[1] == "(":
				e = _expr()
				_expect(")")
			elif t[1] == "[":
				_p -= 1
				e = ["list", _args("]")]
			else:
				_fail("예상하지 못한 '%s'" % t[1], t[2])
				return ["lit", null]
	while error == "" and (_is(".") or _is("[")):
		if _next()[1] == ".": e = ["get", e, ["lit", _next()[1]]]
		else:
			e = ["get", e, _expr()]
			_expect("]")
	return e
func _args(close: String) -> Array:
	_p += 1
	var a := []
	while error == "" and not _is(close):
		a.append(_expr())
		if _is(","): _p += 1
		elif not _is(close): _fail("',' 또는 '%s' 필요" % close, _peek()[2])
	_p += 1
	return a

# ------------------------------------------------------------------ interpreter
func _tick() -> bool:
	_steps += 1
	if _steps > MAX_STEPS and error == "": error = "실행 한도 초과 (무한 반복?)"
	return error == ""

## Returns true when a `return` was executed.
func _exec(body: Array, sc: Array) -> bool:
	for s: Array in body:
		if not _tick(): return true
		match s[0]:
			"let": sc[-1][s[1]] = _eval(s[2], sc)
			"expr": _eval(s[1], sc)
			"return":
				_ret = _eval(s[1], sc)
				return true
			"if":
				if _exec(s[2] if _truthy(_eval(s[1], sc)) else s[3], sc + [{}]): return true
			"while":
				while _tick() and _truthy(_eval(s[1], sc)):
					if _exec(s[2], sc + [{}]): return true
			"for":
				var l: Variant = _eval(s[2], sc)
				if not l is Array: error = "for 는 목록만 순회할 수 있습니다"; return true
				for v: Variant in l:
					if not _tick() or _exec(s[3], sc + [{s[1]: v}]): return true
			"set":
				var v2: Variant = _eval(s[2], sc)
				var t: Array = s[1]
				if t[0] == "var":
					var done := false
					for i in range(sc.size() - 1, -1, -1):
						if sc[i].has(t[1]): sc[i][t[1]] = v2; done = true; break
					if not done:
						if globals.has(t[1]): globals[t[1]] = v2
						else: error = "선언되지 않은 변수 '%s'" % t[1]
				elif t[0] == "get":
					var o: Variant = _eval(t[1], sc)
					var k: Variant = _eval(t[2], sc)
					if o is Array and k is int and k >= 0 and k < o.size(): o[k] = v2
					else: error = "대입할 수 없는 대상입니다"
				else: error = "대입할 수 없는 대상입니다"
		if error != "": return true
	return false

func _truthy(v: Variant) -> bool: return v != null and v and true
func _num(v: Variant) -> bool: return v is int or v is float

func _eval(e: Array, sc: Array) -> Variant:
	if not _tick(): return null
	match e[0]:
		"lit": return e[1]
		"var":
			for i in range(sc.size() - 1, -1, -1):
				if sc[i].has(e[1]): return sc[i][e[1]]
			if globals.has(e[1]): return globals[e[1]]
			error = "알 수 없는 변수 '%s'" % e[1]
			return null
		"list":
			var out := []
			for x: Array in e[1]: out.append(_eval(x, sc))
			return out
		"neg":
			var n: Variant = _eval(e[1], sc)
			return -n if _num(n) else null
		"not": return not _truthy(_eval(e[1], sc))
		"get":
			var o: Variant = _eval(e[1], sc)
			var k: Variant = _eval(e[2], sc)
			if o is Dictionary: return o.get(k)
			if o is Array and k is int and k >= 0 and k < o.size(): return o[k]
			return null
		"bin": return _bin(e, sc)
		"call":
			var args := []
			for x: Array in e[2]: args.append(_eval(x, sc))
			if error != "": return null
			match e[1]:
				"len": return args[0].size() if args.size() == 1 and (args[0] is Array) else (args[0].length() if args.size() == 1 and args[0] is String else 0)
				"str": return str(args[0]).left(MAX_STR) if args.size() > 0 else ""
				"int": return int(args[0]) if args.size() > 0 and (_num(args[0]) or args[0] is String) else 0
				"random": return randi_range(int(args[0]), int(args[1])) if args.size() == 2 and _num(args[0]) and _num(args[1]) else randf()
				"push":
					if args.size() == 2 and args[0] is Array and args[0].size() < MAX_LIST: args[0].append(args[1])
					return null
			if functions.has(e[1]):
				if _depth >= MAX_DEPTH: error = "함수 호출이 너무 깊습니다"; return null
				var f: Array = functions[e[1]]
				var loc := {}
				for i in f[0].size(): loc[f[0][i]] = args[i] if i < args.size() else null
				_depth += 1
				_ret = null
				_exec(f[1], [loc])
				_depth -= 1
				var r: Variant = _ret
				_ret = null
				return r
			if api.has(e[1]):
				_steps += 20
				return api[e[1]].call(args)
			error = "알 수 없는 함수 '%s'" % e[1]
	return null

func _bin(e: Array, sc: Array) -> Variant:
	var op: String = e[1]
	var a: Variant = _eval(e[2], sc)
	if op == "and": return _truthy(a) and _truthy(_eval(e[3], sc))
	if op == "or": return _truthy(a) or _truthy(_eval(e[3], sc))
	var b: Variant = _eval(e[3], sc)
	var nums := _num(a) and _num(b)
	match op:
		"==": return a == b if nums or typeof(a) == typeof(b) else false
		"!=": return a != b if nums or typeof(a) == typeof(b) else true
		"+":
			if nums: return a + b
			if a is String or b is String:
				var s := str(a) + str(b)
				if s.length() > MAX_STR: error = "문자열이 너무 깁니다"
				return s.left(MAX_STR)
	if not nums:
		error = "'%s' 연산은 숫자에만 쓸 수 있습니다" % op
		return null
	match op:
		"-": return a - b
		"*": return a * b
		"/": return float(a) / b if b != 0 else 0
		"%": return int(a) % int(b) if int(b) != 0 else 0
		"<": return a < b
		">": return a > b
		"<=": return a <= b
		">=": return a >= b
	return null
