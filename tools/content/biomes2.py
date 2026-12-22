"""Biomes (surface, ocean, mountain and underground) used by generator version 2."""
from .creatures import *
biomes = []; BN = {}
def BI(key, name, kind, t, h, w=0., tint=("ffffff",)*3, top="grass", fill="dirt", trees=(), dens=0, plants=(), pd=12, flowers=(), rare=0, off=0, hill=1., mount=1., amb="", music="", temp=None, under=None, **k):
    tn = [[round(int(c[i:i+2], 16)/255*(1.0), 3) for i in (0, 2, 4)] for c in tint]
    BN[key] = len(biomes); biomes.append(dict(id=key, name=name, kind=kind, t=t, h=h, w=w, tint=tn, top=top, fill=fill, trees=[list(x) for x in trees], tree_density=dens, plants=[list(x) for x in plants], plant_density=pd, flowers=list(flowers), flower_density=k.pop("fd", 3 if flowers else 0), offset=off, hill=hill, mount=mount, ambient=amb, temp=t if temp is None else temp, **({"under": under} if under else {}), **k))
# tints multiply the neutral grass / foliage / water texels
G0 = ("ffffff", "ffffff", "ffffff"); g = lambda a, b=None, c="ffffff": (a, b or a, c)
TG = [("tall_grass", 10), ("fern", 1)]; F3 = ["flower_red", "flower_yellow", "flower_blue"]
O, BI_, PI_ = "oak", "birch", "pine"
BI("plains", "평원", "land", .1, -.15, 0, G0, trees=[(O, 3), (BI_, 1)], dens=6, plants=TG, pd=24, flowers=F3+["daisy", "poppy", "cornflower"])
BI("forest", "숲", "land", .1, .25, 0, g("e8ffe0"), trees=[(O, 3), (BI_, 1), ("big_oak", 1)], dens=80, plants=TG, pd=14, flowers=F3+["violet", "bellflower"], extra=["mushroom", "brown_cap", "crimson_cap", "twigs"])
BI("mountains", "산악", "mountain", .05, 0, 0, g("e0f0e8"), trees=[(PI_, 1)], dens=20, plants=TG, pd=10, flowers=["cornflower", "lily"], rock="stone", hill=1.2)
BI("desert", "사막", "land", .75, -.6, 0, g("ffe8a0"), "sand", "sandstone", plants=[("cactus", 3), ("dead_bush", 4), ("dry_grass", 4)], pd=2, flowers=["desert_bloom"], fd=1, amb="dust", dry=True, hill=.8)
BI("snow", "설원", "land", -.7, .1, 0, g("e0f4ff"), "snow_grass", trees=[(PI_, 1)], dens=30, plants=[("frost_grass", 5), ("frostberry_bush", 1)], pd=8, flowers=["snowdrop"], amb="snow", cold=True)
BI("swamp", "늪", "land", .25, .7, -.2, ("b8c880", "a8b878", "90b088"), "grass", "mud", trees=[("swamp_oak", 1)], dens=32, plants=[("reed", 3), ("tall_grass", 5), ("fern", 2)], pd=18, flowers=["orchid"], flat=.9, amb="fireflies", lily=True, extra=["mushroom", "poison_cap"], patch="mud")
BI("ocean", "바다", "ocean", .1, 0, 0, G0, "sand", "sand", plants=[("seagrass", 4), ("kelp", 2)], pd=14)
BI("river", "강", "river", .1, 0, 0, G0, "sand", "dirt", plants=[("seagrass", 1)], pd=8, patch="clay")
BI("beach", "해변", "beach", .2, 0, 0, G0, "sand", "sand", trees=[("palm", 1)], dens=2, plants=[("reed", 2), ("seashells", 3)], pd=3)
# --- temperate
BI("meadow", "초원", "land", 0., .02, .5, g("f0ffe0"), trees=[(O, 1)], dens=2, plants=TG, pd=30, flowers=["daisy", "cornflower", "poppy", "bellflower", "tulip_red", "tulip_yellow", "tulip_pink"], fd=9, hill=1.1, amb="petals_rare")
BI("flower_field", "꽃 들판", "land", .15, .05, .85, g("f4ffe4"), trees=[(O, 1)], dens=1, plants=TG, pd=18, flowers=["tulip_red", "tulip_yellow", "tulip_pink", "daisy", "lavender", "marigold", "poppy", "cornflower", "violet", "lily", "rose"], fd=34, hill=.6)
BI("sunflower_field", "해바라기밭", "land", .3, -.1, .8, g("fff4c0"), plants=TG, pd=20, flowers=["sunflower", "sunflower", "daisy"], fd=20, hill=.6)
BI("birch_forest", "자작나무 숲", "land", 0., .3, .5, g("f0ffd8"), trees=[(BI_, 5), ("tall_birch", 2)], dens=80, plants=TG, pd=14, flowers=["lily", "daisy", "violet"])
BI("maple_forest", "단풍나무 숲", "land", -.12, .2, -.5, g("ffe0a0"), trees=[("maple", 4), (O, 1)], dens=78, plants=[("tall_grass", 4), ("leaf_litter", 8), ("twigs", 1), ("red_fern", 2)], pd=22, flowers=["chrysanthemum"], amb="leaves", extra=["brown_cap", "pine_shroom"])
BI("autumn_valley", "가을 골짜기", "land", -.1, -.08, -.75, g("ffd080"), trees=[("maple", 2), (BI_, 1)], dens=24, plants=[("dry_grass", 6), ("leaf_litter", 5), ("tall_grass", 4)], pd=26, flowers=["chrysanthemum", "marigold"], amb="leaves", hill=1.3)
BI("cherry_grove", "벚꽃 동산", "land", .05, .12, .95, g("e8ffe0"), trees=[("cherry", 1)], dens=52, plants=[("tall_grass", 5), ("petal_carpet", 9)], pd=26, flowers=["tulip_pink", "hibiscus"], amb="petals", off=5, hill=1.1)
BI("orchard", "과수원", "land", .22, .15, .6, g("f0ffd0"), trees=[("fruit_oak", 3), (BI_, 1)], dens=26, plants=[("tall_grass", 6), ("strawberry_bush", 1), ("blueberry_bush", 1), ("raspberry_bush", 1), ("gooseberry_bush", 1), ("grape_bush", 1)], pd=18, flowers=["daisy"])
BI("highland", "고원", "land", -.15, -.05, .1, g("d8f0c8"), "grass", trees=[(PI_, 1)], dens=4, plants=[("tall_grass", 6), ("heather", 4)], pd=22, flowers=["bellflower"], off=14, hill=1.5, extra=["pebbles"])
BI("heath", "히스 황야", "land", -.32, -.12, .3, g("d0d8b0"), "grass", plants=[("heather", 10), ("dry_grass", 3), ("blueberry_bush", 1)], pd=40, dens=1, trees=[(PI_, 1)], patch="peat", hill=.9)
BI("steppe", "스텝", "land", .12, -.45, .1, g("f0e090"), plants=[("dry_grass", 8), ("tall_grass", 5)], pd=34, trees=[("acacia", 1)], dens=1, hill=.5, patch="coarse_dirt")
BI("stone_field", "바위 벌판", "land", -.05, -.4, -.7, g("d8e8c0"), "grass", "stone", plants=[("pebbles", 5), ("tall_grass", 4)], pd=10, patch="stone", patchn=3, hill=1.4, boulders=6)
# --- hot
BI("acacia_savanna", "아카시아 사바나", "land", .55, -.25, 0, g("ffe070", "f0e080"), trees=[("acacia", 3), ("baobab", 1)], dens=9, plants=[("dry_grass", 8), ("tall_grass", 4)], pd=34, hill=.7)
BI("red_desert", "붉은 사막", "land", .8, -.7, -.6, g("ffc880"), "red_sand", "red_sandstone", plants=[("cactus", 2), ("dead_bush", 5)], pd=2, flowers=["desert_bloom"], fd=1, dry=True, amb="dust")
BI("badlands", "협곡 황무지", "land", .7, -.45, -.9, g("e8c070"), "red_sand", "terracotta", plants=[("dead_bush", 5), ("dry_grass", 2)], pd=3, dry=True, off=16, terrace=6, strata=["terracotta", "terracotta_orange", "red_sandstone", "terracotta_yellow", "terracotta_white", "terracotta_brown", "terracotta_red"], amb="dust")
BI("dunes", "모래 언덕", "land", .85, -.75, .3, g("ffe8a0"), "sand", "sandstone", plants=[("dead_bush", 2)], pd=1, dry=True, off=6, hill=2.2, amb="dust")
BI("salt_flat", "소금 평원", "land", .6, -.8, .85, g("f0e8c0"), "salt", "salt", plants=[("crystal_grass", 1)], pd=1, dry=True, hill=.1, flat=.95)
BI("oasis", "오아시스", "land", .72, -.3, .9, ("f0ff90", "e0ff90", "80fff0"), "grass", "sand", trees=[("palm", 1)], dens=34, plants=[("tall_grass", 6), ("reed", 3), ("fern", 2)], pd=30, flowers=["hibiscus", "desert_bloom"], flat=.7, lily=True, off=-3)
BI("mahogany_jungle", "마호가니 밀림", "land", .65, .6, 0, ("90ff80", "80f070", "70e8d8"), trees=[("mahogany", 3), ("giant_mahogany", 1), ("palm", 1)], dens=92, plants=[("fern", 8), ("tall_grass", 6), ("coffee_bush", 1)], pd=40, flowers=["hibiscus", "orchid"], vines=True, amb="spores_rare")
BI("bamboo_jungle", "대나무 숲", "land", .5, .5, .7, ("a0ff88", "90f078", "80f0d8"), trees=[("mahogany", 1)], dens=16, plants=[("bamboo", 12), ("fern", 4), ("tall_grass", 4)], pd=46, flowers=["camellia"], vines=True)
BI("mangrove_swamp", "맹그로브 늪", "land", .6, .85, -.4, ("a0c860", "98c870", "78c0a0"), "mud", "mud", trees=[("mangrove", 1)], dens=58, plants=[("seagrass", 2), ("reed", 3), ("fern", 4)], pd=16, flat=1., off=-1, lily=True, amb="fireflies")
BI("willow_wetland", "버드나무 습지", "land", .12, .62, .55, ("c0e890", "b8e088", "90d8c8"), trees=[("willow", 1)], dens=26, plants=[("reed", 4), ("tall_grass", 7), ("fern", 3)], pd=30, flowers=["orchid", "lily", "violet"], flat=.85, lily=True, amb="fireflies")
BI("palm_coast", "야자 해안", "beach", .7, .3, 0, ("f0ff90", "e0ff90", "70fff0"), "sand", "sand", trees=[("palm", 1)], dens=22, plants=[("seashells", 4), ("dry_grass", 1)], pd=5)
# --- cold
BI("taiga", "침엽수림", "land", -.45, .3, 0, g("c0e8d0"), "podzol", trees=[(PI_, 4), ("giant_pine", 1)], dens=84, plants=[("fern", 6), ("tall_grass", 3), ("blueberry_bush", 1), ("twigs", 1)], pd=20, extra=["pine_shroom", "brown_cap", "crimson_cap"], cold=False)
BI("snowy_plains", "눈 덮인 평야", "land", -.75, -.3, 0, g("e0f4ff"), "snow_grass", trees=[(PI_, 1)], dens=2, plants=[("frost_grass", 5), ("snow_layer", 5)], pd=14, amb="snow", cold=True, hill=.6)
BI("ice_spikes", "얼음 첨탑", "land", -.9, 0., .8, g("d0f0ff"), "snow", "packed_ice", spikes=True, amb="snow", cold=True, hill=.8)
BI("glacier", "빙하", "land", -.92, .4, -.5, g("d0f0ff"), "snow", "packed_ice", rock="blue_ice", amb="snow", cold=True, off=12, hill=1.2)
BI("frozen_peaks", "얼어붙은 봉우리", "mountain", -.65, 0, 0, g("d8f0ff"), "snow_grass", trees=[(PI_, 1)], dens=16, plants=[("frost_grass", 3)], pd=5, rock="stone", snowline=60, amb="snow", cold=True)
BI("jagged_peaks", "톱니 산맥", "mountain", -.2, -.1, .6, g("d8e8e0"), rock="granite", trees=[(PI_, 1)], dens=8, plants=TG, pd=6, hill=1.8, mount=1.25, boulders=3)
# --- special / fantasy
BI("volcano", "화산", "mountain", .75, -.3, -.7, g("b09080"), "basalt", "basalt", rock="basalt", crater=True, plants=[("ember_grass", 3), ("ember_cap", 1)], pd=5, amb="embers", hot=True, patch="magma", patchn=11, mount=1.15)
BI("ash_waste", "잿빛 황무지", "land", .9, -.35, -.95, g("a09090"), "ash", "basalt", plants=[("dead_bush", 4), ("ember_grass", 3)], pd=5, amb="ash", hot=True, patch="basalt", boulders=4)
BI("ember_forest", "잿불 숲", "land", .85, .1, -.85, g("d08060", "ffffff"), "ash", "basalt", trees=[("emberwood", 1)], dens=60, plants=[("ember_grass", 9), ("ember_cap", 1), ("fireberry_bush", 1)], pd=22, flowers=["fire_lily"], amb="embers", hot=True)
BI("basalt_fields", "현무암 지대", "mountain", .35, -.2, -.6, g("a0a890"), "basalt", "basalt", rock="basalt", plants=[("ember_grass", 1), ("pebbles", 2)], pd=4, columns=True, mount=.8)
BI("ghost_forest", "유령 숲", "land", -.35, .45, -.9, ("a0b8b0", "ffffff", "a0c8c8"), "podzol", trees=[("ghostwood", 1)], dens=66, plants=[("ghost_grass", 8), ("fern", 2)], pd=26, flowers=["ghost_orchid", "moonflower"], amb="spirits", dark=True)
BI("ebony_grove", "흑단 숲", "land", .35, .4, -.95, ("708878", "789080", "6090a0"), "podzol", trees=[("ebony", 1)], dens=96, plants=[("fern", 5), ("glowshroom", 2)], pd=18, flowers=["blue_rose"], amb="spirits", dark=True, extra=["poison_cap", "glowshroom", "truffle"])
BI("crystal_fields", "수정 평원", "land", -.3, -.6, .95, g("c0b0ff"), "crystal_soil", "crystal_soil", plants=[("crystal_grass", 10), ("amethyst_cluster", 1), ("sapphire_cluster", 1)], pd=20, crystals=5, amb="sparkle", hill=1.2)
BI("spore_forest", "포자 숲", "land", .3, .75, .95, g("60c0c0"), "spore_soil", "dirt", trees=[("giant_glowcap", 3), ("giant_browncap", 1)], dens=48, plants=[("spore_grass", 9), ("glowshroom", 2)], pd=26, flowers=["spore_blossom"], amb="spores")
BI("mushroom_island", "버섯 섬", "land", .05, .9, .8, g("c0a0c8"), "mycel", "dirt", trees=[("giant_redcap", 2), ("giant_browncap", 2)], dens=22, plants=[("mushroom", 4), ("brown_cap", 3), ("crimson_cap", 3), ("golden_cap", 1)], pd=14, amb="spores_rare")
BI("moon_valley", "달빛 골짜기", "land", -.55, -.55, .9, g("a0b0e8"), "ash", "moonstone", plants=[("ghost_grass", 4)], pd=9, flowers=["moonflower"], fd=5, amb="sparkle", hill=.8, craters=True, patch="moonstone", patchn=9)
BI("obsidian_wastes", "흑요석 황야", "land", .55, -.05, -1., g("9080a8"), "voidrock", "obsidian", plants=[("dead_bush", 2), ("ember_grass", 2)], pd=3, amb="ash", patch="obsidian", spires=5, hill=1.4)
BI("sulfur_springs", "유황 온천", "land", .45, .12, -.8, ("e0e080", "e0e080", "90ffe0"), "coarse_dirt", "sulfur", plants=[("dry_grass", 4), ("tall_grass", 3)], pd=12, patch="sulfur", patchn=3, pools=True, amb="steam")
BI("lake", "호수 지대", "land", .08, .45, .25, ("e0ffd0", "e0ffd0", "a0f0ff"), trees=[(O, 1), (BI_, 1)], dens=18, plants=TG+[("reed", 2)], pd=22, flowers=["lily", "bellflower"], flat=.8, off=-4, lily=True)
BI("bog", "이탄 늪지", "land", -.28, .72, .2, ("a0a870", "98a070", "807850"), "peat", "peat", trees=[("swamp_oak", 1), (PI_, 1)], dens=14, plants=[("reed", 3), ("fern", 3), ("tall_grass", 3)], pd=20, flat=.9, amb="fireflies", patch="moss", patchn=4)
# --- water
BI("deep_ocean", "깊은 바다", "ocean", .05, -.5, 0, ("ffffff", "ffffff", "8098d0"), "gravel", "stone", plants=[("kelp", 2), ("seagrass", 1)], pd=6, off=-12)
BI("warm_ocean", "따뜻한 바다", "ocean", .65, .1, 0, ("ffffff", "ffffff", "80f8f0"), "sand", "sand", plants=[("seagrass", 6)], pd=18)
BI("coral_reef", "산호초", "ocean", .8, .4, 0, ("ffffff", "ffffff", "70fff0"), "sand", "sandstone", plants=[("coral_fan_red", 2), ("coral_fan_blue", 2), ("coral_fan_yellow", 2), ("coral_fan_pink", 2), ("coral_fan_purple", 2), ("coral_fan_orange", 2), ("seagrass", 3)], pd=40, corals=True, off=5)
BI("kelp_forest", "다시마 숲", "ocean", .0, .6, 0, ("ffffff", "ffffff", "90c8b0"), "gravel", "sand", plants=[("kelp", 8), ("seagrass", 2)], pd=44)
BI("cold_ocean", "차가운 바다", "ocean", -.45, 0, 0, ("ffffff", "ffffff", "90a8e0"), "gravel", "gravel", plants=[("kelp", 2), ("seagrass", 1)], pd=9)
BI("frozen_ocean", "얼어붙은 바다", "ocean", -.8, 0, 0, ("ffffff", "ffffff", "a0b0f0"), "gravel", "gravel", ice=True, amb="snow", cold=True, bergs=True)
BI("frozen_river", "얼어붙은 강", "river", -.7, 0, 0, ("ffffff", "ffffff", "a0b0f0"), "gravel", "dirt", ice=True, cold=True)
BI("snowy_beach", "눈 덮인 해변", "beach", -.6, 0, 0, g("e0f4ff"), "snow", "sand", amb="snow", cold=True)
# --- underground (kind cave): floor / ceiling dressing below ground
BI("lush_caves", "무성한 동굴", "cave", 0, 0, .8, g("a0ff80"), "lush_moss", "dirt", plants=[("fern", 4), ("spore_blossom", 1), ("moss_carpet", 4), ("glowberry_bush", 2)], pd=30, ceil=[("glow_vines", 3), ("vines", 4)], ceil_density=20)
BI("crystal_caves", "수정 동굴", "cave", 0, 0, -.8, G0, "crystal_soil", "deepstone", plants=[("amethyst_cluster", 3), ("sapphire_cluster", 1), ("topaz_cluster", 1), ("crystal_grass", 3)], pd=14, ceil_density=0, amb="sparkle")
BI("spore_caves", "포자 동굴", "cave", 0, 0, .5, G0, "spore_soil", "dirt", plants=[("glowshroom", 4), ("spore_grass", 6)], pd=22, ceil_density=0, amb="spores")
BI("frost_grotto", "서리 동굴", "cave", 0, 0, -.5, G0, "packed_ice", "frozen_dirt", plants=[("ice_cap", 2), ("snow_layer", 5)], pd=14, ceil=[("blue_ice", 1)], ceil_density=6, cold=True)
BI("magma_caves", "용암 동굴", "cave", 0, 0, -.95, G0, "basalt", "basalt", plants=[("ember_cap", 2), ("ember_grass", 4)], pd=9, patch="magma", patchn=6, ceil_density=0, amb="embers")
BI("web_caves", "거미 동굴", "cave", 0, 0, .95, G0, "tuff", "tuff", plants=[("cobweb", 5), ("bone_pile", 1)], pd=7, ceil=[("cobweb", 1)], ceil_density=7)
assert len(biomes) <= 84
known = {b["id"] for b in biomes} | {"cloud_isles"}
for e in ents.values():
    bad = [b for b in e.get("biomes", []) if b not in known]; assert not bad, (e["id"], bad)

