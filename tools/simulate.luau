-- 빌드된 rbxl을 모의 Roblox 런타임(가상 시간)에서 실행해 게임 흐름을 검증한다.
-- 물리·렌더링·네트워크는 흉내만 내므로 Studio 플레이 테스트를 대신하지는 않는다.
local roblox, fs, luau, serde, process = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau"), require("@lune/serde"), require("@lune/process")
local V3, CF = roblox.Vector3, require("./cframe")(roblox)
local db = roblox.getReflectionDatabase()
local errors = 0

--------------------------------------------------------------- 가상 시간 스케줄러
local now, queue = 0, {}
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then errors += 1; print("  [오류] " .. tostring(err) .. "\n" .. debug.traceback(co)) end
end
local task = {}
function task.spawn(f, ...) local co = type(f) == "thread" and f or coroutine.create(f); resume(co, ...); return co end
function task.delay(t, f, ...) local a = table.pack(...); table.insert(queue, { at = now + (t or 0), f = function() task.spawn(f, table.unpack(a, 1, a.n)) end }) end
function task.defer(f, ...) task.delay(0, f, ...) end
function task.wait(t) local co = coroutine.running(); local s = now; table.insert(queue, { at = now + math.max(t or 0, 1 / 60), f = function() resume(co, now - s) end }); return coroutine.yield() end

--------------------------------------------------------------- 신호와 인스턴스
local function Signal()
	local list = {}
	return { Connect = function(_, f) local c = { f = f }; list[c] = true; return { Disconnect = function() list[c] = nil end } end,
		Fire = function(_, ...) for c in table.clone(list) do task.spawn(c.f, ...) end end,
		Wait = function() error("Signal:Wait 미지원") end }
end
local propCache = {}
local function propInfo(class, key)
	propCache[class] = propCache[class] or {}
	local hit = propCache[class][key]
	if hit ~= nil then return hit end
	local c, res = class, false
	while c do
		local info = db:GetClass(c)
		if not info then break end
		if info.Properties[key] then res = { default = info.DefaultProperties[key] }; break end
		c = info.Superclass
	end
	propCache[class][key] = res
	return res
end
local function isA(class, want) local c = class; while c do if c == want then return true end; local i = db:GetClass(c); c = i and i.Superclass end return false end
local EVENTS = { ChildAdded = 1, ChildRemoved = 1, Triggered = 1, Activated = 1, Touched = 1, Died = 1, CharacterAdded = 1, PlayerAdded = 1, PlayerRemoving = 1, OnServerEvent = 1, OnClientEvent = 1, Heartbeat = 1, RenderStepped = 1, InputBegan = 1 }
local new
local M = {}
local function raw(o) return rawget(o, "_") end
function M:GetChildren() return table.clone(raw(self).kids) end
function M:GetDescendants() local r = {}; local function f(o) for _, c in raw(o).kids do table.insert(r, c); f(c) end end f(self); return r end
function M:FindFirstChild(n) for _, c in raw(self).kids do if c.Name == n then return c end end return nil end
function M:WaitForChild(n) local c = self:FindFirstChild(n); if not c then error("WaitForChild 실패: " .. n .. " in " .. self.Name) end return c end
function M:FindFirstChildOfClass(n) for _, c in raw(self).kids do if raw(c).class == n then return c end end return nil end
function M:IsA(n) return isA(raw(self).class, n) end
function M:Destroy() self.Parent = nil; raw(self).dead = true; for _, c in self:GetChildren() do c:Destroy() end end
function M:ClearAllChildren() for _, c in self:GetChildren() do c:Destroy() end end
function M:GetAttribute(k) return raw(self).attr[k] end
function M:SetAttribute(k, v) local r = raw(self); if r.attr[k] ~= v then r.attr[k] = v; if r.asig[k] then r.asig[k]:Fire() end end end
function M:GetAttributeChangedSignal(k) local r = raw(self); r.asig[k] = r.asig[k] or Signal(); return r.asig[k] end
function M:GetPropertyChangedSignal() return Signal() end
function M:GetPivot() local pp = self.PrimaryPart; return pp and pp.CFrame or CF.new() end
function M:PivotTo(cf)
	assert(self.PrimaryPart, "PivotTo: PrimaryPart 없음 " .. self.Name)
	local d = cf * self.PrimaryPart.CFrame:Inverse()
	for _, p in self:GetDescendants() do if p:IsA("BasePart") then p.CFrame = d * p.CFrame end end
