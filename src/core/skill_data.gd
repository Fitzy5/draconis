class_name SkillData
extends Resource
## One skill of the commander's six hidden trees, a combo of two of them, or one of the tree of the commander's class. One file
## per skill in `data/skills/<id>.tres`.
## Every tree has its own kind of ability cards (KIND_NAMES), and most of its skills open one tier of them (`opens_tier`).
## Read-only at runtime; which ones the player has learned is SkillState. The player never sees the trees or the
## requirements, only what a skill opens and does: a skill only shows up as a choice at a level-up (HeroProgression.roll_level_offer), and a combo comes by
## itself, as a surprise, once the player is deep enough in both of its trees.
## Besides that, a skill is a trait of the commander that does one or more of these, for the whole game:
## - gives `card_copies` copies of the card `card_id` once, when it is learned;
## - raises the army's stats in battle (`troop_pct`, `troop_flat`);
## - changes every card of one group the player plays (`card_group` with `card_amount_pct`,
##   `card_cost_cut`);
## - changes a rule of the battle (`perks`).
## A class skill (`hero_class`) is only for a commander of that class (UnitTypeData.hero_classes). Every level-up offers one on
## top of the others. Only class skills may also change the commander itself: `own_bonuses`, `own_perks`, `own_shape`, `teaches`.

const TREE_INITIATIVE := &"initiative"
const TREE_ATTACK := &"attack"
const TREE_DEFENSE := &"defense"
const TREE_LIGHT := &"light" ## Healing and blessings.
const TREE_DARK := &"dark" ## Hexes.
const TREE_ARCANE := &"arcane" ## Damage cards.
const TREES: Array[StringName] = [TREE_INITIATIVE, TREE_ATTACK, TREE_DEFENSE, TREE_LIGHT, TREE_DARK, TREE_ARCANE]
## What the player calls the cards of each tree: "tier 1 attack abilities".
const KIND_NAMES: Dictionary[StringName, String] = {
	TREE_INITIATIVE: "initiative", TREE_ATTACK: "attack", TREE_DEFENSE: "defense", TREE_LIGHT: "blessing",
	TREE_DARK: "hex", TREE_ARCANE: "arcane",
}

