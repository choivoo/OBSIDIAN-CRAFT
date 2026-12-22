"""Functional blocks: crafting stations, machines, signals, automation, decoration with behaviour."""
from .blocks2 import *

ICON = {
 "saw": ["...XX...", ".XXXXXX.", "XX.XX.XX", ".XXXXXX.", "XXXooXXX", ".XXXXXX.", "XX.XX.XX", "...XX..."], "flame": ["...X....", "..XX....", "..XXX.X.", ".XXoXXX.", ".XXooXX.", "XXooooXX", "XXooooXX", ".XXXXXX."],
 "gear": ["..X..X..", ".XXXXXX.", "XXXXXXXX", ".XXooXX.", ".XXooXX.", "XXXXXXXX", ".XXXXXX.", "..X..X.."], "drop": ["...XX...", "...XX...", "..XXXX..", ".XXXXXX.", ".XoXXXX.", ".XoXXXX.", "..XXXX..", "...XX..."],
 "press": ["XXXXXXXX", "...XX...", "...XX...", ".XXXXXX.", "........", "oooooooo", "XXXXXXXX", "XXXXXXXX"], "pot": ["..o..o..", "...o..o.", "XXXXXXXX", ".XXXXXX.", ".XXXXXX.", ".XXXXXX.", "..XXXX..", "........"],
 "wheat": ["..X..X..", ".XX.XX..", "..XX.XX.", ".XX.XX..", "..XXXX..", "...oo...", "...oo...", "...oo..."], "bottle": ["...oo...", "...XX...", "...XX...", "..XXXX..", ".XoooXX.", ".XooooX.", ".XXXXXX.", "..XXXX.."],
 "thread": ["XXXXXXXX", ".o.o.o.o", "o.o.o.o.", ".o.o.o.o", "o.o.o.o.", ".o.o.o.o", "XXXXXXXX", "........"], "anvil": ["XXXXXXX.", ".XXXXXXX", "...XXX..", "...XX...", "..XXXX..", ".XXXXXX.", ".XXXXXX.", "........"],
 "gem": ["..XXXX..", ".XooXXX.", "XooXXXXX", "XXXXXXXX", ".XXXXXX.", "..XXXX..", "...XX...", "........"], "rune": ["XXXXXXXX", "X......X", "X.oooo.X", "X.o..o.X", "X.oooo.X", "X..oo..X", "X......X", "XXXXXXXX"],
 "snow": ["X..XX..X", ".X.XX.X.", "..XXXX..", "XXXooXXX", "XXXooXXX", "..XXXX..", ".X.XX.X.", "X..XX..X"], "sun": ["...X....", ".X...X..", "..XXX..X", "X.XoX...", "..XXX.X.", ".X...X..", "...X....", "........"],
 "leaf": ["....XXXX", "..XXXXXX", ".XXXoXXX", ".XXoXXX.", "XXoXXXX.", "XoXXXX..", ".XXX....", "X......."], "arrow": ["...XX...", "..XXXX..", ".XXXXXX.", "XXXXXXXX", "...oo...", "...oo...", "...oo...", "...oo..."],
 "hole": ["........", ".XXXXXX.", ".X....X.", ".X.oo.X.", ".X.oo.X.", ".X....X.", ".XXXXXX.", "........"], "pick": [".XXXXX..", "XX...XX.", "....oo.X", "...oo..X", "..oo...X", ".oo.....", "oo......", "o......."],
 "fan": ["XX....XX", "XXX..XXX", ".XX..XX.", "...oo...", "...oo...", ".XX..XX.", "XXX..XXX", "XX....XX"], "magnet": ["XX....XX", "oo....oo", "XX....XX", "XX....XX", "XX....XX", "XXX..XXX", ".XXXXXX.", "..XXXX.."],
 "bee": ["..o..o..", ".oo..oo.", "..XXXX..", "X.XoXo.X", ".XXoXoX.", "..XoXo..", "...XX...", "........"], "note": ["...XXXXX", "...X...X", "...X...X", "...X...X", ".XXX.XXX", "XXXX.XXX", "XXX..XX.", "........"],
 "eye": ["........", "..XXXX..", ".X.oo.X.", "X.oooo.X", "X.oooo.X", ".X.oo.X.", "..XXXX..", "........"], "heart": [".XX..XX.", "XooXXXXX", "XoXXXXXX", "XXXXXXXX", ".XXXXXX.", "..XXXX..", "...XX...", "........"],
 "box": ["XXXXXXXX", "X......X", "X.oooo.X", "XXXXXXXX", "X..oo..X", "X..oo..X", "X......X", "XXXXXXXX"], "fish": ["........", "..XXX..X", ".XXXXXXX", "XoXXXXX.", "XXXXXXX.", ".XXXXXXX", "..XXX..X", "........"], "x": ["XX....XX", "XXX..XXX", ".XXXXXX.", "..XXXX..", "..XXXX..", ".XXXXXX.", "XXX..XXX", "XX....XX"]}
def casing(n, c, wood=False):
    if wood: b = cp(wood+"_planks"); a = avg(wood+"_planks")
    else: noise("_c", pal(c, 3, .92, 1.08), 4, .25); b = tiles.pop("_c"); a = c
    frame(b, mul(a, .55), mul(a, 1.2)); return b, a
