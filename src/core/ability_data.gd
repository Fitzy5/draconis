class_name AbilityData
extends EffectData
## Definition of a unit ability, loaded from data/abilities/*.tres and listed by the units that know
## it (UnitTypeData.abilities). Using one costs a unit one action of its turn (CombatAction.ABILITY),
## once a turn. The effect fields come from EffectData, and
## "ally"/"enemy" are seen from the user's side, so an enemy can use the same ability against the player.
## [PLACEHOLDER] rules: an ability reaches any unit on the grid (no range) and has no
## cooldown; it cannot draw cards (the deck belongs to the commander, not to a unit).
##
## The player's heroes pay its mana cost, from the pool the commander's cards use. Creatures and enemies have uses per battle
## instead. Its X comes from the stack (ROADMAP 4b.4.7, M10-T5) that
## uses it (BattleCards.ability_amount). The other fields repeat the numbers of the card it is a lesser version
## of, so X + per_sp * RulesConfig.ability_sp_cap is that card at SP 5: the most the ability can ever do.

@export var uses_per_battle: int = 1 ## Times one stack can use it in one battle (at least 1). Not for the player's heroes.
@export var mana_cost: int = 0 ## What one use costs a hero of the player. 0 = no hero has it.
## Size of the effect per living creature: X = per_creature * count, up to the cap, with the sign of `amount`.
## 0 = not a stack ability (champions): X is the full `amount + per_sp * MAG`, with the same cap.
@export var per_creature: int = 0
## A power of a hero class (HeroClassData): MAG counts without the cap, and `{amount}` in the description is filled in.
@export var is_class_power: bool = false


func _validate_own_fields(problems: PackedStringArray) -> void:
	if effect == Ids.EFFECT_DRAW:
		problems.append("an ability cannot use effect draw (only cards draw cards)")
	if uses_per_battle < 1:
		problems.append("uses_per_battle must be at least 1 (got %d)" % uses_per_battle)
	if mana_cost < 0:
		problems.append("mana_cost must not be negative (got %d)" % mana_cost)
	if per_creature < 0:
		problems.append("per_creature must not be negative (got %d)" % per_creature)
	elif per_creature > 0 and amount == 0:
		problems.append("per_creature needs an effect with an amount (got %d)" % per_creature)
