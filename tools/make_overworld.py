#!/usr/bin/env python3
"""Draws the bigger map (M28-T6, M28-T10, ROADMAP 4j.3) and writes data/maps/overworld_03.json.

    python3 tools/make_overworld.py                      write the map
    python3 tools/make_overworld.py --check              only check the file that is there against the plan below
    python3 tools/make_overworld.py --picture out.png    also draw a flat picture of it (needs Pillow)

The plan below (walls, passes, roads, water, objects) is made by hand; woods, ponds and ragged edges are filled in from a
fixed seed, so the same plan always gives the same map. Change the plan and run it again: do not edit the rows of the map
file by hand. The script stops without writing when a rule of data/README.md ("The big map") is broken.
The tiles are hexes (src/core/hex.gd): x counts to the east, y the rows to the south, and odd rows lie half a tile further east.
The plan names tiles; an object at (x, y) stands on the centre of the tile (floor(x), floor(y)). All [PLACEHOLDER].
"""
import argparse
import heapq
import json
import math
import random
import re
import sys
from collections import deque
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"
PATH = DATA / "maps" / "overworld_03.json"
WIDTH, HEIGHT = 168, 56
SEED = 2806
GRASS, FOREST, SWAMP, WATER, MOUNTAIN, ROAD = "gfswmr"
LEGEND = {"g": "grass", "f": "forest", "s": "swamp", "w": "water", "m": "mountain", "r": "road"}
BLOCKED = WATER + MOUNTAIN

MIN_WALKABLE = 0.70
MAX_BARE = 8  # Bare grass is at most this many tiles wide: no square one tile larger is all grass.
MIN_CROSSROADS = 3  # In each region.
MAX_EMPTY = 8.5  # No walkable point is further than this from a place, group or landmark.
MIN_ROAMING, MIN_LANDMARKS = 15, 40
ZONE = 1.5  # RulesConfig.enemy_zone_radius
GROUP_CLEARANCE = 7.5  # A crossroads this close to a guard has no room for a group of its own.
GROUP_SPACING = 6  # Between the homes of two groups, so that the party does not wake both at once.
ROAD_SPACING = 2.2  # From a roaming group to the middle of a road tile: its zone does not close the road.

REGIONS = [("1", "green_fields", "Green Fields"), ("2", "old_forest", "Old Forest"), ("3", "river_marsh", "River Marsh"),
           ("4", "ash_mountains", "Ash Mountains"), ("5", "red_lands", "Red Lands")]

# Mountain walls between the parts of the road: where nobody may walk except through a guard's pass.
WALLS = [
    [(38, 0), (36, 9), (38, 19), (37, 27), (38, 37), (36, 46), (38, 55)],  # Green Fields | the fork
    [(88, 0), (89, 12), (87, 22), (89, 31), (88, 41), (89, 55)],  # forest and marsh | Ash Mountains
    [(127, 0), (129, 13), (127, 24), (127, 38), (129, 48), (128, 55)],  # Ash Mountains | Red Lands
    [(147, 30), (146, 36), (147, 42), (148, 55)],  # first | second stretch
    [(127, 30), (138, 28), (147, 30), (158, 29), (167, 30)],  # second | third stretch
    [(128, 14), (142, 14), (155, 15), (167, 14)],  # third stretch | Veyra
]
# Rocky spines that are only something to walk around: they stand free on every side.
SPINES = [[(103, 17), (106, 24)], [(116, 5), (119, 12)], [(105, 42), (111, 40)], [(121, 44), (120, 50)],
          [(20, 4), (23, 6)], [(138, 5), (140, 7)], [(163, 40), (163, 45)], [(29, 23), (31, 26)]]

# Guards: name -> (tile, direction of the road through the pass).
PASSES = {"g1": ((37, 27), "east"), "g2": ((88, 12), "east"), "g3": ((88, 41), "east"), "l1": ((127, 38), "east"),
          "l2": ((147, 42), "east"), "l3": ((158, 29), "north"), "l4": ((148, 14), "north")}

