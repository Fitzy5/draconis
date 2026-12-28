class_name BattleGridView
extends Node3D
## Draws a battle (BattleState): the place (BattleArena) and one sized node per unit (M11-T1). It only displays
## state.
## build() and sync_units() read the state. During a battle BattlePlayback tells this view what each event did
## (place_unit, show_total_hp, split_unit, ...), because the state is already ahead; the play_* functions are the
## looks that go with it. They return a tween to wait for and never change what the field shows.
##
## The tiles are hexes (Hex), TILE world units wide: +x is east (enemy side), +y is south. No lines are drawn between
## them (camilo, 2026-12-25); only marked tiles can be told apart from the ground.
## The ground and obstacles are under "Arena". One node per unit ("Unit_<id>" under "Units") stands on
## the centre of the unit's footprint. A unit node has a "Visual" child (walk animations move only this)
## holding "Base" (a plate over the footprint in the side's colour), "Body" (the unit's model from ModelLibrary,
## M18-T1, turned on its own "Unit" child), "NameLabel", "HP" (HealthBar) and, for creature stacks,
## "Badge" (the creature count). A dead unit keeps its node but is hidden.
## For picking and label heights a unit counts as a capsule UNIT_FILL of its footprint wide.

const TILE := 2.0 ## World units a tile is wide.
const UNIT_FILL := 0.6 ## Capsule width as a share of the footprint's width.
const CAPSULE_ASPECT := 1.35 ## Capsule height / width.
const BASE_FILL := 0.92 ## Size of the plate under a unit as a share of its footprint.
const PICK_MARGIN := 1.15 ## A click this close (in capsule radii) to a capsule picks the unit.
const NO_UNIT := -1
## Battle sounds that are not tied to one unit's look (M21-T4).
const SOUND_COUNTER := &"counter" ## A retaliation, on top of its swing and hit.
const SOUND_DEFEND := &"defend"
const SOUND_SPLIT := &"wolf_split"
const SOUND_CAST_PLAYER := &"cast_player" ## Any card or ability, before the sounds of its SpellLook.
const SOUND_CAST_ENEMY := &"cast_enemy"
const SOUND_STATUS_ENDS := &"status_ends"
const SOUND_TURN_PLAYER := &"turn_player"
const SOUND_TURN_ENEMY := &"turn_enemy"
## What a special trait does -> its sound. The others only change numbers and are heard as the blow itself.
const TRAIT_SOUNDS: Dictionary[StringName, StringName] = {
	Ids.SPECIAL_MULTIPLY: &"wolf_split", Ids.SPECIAL_REGENERATE: &"trait_heal", Ids.SPECIAL_TEND: &"trait_heal",
	Ids.SPECIAL_DRAIN: &"trait_heal", Ids.SPECIAL_HIT_STATUS: &"trait_weaken", Ids.SPECIAL_SPLASH: &"hit_fire",
	Ids.SPECIAL_THORNS: &"hit_sparks",
}
## Look [PLACEHOLDER].
const PLAYER_COLOR := Color(0.2, 0.4, 0.95)
const ENEMY_COLOR := Color(0.9, 0.18, 0.15)
const CHAMPION_COLOR := Color(0.35, 0.75, 0.95)
const COMMANDER_COLOR := Color(0.95, 0.75, 0.2)
const BADGE_COLOR := Color(1.0, 0.95, 0.75)
const ACTIVE_COLOR := Color(1.0, 0.85, 0.2, 0.75)
const REACHABLE_COLOR := Color(0.25, 0.6, 1.0, 0.45)
const ATTACKABLE_COLOR := Color(1.0, 0.15, 0.1, 0.65)
const PATH_COLOR := Color(0.95, 0.95, 1.0, 0.8)
const PREVIEW_COLOR := Color(0.95, 0.95, 1.0, 0.45) ## Where the unit would stand.
const IN_RANGE_COLOR := Color(0.25, 0.95, 0.35, 0.45) ## The tiles a unit can attack, while it points at an enemy there.
const OUT_OF_RANGE_COLOR := Color(1.0, 0.2, 0.15, 0.45) ## The same tiles, while it points at an enemy beyond them.
const DAMAGE_COLOR := Color(1.0, 0.97, 0.92) ## HP lost. Pale, so that red always means creatures lost.
const LOST_COLOR := Color(1.0, 0.2, 0.15) ## Creatures lost: the skull, the number and the count they leave.
const HEAL_COLOR := Color(0.4, 1.0, 0.45)
const LINE_FONT_SIZE := 40 ## The name over a unit.
const NAME_LIFT := 50.0 ## Label pixels the name sits above the health bar.
const LABEL_GAP := 2.0 ## Screen pixels kept between two labels.
const AREA_COLOR := Color(1.0, 0.55, 0.1, 0.55) ## The tiles an area card covers.
const HIT_COLOR := Color(0.8, 0.3, 1.0, 0.65) ## Units a card would hit.
const VALID_COLOR := Color(0.8, 0.3, 1.0, 0.3) ## Units that may be picked.
const SHOTS_COLOR := Color(1.0, 0.92, 0.55)
const COUNTER_COLOR := Color(1.0, 0.6, 0.15) ## The damage of a retaliation.
const FLOAT_FONT_SIZE := 72
const SPELL_EFFECT_SCALE := 1.5
const CREATURES_LIFT := 0.7 ## The count of creatures brought back floats this far above the HP number.
const LOST_BADGE_SECONDS := 0.9 ## The count of a stack that lost creatures turns red, and settles in this time.
const SKULL: Array[String] = [
	".#######.",
	"#########",
	"#..###..#",
	"#..###..#",
	"####.####",
	".#######.",
	".#.#.#.#.",
]
const SKULL_PIXEL := 0.07
const SKULL_GAP := 0.12 ## Between the skull and the number.
const CAST_WINDUP := 0.35 ## Seconds of the cast animation before the spell leaves.
const CAST_CLIP_SECONDS := 0.9 ## A longer cast clip is sped up.
const CHAIN_GAP := 0.14 ## Seconds between two jumps of a chain.
const FALL_SECONDS := 0.4 ## Fire or arrows coming down.
const SKY := Vector3(1.6, 7.0, 0.5) ## Where they come from, above and beside what they hit.
const ARROWS_PER_UNIT := 4
const SPELL_SIZE_PER_TILE := 0.6 ## A spell on a big unit is drawn this much bigger per tile of its footprint.
const PROJECTILE_SCENE := preload("res://src/scenes/combat/effects/projectile.tscn")
const CLIP_LUNGE := 0.6 ## Share of LUNGE for a unit whose attack is a clip; a move by code leans all the way.
const DOUBLE_STRIKE_GAP := 0.12 ## Seconds between two quick slashes.
const FLOAT_START := 2.3 ## A floating number appears this far over the unit, clear of its HP line.
const FLOAT_OUTLINE := 22
const FLOAT_RISE := 1.0
const FLOAT_STEP := 0.8 ## The number of the next damage type starts this far above the one before it.
const FLOAT_HOLD := 0.4 ## Share of its time a floating number stays solid before it fades.
const LUNGE := 0.5 * TILE ## How far a striker leans towards its target.
const HEAL_SCALE := Vector3(1.12, 1.12, 1.12) ## Swells when healed.
const CAST_SCALE := Vector3(0.85, 1.2, 0.85) ## Stretched while casting.
const BLOCKED_ALPHA := 0.35 ## Lets the rocks show through.
const HIGHLIGHT_HEIGHT := 0.04 ## Marks lie this far over the ground.
## Model size by footprint size (1.0: a figure about as tall as its footprint is wide). Low enough that units side by side
## do not cover each other (camilo, 2026-12-25); small units get more, to stay easy to see.
const MODEL_FILL: Dictionary[int, float] = {1: 0.9, 2: 0.75, 3: 0.6}
const BADGE_FONT_SIZE: Dictionary[int, int] = {1: 48, 2: 56} ## The count of a small unit would hide it at the size of the others.
const LABEL_RISE: Dictionary[int, float] = {1: 1.85, 2: 1.45} ## Name and HP sit this many capsule heights up, clear of heads.
const HASTE_IDLE_RATE := 1.7
const SLOW_IDLE_RATE := 0.45
const TURN_SECONDS := 0.1 ## Turning to a target, a bend or back to the enemy side.
const FLY_HEIGHT := 1.6 ## How high a flyer rises on its way.
const LEAP_HEIGHT := 1.2 ## The new half of a split stack.
const FLY_BASE_SECONDS := 0.35 ## A flight: lift off and land, plus FLY_TILE_SECONDS per tile covered.
const FLY_TILE_SECONDS := 0.08
const CLIP_SHARE_OF_LIMIT := 0.6 ## A hit or death clip longer than this share of its step's limit is sped up.
const FLASH_COLOR := Color(1.0, 1.0, 1.0, 0.7) ## A stack about to split.
const POP_PIXEL_SIZE := 0.017 ## A count popping after a split (labels rest at 0.01).

