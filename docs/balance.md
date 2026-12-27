# Balance of the road (M28-T11)

Measured on 2026-12-25 on the filled map `overworld_03` with 15 stamina a day, chasing groups, first strikes and the 15
places. Every number here is in `data/`. The first balance (M19-T1, the small map) is further down, for its strength
rating and its reasons; its armies and prices are out of date where this part says otherwise.

## Striking back is a trait (2026-12-27)

Only a stack with the level-up trait Strike Back answers a melee attack, with 50% of its damage and 100% at tier II. No unit starts
with it. Hit Back became Second Wind (troops heal 3% a turn), Stand Fast heals the Knight 5% a turn, and Ever Watchful (Griffin, Red Captain,
Lord Corvane) takes 15% less from melee hits. `power_factor` was not measured again. The Knight with the standard settings won 34 of 40
games (85%, seeds 1 to 40), against 31 of 40 just before: no clear difference in 40 games, and above the target of 40 to 70%.

## Initiative spread out (2026-12-27)

Turns always belonged to each unit (`Timeline`), but most units had initiative 8 to 10, so they took turns one after the other.
Now it goes from 6 to 20: Skeleton and Cave Bear 6, Swordsman and Knight 7, Bowman 10, Goblin 11, Archer and Dragon 12, Griffin Marshal 14,
Griffin 16, Skirmisher 18, Rogue 20. The Wolf kept its 12, because its hard bite was tuned on purpose. The attack of each moved the other way, so attack x initiative, and with it the
strength rating, stays the same: fast units act more often and hit lighter. The Knight with the standard settings won
31 of 40 games (78%, seeds 1 to 40), against 35 of 40 (88%) on the same seeds just before: no clear difference in 40 games, and above the target
of 40 to 70% either way. The 29 of 40 below was not repeated by the merged data, which gives 35. The other classes were not measured.

## Damage without dice (2026-12-27)

A stack now does count x attack x buffs x what the resistance lets through: no damage range, no attack multiplier, no critical
hits. Every unit kept the damage it did on average, in one number (Swordsman 3, Dragon 66), and `power_factor` was worked out again
so that its strength stays the same. The Knight with the standard settings won 29 of 40 games (73%, seeds 1 to 40); it was 68% of 80
before, the same within the error of these samples. After that run one fight grew: the vault guards of the Old Crypt, from 39 to 42 of each kind,
because rounding the attacks had made them weaker than the fight before them. The other four classes were not measured again.

"+X% attack" used to be worth only about a quarter of X, and now counts in full, so the largest numbers went down: War Fury 100 to
40, Cripple 75 to 40, Draconic War Song 80 to 35, Draconic Terror 50 to 35, Poisoned Blade 50 to 40, the enemy's Weaken 40 to 20,
Battle Oath 25 to 15, and the skills for the troops 20 to 15 and 15 to 10. Equipment kept its percentages and is worth more.

## The five classes of Jan (2026-12-27)

A new game asks for Jan's class (`docs/architecture.md`, section 9). `tools/simulate_run.gd --class=<unit type id>` plays one, otherwise
with its standard settings (`--places=mix --trips=2`):

| Class | Won, seeds 1-20 |
|---|---|
| Knight (`commander`) | 13 of 20 (65%) |
| Wizard | 14 of 20 (70%) |
| Cleric | 11 of 20 (55%) |
| Ranger | 10 of 20 (50%) |
| Rogue | 10 of 20 (50%); 8 of 20 more on seeds 101-120, not used to choose the numbers |

20 games are few: a class can be 20 points off either way. All are inside the target of 40 to 70%.

- **The Rogue first won 3 of 20.** More HP and resistance alone did not help (4 of 20). With the speed and initiative of a
  Knight it won 13 of 20: a faster Jan reaches Veyra weeks earlier, with fewer weekly recruits. It keeps its speed, but two of its
  skills now help the troops, and its `power_factor` is 1.2, so its strength is not overrated.
- The `power_factor` of the Wizard, Cleric and Ranger is the Knight's and has not been measured.

## Rare level-ups, the town, percentage equipment and deadlines (2026-12-26)

Jan, heroes and soldiers level far more rarely, mana is limited per battle, soldiers are bought in a town that costs gold to
build and pays every day, ranged units have one action a turn, equipment gives percentages and main objectives have a last
day. `--places=mix --trips=2`:

| | Won |
|---|---|
| seeds 1-10, 21-30, 41-50, 61-70, used to choose the numbers | 26 of 40 (65%) |
| the same + 400, not used before | 28 of 40 (70%) |
| **both** | **54 of 80 (68%)** |

The target is 40 to 70%, so this is at its easy end. 11 of the 26 lost runs end at Veyra, 4 at L4 and 4 at g2. No run missed a
deadline; won runs reach Veyra on day 57 to 85, half of them by day 78. Jan ends at level 6 in most won runs.

- **Enemy armies on the map** are a share of their old size, since this map covers only the first levels: `GUARD_SHARES` and
  `AREA_SHARES` in `tools/make_overworld.py`. Encounters and dungeons keep their size.
- **The simulated player** used to put its gold into buildings first and won 0 of 40 with half the army. Now it builds the
  Town Hall, recruits, and only then pays for the rest. It may make two long trips home (`--trips=2`, was 1). A real player who
  builds before recruiting can meet the same problem.
- **Soldier stacks** end won runs mostly at level 1 or 2 (125 of 187) and rarely above 4 (10), because recruits lower the average.
- **Not tested here:** the simulated player buys no abilities and ends with about 6,000 to 7,000 gold unspent, so the prices of the Arcane
  Tower, Barracks and Temple are unmeasured.

## Deadlines of the main objectives (2026-12-26)

The town pays every day again, and each main objective has a last day (`main_objectives`); missing one loses the game. The days come
from seeds 1 to 36, on the armies of the balance pass that was under way and with the daily gold, without deadlines (27 of 36 won). The simulated player does
not hurry and makes 2 to 4 trips home:

| Objective | Half of the runs that got there, by day | Slowest run | Last day |
|---|---|---|---|
| Clear the road east (g1) | 17 | 22 | **25** |
| Open a pass to the Ash Mountains (g2 or g3) | 26 | 35 | **40** |
| Break into the Red Lands (l1) | 52 | 57 | **60** |
| Take back Veyra | 75 | 86 | **90** |

`tools/simulate_run.gd` ends a run that misses one as "out of time".


## Damage types, traits, skill trees and hero equipment (2026-12-26)

Resistances, soldier traits, the six skill trees, card traits that last the battle, hero abilities paid with mana, hero
equipment and a commander who no longer fights, all together. Seeds 1 to 80:

| | Won | Reached Veyra |
|---|---|---|
| forest | 58% | 83%, on day 43.3 |
| marsh | 63% | 68%, on day 45.1 |
| **both** | **60%** | 75%, on day 44.1, at level 12.5 |

That is inside the target of 40 to 70%, so no enemy army was changed: the gains from traits and equipment and the loss of the
commander's attack about cancel out. Half of the lost runs end at L4, the other half at Veyra or earlier.

The odds were too kind: over 1,391 battles of `tools/measure_power.gd`, a fight shown as even was won 29% of the time. A learned skill is worth
about 5% of the army's power, not 12% (`hero_bonus_skill_weight`), and better cards on average hardly count
(`hero_bonus_tier_weight` 0.5 to 0.3). `power_commander_offense` fits as it is (gone since: the commander attacks again, with the same offense). Odds shown and battles won, after the change:

| Shown | 4% | 29% | 50% | 71% | 95% |
|---|---|---|---|---|---|
| Won | 9% | 32% | 59% | 67% | 93% |

2 of the first 40 runs hung in a battle that never ended: the commander alone healed itself faster than the last enemies hurt it.
Now a commander left alone gets each card at most once more, and falls when none is left.

## Hero classes and minibosses (2026-12-25)

Heroes now climb five ranks, and three fights are led by minibosses (ROADMAP 4l). Seeds 1 to 60, before and after:

| | Won |
|---|---|
| before the classes | 53% |
| with the classes, the same strength of guards | 77% |
| **and bigger armies at L1 to L4 and Veyra** | **63%** |

The ranks mostly count late, so only the last fights grew: about 14% more creatures at L1 and Veyra, about 30% at L2, and up to half as many again
beside General Varga and Chancellor Merrin. 63% is inside the target of 40 to 70%.