def mtex(n, c, icon, ink, core, wood=False, lit=None):
    """top / side / front(+lit) textures of a machine."""
    b, a = casing(n, c, wood); t = b.copy(); rect(t, 4, 4, 12, 12, mul(a, .72)); rect(t, 5, 5, 11, 11, mul(a, .5)); put(n+"_top", t); s = b.copy(); rect(s, 7, 1, 9, 15, mul(a, .8)); put(n+"_side", s)
    for sfx, k1, k2 in (("_front", ink, core),)+((("_front_lit", mix(ink, lit, .45), lit),) if lit else ()):
        f = b.copy(); rect(f, 3, 3, 13, 13, mul(a, .38))
        for y, row in enumerate(ICON[icon]):
            for x, ch in enumerate(row):
                if ch != ".": px(f, 4+y, 4+x, k1 if ch == "X" else k2)
        put(n+sfx, f)
def face(n): return dict(top=n+"_top", side=n+"_side", bottom=n+"_side", front=n+"_front")
ms = dict(hardness=3, tool="pickaxe", tier=1, sound="stone"); ww = dict(hardness=2, tool="axe", sound="wood")

machines = {"furnace": dict(name="화로", inputs=1, fuel=True, recipes=["furnace"])}
def M(n, kn, c, icon, ink, core, inputs, fuel, recipes, craft, speed=1.0, wood=False, lit="ffb040", desc="", light=12, **k):
    mtex(n, c, icon, ink, core, wood, lit)
    B(n, kn, face(n), orient="facing", use="machine", machine=n, desc=desc, lit=dict(tex={**face(n), "front": n+"_front_lit"}, light=light if fuel else 0), **(ww if wood else ms), **fn)
    machines[n] = dict(name=kn, inputs=inputs, fuel=fuel, recipes=recipes, speed=speed, **k); RP(n, 1, *craft)
Mt = {"C": "cobble", "I": "iron_ingot", "P": "iron_plate", "G": "gear", "F": "furnace", "K": "copper_plate", "W": "#planks", "S": "stick", "B": "bricks", "L": "glass", "E": "ember_dust", "Z": "steel_plate", "T": "string", "N": "stone_bricks", "D": "crystal", "U": "bucket"}
eng = "engineer"
M("blast_furnace", "용광로", "565a63", "flame", "8a8f99", "3a3a40", 1, True, ["furnace"], (["III", "IFI", "NNN"], Mt), 2.2, group="metal", desc="광석과 금속을 2배 빠르게 제련")
M("smoker", "훈연기", "6a4a34", "flame", "a88a68", "3a2a20", 1, True, ["furnace"], ([" W ", "WFW", " W "], Mt), 2.2, group="food", desc="음식을 2배 빠르게 조리")
M("kiln", "가마", "a05a42", "flame", "d8a088", "4a2418", 2, True, ["kiln"], (["BBB", "BFB", "BBB"], Mt), 1.2, desc="도자기·기와·유약 타일을 굽는다")
M("alloy_smelter", "합금로", "4c5462", "drop", "9aa4b4", "f08030", 2, True, ["alloy"], (["KIK", "FUF", "BBB"], Mt), 1.0, desc="두 금속을 섞어 합금을 만든다")
M("crusher", "분쇄기", "70747c", "gear", "c4c8ce", "3a3d44", 1, True, ["crusher"], (["GGG", "I I", "CCC"], Mt), 1.0, desc="광석을 부숴 두 배의 가루를 얻는다")
M("press", "압착기", "6a7280", "press", "c0c8d4", "f0c050", 1, False, ["press"], (["IGI", " I ", "PPP"], {**Mt, "P": "iron_block" if False else "stone_bricks"}), 1.0, desc="금속을 판으로 누른다")
M("mill", "제분기", "b0905c", "wheat", "f0d890", "8a6a30", 1, False, ["mill"], (["WSW", "WNW", "WNW"], Mt), 1.0, "birch", desc="곡물을 가루로 빻는다")
M("cooking_pot", "가마솥 조리대", "4a4c54", "pot", "a0a4ac", "e8e8f0", 4, True, ["pot"], (["I I", "IUI", "BBB"], Mt), 1.0, desc="여러 재료로 국·찌개·죽을 끓인다")
M("oven", "오븐", "8a4a3a", "flame", "e0b0a0", "ffd060", 3, True, ["oven", "bake"], (["BBB", "PFP", "BBB"], Mt), 1.2, desc="빵·파이·구이를 굽는다")
M("juicer", "착즙기", "d8a040", "drop", "fff0c0", "f06030", 2, False, ["juicer"], ([" G ", "LSL", "WWW"], Mt), 1.0, "acacia", desc="과일과 빈 병으로 음료를 만든다")
M("drying_rack", "건조대", "a08050", "sun", "f8e080", "f0b030", 1, False, ["dryer"], (["SSS", "STS", "W W"], Mt), .7, "oak", desc="햇볕에 말려 육포·건과일을 만든다")
M("fermenter", "발효통", "7a5a3a", "bottle", "d8c8a0", "b86a30", 2, False, ["ferment"], (["WIW", "W W", "WIW"], Mt), .5, "maple", desc="김치·치즈·식초·장을 숙성한다")
M("brewing_stand", "양조대", "3a3450", "bottle", "b0a0e0", "e070f0", 3, "ember_dust", ["brew"], ([" E ", "LDL", "NNN"], Mt), 1.0, lit="f090ff", desc="물병과 재료로 물약을 만든다 (연료: 잿불 가루)")
M("composter", "퇴비통", "5a7a3a", "leaf", "a8d868", "4a6a2a", 1, False, ["compost"], (["W W", "W W", "WWW"], Mt), .8, "willow", desc="식물을 비료로 바꾼다")
M("churn", "교유기", "c8b898", "drop", "ffffff", "f8e890", 2, False, ["churn"], ([" S ", "WUW", "WWW"], Mt), 1.0, "birch", desc="우유로 버터·치즈·크림을 만든다")
M("freezer", "냉동고", "b8d0e0", "snow", "ffffff", "60a8e8", 2, False, ["freezer"], (["PPP", "PZP", "PPP"], {"P": "tin_plate", "Z": "blue_ice"}), .8, lit="c0f0ff", desc="얼음과 차가운 디저트를 만든다")
M("recycler", "분해기", "4a5a50", "x", "90c0a0", "e06040", 1, True, ["recycle"], (["GPG", "PFP", "GPG"], Mt), 1.0, desc="금속 도구·갑옷을 조각으로 되돌린다")
M("extractor", "추출기", "705088", "drop", "d0a8f0", "60e0c0", 1, False, ["extract"], (["LGL", "KDK", "PPP"], Mt), 1.0, lit="90ffd8", desc="꽃과 재료에서 염료·정수를 뽑는다")
machines["furnace"]["speed"] = 1.0
cfb = [[0, 0, .125, 1, .25, .375], [0, 0, .625, 1, .25, .875], [.125, .25, 0, .375, .4375, 1], [.625, .25, 0, .875, .4375, 1]]
cf = cp("oak_log"); cf[6:10, 3:13, :3] = hexc("e85a18"); cf[7:9, 5:11, :3] = hexc("ffc040"); put("campfire", cf); machines["campfire"] = dict(name="모닥불", inputs=1, fuel=False, recipes=["furnace"], group="food", speed=.4)
B("campfire", "모닥불", shape="box", boxes=cfb, use="machine", machine="campfire", light=14, contact_damage=1, contact="floor", particles="smoke", hardness=1, tool="axe", sound="wood", desc="연료 없이 천천히 음식을 굽는다", **fn); RP("campfire", 1, [" S ", "SCS", "LLL"], {"S": "stick", "C": "#coal", "L": "#logs"})

