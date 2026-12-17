class_name AbilityData
extends EffectData
## Definition of a unit ability, loaded from data/abilities/*.tres and listed by the units that know
## it (UnitData.abilities). Using one is a unit's action for the turn (CombatAction.ABILITY), like an
## attack: it ends the turn. It has no energy cost. The effect fields come from EffectData, and
## "ally"/"enemy" are seen from the user's side, so an enemy can use the same ability against heroes.
## [PLACEHOLDER] rules: an ability reaches any unit on the grid (no range), costs nothing and has no
## cooldown; it cannot draw cards (the deck belongs to the heroes' party, not to a unit).


func _validate_own_fields(problems: PackedStringArray) -> void:
	if effect == Ids.EFFECT_DRAW:
		problems.append("an ability cannot use effect draw (only cards draw cards)")
