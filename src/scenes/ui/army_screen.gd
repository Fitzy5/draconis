class_name ArmyScreen
extends FloatingPanel
## The army screen (ROADMAP 4b.4.13): the stat card (UnitCard) of the commander, of every champion and of every creature stack,
## each with the places for its equipment under it, then the empty places of the army.
## - An object dragged from the inventory onto a unit is put on; onto a worn one, it takes its place. Dragged off a unit, it goes
##   to another unit or back to the inventory. A right click takes it off too.
## - A stack dragged by its card to an empty place is split in two halves; dropped on a stack of the same type and tier, the two join.
## A stack that reached a level has its new traits to pick from under them, one stack at a time.
## PartyPanels opens it (T). The rules stay in GameState.

## A stack picked a trait, was split or joined another, or equipment moved: the army's power changed.
signal army_changed

const TRAIT_SIZE := Vector2(150, 48)
const SLOT_SIZE := Vector2(26, 26)
const STACK_KEY := &"army_stack" ## In the data of a drag: the id of the stack.
const CARD_STEP := 182.0 ## Width of a card with its gap.
const MOST_COLUMNS := 7
const LEAST_COLUMNS := 3
const ROOM_BESIDE := 640.0 ## Left free beside the screen: the inventory, and the corner of the map screen with the minimap.
const ROOM_ABOVE_AND_BELOW := 240.0 ## The commander's bars, the title and the buttons at the bottom.
const REFUSED_TINT := Color(0.45, 0.45, 0.5) ## Over the units that cannot wear what is being dragged.

var game: GameState
var content: Content

@onready var heading: IconLine = %Heading
@onready var cards_scroll: ScrollContainer = %CardsScroll
@onready var cards_box: VBoxContainer = %Cards
@onready var champion_rows: GridContainer = %Rows ## The commander, then the champions.
@onready var army_label: IconLine = %ArmyLabel
@onready var army_box: GridContainer = %Army
@onready var trait_pick: Control = %TraitPick
@onready var trait_title: Label = %TraitTitle
@onready var trait_choices: HBoxContainer = %TraitChoices


func _ready() -> void:
	super()
	(%AutoPick as Button).pressed.connect(auto_pick)
	cards_box.minimum_size_changed.connect(_fit_cards)
	get_viewport().size_changed.connect(_fit_cards)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_show_heroes()
	_clear(champion_rows)
	champion_rows.add_child(_make_commander_card())
	for champion in game.army.champions:
		champion_rows.add_child(_make_card(champion, "Champion"))
	_refresh_army()
	_fit_cards()


## As many cards side by side as the window has room for; the rest scrolls.
func _fit_cards() -> void:
	var window := get_viewport_rect().size
	var columns := clampi(floori((window.x - ROOM_BESIDE) / CARD_STEP), LEAST_COLUMNS, MOST_COLUMNS)
	champion_rows.columns = columns
	army_box.columns = columns
	var needed := cards_box.get_combined_minimum_size()
	var height := minf(needed.y, window.y - ROOM_ABOVE_AND_BELOW)
	var bar := cards_scroll.get_v_scroll_bar().get_combined_minimum_size().x if height < needed.y else 0.0
	cards_scroll.custom_minimum_size = Vector2(needed.x + bar, height)
	if visible:
		reset_size.call_deferred()


## "2/4 1": the hero places, never more than there are heroes, and those in dungeons if they are fewer.
func _show_heroes() -> void:
	var heroes := game.army.champions.size()
	var outside := mini(game.commander.get_hero_places(Ids.ARENA_OVERWORLD, content.rules), heroes)
	var inside := mini(game.commander.get_hero_places(Ids.ARENA_DUNGEON, content.rules), heroes)
	heading.hint = "Heroes that can fight at once"
	heading.show_text("%s %d/%d%s" % [Glyph.HERO, outside, heroes, "" if inside == outside else "  %s%d" % [Glyph.DUNGEON, inside]])


func _changed(sound: StringName) -> void:
	Audio.play(sound)
	refresh() # the old controls are only queued for deletion, so this is safe from their own signals
	army_changed.emit()


## Tells of a change the game accepted; plays the error sound for one it refused.
func _finish(done: bool, sound: StringName) -> void:
	if done:
		_changed(sound)
	else:
		Audio.play(&"error")


# --- Cards ----------------------------------------------------------------------------------


func _make_commander_card() -> PanelContainer:
	var card := UnitCard.new()
	var stack := game.commander.make_battle_stack(-1, content.rules)
	if stack != null:
		card.show_unit(stack, content.rules, "Lv %d" % game.commander.level, game.commander.get_spell_power())
	return _frame_card(card, game.commander.type.id, "Commander")