# The road net. Three or more roads meet at a crossroads (CROSSROADS); a road is a chain of points.
CROSSROADS = {
    "camp_cross": (15, 30), "north_cross": (17, 15), "ford_cross": (26, 30), "mill_cross": (21, 44), "fork": (45, 26),
    "nest_cross": (55, 13), "oak_cross": (68, 14), "ruin_cross": (80, 11),
    "stilt_cross": (54, 40), "ferry_cross": (67, 41), "chapel_cross": (79, 38),
    "tower_cross": (97, 14), "mine_cross": (98, 32), "cinder_cross": (112, 22), "gate_cross": (118, 36),
    "outpost_cross": (135, 40), "abbey_cross": (155, 43), "gallows_cross": (158, 21), "burnt_cross": (147, 22),
}
ROADS = [
    # the main road, and both ways round the fork
    ["camp:8,32", "11,32", "camp_cross", "20,29", "ford_cross", "30,28", "33,27", "g1", "41,27", "fork"],
    ["fork", "47,20", "50,16", "nest_cross", "60,14", "oak_cross", "73,14", "76,12", "ruin_cross", "84,12", "g2",
     "92,12", "tower_cross"],
    ["fork", "46,33", "49,38", "stilt_cross", "59,37", "63,38", "ferry_cross", "71,43", "75,41", "chapel_cross", "83,40",
     "g3", "92,41", "95,37", "mine_cross"],
    ["tower_cross", "95,20", "97,26", "mine_cross", "103,33", "107,28", "cinder_cross", "115,25", "117,30", "gate_cross",
     "122,38", "l1", "131,38", "outpost_cross", "140,42", "l2", "151,42", "abbey_cross", "159,40", "160,36",
     "158,33", "l3", "158,25", "gallows_cross", "153,20", "burnt_cross", "148,18", "l4", "148,10", "151,8",
     "castle:157,10"],
    # side roads, to every place of 4j.4 and round in loops
    ["camp_cross", "13,24", "15,19", "north_cross", "13,11", "8,11"],
    ["north_cross", "22,11", "28,8"],
    ["ford_cross", "24,38", "mill_cross", "17,46", "12,46"],
    ["mill_cross", "26,47", "33,48"],
    ["nest_cross", "56,8", "55,5"],
    ["oak_cross", "71,9", "71,5"],
    ["oak_cross", "68,20", "65,26", "67,33", "ferry_cross", "66,46", "68,51"],
    ["ruin_cross", "81,16", "79,23"],
    ["stilt_cross", "51,45", "51,50"],
    ["chapel_cross", "81,44", "80,50"],
    ["tower_cross", "100,9", "98,5"],
    ["tower_cross", "102,14", "108,17", "cinder_cross"],
    ["mine_cross", "102,38", "106,37"],
    ["gate_cross", "115,42", "113,47"],
    ["outpost_cross", "136,36", "135,33"],
    ["outpost_cross", "134,46", "138,50"],
    ["abbey_cross", "156,48", "160,52"],
    ["gallows_cross", "161,19", "164,20"],
    ["burnt_cross", "140,20", "133,21"],
]
# The road ends where the places stand: name in 4j.4 -> tile. Kept free of woods and water.
PLACE_SITES = {
    "green_fields": {"Old Crypt": (43, 20), "Millbrook mill cellar": (33, 48), "Bandit camp": (28, 8)},
    "old_forest": {"The hollow tower": (71, 5), "Oakwarden ruin": (79, 23), "Wolf cave": (55, 5)},
    "river_marsh": {"The sunken town": (68, 51), "Stilt village": (51, 50), "Drowned chapel": (80, 50)},
    "ash_mountains": {"Ember Mine": (106, 37), "Miners' camp": (113, 47), "Watchtower": (98, 5)},
    "red_lands": {"The burnt town": (133, 21), "Red outpost": (135, 33), "Broken abbey": (160, 52)},
}

# (points, half width) of rivers; a road across one is a ford. (x, y, radius) of lakes.
RIVERS = [([(9, 20), (6, 17), (4, 15)], 0.8), ([(24, 17), (28, 19), (32, 17), (33, 12)], 0.8),
          ([(60, 24), (59, 30), (62, 35), (61, 42), (63, 48), (60, 54)], 1.0), ([(62, 35), (71, 37), (74, 33)], 0.8),
          ([(73, 48), (75, 52)], 1.0), ([(121, 14), (122, 19)], 0.9), ([(131, 7), (134, 10)], 0.7)]
LAKES = [(10, 21, 2.6), (23, 17, 2.4), (9, 40, 1.8), (30, 41, 2.2), (41, 48, 2.0), (43, 8, 2.2), (60, 23, 2.0), (76, 6, 1.8),
         (74, 32, 2.6), (57, 47, 2.0), (73, 47, 2.2), (47, 45, 1.7), (84, 47, 1.7), (121, 13, 1.8), (93, 48, 1.7),
         (152, 36, 1.6), (164, 25, 1.4), (131, 51, 1.6)]
# Hedges round fields, with gaps: (x, y, width, height).
FIELDS = [(3, 24, 7, 5), (14, 34, 7, 5), (27, 34, 7, 5), (7, 48, 8, 5), (24, 50, 8, 4), (5, 4, 7, 4), (30, 11, 5, 5), (9, 13, 6, 5),
          (137, 32, 7, 5), (149, 50, 6, 4), (130, 44, 5, 5)]

# Share of open ground turned into woods and mud, region by region.
WOODS = {"1": 0.13, "2": 0.50, "3": 0.10, "4": 0.13, "5": 0.16}
MUD = {"3": 0.42}


def landmark(x, y, look, name, text):
    return {"type": "landmark", "pos": (x, y), "landmark_id": look, "name": name, "text": text}


def settlement(x, y, look, name, text, freed_by, freed_text):
    """A landmark that House Corvane holds until the encounter `freed_by` is won. Its looks are <look>_held and <look>_freed."""
    return {**landmark(x, y, look + "_held", name, text),
            "freed_by": freed_by, "freed_look": look + "_freed", "freed_text": freed_text}


def encounter(x, y, encounter_id):
    return {"type": "encounter", "pos": (x, y), "encounter_id": encounter_id}


def entrance(x, y, dungeon_id):
    return {"type": "dungeon_entrance", "pos": (x, y), "dungeon_id": dungeon_id}


def guard(name, army, tier=1, figures=None, stretch=0):
    x, y = PASSES[name][0]
    entry = {"type": "enemy_group", "pos": (x, y), "enemies": figures or list(army), "army": army, "guard": name}
    if tier > 1:
        entry["reward_tier"] = tier
    if stretch:
        entry["stretch"] = stretch
    return entry


def group(x, y, army):
    return {"type": "enemy_group", "pos": (x, y), "enemies": list(army), "army": army}


