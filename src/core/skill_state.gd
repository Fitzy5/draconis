class_name SkillState
extends RefCounted
## The skills of the hidden trees the commander has learned, and the combos they opened. Owned by CommanderState
## (`commander.skills`), so whoever is handed the commander also has them, like the gear. Saved as commander.skills.
## An ability is never lost.

const MODIFIER_SOURCE := &"skills" ## Source of the troop bonuses on a stack (StackState.set_modifier).

var learned: Array[SkillData] = [] ## In the order learned.


func has_skill(skill_id: StringName) -> bool:
	return learned.any(func(skill: SkillData) -> bool: return skill.id == skill_id)


## False (nothing changes) for null or one already learned.
func learn(skill: SkillData) -> bool:
	if skill == null or has_skill(skill.id):
		return false
	learned.append(skill)
	return true


## True when a level-up may offer it: a skill of a tree, not learned, with one requirement learned.
func is_open(skill: SkillData) -> bool:
	return not skill.is_combo() and not has_skill(skill.id) and (skill.requires.is_empty() or skill.requires.any(has_skill))


## Skills learned in one tree. Combos count for none.
func count_in(tree: StringName) -> int:
	return learned.filter(func(skill: SkillData) -> bool: return skill.tree == tree).size() if tree != &"" else 0


## Learns every combo whose two trees both have `combo_tree_skills` skills now, and returns them.
func learn_combos(skills: DataCatalog, rules: RulesConfig) -> Array[SkillData]:
	var found: Array[SkillData] = []
	for skill: SkillData in skills.get_all():
		if skill.is_combo() and skill.combo_of.all(
				func(tree: StringName) -> bool: return count_in(tree) >= rules.combo_tree_skills) and learn(skill):
			found.append(skill)
	return found


## The number of a perk (SkillData.PERKS), 0 without it.
func get_perk(perk: StringName) -> int:
	var total := 0
	for skill in learned:
		total += skill.perks.get(perk, 0)
	return total


## True when the commander can play this card: it has no tree, is one of the starting cards, came with a skill, or enough
## skills of its tree are learned for its tier (RulesConfig.card_tier_skills).
func can_use(card: CardData, rules: RulesConfig) -> bool:
	return card.tree == &"" or rules.starter_cards.has(card.id) \
		or learned.any(func(skill: SkillData) -> bool: return skill.card_id == card.id) \
		or count_in(card.tree) >= rules.card_tier_skills[card.tier - 1]


## Puts the troop bonuses on a stack or champion of a battle, as one modifier per stat. Not for the commander, like the
## banner. The perks go with it. Percentages add up with each other, then multiply the stat with its gear.
func apply_to_troop(stack: StackState) -> void:
	for skill in learned:
		for perk: StringName in skill.perks:
			stack.perks[perk] = stack.get_perk(perk) + skill.perks[perk]
	for stat in Ids.STACK_STATS:
		var pct := 0
		var flat := 0
		for skill in learned:
			pct += int(skill.troop_pct.get(stat, 0))
			flat += int(skill.troop_flat.get(stat, 0))
		if pct != 0 or flat != 0:
			stack.set_modifier(MODIFIER_SOURCE, stat, flat, 1.0 + pct / 100.0)


## The card as the player plays it now: the same object when no skill changes it, otherwise a copy (definitions are
## read-only) with the new numbers and a line about them under its text. Every skill of its tree makes a card
## `card_strength_per_skill` percent stronger.
func improve_card(card: CardData, rules: RulesConfig) -> CardData:
	if card == null:
		return null
	var pct := count_in(card.tree) * rules.card_strength_per_skill
	var turns := 0
	var cost_cut := 0
	for skill in learned:
		if skill.changes_card(card):
			pct += skill.card_amount_pct
			turns += skill.card_extra_turns
			cost_cut += skill.card_cost_cut
	var improved := card.duplicate() as CardData
	improved.amount = roundi(card.amount * (1.0 + pct / 100.0))
	improved.per_sp = roundi(card.per_sp * (1.0 + pct / 100.0))
	if card.amount < 0 and (card.is_percent or card.effect == Ids.EFFECT_DAMAGE_PCT):
		improved.amount = maxi(improved.amount, mini(card.amount, -rules.max_hex_percent))
	if card.duration_turns > 0:
		improved.duration_turns += turns
	improved.cost = maxi(card.cost - cost_cut, mini(card.cost, 1))
	var notes := PackedStringArray()
	if improved.amount != card.amount or improved.per_sp != card.per_sp:
		var number := str(improved.amount)
		if card.is_percent or card.effect == Ids.EFFECT_DAMAGE_PCT:
			number += "%"
		if improved.per_sp > 0:
			number += " plus %d per Ability Power" % improved.per_sp
		notes.append(number)
	if improved.duration_turns != card.duration_turns:
		notes.append("%d turns" % improved.duration_turns)
	if notes.is_empty() and improved.cost == card.cost:
		return card
	if not notes.is_empty():
		improved.description += " Now %s." % ", ".join(notes)
	return improved
