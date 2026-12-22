"""Voxel templates for villages and landmarks. Front of every template faces +z (south); rotation happens in game.
Cell value 0 = leave terrain, 1 = force air, others = palette block names (with '#state')."""
from .biomes2 import *

structures = []; NAMES = {b["id"] for b in blocks}; SHAPE = {b["id"]: b for b in blocks}
def sid(n, s=0): return n if s == 0 else "%s#%d" % (n, s)
class V:
    def __init__(s, w, h, d, base=0): s.w, s.h, s.d, s.y0 = w, h, d, base; s.a = np.zeros((h, d, w), int); s.p = [None, "air"]; s.ent = []; s.loot = None
    def i(s, n):
        if n is None: return 0
        if n == "bed_red": n = "bed"
        if n not in s.p:
            assert n == "air" or n.split("#")[0] in NAMES, n
            s.p.append(n)
        return s.p.index(n)
    def set(s, x, y, z, n):
        if 0 <= x < s.w and 0 <= y < s.h and 0 <= z < s.d: s.a[y, z, x] = s.i(n)
    def get(s, x, y, z): return s.p[s.a[y, z, x]] if 0 <= x < s.w and 0 <= y < s.h and 0 <= z < s.d else None
    def box(s, x0, y0, z0, x1, y1, z1, n):
        q = s.i(n); s.a[max(0, y0):y1+1, max(0, z0):z1+1, max(0, x0):x1+1] = q
    def walls(s, x0, y0, z0, x1, y1, z1, n):
        for z in (z0, z1): s.box(x0, y0, z, x1, y1, z, n)
        for x in (x0, x1): s.box(x, y0, z0, x, y1, z1, n)
    def room(s, x0, y0, z0, x1, y1, z1, wall, floor=None, ceil=None):
        s.box(x0, y0, z0, x1, y1, z1, "air"); s.walls(x0, y0, z0, x1, y1, z1, wall)
        if floor: s.box(x0, y0, z0, x1, y0, z1, floor)
        if ceil: s.box(x0, y1, z0, x1, y1, z1, ceil)
    def door(s, x, y, z, n, f=0): s.set(x, y, z, sid(n, f)); s.set(x, y+1, z, sid(n, f+8))
    def gable(s, x0, y, z0, x1, z1, stair, full, fill=None, slab=None):
        """Ridge along x, slopes towards +z / -z."""
        a, b, k = z0, z1, 0
        while a <= b:
            for x in range(x0, x1+1):
                if a == b: s.set(x, y+k, a, slab or full)
                else: s.set(x, y+k, a, sid(stair, 2)); s.set(x, y+k, b, sid(stair, 0))
                for z in range(a+1, b): 
                    if x in (x0+1, x1-1): s.set(x, y+k, z, fill or full)
                    elif x0+1 < x < x1-1: s.set(x, y+k, z, "air")
            a += 1; b -= 1; k += 1
    def hip(s, x0, y, z0, x1, z1, stair, full, slab, cap=None):
        k = 0
        while x0 <= x1 and z0 <= z1:
            if x0 == x1 or z0 == z1:
                for x in range(x0, x1+1):
                    for z in range(z0, z1+1): s.set(x, y+k, z, cap or slab)
                break
            s.box(x0+1, y+k, z0+1, x1-1, y+k, z1-1, "air")
            for x in range(x0, x1+1): s.set(x, y+k, z0, sid(stair, 2)); s.set(x, y+k, z1, sid(stair, 0))
            for z in range(z0+1, z1): s.set(x0, y+k, z, sid(stair, 1)); s.set(x1, y+k, z, sid(stair, 3))
            for x in (x0, x1):
                for z in (z0, z1): s.set(x, y+k, z, full if k == 0 else full)
            x0 += 1; x1 -= 1; z0 += 1; z1 -= 1; k += 1
    def ball(s, cx, cy, cz, r, n, ry=None, hollow=False):
        ry = ry or r
        for y in range(s.h):
            for z in range(s.d):
                for x in range(s.w):
                    q = ((x-cx)/(r+.3))**2+((y-cy)/(ry+.3))**2+((z-cz)/(r+.3))**2
                    if q <= 1 and (not hollow or ((x-cx)/max(.1, r-.8))**2+((y-cy)/max(.1, ry-.8))**2+((z-cz)/max(.1, r-.8))**2 > 1): s.set(x, y, z, n)
                    elif hollow and q <= 1: s.set(x, y, z, "air")
    def cyl(s, cx, cz, r, y0, y1, n, hollow=False):
        for z in range(s.d):
            for x in range(s.w):
                q = (x-cx)**2+(z-cz)**2
                if q <= (r+.35)**2: s.box(x, y0, z, x, y1, z, n if not hollow or q > (r-.65)**2 else "air")
    def decay(s, seed, k, keep=("air",), web=True):
        r = rng(seed)
        for y in range(s.y0+1, s.h):
            for z in range(s.d):
                for x in range(s.w):
                    n = s.p[s.a[y, z, x]]
                    if n and n not in keep and r.random() < k*(y-s.y0)/max(1, s.h-s.y0)*1.6: s.set(x, y, z, "cobweb" if web and r.random() < .06 else "air")
    def swap(s, f):
        for i, n in enumerate(s.p):
            if n: s.p[i] = f(n)
def rle(a):
    out = []; prev = None; c = 0
    for v in a.flatten().tolist():
        if v == prev: c += 1
        else:
            if prev is not None: out += [prev, c]
            prev, c = v, 1
    return out+[prev, c]
def add(id, name, v, place="surface", biomes_=(), weight=0, foundation="", loot=None, group="landmark", **k):
    """place: surface, water (sea floor), under (fixed depth range), sky, village piece"""
    pal_ = ["" if n is None else n for n in v.p]
    if loot: pal_ = [n if n.split("#")[0] != "chest" else n for n in pal_]
    assert all(s["id"] != id for s in structures), id
    structures.append(dict(id=id, name=name, size=[v.w, v.h, v.d], base=v.y0, palette=pal_, data=rle(v.a), entities=v.ent, place=place, biomes=list(biomes_), weight=weight, foundation=foundation, loot=loot or v.loot or "village", group=group, **k))

# ================================================================= chest loot
Lx = base.L
def chest(n, kn, *rows, tex="loot_chest_side"):
    if "loot_chest_"+n not in NAMES: blocks.append(dict(id="loot_chest_"+n, name=kn+" 보물 상자", tex=dict(top="chest_top", side=tex, bottom="chest_top"), shape="box", box=[.0625, 0, .0625, .9375, .875, .9375], hardness=2, use="chest", drop="chest", hidden=True, tool="axe", sound="wood")); NAMES.add("loot_chest_"+n)
    loot["loot_chest_"+n] = [Lx(*r) for r in rows]
