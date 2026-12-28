# Data files

All game content and rule numbers live here, never in code (`CLAUDE.md`: numbers live in data).
Definitions and rules are Godot text resources (`.tres`) backed by a class in `src/core/`, so they can be edited in
the Godot Inspector or by hand, and are checked by that class's `validate()` when they load. Maps and dungeons are JSON.

| Folder | One file per | Class |
|---|---|---|
| `rules/default_rules.tres` | (single file) | `RulesConfig` |
| `units/` | unit type: creature, champion or the commander | `UnitTypeData` |
| `classes/` | hero class | `HeroClassData` |
| `cards/` | card type | `CardData` |
| `abilities/` | unit ability | `AbilityData` |
| `gear/` | piece of equipment | `GearData` |
| `encounters/` | encounter on the road | `EncounterData` |
| `formations/` | ready-made formation of the army | `FormationData` |
| `story/` | story moment | `StoryBeatData` |
| `passives/` | permanent passive | `PassiveData` |
| `traits/` | special trait of a unit | `TraitData` |
| `skills/` | skill of the commander's hidden trees, or a combo | `SkillData` |
| `visuals/` | look of a unit, map object, projectile, card or ability | see "Visuals" |
| `audio/<group>/` | sound, music track or background noise | `SoundLook`, see "Audio" |
| `maps/` | overworld map (`.json`) | `OverworldMapData` |
| `dungeons/` | dungeon layout (`.json`) | `DungeonData` |

Everything marked `[PLACEHOLDER]` in the roadmap (names and numbers) is temporary.

## General rules

- **File name** = the `id` (for example `units/knight.tres` has `id = &"knight"`). Ids are lowercase `snake_case`,
  unique within their folder, and never change once saves exist (saves refer to definitions by id).
- **Ids** written as `&"..."` must be one of the values listed in `src/core/ids.gd` (stats, damage types, traits,
  arenas, AI profiles, card effects and targets). A new damage type or effect is added there first.
- **Omitted fields take the class default.** Godot leaves out any field equal to its default when it saves,
  so a hand-written file may leave them out too. Defaults are `0`, empty, or as noted below.
- **Loading never crashes on bad data.** `DataCatalog` skips a file that fails to load, has the wrong class, fails
  `validate()`, or repeats an id, and lists why in `errors`. `Content.load_default()` collects every error;
  the game should show them at startup.
- Files are read only through `ResourceLoader`, so they keep working in exported builds.

## Unit types: `UnitTypeData` (`data/units/*.tres`)

One file per creature type, per champion and per class of the commander (`commander.tres` is the Knight, `commander_wizard.tres` and so on the others; the player picks one for a new game). Numbers are for **one**
creature (ROADMAP 4b.4.1, 4b.4.13, 4b.5).

| Field | Type | Meaning | Rule (checked by `validate()`) |
|---|---|---|---|
| `id` | StringName | unique id, file name | not empty |
| `display_name` | String | shown in the UI | not empty |
| `kind` | StringName | `creature`, `champion`, `commander` or `enemy_commander` (`Ids.UNIT_KINDS`) | listed |
| `hp` | int | HP of one creature | at least 1 |
| `atk` | float | attack: the damage of one creature. A stack does count x attack, then buffs, then the resistance of its target | above 0, one decimal at most |
| `ini` | int | initiative | at least 1 |
| `mov` | int | Speed: tiles per move; the commander's also sets the stamina per day on the map | 0 or more |
| `stealth` | int | how well it hides outside battle, for the stealth of the army (4j.1) | 0 to 100 |
| `attack_range` | int | how many tiles away it can attack, never further: 1 = melee, above 1 = ranged | at least 1 |
| `shots` | int | ranged attacks per battle | at least 1 when ranged, 0 when melee |
| `size` | int | footprint: 1 tile, 3 tiles in a triangle or 7 tiles (one and its 6 neighbours) | 1, 2 or 3 |
| `damage_type` | StringName | physical type of the attack | `piercing`, `slash` or `blunt` |
| `element` | StringName | extra damage the unit deals by nature: `element_share` (rules, 25%) of the hit, with its own weakness or resistance | `cold`, `earth`, `fire`, `energy` or empty |
| `mag` | int | champions: the power of their abilities; enemy commanders: the power of their spells; commanders: Ability Power they start with on top of the rules | 0 or more; 0 for creatures |
| `traits` | Array[StringName] | `flying`, `multi_strike`, `split` (`Ids.TRAITS`) | listed, no repeats |
| `hero_classes` | Array[HeroClassData] | see "Hero classes" | a champion or a commander at most 1 (a test checks each has one); enemy commanders any; creatures none |
| `class_ranks` | Array[int] | enemy commanders: the rank in each of `hero_classes` | 1 to 5, one per class |
| `special` | TraitData | the special trait, see "Special traits" below | valid; every unit has one (a test checks it) |
| `resistances` | Dictionary[StringName, int] | percent of the damage of each type that is kept out: 50 = half, 100 or more = immune, below 0 = weak | keys are damage types; types not listed are 0 |
| `abilities` | Array[AbilityData] | lesser spells (see "Abilities" below) | each valid, no repeats |
| `ai_profile` | StringName | a label only: `BattleAI` goes by the shots a stack has left | empty or one of the AI profiles |
| `tier` | int | 1..5, how strong this kind of creature is. Not the tier a stack gets in the barracks (`unit_tier_*` in the rules) | 1 to 5 |
| `power_factor` | float | the power of the unit is multiplied by this: what it is worth in battle beyond its stats, measured with `tools/measure_power.gd` and `tools/fit_power.py` | above 0, default 1 |
| `barracks_level` | int | level of the barracks that sells it, for creatures with `weekly_growth` | 1 or more, default 1 |
| `gold_cost` | int | what one creature is worth: a victory pays `battle_gold_fraction` of it, a recruit costs `recruit_price_share` of it | 0 or more; above 0 for creatures |
| `weekly_growth` | int | creatures added to the base every 7 days | 0 or more |
| `portrait` | String | PNG shown in the UI | a missing one shows the generic portrait |

Example:

```
[gd_resource type="Resource" script_class="UnitTypeData" format=3]

[ext_resource type="Script" path="res://src/core/unit_type_data.gd" id="1_unit"]
[ext_resource type="Script" path="res://src/core/ability_data.gd" id="2_ability"]
[ext_resource type="Resource" path="res://data/abilities/shield_wall.tres" id="3_shield_wall"]

[resource]
script = ExtResource("1_unit")
id = &"knight"
display_name = "Knight"
kind = &"champion"
hp = 110
atk = 16.0
ini = 8
mov = 4
mag = 1
resistances = Dictionary[StringName, int]({
&"piercing": 30,
&"energy": -50
})
abilities = Array[ExtResource("2_ability")]([ExtResource("3_shield_wall")])
portrait = "res://art/portraits/knight.png"
```

Portraits are 256x256 PNGs in `art/portraits/`, named after the id, and always read through
`Portraits.load_for(definition.portrait)`, which falls back to `generic.png`. The placeholders come from
`python3 tools/make_portraits.py` (needs Pillow), drawn at 32x32 and enlarged. It never overwrites a file that exists, so real art can
replace any PNG; `--force` redraws them all. A new unit file needs a `portrait` line and a run of the script.

