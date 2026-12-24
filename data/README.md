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
| `units/` | unit type: creature, champion or the commander (phase 2) | `UnitTypeData` (format: M9-T1, see below) | M9-T5 |

Phase 2 (ROADMAP 4b, M9 to M14) adds `units/` and extends `cards/`, `abilities/`, `rules/` and `maps/`; see
"Phase 2 formats" at the end. `heroes/` and `enemies/` stay for the v1 battle until M14-T1 removes them.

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
| `portrait` | String | PNG shown in the UI (M11-T7) | a missing one shows the generic portrait |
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
`enemy_group` (`enemies`: enemy ids for the v1 battle; optional `army`: `{unit id: count}`, the size of the group in the v2 battle), `dungeon_entrance` (`dungeon_id`), `card_pickup` (`card_id`), `town` (none).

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
| `encounters` | list of `{"id", "cell": [x, y], "enemies": [enemy ids], "radius"}`, plus optional `army` `{unit id: count}` for the v2 battle (optional) | enemies standing in the dungeon (M6-T2). Walking within `radius` metres of the cell centre plays the transition and opens a battle (arena `dungeon`, 6x5 grid) with those enemies; a won encounter is gone until the party leaves the dungeon [PLACEHOLDER] | ids unique and not empty; cell is floor, not the start or an exit; at least one id from `enemies/`; radius above 0 and below 1.5 cells; the zone must stay 1 m clear of the start |

Letters: `#` wall, `.` floor, `S` start (floor, exactly one), `X` exit (floor, at least one; stepping on it
returns the party to the overworld entrance). The outer border must be all wall, every floor cell must be
reachable from the start, and the start and each exit must be inside a room. Cell (x, y) covers world
x from `x * cell_size` to `(x + 1) * cell_size` (and z the same with y); the floor is at height 0.


## Phase 2 formats (M9 to M14)

Written in M9-T1. Each later task fills in or extends the format it is named for, keeps this section current,
and adds every new id to `src/core/ids.gd` first. Old files keep loading exactly as before until M14-T1, so
the v1 game runs while phase 2 is built (see `docs/architecture.md` section 6).

### Unit types: `UnitTypeData` (`data/units/*.tres`)

One file per creature type, per champion and one for the commander (`commander.tres`). Replaces `heroes/` and
`enemies/` for the v2 battle. Numbers are for **one** creature (ROADMAP 4b.4.1, 4b.4.13, 4b.5).

| Field | Type | Meaning | Rule (checked by `validate()`, M9-T2) |
|---|---|---|---|
| `id` | StringName | unique id, file name | not empty |
| `display_name` | String | shown in the UI | not empty |
| `kind` | StringName | `creature`, `champion` or `commander` (`Ids.UNIT_KINDS`) | listed |
| `hp` | int | HP of one creature | at least 1 |
| `atk` / `def` | int | attack / defense skill | 0 or more |
| `dmg_min` / `dmg_max` | int | damage of one creature's attack | `1 <= dmg_min <= dmg_max` |
| `ini` | int | initiative | at least 1 |
| `mov` | int | tiles per turn | 0 or more |
| `attack_range` | int | 1 = melee, above 1 = ranged (full damage up to it) | at least 1 |
| `shots` | int | ranged attacks per battle | at least 1 when ranged, 0 when melee |
| `size` | int | footprint 1x1, 2x2 or 3x3 | 1, 2 or 3 |
| `damage_type` | StringName | damage type of the attack | one of the damage types |
| `mag` | int | champions: replaces SP for their slotted cards | 0 or more; 0 unless champion |
| `traits` | Array[StringName] | `flying`, `multi_strike`, `no_retaliation`, `split` (`Ids.TRAITS`) | listed, no repeats |
| `resistances` | Dictionary[StringName, float] | as for heroes | as for heroes |
| `abilities` | Array[AbilityData] | lesser spells ("Abilities in the v2 battle" below) | as for heroes |
| `ai_profile` | StringName | a label only: `BattleAI` (M10-T6) goes by the shots a stack has left | empty or one of the AI profiles |
| `tier` | int | 1..5, for recruiting and level-up offers | 1 to 5 |
| `gold_cost` | int | gold per creature at the base | 0 or more; above 0 for creatures |
| `weekly_growth` | int | creatures added to the base every 7 days | 0 or more |
| `portrait` | String | PNG shown in the UI (M11-T7) | a missing one shows the generic portrait |

