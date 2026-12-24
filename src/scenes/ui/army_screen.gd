class_name ArmyScreen
extends FloatingPanel
## The army panel of the overworld (M11-T6, ROADMAP 4b.4.13): every champion with its card slots, the cards
## that can go in them, and the creature stacks. A card is dragged from the list into a slot (on a filled slot
## it replaces that card) or from one champion to another; dragging it back to the list, or the slot's X button,
## takes it out. A slotted card is not in the commander's deck. Opened from the overworld HUD (Army button or
## T). The rules stay in CardCollection; this only shows the game and sends the order.

## A card went into or out of a slot: the commander's deck and the army's power changed.
signal slots_changed

const PORTRAIT_SIZE := Vector2(40, 40)
const ARMY_PORTRAIT_SIZE := Vector2(28, 28)
const SLOT_SIZE := Vector2(148, 48)
const NAME_WIDTH := 116.0
const DRAG_KEY := "army_card" ## Key of the drag data: the card's instance id.

var game: GameState
var content: Content

@onready var champion_rows: VBoxContainer = %Rows
@onready var card_scroll: ScrollContainer = %Scroll
@onready var card_list: VBoxContainer = %List
@onready var army_label: Label = %ArmyLabel
@onready var army_box: HBoxContainer = %Army


func _ready() -> void:
	super()
	# The whole card column takes a slotted card back.
	for target: Control in [card_scroll, card_list]:
		target.set_drag_forwarding(Callable(), _can_drop_on_list, _drop_on_list)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_clear(champion_rows)
	for champion in game.army.champions:
		champion_rows.add_child(_make_champion_row(champion))
	_refresh_cards()
	_refresh_army()


## Puts a card in a champion's slot. With the slots full, `replacing` is taken out to make room. False
## (nothing changes) when the champion is not in the army or the collection refuses.
func slot(champion_id: StringName, instance_id: int, replacing: int = -1) -> bool:
	if not _can_slot(champion_id, instance_id, replacing):
		return false
	if game.collection.get_slotted(champion_id).size() >= content.rules.champion_card_slots:
		game.collection.unslot_card(replacing)
	game.collection.slot_card(instance_id, champion_id, content.rules.champion_card_slots)
	_changed()
	return true


## Takes a card out of its champion's slot. False when it is not in one.
func unslot(instance_id: int) -> bool:
	if game == null or not game.collection.unslot_card(instance_id):
		return false
	_changed()
	return true


## The slot `index` (0-based) of a champion on screen, or null.
func get_slot(champion_id: StringName, index: int) -> Control:
	return champion_rows.find_child("Slot_%s_%d" % [champion_id, index], true, false) as Control


## The list row a kind of card is dragged from, or null.
func get_card_row(card_id: StringName) -> Control:
	return card_list.get_node_or_null("Card_%s" % card_id) as Control


func _changed() -> void:
	refresh() # the old controls are only queued for deletion, so this is safe from their own signals
	slots_changed.emit()


func _can_slot(champion_id: StringName, instance_id: int, replacing: int) -> bool:
	if game == null or game.army.get_champion(champion_id) == null:
		return false
	var cards := game.collection
	if not cards.owns(instance_id) or cards.get_slot_owner(instance_id) == champion_id:
		return false
	return cards.get_slotted(champion_id).size() < content.rules.champion_card_slots \
		or cards.get_slot_owner(replacing) == champion_id


func _make_champion_row(champion: StackState) -> PanelContainer:
	var type := champion.type
	var panel := PanelContainer.new()
	panel.name = "Champion_%s" % type.id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(_portrait(type, PORTRAIT_SIZE))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	lines.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	row.add_child(lines)
	lines.add_child(_label("Name", type.display_name))
	var stats := _label("Stats", "HP %d · MAG %d" % [champion.get_total_hp(), type.mag])
	stats.theme_type_variation = &"MutedLabel"
	lines.add_child(stats)
	var slotted := game.collection.get_slotted(type.id)
	for index in content.rules.champion_card_slots:
		row.add_child(_make_slot(type.id, index, slotted[index] if index < slotted.size() else -1))
	return panel


