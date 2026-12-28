class_name BattlePlayback
extends Node
## Plays the events of a battle one after another (M18-T5). The rules finish an order at once; this queue turns
## its events into steps (walk, strike, hit, retaliation, death, ...) and shows each on the BattleGridView
## when the one before it is over (ROADMAP 4c.9). It only shows: the state is already final.
##
## A step ends when everything it waits for is done (Step.wait), or at its time limit (BattleTiming), so an
## animation that is missing or never ends cannot stop the battle. To add a look to a step, play it in
## _animate() and wait for its tween or signal.
## Everything a card or ability does to several units is one step (all hits together, then all deaths), except
## for a chain, which jumps from one unit to the next.
## With BattleGridView.animate off every step is over at once.

signal step_started(step: Step) ## Its results are on the field and its animations run.
signal event_played(event: Dictionary) ## The turn of this event has come, in the order of BattleState.event_log.
signal finished ## The queue ran empty: the field shows the state again. Not sent for steps that took no time.

const STALL := &"stall" ## The marker of a delayed unit, and its look.
const NOTE := &"note" ## The kind of a step with an event that shows nothing on the field and takes no time.
## Events of these kinds do not give away what a later step will show.
const HARMLESS: Array[StringName] = [
	BattleState.EVENT_TIMELINE_CHANGED, BattleState.EVENT_STATUS_ADDED, BattleState.EVENT_STATUS_REMOVED,
	BattleState.EVENT_NEXT_HAND_RAISED,
]
## The lasting look of what a special trait does to a stat: the one of a card that lowers the same thing.
const LOOK_OF_TRAIT_STATUS: Dictionary[StringName, StringName] = {
	Ids.STAT_RESIST: &"sunder", Ids.STAT_INI: &"slow", Ids.STAT_MOV: &"slow",
}
const KIND_OF_EVENT: Dictionary[StringName, StringName] = {
	BattleState.EVENT_MOVED: BattleTiming.WALK,
	BattleState.EVENT_ATTACKED: BattleTiming.STRIKE, # SHOT when it was one
	BattleState.EVENT_RETALIATED: BattleTiming.RETALIATION,
	BattleState.EVENT_CARD_PLAYED: BattleTiming.CAST,
	BattleState.EVENT_ABILITY_USED: BattleTiming.CAST,
	BattleState.EVENT_DAMAGED: BattleTiming.HIT,
	BattleState.EVENT_HEALED: BattleTiming.HEAL,
	BattleState.EVENT_STATUS_ADDED: BattleTiming.STATUS,
	BattleState.EVENT_STACK_SPLIT: BattleTiming.SPLIT,
	BattleState.EVENT_WENT_DOWN: BattleTiming.DEATH,
}
## Steps that take in the same events of other units while they wait in the queue, after a card or ability.
const SHARED: Array[StringName] = [
	BattleTiming.HIT, BattleTiming.HEAL, BattleTiming.STATUS, BattleTiming.SPLIT, BattleTiming.DEATH,
]


## One thing that happens on the field.
class Step:
	extends RefCounted
	var kind: StringName ## A BattleTiming kind, or NOTE.
	var events: Array[Dictionary] = [] ## One, or one per unit for a card on several units.
	var limit := 0.0 ## Seconds.
	var targets: Array[int] = [] ## A cast: the units its effects reach, filled in as their events arrive.
	var _open: Array[RefCounted] = []

	## Keeps the step going until the returned Callable is called (or its limit is reached).
	func wait() -> Callable:
		var open := _open
		var token := RefCounted.new()
		open.append(token)
		return func() -> void: open.erase(token)

	## Keeps the step going until the tween ends. Null = nothing to wait for.
	func wait_for(tween: Tween) -> void:
		if tween != null:
			tween.finished.connect(wait())

	func is_done() -> bool:
		return _open.is_empty()