Portraits (M11-T7) are 256x256 PNGs in `art/portraits/`, named after the id, and always read through
`Portraits.load_for(definition.portrait)`, which falls back to `generic.png`. The placeholders come from
`python3 tools/make_portraits.py` (needs Pillow). It never overwrites a file that exists, so real art can
replace any PNG; `--force` redraws them all. A new unit file needs a `portrait` line and a run of the script.

`split` (the Wolf) is a passive: the first time the stack loses HP and survives, it becomes two stacks with
`split_share` (0.66) of its creatures each, rounded, so 10 become 7 and 7. It needs `split_min_count` (2) creatures and
a free tile touching it, otherwise it can still split on a later hit; neither half splits again. The new stack has the
same buffs, debuffs and place in the turn order. After the battle the halves count as one stack again, at most the
number it started with: extra creatures are never kept and give no extra gold or XP. All [PLACEHOLDER].

Champions have count 1 and are never recruited (`gold_cost` 0, `weekly_growth` 0). The commander file holds the
level-1 stat block (4b.4.5); its per-level gains are rules numbers. Goblin, Skeleton, Wolf and Cultist get unit
files too (M9-T5); the v1 `enemies/` files stay for the v1 battle.

Roster written in M9-T5 (21 files, loaded into `Content.units` from `data/units`): the 10 creatures of ROADMAP 4b.5,
the 6 champions of 4b.4.13, the 4 converted enemies and `commander.tres`. Values the roadmap tables do not give are
`[PLACEHOLDER]`: weekly growth, resistances (copied from the v1 hero or enemy each unit comes from; the Dragon resists
fire) and the converted enemies' stat blocks (tier 1, size 1). The converted enemies have `weekly_growth` 0: they are
never sold at the base. Five creatures have a lesser ability of their own (M10-T5); champions list their v1 abilities.
`tests/unit/test_unit_roster.gd` repeats every number, so a change here must change that table too.

Starter army (`RulesConfig`, M9-T5): `starter_army` (Dictionary creature id -> count, 1 to `army_max_stacks`
entries, each count at least 1) and `starter_champions` (champion ids, no repeats, not empty). `Content.load_default()`
also checks that each `starter_army` id is a creature and each `starter_champions` id a champion in `data/units`.

### Cards and abilities (M10-T4, M10-T5, M10-T8)

`EffectData` gains these fields without changing what the v1 fields mean. The v2 battle (`BattleCards`) reads
them, the v1 battle ignores them; each defaults to 0 = not used.