signal animations_finished ## The last running walk ended.


## What the field shows of a unit. It lags behind the StackState while BattlePlayback has events to play.
class Shown:
	extends RefCounted
	var anchor: Vector2i
	var count: int
	var top_hp: int
	var shots: int
	var is_down: bool


var _float_tweens: Dictionary[int, Tween] = {} ## Unit id -> its last floating number, for the one that follows it.
var _float_lifts: Dictionary[int, float] = {} ## Unit id -> the lift that number started with.
var timing: BattleTiming = load("res://data/visuals/battle_timing.tres")
var state: BattleState
var place: StringName = &"" ## Where the battle is (GameState.get_battle_place). Set before build().
var arena: BattleArena
var arena_seed := BattleArena.DEFAULT_SEED ## Moves the hills and scenery (seed_for). Set before build().
var unit_nodes: Dictionary[int, Node3D] = {}
var animate := true ## Off: every step of the battle snaps at once. Floating numbers still appear.
var compact_labels := false ## Names and shots only on the units in `named`, and HP lines moved apart (the battle).
var named: Array[int] = []: ## Units whose name shows when compact_labels is on.
	set(value):
		named = value
		_show_names()

## The unit whose turn it is, or NO_UNIT: its outline is doubled.
var active_unit := NO_UNIT:
	set(value):
		if _outlines.has(active_unit):
			WorldFilter.set_active(_outlines[active_unit], false)
		active_unit = value
		if _outlines.has(active_unit):
			WorldFilter.set_active(_outlines[active_unit], true)

var _arena_key: Array = []
var _units_root: Node3D
var _highlights_root: Node3D
var _effects_root: Node3D
var _shown: Dictionary[int, Shown] = {}
var _moves: Dictionary[int, Tween] = {} ## Unit id -> its running walk (moves "Visual").
var _poses: Dictionary[int, Tween] = {} ## Unit id -> its last lunge, cast or shake (moves "Body").
var _turns: Dictionary[int, Tween] = {} ## Unit id -> its last turn (rotates the model).
var _projectiles: Array[Node3D] = []
var _statuses: Dictionary[int, Dictionary] = {} ## Unit id -> {status kind -> StatusMarker}, in the order they came.
var _outlines: Dictionary[int, StandardMaterial3D] = {} ## Unit id -> its outline (WorldFilter.outline_unit).
var _highlight_materials: Dictionary[Color, StandardMaterial3D] = {}


## The land of the battle against this encounter (GameState.pending_encounter's id): the same at deployment, in the battle
## and after loading, and another one for the next encounter.
static func seed_for(source_id: Variant) -> int:
	return hash(str(source_id))


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return footprint_center(tile, 1)


static func world_to_tile(point: Vector3) -> Vector2i:
	return Hex.tile_at(Vector2(point.x, point.z) / TILE)


## Ground position of the middle of a footprint (Grid.footprint_tiles) with this anchor.
static func footprint_center(anchor: Vector2i, size: int) -> Vector3:
	var middle := Grid.footprint_center(anchor, size) * TILE
	return Vector3(middle.x, 0.0, middle.y)


## Width and depth of a whole battlefield.
static func field_size(grid: Grid) -> Vector2:
	return Hex.grid_size(grid.width, grid.height) * TILE


## Library models are sized for a 1x1 tile of 1 world unit; this takes one to a footprint of this size.
static func model_scale(size: int) -> float:
	return size * TILE * MODEL_FILL[size]


static func capsule_diameter(size: int) -> float:
	return UNIT_FILL * size * TILE


## Which anchor a click on the ground at `point` means for a unit of this size: among `anchors` whose
## footprint covers the clicked tile, the one centred closest to the click (ties: the first listed).
## Vector2i(-1, -1) when none covers it.
static func anchor_for_point(point: Vector3, anchors: Array[Vector2i], size: int) -> Vector2i:
	var tile := world_to_tile(point)
	var grid := Grid.new()
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for anchor in anchors:
		if not grid.footprint_tiles(anchor, size).has(tile):
			continue
		var distance := footprint_center(anchor, size).distance_squared_to(point)
		if distance < best_distance:
			best = anchor
			best_distance = distance
	return best


## Rebuilds every tile and unit node for this state.
func build(new_state: BattleState) -> void:
	state = new_state
	for tween: Tween in _moves.values():
		tween.kill()
	var was_animating := is_animating()
	_moves.clear()
	if was_animating:
		animations_finished.emit()
	for root in [_units_root, _highlights_root, _effects_root]:
		if root != null:
			remove_child(root)
			root.queue_free()
	unit_nodes.clear()
	_shown.clear()
	_poses.clear()
	_turns.clear()
	_projectiles.clear()
	_statuses.clear()
	_outlines.clear()
	active_unit = NO_UNIT
	_units_root = _add_root("Units")
	_highlights_root = _add_root("Highlights")
	_effects_root = _add_root("Effects")
	_build_arena()
	_build_units()
	_show_names()
	sync_units()


## Adds the node of a unit that joined the battle after build() (a stack that split).
func add_unit(unit_id: int) -> void:
	if unit_nodes.has(unit_id):
		push_error("BattleGridView.add_unit: unit %d is already on the grid" % unit_id)
		return
	_add_unit_node(unit_id)
	_show_names()
	_sync_unit(unit_id)


## Makes every unit node show the state: its place, count, HP and shots. The dead are hidden.
func sync_units() -> void:
	for unit_id: int in unit_nodes:
		_sync_unit(unit_id)


func _sync_unit(unit_id: int) -> void:
	var stack: StackState = state.stacks[unit_id]
	var shown := Shown.new()
	shown.anchor = stack.anchor
	shown.count = stack.count
	shown.top_hp = stack.top_hp
	shown.shots = stack.shots_left
	shown.is_down = stack.is_dead()
	_shown[unit_id] = shown
	_draw_unit(unit_id)


## Brings a unit's node up to date with its Shown.
func _draw_unit(unit_id: int) -> void:
	var type := state.stacks[unit_id].type
	var shown := _shown[unit_id]
	var node := unit_nodes[unit_id]
	node.visible = not shown.is_down
	node.position = footprint_center(shown.anchor, type.size)
	var model := get_model(unit_id)
	if not shown.is_down and model.current == UnitLook.CLIP_DEATH:
		model.play(UnitLook.CLIP_IDLE)
	var badge := node.get_node_or_null("Visual/Badge") as Label3D
	if badge != null:
		badge.text = str(shown.count)
	var hp := node.get_node_or_null("Visual/HP") as HealthBar
	if hp != null:
		hp.show_hp(maxi(shown.count - 1, 0) * type.hp + shown.top_hp, state.stacks[unit_id].start_count * type.hp)
	var shots := node.get_node_or_null("Visual/Shots") as Label3D
	if shots != null:
		shots.text = shots_text(shown.shots)


# --- What an event leaves behind ------------------------------------------------------------

func place_unit(unit_id: int, anchor: Vector2i) -> void:
	_shown[unit_id].anchor = anchor
	_draw_unit(unit_id)


