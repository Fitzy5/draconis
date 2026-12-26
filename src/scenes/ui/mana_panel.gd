class_name ManaPanel
extends PanelContainer
## The commander's mana in battle (M20-T4), and whether it can still cast or what its next turn brings.
## Hidden without a deck. Once the commander has fallen only the heroes spend what is left. It only reads BattleState.

@onready var mana_label: Label = %Mana
@onready var spell_label: Label = %Spell


func show_state(state: BattleState) -> void:
	visible = state.deck != null and state.commander != null \
		and not state.is_battle_over
	if not visible:
		return
	mana_label.text = "Mana %d / %d" % [state.deck.mana, state.commander.get_max_mana(state.rules)]
	var in_turn := state.active_unit_id == state.commander_unit_id or state.is_commander_waiting()
	if state.is_commander_down():
		spell_label.text = "%s has fallen: no new mana" % state.commander.type.display_name
	elif state.deck.is_last_time:
		spell_label.text = "%s is alone: %d cards left to win with" % [state.commander.type.display_name,
			state.deck.hand.size() + state.deck.draw_pile.size()]
	elif in_turn and state.get_cards_left() > 0:
		spell_label.text = "Can use %d %s" % [state.get_cards_left(), "ability card" if state.get_cards_left() == 1 else "ability cards"]
	else:
		var gain := mini(state.rules.mana_per_turn, state.commander.get_max_mana(state.rules) - state.deck.mana)
		spell_label.text = "Next turn: %d cards, +%d mana" % [state.get_next_hand_size(), gain]