## What `perks` may hold: perk -> its number. The first group is carried by the player's troops (StackState.get_perk), the
## second belongs to the commander (SkillState.get_perk), and both are 0 without the skill.
const PERK_HP_PCT := &"hp_pct" ## % more HP for every creature and hero.
const PERK_EARLY_START := &"early_start" ## The first turn of a battle comes this % sooner.
const PERK_FIRST_ATTACK := &"first_attack_pct" ## % more damage on a unit's first attack of the battle.
const PERK_EDGE := &"edge_pct" ## % more slash and piercing damage.
const PERK_BLUNT_WEAKENS := &"blunt_weakens" ## A blunt attack takes this much physical resistance from its target...
const PERK_BLUNT_TURNS := &"blunt_weakens_turns" ## ...for this many of its turns.
const PERK_CONE_SHARE := &"cone_share_pct" ## A mass attack does this % to the others in its cone.
const PERK_RESIST_IGNORED := &"resist_ignored_pct" ## A concentrated attack ignores this % of the resistance.
const PERK_ELEMENT := &"element_pct" ## Elements do this % more.
const PERK_DEFEND_SHOTS := &"defend_shots_pct" ## Shots do this % less to a unit that defends.
const PERK_SIDE_BY_SIDE := &"side_by_side" ## Physical resistance next to a friend.
const PERK_STRIKE_BACK := &"strike_back_pct" ## Strikes back at melee attackers with this % of its damage. Only from the unit trait Strike Back.
const PERK_FIRST_HIT := &"first_hit_pct" ## The first attack a unit takes in a battle does this % less.
const PERK_TEMP_HP := &"temp_hp" ## Temporary HP when a card or ability raises a unit's initiative: this many...
const PERK_TEMP_HP_PCT := &"temp_hp_pct" ## ...or this % of the stack's full HP, whichever is higher.
const PERK_TEMP_HP_GAINS := &"temp_hp_gains" ## A unit holds the temporary HP of this many gains at most.
const PERK_INI_DRAIN := &"ini_drain" ## The enemy nearest to a unit that gains initiative loses this much.
const PERK_DEFEND_CLEANSES := &"defend_cleanses" ## Defending removes this many hexes from the unit.
const PERK_VS_HEXED := &"vs_hexed_pct" ## % more physical damage to a hexed enemy.
const PERK_ELEMENT_ECHO := &"element_echo_pct" ## % more damage for units with the element of the damage card just played.
const PERK_CARD_VS_HEXED := &"card_vs_hexed_pct" ## Damage cards do this % more to a hexed enemy.
const PERK_HEAL_RESIST := &"heal_resist" ## A healing card also gives this much physical resistance.
const PERK_BUFF_SPREADS := &"buff_spreads" ## Cards that strengthen one friend also reach this many right beside it.
const PERK_HEX_SPREADS := &"hex_spreads" ## The same for cards that weaken one enemy.
const PERK_HEXED_HEAL_CUT := &"hexed_heal_cut_pct" ## Hexed enemies are healed this % less.
const PERK_REGROWTH := &"regrowth_pct" ## Heals this % of its full HP at the start of its turn. From a unit trait or a skill.
const PERK_MANA_PER_KILL := &"mana_per_kill" ## Mana for each enemy stack it defeats on its own turn. From hero equipment.
const PERKS: Array[StringName] = [
	PERK_HP_PCT, PERK_EARLY_START, PERK_FIRST_ATTACK, PERK_EDGE, PERK_BLUNT_WEAKENS, PERK_BLUNT_TURNS, PERK_CONE_SHARE,
	PERK_RESIST_IGNORED, PERK_ELEMENT, PERK_DEFEND_SHOTS, PERK_SIDE_BY_SIDE, PERK_STRIKE_BACK, PERK_FIRST_HIT, PERK_TEMP_HP,
	PERK_TEMP_HP_PCT, PERK_TEMP_HP_GAINS, PERK_INI_DRAIN, PERK_DEFEND_CLEANSES, PERK_VS_HEXED,
	PERK_ELEMENT_ECHO, PERK_CARD_VS_HEXED, PERK_HEAL_RESIST, PERK_BUFF_SPREADS, PERK_HEX_SPREADS,
	PERK_HEXED_HEAL_CUT, PERK_REGROWTH, PERK_MANA_PER_KILL,
]

## What the army must have before a skill is worth offering (`needs`).
const NEEDS_MASS := &"mass" ## A unit that knows mass.
const NEEDS_CONCENTRATED := &"concentrated"
const NEEDS_BLUNT := &"blunt" ## A unit that deals blunt damage.
const NEEDS_ELEMENT := &"element" ## A unit whose attack carries an element.
const NEEDS: Array[StringName] = [NEEDS_MASS, NEEDS_CONCENTRATED, NEEDS_BLUNT, NEEDS_ELEMENT]

const GROUP_BUFF := &"buff" ## Cards that change a stat of the player's own troops.
const GROUP_BUFF_ATK := &"buff_atk" ## Those of them that change damage.
const GROUP_BUFF_DEF := &"buff_def" ## Those of them that change resistance.
const GROUP_INITIATIVE := &"initiative" ## Those of them that raise initiative.
const GROUP_HEAL := &"heal"
const GROUP_WHOLE_ARMY := &"whole_army" ## Cards that reach every one of the player's troops.
const GROUP_DAMAGE := &"damage"
const GROUP_HEX := &"hex" ## Cards aimed at enemies that deal no damage.
const CARD_GROUPS: Array[StringName] = [
	GROUP_BUFF, GROUP_BUFF_ATK, GROUP_BUFF_DEF, GROUP_INITIATIVE, GROUP_HEAL, GROUP_WHOLE_ARMY, GROUP_DAMAGE, GROUP_HEX,
]