`power_factor` of the three minibosses comes from 1,200 battles each led by an enemy commander (`tools/measure_power.gd --commanders=1.0`, about 120
per miniboss); nothing else was fitted again. That tool now gives heroes random XP.

## Bigger enemy armies (2026-12-25)

After the hexes and the enemy commanders 75% of the runs with seeds 1 to 60 won. camilo asked for bigger enemy armies across the board:
every group, guard, encounter and place, and Veyra, now has 10% more creatures. Commanders, hydras and dragons stay as
many as they were. (L2 has one Skirmisher more than that, to stay harder than L1.)

| Armies | Runs | Won | Reached Veyra |
|---|---|---|---|
| as before | 60 | 75% | 83% |
| **+10%** | 60 | **55%** (forest 53%, marsh 57%) | 72%, on day 44.0 |
| +15% | 30 | 33% | 43% |
| +25% | 30 | 17% | 27% |
| +40% | 30 | 10% | 13% |

Small steps matter: losses carry over, so all fights together weigh much more than each one. The tables below show the armies before this.

## Hexes and range (2026-12-25)

Battles moved to hexes and a shot no longer goes beyond the range of the unit (it used to do half damage there). Seeds 1 to
60 won 77%, 83% on the forest route and 70% on the marsh route. With 60 runs that is about the same as the 69% below, so
no number was changed. The power rating still fits: over 897 battles of `measure_power.gd` on hexes, the odds shown and the wins agree.

Then the overworld moved to hexes as well. A step costs what its terrain does in all 6 directions, so a walk that is neither along
a row nor at 60 degrees to it became up to 15% longer. The road from the watchtower to the cinder crossroads is straighter
to make up for it: the walk to Veyra costs 12.0 days by the forest and 11.8 by the marsh (11.9 and 11.5 before). Seeds 1 to 60,
with the refit power rating too: 87% won (forest 83%, marsh 90%), Veyra on day 44.3. That is above the target below, as were
the 75% of the power refit; no number was changed.

## Enemy commanders (M29-T1, 2026-12-25)

The guards, the bosses of the big places and Veyra got a commander with spells and passives; the rest of each army shrank by the
power of its commander, so the power of every army is as before. Seeds 1 to 60 won 65%, 60% on the forest route and 70% on the marsh
route (77% on the same seeds just before): within the target of 40 to 70%, so nothing else was changed. Most lost runs end at Veyra or L4.

Their `power_factor` comes from 1,000 battles against random armies led by one (`tools/measure_power.gd --commanders=1.0`), with
every other number kept: 1.2 for the Goblin Chief up to 3.0 for the Griffin Marshal. On those battles the odds shown are up to about
14 points too kind to the player near even, and within 3 points above 80% and below 20%.

## Result

| Goal | Result |
|---|---|
| 40% to 70% of 200 runs win | 69% (seeds 1 to 200), close to the upper end |
| Neither route more than 15 points ahead | forest 74%, marsh 63% |
| All 15 places help but are not needed | all 85%, about 7 places (the 200 runs) 69%, none 30% |
| A new game's army beats or escapes every group of the Green Fields | it won 20 of 20 battles against each of the 7 |
| Day of reaching Veyra | **new target: day 40 to 48** (was 14 to 18 on the small map); measured 44.2 on average |

| Runs | Number | Won | Reached Veyra | Day at Veyra: average, middle half | Level at Veyra | Places cleared |
|---|---|---|---|---|---|---|
| a mix of places, all | 200 | 69% | 80% | 44.2, 41 to 47 | 12.0 | 7.1 |
| a mix of places, forest | 100 | 74% | 84% | 43.2, 41 to 45 | 12.0 | 7.2 |
| a mix of places, marsh | 100 | 63% | 76% | 45.2, 43 to 48 | 12.0 | 6.9 |
| all places | 40 | 85% | 90% | 49.9, 47 to 53 | 13.2 | 12.6 |
| no places | 40 | 30% | 43% | 37.1, 35 to 39 | 10.1 | 0 |

With 100 runs a win rate is known to about 10 points either way, with 40 runs to about 15. Without places the marsh is much
harder than the forest (15% against 45%, 20 runs each).

## What changed

