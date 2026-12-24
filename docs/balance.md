# Balance of the road (M19-T1): paused, notes only

Paused on 2026-12-24: camilo's new combat notes change the rules measured here (actions per turn, spells and their costs,
one champion at the start, rewards from encounters instead of map finds). **No number in `data/` was changed.** Everything
below was measured under the old rules, so use it for the method and the lessons, not for its values.

## The tool

`tools/simulate_run.gd` plays whole runs without a screen: real walking, days, recruiting, chests, dungeons, XP, card
offers, and every battle with `BattleAI` on both sides. Its header lists the options and how the simulated player decides.
A run takes about 2 seconds; split a batch over processes with `--first`. `--probe` refights each guard and boss with 0.5
to 2 times its army, which shows the real chance of winning against the power rating; `--report` prints the tables.

## What it found under the old rules

1. **The road as it is now is easy and long.** A player who goes home whenever a fight looks too strong won 184 of 200 runs
   and lost no battle: the other 16 stopped at a walking bug (below). But it reached the castle on day 32 on average, after
   3 trips home. By the forest without the dungeons it won 38 of 40; by the marsh the bug stopped 37 of 40.
2. **Trips home decide everything.** Gold is plentiful and a trip restores the whole army, so a patient player always wins.
   The target of 14 to 18 days only makes sense for a player who goes home once. The tool therefore has `--trips=1`.
3. **Losses add up steeply.** On the last stretch a win at 0.5 enemy / own power costs about 15% of the troops, at 0.7
   about 25%, at 0.9 about 40%. So small changes move a lot: with G1, L3 and L4 6 to 10% smaller (and one needless detour
   of the simulated player removed) the runs won went from 33% to 46%.
4. **The odds shown were too low**, because the commander's cards were rated too low. In 3,696 probe battles the player won
   100% of those at 0.6 to 0.8 enemy / own power (67% shown) and 87% at 0.8 to 1.0 (55% shown). And the real curve is
   steeper: beyond 1.4 the player won 14%, with 31% shown.
5. **Level 6**, where tier 3 cards start, is reached in the Ember Mine or on the first guards of the last stretch, so the
   strongest cards are no longer out of reach.
6. **A walking bug, fixed on this branch:** a path touching the corner of a mountain or lake could cost -1 after rounding,
   and the party could then never walk to that target from there (`CORNER_SLACK` in `src/core/overworld_nav.gd`).

## The last set of numbers tried (not merged)

80 runs with both dungeons and one trip home: 48% won, day 16.7 on average at the castle, forest 53% and marsh 43%.
40 runs without the dungeons: 48% won, day 15.9. So the days, the win rate and the routes met the acceptance; the
dungeons did not yet pay off. These are small batches: about 10 points either way.

| What | Now | Tried |
|---|---|---|
| `hero_bonus_sp_kn_weight` | 0.03 | 0.08 |
| `auto_win_exponent` | 2 | 4 |
| Wolves by the start / goblins in the north | 22 / 55 | 28 / 70 |
| G1 | 45 skeleton, 30 goblin, 14 wolf | 48, 32, 16 |
| G2 | 32 skeleton, 26 cultist, 6 cave bear | 28, 24, 6 |
| L1 | 38 skeleton, 24 cultist, 5 cave bear | 42, 26, 5 |
| L3 | 2 hydra, 44 skeleton, 15 battle mage | 2, 40, 14 |
| L4 | 10 cave bear, 6 griffin, 34 cultist | 9, 5, 34 |
| Mine: gallery | 40 goblin, 16 wolf | 34, 12 |
| Mine: hall | 7 cave bear, 35 cultist | 5, 28 |
| Mine: smelter | 32 skeleton, 11 storm shaman, 22 cultist | 24, 9, 19 |
| Mine: boss | 9 cave bear, 14 battle mage, 30 skeleton | 6, 10, 26 |
| Marsh gold | 700, 700, 500 | 600, 600, 400 |
| Forest gold | 300, 300 | 400, 400 |

G3, L2, the castle, the Old Crypt and the other fights beside the road kept their armies.

## When the new rules are in

1. Update the simulated player: two actions for heroes, the new spells and costs (`CARD_RANK`, `_pick_cards`), one
   champion, army equipment, passives and encounter rewards instead of gold, chests and pedestals.
2. Refit the power rating first (`--probe`), because the threat labels, the auto combat odds and the simulated player's own
   decisions use it. The method carries over; 0.08 and 4 do not, since they stand for the old cards.
3. Then size the groups along the road, and check both routes and runs without the dungeons over 200 seeds.
