class_name LevelUpScreen
extends FloatingPanel
## The level-up choice (M12-T2): a modal panel with the level reached, what it gave and the choices of the oldest
## pending offer: a skill of the commander's class first, then skills of the hidden trees, or cards. A click on one takes it (GameState.choose_offer). When it completes a
## combo, that is shown next, on its own, with a button to go on. With more offers waiting (several levels at once) the next
## one is shown; after the last the panel closes. It cannot be closed without picking.
## LevelUpMenu puts it on screen.

signal card_chosen(card_id: StringName)

const CARD_WIDTH := 196.0
const TEXT_WIDTH := CARD_WIDTH - 16.0 ## What the edges of a card leave.

var game: GameState
var content: Content

var _combos: Array[SkillData] = [] ## Unlocked by the last pick and not shown yet.

@onready var gains_line: IconLine = %Gains
@onready var cards: HBoxContainer = %Cards
@onready var continue_button: Button = %Continue


func _ready() -> void:
	super()
	continue_button.pressed.connect(_show_next)


## Shows the oldest offer of `new_game`. Nothing opens when none is pending.
func open(new_game: GameState, new_content: Content) -> void:
	game = new_game
	content = new_content
	if game.commander.get_offer().is_empty():
		return
	_show_offer()
	open_panel()
	Audio.play(&"level_up")


## The button of a card in the shown offer, or null.
func get_card_button(card_id: StringName) -> Button:
	return cards.get_node_or_null("Card_%s" % card_id) as Button


## The same as describe_gains() in icons.
static func show_gains(level: int, rules: RulesConfig) -> String:
	var parts: PackedStringArray = ["%s+%d" % [Glyph.HP, rules.commander_hp_per_level]]
	parts.append("%s+%d" % [Glyph.POWER, rules.spell_power_per_odd_level] if level % 2 == 1
		else "%s+%d" % [Glyph.BOOK, rules.knowledge_per_even_level])
	if rules.hero_place_levels.has(level):
		parts.append("%s+1" % Glyph.HERO)
	return "  ".join(parts)


## "+20 HP, +1 Knowledge": what reaching `level` added (4b.4.11).
static func describe_gains(level: int, rules: RulesConfig) -> String:
	var skill := "+%d Ability Power" % rules.spell_power_per_odd_level if level % 2 == 1 \
		else "+%d Knowledge" % rules.knowledge_per_even_level
	var place := ", room for one more hero in battle" if rules.hero_place_levels.has(level) else ""
	return "+%d HP, %s%s" % [rules.commander_hp_per_level, skill, place]


func _show_offer() -> void:
	# One offer per level, oldest first, so this is the level the oldest one belongs to.
	var level := game.commander.level - game.commander.pending_offers.size() + 1
	title = "Level %d!" % level
	gains_line.hint = describe_gains(level, content.rules)
	gains_line.show_text(show_gains(level, content.rules))
	continue_button.hide()
	_clear_cards()
	for card_id in game.commander.get_offer():
		cards.add_child(_make_card(card_id))
	_fit_cards()
	reset_size()
	_keep_inside()


## The panel of a combo: a surprise, so it says what it does and nothing about where it came from.
func _show_combo(combo: SkillData) -> void:
	title = "Something new!"
	gains_line.hint = ""
	gains_line.show_text("What you have learned comes together")
	_clear_cards()
	var face := CardFace.create(null, combo.display_name, "Name", CardFace.Picture.ABOVE)
	face.name = "Combo_%s" % combo.id
	face.add_star(Ids.RARITY_LEGENDARY)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := Control.new() # as wide as the other cards
	frame.add_child(face)
	face.name_label.words = UnitSheet.break_lines(Glyph.with_symbols(combo.description))
	cards.add_child(frame)
	_fit_cards()
	continue_button.show()
	reset_size()
	position = ((get_viewport_rect().size - size) / 2.0).floor()
	Audio.play(&"level_up")


## All as high as the one with the longest text.
func _fit_cards() -> void:
	var height := 0.0
	for card: Control in cards.get_children():
		var face := card.get_child(0) as CardFace
		height = maxf(height, face.get_height(TEXT_WIDTH))
	for card: Control in cards.get_children():
		card.custom_minimum_size = Vector2(CARD_WIDTH, ceilf(height))


func _clear_cards() -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free() # the pressed button is still sending its signal


func _choose(card_id: StringName) -> void:
	var known := game.commander.skills.learned.size()
	if not game.choose_offer(card_id, content):
		return
	for skill in game.commander.skills.learned.slice(known):
		if skill.is_combo():
			_combos.append(skill)
	_show_next()
	card_chosen.emit(card_id)


## The next combo, else the next offer, else the end.
func _show_next() -> void:
	if not _combos.is_empty():
		_show_combo(_combos.pop_front())
	elif game.commander.get_offer().is_empty():
		close()
	else:
		_show_offer()


func _make_card(card_id: StringName) -> Button:
	var skill := content.skills.get_by_id(card_id) as SkillData
	var card := content.cards.get_by_id(card_id if skill == null else skill.card_id) as CardData
	card = game.commander.skills.improve_card(card, content.rules)
	var button := Button.new()
	button.name = "Card_%s" % card_id
	button.set_meta(UiSounds.HOVER_META, &"card_hover")
	button.set_meta(UiSounds.CLICK_META, &"card_gained")
	button.focus_mode = Control.FOCUS_NONE # a key held over from the battle must not pick a card
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# The same card look as the Cards and army panels (M20-T5), filling the button.
	var face := CardFace.create(card, card.display_name if skill == null else skill.display_name, "Name",
		CardFace.Picture.ABOVE, game.commander.get_spell_power())
	face.name = "Face"
	if skill != null: # a skill is a trait of the commander
		face.add_star(CharacterScreen.rarity_of(skill))
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(face)
	if skill == null:
		button.tooltip_text = String(card.rarity).capitalize()
	elif skill.is_class_skill() or skill.opens_tier > 0:
		face.add_text(_describe_kind(skill)).name = "Rarity"
	var card_text := UnitSheet.card_text(card, game.commander.get_spell_power()) if card != null else ""
	var text := card_text
	if skill != null: # what it opens is on the line above
		text = Glyph.with_symbols(skill.description) if skill.teaches == null else UnitSheet.skill_text(skill, game.commander, content.rules)
	if skill != null and card != null:
		text += " +%d cards: %s" % [skill.card_copies, card_text]
	var arenas := CharacterScreen.describe_arenas(card.allowed_arenas) if card != null else ""
	if arenas != "" and not text.contains(arenas):
		text += " (%s)" % arenas
	face.name_label.words = UnitSheet.break_lines(text)
	button.pressed.connect(_choose.bind(card_id))
	return button


## The line under a skill's name: the class it belongs to, or the kind of ability cards it opens. The trees themselves stay hidden.
func _describe_kind(skill: SkillData) -> String:
	if skill.is_class_skill():
		return "%s skill" % (content.classes.get_by_id(skill.hero_class) as HeroClassData).get_rank_name(1)
	return skill.describe_opening()
