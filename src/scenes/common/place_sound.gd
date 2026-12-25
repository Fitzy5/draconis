class_name PlaceSound
extends RefCounted
## The music and background noise of each place (M21-T3, table in ROADMAP 4c.10). The scenes say where the player
## is and this names the ids; the Audio autoload does the crossfades and goes on where a track stopped. A place is a
## region id, a dungeon id or Ids.PLACE_RED_CASTLE (GameState.get_battle_place), or &"" on a map without regions.

## Dungeon id -> the name of its tracks. Every dungeon needs a line here, or it is silent.
const DUNGEON_TRACKS: Dictionary[StringName, StringName] = {&"dungeon_01": &"old_crypt", &"dungeon_02": &"ember_mine",
	&"place_small": &"old_crypt", &"place_big": &"ember_mine",
	# The small places (M28-T9): under the open sky the region goes on playing.
	&"millbrook_cellar": &"ember_mine", &"wolf_cave": &"ember_mine", &"drowned_chapel": &"old_crypt", &"watchtower": &"old_crypt",
	&"bandit_camp": Ids.REGION_GREEN_FIELDS, &"oakwarden_ruin": Ids.REGION_OLD_FOREST, &"stilt_village": Ids.REGION_RIVER_MARSH,
	&"miners_camp": Ids.REGION_ASH_MOUNTAINS, &"red_outpost": Ids.REGION_RED_LANDS, &"broken_abbey": Ids.REGION_RED_LANDS}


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
	if DUNGEON_TRACKS.has(place):
		return DUNGEON_TRACKS[place]
	return place if place != &"" else Ids.REGION_GREEN_FIELDS
