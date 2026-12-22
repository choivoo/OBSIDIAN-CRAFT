-- 모든 생물/알 모형을 기본 파트로 조립한다 (외부 에셋 불필요).
-- 모형의 정면은 -Z, 원점은 바닥 중앙이며 PrimaryPart "Pivot"이 그 위치에 있다.
local Models = {}
local WHITE, INK = Color3.fromRGB(255, 255, 255), Color3.fromRGB(38, 34, 58)

local function begin(name: string, s: number)
	local model = Instance.new("Model")
	model.Name = name
	local ctx = { model = model, s = s }
	local pivot = Instance.new("Part")
	pivot.Name = "Pivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.Transparency = 1
	pivot.Anchored, pivot.CanCollide, pivot.CanQuery, pivot.CanTouch = true, false, false, false
	pivot.CFrame = CFrame.new()
	pivot.Parent = model
	model.PrimaryPart = pivot
	return ctx
end

local function add(ctx, shape: string, x, y, z, w, h, d, color: Color3, opt)
	opt = opt or {}
	local part = Instance.new(shape == "wedge" and "WedgePart" or "Part")
	part.Name = opt.name or shape
	part.Size = Vector3.new(w, h, d) * ctx.s
	local cf = CFrame.new(Vector3.new(x, y, z) * ctx.s)
	if opt.rot then
		cf = cf * CFrame.Angles(math.rad(opt.rot[1]), math.rad(opt.rot[2]), math.rad(opt.rot[3]))
	end
	part.CFrame = cf
	part.Color = color
	part.Material = opt.mat or Enum.Material.SmoothPlastic
	part.Transparency = opt.tr or 0
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Massless = true
	if shape == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	elseif shape == "cyl" then
		(part :: Part).Shape = Enum.PartType.Cylinder -- 축은 X
	end
	part.Parent = ctx.model
	return part
end

local function both(f)
	f(-1)
	f(1)
end

local function eyes(ctx, x, y, z, r)
	both(function(k)
		add(ctx, "ball", k * x, y, z, r, r * 1.25, r * 0.6, INK)
		add(ctx, "ball", k * x + r * 0.18, y + r * 0.3, z - r * 0.28, r * 0.36, r * 0.36, r * 0.2, WHITE)
	end)
end

local EARS = {}
function EARS.round(c, q, x, y, z)
	both(function(k) add(c, "ball", k * x, y + 0.15, z, 0.7, 0.7, 0.3, q.a); add(c, "ball", k * x, y + 0.12, z - 0.12, 0.4, 0.4, 0.2, q.c) end)
end
function EARS.point(c, q, x, y, z)
	both(function(k) add(c, "wedge", k * x, y + 0.25, z, 0.3, 0.8, 0.5, q.a, { rot = { 0, k * 90, 0 } }) end)
end
function EARS.long(c, q, x, y, z)
	both(function(k) add(c, "ball", k * x, y + 0.7, z, 0.45, 1.7, 0.3, q.a, { rot = { 0, 0, -k * 12 } }); add(c, "ball", k * x, y + 0.7, z - 0.1, 0.22, 1.2, 0.2, q.c, { rot = { 0, 0, -k * 12 } }) end)
end
function EARS.leaf(c, q, x, y, z)
	both(function(k) add(c, "ball", k * (x + 0.15), y + 0.35, z, 0.42, 1.2, 0.14, q.c, { rot = { 0, 0, -k * 38 } }) end)
end
function EARS.fin(c, q, x, y, z)
	both(function(k) add(c, "wedge", k * (x + 0.35), y - 0.15, z, 0.12, 0.8, 0.8, q.c, { rot = { 0, 0, -k * 50 }, tr = 0.15 }) end)
end
function EARS.horn(c, q, x, y, z)
	both(function(k)
		add(c, "cyl", k * x, y + 0.35, z, 0.9, 0.2, 0.2, q.c, { rot = { 0, 0, 90 - k * 18 } })
		add(c, "cyl", k * (x + 0.28), y + 0.7, z, 0.55, 0.16, 0.16, q.c, { rot = { 0, 0, 90 - k * 55 } })
	end)