## Count and top creature for a stack's total HP. A stack at 0 stays in sight until remove_fallen().
func show_total_hp(unit_id: int, total_hp: int) -> void:
	var creature_hp := state.stacks[unit_id].type.hp
	var shown := _shown[unit_id]
	shown.count = ceili(float(total_hp) / creature_hp)
	shown.top_hp = total_hp - maxi(shown.count - 1, 0) * creature_hp
	_draw_unit(unit_id)


func spend_shot(unit_id: int) -> void:
	_shown[unit_id].shots -= 1
	_draw_unit(unit_id)


## The stack `unit_id` became two: `new_id` appears on `anchor`.
func split_unit(unit_id: int, new_id: int, anchor: Vector2i, count: int, new_count: int) -> void:
	add_unit(new_id)
	var half := _shown[new_id]
	half.anchor = anchor
	half.count = new_count
	half.top_hp = state.stacks[new_id].type.hp
	half.shots = _shown[unit_id].shots
	half.is_down = false
	_shown[unit_id].count = count
	_draw_unit(unit_id)
	_draw_unit(new_id)
	var worn: Dictionary = _statuses.get(unit_id, {})
	for kind: StringName in worn:
		add_status(new_id, kind, worn[kind].get_meta("look_id")) # the new half keeps the buffs and debuffs


func remove_fallen(unit_id: int) -> void:
	_shown[unit_id].is_down = true
	_draw_unit(unit_id)
	settle(unit_id)
	clear_statuses(unit_id)


# --- Buffs and debuffs ------------------------------------------------------------------------

## Puts the lasting look of a card, ability or Defend (`look_id`, data/visuals/spells) on a unit, until
## remove_status(). The same kind again replaces it, so nothing doubles. A look without one shows nothing.
func add_status(unit_id: int, kind: StringName, look_id: StringName) -> void:
	if not unit_nodes.has(unit_id):
		return
	var look := Visuals.shared().spells.get_by_id(look_id) as SpellLook
	if look == null or look.lasting_effect == "":
		return
	var worn: Dictionary = _statuses.get_or_add(unit_id, {})
	if worn.has(kind):
		if worn[kind].get_meta("look_id") == look_id:
			return
		remove_status(unit_id, kind)
		worn = _statuses.get_or_add(unit_id, {})
	var size := state.stacks[unit_id].type.size
	var marker := (load(look.lasting_effect) as PackedScene).instantiate() as StatusMarker
	marker.name = "Status_%s" % kind
	marker.set_meta("look_id", look_id)
	marker.radius = capsule_diameter(size) * 0.65
	marker.height = capsule_diameter(size) * CAPSULE_ASPECT
	marker.facing = 1.0 if state.stacks[unit_id].side == Ids.SIDE_HERO else -1.0
	var visual := unit_nodes[unit_id].get_node("Visual")
	marker.hp_label = visual.get_node("HP") as Label3D
	marker.name_label = visual.get_node("NameLabel") as Label3D
	visual.add_child(marker)
	worn[kind] = marker
	_show_statuses(unit_id)


## False when the unit showed no such status.
func remove_status(unit_id: int, kind: StringName) -> bool:
	var worn: Dictionary = _statuses.get(unit_id, {})
	if not worn.has(kind):
		return false
	var marker: Node = worn[kind]
	marker.get_parent().remove_child(marker)
	marker.queue_free()
	worn.erase(kind)
	_show_statuses(unit_id)
	return true


func clear_statuses(unit_id: int) -> void:
	for kind: StringName in (_statuses.get(unit_id, {}) as Dictionary).keys():
		remove_status(unit_id, kind)


## A buff or debuff ran out.
func play_status_end() -> void:
	_play_sound(SOUND_STATUS_ENDS)


## The turn of a unit starts.
func play_turn_start(unit_id: int) -> void:
	_play_sound(SOUND_TURN_PLAYER if state.stacks[unit_id].side == Ids.SIDE_HERO else SOUND_TURN_ENEMY)


## A special trait does something of its own, such as healing.
func play_trait(special: TraitData) -> void:
	_play_sound(TRAIT_SOUNDS.get(special.effect, &""))


## The block of a defending unit, where its pack has one, and its sound.
func play_defend(unit_id: int) -> void:
	_play_sound(SOUND_DEFEND)
	if unit_nodes.has(unit_id) and get_model(unit_id).has_clip(UnitLook.CLIP_DEFEND):
		get_model(unit_id).play(UnitLook.CLIP_DEFEND)


## Lines up the icons over the unit, and lets it idle faster when hastened or slower when slowed.
func _show_statuses(unit_id: int) -> void:
	var markers: Array = (_statuses.get(unit_id, {}) as Dictionary).values()
	var rate := 1.0
	for i in markers.size():
		var marker: StatusMarker = markers[i]
		marker.set_icon_slot(i, markers.size())
		if marker.style == StatusMarker.Style.WIND:
			rate *= HASTE_IDLE_RATE
		elif marker.style == StatusMarker.Style.FROST:
			rate *= SLOW_IDLE_RATE
	var model := get_model(unit_id)
	if model.idle_rate != rate:
		model.idle_rate = rate
		if model.current == UnitLook.CLIP_IDLE:
			model.play(UnitLook.CLIP_IDLE)


static func shots_text(shots_left: int) -> String:
	return "%s%d" % [Glyph.SHOTS, shots_left]


func _show_names() -> void:
	for unit_id: int in unit_nodes:
		var shown := (not compact_labels or named.has(unit_id)) and not _moves.has(unit_id)
		(unit_nodes[unit_id].get_node("Visual/NameLabel") as Label3D).visible = shown
		var shots := unit_nodes[unit_id].get_node_or_null("Visual/Shots") as Label3D
		if shots != null:
			shots.visible = shown


## Lifts health bars (and the names over them) so that none covers another label on screen. Units in front keep
## their place; the badges with the counts never move. Call after the camera or the units have moved.
func declutter_labels(camera: Camera3D) -> void:
	if not compact_labels:
		return
	var screen_height := camera.get_viewport().get_visible_rect().size.y
	var focal := screen_height * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var taken: Array[Rect2] = []
	var entries: Array = []
	for unit_id: int in unit_nodes:
		var node := unit_nodes[unit_id]
		if not node.visible:
			continue
		var badge := node.get_node_or_null("Visual/Badge") as Label3D
		if badge != null:
			taken.append(_label_rect(camera, badge, focal, 0.0))
		var hp := node.get_node("Visual/HP") as HealthBar
		entries.append([unit_id, hp, _label_rect(camera, hp, focal, 0.0, HealthBar.SIZE)])
	# Named units first, then the ones nearest the bottom of the screen.
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if named.has(a[0]) != named.has(b[0]):
			return named.has(a[0])
		return (a[2] as Rect2).end.y > (b[2] as Rect2).end.y)
	for entry: Array in entries:
		var hp: HealthBar = entry[1]
		var rect: Rect2 = entry[2]
		var name_label := hp.get_parent().get_node("NameLabel") as Label3D
		if named.has(entry[0]):
			var name_rect := _label_rect(camera, name_label, focal, NAME_LIFT)
			rect = rect.merge(Rect2(name_rect.position, Vector2(name_rect.size.x, 1.0)))
		var start := rect.position.y
		var moved := true
		while moved:
			moved = false
			for other in taken:
				if rect.intersects(other):
					rect.position.y = other.position.y - rect.size.y - LABEL_GAP
					moved = true
		taken.append(rect)
		var scale_at := _label_scale(camera, hp, focal)
		var lift := (start - rect.position.y) / scale_at if scale_at > 0.0 else 0.0
		hp.lift(lift)
		name_label.offset = Vector2(0.0, lift + NAME_LIFT)


## Screen pixels per label pixel.
func _label_scale(camera: Camera3D, label: Label3D, focal: float) -> float:
	var depth := -(camera.global_transform.affine_inverse() * label.global_position).z
	return label.pixel_size * focal / depth if depth > 0.0 else 0.0


## The screen rectangle of a billboard label drawn `lift` label pixels above its position. `least`: its size, for one without a text.
func _label_rect(camera: Camera3D, label: Label3D, focal: float, lift: float, least := Vector2.ZERO) -> Rect2:
	var scale_at := _label_scale(camera, label, focal)
	var text_size := ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.font_size).max(least) * scale_at
	var centre := camera.unproject_position(label.global_position) - Vector2(0.0, lift * scale_at)
	return Rect2(centre - text_size * 0.5, text_size)