def ST(n, kn, c, icon, ink, core, craft, wood=False, desc="", **k):
    mtex(n, c, icon, ink, core, wood); B(n, kn, face(n), orient="facing", use="station", station=n, desc=desc, **(ww if wood else ms), **fn); RP(n, 1, *craft)
ST("sawmill", "제재소", "8a6a40", "saw", "d4d9de", "6a4a28", (["PGP", "WWW", "W W"], Mt), "oak", "목재를 적은 재료로 가공")
ST("stonecutter", "석재 절단기", "80848c", "saw", "e0e4ea", "50545c", (["PGP", "NNN"], Mt), False, "석재를 낭비 없이 가공")
ST("loom", "직조기", "b0905c", "thread", "8a6640", "f0f0f0", (["TTT", "SWS", "W W"], Mt), "birch", "실·양털로 천을 짠다")
ST("smithy", "대장간 작업대", "4a4e58", "anvil", "b0b8c4", "f08030", (["III", "PFP", "N N"], Mt), False, "금속 도구·무기·갑옷 제작")
ST("jeweler", "세공대", "5a6a8a", "gem", "70d8f0", "ffffff", (["PDP", "WWW", "W W"], Mt), "ebony", "보석과 장신구 세공")
ST("engineer", "기계 제작대", "6a6048", "gear", "e0b850", "4a4028", (["GPG", "WWW", "I I"], Mt), "mahogany", "기계·자동화 블록 제작")
ST("altar", "각인대", "2a1c48", "rune", "a070f0", "f0c0ff", (["DBD", "OOO", "OOO"], {"D": "crystal", "B": "book", "O": "obsidian"}), False, "경험치로 장비에 힘을 새긴다", light=7, dim=True)
ST("anvil", "수리 모루", "3c4048", "anvil", "a0a8b4", "ffffff", (["BBB", " I ", "III"], {"B": "iron_block", "I": "iron_ingot"}), False, "장비 수리·각인서 적용·강화")
ST("tannery", "무두질대", "8a5a38", "hole", "d8a070", "5a3418", (["LTL", "WWW", "W W"], {**Mt, "L": "leather"}), "maple", "가죽 갑옷·가방·활 제작")

# ------------------------------------------------------------ signals
noise("lever", ["6b6e76", "80838b", "8a6640"], 5, .4); B("lever", "레버", "lever", shape="lever", use="lever", signal="source", hardness=.5, sound="wood", desc="신호를 켜고 끈다", **fn); RP("lever", 1, ["S", "C"], Mt, "hand")
B("stone_button", "돌 버튼", "stone", shape="button", use="button", hold=1.0, signal="source", hardness=.5, **{k: v for k, v in st.items() if k != "tier"}, **fn); R("stone_button", 1, {"stone": 1}, "hand")
for b_ in blocks:
    if b_.get("shape") in ("button", "plate"): b_["signal"] = "source"