end

local TAILS = {}
function TAILS.ball(c, q, y, z) add(c, "ball", 0, y, z + 0.3, 0.85, 0.85, 0.85, q.b) end
function TAILS.long(c, q, y, z)
	for i = 0, 3 do add(c, "ball", 0, y + i * i * 0.1, z + 0.15 + i * 0.36, 0.42 - i * 0.05, 0.42 - i * 0.05, 0.6, i == 3 and q.c or q.a) end
end
function TAILS.fan(c, q, y, z)
	for i = -1, 1 do add(c, "ball", i * 0.42, y + 0.35 - math.abs(i) * 0.15, z + 0.4, 0.42, 1.2, 0.16, i == 0 and q.c or q.b, { rot = { 35, 0, -i * 32 } }) end
end

local EXTRA = {}
function EXTRA.leaf(c, q, t) add(c, "ball", 0, t + 0.3, 0, 0.5, 0.12, 0.95, q.c, { rot = { 25, 20, 0 } }) end
function EXTRA.cup(c, q, t)
	add(c, "cyl", 0, t + 0.35, 0, 0.65, 0.95, 0.95, q.c, { rot = { 0, 0, 90 } })
	add(c, "cyl", 0, t + 0.66, 0, 0.06, 0.78, 0.78, Color3.fromRGB(176, 110, 60), { rot = { 0, 0, 90 } })
	add(c, "ball", 0.58, t + 0.35, 0, 0.3, 0.42, 0.12, q.c)
end
function EXTRA.cap(c, q, t)
	add(c, "ball", 0, t + 0.12, 0, 2, 1, 2, q.c)
	for i = 0, 4 do local a = i * 1.257; add(c, "ball", math.cos(a) * 0.62, t + 0.42, math.sin(a) * 0.62, 0.34, 0.2, 0.34, WHITE) end
end
function EXTRA.bubble(c, q, t) for i = 0, 2 do add(c, "ball", 0.7 - i * 0.55, t + 0.5 + i * 0.35, 0.2 * i, 0.55 - i * 0.12, 0.55 - i * 0.12, 0.55 - i * 0.12, Color3.fromRGB(205, 245, 255), { mat = Enum.Material.Glass, tr = 0.4 }) end end
function EXTRA.crystal(c, q, t) for i = -1, 1 do add(c, "wedge", i * 0.34, t + 0.35 - math.abs(i) * 0.12, 0.1, 0.26, 1 - math.abs(i) * 0.3, 0.32, q.c, { rot = { 0, 90, -i * 22 }, mat = Enum.Material.Glass, tr = 0.15 }) end end
function EXTRA.gear(c, q, t)
	add(c, "cyl", 0, t + 0.5, 0.25, 0.2, 0.9, 0.9, q.c, { mat = Enum.Material.Metal })
	for i = 0, 3 do add(c, "block", 0, t + 0.5, 0.25, 0.18, 1.2, 0.22, q.c, { rot = { i * 45, 0, 0 }, mat = Enum.Material.Metal }) end
end
function EXTRA.cloud(c, q, t) for i = -1, 1 do add(c, "ball", i * 0.45, t + 0.12 + (i == 0 and 0.18 or 0), 0.05, 0.85, 0.7, 0.8, q.b) end end
function EXTRA.book(c, q, t)
	add(c, "block", 0, t + 0.2, 0, 1.2, 0.3, 0.9, q.c, { rot = { 0, 14, 0 } })
	add(c, "block", 0.05, t + 0.2, 0, 1.18, 0.2, 0.82, Color3.fromRGB(247, 236, 205), { rot = { 0, 14, 0 } })
	add(c, "block", 0, t + 0.45, 0, 1, 0.2, 0.8, q.a, { rot = { 0, -12, 0 } })
end
function EXTRA.lamp(c, q, t)
	add(c, "cyl", 0, t + 0.45, -0.3, 0.8, 0.1, 0.1, INK, { rot = { 0, 0, 90 } })
	add(c, "ball", 0, t + 0.95, -0.45, 0.45, 0.45, 0.45, q.c, { mat = Enum.Material.Neon })