# Append at the end: tests and older saves count on the order.
OBJECTS = [
    {"type": "town", "pos": (7.5, 33.4)},
    encounter(19.6, 26.4, "wolves_at_the_farm"),
    encounter(22.4, 39.5, "goblin_toll"),
    encounter(8.4, 9.6, "chapel_bell"),
    encounter(23.5, 7.6, "meadow_bear"),
    landmark(11.6, 44.4, "village", "Millbrook", "The baker counts the soldiers twice, and then the loaves."),
    landmark(30.5, 33.3, "farm", "A roadside farm", "The scarecrow wears an old Company coat."),
    landmark(6.5, 26.6, "farm", "Westfield farm", "Good soil, a bad fence and a dog that knows it."),
    landmark(19.4, 17.5, "chapel", "The wayside chapel", "Travellers leave a candle here. Somebody else collects them."),
    guard("g1", {"goblin_chief": 1, "skeleton": 34, "goblin": 23, "wolf": 11}),
    entrance(43.5, 20.4, "dungeon_01"),
    encounter(60.5, 12.4, "uncles_stand"),
    encounter(70.4, 20.6, "great_oak"),
    encounter(62.6, 4.4, "griffin_nest"),
    landmark(51.4, 18.4, "watch_platform", "An Oakwarden lookout", "Whoever stands up there saw you an hour ago."),
    landmark(73.5, 8.5, "great_oak", "The elder oak", "A green flag marks it. No axe has touched it in three hundred years."),
    landmark(83.5, 4.6, "watch_platform", "The north lookout",
             "From the top you can see the Ash Mountains, and on a clear day their smoke."),
    guard("g2", {"red_captain": 1, "swordsman": 15, "bowman": 10, "cave_bear": 3}, 2),
    encounter(64.6, 43.5, "sisters_ferry"),
    encounter(75.5, 44.5, "stone_circle"),
    encounter(56.4, 51.4, "thing_in_the_reeds"),
    landmark(53.5, 48.4, "stilt_houses", "Houses on stilts", "The ladders are pulled up. Supper smells of fish."),
    landmark(82.4, 34.5, "stone_circle", "The sunken stones",
             "Seven stand and one lies down. The Reed Clans say it is resting."),
    landmark(70.6, 32.6, "jetty", "The long jetty", "The canoes are tied with a knot that only the Reed Clans can undo."),
    guard("g3", {"storm_caller": 1, "swordsman": 14, "storm_shaman": 7, "cultist": 12}, 2),
    entrance(106.5, 37.5, "dungeon_02"),
    encounter(105.5, 6.5, "buried_miners"),
    encounter(114.6, 17.6, "old_captain"),
    encounter(108.5, 47.4, "dragons_doorstep"),
    settlement(109.5, 6.5, "mining_village", "Cinder Row", "House Corvane counts the carts of ore. Nobody counts the miners.",
               "buried_miners", "Everything here is grey except the lamps, and tonight they are all lit."),
    landmark(122.5, 32.0, "refugees", "People from Veyra", "They left in one night with what fits on one cart."),
    guard("l1", {"red_captain": 1, "swordsman": 78, "bowman": 78}, 2, stretch=1),
    guard("l2", {"griffin_marshal": 1, "griffin": 11, "skirmisher": 29, "storm_shaman": 20}, 2, stretch=2),
    guard("l3", {"general_varga": 1, "hydra": 2, "swordsman": 48, "battle_mage": 24}, 2, stretch=3),
    guard("l4", {"chancellor_merrin": 1, "griffin": 6, "swordsman": 38, "battle_mage": 21}, 2, stretch=4),
    encounter(140.5, 45.0, "prison_wagon"),
    encounter(153.5, 23.5, "deserters"),
    landmark(132.5, 42.5, "burnt_farm", "A burnt farm", "The gate is still locked."),
    landmark(138.5, 51.0, "burnt_farm", "What is left of Southfield", "The tax collector came first, and then the soldiers."),
    landmark(151.5, 39.6, "red_banners", "Banners of House Corvane", "New cloth on old poles."),
    landmark(164.5, 18.4, "red_banners", "Red banners",
             "Somebody has thrown mud at them, as high as an arm can throw."),
    landmark(146.5, 9.5, "red_banners", "The city's welcome", "The paint on the new coat of arms has not dried yet."),
    {"type": "red_castle", "pos": (157.5, 7.6), "enemies": ["castle_lord", "dragon", "hydra", "battle_mage"],
     "army": {"castle_lord": 1, "dragon": 1, "hydra": 1, "swordsman": 114, "battle_mage": 104}},
    entrance(33.5, 48.4, "millbrook_cellar"),
    entrance(28.5, 8.4, "bandit_camp"),
    entrance(71.5, 5.4, "hollow_tower"),
    entrance(79.5, 23.4, "oakwarden_ruin"),
    entrance(55.5, 5.4, "wolf_cave"),
    entrance(68.5, 51.4, "sunken_town"),
    entrance(51.5, 50.4, "stilt_village"),
    entrance(80.5, 50.4, "drowned_chapel"),
    entrance(113.5, 47.4, "miners_camp"),
    entrance(98.5, 5.4, "watchtower"),
    entrance(133.5, 21.4, "burnt_town"),
    entrance(135.5, 33.4, "red_outpost"),
    entrance(160.5, 52.4, "broken_abbey"),
]
# A group on every crossroads but the one next to the base. Power about 1,300 in the Green Fields (2,400 at the
# fork), 2,700 to 3,400 up to the passes, 3,700 to 6,200 in the mountains, 5,800 to 7,500 in the Red Lands (docs/balance.md).
CROSSROADS_GROUPS = {
    "ford_cross": {"goblin": 18, "wolf": 6}, "north_cross": {"skeleton": 28}, "mill_cross": {"goblin": 30},
    "fork": {"swordsman": 21, "bowman": 17},
    "nest_cross": {"skirmisher": 28, "bowman": 28}, "oak_cross": {"cultist": 40, "skeleton": 25},
    "ruin_cross": {"swordsman": 26, "bowman": 26},
    "stilt_cross": {"cultist": 32, "goblin": 28}, "ferry_cross": {"storm_shaman": 12, "goblin": 37},
    "chapel_cross": {"swordsman": 19, "storm_shaman": 14},
    "tower_cross": {"goblin": 62, "wolf": 17}, "mine_cross": {"goblin": 63, "storm_shaman": 18},
    "cinder_cross": {"swordsman": 33, "battle_mage": 14}, "gate_cross": {"swordsman": 54, "bowman": 43},
    "outpost_cross": {"swordsman": 47, "bowman": 44}, "abbey_cross": {"swordsman": 58, "battle_mage": 34},
    "gallows_cross": {"griffin": 13, "skirmisher": 34}, "burnt_cross": {"swordsman": 61, "storm_shaman": 33},
}
NO_GROUP = ["camp_cross"]
# Groups beside the roads and near the places, a little weaker than those on the crossroads.
ROAMING = [
    group(31.5, 16.4, {"goblin": 26}),
    group(19.5, 52.4, {"wolf": 15}),
    group(12.5, 5.5, {"skeleton": 25}),
    group(51.5, 8.5, {"wolf": 37}),
    group(59.5, 19.5, {"cave_bear": 11, "wolf": 6}),
    group(75.5, 21.5, {"skirmisher": 24, "bowman": 24}),
    group(56.5, 46.6, {"cultist": 62}),
    group(70.5, 48.5, {"hydra": 1, "goblin": 53}),
    group(83.5, 50.5, {"skeleton": 37, "storm_shaman": 11}),
    group(93.5, 25.5, {"wolf": 52}),
    group(117.5, 46.5, {"goblin": 61, "cave_bear": 8}),
    group(115.5, 8.5, {"griffin": 15}),
    group(138.5, 47.0, {"skeleton": 92, "battle_mage": 22}),
    group(163.5, 48.5, {"hydra": 2, "cultist": 99}),
    group(136.5, 25.5, {"swordsman": 64, "acolyte": 32}),
    group(135.8, 9.6, {"griffin": 14, "bowman": 48}),
]
OBJECTS += [group(*(c + 0.5 for c in CROSSROADS[name]), army) for name, army in CROSSROADS_GROUPS.items()] + ROAMING