for n, kn, t, who, src in (("stone_plate", "돌 압력판", "stone", "living", "stone"), ("gold_plate_trigger", "황금 압력판", "gold_block", "player", "gold_ingot"), ("iron_plate_trigger", "철 압력판", "iron_block", "item", "iron_ingot")):
    B(n, kn, t, shape="plate", plate=who, signal="source", hardness=.5, sound="stone", desc={"living": "생물에 반응", "player": "플레이어에만 반응", "item": "아이템에만 반응"}[who], **fn); RP(n, 1, ["XX"], {"X": src})
wt = blank(); rect(wt, 6, 0, 10, 16, "4a2a6a"); rect(wt, 0, 6, 16, 10, "4a2a6a"); rect(wt, 7, 0, 9, 16, "6a3a9a"); rect(wt, 7, 0, 9, 16, "6a3a9a"); rect(wt, 0, 7, 16, 9, "6a3a9a"); put("wire", wt)
wo = wt.copy(); m_ = wo[..., 3] > 0; wo[m_] = [176, 96, 255, 255]; rect(wo, 7, 0, 9, 16, "f0d0ff"); rect(wo, 0, 7, 16, 9, "f0d0ff"); put("wire_on", wo)
B("wire", "마력선", shape="flat", signal="wire", soil="any", flat_icon=True, hardness=0, sound="glass", lit=dict(tex="wire_on", light=4), desc="신호를 최대 64칸 전달", **fn); R("wire", 8, {"ember_dust": 1, "copper_ingot": 1}, "hand")
def SG(n, kn, c, icon, ink, core, craft, **k):
    mtex(n, c, icon, ink, core, False, "ffe070"); o = k.pop("orient", "facing"); f_ = face(n)
    lit = k.pop("lit_light", 0)
    B(n, kn, f_, orient=o, lit=dict(tex={**f_, "front": n+"_front_lit"}, light=lit), **ms, **fn, **k); RP(n, k.get("count_", 1), *craft)
SG("day_sensor", "햇빛 감지기", "c8b070", "sun", "fff0a0", "f0b030", (["LLL", "DWD", "PPP"], {**Mt, "W": "wire"}), signal="source", auto="day_sensor", desc="낮에 신호를 낸다 (사용: 낮/밤 전환)", use="invert")
SG("motion_sensor", "움직임 감지기", "505a70", "eye", "e0e8f8", "50c0f0", (["PLP", "PDP", "PWP"], {**Mt, "W": "wire"}), signal="source", auto="motion_sensor", desc="6칸 안의 생물을 감지하면 신호")
SG("signal_inverter", "신호 반전기", "6a4a7a", "x", "d0a0f0", "ffffff", ([" T ", "NWN"], {"T": "torch", "N": "stone", "W": "wire"}), signal="inverter", auto="inverter", desc="신호를 반대로 바꾼다")
SG("signal_clock", "신호 시계", "7a6a4a", "gear", "f0d890", "ffffff", (["PGP", "GWG", "PGP"], {**Mt, "W": "wire"}), signal="source", auto="clock", desc="1초마다 신호를 껐다 켠다")

# ------------------------------------------------------------ automation
def AU(n, kn, c, icon, ink, core, slots, desc, craft, signal=False, station=eng, **k):
    mtex(n, c, icon, ink, core); kk = dict(orient="facing")
    if slots: kk.update(use="chest", slots=slots)
    if signal: kk["signal"] = "consumer"
    kk.update(k); B(n, kn, face(n) if kk.get("orient") == "facing" else dict(top=n+"_front", side=n+"_side", bottom=n+"_side"), auto=n, desc=desc, **ms, **fn, **kk); RP(n, 1, *craft, station=station)
