-- 구름섬 알도둑단: 서버 시작점
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = RS:WaitForChild("Remotes")
local Nest = require(script.Parent:WaitForChild("Nest"))
local Expedition = require(script.Parent:WaitForChild("Expedition"))

local World = workspace:WaitForChild("World")
Expedition.start()

local function onCharacter(p, char: Model)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid
	if not root or not hum then
		return
	end
	p.caught, p.training = false, false
	table.clear(p.carry)
	Expedition.refreshCarry(p)
	Nest.refreshRibbon(p)
	Nest.applySpeed(p)
	hum.Died:Connect(function()
		table.clear(p.carry)
		p.player:SetAttribute("Carrying", 0)
	end)
	task.wait(0.2) -- 기본 스폰 배치가 끝난 뒤 자기 섬으로
	Nest.sendHome(p)
end

local function onPlayer(player: Player)
	if Nest.profiles[player] then
		return
	end
	local p = Nest.join(player)
	if not p then
		return
	end
	local function backpack(c: Instance)
		if c:IsA("Backpack") then
			Expedition.bindTools(c)
		end
	end
	player.ChildAdded:Connect(backpack)
	for _, c in player:GetChildren() do
		backpack(c)
	end
	player.CharacterAdded:Connect(function(c)
		onCharacter(p, c)
	end)
	if player.Character then
		task.spawn(onCharacter, p, player.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, pl in Players:GetPlayers() do
	task.spawn(onPlayer, pl)
end
Players.PlayerRemoving:Connect(Nest.leave)

Remotes.Action.OnServerEvent:Connect(function(player, name, arg)
	local p = Nest.profiles[player]
	local f = type(name) == "string" and Nest.Actions[name]
	if p and f and p.tokens >= 1 then
		p.tokens -= 1
		f(p, arg)
	end
end)

-- 허브 시설
for id, text in { Workshop = "강화하기", RibbonShop = "리본 고르기", Belfry = "종 울리기", Mailbox = "선물 받기" } do
	local pr = Expedition.prompt(World.Hub.Stations[id].Anchor, text, "", 0, 13)
	pr.Triggered:Connect(function(player)
		local p = Nest.profiles[player]
		if not p then
			return
		end
		if id == "Mailbox" then
			Nest.Actions.gift(p)
		else
			Remotes.Fx:FireClient(player, "open", id)
		end
	end)
end

RunService.Heartbeat:Connect(Expedition.step)

local function loop(interval: number, f: (any, number) -> ())
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(interval)
			local now = os.clock()
			for _, p in table.clone(Nest.profiles) do
				local ok, err = pcall(f, p, now - last)
				if not ok then
					warn("[게임] " .. tostring(err))
				end
			end
			last = now
		end
	end)
end
loop(0.1, Expedition.sense)
loop(Config.TrainInterval, Nest.train)
loop(1, Nest.second)
loop(0.25, function(p)
	p.tokens = math.min(20, p.tokens + 3)
	Nest.applySpeed(p)
	if p.dirty then
		Nest.sync(p)
	end
end)
loop(90, Nest.save)

task.spawn(function()
	while true do
		local list = {}
		for _, p in Nest.profiles do
			table.insert(list, p)
		end
		table.sort(list, function(a, b)
			return a.data.stolen > b.data.stolen
		end)
		local s = '<font color="#FFB38A"><b>이 서버의 도둑왕</b></font>\n'
		for i = 1, math.min(8, #list) do
			local name = list[i].player.DisplayName:gsub("[<>&]", "")
			s ..= string.format("\n%d. %s   🥚 %s", i, name, Config.fmt(list[i].data.stolen))
		end
		World.Hub.Board.Gui.Text.Text = s
		task.wait(5)
	end
end)

game:BindToClose(function()
	local left = 0
	for _, p in Nest.profiles do
		left += 1
		task.spawn(function()
			Nest.save(p)
			left -= 1
		end)
	end
	local t = os.clock()
	while left > 0 and os.clock() - t < 25 do
		task.wait()
	end
end)