var field: BattleGridView
var state: BattleState
var timing: BattleTiming
var quiet := false ## Events only leave their result on the field: no animations and no numbers (auto combat).
var _queue: Array[Step] = []
var _current: Step
var _elapsed := 0.0
var _shared: Dictionary[StringName, Step] = {} ## Kind -> waiting step of the card or ability being added.
var _sharing := false
var _cast: Step ## The card or ability whose effects are being added.
var _blows: Dictionary[int, Dictionary] = {} ## Target id -> the attack event whose damage has not shown yet.
var _shown_blow: Dictionary = {} ## The attack event of the last damage shown, for its next damage type.
var _attacking := false ## Playing an attack and what comes of it: only damage and creatures lost get a number.
var _turn_start_id := BattleGridView.NO_UNIT ## The unit whose turn just began, until the sound of an ended status.
var _look_id: StringName = &"" ## The last card, ability or Defend: what the next status_added looks like.


func setup(grid_view: BattleGridView) -> void:
	field = grid_view
	timing = grid_view.timing
	var problems := timing.validate()
	if not problems.is_empty():
		push_error("battle_timing.tres: %s" % "; ".join(problems))


## Forgets everything still waiting, for a new state that is about to be drawn.
func reset(new_state: BattleState) -> void:
	state = new_state
	_queue.clear()
	_current = null
	_shared.clear()
	_sharing = false
	_cast = null
	_blows.clear()
	_shown_blow = {}
	_attacking = false
	_turn_start_id = BattleGridView.NO_UNIT
	_look_id = &""


## Queues an event of the state. It plays now when nothing else does.
func add(event: Dictionary) -> void:
	var step := _step_for(event)
	if step == null:
		return
	_queue.append(step)
	if _current == null:
		_run_queue()


func is_playing() -> bool:
	return _current != null


## True while the state holds results or turns that the field does not show yet.
func is_behind() -> bool:
	return _queue.any(func(step: Step) -> bool: return not HARMLESS.has(step.events[0]["type"]))


## Ends the current step and shows the result of everything that waits, at once.
func flush() -> void:
	if _current == null:
		return
	var was_quiet := quiet
	quiet = true
	_end_step()
	_run_queue()
	quiet = was_quiet
	finished.emit()


## The player does not want to wait: ends the current step and shows everything that waits at once, numbers included.
func skip() -> void:
	if _current == null:
		return
	var was_animated := field.animate
	field.animate = false
	_end_step()
	_run_queue()
	field.animate = was_animated
	finished.emit()


func _process(delta: float) -> void:
	if _current == null:
		return
	_elapsed += delta
	if not _current.is_done() and _elapsed < _current.limit:
		return
	_end_step()
	_run_queue()
	if _current == null:
		finished.emit()


## The new step for an event, or null when it joined one that is waiting.
func _step_for(event: Dictionary) -> Step:
	var type: StringName = event["type"]
	var kind: StringName = KIND_OF_EVENT.get(type, NOTE)
	if type == BattleState.EVENT_ATTACKED and event.get("shot", false):
		kind = BattleTiming.SHOT
	if kind == BattleTiming.CAST:
		_shared.clear()
		_sharing = not _is_chain(event)
	elif kind != NOTE and not SHARED.has(kind) or type == BattleState.EVENT_TURN_ENDED:
		_shared.clear()
		_sharing = false
		_cast = null
	if _cast != null and kind in [BattleTiming.HIT, BattleTiming.HEAL, BattleTiming.STATUS] \
			and not _cast.targets.has(event["unit_id"]):
		_cast.targets.append(event["unit_id"])
	if _sharing and SHARED.has(kind):
		var waiting: Step = _shared.get(kind)
		if waiting != null and _queue.has(waiting):
			waiting.events.append(event)
			return null
	var step := Step.new()
	step.kind = kind
	step.events.append(event)
	step.limit = timing.get_limit(kind)
	if kind == BattleTiming.WALK:
		step.limit *= maxi(1, (event["path"] as Array).size() - 1)
	if _sharing and SHARED.has(kind):
		_shared[kind] = step
	if kind == BattleTiming.CAST:
		_cast = step
	return step


func _is_chain(event: Dictionary) -> bool:
	var effect := _effect_of(event)
	return effect != null and effect.chain_count > 0


## The card or ability of a card_played or ability_used event.
func _effect_of(event: Dictionary) -> EffectData:
	var effect: EffectData
	if event["type"] == BattleState.EVENT_ABILITY_USED:
		effect = state.stacks[event["unit_id"]].type.get_ability(event["ability_id"])
	elif state.deck != null:
		effect = state.deck.get_card(event["instance_id"])
	return effect


