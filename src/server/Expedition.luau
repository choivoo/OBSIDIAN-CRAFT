-- 원정: 둥지의 알, 기척, 수호자 AI, 운반/분실, 베개와 젤리 덫, 별비 이벤트
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = RS:WaitForChild("Remotes")
local Nest = require(script.Parent:WaitForChild("Nest"))

local Expedition = {}
local G = Config.Guard
local World = workspace:WaitForChild("World")
local rng = Random.new()
local zones = {}
Expedition.zones = zones
Expedition.starRain = false

local Pickups = Instance.new("Folder")
Pickups.Name = "Pickups"
Pickups.Parent = workspace

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function rollEgg(z: number)
	local total, pick = 0, 0
	for _, r in Config.Rarity do
		total += r.weight
	end
	local x = rng:NextNumber(0, total)
	for i, r in Config.Rarity do
		x -= r.weight
		pick = i
		if x <= 0 then
			break
		end
	end
	local luck = Expedition.starRain and Config.Event.Luck or 1
	local roll = rng:NextNumber()
	local m = 0
	if roll < Config.Mutation[2].chance * luck then
		m = 2
	elseif roll < (Config.Mutation[1].chance + Config.Mutation[2].chance) * luck then
		m = 1
	end
	return z .. "_" .. pick, m
end
Expedition.rollEgg = rollEgg

local function prompt(parent: Instance, action: string, object: string, hold: number, dist: number): ProximityPrompt
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText, pr.ObjectText = action, object
	pr.HoldDuration, pr.MaxActivationDistance = hold, dist
	pr.RequiresLineOfSight = false
	pr.Parent = parent
	return pr
end
Expedition.prompt = prompt

local function eggName(s: string, m: number): string
	local _, z, i = Config.species(s)
	local mu = Config.Mutation[m].name
	return Config.Rarity[i].name .. " " .. (mu ~= "" and mu .. " " or "") .. Config.Zones[z].name .. " 알"
end

