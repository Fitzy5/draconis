class_name ManaPanel
extends PanelContainer
## The mana left for this battle, which the commander's cards and the heroes share, and whether the commander can still play cards.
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
		spell_label.text = "%s has fallen: no more cards" % state.commander.type.display_name
	elif in_turn and state.get_cards_left() > 0:
		spell_label.text = "Can use %d %s" % [state.get_cards_left(), "ability card" if state.get_cards_left() == 1 else "ability cards"]
	else:
		spell_label.text = "Next turn: %d cards" % state.get_next_hand_size()
