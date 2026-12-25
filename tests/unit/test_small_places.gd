extends GutTest
# M28-T9: the 10 small places (ROADMAP 4j.4). That each can be solved is checked when its file loads.

## Place -> its look and the spell in its chest.
const PLACES: Dictionary[StringName, Array] = {
	&"millbrook_cellar": [&"cave", &"greater_mend"],
	&"bandit_camp": [&"camp", &"quick_draw"],
	&"oakwarden_ruin": [&"ruin", &"stone_skin"],
	&"wolf_cave": [&"cave", &"haste"],
	&"stilt_village": [&"town_street", &"slow"],
	&"drowned_chapel": [&"crypt", &"cripple"],
	&"miners_camp": [&"camp", &"shatter"],
	&"watchtower": [&"tower", &"rally"],
	&"red_outpost": [&"camp", &"war_fury"],
	&"broken_abbey": [&"ruin", &"battle_hymn"],
}


func test_the_small_places_load_and_hold_what_the_plan_asks() -> void:
	var content := Content.load_default()
	for id in PLACES:
		var layout := DungeonData.load_file(DungeonData.path_for(id))
		assert_true(layout.is_valid(), "%s: %s" % [id, layout.errors])
		if not layout.is_valid():
			continue
		assert_eq([layout.size, layout.look, layout.chest.get("card")], [&"small"] + PLACES[id], str(id))
		assert_eq((content.cards.get_by_id(PLACES[id][1]) as CardData).rarity, &"uncommon")
		assert_eq(layout.rooms.size(), 4, str(id))
		assert_false(layout.shortcut.is_empty(), str(id))
		var switch_rooms := {}
		for entry in layout.switches:
			switch_rooms[layout.room_at(entry["cell"])] = true
		assert_eq([layout.switches.size(), switch_rooms.size()], [3, 3], "%s: three switches in three rooms" % id)
		assert_between(layout.encounters.size(), 1, 2, str(id))
		for encounter in layout.encounters:
			for unit_id: StringName in EnemyArmy.ids_from(encounter):
				var unit := content.units.get_by_id(unit_id) as UnitTypeData
				assert_true(unit != null and unit.size <= content.rules.max_dungeon_unit_size, "%s: %s" % [id, unit_id])
