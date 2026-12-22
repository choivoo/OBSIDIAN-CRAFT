# 애드온 제작 안내

애드온은 `manifest.json`이 들어 있는 ZIP 파일이며 확장자는 `.ocaddon`입니다. 완성된 예제는 `examples/ruby_frontier`(콘텐츠)와 `examples/lucky_pig`(스크립트)입니다. 게임의 애드온 화면에서 "예제 설치"로 바로 써 볼 수 있습니다.

## manifest.json
```json
{"id": "my_addon", "name": "내 애드온", "version": "1.0.0", "description": "설명", "author": "이름",
 "game_version": ">=0.2.0", "dependencies": {"other_addon": "^1.2.0"}, "permissions": ["chat"]}
```
id는 영문 소문자로 시작하는 3~32자입니다. 버전 조건은 `*`, `1.2.3`, `>=`, `<=`, `>`, `<`, `^`를 쓰고 공백으로 이어 붙일 수 있습니다.

정의한 id에는 자동으로 `my_addon:`이 붙습니다. 같은 애드온 안에서는 짧은 이름을 쓰면 되고, 기본 콘텐츠는 이름 그대로(`stone`), 태그는 `#planks`처럼 씁니다. 전체 id는 [content_registry.csv](content_registry.csv)에 있습니다.

## 넣을 수 있는 파일
| 파일 | 형식 | 주요 항목 |
|---|---|---|
| `blocks.json` | 배열 | `id` `name` `tex`(이름 또는 top/side/bottom/front) `shape` `hardness` `tool` `tier` `light` `drop` `loot` `sound` `orient` `use` `machine` `station` `category` |
| `items.json` | 배열 | `id` `name` `texture` `stack` `tool` `tier` `speed` `damage` `durability` `mat` `food` `sat` `heal` `effect` `armor` `armor_slot` `places` `fuel` |
| `recipes.json` | 배열 | `out` `count` `in`{재료: 개수} `station` `time`, 모양 조합은 `pattern` + `key` |
| `machines.json` | 객체 | `name` `inputs`(1~9) `fuel`(true/false/아이템) `recipes`(처리할 station 이름들) `speed` |
| `entities.json` | 배열 | `id` `name` `hp` `width` `height` `speed` `kind` `biomes` `weight` `damage` `food` `tame` `loot` `parts` |
| `biomes.json` | 배열 | `id` `name` `kind` `t`(기온) `h`(습도) `w`(특이도) −1~1, `top` `fill` `trees` `plants` `flowers` `tint` `ambient` |
| `structures.json` | 배열 | `id` `name` `place`(surface/water/under/sky) `biomes` `weight` `base`(땅속 층 수) `foundation` `loot` `entities` `key` `layers` |
| `loot.json` / `tags.json` | 객체 | 이름 → `[{item, min, max, chance}]` / 이름 → [id…] |
| `worldgen.json` | 객체 | `ores` [{block, min, max, veins, size}], 배율 `trees` `caves` `height` |
| `textures/*.png` | 정사각형, 최대 128px | 파일 이름이 텍스처 이름 |
| `sounds/*.wav`, `*.ogg` | | |
| `scripts/*.ocs` | OCScript | |

생물의 `parts`는 상자 목록입니다: `size`, `pos`(발밑 가운데가 원점, 앞쪽은 −z), `color`, `color2`, `pat`(plain, fur, spots, stripes, scales, wool, plates, cloth, stone, feather, glow, patch), `anim`(head, leg_a, leg_b, arm_a, arm_b, tail, wing_a, wing_b, fin, ear …).

구조물의 `layers`는 아래층부터 글자로 그립니다. 공백은 원래 지형을 그대로 두고, `.`은 공기, 나머지는 `key`에서 정합니다.
```json
{"id": "hut", "name": "작은 집", "biomes": ["plains"], "base": 1, "key": {"#": "oak_planks", "D": "oak_door"},
 "layers": [["###","###","###"], ["#D#","#.#","###"], ["###","###","###"]]}
```

## OCScript
파일·네트워크·운영체제에 접근할 방법이 없는 작은 언어입니다. 문법: `let`, `if/else`, `while`, `for x in 목록`, `fn`, `return`, `on 이벤트(e)`. 한 번 실행에 명령 20,000개, 문자열 4,096자, 목록 2,000개 제한이 있고, 오류가 난 스크립트만 멈추고 게임은 계속됩니다.

| 권한 | 함수 |
|---|---|
| chat | `broadcast(글)` `tell(이름, 글)` |
| world.read | `get_block(x,y,z)` `time()` `day()` `players()` |
| world.write | `set_block(x,y,z,id)` `set_time(0~1)` `set_weather("clear"/"rain"/"storm")` |
| player | `give(이름, 아이템, 개수)` `heal(이름, 양)` `player_pos(이름)` `give_xp(이름, 양)` |
| entity | `spawn(생물, x, y, z)` |
| storage | `store(키, 값)` `load(키)` |

이벤트: `world_load` `player_join` `player_leave` `block_break` `block_place` `item_use` `item_pickup` `entity_death` `player_death` `chat` `craft` `tick_second`

## 리소스팩
매니페스트에 `"type": "resourcepack"`을 넣고 `textures/기본텍스처이름.png`를 담아 `.ocpack`으로 저장합니다. 16·32·64px을 지원하며, 목록에서 나중에 켠 팩이 우선합니다.

## Bedrock 호환 (일부)
`.mcpack` 리소스 팩의 블록·아이템 PNG 중 이름이 대응되는 것만 변환합니다. 비헤이비어 팩, 스크립트, 애니메이션, 월드, 소리는 지원하지 않습니다. 가져오는 팩의 사용 권한은 직접 확인하세요.