func _make_slot(champion_id: StringName, index: int, instance_id: int) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "Slot_%s_%d" % [champion_id, index]
	box.theme_type_variation = &"PanelRow"
	box.custom_minimum_size = SLOT_SIZE
	box.set_meta("instance_id", instance_id)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var card := _card_of(instance_id)
	var label := _label("Card", "Empty slot" if instance_id == -1 else _card_name(instance_id))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = true
	if instance_id == -1:
		label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	if instance_id != -1:
		box.tooltip_text = card.description if card != null else ""
		var remove := Button.new()
		remove.name = "Remove"
		remove.text = "×"
		remove.tooltip_text = "Take the card out"
		remove.focus_mode = Control.FOCUS_NONE
		remove.custom_minimum_size = Vector2(28, 28)
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		remove.pressed.connect(func() -> void: unslot(instance_id))
		row.add_child(remove)
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(box, instance_id),
		func(_at: Vector2, data: Variant) -> bool: return _can_slot(champion_id, _dragged(data), instance_id),
		func(_at: Vector2, data: Variant) -> void: slot(champion_id, _dragged(data), instance_id))
	return box


## One row per kind of card not in a slot: how many, its cost and how many are in the commander's deck.
## Dragging the row takes one copy, a deck copy last.
func _refresh_cards() -> void:
	_clear(card_list)
	var cards := game.collection
	var free: Dictionary[StringName, Array] = {} ## Card id -> instance ids outside the slots.
	for instance_id in cards.get_instance_ids():
		if cards.get_slot_owner(instance_id) != &"":
			continue
		var card_id := cards.get_card_id(instance_id)
		if not free.has(card_id):
			free[card_id] = []
		free[card_id].append(instance_id)
	var ids: Array = free.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for card_id: StringName in ids:
		card_list.add_child(_make_card_row(card_id, free[card_id]))
	if ids.is_empty():
		var none := _label("None", "Every card is in a slot")
		none.theme_type_variation = &"MutedLabel"
		card_list.add_child(none)


func _make_card_row(card_id: StringName, instance_ids: Array) -> PanelContainer:
	var in_deck := 0
	var dragged: int = instance_ids[0]
	for instance_id: int in instance_ids:
		if game.collection.is_equipped(instance_id):
			in_deck += 1
		else:
			dragged = instance_id
	var box := PanelContainer.new()
	box.name = "Card_%s" % card_id
	box.theme_type_variation = &"PanelRow"
	box.set_meta("instance_id", dragged)
	box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var card := _card_of(dragged)
	box.tooltip_text = card.description if card != null else ""
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(_label("Count", "%d×" % instance_ids.size()))
	var name_label := _label("Name", _card_name(dragged))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	row.add_child(name_label)
	var deck_label := _label("InDeck", "%d in deck" % in_deck)
	deck_label.theme_type_variation = &"MutedLabel"
	row.add_child(deck_label)
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(box, dragged),
		_can_drop_on_list, _drop_on_list)
	return box


## Drag data for a card, with its name following the mouse; null for an empty slot.
func _drag(source: Control, instance_id: int) -> Variant:
	if instance_id == -1:
		return null
	var preview := _label("Preview", _card_name(instance_id))
	preview.theme = theme
	source.set_drag_preview(preview)
	return {DRAG_KEY: instance_id}


func _dragged(data: Variant) -> int:
	return data[DRAG_KEY] if data is Dictionary and data.has(DRAG_KEY) else -1


func _can_drop_on_list(_at: Vector2, data: Variant) -> bool:
	return game != null and game.collection.get_slot_owner(_dragged(data)) != &""


func _drop_on_list(_at: Vector2, data: Variant) -> void:
	unslot(_dragged(data))


func _refresh_army() -> void:
	_clear(army_box)
	army_label.text = "Army (%d / %d stacks)" % [game.army.stacks.size(), content.rules.army_max_stacks]
	for stack in game.army.stacks:
		var chip := PanelContainer.new()
		chip.name = "Stack_%s" % stack.type.id
		chip.theme_type_variation = &"PanelRow"
		chip.tooltip_text = stack.type.display_name
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(row)
		row.add_child(_portrait(stack.type, ARMY_PORTRAIT_SIZE))
		row.add_child(_label("Count", "× %d" % stack.count))
		army_box.add_child(chip)


func _card_of(instance_id: int) -> CardData:
	return content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData


func _card_name(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.display_name if card != null else String(game.collection.get_card_id(instance_id))


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _portrait(definition: UnitTypeData, portrait_size: Vector2) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = Portraits.load_for(definition.portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = portrait_size
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return portrait


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label