worldgen = dict(base.worldgen); worldgen["ores2"] = base.worldgen["ores"]+[
 dict(block="copper_ore", min=24, max=100, veins=12, size=8), dict(block="tin_ore", min=20, max=90, veins=8, size=6), dict(block="silver_ore", min=6, max=44, veins=5, size=5), dict(block="mythril_ore", min=2, max=15, veins=2, size=3),
 dict(block="ruby_ore", min=3, max=26, veins=2, size=3), dict(block="sapphire_ore", min=3, max=30, veins=2, size=3), dict(block="topaz_ore", min=10, max=50, veins=2, size=3), dict(block="emerald_ore", min=40, max=110, veins=2, size=2), dict(block="amethyst_ore", min=5, max=40, veins=2, size=4),
 dict(block="granite", min=20, max=110, veins=2, size=36), dict(block="marble", min=8, max=70, veins=1, size=36), dict(block="tuff", min=2, max=34, veins=2, size=30), dict(block="limestone", min=30, max=90, veins=1, size=36), dict(block="slate", min=16, max=60, veins=1, size=36), dict(block="jade", min=6, max=30, veins=1, size=8), dict(block="basalt", min=2, max=22, veins=2, size=30), dict(block="sulfur", min=4, max=24, veins=1, size=8), dict(block="clay", min=36, max=60, veins=2, size=16)]
worldgen["tag_names"] = {"planks": "아무 판자", "logs": "아무 통나무", "stone": "조약돌류", "coal": "석탄 또는 숯", "wool": "아무 양털", "chests": "아무 상자", "candles": "아무 양초", "gems": "아무 보석", "ingots": "아무 주괴", "fish": "아무 물고기", "raw_meat": "아무 생고기", "cooked_meat": "아무 구운 고기", "fruit": "아무 과일", "veg": "아무 채소", "mushrooms": "아무 버섯", "flowers": "아무 꽃", "saplings": "아무 묘목", "leaves": "아무 잎", "compostable": "퇴비 재료", "beds": "아무 침대", "rock": "아무 암석", **{"scrap_"+m: ALLM[m][0]+" 장비" for m in ALLM if "scrap_"+m in tags}}