| Field | Meaning | Rule | Task |
|---|---|---|---|
| `tier` (cards) | for level-up offers and army power | 1 to 3, default 1 | M10-T4 (done) |
| `battle_amount` | X in the v2 battle, for a card whose v1 `amount` must stay until M14-T1 (Battle Cry: 3 in v1, 4 in v2). 0 = `amount` | same sign as `amount` | M10-T4 (done) |
| `per_sp` | added to X per point of SP (or a champion's MAG) | `damage` and `heal` only, 0 or more | M10-T4 (done) |
| `duration_turns` | duration in the affected stack's own turns. 0 = `duration_rounds` | `modify_stat` needs one of the two; `modify_initiative` and `damage_pct` need `duration_turns` | M10-T4 (done) |
| `area_size` | side of the square, for target `area` (3 = 3x3) | odd; only with target `area` | M10-T4 (done) |
| `chain_count`, `chain_percent` | after the chosen enemy, the damage jumps to this many other enemies, nearest first, for this share of it (Chain Lightning: 2 and 50) | `damage` to `enemy` only; both or neither | M10-T4 (done) |
| `rarity` (cards) | how often level-up offers show the card: `common`, `uncommon` or `rare` (weights in `offer_rarity_weights`); values are [PLACEHOLDER] | `Ids.RARITIES`, default `common` | M12-T1 (done) |
| `uses_per_battle` (abilities) | times one stack can use it in one battle | at least 1, default 1 | M10-T5 (done) |
| `per_creature` (abilities) | X per living creature; 0 = a champion's ability | 0 or more; needs an `amount` | M10-T5 (done) |

New effects and the target `area` (`Ids.BATTLE_CARD_EFFECTS`, `Ids.BATTLE_CARD_TARGETS`; X = `battle_amount` or `amount`):

| Effect | Allowed targets | In the v2 battle |
|---|---|---|
| `modify_stat` | `ally`, `enemy`, `all_allies`, `all_enemies` | +X to `stat`: `atk`, `def`, `mov`, `attack_range`, `ini` (a v1-only stat such as `mag` is refused) |
| `modify_initiative` | same four | +X INI; the timeline rescales the wait at once |
| `damage_pct` | same four | attacks and retaliations deal X% more (negative: less, above -100) |
| `act_now` | `ally` | the unit acts next; no `amount` |
| `delay` | `enemy` | the unit waits one full interval longer; no `amount`. Refused for a unit already delayed until it has taken a turn [PLACEHOLDER] |
| `damage` | `enemy`, `all_enemies`, `area` | round((X + `per_sp` x SP) x resistance), at least `min_damage` |
| `heal` | `ally`, `all_allies` | X + `per_sp` x SP HP, brings back creatures lost in this battle |
| `draw` | `none` | the commander's next hand has X more cards (v1: X cards at once) |

`area` hits every stack, friends too, whose footprint touches the square centred on the chosen tile. A status is still
of kind `<stat>_up` or `<stat>_down`, so two different buffs of the same stat do not add up: the later one replaces
the values [PLACEHOLDER]. A card that needs any of the new things (`EffectData.works_in_v1()` is false) is refused in a
v1 battle.

#### Abilities in the v2 battle (M10-T5, ROADMAP 4b.4.7)

An ability is a lesser version of a card. Its file repeats that card's numbers (`amount`, `per_sp`), so
`X + per_sp x ability_sp_cap` is the card at SP 5, and that is the cap. When a unit uses it:

- a stack ability (`per_creature` above 0) has X = `per_creature` x living creatures, up to the cap. The sign comes from
  `amount`, so Static is -1 INI per Storm Shaman down to -4. `per_sp` only sets the cap;
- a champion's ability (`per_creature` 0) has X = `amount + per_sp x MAG`, MAG counting up to `ability_sp_cap`.

It is the unit's action, needs no energy, and each stack has its own `uses_per_battle`, full again in the next battle.
Numbers below are [PLACEHOLDER]; `tests/unit/test_abilities_v2.gd` checks them.

| File | Used by | Lesser | X | Cap | Uses |
|---|---|---|---|---|---|
| `shield_wall_lesser` | Swordsman | Iron Hide | +1 DEF per creature to one ally, 2 turns | +4 | 1 |
| `prayer_lesser` | Acolyte | Mend | heal 2 per creature | 40 | 2 |
| `ember` | Battle Mage | Fire Bolt | 2 fire per creature | 30 | 2 |
| `static` | Storm Shaman | Slow | -1 INI per creature to one enemy, 2 turns | -4 | 2 |
| `fire_breath` | Dragon | Firestorm | 15 fire per creature in a 3x3 square, friends and the Dragon itself too | 23 | 2 |
| `shield_wall` | Knight | | +3 DEF to all allies, 2 turns | | 1 |
| `volley` | Archer | Rain of Arrows | 5 + 2 x MAG = 7 to all enemies | 15 | 2 |
| `prayer` | Cleric | Mend | heal 8 + 5 x MAG = 23 | 33 | 2 |
| `call_lightning` | Shaman | Chain Lightning | 10 + 4 x MAG = 22 to one enemy | 30 | 2 |

The champion files are shared with the v1 heroes, whose battle still uses `amount` alone; the `description` texts of
those four are the v1 ones until M14-T1.

#### Champion cards (M10-T9, ROADMAP 4b.4.13)

Any card can go in a champion's slot (`champion_card_slots`, 2 each); it is then not in the commander's deck. The champion
plays it as its action, without paying `cost`, with its `mag` in place of SP (no cap, unlike an ability), once per cycle.
A draw card makes the commander's next hand bigger, so it is refused once the commander is down [PLACEHOLDER].

### Rules: new `RulesConfig` groups

Every phase 2 number is a new field in `RulesConfig`, defaulting to 0 so a missing number fails `validate()`.
The v1 fields keep their values (for example `combat_grid_overworld` stays 10x8 for the v1 battle; the v2 grid
has its own field). Planned fields, by the task that adds them:

| Task | Fields (ROADMAP section) |
|---|---|
| M9-T2 | `army_max_stacks` (7) |
| M9-T3 | `stack_atk_weight` (0.05), `stack_mod_min` (0.3), `stack_mod_max` (3.0), `long_range_multiplier` (0.5), `shooter_adjacent_multiplier` (0.5); crit reuses `crit_chance` / `crit_multiplier` (4b.4.2) |
| M9-T4 | `power_scale` (10), `power_atk_weight` (0.05), `power_def_weight` (0.05), `power_ini_divisor` (10), `power_ranged_factor` (1.4), `power_trait_factors` (flying 1.2, multi_strike 1.3, split 1.2), `power_ability_weight` (0.1), `power_champion_slot_weight` (0.1), `hero_bonus_sp_kn_weight` (0.03), `hero_bonus_level_weight` (0.02), `hero_bonus_tier_weight` (0.05), `threat_weak_below` / `threat_even_below` / `threat_strong_below` (0.5 / 0.9 / 1.3) (4b.4.8) |
| M9-T5 | `starter_army` (type id -> count), `starter_champions` (4b.5) |
| M10-T1 | `battle_grid_overworld` (16x13), `battle_grid_dungeon` (10x8) |
| M10-T2 | `timeline_scale` (1000) |
| M10-T3 (done) | `deploy_slots_overworld` (5), `deploy_slots_dungeon` (3), `deploy_columns` (3), `max_dungeon_unit_size` (2), `starter_commander` (`commander`), `commander_start_spell_power` (2), `commander_start_knowledge` (2), `commander_hp_per_level` (20), `energy_base` (3), `energy_per_knowledge` (2), `battle_gold_fraction` (0.15: gold for a victory as a share of the beaten creatures' `gold_cost`) |
| M10-T4 (done) | `cycle_cap_time` (250), for champion cards. The commander's turn (changed 2026-12-24): `commander_cards_per_turn` (1), `commander_start_hand_size` (2), `hand_size_level_step` (2: one more card on levels 2, 4, 6, ...) (4b.4.4). `hand_size` and `energy_per_round` are v1 only |
| M10-T5 (done) | `ability_sp_cap` (5) |
| M10-T7 (done) | `auto_win_exponent` (2), `auto_loss_scale` (0.5), `auto_loss_exponent` (1.5), `auto_loss_min` (0.02), `auto_loss_max` (0.9, must stay below 1 so the winner has somebody left) (4b.4.9) |
| M10-T9 (done) | `champion_card_slots` (2): cards one champion can hold (4b.4.13) |
| Wolf split (done) | `split_share` (0.66), `split_min_count` (2): trait `split`, see "Unit types" |
| M12-T1 (done) | `xp_power_divisor` (10), `xp_level_base` (100: XP from level L to L + 1 = this x L x (L + 1) / 2), `spell_power_per_odd_level` (1), `knowledge_per_even_level` (1), `offer_card_count` (3), `offer_tier_step` (3), `offer_rarity_weights` (common 60, uncommon 30, rare 10); HP per level is `commander_hp_per_level` (4b.4.11) |
| M12-T3 (done) | `growth_interval_days` (7): the base's stock grows on day 8, 15, 22, ... (4b.4.12) |
| M13-T1 (done) | `move_costs` (terrain -> float per unit: road 0.5, grass 1, forest 2, swamp 3), `nav_cells_per_unit` (2), `object_radius` (0.6), `enemy_zone_radius` (1.5), `stamina_base` (20), `stamina_horse` (10), `stamina_per_mov` (2), `stamina_mov_pivot` (4), `stamina_mov_clamp` (2); v1 `terrain_costs` gains `road` = 1 so v1 tile movement still loads the map. `food_per_stack_per_day` moves to M14-T1 (4b.4.10) |

### Overworld maps v2 (M13-T1)

Same file, still `rows` of terrain letters (a road letter is added). Each object may add `"pos": [x, y]` (floats,
world units; tile (x, y) covers x..x+1, y..y+1) and the map may add `"party_start_pos"`. When `pos` is missing it is
the centre of `tile`, so v1 map files and their tests keep working until M14-T1. `pos` must lie inside
`tile` and `party_start_pos` inside `party_start` (so v1 tile logic and v2 points agree). Legend letter `r`
is `road` in `overworld_01.json`. Saves store `party_pos` and each object's `pos` the same way, and stamina
as a number (an int when whole).