## Overlays while a card or ability is aimed: the units that may be picked, the tiles of an area (`centre`,
## `area_size`; none when centre is off the grid) and the units it would hit. Replaces earlier overlays.
func show_aim(valid: Array[int], hit: Array[int], centre := BattleCards.NO_TILE, area_size := 0) -> void:
	clear_highlights()
	for unit_id in valid:
		if not hit.has(unit_id):
			_add_unit_highlight("Valid_%d" % unit_id, state.stacks[unit_id], VALID_COLOR)
	if centre != BattleCards.NO_TILE:
		_add_tiles("Area", BattleCards.area_tiles(state, centre, area_size), AREA_COLOR, 0.02)
	for unit_id in hit:
		_add_unit_highlight("Hit_%d" % unit_id, state.stacks[unit_id], HIT_COLOR)


func _add_unit_highlight(node_name: String, stack: StackState, color: Color) -> void:
	_add_footprint(node_name, stack.anchor, stack.type.size, 0.96, color, 0.04)


# --- Looks ----------------------------------------------------------------------------------

## True while a unit walks. BattlePlayback.is_playing() covers every step.
func is_animating() -> bool:
	return not _moves.is_empty()


## The model of a unit on the field.
func get_model(unit_id: int) -> ModelLibrary.UnitModel:
	return unit_nodes[unit_id].get_node("Visual/Body/Unit") as ModelLibrary.UnitModel


## The way a model faces at rest: towards the other army.
func home_yaw(unit_id: int) -> float:
	return PI * 0.5 if state.stacks[unit_id].side == Ids.SIDE_HERO else -PI * 0.5


## Takes a unit's look along a path of anchors (start first, as in the moved event). The node is already on the last
## anchor (place_unit); its Visual starts at the first. Walkers go tile by tile and turn into each bend, their
## steps as fast as the ground passes; flyers lift off, fly straight over whatever is in the way and land.
func play_walk(unit_id: int, path: Array) -> Tween:
	var node: Node3D = unit_nodes.get(unit_id)
	if node == null or path.size() < 2:
		return null
	_stop_walk(unit_id)
	var visual := node.get_node("Visual") as Node3D
	var type := state.stacks[unit_id].type
	var goal := footprint_center(path[path.size() - 1], type.size)
	visual.position = footprint_center(path[0], type.size) - goal
	var tween := visual.create_tween()
	_moves[unit_id] = tween
	if type.has_trait(Ids.TRAIT_FLYING):
		_fly(unit_id, tween, path)
	else:
		var seconds := _seconds_per_tile(unit_id)
		var yaw := get_model(unit_id).rotation.y
		for i in range(1, path.size()):
			var from := footprint_center(path[i - 1], type.size)
			var to := footprint_center(path[i], type.size)
			var next := _yaw_towards(from, to)
			tween.tween_property(visual, "position", to - goal, seconds)
			tween.parallel().tween_method(_set_yaw.bind(unit_id, yaw, next), 0.0, 1.0, minf(TURN_SECONDS, seconds))
			yaw = next
			tween.tween_callback(_play_sound.bind(_step_sound(unit_id)))
		get_model(unit_id).play(UnitLook.CLIP_WALK, _walk_rate(unit_id, seconds))
	_show_names()
	tween.finished.connect(_on_walk_finished.bind(unit_id, tween))
	return tween


func _fly(unit_id: int, tween: Tween, path: Array) -> void:
	var visual := unit_nodes[unit_id].get_node("Visual") as Node3D
	var body := visual.get_node("Body") as Node3D
	var size := state.stacks[unit_id].type.size
	var from := footprint_center(path[0], size)
	var to := footprint_center(path[path.size() - 1], size)
	var start := visual.position
	var ground := _body_height(unit_id)
	var tiles := from.distance_to(to) / TILE
	var yaw := get_model(unit_id).rotation.y
	var seconds := FLY_BASE_SECONDS + FLY_TILE_SECONDS * tiles
	get_model(unit_id).play(UnitLook.CLIP_WALK)
	tween.tween_method(func(t: float) -> void:
		visual.position = start.lerp(Vector3.ZERO, smoothstep(0.0, 1.0, t))
		body.position.y = ground + sin(t * PI) * FLY_HEIGHT, 0.0, 1.0, seconds)
	tween.parallel().tween_method(_set_yaw.bind(unit_id, yaw, _yaw_towards(from, to)), 0.0, 1.0, TURN_SECONDS)
	# A beat to lift off and one half way.
	_play_sound(_step_sound(unit_id))
	tween.parallel().tween_callback(_play_sound.bind(_step_sound(unit_id))).set_delay(seconds * 0.5)


## How long a walker takes per tile: what its walk clip needs at `walk_clip_rate`, kept within the walk's limits.
func _seconds_per_tile(unit_id: int) -> float:
	var pace := _ground_speed(unit_id) * timing.walk_clip_rate
	var wanted := TILE / pace if pace > 0.0 else timing.walk_max_per_tile
	return clampf(wanted, timing.get_length(BattleTiming.WALK), timing.walk_max_per_tile)


## The playback speed at which the walk clip's feet keep up with the ground, up to walk_max_clip_rate.
func _walk_rate(unit_id: int, seconds_per_tile: float) -> float:
	var speed := _ground_speed(unit_id)
	return minf(TILE / seconds_per_tile / speed, timing.walk_max_clip_rate) if speed > 0.0 else 1.0


## World units per second the unit's walk clip covers at speed 1; 0 when its look does not say.
func _ground_speed(unit_id: int) -> float:
	var type := state.stacks[unit_id].type
	var look := Visuals.shared().units.get_by_id(type.id) as UnitLook
	return look.walk_metres_per_second * model_scale(type.size) if look != null else 0.0


## The attack clip and a lean towards the target (M18-T6). The tween ends when the blow lands, and what it looks like
## appears there; the rest of the swing and the way back hold nothing up.
func play_strike(unit_id: int, target_id: int, seconds: float) -> Tween:
	if not unit_nodes.has(unit_id) or not unit_nodes.has(target_id):
		return null
	var attack := UnitVisual.of(state.stacks[unit_id].type)
	var model := get_model(unit_id)
	var clip := attack.melee_clip(model)
	var length := model.clip_length(clip)
	var rate := maxf(1.0, attack.strike_at(clip) * length / timing.contact_max)
	var contact := maxf(attack.strike_at(clip) * length / rate, seconds)
	var tween := _new_pose(unit_id)
	var body := unit_nodes[unit_id].get_node("Visual/Body") as Node3D
	var rest := body.position
	var direction := unit_nodes[unit_id].position.direction_to(unit_nodes[target_id].position)
	var lunge := LUNGE * (CLIP_LUNGE if model.has_clip(clip) and attack.type.kind != Ids.UNIT_KIND_COMMANDER else 1.0)
	_turn(unit_id, _yaw_towards(unit_nodes[unit_id].position, unit_nodes[target_id].position))
	model.play(clip, rate)
	_play_attack_sounds(attack, true)
	tween.tween_property(body, "position", rest + direction * lunge, contact) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.finished.connect(func() -> void:
		_land(attack, unit_id, target_id)
		var back := body.create_tween()
		back.tween_property(body, "position", rest, timing.recover)
		_poses[unit_id] = back
		_turn(unit_id, home_yaw(unit_id), maxf(length / rate - contact, timing.recover)))
	return tween


## What a melee blow looks like where it lands.
func _land(attack: UnitVisual, unit_id: int, target_id: int) -> void:
	var at := _chest(target_id)
	for i in attack.strikes():
		_spawn_effect(attack.melee_effect(), at, 1.0, DOUBLE_STRIKE_GAP * i, i % 2 == 1, true)
	if attack.type.has_trait(Ids.TRAIT_MULTI_STRIKE):
		_spawn_effect(UnitVisual.SWEEP_EFFECT, unit_nodes[unit_id].position + Vector3(0.0, 0.3, 0.0), 1.0, 0.0,
			false, true)