end
function EXTRA.sail(c, q, t)
	add(c, "cyl", 0, t + 0.7, 0.2, 1.7, 0.12, 0.12, Color3.fromRGB(120, 80, 60), { rot = { 0, 0, 90 } })
	add(c, "wedge", 0, t + 0.85, 0.72, 0.08, 1.1, 0.9, q.c, { rot = { 0, 180, 0 } })
end
function EXTRA.star(c, q, t)
	for i = 0, 2 do add(c, "block", 0, t + 0.65, 0, 0.7, 0.22, 0.14, q.c, { rot = { 0, 0, i * 60 }, mat = Enum.Material.Neon }) end
	both(function(k) add(c, "ball", k * 0.75, t + 0.3, 0.1, 0.18, 0.18, 0.18, q.c, { mat = Enum.Material.Neon }) end)
end

local BODY = {}
function BODY.round(c, q)
	add(c, "ball", 0, 1.35, 0, 2.4, 2.3, 2.2, q.a)
	add(c, "ball", 0, 1.1, -0.35, 1.7, 1.5, 1.65, q.b)
	both(function(k)
		add(c, "ball", k * 0.6, 0.2, -0.25, 0.7, 0.4, 0.9, q.c)
		add(c, "ball", k * 1.15, 1.2, -0.2, 0.4, 0.8, 0.5, q.a, { rot = { 0, 0, k * 25 } })
		add(c, "ball", k * 0.72, 1.35, -0.93, 0.34, 0.2, 0.14, Color3.fromRGB(255, 150, 160))
	end)
	eyes(c, 0.42, 1.7, -1.0, 0.32)
	return 0.62, 2.3, 0, 1.0, 1.0, 2.35
end
function BODY.long(c, q)
	add(c, "ball", 0, 1.25, 0.45, 1.6, 1.5, 2.6, q.a)
	add(c, "ball", 0, 1.0, 0.4, 1.3, 1.2, 2.2, q.b)
	add(c, "ball", 0, 1.95, -0.95, 1.6, 1.45, 1.45, q.a)
	add(c, "ball", 0, 1.68, -1.5, 0.85, 0.6, 0.7, q.b)
	add(c, "ball", 0, 1.83, -1.84, 0.28, 0.2, 0.18, INK)
	both(function(k)
		add(c, "cyl", k * 0.5, 0.45, -0.35, 0.9, 0.48, 0.48, q.a, { rot = { 0, 0, 90 } })
		add(c, "cyl", k * 0.5, 0.45, 1.2, 0.9, 0.48, 0.48, q.a, { rot = { 0, 0, 90 } })
		add(c, "ball", k * 0.5, 0.12, -0.42, 0.55, 0.26, 0.65, q.c)
		add(c, "ball", k * 0.5, 0.12, 1.13, 0.55, 0.26, 0.65, q.c)
	end)
	eyes(c, 0.42, 2.12, -1.53, 0.27)
	return 0.5, 2.55, -0.85, 1.35, 1.6, 2.55
end
function BODY.bird(c, q)
	add(c, "ball", 0, 1.35, 0.1, 1.8, 2.1, 1.8, q.a)
	add(c, "ball", 0, 1.15, -0.25, 1.3, 1.5, 1.35, q.b)
	add(c, "ball", 0, 2.45, -0.15, 1.45, 1.35, 1.4, q.a)
	add(c, "wedge", 0, 2.3, -0.98, 0.34, 0.3, 0.6, q.c, { rot = { 0, 0, 0 } })
	both(function(k)
		add(c, "ball", k * 0.98, 1.45, 0.2, 0.3, 1.5, 1.1, q.c, { rot = { 14, 0, k * 14 } })
		add(c, "ball", k * 0.38, 0.12, -0.15, 0.42, 0.24, 0.75, q.c)
	end)
	eyes(c, 0.4, 2.6, -0.72, 0.27)
	return 0.45, 3.0, -0.1, 0.9, 0.95, 3.05
