-- 저장/불러오기. 불러오기에 실패한 세션은 기존 데이터를 덮어쓰지 않도록 저장하지 않는다.
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Store = {}

local store
local ready, why = pcall(function()
	store = DataStoreService:GetDataStore("CloudIsle_v1")
end)
if not ready then
	warn("[저장] DataStore를 쓸 수 없어 이번 플레이는 저장되지 않습니다: " .. tostring(why))
end

function Store.default()
	return {
		cash = Config.StartCash, speed = 0, trainer = 1, pen = 1, bag = 1, ribbon = 0, rebirth = 0,
		critters = {}, eggs = {}, index = {}, gift = 0, nextId = 1, stolen = 0,
	}
end

local function clean(raw)
	local d = Store.default()
	if type(raw) ~= "table" then
		return d
	end
	for k, v in d do
		if type(raw[k]) == type(v) then
			d[k] = raw[k]
		end
	end
	d.trainer = math.clamp(d.trainer, 1, #Config.Trainer)
	d.pen = math.clamp(d.pen, 1, #Config.Pen)
	d.bag = math.clamp(d.bag, 1, #Config.Bag)
	d.ribbon = math.clamp(d.ribbon, 0, #Config.Ribbons)
	for _, list in { d.critters, d.eggs } do
		for i = #list, 1, -1 do
			if not Config.species(tostring(list[i].s)) or not Config.Mutation[list[i].m] then
				table.remove(list, i)
			end
		end
	end
	return d
end
Store.clean = clean

-- 반환: 데이터, 저장 가능 여부
function Store.load(userId: number)
	if not store then
		return Store.default(), false
	end
	for try = 1, 3 do
		local ok, res = pcall(function()
			return store:GetAsync("u" .. userId)
		end)
		if ok then
			return clean(res), true
		end
		if RunService:IsStudio() then
			warn("[저장] Studio에서 API 접근이 꺼져 있어 저장 없이 진행합니다.")
			break
		end
		task.wait(try)
	end
	return Store.default(), false
end

function Store.save(userId: number, data): boolean
	if not store then
		return false
	end
	for try = 1, 3 do
		local ok, err = pcall(function()
			store:UpdateAsync("u" .. userId, function()
				return data
			end)
		end)
		if ok then
			return true
		end
		warn("[저장] 실패: " .. tostring(err))
		task.wait(try)
	end
	return false
end

return Store