CO_ = ("ancient_coin", 1, 5, .7)
chest("village", "마을", ("bread", 2, 5, .8), ("carrot", 1, 5, .5), ("potato", 1, 5, .5), ("iron_ingot", 1, 3, .5), ("apple", 1, 4, .5), ("wool_white", 1, 4, .3), ("iron_pickaxe", 1, 1, .1), ("tomato_seeds", 1, 4, .4), ("corn_seeds", 1, 4, .3), ("copper_ingot", 1, 5, .4), ("honey_bottle", 1, 2, .2), CO_)
chest("ruin", "유적", ("raw_gold", 1, 4, .5), ("crystal", 1, 2, .3), ("obsidian_shard", 1, 4, .5), ("bone", 1, 4, .5), ("arrow", 3, 10, .6), ("shadow_essence", 1, 2, .3), ("bow", 1, 1, .15), ("tome_sharp_1", 1, 1, .12), ("tome_protection_1", 1, 1, .12), ("seeker_scroll", 1, 1, .2), ("silver_ingot", 1, 3, .4), CO_)
chest("dungeon", "던전", ("iron_ingot", 2, 6, .7), ("crystal", 1, 4, .4), ("gold_ingot", 1, 4, .5), ("ember_orb", 2, 6, .4), ("healing_salve", 1, 3, .5), ("obsidian_shard", 2, 6, .5), ("piggy_charm", 1, 1, .05), ("crystal_sword", 1, 1, .08), ("rune_stone", 1, 3, .4), ("tome_unbreaking_2", 1, 1, .15), ("tome_efficiency_2", 1, 1, .15), ("potion_healing", 1, 2, .4), ("name_tag", 1, 1, .2), CO_)
chest("smith", "대장간", ("iron_ingot", 2, 7, .8), ("steel_ingot", 1, 3, .35), ("coal", 3, 9, .7), ("iron_sword", 1, 1, .2), ("iron_chestplate", 1, 1, .15), ("gear", 1, 4, .5), ("bronze_ingot", 2, 5, .4), ("arrow", 4, 12, .4))
chest("library", "서고", ("book", 2, 6, .9), ("paper", 3, 9, .8), ("tome_efficiency_1", 1, 1, .3), ("tome_fortune_1", 1, 1, .2), ("tome_mending_1", 1, 1, .08), ("tome_silk_1", 1, 1, .15), ("map_paper", 1, 3, .5), ("seeker_scroll", 1, 2, .4), ("recall_scroll", 1, 2, .4))
chest("food", "식량", ("bread", 2, 6, .8), ("cheese", 1, 3, .5), ("jerky", 1, 4, .5), ("rice", 3, 9, .6), ("honey_bottle", 1, 2, .4), ("dried_persimmon", 1, 3, .4), ("kimchi", 1, 2, .4), ("pumpkin_pie", 1, 1, .3), ("golden_apple", 1, 1, .06))
chest("potion", "약방", ("vial", 2, 6, .8), ("glowshroom", 1, 4, .6), ("awkward_potion", 1, 2, .5), ("potion_speed", 1, 1, .3), ("potion_regen", 1, 1, .25), ("splash_poison", 1, 2, .3), ("ember_dust", 2, 6, .6), ("poison_cap", 1, 3, .5))
chest("bandit", "산적", ("ancient_coin", 2, 9, .9), ("jerky", 1, 5, .6), ("arrow", 4, 14, .6), ("crossbow", 1, 1, .12), ("iron_dagger", 1, 1, .3), ("emerald", 1, 2, .3), ("bomb", 1, 3, .3), ("leather", 1, 5, .5))
chest("pyramid", "피라미드", ("ancient_coin", 4, 12, .9), ("gold_ingot", 2, 6, .7), ("topaz", 1, 3, .4), ("sapphire", 1, 2, .3), ("golden_carrot", 1, 3, .3), ("gold_sword", 1, 1, .2), ("tome_loot_1", 1, 1, .2), ("rune_stone", 1, 2, .4), ("fire_amulet", 1, 1, .06))
chest("jungle", "밀림", ("emerald", 1, 4, .6), ("bamboo", 3, 9, .7), ("jade", 2, 8, .7), ("gold_ingot", 1, 4, .5), ("venom_gland", 1, 2, .4), ("nature_core", 1, 1, .12), ("banana", 2, 5, .6), ("poison_arrow", 3, 8, .4))
chest("sea", "바다", ("pearl", 1, 4, .7), ("shell", 2, 6, .7), ("ancient_coin", 2, 9, .7), ("sapphire", 1, 2, .3), ("master_rod", 1, 1, .05), ("tome_lure_1", 1, 1, .2), ("sponge", 1, 2, .2), ("gold_ingot", 1, 5, .5), ("compass", 1, 1, .3), ("sea_amulet", 1, 1, .06))
chest("mine", "폐광", ("raw_iron", 3, 9, .8), ("raw_copper", 3, 12, .7), ("coal", 4, 12, .8), ("torch", 4, 16, .7), ("raw_silver", 1, 5, .5), ("ruby", 1, 2, .2), ("iron_hammer", 1, 1, .12), ("rope", 1, 4, .4), ("miner_ring", 1, 1, .05), ("raw_mythril", 1, 2, .12))
chest("mansion", "저택", ("ancient_coin", 4, 12, .9), ("silk", 2, 6, .6), ("ruby", 1, 3, .5), ("void_core", 1, 1, .15), ("shadow_cape", 1, 1, .12), ("tome_sharp_2", 1, 1, .3), ("tome_protection_2", 1, 1, .3), ("steel_battleaxe", 1, 1, .2), ("golden_apple", 1, 2, .3))
chest("frost", "서리", ("blue_ice", 2, 6, .6), ("frostberry", 2, 6, .7), ("frost_core", 1, 1, .3), ("sapphire", 1, 3, .5), ("fur", 2, 6, .6), ("potion_warm", 1, 2, .5), ("mythril_ingot", 1, 2, .3), ("ice_arrow", 4, 10, .5))
chest("fire", "화염", ("ember_dust", 3, 9, .8), ("fire_core", 1, 1, .3), ("ruby", 1, 3, .5), ("obsidium_ingot", 1, 1, .2), ("potion_fire_resist", 1, 2, .6), ("fire_arrow", 4, 10, .5), ("steel_ingot", 1, 4, .5))
chest("forest", "성역", ("nature_core", 1, 2, .5), ("golden_apple", 1, 1, .4), ("growth_scroll", 1, 3, .6), ("emerald", 1, 4, .6), ("life_ring", 1, 1, .12), ("honey_bottle", 1, 3, .5))
chest("gold", "황금", ("gold_ingot", 4, 12, .95), ("gold_block", 1, 2, .4), ("truffle", 1, 4, .6), ("luck_ring", 1, 1, .15), ("golden_carrot", 2, 5, .5), ("ancient_coin", 5, 15, .8))
chest("dragon", "용", ("dragon_scale", 2, 5, .6), ("obsidium_ingot", 1, 4, .6), ("void_core", 1, 1, .4), ("mythril_ingot", 2, 6, .6), ("tome_sharp_3", 1, 1, .2), ("tome_mending_1", 1, 1, .25), ("golden_apple", 1, 3, .5))
chest("storm", "폭풍", ("storm_core", 1, 2, .5), ("spark_orb", 2, 6, .6), ("topaz", 1, 4, .6), ("copper_block", 1, 4, .5), ("feather_cape", 1, 1, .15), ("silver_ingot", 2, 6, .5))
chest("sky", "하늘", ("feather", 3, 9, .8), ("feather_cape", 1, 1, .12), ("leap_cape", 1, 1, .1), ("sapphire", 1, 3, .5), ("long_slow_fall", 1, 2, .5), ("moonflower", 1, 4, .5), ("mythril_nugget", 3, 9, .5))
chest("crystal", "수정", ("crystal", 1, 5, .8), ("amethyst", 1, 4, .7), ("topaz", 1, 3, .5), ("sapphire", 1, 3, .5), ("ruby", 1, 2, .3), ("rune_stone", 1, 3, .5))
chest("spider", "거미", ("silk", 3, 9, .9), ("venom_gland", 1, 4, .7), ("cobweb", 2, 6, .6), ("tome_power_2", 1, 1, .3), ("poison_arrow", 4, 12, .6), ("mythril_ingot", 1, 3, .3))

# ================================================================= villages
STY = dict(
 plains=("들판", dict(wall="oak_planks", post="oak_log", floor="oak_planks", roof="spruce", stair="roof_brown_stairs", full="roof_brown", slab="roof_brown_slab", win="glass_pane", door="oak_door", fence="oak_fence", gate="oak_gate", base="cobble", light="lantern", trap="oak_trapdoor", ext="stone_bricks", wood="oak")),
 birch=("숲", dict(wall="birch_planks", post="birch_log", floor="birch_panel", stair="roof_green_stairs", full="roof_green", slab="roof_green_slab", win="pane_lime", door="birch_door", fence="birch_fence", gate="birch_gate", base="mossy_cobble", light="copper_lantern", trap="birch_trapdoor", ext="limestone_bricks", wood="birch")),
 snow=("설원", dict(wall="pine_stripped_log", post="pine_log", floor="pine_planks", stair="pine_stairs", full="pine_planks", slab="pine_slab", win="pane_sky", door="pine_door", fence="pine_fence", gate="pine_gate", base="slate_bricks", light="iron_lantern", trap="pine_trapdoor", ext="slate_bricks", wood="pine")),
 desert=("사막", dict(wall="polished_sandstone", post="sandstone_pillar", floor="sandstone_tiles", stair="terracotta_orange", full="sandstone_bricks", slab="sandstone_slab", win="pane_orange", door="acacia_door", fence="acacia_fence", gate="acacia_gate", base="sandstone", light="gold_lantern", trap="acacia_trapdoor", ext="glazed_cyan", wood="acacia", flat=True)),
 jungle=("밀림", dict(wall="bamboo_planks", post="mahogany_log", floor="mahogany_planks", stair="mahogany_stairs", full="mahogany_planks", slab="mahogany_slab", win="pane_green", door="mahogany_door", fence="mahogany_fence", gate="mahogany_gate", base="mossy_cobble", light="bronze_lantern", trap="mahogany_trapdoor", ext="tuff_bricks", wood="mahogany")),
 savanna=("사바나", dict(wall="terracotta_yellow", post="acacia_log", floor="acacia_planks", stair="acacia_stairs", full="acacia_planks", slab="acacia_slab", win="pane_yellow", door="acacia_door", fence="acacia_fence", gate="acacia_gate", base="red_sandstone_bricks", light="copper_lantern", trap="acacia_trapdoor", ext="red_sandstone_bricks", wood="acacia")),
 hanok=("한옥", dict(wall="concrete_white", post="maple_stripped_log", floor="maple_panel", stair="roof_black_stairs", full="roof_black", slab="roof_black_slab", win="pane_white", door="maple_door", fence="maple_fence", gate="maple_gate", base="polished_granite", light="silver_lantern", trap="maple_trapdoor", ext="stone_bricks", wood="maple")),
 swamp=("늪지", dict(wall="mangrove_planks", post="mangrove_log", floor="willow_planks", stair="willow_stairs", full="willow_planks", slab="willow_slab", win="pane_brown", door="mangrove_door", fence="mangrove_fence", gate="mangrove_gate", base="mud_bricks", light="bronze_lantern", trap="mangrove_trapdoor", ext="mud_bricks", wood="mangrove")))