AU("hopper", "깔때기", "5a5e68", "drop", "a0a6b0", "303238", 5, "위의 보관함·떨어진 아이템을 모아 아래로 옮긴다", (["I I", "ICI", " I "], {"I": "iron_ingot", "C": "#chests"}), orient="")
AU("conveyor", "운반 벨트", "44484f", "arrow", "e0b030", "e0b030", 0, "위의 아이템·생물을 앞으로 옮긴다", (["LLL", "GIG"], {"L": "leather", "G": "gear", "I": "iron_ingot"}))
patch("conveyor", shape="box", boxes=[[0, 0, 0, 1, .25, 1]], tex=dict(top="conveyor_front", side="conveyor_side")); drop_key("conveyor", "orient"); patch("conveyor", orient="facing", belt=1.8)
AU("dropper", "투하기", "7a7e88", "hole", "c0c4cc", "202228", 9, "신호를 받으면 아이템을 떨어뜨린다", (["CCC", "C C", "CWC"], {**Mt, "W": "wire"}), True)
AU("dispenser", "발사기", "6a6e78", "hole", "c0c4cc", "d04030", 9, "신호를 받으면 화살·물약·구슬을 쏜다", (["CCC", "CBC", "CWC"], {**Mt, "W": "wire", "B": "bow"}), True)
AU("breaker", "자동 채굴기", "4c6a78", "pick", "a0e0f0", "8a6640", 9, "신호마다 앞의 블록을 캔다", (["PIP", "GXG", "PWP"], {**Mt, "W": "wire", "X": "iron_pickaxe"}), True)
AU("placer", "자동 설치기", "786a4c", "box", "f0e0a0", "8a6640", 9, "신호마다 앞에 블록을 놓는다", (["PIP", "GHG", "PWP"], {**Mt, "W": "wire", "H": "#chests"}), True)
AU("harvester", "자동 수확기", "4a7a3a", "wheat", "f0d860", "3a5a20", 18, "앞쪽 9×9칸의 다 자란 작물을 수확하고 다시 심는다", (["PXP", "GHG", "PDP"], {**Mt, "X": "iron_hoe", "H": "#chests"}))
AU("sprinkler", "살수기", "3a6aa0", "drop", "a0d8ff", "ffffff", 0, "주변 9×9 경작지를 적시고 성장을 돕는다", ([" K ", "KUK", "GKG"], {**Mt, "U": "water_bucket"}), orient="")
AU("vacuum", "자석 수집기", "a03040", "magnet", "f0f0f0", "e04050", 18, "8칸 안의 아이템을 끌어 모은다", (["I I", "IDI", "PHP"], {**Mt, "H": "#chests"}))
AU("fan", "송풍기", "7a8a90", "fan", "e0f0f4", "4a5a60", 0, "앞쪽 6칸의 생물과 아이템을 밀어낸다 (신호로 정지)", (["PPP", "GIG", "PPP"], Mt), True)
AU("jump_pad", "점프대", "50a060", "arrow", "d0ffd0", "80e090", 0, "밟으면 높이 튀어 오른다", (["SSS", "GPG"], {**Mt, "S": "slime_gel"}), orient=""); patch("jump_pad", shape="box", boxes=[[0, 0, 0, 1, .25, 1]])
AU("elevator", "승강기 발판", "6050a0", "arrow", "e0d0ff", "a080f0", 0, "같은 줄의 승강기 사이를 점프/웅크리기로 이동", (["WWW", "WDW", "WGW"], {**Mt, "W": "#wool"}), orient="")
AU("repeller", "수호석", "406080", "rune", "80d0ff", "ffffff", 0, "반경 24칸에 몬스터가 나타나지 않는다", (["XDX", "DLD", "XDX"], {"X": "silver_ingot", "D": "crystal", "L": "lantern"}), orient="", light=10, dim=True)
AU("beacon", "치유의 등대", "d8d0b0", "heart", "ff80a0", "ffffff", 0, "반경 16칸의 플레이어를 천천히 치유한다", (["GEG", "EDE", "GEG"], {"G": "gold_ingot", "E": "#gems", "D": "crystal_block"}), orient="", light=15, dim=True)
AU("trough", "여물통", "8a6a44", "wheat", "f0d870", "8a6a30", 9, "주변 가축에게 자동으로 먹이를 준다", (["W W", "WHW"], {**Mt, "H": "hay_bale"}), orient="")
AU("fish_trap", "통발", "6a7a50", "fish", "c0d8e0", "303840", 9, "물속에 두면 물고기를 잡는다", (["STS", "T T", "STS"], Mt), orient="", station="workbench")
AU("quarry", "조약돌 생성기", "505460", "pick", "a0a4ac", "f08030", 9, "조약돌을 끝없이 만들어 낸다", (["PXP", "UGV", "PPP"], {**Mt, "X": "iron_pickaxe", "U": "water_bucket", "V": "lava_bucket"}))
AU("mob_trap", "자동 창살", "7a3a3a", "x", "e8e8f0", "c02020", 0, "위에 선 생물에게 피해를 준다 (신호로 정지)", (["SSS", "PPP", "GWG"], {**Mt, "S": "iron_sword", "W": "wire"}), True, orient="")
B("beehive", "벌통", dict(top="hay_top", side="hive_side", front="hive_side"), orient="facing", use="chest", slots=3, auto="hive", desc="주변에 꽃이 있으면 꿀과 밀랍이 모인다", **ww, **fn); RP("beehive", 1, ["WWW", "TTT", "WWW"], Mt)
B("wild_hive", "야생 벌집", "hive_side", use="chest", slots=3, auto="hive", hidden=True, drop="", loot="wild_hive", hardness=.6, sound="wood", tool="axe"); loot["wild_hive"] = [base.L("honeycomb", 1, 3), base.L("beeswax", 1, 2)]
tags["chests"] = ["chest"]+[n+"_crate" for n in WOODS]+[n+"_barrel" for n in WOODS]

