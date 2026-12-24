class_name BattleView
extends Node3D
## The 3D arena of a v2 battle (M11-T1): shows a BattleState through BattleGridView and frames it with
## CombatCamera (same controls as the v1 battle). Input goes through BattleInput. Set `state` before
## adding the scene to the tree, or call show_state() later.
##
## GameManager opens it after deployment (M11-T4) with `play_enemies` on, so BattleAI takes the enemy turns.
## When the battle is won or lost the losses are shown, and Continue emits battle_closed.
## Opened on its own (F6 on battle.tscn) it starts a [PLACEHOLDER] preview battle with every footprint
## size, on the arena chosen in the Inspector, where the mouse plays both sides.
## Across the top is the turn order bar (M11-T3); along the bottom the commander panel, the card hand and the
## active unit's abilities (M11-T4). The Auto button (M11-T5) shows the odds and settles the rest of the battle.
## Alt + right click on a unit opens its stat sheet.

signal auto_finished(battle: BattleState) ## Settled by auto combat and the result read.
signal battle_closed(battle: BattleState) ## Played to the end and the result read.

const HUD_LIFT := 0.075 ## Share of the window height the grid moves up, clear of the hand.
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
@export var play_enemies := false ## BattleAI takes the enemy turns.
@export var enemy_delay := 0.45 ## [PLACEHOLDER] Seconds before each enemy order, so it can be followed.

var state: BattleState
var _hud_stale := false ## A refresh of the bar, the hand and the panels is queued.
var _ai_orders: Array[CombatAction] = [] ## The rest of the computer's turn.
var _ai_wait := 0.0
var _start_hp: Dictionary[int, int] = {} ## Unit id -> total HP when first shown, for the losses.
var _start_count: Dictionary[int, int] = {}
var _result_shown := false
var _played_out := false ## The result on screen is of a battle played to the end, not an auto one.

@onready var grid_view: BattleGridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var battle_input: BattleInput = $BattleInput
@onready var turn_label: Label = $Hud/Turn
@onready var hint_label: Label = $Hud/Hint
@onready var timeline_bar: TimelineBar = $Hud/TimelineBar
@onready var battle_hand: BattleHand = $Hud/BattleHand
@onready var commander_panel: CommanderPanel = $Hud/CommanderPanel
@onready var abilities: BattleAbilities = $Hud/Abilities
@onready var shot_label: Label = $Hud/Shot
@onready var auto_button: Button = $Hud/Auto
@onready var auto_panel: AutoPanel = $Hud/Panels/AutoPanel
@onready var stat_sheet: StatSheet = $Hud/Panels/StatSheet


func _ready() -> void:
	grid_view.animate = animate
	timeline_bar.animate = animate
	battle_input.view = self
	battle_hand.setup(self, timeline_bar)
	abilities.setup(self)
	battle_input.shot_aimed.connect(_show_shot)
	battle_input.message.connect(func(text: String) -> void: hint_label.text = text)
	grid_view.animations_finished.connect(battle_input.refresh)
	auto_button.pressed.connect(open_auto)
	auto_panel.confirmed.connect(resolve_auto)
	auto_panel.continued.connect(_on_result_read)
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
	_ai_orders.clear()
	_result_shown = false
	_played_out = false
	_start_hp.clear()
	_start_count.clear()
	stat_sheet.close()
	for unit_id: int in state.stacks:
		_start_hp[unit_id] = state.stacks[unit_id].get_total_hp()
		_start_count[unit_id] = state.stacks[unit_id].count
	battle_hand.deal_pending = true
	grid_view.build(state)
	camera_rig.frame_grid(ceili(state.grid.width * BattleGridView.TILE),
		ceili(state.grid.height * BattleGridView.TILE))
	_clear_the_hud()
	_show_turn()
	battle_input.refresh()
	_refresh_hud()


## Shifts the camera so the grid sits between the turn order bar and the card hand.
func _clear_the_hud() -> void:
	var window := get_viewport().get_visible_rect().size
	var units_per_pixel := 2.0 * camera_rig.distance * tan(deg_to_rad(camera.fov) * 0.5) / window.y
	camera.v_offset = -HUD_LIFT * window.y * units_per_pixel


