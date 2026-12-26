class_name ArmyScreen
extends FloatingPanel
## The army panel of the overworld (M11-T6, ROADMAP 4b.4.13): every champion with its card slots, the cards
## that can go in them, and the creature stacks. A stack that reached a level has its new traits to pick from under them, one stack at a time.
## A card is dragged from the list into a slot (on a filled slot
## it replaces that card), or from one champion to another; dragging it back to the list, or the slot's X button,
## takes it out. A slotted card is not in the commander's deck. Opened from the overworld HUD (Army button or
## T). The rules stay in CardCollection; this only shows the game and sends the order.

## A card went into or out of a slot, or a stack picked a trait: the commander's deck and the army's power changed.
signal slots_changed

const SLOT_SIZE := Vector2(180, 40)
const NAME_WIDTH := 206.0
const TRAIT_SIZE := Vector2(180, 96)

var game: GameState
var content: Content

@onready var heading: Label = %Heading
@onready var champion_rows: VBoxContainer = %Rows
@onready var card_scroll: ScrollContainer = %Scroll
@onready var card_list: GridContainer = %List
@onready var army_label: Label = %ArmyLabel
@onready var army_box: HFlowContainer = %Army
@onready var trait_pick: Control = %TraitPick
@onready var trait_title: Label = %TraitTitle
@onready var trait_choices: HBoxContainer = %TraitChoices


func _ready() -> void:
	super()
	(%AutoPick as Button).pressed.connect(auto_pick)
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
	heading.text = _describe_heroes()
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
	game.collection.place_in_slot(instance_id, champion_id, content.rules.champion_card_slots, replacing)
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


## "2 of 4 heroes can fight (1 in dungeons)": the hero places, never more than there are heroes.
func _describe_heroes() -> String:
	var heroes := game.army.champions.size()
	var outside := mini(game.commander.get_hero_places(Ids.ARENA_OVERWORLD, content.rules), heroes)
	var inside := mini(game.commander.get_hero_places(Ids.ARENA_DUNGEON, content.rules), heroes)
	var text := "%d of %d %s can fight" % [outside, heroes, "hero" if heroes == 1 else "heroes"]
	if inside != outside:
		text += " (%d in dungeons)" % inside
	return text + ". Drag a card into a slot."


func _changed() -> void:
	Audio.play(&"card_play")
	refresh() # the old controls are only queued for deletion, so this is safe from their own signals
	slots_changed.emit()


func _can_slot(champion_id: StringName, instance_id: int, replacing: int) -> bool:
	if game == null or game.army.get_champion(champion_id) == null:
		return false
	return game.collection.can_place_in_slot(
		instance_id, champion_id, content.rules.champion_card_slots, replacing)


func _make_champion_row(champion: StackState) -> PanelContainer:
	var type := BaseStats.raise(champion.type, game.commander)
	var panel := PanelContainer.new()
	panel.name = "Champion_%s" % type.id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var face := UnitFace.create(type, "HP %d · MAG %d" % [champion.top_hp, type.mag], "Stats", NAME_WIDTH)
	(face.find_child("Name", true, false) as Label).text = "%s, %s" % [type.display_name, type.get_class_title()]
	row.add_child(face)
	var slotted := game.collection.get_slotted(type.id)
	for index in content.rules.champion_card_slots:
		row.add_child(_make_slot(type.id, index, slotted[index] if index < slotted.size() else -1))
	return panel


