extends CanvasLayer
## Autoload "PauseMenu" (M7-T2; floating panels since M20-T2): Esc during a game (overworld, dungeon, town or battle) pauses the game and shows
## Resume / Save / Load / Sound / Display / Look / Quit to Main Menu. Save and Load open the slot list (save_load_menu.tscn),
## Sound the volume panel (sound_panel.tscn), Display fullscreen and resolution (display_panel.tscn), Look the sliders of the filter over the 3D view (look_panel.tscn).
## Saving is disabled during battles ([PLACEHOLDER] rule): the Save button is greyed out with a note.
## Esc or X goes back from the slot list or the volume panel, then closes the menu (Root is a PanelLayer). Scenes handle Esc first, so Esc that
## cancels something there (a path preview, a selected card) does not open the menu.
## The menu keeps running while the tree is paused (process_mode ALWAYS). Tests set `pause_tree` off.

signal opened
signal closed

var pause_tree := true ## Pause the scene tree while open (tests turn it off).

@onready var root: Control = $Root
@onready var buttons_panel: FloatingPanel = %ButtonsPanel
@onready var resume_button: Button = %ResumeButton
@onready var save_button: Button = %SaveButton
@onready var load_button: Button = %LoadButton
@onready var sound_button: Button = %SoundButton
@onready var display_button: Button = %DisplayButton
@onready var look_button: Button = %LookButton
@onready var quit_button: Button = %QuitButton
@onready var save_note: Label = %SaveNote
@onready var slots: SaveLoadMenu = %SaveLoadMenu
@onready var sound_panel: SoundPanel = %SoundPanel
@onready var display_panel: DisplayPanel = %DisplayPanel
@onready var look_panel: LookPanel = %LookPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.hide()
	resume_button.pressed.connect(close)
	save_button.pressed.connect(_show_slots.bind(SaveLoadMenu.Mode.SAVE))
	load_button.pressed.connect(_show_slots.bind(SaveLoadMenu.Mode.LOAD))
	sound_button.pressed.connect(_show_sound)
	sound_panel.closed.connect(_show_buttons)
	display_button.pressed.connect(_show_display)
	display_panel.closed.connect(_show_buttons)
	look_button.pressed.connect(_show_look)
	look_panel.closed.connect(_show_buttons)
	quit_button.pressed.connect(_quit)
	slots.back_pressed.connect(_show_buttons)
	slots.closed.connect(_show_buttons)
	buttons_panel.closed.connect(close)
	slots.loaded.connect(func(_slot: int) -> void: close())


func is_open() -> bool:
	return root.visible


## True when there is a game scene to pause: a running game and an overworld, dungeon, town or battle on screen.
## False while a level-up choice, a reward or a story moment is up: it comes first.
func can_open() -> bool:
	if GameManager.game == null or _is_overlay_open():
		return false
	var scene := _game_scene()
	return scene is OverworldView or SceneRouter.is_first_person(scene) \
		or scene is DeploymentView or scene is BattleView


func _is_overlay_open() -> bool:
	return LevelUpMenu.is_open() or StoryMenu.is_open()


## The scene on screen: SceneRouter's last one, or the scene the game was started with (F6). Null if gone.
func _game_scene() -> Node:
	var scene := SceneRouter.current
	if scene == null or not is_instance_valid(scene):
		scene = get_tree().current_scene
	if scene == null or not is_instance_valid(scene) or not scene.is_inside_tree():
		return null
	return scene


func open() -> void:
	if is_open() or not can_open():
		return
	root.show()
	_show_buttons()
	Audio.set_music_ducked(&"pause", true)
	if pause_tree:
		get_tree().paused = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()


func close() -> void:
	if not is_open():
		return
	buttons_panel.hide() # panels first: hiding Root with one showing would reorder its children mid-update
	slots.hide()
	sound_panel.hide()
	display_panel.hide()
	look_panel.hide()
	root.hide()
	Audio.set_music_ducked(&"pause", false)
	if pause_tree:
		get_tree().paused = _is_overlay_open() # a loaded save may have a choice waiting
	if SceneRouter.capture_mouse and SceneRouter.is_first_person(_game_scene()) and not _is_overlay_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED # back to mouse look
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if (event as InputEventKey).physical_keycode != KEY_ESCAPE and (event as InputEventKey).keycode != KEY_ESCAPE:
		return
	if not is_open() and can_open(): # while open, Root (the PanelLayer) takes Esc
		open()
		get_viewport().set_input_as_handled()


func _show_buttons() -> void:
	slots.hide()
	save_button.disabled = not GameManager.can_save()
	save_note.visible = save_button.disabled
	save_button.tooltip_text = "Saving is disabled during battles" if save_button.disabled else ""
	buttons_panel.open_panel()
	buttons_panel.reset_size()
	resume_button.grab_focus.call_deferred()


func _show_slots(mode: SaveLoadMenu.Mode) -> void:
	buttons_panel.hide()
	slots.open(mode)


func _show_sound() -> void:
	buttons_panel.hide()
	sound_panel.open_panel()


func _show_display() -> void:
	buttons_panel.hide()
	display_panel.open_panel()


func _show_look() -> void:
	buttons_panel.hide()
	look_panel.open_panel()


func _quit() -> void:
	close()
	GameManager.quit_to_main_menu()