end
function BODY.float(c, q)
	add(c, "ball", 0, 1.8, 0.2, 2.1, 1.7, 2.9, q.a)
	add(c, "ball", 0, 1.5, 0.05, 1.8, 1.25, 2.6, q.b)
	both(function(k)
		add(c, "ball", k * 1.3, 1.5, 0.1, 1.3, 0.2, 0.8, q.c, { rot = { 0, k * 20, -k * 25 } })
		add(c, "ball", k * 0.62, 1.75, -1.02, 0.28, 0.16, 0.14, Color3.fromRGB(255, 160, 170))
	end)
	eyes(c, 0.52, 2.02, -1.05, 0.28)
	return 0.6, 2.5, -0.2, 1.8, 1.45, 2.6
end

function Models.critter(q, scale: number, mutation: number?): Model
	local ctx = begin("Critter", scale)
	local ex, ey, ez, ty, tz, top = BODY[q.kind](ctx, q)
	if EARS[q.ear] then EARS[q.ear](ctx, q, ex, ey, ez) end
	if TAILS[q.tail] then TAILS[q.tail](ctx, q, ty, tz) end
	if EXTRA[q.extra] then
		local before = #ctx.model:GetChildren()
		EXTRA[q.extra](ctx, q, top)
		-- 머리 위 장식은 머리 중심에 맞춘다
		local kids = ctx.model:GetChildren()
		for i = before + 1, #kids do
			local p = kids[i] :: BasePart
			p.CFrame = CFrame.new(0, 0, ez * scale) * p.CFrame
		end
	end
	if mutation and mutation > 0 then
		local tint = mutation == 1 and Color3.fromRGB(255, 226, 120) or Color3.fromRGB(150, 175, 255)
		for _, p in ctx.model:GetChildren() do
			if p:IsA("BasePart") and p.Name ~= "Pivot" and p.Color ~= INK and p.Color ~= WHITE then
				p.Color = p.Color:Lerp(tint, 0.45)
				p.Material = mutation == 1 and Enum.Material.Foil or Enum.Material.Ice
			end
		end
		for i = 0, 3 do
			local a = i * math.pi / 2 + 0.6
			add(ctx, "block", math.cos(a) * 1.9, 1 + i * 0.55, math.sin(a) * 1.9, 0.22, 0.22, 0.22, tint, { rot = { 45, 45, 0 }, mat = Enum.Material.Neon })
		end
	end
	return ctx.model
end

function Models.egg(base: Color3, spot: Color3, ring: Color3, scale: number, mutation: number?): Model
	local ctx = begin("Egg", scale)
	add(ctx, "ball", 0, 1.2, 0, 1.8, 2.3, 1.8, base, { name = "Shell" })
	add(ctx, "cyl", 0, 1.02, 0, 0.26, 1.83, 1.83, ring, { rot = { 0, 0, 90 }, mat = Enum.Material.Neon })
	for i = 0, 5 do
		local a, up = i * math.pi / 3, i % 2 == 0
		local r = up and 0.62 or 0.7
		add(ctx, "ball", math.cos(a) * r, up and 1.78 or 0.6, math.sin(a) * r, 0.42, 0.42, 0.42, spot)
	end
	if mutation and mutation > 0 then
		add(ctx, "ball", 0, 1.2, 0, 2.5, 3, 2.5, mutation == 1 and Color3.fromRGB(255, 226, 120) or Color3.fromRGB(150, 175, 255), { mat = Enum.Material.ForceField, tr = 0.3 })
	end
	return ctx.model
end

