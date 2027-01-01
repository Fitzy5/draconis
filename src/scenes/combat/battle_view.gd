class_name BattleView
extends Node3D
## The 3D arena of a battle (M11-T1): shows a BattleState through BattleGridView and frames it with
## CombatCamera. Input goes through BattleInput. Set `state` before
## adding the scene to the tree, or call show_state() later.
##
## GameManager opens it after deployment (M11-T4) with `play_enemies` on, so BattleAI takes the enemy turns.
## When the battle is won or lost the losses are shown, and Continue emits battle_closed.
## Opened on its own (F6 on battle.tscn) it starts a [PLACEHOLDER] preview battle with every footprint
## size, on the arena chosen in the Inspector, where the mouse plays both sides.
## Every event of the state goes through BattlePlayback (M18-T5), which plays them on the field one after another.
## Orders, the enemy's next order and the HUD wait for it (is_busy).
## The HUD (M20-T4) keeps the field clear: the turn order bar (M11-T3) across the top; bottom left the
## active unit and the mana; in the middle the menu with Defend, Wait and End turn, and the card fan over it; bottom right the
## active unit's abilities. The camera fits the grid between them.
## A unit that has acted and has nothing left to use its actions on passes its turn by itself: it defends with an action
## that is left over. There is no auto combat here: it can only be chosen before the battle (camilo, 2026-12-28).
## The 1x / 2x button (M18-T8, top right) shows everything faster, and a click on the field skips what is being played.
## Holding Alt with the mouse on a unit (or on its portrait in the bar) shows its card beside the pointer; Alt + right click opens its
## stat sheet.

signal battle_closed(battle: BattleState) ## Played to the end and the result read.

## The part of the window the HUD leaves to the grid: pixels kept free above, below and at each side of it.
const FIELD_TOP := 130.0
const FIELD_BOTTOM := 128.0
const FIELD_SIDE := 196.0
const INSPECT_SHIFT := Vector2(22.0, -30.0) ## From the pointer to the card of the unit under it.
const LINGER_SECONDS := 0.3 ## How long that card stays when the mouse leaves the unit, to be able to move onto it.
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
@export var animate := true ## Off: every battle step snaps (tests). Set before adding the scene to the tree.
@export var play_enemies := false ## BattleAI takes the enemy turns.

var state: BattleState
var playback := BattlePlayback.new()
var _hud_stale := false ## A refresh of the bar, the hand and the panels is queued.
var _hud_events := -1 ## Length of the event log the HUD last showed.
var _ai_orders: Array[CombatAction] = [] ## The rest of the computer's turn.
var _ai_wait := 0.0
var _start_hp: Dictionary[int, int] = {} ## Unit id -> total HP when first shown, for the losses.
var _start_count: Dictionary[int, int] = {}
var _result_shown := false
var _pass_checked := -1 ## Length of the event log when the active unit was last found to have something to do.
var _field_hover := BattleGridView.NO_UNIT ## Unit under the mouse on the field.
var _inspect_at := Vector2.ZERO ## Where the pointer was when the card beside it came up.
var _linger := 0.0
var _bar_hover := BattleGridView.NO_UNIT ## Unit under the mouse in the turn order bar.

@onready var grid_view: BattleGridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var battle_input: BattleInput = $BattleInput
@onready var hint_label: Label = $Hud/Hint
@onready var timeline_bar: TimelineBar = $Hud/TimelineBar
@onready var battle_hand: BattleHand = $Hud/BattleHand
@onready var deck_pile: DeckPile = $Hud/DeckPile
@onready var unit_panel: UnitInfoPanel = $Hud/Corner/UnitPanel
@onready var inspect_panel: UnitInfoPanel = $Hud/InspectPanel
@onready var mana_panel: ManaPanel = $Hud/Corner/ManaPanel
@onready var turn_label: Label = unit_panel.turn_label
@onready var menu: PanelContainer = $Hud/Menu
@onready var defend_button: Button = $Hud/Menu/Row/Defend
@onready var wait_button: Button = $Hud/Menu/Row/Wait
@onready var end_turn_button: Button = $Hud/Menu/Row/EndTurn
@onready var abilities: BattleAbilities = $Hud/Actions/Abilities
@onready var shot_label: Label = $Hud/Shot
@onready var speed_button: Button = $Hud/Speed
@onready var auto_panel: AutoPanel = $Hud/Panels/AutoPanel
@onready var stat_sheet: StatSheet = $Hud/Panels/StatSheet


