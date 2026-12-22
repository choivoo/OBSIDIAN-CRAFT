-- 게임 밸런스와 콘텐츠 정의. 숫자를 바꾸고 싶으면 이 파일만 고치면 됩니다.
local Config = {}

Config.Title = "구름섬 알도둑단"
Config.StartCash = 0
Config.MaxStorage = 60
Config.MaxEggs = 6
Config.EggRespawn = 12
Config.GiftCooldown = 600
Config.SneakSpeed = 12
Config.TrainInterval = 0.4
Config.Event = { Every = 300, Length = 60, Luck = 5 }

-- 수호자 추격 규칙: 기척이 낮을수록 먼저 달아날 수 있는 거리(HeadStart)가 길어진다.
Config.Guard = { Leash = 150, NoiseRadius = 42, HeadMin = 20, HeadMax = 70, CatchRadius = 7 }

Config.Rarity = {
	{ name = "흔함", color = Color3.fromRGB(214, 222, 235), weight = 60, mult = 1 },
	{ name = "드묾", color = Color3.fromRGB(92, 214, 190), weight = 28, mult = 2.5 },
	{ name = "보물", color = Color3.fromRGB(255, 178, 92), weight = 10, mult = 8 },
	{ name = "전설", color = Color3.fromRGB(255, 110, 150), weight = 2, mult = 40 },
}

Config.Mutation = {
	[0] = { name = "", mult = 1 },
	[1] = { name = "반짝", mult = 3, chance = 0.05, color = Color3.fromRGB(255, 226, 120) },
	[2] = { name = "별빛", mult = 8, chance = 0.01, color = Color3.fromRGB(170, 190, 255) },
}

local function rgb(hex: string): Color3
	return Color3.fromRGB(
		tonumber(string.sub(hex, 1, 2), 16) :: number,
		tonumber(string.sub(hex, 3, 4), 16) :: number,
		tonumber(string.sub(hex, 5, 6), 16) :: number
	)
end
Config.rgb = rgb

-- { 이름, 체형, 몸색, 배색, 포인트색, 귀, 꼬리, 장식 }
local function sp(name, kind, a, b, c, ear, tail, extra)
	return { name = name, kind = kind, a = rgb(a), b = rgb(b), c = rgb(c), ear = ear, tail = tail, extra = extra }
end

