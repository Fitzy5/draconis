class_name CombatHud
extends CanvasLayer
## Combat heads-up display: the turn order bar (top), a panel with an HP bar per hero (left) and per
## enemy (right), the card hand with energy (bottom), the active hero's abilities (bottom left, M6-T3)
## and the hint line under them. Cards and abilities that cannot be used now are greyed out with the reason.
## It only shows CombatState and passes the player's picks to CombatInput: pressing a card selects it
## (or plays it when it needs no target), clicking a unit panel while a card is selected plays the card on
## that unit (the same for a selected ability), and a card dragged from the hand can be dropped on a unit panel to play it there.
## Redraws (once per frame at most) after every state event, card selection change, end of a walk and
## end of the enemy turns.

const UNIT_PANEL := preload("res://src/scenes/ui/unit_panel.tscn")

var view: CombatView
var state: CombatState

var _refresh_queued := false

@onready var turn_order_bar: TurnOrderBar = $TurnOrderBar
@onready var card_hand: CardHand = $CardHand
@onready var ability_bar: AbilityBar = $AbilityBar
@onready var hero_panels: VBoxContainer = $HeroPanels
@onready var enemy_panels: VBoxContainer = $EnemyPanels
@onready var hint_label: Label = $Hint


## Connects to the combat view (once, from CombatView._ready).
func bind(new_view: CombatView) -> void:
	view = new_view
	var input := view.mouse_input
	input.message.connect(func(text: String) -> void: hint_label.text = text)
	input.card_selection_changed.connect(func(_instance_id: int) -> void: queue_refresh())
	input.ability_selection_changed.connect(func(_ability_id: StringName) -> void: queue_refresh())
	card_hand.card_pressed.connect(func(instance_id: int) -> void: input.select_card(instance_id))
	ability_bar.ability_pressed.connect(func(ability_id: StringName) -> void: input.select_ability(ability_id))
	view.input_ready.connect(queue_refresh)
	view.grid_view.animations_finished.connect(queue_refresh)


## Shows a new battle: one unit panel per unit, then a full redraw.
func show_state(new_state: CombatState) -> void:
	if state != null and state.event_added.is_connected(_on_event_added):
		state.event_added.disconnect(_on_event_added)
	state = new_state
	state.event_added.connect(_on_event_added)
	for column in [hero_panels, enemy_panels]:
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
	for unit in state.get_units_on_side(Ids.SIDE_HERO, true):
		hero_panels.add_child(_make_panel())
	for unit in state.get_units_on_side(Ids.SIDE_ENEMY, true):
		enemy_panels.add_child(_make_panel())
	refresh()


## Redraws everything from the state now.
func refresh() -> void:
	_refresh_queued = false
	if state == null or view == null:
		return
	var input := view.mouse_input
	turn_order_bar.show_order(state)
	var targets := input.selection_targets()
	var active := state.get_active_unit()
	var columns := {Ids.SIDE_HERO: hero_panels, Ids.SIDE_ENEMY: enemy_panels}
	for side: StringName in columns:
		var panels: Array[Node] = columns[side].get_children()
		var units := state.get_units_on_side(side, true)
		for i in mini(panels.size(), units.size()):
			(panels[i] as UnitPanel).show_unit(units[i], active == units[i], targets.has(units[i].unit_id))
	var playable: Array[int] = []
	var reasons := {}
	if state.deck != null:
		var hero_can_act := input.active_hero() != null
		if hero_can_act:
			playable = state.get_playable_cards()
		for instance_id in state.deck.hand:
			if not playable.has(instance_id):
				reasons[instance_id] = input.card_block_reason(instance_id) if hero_can_act \
					else "wait for a hero's turn"
	card_hand.show_hand(state.deck, state.rules.energy_per_round, playable, reasons, input.selected_card)
	_show_abilities(input)


## The active hero's abilities: usable ones pressable, the rest greyed out with the reason.
func _show_abilities(input: CombatInput) -> void:
	var abilities := input.hero_abilities()
	var usable: Array[StringName] = []
	var reasons := {}
	for ability in abilities:
		if input.can_use_ability(ability.id):
			usable.append(ability.id)
		else:
			reasons[ability.id] = input.ability_block_reason(ability.id)
	var hero := input.active_hero()
	ability_bar.show_abilities(hero.data.display_name if hero != null else "", abilities, usable, reasons,
		input.selected_ability)


## Asks for a redraw at the end of this frame (several events in one action redraw once).
func queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	refresh.call_deferred()


## The panel showing a unit, or null.
func get_unit_panel(unit_id: int) -> UnitPanel:
	for column in [hero_panels, enemy_panels]:
		for panel in column.get_children():
			if (panel as UnitPanel).unit_id == unit_id and not panel.is_queued_for_deletion():
				return panel
	return null


func _make_panel() -> UnitPanel:
	var panel: UnitPanel = UNIT_PANEL.instantiate()
	panel.pressed.connect(_on_panel_pressed)
	panel.card_dropped.connect(func(instance_id: int, unit_id: int) -> void:
		view.mouse_input.play_card(instance_id, unit_id))
	panel.can_drop_card = func(instance_id: int, unit_id: int) -> bool:
		return view.mouse_input.can_play_on(instance_id, unit_id)
	return panel


func _on_panel_pressed(unit_id: int) -> void:
	var input := view.mouse_input
	if input.selected_card != CombatInput.NO_CARD or input.selected_ability != CombatInput.NO_ABILITY:
		input.target_selection(unit_id)


func _on_event_added(_event: Dictionary) -> void:
	queue_refresh()