func _ready() -> void:
	grid_view.animate = animate
	grid_view.compact_labels = true
	playback.name = "Playback"
	playback.setup(grid_view)
	add_child(playback)
	playback.event_played.connect(_on_event_played)
	playback.finished.connect(_on_playback_finished)
	timeline_bar.animate = animate
	battle_input.view = self
	battle_hand.setup(self, timeline_bar, deck_pile)
	abilities.setup(self)
	battle_input.attack_aimed.connect(_show_attack)
	battle_input.message.connect(func(text: String) -> void: hint_label.text = text)
	set_fast(BattleSpeed.load_fast())
	speed_button.pressed.connect(_on_speed_pressed)
	wait_button.pressed.connect(battle_input.end_turn_with.bind(CombatAction.WAIT))
	defend_button.pressed.connect(battle_input.end_turn_with.bind(CombatAction.DEFEND))
	end_turn_button.pressed.connect(battle_input.end_turn_with.bind(CombatAction.END_TURN))
	battle_input.unit_pointed.connect(func(unit_id: int) -> void:
		_field_hover = unit_id
		_show_unit())
	timeline_bar.unit_hovered.connect(func(unit_id: int) -> void:
		_bar_hover = unit_id
		_show_unit())
	auto_panel.continued.connect(func() -> void: battle_closed.emit(state))
	if state == null:
		state = make_demo_state(demo_arena, DEMO_SEED, Content.load_default(), true)
		if state != null:
			state.start()
	if state != null:
		show_state(state)


## Draws a state (rebuilds every node) and frames the camera on its grid.
func show_state(new_state: BattleState) -> void:
	if state != null and state.event_added.is_connected(playback.add):
		state.event_added.disconnect(playback.add)
	state = new_state
	playback.reset(state)
	state.event_added.connect(playback.add)
	_hud_events = -1
	_ai_orders.clear()
	_result_shown = false
	_pass_checked = -1
	_start_hp.clear()
	_start_count.clear()
	stat_sheet.close()
	for unit_id: int in state.stacks:
		_start_hp[unit_id] = state.stacks[unit_id].get_total_hp()
		_start_count[unit_id] = state.stacks[unit_id].count
	battle_hand.deal_pending = true
	grid_view.place = _battle_place()
	if GameManager.game != null and not GameManager.game.pending_encounter.is_empty():
		grid_view.arena_seed = BattleGridView.seed_for(GameManager.game.pending_encounter["id"])
	grid_view.build(state)
	PlaceSound.battle(GameManager.game, grid_view.place)
	var field := BattleGridView.field_size(state.grid)
	camera_rig.frame_grid(ceili(field.x), ceili(field.y))
	_clear_the_hud()
	_show_turn()
	battle_input.refresh()
	_refresh_hud()


## Where the running game's battle is, for the look of the arena (M18-T2). &"" without one (the preview).
func _battle_place() -> StringName:
	var game := GameManager.game
	if game == null or game.pending_encounter.is_empty():
		return &""
	return game.get_battle_place(game.pending_encounter["id"])


## Zooms and shifts the camera so the grid fills the part of the window the HUD leaves free.
func _clear_the_hud() -> void:
	var window := get_viewport().get_visible_rect().size
	var free := Rect2(FIELD_SIDE, FIELD_TOP, window.x - FIELD_SIDE * 2.0, window.y - FIELD_TOP - FIELD_BOTTOM)
	if free.size.x <= 0.0 or free.size.y <= 0.0:
		return # no room to fit into (a tiny test window): keep the framed view
	var field := BattleGridView.field_size(state.grid)
	var corners: Array[Vector3] = [Vector3.ZERO, Vector3(field.x, 0.0, 0.0), Vector3(0.0, 0.0, field.y),
		Vector3(field.x, 0.0, field.y)]
	camera.v_offset = 0.0
	for attempt in 4:
		var shown := _screen_rect(corners)
		if shown.size.x <= 0.0 or shown.size.y <= 0.0:
			return
		camera_rig.set_home_distance(camera_rig.distance
			* maxf(shown.size.x / free.size.x, shown.size.y / free.size.y))
		shown = _screen_rect(corners)
		var units_per_pixel := 2.0 * camera_rig.distance * tan(deg_to_rad(camera.fov) * 0.5) / window.y
		camera.v_offset += (free.get_center().y - shown.get_center().y) * units_per_pixel


func _screen_rect(points: Array[Vector3]) -> Rect2:
	var rect := Rect2(camera.unproject_position(points[0]), Vector2.ZERO)
	for point in points:
		rect = rect.expand(camera.unproject_position(point))
	return rect


