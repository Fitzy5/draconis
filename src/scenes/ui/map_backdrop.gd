class_name MapBackdrop
extends Node3D
## The 3D view behind the menus that have no game scene under them (main menu, game over): the overworld map
## with a camera slowly circling its middle. It draws a throwaway game, never the running one, and takes no
## input. It reuses the overworld scene, so the menus show whatever the overworld looks like.

const OVERWORLD_SCENE := "res://src/scenes/overworld/overworld.tscn"

@export var turn_speed := 0.05 ## Radians per second.
@export var distance := 24.0 ## Camera distance from the middle of the map.

var view: OverworldView


func _ready() -> void:
	var content := GameManager.get_content()
	var game := GameState.new_game(content, GameState.default_hero_ids(content),
		GameState.default_starter_cards(content), 1)
	if game == null:
		return
	view = (load(OVERWORLD_SCENE) as PackedScene).instantiate() as OverworldView
	view.state = game.overworld # set before it enters the tree, so it does not attach to GameManager
	add_child(view)
	view.show_state(game.overworld)
	view.hud.hide()
	for node: Node in [view.hud, view.mouse_input, view.camera_rig]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	view.camera_rig.focus_on(Vector3(game.overworld.grid.width, 0.0, game.overworld.grid.height) / 2.0)
	view.camera_rig.zoom(log(view.camera_rig.distance / distance) / log(view.camera_rig.zoom_factor))


func _process(delta: float) -> void:
	if view != null:
		view.camera_rig.rotate_view(turn_speed * delta)
