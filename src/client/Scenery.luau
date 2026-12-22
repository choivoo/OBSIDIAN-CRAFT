-- 월드 연출: 수호자, 동물, 물레, 별비 하늘, 안내선
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Scenery = {}
local player = Players.LocalPlayer
local World = workspace:WaitForChild("World")

local MOOD = { sleep = "💤", alert = "❗", chase = "💢", ["return"] = "💭" }
local guards, rotors, pets = {}, {}, {}

function Scenery.start()
	for _, m in World:WaitForChild("Zones"):GetChildren() do
		local z = m :: any
		local g = { model = z, root = z:WaitForChild("Root"), body = z:WaitForChild("Body"), cf = z.Root.CFrame, phase = math.random() * 6 }
		local function mood()
			g.state = z:GetAttribute("State") or "sleep"
			g.root.Mood.Text.Text = MOOD[g.state]
		end
		z:GetAttributeChangedSignal("State"):Connect(mood)
		mood()
		table.insert(guards, g)
	end
	for _, plot in World:WaitForChild("Plots"):GetChildren() do
		local p = plot :: any
		table.insert(rotors, { model = p.Trainer.Rotor, base = p.Trainer.Rotor:GetPivot() })
		local function watch(folder: Instance)
			if folder.Name ~= "Critters" then return end
			local center = p.MeadowCenter.Position
			local function addPet(m: Instance)
				if not m:IsA("Model") then return end
				if not m.PrimaryPart then m:GetPropertyChangedSignal("PrimaryPart"):Wait() end
				local at = m:GetPivot()
				pets[m] = { pos = at.Position, face = at.LookVector, center = center, goal = nil, rest = math.random() * 4, float = m:GetAttribute("Float"), phase = math.random() * 6 }
			end
			folder.ChildAdded:Connect(addPet)
			folder.ChildRemoved:Connect(function(m) pets[m] = nil end)
			for _, m in folder:GetChildren() do task.spawn(addPet, m) end
		end
		plot.ChildAdded:Connect(watch)
		for _, c in plot:GetChildren() do watch(c) end
	end

	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		local cam = workspace.CurrentCamera.CFrame.Position
		for _, g in guards do
			if (g.root.Position - cam).Magnitude < 520 then
				local want = g.root.CFrame
				g.cf = (g.cf.Position - want.Position).Magnitude > 60 and want or g.cf:Lerp(want, math.min(1, dt * 14))
				local s, off = g.state, CFrame.identity
				if s == "sleep" then
					off = CFrame.new(0, math.sin(t * 1.4 + g.phase) * 0.18, 0) * CFrame.Angles(0.07, 0, math.sin(t * 0.7 + g.phase) * 0.025)
				elseif s == "alert" then
					off = CFrame.new(math.sin(t * 45) * 0.14, 0.4, 0)
				else
					off = CFrame.new(0, math.abs(math.sin(t * 11)) * 1.5, 0) * CFrame.Angles(-0.1, 0, math.sin(t * 11) * 0.1)
				end
				g.body:PivotTo(g.cf * off)
			end
		end
		for _, r in rotors do
			if (r.base.Position - cam).Magnitude < 260 then
				r.model:PivotTo(r.base * CFrame.Angles(0, t * 1.8, 0))
			end
		end
		for m, p in pets do
			if (p.pos - cam).Magnitude < 170 and m.Parent then
				local hop = 0
				if p.goal then
					local d = p.goal - p.pos
					if d.Magnitude < 0.4 then
						p.goal, p.rest = nil, 1 + math.random() * 5
					else
						p.pos += d.Unit * math.min(d.Magnitude, dt * 5)
						p.face = p.face:Lerp(d.Unit, math.min(1, dt * 6))
						hop = math.abs(math.sin(t * 9 + p.phase)) * 0.55
					end
				else
					p.rest -= dt
					if p.rest <= 0 then
						local a, r = math.random() * 6.283, 4 + math.random() * 16
						p.goal = p.center + Vector3.new(math.cos(a) * r, p.pos.Y - p.center.Y, math.sin(a) * r)
					end
				end
				if p.float then hop = 0.8 + math.sin(t * 2 + p.phase) * 0.4 end
				if p.face.Magnitude < 0.05 then p.face = Vector3.new(0, 0, -1) end
				local at = p.pos + Vector3.new(0, hop, 0)
				m:PivotTo(CFrame.lookAt(at, at + p.face) * CFrame.Angles(0, 0, math.sin(t * 3 + p.phase) * 0.04))
			end
		end
	end)
	Scenery.sky()
end

-- 별비 이벤트: 노을 → 별밤
function Scenery.sky()
	local base = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, OutdoorAmbient = Lighting.OutdoorAmbient, Ambient = Lighting.Ambient }
	local night = { ClockTime = 23.5, Brightness = 1.4, OutdoorAmbient = Color3.fromRGB(112, 104, 170), Ambient = Color3.fromRGB(104, 96, 156) }
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	local airColor = air and air.Color
	local function apply()
		local on = workspace:GetAttribute("StarRain") == true
		TweenService:Create(Lighting, TweenInfo.new(3), on and night or base):Play()
		if air then
			TweenService:Create(air, TweenInfo.new(3), { Color = on and Color3.fromRGB(96, 92, 170) or airColor }):Play()
		end
	end
	workspace:GetAttributeChangedSignal("StarRain"):Connect(apply)
	if workspace:GetAttribute("StarRain") then apply() end
	task.spawn(function()
		while true do
			task.wait(0.12)
			if workspace:GetAttribute("StarRain") then
				local cam = workspace.CurrentCamera.CFrame.Position
				local s = Instance.new("Part")
				s.Size = Vector3.new(0.5, 0.5, 9)
				s.Color, s.Material = Color3.fromRGB(255, 240, 190), Enum.Material.Neon
				s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = true, false, false, false, false
				local from = cam + Vector3.new(math.random(-220, 220), 130, math.random(-220, 220))
				local to = from + Vector3.new(60, -170, 25)
				s.CFrame = CFrame.lookAt(from, to)
				s.Parent = workspace.CurrentCamera
				TweenService:Create(s, TweenInfo.new(1.1, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)), Transparency = 0.6 }):Play()
				task.delay(1.1, function() s:Destroy() end)
			end
		end
	end)
end

-- 발밑에서 목적지까지 이어지는 안내 리본
local beam, targetPart
function Scenery.guide(to: Vector3?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not to or not root then
		if beam then beam.Enabled = false end
		return
	end
	if not targetPart then
		targetPart = Instance.new("Part")
		targetPart.Anchored, targetPart.CanCollide, targetPart.CanQuery, targetPart.Transparency = true, false, false, 1
		targetPart.Size = Vector3.one
		targetPart.Parent = workspace.CurrentCamera
		local b = Instance.new("Attachment")
		b.Name = "End"
		b.Parent = targetPart
	end
	targetPart.Position = to
	if not beam or not beam.Parent or beam.Parent ~= root then
		if beam then beam:Destroy() end
		local a = Instance.new("Attachment")
		a.Name, a.Position = "GuideStart", Vector3.new(0, -2, 0)
		a.Parent = root
		beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a, targetPart.End
		beam.Width0, beam.Width1, beam.FaceCamera, beam.Segments = 0.6, 1.4, true, 1
		beam.LightEmission = 0.5
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 179, 138), Color3.fromRGB(142, 220, 192))
		beam.Transparency = NumberSequence.new(0.25)
		beam.Parent = root
	end
	beam.Enabled = true
end
return Scenery
