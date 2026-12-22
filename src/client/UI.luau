-- 화면 구성. 색: 크림 종이 + 남보라 잉크 + 살구 강조
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = RS:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Models = require(Shared:WaitForChild("Models"))
local Action = RS:WaitForChild("Remotes"):WaitForChild("Action")

local UI = {}
local rgb, fmt = Config.rgb, Config.fmt
local INK, CREAM, APRICOT, MINT, LILAC, ROSE = rgb("2B2745"), rgb("FFF6E6"), rgb("FFB38A"), rgb("8EDCC0"), rgb("C9B2F2"), rgb("FF8FA6")
local PAPER = rgb("F3E4CF")
local player = Players.LocalPlayer
local state

local function make(class: string, props, kids): any
	local o = Instance.new(class) :: any
	for k, v in props do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in kids or {} do
		c.Parent = o
	end
	o.Parent = props.Parent
	return o
end
local function round(r) return make("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function line(c, t) return make("UIStroke", { Color = c, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function label(props)
	local base = { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = INK, TextSize = 16, RichText = true, TextWrapped = true }
	for k, v in props do base[k] = v end
	return make("TextLabel", base)
end
local function button(props, click)
	local base = { AutoButtonColor = true, Font = Enum.Font.GothamBlack, TextColor3 = INK, TextSize = 16, BackgroundColor3 = APRICOT, BorderSizePixel = 0, TextWrapped = true }
	for k, v in props do base[k] = v end
	local b = make("TextButton", base, { round(12) })
	b.Activated:Connect(click)
	return b
end

local gui = make("ScreenGui", { Name = "EggCrew", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, Parent = player:WaitForChild("PlayerGui") })
UI.gui = gui
local function scaled(props, kids)
	local f = make("Frame", props, kids)
	make("UIScale", { Name = "Auto", Parent = f })
	return f
end
local autos = {}
local function track(f) table.insert(autos, f:FindFirstChild("Auto")); return f end

--------------------------------------------------------------- 상단 현황 띠
local top = track(scaled({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(470, 50), BackgroundColor3 = INK, BackgroundTransparency = 0.12, Parent = gui }, { round(25), line(APRICOT, 2) }))
local cashText = label({ Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(150, 50), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb("FFE08A"), TextSize = 19, Parent = top })
local speedText = label({ Position = UDim2.fromOffset(166, 0), Size = UDim2.fromOffset(150, 50), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb("A7F0DA"), TextSize = 19, Parent = top })
local skyText = label({ Position = UDim2.fromOffset(316, 0), Size = UDim2.fromOffset(140, 50), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = rgb("DCD0FF"), TextSize = 16, Parent = top })

--------------------------------------------------------------- 기척 눈금 (둥지 근처에서만)
local noise = track(scaled({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 66), Size = UDim2.fromOffset(260, 30), BackgroundColor3 = INK, BackgroundTransparency = 0.15, Visible = false, Parent = gui }, { round(15) }))
local noiseFill = make("Frame", { Position = UDim2.fromOffset(4, 4), Size = UDim2.new(0, 0, 1, -8), BackgroundColor3 = MINT, BorderSizePixel = 0, Parent = noise }, { round(11) })
local noiseText = label({ Size = UDim2.fromScale(1, 1), TextColor3 = CREAM, TextSize = 14, Text = "기척", ZIndex = 3, Parent = noise })
function UI.noise(n: number)
	noise.Visible = n > 0
	noiseFill.Size = UDim2.new(n / 100, n > 0 and -8 or 0, 1, -8)
	noiseFill.BackgroundColor3 = MINT:Lerp(rgb("FF6B6B"), n / 100)
	noiseText.Text = n >= 70 and "들키겠어! 살금살금…" or "기척"
end

