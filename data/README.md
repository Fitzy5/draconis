# Data files

All game content and rule numbers live here, never in code (`CLAUDE.md`: numbers live in data).
Every file is a Godot text resource (`.tres`) backed by a class in `src/core/`, so it can be edited in
the Godot Inspector or by hand, and is checked by that class's `validate()` when it loads.

| Folder | One file per | Class | Filled in by |
|---|---|---|---|
| `rules/default_rules.tres` | (single file) | `RulesConfig` | M1-T1 (values from ROADMAP section 2) |
| `heroes/` | hero | `UnitData` | M1-T3 (numbers: ROADMAP section 2, "Starting stats") |
| `enemies/` | enemy type | `EnemyData` | M1-T3 (numbers: ROADMAP section 2, "Starting stats") |
| `cards/` | card type | `CardData` | M3-T1 (six starter cards: ROADMAP section 2, "Starter cards"), M3-T2, M6-T3 |
| `abilities/` | unit ability | `AbilityData` (format: M3-T2, see below) | M6-T3 |
| `maps/` | overworld map (`.json`, see below) | `OverworldMapData` | M5-T2 |
| `dungeons/` | dungeon layout (`.json`, see below) | `DungeonData` | M6-T1 |

Everything marked `[PLACEHOLDER]` in the roadmap (names and numbers) is temporary.

## General rules

- **File name** = the `id` (for example `heroes/knight.tres` has `id = &"knight"`). Ids are lowercase `snake_case`,
  unique within their folder, and never change once saves exist (saves refer to definitions by id).
- **Ids** written as `&"..."` must be one of the values listed in `src/core/ids.gd` (stats, damage types,
  arenas, AI profiles, card effects and targets). A new damage type or effect is added there first.
- **Omitted fields take the class default.** Godot leaves out any field equal to its default when it saves,
  so a hand-written file may leave them out too. Defaults are `0`, empty, or as noted below.
- **Loading never crashes on bad data.** `DataCatalog` skips a file that fails to load, has the wrong class, fails
  `validate()`, or repeats an id, and lists why in `errors`. `Content.load_default()` collects every error;
  the game should show them at startup.
- Files are read only through `ResourceLoader`, so they keep working in exported builds.

## Heroes: `UnitData` (`data/heroes/*.tres`)

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | unique id | not empty |
| `display_name` | String | shown in the UI | not empty |
| `stats` | `Stats` (sub-resource) | base stats, see below | required |
| `attack_damage_type` | StringName | damage type of the basic attack | one of `physical`, `fire`, `ice`, `lightning`; default `physical` |
| `attack_power` | int | `power` in the damage formula (100 = 1x the stat) | at least 1 |
| `resistances` | Dictionary[StringName, float] | damage multiplier per type: 0.5 resist, 1.0 normal, 1.5 weak | keys are damage types, values above 0; types not listed are 1.0 |

`Stats` fields (ROADMAP section 2 names in brackets):

| Field | Stat | Rule |
|---|---|---|
| `max_hp` | HP | at least 1 |
| `atk` | ATK | 0 or more |
| `def` | DEF | 0 or more |
| `mag` | MAG | 0 or more |
| `res` | RES | 0 or more |
| `spd` | SPD | 0 or more |
| `mov` | MOV (tiles per turn) | 0 or more |
| `attack_range` | RNG (tiles; 1 = melee, above 1 = ranged) | at least 1 |

Physical attacks use ATK against DEF; fire, ice and lightning use MAG against RES.

Example (numbers are placeholders):

```
[gd_resource type="Resource" script_class="UnitData" format=3]

[ext_resource type="Script" path="res://src/core/unit_data.gd" id="1_unit"]
[ext_resource type="Script" path="res://src/core/stats.gd" id="2_stats"]

[sub_resource type="Resource" id="Stats_1"]
script = ExtResource("2_stats")
max_hp = 40
atk = 12
def = 10
mag = 2
res = 4
spd = 3
mov = 3
attack_range = 1

[resource]
script = ExtResource("1_unit")
id = &"knight"
display_name = "Knight"
stats = SubResource("Stats_1")
attack_damage_type = &"physical"
attack_power = 100
resistances = Dictionary[StringName, float]({
&"lightning": 1.5
})
```

## Enemies: `EnemyData` (`data/enemies/*.tres`)

