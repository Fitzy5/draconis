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
## waiting for each walk to end, so every enemy walk is seen.
## When the battle ends (and the last walk is over) the result screen (CombatResultPanel,
## src/scenes/ui/combat_result.tscn) shows victory with gold and XP, or defeat. Its buttons only emit
## result_closed / retry_requested: whoever opened the battle decides what comes next (M5-T4 returns to
## the overworld; the F6 demo and the combat sandbox start another battle).
## The HUD (CombatHud, M4-T4) shows the turn order, an HP panel per unit and the card hand; cards are
## played through CombatInput.
## Set `state` before adding the scene to the tree (or call show_state later); start() it whenever you
## like, the view follows. Opened on its own (F6), the scene sets up and starts a [PLACEHOLDER] demo
## battle from the default content so it can be played; Continue then starts a new demo battle with the
## next seed and "Fight again" replays the same one.

const DEMO_SEED := 1
const DEMO_HEROES: Array[StringName] = [&"archer", &"cleric", &"knight", &"mage"]
const DEMO_ENEMIES: Array[StringName] = [&"goblin", &"wolf", &"skeleton", &"cultist"]
const DEMO_CARD_COPIES := 2 ## [PLACEHOLDER] Copies of every card in the demo deck.
const DEMO_BLOCKED: Array[Vector2i] = [Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 5), Vector2i(6, 4)]
const NO_TILE := Vector2i(-1, -1) ## Returned by pick_tile when the mouse is over nothing.
const ENEMY_PAUSE_SECONDS := 0.35 ## [PLACEHOLDER] Pause before each enemy acts, so you can follow it.
const RESULT_DELAY_SECONDS := 0.8 ## [PLACEHOLDER] Pause after the last blow before the result screen.

signal input_ready ## Enemy turns and walks are done; the active hero (if any) can take orders.
signal battle_finished(rewards: BattleRewards) ## The result screen is showing.
signal result_closed(rewards: BattleRewards) ## The player pressed Continue on the result screen.
signal retry_requested ## The player pressed "Fight again" (shown only when result_panel.show_retry is on).

@export var auto_play_enemies := true ## Off: enemy turns wait for whoever drives the state.
## Off: walks snap, enemy turns play without pauses (tests). Set before adding the scene to the tree.
@export var animate := true

var state: CombatState

var _driving := false ## Playing enemy turns.
var _advance_queued := false
var _last_attack_crit := false
var _demo_seed := DEMO_SEED ## Only used by the F6 demo battle.

@onready var grid_view: GridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var mouse_input: CombatInput = $CombatInput
@onready var hud: CombatHud = $Hud
@onready var hint_label: Label = $Hud/Hint
@onready var result_panel: CombatResultPanel = $Hud/CombatResult


func _ready() -> void:
	grid_view.animate = animate
	mouse_input.view = self
	hud.bind(self)
	grid_view.animations_finished.connect(mouse_input.refresh)
	input_ready.connect(mouse_input.refresh)
	result_panel.continue_pressed.connect(func() -> void: result_closed.emit(result_panel.rewards))
	result_panel.retry_pressed.connect(func() -> void: retry_requested.emit())
	if state == null:
		# Opened on its own: play demo battles back to back.
		result_panel.show_retry = true
		result_closed.connect(func(_rewards: BattleRewards) -> void: _start_demo(_demo_seed + 1))
		retry_requested.connect(func() -> void: _start_demo(_demo_seed))
		state = _make_demo_state(_demo_seed)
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
	result_panel.hide()
	hint_label.text = ""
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
			_show_result.call_deferred(state)


## Waits for the last walk (and, when animating, a short pause so the last blow is seen), then shows the
## result screen for `ended` unless another battle was shown in the meantime.
func _show_result(ended: CombatState) -> void:
	if grid_view.is_animating():
		await grid_view.animations_finished
	if animate:
		await get_tree().create_timer(RESULT_DELAY_SECONDS).timeout
	if state != ended or not ended.is_over():
		return
	var rewards := BattleRewards.from_result(ended.get_result())
	result_panel.show_rewards(rewards)
	battle_finished.emit(rewards)


func _start_demo(new_seed: int) -> void:
	var new_state := _make_demo_state(new_seed)
	if new_state == null:
		return
	_demo_seed = new_seed
	new_state.start()
	show_state(new_state)


func _make_demo_state(new_seed: int) -> CombatState:
	var battle := QuickBattle.new()
	battle.hero_ids = DEMO_HEROES
	battle.enemy_ids = DEMO_ENEMIES
	battle.blocked_tiles = DEMO_BLOCKED
	battle.rng_seed = new_seed
	battle.card_copies = DEMO_CARD_COPIES
	var new_state := battle.build(Content.load_default())
	if new_state == null:
		push_error("CombatView: could not set up the demo battle: %s" % [battle.errors])
	return new_state
