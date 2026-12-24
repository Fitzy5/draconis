class_name BattleView
extends Node3D
## The 3D arena of a v2 battle (M11-T1): shows a BattleState through BattleGridView and frames it with
## CombatCamera (same controls as the v1 battle). Input goes through BattleInput. Set `state` before
## adding the scene to the tree, or call show_state() later.
##
## Opened on its own (F6 on battle.tscn) it starts a [PLACEHOLDER] preview battle with every footprint
## size, on the arena chosen in the Inspector. The normal game still runs the v1 combat.tscn: M11-T2
## switches it over together with the deployment screen.
## Across the top is the turn order bar (M11-T3), with the cards that change it at the bottom left.
## The Auto button (M11-T5) at the bottom right shows the odds and settles the rest of the battle.

signal auto_finished(battle: BattleState) ## Settled by auto combat and the result read.

const DEMO_SEED := 1
## [PLACEHOLDER] preview armies: [unit id, count].
const DEMO_PLAYER := [[&"swordsman", 24], [&"bowman", 18], [&"cave_bear", 4], [&"knight", 1]]
const DEMO_ENEMIES_OVERWORLD := [[&"goblin", 30], [&"wolf", 12], [&"skeleton", 16], [&"hydra", 2], [&"dragon", 1]]
const DEMO_ENEMIES_DUNGEON := [[&"goblin", 20], [&"skeleton", 12], [&"cave_bear", 2]]
## [PLACEHOLDER] preview deck: the cards that change the turn order.
const DEMO_CARDS: Array[StringName] = [&"haste", &"slow", &"ambush_orders", &"stall", &"forced_march"]
## [PLACEHOLDER] preview deployment: anchors in the left columns, in DEMO_PLAYER order.
const DEMO_ANCHORS_OVERWORLD: Array[Vector2i] = [Vector2i(2, 4), Vector2i(0, 8), Vector2i(1, 9), Vector2i(2, 7)]
const DEMO_ANCHORS_DUNGEON: Array[Vector2i] = [Vector2i(2, 2), Vector2i(0, 6), Vector2i(1, 4)]
const DEMO_BLOCKED_OVERWORLD: Array[Vector2i] = [Vector2i(7, 3), Vector2i(8, 3), Vector2i(7, 9), Vector2i(9, 8)]
const DEMO_BLOCKED_DUNGEON: Array[Vector2i] = [Vector2i(4, 2), Vector2i(5, 5)]

@export var demo_arena: StringName = Ids.ARENA_OVERWORLD ## Preview only: "overworld" or "dungeon".
@export var animate := true ## Off: walks snap (tests). Set before adding the scene to the tree.

var state: BattleState
var _hud_stale := false ## A refresh of the bar and the cards is queued.

@onready var grid_view: BattleGridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var battle_input: BattleInput = $BattleInput
@onready var turn_label: Label = $Hud/Turn
@onready var hint_label: Label = $Hud/Hint
@onready var timeline_bar: TimelineBar = $Hud/TimelineBar
@onready var turn_cards: TurnCards = $Hud/TurnCards
@onready var auto_button: Button = $Hud/Auto
@onready var auto_panel: AutoPanel = $Hud/Panels/AutoPanel


func _ready() -> void:
	grid_view.animate = animate
	timeline_bar.animate = animate
	turn_cards.setup(self, timeline_bar)
	battle_input.view = self
	battle_input.message.connect(func(text: String) -> void: hint_label.text = text)
	grid_view.animations_finished.connect(battle_input.refresh)
	auto_button.pressed.connect(open_auto)
	auto_panel.confirmed.connect(resolve_auto)
	auto_panel.continued.connect(func() -> void: auto_finished.emit(state))
	if state == null:
		state = make_demo_state(demo_arena, DEMO_SEED, Content.load_default(), true)
		if state != null:
			state.start()
	if state != null:
		show_state(state)


## Draws a state (rebuilds every node) and frames the camera on its grid.
func show_state(new_state: BattleState) -> void:
	if state != null and state.event_added.is_connected(_on_event_added):
		state.event_added.disconnect(_on_event_added)
	state = new_state
	state.event_added.connect(_on_event_added)
	grid_view.build(state)
	camera_rig.frame_grid(ceili(state.grid.width * BattleGridView.TILE),
		ceili(state.grid.height * BattleGridView.TILE))
	_show_turn()
	battle_input.refresh()
	_refresh_hud()


## Shows the odds for the battle as it stands.
func open_auto() -> void:
	if state == null or state.is_battle_over:
		return
	turn_cards.cancel()
	auto_panel.ask(AutoCombat.preview(state))


