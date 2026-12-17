class_name CombatInput
extends Node
## Mouse and key input for the hero whose turn it is in combat. It only reads CombatState through its
## queries and sends CombatAction objects to apply_action(); rules stay in CombatState.
##
## On a hero's turn (while nothing is animating) the view shows: a yellow tile under the active hero,
## blue tiles it can move to and red tiles under the enemies it can attack from where it stands.
## Hovering a blue tile draws the path the move would walk.
## Left click on a blue tile: the hero walks there (one move per turn, animated).
## Left click on an attackable enemy (its capsule or its tile): the hero attacks it, a floating number
## shows the damage, and the turn ends.
## Space: Wait (end the turn). F: Defend. Every other click does nothing: an empty tile out of reach,
## an enemy out of range, a hero, a wall, a click during an enemy's turn or while a unit is walking,
## and anything once the battle is over.
##
## Cards (M4-T4, driven from the HUD's card hand): select_card() on a card that needs no target plays it
## at once; on a card that needs one (ally or enemy) it selects the card, purple tiles mark the units it
## can be played on, and a left click on one of them (its capsule, tile or HUD panel) plays it. Clicking
## the selected card again or Esc cancels; while a card is selected, other clicks do nothing. Playing a
## card uses neither the move nor the action and does not end the turn (CombatState.play_card rules).
##
## Abilities (M6-T3, driven from the HUD's ability bar): select_ability() on an ability that needs no
## target uses it at once; one that needs a target (ally or enemy) is selected and picked like a card.
## An ability is the hero's action: it ends the turn. An ability the state would refuse now (blocked in
## this arena, for example an overworld-only one in a dungeon, or without a target) is not selected and
## changes nothing; the bar shows it greyed out with the reason. Only one card or ability is selected.

signal acted(result: ActionResult) ## After an action or card was sent to the state (ok or not).
signal message(text: String) ## Short feedback line for the hint bar.
signal card_selection_changed(instance_id: int) ## NO_CARD when the selection was cleared.
signal ability_selection_changed(ability_id: StringName) ## NO_ABILITY when the selection was cleared.

const NO_TILE := Vector2i(-1, -1)
const NO_CARD := -1
const NO_ABILITY := &""

var view: CombatView
var hovered_tile := NO_TILE
var selected_card := NO_CARD ## Card waiting for its target, or NO_CARD.
var selected_ability := NO_ABILITY ## Active hero's ability waiting for its target, or NO_ABILITY.


