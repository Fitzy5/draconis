extends Node
## Autoload "SceneRouter": swaps the running scene (main menu, overworld, dungeon, combat, game over).
## It only builds and swaps scenes; what goes in them comes from GameManager.
## Scenes are built and set up before they enter the tree, so their _ready already sees their state.
## Tests set `host` to a node of theirs: scenes are then put under it (and the old one freed) instead of
## replacing the tree's current scene, so the test runner keeps running.

signal scene_changed(scene: Node) ## The new scene is in the tree and ready.

const MAIN_MENU_SCENE := "res://src/scenes/main_menu.tscn"
const OVERWORLD_SCENE := "res://src/scenes/overworld/overworld.tscn"
const DUNGEON_SCENE := "res://src/scenes/dungeon/dungeon.tscn"
const COMBAT_SCENE := "res://src/scenes/combat/combat.tscn"
const GAME_OVER_SCENE := "res://src/scenes/ui/game_over.tscn"

var host: Node = null ## When set, scenes go under this node (tests).
var animate_combat := true ## Passed to CombatView.animate (tests turn it off).
var capture_mouse := true ## Passed to the dungeon player (tests turn it off).
var current: Node = null ## The scene this router put up last (null before the first swap).


func go_to_main_menu() -> Node:
	return _swap((load(MAIN_MENU_SCENE) as PackedScene).instantiate())


## The overworld view; it shows GameManager's game when it enters the tree.
func go_to_overworld() -> OverworldView:
	return _swap((load(OVERWORLD_SCENE) as PackedScene).instantiate()) as OverworldView


## The dungeon view for a layout and the game's DungeonState (the player stands where the state says).
func go_to_dungeon(layout: DungeonData, dungeon: DungeonState) -> DungeonView:
	var view := (load(DUNGEON_SCENE) as PackedScene).instantiate() as DungeonView
	view.layout = layout
	view.state = dungeon
	view.get_node("Player").capture_mouse = capture_mouse
	return _swap(view) as DungeonView


## The battle view for a CombatState (already set up, started or not).
func go_to_combat(combat: CombatState) -> CombatView:
	var view := (load(COMBAT_SCENE) as PackedScene).instantiate() as CombatView
	view.state = combat
	view.animate = animate_combat
	return _swap(view) as CombatView


func go_to_game_over() -> Node:
	return _swap((load(GAME_OVER_SCENE) as PackedScene).instantiate())


func _swap(scene: Node) -> Node:
	scene.ready.connect(func() -> void: scene_changed.emit(scene), CONNECT_ONE_SHOT)
	if host != null:
		if current != null and is_instance_valid(current) and current.get_parent() == host:
			host.remove_child(current)
			current.queue_free()
		current = scene
		host.add_child(scene)
	else:
		current = scene
		get_tree().change_scene_to_node(scene) # deferred: the old scene goes at the end of this frame
	return scene
