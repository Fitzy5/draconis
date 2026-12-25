class_name CardsScreen
extends FloatingPanel
## The Spells screen (ROADMAP 4f): on the left the pool the player draws from in battle, one row per kind of spell with
## its number of copies; on the right every hero with its spell slots. A spell moves with a button (to the hero picked,
## or back to the pool) or by dragging: onto a slot (a filled slot swaps), between heroes, or back onto the pool.
## Opened from the overworld HUD (Spells button or C); X, Esc or C again closes it. The rules stay in CardCollection.

## A spell went into or out of a hero's slot: the pool and the army's power changed.
signal slots_changed

const HERO_PORTRAIT := 32
const LOCKED_ALPHA := 0.6 ## Of a card the commander cannot use yet.

var game: GameState
var content: Content
var selected := &"" ## Type id of the hero the pool's buttons equip.

@onready var summary_label: Label = %Summary
@onready var pool_scroll: ScrollContainer = %PoolScroll
@onready var rows: VBoxContainer = %Rows
@onready var hero_note: Label = %HeroNote
@onready var hero_rows: VBoxContainer = %Heroes


func _ready() -> void:
	super()
	# The whole pool takes a hero's spell back.
	for target: Control in [pool_scroll, rows]:
		target.set_drag_forwarding(Callable(), _can_drop_in_pool, _drop_in_pool)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds both sides from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var heroes := game.army.champions
	if game.army.get_champion(selected) == null:
		selected = heroes[0].type.id if not heroes.is_empty() else &""
	_clear(rows)
	_clear(hero_rows)
	var entries := describe_pool(game.collection, content, game.commander.skills)
	summary_label.text = "%d ability cards. You draw %d each turn in battle." % [
		game.collection.get_equipped_ids().filter(_is_usable).size(), game.commander.get_hand_size(content.rules)]
	for entry in entries:
		rows.add_child(_make_row(entry))
	hero_note.text = "No heroes yet." if heroes.is_empty() \
		else "Heroes use these on their own turns, without mana."
	for hero in heroes:
		hero_rows.add_child(_make_hero(hero))


## Shows which hero the pool's buttons equip.
func select(hero_id: StringName) -> void:
	selected = hero_id
	refresh()


## Equips a spell on a hero. With the slots full, `replacing` goes back to the pool. False when nothing changes.
func equip(hero_id: StringName, instance_id: int, replacing := -1) -> bool:
	return _finish(_can_equip(hero_id, instance_id, replacing) and game.collection.place_in_slot(
		instance_id, hero_id, content.rules.champion_card_slots, replacing))


## Takes a spell from its hero, back into the pool. False when no hero holds it.
func take_back(instance_id: int) -> bool:
	return _finish(game.collection.unslot_card(instance_id))


## The slot `index` (0-based) of a hero on screen, or null.
func get_slot(hero_id: StringName, index: int) -> Control:
	return hero_rows.find_child("Slot_%s_%d" % [hero_id, index], true, false) as Control


## One entry per kind of card with a copy no hero holds, in card id order: {"card_id", "name", "count" (those copies),
## "drawn" (how many of them are in the combat deck), "cost", "text", "arenas"} ("arenas" is "" when usable in both, else
## e.g. "Overworld only"), "locked" (the commander cannot play it yet, so it is not drawn). Ids missing from the catalog are listed with their id as the name.
static func describe_pool(cards: CardCollection, catalog: Content, learned: SkillState = null) -> Array[Dictionary]:
	var counts: Dictionary[StringName, int] = {}
	var drawn: Dictionary[StringName, int] = {}
	for instance_id in cards.get_instance_ids():
		if cards.get_slot_owner(instance_id) != &"":
			continue
		var card_id := cards.get_card_id(instance_id)
		counts[card_id] = counts.get(card_id, 0) + 1
		if cards.is_equipped(instance_id):
			drawn[card_id] = drawn.get(card_id, 0) + 1
	var ids := counts.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var entries: Array[Dictionary] = []
	for card_id: StringName in ids:
		var data := catalog.cards.get_by_id(card_id) as CardData
		if learned != null:
			data = learned.improve_card(data, catalog.rules)
		entries.append({
			"card_id": card_id,
			"name": data.display_name if data != null else String(card_id),
			"count": counts[card_id],
			"drawn": drawn.get(card_id, 0),
			"locked": data != null and learned != null and not learned.can_use(data, catalog.rules),
			"cost": data.cost if data != null else 0,
			"text": data.description if data != null else "",
			"arenas": describe_arenas(data.allowed_arenas) if data != null else "",
		})
	return entries


## "" when a card works in every arena, else "Overworld only" / "Dungeon only".
static func describe_arenas(arenas: Array[StringName]) -> String:
	if arenas.has(Ids.ARENA_OVERWORLD) and arenas.has(Ids.ARENA_DUNGEON):
		return ""
	var names: PackedStringArray = []
	for arena in arenas:
		names.append(String(arena).capitalize())
	return "%s only" % " and ".join(names)