# ------------------------------------------------------------ interactive
def IT(n, kn, use, tex, craft, desc="", station="workbench", props=None, **k): B(n, kn, tex, use=use, desc=desc, **{**(props or ww), **k}, **fn); RP(n, 1, *craft, station=station)
mtex("note_block", "7a4a30", "note", "f0d0a0", "ffffff", "mahogany"); IT("note_block", "소리 블록", "note", "note_block_front", (["WWW", "WEW", "WWW"], Mt), "사용하면 음을 바꾸고 신호로 연주한다", signal="consumer")
mtex("jukebox", "5a3a6a", "note", "f0b0ff", "ffffff", "ebony"); IT("jukebox", "주크박스", "jukebox", ("jukebox_top", "jukebox_front", "jukebox_side"), (["WWW", "WDW", "WWW"], Mt), "음악을 재생한다")
base.metal("bell", ["c08a1b", "e8b62c", "f7d055"]); IT("bell", "종", "bell", "bell", ([" S ", "XXX", "X X"], {"S": "stick", "X": "gold_ingot"}), "울리면 주변 몬스터가 드러난다", shape="box", boxes=[[.25, .125, .25, .75, .25, .75], [.3125, .25, .3125, .6875, .75, .6875], [.4375, .75, .4375, .5625, 1, .5625]], props=ms, signal="consumer")
mtex("waypoint", "2a4a5a", "rune", "50e0d0", "ffffff"); IT("waypoint", "이정표 석", "waypoint", ("waypoint_front", "waypoint_front", "waypoint_side"), (["DGD", "GWG", "NNN"], {**Mt, "W": "warpstone", "G": "gold_ingot"}), "등록한 이정표끼리 순간이동", props=ms, light=8, dim=True)
mtex("trash", "50545a", "x", "e05040", "ffffff"); IT("trash", "휴지통", "trash", ("trash_top", "trash_front", "trash_side"), (["P P", "P P", "PPP"], Mt), "손에 든 아이템을 없앤다", props=ms)
mtex("safe", "4a5a6a", "hole", "c0d0e0", "f0c040"); IT("safe", "금고", "chest", dict(top="safe_top", side="safe_side", front="safe_front"), (["ZZZ", "ZHZ", "ZZZ"], {**Mt, "H": "chest"}), "놓은 사람과 관리자만 열 수 있다", props=ms, orient="facing", slots=27, private=True)
mtex("void_chest", "1c1230", "box", "a060f0", "f0c0ff"); IT("void_chest", "공허 상자", "void_chest", dict(top="void_chest_top", side="void_chest_side", front="void_chest_front"), (["OOO", "ODO", "OOO"], {"O": "obsidian_bricks", "D": "shadow_essence"}), "어디서 열어도 내 물건이 이어진다", props=ms, orient="facing", light=6, dim=True)
B("large_chest", "대형 상자", ("chest_top", "chest_side", "chest_top"), use="chest", slots=54, hardness=3, tool="axe", sound="wood", desc="54칸 보관함", **fn); RP("large_chest", 1, ["I", "H", "H"], {"I": "iron_ingot", "H": "chest"})
fc = cp("birch_planks"); frame(fc, "6a4d31"); rect(fc, 3, 3, 13, 13, "f4f2ec"); rect(fc, 5, 7, 9, 8, "1a1a20"); rect(fc, 8, 7, 9, 11, "1a1a20"); put("clock", fc); IT("clock", "벽시계", "clock", "clock", (["XGX", "GEG", "XGX"], {"X": "gold_ingot", "G": "gear", "E": "ember_dust"}), "지금 시각과 날짜를 알려 준다", shape="panel", boxes=[[.125, .125, 0, .875, .875, .125]])
mtex("barometer", "8a9aa8", "snow", "ffffff", "60a0e0"); IT("barometer", "날씨 관측기", "barometer", "barometer_front", (["LKL", "KEK", "LKL"], Mt), "다음 날씨 변화를 알려 준다", props=ms)
mtex("sink", "d8dce0", "drop", "60a8f0", "ffffff"); IT("sink", "개수대", "sink", ("sink_top", "sink_front", "sink_side"), (["K K", "KUK", "NNN"], Mt), "양동이와 병에 물을 채운다", props=ms)
mtex("planter", "7a5a3a", "leaf", "80c850", "4a8a30", "pine"); tiles["planter_top"] = cp("farmland"); frame(tiles["planter_top"], "5a3c22"); IT("planter", "화단 상자", "", ("planter_top", "planter_side", "planter_side"), (["XDX", "XXX"], {"X": "#planks", "D": "dirt"}), "항상 촉촉한 경작지", farm=2); drop_key("planter", "use")
mtex("scarecrow_core", "8a7a4a", "x", "f0e0a0", "c06030"); B("scarecrow", "허수아비", "hay_side", shape="box", boxes=[[.4375, 0, .4375, .5625, 1.0, .5625], [0, .5, .4375, 1, .625, .5625], [.3125, .6875, .3125, .6875, 1, .6875]], auto="repeller", radius=10, desc="반경 10칸에 몬스터가 나타나지 않는다", **ww, **fn); RP("scarecrow", 1, [" P ", "SHS", " S "], {"P": "carved_pumpkin", "S": "stick", "H": "hay_bale"}); [tiles.pop("scarecrow_core"+s) for s in ("_top", "_side", "_front")]
patch("bed", use="bed"); patch("torch", shape="torch"); drop_key("torch", "box"); patch("vine_ladder", name="덩굴 사다리", flat_icon=True, sway=False); patch("cactus", soil="sand")
t = blank(); rect(t, 6, 7, 16, 9, "7a5530"); rect(t, 6, 7, 16, 8, "8f6640"); rect(t, 6, 7, 8, 9, "ffb030"); rect(t, 6, 7, 7, 9, "fff0a0"); put("torch", t)
for n, kn, c, l, src in (("crystal_torch", "수정 횃불", "50e0ff", 14, "crystal"), ("ghost_torch", "유령 횃불", "a0ffd8", 11, "shadow_essence"), ("copper_torch", "구리 횃불", "60e060", 13, "copper_nugget")):
    q = t.copy(); rect(q, 6, 7, 8, 9, c); rect(q, 6, 7, 7, 9, mix(c, "ffffff", .7)); put(n, q); B(n, kn, shape="torch", flat_icon=True, hardness=0, light=l, sound="wood", **fn); R(n, 4, {"stick": 1, "#coal": 1, src: 1}, "hand")
patch("torch", flat_icon=True); patch("mossy_bricks", name="이끼 낀 석재 벽돌")