local rgb = function(r, g, b) return Color3.fromRGB(r, g, b) end
local UP = { 0, 0, 90 }
local GUARD = {}
GUARD[1] = function(c) -- 주전자 달팽이
	local p, g, b = rgb(245, 238, 222), rgb(94, 150, 110), rgb(214, 178, 128)
	add(c, "ball", 0, 0.8, 0.2, 2.6, 1.6, 6.4, b)
	add(c, "ball", 0, 2.1, -2.7, 1.7, 2.8, 1.6, b)
	add(c, "ball", 0, 3.2, 0.9, 4.2, 3.9, 4.2, p)
	add(c, "cyl", 0, 3.2, 0.9, 0.5, 4.3, 4.3, g, { rot = UP })
	add(c, "ball", 0, 5.1, 0.9, 2, 0.8, 2, g)
	add(c, "ball", 0, 5.65, 0.9, 0.7, 0.7, 0.7, p)
	add(c, "cyl", 0, 4, 3.4, 2, 0.7, 0.7, p, { rot = { 0, 90, 35 } })
	both(function(k)
		add(c, "cyl", k * 0.5, 3.9, -2.9, 1.7, 0.25, 0.25, b, { rot = { 0, 0, 90 - k * 14 } })
		add(c, "ball", k * 0.72, 4.8, -2.9, 0.75, 0.75, 0.75, WHITE)
		add(c, "ball", k * 0.72, 4.8, -3.2, 0.34, 0.42, 0.25, INK)
		add(c, "ball", k * 2.35, 3.3, 0.9, 0.5, 1.8, 1, g)
	end)
end
GUARD[2] = function(c) -- 우산버섯 두더지
	local f, cap = rgb(108, 82, 88), rgb(233, 118, 92)
	add(c, "ball", 0, 2.4, 0, 4.4, 4.6, 4.2, f)
	add(c, "ball", 0, 2, -0.8, 3.2, 3.4, 3, rgb(222, 196, 172))
	add(c, "ball", 0, 3.4, -2.2, 1, 0.8, 1, rgb(255, 150, 160))
	add(c, "ball", 0, 4.9, 0, 7, 2.8, 7, cap)
	add(c, "cyl", 0, 4.6, 0, 0.3, 6.4, 6.4, rgb(255, 240, 220), { rot = UP })
	for i = 0, 6 do local a = i * 0.9; add(c, "ball", math.cos(a) * 2.2, 5.85, math.sin(a) * 2.2, 1, 0.5, 1, WHITE) end
	both(function(k)
		add(c, "ball", k * 2.4, 1.8, -1.2, 1.4, 1.2, 1.8, f)
		for j = -1, 1 do add(c, "ball", k * 2.4 + j * 0.4, 1.5, -2.1, 0.28, 0.35, 0.9, rgb(255, 240, 220)) end
		add(c, "ball", k * 1.1, 0.3, -0.8, 1.4, 0.6, 1.9, rgb(255, 150, 160))
	end)
	eyes(c, 0.9, 3.7, -1.85, 0.42)
end
GUARD[3] = function(c) -- 유리 두꺼비
	local g, d = rgb(112, 214, 196), rgb(52, 140, 140)
	add(c, "ball", 0, 2, 0.3, 6, 3.8, 5.4, g, { mat = Enum.Material.Glass, tr = 0.15 })
	add(c, "ball", 0, 1.7, 0.3, 3.4, 2.4, 3.2, rgb(255, 244, 190), { mat = Enum.Material.Neon })
	add(c, "ball", 0, 1.6, -1.5, 4.4, 0.35, 2.6, d)
	both(function(k)
		add(c, "ball", k * 1.7, 3.9, -1.3, 1.5, 1.5, 1.5, g)
		add(c, "ball", k * 1.7, 4, -1.95, 0.7, 0.9, 0.4, INK)
		add(c, "ball", k * 3, 1.2, 1.5, 1.8, 2, 3, d)
		add(c, "ball", k * 2.3, 0.35, -2, 1.6, 0.6, 1.8, d)
	end)
	for i = 0, 4 do add(c, "wedge", (i - 2) * 0.9, 4, 1.2 + (i % 2) * 0.6, 0.5, 1.7, 0.7, rgb(190, 240, 255), { mat = Enum.Material.Glass, tr = 0.1, rot = { -15, 0, (2 - i) * 10 } }) end