Before, the same player won 20 of 20 runs: the longer way brings twice the gold and growth, and the armies had been set by
power rating alone.

| Number | Before | Now | Why |
|---|---|---|---|
| `battle_gold_fraction` | 0.10 | 0.06 | There are about 60 battles in a run now, not 25 |
| `strike_power_share`, dungeon | 0.08 | 0.03 | Five or six hits land before the battle; they killed 88% of all groups in places outright |
| `notice_fleeing_factor` (new) | - | 0.2 | See "Getting away" |
| Armies | | | Every army except the wolves at the farm and the meadow bear changed; most grew by half to double |

A strike on the map keeps its 8%: it now takes about a third of a group. In a place the sword takes about half of a group
before the battle, and all of it in 11% of the fights (weak groups).

| Fight | Enemy power | Enemy / own power | Won | Day |
|---|---|---|---|---|
| Wolves at the farm | 1170 | 0.36 | 100% | 1.0 |
| Goblin toll | 1440 | 0.40 | 100% | 3.0 |
| Chapel bell | 1792 | 0.42 | 100% | 6.6 |
| Meadow bear | 1678 | 0.38 | 100% | 6.9 |
| G1 | 4452 | 0.53 | 98% | 8.5 |
| Uncle's stand | 4676 | 0.43 | 99% | 13.5 |
| Great oak | 4984 | 0.42 | 100% | 16.6 |
| Griffin nest | 5409 | 0.34 | 100% | 23.5 |
| G2 | 4396 | 0.31 | 100% | 22.5 |
| Sister's ferry | 4622 | 0.42 | 99% | 13.6 |
| Stone circle | 5096 | 0.42 | 100% | 18.4 |
| Thing in the reeds | 5261 | 0.38 | 99% | 24.0 |
| G3 | 4605 | 0.38 | 100% | 22.8 |
| Buried miners | 4578 | 0.27 | 100% | 25.5 |
| Old captain | 4349 | 0.26 | 100% | 25.8 |
| Dragon's doorstep | 4350 | 0.29 | 99% | 25.8 |
| L1 | 10591 | 0.33 | 95% | 37.6 |
| Prison wagon | 10350 | 0.29 | 100% | 39.5 |
| L2 | 10547 | 0.32 | 98% | 39.8 |
| L3 | 11017 | 0.34 | 95% | 41.6 |
| Deserters | 10551 | 0.28 | 100% | 42.3 |
| L4 | 12096 | 0.35 | 97% | 43.4 |
| Veyra | 23649 | 0.48 | 86% | 44.2 |

Enemy power is after a first strike. Groups at crossroads have about 1,300 power in the Green Fields (2,400 at the fork),
2,700 to 3,400 up to the passes, 3,700 to 6,200 in the mountains and 5,800 to 7,500 in the Red Lands; roaming ones a little less.

## Getting away

A group that began to chase used to fill its meter while the party ran, and the battle came before its movement points
were used up: running from the groups of the Green Fields worked from almost nowhere. Now the meter of a chasing group fills at a
fifth of the speed while the party walks away from it, so it has to catch the party. A new game's army, with a full day of
stamina and the group already after it, gets away from 4 units on 45 of 52 sides, from 3 units on 24 of 53. Skeletons are easy
to leave behind; wolves are not.

## The tool

`tools/simulate_run.gd` also walks through the 15 places, attacks groups that are weak and near, strikes first on the map, and in a
place sneaks up to each group with the real `EnemyWatch` rules. It does not sneak on the map. `--places=mix|all|none` picks
the places and `--new-game` tests the starting army against the Green Fields. A run takes about 9 seconds of one core.

## The strength rating, fitted again

The rating behind the flags and the auto combat odds was checked with mixed armies: levels 1 to 14, 1 to 5 kinds of
creatures, 0 to 3 heroes, gear, passives and allies on the player's side, against the armies of the game and random ones. With the
numbers of M19-T1 the odds were far too kind: a battle shown as 85% was won 55% of the time. They had been fitted only to
the armies of simulated runs, and there they were right (table in "The first balance").

11,931 new battles, none of them used for the first new numbers:

