-- 플레이어 프로필, 개인 섬, 경제(훈련·부화·수입·강화·승천)
local RS = game:GetService("ReplicatedStorage")
local Shared, Remotes = RS:WaitForChild("Shared"), RS:WaitForChild("Remotes")
local Config = require(Shared:WaitForChild("Config"))
local Models = require(Shared:WaitForChild("Models"))
local Store = require(script.Parent:WaitForChild("Store"))

local Nest = {}
Nest.profiles = {}
local World = workspace:WaitForChild("World")
local Plots = World:WaitForChild("Plots")
local owners = {}
local rng = Random.new()

function Nest.notify(player: Player, text: string, tone: string?)
	Remotes.Notify:FireClient(player, text, tone or "info")
end

function Nest.root(p): BasePart?
	local char = p.player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Nest.applySpeed(p)
	local char = p.player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local v = Config.walkSpeed(p.data.speed)
	if p.caught then
		v = 0
	elseif p.slowUntil > os.clock() then
		v = 10
	elseif p.training then
		v = 16
	elseif p.sneak then
		v = Config.SneakSpeed
	end
	if math.abs(hum.WalkSpeed - v) > 0.05 then
		hum.WalkSpeed = v
	end
end

function Nest.sync(p)
	p.dirty = false
	Remotes.Sync:FireClient(p.player, {
		data = p.data, plot = p.plot.Name, income = Config.income(p.data), gain = Config.trainGain(p.data),
		carry = #p.carry, sneak = p.sneak, saving = p.canSave,
	})
end

local function hex(c: Color3): string
	return "#" .. c:ToHex()
end

local function tag(parent: Instance, content: string, y: number)
	local g = Instance.new("BillboardGui")
	g.Name = "Tag"
	g.Size = UDim2.fromScale(7, 2.4)
	g.StudsOffsetWorldSpace = Vector3.new(0, y, 0)
	g.MaxDistance = 90
	g.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.RichText, t.TextScaled = true, true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = content
	t.Parent = g
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = Color3.fromRGB(43, 39, 69)
	s.Parent = t
	g.Parent = parent
	return t
end
Nest.tag = tag

function Nest.eggModel(key: string, mutation: number, scale: number): Model
	local _, z, i = Config.species(key)
	local zone = Config.Zones[z]
	return Models.egg(Config.rgb(zone.egg), Config.rgb(zone.spot), Config.Rarity[i].color, scale, mutation)
end

