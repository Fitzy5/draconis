class_name SkillData
extends Resource
## One ability of the commander's hidden skill tree (ROADMAP 4e). One file per ability in `data/skills/<id>.tres`.
## Read-only at runtime; which ones the player has learned is SkillState. The player never sees the tree, the path or the
## requirements: an ability only shows up as a choice at a level-up (HeroProgression.roll_level_offer).
## An ability does one or more of these, for the whole game:
## - gives `card_copies` copies of the card `card_id` once, when it is learned;
## - raises the army's stats in battle (`troop_pct`, `troop_flat`);
## - changes every card of one group the player plays (`card_group` with `card_amount_pct`, `card_extra_turns`,
##   `card_cost_cut`).

const PATH_LIGHT := &"light" ## Passives and better cards for the player's own troops.
const PATH_DARK := &"dark" ## Damage spells and hexes.
const PATHS: Array[StringName] = [PATH_LIGHT, PATH_DARK]

const GROUP_BUFF := &"buff" ## Cards that change a stat of the player's own troops for some turns.
const GROUP_BUFF_ATK := &"buff_atk" ## Those of them that change ATK.
const GROUP_BUFF_DEF := &"buff_def" ## Those of them that change DEF.
const GROUP_HEAL := &"heal"
const GROUP_WHOLE_ARMY := &"whole_army" ## Cards that reach every one of the player's troops.
const GROUP_DAMAGE := &"damage"
const GROUP_HEX := &"hex" ## Cards aimed at enemies that deal no damage.
const CARD_GROUPS: Array[StringName] = [
	GROUP_BUFF, GROUP_BUFF_ATK, GROUP_BUFF_DEF, GROUP_HEAL, GROUP_WHOLE_ARMY, GROUP_DAMAGE, GROUP_HEX,
]
const _TIMED_EFFECTS: Array[StringName] = [Ids.EFFECT_MODIFY_STAT, Ids.EFFECT_MODIFY_INITIATIVE, Ids.EFFECT_DAMAGE_PCT]

@export var id: StringName ## Unique across data/skills and data/cards (a level-up offer mixes both). Saves refer to it.
@export var display_name: String = "" ## Shown at the level-up. [PLACEHOLDER] names.
@export var description: String = "" ## What it does, for the player. Never names the path or what the commander thinks.
@export var path: StringName = PATH_LIGHT ## One of PATHS. Never shown.
@export var min_level: int = 2 ## The first level whose offer may hold it.
@export var requires: Array[StringName] = [] ## Learning ANY one of these opens it. Empty = open from the start.
@export var card_id: StringName = &"" ## Card it gives. May be one that nothing else gives out (CardData.is_obtainable).
@export var card_copies: int = 0
@export var troop_pct: Dictionary[StringName, int] = {} ## Ids.STACK_STATS -> % more for every stack and champion.
@export var troop_flat: Dictionary[StringName, int] = {} ## Ids.STACK_STATS -> points more for the same units.
@export var card_group: StringName = &"" ## One of CARD_GROUPS, or empty.
@export var card_amount_pct: int = 0 ## The group's amount (and its part per Spell Power) is this % higher. Not for hexes.
@export var card_extra_turns: int = 0 ## The group's timed effects last this many turns longer.
@export var card_cost_cut: int = 0 ## The group costs this much less energy, but never below 1.


## True when this ability changes the card.
func changes_card(card: CardData) -> bool:
	var for_own := card.target == Ids.TARGET_ALLY or card.target == Ids.TARGET_ALL_ALLIES
	var is_buff := for_own and _TIMED_EFFECTS.has(card.effect)
	match card_group:
		GROUP_BUFF:
			return is_buff
		GROUP_BUFF_ATK:
			return is_buff and card.stat == Ids.STAT_ATK
		GROUP_BUFF_DEF:
			return is_buff and card.stat == Ids.STAT_DEF
		GROUP_HEAL:
			return card.effect == Ids.EFFECT_HEAL
		GROUP_WHOLE_ARMY:
			return card.target == Ids.TARGET_ALL_ALLIES
		GROUP_DAMAGE:
			return card.effect == Ids.EFFECT_DAMAGE
		GROUP_HEX:
			return (card.target == Ids.TARGET_ENEMY or card.target == Ids.TARGET_ALL_ENEMIES) \
				and card.effect != Ids.EFFECT_DAMAGE
	return false


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads. What needs the other files
## (requirements, cards) is checked by Content.check_skills.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if not PATHS.has(path):
		problems.append("path '%s' is not one of %s" % [path, PATHS])
	if min_level < 2:
		problems.append("min_level must be at least 2, the first level-up (got %d)" % min_level)
	if (card_id == &"") != (card_copies == 0) or card_copies < 0:
		problems.append("card_id and card_copies go together (got '%s', %d)" % [card_id, card_copies])
	for bonuses: Dictionary[StringName, int] in [troop_pct, troop_flat]:
		for stat: StringName in bonuses:
			if not Ids.STACK_STATS.has(stat):
				problems.append("troop bonus: '%s' is not one of %s" % [stat, Ids.STACK_STATS])
			if bonuses[stat] < 1:
				problems.append("troop bonus: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	var changes := [card_amount_pct, card_extra_turns, card_cost_cut]
	if changes.min() < 0:
		problems.append("card changes must not be negative (got %s)" % [changes])
	if card_group != &"" and not CARD_GROUPS.has(card_group):
		problems.append("card_group '%s' is not one of %s" % [card_group, CARD_GROUPS])
	if (card_group == &"") != (changes.max() == 0):
		problems.append("card_group and at least one card change go together")
	if card_group == GROUP_HEX and card_amount_pct != 0:
		problems.append("card_amount_pct is not for hexes: a percentage could pass -100")
	if card_id == &"" and card_group == &"" and troop_pct.is_empty() and troop_flat.is_empty():
		problems.append("it does nothing")
	return problems