# The armies above were sized when Jan reached level 12 here. Now this map ends around level 6 and soldiers gain few traits,
# so every army is this share of its size (docs/balance.md): by guard, else by how far east it stands.
GUARD_SHARES = {"g1": 0.7, "g2": 0.5, "g3": 0.5, "l1": 0.32, "l2": 0.35, "l3": 0.22, "l4": 0.12, "castle": 0.38}
AREA_SHARES = [(48, 0.85), (91, 0.65), (128, 0.45), (999, 0.35)]
for entry in OBJECTS:
    if "army" in entry:
        name = "castle" if entry["type"] == "red_castle" else entry.get("guard")
        share = GUARD_SHARES[name] if name else next(part for east, part in AREA_SHARES if entry["pos"][0] < east)
        entry["army"] = {unit: count if count < 3 else max(1, round(count * share)) for unit, count in entry["army"].items()}
OBJECTS += [
    landmark(6.5, 48.5, "windmill", "Miller's Hill", "The sails turn all night. Nobody has asked the miller why."),
    landmark(4.5, 12.5, "graves", "The old graveyard", "The newest stone has no name yet, and the hole is still open."),
    landmark(5.5, 5.5, "old_camp", "A cold camp", "The ashes are a week old. The boots by the fire are not."),
    landmark(6.5, 38.5, "fishing_spot", "The quiet pond",
             "He has sat here since morning. The bucket is empty, and he is content."),
    landmark(16.5, 36.5, "farm", "Lantern field", "The Company's own pumpkins. Nobody in the Company admits to liking pumpkin."),
    landmark(40.6, 5.0, "fishing_spot", "Heron water", "Two fishermen share the bank and have not spoken in nine years."),
    landmark(44.5, 40.5, "supply_carts", "A stopped wagon train",
             "Red paint on the wheels. The horses were worth more than the load."),
    landmark(40.5, 51.4, "old_walls", "The first watchtower", "It guarded a border that has moved three times since."),
    landmark(32.5, 21.5, "wayside_well", "The coin well", "Every traveller throws one in. The bottom is clean."),
    landmark(35.0, 42.5, "woodcutters", "The hedge cutters", "The hedge grows faster than they do. They are paid by the day."),
    landmark(57.2, 28.2, "woodcutters", "The last woodcutters",
             "They cut only what has fallen. The Oakwardens count the stumps."),
    landmark(74.5, 28.5, "graves", "Graves under the pines",
             "Oakwarden graves have no stones, so these belong to somebody else."),
    landmark(84.5, 20.5, "old_walls", "A wall in the wood", "The trees have been taking it apart for a hundred years, politely."),
    landmark(51.5, 35.5, "wayside_well", "The last dry ground",
             "The sign points into the marsh. Somebody has scratched out the distance."),
    landmark(75.5, 35.8, "fishing_spot", "The eel catcher", "The eels fetch a good price in Veyra, or they did a month ago."),
    landmark(91.6, 4.5, "old_camp", "Smugglers' hollow", "Empty crates, and a list of guards who can be paid."),
    landmark(96.8, 48.0, "mining_village", "Lower Cinder", "The shaft is shut. The tavern is not."),
    landmark(102.5, 52.5, "old_camp", "The prospector's tent", "He left a note: back by noon. It does not say which day."),
    landmark(124.5, 7.5, "old_walls", "The broken customs house", "The scales still stand. Something has eaten the ledger."),
    landmark(123.5, 19.8, "fishing_spot", "The warm lake", "The water steams in winter. Nothing in it is worth cooking."),
    landmark(107.4, 22.2, "graves", "Miners' rest", "The names are on the lamps, and the lamps are lit every evening."),
    landmark(123.5, 52.5, "woodcutters", "Pit prop yard", "Every beam holds up a mountain, says the foreman, and spits."),
    landmark(113.5, 28.0, "supply_carts", "Carts from the south", "The harness is cut. They left in a hurry, and on foot."),
    landmark(165.6, 35.2, "old_walls", "The hermit's wall", "He moved out when the soldiers moved in."),
    landmark(152.5, 49.5, "burnt_farm", "Hallam's farm", "Somebody has come back to water the one field that did not burn."),
    landmark(147.4, 4.4, "wayside_well", "The pilgrims' well", "The last water before the city, sold by the cup."),
    landmark(163.5, 4.5, "red_banners", "Banners under the wall", "The wind has torn them to the length of a flag of truce."),
    landmark(138.2, 3.4, "old_camp", "A camp of the city guard", "They wait for an order from a lord who is gone."),
    landmark(142.5, 31.8, "supply_carts", "Tax carts",
             "Three carts of grain, and nobody in sight who is thin enough to need it."),
    landmark(141.5, 17.8, "graves", "The gallows field", "The Red Lands bury their judges and their thieves side by side."),
    settlement(73.5, 18.5, "tree_village", "Highbough", "Every door has a red ribbon on it. Behind the doors nobody is home.",
               "great_oak", "The Oakwardens have come down from the trees. Somebody is already arguing about the roof."),
    settlement(78.5, 46.5, "stilt_houses", "Lowwater", "The boats are gone, and so are the people. The red banners stay dry.",
               "stone_circle", "The Reed Clans are back, and every boat has a lamp."),
]
PARTY_START = (5, 34)
# Free ground around each kind of object, in tiles from its centre.
CLEARING = {"town": 3.4, "red_castle": 5.6}


