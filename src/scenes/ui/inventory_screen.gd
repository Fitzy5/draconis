class_name InventoryScreen
extends FloatingPanel
## The inventory: the objects nobody wears, and nothing else. Each is dragged onto a unit of the army screen, which can be
## open beside it, and an object that a unit wears is dragged back here. PartyPanels opens it (I or G). The rules stay in GameState.
## Never opened in a battle.

## Gear moved: stats and the army's power may have changed.
signal inventory_changed

const ICON_PATH := "res://art/ui/icons/%s.png"
const ITEM_ICON := 32.0
const EMPTY_TEXT := "Nothing here yet"

var game: GameState
var content: Content

@onready var bag_note: IconLine = %BagNote
@onready var bag_scroll: ScrollContainer = %BagScroll
@onready var bag_box: VBoxContainer = %Bag


func _ready() -> void:
	super()
	# The whole panel takes worn gear back.
	set_drag_forwarding(Callable(), _can_drop_in_bag, _drop_in_bag)
	for target: Control in [bag_scroll, bag_box]:
		target.set_drag_forwarding(Callable(), _can_drop_in_bag, _drop_in_bag)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds the list from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	for child in bag_box.get_children():
		bag_box.remove_child(child)
		child.queue_free()
	var total := 0
	for item: GearData in game.army.gear_bag:
		var count := game.army.gear_bag[item]
		total += count
		bag_box.add_child(_make_item(item, count))
	if total == 0:
		var empty := Label.new()
		empty.name = "Empty"
		empty.text = EMPTY_TEXT
		empty.theme_type_variation = &"MutedLabel"
		bag_box.add_child(empty)
	bag_note.hint = "Drag an object onto a unit in the Army screen (T)"
	bag_note.show_text("%s %d" % [Glyph.BAG, total])


## The picture of an item (GearData.icon).
static func item_icon(icon: StringName) -> Texture2D:
	return load(ICON_PATH % icon) as Texture2D


## "For anyone: +20% ATK".
static func describe_item(item: GearData, new_game_state: GameState, rules: RulesConfig) -> String:
	return "%s: %s" % [UnitSheet.wearer_text(item, new_game_state.commander), UnitSheet.item_text(item, rules)]


func _make_item(item: GearData, count: int) -> ListRow:
	var row := ListRow.create("Item_%s" % item.id, item_icon(item.icon),
		item.display_name if count == 1 else "%s ×%d" % [item.display_name, count],
		("%s  %s" % [UnitSheet.wearer_icons(item, game.commander), UnitSheet.item_icons(item, content.rules)]).strip_edges(),
		describe_item(item, game, content.rules), Color.WHITE, ITEM_ICON)
	row.mouse_default_cursor_shape = Control.CURSOR_DRAG
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return GearDrag.start(row, item, GearDrag.BAG),
		_can_drop_in_bag, _drop_in_bag)
	return row


func _can_drop_in_bag(_at: Vector2, data: Variant) -> bool:
	return GearDrag.is_worn(data)


func _drop_in_bag(_at: Vector2, data: Variant) -> void:
	var done := game.unequip_item(data[GearDrag.WEARER], data[GearDrag.ITEM], content.rules)
	Audio.play(&"gear_equip" if done else &"error")
	if done:
		refresh() # the old controls are only queued for deletion, so this is safe from their own signals
		inventory_changed.emit()