## A card face when the slot is filled, else an empty box.
func _make_slot(champion_id: StringName, index: int, instance_id: int) -> PanelContainer:
	var box: PanelContainer
	if instance_id == -1:
		box = PanelContainer.new()
		box.theme_type_variation = &"PanelRow"
		var label := _label("Card", "Empty slot")
		label.theme_type_variation = &"MutedLabel"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	else:
		var face := CardFace.create(_card_of(instance_id), _card_name(instance_id), "Card", CardFace.Picture.NONE)
		face.name_label.clip_text = true
		face.tooltip_text = _card_text(instance_id)
		var remove := Button.new()
		remove.name = "Remove"
		remove.text = "×"
		remove.tooltip_text = "Take the card out"
		remove.focus_mode = Control.FOCUS_NONE
		remove.custom_minimum_size = Vector2(28, 28)
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		remove.pressed.connect(func() -> void: unslot(instance_id))
		face.head.add_child(remove)
		box = face
	box.name = "Slot_%s_%d" % [champion_id, index]
	box.custom_minimum_size = SLOT_SIZE
	box.set_meta("instance_id", instance_id)
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(box, instance_id),
		func(_at: Vector2, data: Variant) -> bool:
			return _can_slot(champion_id, CardFace.dragged(data), instance_id),
		func(_at: Vector2, data: Variant) -> void: slot(champion_id, CardFace.dragged(data), instance_id))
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
	for instance_id: int in instance_ids:
		if game.collection.is_equipped(instance_id):
			in_deck += 1
	var copy := CardFace.free_copy(game.collection, card_id)
	var box := CardFace.create(_card_of(copy), _card_name(copy))
	box.name = "Card_%s" % card_id
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	box.set_meta("instance_id", copy)
	box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	box.tooltip_text = "%s\n%d in the commander's deck" % [_card_text(copy), in_deck]
	box.name_label.clip_text = true
	box.add_count("%d×" % instance_ids.size())
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(box, copy),
		_can_drop_on_list, _drop_on_list)
	return box


func _drag(source: Control, instance_id: int) -> Variant:
	if instance_id == -1:
		return null
	return CardFace.drag(source, instance_id, _card_of(instance_id), _card_name(instance_id), theme)


func _can_drop_on_list(_at: Vector2, data: Variant) -> bool:
	return game != null and game.collection.get_slot_owner(CardFace.dragged(data)) != &""


func _drop_on_list(_at: Vector2, data: Variant) -> void:
	unslot(CardFace.dragged(data))


func _refresh_army() -> void:
	_clear(army_box)
	army_label.text = "Army (%d / %d stacks). Stealth %d on the map, %d in dungeons" % [
		game.army.stacks.size(), content.rules.army_max_stacks,
		roundi(game.army.get_stealth(game.commander, Ids.ARENA_OVERWORLD, content.rules)),
		roundi(game.army.get_stealth(game.commander, Ids.ARENA_DUNGEON, content.rules))]
	for stack in game.army.stacks:
		army_box.add_child(UnitFace.chip(stack, content.rules))
	_refresh_trait_pick()


## The first stack with a trait to pick, or null.
func get_picking_stack() -> StackState:
	for stack in game.army.stacks:
		if stack.has_open_trait(content.rules) and not stack.trait_offer.is_empty():
			return stack
	return null


func _refresh_trait_pick() -> void:
	_clear(trait_choices)
	var stack := get_picking_stack()
	trait_pick.visible = stack != null
	if stack == null:
		return
	var level := stack.traits.size() + 2
	trait_title.text = "%s, level %d: pick a trait" % [stack.type.display_name, level]
	for unit_trait in stack.trait_offer:
		trait_choices.add_child(_make_trait_button(stack, unit_trait))


## The trait at the tier it would have, with its rarity and what it does in all.
func _make_trait_button(stack: StackState, unit_trait: UnitTraitData) -> Button:
	var tier := stack.traits.count(unit_trait) + 1
	var button := Button.new()
	button.name = "Trait_%s" % unit_trait.id
	button.text = "%s\n%s\n%s" % [unit_trait.get_tier_name(tier), String(unit_trait.rarity).capitalize(), unit_trait.get_text(tier)]
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = TRAIT_SIZE
	button.pressed.connect(pick_trait.bind(stack.type.id, unit_trait.id))
	return button


func pick_trait(type_id: StringName, trait_id: StringName) -> void:
	if game.pick_trait(type_id, trait_id, content):
		_changed()


## Picks every open trait of the stack on show.
func auto_pick() -> void:
	var stack := get_picking_stack()
	if stack != null:
		game.auto_pick_traits(stack.type.id, content)
		_changed()


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)


func _card_text(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.description if card != null else ""


func _card_name(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.display_name if card != null else String(game.collection.get_card_id(instance_id))


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label