func _finish(done: bool) -> bool:
	Audio.play(&"card_play" if done else &"error")
	if done:
		refresh() # the old controls are only queued for deletion, so this is safe from their own signals
		slots_changed.emit()
	return done


func _can_equip(hero_id: StringName, instance_id: int, replacing := -1) -> bool:
	return game.army.get_champion(hero_id) != null and game.collection.can_place_in_slot(
		instance_id, hero_id, content.rules.champion_card_slots, replacing)


func _make_row(entry: Dictionary) -> Control:
	var card_id: StringName = entry["card_id"]
	var copy := CardFace.free_copy(game.collection, card_id)
	var row := _make_face(copy)
	row.name = "Row_%s" % card_id
	row.add_count("%d×" % entry["count"])
	if entry["locked"]:
		row.add_note("Locked", "You can't use this yet")
		row.modulate.a = LOCKED_ALPHA
	elif entry["drawn"] < entry["count"]:
		row.add_note("Drawn", "%d not drawn" % (entry["count"] - entry["drawn"]))
	var text: String = entry["text"]
	if entry["arenas"] != "" and not text.contains(entry["arenas"]): # most rules texts already say it
		text += "  (%s)" % entry["arenas"]
	row.add_text(text)
	row.mouse_entered.connect(Audio.play.bind(&"card_hover"))
	var hero := game.army.get_champion(selected)
	if hero != null:
		var button := _button("Equip", "Equip on the %s" % hero.type.display_name, equip.bind(selected, copy))
		button.disabled = not _can_equip(selected, copy)
		if button.disabled:
			button.tooltip_text = "Both slots are full: drag the card onto one to swap"
		row.head.add_child(button)
	row.mouse_default_cursor_shape = Control.CURSOR_DRAG
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(row, copy),
		_can_drop_in_pool, _drop_in_pool)
	return row


## A hero: its name (press it to equip this one from the pool), then its slots.
func _make_hero(hero: StackState) -> PanelContainer:
	var type := hero.type
	var panel := PanelContainer.new()
	panel.name = "Hero_%s" % type.id
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lines)
	var pick := _button("Pick", "Equip this hero", select.bind(type.id))
	pick.text = type.display_name
	pick.icon = Portraits.load_for(type.portrait)
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.add_theme_constant_override("icon_max_width", HERO_PORTRAIT)
	pick.toggle_mode = true
	pick.set_pressed_no_signal(type.id == selected)
	lines.add_child(pick)
	var slotted := game.collection.get_slotted(type.id)
	for index in content.rules.champion_card_slots:
		lines.add_child(_make_slot(type.id, index, slotted[index] if index < slotted.size() else -1))
	return panel


func _make_slot(hero_id: StringName, index: int, instance_id: int) -> PanelContainer:
	var box: PanelContainer
	if instance_id == -1:
		box = PanelContainer.new()
		box.theme_type_variation = &"PanelRow"
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		var label := Label.new()
		label.text = "Empty slot"
		label.theme_type_variation = &"MutedLabel"
		box.add_child(label)
	else:
		var face := _make_face(instance_id)
		var card := _card_of(instance_id)
		if card != null:
			face.add_text(card.description)
		face.head.add_child(_button("Remove", "Back to your pool", take_back.bind(instance_id)))
		face.mouse_default_cursor_shape = Control.CURSOR_DRAG
		box = face
	box.name = "Slot_%s_%d" % [hero_id, index]
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag(box, instance_id),
		func(_at: Vector2, data: Variant) -> bool: return _can_equip(hero_id, CardFace.dragged(data), instance_id),
		func(_at: Vector2, data: Variant) -> void: equip(hero_id, CardFace.dragged(data), instance_id))
	return box


func _is_usable(instance_id: int) -> bool:
	var card := _card_of(instance_id)
	return card != null and game.commander.skills.can_use(card, content.rules)


func _make_face(instance_id: int) -> CardFace:
	var face := CardFace.create(_card_of(instance_id), _card_name(instance_id))
	face.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	return face


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)


func _card_name(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.display_name if card != null else String(game.collection.get_card_id(instance_id))


func _drag(source: Control, instance_id: int) -> Variant:
	if instance_id == -1:
		return null
	return CardFace.drag(source, instance_id, _card_of(instance_id), _card_name(instance_id), theme)


func _can_drop_in_pool(_at: Vector2, data: Variant) -> bool:
	return game != null and game.collection.get_slot_owner(CardFace.dragged(data)) != &""


func _drop_in_pool(_at: Vector2, data: Variant) -> void:
	take_back(CardFace.dragged(data))


func _button(text: String, tooltip: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = text
	button.text = text
	button.tooltip_text = tooltip
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free() # a row may be the source of the drop that caused this
