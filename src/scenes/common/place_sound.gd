class_name PlaceSound
extends RefCounted
## The music and background noise of each place (M21-T3, table in ROADMAP 4c.10). The scenes say where the player
## is and this names the ids; the Audio autoload does the crossfades and goes on where a track stopped. A place is a
## region id, a dungeon id or Ids.PLACE_RED_CASTLE (GameState.get_battle_place), or &"" on a map without regions.

## Look of a dungeon, town or other place entered on foot (DungeonData.LOOKS) -> the name of its tracks.
const LOOK_TRACKS: Dictionary[StringName, StringName] = {&"crypt": &"old_crypt", &"tower": &"old_crypt",
	&"mine": &"ember_mine", &"cave": &"ember_mine", &"town_street": Ids.REGION_RIVER_MARSH, &"camp": Ids.REGION_GREEN_FIELDS,
	&"ruin": Ids.REGION_OLD_FOREST, &"burnt_town": Ids.REGION_RED_LANDS}
## Places under the open sky in another region than their look suggests: they sound, and their battles look, like that region.
const REGION_OF: Dictionary[StringName, StringName] = {&"miners_camp": Ids.REGION_ASH_MOUNTAINS,
	&"red_outpost": Ids.REGION_RED_LANDS, &"broken_abbey": Ids.REGION_RED_LANDS}


## Walking a region or a dungeon.
static func explore(place: StringName) -> void:
	var here := _here(place)
	Audio.play_music(here)
	Audio.play_ambience(here)


## The recruit screen at the base: its own music over the region's noise.
static func recruit(place: StringName) -> void:
	Audio.play_music(&"base")
	Audio.play_ambience(_here(place))


## Placing the army.
static func deployment(place: StringName) -> void:
	Audio.play_music(&"deployment")
	Audio.play_ambience(_here(place))


## A battle: the noise of the place is quieter, the music follows the fight that is pending in `game` (null in the
## preview battle of battle.tscn).
static func battle(game: GameState, place: StringName) -> void:
	Audio.play_music(battle_music(game))
	Audio.play_ambience(_here(place), true)


## A screen with music only (main menu, victory, game over).
static func screen(music_id: StringName) -> void:
	Audio.play_music(music_id)
	Audio.play_ambience(&"")


## The castle, a dungeon boss and the guards of the last stretch have their own music.
static func battle_music(game: GameState) -> StringName:
	if game == null or game.pending_encounter.is_empty():
		return &"battle"
	var id: Variant = game.pending_encounter["id"]
	if game.location == GameState.Location.DUNGEON:
		var boss: bool = game.dungeon != null and game.dungeon.boss.get("id") == StringName(id)
		return &"battle_boss" if boss else &"battle"
	var entry: Dictionary = game.overworld.objects.get(id, {})
	if entry.get("type") == Ids.OBJECT_RED_CASTLE:
		return &"battle_castle"
	return &"battle_boss" if entry.has("stretch") else &"battle"


static func _here(place: StringName) -> StringName:
	if place == Ids.PLACE_RED_CASTLE:
		return Ids.REGION_RED_LANDS
	if REGION_OF.has(place):
		return REGION_OF[place]
	var look := DungeonData.look_of(place)
	if LOOK_TRACKS.has(look):
		return LOOK_TRACKS[look]
	return place if place != &"" else Ids.REGION_GREEN_FIELDS
