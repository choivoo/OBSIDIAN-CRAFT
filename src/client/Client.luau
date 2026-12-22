-- 구름섬 알도둑단: 클라이언트 시작점
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Config = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = RS:WaitForChild("Remotes")
local UI = require(script.Parent:WaitForChild("UI"))
local Scenery = require(script.Parent:WaitForChild("Scenery"))
local player = Players.LocalPlayer
local World = workspace:WaitForChild("World")

-- Roblox에 기본 내장된 효과음만 사용
local SOUNDS = {
	step = { "rbxasset://sounds/clickfast.wav", 0.25 }, buy = { "rbxasset://sounds/electronicpingshort.wav", 0.5 },
	steal = { "rbxasset://sounds/snap.mp3", 0.8 }, deliver = { "rbxasset://sounds/electronicpingshort.wav", 0.7 },
	caught = { "rbxasset://sounds/bass.wav", 0.8 }, reveal = { "rbxasset://sounds/electronicpingshort.wav", 0.8 }, swing = { "rbxasset://sounds/swoosh.wav", 0.6 },
}
local cache = {}
function UI.sound(name: string, pitch: number?)
	local info = SOUNDS[name]
	if not info then return end
	local s = cache[name]
	if not s then
		s = Instance.new("Sound")
		s.Name, s.SoundId, s.Volume = name, info[1], info[2]
		s.Parent = SoundService
		cache[name] = s
	end
	s.PlaybackSpeed = pitch or 1
	s:Play()
end

local last
Remotes.Sync.OnClientEvent:Connect(function(s)
	last = s
	UI.update(s)
end)
Remotes.Notify.OnClientEvent:Connect(UI.notify)

local Fx = {}
local stepCount = 0
function Fx.step(gain)
	stepCount += 1
	UI.pop("🌀 +" .. Config.fmt(gain), Color3.fromRGB(167, 240, 218))
	UI.sound("step", 0.9 + (stepCount % 5) * 0.07)
end
function Fx.steal(seconds)
	UI.sound("steal")
	UI.pop(string.format("%.1f초 뒤 깨어나요!", seconds), Color3.fromRGB(255, 178, 138))
end
function Fx.deliver() UI.sound("deliver", 1.3) end
function Fx.buy() UI.sound("buy") end
function Fx.hatch(info) UI.hatch(info) end
function Fx.open(id) UI.open(id) end
function Fx.rebirth()
	UI.close()
	UI.flash(Color3.fromRGB(255, 240, 200), 1.6)
	UI.sound("reveal", 0.6)
end
function Fx.caught()
	UI.sound("caught")
	task.delay(0.7, UI.flash, Color3.fromRGB(43, 39, 69), 1.1)
end
function Fx.knock(v)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if root and hum then
		hum:ChangeState(Enum.HumanoidStateType.FallingDown)
		root.AssemblyLinearVelocity = v
		UI.sound("swing", 0.7)
		task.delay(0.8, function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
	end
end
function Fx.swing(who: Player)
	if who == player then UI.sound("swing") end
	local arm = who.Character and (who.Character:FindFirstChild("RightUpperArm") or who.Character:FindFirstChild("Torso"))
	local joint = arm and (arm:FindFirstChild("RightShoulder") or arm:FindFirstChild("Right Shoulder")) :: any
	if joint and joint:IsA("Motor6D") then
		local base = joint:GetAttribute("BaseC0") or joint.C0
		joint:SetAttribute("BaseC0", base)
		local TweenService = game:GetService("TweenService")
		joint.C0 = base * (joint.Name == "RightShoulder" and CFrame.Angles(1.7, 0, 0) or CFrame.Angles(0, 0, 1.7))
		TweenService:Create(joint, TweenInfo.new(0.3), { C0 = base }):Play()
	end
end
Remotes.Fx.OnClientEvent:Connect(function(name, a)
	if Fx[name] then Fx[name](a) end
end)

player:GetAttributeChangedSignal("Noise"):Connect(function() UI.noise(player:GetAttribute("Noise") or 0) end)

-- 물레 위에서는 캐릭터의 기본 달리기 애니메이션을 재생한다
local running
player:GetAttributeChangedSignal("Training"):Connect(function()
	if running then running:Stop(0.15); running = nil end
	if not player:GetAttribute("Training") then return end
	local char = player.Character
	local animate, hum = char and char:FindFirstChild("Animate"), char and char:FindFirstChildOfClass("Humanoid")
	local folder = animate and animate:FindFirstChild("run")
	local anim = folder and folder:FindFirstChildOfClass("Animation")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if anim and animator then
		local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
		if ok then
			running = track
			track.Looped, track.Priority = true, Enum.AnimationPriority.Action
			track:Play(0.15, 1, 1.4)
		end
	end
end)

UserInputService.InputBegan:Connect(function(input, typed)
	if typed then return end
	if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.ButtonL3 then
		UI.toggleSneak()
	elseif input.KeyCode == Enum.KeyCode.H then
		Remotes.Action:FireServer("home")
	end
end)

UI.watchScreen()
Scenery.start()
Remotes.Action:FireServer("ready")

task.spawn(function()
	while true do
		task.wait(0.25)
		UI.clock()
		if not last then
			Remotes.Action:FireServer("ready")
			task.wait(1)
			continue
		end
		local _, where = UI.goal(last)
		local plot = World.Plots:FindFirstChild(last.plot) :: any
		local to
		if where == "home" then to = plot.Entry.Position
		elseif where == "trainer" then to = plot.Trainer.Pad.Position
		elseif where == "gate" then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			to = World.Zones.Zone1.Root.Position
			-- 아직 자기 섬이나 허브면 관문을 먼저 가리킨다
			if root and root.Position.Z > -80 then to = World.Hub.Gate.GateAnchor.Position - Vector3.new(0, 25, 0) end
		end
		Scenery.guide(to)
	end
end)