end
GUARD[4] = function(c) -- 태엽 산양
	local br, dk = rgb(214, 160, 76), rgb(112, 74, 52)
	add(c, "block", 0, 3, 0.4, 3, 2.8, 5, br, { mat = Enum.Material.Metal })
	add(c, "ball", 0, 4.2, 0.4, 3, 1.4, 5, rgb(240, 232, 214))
	add(c, "block", 0, 5, -2.8, 1.8, 1.9, 2.4, br, { mat = Enum.Material.Metal })
	add(c, "wedge", 0, 3.6, -3.4, 0.7, 1.3, 0.8, rgb(240, 232, 214), { rot = { 180, 0, 0 } })
	both(function(k)
		for _, z in { -1.4, 2.1 } do
			add(c, "cyl", k * 1.1, 1, z, 2, 0.7, 0.7, dk, { rot = UP })
			add(c, "block", k * 1.1, 0.2, z - 0.1, 0.9, 0.4, 1.1, INK)
		end
		add(c, "cyl", k * 1.3, 5.9, -2.2, 0.6, 2.2, 2.2, dk, { mat = Enum.Material.Metal })
		add(c, "cyl", k * 1.45, 5.9, -2.2, 0.6, 1.1, 1.1, br, { mat = Enum.Material.Metal })
	end)
	eyes(c, 0.6, 5.3, -4.02, 0.4)
	add(c, "cyl", 0, 5.2, 1.4, 1.6, 0.4, 0.4, dk, { rot = UP })
	both(function(k) add(c, "ball", k * 0.85, 6.3, 1.4, 1.7, 1.2, 0.35, rgb(232, 98, 76)) end)
end
GUARD[5] = function(c) -- 솜구름 야크
	local w, pk, bl = rgb(255, 250, 253), rgb(255, 178, 212), rgb(150, 205, 245)
	add(c, "ball", 0, 3, 0.5, 5, 4.4, 6, w)
	for i = 0, 7 do local a = i * math.pi / 4; add(c, "ball", math.cos(a) * 2.3, 2 + (i % 2) * 0.9, 0.5 + math.sin(a) * 2.8, 2.2, 2.4, 2.2, i % 2 == 0 and pk or w) end
	add(c, "ball", 0, 3.6, -2.9, 2.8, 2.6, 2.2, bl)
	add(c, "ball", 0, 4.7, -2.7, 3, 1.4, 2, pk)
	add(c, "ball", 0, 3, -3.8, 1.7, 1.1, 1, w)
	both(function(k)
		add(c, "cyl", k * 1.9, 4.6, -2.7, 1.4, 0.6, 0.6, rgb(255, 232, 170), { rot = { 0, 0, k * 15 } })
		add(c, "cyl", k * 2.6, 5.3, -2.7, 1.4, 0.45, 0.45, rgb(255, 232, 170), { rot = { 0, 0, 90 } })
		add(c, "cyl", k * 1.3, 0.6, -1, 1.2, 1, 1, bl, { rot = UP })
		add(c, "cyl", k * 1.3, 0.6, 2.2, 1.2, 1, 1, bl, { rot = UP })
	end)
	eyes(c, 0.75, 3.8, -3.85, 0.4)
end
GUARD[6] = function(c) -- 먹물 올빼미
	local n, m, pg = rgb(48, 46, 84), rgb(116, 108, 176), rgb(246, 234, 200)
	add(c, "ball", 0, 3, 0, 4.4, 6, 4, n)
	add(c, "ball", 0, 2.6, -0.7, 3.2, 4.2, 3, m)
	for i = 0, 2 do add(c, "block", 0, 1.5 + i * 0.9, -2.15, 1.9 - i * 0.2, 0.18, 0.2, pg) end
	both(function(k)
		add(c, "cyl", k * 0.95, 4.7, -1.65, 0.35, 1.9, 1.9, pg, { rot = { 0, 90, 0 } })
		add(c, "ball", k * 0.95, 4.7, -1.9, 0.85, 1, 0.3, INK)
		add(c, "ball", k * 1.1, 4.95, -2.03, 0.3, 0.3, 0.15, WHITE)
		add(c, "wedge", k * 1.5, 6.2, -0.4, 0.6, 1.6, 1, n, { rot = { 0, k * 90, 0 } })
		add(c, "block", k * 2.5, 3, 0.3, 0.35, 4, 2.8, rgb(150, 70, 66), { rot = { 0, 0, k * 12 } })
		add(c, "block", k * 2.25, 3, 0.3, 0.3, 3.7, 2.6, pg, { rot = { 0, 0, k * 12 } })
		add(c, "ball", k * 0.9, 0.2, -0.9, 1.1, 0.4, 1.5, rgb(232, 190, 96))
	end)
	add(c, "wedge", 0, 4.1, -2.05, 0.5, 0.7, 0.8, rgb(232, 190, 96))