`split` (the Wolf) is a passive: the first time the stack loses HP and survives, it becomes two stacks with
`split_share` (0.66) of its creatures each, rounded, so 10 become 7 and 7. It needs `split_min_count` (2) creatures and
a free tile touching it, otherwise it can still split on a later hit; neither half splits again. The new stack has the
same buffs, debuffs and place in the turn order. After the battle the halves count as one stack again, at most the
number it started with: extra creatures are never kept and give no extra gold or XP. All [PLACEHOLDER].

Champions have count 1 and are never recruited (`gold_cost` 0, `weekly_growth` 0). The commander file holds the
level-1 stat block (4b.4.5); its per-level gains are rules numbers.

The roster is the 10 creatures of ROADMAP 4b.5, the 6 champions of 4b.4.13, the Goblin, Skeleton, Wolf and Cultist
that guard the map, and `commander.tres`. Values the roadmap tables do not give are `[PLACEHOLDER]`: weekly growth,
resistances and the stat blocks of those four (tier 1, size 1). The four have `weekly_growth` 0: they are never
sold at the base. `tests/unit/test_unit_roster.gd` repeats every number, so a change here must change that table too.

Starter army (`RulesConfig`): `starter_army` (Dictionary creature id -> count, 1 to `army_max_stacks`
entries, each count at least 1) and `starter_champions` (champion ids, no repeats, not empty);
`Content.load_default()`
also checks that each `starter_army` id is a creature and each `starter_champions` id a champion in `data/units`,
and that every starter card exists.

### Enemy commanders (M29-T1, ROADMAP 4k)

A unit of kind `enemy_commander` leads an enemy army: put it in the `army` of a map object or a dungeon encounter with a
count of 1. It has two actions a turn (one with a ranged attack), casts one spell a turn and stays behind its army while that lives (`BattleAI`).

- `abilities` are its spells, 1 to 3. `uses_per_battle` is how often it casts each one. `per_creature` stays 0: the size is
  `amount + per_sp x mag`, without the `ability_sp_cap` of champions. `{amount}` in the description is filled in with that.
- `special` and `passives` are its passives, 1 to 3 together, all of them `TraitData`. An aura with `radius = 99` reaches the
  whole field. Only auras may be there twice with the same effect.
- `gold_cost` is what beating it is worth (gold from victories); `weekly_growth` is 0.
- The spells are named after the cards they repeat, so they share their id and their `SpellLook`.

| File | Leads | Spells (casts) | Passives |
|---|---|---|---|
| `goblin_chief` | G1 | Weaken (2), Battle Hymn (1) | Cruel Laughter |
| `bone_caller` | Old Crypt, `dungeon_02` | Greater Mend (2), Dread (1) | Grave Chill, Dark Mending |
| `red_captain` | G2, L1, `burnt_town` | Rain of Arrows (2), Draconic Scales (1) | Drilled Ranks, Ever Watchful |
| `storm_caller` | G3, `sunken_town` | Draconic Lightning (2), Slow (2) | Leaden Sky, Storm Skin |
| `red_magister` | `hollow_tower` | Fire Bolt (2), Sunder (2), Dread (1) | Burning Zeal, Spreading Fire |
| `griffin_marshal` | L2 | Forced March (1), Battle Hymn (1), Rain of Arrows (2) | Eyes Above, Running Start |
| `castle_lord` | Veyra | Fire Bolt (2), Dread (1), Draconic Scales (1) | Red Command, Walls of Veyra, Ever Watchful |
| `captain_harl` (miniboss) | `old_captain` | Battle Oath (1), Poisoned Blade (2) | Lantern Drill, Blood Price |
| `general_varga` (miniboss) | L3 | Battle Oath (1), Splitting Arrow (2) | Iron Discipline, Eyes Above, Running Start |
| `chancellor_merrin` (miniboss) | L4 | Arcane Bolt (2), Draconic Fire (1), Lasting Light (2) | Keeper of the Keys, Dark Mending |

### Hero classes: `HeroClassData` (`data/classes/*.tres`)

ROADMAP 4l. Champions climb the ranks of their class with XP (`HeroRanks`); a miniboss has several classes at the fixed `class_ranks` of its unit
file. That file holds its stats and spells **without** the classes: `Content` adds them when it loads (`HeroClassData.raise`).

| Field | Meaning |
|---|---|
| `rank_names` | five names, lowest first |
| `rank_xp` | XP of the hero at which each rank begins, from 0 |
| `rank_bonuses` | what each rank gives **in total**: `hp_pct`, `atk_pct` (percent) and `resist` (physical resistance), `ini`, `mov`, `mag` (points); the first is empty |
| `power`, `ultimate` | abilities learned at rank 3 and rank 5, with `is_class_power = true` |

A class power is used by both sides, so its text says "foe" and "the user's side". `{amount}` is filled in, with the whole MAG (no `ability_sp_cap`).
A miniboss may have 3 spells in all, its classes' powers included.

## Cards: `CardData` (`data/cards/*.tres`)