end
function M:FireServer(...) raw(self).ev.OnServerEvent = raw(self).ev.OnServerEvent or Signal(); raw(self).ev.OnServerEvent:Fire(_G_LOCAL, ...) end
function M:FireClient(p, ...) assert(p, "FireClient 대상 없음"); if p == _G_LOCAL then self.OnClientEvent:Fire(...) end end
function M:FireAllClients(...) self.OnClientEvent:Fire(...) end
function M:Play() end
function M:Stop() end
function M:ChangeState() end
function M:Kick() raw(self).kicked = true end
function M:GetServerTimeNow() return 1000 + now end
local meta = {}
meta.__tostring = function(o) return o.Name end
meta.__index = function(o, k)
	local r = raw(o)
	if k == "Parent" then return r.parent end
	if k == "ClassName" then return r.class end
	if EVENTS[k] then r.ev[k] = r.ev[k] or Signal(); return r.ev[k] end
	if r.props[k] ~= nil then return r.props[k] end
	if k == "Position" and isA(r.class, "BasePart") then return o.CFrame.Position end
	local info = propInfo(r.class, k)
	if info then
		if k == "CFrame" then return CF.new() end
		if k == "AssemblyLinearVelocity" then return V3.zero end
		return info.default
	end
	if M[k] then return M[k] end
	local c = M.FindFirstChild(o, k)
	if c then return c end
	error(k .. " is not a valid member of " .. r.class .. ' "' .. o.Name .. '"', 2)
end
meta.__newindex = function(o, k, v)
	local r = raw(o)
	if k == "Parent" then
		if r.dead and v ~= nil then error("Parent 잠김: " .. o.Name, 2) end
		if r.parent == v then return end
		local old = r.parent
		if old then table.remove(raw(old).kids, table.find(raw(old).kids, o)); r.parent = nil; if raw(old).ev.ChildRemoved then raw(old).ev.ChildRemoved:Fire(o) end end
		r.parent = v
		if v then table.insert(raw(v).kids, o); if raw(v).ev.ChildAdded then raw(v).ev.ChildAdded:Fire(o) end end
		return
	end
	if not propInfo(r.class, k) then error("쓸 수 없는 속성 " .. r.class .. "." .. k, 2) end
	local info = propInfo(r.class, k)
	if info.default ~= nil and v ~= nil and typeof(info.default) ~= typeof(v) then error(("형식 오류 %s.%s: %s ← %s"):format(r.class, k, typeof(info.default), typeof(v)), 2) end
	if k == "Position" and isA(r.class, "BasePart") then local c = o.CFrame; r.props.CFrame = c.Rotation + v; return end
	r.props[k] = v
end
function new(class, name)
	assert(db:GetClass(class), "없는 클래스 " .. class)
	return setmetatable({ _ = { class = class, props = { Name = name or class }, kids = {}, attr = {}, ev = {}, asig = {} } }, meta)
end

--------------------------------------------------------------- rbxl 불러오기
local place = roblox.deserializePlace(fs.readFile("CloudIsleEggCrew.rbxl"))
local MIRROR = { "CFrame", "Size", "Color", "Transparency", "Text", "Source", "CanCollide", "Shape" }
local function mirror(src, parent)
	local o = new(src.ClassName, src.Name)
	for _, k in MIRROR do if propInfo(src.ClassName, k) then local ok, v = pcall(function() return src[k] end); if ok and v ~= nil then raw(o).props[k] = v end end end
	for k, v in src:GetAttributes() do raw(o).attr[k] = v end
	for _, c in src:GetChildren() do mirror(c, o) end
	if src:IsA("Model") then local pp = src.PrimaryPart; if pp then raw(o).props.PrimaryPart = o:FindFirstChild(pp.Name) end end
	o.Parent = parent
	return o
end
local services = {}
for _, s in place:GetChildren() do services[s.ClassName] = mirror(s, nil) end
for _, n in { "Players", "RunService", "SoundService", "UserInputService" } do services[n] = services[n] or new(n) end
local workspace = services.Workspace
local camera = new("Camera"); camera.CFrame = CF.new(0, 20, 0); raw(camera).props.ViewportSize = roblox.Vector2.new(1280, 720); camera.Parent = workspace
raw(workspace).props.CurrentCamera = camera
local L = services.Lighting
for _, k in { "ClockTime", "Brightness", "OutdoorAmbient", "Ambient" } do raw(L).props[k] = place:GetService("Lighting")[k] end
local storeData, gameEvents = {}, {}
services.DataStoreService = { GetDataStore = function() return {
	GetAsync = function(_, k) return storeData[k] and serde.decode("json", storeData[k]) end,
	UpdateAsync = function(_, k, f) storeData[k] = serde.encode("json", f(nil)) end } end }