## What `own_bonuses` may hold besides HeroClassData's bonuses (hp_pct, atk_pct, ini, mov, mag) and Ids.STAT_RESIST.
const OWN_RANGE := &"attack_range"
const OWN_SHOTS := &"shots"
const OWN_MANA := &"mana" ## Mana more in every battle.
const OWN_HAND := &"hand" ## Cards more in every hand.
const CLASS_ROWS := 4 ## Rows of a class tree; RulesConfig.skill_row_levels says from which level each one is offered.

@export var id: StringName ## Unique across data/skills and data/cards (a level-up offer mixes both). Saves refer to it.
@export var display_name: String = "" ## Shown at the level-up. [PLACEHOLDER] names.
@export var description: String = "" ## What it does, for the player. Never names the tree or what the commander thinks.
@export var tree: StringName = &"" ## One of TREES. Never shown. Empty for a combo and for a class skill.
@export var hero_class: StringName = &"" ## Id of a HeroClassData: a skill of that class's tree. Empty for all others.
@export var class_row: int = 0 ## Class skills: 1 for the start of the tree to CLASS_ROWS for its last skill. 0 for all others.
@export var opens_tier: int = 0 ## The commander can use the cards of its tree up to this tier. 0 = it opens none.
@export var requires: Array[StringName] = [] ## Learning ANY one of these opens it. Empty = the start of its tree.
@export var combo_of: Array[StringName] = [] ## The two trees of a combo. Empty for a skill of a tree.
@export var needs: StringName = &"" ## One of NEEDS: not offered before the army has such a unit. Empty = always.
@export var perks: Dictionary[StringName, int] = {} ## Perk (PERKS) -> number.
@export var own_bonuses: Dictionary[StringName, int] = {} ## What the commander itself gets: a bonus (see OWN_RANGE) -> its number.
@export var own_perks: Dictionary[StringName, int] = {} ## Perks (PERKS) only the commander has as a unit in battle.
@export var own_shape: StringName = &"" ## Attack shape the commander learns, one of Ids.SHAPES.
@export var teaches: AbilityData = null ## Ability the commander can use in battle from then on, for mana.
@export var card_id: StringName = &"" ## Card it gives.
@export var card_copies: int = 0
@export var troop_pct: Dictionary[StringName, int] = {} ## Ids.STACK_MODIFIERS -> % more for every stack and champion.
@export var troop_flat: Dictionary[StringName, int] = {} ## Ids.STACK_STATS -> points more for the same units.
@export var card_group: StringName = &"" ## One of CARD_GROUPS, or empty.
@export var card_amount_pct: int = 0 ## The group's amount (and its part per Ability Power) is this % higher.
@export var card_cost_cut: int = 0 ## The group costs this much less mana, but never below 1.


## True when this ability changes the card.
func changes_card(card: CardData) -> bool:
	var for_own := card.target == Ids.TARGET_ALLY or card.target == Ids.TARGET_ALL_ALLIES
	var is_buff := for_own and card.is_trait()
	match card_group:
		GROUP_BUFF:
			return is_buff
		GROUP_BUFF_ATK:
			return is_buff and card.effect == Ids.EFFECT_DAMAGE_PCT
		GROUP_BUFF_DEF:
			return is_buff and card.stat == Ids.STAT_RESIST
		GROUP_INITIATIVE:
			return is_buff and (card.effect == Ids.EFFECT_MODIFY_INITIATIVE or card.stat == Ids.STAT_INI)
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


## "Opens tier 2 attack abilities", or "" when it opens none.
func describe_opening() -> String:
	return "Opens tier %d %s abilities" % [opens_tier, KIND_NAMES[tree]] if opens_tier > 0 else ""


func is_combo() -> bool:
	return not combo_of.is_empty()


func is_class_skill() -> bool:
	return hero_class != &""