## Draws, lets go and flies (M18-T6): an arrow on its curve, a fire ball or a bolt. The tween ends when it lands.
func play_shot(from_id: int, to_id: int, seconds: float) -> Tween:
	if not unit_nodes.has(from_id) or not unit_nodes.has(to_id):
		return null
	var attack := UnitVisual.of(state.stacks[from_id].type)
	var model := get_model(from_id)
	var look := attack.projectile()
	var node := PROJECTILE_SCENE.instantiate() as Projectile
	node.name = "Projectile_%d_%d" % [from_id, _effects_root.get_child_count()]
	node.setup(look, _chest(from_id), _chest(to_id))
	_effects_root.add_child(node)
	_projectiles.append(node)
	_turn(from_id, _yaw_towards(node.from, node.to))
	var tween := _new_pose(from_id)
	_play_attack_sounds(attack, false)
	_play_sound(look.draw_sound if look != null else &"")
	if model.has_clip(UnitLook.CLIP_ATTACK_DRAW):
		var draw_length := model.clip_length(UnitLook.CLIP_ATTACK_DRAW)
		var draw := minf(draw_length, timing.draw_max)
		model.play(UnitLook.CLIP_ATTACK_DRAW, draw_length / draw)
		tween.tween_interval(draw)
	var release := attack.strike_at(UnitLook.CLIP_ATTACK) * model.clip_length(UnitLook.CLIP_ATTACK)
	var rate := maxf(1.0, release / timing.contact_max)
	tween.tween_callback(model.play.bind(UnitLook.CLIP_ATTACK, rate))
	tween.tween_interval(release / rate)
	tween.tween_callback(node.launch)
	tween.tween_callback(_play_sound.bind(look.launch_sound if look != null else &""))
	tween.tween_method(node.place, 0.0, 1.0, node.flight_seconds(seconds * 0.5, timing.flight_max))
	tween.finished.connect(func() -> void:
		if look != null:
			_spawn_effect(look.burst, node.to, 1.0)
			_play_sound(look.land_sound)
		_projectiles.erase(node)
		node.queue_free()
		_turn(from_id, home_yaw(from_id), timing.recover))
	return tween


## `sounds`: the effect is a blow and is heard as it appears.
func _spawn_effect(path: String, at: Vector3, size := 1.0, delay := 0.0, mirrored := false, sounds := false) -> void:
	if path == "":
		return
	if delay > 0.0:
		var wait := _effects_root.create_tween()
		wait.tween_interval(delay)
		wait.tween_callback(_spawn_effect.bind(path, at, size, 0.0, mirrored, sounds))
		return
	var effect := (load(path) as PackedScene).instantiate() as HitEffect
	effect.mirrored = mirrored
	effect.position = at
	effect.scale = Vector3.ONE * size
	_effects_root.add_child(effect)
	if sounds:
		_play_sound(effect.sound)


## The swing of a melee attack, and the cry of a unit that has one.
func _play_attack_sounds(attack: UnitVisual, melee: bool) -> void:
	if attack.look == null:
		return
	if melee:
		_play_sound(attack.look.attack_sound)
	_play_sound(attack.look.attack_voice)


## An empty id is a look without that sound.
func _play_sound(id: StringName) -> void:
	if id != &"":
		Audio.play(id)


## The look of a unit, null when it has no file in data/visuals.
func _unit_look(unit_id: int) -> UnitLook:
	return Visuals.shared().units.get_by_id(state.stacks[unit_id].type.id) as UnitLook


func _step_sound(unit_id: int) -> StringName:
	var look := _unit_look(unit_id)
	return look.step_sound if look != null else &""


func play_counter() -> void:
	_play_sound(SOUND_COUNTER)


func play_hit(unit_id: int) -> Tween:
	var look := _unit_look(unit_id) if unit_nodes.has(unit_id) else null
	if look != null:
		_play_sound(look.hurt_sound)
	return _play_clip(unit_id, UnitLook.CLIP_HIT, BattleTiming.HIT)


func play_heal(unit_id: int, seconds: float) -> Tween:
	return _play_scale(unit_id, HEAL_SCALE, seconds)


## A creature count lost (negative) or brought back, over the unit; its badge pops. Losses are red, with a skull,
## and take the place of the number of the damage once it has faded. A hero or commander has no count to lose: its fall
## is enough.
func show_creatures(unit_id: int, change: int, are_new := false) -> void:
	if change > 0:
		show_floating_text(unit_id, ("+%d new" if are_new else "+%d back") % change, HEAL_COLOR, CREATURES_LIFT)
		_pop_badge(unit_id)
	elif state.stacks[unit_id].type.kind == Ids.UNIT_KIND_CREATURE:
		var number: Tween = _float_tweens.get(unit_id)
		var delay := timing.float_text - number.get_total_elapsed_time() if number != null and number.is_valid() else 0.0
		var label := show_floating_text(unit_id, str(change), LOST_COLOR, 0.0, timing.float_lost, delay)
		_add_skull(label, timing.float_lost, delay)
		_redden_badge(unit_id, delay)


## A skull left of a floating number. It is part of the number: it rises and fades with it.
func _add_skull(label: Label3D, seconds: float, delay: float) -> void:
	var theme := ThemeDB.get_project_theme()
	var font := theme.default_font if theme != null and theme.default_font != null else ThemeDB.fallback_font
	var text_width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
	var skull_width := SKULL[0].length() * SKULL_PIXEL
	var shift := (skull_width + SKULL_GAP) * 0.5
	label.offset.x = shift / label.pixel_size # the skull and the number are centred together
	var at := Vector2(shift - text_width * 0.5 - SKULL_GAP - skull_width * 0.5, 0.0)
	for outline: bool in [true, false]:
		var node := GlowShapes.node(GlowShapes.picture(SKULL, SKULL_PIXEL, at, outline),
			Color.BLACK if outline else LOST_COLOR, true)
		var material := node.material_override as StandardMaterial3D
		material.no_depth_test = true
		material.render_priority = label.outline_render_priority if outline else label.render_priority
		node.layers = WorldFilter.TEXT_LAYER
		label.add_child(node)
		node.create_tween().tween_property(material, "albedo_color:a", 0.0, seconds * (1.0 - FLOAT_HOLD)) \
			.set_delay(delay + seconds * FLOAT_HOLD)


# --- Spells ---------------------------------------------------------------------------------

## A card or ability (M18-T3): the caster plays its cast animation, then the spell leaves as `look` says. `targets`
## may still be empty now; it is read when the spell leaves. The tween ends when the spell has arrived.
func play_spell(caster_id: int, look: SpellLook, targets: Array[int], target_id: int, target_tile: Vector2i,
		area_size: int, seconds: float) -> Tween:
	if not unit_nodes.has(caster_id):
		return null
	_play_sound(SOUND_CAST_PLAYER if state.stacks[caster_id].side == Ids.SIDE_HERO else SOUND_CAST_ENEMY)
	if look == null:
		return _play_scale(caster_id, CAST_SCALE, seconds)
	var tween := _new_pose(caster_id)
	var model := get_model(caster_id)
	var clip := UnitLook.CLIP_CAST if model.has_clip(UnitLook.CLIP_CAST) else UnitLook.CLIP_ATTACK
	if model.has_clip(clip):
		model.play(clip, maxf(1.0, model.clip_length(clip) / CAST_CLIP_SECONDS))
	else:
		var body := unit_nodes[caster_id].get_node("Visual/Body") as Node3D
		tween.tween_property(body, "scale", CAST_SCALE, CAST_WINDUP * 0.6)
		tween.tween_property(body, "scale", Vector3.ONE, CAST_WINDUP * 0.4)
	var aim := Vector3.INF
	if target_tile != BattleCards.NO_TILE:
		aim = tile_to_world(target_tile)
	elif target_id != NO_UNIT and target_id != caster_id and unit_nodes.has(target_id):
		aim = unit_nodes[target_id].position
	if aim != Vector3.INF:
		_turn(caster_id, _yaw_towards(unit_nodes[caster_id].position, aim))
	_spawn_spell_effect("res://src/scenes/combat/effects/spell_flash.tscn", _chest(caster_id), look.color, 0.6)
	var wait := timing.flight_max
	if look.delivery == SpellLook.DELIVERY_TARGET or look.delivery == SpellLook.DELIVERY_CASTER:
		wait = 0.25
	if tween.is_valid() and model.has_clip(clip):
		tween.tween_interval(CAST_WINDUP)
	else:
		tween.tween_interval(0.0)
	tween.tween_callback(_deliver.bind(caster_id, look, targets, target_id, target_tile, area_size))
	tween.tween_interval(wait + CHAIN_GAP * 2.0)
	tween.finished.connect(func() -> void: _turn(caster_id, home_yaw(caster_id)))
	return tween