services.TweenService = { Create = function(_, o, _, goal) for k in goal do assert(propInfo(o.ClassName, k), "트윈 속성 없음 " .. k) end return { Play = function() for k, v in goal do o[k] = v end end } end }
services.Debris = { AddItem = function(_, o, t) task.delay(t, function() if o.Parent then o:Destroy() end end) end }
rawset(services.RunService, "IsStudio", function() return false end)
local P = services.Players
rawset(P, "GetPlayers", function() local r = {}; for _, c in P:GetChildren() do if c.ClassName == "Player" then table.insert(r, c) end end return r end)
rawset(P, "GetPlayerFromCharacter", function(_, ch) for _, p in P:GetPlayers() do if raw(p).props.Character == ch then return p end end return nil end)
local gameMock = { GetService = function(_, n) return services[n] or error("서비스 없음 " .. n) end, BindToClose = function(_, f) gameEvents.close = f end }

local env = {}
for k, v in roblox do env[k] = v end
env.CFrame = CF
env.Instance = { new = function(c) return new(c) end }
env.game, env.workspace, env.task, env.print, env.warn = gameMock, workspace, task, print, function(...) print("  [warn]", ...) end
env.os = { clock = function() return now end, time = function() return 1700000000 + math.floor(now) end }
env.typeof = function(v) return type(v) == "table" and raw(v) and "Instance" or typeof(v) end
env.Random = { new = function() return { NextNumber = function(_, a, b) a, b = a or 0, b or 1; return a + (b - a) * math.random() end } end }
local function stub(...) local t = { ... }; return { new = function(...) return { ... } end } end
env.TweenInfo = stub()
local cache = {}
local function run(s)
	local e = table.clone(env)
	e.script = s
	e.require = function(m) if cache[m] == nil then cache[m] = run(m) end return cache[m] end
	return luau.load(luau.compile(s.Source), { debugName = s.Name, environment = e, injectGlobals = true })()
end

--------------------------------------------------------------- 실행 도우미
local RunS = services.RunService
local frame = 0
local function advance(sec, each)
	local stop = now + sec
	while now < stop do
		now += 1 / 60; frame += 1
		if each then each(1 / 60) end
		RunS.Heartbeat:Fire(1 / 60)
		if frame % 6 == 0 then RunS.RenderStepped:Fire(0.1) end
		local due = {}
		for i = #queue, 1, -1 do if queue[i].at <= now then table.insert(due, 1, table.remove(queue, i)) end end
		for _, q in due do q.f() end
	end
end
local function join(name, id)
	local pl = new("Player", name)
	raw(pl).props.UserId, raw(pl).props.DisplayName = id, name
	new("PlayerGui").Parent = pl
	local bp = new("Backpack"); bp.Parent = pl
	for _, t in services.StarterPack:GetChildren() do new("Tool", t.Name).Parent = bp end
	return pl
end
local function character(pl)
	local ch = new("Model", pl.Name)
	local root = new("Part", "HumanoidRootPart"); root.CFrame = CF.new(0, 3, -32); root.Parent = ch
	local hum = new("Humanoid"); raw(hum).props.Health = 100; hum.Parent = ch
	ch.PrimaryPart = root
	ch.Parent = workspace
	raw(pl).props.Character = ch
	pl.CharacterAdded:Fire(ch)
	return root
end
local passed = 0
local function check(name, ok, extra) if ok then passed += 1 else errors += 1 end print((ok and "  ✓ " or "  ✗ ") .. name .. (extra and ("  (" .. tostring(extra) .. ")") or "")) end
local function find(cls, parent) for _, c in parent:GetDescendants() do if c.ClassName == cls then return c end end return nil end

--------------------------------------------------------------- 시나리오
local me = join("하늘", 11)
_G_LOCAL = me
me.Parent = P
raw(P).props.LocalPlayer = me
local SSS, RS = services.ServerScriptService.Game, services.ReplicatedStorage
local Config = (function() local s = RS.Shared.Config; cache[s] = run(s); return cache[s] end)()
print("서버/클라이언트 시작")
run(SSS.Main)
local SPS = services.StarterPlayer.StarterPlayerScripts
run(SPS.Client)
local Nest, Exp, UI = cache[SSS.Nest], cache[SSS.Expedition], cache[SPS.UI]
local root = character(me)
advance(1.5)
local p = Nest.profiles[me]
local Act = RS.Remotes.Action
local function snap(name) if process.args[1] then
	local function d(o) local r = { c = o.ClassName, n = o.Name, k = {} }
		for _, k in { "Size", "Position", "AnchorPoint", "BackgroundColor3", "BackgroundTransparency", "Text", "TextSize", "TextColor3", "Visible", "ZIndex", "CornerRadius", "Color", "Thickness", "Scale", "CellSize", "CellPadding", "Padding", "TextXAlignment", "LayoutOrder" } do
			if propInfo(o.ClassName, k) then local v = o[k]; local t = typeof(v)
				if t == "UDim2" then v = { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset } elseif t == "UDim" then v = { v.Scale, v.Offset } elseif t == "Vector2" then v = { v.X, v.Y } elseif t == "Color3" then v = "#" .. v:ToHex() elseif type(v) == "userdata" then v = tostring(v):match("[^.]+$") end
				r[k] = v end end
		for _, c in o:GetChildren() do table.insert(r.k, d(c)) end return r end
	fs.writeFile(process.args[1] .. "/" .. name .. ".ui.json", serde.encode("json", d(UI.gui))) end end

