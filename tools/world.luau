-- 빌드 시점에 월드 전체를 파트로 생성한다. (게임 안에서는 실행되지 않음)
return function(Config, Models)
	local V, C = Vector3.new, CFrame.new
	local rgb, M = Config.rgb, Enum.Material
	local rng = Random.new(20260)
	local World = Instance.new("Folder")
	World.Name = "World"

	local function part(parent, shape, size, cf, color, mat, o)
		local p = Instance.new(shape == "wedge" and "WedgePart" or "Part")
		p.Name = o and o.name or "Part"
		p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or M.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CanCollide = not (o and o.ghost)
		p.CanTouch = false
		p.Transparency = o and o.tr or 0
		p.CastShadow = not (o and o.noshadow)
		if shape == "cyl" then p.Shape = Enum.PartType.Cylinder end
		if shape == "ball" then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
		p.Parent = parent
		return p
	end
	-- Models가 만든 모형은 원점 기준이므로 그대로 변환만 곱한다
	local function place(model, cf)
		for _, p in model:GetChildren() do p.CFrame = cf * p.CFrame end
	end
	local UP = CFrame.Angles(0, 0, math.pi / 2)
	-- 바닥 중심이 pos인 세로 원기둥
	local function disc(parent, pos, r, h, color, mat, o)
		return part(parent, "cyl", V(h, r * 2, r * 2), C(pos + V(0, h / 2, 0)) * UP, color, mat, o)
	end
	local function group(parent, name)
		local g = Instance.new("Model")
		g.Name = name
		g.Parent = parent
		return g
	end
	local function dir(a) return V(math.sin(a), 0, -math.cos(a)) end
	local function ang(v) return math.atan2(v.X, -v.Z) end

	local function label(parent, text, size, offset, color, name)
		local g = Instance.new("BillboardGui")
		g.Name = name or "Label"
		g.Size = size
		g.StudsOffsetWorldSpace = offset
		g.MaxDistance = 420
		g.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.Name = "Text"
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = text
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = color or Color3.new(1, 1, 1)
		t.Parent = g
		local st = Instance.new("UIStroke")
		st.Thickness = 2.5
		st.Color = rgb("2B2745")
		st.Parent = t
		g.Parent = parent
		return g
	end

	-- 공중섬: 윗면 + 아래로 좁아지는 암반 + 투명 난간(다리 입구만 뚫림)
	local function island(parent, center, r, top, rock, mat, openings)
		local g = group(parent, "Island")
		disc(g, center - V(0, 4, 0), r, 4, top, mat, { name = "Top" })
		disc(g, center - V(0, 5.5, 0), r + 1.5, 4.8, top:Lerp(Color3.new(1, 1, 1), 0.35), M.SmoothPlastic, { name = "Rim" })
		for i, k in { 0.9, 0.7, 0.46, 0.22 } do
			local off = V(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * r * 0.05
			disc(g, center + off - V(0, 5 + i * r * 0.13, 0), r * k, r * 0.14, rock:Lerp(rgb("3A3157"), i * 0.12), M.Slate)
		end
		table.sort(openings, function(a, b) return a[1] < b[1] end)
		for i, o in openings do
			local n = openings[i % #openings + 1]
			local from = o[1] + math.asin(o[2] / r)
			local to = n[1] - math.asin(n[2] / r) + (i == #openings and math.pi * 2 or 0)
			local count = math.max(1, math.ceil((to - from) / 0.3))
			local step = (to - from) / count
			for j = 0, count - 1 do
				local a = from + (j + 0.5) * step
				local p = center + dir(a) * (r * math.cos(step / 2))
				part(g, "block", V(2 * r * math.sin(step / 2) + 0.6, 26, 1), CFrame.lookAt(p + V(0, 13, 0), center + V(0, 13, 0)), Color3.new(1, 1, 1), nil, { tr = 1, name = "Barrier", noshadow = true })
				local q = center + dir(from + j * step) * (r - 1)
				disc(g, q, 0.7, 2.6, rgb("FFF3DE"), M.SmoothPlastic, { ghost = true })
				part(g, "ball", V(1.7, 1.7, 1.7), C(q + V(0, 3.2, 0)), rock:Lerp(rgb("FFD9A0"), 0.6), M.Neon, { ghost = true, noshadow = true })
			end
		end
		return g
	end

	local function bridge(parent, a, b, ra, rb, width, color)
		local g = group(parent, "Bridge")
		local flat = V(b.X - a.X, 0, b.Z - a.Z).Unit
		-- 섬 가장자리의 현(弦) 안쪽까지 겹쳐서 틈이 없게 한다
		local p = a + flat * (math.sqrt(ra ^ 2 - (width / 2) ^ 2) - 1.5)
		local q = b - flat * (math.sqrt(rb ^ 2 - (width / 2) ^ 2) - 1.5)
		local len = (q - p).Magnitude
		local cf = CFrame.lookAt((p + q) / 2, q)
		part(g, "block", V(width, 1.4, len), cf * C(0, -0.66, 0), color, M.WoodPlanks, { name = "Deck" })
		for k = -1, 1, 2 do
			part(g, "block", V(1.6, 1, len), cf * C(k * (width / 2 - 0.8), 0.4, 0), rgb("FFF3DE"), M.SmoothPlastic)
			part(g, "block", V(1, 26, len + 1), cf * C(k * width / 2, 12, 0), Color3.new(1, 1, 1), nil, { tr = 1, name = "Barrier", noshadow = true })
			local n = math.floor(len / 16)
			for i = 0, n do
				local s = cf * C(k * (width / 2 - 0.8), 1.8, -len / 2 + len * i / math.max(n, 1))
				part(g, "block", V(0.7, 3, 0.7), s, rgb("6B5B95"), M.Wood, { ghost = true })
				part(g, "ball", V(1.4, 1.7, 1.4), s * C(0, 2.2, 0), rgb("FFC37A"), M.Neon, { ghost = true, noshadow = true })
			end
		end
		for i = 0, math.floor(len / 40) do
			part(g, "ball", V(width * 0.9, 9, 22), cf * C(0, -7, -len / 2 + 14 + i * 40), rgb("FFF6FF"), M.SmoothPlastic, { ghost = true, tr = 0.1, noshadow = true })
		end
	end

	----------------------------------------------------------------- 허브
	local HUB = V(0, 0, 0)
	local hub = group(World, "Hub")
	local HUB_R, PLOT_R, PLOT_D, ISLE_R = 95, 42, 175, 95
	local openings = { { 0, 17 } }
	for i = 1, 8 do table.insert(openings, { math.rad(40 * i), 8.5 }) end
	island(hub, HUB, HUB_R, rgb("8FCFA8"), rgb("A58AA8"), M.Grass, openings)
	disc(hub, HUB, 40, 0.25, rgb("FBEFD9"), M.Cobblestone)
	disc(hub, HUB, 26, 0.4, rgb("F6CFA6"), M.SmoothPlastic)
	disc(hub, HUB, 23, 0.5, rgb("FBEFD9"), M.SmoothPlastic)
	for i = 0, 8 do
		local a = math.rad(40 * i)
		part(hub, "block", V(i == 0 and 24 or 10, 0.24, 58), CFrame.lookAt(dir(a) * 66 + V(0, 0.06, 0), dir(a) * 200 + V(0, 0.06, 0)), rgb("FBEFD9"), M.Cobblestone)
	end
	-- 중앙 조형물: 구름 위에 앉은 거대한 알
	for i = 0, 6 do
		local a = i * 0.9
		part(hub, "ball", V(9, 6, 9), C(math.cos(a) * 5, 2.4, math.sin(a) * 5), rgb("FFFFFF"), M.SmoothPlastic)
	end
	local statue = Models.egg(rgb("FFD7A8"), rgb("FF8E72"), rgb("FFF3C9"), 5.5, 0)
	statue.Name = "Statue"
	place(statue, C(0, 4, 0))
	statue.Parent = hub
	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "HubSpawn"
	spawnPad.Size = V(12, 0.6, 12)
	spawnPad.CFrame = C(0, 0.55, -32)
	spawnPad.Color, spawnPad.Material = rgb("FFB38A"), M.SmoothPlastic
	spawnPad.TopSurface = Enum.SurfaceType.Smooth
	spawnPad.Anchored, spawnPad.Neutral, spawnPad.Duration = true, true, 0
	spawnPad.Parent = hub

	-- 시설 네 곳
	local stations = Instance.new("Folder")
	stations.Name = "Stations"
	stations.Parent = hub
	local function station(id, title, a, color, build)
		local g = group(stations, id)
		local cf = CFrame.lookAt(dir(a) * 58, V(0, 0, 0))
		disc(g, cf.Position, 9, 0.5, color, M.SmoothPlastic)
		build(g, cf)
		local anchor = part(g, "block", V(1, 1, 1), cf * C(0, 4, -4), color, nil, { tr = 1, ghost = true, name = "Anchor" })
		label(anchor, title, UDim2.fromScale(13, 3), V(0, 8, 0), rgb("FFF3DE"))
		g.PrimaryPart = anchor
	end
	local function canopy(g, cf, c1, c2)
		for x = -1, 1, 2 do for z = -1, 1, 2 do part(g, "block", V(0.7, 8, 0.7), cf * C(x * 5, 4.4, z * 3), rgb("6B5B95"), M.Wood) end end
		for i = -2, 2 do part(g, "ball", V(3.4, 2.6, 9), cf * C(i * 2.6, 8.6, 0), i % 2 == 0 and c1 or c2, M.Fabric, { ghost = true }) end
		part(g, "block", V(10, 3, 2), cf * C(0, 2, -1.5), rgb("C99A6B"), M.WoodPlanks)
	end
	station("Workshop", "🛠 바람 공방", math.rad(20), rgb("FFB38A"), function(g, cf)
		canopy(g, cf, rgb("FF8E72"), rgb("FFF3DE"))
		for i = -1, 1 do part(g, "block", V(1.4, 0.5, 1.4), cf * C(i * 2.6, 3.8, -1.5), rgb("8AA0D8"), M.Metal, { ghost = true }) end
	end)
	station("RibbonShop", "🎀 리본 가게", math.rad(60), rgb("F7A8C4"), function(g, cf)
		canopy(g, cf, rgb("F7A8C4"), rgb("FFF9F1"))
		for i = 1, 5 do part(g, "block", V(0.7, 3, 0.2), cf * C(-6 + i * 2, 5.8, -3.2), rgb(Config.Ribbons[i].a), M.Neon, { ghost = true }) end
	end)
	station("Mailbox", "💌 구름 우편함", math.rad(-60), rgb("9ED8E8"), function(g, cf)
		disc(g, cf.Position, 0.8, 5, rgb("6B5B95"), M.Wood)
		part(g, "block", V(5, 4, 6), cf * C(0, 6.5, 0), rgb("5FB3D4"), M.SmoothPlastic)
		part(g, "cyl", V(5, 6, 6), cf * C(0, 8, 0), rgb("5FB3D4"), M.SmoothPlastic)
		part(g, "block", V(3.4, 0.5, 0.3), cf * C(0, 7.4, -3.1), rgb("2B2745"))
		part(g, "ball", V(4, 2.4, 4), cf * C(-3, 1, 1), rgb("FFFFFF"), nil, { ghost = true })
	end)
	station("Belfry", "🔔 승천 종탑", math.rad(-20), rgb("C9B2F2"), function(g, cf)
		for x = -1, 1, 2 do part(g, "block", V(1.6, 13, 1.6), cf * C(x * 4.4, 6.5, 0), rgb("F1E8FF"), M.Marble) end
		part(g, "block", V(12, 1.6, 2.4), cf * C(0, 13.4, 0), rgb("8E7CC3"), M.Marble)
		part(g, "ball", V(5, 5.4, 5), cf * C(0, 9.4, 0), rgb("FFD277"), M.Metal, { ghost = true })
		part(g, "ball", V(1.4, 1.4, 1.4), cf * C(0, 6.6, 0), rgb("7A5236"), M.Metal, { ghost = true })
	end)

	-- 순위판
	local board = part(hub, "block", V(18, 13, 1), CFrame.lookAt(V(0, 8.5, 38), V(0, 8.5, 0)), rgb("2B2745"), M.SmoothPlastic, { name = "Board" })
	part(hub, "block", V(20, 1.4, 2), board.CFrame * C(0, 7, 0), rgb("FFB38A"))
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Gui"
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(720, 520)
	sg.LightInfluence = 0
	sg.Parent = board
	local bt = Instance.new("TextLabel")
	bt.Name = "Text"
	bt.Size = UDim2.fromScale(1, 1)
	bt.BackgroundTransparency = 1
	bt.Font = Enum.Font.GothamBold
	bt.TextSize = 44
	bt.TextWrapped = true
	bt.RichText = true
	bt.TextColor3 = rgb("FFF3DE")
	bt.Text = "오늘의 도둑왕"
	bt.Parent = sg

	-- 출발 관문
	local gate = group(hub, "Gate")
	for x = -1, 1, 2 do
		for i = 0, 3 do part(gate, "ball", V(7 - i, 6, 7 - i), C(x * 20, 2 + i * 4, -84), i % 2 == 0 and rgb("FFFFFF") or rgb("FFD9E8"), nil, { ghost = true }) end
	end
	for i = 0, 10 do
		local a = math.pi * i / 10
		part(gate, "ball", V(5, 5, 5), C(math.cos(a) * 20, 15 + math.sin(a) * 9, -84), i % 2 == 0 and rgb("FFC9A8") or rgb("FFFFFF"), nil, { ghost = true })
	end
	local ga = part(gate, "block", V(1, 1, 1), C(0, 28, -84), rgb("FFFFFF"), nil, { tr = 1, ghost = true, name = "GateAnchor" })
	label(ga, "☁ 원정 출발 ☁", UDim2.fromScale(26, 5), V(0, 0, 0), rgb("FFE3B8"))
	-- 허브 나무
	for i = 1, 26 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(66, 88)
		local clear = math.abs(((math.deg(a) + 20) % 40) - 20) > 11
		if clear and r > 72 then
			local p, h = dir(a) * r, rng:NextNumber(5, 9)
			disc(hub, p, 0.9, h, rgb("8D6E7F"), M.Wood)
			for j = 0, 2 do part(hub, "ball", V(8 - j * 1.8, 4.4, 8 - j * 1.8), C(p + V(0, h + j * 2.6, 0)), rgb(({ "F7A8C4", "FFC9A8", "B8E0C2" })[i % 3 + 1]):Lerp(Color3.new(1, 1, 1), j * 0.15), M.SmoothPlastic, { ghost = true }) end
		end
	end

	----------------------------------------------------------------- 개인 섬
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = World
	for i = 1, 8 do
		local a = math.rad(40 * i)
		local c = dir(a) * PLOT_D
		local g = group(plots, "Plot" .. i)
		g:SetAttribute("Index", i)
		local tint = Color3.fromHSV((i * 0.117) % 1, 0.32, 0.92)
		island(g, c, PLOT_R, rgb("B9DFA6"):Lerp(tint, 0.25), rgb("9C86A6"), M.Grass, { { a + math.pi, 8.5 } })
		bridge(g, HUB, c, HUB_R, PLOT_R, 17, rgb("D9A878"))
		-- 로컬 좌표: -Z가 허브 방향
		local cf = CFrame.lookAt(c, V(0, 0, 0))
		local function at(x, y, z) return cf * C(x, y, z) end
		local base = part(g, "block", V(1, 1, 1), at(0, 0.5, 0), tint, nil, { tr = 1, ghost = true, name = "Base" })
		g.PrimaryPart = base
		label(base, "빈 둥지섬", UDim2.fromScale(20, 4), V(0, 24, 0), rgb("FFF3DE"), "Owner")
		part(g, "block", V(10, 0.2, 26), at(0, 0.05, -27), rgb("FBEFD9"), M.Cobblestone)
		-- 동물 쉼터(원형 꽃밭)
		disc(g, at(0, 0, 14).Position, 25, 0.16, rgb("DDF0B8"), M.Grass, { name = "Meadow" })
		for k = 0, 23 do
			local t = k / 24 * math.pi * 2
			if math.abs(t - math.pi) > 0.35 then
				local p = at(math.sin(t) * 25, 0.9, 14 + math.cos(t) * 25)
				part(g, "ball", V(3.6, 2.2, 3.6), p, k % 2 == 0 and tint or rgb("FFFFFF"), M.SmoothPlastic, { ghost = true })
			end
		end
		part(g, "block", V(1, 1, 1), at(0, 0.2, 14), tint, nil, { tr = 1, ghost = true, name = "MeadowCenter" })
		-- 훈련용 바람 물레
		local t = group(g, "Trainer")
		local tp = at(-21, 0, -19).Position
		disc(t, tp, 9, 0.8, rgb("6B5B95"), M.SmoothPlastic)
		disc(t, tp, 8, 1, rgb("FFE9C7"), M.SmoothPlastic, { name = "Pad" })
		disc(t, tp, 3, 1.08, tint, M.Neon, { name = "Glow", ghost = true })
		local rotor = group(t, "Rotor")
		rotor.PrimaryPart = part(rotor, "block", V(0.4, 0.4, 0.4), C(tp + V(0, 1.1, 0)), tint, nil, { tr = 1, ghost = true, name = "Pivot" })
		for k = 0, 5 do
			local r = C(tp + V(0, 1.1, 0)) * CFrame.Angles(0, k * math.pi / 3, 0)
			part(rotor, "wedge", V(0.4, 2.6, 5), r * C(0, 1.4, -8.8) * CFrame.Angles(0, math.rad(70), 0), k % 2 == 0 and rgb("FF8E72") or rgb("FFF3DE"), M.Fabric, { ghost = true, name = "Blade" })
		end
		label(t:FindFirstChild("Pad"), "🌀 바람 물레\n올라서면 훈련", UDim2.fromScale(13, 4.4), V(0, 9, 0), rgb("D9F6FF"))
		-- 부화 둥지 6칸
		local inc = Instance.new("Folder")
		inc.Name = "Incubators"
		inc.Parent = g
		for k = 1, 6 do
			local p = at(12 + ((k - 1) % 3) * 6.5, 0, -24 + math.floor((k - 1) / 3) * 7).Position
			disc(inc, p, 2.6, 0.9, rgb("B98A66"), M.WoodPlanks, { name = "Pad" .. k })
			disc(inc, p, 2.1, 1.05, rgb("FFE2A6"), M.Fabric, { ghost = true })
		end
		part(g, "block", V(1, 1, 1), at(0, 3, -32), tint, nil, { tr = 1, ghost = true, name = "Entry" })
	end

	----------------------------------------------------------------- 원정 섬 장식
	local W = Color3.new(1, 1, 1)
	local function r(a, b) return rng:NextNumber(a, b) end
	local function spin(p) return C(p) * CFrame.Angles(0, r(0, 6.28), 0) end
	local decor = {
		function(g, p, i)
			if i % 4 == 0 then
				local s = r(3.5, 5)
				disc(g, p, s * 1.5, 0.5, W, M.SmoothPlastic)
				disc(g, p + V(0, 0.5, 0), s, s * 1.3, rgb("F7F2E4"))
				disc(g, p + V(0, 0.55 + s * 1.3, 0), s * 0.86, 0.1, rgb("B8773F"), M.Glass, { ghost = true })
				disc(g, p + V(0, s * 0.7, 0), s + 0.08, 0.7, rgb("5E9C6B"))
			else
				for j = 0, 2 do part(g, "ball", V(7, 4.6, 7) * r(0.7, 1.1), C(p + V(r(-3, 3), 1.4, r(-3, 3))), rgb(j == 1 and "8CC27C" or "6BA86B"), M.Grass) end
			end
		end,
		function(g, p, i)
			local h, w = r(4, 14), r(5, 11)
			disc(g, p, w * 0.14, h, rgb("FFF1DC"))
			part(g, "ball", V(w, w * 0.6, w), C(p + V(0, h, 0)), rgb(({ "E9765C", "F2B25C", "8E6FD1" })[i % 3 + 1]))
			for j = 0, 3 do part(g, "ball", V(w * 0.18, w * 0.1, w * 0.18), C(p + V(math.cos(j * 1.6) * w * 0.26, h + w * 0.25, math.sin(j * 1.6) * w * 0.26)), W, nil, { ghost = true }) end
		end,
		function(g, p, i)
			if i % 3 == 0 then disc(g, p, r(5, 9), 0.12, rgb("5FD0D6"), M.Glass, { ghost = true, tr = 0.25 }) end
			for j = 0, 4 do
				local h = r(5, 13)
				part(g, "cyl", V(h, 0.9, 0.9), C(p + V(r(-3, 3), h / 2, r(-3, 3))) * UP * CFrame.Angles(0, r(-0.15, 0.15), 0), rgb("A8F0EC"), M.Glass, { tr = 0.2, ghost = j > 1 })
			end
			part(g, "ball", V(3, 3, 3), C(p + V(0, r(8, 15), 0)), rgb("DDFBFF"), M.Glass, { ghost = true, tr = 0.45 })
		end,
		function(g, p, i)
			local s, cf = r(5, 10), spin(p)
			local col = rgb(i % 2 == 0 and "D7A24A" or "A8705A")
			part(g, "cyl", V(1.6, s, s), cf * C(0, s * 0.42, 0), col, M.Metal)
			for j = 0, 3 do part(g, "block", V(1.5, s * 1.28, s * 0.2), cf * C(0, s * 0.42, 0) * CFrame.Angles(j * math.pi / 4, 0, 0), col, M.Metal, { ghost = true }) end
			part(g, "cyl", V(2, s * 0.35, s * 0.35), cf * C(0, s * 0.42, 0), rgb("5C4438"), M.Metal, { ghost = true })
		end,
		function(g, p, i)
			local h = r(4, 9)
			disc(g, p, 0.7, h, rgb("FFF6E8"))
			for j = 0, 3 do part(g, "ball", V(6, 5, 6) * r(0.8, 1.2), C(p + V(r(-2, 2), h + r(0, 4), r(-2, 2))), rgb(({ "FFB9DA", "BFE6FF", "FFFFFF" })[(i + j) % 3 + 1]), nil, { ghost = true }) end
		end,
		function(g, p, i)
			local y = 0
			for j = 1, 2 + i % 4 do
				local h, cf = r(1.4, 2.6), spin(p)
				part(g, "block", V(9, h, 6.5), cf * C(0, y + h / 2, 0), rgb(({ "9A4B52", "3E6E78", "6A5AA0", "B98A45" })[(i + j) % 4 + 1]), M.Fabric)
				part(g, "block", V(9.1, h * 0.66, 5.9), cf * C(0.25, y + h / 2, 0.45), rgb("F6EAC8"), nil, { ghost = true })
				y += h
			end
			if i % 3 == 0 then disc(g, p + V(9, 0, 0), 4, 0.1, rgb("24223F"), M.Glass, { ghost = true }) end
		end,
		function(g, p, i)
			if i % 6 == 0 then
				for j = 0, 4 do disc(g, p + V(0, j * 5, 0), 4 - j * 0.45, 5, j % 2 == 0 and rgb("F4F0E6") or rgb("E25C4E")) end
				disc(g, p + V(0, 25, 0), 1.8, 3, rgb("FFE882"), M.Neon)
				part(g, "ball", V(6, 4, 6), C(p + V(0, 28.5, 0)), rgb("3E5482"))
			else
				for j = 0, 2 do part(g, "wedge", V(r(3, 6), r(3, 9), r(3, 6)), spin(p + V(r(-3, 3), 1.6, r(-3, 3))), rgb("56698F"), M.Slate) end
			end
		end,
		function(g, p, i)
			local h = r(9, 22)
			for j = 0, 3 do part(g, "block", V(0.4, h, 4), spin(p) * C(j * 1.5 - 2, h / 2 + 2, 0), rgb(({ "7CFFD4", "C98BFF", "FF9BE0", "8FB8FF" })[(i + j) % 4 + 1]), M.Neon, { ghost = true, tr = 0.35 + j * 0.12, noshadow = true }) end
			part(g, "ball", V(5, 2.4, 5), C(p + V(0, 0.6, 0)), rgb("EDE6FF"), nil, { ghost = true })
		end,
	}
	local look = {
		{ "9CCB85", "8C7A6B", M.Grass }, { "D9BFA0", "7B5C66", M.Ground }, { "8FD3C6", "4F7E8C", M.Sand }, { "CF9A66", "8B5A48", M.Sandstone },
		{ "FFF2FA", "B9A6D6", M.Snow }, { "D8C7A2", "4A4368", M.WoodPlanks }, { "7D90B2", "3E4C72", M.Slate }, { "6C62B8", "3A3480", M.SmoothPlastic },
	}

	local zones = Instance.new("Folder")
	zones.Name = "Zones"
	zones.Parent = World
	local centers = {}
	do
		local a = 0
		for z = 1, 8 do
			local R = 365 + (z - 1) * 26
			centers[z] = dir(a) * R + V(0, z * 7 - 5, 0)
			local n = R + 26
			-- 다음 섬까지 수평거리가 275가 되는 각도
			a += math.acos(math.clamp((R * R + n * n - 275 ^ 2) / (2 * R * n), -1, 1))
		end
	end
	for z, zone in Config.Zones do
		local c, L = centers[z], look[z]
		local g = group(zones, "Zone" .. z)
		local prev = z == 1 and HUB or centers[z - 1]
		local open = { { ang(prev - c), 17 } }
		if centers[z + 1] then table.insert(open, { ang(centers[z + 1] - c), 17 }) end
		for _, o in open do o[1] = o[1] % (math.pi * 2) end
		island(g, c, ISLE_R, rgb(L[1]), rgb(L[2]), L[3], open)
		bridge(g, prev, c, z == 1 and HUB_R or ISLE_R, ISLE_R, 34, rgb(L[1]):Lerp(rgb("D9A878"), 0.6))
		local out = V(c.X, 0, c.Z).Unit
		local nest = c + out * 48
		-- 둥지: 엮은 고리
		disc(g, nest, 15, 0.3, rgb(L[2]):Lerp(W, 0.25), M.Fabric)
		for i = 0, 17 do
			local a = i / 18 * math.pi * 2
			if math.abs(((a - ang(-out) + math.pi) % (math.pi * 2)) - math.pi) > 0.5 then
				part(g, "cyl", V(6.4, 1.8, 1.8), CFrame.lookAt(nest + dir(a) * 15 + V(0, 0.9 + (i % 2) * 0.5, 0), nest + V(0, 1.6, 0)), rgb(i % 2 == 0 and "B98A66" or "8E6A5A"), M.Wood, { ghost = true })
			end
		end
		local home = CFrame.lookAt(nest + out * 3, c)
		local root = part(g, "block", V(1, 1, 1), home, W, nil, { tr = 1, ghost = true, name = "Root" })
		local body = Models.guardian(z, 1.75 + z * 0.06)
		place(body, home)
		body.Parent = g
		label(root, "💤", UDim2.fromScale(7, 7), V(0, 18 + z * 0.8, 0), W, "Mood")
		label(root, zone.guard, UDim2.fromScale(14, 2.6), V(0, 14 + z * 0.8, 0), rgb("FFE3B8"), "NameTag")
		for i = 1, 5 do
			local p = home * CFrame.Angles(0, math.rad((i - 3) * 42), 0) * C(0, 0, -13)
			local s = part(g, "block", V(1, 0.4, 1), p + V(0, 0.4, 0), W, nil, { tr = 1, ghost = true, name = "Egg" .. i })
			s:SetAttribute("Slot", i)
		end
		-- 안내판
		local inDir = V(prev.X - c.X, 0, prev.Z - c.Z).Unit
		local side = inDir:Cross(V(0, 1, 0))
		local sp = c + inDir * 82 + side * 26
		part(g, "block", V(1, 9, 1), C(sp + V(0, 4.5, 0)), rgb("6B5B95"), M.Wood)
		local face = part(g, "block", V(15, 7, 0.8), CFrame.lookAt(sp + V(0, 9.5, 0), sp + V(0, 9.5, 0) + inDir), rgb("2B2745"), nil, { name = "Sign" })
		local s = Instance.new("SurfaceGui")
		s.Face, s.CanvasSize, s.LightInfluence = Enum.NormalId.Front, Vector2.new(600, 280), 0
		local tl = Instance.new("TextLabel")
		tl.Size, tl.BackgroundTransparency, tl.TextScaled = UDim2.fromScale(1, 1), 1, true
		tl.Font, tl.TextColor3 = Enum.Font.GothamBold, rgb("FFF3DE")
		tl.Text = string.format("%d. %s\n%s\n권장 질주력 %s", z, zone.name, zone.guard, Config.fmt(zone.need))
		tl.Parent = s
		s.Parent = face
		local sky = part(g, "block", V(1, 1, 1), C(c + V(0, 42, 0)), W, nil, { tr = 1, ghost = true, name = "Center" })
		label(sky, zone.name, UDim2.fromScale(44, 9), V(0, 0, 0), rgb(L[1]):Lerp(W, 0.4)).MaxDistance = 900
		-- 장식 (길과 둥지는 비워 둔다)
		local dg = group(g, "Decor")
		local placed, tries = 0, 0
		while placed < 26 and tries < 400 do
			tries += 1
			local d, rad = dir(r(0, math.pi * 2)), r(34, 84)
			local p = c + d * rad
			local ok = (p - nest).Magnitude > 32 and (p - sp).Magnitude > 14
			for _, o in open do
				local od = dir(o[1])
				if d:Dot(od) > 0 and (d * rad - od * (d * rad):Dot(od)).Magnitude < 25 then ok = false end
			end
			if ok then
				placed += 1
				decor[z](dg, p, placed)
			end
		end
	end

	----------------------------------------------------------------- 구름 바다
	local clouds = Instance.new("Folder")
	clouds.Name = "Clouds"
	clouds.Parent = World
	for _ = 1, 130 do
		local a, d = r(0, 6.283), r(110, 1150)
		local p = V(math.cos(a) * d, r(-115, -80), math.sin(a) * d)
		local s = r(60, 150)
		part(clouds, "ball", V(s, s * 0.28, s * 0.75), spin(p), rgb("FFF1FA"):Lerp(rgb("FFC9B8"), r(0, 0.6)), nil, { ghost = true, noshadow = true, tr = 0.05 })
	end
	return World
end
