extends Node
## Autoload "SceneRouter": swaps the running scene (main menu, overworld, dungeon, town, deployment, battle, game over,
## victory).
## It only builds and swaps scenes; what goes in them comes from GameManager.
## Scenes are built and set up before they enter the tree, so their _ready already sees their state.
## Tests set `host` to a node of theirs: scenes are then put under it (and the old one freed) instead of
## replacing the tree's current scene, so the test runner keeps running.

signal scene_changed(scene: Node) ## The new scene is in the tree and ready.

const MAIN_MENU_SCENE := "res://src/scenes/main_menu.tscn"
const OVERWORLD_SCENE := "res://src/scenes/overworld/overworld.tscn"
const DUNGEON_SCENE := "res://src/scenes/dungeon/dungeon.tscn"
const TOWN_SCENE := "res://src/scenes/town/town.tscn"
const DEPLOYMENT_SCENE := "res://src/scenes/combat/deployment.tscn"
const BATTLE_SCENE := "res://src/scenes/combat/battle.tscn"
const GAME_OVER_SCENE := "res://src/scenes/ui/game_over.tscn"
const VICTORY_SCENE := "res://src/scenes/ui/victory.tscn"

var host: Node = null ## When set, scenes go under this node (tests).
var animate_combat := true ## Passed to BattleView.animate (tests turn it off).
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


## The player's town on foot, for the game that stands at the base.
func go_to_town(game: GameState) -> TownView:
	var view := (load(TOWN_SCENE) as PackedScene).instantiate() as TownView
	view.game = game
	view.get_node("Player").capture_mouse = capture_mouse
	return _swap(view) as TownView


## True for the scenes walked in first person: they keep the mouse while nothing covers them.
static func is_first_person(scene: Node) -> bool:
	return scene is DungeonView or scene is TownView


## The deployment screen before a battle against `enemy_ids` (the encounter `source_id` of the game).
func go_to_deployment(game: GameState, source_id: Variant, enemy_ids: Array[StringName],
		content: Content) -> DeploymentView:
	var view := (load(DEPLOYMENT_SCENE) as PackedScene).instantiate() as DeploymentView
	view.open(game, source_id, enemy_ids, content)
	return _swap(view) as DeploymentView


## The battle view for a started BattleState; BattleAI takes the enemy turns.
func go_to_battle(battle: BattleState) -> BattleView:
	var view := (load(BATTLE_SCENE) as PackedScene).instantiate() as BattleView
	view.state = battle
	view.animate = animate_combat
	view.play_enemies = true
	return _swap(view) as BattleView


func go_to_game_over() -> Node:
	return _swap((load(GAME_OVER_SCENE) as PackedScene).instantiate())


func go_to_victory() -> Node:
	return _swap((load(VICTORY_SCENE) as PackedScene).instantiate())


func _swap(scene: Node) -> Node:
	if DisplayServer.get_name() != "headless" and is_instance_valid(current):
		KeptPrograms.keep(current)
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