-- 머리 위에 들고 있는 알 모형을 다시 만든다
function Expedition.refreshCarry(p)
	local char, root = p.player.Character, Nest.root(p)
	p.player:SetAttribute("Carrying", #p.carry)
	p.dirty = true
	if not char or not root then
		return
	end
	local old = char:FindFirstChild("CarriedEggs")
	if old then
		old:Destroy()
	end
	if #p.carry == 0 then
		return
	end
	local holder = Instance.new("Model")
	holder.Name = "CarriedEggs"
	for i, e in p.carry do
		local m = Nest.eggModel(e.s, e.m, 0.9)
		m:PivotTo(root.CFrame * CFrame.new(0, 2.6 + (i - 1) * 2, 0))
		for _, part in m:GetChildren() do
			if part:IsA("BasePart") then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = root, part
				w.Parent = part
				part.Anchored = false
			end
		end
		m.Parent = holder
	end
	holder.Parent = char
end

local function give(p, s: string, m: number, from: Vector3): boolean
	if #p.carry >= Config.Bag[p.data.bag].cap then
		Nest.notify(p.player, "배낭이 가득 찼어요 (공방에서 늘릴 수 있어요)", "bad")
		return false
	end
	table.insert(p.carry, { s = s, m = m, from = from, at = os.clock() })
	Expedition.refreshCarry(p)
	return true
end

function Expedition.lose(p, scatter: boolean?)
	local root = Nest.root(p)
	if scatter and root then
		for _, e in p.carry do
			local a = rng:NextNumber(0, math.pi * 2)
			local m = Nest.eggModel(e.s, e.m, 1)
			m:PivotTo(CFrame.new(root.Position + Vector3.new(math.cos(a) * 5, -3, math.sin(a) * 5)))
			m.Parent = Pickups
			local pr = prompt(m.PrimaryPart :: BasePart, "줍기", eggName(e.s, e.m), 0.25, 9)
			pr.Triggered:Connect(function(player)
				local q = Nest.profiles[player]
				if q and not q.caught and m.Parent and give(q, e.s, e.m, m:GetPivot().Position) then
					m:Destroy()
				end
			end)
			Debris:AddItem(m, 20)
		end
	end
	table.clear(p.carry)
	Expedition.refreshCarry(p)
end

local function respawnEgg(zone, slot: number)
	local spot = zone.model["Egg" .. slot]
	local s, m = rollEgg(zone.index)
	local model = Nest.eggModel(s, m, 1.25)
	model:PivotTo(CFrame.new(spot.Position))
	model.Name = "NestEgg" .. slot
	model.Parent = zone.model
	local _, _, rank = Config.species(s)
	local pr = prompt(model.PrimaryPart :: BasePart, "훔치기", eggName(s, m), 0.35, 9)
	zone.eggs[slot] = { s = s, m = m, model = model, prompt = pr }
	pr.Triggered:Connect(function(player)
		Expedition.steal(player, zone, slot)
	end)
	if rank == 4 or m == 2 then
		Remotes.Notify:FireAllClients(Config.Zones[zone.index].name .. "에 " .. eggName(s, m) .. " 등장!", "rare")
	end
end

function Expedition.steal(player: Player, zone, slot: number)
	local p, egg = Nest.profiles[player], zone.eggs[slot]
	local root = p and Nest.root(p)
	if not p or not egg or not root or p.caught then
		return
	end
	if (root.Position - egg.model:GetPivot().Position).Magnitude > 16 then
		return
	end
	if not give(p, egg.s, egg.m, egg.model:GetPivot().Position) then
		return
	end
	zone.eggs[slot] = nil
	egg.model:Destroy()
	task.delay(Config.EggRespawn, respawnEgg, zone, slot)
	-- 조용할수록 수호자가 늦게 깨어난다
	local head = G.HeadMax - (G.HeadMax - G.HeadMin) * math.clamp(p.noise / 100, 0, 1)
	if Expedition.starRain then
		head *= 0.6
	end
	Expedition.alert(zone, p, head / zone.speed)
	Remotes.Fx:FireClient(player, "steal", head / zone.speed)
end

local function mood(zone, state: string)
	if zone.state ~= state then
		zone.state = state
		zone.model:SetAttribute("State", state)
	end
end

function Expedition.alert(zone, p, delay: number)
	zone.thieves[p] = true
	if zone.state == "sleep" or zone.state == "return" then
		mood(zone, "alert")
		zone.wakeAt = os.clock() + delay
	elseif zone.state == "alert" then
		zone.wakeAt = math.min(zone.wakeAt, os.clock() + delay)
	end
end

function Expedition.caught(p, message: string)
	if p.caught then
		return
	end
	p.caught = true
	p.noise = 0
	for _, zone in zones do
		zone.thieves[p] = nil
	end
	local had = #p.carry
	Expedition.lose(p)
	Nest.applySpeed(p)
	Nest.notify(p.player, message .. (had > 0 and " 알을 빼앗겼어요…" or ""), "bad")
	Remotes.Fx:FireClient(p.player, "caught")
	task.delay(1.1, function()
		p.caught = false
		if Nest.profiles[p.player] == p then
			Nest.sendHome(p)
			Nest.applySpeed(p)
		end
	end)
end

-- 매 프레임: 수호자 이동
function Expedition.step(dt: number)
	local now = os.clock()
	for _, zone in zones do
		local target, best = nil, math.huge
		for p in zone.thieves do
			local root = Nest.profiles[p.player] == p and Nest.root(p)
			local hum = root and root.Parent:FindFirstChildOfClass("Humanoid")
			if not root or p.caught or not hum or hum.Health <= 0 or flat(root.Position - zone.home.Position).Magnitude > G.Leash then
				zone.thieves[p] = nil
				if root and not p.caught and #p.carry > 0 then
					Nest.notify(p.player, Config.Zones[zone.index].guard .. "을(를) 따돌렸어요!", "good")
				end
			else
				local d = flat(root.Position - zone.pos).Magnitude
				if d < best then
					target, best = p, d
				end
			end
		end
		if zone.state == "alert" then
			if not target then
				mood(zone, "return")
			elseif now >= zone.wakeAt then
				mood(zone, "chase")
			end
		elseif zone.state == "chase" and not target then
			mood(zone, "return")
		end
		if zone.state == "chase" and target then
			local at = (Nest.root(target) :: BasePart).Position
			local goal = Vector3.new(at.X, math.clamp(at.Y - 3, zone.home.Y - 12, zone.home.Y + 12), at.Z)
			local delta = goal - zone.pos
			local step = math.min(delta.Magnitude, zone.speed * dt)
			if delta.Magnitude > 0.01 then
				zone.pos += delta.Unit * step
			end
			if flat(delta).Magnitude > 0.5 then
				zone.root.CFrame = CFrame.lookAt(zone.pos, zone.pos + flat(delta))
			end
			if flat(at - zone.pos).Magnitude < G.CatchRadius and math.abs(at.Y - zone.pos.Y) < 16 then
				Expedition.caught(target, Config.Zones[zone.index].guard .. "에게 붙잡혔어요!")
			end
		elseif zone.state == "return" then
			local delta = zone.home.Position - zone.pos
			local step = 40 * dt
			if delta.Magnitude <= step then
				zone.pos = zone.home.Position
				zone.root.CFrame = zone.home
				mood(zone, "sleep")
			else
				zone.pos += delta.Unit * step
				zone.root.CFrame = CFrame.lookAt(zone.pos, zone.pos + flat(delta))
			end
		end
	end
end

-- 0.1초마다: 기척, 배달, 추락 확인
function Expedition.sense(p, dt: number)
	local root = Nest.root(p)
	if not root or p.caught then
		return
	end
	local near
	for _, zone in zones do
		if flat(root.Position - zone.home.Position).Magnitude < G.NoiseRadius and math.abs(root.Position.Y - zone.home.Y) < 25 then
			near = zone
		end
	end
	local v = flat(root.AssemblyLinearVelocity).Magnitude
	if near and v > Config.SneakSpeed + 3 then
		p.noise = math.min(100, p.noise + 45 * dt)
	else
		p.noise = math.max(0, p.noise - (near and 14 or 40) * dt)
	end
	if near and p.noise >= 100 and not near.thieves[p] then
		Expedition.alert(near, p, G.HeadMin / near.speed)
	end
	local shown = math.floor(p.noise / 4) * 4
	if p.shownNoise ~= shown then
		p.shownNoise = shown
		p.player:SetAttribute("Noise", shown)
	end

	if root.Position.Y < -40 then
		Expedition.caught(p, "구름 아래로 떨어졌어요!")
		return
	end
	if #p.carry > 0 then
		local home = p.plot.Base.Position
		if flat(root.Position - home).Magnitude < 40 and root.Position.Y > -5 then
			-- 비정상 순간이동 방지: 직선거리를 최고 속도의 1.6배로도 못 올 시간이면 무효
			for i = #p.carry, 1, -1 do
				local e = p.carry[i]
				local fastest = Config.walkSpeed(p.data.speed) * 1.6 + 10
				if os.clock() - e.at < flat(e.from - home).Magnitude / fastest - 1 then
					table.remove(p.carry, i)
				end
			end
			if #p.data.eggs >= Config.MaxEggs then
				if os.clock() - (p.fullWarn or 0) > 4 then
					p.fullWarn = os.clock()
					Nest.notify(p.player, "부화 둥지가 가득 찼어요. 부화를 기다려요!", "bad")
				end
			else
				Nest.deliver(p)
			end
			Expedition.refreshCarry(p)
		end
	end
end

local function inHub(pos: Vector3): boolean
	return flat(pos).Magnitude < 222
end

local function pillow(player: Player)
	local p = Nest.profiles[player]
	local root = p and Nest.root(p)
	if not p or not root or p.caught or os.clock() - (p.pillowAt or 0) < 0.9 then
		return
	end
	p.pillowAt = os.clock()
	Remotes.Fx:FireAllClients("swing", player)
	if inHub(root.Position) then
		return
	end
	for _, q in Nest.profiles do
		local other = q ~= p and not q.caught and Nest.root(q)
		if other then
			local off = other.Position - root.Position
			if off.Magnitude < 10 and (off.Magnitude < 3 or root.CFrame.LookVector:Dot(off.Unit) > 0.2) and not inHub(other.Position) then
				Remotes.Fx:FireClient(q.player, "knock", (flat(off).Magnitude > 0.1 and flat(off).Unit or root.CFrame.LookVector) * 55 + Vector3.new(0, 32, 0))
				if #q.carry > 0 then
					Expedition.lose(q, true)
					Nest.notify(q.player, player.DisplayName .. "님의 베개에 맞아 알을 떨어뜨렸어요!", "bad")
				end
			end
		end
	end
end

local function trap(player: Player)
	local p = Nest.profiles[player]
	local root = p and Nest.root(p)
	if not p or not root or p.caught then
		return
	end
	local wait = 12 - (os.clock() - (p.trapAt or -99))
	if wait > 0 then
		Nest.notify(player, "젤리가 굳는 중… " .. math.ceil(wait) .. "초")
		return
	end
	if inHub(root.Position) then
		Nest.notify(player, "마을에서는 덫을 놓을 수 없어요", "bad")
		return
	end
	p.trapAt = os.clock()
	local j = Instance.new("Part")
	j.Name = "Jelly"
	j.Shape = Enum.PartType.Cylinder
	j.Size = Vector3.new(0.7, 8, 8)
	j.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.7, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	j.Color, j.Material, j.Transparency = Color3.fromRGB(140, 255, 217), Enum.Material.Glass, 0.25
	j.Anchored, j.CanCollide = true, false
	j.Parent = Pickups
	j.Touched:Connect(function(hit)
		local other = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
		local q = other and Nest.profiles[other]
		if q and q ~= p and j.Parent then
			j:Destroy()
			q.slowUntil = os.clock() + 3
			Nest.applySpeed(q)
			Nest.notify(q.player, "으악, 젤리 덫! 3초간 느려져요", "bad")
			task.delay(3.05, Nest.applySpeed, q)
		end
	end)
	Debris:AddItem(j, 40)
end

function Expedition.bindTools(container: Instance)
	local function hook(tool: Instance)
		if tool:IsA("Tool") and not tool:GetAttribute("Bound") then
			tool:SetAttribute("Bound", true)
			local player = container.Parent :: Player
			tool.Activated:Connect(function()
				(tool.Name == "푹신 베개" and pillow or trap)(player)
			end)
		end
	end
	container.ChildAdded:Connect(hook)
	for _, t in container:GetChildren() do
		hook(t)
	end
end

function Expedition.start()
	for z, info in Config.Zones do
		local model = World.Zones:WaitForChild("Zone" .. z) :: any
		local zone = {
			index = z, model = model, root = model.Root, home = model.Root.CFrame, pos = model.Root.Position,
			speed = info.guardSpeed, state = "sleep", wakeAt = 0, thieves = {}, eggs = {},
		}
		model:SetAttribute("State", "sleep")
		zones[z] = zone
		for i = 1, 5 do
			respawnEgg(zone, i)
		end
	end
	-- 별비 이벤트 순환
	task.spawn(function()
		while true do
			workspace:SetAttribute("NextEvent", workspace:GetServerTimeNow() + Config.Event.Every - Config.Event.Length)
			workspace:SetAttribute("StarRain", false)
			task.wait(Config.Event.Every - Config.Event.Length)
			Expedition.starRain = true
			workspace:SetAttribute("NextEvent", workspace:GetServerTimeNow() + Config.Event.Length)
			workspace:SetAttribute("StarRain", true)
			Remotes.Notify:FireAllClients("🌠 별비가 내려요! 반짝·별빛 알 확률 5배, 대신 수호자가 더 빨리 깨어나요", "rare")
			for _, zone in zones do
				for i, e in zone.eggs do
					if e.m == 0 and e.model.Parent then
						e.model:Destroy()
						zone.eggs[i] = nil
						respawnEgg(zone, i)
					end
				end
			end
			task.wait(Config.Event.Length)
			Expedition.starRain = false
		end
	end)
end

return Expedition
