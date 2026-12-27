class_name ManaPanel
extends PanelContainer
## The mana left for this battle, which the commander's cards and the heroes share, and the cards the commander can still
## play this turn (green), or gets next turn.
## Hidden without a deck. Once the commander has fallen only the heroes spend what is left. It only reads BattleState.

@onready var mana_bar: StatBar = %Mana
@onready var spell_line: IconLine = %Spell


func show_state(state: BattleState) -> void:
	visible = state.deck != null and state.commander != null \
		and not state.is_battle_over
	if not visible:
		return
	mana_bar.show_amount(state.deck.mana, state.commander.get_max_mana(state.rules))
	var in_turn := state.active_unit_id == state.commander_unit_id or state.is_commander_waiting()
	if state.is_commander_down():
		spell_line.hint = "%s has fallen: no more cards" % state.commander.type.display_name
		spell_line.show_text(Glyph.CARDS + "0", Palette.shared().menu_bad)
	elif in_turn and state.get_cards_left() > 0:
		spell_line.hint = "Can use %d %s" % [state.get_cards_left(), "ability card" if state.get_cards_left() == 1 else "ability cards"]
		spell_line.show_text("%s%d" % [Glyph.CARDS, state.get_cards_left()], Palette.shared().menu_good)
	else:
		spell_line.hint = "Next turn: %d cards" % state.get_next_hand_size()
		spell_line.show_text("%s%d" % [Glyph.CARDS, state.get_next_hand_size()], Palette.shared().menu_text_muted)