## Sends the spell on its way. Everything it spawns frees itself.
func _deliver(caster_id: int, look: SpellLook, targets: Array[int], target_id: int, target_tile: Vector2i,
		area_size: int) -> void:
	var hit: Array[int] = targets.duplicate()
	if hit.is_empty() and unit_nodes.has(target_id):
		hit = [target_id]
	var shot := Visuals.shared().projectiles.get_by_id(look.projectile) as ProjectileLook
	var from := _chest(caster_id)
	var land_sound := look.get_land_sound(shot)
	_play_sound(look.get_launch_sound(shot))
	match look.delivery:
		SpellLook.DELIVERY_CASTER:
			_spawn_spell_effect(look.effect, from, look.color, SPELL_EFFECT_SCALE)
			_play_sound(land_sound)
		SpellLook.DELIVERY_TARGET:
			for id in hit:
				_spawn_spell_effect(look.effect, _chest(id), look.color,
					maxf(1.0, state.stacks[id].type.size * SPELL_SIZE_PER_TILE))
			_play_sound(land_sound)
		SpellLook.DELIVERY_PROJECTILE:
			for id in hit:
				_spell_shot(shot, look, from, _chest(id), land_sound)
				land_sound = &"" # only the first one lands with a sound
		SpellLook.DELIVERY_CHAIN:
			var last := from
			for i in hit.size():
				_spell_shot(shot, look, last, _chest(hit[i]), land_sound, CHAIN_GAP * i)
				last = _chest(hit[i])
		SpellLook.DELIVERY_SKY:
			for id in hit:
				var count := 1 if shot != null and shot.metres_per_second == 0.0 else ARROWS_PER_UNIT
				for i in count:
					var spread := Vector3.ZERO if count == 1 \
						else Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count) * 0.45
					_spell_shot(shot, look, _chest(id) + spread + SKY, _chest(id) + spread, land_sound, 0.05 * i,
						FALL_SECONDS)
					land_sound = &""
		SpellLook.DELIVERY_AREA, SpellLook.DELIVERY_CONE:
			var tiles := BattleCards.area_tiles(state, target_tile, area_size)
			for i in tiles.size():
				var at := tile_to_world(tiles[i]) + Vector3(0.0, 0.4, 0.0)
				if look.delivery == SpellLook.DELIVERY_CONE:
					_spell_shot(shot, look, from, at, land_sound, 0.015 * i)
				else:
					_spell_shot(shot, look, at + SKY, at, land_sound, 0.04 * ((i * 4) % tiles.size()),
						FALL_SECONDS)
				land_sound = &""


## One thing of a spell on its way: what the projectile bursts into (else the spell's effect) appears where it lands.
func _spell_shot(shot: ProjectileLook, look: SpellLook, from: Vector3, to: Vector3, land_sound: StringName,
		delay := 0.0, seconds := 0.0) -> void:
	var node := PROJECTILE_SCENE.instantiate() as Projectile
	node.name = "Projectile_spell_%d" % _effects_root.get_child_count()
	node.setup(shot, from, to)
	_effects_root.add_child(node)
	_projectiles.append(node)
	var time := node.flight_seconds(0.2, timing.flight_max)
	if seconds > 0.0 and (shot == null or shot.metres_per_second > 0.0):
		time = seconds
	var tween := node.create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(node.launch)
	tween.tween_method(node.place, 0.0, 1.0, time)
	tween.finished.connect(func() -> void:
		if shot != null and shot.burst != "":
			_spawn_effect(shot.burst, to)
		else:
			_spawn_spell_effect(look.effect, to, look.color)
		_play_sound(land_sound)
		_projectiles.erase(node)
		node.queue_free())


func _spawn_spell_effect(path: String, at: Vector3, color: Color, size := 1.0) -> void:
	if path == "":
		return
	var effect := (load(path) as PackedScene).instantiate() as HitEffect
	if effect.style >= HitEffect.Style.RISE:
		effect.color = color
	effect.position = at
	effect.scale = Vector3.ONE * size
	_effects_root.add_child(effect)


## The old stack flashes and shakes in a puff of dust, and the new half leaps out of it onto its own place.
## Their counts appear when it lands, each popping once.
func play_split(unit_id: int, new_id: int, seconds: float) -> Tween:
	if not _shown.has(unit_id) or not _shown.has(new_id):
		return null
	_stop_walk(new_id)
	var size := state.stacks[new_id].type.size
	var visual := unit_nodes[new_id].get_node("Visual") as Node3D
	var body := visual.get_node("Body") as Node3D
	var start := footprint_center(_shown[unit_id].anchor, size) - footprint_center(_shown[new_id].anchor, size)
	var ground := _body_height(new_id)
	for half in [unit_id, new_id]:
		_show_badge(half, false)
	_flash(unit_id, true)
	_play_sound(SOUND_SPLIT)
	_puff(unit_nodes[unit_id].position, seconds)
	var old_body := unit_nodes[unit_id].get_node("Visual/Body") as Node3D
	var shake := _new_pose(unit_id)
	for side: float in [1.0, -1.0, 1.0, -1.0]:
		shake.tween_property(old_body, "position:x", 0.12 * side, seconds * 0.1)
	shake.tween_property(old_body, "position:x", 0.0, seconds * 0.1)
	shake.tween_callback(_flash.bind(unit_id, false))
	visual.position = start
	var leap := visual.create_tween()
	_moves[new_id] = leap
	leap.tween_method(func(t: float) -> void:
		visual.position = start.lerp(Vector3.ZERO, t)
		body.position.y = ground + sin(t * PI) * LEAP_HEIGHT, 0.0, 1.0, seconds)
	_show_names()
	leap.finished.connect(func() -> void:
		_on_walk_finished(new_id, leap)
		for half: int in [unit_id, new_id]:
			_pop_badge(half))
	return leap


## Falls over (the clip of its look, or a move by code). The unit is still in sight afterwards: see remove_fallen().
func play_death(unit_id: int) -> Tween:
	var look := _unit_look(unit_id) if unit_nodes.has(unit_id) else null
	if look != null:
		_play_sound(look.death_sound)
	return _play_clip(unit_id, UnitLook.CLIP_DEATH, BattleTiming.DEATH)


## Stops whatever a unit is playing and stands it on its place, facing the other army. Does nothing for an
## unknown unit.
func settle(unit_id: int) -> void:
	if not unit_nodes.has(unit_id):
		return
	_stop_walk(unit_id)
	(unit_nodes[unit_id].get_node("Visual") as Node3D).position = Vector3.ZERO
	_new_pose(unit_id).kill()
	_poses.erase(unit_id)
	if _turns.has(unit_id):
		_turns[unit_id].kill()
		_turns.erase(unit_id)
	get_model(unit_id).rotation.y = home_yaw(unit_id)
	get_model(unit_id).play(UnitLook.CLIP_IDLE)
	_flash(unit_id, false)
	_show_badge(unit_id, true)


func clear_projectiles() -> void:
	for node in _projectiles:
		node.queue_free()
	_projectiles.clear()


## Plays a clip of the model once, fitted into its step. The tween ends when the clip does.
func _play_clip(unit_id: int, clip: StringName, kind: StringName) -> Tween:
	if not unit_nodes.has(unit_id):
		return null
	var model := get_model(unit_id)
	var length := model.clip_length(clip)
	var seconds := minf(length, timing.get_limit(kind) * CLIP_SHARE_OF_LIMIT)
	model.play(clip, length / seconds if seconds > 0.0 else 1.0)
	var tween := model.create_tween()
	tween.tween_interval(seconds)
	return tween