| Odds shown before | Really won | Odds shown now | Really won |
|---|---|---|---|
| 4% | 7% | 4% | 5% |
| 15% | 12% | 15% | 15% |
| 25% | 21% | 25% | 26% |
| 35% | 24% | 35% | 32% |
| 45% | 27% | 45% | 40% |
| 55% | 30% | 55% | 50% |
| 65% | 38% | 65% | 62% |
| 75% | 44% | 75% | 69% |
| 85% | 55% | 85% | 83% |
| 98% | 88% | 98% | 97% |

The average gap went from 14 points to 1.5. In 100 whole runs the odds promised 5,971 wins in 6,050 battles and the player won
6,026.

What the battles said:

1. **The level itself is worth nothing.** What it brings is: each learned ability about 12%, a point of Spell Power or Knowledge 2%, a
   deck one tier better 50%. `hero_bonus_level_weight` (0.15) is gone.
2. **Some units are worth more than their stats.** Hydras 1.75 times, the Castle Lord 1.7, dragons 1.5, Bowmen 1.25; Swordsmen
   only 0.85, Skeletons, Goblins and Acolytes 0.9. Heroes who cast are worth 2.4 to 2.7 times, the Rogue 0.8. That is `power_factor` in `data/units/`.
3. **One big stack beats the same power in small ones**: five equal stacks count about 19% less than one (`power_combine_exponent`).
4. **The stronger side wins more reliably**: `auto_win_exponent` 8, was 6.

The losses of the winner in auto combat fit as they were. `BattleAI` does not read `power_factor`, so battles are fought as
before. The factors are scaled so that the enemies of the game keep their power on average: XP stays, and the player's own power
number is about 10 to 15% lower than before. Flags and first strikes now also count the tier of the deck, as the odds always did.

L2 and L4 got a few more units (17 Griffins, 40 Skirmishers, 30 Storm Shamans; 10 Griffins, 67 Swordsmen, 39 Battle Mages), because by the
new rating they were a little weaker than the guard before them. 
100 simulated runs with all of
this: 75% won (69% of 200 before, the same within the error of 9 points), Veyra on day 43.9 (44.2).

Still off: battles near even, where the odds are about 5 points too kind. Both sides are played by `BattleAI`; a person who plays
well does better than the odds.

### Fitting it again

Do this after every change of the battle rules or of unit stats (hexes and attack ranges, for example). About 15 minutes on 4 cores;
start each line of a batch at once, one process per core, with another `--first`.

```
godot --headless --path . -s tools/measure_power.gd -- --battles=3000 --first=1 --out=/tmp/power-0.jsonl
godot --headless --path . -s tools/simulate_run.gd -- --seeds=10 --first=1 --probe --out=/tmp/runs-0.jsonl
godot --headless --path . -s tools/measure_power.gd -- --report /tmp/power-*.jsonl /tmp/runs-*.jsonl
python3 tools/fit_power.py /tmp/power-*.jsonl /tmp/runs-*.jsonl
```

`--report` shows how good the numbers in `data/` are now; when shown and won agree, stop there. `fit_power.py` (needs numpy and scipy)
prints better ones. Copy them into `data/`, run `--report` on the same files again, then on a new batch. The tests of the formulas
use numbers of their own and do not change; the ones about the order of guards may ask for other army sizes.

# The first balance (M19-T1, small map)

Measured on 2026-12-25 with the rules of that day: actions per turn, the spell pool, heroes' spells, light and dark
abilities, army upgrades, daily gold, special traits, friendly factions and the story map. The dungeons are balanced as
they are; their puzzles come later. Every number here is in `data/`; no rule changed.

### Result

| Goal | Result (200 runs, seeds 1 to 200) |
|---|---|
| Reaches Veyra in 14 to 18 days | day 16.5 on average, half of the runs on day 16 or 17 |
| 40% to 70% of runs win | 46% |
| No route wins more than 15 points more often | forest 49%, marsh 43% (100 runs each) |
| Without both dungeons it still wins, but less often | 17% (100 runs, seeds 1 to 100) |

With 200 runs the win rate is known to about 7 points either way. Before the change the same player won 154 of 160 runs,
arrived on day 14.7 (with the dungeons), and never lost the battle for Veyra.