--------------------------------------------------------------- 알림
local toasts = track(scaled({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 102), Size = UDim2.fromOffset(460, 160), BackgroundTransparency = 1, Parent = gui }))
make("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = toasts })
local toastCount = 0
local TONE = { info = CREAM, good = rgb("C9F5DF"), bad = rgb("FFD0D0"), rare = rgb("E4D6FF") }
function UI.notify(message: string, tone: string)
	toastCount += 1
	local t = label({ Name = "Toast", LayoutOrder = toastCount, Size = UDim2.fromOffset(440, 34), BackgroundTransparency = 0.05, BackgroundColor3 = TONE[tone] or CREAM, Text = message, TextSize = 15, TextScaled = false, Parent = toasts })
	round(17).Parent = t
	local live = {}
	for _, c in toasts:GetChildren() do
		if c.Name == "Toast" then table.insert(live, c) end
	end
	table.sort(live, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	while #live > 4 do
		table.remove(live, 1):Destroy()
	end
	task.delay(3.4, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.45)
			t:Destroy()
		end
	end)
end

--------------------------------------------------------------- 패널 공통
local shade = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(620, 400), BackgroundColor3 = CREAM, Visible = false, ZIndex = 10, Active = true, Parent = gui }, { round(22), line(INK, 4), make("UIScale", { Name = "Auto" }) })
track(shade)
local title = label({ Position = UDim2.fromOffset(24, 10), Size = UDim2.new(1, -100, 0, 40), TextSize = 25, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11, Parent = shade })
local note = label({ Position = UDim2.fromOffset(24, 48), Size = UDim2.new(1, -48, 0, 24), TextSize = 14, TextColor3 = rgb("7A6E92"), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11, Parent = shade })
local body = make("ScrollingFrame", { Position = UDim2.fromOffset(18, 78), Size = UDim2.new(1, -36, 1, -94), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 7, ScrollBarImageColor3 = INK, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 11, Parent = shade })
local current: string? = nil
local signature = ""
button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(42, 38), Text = "✕", BackgroundColor3 = ROSE, ZIndex = 12, Parent = shade }, function() UI.close() end)

-- 3D 미리보기
local function preview(parent, model: Model, size: UDim2, pos: UDim2, dark: boolean?)
	local vp = make("ViewportFrame", { Size = size, Position = pos, BackgroundTransparency = 1, ZIndex = 13, Ambient = Color3.fromRGB(200, 190, 210), LightColor = Color3.new(1, 0.95, 0.88), LightDirection = Vector3.new(0.4, -1, 0.7), Parent = parent })
	if dark then vp.ImageColor3 = Color3.new(0, 0, 0); vp.ImageTransparency = 0.72 end
	model.Parent = vp
	local cam = make("Camera", { FieldOfView = 36, CFrame = CFrame.lookAt(Vector3.new(-3.6, 3.6, -7.2), Vector3.new(0, 1.65, 0)), Parent = vp })
	vp.CurrentCamera = cam
	return vp
end
UI.preview = preview

local function clear(grid: Vector2?)
	body:ClearAllChildren()
	make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingLeft = UDim.new(0, 5), PaddingBottom = UDim.new(0, 8), Parent = body })
	if grid then
		make("UIGridLayout", { CellSize = UDim2.fromOffset(grid.X, grid.Y), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	else
		make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	end
end
local function row(order: number, icon: string, name: string, desc: string, btn: string, color: Color3, click)
	local f = make("Frame", { LayoutOrder = order, Size = UDim2.new(1, -12, 0, 70), BackgroundColor3 = PAPER, ZIndex = 11, Parent = body }, { round(16) })
	label({ Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(56, 70), Text = icon, TextSize = 34, ZIndex = 12, Parent = f })
	label({ Position = UDim2.fromOffset(70, 8), Size = UDim2.new(1, -230, 0, 28), Text = name, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = f })
	label({ Position = UDim2.fromOffset(70, 36), Size = UDim2.new(1, -230, 0, 24), Text = desc, TextSize = 14, TextColor3 = rgb("7A6E92"), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = f })
	button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(136, 44), Text = btn, BackgroundColor3 = color, ZIndex = 12, Parent = f }, click)
end
local GRAY = rgb("D3C8BC")
local function price(cost: number): (string, Color3)
	return "✦ " .. fmt(cost), state.data.cash >= cost and MINT or GRAY
end

