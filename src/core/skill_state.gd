class_name SkillState
extends RefCounted
## The abilities of the hidden skill tree the commander has learned (ROADMAP 4e). Owned by CommanderState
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


## True when a level-up at `level` may offer it: not learned, the level is high enough and one requirement is learned.
func is_open(skill: SkillData, level: int) -> bool:
	return not has_skill(skill.id) and level >= skill.min_level \
		and (skill.requires.is_empty() or skill.requires.any(has_skill))


## Puts the troop bonuses on a stack or champion of a battle, as one modifier per stat. Not for the commander, like the
## banner. Percentages add up with each other, then multiply the stat with its gear.
func apply_to_troop(stack: StackState) -> void:
	for stat in Ids.STACK_STATS:
		var pct := 0
		var flat := 0
		for skill in learned:
			pct += int(skill.troop_pct.get(stat, 0))
			flat += int(skill.troop_flat.get(stat, 0))
		if pct != 0 or flat != 0:
			stack.set_modifier(MODIFIER_SOURCE, stat, flat, 1.0 + pct / 100.0)


## The card as the player plays it now: the same object when no ability changes it, otherwise a copy (definitions are
## read-only) with the new numbers and a line about them under its text.
func improve_card(card: CardData) -> CardData:
	if card == null:
		return null
	var pct := 0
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
