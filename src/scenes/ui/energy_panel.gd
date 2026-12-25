class_name EnergyPanel
extends PanelContainer
## The commander's energy in battle (M20-T4), and whether it can still cast or what its next turn brings.
## Hidden without a deck or once the commander has fallen. It only reads BattleState.

@onready var energy_label: Label = %Energy
@onready var spell_label: Label = %Spell


func show_state(state: BattleState) -> void:
	visible = state.deck != null and state.commander != null and not state.is_commander_down() \
		and not state.is_battle_over
	if not visible:
		return
	energy_label.text = "Energy %d / %d" % [state.deck.energy, state.commander.get_max_energy(state.rules)]
	var in_turn := state.active_unit_id == state.commander_unit_id or state.is_commander_waiting()
	if in_turn and state.get_cards_left() > 0:
		spell_label.text = "Can cast %d %s" % [state.get_cards_left(), "spell" if state.get_cards_left() == 1 else "spells"]
	else:
		var gain := mini(state.rules.energy_per_turn, state.commander.get_max_energy(state.rules) - state.deck.energy)
		spell_label.text = "Next turn: %d cards, +%d energy" % [state.get_next_hand_size(), gain]