## The cast animation and what the spell does from there (M18-T3). Its look is in data/visuals/spells.
func _play_cast(step: Step, event: Dictionary) -> Tween:
	var id: StringName = event.get("card_id", event.get("ability_id", &""))
	var effect := _effect_of(event)
	return field.play_spell(event["unit_id"], Visuals.shared().spells.get_by_id(id) as SpellLook, step.targets,
		event.get("target_id", BattleGridView.NO_UNIT), event.get("target_tile", BattleCards.NO_TILE),
		effect.area_size if effect != null else 0, timing.get_length(step.kind))


## Starts waiting steps until one takes time or none is left.
func _run_queue() -> void:
	while _current == null and not _queue.is_empty():
		_start_step(_queue.pop_front())
		if _current.is_done():
			_end_step()


func _start_step(step: Step) -> void:
	_current = step
	_elapsed = 0.0
	if step.kind in [BattleTiming.STRIKE, BattleTiming.SHOT]:
		_attacking = true
	elif step.kind in [BattleTiming.WALK, BattleTiming.CAST] \
			or step.events[0]["type"] in [BattleState.EVENT_TURN_STARTED, BattleState.EVENT_TURN_ENDED]:
		_attacking = false
	for event in step.events:
		_show_result(step.kind, event)
		if not quiet:
			_show_number(step.kind, event)
			if field.animate:
				step.wait_for(_animate(step, event))
	if not quiet:
		step_started.emit(step)
	for event in step.events:
		event_played.emit(event)


func _end_step() -> void:
	var step := _current
	_current = null
	var cut := not step.is_done()
	for event in step.events:
		if cut:
			field.settle(event.get("unit_id", BattleGridView.NO_UNIT))
			field.settle(event.get("new_unit_id", BattleGridView.NO_UNIT))
		if step.kind == BattleTiming.DEATH:
			field.remove_fallen(event["unit_id"])
		if step.kind == BattleTiming.CAST:
			_mark_delayed(event)
	if cut:
		field.clear_projectiles()


## The trait a trait_used event is about.
func _special_of(event: Dictionary) -> TraitData:
	return state.stacks[event["unit_id"]].type.get_special(event["trait_id"])


## Stall is no status: its marker lands with the spell and goes at the target's next turn.
func _mark_delayed(event: Dictionary) -> void:
	var effect := _effect_of(event)
	if effect != null and effect.effect == Ids.EFFECT_DELAY and event.has("target_id"):
		field.add_status(event["target_id"], STALL, STALL)


## Puts the numbers and places an event leaves behind on the field.
func _show_result(kind: StringName, event: Dictionary) -> void:
	match event["type"]:
		BattleState.EVENT_TRAIT_USED:
			_look_id = LOOK_OF_TRAIT_STATUS.get(_special_of(event).stat, &"")
			if not quiet and field.animate:
				field.play_trait(_special_of(event))
		BattleState.EVENT_CARD_PLAYED, BattleState.EVENT_ABILITY_USED:
			_look_id = event.get("card_id", event.get("ability_id", &""))
		BattleState.EVENT_DEFENDED:
			_look_id = StatusEffects.DEFEND
			if not quiet and field.animate:
				field.play_defend(event["unit_id"])
		BattleState.EVENT_STATUS_ADDED:
			var from_skill: bool = String(event["kind"]).begins_with("skill_") and event["add"] < 0
			field.add_status(event["unit_id"], event["kind"],
				LOOK_OF_TRAIT_STATUS.get(event["stat"], &"") if from_skill else _look_id)
		BattleState.EVENT_STATUS_REMOVED:
			field.remove_status(event["unit_id"], event["kind"])
			if event["kind"] != StatusEffects.DEFEND: # it ends every turn
				_sound_status_end(event["unit_id"])
		BattleState.EVENT_TURN_STARTED:
			_turn_start_id = event["unit_id"]
			if not quiet and field.animate:
				field.play_turn_start(event["unit_id"])
			if field.remove_status(event["unit_id"], STALL):
				_sound_status_end(event["unit_id"])
		BattleState.EVENT_TURN_ENDED:
			_turn_start_id = BattleGridView.NO_UNIT
		BattleState.EVENT_BATTLE_ENDED:
			for unit_id: int in field.unit_nodes:
				field.clear_statuses(unit_id)
	match kind:
		BattleTiming.WALK:
			field.place_unit(event["unit_id"], event["path"].back())
		BattleTiming.SHOT:
			field.spend_shot(event["unit_id"])
			_blows[event["target_id"]] = event
		BattleTiming.STRIKE, BattleTiming.RETALIATION:
			_blows[event["target_id"]] = event
		BattleTiming.HIT, BattleTiming.HEAL:
			field.show_total_hp(event["unit_id"], event["hp"])
		BattleTiming.SPLIT:
			field.split_unit(event["unit_id"], event["new_unit_id"], event["anchor"], event["count"], event["new_count"])