## The unit panel and the turn marker show the active unit; the hovered one has its name and its turns in the bar lit.
func _show_unit() -> void:
	if state == null:
		return
	if not is_busy(): # else the state already has the next unit active: keep the one that acts on the field
		grid_view.active_unit = state.active_unit_id
		unit_panel.show_unit(state)
	var hovered := _bar_hover if _bar_hover != BattleGridView.NO_UNIT else _field_hover
	timeline_bar.highlight(hovered)
	var named: Array[int] = []
	for unit_id in [unit_panel.unit_id, hovered]:
		if unit_id != BattleGridView.NO_UNIT:
			named.append(unit_id)
	grid_view.named = named


## While Alt is held: the card of the unit under the mouse, a little to the right of the pointer. It stays while the mouse is on
## the card itself, to read what its skills and traits do.
func _update_inspect(delta: float) -> void:
	if not Input.is_key_pressed(KEY_ALT) or stat_sheet.visible or auto_panel.visible:
		inspect_panel.hide()
		return
	var mouse := inspect_panel.get_global_mouse_position()
	var pointed := _inspected_unit()
	if inspect_panel.visible and inspect_panel.get_global_rect().has_point(mouse):
		_linger = LINGER_SECONDS
	elif pointed != BattleGridView.NO_UNIT:
		_linger = LINGER_SECONDS
		if not inspect_panel.visible or inspect_panel.unit_id != pointed:
			_inspect_at = mouse
			inspect_panel.show_unit(state, pointed)
			shot_label.hide()
	else:
		_linger -= delta
		if _linger <= 0.0:
			inspect_panel.hide()
	_place_inspect_panel()


## The living unit under the mouse, on the field or in the bar.
func _inspected_unit() -> int:
	var unit_id := _bar_hover
	if unit_id == BattleGridView.NO_UNIT and get_viewport().gui_get_hovered_control() == null:
		unit_id = _field_hover
	var stack: StackState = state.stacks.get(unit_id)
	return BattleGridView.NO_UNIT if stack == null or stack.is_dead() else unit_id


## Whole on the screen: left of the pointer where the right has no room. The card gets its height a frame after its text.
func _place_inspect_panel() -> void:
	var room := get_viewport().get_visible_rect().size - inspect_panel.size
	var at := _inspect_at + INSPECT_SHIFT
	if at.x > room.x:
		at.x = _inspect_at.x - INSPECT_SHIFT.x - inspect_panel.size.x
	inspect_panel.position = at.clamp(Vector2.ZERO, room.max(Vector2.ZERO))


## The stats, buffs and debuffs of a unit, in a floating panel.
func open_stat_sheet(unit_id: int) -> void:
	stat_sheet.show_unit(state, unit_id)


## Shows the battle at the normal or the fast speed: animations, effects, numbers and the pauses of the enemy. The
## whole game's clock runs faster for it, so leaving the battle puts it back.
func set_fast(fast: bool) -> void:
	var rate := grid_view.timing.fast_rate if fast else 1.0
	Engine.time_scale = rate
	speed_button.text = "%dx" % roundi(rate)


func _on_speed_pressed() -> void:
	var fast := Engine.time_scale == 1.0
	set_fast(fast)
	BattleSpeed.save_fast(fast)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## Shows the rest of the order that is being played at once. False when nothing is.
func skip_animation() -> bool:
	if not is_busy():
		return false
	playback.skip()
	return true


## True while the field still plays what the last order did. Nobody gives orders then.
func is_busy() -> bool:
	return playback.is_playing()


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
	hide_damage_preview()
	var side := Ids.SIDE_HERO
	var valid := BattleCards.click_targets(state, definition, side)
	var hit: Array[int] = []
	if definition.needs_tile_choice():
		if tile != BattleCards.NO_TILE:
			hit = BattleCards.area_targets(state, tile, definition.area_size)
	elif valid.has(unit_id):
		if definition.needs_target_choice():
			hit = [unit_id]
		else:
			hit = valid
	grid_view.show_aim(valid, hit, tile if definition.needs_tile_choice() else BattleCards.NO_TILE,
		definition.area_size)


## Starts aiming a card or ability: the next click on a unit or tile uses it, whatever it does.
func begin_aim(definition: EffectData) -> void:
	battle_input.picking = not definition.needs_tile_choice()
	battle_input.picking_tile = definition.needs_tile_choice()
	show_aim(definition)
	var what := "pick a unit"
	match definition.target:
		Ids.TARGET_AREA:
			what = "pick the centre of the area"
		Ids.TARGET_ALL_ALLIES:
			what = "click any of your units to use it on all of them"
		Ids.TARGET_ALL_ENEMIES:
			what = "click any enemy to use it on all of them"
		Ids.TARGET_NONE:
			what = "click %s to use it" % state.commander.type.display_name
	hint_label.text = "%s: %s" % [definition.display_name, what]