class Noise:
    """Smooth noise from a seed: about 0..1, with a lump every `scale` tiles."""

    def __init__(self, seed, scale):
        self.seed, self.scale = seed, scale

    def _corner(self, x, y):
        return random.Random(f"{self.seed}/{x}/{y}").random()

    def at(self, x, y):
        x, y = x / self.scale, y / self.scale
        left, top = math.floor(x), math.floor(y)
        fx, fy = (t * t * (3 - 2 * t) for t in (x - left, y - top))
        upper = self._corner(left, top) * (1 - fx) + self._corner(left + 1, top) * fx
        lower = self._corner(left, top + 1) * (1 - fx) + self._corner(left + 1, top + 1) * fx
        return upper * (1 - fy) + lower * fy


def tiles():
    return ((x, y) for y in range(HEIGHT) for x in range(WIDTH))


def inside(x, y):
    return 0 <= x < WIDTH and 0 <= y < HEIGHT


def centre(tile):
    """In world units, as OverworldNav.tile_centre: rows are 1 apart."""
    return tile[0] + 0.5 + 0.5 * (tile[1] & 1), tile[1] + 0.5


def tile_of(point):
    """The hex a point is on: the one with the nearest centre, on regular hexes."""
    row = math.floor(point[1] - 0.5)
    near = [(math.floor(point[0] - 0.5 * (y & 1)), y) for y in (row, row + 1)]
    return min(near, key=lambda t: (centre(t)[0] - point[0]) ** 2 + 0.75 * (centre(t)[1] - point[1]) ** 2)


def neighbours(tile):
    """The 6 tiles around a tile, clockwise from the east."""
    x, y = tile
    odd = y & 1
    return [(x + 1, y), (x + odd, y + 1), (x + odd - 1, y + 1), (x - 1, y), (x + odd - 1, y - 1), (x + odd, y - 1)]


for _entry in OBJECTS:  # Everything stands on the centre of its tile.
    _entry["pos"] = centre(tuple(math.floor(c) for c in _entry["pos"]))


def distance_to_chain(point, chain):
    best = math.inf
    for (ax, ay), (bx, by) in zip(chain, chain[1:]):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((point[0] - ax) * dx + (point[1] - ay) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(point[0] - ax - t * dx, point[1] - ay - t * dy))
    return best


def road_points(road):
    points = []
    for name in road:
        if name in CROSSROADS:
            points.append(CROSSROADS[name])
        elif name in PASSES:
            # Straight through the pass, or its walls would be cut.
            (x, y), direction = PASSES[name]
            ends = [(x - 3, y), (x + 3, y)] if direction == "east" else [(x, y + 3), (x, y - 3)]
            points += ends
        else:
            x, y = name.split(":")[-1].split(",")
            points.append((int(x), int(y)))
    return points


def curve(points):
    """A smooth line through the points (Catmull-Rom), as many short steps."""
    ends = [points[0]] + points + [points[-1]]
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        steps = max(1, int(math.dist(b, c) * 8))
        for step in range(steps + 1):
            t = step / steps
            yield tuple(0.5 * (2 * b[i] + (c[i] - a[i]) * t + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * t * t
                               + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * t ** 3) for i in (0, 1))


def road_tiles():
    """Every road tile, joined side by side, one tile wide."""
    placed = {tile_of(point) for road in ROADS for point in curve([centre(p) for p in road_points(road)])}
    # Three road tiles that all touch: one of them goes when the rest still joins up.
    keep = {tuple(p) for p in CROSSROADS.values()} | {road_points(road)[i] for road in ROADS for i in (0, -1)}
    for tile in sorted(placed):
        around = [n in placed for n in neighbours(tile)]
        runs = sum(here and not before for here, before in zip(around, around[-1:] + around))
        if tile not in keep and sum(around) >= 2 and runs == 1:
            placed.discard(tile)
    return placed


def region_letter(x, y):
    bend = (Noise(SEED + 1, 7).at(x, y) - 0.5) * 6
    if x + 0.5 < 50 + bend:  # The fork is still in the Green Fields: whoever takes one way must not set foot in the other.
        return "1"
    if is_west_of(x, y, WALLS[1]):
        return "2" if y + 0.5 < 28 + (Noise(SEED + 2, 8).at(x, y) - 0.5) * 9 else "3"
    return "4" if is_west_of(x, y, WALLS[2]) else "5"