## The stat card of a champion or a stack.
func _make_card(unit: StackState, node_name: String) -> PanelContainer:
	var card := UnitCard.create(unit, content.rules, game.commander)
	var panel := _frame_card(card, unit.get_deploy_id(), node_name)
	if unit.type.kind == Ids.UNIT_KIND_CREATURE:
		card.level_label.mouse_filter = Control.MOUSE_FILTER_PASS
		card.level_label.tooltip_text = UnitSheet.level_line(unit, content.rules)
		if unit.barracks_tier > 1:
			card.level_label.text = "%s  %s" % [UnitTiers.NUMERALS[unit.barracks_tier], card.level_label.text]
		if unit.count > 1:
			panel.mouse_default_cursor_shape = Control.CURSOR_DRAG
	return panel


## A card on its own ground, with the equipment of the unit under it. It takes equipment, and a stack takes stacks of its type.
func _frame_card(card: UnitCard, unit_id: StringName, node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "%s_%s" % [node_name, unit_id]
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	panel.set_meta(&"unit_id", unit_id)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lines)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lines.add_child(card)
	lines.add_child(_make_slots(unit_id))
	panel.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_stack(panel, unit_id),
		func(_at: Vector2, data: Variant) -> bool: return _can_drop_on_unit(unit_id, data),
		func(_at: Vector2, data: Variant) -> void: _drop_on_unit(unit_id, data))
	return panel


## A place of the army without a stack.
func _make_empty_place(index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Empty_%d" % index
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size = Vector2(UnitCard.WIDTH, UnitCard.PORTRAIT_SIZE.y)
	panel.tooltip_text = "Empty place. Drag a stack here to split it in half."
	var sign_label := Label.new()
	sign_label.text = "+"
	sign_label.theme_type_variation = &"MutedLabel"
	sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(sign_label)
	panel.set_drag_forwarding(Callable(),
		func(_at: Vector2, data: Variant) -> bool: return _is_stack(data) and game.army.find_stack(data[STACK_KEY]).count > 1,
		func(_at: Vector2, data: Variant) -> void: split(data[STACK_KEY]))
	return panel


func _refresh_army() -> void:
	_clear(army_box)
	army_label.hint = "Stacks, and the stealth of the army on the map and in dungeons"
	army_label.show_text("%s %d/%d  %s%d  %s%s%d" % [Glyph.STACK, game.army.stacks.size(), content.rules.army_max_stacks,
		Glyph.STEALTH, roundi(game.army.get_stealth(game.commander, Ids.ARENA_OVERWORLD, content.rules)),
		Glyph.DUNGEON, Glyph.STEALTH, roundi(game.army.get_stealth(game.commander, Ids.ARENA_DUNGEON, content.rules))])
	for stack in game.army.stacks:
		army_box.add_child(_make_card(stack, "Stack"))
	for index in range(game.army.stacks.size(), content.rules.army_max_stacks):
		army_box.add_child(_make_empty_place(index + 1))
	_refresh_trait_pick()


# --- Stacks ---------------------------------------------------------------------------------


func _is_stack(data: Variant) -> bool:
	return data is Dictionary and data.has(STACK_KEY) and game.army.find_stack(data[STACK_KEY]) != null


func _drag_stack(panel: Control, unit_id: StringName) -> Variant:
	var stack := game.army.find_stack(unit_id)
	if stack == null:
		return null
	var picture := UnitFace.portrait(stack.type)
	picture.size = picture.custom_minimum_size
	panel.set_drag_preview(picture)
	return {STACK_KEY: unit_id}


## Moves half of a stack to an empty place.
func split(stack_id: StringName) -> void:
	_finish(game.split_stack(stack_id, content.rules), &"unit_place")


# --- Equipment ------------------------------------------------------------------------------


## A square for each place for equipment a unit has now, and for those a stack opens with its level.
func _make_slots(unit_id: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Gear"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var worn := game.get_worn(unit_id)
	var places := game.get_gear_places(unit_id, content.rules)
	var opens := content.rules.army_gear_levels if game.army.find_stack(unit_id) != null else ([] as Array[int])
	for i in maxi(maxi(places, opens.size()), worn.size()):
		var item := worn[i] if i < worn.size() else null
		row.add_child(_make_slot(unit_id, i, item, 0 if i < places else opens[i]))
	return row


## `opens_at`: the level that opens the place, 0 when it is open.
func _make_slot(unit_id: StringName, index: int, item: GearData, opens_at: int) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.name = "Slot_%d" % (index + 1)
	slot.add_theme_stylebox_override("panel", _slot_ground())
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.custom_minimum_size = SLOT_SIZE
	var closed := "Opens at level %d" % opens_at if opens_at > 0 else ""
	if item == null:
		slot.tooltip_text = "Empty: drag an object here from the inventory (I)" if closed == "" else closed
		if closed != "":
			var lock := IconLine.create(Glyph.LOCK, "Lock")
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			slot.add_child(lock)
		return slot # what is dropped on it goes to the unit
	slot.add_child(ListRow.make_icon(InventoryScreen.item_icon(item.icon)))
	slot.tooltip_text = "%s\n%s%s" % [item.display_name, UnitSheet.break_lines(InventoryScreen.describe_item(item, game, content.rules)),
		"" if closed == "" else "\n" + closed]
	slot.mouse_default_cursor_shape = Control.CURSOR_DRAG
	slot.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return GearDrag.start(slot, item, unit_id),
		func(_at: Vector2, data: Variant) -> bool: return _can_wear(unit_id, data, item),
		func(_at: Vector2, data: Variant) -> void: _wear(unit_id, data, item))
	slot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_finish(game.unequip_item(unit_id, item, content.rules), &"gear_equip"))
	return slot