local Pages = {}
-- 각 페이지: 제목, 내용이 바뀌었는지 판별하는 서명, 그리기
Pages.Nest = { "🐾 나의 친구들", function(d) return #d.critters .. ":" .. d.nextId .. ":" .. d.pen .. ":" .. (d.critters[1] and d.critters[1].id or 0) end, function(d)
	local cap = Config.Pen[d.pen].cap
	note.Text = string.format("쉼터 %d/%d · 보관 %d/%d — 수입이 높은 친구부터 자동으로 쉼터에 나와요", math.min(#d.critters, cap), cap, #d.critters, Config.MaxStorage)
	clear(Vector2.new(134, 176))
	for i, c in d.critters do
		local q, _, rank = Config.species(c.s)
		local f = make("Frame", { LayoutOrder = i, BackgroundColor3 = i <= cap and PAPER or rgb("DDD5E6"), ZIndex = 11, Parent = body }, { round(16), line(Config.Rarity[rank].color, 3) })
		preview(f, Models.critter(q, 1, c.m), UDim2.new(1, 0, 0, 92), UDim2.fromOffset(0, 2))
		label({ Position = UDim2.fromOffset(4, 92), Size = UDim2.new(1, -8, 0, 22), Text = Config.critterName(c.s, c.m), TextSize = 13, ZIndex = 14, Parent = f })
		label({ Position = UDim2.fromOffset(4, 113), Size = UDim2.new(1, -8, 0, 20), Text = (i <= cap and "✦" .. fmt(Config.critterIncome(c.s, c.m)) .. "/초" or "쉬는 중"), TextSize = 13, TextColor3 = rgb("4E8C77"), ZIndex = 14, Parent = f })
		local armed = false
		local b
		b = button({ Position = UDim2.new(0, 8, 1, -38), Size = UDim2.new(1, -16, 0, 30), Text = "보내기 ✦" .. fmt(Config.sellPrice(c.s, c.m)), TextSize = 12, BackgroundColor3 = APRICOT, ZIndex = 14, Parent = f }, function()
			if armed then
				Action:FireServer("sell", c.id)
			else
				armed = true
				b.Text, b.BackgroundColor3 = "정말 보낼까요?", ROSE
			end
		end)
	end
	if #d.critters > cap then
		button({ LayoutOrder = 999, Text = "쉬는 친구\n모두 보내기", BackgroundColor3 = LILAC, ZIndex = 11, Parent = body }, function() Action:FireServer("sellSpare") end)
	elseif #d.critters == 0 then
		label({ LayoutOrder = 1, Text = "아직 없어요!\n알을 훔쳐 와서\n부화시켜 보세요", TextSize = 15, ZIndex = 11, Parent = body })
	end
end }

Pages.Index = { "📖 구름섬 도감", function(d) local n = 0 for k, v in d.index do n += 1 + v * 100 end return tostring(n) end, function(d)
	local n = 0
	for _ in d.index do n += 1 end
	note.Text = string.format("발견 %d/32 · 구역 하나를 모두 채울 때마다 수입 +10%% (현재 ×%.1f)", n, Config.indexBonus(d.index))
	clear(Vector2.new(134, 130))
	for z, zone in Config.Zones do
		for i, q in zone.species do
			local key = z .. "_" .. i
			local got = d.index[key]
			local f = make("Frame", { LayoutOrder = z * 10 + i, BackgroundColor3 = got and PAPER or rgb("DDD5E6"), ZIndex = 11, Parent = body }, { round(16), line(Config.Rarity[i].color, 3) })
			preview(f, Models.critter(q, 1, got or 0), UDim2.new(1, 0, 0, 86), UDim2.fromOffset(0, 2), not got)
			label({ Position = UDim2.fromOffset(4, 86), Size = UDim2.new(1, -8, 0, 20), Text = got and Config.critterName(key, got) or "???", TextSize = 13, ZIndex = 14, Parent = f })
			label({ Position = UDim2.fromOffset(4, 105), Size = UDim2.new(1, -8, 0, 18), Text = zone.name, TextSize = 12, TextColor3 = rgb("7A6E92"), ZIndex = 14, Parent = f })
		end
	end
end }

local function wealth(d, cost) return d.cash >= cost and "1" or "0" end
Pages.Workshop = { "🛠 바람 공방", function(d)
	local s = d.trainer .. "," .. d.pen .. "," .. d.bag
	for k, list in { trainer = Config.Trainer, pen = Config.Pen, bag = Config.Bag } do
		local nx = list[d[k] + 1]
		s ..= nx and wealth(d, nx.cost) or "-"
	end
	return s
end, function(d)
	note.Text = "별콩 ✦으로 둥지섬을 키워요"
	clear()
	local function up(order, key, list, icon, name, show)
		local cur, nx = list[d[key]], list[d[key] + 1]
		local b, c = "최고 단계", GRAY
		if nx then b, c = price(nx.cost) end
		row(order, icon, name .. " " .. d[key] .. "단", nx and show(cur) .. "  →  " .. show(nx) or show(cur), b, c, function() Action:FireServer("upgrade", key) end)
	end
	up(1, "trainer", Config.Trainer, "🌀", "바람 물레", function(t) return "훈련 ×" .. fmt(t.mult) end)
	up(2, "pen", Config.Pen, "🏡", "꽃밭 쉼터", function(t) return "친구 " .. t.cap .. "마리" end)
	up(3, "bag", Config.Bag, "🎒", "알 배낭", function(t) return "알 " .. t.cap .. "개" end)
end }

Pages.RibbonShop = { "🎀 리본 가게", function(d) local nx = Config.Ribbons[d.ribbon + 1] return d.ribbon .. (nx and wealth(d, nx.cost) or "-") end, function(d)
	note.Text = "달릴 때 흩날리는 리본. 훈련 효율이 올라가요"
	clear()
	for i, r in Config.Ribbons do
		if i > 0 then
			local b, c = "차례대로 열려요", GRAY
			if i <= d.ribbon then b, c = i == d.ribbon and "착용 중" or "보유", LILAC
			elseif i == d.ribbon + 1 then b, c = price(r.cost) end
			row(i, "🎀", string.format('<font color="#%s">■</font><font color="#%s">■</font> %s', r.a, r.b, r.name), "훈련 ×" .. r.mult, b, c, function()
				if i == state.data.ribbon + 1 then Action:FireServer("ribbon") end
			end)
		end
	end
end }

Pages.Belfry = { "🔔 승천 종탑", function(d) return d.rebirth .. (d.speed >= Config.rebirthNeed(d.rebirth) and "1" or "0") end, function(d)
	local need = Config.rebirthNeed(d.rebirth)
	note.Text = "종을 울리면 새 출발! 대신 영원히 강해져요"
	clear()
	row(1, "🔔", "승천 " .. d.rebirth .. "회 → " .. d.rebirth + 1 .. "회", "질주력 " .. fmt(need) .. " 필요", "종 울리기", d.speed >= need and MINT or GRAY, function() Action:FireServer("rebirth") end)
	row(2, "✨", "얻는 것", string.format("수입·훈련 ×%.1f → ×%.1f", Config.rebirthMult(d.rebirth), Config.rebirthMult(d.rebirth + 1)), "영구", LILAC, function() end)
	row(3, "🍃", "사라지는 것", "질주력과 별콩 (친구·강화·리본은 그대로)", "초기화", ROSE, function() end)
end }

local function draw(force: boolean?)
	if not current or not state then return end
	local page = Pages[current]
	local sig = current .. page[2](state.data)
	if force or sig ~= signature then
		signature = sig
		title.Text = page[1]
		page[3](state.data)
	end
end
function UI.open(id: string)
	if current == id then UI.close() return end
	current = id
	body.CanvasPosition = Vector2.zero
	shade.Visible = true
	draw(true)
end
function UI.close()
	current = nil
	shade.Visible = false
	body:ClearAllChildren()
end

--------------------------------------------------------------- 오른쪽 둥근 버튼
local dock = track(scaled({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 64), Size = UDim2.fromOffset(122, 190), BackgroundTransparency = 1, Parent = gui }))
make("UIGridLayout", { CellSize = UDim2.fromOffset(56, 56), CellPadding = UDim2.fromOffset(8, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = dock })
local sneakButton
local function dockButton(order, icon, name, color, click)
	local b = button({ LayoutOrder = order, Text = "", BackgroundColor3 = color, Parent = dock }, click)
	b:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
	line(INK, 3).Parent = b
	label({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 3), Text = icon, TextSize = 23, Parent = b })
	label({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 1, -21), Text = name, TextSize = 11, Parent = b })
	return b