func _unhandled_input(event: InputEvent) -> void:
	if view == null or view.state == null:
		return
	if event is InputEventMouseMotion:
		hover_tile(view.pick_tile(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var tile := view.pick_tile(event.position)
		if tile != NO_TILE:
			click_tile(tile)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				end_turn_with(CombatAction.WAIT)
				get_viewport().set_input_as_handled()
			KEY_F:
				end_turn_with(CombatAction.DEFEND)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if selected_card != NO_CARD or selected_ability != NO_ABILITY:
					cancel_card()
					cancel_ability()
					get_viewport().set_input_as_handled()


## The hero who can take orders now: the active unit when it is a hero, the battle is on and nothing is
## animating or being played by the computer. Otherwise null.
func active_hero() -> UnitState:
	var state := view.state
	if state == null or state.is_over() or view.is_busy():
		return null
	var unit := state.get_active_unit()
	if unit == null or not unit.is_hero():
		return null
	return unit


## Handles a left click on a tile. Returns true when it sent an action the state accepted.
func click_tile(tile: Vector2i) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	var state := view.state
	var other := state.get_unit_at(tile)
	if selected_card != NO_CARD or selected_ability != NO_ABILITY:
		if other == null:
			return false
		return target_selection(other.unit_id)
	if other != null and other.side != hero.side:
		if state.get_attack_targets(hero.unit_id).has(other.unit_id):
			return _send(CombatAction.attack(hero.unit_id, other.unit_id))
		message.emit("%s is out of range" % other.data.display_name)
		return false
	if state.get_reachable_tiles(hero.unit_id).has(tile):
		return _send(CombatAction.move(hero.unit_id, tile))
	return false


## Ends the active hero's turn with WAIT or DEFEND. Does nothing when no hero can take orders.
func end_turn_with(action_type: StringName) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	_set_selected(NO_CARD)
	_set_selected_ability(NO_ABILITY)
	match action_type:
		CombatAction.WAIT:
			return _send(CombatAction.wait(hero.unit_id))
		CombatAction.DEFEND:
			return _send(CombatAction.defend(hero.unit_id))
	push_error("CombatInput.end_turn_with: %s does not end a turn here" % action_type)
	return false


## The player picked a card in the hand. A card that needs no target is played now; one that needs a
## target becomes the selected card (picking it again cancels). Returns true when a card was played or
## selected. Does nothing (false) when no hero can act or the card cannot be played now on any target.
func select_card(instance_id: int) -> bool:
	if active_hero() == null:
		return false
	var state := view.state
	if state.deck == null or not state.deck.hand.has(instance_id):
		return false
	if selected_card == instance_id:
		cancel_card()
		return false
	if not state.get_playable_cards().has(instance_id):
		message.emit("Cannot play that card: %s" % card_block_reason(instance_id))
		return false
	_set_selected_ability(NO_ABILITY)
	var card := state.deck.get_card(instance_id)
	if not card.needs_target_choice():
		_set_selected(NO_CARD)
		return play_card(instance_id, CardEffects.NO_TARGET)
	_set_selected(instance_id)
	refresh()
	return true


## Drops the selected card (if any) without playing it.
func cancel_card() -> void:
	if selected_card == NO_CARD:
		return
	_set_selected(NO_CARD)
	refresh()


## Unit ids the selected card can be played on now (empty without a selection or a hero to act).
func card_targets() -> Array[int]:
	var result: Array[int] = []
	if selected_card == NO_CARD or active_hero() == null:
		return result
	for unit_id in CardEffects.valid_targets(view.state.deck.get_card(selected_card), view.state):
		if can_play_on(selected_card, unit_id):
			result.append(unit_id)
	return result


## True when a hero can act now and the state would accept this card on this target.
func can_play_on(instance_id: int, target_id: int) -> bool:
	return active_hero() != null and view.state.check_card(instance_id, target_id) == ActionResult.ERR_NONE


## Plays the selected card on a unit (from a click on its capsule, tile or HUD panel). Returns true when
## the state accepted it; anything else changes nothing and keeps the selection.
func target_card(unit_id: int) -> bool:
	if selected_card == NO_CARD or active_hero() == null:
		return false
	if not card_targets().has(unit_id):
		var unit: UnitState = view.state.units.get(unit_id)
		if unit != null:
			message.emit("%s is not a target for %s" % [unit.data.display_name,
				view.state.deck.get_card(selected_card).display_name])
		return false
	var instance_id := selected_card
	_set_selected(NO_CARD)
	return play_card(instance_id, unit_id)


## Uses the selected card or ability on a unit (a click on its capsule, tile or HUD panel).
func target_selection(unit_id: int) -> bool:
	if selected_ability != NO_ABILITY:
		return target_ability(unit_id)
	return target_card(unit_id)


## Unit ids the selected card or ability can be used on now (for the purple panel borders).
func selection_targets() -> Array[int]:
	if selected_ability != NO_ABILITY:
		return ability_targets(selected_ability)
	return card_targets()


## The player picked one of the active hero's abilities. One that needs no target is used now (it ends
## the turn); one that needs a target is selected (picking it again cancels). Returns true when it was
## used or selected. An ability the state would refuse now on every target (blocked in this arena, or no
## valid target) is neither used nor selected: false, a hint says why, and nothing changes.
func select_ability(ability_id: StringName) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	var ability := hero.data.get_ability(ability_id)
	if ability == null:
		return false
	if selected_ability == ability_id:
		cancel_ability()
		return false
	if not can_use_ability(ability_id):
		message.emit("Cannot use %s: %s" % [ability.display_name, ability_block_reason(ability_id)])
		return false
	_set_selected(NO_CARD)
	if not ability.needs_target_choice():
		_set_selected_ability(NO_ABILITY)
		return use_ability(ability_id, CardEffects.NO_TARGET)
	_set_selected_ability(ability_id)
	refresh()
	return true


## Drops the selected ability (if any) without using it.
func cancel_ability() -> void:
	if selected_ability == NO_ABILITY:
		return
	_set_selected_ability(NO_ABILITY)
	refresh()


## The active hero's abilities, in the order its data lists them (empty when no hero can act).
func hero_abilities() -> Array[AbilityData]:
	var result: Array[AbilityData] = []
	var hero := active_hero()
	if hero != null:
		result.assign(hero.data.abilities.filter(func(a: AbilityData) -> bool: return a != null))
	return result


## True when the active hero may use this ability now on some target (the state's own check).
func can_use_ability(ability_id: StringName) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	var ability := hero.data.get_ability(ability_id)
	if ability == null:
		return false
	if ability.needs_target_choice():
		return not ability_targets(ability_id).is_empty()
	return view.state.check_action(CombatAction.ability(hero.unit_id, ability_id)) == ActionResult.ERR_NONE


## Unit ids the active hero's ability can be used on now (empty when it needs no target choice).
func ability_targets(ability_id: StringName) -> Array[int]:
	var result: Array[int] = []
	var hero := active_hero()
	if hero == null:
		return result
	var ability := hero.data.get_ability(ability_id)
	if ability == null:
		return result
	for unit_id in CardEffects.valid_targets(ability, view.state, hero.side):
		if view.state.check_action(CombatAction.ability(hero.unit_id, ability_id, unit_id)) == ActionResult.ERR_NONE:
			result.append(unit_id)
	return result


## Uses the selected ability on a unit. Returns true when the state accepted it; anything else changes
## nothing and keeps the selection.
func target_ability(unit_id: int) -> bool:
	if selected_ability == NO_ABILITY or active_hero() == null:
		return false
	if not ability_targets(selected_ability).has(unit_id):
		var unit: UnitState = view.state.units.get(unit_id)
		if unit != null:
			message.emit("%s is not a target for %s" % [unit.data.display_name,
				active_hero().data.get_ability(selected_ability).display_name])
		return false
	var ability_id := selected_ability
	_set_selected_ability(NO_ABILITY)
	return use_ability(ability_id, unit_id)


## Sends the active hero's ability to the state (CardEffects.NO_TARGET when it needs none). The state
## checks everything again, so a blocked ability is refused here too and changes nothing.
func use_ability(ability_id: StringName, target_id: int) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	_set_selected(NO_CARD)
	_set_selected_ability(NO_ABILITY)
	return _send(CombatAction.ability(hero.unit_id, ability_id, target_id))


## Why the active hero cannot use this ability now (for the hint line and the button's tooltip).
func ability_block_reason(ability_id: StringName) -> String:
	var hero := active_hero()
	if hero == null:
		return "wait for a hero's turn"
	var ability := hero.data.get_ability(ability_id)
	if ability == null:
		return "unknown ability"
	if not ability.is_allowed_in(view.state.arena):
		return arena_block_reason(ability)
	return "no valid target"


## "blocked in this arena: only usable on the overworld", for a card or ability blocked here.
func arena_block_reason(definition: EffectData) -> String:
	var places: Array[String] = []
	for arena in definition.allowed_arenas:
		places.append("in dungeons" if arena == Ids.ARENA_DUNGEON else "on the %s" % arena)
	return "blocked in this arena: only usable %s" % " or ".join(places)


## Plays a card from hand on a target (CardEffects.NO_TARGET when it needs none), e.g. dropped on a
## unit panel. Returns true when the state accepted it.
func play_card(instance_id: int, target_id: int) -> bool:
	if active_hero() == null:
		return false
	if selected_card == instance_id:
		_set_selected(NO_CARD)
	var result := view.state.play_card(instance_id, target_id)
	acted.emit(result)
	if not result.ok:
		message.emit("Cannot play that card: %s" % result.error)
	refresh()
	return result.ok


## The mouse is over this tile (NO_TILE when over nothing): redraws the path preview if it changed.
func hover_tile(tile: Vector2i) -> void:
	if tile == hovered_tile:
		return
	hovered_tile = tile
	refresh()


## Redraws the overlays for the current state.
func refresh() -> void:
	if view == null or view.state == null:
		return
	var state := view.state
	var none: Array[Vector2i] = []
	var active := state.get_active_unit()
	if active == null or state.is_over():
		view.grid_view.clear_highlights()
		return
	var hero := active_hero()
	if selected_card != NO_CARD and (hero == null or not state.get_playable_cards().has(selected_card)):
		_set_selected(NO_CARD) # the turn passed, or the card can no longer be played
	if selected_ability != NO_ABILITY and (hero == null or not can_use_ability(selected_ability)):
		_set_selected_ability(NO_ABILITY)
	if hero == null:
		# An enemy's turn or a walk in progress: only mark who is acting.
		view.grid_view.show_highlights(active.grid_pos, none, none)
		if not active.is_hero():
			message.emit("%s's turn" % active.data.display_name)
		return
	if selected_card != NO_CARD:
		var tiles: Array[Vector2i] = []
		for unit_id in card_targets():
			tiles.append(state.units[unit_id].grid_pos)
		view.grid_view.show_card_targets(hero.grid_pos, tiles)
		message.emit("%s: click a purple target. Click the card again or press Esc to cancel."
			% state.deck.get_card(selected_card).display_name)
		return
	if selected_ability != NO_ABILITY:
		var tiles: Array[Vector2i] = []
		for unit_id in ability_targets(selected_ability):
			tiles.append(state.units[unit_id].grid_pos)
		view.grid_view.show_card_targets(hero.grid_pos, tiles)
		message.emit("%s: click a purple target. Click the ability again or press Esc to cancel."
			% hero.data.get_ability(selected_ability).display_name)
		return
	var reachable: Array[Vector2i] = []
	reachable.assign(state.get_reachable_tiles(hero.unit_id).keys())
	reachable.sort()
	var targets: Array[Vector2i] = []
	for unit_id: int in state.get_attack_targets(hero.unit_id):
		targets.append(state.units[unit_id].grid_pos)
	var path: Array[Vector2i] = none
	if reachable.has(hovered_tile):
		path = state.get_move_path(hero.unit_id, hovered_tile)
	view.grid_view.show_highlights(hero.grid_pos, reachable, targets, path)
	if reachable.is_empty() and targets.is_empty():
		message.emit("%s: nothing in reach. Space waits, F defends." % hero.data.display_name)
	else:
		message.emit("%s's turn: click a blue tile to move, a red one to attack. Space waits, F defends."
			% hero.data.display_name)


func _set_selected(instance_id: int) -> void:
	if selected_card == instance_id:
		return
	selected_card = instance_id
	card_selection_changed.emit(instance_id)


func _set_selected_ability(ability_id: StringName) -> void:
	if selected_ability == ability_id:
		return
	selected_ability = ability_id
	ability_selection_changed.emit(ability_id)


## Why a card in hand cannot be played now (for the hint line and the card's tooltip).
func card_block_reason(instance_id: int) -> String:
	var state := view.state
	var card := state.deck.get_card(instance_id)
	if not card.is_allowed_in(state.arena):
		return arena_block_reason(card)
	if not state.deck.can_afford(instance_id):
		return "not enough energy"
	return "no valid target"


func _send(action: CombatAction) -> bool:
	var result := view.state.apply_action(action)
	acted.emit(result)
	if not result.ok:
		message.emit("Cannot do that: %s" % result.error)
	refresh()
	return result.ok
