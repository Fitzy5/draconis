class_name TimelineBar
extends PanelContainer
## The turn order bar of a battle (M11-T3): the next TURNS turns of the timeline as portraits, the turn
## being played first, in a gold frame that pulses. Each has a frame in its side's colour and, for creature stacks, the stack count.
## show_preview() draws another order (a card being aimed) with « (sooner) and » (later) under the turns
## that move. Chips slide to their new places when the order changes. Display only: it reads BattleState.

signal unit_hovered(unit_id: int) ## The mouse is on a chip; NO_UNIT when it leaves.
signal unit_clicked(unit_id: int)

const TURNS := 12
const CHIP := Vector2(80, 80)
const GAP := 4.0
const MARK_HEIGHT := 22.0
const FONT_SIZE := 26 ## The counts.
const MARK_FONT_SIZE := 38
const NOW_BORDER := 5
const NOW_SECONDS := 0.7 ## Of one pulse.
const SLIDE_SECONDS := 0.35
const NO_UNIT := -1
const SOONER := -1
const SAME := 0
const LATER := 1
const SOONER_TEXT := "«"
const LATER_TEXT := "»"
const NOW_TEXT := "▲"
const OTHERS_DIM := Color(1.0, 1.0, 1.0, 0.35) ## The other units' turns while one unit is highlighted.
const WAITING_DIM := Color(0.72, 0.72, 0.72) ## The turns to come, beside the one being played.
const FLASH_COLOR := Color(2.0, 1.8, 1.0)

var animate := true ## Off: chips snap into place.
var state: BattleState

var _chips: Dictionary[String, Control] = {} ## "unit id:nth turn of that unit" -> chip.
var _order: Array[int] = [] ## Unit ids on screen, left to right.
var _previewing := false
var _highlighted := NO_UNIT
var _slide: Tween

@onready var strip: Control = %Strip


func _ready() -> void:
	strip.custom_minimum_size = Vector2(TURNS * (CHIP.x + GAP) - GAP, CHIP.y + MARK_HEIGHT)


## Shows the battle's current turn order.
func show_state(new_state: BattleState) -> void:
	if new_state != state:
		_remove_all()
		state = new_state
	_previewing = false
	_show(state.preview_turns(TURNS), [])


## Shows `order` (from BattleCards.preview_timeline) instead of the current one, marking what moves.
## `targets` are the units the card is aimed at: when two turns swap places, their marks win.
func show_preview(order: Array[int], targets: Array[int] = []) -> void:
	if state == null:
		return
	_previewing = true
	_show(order, moved_marks(state.preview_turns(TURNS), order, targets))


func clear_preview() -> void:
	if _previewing:
		show_state(state)


func is_previewing() -> bool:
	return _previewing


func is_animating() -> bool:
	return _slide != null and _slide.is_running()


## Unit ids on screen, left to right.
func get_shown_ids() -> Array[int]:
	return _order.duplicate()


## The chip at a place in the bar (0 = the turn being played), or null.
func get_chip(index: int) -> Control:
	for chip: Control in _chips.values():
		if chip.get_meta("index") == index:
			return chip
	return null


## The mark under the chip at a place: "«", "»", "▲" (its turn) or nothing.
func get_mark(index: int) -> String:
	var chip := get_chip(index)
	return (chip.get_node("Mark") as Label).text if chip != null else ""


## Call when the turn being played ends: its chip leaves and the others keep their identity, so they slide
## one place to the left.
func drop_first_turn() -> void:
	var first := get_chip(0)
	if first == null:
		return
	var unit_id: int = first.get_meta("unit_id")
	_free_chip("%d:0" % unit_id)
	var nth := 1
	while _chips.has("%d:%d" % [unit_id, nth]):
		_chips["%d:%d" % [unit_id, nth - 1]] = _chips["%d:%d" % [unit_id, nth]]
		_chips.erase("%d:%d" % [unit_id, nth])
		nth += 1


## Keeps every turn of this unit bright and dims the others, so its own turns can be counted. NO_UNIT: all bright.
func highlight(unit_id: int) -> void:
	_highlighted = unit_id
	for chip: Control in _chips.values():
		_dim(chip)


func _dim(chip: Control) -> void:
	var color := Color.WHITE
	if _order.has(_highlighted):
		color = Color.WHITE if chip.get_meta("unit_id") == _highlighted else OTHERS_DIM
	elif chip.get_meta("index") != 0:
		color = WAITING_DIM
	(chip.get_node("Frame") as Control).modulate = color


## A short highlight on every chip of these units (a card moved them).
func flash(unit_ids: Array) -> void:
	if not animate:
		return
	for chip: Control in _chips.values():
		if unit_ids.has(chip.get_meta("unit_id")):
			chip.modulate = FLASH_COLOR
			chip.create_tween().tween_property(chip, "modulate", Color.WHITE, SLIDE_SECONDS * 2.0)


