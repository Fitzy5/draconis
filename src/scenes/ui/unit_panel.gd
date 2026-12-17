class_name UnitPanel
extends PanelContainer
## One unit in the combat HUD: name, HP bar with "HP x / y", and its buffs and debuffs. Heroes have a
## blue bar, enemies a red one; the unit whose turn it is gets a yellow border, a unit the selected card
## can target a purple one, and a down unit is greyed out with "Down".
## It only displays a UnitState. A left click emits `pressed`; a card dragged from the hand can be dropped
## on it when `can_drop_card` (set by CombatHud) says yes, which emits `card_dropped`.

signal pressed(unit_id: int)
signal card_dropped(instance_id: int, unit_id: int)

const HERO_BAR_COLOR := Color(0.25, 0.55, 1.0)
const ENEMY_BAR_COLOR := Color(0.9, 0.2, 0.15)
const BAR_BACK_COLOR := Color(0.12, 0.12, 0.14)
const PANEL_COLOR := Color(0.08, 0.09, 0.12, 0.85)
const ACTIVE_BORDER := Color(1.0, 0.85, 0.2)
const TARGET_BORDER := Color(0.75, 0.3, 1.0)
const DOWN_MODULATE := Color(0.55, 0.55, 0.55, 0.8)

var unit_id := -1
## func(instance_id: int, unit_id: int) -> bool. Null = drops are refused.
var can_drop_card: Callable

@onready var name_label: Label = %NameLabel
@onready var hp_bar: ProgressBar = %HpBar
@onready var hp_label: Label = %HpLabel
@onready var status_label: Label = %StatusLabel

var _style := StyleBoxFlat.new()


func _ready() -> void:
	_style.bg_color = PANEL_COLOR
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", _style)
	var back := StyleBoxFlat.new()
	back.bg_color = BAR_BACK_COLOR
	hp_bar.add_theme_stylebox_override("background", back)


## Shows a unit. `active`: its turn now. `targetable`: the selected card can be played on it.
func show_unit(unit: UnitState, active: bool, targetable: bool) -> void:
	unit_id = unit.unit_id
	name = "Unit_%d" % unit.unit_id
	name_label.text = unit.data.display_name
	var max_hp := unit.get_max_hp()
	hp_bar.max_value = max_hp
	hp_bar.value = unit.current_hp
	hp_label.text = "Down" if unit.is_down else "HP %d / %d" % [unit.current_hp, max_hp]
	var fill := StyleBoxFlat.new()
	fill.bg_color = HERO_BAR_COLOR if unit.is_hero() else ENEMY_BAR_COLOR
	hp_bar.add_theme_stylebox_override("fill", fill)
	var kinds: Array[String] = []
	for effect in unit.statuses.get_effects():
		kinds.append(String(effect.kind).replace("_", " ").to_upper())
	status_label.text = ", ".join(kinds)
	status_label.visible = not kinds.is_empty()
	modulate = DOWN_MODULATE if unit.is_down else Color.WHITE
	var border := Color.TRANSPARENT
	if targetable:
		border = TARGET_BORDER
	elif active:
		border = ACTIVE_BORDER
	_style.border_color = border
	_style.set_border_width_all(3 if border != Color.TRANSPARENT else 0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(unit_id)
		accept_event()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("card_instance_id")) or not can_drop_card.is_valid():
		return false
	return can_drop_card.call(data["card_instance_id"], unit_id)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	card_dropped.emit(data["card_instance_id"], unit_id)