def is_west_of(x, y, wall):
    """True west of a wall that runs from north to south."""
    for (ax, ay), (bx, by) in zip(wall, wall[1:]):
        if ay <= y + 0.5 <= by or (by == HEIGHT - 1 and y + 0.5 > by):
            return x + 0.5 < ax + (bx - ax) * (y + 0.5 - ay) / (by - ay) + 0.5
    return False


def build():
    rng = random.Random(SEED)
    regions = {tile: region_letter(*tile) for tile in tiles()}
    land = {}
    # 1. The open ground: woods and mud in lumps, as much of each as WOODS and MUD say.
    lumps = Noise(SEED + 3, 4.5)
    fine = Noise(SEED + 4, 1.7)
    wet = Noise(SEED + 5, 5.5)
    score = {tile: lumps.at(*tile) * 0.75 + fine.at(*tile) * 0.25 for tile in tiles()}
    mud = {tile: wet.at(*tile) * 0.75 + fine.at(tile[0] + 500, tile[1]) * 0.25 for tile in tiles()}
    for letter, _id, _name in REGIONS:
        own = [tile for tile in tiles() if regions[tile] == letter]
        for tile in own:
            land[tile] = GRASS
        for field, shares, kind in ((mud, MUD, SWAMP), (score, WOODS, FOREST)):
            for tile in sorted(own, key=lambda t: (-field[t], t))[:int(len(own) * shares.get(letter, 0.0))]:
                land[tile] = kind
    # 2. Hedges round the fields, with a gap in the middle of each side and here and there.
    for left, top, width, height in FIELDS:
        for x in range(left, left + width):
            for y in range(top, top + height):
                on_side, on_end = y in (top, top + height - 1), x in (left, left + width - 1)
                gap = (on_side and abs(x - left - width // 2) < 1) or (on_end and abs(y - top - height // 2) < 1)
                land[x, y] = FOREST if (on_side or on_end) and not gap and rng.random() < 0.9 else GRASS
    # 3. Water, 4. rock.
    edge = Noise(SEED + 6, 2.2)
    for tile in tiles():
        point = centre(tile)
        wobble = (edge.at(*tile) - 0.5) * 1.3
        if any(math.dist(point, centre(lake[:2])) + wobble < lake[2] for lake in LAKES) \
                or any(distance_to_chain(point, [centre(p) for p in chain]) + wobble * 0.4 < half for chain, half in RIVERS):
            land[tile] = WATER
        if any(distance_to_chain(point, [centre(p) for p in chain]) + wobble * 0.6 < 0.9 for chain in SPINES):
            land[tile] = MOUNTAIN
    # 5. The road, with firm ground beside it.
    road = road_tiles()
    for tile in road:
        for near in neighbours(tile):
            if land[near] == MOUNTAIN:
                land[near] = GRASS
        if land[tile] in BLOCKED:
            land[tile] = GRASS
    # 6. Room for everything that stands on the map.
    for entry in OBJECTS:
        _clear(land, entry["pos"], CLEARING.get(entry["type"], 1.6))
    for sites in PLACE_SITES.values():
        for tile in sites.values():
            _clear(land, centre(tile), 1.8)
    _clear(land, centre(PARTY_START), 1.6)
    for tile in road:
        land[tile] = ROAD
    _break_up_bare_grass(land, rng)
    # 7. The walls and the rim go on top of all that, and last of all the passes through them.
    for tile in tiles():
        point = centre(tile)
        wobble = (edge.at(tile[0] + 300, tile[1]) - 0.5) * 1.0
        rim = min(point[0], point[1], WIDTH - point[0], HEIGHT - point[1])
        if rim < 1 or rim < 1 + (edge.at(tile[0], tile[1] + 300) - 0.35) * 2.6 and land[tile] != ROAD:
            if rim < 1 or all(math.dist(point, e["pos"]) > 2.2 for e in OBJECTS):
                land[tile] = MOUNTAIN
        if any(distance_to_chain(point, [centre(p) for p in wall]) + wobble < 1.45 for wall in WALLS):
            land[tile] = MOUNTAIN
    for (x, y), direction in PASSES.values():
        for along in range(-3, 4):
            for across in range(-3, 4):
                tile = (x + along, y + across) if direction == "east" else (x + across, y + along)
                if across in (-1, 0):  # the pass is the two tiles whose middle line is at y (or x)
                    land[tile] = ROAD if across == 0 and tile in road else GRASS
                elif abs(along) <= 2 and across in (-3, -2, 1, 2):
                    land[tile] = MOUNTAIN
    _fill_pockets(land)
    return land, regions


def _clear(land, point, radius):
    for tile in tiles():
        if math.dist(centre(tile), point) < radius and land[tile] in BLOCKED + FOREST:
            land[tile] = GRASS


def _bare_squares(land, size):
    """(x, y) of every size x size square that is all grass, by the usual largest-square table."""
    table = {}
    for x, y in tiles():
        table[x, y] = 0 if land[x, y] != GRASS else 1 + min(table.get((x - 1, y), 0), table.get((x, y - 1), 0),
                                                            table.get((x - 1, y - 1), 0))
        if table[x, y] >= size:
            yield x - size + 1, y - size + 1


def _break_up_bare_grass(land, rng):
    """Puts a small wood in the middle of every meadow that is too wide. Runs a little under the limit, so there is
    always something to walk around or between."""
    size = MAX_BARE - 1
    while True:
        square = next(_bare_squares(land, size), None)
        if square is None:
            return
        x, y = square[0] + rng.randint(2, size - 3), square[1] + rng.randint(2, size - 3)
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                if (i == 0 and j == 0) or rng.random() < (0.75 if i == 0 or j == 0 else 0.35):
                    if land[x + i, y + j] == GRASS:
                        land[x + i, y + j] = FOREST


def _fill_pockets(land):
    """Ground nobody can reach becomes rock."""
    reached = _flood(land, [])
    for tile in tiles():
        if land[tile] not in BLOCKED and tile not in reached:
            land[tile] = MOUNTAIN


def _flood(land, closed, regions=None, shut=""):
    """Tiles that can be walked to from the start.
    `closed`: names of guards that let nobody onto the tiles around them. `shut`: letters of regions that are shut."""
    walls = {tile for name in closed for tile in [PASSES[name][0]] + neighbours(PASSES[name][0])}
    seen, todo = {PARTY_START}, deque([PARTY_START])
    while todo:
        for tile in neighbours(todo.popleft()):
            if tile in seen or not inside(*tile) or land[tile] in BLOCKED or tile in walls:
                continue
            if regions and regions[tile] in shut:
                continue
            seen.add(tile)
            todo.append(tile)
    return seen


def crossroads_in(land):
    """Road tiles where three or more roads meet, one per meeting."""
    found = []
    for x, y in tiles():
        if land[x, y] == ROAD and sum(land.get(n) == ROAD for n in neighbours((x, y))) >= 3:
            if all(math.dist((x, y), other) > 3 for other in found):
                found.append((x, y))
    return found


def check(land, regions):
    """Problems of the map, and prints its numbers."""
    problems = []
    walkable = sum(land[tile] not in BLOCKED for tile in tiles()) / (WIDTH * HEIGHT)
    print(f"walkable {walkable:.1%}, " + ", ".join(
        f"{name} {sum(land[t] == letter for t in tiles()) / (WIDTH * HEIGHT):.1%}" for letter, name in LEGEND.items()))
    if walkable < MIN_WALKABLE:
        problems.append(f"only {walkable:.1%} can be walked on")
    for square in _bare_squares(land, MAX_BARE + 1):
        problems.append(f"bare grass more than {MAX_BARE} wide at {square}")
    crossings = crossroads_in(land)
    guards = {name: centre(tile) for name, (tile, _) in PASSES.items()}
    for letter, _id, name in REGIONS:
        own = [c for c in crossings if regions[c] == letter]
        print(f"{name}: crossroads {own}")
        if len(own) < MIN_CROSSROADS:
            problems.append(f"{name} has {len(own)} crossroads")
    for name, tile in CROSSROADS.items():
        if min(math.dist(tile, c) for c in crossings) > 3:
            problems.append(f"no crossroads at {name}")
        for guard_name, pos in guards.items():
            if math.dist(centre(tile), pos) < GROUP_CLEARANCE:
                problems.append(f"{name} is too close to {guard_name}")
    everything = _flood(land, [])
    seen_tiles = set()
    for entry in OBJECTS:
        tile, what = tile_of(entry["pos"]), entry.get("name") or entry.get("encounter_id") or entry.get("guard") or entry["type"]
        if tile in seen_tiles or tile not in everything:
            problems.append(f"{what} at {tile} cannot be reached or shares its tile")
        seen_tiles.add(tile)
        if entry["type"] in ("encounter", "landmark") and land[tile] == ROAD:
            problems.append(f"{what} stands on the road")
    for region_id, sites in PLACE_SITES.items():
        letter = next(r[0] for r in REGIONS if r[1] == region_id)
        for name, tile in sites.items():
            if tile not in everything or regions[tile] != letter:
                problems.append(f"the site of {name} is not in {region_id} or cannot be reached")
    # No way round a guard. tests/unit/test_road_map.gd looks closer, with the real zones.
    castle = tile_of(next(e for e in OBJECTS if e["type"] == "red_castle")["pos"])
    for closed, shut in (["g1"], ""), (["l1"], ""), (["l2"], ""), (["l3"], ""), (["l4"], ""), (["g2", "g3"], ""), \
            (["g2"], "3"), (["g3"], "2"):
        if castle in _flood(land, closed, regions, shut):
            problems.append(f"a way leads past {closed}, with region {shut or 'none'} shut")
    for shut in "23":
        if castle not in _flood(land, [], regions, shut):
            problems.append(f"no way to the castle with region {shut} shut")
    empty = [t for t in everything if min(math.dist(centre(t), e["pos"]) for e in OBJECTS) > MAX_EMPTY]
    if empty:
        problems.append(f"{len(empty)} tiles are more than {MAX_EMPTY} from anything, such as {sorted(empty)[::40]}")
    return problems + check_groups(land)


def check_groups(land):
    """Problems of what stands on the crossroads and roams beside the roads."""
    problems = []
    landmarks = [e for e in OBJECTS if e["type"] == "landmark"]
    entrances = [e["pos"] for e in OBJECTS if e["type"] == "dungeon_entrance"]
    print(f"{len(entrances)} places, {len(CROSSROADS_GROUPS)} groups at crossroads, {len(ROAMING)} roaming, "
          f"{len(landmarks)} landmarks")
    for sites in PLACE_SITES.values():
        for name, tile in sites.items():
            if tile not in map(tile_of, entrances):
                problems.append(f"{name} has no entrance")
    if set(CROSSROADS_GROUPS) | set(NO_GROUP) != set(CROSSROADS):
        problems.append(f"crossroads without a group: {set(CROSSROADS) - set(CROSSROADS_GROUPS) - set(NO_GROUP)}")
    if len(ROAMING) < MIN_ROAMING or len(landmarks) < MIN_LANDMARKS:
        problems.append("too few roaming groups or landmarks")
    if len({e["name"] for e in landmarks}) < len(landmarks):
        problems.append("two landmarks share a name")
    groups = [e for e in OBJECTS if e["type"] == "enemy_group"]
    for i, one in enumerate(groups):
        for other in groups[:i]:
            if math.dist(one["pos"], other["pos"]) < GROUP_SPACING:
                problems.append(f"the groups at {one['pos']} and {other['pos']} stand too close")
    road = [centre(tile) for tile in tiles() if land[tile] == ROAD]
    town = next(e["pos"] for e in OBJECTS if e["type"] == "town")
    guards = [e["pos"] for e in groups if "guard" in e]
    for entry in groups:
        if "guard" in entry:
            continue
        # Two zones away is where the party, stopped by a guard, could be touched by this group too.
        targets = [town] + (guards if entry in ROAMING else [])
        for target in targets:
            if any(math.dist(centre(tile), target) <= 2 * ZONE for tile in _chase_reach(land, entry)):
                problems.append(f"the group at {entry['pos']} can chase as far as {target}")
        if entry in ROAMING and min(math.dist(entry["pos"], point) for point in road) < ROAD_SPACING:
            problems.append(f"the roaming group at {entry['pos']} stands on the road")
    return problems


def _number(path, name):
    return float(re.search(rf"^{name} = ([\d.]+)", (DATA / path).read_text(), re.M).group(1))


def _chase_reach(land, entry):
    """Tiles a group can chase the party to with a day's movement points (EnemyMarch, ROADMAP 4j.2)."""
    rules = "rules/default_rules.tres"
    costs = {letter: float(re.search(rf'&"{name}": ([\d.]+)', (DATA / rules).read_text().split("move_costs", 1)[1]).group(1))
             for letter, name in LEGEND.items() if letter not in BLOCKED}
    pivot, clamp = _number(rules, "march_mov_pivot"), _number(rules, "march_mov_clamp")
    slowest = min(_number(f"units/{unit}.tres", "mov") for unit in entry["army"])
    faster = max(-clamp, min(clamp, slowest - pivot))
    points = _number(rules, "march_points_base") + _number(rules, "march_points_per_mov") * faster
    leash = _number(rules, "march_home_distance") + 1  # It turns back at the first step beyond.
    start = tile_of(entry["pos"])
    spent, todo = {start: 0.0}, [(0.0, start)]
    while todo:
        cost, here = heapq.heappop(todo)
        for tile in neighbours(here):
            if not inside(*tile) or land[tile] in BLOCKED or math.dist(centre(tile), entry["pos"]) > leash:
                continue
            total = cost + (costs[land[here]] + costs[land[tile]]) / 2
            if total <= points and total < spent.get(tile, math.inf):
                spent[tile] = total
                heapq.heappush(todo, (total, tile))
    return spent


def write(land, regions):
    def quoted(rows):
        return ",\n".join(f'    "{row}"' for row in rows)

    def objects():
        for entry in OBJECTS:
            out = {"type": entry["type"], "tile": list(tile_of(entry["pos"]))}
            out.update({key: value for key, value in entry.items() if key not in out and key != "pos"})
            yield "    " + json.dumps(out)

    lines = ["{", '  "id": "overworld_03",', f'  "width": {WIDTH},', f'  "height": {HEIGHT},',
             f'  "legend": {json.dumps(LEGEND)},', f'  "party_start": {json.dumps(list(PARTY_START))},',
             '  "start_resources": {"gold": 0},', '  "rows": [',
             quoted("".join(land[x, y] for x in range(WIDTH)) for y in range(HEIGHT)), "  ],", '  "regions": [',
             ",\n".join("    " + json.dumps({"letter": letter, "id": region_id, "name": name})
                        for letter, region_id, name in REGIONS), "  ],", '  "region_rows": [',
             quoted("".join(regions[x, y] for x in range(WIDTH)) for y in range(HEIGHT)), "  ],", '  "objects": [',
             ",\n".join(objects()), "  ]", "}"]
    PATH.write_text("\n".join(lines) + "\n")


def draw(land, regions, path):
    from PIL import Image, ImageDraw
    size = 11
    ground = {"1": (86, 120, 60), "2": (52, 84, 56), "3": (84, 92, 58), "4": (92, 92, 108), "5": (120, 66, 54)}
    fixed = {WATER: (60, 100, 160), MOUNTAIN: (45, 40, 44), ROAD: (205, 170, 110)}
    image = Image.new("RGB", (WIDTH * size + size // 2, HEIGHT * size))
    pen = ImageDraw.Draw(image)
    for (x, y), kind in land.items():
        color = fixed.get(kind) or ground[regions[x, y]]
        if kind == FOREST:
            color = tuple(int(c * 0.62) for c in color)
        elif kind == SWAMP:
            color = tuple(int(c * 0.5 + d * 0.5) for c, d in zip(color, (62, 92, 96)))
        left = x * size + (y & 1) * (size // 2)
        pen.rectangle([left, y * size, left + size - 1, y * size + size - 1], fill=color)
    marks = {"enemy_group": (230, 50, 40), "red_castle": (255, 0, 0), "encounter": (240, 150, 40), "town": (255, 255, 255),
             "dungeon_entrance": (190, 110, 240), "landmark": (240, 230, 160)}
    for entry in OBJECTS:
        x, y = (c * size for c in entry["pos"])
        pen.ellipse([x - 9, y - 9, x + 9, y + 9], fill=marks[entry["type"]], outline=(0, 0, 0))
    for sites in PLACE_SITES.values():
        for tile in sites.values():
            x, y = (c * size for c in centre(tile))
            pen.rectangle([x - 14, y - 14, x + 14, y + 14], outline=marks["dungeon_entrance"], width=2)
    image.save(path)


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--check", action="store_true")
    options.add_argument("--picture")
    options = options.parse_args()
    if options.check:
        data = json.loads(PATH.read_text())
        land = {(x, y): data["rows"][y][x] for x, y in tiles()}
        regions = {(x, y): data["region_rows"][y][x] for x, y in tiles()}
    else:
        land, regions = build()
    problems = check(land, regions)
    if options.picture:
        draw(land, regions, options.picture)
    if problems:
        sys.exit("\n".join(problems))
    if not options.check:
        write(land, regions)
        print(f"wrote {PATH}")


if __name__ == "__main__":
    main()