static func _yaw_towards(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z) # models face +z


func _set_yaw(weight: float, unit_id: int, from: float, to: float) -> void:
	get_model(unit_id).rotation.y = lerp_angle(from, to, weight)


func _turn(unit_id: int, yaw: float, delay := 0.0) -> void:
	if _turns.has(unit_id):
		_turns[unit_id].kill()
	var model := get_model(unit_id)
	_turns[unit_id] = model.create_tween()
	_turns[unit_id].tween_method(_set_yaw.bind(unit_id, model.rotation.y, yaw), 0.0, 1.0, TURN_SECONDS) \
		.set_delay(delay)


func _flash(unit_id: int, on: bool) -> void:
	var material: StandardMaterial3D = _flat_material(FLASH_COLOR) if on else null
	for mesh in get_model(unit_id).find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).layers != WorldFilter.SILHOUETTE_LAYER:
			(mesh as MeshInstance3D).material_overlay = material


func _puff(at: Vector3, seconds: float) -> void:
	for i in 6:
		var puff := GlowShapes.square(0.7, Palette.shared().magic_physical)
		_effects_root.add_child(puff)
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0)
		puff.position = at + direction * 0.4 + Vector3(0.0, 0.4, 0.0)
		var tween := puff.create_tween().set_parallel(true)
		tween.tween_property(puff, "position", puff.position + direction * 0.8 + Vector3(0.0, 0.5, 0.0), seconds)
		tween.tween_property(puff, "scale", Vector3.ONE * 0.01, seconds).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(puff.queue_free)


func _show_badge(unit_id: int, shown: bool) -> void:
	var badge := unit_nodes[unit_id].get_node_or_null("Visual/Badge") as Label3D
	if badge != null:
		badge.visible = shown
		badge.pixel_size = 0.01


func _pop_badge(unit_id: int) -> void:
	_show_badge(unit_id, true)
	var badge := unit_nodes[unit_id].get_node_or_null("Visual/Badge") as Label3D
	if badge != null:
		badge.pixel_size = POP_PIXEL_SIZE
		badge.create_tween().tween_property(badge, "pixel_size", 0.01, 0.25)


## The count of a stack turns red after `delay` seconds, and settles.
func _redden_badge(unit_id: int, delay: float) -> void:
	_show_badge(unit_id, true)
	var badge := unit_nodes[unit_id].get_node_or_null("Visual/Badge") as Label3D
	if badge != null:
		badge.create_tween().tween_property(badge, "modulate", BADGE_COLOR, LOST_BADGE_SECONDS).from(LOST_COLOR) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay)


## Changes the body's shape and back.
func _play_scale(unit_id: int, shape: Vector3, seconds: float) -> Tween:
	if not unit_nodes.has(unit_id):
		return null
	var body := unit_nodes[unit_id].get_node("Visual/Body") as Node3D
	var tween := _new_pose(unit_id)
	tween.tween_property(body, "scale", shape, seconds * 0.35).set_ease(Tween.EASE_OUT)
	tween.tween_property(body, "scale", Vector3.ONE, seconds * 0.65).set_ease(Tween.EASE_IN)
	return tween


## A tween for a unit's body, which starts from its upright pose.
func _new_pose(unit_id: int) -> Tween:
	if _poses.has(unit_id):
		_poses[unit_id].kill()
	var body := unit_nodes[unit_id].get_node("Visual/Body") as Node3D
	body.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, _body_height(unit_id), 0.0))
	_poses[unit_id] = body.create_tween()
	return _poses[unit_id]


## Where "Body" rests above the ground: the middle of the unit.
func _body_height(unit_id: int) -> float:
	return capsule_diameter(state.stacks[unit_id].type.size) * CAPSULE_ASPECT * 0.5


func _chest(unit_id: int) -> Vector3:
	return unit_nodes[unit_id].position \
		+ Vector3(0.0, capsule_diameter(state.stacks[unit_id].type.size) * CAPSULE_ASPECT * 0.65, 0.0)


## Overlays for a turn: a plate under the active unit, one over all tiles in `reachable`, one under each
## attackable footprint, and the hovered move (a marker per step plus the footprint it would end on).
## Replaces earlier overlays. `active` may be null.
func show_highlights(active: StackState, reachable: Array[Vector2i], attackable: Array[StackState],
		path: Array[Vector2i] = []) -> void:
	clear_highlights()
	if active != null:
		_add_footprint("Active", active.anchor, active.type.size, 0.96, ACTIVE_COLOR, 0.004)
	_add_tiles("Reach", reachable, REACHABLE_COLOR)
	for target in attackable:
		_add_footprint("Target_%d" % target.unit_id, target.anchor, target.type.size, 0.96, ATTACKABLE_COLOR, 0.004)
	if active != null and path.size() > 1:
		var size := active.type.size
		_add_footprint("Preview", path[path.size() - 1], size, 0.94, PREVIEW_COLOR, 0.01)
		for i in range(1, path.size()):
			_add_highlight("Path_%d" % i, HexMesh.footprint(1, TILE, 0.3), footprint_center(path[i], size), PATH_COLOR, 0.02)


## Overlays while the mouse is on an enemy that `active` might attack: every tile within its range, green when `target`
## is in range and red when it is not. Replaces earlier overlays.
func show_attack_range(active: StackState, target: StackState) -> void:
	clear_highlights()
	var in_range := Damage.can_attack_at(active, state.get_distance(active, target))
	var color := IN_RANGE_COLOR if in_range else OUT_OF_RANGE_COLOR
	_add_footprint("Active", active.anchor, active.type.size, 0.96, ACTIVE_COLOR, 0.004)
	_add_tiles("Range", state.grid.tiles_around(active.anchor, active.type.size, active.get_reach()), color)
	_add_footprint("Target_%d" % target.unit_id, target.anchor, target.type.size, 0.96, Color(color, 0.75), 0.01)


func clear_highlights() -> void:
	if _highlights_root == null:
		return
	for child in _highlights_root.get_children():
		child.free()


## The lift for a number just above where the unit's last one is by now.
func lift_above_last(unit_id: int) -> float:
	var last: Tween = _float_tweens.get(unit_id)
	var risen := FLOAT_RISE
	if last != null and last.is_valid():
		risen *= minf(last.get_total_elapsed_time() / timing.float_text, 1.0)
	return _float_lifts.get(unit_id, 0.0) + risen + FLOAT_STEP


## Shows a number rising and fading above a unit, then frees it. It stays hidden for `delay` seconds first.
func show_floating_text(unit_id: int, text: String, color: Color, lift := 0.0, seconds := timing.float_text,
		delay := 0.0) -> Label3D:
	var stack: StackState = state.stacks[unit_id]
	var label := _label("Float_%d_%d" % [unit_id, _effects_root.get_child_count()], text, FLOAT_FONT_SIZE, color)
	label.outline_size = FLOAT_OUTLINE
	_effects_root.add_child(label)
	var height := capsule_diameter(stack.type.size) * CAPSULE_ASPECT + FLOAT_START + lift
	var start := unit_nodes[unit_id].position + Vector3(0.0, height, 0.0)
	label.position = start
	if delay > 0.0:
		label.hide()
		label.create_tween().tween_callback(label.show).set_delay(delay)
	var tween := label.create_tween().set_parallel(true)
	if delay <= 0.0:
		_float_tweens[unit_id] = tween
		_float_lifts[unit_id] = lift
	tween.tween_property(label, "position", start + Vector3(0.0, FLOAT_RISE, 0.0), seconds).set_delay(delay)
	for part: String in ["modulate:a", "outline_modulate:a"]:
		tween.tween_property(label, part, 0.0, seconds * (1.0 - FLOAT_HOLD)).set_delay(delay + seconds * FLOAT_HOLD)
	tween.chain().tween_callback(label.queue_free)
	return label