Config.Zones = {
	{ name = "찻잎 정원", guard = "주전자 달팽이", need = 0, guardSpeed = 18, income = 1, hatch = 6, egg = "BFE3A0", spot = "5E9C6B", species = {
		sp("잎귀토리", "round", "A9D68A", "F3F6D8", "4F8F5B", "leaf", "ball", "none"),
		sp("찻물도롱", "long", "C98F5A", "F2DDB5", "6FAF72", "none", "long", "leaf"),
		sp("꽃봉오리콩", "bird", "F3B6C8", "FFF3E6", "E0708F", "leaf", "fan", "none"),
		sp("황금찻잔여우", "long", "F0B348", "FFF4D6", "FFFFFF", "point", "ball", "cup"),
	} },
	{ name = "버섯 장터", guard = "우산버섯 두더지", need = 100, guardSpeed = 34, income = 6, hatch = 10, egg = "F2A48F", spot = "FFF1DC", species = {
		sp("포자뭉치", "round", "EAD9C5", "FFF8EC", "D9775F", "none", "none", "cap"),
		sp("갓쓴쥐", "long", "9C8AA5", "E9DDEB", "E58A6B", "round", "long", "cap"),
		sp("등불버섯소", "long", "7B5E57", "D9BFA9", "FFD166", "horn", "long", "cap"),
		sp("무지개갓용", "float", "8E6FD1", "F6C9E8", "57D3C2", "horn", "fan", "cap"),
	} },
	{ name = "유리 늪", guard = "유리 두꺼비", need = 600, guardSpeed = 46, income = 40, hatch = 15, egg = "8FE0D8", spot = "E8FFFB", species = {
		sp("방울개굴", "round", "6FCFB0", "E6FFF2", "3C9C8F", "round", "none", "bubble"),
		sp("유리도마뱀", "long", "8EDBE8", "EAFBFF", "4FA8C9", "fin", "long", "none"),
		sp("수정소금쟁이", "float", "6C9FD8", "D5E9FF", "B4F4FF", "none", "fan", "crystal"),
		sp("프리즘백로", "bird", "F5FBFF", "C9E6FF", "C08BFF", "fin", "fan", "crystal"),
	} },
	{ name = "태엽 협곡", guard = "태엽 산양", need = 4000, guardSpeed = 60, income = 250, hatch = 22, egg = "D9A45B", spot = "7A5236", species = {
		sp("나사다람", "round", "C98849", "F1D3A2", "8A8F98", "point", "ball", "gear"),
		sp("톱니거북", "long", "7E9A78", "D9E2BE", "C98A3C", "none", "long", "gear"),
		sp("태엽매", "bird", "A8613C", "F0CFA0", "E3B34C", "point", "fan", "gear"),
		sp("황동기린", "long", "E0B04A", "FFF0C2", "8C5A2E", "horn", "long", "gear"),
	} },
	{ name = "솜사탕 설원", guard = "솜구름 야크", need = 25000, guardSpeed = 76, income = 1600, hatch = 30, egg = "FFC4E1", spot = "BFE6FF", species = {
		sp("눈송이양", "round", "FFFFFF", "FFE4F1", "B7A4D9", "round", "ball", "cloud"),
		sp("설탕펭", "bird", "88B7EB", "FFFFFF", "FF9FC4", "none", "none", "cloud"),
		sp("솜털늑대", "long", "D7DDF5", "FFFFFF", "FF9FC4", "point", "ball", "cloud"),
		sp("빙과사슴", "long", "FFB3D4", "FFF3FA", "8FE3FF", "horn", "ball", "cloud"),
	} },
	{ name = "먹물 서고", guard = "먹물 올빼미", need = 150000, guardSpeed = 94, income = 10000, hatch = 40, egg = "4B4870", spot = "F0E2BE", species = {
		sp("책벌레콩", "round", "B9C46E", "F4EFCB", "8B4F3D", "fin", "none", "book"),
		sp("잉크문어", "float", "3E3B66", "8E88C9", "F2E3B8", "none", "fan", "none"),
		sp("깃펜까마귀", "bird", "2E3050", "6C6FA3", "E8C36A", "point", "fan", "book"),
		sp("고서사자", "long", "C79B5C", "F7E8C3", "6A3C2E", "round", "ball", "book"),
	} },
	{ name = "폭풍 등대", guard = "등대 소라게", need = 1000000, guardSpeed = 114, income = 70000, hatch = 50, egg = "5C7FA8", spot = "FFE27A", species = {
		sp("파도조개", "round", "7CB8DD", "F5EBDD", "3D6E99", "none", "none", "bubble"),
		sp("번개장어", "float", "33508A", "FFE27A", "FFD23F", "fin", "fan", "lamp"),
		sp("돛단배물범", "long", "8D9BB0", "E8EEF5", "E8604C", "none", "fan", "sail"),
		sp("폭풍고래", "float", "42557F", "D9E5F5", "9FE8FF", "fin", "fan", "sail"),
	} },
	{ name = "오로라 왕관", guard = "오로라 가오리", need = 7000000, guardSpeed = 136, income = 500000, hatch = 60, egg = "9C86FF", spot = "8CFFD9", species = {
		sp("별먼지나방", "bird", "C5B2FF", "FFF7D6", "FFE38A", "leaf", "none", "star"),
		sp("달토끼별", "round", "F4F1FF", "FFD9EF", "9AA8FF", "long", "ball", "star"),
		sp("혜성표범", "long", "4A4FA8", "C9D4FF", "7DF5E1", "point", "long", "star"),
		sp("오로라봉황", "bird", "5FE3C8", "E7FFD9", "FF8AD8", "horn", "fan", "star"),
	} },
}

