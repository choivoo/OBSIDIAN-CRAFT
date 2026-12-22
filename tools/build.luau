-- 사용법: lune run tools/build.luau
local roblox, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local Instance = roblox.Instance
local env = {}
for k, v in roblox do env[k] = v end
env.CFrame = require("./cframe")(roblox)
env.Random = { new = function(seed)
	local x = seed
	return { NextNumber = function(_, a, b)
		x = (x * 16807) % 2147483647
		return a + (b - a) * (x / 2147483647)
	end }
end }
local function load(path, e)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = e or env, injectGlobals = true })()
end
local Config, Models = load("src/shared/Config.luau"), load("src/shared/Models.luau")

local game = Instance.new("DataModel")
local S = function(n) return game:GetService(n) end
local rgb = Config.rgb

local ws = S("Workspace")
ws.StreamingEnabled = false
ws.FallenPartsDestroyHeight = -400
ws.Gravity = 196.2
load("tools/world.luau")(Config, Models).Parent = ws
local cam = Instance.new("Camera")
cam.CFrame = env.CFrame.lookAt(roblox.Vector3.new(0, 90, 190), roblox.Vector3.new(0, 0, -60))
cam.Parent = ws
ws.CurrentCamera = cam

local L = S("Lighting")
L.ClockTime, L.GeographicLatitude, L.Brightness = 16.6, 28, 2.4
L.Ambient, L.OutdoorAmbient = rgb("8E7FA8"), rgb("A797BE")
L.ColorShift_Top, L.EnvironmentDiffuseScale, L.EnvironmentSpecularScale = rgb("FFD9B0"), 0.6, 0.4
L.GlobalShadows, L.ShadowSoftness = true, 0.4
local function effect(class, props)
	local e = Instance.new(class)
	for k, v in props do e[k] = v end
	e.Parent = L
end
effect("Atmosphere", { Density = 0.24, Offset = 0.1, Color = rgb("FFD8D0"), Decay = rgb("B78FC0"), Glare = 0.2, Haze = 1.3 })
effect("BloomEffect", { Intensity = 0.35, Size = 26, Threshold = 1.6 })
effect("ColorCorrectionEffect", { Name = "Grade", Contrast = 0.06, Saturation = 0.14, TintColor = rgb("FFF8F2") })
effect("SunRaysEffect", { Intensity = 0.05, Spread = 0.6 })
effect("Sky", { CelestialBodiesShown = true, StarCount = 4000 })

local function script(class, name, path, parent)
	local s = Instance.new(class)
	s.Name = name
	s.Source = fs.readFile(path)
	s.Parent = parent
end
local RS = S("ReplicatedStorage")
local shared = Instance.new("Folder")
shared.Name = "Shared"
shared.Parent = RS
script("ModuleScript", "Config", "src/shared/Config.luau", shared)
script("ModuleScript", "Models", "src/shared/Models.luau", shared)
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = RS
for _, n in { "Action", "Sync", "Notify", "Fx" } do
	local r = Instance.new("RemoteEvent")
	r.Name = n
	r.Parent = remotes
end

local server = Instance.new("Folder")
server.Name = "Game"
server.Parent = S("ServerScriptService")
script("Script", "Main", "src/server/Main.luau", server)
for _, n in { "Store", "Nest", "Expedition" } do script("ModuleScript", n, "src/server/" .. n .. ".luau", server) end
local sps = Instance.new("StarterPlayerScripts")
sps.Parent = S("StarterPlayer")
script("LocalScript", "Client", "src/client/Client.luau", sps)
script("ModuleScript", "UI", "src/client/UI.luau", sps)
script("ModuleScript", "Scenery", "src/client/Scenery.luau", sps)
S("StarterGui")

-- 도구 두 개 (베개 / 젤리 덫)
local function tool(name, tip, build)
	local t = Instance.new("Tool")
	t.Name, t.ToolTip, t.CanBeDropped = name, tip, false
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Massless, h.CanCollide = true, false
	build(h)
	h.Parent = t
	t.Parent = S("StarterPack")
end
local V3 = roblox.Vector3.new
tool("푹신 베개", "알을 든 상대를 맞히면 알을 떨어뜨려요", function(h)
	h.Size, h.Color, h.Material = V3(1.8, 2.8, 0.8), rgb("FFD9E8"), roblox.Enum.Material.Fabric
	local m = Instance.new("SpecialMesh")
	m.MeshType = roblox.Enum.MeshType.Sphere
	m.Parent = h
end)
tool("젤리 덫", "바닥에 깔면 밟은 상대가 느려져요 (12초마다)", function(h)
	h.Size, h.Color, h.Material, h.Transparency = V3(1.4, 1, 1.4), rgb("8CFFD9"), roblox.Enum.Material.Glass, 0.2
	local m = Instance.new("SpecialMesh")
	m.MeshType = roblox.Enum.MeshType.Sphere
	m.Parent = h
end)

local OUT = "CloudIsleEggCrew.rbxl"
fs.writeFile(OUT, roblox.serializePlace(game))
local check = roblox.deserializePlace(fs.readFile(OUT))
local parts, scripts = 0, 0
for _, d in check:GetDescendants() do
	if d:IsA("BasePart") then parts += 1 end
	if d:IsA("LuaSourceContainer") then scripts += 1; assert(#d.Source > 50, d.Name) end
end
print(("%s  파트 %d개, 스크립트 %d개, %.1f KB"):format(OUT, parts, scripts, #fs.readFile(OUT) / 1024))