Every hero field above, plus:

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `ai_profile` | StringName | how `EnemyAI` plays it | `melee` (needs `attack_range` 1) or `ranged` (needs `attack_range` above 1) |
| `gold_reward` | int | gold the party gets when it is defeated | 0 or more |
| `xp_reward` | int | [PLACEHOLDER] XP shown on the victory screen (no levelling yet) | 0 or more |

The file uses `script_class="EnemyData"` and points at `res://src/core/enemy_data.gd`. Example extra lines:

```
ai_profile = &"melee"
gold_reward = 5
xp_reward = 10
```

Which enemies appear together (an enemy group on the map, a dungeon encounter) is part of the map and dungeon
formats, not of this file.

## Cards: `CardData` (`data/cards/*.tres`)

One card has exactly one effect [PLACEHOLDER]. The effect fields below (everything but `cost`) live in the
shared base class `EffectData`, which unit abilities use too (see "Abilities" below).

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | unique id | not empty |
| `display_name` | String | card title | not empty |
| `description` | String | rules text shown on the card | |
| `cost` | int | energy to play | 0 or more |
| `effect` | StringName | what it does | `modify_stat`, `heal`, `damage` or `draw` |
| `target` | StringName | who it affects | depends on effect, table below |
| `amount` | int | X | depends on effect, table below |
| `stat` | StringName | stat changed | `modify_stat` only; one of the `Stats` field names |
| `duration_rounds` | int | how many rounds it lasts, counting the round it is played in (1 = until this round ends) | `modify_stat` only; at least 1 |
| `damage_type` | StringName | damage type | `damage` only; one of the damage types |
| `allowed_arenas` | Array[StringName] | where it can be played | not empty, each `overworld` or `dungeon`, no repeats; default both |

| Effect | Allowed targets | `amount` |
|---|---|---|
| `modify_stat` | `ally`, `enemy`, `all_allies`, `all_enemies` | change to the stat, not 0 (negative = debuff) |
| `heal` | `ally`, `all_allies` | HP restored, at least 1 |
| `damage` | `enemy`, `all_enemies` | damage dealt, at least 1: each target takes round(X * its resistance), at least `min_damage`; no roll, DEF or RES |
| `draw` | `none` | cards drawn, at least 1 |

The six starter effects from ROADMAP section 2 in this format:

| Starter effect | effect | target | amount | other fields |
|---|---|---|---|---|
| +X ATK to an ally for N rounds | `modify_stat` | `ally` | X | `stat = &"atk"`, `duration_rounds = N` |
| -X DEF to an enemy for N rounds | `modify_stat` | `enemy` | -X | `stat = &"def"`, `duration_rounds = N` |
| Heal ally X | `heal` | `ally` | X | |
| Deal X fire damage to enemy | `damage` | `enemy` | X | `damage_type = &"fire"` |
| +1 MOV to all allies this round | `modify_stat` | `all_allies` | 1 | `stat = &"mov"`, `duration_rounds = 1` |
| Draw 2 cards | `draw` | `none` | 2 | |

Example:

```
[gd_resource type="Resource" script_class="CardData" format=3]

[ext_resource type="Script" path="res://src/core/card_data.gd" id="1_card"]

[resource]
script = ExtResource("1_card")
id = &"rally"
display_name = "Rally"
description = "+1 MOV to all allies this round. Overworld only."
cost = 2
effect = &"modify_stat"
target = &"all_allies"
amount = 1
stat = &"mov"
duration_rounds = 1
allowed_arenas = Array[StringName]([&"overworld"])
```

What each effect does in battle is `CardEffects` (`src/core/card_effects.gd`). `ally` and `enemy` mean one living
unit chosen by the player; a `modify_stat` effect is a status of kind `<stat>_up` or `<stat>_down`, so playing the
same buff again refreshes it instead of stacking. A card blocked in the battle's arena is rejected with
`arena_blocked`.

## Abilities: `AbilityData` (`data/abilities/*.tres`)

A unit ability is an action a unit takes on its turn instead of attacking (it ends the turn). It uses exactly
the effect fields of a card (`id`, `display_name`, `description`, `effect`, `target`, `amount`, `stat`,
`duration_rounds`, `damage_type`, `allowed_arenas`) with the same rules, plus:

- no `cost` (abilities are free [PLACEHOLDER]);
- `effect = draw` is not allowed (only the party's cards draw cards);
- `ally` / `enemy` are seen from the user's side, so an enemy can use the same ability against the heroes;
- no range: an ability reaches any unit on the grid [PLACEHOLDER].

The file uses `script_class="AbilityData"` and points at `res://src/core/ability_data.gd`. A unit lists the
abilities it knows in its own file as `abilities` (heroes and enemies alike), an array of ability resources:

```
[ext_resource type="Script" path="res://src/core/ability_data.gd" id="1_ability"]

[resource]
script = ExtResource("1_ability")
id = &"war_chant"
display_name = "War Chant"
description = "+2 ATK to all allies this round. Overworld only."
effect = &"modify_stat"
target = &"all_allies"
amount = 2
stat = &"atk"
duration_rounds = 1
allowed_arenas = Array[StringName]([&"overworld"])
```

and in the unit file: `abilities = Array[ExtResource("<AbilityData script>")]([ExtResource("<ability file>")])`
(easiest through the Godot Inspector). `UnitData.validate()` checks every listed ability and rejects repeats.

## Rules: `RulesConfig` (`data/rules/default_rules.tres`)

One file with every number from ROADMAP section 2. Field names and meanings are documented in
`src/core/rules_config.gd`. Terrain costs list only passable terrain; terrain not listed (water, mountain) is
impassable. All fields default to 0 in code on purpose, so a missing number fails `validate()` instead of
silently becoming a rule.

## Test fixtures

`tests/fixtures/data/` holds small example files in these formats, including deliberately broken ones in
`bad_cards/`, used by `tests/unit/test_data_format.gd`. They are not game content.

## Overworld maps: `data/maps/*.json`

Read by `OverworldMapData`. A bad file never crashes: it is rejected with a list of errors.

```
{"id": "overworld_01", "width": 40, "height": 40,
 "legend": {"g": "grass", "f": "forest", "s": "swamp", "w": "water", "m": "mountain"},
 "party_start": [5, 34],
 "rows": ["mmm...", ...],            // `height` strings of `width` letters; row y, column x = tile (x, y)
 "objects": [{"type": "resource_pile", "tile": [8, 33], "resource": "gold", "amount": 200}, ...]}
```

Object fields are the ones `OverworldState.add_object` checks: `resource_pile` (`resource`, `amount`),
`enemy_group` (`enemies`: enemy ids), `dungeon_entrance` (`dungeon_id`), `card_pickup` (`card_id`), `town` (none).

## Dungeons: `data/dungeons/*.json`

Read by `DungeonData` (`src/core/dungeon_data.gd`). One file per dungeon; the file name is the `id`, and an
overworld `dungeon_entrance` object names it in its `dungeon_id`. The layout is read-only and never saved.

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | String | dungeon id | same as the file name |
| `display_name` | String | shown in the dungeon HUD and "Left ..." on the overworld | not empty |
| `cell_size` | number | metres per map cell | above 0 |
| `wall_height` | number | metres | above 0 |
| `start_facing` | String | where the player looks on entering | `north`, `east`, `south` or `west` |
| `rooms` | list of `{"name", "rect": [x, y, width, height]}` | named areas (HUD shows the one the player is in; later tasks place encounters in them) | at least one; inside the border walls; each has floor; no overlaps |
| `rows` | list of strings | the map: row y, column x = cell (x, y); +x east, +y south | all the same length, at least 3x3 |
| `encounters` | list of `{"id", "cell": [x, y], "enemies": [enemy ids], "radius"}` (optional) | enemies standing in the dungeon (M6-T2). Walking within `radius` metres of the cell centre plays the transition and opens a battle (arena `dungeon`, 6x5 grid) with those enemies; a won encounter is gone until the party leaves the dungeon [PLACEHOLDER] | ids unique and not empty; cell is floor, not the start or an exit; at least one id from `enemies/`; radius above 0 and below 1.5 cells; the zone must stay 1 m clear of the start |

Letters: `#` wall, `.` floor, `S` start (floor, exactly one), `X` exit (floor, at least one; stepping on it
returns the party to the overworld entrance). The outer border must be all wall, every floor cell must be
reachable from the start, and the start and each exit must be inside a room. Cell (x, y) covers world
x from `x * cell_size` to `(x + 1) * cell_size` (and z the same with y); the floor is at height 0.

