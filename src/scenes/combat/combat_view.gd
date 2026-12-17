class_name CombatView
extends Node3D
## The 3D battle arena. Shows a CombatState through GridView (tiles, obstacles, unit capsules with
## name labels) and frames it with the free CombatCamera (WASD pan, Q/E or right-drag rotate, wheel zoom,
## R resets the view).
## It only displays state: rules stay in CombatState. When the state logs an event that moves a unit
## or takes it down, the unit nodes are re-synced; moves are animated along their path, and damage,
## healing and misses show as floating text.
## Heroes take orders through CombatInput (mouse: move and attack; keys: wait, defend). When the active
## unit is an enemy, the view plays its turn with EnemyAI (auto_play_enemies), one action at a time,
## waiting for each walk to end. [M4-T5 adds the victory and defeat screens.]
## The HUD (CombatHud, M4-T4) shows the turn order, an HP panel per unit and the card hand; cards are
## played through CombatInput.
## Set `state` before adding the scene to the tree (or call show_state later); start() it whenever you
## like, the view follows. Opened on its own (F6), the scene sets up and starts a [PLACEHOLDER] demo
## battle from the default content so it can be played.

const DEMO_SEED := 1
const DEMO_ENEMIES: Array[StringName] = [&"goblin", &"wolf", &"skeleton", &"cultist"]
const DEMO_PARTY_SIZE := 4
const DEMO_CARD_COPIES := 2 ## [PLACEHOLDER] Copies of every card in the demo deck.
const DEMO_BLOCKED: Array[Vector2i] = [Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 5), Vector2i(6, 4)]
const NO_TILE := Vector2i(-1, -1) ## Returned by pick_tile when the mouse is over nothing.
const ENEMY_PAUSE_SECONDS := 0.35 ## [PLACEHOLDER] Pause before each enemy acts, so you can follow it.

signal input_ready ## Enemy turns and walks are done; the active hero (if any) can take orders.

@export var auto_play_enemies := true ## Off: enemy turns wait for whoever drives the state.
## Off: walks snap, enemy turns play without pauses (tests). Set before adding the scene to the tree.
@export var animate := true

var state: CombatState

var _driving := false ## Playing enemy turns.
var _advance_queued := false
var _last_attack_crit := false

@onready var grid_view: GridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var mouse_input: CombatInput = $CombatInput
@onready var hud: CombatHud = $Hud
@onready var hint_label: Label = $Hud/Hint


func _ready() -> void:
	grid_view.animate = animate
	mouse_input.view = self
	hud.bind(self)
	grid_view.animations_finished.connect(mouse_input.refresh)
	input_ready.connect(mouse_input.refresh)
	if state == null:
		state = _make_demo_state()
		if state != null:
			state.start()
	if state != null:
		show_state(state)


## Draws a state (rebuilds every node) and frames the camera on its grid.
func show_state(new_state: CombatState) -> void:
	if state != null and state.event_added.is_connected(_on_event_added):
		state.event_added.disconnect(_on_event_added)
	state = new_state
	state.event_added.connect(_on_event_added)
	grid_view.build(state)
	hud.show_state(state)
	camera_rig.frame_grid(state.grid.width, state.grid.height)
	mouse_input.hovered_tile = NO_TILE
	mouse_input.refresh()
	_queue_advance()


## True while a unit is walking or the computer is playing enemy turns: hero orders wait.
func is_busy() -> bool:
	return _driving or grid_view.is_animating()


## What the mouse is over: the tile of the unit whose capsule is under it, else the floor tile under
## it, else NO_TILE. Units come first because a capsule stands in front of the tiles behind it.
func pick_tile(screen_position: Vector2) -> Vector2i:
	if state == null:
		return NO_TILE
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var unit_id := grid_view.unit_at_ray(origin, direction)
	if unit_id != GridView.NO_UNIT:
		return state.units[unit_id].grid_pos
	if direction.y >= -0.0001:
		return NO_TILE
	var tile := GridView.world_to_tile(origin + direction * (-origin.y / direction.y))
	return tile if state.grid.in_bounds(tile) else NO_TILE


## Plays every enemy turn in a row until a hero is active or the battle is over, then emits
## input_ready. With animate on, it pauses before each enemy and waits for each walk.
## Called by itself (deferred) whenever a turn starts; calling it during a hero's turn does nothing.
func advance() -> void:
	_advance_queued = false
	if _driving or state == null:
		return
	var driven := state
	_driving = true
	while auto_play_enemies and state == driven and not driven.is_over():
		var unit := driven.get_active_unit()
		if unit == null or unit.is_hero():
			break
		mouse_input.refresh()
		if animate:
			await get_tree().create_timer(ENEMY_PAUSE_SECONDS).timeout
			if state != driven:
				break
		var actions := EnemyAI.choose_actions(driven, unit.unit_id)
		if actions.is_empty():
			push_error("CombatView: EnemyAI gave no action for unit %d" % unit.unit_id)
			break
		for action in actions:
			var result := driven.apply_action(action)
			if not result.ok:
				push_error("CombatView: EnemyAI action rejected: %s" % result.error)
				break
			if grid_view.is_animating():
				await grid_view.animations_finished
		if state != driven:
			break
	_driving = false
	if grid_view.is_animating():
		await grid_view.animations_finished
	input_ready.emit()


func _queue_advance() -> void:
	if _advance_queued:
		return
	_advance_queued = true
	advance.call_deferred()


func _on_event_added(event: Dictionary) -> void:
	match event["type"]:
		CombatState.EVENT_MOVED:
			grid_view.sync_units()
			grid_view.animate_move(event["unit_id"], event["path"])
		CombatState.EVENT_WENT_DOWN:
			grid_view.sync_units()
		CombatState.EVENT_ATTACKED:
			_last_attack_crit = event["crit"]
			if not event["hit"]:
				grid_view.show_floating_text(event["target_id"], "Miss", GridView.MISS_COLOR)
		CombatState.EVENT_DAMAGED:
			var text := str(event["amount"]) + ("!" if _last_attack_crit else "")
			_last_attack_crit = false
			grid_view.show_floating_text(event["unit_id"], text, GridView.DAMAGE_COLOR)
		CombatState.EVENT_HEALED:
			grid_view.show_floating_text(event["unit_id"], "+%d" % event["amount"], GridView.HEAL_COLOR)
		CombatState.EVENT_TURN_STARTED:
			_queue_advance()
		CombatState.EVENT_BATTLE_ENDED:
			var won: bool = event["outcome"] == Ids.SIDE_HERO
			hint_label.text = "Victory!" if won else "Defeat..."


func _make_demo_state() -> CombatState:
	var content := Content.load_default()
	if not content.is_valid():
		push_error("CombatView: could not load content: %s" % [content.errors])
		return null
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	var hero_ids := content.heroes.get_ids()
	for i in mini(DEMO_PARTY_SIZE, hero_ids.size()):
		config.heroes.append(UnitState.from_data(i + 1, content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	for enemy_id in DEMO_ENEMIES:
		config.enemies.append(content.enemies.get_by_id(enemy_id) as EnemyData)
	config.blocked_tiles = DEMO_BLOCKED
	config.rng = Rng.new()
	config.rng.set_seed(DEMO_SEED)
	config.rules = content.rules
	config.cards = content.cards
	config.collection = CardCollection.new()
	for card_id in content.cards.get_ids():
		for i in DEMO_CARD_COPIES:
			config.collection.add_card(card_id)
	var new_state := CombatState.new()
	if not new_state.setup(config):
		return null
	return new_state