## What a damage card or ability would do to each unit, at the cursor: "Goblin 18 (fire)  (skull) 2".
func show_damage_preview(damages: Dictionary[int, int], damage_type: StringName) -> void:
	var lines: PackedStringArray = []
	for unit_id: int in damages:
		var stack: StackState = state.stacks[unit_id]
		var after := stack.copy_in_battle()
		var killed := after.take_damage(damages[unit_id])
		var lost := mini(damages[unit_id], stack.get_total_hp() + stack.temp_hp)
		lines.append("%s %s" % [stack.type.display_name, _damage_text(stack, {damage_type: lost}, killed)])
	_show_at_cursor("\n".join(lines), get_viewport().get_mouse_position())


func hide_damage_preview() -> void:
	shot_label.hide()


## "40 (slash) + 15 (fire) = 55  (skull) 2": HP lost by damage type (-> int) and creatures lost. A hero or commander has no count to lose.
func _damage_text(stack: StackState, lost: Dictionary, killed: int) -> String:
	var amounts: Dictionary[StringName, String] = {}
	var total := 0
	for damage_type: StringName in lost:
		amounts[damage_type] = str(lost[damage_type])
		total += lost[damage_type]
	var counts := killed > 0 and stack.type.kind == Ids.UNIT_KIND_CREATURE
	return Glyph.damage_sum(amounts, str(total)) + ("  %s%d" % [Glyph.LOST, killed] if counts else "")


## Beside the mouse, but always whole on the screen.
func _show_at_cursor(text: String, screen_position: Vector2, color := Color.WHITE) -> void:
	shot_label.text = text
	shot_label.modulate = color
	shot_label.reset_size()
	var room := get_viewport().get_visible_rect().size - shot_label.size
	shot_label.position = (screen_position + Vector2(18, 10)).clamp(Vector2.ZERO, room.max(Vector2.ZERO))
	shot_label.visible = not text.is_empty()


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
	if state == null:
		return
	grid_view.sort_markers(camera)
	_update_inspect(delta)
	var ready := battle_input.ready_unit() != null
	var can_act := ready and state.get_actions_left() > 0
	defend_button.disabled = not can_act
	wait_button.disabled = not can_act or not state.active_uses.is_empty() # nothing left to put off
	end_turn_button.disabled = not ready
	if is_busy() or auto_panel.visible:
		return
	if state.is_battle_over:
		_show_result()
	elif is_ai_turn():
		_ai_wait += delta
		if _ai_wait >= (grid_view.timing.enemy_delay if animate else 0.0):
			_ai_wait = 0.0
			_give_ai_order()
	else:
		_pass_if_done()


## Ends the turn of a unit that has acted and can do nothing more. One that has not acted yet may still want to wait.
func _pass_if_done() -> void:
	if state.active_uses.is_empty() or _pass_checked == state.event_log.size():
		return
	_pass_checked = state.event_log.size()
	if not state.has_something_to_do():
		battle_input.end_turn_with(CombatAction.DEFEND)


## The next order of the computer's turn: the walk first, the rest once it has arrived. BattleAI is asked again while
## the unit still has its turn.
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
	stat_sheet.close()
	var result := get_losses()
	var note := ""
	if result.player_won:
		var summary := state.get_result()
		note = "XP +%d" % HeroProgression.xp_for_victory(summary.killed_enemy_power, state.rules, state.commander)
	auto_panel.title = "Battle over"
	auto_panel.show_outcome(state, result, note)
	auto_panel.open_panel()