static func is_own_bonus(bonus: StringName) -> bool:
	return HeroClassData.is_bonus(bonus) or bonus in [OWN_RANGE, OWN_SHOTS, OWN_MANA, OWN_HAND]


## True when it would change at least one number of this card as it is now.
func improves_card(card: CardData) -> bool:
	return changes_card(card) and ((card_amount_pct > 0 and card.amount != 0)
		or (card_cost_cut > 0 and card.cost > 1))


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads. What needs the other files
## (requirements, cards) is checked by Content.check_skills.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if is_class_skill():
		if tree != &"" or is_combo() or opens_tier != 0 or class_row < 1 or class_row > CLASS_ROWS:
			problems.append("a class skill needs a class_row of 1 to %d and has no tree, combo_of or opens_tier" % CLASS_ROWS)
	elif class_row != 0 or not own_bonuses.is_empty() or not own_perks.is_empty() or own_shape != &"" or teaches != null:
		problems.append("only a class skill has a class_row or changes the commander itself")
	if is_combo():
		if tree != &"" or not requires.is_empty() or combo_of.size() != 2 or combo_of[0] == combo_of[1] \
				or not combo_of.all(TREES.has):
			problems.append("a combo needs two different trees of %s, no tree of its own and no requirements" % [TREES])
	elif not is_class_skill() and not TREES.has(tree):
		problems.append("tree '%s' is not one of %s" % [tree, TREES])
	if opens_tier < 0 or opens_tier > CardData.MAX_TIER or (is_combo() and opens_tier != 0):
		problems.append("opens_tier must be 0 to %d, and 0 for a combo (got %d)" % [CardData.MAX_TIER, opens_tier])
	if needs != &"" and not NEEDS.has(needs):
		problems.append("needs '%s' is not one of %s" % [needs, NEEDS])
	for perk_list: Dictionary[StringName, int] in [perks, own_perks]:
		for perk: StringName in perk_list:
			if not PERKS.has(perk) or perk_list[perk] < 1:
				problems.append("perk '%s' must be one of PERKS with a number above 0 (got %d)" % [perk, perk_list[perk]])
	for bonus: StringName in own_bonuses:
		if not is_own_bonus(bonus) or own_bonuses[bonus] < 1:
			problems.append("own_bonuses: '%s' is unknown or not above 0 (got %d)" % [bonus, own_bonuses[bonus]])
	if own_shape != &"" and not Ids.SHAPES.has(own_shape):
		problems.append("own_shape '%s' is not an attack shape" % own_shape)
	if teaches != null:
		for problem in teaches.validate():
			problems.append("teaches: %s" % problem)
		if teaches.mana_cost < 1:
			problems.append("teaches: the commander's ability needs a mana_cost")
	if (card_id == &"") != (card_copies == 0) or card_copies < 0:
		problems.append("card_id and card_copies go together (got '%s', %d)" % [card_id, card_copies])
	for bonuses: Dictionary[StringName, int] in [troop_pct, troop_flat]:
		for stat: StringName in bonuses:
			if not Ids.STACK_MODIFIERS.has(stat):
				problems.append("troop bonus: '%s' is not one of %s" % [stat, Ids.STACK_MODIFIERS])
			if bonuses[stat] < 1:
				problems.append("troop bonus: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	var changes := [card_amount_pct, card_cost_cut]
	if changes.min() < 0:
		problems.append("card changes must not be negative (got %s)" % [changes])
	if card_group != &"" and not CARD_GROUPS.has(card_group):
		problems.append("card_group '%s' is not one of %s" % [card_group, CARD_GROUPS])
	if (card_group == &"") != (changes.max() == 0):
		problems.append("card_group and at least one card change go together")
	if card_id == &"" and card_group == &"" and troop_pct.is_empty() and troop_flat.is_empty() and perks.is_empty() \
			and own_bonuses.is_empty() and own_perks.is_empty() and own_shape == &"" and teaches == null:
		problems.append("it does nothing")
	return problems