end
GUARD[7] = function(c) -- 등대 소라게
	local r, w = rgb(226, 92, 78), rgb(244, 240, 230)
	add(c, "ball", 0, 1.5, -0.8, 4.2, 2.4, 3.6, rgb(240, 150, 104))
	for i = 0, 4 do local d = 4.2 - i * 0.5; add(c, "cyl", 0, 2.4 + i * 1.3, 1, 1.3, d, d, i % 2 == 0 and w or r, { rot = UP }) end
	add(c, "cyl", 0, 9, 1, 1.1, 1.7, 1.7, rgb(255, 232, 130), { rot = UP, mat = Enum.Material.Neon, name = "Lamp" })
	add(c, "ball", 0, 9.8, 1, 2.6, 1.3, 2.6, rgb(62, 84, 130))
	both(function(k)
		add(c, "cyl", k * 0.7, 2.9, -2.2, 1.3, 0.25, 0.25, rgb(240, 150, 104), { rot = UP })
		add(c, "ball", k * 0.7, 3.6, -2.2, 0.7, 0.8, 0.6, INK)
		add(c, "ball", k * 2.8, 1.4, -2.6, 1.9, 1.5, 2.2, r)
		add(c, "wedge", k * 2.8, 1.8, -3.9, 0.9, 0.7, 1.4, r)
		for j = 0, 2 do add(c, "cyl", k * 2.4, 0.7, -0.8 + j * 1.1, 2, 0.35, 0.35, rgb(240, 150, 104), { rot = { 0, 0, k * -38 } }) end
	end)
end
GUARD[8] = function(c) -- 오로라 가오리
	local v, t, p = rgb(92, 82, 190), rgb(122, 255, 218), rgb(255, 146, 222)
	add(c, "ball", 0, 4, 0, 4, 1.9, 6, v)
	add(c, "ball", 0, 3.6, -0.2, 3, 1.4, 5, rgb(224, 226, 255))
	both(function(k)
		add(c, "ball", k * 3, 4.2, 0.3, 5, 0.6, 4.2, v, { rot = { 0, k * 14, k * 14 } })
		add(c, "ball", k * 4.9, 4.8, 0.8, 2.6, 0.45, 2.8, t, { rot = { 0, k * 20, k * 22 }, mat = Enum.Material.Neon })
		add(c, "ball", k * 0.8, 5.1, -0.6, 0.6, 0.35, 2.4, p, { mat = Enum.Material.Neon })
		add(c, "wedge", k * 1, 4.4, -3, 0.4, 0.5, 1.2, t)
	end)
	eyes(c, 1.05, 4.3, -2.6, 0.45)
	for i = 0, 5 do add(c, "ball", math.sin(i) * 0.4, 4 + i * 0.12, 3.2 + i * 0.9, 0.7 - i * 0.08, 0.5 - i * 0.05, 1.2, i % 2 == 0 and p or t, { mat = Enum.Material.Neon }) end
	for i = -1, 1 do add(c, "block", i * 0.8, 5.6 - math.abs(i) * 0.2, 0.6, 0.35, 1.5 - math.abs(i) * 0.4, 0.35, rgb(255, 226, 130), { mat = Enum.Material.Neon, rot = { 0, 45, 0 } }) end
end

function Models.guardian(zone: number, scale: number): Model
	local ctx = begin("Body", scale)
	GUARD[zone](ctx)
	return ctx.model
end

Models.begin, Models.add = begin, add
return Models