## The label at the cursor over an enemy the active unit might attack: that it is out of range, or exactly what the attack will do:
## the damage of each type and creatures it takes from the target, from others it also hits, and what the unit itself loses to the
## strike back. For a shot also why it does not do its full damage.
func _show_attack(unit_id: int, screen_position: Vector2) -> void:
	var unit := battle_input.ready_unit()
	shot_label.hide()
	if unit == null or unit_id == BattleGridView.NO_UNIT or inspect_panel.visible:
		return
	var weak_color := Color(1.0, 0.7, 0.35)
	var distance := state.get_distance(unit, state.stacks[unit_id])
	if not Damage.can_attack_at(unit, distance):
		_show_at_cursor("Out of range\n%s%d/%d" % [Glyph.RANGE, distance, unit.get_reach()], screen_position, weak_color)
		return
	var preview := state.preview_attack(unit_id)
	var lines: PackedStringArray = []
	for hit_id: int in preview.damage:
		if hit_id == unit.unit_id:
			continue
		var stack := state.stacks[hit_id]
		var whose := "" if hit_id == unit_id else "%s " % stack.type.display_name
		lines.append(whose + _damage_text(stack, preview.by_type[hit_id], preview.killed.get(hit_id, 0)))
	if preview.damage.has(unit.unit_id):
		lines.append(Glyph.RETALIATE + " " + _damage_text(unit, preview.by_type[unit.unit_id], preview.killed.get(unit.unit_id, 0)))
	var share := Damage.stack_ranged_multiplier(unit, state.has_adjacent_enemy(unit), state.rules)
	var far := TraitRules.far_shot_multiplier(unit, distance)
	var reasons: PackedStringArray = ["enemy adjacent"] if share < 1.0 else []
	if far < 1.0:
		reasons.append("far away")
	if not reasons.is_empty():
		lines.append("%d%%: %s" % [roundi(100.0 * share * far), ", ".join(reasons)])
	_show_at_cursor("\n".join(lines), screen_position, Color.WHITE if reasons.is_empty() else weak_color)


## The unit whose capsule is under a screen position, or BattleGridView.NO_UNIT. A smaller unit whose own tiles are under
## the mouse comes before a big one in front of it: behind a hydra it could not be pointed at anywhere else.
func unit_at(screen_position: Vector2) -> int:
	var unit_id := grid_view.unit_at_ray(camera.project_ray_origin(screen_position),
		camera.project_ray_normal(screen_position))
	var point: Variant = ground_point(screen_position)
	if unit_id == BattleGridView.NO_UNIT or point == null:
		return unit_id
	var behind := state.get_stack_at(BattleGridView.world_to_tile(point))
	if behind != null and behind.type.size < state.stacks[unit_id].type.size \
			and grid_view.unit_nodes.has(behind.unit_id): # not a new half that has not appeared yet
		return behind.unit_id
	return unit_id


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
	menu.visible = not state.is_battle_over
	shot_label.hide()
	hint_label.text = ""
	_show_unit()


## The bar and the cards read the state once the whole call that changed it is done, not halfway through.
func _queue_hud_refresh() -> void:
	if not _hud_stale:
		_hud_stale = true
		_refresh_hud.call_deferred()


## Waits while the field is behind: the bar and the panels would show the result before it happens.
func _refresh_hud() -> void:
	_hud_stale = false
	if playback.is_behind():
		return # refreshed again when the queue is empty
	if not is_busy():
		grid_view.sync_units()
	if _hud_events == state.event_log.size():
		return
	_hud_events = state.event_log.size()
	timeline_bar.visible = not state.is_battle_over
	timeline_bar.show_state(state)
	_refresh_hand()
	abilities.refresh()
	_show_unit()
	if inspect_panel.visible:
		inspect_panel.show_unit(state, inspect_panel.unit_id)
	stat_sheet.refresh()


func _refresh_hand() -> void:
	battle_hand.refresh()
	mana_panel.show_state(state)


func _on_playback_finished() -> void:
	battle_input.refresh()
	_show_unit()
	_queue_hud_refresh()


## Quick Draw lights up the hand as well as the caster.
func _flash_hand(color: Color) -> void:
	battle_hand.modulate = color * 1.8
	battle_hand.create_tween().tween_property(battle_hand, "modulate", Color.WHITE, 0.6)


func _on_event_played(event: Dictionary) -> void:
	_queue_hud_refresh()
	match event["type"]:
		BattleState.EVENT_CARD_PLAYED:
			_refresh_hand.call_deferred() # the card leaves the hand at once, not after its effects
			var look := Visuals.shared().spells.get_by_id(event["card_id"]) as SpellLook
			if animate and look != null and look.delivery == SpellLook.DELIVERY_CASTER:
				_flash_hand(look.color)
		BattleState.EVENT_TURN_ENDED:
			timeline_bar.drop_first_turn()
		BattleState.EVENT_TIMELINE_CHANGED:
			timeline_bar.flash(event["unit_ids"])
		BattleState.EVENT_HAND_DRAWN:
			battle_hand.deal_pending = true
		BattleState.EVENT_NEXT_HAND_RAISED:
			grid_view.show_floating_text(state.commander_unit_id, "%s+%d" % [Glyph.CARDS, event["count"]], BattleGridView.HEAL_COLOR)
		BattleState.EVENT_TURN_STARTED, BattleState.EVENT_BATTLE_ENDED:
			_show_turn()