# ------------------------------------------------------------ decoration models
def DM(n, kn, tex, boxes, craft, station="workbench", **k): B(n, kn, tex, shape="box", boxes=boxes, **{**ww, **k}, **dc); RP(n, 1, *craft, station=station)
DM("pig_statue", "선돼지 동상", "gold_block", [[.25, .1875, .125, .75, .5625, .875], [.3125, .375, .75, .6875, .75, 1], [.25, 0, .1875, .375, .1875, .3125], [.625, 0, .1875, .75, .1875, .3125], [.25, 0, .6875, .375, .1875, .8125], [.625, 0, .6875, .75, .1875, .8125]], (["XX ", "XXX", "X X"], {"X": "gold_ingot"}), orient="facing", **{"tool": "pickaxe", "sound": "metal"})
DM("golem_statue", "골렘 석상", "obsidian", [[.3125, 0, .375, .4375, .375, .625], [.5625, 0, .375, .6875, .375, .625], [.25, .375, .3125, .75, .8125, .6875], [.375, .8125, .375, .625, 1, .625], [.125, .25, .375, .25, .8125, .625], [.75, .25, .375, .875, .8125, .625]], (["X X", "XXX", " X "], {"X": "obsidian_shard"}), orient="facing", **{"tool": "pickaxe", "sound": "stone"})
for n, kn, t in (("clay_vase", "토기 화병", "terracotta"), ("marble_vase", "대리석 화병", "marble"), ("jade_vase", "옥 화병", "jade")): DM(n, kn, t, [[.3125, 0, .3125, .6875, .0625, .6875], [.25, .0625, .25, .75, .5625, .75], [.375, .5625, .375, .625, .75, .625], [.3125, .75, .3125, .6875, .875, .6875]], ([" X ", "X X", "XXX"], {"X": t}), tool="pickaxe", sound="stone")
DM("fireplace", "벽난로", "bricks", [[0, 0, 0, 1, .125, 1], [0, .125, 0, .1875, 1, 1], [.8125, .125, 0, 1, 1, 1], [.1875, .75, 0, .8125, 1, 1], [.1875, .125, 0, .8125, .75, .125]], (["BBB", "B B", "BCB"], {"B": "bricks", "C": "campfire"}), orient="facing", light=13, dim=True, tool="pickaxe", sound="stone")
DM("street_lamp", "가로등", "steel_sheet", [[.375, 0, .375, .625, .125, .625], [.4375, .125, .4375, .5625, .625, .5625], [.3125, .625, .3125, .6875, 1, .6875]], (["L", "X", "X"], {"L": "lantern", "X": "steel_ingot"}), light=15, dim=True, tool="pickaxe", sound="metal")
DM("candelabra", "촛대", "gold_block", [[.375, 0, .375, .625, .0625, .625], [.4688, .0625, .4688, .5313, .75, .5313], [.1875, .5, .4688, .8125, .5625, .5313], [.1875, .5625, .4375, .25, .75, .5625], [.75, .5625, .4375, .8125, .75, .5625]], (["CCC", " X ", "XXX"], {"C": "#candles", "X": "gold_nugget"}), light=12, dim=True, tool="pickaxe", sound="metal")
DM("bathtub", "욕조", "marble", [[0, 0, 0, 1, .125, 1], [0, .125, 0, .125, .625, 1], [.875, .125, 0, 1, .625, 1], [.125, .125, 0, .875, .625, .125], [.125, .125, .875, .875, .625, 1]], (["X X", "X X", "XXX"], {"X": "polished_marble"}), tool="pickaxe", sound="stone", use="sit")
DM("bench", "정원 벤치", "mahogany_planks", [[0, .375, .25, 1, .5, .875], [0, .5, .125, 1, 1, .25], [.0625, 0, .3125, .1875, .375, .8125], [.8125, 0, .3125, .9375, .375, .8125]], (["XXX", "XXX", "I I"], {"X": "#planks", "I": "iron_ingot"}), orient="facing", use="sit")
DM("globe", "지구본", "sapphire_block", [[.3125, 0, .3125, .6875, .0625, .6875], [.4688, .0625, .4688, .5313, .1875, .5313], [.25, .1875, .25, .75, .6875, .75]], ([" S ", "SXS", " G "], {"S": "sapphire", "X": "paper", "G": "gold_ingot"}))
DM("hourglass", "모래시계", "glass", [[.25, 0, .25, .75, .125, .75], [.3125, .125, .3125, .6875, .4375, .6875], [.4375, .4375, .4375, .5625, .5625, .5625], [.3125, .5625, .3125, .6875, .875, .6875], [.25, .875, .25, .75, 1, .75]], (["PPP", "GSG", "PPP"], {"P": "gold_nugget", "G": "glass", "S": "sand"}), sound="glass", use="clock")
DM("weapon_rack", "무기 거치대", "oak_planks", [[0, 0, 0, 1, 1, .125], [.125, .625, .125, .25, .75, .3125], [.75, .625, .125, .875, .75, .3125]], (["XXX", "I I", "XXX"], {"X": "#planks", "I": "iron_ingot"}), orient="facing", use="chest", slots=9)
DM("book_pile", "책 더미", "bookshelf", [[.125, 0, .1875, .8125, .1875, .75], [.1875, .1875, .125, .875, .375, .6875], [.25, .375, .25, .75, .5625, .8125]], (["B", "B", "B"], {"B": "book"}))
DM("sandcastle", "모래성", "sandstone", [[.125, 0, .125, .875, .375, .875], [.125, .375, .125, .375, .75, .375], [.625, .375, .625, .875, .75, .875], [.375, .375, .375, .625, 1, .625]], ([" X ", "XXX"], {"X": "sandstone"}), tool="shovel", sound="sand")
DM("snowman", "눈사람", "snow", [[.1875, 0, .1875, .8125, .4375, .8125], [.25, .4375, .25, .75, .75, .75], [.3125, .75, .3125, .6875, 1, .6875]], (["X", "X", "S"], {"X": "snow", "S": "stick"}), tool="shovel", sound="snow")
DM("tombstone", "묘비", "deepstone", [[.125, 0, .25, .875, .125, .75], [.1875, .125, .375, .8125, .875, .625], [.3125, .875, .375, .6875, 1, .625]], ([" X ", "XXX"], {"X": "deepstone"}), orient="facing", tool="pickaxe", sound="stone")
DM("feast_table", "잔칫상", "ebony_planks", [[.0625, 0, .0625, .1875, .3125, .1875], [.8125, 0, .0625, .9375, .3125, .1875], [.0625, 0, .8125, .1875, .3125, .9375], [.8125, 0, .8125, .9375, .3125, .9375], [0, .3125, 0, 1, .4375, 1]], (["XXX", "S S"], {"X": "ebony_planks", "S": "stick"}))
DM("jangdok", "장독", "terracotta_brown", [[.1875, 0, .1875, .8125, .0625, .8125], [.0625, .0625, .0625, .9375, .6875, .9375], [.1875, .6875, .1875, .8125, .75, .8125], [.125, .75, .125, .875, .875, .875]], (["XXX", "X X", "XXX"], {"X": "terracotta_brown"}), use="chest", slots=18, tool="pickaxe", sound="stone")
tags["candles"] = ["candle_"+c for c in COL]
PAINT = [("sunset", "노을"), ("mountain", "산수"), ("pig", "선돼지 초상"), ("obsidian", "흑요석 성"), ("sea", "바다"), ("forest", "숲"), ("night", "밤하늘"), ("flower", "꽃병")]
for i, (n, kn) in enumerate(PAINT):
    b = blank(); sky = ["f0884a", "b8d8e8", "a8d0f0", "2a1c48", "78b8e8", "8cc8a8", "14183a", "e8dcc0"][i]
    for y in range(S):
        for x in range(S): px(b, y, x, mix(sky, "ffffff", (y/15)*.35))
    if n == "sunset": rect(b, 5, 6, 9, 10, "fff0a0"); rect(b, 10, 1, 15, 15, "4a3a6a"); rect(b, 9, 3, 10, 12, "8a4a5a")
    elif n == "mountain":
        for x in range(S): h = int(6+abs((x*3) % 14-7)*.7); rect(b, h, x, 15, x+1, "5a7a6a"); px(b, h, x, "f0f4f4")
    elif n == "pig": rect(b, 4, 4, 12, 12, "f3c53c"); rect(b, 6, 5, 7, 6, "1a1a20"); rect(b, 6, 10, 7, 11, "1a1a20"); rect(b, 8, 6, 11, 10, "ec8cab"); px(b, 9, 7, "8a3a50"); px(b, 9, 8, "8a3a50"); rect(b, 2, 4, 4, 6, "f3c53c"); rect(b, 2, 10, 4, 12, "f3c53c")
    elif n == "obsidian": rect(b, 5, 3, 14, 6, "0c0716"); rect(b, 5, 10, 14, 13, "0c0716"); rect(b, 8, 6, 14, 10, "1c1230"); px(b, 7, 4, "ffd860"); px(b, 7, 11, "ffd860"); rect(b, 11, 7, 14, 9, "b060ff")
    elif n == "sea": rect(b, 8, 0, 16, 16, "2a62b0"); rect(b, 6, 6, 8, 11, "8a5a34"); rect(b, 2, 8, 6, 11, "f4f4f0")
    elif n == "forest":
        for x in (3, 7, 12): rect(b, 9, x, 14, x+1, "5a4028"); rect(b, 4+x % 3, x-2, 10, x+3, "2f7a3a")
    elif n == "night":
        r = rng("nightp"); [px(b, int(r.integers(1, 11)), int(r.integers(1, 15)), "ffffff") for _ in range(14)]; rect(b, 3, 10, 6, 13, "f8f0c0"); rect(b, 12, 0, 16, 16, "0a0c1a")
    else: rect(b, 9, 6, 14, 10, "3a6ab0"); [px(b, y, x, c) for y, x, c in ((5, 7, "e03048"), (4, 9, "f0c030"), (6, 5, "f080b0"), (6, 10, "a050d8"), (3, 7, "f0f0f0"))]; rect(b, 7, 7, 9, 9, "3f8a35")
    frame(b, "6a4d31"); put("painting_"+n, b); B("painting_"+n, "그림: "+kn, shape="panel", flat_icon=True, hardness=.4, sound="wood", **dc); R("painting_"+n, 1, {"stick": 4, "#wool": 1, ["dye_orange", "dye_silver_gray", "dye_yellow", "dye_purple", "dye_blue", "dye_green", "dye_black", "dye_pink"][i]: 1})
