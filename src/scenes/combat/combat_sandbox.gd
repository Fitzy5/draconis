class_name CombatSandbox
extends Node
## Test scene for trying a battle straight from the editor: open combat_sandbox.tscn and press F6.
## Pick the arena, heroes, enemies, walls, seed and starting HP in the Inspector (select the root node);
## the battle uses the real data in data/ through QuickBattle. Enemies play their own turns.
## When the battle ends the result screen offers Continue (a new battle with the next seed) and
## "Fight again" (the same battle again). Ids that do not exist are reported and the battle is not built.

signal battle_started(view: CombatView) ## A new battle scene is in the tree and its battle has started.

const COMBAT_SCENE := preload("res://src/scenes/combat/combat.tscn")

@export_enum("overworld", "dungeon") var arena: String = "overworld"
@export var heroes: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric"]
@export var enemies: Array[StringName] = [&"goblin", &"wolf", &"skeleton", &"cultist"]
## Raised tiles; any outside the chosen arena's grid are left out (the dungeon grid is 6 x 5).
@export var blocked_tiles: Array[Vector2i] = [Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 5), Vector2i(6, 4)]
@export var rng_seed: int = 1
@export_range(0, 5) var card_copies: int = 2 ## Copies of every card in the party's deck (0 = no cards).
@export_range(1, 100) var hero_hp_percent: int = 100 ## Lower it to try a defeat.
@export var animate := true ## Off: walks snap and enemies act without pauses.

var view: CombatView
var errors := PackedStringArray() ## Why the last start_battle() failed.

var _content: Content


func _ready() -> void:
	_content = Content.load_default()
	start_battle()


## Replaces the current battle (if any) with a new one built from the exported settings and starts it.
## Returns false, keeping the old battle, when the settings do not make a battle (see `errors`).
func start_battle() -> bool:
	var battle := QuickBattle.new()
	battle.arena = StringName(arena)
	battle.hero_ids = heroes
	battle.enemy_ids = enemies
	battle.blocked_tiles = blocked_tiles
	battle.rng_seed = rng_seed
	battle.card_copies = card_copies
	battle.hero_hp_percent = hero_hp_percent
	var state := battle.build(_content)
	errors = battle.errors
	if state == null:
		push_error("CombatSandbox: no battle: %s" % "; ".join(errors))
		return false
	if view != null:
		remove_child(view)
		view.queue_free()
	view = COMBAT_SCENE.instantiate()
	view.state = state
	view.animate = animate
	add_child(view)
	view.result_panel.show_retry = true
	view.result_closed.connect(func(_rewards: BattleRewards) -> void:
		rng_seed += 1
		start_battle())
	view.retry_requested.connect(start_battle)
	state.start()
	battle_started.emit(view)
	return true
