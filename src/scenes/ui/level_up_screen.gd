class_name LevelUpScreen
extends FloatingPanel
## The level-up choice (M12-T2): a modal panel with the level reached, what it gave and the 3 cards of the oldest
## pending offer. A click on a card takes it (GameState.choose_offer). With more offers waiting (several levels at
## once) the next one is shown; after the last the panel closes. It cannot be closed without picking.
## LevelUpMenu puts it on screen.

signal card_chosen(card_id: StringName)

const CARD_SIZE := Vector2(180, 250)

var game: GameState
var content: Content

@onready var gains_label: Label = %Gains
@onready var cards: HBoxContainer = %Cards


## Shows the oldest offer of `new_game`. Nothing opens when none is pending.
func open(new_game: GameState, new_content: Content) -> void:
	game = new_game
	content = new_content
	if game.commander.get_offer().is_empty():
		return
	_show_offer()
	open_panel()


## The button of a card in the shown offer, or null.
func get_card_button(card_id: StringName) -> Button:
	return cards.get_node_or_null("Card_%s" % card_id) as Button


## "+20 HP, +1 Spell Power": what reaching `level` added (4b.4.11).
static func describe_gains(level: int, rules: RulesConfig) -> String:
	var skill := "+%d Spell Power" % rules.spell_power_per_odd_level if level % 2 == 1 \
		else "+%d Knowledge" % rules.knowledge_per_even_level
	return "+%d HP, %s" % [rules.commander_hp_per_level, skill]


func _show_offer() -> void:
	# One offer per level, oldest first, so this is the level the oldest one belongs to.
	var level := game.commander.level - game.commander.pending_offers.size() + 1
	title = "Level %d!" % level
	gains_label.text = "%s. Pick a card:" % describe_gains(level, content.rules)
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free() # the pressed button is still sending its signal
	for card_id in game.commander.get_offer():
		cards.add_child(_make_card(card_id))
	reset_size()
	_keep_inside()


func _choose(card_id: StringName) -> void:
	if not game.choose_offer(card_id):
		return
	if game.commander.get_offer().is_empty():
		close()
	else:
		_show_offer()
	card_chosen.emit(card_id)


func _make_card(card_id: StringName) -> Button:
	var card := content.cards.get_by_id(card_id) as CardData
	var button := Button.new()
	button.name = "Card_%s" % card_id
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE # a key held over from the battle must not pick a card
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	button.add_child(rows)
	rows.add_child(_label("Name", card.display_name, &"PanelTitle"))
	rows.add_child(_label("Kind", "%s · Cost %d" % [String(card.rarity).capitalize(), card.cost], &"MutedLabel"))
	var text := card.description
	var arenas := CardsScreen.describe_arenas(card.allowed_arenas)
	if arenas != "" and not text.contains(arenas):
		text += " (%s)" % arenas
	rows.add_child(_label("Text", text, &""))
	button.pressed.connect(_choose.bind(card_id))
	return button


func _label(node_name: String, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
