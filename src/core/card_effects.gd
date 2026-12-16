class_name CardEffects
extends RefCounted
## What each card effect does (Ids.CARD_EFFECTS), and the arena restriction for cards and,
## later, unit abilities. Stateless: changes go through CombatState and its units, and every
## change is returned as events. CombatState.play_card() (M3-T3) calls Deck.spend() and then
## apply() only after can_play() said yes, so a rejected card changes nothing.
## Implemented in M3-T2.


## False when the card is blocked in this arena (it shows greyed out and cannot be played).
static func is_allowed_in_arena(card: CardData, arena: StringName) -> bool:
	# STUB M1-T1 -> M3-T2
	push_error("STUB M1-T1: CardEffects.is_allowed_in_arena (done in M3-T2) got %s %s" % [card, arena])
	return false


## Unit ids the card may target when played by the heroes' side (empty for TARGET_NONE and
## for the all_* targets, which need no choice).
static func valid_targets(card: CardData, state: CombatState) -> Array[int]:
	# STUB M1-T1 -> M3-T2
	push_error("STUB M1-T1: CardEffects.valid_targets (done in M3-T2) got %s %s" % [card, state])
	return []


## Checks arena and target without changing anything. ok = playable.
static func can_play(card: CardData, state: CombatState, target_id: int) -> ActionResult:
	# STUB M1-T1 -> M3-T2
	push_error("STUB M1-T1: CardEffects.can_play (done in M3-T2) got %s %s %d" % [card, state, target_id])
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)


## Applies the card's effect to the target(s) and returns the events. Energy is not handled here.
static func apply(card: CardData, state: CombatState, target_id: int) -> ActionResult:
	# STUB M1-T1 -> M3-T2
	push_error("STUB M1-T1: CardEffects.apply (done in M3-T2) got %s %s %d" % [card, state, target_id])
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