## A dark square with a thin edge, so that an empty place shows on the card.
static func _slot_ground() -> StyleBoxFlat:
	var ground := StyleBoxFlat.new()
	ground.bg_color = Palette.shared().menu_back
	ground.border_color = Palette.shared().menu_line
	ground.set_border_width_all(1)
	ground.set_content_margin_all(4.0)
	ground.anti_aliasing = false
	return ground


func _can_drop_on_unit(unit_id: StringName, data: Variant) -> bool:
	if _is_stack(data):
		return game.army.can_merge(data[STACK_KEY], unit_id)
	return _can_wear(unit_id, data, null)


func _drop_on_unit(unit_id: StringName, data: Variant) -> void:
	if _is_stack(data):
		_finish(game.merge_stacks(data[STACK_KEY], unit_id), &"unit_place")
	else:
		_wear(unit_id, data, null)


## Whether a unit can put a dragged object on, in a free place or in that of `instead_of`.
func _can_wear(unit_id: StringName, data: Variant, instead_of: GearData) -> bool:
	return GearDrag.is_gear(data) and data[GearDrag.WEARER] != unit_id \
		and game.can_wear(unit_id, data[GearDrag.ITEM], content.rules, instead_of)


func _wear(unit_id: StringName, data: Variant, instead_of: GearData) -> void:
	var item: GearData = data[GearDrag.ITEM]
	if GearDrag.is_worn(data):
		game.unequip_item(data[GearDrag.WEARER], item, content.rules)
	_finish(game.equip_item(unit_id, item, content.rules, instead_of), &"gear_equip")


## While an object is dragged, the units that cannot wear it are dark.
func _notification(what: int) -> void:
	if what != NOTIFICATION_DRAG_BEGIN and what != NOTIFICATION_DRAG_END or not is_node_ready() or game == null:
		return
	var data: Variant = get_viewport().gui_get_drag_data() if what == NOTIFICATION_DRAG_BEGIN else null
	for panel: Control in champion_rows.get_children() + army_box.get_children():
		var can_take := true
		if GearDrag.is_gear(data):
			var unit_id: StringName = panel.get_meta(&"unit_id", &"")
			can_take = unit_id != &"" and (data[GearDrag.WEARER] == unit_id or _can_wear(unit_id, data, null)
				or game.get_worn(unit_id).any(func(worn: GearData) -> bool: return _can_wear(unit_id, data, worn)))
		panel.modulate = Color.WHITE if can_take else REFUSED_TINT


# --- Traits ---------------------------------------------------------------------------------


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
	trait_title.text = "%s Lv %d: pick one" % [stack.type.display_name, level]
	for unit_trait in stack.trait_offer:
		trait_choices.add_child(_make_trait_button(stack, unit_trait))


## The trait at the tier it would have; the color of the star is its rarity, and what it does in all shows over its name.
func _make_trait_button(stack: StackState, unit_trait: UnitTraitData) -> Button:
	var tier := stack.traits.count(unit_trait) + 1
	var button := Button.new()
	button.name = "Trait_%s" % unit_trait.id
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(lines)
	var star := TraitStar.create(unit_trait.rarity)
	star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(star)
	var title_label := TermLabel.create(unit_trait.get_tier_name(tier), "%s\n%s" % [
		UnitSheet.break_lines(unit_trait.get_text(tier)), String(unit_trait.rarity).capitalize()])
	title_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(title_label)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = TRAIT_SIZE
	button.pressed.connect(pick_trait.bind(stack.get_deploy_id(), unit_trait.id))
	return button


func pick_trait(stack_id: StringName, trait_id: StringName) -> void:
	if game.pick_trait(stack_id, trait_id, content):
		_changed(&"card_play")


## Picks every open trait of the stack on show.
func auto_pick() -> void:
	var stack := get_picking_stack()
	if stack != null:
		game.auto_pick_traits(stack.get_deploy_id(), content)
		_changed(&"card_play")


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