end
dockButton(1, "🐾", "친구들", APRICOT, function() UI.open("Nest") end)
dockButton(2, "📖", "도감", MINT, function() UI.open("Index") end)
dockButton(3, "🛠", "공방", rgb("FFE08A"), function() UI.open("Workshop") end)
dockButton(4, "🎀", "리본", rgb("F7A8C4"), function() UI.open("RibbonShop") end)
dockButton(5, "🏠", "귀환", rgb("9ED8E8"), function() Action:FireServer("home") end)
function UI.toggleSneak()
	if state then Action:FireServer("sneak", not state.sneak) end
end
sneakButton = dockButton(6, "🤫", "살금", CREAM, UI.toggleSneak)

--------------------------------------------------------------- 목표 안내
local goal = track(scaled({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.fromOffset(280, 56), BackgroundColor3 = CREAM, BackgroundTransparency = 0.06, Parent = gui }, { round(16), line(INK, 2) }))
label({ Position = UDim2.fromOffset(12, 5), Size = UDim2.new(1, -20, 0, 16), Text = "다음 할 일", TextSize = 12, TextColor3 = rgb("C2703F"), TextXAlignment = Enum.TextXAlignment.Left, Parent = goal })
local goalText = label({ Position = UDim2.fromOffset(12, 21), Size = UDim2.new(1, -20, 0, 32), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Parent = goal })