## The stats, buffs and debuffs of a unit, in a floating panel.
func open_stat_sheet(unit_id: int) -> void:
	stat_sheet.show_unit(state, unit_id)


## Shows the odds for the battle as it stands.
func open_auto() -> void:
	if state == null or state.is_battle_over:
		return
	cancel_aim()
	auto_panel.ask(AutoCombat.preview(state))


## Resolve in the auto panel: settles the rest of the battle.
func resolve_auto() -> void:
	var result := AutoCombat.resolve(state)
	if result == null:
		auto_panel.close()
		return
	_result_shown = true
	stat_sheet.close()
	battle_input.refresh() # no orders are left to show on the field
	auto_panel.show_result(state, result)


## True while the computer has the turn: the player gives no orders then.
func is_ai_turn() -> bool:
	if not play_enemies or state == null or state.is_battle_over:
		return false
	var unit := state.get_active_stack()
	return unit != null and unit.side == Ids.SIDE_ENEMY


## Puts back a card or ability that was being aimed.
func cancel_aim() -> void:
	battle_hand.cancel()
	abilities.cancel()


## Overlays for a card or ability being aimed, with the unit or tile under the mouse.
func show_aim(definition: EffectData, unit_id := BattleCards.NO_TARGET, tile := BattleCards.NO_TILE) -> void:
	var side := Ids.SIDE_HERO
	var valid := BattleCards.valid_targets(state, definition, side)
	var hit: Array[int] = []
	if definition.needs_tile_choice():
		if tile != BattleCards.NO_TILE:
			hit = BattleCards.area_targets(state, tile, definition.area_size)
	elif valid.has(unit_id):
		hit = [unit_id]
	grid_view.show_aim(valid, hit, tile if definition.needs_tile_choice() else BattleCards.NO_TILE,
		definition.area_size)


## "Fire Bolt: Goblin -18" for what a damage card or ability would do.
func show_damage_preview(title: String, damages: Dictionary[int, int]) -> void:
	var parts: PackedStringArray = []
	for unit_id: int in damages:
		var stack: StackState = state.stacks[unit_id]
		parts.append("%s -%d" % [stack.type.display_name, mini(damages[unit_id], stack.get_total_hp())])
	hint_label.text = "%s: %s" % [title, ", ".join(parts)]


## What the battle cost the player, in the form the auto combat panel lists it.
func get_losses() -> AutoCombat.Result:
	var result := AutoCombat.Result.new()
	result.player_won = state.outcome == Ids.SIDE_HERO
	for unit_id: int in _start_hp:
		var stack := state.get_whole_stack(unit_id)
		if _start_hp[unit_id] <= 0:
			continue
		var lost_hp := maxi(0, _start_hp[unit_id] - stack.get_total_hp())
		if unit_id == state.commander_unit_id:
			result.commander_hp_lost = lost_hp
			continue
		result.losses[unit_id] = maxi(0, _start_count[unit_id] - stack.count)
		if stack.type.kind == Ids.UNIT_KIND_CHAMPION:
			result.champion_hp_lost[unit_id] = lost_hp
	return result


func _process(delta: float) -> void:
	if state == null or grid_view.is_animating() or auto_panel.visible:
		return
	if state.is_battle_over:
		_show_result()
	elif is_ai_turn():
		_ai_wait += delta
		if _ai_wait >= (enemy_delay if animate else 0.0):
			_ai_wait = 0.0
			_give_ai_order()


## The next order of the computer's turn: the walk first, the action once it has arrived.
func _give_ai_order() -> void:
	if _ai_orders.is_empty() or _ai_orders[0].unit_id != state.active_unit_id:
		_ai_orders = BattleAI.choose_actions(state, state.active_unit_id)
	var order: CombatAction = _ai_orders.pop_front() if not _ai_orders.is_empty() \
		else CombatAction.defend(state.active_unit_id)
	if not state.apply_action(order).ok:
		push_error("BattleView: the AI order %s was refused" % order.to_dict())
		_ai_orders.clear()
		state.apply_action(CombatAction.defend(state.active_unit_id))
	battle_input.refresh()