VB = {"plains": ["plains", "meadow", "sunflower_field", "steppe", "orchard"], "birch": ["forest", "birch_forest", "flower_field", "lake"], "snow": ["snow", "snowy_plains", "taiga", "heath"], "desert": ["desert", "red_desert", "oasis"], "jungle": ["mahogany_jungle", "bamboo_jungle"], "savanna": ["acacia_savanna", "badlands"], "hanok": ["cherry_grove", "maple_forest", "autumn_valley", "highland"], "swamp": ["swamp", "willow_wetland", "mangrove_swamp"]}
def shell(s, w, d, h, floors=1, extra=0):
    """House hull with overhanging roof. returns template with hull offset 1."""
    rh = (d+3)//2+1 if not s.get("flat") else 2
    v = V(w+2, 3+h*floors+rh+1, d+2, 2); X, Z, y = w, d, 2
    v.box(1, 0, 1, X, 1, Z, s["base"]); v.box(1, y, 1, X, y, Z, s["floor"])
    for f in range(floors):
        y0 = y+1+f*h; v.room(1, y0, 1, X, y0+h-1, Z, s["wall"])
        for x in (1, X):
            for z in (1, Z): v.box(x, y0, z, x, y0+h-1, z, s["post"])
        for z in (1, Z):
            for x in range(3, X-1, 2 if w < 8 else 3): v.set(x, y0+1, z, s["win"])
        for x in (1, X):
            for z in range(3, Z-1, 2 if d < 8 else 3): v.set(x, y0+1, z, s["win"])
        if f < floors-1: v.box(1, y0+h-1, 1, X, y0+h-1, Z, s["floor"])
    t = y+1+floors*h; bm = s["post"]+"#1" if "log" in s["post"] else s["post"]
    if s.get("flat"):
        v.box(1, t, 1, X, t, Z, s["full"]); v.walls(1, t+1, 1, X, t+1, Z, s["base"]+"_wall"); 
        for x in (1, X):
            for z in (1, Z): v.set(x, t+1, z, s["ext"])
    else: v.gable(0, t-1, 0, X+1, Z+1, s["stair"], s["full"], s["wall"], s["slab"]); [v.box(1, t-1, z, X, t-1, z, bm) for z in ()]
    dx = X//2+1; v.door(dx, y+1, Z, s["door"]); v.box(dx, y+1, Z+1, dx, y+2, Z+1, "air")
    v.set(dx, y, Z+1, sid((s["wood"])+"_stairs", 0)); v.set(X//2+1, y+h-1, Z//2+1, s["light"])
    return v, X, Z, y+1
def light(v, x, y, z, s): v.set(x, y, z, s["light"])
for st_, (skn, s) in STY.items():
    wd_n = s["wood"]; pre = "v_"+st_+"_"; vb = VB[st_]
    def pc(id, name, v, role, wt, **k): add(pre+id, skn+" 마을 "+name, v, "village", vb, wt, s["base"], "village", "village", style=st_, role=role, **k)
    v, X, Z, y = shell(s, 7, 6, 4); v.set(2, y, 2, "bed_blue"); v.set(3, y, 2, wd_n+"_drawer"); v.set(X-1, y, 2, "workbench"); v.set(X-1, y, 3, "loot_chest_village"); v.set(2, y, Z-1, wd_n+"_table"); v.set(3, y, Z-1, wd_n+"_stool"); v.box(4, y, 3, 5, y, 4, "carpet_red"); v.ent = [["villager", 4, y, 4]]; pc("house_s", "작은 집", v, "house", 10)
    v, X, Z, y = shell(s, 9, 7, 4); v.set(2, y, 2, "bed_green"); v.set(4, y, 2, "bed_yellow"); v.set(3, y, 2, wd_n+"_drawer"); v.box(5, y, 4, 7, y, 5, "carpet_green"); v.set(X-1, y, 2, "furnace"); v.set(X-2, y, 2, wd_n+"_barrel"); v.set(X-1, y, Z-1, wd_n+"_table"); v.set(X-2, y, Z-1, wd_n+"_chair#1"); v.set(2, y, Z-1, "loot_chest_village"); v.set(6, y+1, 2, "painting_mountain"); v.ent = [["villager", 5, y, 4], ["villager", 6, y, 5]]; pc("house_l", "큰 집", v, "house", 8)
    v, X, Z, y = shell(s, 7, 7, 4, 2); v.box(X-1, y, 2, X-1, y+4, 2, "air"); [v.set(X-1, y+i, 2, wd_n+"_ladder#0") for i in range(5)]; v.set(2, y, 2, wd_n+"_shelf"); v.set(3, y, 2, wd_n+"_shelf"); v.set(2, y, Z-1, "sofa_red#3"); v.set(2, y+4, 2, "bed_purple"); v.set(3, y+4, 2, "loot_chest_village"); v.set(4, y+5, 4, s["light"]); v.set(4, y+6, 4, "air"); v.ent = [["villager", 4, y, 4]]; pc("house_2f", "이층집", v, "house", 6)
    v, X, Z, y = shell(s, 8, 7, 4); v.set(2, y, 2, "blast_furnace#0"); v.set(3, y, 2, "furnace"); v.set(4, y, 2, "anvil"); v.set(X-1, y, 2, "smithy#0"); v.set(X-1, y, 3, "loot_chest_smith"); v.set(X-1, y, Z-1, "water"); v.walls(X-2, y, Z-2, X, y, Z, s["ext"]) if False else v.set(X-1, y, Z-1, "sink"); v.set(2, y+1, Z-1, "weapon_rack#0") if False else None; v.ent = [["smith_npc", 5, y, 4]]; pc("smith", "대장간", v, "job", 6)
    v, X, Z, y = shell(s, 9, 7, 4)
    for x in (2, 3, 4, 6, 7, 8): v.box(x, y, 2, x, y+2, 2, wd_n+"_shelf")
    v.set(5, y, 2, "altar#0"); v.set(3, y, 4, wd_n+"_table"); v.set(3, y, 5, "candle_white"); v.set(7, y, 4, wd_n+"_table"); v.set(7, y, 5, wd_n+"_chair#2"); v.set(2, y, Z-1, "loot_chest_library"); v.set(X-1, y, Z-1, "globe"); v.ent = [["librarian", 5, y, 4]]; pc("library", "도서관", v, "job", 5)
    v, X, Z, y = shell(s, 9, 8, 4); v.set(2, y, 2, "cooking_pot#0"); v.set(3, y, 2, "oven#0"); v.set(4, y, 2, "smoker#0"); v.box(6, y, 2, 6, y, 4, wd_n+"_drawer#3"); v.set(X-1, y, 2, wd_n+"_barrel"); v.set(X-1, y+1, 2, wd_n+"_barrel"); [v.set(x, y, 6, wd_n+"_table") for x in (3, 7)]; [v.set(x, y, 6, wd_n+"_stool") for x in (2, 4, 6, 8)]; v.set(2, y, Z-1, "loot_chest_food"); v.ent = [["cook_npc", 5, y, 4]]; pc("tavern", "주막", v, "job", 5)
    v, X, Z, y = shell(s, 7, 6, 4); v.set(2, y, 2, "brewing_stand#0"); v.set(3, y, 2, wd_n+"_table"); v.set(3, y+1, 2, "candle_purple"); v.set(X-1, y, 2, wd_n+"_shelf"); v.set(X-1, y+1, 2, "glowshroom"); v.set(2, y, Z-1, "loot_chest_potion"); v.set(X-1, y, Z-1, "jangdok"); v.ent = [["alchemist", 4, y, 4]]; pc("alchemy", "약방", v, "job", 4)
    v, X, Z, y = shell(s, 7, 7, 4); v.set(2, y, 2, "loom#0"); v.set(3, y, 2, "tannery#0"); v.box(X-1, y, 2, X-1, y, 4, "wool_pink"); v.set(X-1, y+1, 2, "wool_cyan"); v.set(X-1, y+1, 3, "wool_yellow"); v.set(2, y, Z-1, "loot_chest_village"); v.ent = [["tailor_npc", 4, y, 4]]; pc("tailor", "재봉소", v, "job", 4)
    v, X, Z, y = shell(s, 7, 7, 4); v.set(2, y, 2, "stonecutter#0"); v.set(3, y, 2, "kiln#0"); v.box(X-1, y, 2, X-1, y+1, 3, "clay"); v.set(X-1, y, 4, "terracotta"); v.set(2, y, Z-1, "clay_vase"); v.set(3, y, Z-1, "loot_chest_village"); v.ent = [["mason", 4, y, 4]]; pc("mason", "석공소", v, "job", 4)
    v = V(9, 5, 9, 1); v.box(0, 0, 0, 8, 0, 8, "dirt"); v.walls(0, 1, 0, 8, 1, 8, wd_n+"_log#1"); v.box(1, 1, 1, 7, 1, 7, "farmland"); v.box(4, 1, 1, 4, 1, 7, "water"); v.box(1, 2, 1, 7, 4, 7, "air")
    cr = {"plains": ("wheat", "carrot"), "birch": ("cabbage", "strawberry"), "snow": ("beet", "potato"), "desert": ("chili", "onion"), "jungle": ("rice", "ginger"), "savanna": ("corn", "peanut"), "hanok": ("napa", "radish"), "swamp": ("rice", "garlic")}[st_]
    for z in range(1, 8):
        for x in (1, 2, 3, 5, 6, 7): c = cr[x > 4]; n = (x*z) % 3+1; v.set(x, 2, z, "wheat_%d" % n if c == "wheat" else (sid("strawberry_bush", min(2, n)) if c == "strawberry" else sid(c+"_crop", n)))
    v.set(4, 2, 4, "scarecrow") if False else v.set(0, 2, 0, s["fence"]); v.set(0, 3, 0, s["light"]); v.ent = [["farmer", 0, 2, 4]]; pc("farm", "밭", v, "farm", 8)
    v = V(9, 6, 8, 1); v.box(0, 0, 0, 8, 0, 7, s["base"]); v.box(0, 1, 0, 8, 1, 7, "coarse_dirt"); v.box(0, 2, 0, 8, 5, 7, "air"); v.walls(0, 2, 0, 8, 2, 7, s["fence"]); v.set(4, 2, 7, s["gate"]); v.box(0, 5, 0, 8, 5, 3, s["slab"]); [v.box(x, 2, z, x, 4, z, s["post"]) for x in (0, 8) for z in (0, 3)]; v.box(1, 2, 1, 2, 3, 1, "hay_bale"); v.set(6, 2, 1, "trough"); v.ent = [[a, x, 2, 5] for a, x in zip({"desert": ("camel", "goat"), "snow": ("sheep", "goat"), "savanna": ("ostrich", "cow"), "jungle": ("chicken", "pig")}.get(st_, ("cow", "horse")), (3, 6))]; pc("stable", "외양간", v, "farm", 5)
    v = V(7, 7, 5, 1); v.box(0, 0, 0, 6, 0, 4, s["base"]); v.box(0, 1, 0, 6, 1, 4, s["ext"]); v.box(0, 2, 0, 6, 6, 4, "air"); [v.box(x, 2, z, x, 4, z, s["fence"]) for x in (0, 6) for z in (0, 4)]; [v.box(x, 5, 0, x, 5, 4, "wool_"+("red" if x % 2 else "white")) for x in range(7)]; v.box(1, 2, 3, 5, 2, 3, wd_n+"_slab#1"); v.set(1, 2, 1, wd_n+"_crate"); v.set(2, 2, 1, "melon"); v.set(4, 2, 1, "pumpkin"); v.set(5, 2, 1, wd_n+"_barrel"); v.ent = [["fisher" if st_ in ("swamp", "birch") else "wanderer", 3, 2, 1]]; pc("market", "장터", v, "market", 6)
    v = V(5, 14, 5, 2); v.box(0, 0, 0, 4, 2, 4, s["base"]); v.room(0, 3, 0, 4, 9, 4, s["ext"]); v.door(2, 3, 4, s["door"]); [v.set(1, y_, 1, wd_n+"_ladder#0") for y_ in range(3, 11)]; v.box(0, 10, 0, 4, 10, 4, s["floor"]); v.set(1, 10, 1, wd_n+"_ladder#0"); v.walls(0, 11, 0, 4, 11, 4, s["fence"]); v.box(1, 11, 1, 3, 13, 3, "air"); [v.box(x, 11, z, x, 12, z, s["fence"]) for x in (0, 4) for z in (0, 4)]; v.box(0, 13, 0, 4, 13, 4, s["slab"]); v.set(3, 11, 3, "bell"); v.set(2, 6, 0, s["win"]); v.set(3, 3, 1, "loot_chest_smith"); v.ent = [["guard", 2, 3, 2]]; pc("tower", "망루", v, "tower", 5)
    v = V(9, 8, 9, 2); v.box(0, 0, 0, 8, 1, 8, s["base"]); v.box(0, 2, 0, 8, 2, 8, s["ext"]); v.box(0, 3, 0, 8, 7, 8, "air"); [v.box(x, 3, z, x, 5, z, s["post"]) for x in (1, 7) for z in (1, 7)]; v.hip(0, 6, 0, 8, 8, s["stair"] if not s.get("flat") else "sandstone_stairs", s["full"], s["slab"]) if False else v.box(0, 6, 0, 8, 6, 8, s["full"]); v.box(2, 7, 2, 6, 7, 6, s["slab"]); v.set(4, 3, 2, "altar#0"); v.set(3, 3, 2, "candelabra"); v.set(5, 3, 2, "candelabra"); v.set(4, 5, 4, s["light"]); v.set(6, 3, 2, "loot_chest_village"); v.ent = [["elder", 4, 3, 5]]; pc("shrine", "사당", v, "center", 5)
    v = V(7, 8, 7, 3); v.box(0, 0, 0, 6, 3, 6, s["ext"]); v.box(1, 1, 1, 5, 3, 5, "water"); v.box(0, 4, 0, 6, 7, 6, "air"); v.walls(0, 4, 0, 6, 4, 6, s["slab"]); [v.box(x, 4, z, x, 6, z, s["post"]) for x in (0, 6) for z in (0, 6)]; v.box(0, 7, 0, 6, 7, 6, s["slab"]); v.set(3, 6, 3, s["light"]); pc("well", "우물", v, "center", 8)
    v = V(9, 9, 9, 1); v.cyl(4, 4, 4, 0, 1, s["ext"]); v.cyl(4, 4, 4, 2, 8, "air"); v.cyl(4, 4, 3, 2, 2, s["ext"], True); v.cyl(4, 4, 2, 2, 2, "water"); v.box(4, 2, 4, 4, 5, 4, s["ext"]); v.set(4, 6, 4, "pig_statue"); v.set(0, 2, 4, s["light"]); v.set(8, 2, 4, s["light"]); pc("fountain", "분수 광장", v, "center", 5)
    v = V(3, 6, 3, 1); v.set(1, 0, 1, s["base"]); v.set(1, 1, 1, s["base"]); v.box(1, 2, 1, 1, 4, 1, s["fence"]); v.set(1, 5, 1, s["light"]); pc("lamp", "가로등", v, "lamp", 6)
    # abandoned variant: decayed small house with webs and undead
    v, X, Z, y = shell(s, 7, 6, 4); v.set(3, y, 3, "spawner"); v.set(2, y, 2, "cobweb"); v.set(5, y+2, 4, "cobweb"); v.set(X-1, y, 2, "loot_chest_ruin"); v.set(2, y, Z-1, "bone_pile"); v.decay(pre, .5); add("abandoned_"+st_, "버려진 "+skn+" 집", v, "surface", vb, 3, s["base"], "ruin", "abandoned")

# ================================================================= landmarks
def LM(id, name, v, biomes_, w=5, place="surface", f="", loot="ruin", **k): add(id, name, v, place, biomes_, w, f, loot, "landmark", **k)
LAND = [b["id"] for b in biomes if b["kind"] in ("land", "mountain")]; OC = [b["id"] for b in biomes if b["kind"] == "ocean"]
# desert pyramid
v = V(25, 16, 25, 3); v.box(0, 0, 0, 24, 2, 24, "sandstone")
for k in range(12): v.box(k, 3+k, k, 24-k, 3+k, 24-k, "sandstone_bricks" if k % 3 else "polished_sandstone")
v.room(5, 3, 5, 19, 8, 19, "polished_sandstone", "sandstone_tiles", "sandstone_bricks"); v.box(11, 4, 19, 13, 6, 24, "air"); v.box(11, 3, 19, 13, 3, 24, "sandstone_tiles")
for x in (7, 17):
    for z in (7, 12, 17): v.box(x, 4, z, x, 7, z, "sandstone_pillar")
for x in (8, 16): v.set(x, 4, 6, "loot_chest_pyramid"); v.set(x, 4, 18, "gold_lantern")
v.box(10, 3, 6, 14, 4, 8, "glazed_blue"); v.set(12, 5, 7, "candelabra"); v.set(12, 5, 6, "loot_chest_pyramid"); v.set(12, 14, 12, "gold_block"); v.ent = [["pharaoh", 12, 4, 12]]; LM("pyramid", "파라오의 피라미드", v, ["desert", "dunes", "red_desert"], 4, f="sandstone", loot="pyramid", rare=True)
# small pyramids / obelisk
v = V(11, 7, 11, 1); [v.box(k, 1+k, k, 10-k, 1+k, 10-k, "red_sandstone_bricks") for k in range(6)]; v.box(4, 1, 4, 6, 3, 6, "air"); v.box(5, 1, 6, 5, 2, 10, "air"); v.set(5, 1, 5, "loot_chest_pyramid"); v.set(4, 1, 5, "torch"); LM("red_mastaba", "붉은 돌무덤", v, ["red_desert", "badlands", "steppe"], 6, f="red_sandstone", loot="pyramid")
v = V(5, 15, 5, 2); v.box(0, 0, 0, 4, 2, 4, "polished_granite"); v.box(1, 3, 1, 3, 5, 3, "granite_tiles"); v.box(2, 6, 2, 2, 12, 2, "granite_pillar"); v.set(2, 13, 2, "topaz_lamp"); v.set(2, 14, 2, "granite_slab"); LM("obelisk", "오벨리스크", v, ["desert", "steppe", "acacia_savanna", "dunes", "salt_flat"], 5, f="granite")
# jungle temple
v = V(15, 14, 17, 2); v.box(0, 0, 0, 14, 2, 16, "mossy_cobble")
for k in range(4): v.room(k, 3+k*2, k, 14-k, 4+k*2+(3 if k == 3 else 0), 16-k, "mossy_bricks" if k % 2 else "mossy_tuff_bricks")
v.box(3, 3, 3, 11, 9, 13, "air"); v.box(6, 3, 13, 8, 5, 16, "air"); v.box(3, 12, 3, 11, 12, 13, "tuff_bricks"); [v.set(x, 3, z, "chiseled_tuff") for x in (4, 10) for z in (5, 8, 11)]; [v.set(x, 4, z, "emerald_lamp") for x in (4, 10) for z in (5, 11)]; v.set(7, 3, 4, "loot_chest_jungle"); v.set(5, 3, 4, "loot_chest_jungle"); v.set(7, 3, 9, "stone_plate"); v.set(6, 3, 9, "mob_trap"); v.set(8, 3, 9, "mob_trap"); v.ent = [["snake", 7, 3, 7], ["cobra", 6, 3, 6]] ; v.decay("jt", .12, web=False); LM("jungle_temple", "밀림 신전", v, ["mahogany_jungle", "bamboo_jungle"], 6, f="mossy_cobble", loot="jungle")
v = V(15, 19, 15, 3); v.box(0, 0, 0, 14, 3, 14, "mossy_cobble")
for k in range(6): v.box(k, 4+k*2, k, 14-k, 5+k*2, 14-k, "limestone_bricks" if k % 2 else "limestone_tiles")
for y_ in range(12): v.box(6, 4+y_, 14-y_//2, 8, 4+y_, 14, sid("limestone_stairs", 0)) if False else [v.set(x, 4+y_, 14-y_//2, "limestone_slab" if y_ % 2 == 0 else "limestone_tiles") for x in (6, 7, 8)]
v.box(5, 16, 5, 9, 18, 9, "air"); [v.box(x, 16, z, x, 17, z, "limestone_pillar") for x in (5, 9) for z in (5, 9)]; v.box(5, 18, 5, 9, 18, 9, "limestone_slab"); v.set(7, 16, 7, "loot_chest_jungle"); LM("step_pyramid", "계단 신전", v, ["mahogany_jungle", "mangrove_swamp"], 4, f="mossy_cobble", loot="jungle")
# igloo, witch hut
v = V(9, 10, 11, 4); v.ball(4, 4, 4, 4, "snow", hollow=True); v.box(0, 0, 0, 8, 3, 8, "packed_ice"); v.box(1, 3, 1, 7, 3, 7, "carpet_white"); v.box(3, 4, 7, 5, 6, 10, "snow"); v.box(4, 4, 7, 4, 5, 10, "air"); v.set(2, 4, 3, "bed_sky"); v.set(6, 4, 3, "furnace"); v.set(5, 4, 2, "loot_chest_village"); v.set(4, 6, 4, "iron_lantern"); v.ent = [["wanderer", 4, 4, 5]]; LM("igloo", "얼음집", v, ["snow", "snowy_plains", "ice_spikes", "glacier"], 8, f="packed_ice", loot="village")
v = V(9, 13, 10, 0); [v.box(x, 0, z, x, 4, z, "mangrove_log") for x in (1, 7) for z in (1, 7)]; v.box(0, 5, 0, 8, 5, 9, "mangrove_planks"); v.room(1, 6, 1, 7, 9, 7, "mangrove_planks", None); v.gable(0, 9, 0, 8, 8, "ebony_stairs", "ebony_planks", "mangrove_planks", "ebony_slab"); v.door(4, 6, 7, "mangrove_door"); v.set(2, 7, 4, "air"); v.set(1, 7, 4, "pane_green"); v.set(7, 7, 4, "pane_green"); v.set(2, 6, 2, "brewing_stand"); v.set(3, 6, 2, "cooking_pot"); v.set(6, 6, 2, "loot_chest_potion"); v.set(6, 6, 6, "crimson_cap"); v.set(4, 9, 4, "bronze_lantern"); [v.set(4, y_, 9, "mangrove_ladder#0") for y_ in range(0, 5)]; v.ent = [["alchemist", 4, 6, 4], ["cat", 5, 6, 5]]; LM("witch_hut", "늪지 마녀의 집", v, ["swamp", "mangrove_swamp", "bog"], 8, loot="potion")
# towers
for n, kn, a, b_, bi, bo in (("mage_tower", "마법사의 탑", "slate_bricks", "amethyst_block", ["forest", "taiga", "highland", "ebony_grove", "heath"], None), ("ruined_tower", "무너진 탑", "cobble", "mossy_cobble", LAND, None), ("ember_tower", "불꽃 망루", "basalt_bricks", "magma", ["ash_waste", "ember_forest", "basalt_fields"], None)):
    v = V(11, 26, 11, 2); v.cyl(5, 5, 5, 0, 2, a); 
    for f in range(4): v.cyl(5, 5, 4, 3+f*5, 7+f*5, a, True); v.cyl(5, 5, 4, 7+f*5, 7+f*5, "oak_planks" if n != "ember_tower" else "polished_basalt"); [v.set(5, 5+f*5, z, "glass_pane") for z in (1, 9)]; [v.set(2, y_, 5, "oak_ladder#3") for y_ in range(3+f*5, 8+f*5)]; v.box(1, 3+f*5, 5, 1, 7+f*5, 5, a)
    v.cyl(5, 5, 5, 23, 23, b_, True); v.cyl(5, 5, 4, 23, 25, "air"); v.door(5, 3, 9, "ebony_door" if n == "mage_tower" else "oak_door"); v.set(7, 3, 5, "loot_chest_library" if n == "mage_tower" else "loot_chest_ruin"); v.set(5, 13, 3, "altar") ; v.set(7, 13, 5, "ebony_shelf"); v.set(5, 18, 3, "loot_chest_library" if n == "mage_tower" else "loot_chest_smith"); v.set(6, 8, 6, "brewing_stand" if n == "mage_tower" else "spawner"); [v.set(5, 6+f*5, 6, "silver_lantern") for f in range(4)]
    v.ent = [["cultist" if n == "mage_tower" else ("fire_imp" if n == "ember_tower" else "skeleton"), 5, 13, 6]]
    if n == "ruined_tower": v.decay(n, .75)
    LM(n, kn, v, bi, 5, f=a, loot="library" if n == "mage_tower" else "ruin")
# stone circles, dolmen, graveyard, camp
v = V(15, 7, 15, 1); [v.box(int(round(7+6*math.cos(a))), 1, int(round(7+6*math.sin(a))), int(round(7+6*math.cos(a))), 4+i % 2, int(round(7+6*math.sin(a))), "mossy_cobble" if i % 3 else "chiseled_stone") for i, a in enumerate(np.arange(0, 6.28, .628))]; v.cyl(7, 7, 2, 0, 0, "stone_tiles"); v.set(7, 1, 7, "waypoint"); LM("stone_circle", "고대 돌무리", v, ["plains", "meadow", "highland", "heath", "steppe", "moon_valley", "flower_field"], 7)
v = V(7, 5, 6, 1); v.box(1, 1, 1, 1, 3, 4, "granite"); v.box(5, 1, 1, 5, 3, 4, "granite"); v.box(0, 4, 0, 6, 4, 5, "granite"); v.set(3, 1, 2, "loot_chest_ruin"); LM("dolmen", "고인돌", v, ["plains", "meadow", "highland", "autumn_valley", "maple_forest", "stone_field"], 7)
v = V(13, 6, 13, 2); v.box(0, 0, 0, 12, 1, 12, "dirt"); v.box(0, 2, 0, 12, 5, 12, "air"); v.walls(0, 2, 0, 12, 2, 12, "iron_bars"); v.box(5, 2, 12, 7, 2, 12, "air"); [v.set(x, 2, z, "tombstone") for x in (2, 4, 8, 10) for z in (2, 5, 8)]; [v.set(x, 1, z+1, "coarse_dirt") for x in (2, 4, 8, 10) for z in (2, 5, 8)]; v.set(6, 0, 3, "loot_chest_ruin"); [v.set(x, 3, z, "iron_lantern") for x in (0, 12) for z in (0, 12)]; v.set(6, 2, 6, "ghost_grass"); v.ent = [["zombie", 3, 2, 10], ["skeleton", 9, 2, 10]]; LM("graveyard", "묘지", v, ["forest", "ghost_forest", "ebony_grove", "taiga", "swamp", "autumn_valley"], 6, f="dirt")
v = V(17, 8, 15, 1); v.box(0, 1, 0, 16, 7, 14, "air"); 
for x0, c in ((1, "red"), (10, "brown")):
    for k in range(3): v.box(x0+k, 1+k, 1, x0+k, 1+k, 5, "wool_"+c); v.box(x0+5-k, 1+k, 1, x0+5-k, 1+k, 5, "wool_"+c)
    v.set(x0+2, 1, 2, "bed_"+("brown" if c == "red" else "black")); v.set(x0+3, 1, 2, "loot_chest_bandit")
v.set(8, 1, 9, "campfire"); [v.set(x, 1, z, "oak_log#1") for x, z in ((6, 9), (10, 9), (8, 11))]; v.set(3, 1, 12, "banner_black"); v.set(14, 1, 10, "oak_barrel"); v.set(14, 1, 11, "oak_crate"); v.ent = [["bandit", 6, 1, 8], ["bandit", 10, 1, 8], ["bandit_archer", 8, 1, 12]]; LM("bandit_camp", "산적 야영지", v, ["steppe", "badlands", "autumn_valley", "highland", "acacia_savanna", "plains"], 6, loot="bandit")
v = V(17, 17, 17, 1); v.box(0, 0, 0, 16, 0, 16, "cobble"); v.box(0, 1, 0, 16, 16, 16, "air"); v.walls(0, 1, 0, 16, 4, 16, "pine_log"); v.box(7, 1, 16, 9, 3, 16, "air"); v.room(5, 1, 2, 11, 5, 7, "pine_planks", None, "pine_planks"); v.box(8, 1, 7, 8, 2, 7, "air"); v.set(6, 1, 3, "loot_chest_bandit"); v.set(10, 1, 3, "loot_chest_smith"); v.set(8, 1, 3, "bed_red"); [v.box(x, 1, z, x, 12, z, "pine_log") for x in (2, 5) for z in (11, 14)]; v.box(1, 13, 10, 6, 13, 15, "pine_planks"); v.walls(1, 14, 10, 6, 14, 15, "pine_fence"); [v.set(3, y_, 11, "pine_ladder#0") for y_ in range(1, 14)]; v.box(3, 1, 10, 3, 12, 10, "pine_log"); v.set(3, 14, 12, "bell"); v.set(12, 1, 12, "campfire"); v.set(8, 4, 5, "lantern"); v.ent = [["bandit", 8, 1, 10], ["bandit", 11, 1, 10], ["bandit", 5, 1, 9], ["bandit_archer", 4, 14, 13], ["bandit_archer", 9, 1, 13]]; LM("outpost", "산적 전초기지", v, ["steppe", "plains", "taiga", "highland", "badlands", "snowy_plains"], 5, f="cobble", loot="bandit")
# windmill, lighthouse, bathhouse, treehouse
v = V(15, 20, 12, 2); v.cyl(7, 6, 5, 0, 2, "cobble"); v.cyl(7, 6, 4, 3, 13, "concrete_white", True); v.cyl(7, 6, 5, 14, 14, "roof_red"); v.cyl(7, 6, 4, 15, 15, "roof_red"); v.cyl(7, 6, 3, 16, 16, "roof_red"); v.cyl(7, 6, 1, 17, 17, "roof_red"); v.door(7, 3, 10, "oak_door"); v.set(5, 3, 5, "mill"); v.set(9, 3, 5, "loot_chest_food"); v.box(9, 3, 7, 9, 4, 7, "hay_bale"); v.set(7, 10, 6, "lantern"); v.box(7, 12, 11, 7, 12, 11, "oak_log"); [v.set(7+d*q, 12+d*q2, 11, "wool_white" if d > 1 else "oak_fence") for d in range(1, 7) for q, q2 in ((1, 1), (-1, 1), (1, -1), (-1, -1))]; v.ent = [["farmer", 7, 3, 7]]; LM("windmill", "풍차", v, ["plains", "sunflower_field", "flower_field", "meadow", "orchard"], 6, f="cobble", loot="food")
v = V(11, 24, 11, 2); v.cyl(5, 5, 5, 0, 2, "stone_bricks")
for y_ in range(3, 19): v.cyl(5, 5, 3, y_, y_, "concrete_red" if (y_//3) % 2 else "concrete_white", True)
v.cyl(5, 5, 4, 19, 19, "polished_stone"); v.cyl(5, 5, 3, 20, 21, "glass", True); v.set(5, 20, 5, "ember_block"); v.set(5, 21, 5, "ember_block"); v.cyl(5, 5, 3, 22, 22, "concrete_red"); v.door(5, 3, 8, "iron_door") if False else v.door(5, 3, 8, "oak_door"); [v.set(5, y_, 3, "oak_ladder#0") for y_ in range(3, 20)]; v.set(7, 3, 5, "loot_chest_sea"); v.ent = [["fisher", 5, 3, 6]]; LM("lighthouse", "등대", v, ["beach", "palm_coast", "snowy_beach"], 9, f="stone_bricks", loot="sea")
v = V(15, 9, 13, 2); v.box(0, 0, 0, 14, 1, 12, "stone_bricks"); v.box(0, 2, 0, 14, 2, 12, "maple_panel"); v.box(0, 3, 0, 14, 8, 12, "air"); v.box(2, 1, 5, 12, 2, 10, "marble_tiles"); v.box(3, 2, 6, 11, 2, 9, "water"); v.room(1, 3, 1, 13, 6, 4, "concrete_white"); v.door(7, 3, 4, "maple_door"); v.hip(0, 7, 0, 14, 5, "roof_black_stairs", "roof_black", "roof_black_slab") if False else v.box(0, 7, 0, 14, 7, 5, "roof_black"); v.box(1, 8, 1, 13, 8, 4, "roof_black_slab"); [v.box(x, 3, z, x, 4, z, "maple_fence") for x in (0, 14) for z in (6, 12)]; [v.set(x, 5, z, "silver_lantern") for x in (0, 14) for z in (6, 12)]; v.set(3, 3, 2, "loot_chest_village"); v.set(11, 3, 2, "jangdok"); v.set(7, 5, 2, "silver_lantern"); LM("hot_spring", "온천 여관", v, ["sulfur_springs", "highland", "snowy_plains", "heath", "cherry_grove"], 6, f="stone_bricks", loot="village")
v = V(13, 22, 13, 0); v.box(5, 0, 5, 7, 12, 7, "oak_log"); v.ball(6, 16, 6, 6, "oak_leaves", 5); v.room(3, 10, 3, 9, 14, 9, "oak_planks", "oak_planks", "oak_planks"); v.box(5, 10, 5, 7, 14, 7, "oak_log"); v.door(6, 11, 9, "oak_door"); v.box(3, 10, 10, 9, 10, 11, "oak_slab#1"); v.set(4, 11, 4, "bed_green"); v.set(8, 11, 4, "loot_chest_village"); v.set(4, 13, 8, "lantern"); v.box(6, 0, 12, 6, 10, 12, "oak_planks") if False else [v.set(6, y_, 8, "oak_ladder#0") for y_ in range(0, 10)]; v.box(6, 10, 8, 6, 10, 8, "oak_trapdoor"); LM("tree_house", "나무 위 오두막", v, ["forest", "birch_forest", "mahogany_jungle", "orchard"], 6, loot="village")
# mansion
v = V(27, 20, 21, 2); v.box(0, 0, 0, 26, 1, 20, "deep_bricks"); v.box(1, 2, 1, 25, 2, 19, "ebony_planks")
for f in range(2):
    y_ = 3+f*6; v.room(1, y_, 1, 25, y_+5, 19, "ebony_planks"); v.box(1, y_+5, 1, 25, y_+5, 19, "ebony_panel"); [v.box(x, y_, z, x, y_+4, z, "ebony_log") for x in (1, 7, 13, 19, 25) for z in (1, 19)]; [v.box(x, y_+1, z, x, y_+3, z, "pane_purple") for x in (4, 10, 16, 22) for z in (1, 19)]; v.box(9, y_, 2, 9, y_+4, 18, "ebony_mosaic"); v.box(17, y_, 2, 17, y_+4, 18, "ebony_mosaic"); v.box(9, y_, 9, 9, y_+2, 10, "air"); v.box(17, y_, 9, 17, y_+2, 10, "air"); v.box(2, y_, 10, 8, y_+4, 10, "ebony_mosaic"); v.box(5, y_, 10, 5, y_+1, 10, "air"); v.box(18, y_, 10, 24, y_+4, 10, "ebony_mosaic"); v.box(21, y_, 10, 21, y_+1, 10, "air"); v.box(11, y_, 3, 15, y_, 17, "carpet_red"); [v.set(x, y_+4, z, "silver_lantern") for x in (5, 13, 21) for z in (5, 14)]
v.door(13, 3, 19, "ebony_door"); [v.set(13, 3+k, 3+k, "ebony_stairs#2") for k in range(6)]; [v.box(12, 8, 3+k, 14, 8, 3+k, "air") for k in range(1, 6)]; v.gable(0, 14, 0, 26, 20, "roof_purple_stairs", "roof_purple", "ebony_planks") if False else [v.box(k, 14+k, k, 26-k, 14+k, 20-k, "roof_black") for k in range(5)]
[v.box(x, 3, 2, x, 6, 2, "ebony_shelf") for x in range(2, 9)]; v.set(5, 3, 5, "altar"); v.set(3, 3, 8, "loot_chest_library"); v.set(20, 3, 4, "feast_table"); v.set(21, 3, 4, "feast_table"); v.set(22, 3, 4, "feast_table"); [v.set(x, 3, 5, "ebony_chair#2") for x in (20, 21, 22)]; v.set(23, 3, 2, "cooking_pot"); v.set(4, 3, 14, "sofa_purple"); v.set(5, 3, 14, "sofa_purple"); v.set(3, 4, 18, "air"); v.set(21, 3, 15, "spawner"); v.set(23, 3, 17, "loot_chest_ruin"); v.set(4, 9, 4, "bed_purple"); v.set(3, 9, 4, "loot_chest_mansion"); v.set(22, 9, 4, "loot_chest_mansion"); v.set(21, 9, 14, "loot_chest_mansion"); v.set(5, 9, 14, "candelabra"); v.set(22, 9, 16, "painting_pig#0"); v.ent = [["cultist", 13, 3, 12], ["cultist", 5, 9, 6], ["cultist", 21, 9, 6], ["banshee", 13, 9, 14], ["mimic", 21, 9, 12], ["knight", 13, 3, 6]]
LM("mansion", "흑단 대저택", v, ["ebony_grove", "ghost_forest", "maple_forest"], 4, f="deep_bricks", loot="mansion")
# bosses' lairs
v = V(27, 17, 27, 2); v.cyl(13, 13, 13, 0, 1, "packed_ice"); v.cyl(13, 13, 13, 2, 2, "blue_ice"); v.cyl(13, 13, 12, 3, 12, "packed_ice", True); v.cyl(13, 13, 11, 3, 12, "air"); 
for k in range(4): v.cyl(13, 13, 12-k*3, 13+k, 13+k, "frosted_glass", k < 3)
[v.box(int(13+9*math.cos(a)), 3, int(13+9*math.sin(a)), int(13+9*math.cos(a)), 11, int(13+9*math.sin(a)), "blue_ice") for a in np.arange(0, 6.28, .785)]; v.box(12, 3, 24, 14, 6, 26, "air"); v.box(12, 3, 3, 14, 3, 4, "snow"); v.set(13, 4, 3, "sofa_white#0"); v.set(11, 3, 3, "loot_chest_frost"); v.set(15, 3, 3, "loot_chest_frost"); [v.set(x, 3, z, "sapphire_lamp") for x in (6, 20) for z in (8, 18)]; v.ent = [["frost_queen", 13, 3, 8]]; LM("frost_palace", "서리 여왕의 궁전", v, ["ice_spikes", "glacier", "frozen_peaks"], 6, f="packed_ice", loot="frost", rare=True)
v = V(25, 13, 25, 3); v.cyl(12, 12, 12, 0, 3, "basalt_bricks"); v.cyl(12, 12, 11, 4, 12, "air"); v.cyl(12, 12, 12, 4, 6, "basalt_bricks", True); v.cyl(12, 12, 10, 3, 3, "magma", True); v.cyl(12, 12, 8, 3, 3, "polished_basalt"); [v.box(int(round(12+10*math.cos(a))), 4, int(round(12+10*math.sin(a))), int(round(12+10*math.cos(a))), 10, int(round(12+10*math.sin(a))), "basalt_pillar") for a in np.arange(.39, 6.6, .785)]; v.box(11, 4, 22, 13, 6, 24, "air"); v.box(11, 4, 11, 13, 4, 13, "obsidian_bricks"); v.set(12, 5, 12, "ember_block"); v.set(9, 4, 4, "loot_chest_fire"); v.set(15, 4, 4, "loot_chest_fire"); v.ent = [["flame_titan", 12, 4, 17]]; LM("flame_forge", "화염 거신의 대장간", v, ["volcano", "ash_waste", "ember_forest", "basalt_fields"], 6, f="basalt", loot="fire", rare=True)
v = V(23, 12, 23, 1); v.cyl(11, 11, 11, 0, 0, "moss"); v.cyl(11, 11, 10, 1, 11, "air"); [v.box(int(round(11+9*math.cos(a))), 1, int(round(11+9*math.sin(a))), int(round(11+9*math.cos(a))), 6+int(a*7) % 4, int(round(11+9*math.sin(a))), "oak_log" if int(a*10) % 2 else "mossy_bricks") for a in np.arange(0, 6.28, .52)]; v.cyl(11, 11, 3, 0, 0, "chiseled_jade"); v.set(11, 1, 5, "loot_chest_forest"); v.set(11, 1, 17, "emerald_lamp"); v.ent = [["forest_guardian", 11, 1, 11]]; LM("forest_shrine", "숲의 성역", v, ["forest", "mahogany_jungle", "birch_forest", "maple_forest"], 3, f="dirt", loot="forest", rare=True)
v = V(21, 10, 21, 2); v.box(0, 0, 0, 20, 1, 20, "polished_marble"); v.box(0, 2, 0, 20, 2, 20, "marble_tiles"); v.box(0, 3, 0, 20, 9, 20, "air"); [v.box(x, 3, z, x, 7, z, "marble_pillar") for x in (1, 7, 13, 19) for z in (1, 19)]; [v.box(x, 3, z, x, 7, z, "marble_pillar") for x in (1, 19) for z in (7, 13)]; v.walls(1, 8, 1, 19, 8, 19, "gold_cut"); v.box(8, 3, 3, 12, 3, 5, "gold_sheet"); v.set(10, 4, 4, "pig_statue"); v.set(8, 4, 4, "loot_chest_gold"); v.set(12, 4, 4, "loot_chest_gold"); v.ent = [["golden_boar", 10, 3, 12]]; LM("boar_temple", "황금 멧돼지 신전", v, ["plains", "orchard", "autumn_valley", "meadow"], 3, f="polished_marble", loot="gold", rare=True)
v = V(29, 24, 29, 3); v.cyl(14, 14, 14, 0, 3, "obsidian"); v.cyl(14, 14, 13, 4, 23, "air"); [v.box(int(round(14+12*math.cos(a)))-1, 4, int(round(14+12*math.sin(a)))-1, int(round(14+12*math.cos(a)))+1, 12+i % 3*4, int(round(14+12*math.sin(a)))+1, "obsidian_bricks") for i, a in enumerate(np.arange(0, 6.28, .785))]; [v.set(int(round(14+12*math.cos(a))), 13+i % 3*4, int(round(14+12*math.sin(a))), "amethyst_lamp") for i, a in enumerate(np.arange(0, 6.28, .785))]; v.cyl(14, 14, 4, 4, 4, "obsidian_tiles"); v.set(14, 5, 14, "void_chest"); v.set(12, 5, 14, "loot_chest_dragon"); v.set(16, 5, 14, "loot_chest_dragon"); v.ent = [["obsidian_dragon", 14, 14, 6]]; LM("dragon_citadel", "흑요룡의 요새", v, ["obsidian_wastes", "ebony_grove", "crystal_fields", "moon_valley"], 4, f="obsidian", loot="dragon", rare=True)
v = V(17, 14, 17, 2); v.cyl(8, 8, 8, 0, 2, "granite_bricks"); v.cyl(8, 8, 7, 3, 13, "air"); [v.box(x, 3, z, x, 9, z, "granite_pillar") for x in (3, 13) for z in (3, 13)]; [v.set(x, 10, z, "topaz_lamp") for x in (3, 13) for z in (3, 13)]; [v.set(x, 11, z, "copper_bars") for x in (3, 13) for z in (3, 13)]; v.cyl(8, 8, 2, 3, 3, "copper_block"); v.set(8, 4, 8, "loot_chest_storm"); v.ent = [["storm_drake", 8, 9, 3]]; LM("storm_altar", "폭풍의 제단", v, ["jagged_peaks", "mountains", "highland", "frozen_peaks"], 4, f="granite", loot="storm", rare=True)
# sea
def ship(n, kn, pl, lg, bi, place, w, wreck):
    v = V(9, 16, 23, 0)
    for z in range(23):
        hw = 4 if 5 < z < 18 else max(1, 4-abs(z-(5 if z <= 5 else 18))*(1 if z > 17 else .7))
        for y_ in range(5):
            q = int(round(hw*(.45+.14*y_))); v.box(4-q, y_, z, 4+q, y_, z, pl) if y_ in (0, 3) else [v.set(4+s_*q, y_, z, pl) for s_ in (1, -1)]
            if y_ in (1, 2, 4) and q > 0: v.box(4-q+1, y_, z, 4+q-1, y_, z, "water" if wreck else "air")
    v.box(4, 3, 8, 4, 14, 8, lg); v.box(4, 3, 15, 4, 13, 15, lg); [v.box(1, 7+k, 8, 7, 7+k, 8, "wool_white") for k in range(6)]; [v.box(2, 7+k, 15, 6, 7+k, 15, "wool_white") for k in range(5)]; v.box(4, 3, 8, 4, 14, 8, lg); v.set(4, 1, 5, "loot_chest_sea"); v.set(3, 1, 12, "loot_chest_sea"); v.set(5, 1, 16, "loot_chest_food"); v.box(4, 3, 11, 5, 3, 12, "water" if wreck else "oak_trapdoor")
    if wreck: v.decay(n, .7, ("air", "water"), False); v.swap(lambda q: "water" if q == "air" else q)
    else: v.ent = [["bandit", 4, 4, 11], ["bandit_archer", 4, 4, 5]]
    LM(n, kn, v, bi, w, place, loot="sea")
ship("shipwreck", "난파선", "oak_planks", "oak_log", [o for o in OC], "water", 10, True); ship("ghost_ship", "유령선 잔해", "ghostwood_planks", "ghostwood_log", ["deep_ocean", "cold_ocean", "frozen_ocean"], "water", 5, True); ship("beached_ship", "좌초한 해적선", "mahogany_planks", "mahogany_log", ["beach", "palm_coast"], "surface", 4, False)
v = V(13, 8, 13, 2); v.box(0, 0, 0, 12, 1, 12, "limestone_bricks"); [v.box(x, 2, z, x, 3+(x*z) % 4, z, "limestone_pillar") for x in (1, 6, 11) for z in (1, 6, 11)]; v.box(3, 2, 3, 9, 2, 9, "limestone_tiles"); v.set(6, 3, 5, "loot_chest_sea"); v.set(4, 3, 8, "sapphire_lamp"); v.ent = [["drowned", 5, 3, 8], ["drowned", 8, 3, 5]]; LM("ocean_ruin", "해저 유적", v, OC, 12, "water", f="limestone", loot="sea")
v = V(29, 18, 29, 2); v.box(0, 0, 0, 28, 1, 28, "polished_jade")
for k in range(4): v.room(k*3, 2+k*4, k*3, 28-k*3, 5+k*4, 28-k*3, "jade_bricks", "jade_tiles", "jade_bricks")
v.swap(lambda q: "water" if q == "air" else q); v.room(8, 2, 8, 20, 9, 20, "polished_jade", "jade_tiles", "jade_tiles"); v.box(9, 3, 9, 19, 8, 19, "water"); v.box(13, 3, 20, 15, 5, 28, "water"); [v.set(x, 3, z, "sapphire_lamp") for x in (4, 24) for z in (4, 24)]; [v.set(x, 7, z, "sapphire_lamp") for x in (10, 18) for z in (10, 18)]; v.set(10, 3, 14, "loot_chest_sea"); v.set(18, 3, 14, "loot_chest_sea"); v.set(14, 3, 9, "sponge"); v.set(13, 3, 9, "sponge"); v.ent = [["tide_colossus", 14, 3, 14], ["drowned", 4, 3, 20], ["drowned", 24, 3, 20]]; LM("sea_monument", "심해 신전", v, ["deep_ocean", "warm_ocean", "cold_ocean"], 5, "water", loot="sea", rare=True)
# sky island
v = V(25, 26, 25, 12)
for y_ in range(13): v.cyl(12, 12, 1+y_*.9, y_, y_, "stone" if y_ < 9 else "dirt")
v.cyl(12, 12, 11.7, 12, 12, "grass"); [v.box(x, 13, z, x, 18, z, "marble_pillar") for x in (7, 12, 17) for z in (6, 14)]; v.box(6, 12, 5, 18, 12, 15, "marble_tiles"); v.box(6, 19, 5, 18, 19, 15, "marble_bricks"); v.gable(5, 20, 4, 19, 16, "polished_marble_stairs", "polished_marble", "marble_bricks", "polished_marble_slab"); v.set(12, 13, 8, "loot_chest_sky"); v.set(10, 13, 8, "loot_chest_sky"); v.set(12, 13, 20, "cherry_sapling"); v.set(8, 13, 19, "flower_blue"); v.set(17, 13, 19, "lavender"); v.ent = [["harpy", 12, 13, 18], ["harpy", 16, 13, 10], ["spirit_deer", 6, 13, 18]]; LM("sky_temple", "하늘섬 신전", v, LAND, 3, "sky", loot="sky")
v = V(19, 16, 19, 9)
for y_ in range(10): v.cyl(9, 9, 1+y_*.85, y_, y_, "stone" if y_ < 7 else "dirt")
v.cyl(9, 9, 8.7, 9, 9, "grass"); v.box(9, 10, 9, 9, 13, 9, "cherry_log"); v.ball(9, 14, 9, 3, "cherry_leaves", 2); v.box(9, 10, 9, 9, 13, 9, "cherry_log"); v.set(5, 10, 9, "loot_chest_sky"); v.cyl(13, 11, 2, 9, 9, "water"); LM("sky_island", "떠 있는 섬", v, LAND, 5, "sky", loot="sky")
# meteor, buried treasure, big mushroom house, crystal shrine, abandoned mine entry, moon base
v = V(13, 9, 13, 6); v.ball(6, 6, 6, 6, "air", 5); v.cyl(6, 6, 5, 1, 1, "magma", True); v.ball(6, 3, 6, 2, "moonstone"); v.set(6, 3, 6, "mythril_block"); v.set(6, 6, 6, "amethyst_cluster"); v.set(5, 4, 7, "topaz_ore"); LM("meteor", "운석 구덩이", v, LAND, 4)
v = V(3, 5, 3, 4); v.set(1, 1, 1, "loot_chest_sea"); v.set(1, 0, 1, "sandstone"); v.box(0, 4, 1, 2, 4, 1, "wool_red") if False else v.set(1, 4, 1, "red_sand"); LM("buried_treasure", "묻힌 보물", v, ["beach", "palm_coast", "snowy_beach"], 8, loot="sea")
v = V(13, 14, 13, 1); v.cyl(6, 6, 3, 1, 6, "giant_stem", True); v.cyl(6, 6, 3, 0, 0, "oak_planks"); [v.cyl(6, 6, r_, y_, y_, "giant_red_cap", y_ < 10) for r_, y_ in ((6, 7), (6, 8), (5, 9), (3, 10))]; v.cyl(6, 6, 3, 7, 7, "oak_planks"); v.door(6, 1, 9, "oak_door"); v.set(4, 1, 5, "bed_red"); v.set(8, 1, 5, "loot_chest_food"); v.set(6, 5, 6, "lantern"); LM("mushroom_house", "버섯 집", v, ["mushroom_island", "spore_forest"], 9, f="dirt", loot="food")
v = V(13, 13, 13, 2); v.cyl(6, 6, 6, 0, 1, "polished_moonstone"); v.cyl(6, 6, 6, 2, 12, "air"); [v.box(int(round(6+5*math.cos(a))), 2, int(round(6+5*math.sin(a))), int(round(6+5*math.cos(a))), 5+int(i*5) % 5, int(round(6+5*math.sin(a))), g_+"_block") for i, (a, g_) in enumerate(zip(np.arange(0, 6.28, 1.256), GEM))]; v.set(6, 2, 6, "loot_chest_crystal"); v.set(6, 2, 4, "altar"); v.ent = [["crystal_golem", 6, 2, 9]]; LM("crystal_shrine", "수정 제단", v, ["crystal_fields", "moon_valley"], 8, f="moonstone", loot="crystal")
v = V(11, 9, 11, 1); v.box(2, 1, 2, 8, 6, 8, "air"); v.walls(2, 1, 2, 8, 1, 8, "jade_wall"); v.box(4, 0, 4, 6, 0, 6, "jade_tiles"); [v.box(x, 1, z, x, 5, z, "cherry_stripped_log") for x in (3, 7) for z in (3, 7)]; v.box(2, 6, 2, 8, 6, 8, "roof_red"); v.box(3, 7, 3, 7, 7, 7, "roof_red_slab"); v.box(5, 1, 8, 5, 2, 8, "air"); v.set(5, 1, 4, "bell"); v.set(5, 5, 5, "silver_lantern"); LM("pavilion", "정자", v, ["cherry_grove", "lake", "willow_wetland", "maple_forest", "highland", "bamboo_jungle"], 8, f="stone_bricks", loot="village")
v = V(7, 11, 7, 1); v.box(0, 0, 0, 6, 0, 6, "cobble"); [v.box(x, 1, 3, x, 8, 3, "concrete_red") for x in (1, 5)]; v.box(0, 9, 3, 6, 9, 3, "concrete_black"); v.box(0, 7, 3, 6, 7, 3, "concrete_red"); LM("spirit_gate", "신령의 문", v, ["cherry_grove", "maple_forest", "ghost_forest", "highland"], 6, f="cobble")
v = V(9, 7, 9, 2); v.box(0, 0, 0, 8, 1, 8, "sand"); v.box(0, 2, 0, 8, 6, 8, "air"); [v.box(k, 2+k, 1, k, 2+k, 6, "wool_orange") for k in range(4)]; [v.box(8-k, 2+k, 1, 8-k, 2+k, 6, "wool_orange") for k in range(4)]; v.box(4, 5, 1, 4, 5, 6, "wool_orange"); v.box(3, 2, 2, 5, 2, 5, "carpet_red"); v.set(4, 2, 2, "loot_chest_village"); v.set(6, 2, 3, "cushion_blue"); v.set(4, 4, 4, "gold_lantern"); v.ent = [["wanderer", 4, 2, 4], ["camel", 7, 2, 8]]; LM("nomad_tent", "유목민 천막", v, ["desert", "red_desert", "steppe", "oasis", "acacia_savanna"], 8, loot="village")
v = V(9, 6, 7, 1); v.box(0, 0, 0, 8, 0, 6, "oak_planks"); v.box(0, 1, 0, 8, 5, 6, "air"); v.set(1, 1, 1, "wild_hive"); [v.set(x, 1, 3, "beehive") for x in (2, 4, 6)]; v.walls(0, 1, 0, 8, 1, 6, "oak_fence"); v.set(4, 1, 6, "oak_gate"); v.ent = [["bee", 4, 3, 4], ["bee", 6, 3, 4], ["farmer", 4, 1, 5]]; LM("apiary", "양봉장", v, ["flower_field", "meadow", "orchard", "sunflower_field"], 8, f="dirt", loot="food")
v = V(11, 11, 11, 1); v.box(0, 0, 0, 10, 0, 10, "tuff_bricks"); [v.box(k, 1+k, 0, k, 1+k, 0, "tuff_bricks") for k in range(3)]; v.cyl(5, 5, 4, 1, 7, "obsidian", True); v.cyl(5, 5, 3, 1, 7, "air"); v.box(4, 1, 8, 6, 3, 10, "air"); v.set(5, 1, 5, "warpstone"); v.set(3, 1, 5, "loot_chest_ruin"); v.set(7, 1, 5, "waypoint"); v.decay("portal", .35, web=False); LM("broken_portal", "부서진 귀환문", v, LAND, 5, f="tuff_bricks")
# ================================================================= underground
def UG(id, name, v, w=5, lo=10, hi=34, loot="dungeon", b_=(), **k): add(id, name, v, "under", b_, w, "", loot, "underground", depth=[lo, hi], **k)
for n, kn, wall, fl, mob, ch in (("crypt", "지하 묘실", "mossy_bricks", "stone_tiles", ["zombie", "skeleton"], "dungeon"), ("web_den", "거미 소굴", "tuff_bricks", "tuff", ["cave_spider", "crawler"], "dungeon"), ("ember_vault", "잿불 금고", "basalt_bricks", "basalt_tiles", ["emberling", "fire_imp"], "fire"), ("ice_vault", "얼음 금고", "packed_ice", "blue_ice", ["frostbone", "frost_slime"], "frost"), ("mossy_cistern", "이끼 저수조", "mossy_deep_bricks", "deepstone_tiles", ["bogling", "drowned"], "dungeon"), ("bone_hall", "뼈의 전당", "limestone_bricks", "limestone_tiles", ["skeleton", "wraith"], "dungeon")):
    v = V(13, 7, 13, 0); v.room(0, 0, 0, 12, 6, 12, wall, fl, wall); [v.box(x, 1, z, x, 5, z, wall) for x in (3, 9) for z in (3, 9)]; v.box(6, 1, 0, 6, 2, 0, "air"); v.box(6, 1, 12, 6, 2, 12, "air"); v.set(6, 1, 6, "spawner"); v.set(1, 1, 6, "loot_chest_"+ch); v.set(11, 1, 6, "loot_chest_"+ch); [v.set(x, 5, z, "iron_lantern") for x in (3, 9) for z in (2, 10)]
    if n == "web_den":
        for q in range(26): r = rng("wd%d" % q); v.set(int(r.integers(1, 12)), int(r.integers(1, 6)), int(r.integers(1, 12)), "cobweb")
        v.set(6, 1, 6, "spawner"); v.set(1, 1, 6, "loot_chest_dungeon")
    if n == "mossy_cistern": v.box(4, 0, 4, 8, 0, 8, "water"); v.box(4, 0, 4, 8, 0, 8, "water"); v.set(6, 1, 6, None); v.set(6, 0, 6, "chiseled_deepstone"); v.set(6, 1, 6, "spawner")
    if n == "bone_hall": [v.set(int(rng("bh%d" % q).integers(1, 12)), 1, int(rng("bz%d" % q).integers(1, 12)), "bone_pile") for q in range(12)]; v.set(6, 1, 6, "spawner"); v.set(1, 1, 6, "loot_chest_dungeon")
    v.ent = [[mob[0], 4, 1, 6], [mob[1], 8, 1, 6]]; UG(n, kn, v, 6, spawner=mob, loot=ch)
v = V(17, 9, 17, 0); v.room(0, 0, 0, 16, 8, 16, "obsidian_bricks", "obsidian_tiles", "deep_bricks"); [v.box(x, 1, z, x, 7, z, "obsidian_pillar") for x in (4, 12) for z in (4, 12)]; [v.set(x, 5, z, "lantern") for x in (4, 12) for z in (4, 12)]; v.box(7, 1, 0, 9, 3, 0, "air"); v.box(7, 1, 16, 9, 3, 16, "air"); v.set(8, 1, 1, None); v.set(2, 1, 8, "loot_chest_dungeon"); v.set(14, 1, 8, "loot_chest_dungeon"); v.set(8, 1, 14, None); v.ent = [["golem", 8, 1, 8]]; UG("golem_hall", "흑요 골렘의 방", v, 5)
v = V(21, 11, 21, 0); v.room(0, 0, 0, 20, 10, 20, "tuff_bricks", "tuff", "tuff"); [v.set(int(rng("se%d" % q).integers(1, 20)), int(rng("sf%d" % q).integers(1, 10)), int(rng("sg%d" % q).integers(1, 20)), "cobweb") for q in range(70)]; v.box(9, 1, 0, 11, 3, 0, "air"); v.set(3, 1, 3, "loot_chest_spider"); v.set(17, 1, 17, "loot_chest_spider"); v.box(8, 1, 8, 12, 6, 12, "air"); v.ent = [["spider_empress", 10, 1, 10], ["cave_spider", 5, 1, 10], ["cave_spider", 15, 1, 10]]; UG("spider_lair", "거미 여제의 둥지", v, 2, 10, 22, "spider", rare=True)
# fortress: central hall + library + cells
v = V(33, 12, 33, 0); v.room(10, 0, 10, 22, 11, 22, "deep_bricks", "deepstone_tiles", "polished_deepstone")
for (x0, z0, x1, z1) in ((13, 0, 19, 10), (13, 22, 19, 32), (0, 13, 10, 19), (22, 13, 32, 19)): v.room(x0, 0, z0, x1, 6, z1, "cracked_deep_bricks", "deepstone_tiles", "deep_bricks")
for x, z in ((16, 10), (16, 22), (10, 16), (22, 16)): v.box(x-1, 1, z-(z in (10, 22)), x+1, 3, z, "air") if False else v.box(x-(1 if z in (10, 22) else 0), 1, z-(0 if z in (10, 22) else 1), x+(1 if z in (10, 22) else 0), 3, z+(0 if z in (10, 22) else 1), "air")
[v.box(x, 1, 1, x, 4, 1, "ebony_shelf") for x in range(14, 19)]; v.set(16, 1, 4, "altar"); v.set(14, 1, 7, "loot_chest_library"); v.set(18, 1, 7, "loot_chest_library"); [v.box(x, 1, 25, x, 4, 25, "iron_bars") for x in (14, 15, 17, 18)]; v.set(14, 1, 30, "loot_chest_dungeon"); v.set(18, 1, 30, "bone_pile"); v.set(3, 1, 16, "spawner"); v.set(1, 1, 14, "loot_chest_smith"); v.set(29, 1, 16, "blast_furnace"); v.set(31, 1, 14, "loot_chest_smith"); v.set(30, 1, 18, "anvil"); v.box(15, 1, 15, 17, 1, 17, "obsidian_bricks"); v.set(16, 2, 16, "waypoint"); [v.set(x, 9, z, "silver_lantern") for x in (12, 20) for z in (12, 20)]; [v.set(x, 5, z, "iron_lantern") for x, z in ((16, 5), (16, 27), (5, 16), (27, 16))]; v.box(16, 1, 0, 16, 2, 0, "air"); v.box(0, 1, 16, 0, 2, 16, "air"); v.ent = [["knight", 16, 1, 12], ["knight", 13, 1, 16], ["skeleton", 16, 1, 5], ["zombie", 28, 1, 16], ["mimic", 16, 1, 30]]
UG("fortress", "지하 요새", v, 3, 10, 26, "dungeon", spawner=["skeleton", "zombie", "knight"])
# mineshaft cross
v = V(41, 5, 41, 0)
for a in range(41):
    for w_ in range(-1, 2):
        for (x, z) in ((a, 20+w_), (20+w_, a)): v.box(x, 0, z, x, 0, z, "oak_planks" if (a*7+w_) % 5 else "gravel"); v.box(x, 1, z, x, 3, z, "air")
for a in range(2, 40, 5):
    for (x0, z0, x1, z1) in ((a, 19, a, 21), (19, a, 21, a)): v.box(x0, 1, z0, x0, 2, z0, "oak_fence"); v.box(x1, 1, z1, x1, 2, z1, "oak_fence"); v.box(x0, 3, z0, x1, 3, z1, "oak_planks"); v.set((x0+x1)//2, 3, (z0+z1)//2, "lantern" if a % 10 == 2 else "oak_planks")
v.set(20, 1, 20, "spawner"); v.set(4, 1, 20, "loot_chest_mine"); v.set(20, 1, 36, "loot_chest_mine"); v.set(36, 1, 20, "loot_chest_mine"); v.set(12, 2, 20, "cobweb"); v.set(20, 2, 9, "cobweb"); UG("mineshaft", "폐광", v, 9, 18, 44, "mine", spawner=["cave_spider"])
v = V(11, 8, 11, 0); v.ball(5, 3, 5, 5, "air", 3); [v.set(x, 1, z, c+"_cluster") for x, z, c in ((3, 3, "amethyst"), (7, 3, "sapphire"), (3, 7, "topaz"), (7, 7, "ruby"), (5, 8, "emerald"))]; v.box(4, 0, 4, 6, 0, 6, "crystal_soil"); v.set(5, 1, 5, "loot_chest_crystal"); UG("geode", "보석 정동", v, 8, 8, 36, "crystal")