-- 반환: 문구, 안내선 목적지("gate" | "home" | "trainer" | nil)
function UI.goal(s): (string, string?)
	local d = s.data
	if s.carry > 0 then return "알을 안고 내 둥지섬까지 달려요!", "home" end
	if #d.critters == 0 and #d.eggs == 0 then return "원정길 첫 섬, 찻잎 정원에서 알을 훔쳐요. ‘살금’으로 다가가면 유리해요", "gate" end
	if #d.critters == 0 then return "알이 부화하길 기다리며 바람 물레에서 훈련해요", "trainer" end
	if d.speed < 40 then return "바람 물레에 올라 질주력을 키워요", "trainer" end
	if d.trainer < 8 and d.cash >= Config.Trainer[d.trainer + 1].cost then return "바람 물레를 강화할 수 있어요 → 공방" end
	if d.ribbon < #Config.Ribbons and d.cash >= Config.Ribbons[d.ribbon + 1].cost then return "새 리본을 살 수 있어요 → 리본" end
	if d.pen < #Config.Pen and d.cash >= Config.Pen[d.pen + 1].cost then return "쉼터를 넓힐 수 있어요 → 공방" end
	for z, zone in Config.Zones do
		if d.speed < zone.need then return string.format("질주력 %s로 %s에 도전!", fmt(zone.need), zone.name) end
	end
	if d.speed >= Config.rebirthNeed(d.rebirth) then return "종탑에서 승천할 준비가 됐어요!" end
	return "도감 32종을 모두 채워 보세요"
end

function UI.update(s)
	state = s
	local d = s.data
	cashText.Text = "✦ " .. fmt(d.cash) .. string.format('  <font size="13">+%s/초</font>', fmt(s.income))
	speedText.Text = "🌀 " .. fmt(d.speed) .. string.format('  <font size="13">×%s</font>', fmt(s.gain))
	sneakButton.BackgroundColor3 = s.sneak and LILAC or CREAM
	goalText.Text = (UI.goal(s))
	draw()
end
function UI.clock()
	local left = math.max(0, math.ceil((workspace:GetAttribute("NextEvent") or 0) - workspace:GetServerTimeNow()))
	skyText.Text = string.format("%s %d:%02d", workspace:GetAttribute("StarRain") and "🌠 별비" or "🌙 별비까지", left // 60, left % 60)
end

--------------------------------------------------------------- 연출
function UI.pop(content: string, color: Color3)
	local x = 0.5 + (math.random() - 0.5) * 0.16
	local t = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.44), Size = UDim2.fromOffset(160, 30), Text = content, TextSize = 22, TextColor3 = color, Parent = gui })
	make("UIStroke", { Color = INK, Thickness = 2, Parent = t })
	TweenService:Create(t, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(x, 0.32), TextTransparency = 1 }):Play()
	task.delay(0.85, function() t:Destroy() end)