| Runs | Number | Won | Reached Veyra | Day at Veyra: average, middle half | Level at Veyra |
|---|---|---|---|---|---|
| both dungeons, all | 200 | 46% | 80% | 16.5, 16 to 17 | 8.0 |
| both dungeons, forest | 100 | 49% | 79% | 16.2, 15 to 17 | 8.0 |
| both dungeons, marsh | 100 | 43% | 81% | 16.8, 16 to 18 | 8.0 |
| no dungeons, all | 100 | 17% | 73% | 15.9, 15 to 17 | 7.1 |
| no dungeons, forest | 49 | 16% | 59% | 15.8, 15 to 17 | 7.1 |
| no dungeons, marsh | 51 | 18% | 86% | 16.0, 15 to 17 | 7.2 |

The simulated player never reloads: one lost battle ends its run. A person can load a save, make a second trip home and
choose targets better than `BattleAI`, so for a person the road is easier than these numbers.

### What changed

| Number | Before | Now | Why |
|---|---|---|---|
| `battle_gold_fraction` | 0.20 | 0.10 | The bigger armies are worth more gold; a run earned 13,800 and bought almost every upgrade |
| `income_per_day` | 100 | 150 | A larger part of the gold comes from the days |
| Upgrade prices, level 1 to 5 | 60, 150, 350, 800, 1800 | 100, 250, 550, 1200, 2500 | They were the best buy by far: 9,600 gold on upgrades against 4,100 on recruits |
| `hero_bonus_level_weight` | 0.02 | 0.15 | See "The strength rating" |
| `hero_bonus_sp_kn_weight` | 0.03 | 0.01 | The same |
| `auto_win_exponent` | 2 | 6 | The same |
| Reed Clans at Veyra | 16 Storm Shamans | 22 | The marsh won less often than the forest |

A run now earns about 9,600 gold on top of the first 400 and spends 5,500 on upgrades and 4,000 on recruits. The two or
three unit types it uses most end at upgrade level 2 or 3.

Armies (power is the 4b.4.8 number; own power is what the simulated player brought on average):

| Fight | Before | Now | Enemy / own power |
|---|---|---|---|
| Wolves at the farm | 12 Wolves | 13 Wolves | 0.36 |
| Goblin toll | 20 Goblins | 27 Goblins | 0.36 |
| Chapel bell | 20 Skeletons | 26 Skeletons | 0.37 |
| Meadow bear | 4 Cave Bears, 6 Wolves | 4 Cave Bears, 7 Wolves | 0.47 |
| G1 | 23 Skeletons, 15 Goblins, 7 Wolves | 22 Skeletons, 15 Goblins, 7 Wolves | 0.38 |
| Old Crypt, first fight | 29 Skeletons | 42 Skeletons | 0.39 |
| Old Crypt, boss | 23 Cultists, 15 Skeletons | 30 Cultists, 19 Skeletons | 0.50 |
| Uncle's stand | 13 Swordsmen, 14 Bowmen | 18 Swordsmen, 19 Bowmen | 0.45 |
| Great oak | 20 Cultists, 10 Skeletons | 35 Cultists, 18 Skeletons | 0.52 |
| Griffin nest | 18 Skirmishers, 22 Bowmen | 23 Skirmishers, 29 Bowmen | 0.53 |
| G2 | 16 Swordsmen, 11 Bowmen, 4 Cave Bears | 18 Swordsmen, 12 Bowmen, 4 Cave Bears | 0.55 |
| Sister's ferry | 16 Skirmishers, 13 Cultists | 20 Skirmishers, 16 Cultists | 0.43 |
| Stone circle | 23 Cultists, 12 Skeletons | 33 Cultists, 17 Skeletons | 0.46 |
| Thing in the reeds | 2 Hydras, 24 Goblins | 1 Hydra, 34 Goblins | 0.45 |
| G3 | 17 Swordsmen, 8 Storm Shamans, 14 Cultists | 16 Swordsmen, 7 Storm Shamans, 13 Cultists | 0.42 |
| Buried miners | 50 Goblins, 12 Storm Shamans | 45 Goblins, 11 Storm Shamans | 0.51 |
| Old captain | 28 Swordsmen, 16 Battle Mages | 24 Swordsmen, 14 Battle Mages | 0.49 |
| Dragon's doorstep | 2 Dragons, 15 Goblins | 1 Dragon, 37 Goblins | 0.45 |
| Ember Mine, goblins | 30 Goblins, 12 Wolves | 45 Goblins, 18 Wolves | 0.30 |
| Ember Mine, bears | 5 Cave Bears, 26 Cultists | 8 Cave Bears, 41 Cultists | 0.35 |
| Ember Mine, shamans | 24 Skeletons, 8 Storm Shamans, 16 Cultists | 35 Skeletons, 12 Storm Shamans, 23 Cultists | 0.36 |
| Ember Mine, boss | 7 Cave Bears, 10 Battle Mages, 22 Skeletons | 10 Cave Bears, 14 Battle Mages, 30 Skeletons | 0.46 |
| L1 | 26 Swordsmen, 26 Bowmen | 49 Swordsmen, 49 Bowmen | 0.49 |
| Prison wagon | 30 Swordsmen, 30 Bowmen | 55 Swordsmen, 55 Bowmen | 0.50 |
| L2 | 6 Griffins, 14 Skirmishers, 10 Storm Shamans | 11 Griffins, 26 Skirmishers, 19 Storm Shamans | 0.54 |
| L3 | 2 Hydras, 20 Swordsmen, 10 Battle Mages | 2 Hydras, 52 Swordsmen, 26 Battle Mages | 0.66 |
| Deserters | 2 Hydras, 40 Skeletons, 14 Battle Mages | 2 Hydras, 83 Skeletons, 29 Battle Mages | 0.56 |
| L4 | 4 Griffins, 26 Swordsmen, 14 Battle Mages | 8 Griffins, 53 Swordsmen, 29 Battle Mages | 0.71 |
| Veyra | Castle Lord, Dragon, Hydra, 11 Swordsmen, 10 Battle Mages | Castle Lord, Dragon, Hydra, 86 Swordsmen, 78 Battle Mages | 0.85 |

