class_name PanelLayer
extends Control
## Holds the FloatingPanels of a screen and applies the rules between them (ROADMAP 4c.8): a click brings a
## panel to the front, Esc closes the front panel (left for the pause menu when there is none), at most two
## panels are open (a third closes the oldest), and a modal panel dims the world and everything else.
## Fill the window with it and add panels as children. It ignores the mouse itself, so the 3D view under it
## still gets clicks.

const MAX_OPEN := 2
const DIM := 0.6 ## How dark the world gets behind a panel that must be answered.

var dim: ColorRect ## Behind the front modal panel; takes every click while one is open.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(Palette.shared().menu_back, DIM)
	dim.mouse_force_pass_scroll_events = false
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.hide()
	add_child(dim)
	for child in get_children():
		_adopt(child)
	child_entered_tree.connect(_adopt)


## Open panels, back to front.
func get_open_panels() -> Array[FloatingPanel]:
	var panels: Array[FloatingPanel] = []
	for child in get_children():
		if child is FloatingPanel and child.visible:
			panels.append(child)
	return panels


## The front panel, or null when none is open.
func get_top_panel() -> FloatingPanel:
	var panels := get_open_panels()
	return null if panels.is_empty() else panels[-1]


func _adopt(node: Node) -> void:
	var panel := node as FloatingPanel
	if panel == null or panel.opened.is_connected(_on_opened):
		return
	panel.opened.connect(_on_opened.bind(panel))
	panel.visibility_changed.connect(_update_dim)


func _on_opened(panel: FloatingPanel) -> void:
	var others := get_open_panels().filter(
		func(p: FloatingPanel) -> bool: return not p.modal and p.closable and p != panel)
	others.sort_custom(func(a: FloatingPanel, b: FloatingPanel) -> bool: return a.open_order < b.open_order)
	if not panel.modal:
		while others.size() >= MAX_OPEN:
			(others.pop_front() as FloatingPanel).close()
	if not panel.modal:
		for other in get_open_panels():
			if other.modal:
				other.move_to_front() # a choice stays above ordinary panels
	_update_dim()


## Puts the dim just behind the front modal panel.
func _update_dim() -> void:
	var front: FloatingPanel = null
	for panel in get_open_panels():
		if panel.modal:
			front = panel
	dim.visible = front != null
	if front != null:
		var index := front.get_index()
		move_child(dim, index - 1 if dim.get_index() < index else index)


## Raises the front-most panel under a click before the click is delivered (its buttons would otherwise
## keep the panel from hearing about it). The click is not used up.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and is_visible_in_tree()):
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var point: Vector2 = make_input_local(event).position
	var panels := get_open_panels()
	panels.reverse()
	for panel in panels:
		if panel.get_rect().has_point(point):
			if not dim.visible or panel.modal:
				panel.move_to_front()
				_update_dim()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	if key.keycode != KEY_ESCAPE and key.physical_keycode != KEY_ESCAPE:
		return
	var top := get_top_panel()
	if top != null and top.closable:
		top.close()
		get_viewport().set_input_as_handled()