check("개인 섬 배정과 이동", p and (root.Position - p.plot.Entry.Position).Magnitude < 1)
check("상태 동기화", #me.PlayerGui:GetChildren() == 1 and UI.gui:GetDescendants()[1] ~= nil)

root.CFrame = CF.new(p.plot.Trainer.Pad.Position + V3.new(0, 3.5, 0))
advance(4)
check("바람 물레 훈련", p.data.speed >= 8, p.data.speed)

local z1 = Exp.zones[1]
local function steal(q, r, zone, slot)
	r.CFrame = CF.new(zone.eggs[slot].model:GetPivot().Position + V3.new(0, 3, 0))
	q.noise = 0
	zone.eggs[slot].prompt.Triggered:Fire(q.player)
end
steal(p, root, z1, 3)
check("알 훔치기", #p.carry == 1 and z1.state == "alert")
check("알을 머리 위에 표시", me.Character:FindFirstChild("CarriedEggs") ~= nil)
advance(8)
check("가만히 있으면 붙잡힘", #p.carry == 0 and (root.Position - p.plot.Entry.Position).Magnitude < 1)
advance(8)
check("수호자 귀가 후 취침", z1.state == "sleep")

-- 권장 질주력으로 섬을 빠져나갈 수 있는지: 조용히(기척 0) / 시끄럽게(기척 100), 권장치 미달
print("구역별 탈출 시뮬레이션")
local function escape(z, stat, noise)
	local zone = Exp.zones[z]
	advance(Config.EggRespawn + 1)
	p.data.speed = stat
	root.CFrame = CF.new(zone.eggs[3].model:GetPivot().Position + V3.new(0, 3, 0))
	p.caught, p.noise, Exp.starRain = false, noise, false
	zone.eggs[3].prompt.Triggered:Fire(me)
	local v = Config.walkSpeed(stat)
	local start = root.Position
	local dirv = V3.new(zone.home.LookVector.X, 0, zone.home.LookVector.Z).Unit
	-- 섬 중심을 거쳐 허브 쪽 다리로 꺾어 나가는 실제 경로
	local center = zone.model.Center.Position; center = V3.new(center.X, start.Y, center.Z)
	local prevC = z == 1 and V3.new(0, start.Y, 0) or Exp.zones[z - 1].model.Center.Position
	prevC = V3.new(prevC.X, start.Y, prevC.Z)
	local pts, i = { center, center + (prevC - center).Unit * 200 }, 1
	for _ = 1, 60 * 20 do
		advance(1 / 60, function(dt)
			if p.caught or not pts[i] then return end
			local d = pts[i] - root.Position
			if d.Magnitude < v * dt then i += 1 else root.CFrame = CF.new(root.Position + d.Unit * v * dt) end
		end)
		if p.caught or #p.carry == 0 then advance(3); return false end
		if not zone.thieves[p] then break end
	end
	Exp.lose(p); p.noise = 0
	advance(6)
	return true
end
for z, info in Config.Zones do
	local quiet, loud = escape(z, info.need, 0), escape(z, info.need, 100)
	local weak = z > 1 and escape(z, Config.Zones[z - 1].need, 0)
	print(("    %d %s  권장 %s(속도 %.0f, 수호자 %d): 조용히=%s 시끄럽게=%s | 이전 구역 수준=%s"):format(z, info.name, Config.fmt(info.need), Config.walkSpeed(info.need), info.guardSpeed, tostring(quiet), tostring(loud), tostring(weak)))
	check(info.name .. " 권장치 조용히 탈출 가능 / 이전 수준은 불가", quiet and not weak and (z > 1 or loud))
end

p.data.speed = 30
steal(p, root, z1, 2); p.carry[1].at = now - 100
local carried = p.carry[1].s
root.CFrame = CF.new(p.plot.Entry.Position); advance(0.5)
check("내 섬에 배달", #p.data.eggs == 1 and #p.carry == 0)
advance(16)
check("부화 → 친구 등록·도감", #p.data.critters == 1 and p.data.index[carried] ~= nil and #p.folder:GetChildren() == 1)
local c0 = p.data.cash; advance(5)
check("초당 수입", p.data.cash > c0, Config.fmt(p.data.cash))

steal(p, root, z1, 4); root.CFrame = CF.new(p.plot.Entry.Position); advance(0.5)
check("순간이동 배달은 무효", #p.data.eggs == 0 and #p.carry == 0)

p.data.cash = 1e12; Act:FireServer("upgrade", "trainer"); Act:FireServer("upgrade", "pen"); Act:FireServer("upgrade", "bag"); Act:FireServer("ribbon")
advance(1)
check("강화·리본 구매", p.data.trainer == 2 and p.data.pen == 2 and p.data.bag == 2 and p.data.ribbon == 1 and root:FindFirstChild("RibbonTrail"))
Act:FireServer("upgrade", "해킹"); Act:FireServer("없는동작"); Act:FireServer("sell", "x"); advance(0.5)
for z = 1, 8 do for i = 1, 4 do table.insert(p.data.critters, { id = p.data.nextId, s = z .. "_" .. i, m = (z + i) % 3 }); p.data.nextId += 1; if z < 7 then p.data.index[z .. "_" .. i] = 0 end end end
Nest.refreshPen(p); advance(0.6)
check("쉼터는 수용량만큼만 배치", #p.folder:GetChildren() == Config.Pen[2].cap)
local n = #p.data.critters
Act:FireServer("sell", p.data.critters[1].id); advance(0.5)
check("한 마리 보내기", #p.data.critters == n - 1)
for _, id in { "Nest", "Index", "Workshop", "RibbonShop", "Belfry" } do UI.open(id); advance(0.5); snap(id); UI.close() end
check("모든 화면 열기", true)
Act:FireServer("sellSpare"); advance(0.5)
check("쉬는 친구 모두 보내기", #p.data.critters == Config.Pen[2].cap)
c0 = p.data.cash; Act:FireServer("gift"); local c1 = p.data.cash; Act:FireServer("gift")
check("우편함 선물은 한 번만", c1 > c0 and p.data.cash == c1)
Act:FireServer("rebirth"); check("질주력 부족 시 승천 거부", p.data.rebirth == 0)
p.data.speed = 5000; Act:FireServer("rebirth"); check("승천", p.data.rebirth == 1 and p.data.speed == 0 and #p.data.critters > 0)

local pl2 = join("바다", 22); pl2.Parent = P; P.PlayerAdded:Fire(pl2)
local r2 = character(pl2); advance(1)
local q = Nest.profiles[pl2]
check("두 번째 플레이어는 다른 섬", q and q.plot ~= p.plot)
local z2 = Exp.zones[2]
steal(p, root, z2, 1)
r2.CFrame = CF.lookAt(root.Position + V3.new(0, 0, 4), root.Position)
pl2.Backpack["푹신 베개"].Activated:Fire()
check("베개로 알 떨어뜨리기", #p.carry == 0 and #workspace.Pickups:GetChildren() >= 1)
r2.CFrame = CF.new(workspace.Pickups:GetChildren()[1]:GetPivot().Position)
find("ProximityPrompt", workspace.Pickups).Triggered:Fire(pl2)
check("떨어진 알 줍기", #q.carry == 1)
pl2.Backpack["젤리 덫"].Activated:Fire()
workspace.Pickups.Jelly.Touched:Fire(root); advance(0.1)
check("젤리 덫 감속", me.Character.Humanoid.WalkSpeed == 10)
root.CFrame = CF.new(300, -60, 0); advance(2)
check("추락 시 귀환", root.Position.Y > -5)
advance(Config.Event.Every)
check("별비 이벤트 순환", workspace:GetAttribute("NextEvent") ~= nil)

Nest.leave(pl2)
check("퇴장 저장과 섬 반납", storeData.u22 ~= nil and q.plot:GetAttribute("Owner") == nil)
gameEvents.close()
local again = cache[SSS.Store].load(11)
check("저장 데이터 복원", #again.critters == #p.data.critters and again.rebirth == 1)
UI.notify("원정 준비 완료! 찻잎 정원으로 출발해요", "good"); UI.noise(60); snap("hud")
print(("\n통과 %d, 실패/오류 %d"):format(passed, errors))
process.exit(errors == 0 and 0 or 1)