## For each turn of `after`: SOONER, LATER or SAME compared with `before`. Turns are matched as "the nth turn
## of this unit". The turns that keep their relative order (the most of them, preferring ones that are not
## `targets`) are SAME, so one unit jumping ahead does not mark everyone it passed. A turn that was not in
## `before` is SOONER, marked only for targets (others just scroll into view).
static func moved_marks(before: Array[int], after: Array[int], targets: Array[int] = []) -> Array[int]:
	var old_keys := _keys(before)
	var new_keys := _keys(after)
	# Longest common subsequence, weighted so that a swap marks the target rather than the other unit.
	var best: Array = []
	for i in old_keys.size() + 1:
		var row: Array[float] = []
		row.resize(new_keys.size() + 1)
		row.fill(0.0)
		best.append(row)
	for i in range(old_keys.size() - 1, -1, -1):
		for j in range(new_keys.size() - 1, -1, -1):
			var score := maxf(best[i + 1][j], best[i][j + 1])
			if old_keys[i] == new_keys[j]:
				score = maxf(score, best[i + 1][j + 1] + (1.0 if targets.has(after[j]) else 1.01))
			best[i][j] = score
	var kept: Dictionary[int, bool] = {}
	var i := 0
	var j := 0
	while i < old_keys.size() and j < new_keys.size():
		if old_keys[i] == new_keys[j] \
				and is_equal_approx(best[i][j], best[i + 1][j + 1] + (1.0 if targets.has(after[j]) else 1.01)):
			kept[j] = true
			i += 1
			j += 1
		elif best[i + 1][j] >= best[i][j + 1]:
			i += 1
		else:
			j += 1
	var marks: Array[int] = []
	for index in new_keys.size():
		var old_index := old_keys.find(new_keys[index])
		if kept.has(index):
			marks.append(SAME)
		elif old_index == -1:
			marks.append(SOONER if targets.has(after[index]) else SAME)
		else:
			marks.append(signi(index - old_index))
	return marks


static func _keys(order: Array[int]) -> Array[String]:
	var seen: Dictionary[int, int] = {}
	var keys: Array[String] = []
	for unit_id in order:
		var nth: int = seen.get(unit_id, 0)
		keys.append("%d:%d" % [unit_id, nth])
		seen[unit_id] = nth + 1
	return keys


func _show(order: Array[int], marks: Array[int]) -> void:
	if _slide != null:
		_slide.kill()
		_slide = null
	_order = order.duplicate()
	var keys := _keys(order)
	for key: String in _chips.keys():
		if not keys.has(key):
			_free_chip(key)
	var moves: Array = []
	for index in order.size():
		var unit_id := order[index]
		var goal := Vector2(index * (CHIP.x + GAP), 0.0)
		var chip: Control = _chips.get(keys[index])
		if chip == null:
			chip = _make_chip(state.stacks[unit_id])
			strip.add_child(chip)
			_chips[keys[index]] = chip
			chip.position = goal
			if animate:
				chip.modulate.a = 0.0
				chip.create_tween().tween_property(chip, "modulate:a", 1.0, SLIDE_SECONDS)
		elif animate and not chip.position.is_equal_approx(goal):
			moves.append([chip, goal])
		else:
			chip.position = goal
		chip.set_meta("index", index)
		_update_chip(chip, state.stacks[unit_id], index, marks[index] if index < marks.size() else SAME)
		_dim(chip)
	if not moves.is_empty():
		_slide = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		for move: Array in moves:
			_slide.tween_property(move[0], "position", move[1], SLIDE_SECONDS)


func _update_chip(chip: Control, stack: StackState, index: int, mark: int) -> void:
	var creature := stack.type.kind == Ids.UNIT_KIND_CREATURE
	(chip.get_node("Now") as Control).visible = index == 0
	var badge := chip.get_node("Frame/Badge") as Label
	badge.visible = creature
	badge.text = str(stack.count)
	var label := chip.get_node("Mark") as Label
	if mark == SOONER:
		label.text = SOONER_TEXT
	elif mark == LATER:
		label.text = LATER_TEXT
	else:
		label.text = NOW_TEXT if index == 0 and not _previewing else ""
	chip.tooltip_text = "%s%s" % ["%d " % stack.count if creature else "", stack.type.display_name]


func _make_chip(stack: StackState) -> Control:
	var chip := Control.new()
	chip.name = "Turn"
	chip.size = Vector2(CHIP.x, CHIP.y + MARK_HEIGHT)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.set_meta("unit_id", stack.unit_id)

	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.theme_type_variation = &"TurnHero" if stack.side == Ids.SIDE_HERO else &"TurnEnemy"
	frame.size = CHIP
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(frame)

	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = Portraits.load_for(stack.type.portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait)

	var badge := Label.new()
	badge.name = "Badge"
	badge.theme_type_variation = &"TurnBadge"
	badge.add_theme_font_size_override("font_size", FONT_SIZE)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_END
	badge.size_flags_vertical = Control.SIZE_SHRINK_END
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(badge)
	chip.add_child(_make_now_frame())

	var mark := Label.new()
	mark.name = "Mark"
	mark.theme_type_variation = &"TurnArrow"
	mark.add_theme_font_size_override("font_size", MARK_FONT_SIZE)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.position = Vector2(0.0, CHIP.y - 14.0)
	mark.size = Vector2(CHIP.x, MARK_HEIGHT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(mark)

	var unit_id := stack.unit_id
	chip.mouse_entered.connect(func() -> void: unit_hovered.emit(unit_id))
	chip.mouse_exited.connect(func() -> void: unit_hovered.emit(NO_UNIT))
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			unit_clicked.emit(unit_id))
	return chip


## The gold frame of the turn being played.
func _make_now_frame() -> Panel:
	var now := Panel.new()
	now.name = "Now"
	now.size = CHIP
	now.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.border_color = Palette.shared().active
	border.set_border_width_all(NOW_BORDER)
	border.set_expand_margin_all(2.0)
	now.add_theme_stylebox_override("panel", border)
	if animate:
		var pulse := now.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		pulse.tween_property(now, "modulate:a", 0.45, NOW_SECONDS)
		pulse.tween_property(now, "modulate:a", 1.0, NOW_SECONDS)
	return now


func _free_chip(key: String) -> void:
	var chip: Control = _chips.get(key)
	if chip == null:
		return
	_chips.erase(key)
	strip.remove_child(chip)
	chip.queue_free()


func _remove_all() -> void:
	for key: String in _chips.keys():
		_free_chip(key)
	_order.clear()