## Resolve in the auto panel: settles the rest of the battle.
func resolve_auto() -> void:
	var result := AutoCombat.resolve(state)
	if result == null:
		auto_panel.close()
		return
	battle_input.refresh() # no orders are left to show on the field
	auto_panel.show_result(state, result)


## The unit whose capsule is under a screen position, or BattleGridView.NO_UNIT.
func unit_at(screen_position: Vector2) -> int:
	return grid_view.unit_at_ray(camera.project_ray_origin(screen_position),
		camera.project_ray_normal(screen_position))


## The point of the floor under a screen position (Vector3), or null when it is off the grid.
func ground_point(screen_position: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if state == null or direction.y >= -0.0001:
		return null
	var point := origin + direction * (-origin.y / direction.y)
	return point if state.grid.in_bounds(BattleGridView.world_to_tile(point)) else null


## The preview battle: the commander, three stacks and (on the overworld) a champion against enemies of
## every size that fits the arena; `with_cards` adds the DEMO_CARDS deck. Null (with push_error) when it cannot
## be set up.
static func make_demo_state(arena: StringName, demo_seed: int, content: Content,
		with_cards := false) -> BattleState:
	var dungeon := arena == Ids.ARENA_DUNGEON
	var anchors := DEMO_ANCHORS_DUNGEON if dungeon else DEMO_ANCHORS_OVERWORLD
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rules = content.rules
	config.rng = Rng.new()
	config.rng.set_seed(demo_seed)
	config.commander = CommanderState.create(content.units.get_by_id(&"commander") as UnitTypeData, content.rules)
	for i in mini(anchors.size(), DEMO_PLAYER.size()):
		var placement := BattleState.Placement.new()
		placement.source = StackState.from_type(-1, content.units.get_by_id(DEMO_PLAYER[i][0]) as UnitTypeData,
			Ids.SIDE_HERO, DEMO_PLAYER[i][1])
		placement.anchor = anchors[i]
		config.placements.append(placement)
	for entry: Array in (DEMO_ENEMIES_DUNGEON if dungeon else DEMO_ENEMIES_OVERWORLD):
		config.enemies.append(StackState.from_type(-1, content.units.get_by_id(entry[0]) as UnitTypeData,
			Ids.SIDE_ENEMY, entry[1]))
	config.blocked_tiles = DEMO_BLOCKED_DUNGEON if dungeon else DEMO_BLOCKED_OVERWORLD
	if with_cards:
		config.collection = CardCollection.new()
		config.cards = content.cards
		for card_id in DEMO_CARDS:
			config.collection.add_card(card_id)
	var battle := BattleState.new()
	return battle if battle.setup(config) else null


func _show_turn() -> void:
	var unit := state.get_active_stack()
	auto_button.visible = not state.is_battle_over
	if state.is_battle_over:
		turn_label.text = "Victory!" if state.outcome == Ids.SIDE_HERO else "Defeat..."
		hint_label.text = ""
		return
	if unit == null:
		turn_label.text = ""
		return
	var side := "Your" if unit.side == Ids.SIDE_HERO else "Enemy"
	var count := "%d " % unit.count if unit.type.kind == Ids.UNIT_KIND_CREATURE else ""
	turn_label.text = "%s turn: %s%s (%d HP)" % [side, count, unit.type.display_name, unit.get_total_hp()]
	hint_label.text = "Click a blue tile to move, a red enemy to attack. Space waits, F defends."


## The bar and the cards read the state once the whole call that changed it is done, not halfway through.
func _queue_hud_refresh() -> void:
	if not _hud_stale:
		_hud_stale = true
		_refresh_hud.call_deferred()


func _refresh_hud() -> void:
	_hud_stale = false
	timeline_bar.visible = not state.is_battle_over
	timeline_bar.show_state(state)
	turn_cards.refresh()


func _on_event_added(event: Dictionary) -> void:
	_queue_hud_refresh()
	match event["type"]:
		CombatState.EVENT_TURN_ENDED:
			timeline_bar.drop_first_turn()
		BattleState.EVENT_TIMELINE_CHANGED:
			timeline_bar.flash(event["unit_ids"])
		CombatState.EVENT_MOVED:
			grid_view.sync_units()
			grid_view.animate_move(event["unit_id"], event["path"])
		CombatState.EVENT_DAMAGED:
			grid_view.sync_units()
			grid_view.show_floating_text(event["unit_id"], str(event["amount"]), BattleGridView.DAMAGE_COLOR)
		CombatState.EVENT_WENT_DOWN:
			grid_view.sync_units()
		CombatState.EVENT_TURN_STARTED, CombatState.EVENT_BATTLE_ENDED:
			_show_turn()