-- 쉼터에는 수입이 높은 순서로 수용량만큼 자동 배치된다
function Nest.refreshPen(p)
	local d = p.data
	table.sort(d.critters, function(a, b)
		local x, y = Config.critterIncome(a.s, a.m), Config.critterIncome(b.s, b.m)
		return x == y and a.id < b.id or x > y
	end)
	local folder = p.folder
	local want = {}
	for i = 1, math.min(#d.critters, Config.Pen[d.pen].cap) do
		want["C" .. d.critters[i].id] = d.critters[i]
	end
	for _, m in folder:GetChildren() do
		if want[m.Name] then
			want[m.Name] = nil
		else
			m:Destroy()
		end
	end
	local center = p.plot.MeadowCenter.CFrame
	for name, c in want do
		local q, z, rank = Config.species(c.s)
		local m = Models.critter(q, 0.95 + rank * 0.16 + z * 0.03, c.m)
		m.Name = name
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(4, 20)
		m:PivotTo(center * CFrame.new(math.cos(a) * r, 0, math.sin(a) * r) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
		m:SetAttribute("Float", q.kind == "float")
		tag(m.PrimaryPart :: BasePart, string.format('<font color="%s">%s</font>\n✦%s/초', hex(Config.Rarity[rank].color), Config.critterName(c.s, c.m), Config.fmt(Config.critterIncome(c.s, c.m))), 6.4)
		m.Parent = folder
	end
	p.dirty = true
end

function Nest.refreshEggs(p)
	p.eggFolder:ClearAllChildren()
	for i, e in p.data.eggs do
		local m = Nest.eggModel(e.s, e.m, 1.15)
		m:PivotTo(CFrame.new(p.plot.Incubators["Pad" .. i].Position + Vector3.new(0, 0.5, 0)))
		m.Name = "Egg" .. i
		tag(m.PrimaryPart :: BasePart, "", 5)
		m.Parent = p.eggFolder
	end
	Nest.tickEggLabels(p)
end

function Nest.tickEggLabels(p)
	for i, e in p.data.eggs do
		local m = p.eggFolder:FindFirstChild("Egg" .. i)
		if m then
			m.Pivot.Tag.Text.Text = "🥚 " .. math.max(0, math.ceil(e.left)) .. "초"
		end
	end
end

function Nest.refreshPlot(p)
	local d = p.data
	p.plot.Base.Owner.Text.Text = p.player.DisplayName .. "의 둥지섬" .. (d.rebirth > 0 and (" 🔔" .. d.rebirth) or "")
	local t = Config.Trainer[d.trainer]
	p.plot.Trainer.Pad.Label.Text.Text = "🌀 바람 물레 " .. d.trainer .. "단\n×" .. Config.fmt(t.mult)
	local col = Color3.fromHSV((0.5 + d.trainer * 0.09) % 1, 0.55, 1)
	p.plot.Trainer.Glow.Color = col
end

function Nest.refreshRibbon(p)
	local root = Nest.root(p)
	if not root then
		return
	end
	for _, n in { "RibbonTrail", "RibbonA", "RibbonB" } do
		local old = root:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local r = Config.Ribbons[p.data.ribbon]
	if p.data.ribbon == 0 then
		return
	end
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "RibbonA", "RibbonB"
	a.Position, b.Position = Vector3.new(0, 0.9, 0.5), Vector3.new(0, -0.9, 0.5)
	a.Parent, b.Parent = root, root
	local t = Instance.new("Trail")
	t.Name = "RibbonTrail"
	t.Attachment0, t.Attachment1 = a, b
	t.Color = ColorSequence.new(Config.rgb(r.a), Config.rgb(r.b))
	t.Transparency = NumberSequence.new(0.15, 1)
	t.WidthScale = NumberSequence.new(1, 0.1)
	t.Lifetime, t.LightEmission, t.FaceCamera = 0.7, 0.4, true
	t.Parent = root
end

function Nest.join(player: Player)
	local index
	for i = 1, 8 do
		if not owners[i] then
			index = i
			break
		end
	end
	if not index then
		player:Kick("이 서버의 둥지섬이 모두 찼어요. 다른 서버로 들어와 주세요!")
		return nil
	end
	owners[index] = player
	local data, canSave = Store.load(player.UserId)
	if player.Parent == nil then
		owners[index] = nil
		return nil
	end
	local plot = Plots:FindFirstChild("Plot" .. index) :: any
	local folder, eggFolder = Instance.new("Folder"), Instance.new("Folder")
	folder.Name, eggFolder.Name = "Critters", "Eggs"
	folder.Parent, eggFolder.Parent = plot, plot
	local p = {
		player = player, data = data, canSave = canSave, plot = plot, index = index, folder = folder, eggFolder = eggFolder,
		carry = {}, noise = 0, sneak = false, slowUntil = 0, training = false, caught = false, dirty = true, tokens = 20,
	}
	plot:SetAttribute("Owner", player.UserId)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	for _, n in { "별콩", "질주력" } do
		local v = Instance.new("StringValue")
		v.Name = n
		v.Parent = ls
	end
	ls.Parent = player
	Nest.profiles[player] = p
	Nest.refreshPlot(p)
	Nest.refreshPen(p)
	Nest.refreshEggs(p)
	return p
end

function Nest.save(p)
	if p.canSave then
		Store.save(p.player.UserId, p.data)
	end
end

function Nest.leave(player: Player)
	local p = Nest.profiles[player]
	if not p then
		return
	end
	Nest.profiles[player] = nil
	p.folder:Destroy()
	p.eggFolder:Destroy()
	p.plot:SetAttribute("Owner", nil)
	p.plot.Base.Owner.Text.Text = "빈 둥지섬"
	p.plot.Trainer.Pad.Label.Text.Text = "🌀 바람 물레\n올라서면 훈련"
	owners[p.index] = nil
	Nest.save(p)
end

function Nest.sendHome(p)
	local char = p.player.Character
	local root = Nest.root(p)
	if char and root then
		root.AssemblyLinearVelocity = Vector3.zero
		char:PivotTo(p.plot.Entry.CFrame * CFrame.Angles(0, math.pi, 0))
	end
end

-- 알 전달: 자기 섬에 들어온 순간 호출. 받은 개수를 돌려준다.
function Nest.deliver(p): number
	local d, n = p.data, 0
	while #p.carry > 0 and #d.eggs < Config.MaxEggs do
		local e = table.remove(p.carry, 1)
		local _, z, i = Config.species(e.s)
		table.insert(d.eggs, { s = e.s, m = e.m, left = Config.Zones[z].hatch * (1 + (i - 1) * 0.35) })
		n += 1
	end
	if n > 0 then
		d.stolen += n
		Nest.refreshEggs(p)
		Nest.notify(p.player, "훔치기 성공! 알 " .. n .. "개를 둥지에 넣었어요", "good")
		Remotes.Fx:FireClient(p.player, "deliver")
		p.dirty = true
	end
	return n
end

local function hatch(p, e)
	local d = p.data
	local new = d.index[e.s] == nil
	local before = Config.indexBonus(d.index)
	d.index[e.s] = math.max(d.index[e.s] or 0, e.m)
	table.insert(d.critters, { id = d.nextId, s = e.s, m = e.m })
	d.nextId += 1
	Nest.refreshPen(p)
	if #d.critters > Config.MaxStorage then
		local worst = table.remove(d.critters)
		d.cash += Config.sellPrice(worst.s, worst.m)
		Nest.notify(p.player, "보관함이 가득 차서 " .. Config.critterName(worst.s, worst.m) .. "을(를) 자동 판매했어요")
	end
	Remotes.Fx:FireClient(p.player, "hatch", { s = e.s, m = e.m, new = new })
	if Config.indexBonus(d.index) > before then
		Nest.notify(p.player, "도감 구역 완성! 모든 수입 +10%", "good")
	end
	local _, _, rank = Config.species(e.s)
	if rank == 4 or e.m == 2 then
		for other in Nest.profiles do
			if other ~= p.player then
				Nest.notify(other, p.player.DisplayName .. "님이 " .. Config.critterName(e.s, e.m) .. " 부화!", "rare")
			end
		end
	end
end

-- 1초마다: 수입과 부화
function Nest.second(p)
	local d = p.data
	d.cash += Config.income(d)
	local changed = false
	for i = #d.eggs, 1, -1 do
		local e = d.eggs[i]
		e.left -= 1
		if e.left <= 0 then
			table.remove(d.eggs, i)
			hatch(p, e)
			changed = true
		end
	end
	if changed then
		Nest.refreshEggs(p)
	else
		Nest.tickEggLabels(p)
	end
	local ls = p.player:FindFirstChild("leaderstats")
	if ls then
		ls["별콩"].Value = Config.fmt(d.cash)
		ls["질주력"].Value = Config.fmt(d.speed)
	end
	p.dirty = true
end

-- 훈련 발판 위에 있는지 확인하고 질주력을 올린다
function Nest.train(p)
	local root = Nest.root(p)
	local on = false
	if root and not p.caught then
		local off = root.Position - p.plot.Trainer.Pad.Position
		on = Vector3.new(off.X, 0, off.Z).Magnitude < 8.2 and off.Y > 0 and off.Y < 9
	end
	if on ~= p.training then
		p.training = on
		p.player:SetAttribute("Training", on)
		Nest.applySpeed(p)
	end
	if on then
		local gain = Config.trainGain(p.data)
		p.data.speed += gain
		p.dirty = true
		Remotes.Fx:FireClient(p.player, "step", gain)
	end
end

local function pay(p, cost: number): boolean
	if p.data.cash < cost then
		Nest.notify(p.player, "별콩이 " .. Config.fmt(cost - p.data.cash) .. " 부족해요", "bad")
		return false
	end
	p.data.cash -= cost
	Remotes.Fx:FireClient(p.player, "buy")
	return true
end

local Actions = {}
Nest.Actions = Actions
function Actions.ready(p)
	Nest.sync(p)
end
function Actions.sneak(p, on)
	p.sneak = on == true
	Nest.applySpeed(p)
	p.dirty = true
end
function Actions.home(p)
	if #p.carry > 0 then
		Nest.notify(p.player, "알을 들고는 순간이동할 수 없어요. 직접 달려요!", "bad")
	elseif not p.caught then
		Nest.sendHome(p)
	end
end
function Actions.upgrade(p, what)
	local list = ({ trainer = Config.Trainer, pen = Config.Pen, bag = Config.Bag })[what]
	if not list then
		return
	end
	local nextUp = list[p.data[what] + 1]
	if not nextUp then
		Nest.notify(p.player, "이미 최고 단계예요")
	elseif pay(p, nextUp.cost) then
		p.data[what] += 1
		Nest.refreshPlot(p)
		Nest.refreshPen(p)
	end
end
function Actions.ribbon(p)
	local r = Config.Ribbons[p.data.ribbon + 1]
	if r and pay(p, r.cost) then
		p.data.ribbon += 1
		Nest.refreshRibbon(p)
		p.dirty = true
	end
end
function Actions.sell(p, id)
	for i, c in p.data.critters do
		if c.id == id then
			table.remove(p.data.critters, i)
			p.data.cash += Config.sellPrice(c.s, c.m)
			Remotes.Fx:FireClient(p.player, "buy")
			Nest.refreshPen(p)
			return
		end
	end
end
function Actions.sellSpare(p)
	local cap, sum = Config.Pen[p.data.pen].cap, 0
	while #p.data.critters > cap do
		local c = table.remove(p.data.critters)
		sum += Config.sellPrice(c.s, c.m)
	end
	if sum > 0 then
		p.data.cash += sum
		Nest.notify(p.player, "쉬고 있던 친구들을 보내고 ✦" .. Config.fmt(sum) .. "을 받았어요", "good")
		Nest.refreshPen(p)
	end
end
function Actions.rebirth(p)
	local d = p.data
	local need = Config.rebirthNeed(d.rebirth)
	if d.speed < need then
		Nest.notify(p.player, "종을 울리려면 질주력 " .. Config.fmt(need) .. "이 필요해요", "bad")
		return
	end
	if #p.carry > 0 then
		return
	end
	d.rebirth += 1
	d.speed, d.cash = 0, 0
	Nest.applySpeed(p)
	Nest.refreshPlot(p)
	Nest.notify(p.player, "승천 " .. d.rebirth .. "회! 수입과 훈련이 ×" .. Config.rebirthMult(d.rebirth), "rare")
	Remotes.Fx:FireClient(p.player, "rebirth")
	p.dirty = true
end
function Actions.gift(p)
	local wait = p.data.gift + Config.GiftCooldown - os.time()
	if wait > 0 then
		Nest.notify(p.player, string.format("다음 선물까지 %d분 %d초", wait // 60, wait % 60))
		return
	end
	local got = math.max(60, math.floor(Config.income(p.data) * 120))
	p.data.gift = os.time()
	p.data.cash += got
	Nest.notify(p.player, "우편함에서 ✦" .. Config.fmt(got) .. "을 꺼냈어요!", "good")
	Remotes.Fx:FireClient(p.player, "buy")
	p.dirty = true
end

return Nest
