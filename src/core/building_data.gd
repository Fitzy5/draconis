class_name BuildingData
extends Resource
## A building of the player's town, the base. One file per building in `data/buildings/<id>.tres`. Read-only at runtime;
## which ones stand, and at which level, is Settlement. Except for the Town Hall (income, how good the others can be),
## the barracks (also recruits and unit tiers) and the shop (random equipment), a building only sells ability cards to Jan: those of its trees, up to the tier of its level.

@export var id: StringName ## One of Ids.BUILDINGS. Saves refer to it, so a new name changes only display_name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var description: String = "" ## What it is for, for the player.
@export var order: int = 0 ## Place on the base screen, lowest first.
@export var prices: Array[int] = [] ## Gold for each level, level 1 (to build it) first. 0 for level 1 = a new game starts with it.
@export var town_level: int = 1 ## Level of the Town Hall it needs to be built. Its level N also needs the Town Hall at N.
@export var trees: Array[StringName] = [] ## The kinds of ability cards it sells (SkillData.TREES).


func is_free() -> bool:
	return prices[0] == 0


func get_max_level() -> int:
	return prices.size()


## Level of the Town Hall that this level of the building needs. The Town Hall itself needs nothing.
func get_needed_town_level(level: int) -> int:
	return 0 if id == Ids.BUILDING_TOWN_HALL else maxi(town_level, level)


## True when the building sells this card at this level.
func sells(card: CardData, level: int) -> bool:
	return card.is_obtainable and trees.has(card.tree) and card.tier <= level


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if not Ids.BUILDINGS.has(id):
		problems.append("id '%s' is not one of %s" % [id, Ids.BUILDINGS])
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if prices.is_empty():
		problems.append("prices is empty")
	for i in prices.size():
		if prices[i] < (0 if i == 0 else 1):
			problems.append("prices: level %d must cost gold (got %d)" % [i + 1, prices[i]])
	if town_level < 1:
		problems.append("town_level must be at least 1 (got %d)" % town_level)
	for tree in trees:
		if not SkillData.TREES.has(tree):
			problems.append("trees: '%s' is not one of %s" % [tree, SkillData.TREES])
	return problems
