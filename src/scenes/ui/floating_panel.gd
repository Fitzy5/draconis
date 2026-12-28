class_name FloatingPanel
extends PanelContainer
## The one menu panel of the game (M20-T1, UI rules in ROADMAP 4c.8): a title, an X button and content,
## floating over the 3D view. Put content under the Body node, usually in a scene that inherits
## floating_panel.tscn. It is dragged by its title bar, stays inside the window and remembers where it was
## dragged until the game closes. It takes every click and wheel turn over itself.
## Put panels under a PanelLayer, which adds Esc, bring to front, the two-panel limit and the modal dim.

signal opened
signal closed

## A choice that must be made (level-up, pause, deployment, battle result): stays in the centre over a
## dimmed world and cannot be dragged.
@export var modal := false
## Shows the X button and lets Esc close the panel. Turn off for a choice the player cannot skip.
@export var closable := true
@export var title := "":
	set(value):
		title = value
		if title_label != null:
			title_label.text = value
## Key for the remembered place; empty uses the title.
@export var panel_id := &""

## The sound of the panel as it appears.
@export var open_sound: StringName = &"panel_open"

## First placed at the left edge, under the commander's portrait, instead of at the right edge.
@export var on_left := false
## With on_left: beside the panels already there. Off: at the edge whatever is open.
@export var beside_others := true

const MARGIN := 16.0 ## Gap to the window edge (and between two panels) when a panel is first placed.
const LEFT_TOP := 124.0 ## Where a panel on the left is first placed.
const TOP := 64.0 ## Where a panel is first placed, leaving the HUD's top corners free.

static var _places := {} ## panel id -> position it was last dragged to
static var _open_counter := 0

var open_order := 0 ## Higher = opened later; PanelLayer closes the lowest first.
var _dragging := false
var _grab := Vector2.ZERO ## Panel position minus mouse position while dragging.

@onready var title_bar: Control = %TitleBar
@onready var title_label: Label = %TitleLabel
@onready var close_button: Button = %CloseButton
@onready var body: Container = %Body


func _ready() -> void:
	hide()
	title_label.text = title
	close_button.visible = closable
	close_button.pressed.connect(close)
	title_bar.gui_input.connect(_on_title_bar_input)
	resized.connect(_keep_inside)
	get_viewport().size_changed.connect(_keep_inside)


## Shows the panel in front, at its remembered place or a free one.
func open_panel() -> void:
	_dragging = false
	close_button.visible = closable
	if not visible:
		_open_counter += 1
		open_order = _open_counter
		show()
		reset_size()
		_place()
		_fit_content()
		Audio.play(open_sound)
	move_to_front()
	opened.emit()


## Once more after the first layout: rows that wrap (HFlowContainer) only then know their height.
func _fit_content() -> void:
	await get_tree().process_frame
	if visible and not _dragging:
		reset_size()


func close() -> void:
	if not visible:
		return
	_dragging = false
	hide()
	Audio.play(&"panel_close")
	closed.emit()


## Moves the panel, keeping all of it inside the window.
func move_inside(target: Vector2) -> void:
	var limit := (get_viewport_rect().size - size).max(Vector2.ZERO)
	position = target.clamp(Vector2.ZERO, limit).round()


## Forgets every remembered place (for tests).
static func forget_places() -> void:
	_places.clear()


func _key() -> StringName:
	return panel_id if panel_id != &"" else StringName(title)


func _place() -> void:
	var window := get_viewport_rect().size
	if modal:
		move_inside((window - size) / 2.0)
		return
	if _places.has(_key()):
		move_inside(_places[_key()])
		return
	# At the edge; beside (towards the middle from) any panel already there.
	var target := Vector2(MARGIN, LEFT_TOP) if on_left else Vector2(window.x - size.x - MARGIN, TOP)
	var others: Array[Node] = []
	if get_parent() != null and (beside_others or not on_left):
		others = get_parent().get_children()
	for other in others:
		if other is FloatingPanel and other != self and other.visible and not other.modal \
				and Rect2(target, size).intersects(other.get_rect()):
			target.x = other.get_rect().end.x + MARGIN if on_left else other.position.x - size.x - MARGIN
	move_inside(target)


func _keep_inside() -> void:
	if not visible:
		return
	if modal:
		move_inside((get_viewport_rect().size - size) / 2.0)
	else:
		move_inside(position)


func _on_title_bar_input(event: InputEvent) -> void:
	if modal:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_grab = position - event.global_position
	elif event is InputEventMouseMotion and _dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_dragging = false # the release happened while the game was not listening
			return
		move_inside(event.global_position + _grab)
		_places[_key()] = position