func _show_result() -> void:
	if _result_shown:
		return
	_result_shown = true
	_played_out = true
	stat_sheet.close()
	var result := get_losses()
	var note := "Your losses:"
	if result.player_won:
		var summary := state.get_result()
		note = "Gold +%d    XP +%d\nYour losses:" % [GameState.victory_gold(summary, state.rules),
			HeroProgression.xp_for_victory(summary.killed_enemy_power, state.rules)]
	auto_panel.title = "Battle over"
	auto_panel.show_outcome(state, result, note)
	auto_panel.open_panel()


func _on_result_read() -> void:
	if _played_out:
		battle_closed.emit(state)
	else:
		auto_finished.emit(state)


## The label at the cursor over an enemy the active shooter would shoot: full or half damage, and why.
func _show_shot(unit_id: int, screen_position: Vector2) -> void:
	var unit := battle_input.ready_unit()
	shot_label.visible = unit != null and unit_id != BattleGridView.NO_UNIT
	if not shot_label.visible:
		return
	var target: StackState = state.stacks[unit_id]
	var distance := state.get_distance(unit, target)
	var adjacent := state.has_adjacent_enemy(unit)
	var multiplier := Damage.stack_ranged_multiplier(unit, distance, adjacent, state.rules)
	var word := "Full damage"
	if multiplier < 1.0:
		word = "Half damage (enemy adjacent)" if adjacent else "Half damage (too far)"
	shot_label.text = "» %s\n%d shots left" % [word, unit.shots_left]
	shot_label.modulate = Color.WHITE if multiplier >= 1.0 else Color(1.0, 0.7, 0.35)
	shot_label.position = screen_position + Vector2(18, 10)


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
	shot_label.hide()
	if state.is_battle_over:
		turn_label.text = "Victory!" if state.outcome == Ids.SIDE_HERO else "Defeat..."
		hint_label.text = ""
		return
	if unit == null:
		turn_label.text = ""
		return
	var side := "Your" if unit.side == Ids.SIDE_HERO else "Enemy"
	var count := "%d " % unit.count if unit.type.kind == Ids.UNIT_KIND_CREATURE else ""
	var shots := "  ·  %d shots" % unit.shots_left if unit.type.is_ranged() else ""
	turn_label.text = "%s turn: %s%s (%d HP)%s" % [side, count, unit.type.display_name, unit.get_total_hp(), shots]
	hint_label.text = "The enemy is moving." if is_ai_turn() \
		else "Click a blue tile to move, a red enemy to attack. Space waits, F defends. Alt + right click: stats."


## The bar and the cards read the state once the whole call that changed it is done, not halfway through.
func _queue_hud_refresh() -> void:
	if not _hud_stale:
		_hud_stale = true
		_refresh_hud.call_deferred()


func _refresh_hud() -> void:
	_hud_stale = false
	timeline_bar.visible = not state.is_battle_over
	timeline_bar.show_state(state)
	battle_hand.refresh()
	abilities.refresh()
	commander_panel.show_state(state)
	stat_sheet.refresh()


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
		CombatState.EVENT_ATTACKED:
			if event.get("shot", false):
				grid_view.fire_projectile(event["unit_id"], event["target_id"])
		CombatState.EVENT_HEALED:
			grid_view.sync_units()
			grid_view.show_floating_text(event["unit_id"], "+%d" % event["amount"], BattleGridView.HEAL_COLOR)
		CombatState.EVENT_HAND_DRAWN:
			battle_hand.deal_pending = true
		BattleState.EVENT_NEXT_HAND_RAISED:
			grid_view.show_floating_text(state.commander_unit_id, "+%d cards" % event["count"], BattleGridView.HEAL_COLOR)
		CombatState.EVENT_DAMAGED:
			grid_view.sync_units()
			grid_view.show_floating_text(event["unit_id"], str(event["amount"]), BattleGridView.DAMAGE_COLOR)
		BattleState.EVENT_STACK_SPLIT:
			var old_anchor: Vector2i = state.stacks[event["unit_id"]].anchor
			grid_view.add_unit(event["new_unit_id"])
			grid_view.animate_move(event["new_unit_id"], [old_anchor, event["anchor"]])
			grid_view.show_floating_text(event["new_unit_id"], "Split!", BattleGridView.BADGE_COLOR)
		CombatState.EVENT_WENT_DOWN:
			grid_view.sync_units()
		CombatState.EVENT_TURN_STARTED, CombatState.EVENT_BATTLE_ENDED:
			_show_turn()