## The living unit whose capsule a ray passes closest to (within PICK_MARGIN radii), nearest to the ray
## origin first; NO_UNIT when the ray passes none.
func unit_at_ray(origin: Vector3, direction: Vector3) -> int:
	var best := NO_UNIT
	var best_along := INF
	var ray_end := origin + direction.normalized() * 1000.0
	for unit_id: int in unit_nodes:
		var node := unit_nodes[unit_id]
		if not node.visible:
			continue
		var diameter := capsule_diameter(state.stacks[unit_id].type.size)
		var radius := diameter * 0.5
		var base := node.position + (node.get_node("Visual") as Node3D).position
		var closest := Geometry3D.get_closest_points_between_segments(origin, ray_end,
			base + Vector3(0.0, radius, 0.0), base + Vector3(0.0, diameter * CAPSULE_ASPECT - radius, 0.0))
		if closest[0].distance_to(closest[1]) > radius * PICK_MARGIN:
			continue
		var along := origin.distance_to(closest[0])
		if along < best_along:
			best_along = along
			best = unit_id
	return best


func _add_root(root_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	add_child(root)
	return root


func _add_footprint(node_name: String, anchor: Vector2i, size: int, fill: float, color: Color, lift: float) -> void:
	_add_highlight(node_name, HexMesh.footprint(size, TILE, fill), footprint_center(anchor, size), color, lift)


## One mark over all of these tiles.
func _add_tiles(node_name: String, tiles: Array[Vector2i], color: Color, lift := 0.0) -> void:
	if tiles.is_empty():
		return
	var centres := PackedVector2Array()
	for tile in tiles:
		centres.append(Hex.center(tile) * TILE)
	_add_highlight(node_name, HexMesh.tiles(centres, TILE), Vector3.ZERO, color, lift)


func _add_highlight(node_name: String, mesh: Mesh, at: Vector3, color: Color, lift := 0.0) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	if not _highlight_materials.has(color):
		_highlight_materials[color] = _flat_material(color)
	node.material_override = _highlight_materials[color]
	node.position = at + Vector3(0.0, HIGHLIGHT_HEIGHT + lift, 0.0)
	WorldFilter.draw_over(node)
	_highlights_root.add_child(node)


func _on_walk_finished(unit_id: int, tween: Tween) -> void:
	if _moves.get(unit_id) == tween:
		_stop_walk(unit_id)


func _stop_walk(unit_id: int) -> void:
	if not _moves.has(unit_id):
		return
	_moves[unit_id].kill()
	_moves.erase(unit_id)
	var body := unit_nodes[unit_id].get_node("Visual/Body") as Node3D
	body.position.y = _body_height(unit_id)
	get_model(unit_id).play(UnitLook.CLIP_IDLE)
	_turn(unit_id, home_yaw(unit_id))
	_show_badge(unit_id, true)
	_show_names()
	if _moves.is_empty():
		animations_finished.emit()


## The ground, scenery and obstacles (M18-T2). Kept while the place and the obstacles stay the same,
## so rebuilding the units (every change in deployment) does not rebuild it.
func _build_arena() -> void:
	var blocked: Array[Vector2i] = []
	for y in state.grid.height:
		for x in state.grid.width:
			if state.grid.is_blocked(Vector2i(x, y)):
				blocked.append(Vector2i(x, y))
	var key := [place, arena_seed, state.grid.width, state.grid.height, blocked]
	if arena != null and key == _arena_key:
		return
	if arena != null:
		remove_child(arena)
		arena.queue_free()
	_arena_key = key
	arena = BattleArena.create(place, state.arena == Ids.ARENA_DUNGEON)
	add_child(arena)
	arena.build(field_size(state.grid), TILE, blocked, arena_seed)
	_add_blocked_over_filter(blocked)


## The rocks on blocked tiles are hard to see under some looks of the filter, so dark tiles are drawn over it.
func _add_blocked_over_filter(blocked: Array[Vector2i]) -> void:
	if blocked.is_empty():
		return
	var centres := PackedVector2Array()
	for tile in blocked:
		centres.append(Hex.center(tile) * TILE)
	var mark := MeshInstance3D.new()
	mark.name = "BlockedOverFilter"
	mark.mesh = HexMesh.tiles(centres, TILE)
	mark.material_override = _flat_material(Color(Palette.shared().blocked, BLOCKED_ALPHA))
	mark.position.y = 0.008
	WorldFilter.draw_over(mark)
	arena.add_child(mark)
	WorldFilter.show_only_with_filter(mark)


func _build_units() -> void:
	var ids := state.stacks.keys()
	ids.sort()
	for unit_id: int in ids:
		_add_unit_node(unit_id)


func _add_unit_node(unit_id: int) -> void:
	var stack: StackState = state.stacks[unit_id]
	var size := stack.type.size
	var diameter := capsule_diameter(size)
	var height := diameter * CAPSULE_ASPECT
	var node := Node3D.new()
	node.name = "Unit_%d" % unit_id
	var visual := Node3D.new()
	visual.name = "Visual"
	node.add_child(visual)
	var color := _unit_color(stack)

	var plate := MeshInstance3D.new()
	plate.name = "Base"
	plate.mesh = HexMesh.footprint(size, TILE, BASE_FILL)
	plate.material_override = _flat_material(Color(color, 0.4))
	plate.position = Vector3(0.0, 0.021, 0.0)
	WorldFilter.draw_over(plate)
	visual.add_child(plate)

	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(0.0, height * 0.5, 0.0)
	visual.add_child(body)
	var model := ModelLibrary.unit(stack.type.id)
	model.scale = Vector3.ONE * model_scale(size)
	model.position = Vector3(0.0, -height * 0.5, 0.0)
	model.rotation.y = PI * 0.5 if stack.side == Ids.SIDE_HERO else -PI * 0.5
	body.add_child(model)

	# Name over the health bar. The name is offset in label pixels, not world height, which the steep camera
	# would squash until the two lines overlap.
	var name_label := _label("NameLabel", stack.type.display_name, LINE_FONT_SIZE, Color.WHITE)
	name_label.position = Vector3(0.0, height * LABEL_RISE.get(size, 1.0) + 0.35, 0.0)
	name_label.offset = Vector2(0.0, NAME_LIFT)
	visual.add_child(name_label)

	var hp := HealthBar.create(Palette.shared().enemy_light if stack.side == Ids.SIDE_ENEMY else Palette.shared().menu_good)
	hp.position = name_label.position
	visual.add_child(hp)

	if stack.type.kind == Ids.UNIT_KIND_CREATURE:
		# Front corner of the footprint on the side facing the other army, so it is not lost behind units.
		var badge := _label("Badge", str(stack.count), BADGE_FONT_SIZE.get(size, 64), BADGE_COLOR)
		badge.outline_size = 24
		badge.outline_modulate = color.darkened(0.65)
		badge.render_priority = 2
		badge.outline_render_priority = 1
		var corner := size * TILE * 0.5 - (0.35 if size > 1 else 0.1)
		badge.position = Vector3(corner if stack.side == Ids.SIDE_HERO else -corner, 0.55 if size > 1 else 0.2, corner)
		visual.add_child(badge)

	if stack.type.is_ranged():
		var shots := _label("Shots", shots_text(stack.shots_left), 32, SHOTS_COLOR)
		shots.position = Vector3(0.0, 0.12, size * TILE * 0.5 - 0.15)
		visual.add_child(shots)

	_units_root.add_child(node)
	unit_nodes[unit_id] = node
	_outlines[unit_id] = WorldFilter.outline_unit(model, stack.side == Ids.SIDE_ENEMY)


func _unit_color(stack: StackState) -> Color:
	if stack.side == Ids.SIDE_ENEMY:
		return ENEMY_COLOR
	match stack.type.kind:
		Ids.UNIT_KIND_COMMANDER:
			return COMMANDER_COLOR
		Ids.UNIT_KIND_CHAMPION:
			return CHAMPION_COLOR
	return PLAYER_COLOR


func _label(node_name: String, text: String, font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = font_size
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = color
	return label


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := _material(color)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = GlowShapes.UNDER_LABELS - 5 # marks on the ground are drawn before spells and hits
	return material
