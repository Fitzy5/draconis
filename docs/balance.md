# Balance of the road (M19-T1)

Measured on 2026-12-25 with the rules of that day: actions per turn, the spell pool, heroes' spells, light and dark
abilities, army upgrades, daily gold, special traits, friendly factions and the story map. The dungeons are balanced as
they are; their puzzles come later. Every number here is in `data/`; no rule changed.

## Result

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

## What changed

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

## The strength rating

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

## The tool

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