## Effects run out as their unit's turn starts: one sound, however many end. Silent when the end of the battle clears
## them all.
func _sound_status_end(unit_id: int) -> void:
	if unit_id != _turn_start_id or quiet or not field.animate:
		return
	_turn_start_id = BattleGridView.NO_UNIT
	field.play_status_end()


func _show_number(kind: StringName, event: Dictionary) -> void:
	if event["type"] == BattleState.EVENT_CREATURES_KILLED:
		field.show_creatures(event["unit_id"], -event["killed"])
	elif kind == BattleTiming.HIT:
		_show_damage(event)
	if _attacking:
		return
	if event["type"] == BattleState.EVENT_TEMP_HP:
		field.show_floating_text(event["unit_id"], "+%d temporary HP" % event["amount"], BattleGridView.HEAL_COLOR)
	if event["type"] == BattleState.EVENT_TRAIT_USED:
		field.show_floating_text(event["unit_id"], _special_of(event).display_name,
			BattleGridView.BADGE_COLOR, 0.9)
	match kind:
		BattleTiming.HEAL:
			field.show_floating_text(event["unit_id"], "+%d" % event["amount"], BattleGridView.HEAL_COLOR)
			if event.get("revived", 0) > 0:
				field.show_creatures(event["unit_id"], event["revived"], event.get("newborn", false))
		BattleTiming.SPLIT:
			field.show_floating_text(event["new_unit_id"], "Split!", BattleGridView.BADGE_COLOR)


## One number for each damage type, the next one above the last; orange for a retaliation's. An immune unit shows 0.
func _show_damage(event: Dictionary) -> void:
	var unit_id: int = event["unit_id"]
	var part: int = event.get("part", 0)
	if part == 0:
		_shown_blow = _blows.get(unit_id, {})
		_blows.erase(unit_id)
	var absorbed: int = event.get("absorbed", 0)
	var color := BattleGridView.DAMAGE_COLOR
	if _shown_blow.get("type") == BattleState.EVENT_RETALIATED:
		color = BattleGridView.COUNTER_COLOR
	field.show_floating_text(unit_id, str(event["amount"] + absorbed), color, field.lift_above_last(unit_id) if part > 0 else 0.0)


## Starts the look of an event. Returns what the step waits for, or null when there is nothing to play.
func _animate(step: Step, event: Dictionary) -> Tween:
	var kind := step.kind
	var unit_id: int = event.get("unit_id", BattleGridView.NO_UNIT)
	match kind:
		BattleTiming.WALK:
			return field.play_walk(unit_id, event["path"])
		BattleTiming.STRIKE, BattleTiming.RETALIATION:
			if kind == BattleTiming.RETALIATION:
				field.play_counter()
			return field.play_strike(unit_id, event["target_id"], timing.get_length(kind))
		BattleTiming.SHOT:
			return field.play_shot(unit_id, event["target_id"], timing.get_length(kind))
		BattleTiming.CAST:
			return _play_cast(step, event)
		BattleTiming.HIT:
			return field.play_hit(unit_id)
		BattleTiming.HEAL:
			return field.play_heal(unit_id, timing.get_length(kind))
		BattleTiming.SPLIT:
			return field.play_split(unit_id, event["new_unit_id"], timing.get_length(kind))
		BattleTiming.DEATH:
			return field.play_death(unit_id)
	return null