Config.Ribbons = {
	[0] = { name = "리본 없음", mult = 1, cost = 0, a = "FFFFFF", b = "FFFFFF" },
	{ name = "산들 리본", mult = 1.5, cost = 100, a = "FFF6E0", b = "BFE3D0" },
	{ name = "귤빛 리본", mult = 2, cost = 3000, a = "FFB169", b = "FF7E67" },
	{ name = "이끼 리본", mult = 3, cost = 50000, a = "7FD39A", b = "2F8F83" },
	{ name = "노을 리본", mult = 4, cost = 900000, a = "FF8FB1", b = "8A63D2" },
	{ name = "번개 리본", mult = 6, cost = 2e7, a = "FFE45C", b = "58A6FF" },
	{ name = "오로라 리본", mult = 8, cost = 5e8, a = "7CFFD4", b = "C98BFF" },
}

Config.Trainer = {
	{ mult = 1, cost = 0 }, { mult = 3, cost = 150 }, { mult = 8, cost = 2000 }, { mult = 25, cost = 25000 },
	{ mult = 70, cost = 300000 }, { mult = 200, cost = 5e6 }, { mult = 600, cost = 8e7 }, { mult = 1500, cost = 1.2e9 },
}
Config.Pen = {
	{ cap = 4, cost = 0 }, { cap = 6, cost = 500 }, { cap = 8, cost = 8000 }, { cap = 10, cost = 120000 },
	{ cap = 12, cost = 2e6 }, { cap = 14, cost = 4e7 }, { cap = 16, cost = 8e8 },
}
Config.Bag = { { cap = 1, cost = 0 }, { cap = 2, cost = 10000 }, { cap = 3, cost = 1e6 } }

function Config.species(key: string)
	local z, i = string.match(key, "^(%d+)_(%d+)$")
	local zone = Config.Zones[tonumber(z) or 0]
	return zone and zone.species[tonumber(i) or 0], tonumber(z) or 0, tonumber(i) or 0
end

function Config.critterIncome(key: string, mutation: number): number
	local _, z, i = Config.species(key)
	return Config.Zones[z].income * Config.Rarity[i].mult * Config.Mutation[mutation].mult
end

function Config.critterName(key: string, mutation: number): string
	local prefix = Config.Mutation[mutation].name
	return (prefix ~= "" and prefix .. " " or "") .. Config.species(key).name
end

function Config.sellPrice(key: string, mutation: number): number
	return math.floor(Config.critterIncome(key, mutation) * 25)
end

function Config.walkSpeed(stat: number): number
	local l = math.log10(1 + stat / 20)
	return math.min(135, 20 + l * (10.8 + 1.18 * l))
end

function Config.indexBonus(index): number
	local done = 0
	for z, zone in Config.Zones do
		local all = true
		for i in zone.species do
			if not index[z .. "_" .. i] then
				all = false
			end
		end
		done += all and 1 or 0
	end
	return 1 + done * 0.1
end

function Config.rebirthNeed(n: number): number
	return 5000 * 8 ^ n
end

function Config.rebirthMult(n: number): number
	return 1 + n * 0.5
end

function Config.income(d): number
	local list = {}
	for _, c in d.critters do
		table.insert(list, Config.critterIncome(c.s, c.m))
	end
	table.sort(list, function(x, y)
		return x > y
	end)
	local sum = 0
	for i = 1, math.min(#list, Config.Pen[d.pen].cap) do
		sum += list[i]
	end
	return sum * Config.rebirthMult(d.rebirth) * Config.indexBonus(d.index)
end

function Config.trainGain(d): number
	return Config.Trainer[d.trainer].mult * Config.Ribbons[d.ribbon].mult * Config.rebirthMult(d.rebirth)
end

local UNITS = { { 1e20, "해" }, { 1e16, "경" }, { 1e12, "조" }, { 1e8, "억" }, { 1e4, "만" } }
function Config.fmt(n: number): string
	for _, u in UNITS do
		if n >= u[1] then
			local v = n / u[1]
			-- 반올림으로 실제보다 커 보이지 않도록 내림한다
			local places = v >= 100 and 0 or 1
			return (string.format("%." .. places .. "f", math.floor(v * 10 ^ places) / 10 ^ places):gsub("%.0$", "")) .. u[2]
		end
	end
	if n < 100 and n % 1 ~= 0 then
		return string.format("%.1f", math.floor(n * 10) / 10)
	end
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

return Config