end
function UI.flash(color: Color3, seconds: number)
	local f = make("Frame", { Size = UDim2.new(1, 0, 1, 120), Position = UDim2.fromOffset(0, -80), BackgroundColor3 = color, BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 40, Parent = gui })
	TweenService:Create(f, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
	task.delay(seconds + 0.05, function() f:Destroy() end)
end

local queue, showing = {}, false
local function reveal(info)
	local q, z, rank = Config.species(info.s)
	local zone, rar = Config.Zones[z], Config.Rarity[rank]
	local card = make("Frame", { Name = "Reveal", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 260), Size = UDim2.fromOffset(250, 210), BackgroundColor3 = INK, BackgroundTransparency = 0.08, ZIndex = 20, Parent = gui }, { round(24), line(rar.color, 4), make("UIScale", { Scale = UI.scale }) })
	local egg = preview(card, Models.egg(rgb(zone.egg), rgb(zone.spot), rar.color, 1.15, info.m), UDim2.new(1, 0, 0, 140), UDim2.fromOffset(0, 4))
	egg.ZIndex = 21
	local t1 = label({ Position = UDim2.fromOffset(8, 146), Size = UDim2.new(1, -16, 0, 28), Text = "두근두근…", TextSize = 20, TextColor3 = CREAM, ZIndex = 22, Parent = card })
	local t2 = label({ Position = UDim2.fromOffset(8, 174), Size = UDim2.new(1, -16, 0, 24), Text = "", TextSize = 14, TextColor3 = rar.color, ZIndex = 22, Parent = card })
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 1, -74) }):Play()
	for i = 1, 8 do
		egg.Rotation = (i % 2 == 0 and 1 or -1) * (3 + i)
		task.wait(0.09)
	end
	egg:Destroy()
	local vp = preview(card, Models.critter(q, 1, info.m), UDim2.new(1, 0, 0, 140), UDim2.fromOffset(0, 4))
	vp.ZIndex = 21
	t1.Text = Config.critterName(info.s, info.m) .. (info.new and ' <font color="#FFE08A">NEW</font>' or "")
	t2.Text = rar.name .. " · ✦" .. fmt(Config.critterIncome(info.s, info.m)) .. "/초"
	UI.sound("reveal", 0.8 + rank * 0.15)
	task.wait(1.7)
	TweenService:Create(card, TweenInfo.new(0.3), { Position = UDim2.new(0.5, 0, 1, 260) }):Play()
	task.wait(0.32)
	card:Destroy()
end
function UI.hatch(info)
	table.insert(queue, info)
	if showing then return end
	showing = true
	while #queue > 0 do
		reveal(table.remove(queue, 1))
	end
	showing = false
end

--------------------------------------------------------------- 화면 크기 대응
UI.scale = 1
local function fit()
	local cam = workspace.CurrentCamera
	local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
	if v.X < 10 then return end
	UI.scale = math.clamp(math.min(v.X / 1000, v.Y / 600), 0.55, 1.35)
	for _, s in autos do s.Scale = UI.scale end
	noise.Position = UDim2.new(0.5, 0, 0, 10 + 56 * UI.scale)
	toasts.Position = UDim2.new(0.5, 0, 0, 14 + 90 * UI.scale)
	dock.Position = UDim2.new(1, -10, 0, 10 + 56 * UI.scale)
	-- 휴대폰에서는 조이스틱과 겹치지 않게 목표 안내를 왼쪽 위로 옮긴다
	local small = v.Y < 520
	goal.AnchorPoint = Vector2.new(0, small and 0 or 1)
	goal.Position = small and UDim2.new(0, 8, 0, 40) or UDim2.new(0, 12, 1, -12)
end
function UI.watchScreen()
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
UI.sound = function(_, _) end
return UI