The two early monster fights lost a monster each: 2 Dragons beat the player in 4 of 11 runs although the flag called them
an even fight. Their texts now speak of one hydra and one dragon.

### The strength rating

The rating behind the threat flags and the auto combat odds did not know that heroes act twice, cast spells and that every
unit has a trait. About 2,100 test battles (the fights of real runs, with 0.4 to 2.1 times the player's power on the other
side) showed that all of this grows with the commander's level, and that the stronger side wins far more reliably than
the odds said. So the level now counts much more and the odds rise much faster. A check with the final numbers:

| Enemy / own power | Fights | Really won | Odds shown |
|---|---|---|---|
| 0.4 to 0.6 | 107 | 100% | 98% |
| 0.6 to 0.8 | 70 | 97% | 89% |
| 0.8 to 1.0 | 92 | 61% | 65% |
| 1.0 to 1.2 | 69 | 32% | 38% |
| 1.2 to 1.4 | 34 | 15% | 23% |
| 1.4 to 1.6 | 49 | 6% | 10% |

What it still gets wrong: hydras, dragons and the Castle Lord are stronger than their power says, and Storm Shamans weaker.
The allies at Veyra also count too much. An even fight there is at about 0.8 instead of 1.0, so auto combat is somewhat
kinder there than fighting it out.

### The tool

`tools/simulate_run.gd` plays whole runs without a screen, with the real rules and data and `BattleAI` on both sides. Its
header lists the options and how the simulated player decides. A run takes about 9 seconds of one processor core; split a
batch over processes with `--first`. `--probe` refights every battle at other strengths and `--report` prints the tables.

```
godot --headless --path . -s tools/simulate_run.gd -- --seeds=50 --first=1 --out=/tmp/runs-0.jsonl
godot --headless --path . -s tools/simulate_run.gd -- --report /tmp/runs-0.jsonl
```

Good to know when changing numbers:

1. **The one long trip home decides a run.** The player makes it before the Ember Mine, on about day 8, and comes back more
   than three times as strong. All 21 runs that had to go home earlier, at G2 or G3, lost, 19 of them at L1 to L3.
2. **Losses carry over.** A fight at half the player's power costs about 5% of the army, one at two thirds about 15%, so
   making one guard stronger also makes everything after it harder.
3. **Small changes at Veyra move the result a lot:** with 12% fewer soldiers there 72% of 60 runs won.
4. Friendly factions count for a third or more of the player's power at Veyra; nearly every run arrives with two.