One card has exactly one effect [PLACEHOLDER]. Every field except `cost`, `tier`, `rarity` and `is_obtainable` lives in the
shared base class `EffectData`, which unit abilities use too (see "Abilities" below).

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | unique id | not empty |
| `display_name` | String | card title | not empty |
| `description` | String | rules text shown on the card | |
| `cost` | int | mana to play | 0 or more |
| `tier` | int | for level-up offers and army power | 1 to 3, default 1 |
| `tree` | StringName | skill tree that opens the card (a learned skill of it with `opens_tier` at the card's tier or above) and makes it `card_strength_per_skill`% stronger per skill; empty = always usable. The player sees it as `SkillData.KIND_NAMES`: "tier 2 attack ability" | `SkillData.TREES` or empty |
| `rarity` | StringName | how often level-up offers show the card (weights in `offer_rarity_weights`) [PLACEHOLDER] | `common`, `uncommon` or `rare`; default `common` |
| `is_obtainable` | bool | false = never found by chance: the basic spells of the starting pool. Level-ups and loot follow it by themselves (`Content.obtainable_cards()`); maps and dungeon bosses must name obtainable cards | default true |
| `effect` | StringName | what it does | see the effects table |
| `target` | StringName | who it affects | depends on effect, table below |
| `amount` | int | X | depends on effect, table below |
| `per_sp` | int | added to X per point of SP (or a champion's MAG) | `damage` and `heal` only, 0 or more |
| `stat` | StringName | stat changed | `modify_stat` only: `atk`, `resist` (points of physical resistance, never percent), `mov`, `attack_range` or `ini` |
| `is_percent` | bool | `amount` is a percentage of the stat, base plus gear: 40 = x1.4, -40 = x0.6 | `modify_stat` only; `amount` above -100 |
| `duration_turns` | int | how many of the affected unit's own turns it lasts; 0 = the whole battle, as every card and ability of the game | `modify_stat`, `modify_initiative` and `damage_pct` |
| `damage_type` | StringName | damage type | `damage` only: `piercing`, `slash`, `blunt`, `cold`, `earth`, `fire` or `energy` |
| `area_size` | int | width in tiles, for target `area` (3 = the chosen tile and the 6 around it) | odd; only with target `area` |
| `chain_count`, `chain_percent` | int | after the chosen enemy, the damage jumps to this many other enemies, nearest first, for this share of it (Chain Lightning: 2 and 50) | `damage` to `enemy` only; both or neither |
| `allowed_arenas` | Array[StringName] | where it can be used | not empty, each `overworld` or `dungeon`, no repeats; default both |

| Effect | Allowed targets | What it does (`BattleCards`) |
|---|---|---|
| `modify_stat` | `ally`, `enemy`, `all_allies`, `all_enemies` | +X to `stat`, or +X% with `is_percent`; X not 0 (negative = debuff) |
| `modify_initiative` | same four | +X INI; the timeline rescales the wait at once |
| `damage_pct` | same four | attacks and retaliations deal X% more (negative: less, above -100) |
| `act_now` | `ally` | the unit acts next; no `amount` |
| `delay` | `enemy` | the unit waits one full interval longer; no `amount`. Refused for a unit already delayed until it has taken a turn [PLACEHOLDER] |
| `damage` | `enemy`, `all_enemies`, `area` | round((X + `per_sp` x SP) x resistance), at least `min_damage`; no roll and no ATK; 0 against an immune target |
| `heal` | `ally`, `all_allies` | X + `per_sp` x SP HP, brings back creatures lost in this battle |
| `draw` | `none` | the commander's next hand has X more cards |

`ally` and `enemy` mean one living unit chosen by the player. `area` hits every stack, friends too, whose footprint
touches the area around the chosen tile. A status is of kind `<stat>_up` or `<stat>_down`: playing the same buff
again refreshes it, and two different buffs of the same stat do not add up, the later one replaces the values
[PLACEHOLDER]. A card blocked in the battle's arena is rejected with `arena_blocked`.

Example:

```
[gd_resource type="Resource" script_class="CardData" format=3]

[ext_resource type="Script" path="res://src/core/card_data.gd" id="1_card"]

[resource]
script = ExtResource("1_card")
id = &"rally"
display_name = "Rally"
description = "Gives all allies a trait for this battle: +1 Speed. Overworld only."
cost = 2
rarity = &"uncommon"
effect = &"modify_stat"
target = &"all_allies"
amount = 1
stat = &"mov"
allowed_arenas = Array[StringName]([&"overworld"])
```

### Champion cards (M10-T9, ROADMAP 4b.4.13)

All cards belong to the commander. Heroes have abilities of their own, which take mana from the same pool.
A draw card makes the commander's next hand bigger, so it is refused once the commander is down [PLACEHOLDER].

## Abilities: `AbilityData` (`data/abilities/*.tres`)

A unit ability costs one action of a unit's turn (`actions_per_turn`), at most once a turn. It uses the effect
fields of a card with the same rules, plus:

- no `cost`, `tier`, `rarity` or `is_obtainable`; `mana_cost` is what one use costs a hero of the player (2 own ability, 3 class power, 5 ultimate) [PLACEHOLDER];
- `effect = draw` is not allowed (only the commander's cards draw cards);
- `ally` / `enemy` are seen from the user's side, so an enemy can use the same ability against the player;
- no range: an ability reaches any unit on the grid [PLACEHOLDER];
- `uses_per_battle`: times one stack can use it in one battle, at least 1, default 1;
- `per_creature`: X per living creature; 0 = a champion's ability. 0 or more; needs an `amount`.

The file uses `script_class="AbilityData"` and points at `res://src/core/ability_data.gd`. A unit lists the
abilities it knows in its own file as `abilities` (see the example under "Unit types").

An ability is a lesser version of a card. Its file repeats that card's numbers (`amount`, `per_sp`), so
`X + per_sp x ability_sp_cap` is the card at SP 5, and that is the cap. When a unit uses it:

- a stack ability (`per_creature` above 0) has X = `per_creature` x living creatures, up to the cap. The sign comes from
  `amount`, so Static is -1 INI per Storm Shaman down to -4. `per_sp` only sets the cap;
- a champion's ability (`per_creature` 0) has X = `amount + per_sp x MAG`, MAG counting up to `ability_sp_cap`.

It is the unit's action. Each stack has its own `uses_per_battle`, full again in the next battle; the player's heroes pay `mana_cost` instead, as often as there is mana.
Numbers below are [PLACEHOLDER]; `tests/unit/test_abilities_v2.gd` checks them.

| File | Used by | Lesser | X | Cap | Uses |
|---|---|---|---|---|---|
| `shield_wall_lesser` | Swordsman | Iron Hide | +1 physical resistance per creature to one ally, 2 turns | +15 | 1 |
| `prayer_lesser` | Acolyte | Mend | heal 2 per creature | 40 | 2 |
| `ember` | Battle Mage | Fire Bolt | 2 fire per creature | 30 | 2 |
| `static` | Storm Shaman | Slow | -1 INI per creature to one enemy, 2 turns | -4 | 2 |
| `fire_breath` | Dragon | Firestorm | 15 fire per creature on 7 tiles, friends and the Dragon itself too | 23 | 2 |
| `shield_wall` | Knight | | +15 physical resistance to all allies, 2 turns | | 1 |
| `volley` | Archer | Rain of Arrows | 5 + 2 x MAG = 7 to all enemies | 15 | 2 |
| `prayer` | Cleric | Mend | heal 8 + 5 x MAG = 23 | 33 | 2 |
| `call_lightning` | Shaman | Chain Lightning | 10 + 4 x MAG = 22 to one enemy | 30 | 2 |

## Rules: `RulesConfig` (`data/rules/default_rules.tres`)

One file with every rule number. Field meanings are documented in `src/core/rules_config.gd`. All fields default to 0
in code on purpose, so a missing number fails `validate()` instead of silently becoming a rule. The fields, by the task
that added them:

| Task | Fields (ROADMAP section) |
|---|---|
| M9-T2 | `army_max_stacks` (7) |
| M9-T3 | `shooter_adjacent_multiplier` (0.5); `min_damage` (1), `defend_resist` (15) (4b.4.2) |
| M9-T4 | `power_scale` (11.2), `power_min_through` (0.1), `power_ini_divisor` (10), `power_ranged_factor` (1.4), `power_trait_factors` (flying 1.2, multi_strike 1.3, split 1.2), `power_ability_weight` (0.1), `power_combine_exponent` (1.15), `hero_bonus_sp_kn_weight` (0.02), `hero_bonus_tier_weight` (0.3), `hero_bonus_skill_weight` (0.05), `threat_weak_below` / `threat_even_below` / `threat_strong_below` (0.6 / 0.95 / 1.25) (4b.4.8) |
| M9-T5 | `starter_army` (type id -> count), `starter_champions` (4b.5) |
| M10-T1 | `battle_grid_overworld` (16x13), `battle_grid_dungeon` (10x8) |
| M10-T2 | `timeline_scale` (1000) |
| M10-T3 | `deploy_slots_overworld` (5), `deploy_slots_dungeon` (3), `deploy_columns` (3), `max_dungeon_unit_size` (2), `starter_commander` (`commander`), `commander_start_spell_power` (2), `commander_start_knowledge` (2), `commander_hp_per_level` (40), `mana_per_battle` (10), `mana_per_knowledge` (2) (the mana of a whole battle; no turn brings more), `battle_gold_fraction` (0.15: gold for a victory as a share of the beaten creatures' `gold_cost`) |
| M10-T4 | The commander's turn: `commander_cards_per_turn` (1), `commander_start_hand_size` (5, at every level: 4f) (4b.4.4) |
| M22-T3 | `hero_places_start` (1), `hero_place_levels` (3, 5: levels of the commander that bring one more), `hero_places_max` (3), `hero_places_dungeon_max` (2): champions that can be deployed, on top of the stacks (4d.6). `deploy_slots_*` count creature stacks only |
| M22-T4 | `faction_allies`: per friendly faction its `name`, and the `unit` and `count` it sends to the battle for Veyra (Oakwardens 30 Bowmen, Reed Clans 16 Storm Shamans, Deep Guild 24 Swordsmen) (4d.3) |
| Actions | `actions_per_turn` (unit kind -> actions: creature 1, champion 2, commander 2); a melee attack is free (4b.4.3) |
| Ranged units | `ranged_actions_per_turn` (1): the most a unit with a ranged attack gets, whatever its kind; its attack costs an action |
| M10-T5 | `ability_sp_cap` (5) |
| M10-T7 | `auto_win_exponent` (8), `auto_loss_scale` (0.5), `auto_loss_exponent` (1.5), `auto_loss_min` (0.02), `auto_loss_max` (0.9, must stay below 1 so the winner has somebody left) (4b.4.9) |
| Hero classes | `hero_reserve_xp_share` (0.5): XP of a victory for heroes who did not fight, and of all XP so far for one who joins |
| Wolf split | `split_share` (0.66), `split_min_count` (2): trait `split`, see "Unit types" |
| M12-T1 | `xp_power_divisor` (10), `xp_level_base` (700: XP from level L to L + 1 = this x L x (L + 1) / 2), `spell_power_per_odd_level` (2), `knowledge_per_even_level` (2), `offer_card_count` (3), `offer_class_skills` (1 of the class of the commander, on top of those), `offer_started_skills` (2 of them from trees already started), `combo_tree_skills` (2), `skill_row_levels` (2, 3, 6, 9: the level of the commander from which skills that open tier 1, 2, 3 and the last skills of the trees are offered; this map ends around level 6, later maps go on), `card_strength_per_skill` (10%), `max_hex_percent` (90), `offer_tier_step` (2), `offer_rarity_weights` (common 60, uncommon 30, rare 10); HP per level is `commander_hp_per_level` (4b.4.11) |
| M12-T3 | `growth_interval_days` (7): the base's stock grows on day 8, 15, 22, ... (4b.4.12) |
| M13-T1 | `move_costs` (terrain -> float per unit: road 0.75, grass 1, forest 2, swamp 3), `object_radius` (0.6), `enemy_zone_radius` (1.5), `stamina_base` (15), `stamina_normal_speed` (5), `stamina_per_speed` (3): stamina a day = base + per_speed x (the commander's Speed - normal speed) |
| M28-T2 | Enemy groups on the map (4j.2): `march_points_base` (8) and `march_points_per_mov` (2): movement points per day = base + per_mov x clamp(slowest Speed - `march_mov_pivot` (4), -`march_mov_clamp`, `march_mov_clamp` (2)); `march_lose_distance` (8: a chasing group gives up when the party is this far away), `march_home_distance` (12: and when it is this far from home) |
| M28-T1 | Stealth, the notice meter and first strikes (4j.1), by arena as map / dungeon: `stealth_army_size` (40 / 400), `notice_range` (5 units / 9 m), `notice_fill` (0.40 per unit walked / 0.35 per second), `notice_fall` (0.15 / 0.15), `sneak_notice_factor` (0.6 / 0.4), `strike_power_share` (0.08 / 0.08). For both: `stealth_hero_weight` (5), `notice_closeness_near` (1.5), `notice_closeness_far` (0.5), `notice_chase_at` (0.5), `strike_guard_share` (0.5: guards, bosses and the castle keep at least this share of their power). Map only: `sneak_stamina_factor` (1.5). Dungeon only: `sneak_speed_factor` (0.5), `strike_notice_fill` (0.12), `strike_reach` (2.5 m), `strike_interval` (0.7 s) |
| M28-T5 | How dungeon groups look out and how the sword hits (4j.1): `watch_view_angle` (120 degrees), `watch_walk_speed` (1.5 m/s), `watch_chase_speed` (4 m/s), `watch_turn_speed` (240 degrees/s), `watch_look_seconds` (4: a group without a round then looks another way), `watch_lose_seconds` (3: unseen this long, the player is lost), `strike_angle` (100 degrees), `strike_stagger` (1.0 s: a hit keeps the group on the spot; longer than `strike_interval`) |
| older | `starter_cards`, `starter_card_count`, `save_slot_count` |
| M22-T2 | The find of a won fight by tier (4d.5), taken or left for gold: `reward_kind_weights` (reward tier -> weight of `card`, `gear`, `xp`), `reward_gear_tier_weights` (reward tier -> weight of each equipment tier), `reward_xp_share` (0.5: extra XP as a share of the fight's), `reward_dungeon_tier` (2), `reward_boss_tier` (3: equipment of enemy commanders and chests). Cards are rolled by `offer_rarity_weights` |

## Equipment: `GearData` (`data/gear/*.tres`)

All equipment, for the commander, the heroes and creature stacks. The commander and each hero wear `equipment_slots` (3); a stack gets
a slot at each of `army_gear_levels` (1, 5, 10). Any item fits any slot, but nobody wears the same one twice. Found in fights and chests, and sold in the shop.
All names and numbers are [PLACEHOLDER].

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id`, `display_name` | | unique id (file name), name in the UI | not empty |
| `icon` | StringName | its picture, a file name in `art/ui/icons/` | not empty |
| `tier` | int | which fights give it (`reward_gear_tier_weights`), its price, and the town level that sells it | 1 to 3 |
| `worn_by` | Array[StringName] | the kinds of unit that can wear it: `commander`, `champion`, `creature`. Such a special piece exists once per game | empty = anyone |
| `bonuses` | Dictionary[StringName, int] | `atk`, `hp`, `mag` (Ability Power), `ini`: percent of the wearer's own stat, all items added up, at least 1 (`atk` keeps one decimal instead). `resist` (physical), `mov`: points | each above 0 |
| `is_for_army` | bool | a banner: its one bonus (`atk`, `resist`, `ini` or `mov`) goes to every stack and hero, not to the commander | `worn_by` only the commander |
| `element` | StringName | the element of the wearer's attack; of two such items the one put on last counts | not for creatures, whose elements are traits |
| `perks` | Dictionary[StringName, int] | `SkillData.PERKS` for the wearer alone, such as `mana_per_kill`. A new one needs a text in `UnitSheet.PERK_TEXTS` | each above 0 |
| `class_power_discount` | int | the powers of a hero's class cost this much less mana | 0 or more |

## Buildings: `BuildingData` (`data/buildings/*.tres`)

The buildings of the town. All names and prices are [PLACEHOLDER]. The camp model has a node named after each building that is
bought, shown once it stands. The level of the Town Hall is the level of the town; the barracks recruits, improves the tier of
stacks and sells ability cards; the shop sells random equipment; every other building only sells ability cards.

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | `town_hall`, `arcane_tower`, `barracks`, `temple`, `equipment_shop` | in `Ids.BUILDINGS` |
| `display_name`, `description` | String | shown on the base screen | not empty |
| `order` | int | place on the base screen, lowest first | |
| `prices` | Array[int] | gold for each level, level 1 first | above 0; 0 for level 1 = a new game has it |
| `town_level` | int | level of the Town Hall it needs; its level N also needs the Town Hall at N | 1 or more |
| `trees` | Array[StringName] | sells the obtainable cards of these trees, up to the tier of its level | in `SkillData.TREES` |

In the rules, one entry per level of the town: `town_income` (150, 250, 400 gold a day). A recruit costs `recruit_price_share`
(0.3) of its `gold_cost`. The barracks brings a stack to tier 2, 3 and 4 at its levels 1, 2 and 3 (`UnitTiers`): each creature costs
`unit_tier_price_shares` (0.5, 1, 2) of the price of a recruit, and every tier above 1 gives `unit_tier_stat_percent` (20) % attack and
hit points and `unit_tier_ini` (1) initiative. Recruits for a stack of a higher tier also pay for its tiers. `card_prices` (80, 200, 450) and `item_prices` (250, 600, 1300) go by tier. The shop has
`shop_size` (5) items of tiers up to the level of the town, new ones every `shop_days` (3) days.

Unit levels and attack shapes are in the rules file too, all [PLACEHOLDER]:

| Field | Meaning |
|---|---|
| `unit_battles_per_level` (9), `unit_max_level` (10) | won battles for one level, and the last level |
| `trait_offer_size` (3) | traits to pick from at each level-up |
| `trait_weights_first`, `trait_weights_last` | rarity -> weight in the offer at level 2 and at level 9; in between they move from one to the other. Level 10 offers legendary traits only |
| `trait_tower_factor` (3) | how much more often a trait of an element comes up once the settlement with its mage tower is free |
| `settlement_elements` | look of a free settlement (landmark id) -> the element of its mage tower |
| `cone_share` (50%), `cone_half_angle` (60), `cone_max_length` (3) | mass attacks |
| `concentrated_bonus` (25%), `concentrated_resist_ignored` (25%) | concentrated attacks |
| `power_shape_factor` (1.15) | what a shape adds to the power of a stack |

## Unit traits (`data/unit_traits/<id>.tres`, `UnitTraitData`)

What a creature stack picks at its level-ups. All names and numbers are [PLACEHOLDER]. The trait a unit is born with is in
`data/traits/`.

| Field | Type | Meaning |
|---|---|---|
| `id`, `display_name`, `description` | | `{amount}` in the text is the number of the tier |
| `rarity` | StringName | `common`, `uncommon`, `rare` or `legendary` |
| `weight` | int | how often it comes up next to the others of its rarity |
| `effect` | StringName | `damage_pct`, `hp_pct`, `resist`, `ini`, `mov`, `strike_back_pct`, `element_pct`, `regrowth_pct` or `shape` |
| `amounts` | Array[int] | what each tier gives **in total**; one entry = one tier; empty for `shape` |
| `damage_types` | Array[StringName] | `resist`: the types it is for; `element_pct`: its element |
| `shape`, `only_for` | | the attack shape, and the physical types of the units that can have it (empty = all) |

## Encounters: `EncounterData` (`data/encounters/*.tres`)

The 15 encounters of ROADMAP 4d.4, and `the_mill`. Each is harder than the groups around it (test_encounters.gd). All names, texts and numbers are [PLACEHOLDER].

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | unique id, file name | not empty |
| `title`, `text`, `closing_text` | String | the panel before the fight, and the text after the win | not empty |
| `stars` | int | how tough it is, and the tier of its reward | 1 to 3 |
| `army` | Dictionary[StringName, int] | unit id -> count | not empty, creatures (at least 1 each) or enemy commanders (count 1) |
| `champions` | Array[StringName] | the first one not in the army joins after the win | champions, no repeats |
| `champion_closing_texts` | Dictionary[StringName, String] | closing text when that champion joins, instead of `closing_text` | only its `champions` |
| `faction` | StringName | becomes a friend after the win | empty, `forest_people`, `marsh_people` or `miners` |

Region and place are not in the file: a map object of type `encounter` says where it stands.

**Settlements** are landmarks that House Corvane holds until an encounter is won: `freed_by` (encounter id), `freed_look` and
`freed_text`, all three or none. After the win they replace `landmark_id` and `text`. `settlement()` in `tools/make_overworld.py`
writes them; the looks are `<look>_held` and `<look>_freed` in `data/visuals/landmarks/`.

## Formations: `FormationData` (`data/formations/*.tres`)

Where the army lines up before a battle, whatever is in it. Names are [PLACEHOLDER]. Melee stacks make the front line, ranged stacks
and heroes the back line. A unit that does not fit at its place takes the nearest free one.

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id`, `display_name`, `description` | | shown in the tactics panel | not empty |
| `order` | int | place in the list, lowest first | |
| `front_column`, `back_column`, `commander_column` | int | column of the deployment zone, 0 = farthest from the enemy | 0 or more |
| `front_rows`, `back_rows` | StringName | `close` (around the middle), `spread` (over the whole height), `wings` (both edges), `top` (from the top edge down) | in `FormationData.ROWS` |
| `commander_height` | float | where the commander stands, 0 = top edge, 1 = bottom edge | 0 to 1 |

## Story moments: `StoryBeatData` (`data/story/*.tres`)

The 17 moments of act 1 (ROADMAP 4d.3). The five of the big dungeons tell what the two houses did to each other: `id`, `title`, `text`, `order` (from 1, no two the same) and what makes it due:

| `trigger` | `trigger_id` |
|---|---|
| `new_game`, `castle_taken` | empty |
| `dungeon_cleared` | dungeon id |
| `guard_beaten` | the `guard` name of an enemy group |
| `region_entered` (first time) | region id |

**Texts** (encounters, story moments, landmarks) are plain text without markup; an empty line starts a new paragraph. They
tell what people do and say. Names of people and places are written out in them and are not final: to change one, replace
it in `data/encounters/` and `data/story/`. No id depends on it.

## Passives: `PassiveData` (`data/passives/*.tres`)

The permanent passives of ROADMAP 4d.6: `id`, `display_name`, `description` (what the player reads; keep it in step with
`effects`), `rarity` (`common` or `rare`), `max_times` (how often it can be found) and `effects` (effect -> amount, above 0).

Effects are `Ids.PASSIVE_EFFECTS`; `_pct` means percent, the others are flat. "Hero" is the commander and the champions, "army"
every stack and champion: `hero_mov`, `hero_ini`, `army_atk` (percent), `army_resist`, `stamina` (a day), `xp_pct`,
`gold_pct` (from victories), `recover_pct` (creatures lost in a won battle that come back), `healing_pct`, `hero_places` (champions
that can be deployed: camilo's "hero size"), `stack_places` (the same for creature stacks), `hand_size`, `start_mana`.

## Special traits: `TraitData` (`data/traits/*.tres`)

The passive each unit type has (ROADMAP 4h), set as `special` in its unit file. More go in `passives` (enemy commanders, the Bowman). `description` is what the player reads:
`{amount}`, `{limit}`, `{every}`, `{radius}` and `{turns}` are filled in from the fields, without a sign. `effect` is one of
`Ids.SPECIAL_EFFECTS`; a field an effect does not use must stay 0.

| `effect` | Fields |
|---|---|
| `aura` | `amount` percent of damage (`stat` `damage_pct`) or points of `resist` within `radius` tiles; `on_enemies` for enemies instead of friends |
| `multiply` | `amount`% new creatures every `every` turns, at most `limit`% of the start |
| `regenerate` | `amount`% of its full HP each turn |
| `tend` | `amount` HP (`per_creature`: each) for the most hurt friend within `radius` |
| `hit_status` | the target gets `amount` points of `stat` for `turns` of its turns |
| `charge` | +`amount`% damage per tile walked |
| `gang_up` | +`amount`% damage per friend next to the target, at most `limit`% |
| `rage` | +`amount`% damage times the share of HP it lost |
| `splash`, `drain`, `thorns` | `amount`% of the damage: to enemies next to the target, back as HP, back to a melee attacker |
| `armor` | -`amount`% damage from melee hits, or from shots with `against_shots` |
| `far_shot` | shoots up to `limit`% of its range, with -`amount`% damage beyond the range itself |
| `long_shot` | none |

## Skill trees and combos: `SkillData` (`data/skills/*.tres`)

The six hidden skill trees and the combos of two of them (docs/architecture.md, section 9). `Content.check_skills` checks what
one file cannot show.

| Field | Meaning |
|---|---|
| `id` | Unique, also among the cards. Saves refer to it |
| `display_name`, `description` | What the level-up shows. Never name the tree or what the commander thinks. The level-up adds what it opens and the card it gives |
| `tree` | `initiative`, `attack`, `defense`, `light`, `dark` or `arcane`. The player only sees the kind of its cards (`KIND_NAMES`). Empty for a combo |
| `requires` | Learning **any one** of these opens it; same tree. Empty = the start of its tree |
| `opens_tier` | The commander can use the cards of its tree up to this tier: 1 for the start of a tree, 2 and 3 further in, 0 for the last skill and for combos |
| `hero_class`, `class_row` | A skill of the tree of one class of the commander (`classes/`), and its row, 1 to 4: `skill_row_levels` says from which level the row is offered. `tree`, `opens_tier` and `combo_of` stay empty |
| `own_bonuses`, `own_perks`, `own_shape`, `teaches` | Only class skills: what the commander itself gets. Bonuses are `hp_pct`, `atk_pct`, `ini`, `mov`, `mag`, `resist`, `attack_range`, `shots`, `mana` and `hand`; `teaches` is an ability it can use in battle for mana |
| `combo_of` | A combo: its two trees. It is learned by itself once both have `combo_tree_skills` skills |
| `needs` | Not offered before the army has such a unit: `mass`, `concentrated`, `blunt`, `element` |
| `card_id`, `card_copies` | A card it gives, and how many |
| `troop_pct`, `troop_flat` | Stat -> % or points more for every stack and champion in battle |
| `card_group` | Cards it changes: `buff`, `buff_atk`, `buff_def`, `initiative`, `heal`, `whole_army`, `damage` or `hex` |
| `card_amount_pct`, `card_cost_cut` | What it changes: % stronger, mana less (never below 1) |
| `perks` | Rule of the battle it changes -> number (`SkillData.PERKS` says what each one is) |

## Visuals: `data/visuals/`

What things look like (ROADMAP 4c.3, 4c.9). Read by scenes through `Visuals.shared()`, never by `src/core`, never saved.
Everything is optional: a missing file, model or clip falls back to the primitive model or a move by code. The fields are
documented in the class files in `src/scenes/common/visuals/`.

| Path | One file per | Class | Filled in by |
|---|---|---|---|
| `units/<unit id>.tres` | unit type | `UnitLook` | M15-T2 (model, clips, mount, gold trim), M18-T1 (walk speed), M18-T6 (the Attack group), M27-T4 (the Colors group) |
| `objects/<id>.tres` | map object type, or `<type>_<detail>` | `ObjectLook` | M15-T2, M22-T6 (city and camp) |
| `encounters/<encounter id>.tres`, `landmarks/<landmark id>.tres` | encounter, landmark | `EncounterLook`, a list of `ScenePiece` | M22-T5 |
| `projectiles/<id>.tres` | projectile: arrow, fire ball, lightning | `ProjectileLook` | M18-T6 |
| `spells/<id>.tres` | card, unit ability, and `defend` | `SpellLook` | M18-T3 (delivery, effect), M21-T5 (sounds), M18-T7 (While it lasts) |
| `places/<id>.tres` | region id, dungeon id, `red_castle` | `PlaceLook`, written by M16-T2 | M16-T2 (ground, scenery), M18-T2 (arena) |
| `screen_looks/<id>.tres` | ready-made setting of the filter over the 3D view | `ScreenLook` | the Look panel shows a button for each, by `order`; `map_softening`: what the map keeps of it; `character_smear`: the share of the smear left on characters (0.2 unless the look has its own); `muted`: how much color is taken out, in percent. `fine_pixels` is the one a new player starts with |
| `builds/<name>.tres` | body shape shared by units (`UnitLook.build`) | `BodyBuild`: how much wider, longer and deeper the part around each bone gets | look revamp |
| `palette.tres` | (single file): every color of the dark look, by name | `Palette` | M27-T1; used by M27-T2 to M27-T9. How to change one: `docs/art_guide.md` |
| `battle_timing.tres` | (single file) | `BattleTiming`, written by M18-T5 | M18-T5 (length and time limit of each step), M18-T8 (speeds) |

- `units`: `clips` maps a use (`idle`, `walk`, `attack`, `attack_draw`, `attack_melee`, `hit`, `death`, `defend`, `cast`) to an
  animation name. KayKit characters have no clips of their own: list the animation files in `clip_sources`. Weapons go in
  `held` by bone (`handslot.r`). `paint` and `glow` give parts of the model a palette color by the name of the mesh or material,
  the first line that fits; `glow_points` adds glowing balls to a bone. More in `docs/art_guide.md`. `strike_at` is the moment in the attack clip when the weapon lands or the shot leaves.
- `battle_timing.tres`: `lengths` and `limits` in seconds per kind of step (`walk` is per tile). A length is how long a move by
  code takes; a limit cuts the step short, so it must be above the length and above any clip or effect the step plays.
- `objects`: the most specific id wins, so `dungeon_entrance_dungeon_02` before
  `dungeon_entrance`. Without either, a place to enter is shown by `landmarks/entrance_<look>.tres`, after the `look` in its layout file. An enemy group shows its strongest unit.
  `display_name` is what the screens call the place: change "Veyra" in `red_castle.tres` and "Lantern Company camp" in `town.tres`,
  nowhere else. Their models are the scenes in `src/scenes/overworld/places/`, which can be rearranged in the editor.
- `encounters`, `landmarks`: who and what stands in the small scene, at most about 2 units wide, +z towards the camera. A piece is a
  unit, a person (a KayKit character with an `animation`) or a prop. An encounter's enemy is not a piece: the map adds the strongest
  unit of its army, with ring and flag, at `enemy_position`; without a look only that is shown. Landmark ids: `village`, `chapel`,
  `farm`, `great_oak`, `watch_platform`, `jetty`, `stilt_houses`, `stone_circle`, `mining_village`, `refugees`, `burnt_farm`,
  `red_banners`, `windmill`, `graves`, `old_camp`, `old_walls`, `fishing_spot`, `woodcutters`, `wayside_well`, `supply_carts`. `ground_color` is the name of a palette color; keep it pale, since the road and the places are the brightest
  things on the map (M27-T9). Nature Kit props are colored by the names of their materials (`PrimitiveModels.NATURE_COLORS`), and
  simple shapes in the scenes use a `PaletteMaterial`. Cart, cage, net, raft and other props no pack has are built in `src/scenes/overworld/places/`.
- `spells`: card ids and ability ids share the folder, so a new ability must not reuse a card's id. `lasting_effect` (a `StatusMarker`
  scene, `effects/status_*.tscn`) stays on the unit until the rules remove the status; how a view knows which card a status came from is in `docs/architecture.md` 7.4.

## Audio: `data/audio/`

One `SoundLook` file per id, in the same groups as the sound files in `audio/`. `music/` and `ambience/` hold tracks, played with
`Audio.play_music` and `Audio.play_ambience`; every other folder holds sounds for `Audio.play`, whose ids must differ across
folders. How to use them is in `docs/architecture.md` 7.5.
How loud each kind of sound should be is in the table below.

A battle's sounds are named by the looks in `data/visuals/`: `step_sound`, `attack_sound`, `attack_voice`, `hurt_sound` and
`death_sound` of a unit; `draw_sound`, `launch_sound` and `land_sound` of a projectile;
`launch_sound` and `land_sound` of a spell (empty = its projectile's, or `buff_generic` / `debuff_generic` for one that lasts). A melee blow sounds like the `sound`
of its hit effect (`src/scenes/combat/effects/hit_*.tscn`).

**To swap a sound:** replace the file in `audio/` under the same name, or add a file and change `takes`. Add its source to
`audio/CREDITS.md` (CC0 only). No code changes. OGG for everything; a looping track may also be MP3.

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | StringName | the name used in code, file name | not empty |
| `takes` | Array[String] | paths of the files; a sound picks one at random, a track takes them in turns | not empty. A missing file is silent, not an error |
| `bus` | StringName | `Effects` (default), `Interface`, `Music`, `Background` | listed |
| `volume_db` | float | 0 = as in the file | |
| `pitch_spread` | float | sounds: up to this share higher or lower each time | 0 or more, below 1 |
| `ducks_music` | bool | jingles: music is quieter while it plays; never left out | |
| `loops` | bool | the file loops without a seam; other tracks crossfade into their next take or start | |
| `resumes` | bool | tracks: go on from where they stopped | |
| `hearing_distance` | float | sounds for `Audio.attach_loop`: silent beyond this many metres | 0 or more |

**How loud** (M21-T7, [PLACEHOLDER] until somebody has listened to them all): the loudest 0.4 seconds of a sound as it is played, so the file's own
loudness plus `volume_db`, in LUFS (momentary, for example with `ffmpeg -i x.ogg -af ebur128 -f null -`). Music and background
noise are measured over the whole track. No sound peaks above about -4 dB, so very short ones stay quieter than their target,
and the takes of one sound are at most about 2 dB apart. After swapping a file, change `volume_db` until it is back on target.

| Kind | LUFS |
|---|---|
| Jingles | -18 to -19 |
| Big spells, end of the day, a fight begins | -19 to -21 |
| Hits, other spells, buffs and debuffs, deaths, cries | -21 to -24 |
| Swings, shots, casting, gear, coins | -23 to -26 |
| Units hurt, traits, start of a turn, music (-25) | -25 to -29 |
| Steps, buttons, panels, cards, background noise (-32) | -26 to -35 |
| Pointing at a button, sliders | -39 to -41 |

A limiter on the Master bus (`default_bus_layout.tres`) keeps the total below -1 dB when many sounds meet.

`mix.tres` (`AudioMix`) has the numbers for all of them: how many sounds at once, fade times, and how much quieter music gets
under a jingle or the pause menu and background noise in a battle.

## Overworld maps: `data/maps/*.json`

Read by `OverworldMapData`. A bad file never crashes: it is rejected with a list of errors.

```
{"id": "overworld_03", "width": 168, "height": 56,
 "legend": {"g": "grass", "f": "forest", "s": "swamp", "w": "water", "m": "mountain", "r": "road"},
 "party_start": [5, 34],
 "start_resources": {"gold": 0},
 "rows": ["mmm...", ...],            // `height` strings of `width` letters; row y, column x = tile (x, y)
 "objects": [{"type": "encounter", "tile": [14, 24], "encounter_id": "wolves_at_the_farm"}, ...]}
```

The tiles are hexes (`src/core/hex.gd`): x counts along a row, y counts the rows, and every odd row lies half a tile further east.
Rows are 1 unit apart, so tile (x, y) has its centre at (x + 0.5, y + 0.5) in even rows and (x + 1, y + 0.5) in odd ones. The
party and all objects stand on tile centres; a step to any of the 6 neighbours costs half of what each of the two tiles costs. The
`pos` that older maps and saves give an object is ignored, and an older save's `party_pos` moves to the centre of its tile.
Terrain not listed in the rules' `move_costs` (water, mountain) is impassable.

Object fields are the ones `OverworldState.add_object` checks:
`enemy_group` (`enemies`: one unit type id per figure shown; optional `army`: `{unit id: count}`, the real size of the
group, without it one creature per figure; optional `reward_tier`: 1 to 3, default 1), `dungeon_entrance` (`dungeon_id`), `town` (none),
`red_castle` (`enemies` and `army` as in `enemy_group`: the final battle),
`encounter` (`encounter_id`, from `data/encounters`), `landmark` (`landmark_id`, `name`, `text`: only to look at).
Gold is the only resource, and nothing lies around on the map (4d.1).

An `enemy_group` that guards a narrow pass may add `guard` (its name, `"g1"`), and on the last stretch `stretch`: 1 for the
first guard, then 2, 3, 4. The castle opens when no group with a `stretch` is left (ROADMAP 4c.4).

### Regions (M16-T1)

A map may divide its tiles into regions. With `regions` and `region_rows` (both or neither) every tile belongs to one:

```
"regions": [{"letter": "1", "id": "green_fields", "name": "Green Fields"}, ...],
"region_rows": ["1111122...", ...]   // same size as "rows"
```

Region ids are `Ids.REGIONS`: `green_fields`, `old_forest`, `river_marsh`, `ash_mountains`, `red_lands`. Regions change only
looks and names, never movement: that is the terrain's job. They are not saved.

### The big map: `overworld_03.json` (M28-T6, M28-T10, ROADMAP 4c.4, 4j.3)

A new game starts here. **The file is written by `tools/make_overworld.py`: change the plan at the top of that script and run
it, do not edit the rows by hand.** The plan holds the walls, passes, roads, water, hedges and every map object. The script
fills in woods from a fixed seed, checks the rules below, and writes nothing when one is broken. `--picture out.png` draws the
map flat. It also lists `PLACE_SITES`: the ends of side roads where the 15 places of 4j.4 stand. Append new objects at the end of `OBJECTS`.
`overworld_02.json` (120x40) stays only for saves made on it.

`tests/unit/test_road_map.gd` checks what must stay true when the map is changed:

- **Passes are two tiles wide, and the guard stands on one of the two.** Its 1.5 unit zone is the 6 tiles around it, which close
  the pass, while a path still fits beside it, so a click behind a guard walks up to it and starts the battle.
- **No other group's zone overlaps a guard's**, because a zone that already holds the party does not stop it.
- **A group stands on every crossroads** (`CROSSROADS_GROUPS`) but the one next to the base. The other groups (`ROAMING`) stay
  clear of the road, and none of those can chase the party into a guard's pass. No group can chase it to the base. The walk from the start to the castle costs 10 to 12 days of 15
  stamina on each route.
- **At least 3 crossroads in each region** (19 in all), 7.5 units or more from the guards.
- **At least 70% can be walked on** (80% now) **and no bare grass is wider than 8 tiles**: small woods, hedges and ponds stand
  in between.
- **No walkable point is more than 8.5 units from a place, group or landmark** (checked by the script only).
- **The fork lies in the Green Fields**, so that taking one route never sets foot in the region of the other.

- **Mountains are walls, not filler** (camilo, 2026-12-25: less land that cannot be walked on). Keep them two tiles thick
  around the guards' passes, between bends of the road that would become shortcuts, and as a thin uneven rim at the map's
  edge. Everything else is open.

Guard armies are sized from simulated runs (BattleAI on both sides, buying troops on trips home, no gear). Power is
`PowerRating`; "own" is the average army power on arriving there, with the losses of the fights before it. All [PLACEHOLDER].

| Guard | G1 | G2 | G3 | L1 | L2 | L3 | L4 | Castle |
|---|---|---|---|---|---|---|---|---|
| Army power | 5,220 | 4,820 | 5,116 | 4,782 | 5,192 | 5,789 | 6,300 | 7,694 |
| Share of own | 0.48 | 0.75 | 0.59 | 0.35 | 0.44 | 0.58 | 0.73 | 1.1 |

## Dungeons: `data/dungeons/*.json`

Read by `DungeonData` (`src/core/dungeon_data.gd`). One file per dungeon; the file name is the `id`, and an
overworld `dungeon_entrance` object names it in its `dungeon_id`. The layout is read-only and never saved.

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `id` | String | dungeon id | same as the file name |
| `display_name` | String | shown in the dungeon HUD and "Left ..." on the overworld | not empty |
| `text` | String | the story shown at the entrance, before the player steps in | every place on the map has one |
| `cell_size` | number | metres per map cell | above 0 |
| `wall_height` | number | metres | above 0 |
| `start_facing` | String | where the player looks on entering | `north`, `east`, `south` or `west` |
| `rooms` | list of `{"name", "rect": [x, y, width, height]}` | named areas (HUD shows the one the player is in; later tasks place encounters in them) | at least one; inside the border walls; each has floor; no overlaps |
| `rows` | list of strings | the map: row y, column x = cell (x, y); +x east, +y south | all the same length, at least 3x3 |
| `encounters` | list of `{"id", "cell": [x, y], "enemies": [enemy ids], "radius"}`, plus optional `army` `{unit id: count}` (optional) | enemies standing in the dungeon: `enemies` lists the figures shown, `army` is the real size of the group (without it, one creature per figure). Walking within `radius` metres of the cell centre plays the transition and opens a battle (arena `dungeon`, 10x8 grid) with those enemies; a won encounter is gone until the party leaves the dungeon [PLACEHOLDER]. Optional `round` `[[x, y], ...]`: the cells the group walks to in turn, from its own cell and back to it; without it the group stands and looks another way every few seconds (M28-T5). The sword reaches 2.5 m past the figures, which stand at most 0.6 * `radius` from the middle, so keep `radius` at 2 or less, or the battle starts before a strike can land. A win offers a find of `reward_dungeon_tier`, or gold | ids unique and not empty; cell is floor, not the start or an exit; at least one id from `units/`; radius above 0 and below 1.5 cells; the zone must stay 1 m clear of the start; each leg of a round runs along a row or column over free floor, as clear of the start; a boss has no round |

The puzzle (M28-T4, ROADMAP 4j.4). All optional, but switches, doors and a shortcut need a chest:

| Field | Type | Meaning | Rule |
|---|---|---|---|
| `look` | String | what the place is made of (`DungeonLook.THEMES`): its floor, walls, props, light, and the entrance on the map. `town_street`, `camp`, `ruin` and `burnt_town` are outdoors, with sky and daylight | `crypt` (default), `mine`, `cave`, `town_street`, `tower`, `camp`, `ruin` or `burnt_town` |
| `size` | String | small places give a lesser spell, big ones a big spell | `small` (default) or `big` |
| `switches` | list of `{"id", "cell", "side"}` | levers on the wall at that side of the cell; on for good | `side` is a facing with a wall; each opens at least one door |
| `doors` | list of `{"id", "cell", "switches": [ids]}` | open for good when all of their switches are on | the cell is floor between two walls |
| `chest` | `{"cell", "card"}` | the treasure: the spell, once. Taking it clears the dungeon | behind a door; the player cannot walk through its cell |
| `shortcut` | `{"cell"}` | a door that opens by hand, only from the side that is closed off at first | joins the way in with a part behind a door |

A file loads only when the puzzle can be solved: the check walks from the start, uses every switch it can reach and opens
doors until nothing new opens, and then every switch, the chest and the inside of the shortcut must have been reached. A fight
does not count as closed, so put one that must be fought in a corridor (its zone then fills the width).
Until the chest is taken, beaten enemies are back when the party returns. `place_small` and `place_big` are placeholders to try
this out, before the first guard; a save that names a place or a switch needs its file, so do not rename them lightly.

The 10 small places (ROADMAP 4j.4) are `millbrook_cellar`, `bandit_camp`, `oakwarden_ruin`, `wolf_cave`, `stilt_village`,
`drowned_chapel`, `miners_camp`, `watchtower`, `red_outpost` and `broken_abbey`. A place whose look
belongs to another region than it stands in gets a line in `PlaceSound.REGION_OF`, for its music and battle arena.

The last fight of a dungeon may add `"boss": {"card": card id}` (M17-T1): beating it offers that ability, or gold, once and
clears the dungeon for good. At most one encounter has it; the card is rare (ROADMAP 4c.5.1).
In a place with a chest it is `"boss": true`: a fight like the others, with the boss's music.
The five big places (M28-T8) are `dungeon_01` (Old Crypt, `war_song`), `hollow_tower` (`chain_lightning`), `sunken_town`
(`ruin`), `dungeon_02` (Ember Mine, `healing_rain`) and `burnt_town` (`firestorm`). A save from before the crypt and the mine
had a chest, with their boss beaten, finds them empty. Music and battle arena follow the `look`
(`PlaceSound.LOOK_TRACKS`, `BattleArena.PLACES_BY_LOOK`). The
red castle's garrison is led by `castle_lord` (size 2) [PLACEHOLDER].

Letters: `#` wall, `.` floor, `S` start (floor, exactly one), `X` exit (floor, at least one; stepping on it
returns the party to the overworld entrance). The outer border must be all wall, every floor cell must be
reachable from the start, and the start and each exit must be inside a room. Cell (x, y) covers world
x from `x * cell_size` to `(x + 1) * cell_size` (and z the same with y); the floor is at height 0.

## Test fixtures

`tests/fixtures/data/` holds small example files in these formats, including deliberately broken ones in
`bad_cards/`, used by `tests/unit/test_data_format.gd`. `tests/fixtures/saves/` holds a real version 1 save, used by
`tests/unit/test_save.gd`. They are not game content.
