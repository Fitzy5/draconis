class_name FormationBoard
extends Control
## The deployment zone seen from above, with the army standing in it: the picture of a formation in the tactics panel. The
## enemy is on the right. When `editable`, units are dragged around on it, onto it from the reserve and off it.
## It only draws a Deployment and reports what was dropped where.

## A unit was dropped where it can stand. `key` is the id of a unit (StackState.get_deploy_id), or ArmyTactics.COMMANDER.
signal unit_dropped(key: StringName, anchor: Vector2i)

const TILE := 36.0 ## Pixels: the width of one hex.
const EDGE := 4.0
const PORTRAIT := 32.0 ## Portraits are drawn at 32x32: show them at 32 or 64, never between.
const UNIT_KEY := &"formation_unit" ## In the data of a drag: the key of the unit.
const NO_ANCHOR := BattleState.AUTO_ANCHOR

var deployment: Deployment
var editable := false
var _zone := Grid.new() ## The tiles units may stand on.
var _portraits: Dictionary[StringName, Texture2D] = {} ## Key -> picture, kept here because drawing does not keep it loaded.
var _drop_key: StringName = &"" ## What is dragged over the board now, for the marker under it.
var _drop_anchor := NO_ANCHOR
var _drop_fits := false


func _ready() -> void:
	mouse_exited.connect(_clear_drop)


func show_layout(new_deployment: Deployment, can_edit: bool) -> void:
	deployment = new_deployment
	editable = can_edit
	_zone = Grid.new(deployment.rules.deploy_columns, deployment.rules.get_battle_grid_size(deployment.arena).y)
	custom_minimum_size = Hex.grid_size(_zone.width, _zone.height) * TILE + Vector2.ONE * 2.0 * EDGE
	_portraits.clear()
	for key in _get_units():
		_portraits[key] = Portraits.load_for(_type_of(key).portrait)
	_clear_drop()


func _type_of(key: StringName) -> UnitTypeData:
	return deployment.commander.type if key == ArmyTactics.COMMANDER else deployment.army.find_unit(key).type


## Every unit on the board: key -> anchor.
func _get_units() -> Dictionary[StringName, Vector2i]:
	var units: Dictionary[StringName, Vector2i] = {ArmyTactics.COMMANDER: deployment.commander_anchor}
	for unit in deployment.get_units():
		if deployment.is_deployed(unit):
			units[unit.get_deploy_id()] = deployment.get_anchor(unit)
	return units


## The middle of a tile in pixels.
static func tile_point(tile: Vector2i) -> Vector2:
	return Hex.center(tile) * TILE + Vector2.ONE * EDGE


static func footprint_point(anchor: Vector2i, unit_size: int) -> Vector2:
	return Grid.footprint_center(anchor, unit_size) * TILE + Vector2.ONE * EDGE


## The unit standing on a point, or an empty key.
func unit_at(point: Vector2) -> StringName:
	var tile := Hex.tile_at((point - Vector2.ONE * EDGE) / TILE)
	var units := _get_units()
	for key in units:
		if _zone.footprint_tiles(units[key], _type_of(key).size).has(tile):
			return key
	return &""


## The place in the zone nearest to a point for a unit of this size.
func anchor_at(point: Vector2, unit_size: int) -> Vector2i:
	var best := NO_ANCHOR
	var best_distance := INF
	for y in _zone.height:
		for x in _zone.width:
			var away := footprint_point(Vector2i(x, y), unit_size).distance_squared_to(point)
			if away < best_distance and _zone.footprint_in_bounds(Vector2i(x, y), unit_size):
				best = Vector2i(x, y)
				best_distance = away
	return best


func _get_drag_data(at: Vector2) -> Variant:
	var key := unit_at(at) if editable else &""
	return null if key == &"" else start_drag(self, key, _type_of(key))


## The data of a drag that carries a unit, with its portrait under the mouse.
static func start_drag(from: Control, key: StringName, type: UnitTypeData) -> Dictionary:
	var picture := TextureRect.new()
	picture.texture = Portraits.load_for(type.portrait)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = Vector2.ONE * PORTRAIT
	from.set_drag_preview(picture)
	return {UNIT_KEY: key}


static func is_unit(data: Variant) -> bool:
	return data is Dictionary and data.has(UNIT_KEY)


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not editable or not is_unit(data):
		return false
	_drop_key = data[UNIT_KEY]
	_drop_anchor = anchor_at(at, _type_of(_drop_key).size)
	var problem := deployment.check_commander(_drop_anchor) if _drop_key == ArmyTactics.COMMANDER \
		else deployment.check_place(deployment.army.find_unit(_drop_key), _drop_anchor)
	_drop_fits = problem.is_empty()
	queue_redraw()
	return _drop_fits


func _drop_data(_at: Vector2, data: Variant) -> void:
	var anchor := _drop_anchor
	_clear_drop()
	unit_dropped.emit(data[UNIT_KEY], anchor)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_drop()


func _clear_drop() -> void:
	_drop_key = &""
	_drop_anchor = NO_ANCHOR
	queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	var key := unit_at(at) if deployment != null else &""
	return "" if key == &"" else _type_of(key).display_name


func _draw() -> void:
	if deployment == null:
		return
	var palette := Palette.shared()
	for y in _zone.height:
		for x in _zone.width:
			_draw_tile(Vector2i(x, y), palette.menu_raised, palette.menu_line)
	var units := _get_units()
	for key in units:
		var type := _type_of(key)
		for tile in _zone.footprint_tiles(units[key], type.size):
			_draw_tile(tile, palette.player, palette.menu_accent if key == ArmyTactics.COMMANDER else palette.player_light)
	if _drop_anchor != NO_ANCHOR:
		for tile in _zone.footprint_tiles(_drop_anchor, _type_of(_drop_key).size):
			_draw_tile(tile, palette.allowed if _drop_fits else palette.refused, palette.menu_line)
	for key in units:
		var type := _type_of(key)
		var corner := (footprint_point(units[key], type.size) - Vector2.ONE * PORTRAIT / 2.0).round()
		draw_texture_rect(_portraits[key], Rect2(corner, Vector2.ONE * PORTRAIT), false)


func _draw_tile(tile: Vector2i, fill: Color, line: Color) -> void:
	var points := PackedVector2Array()
	for corner in Hex.corners():
		points.append(tile_point(tile) + corner * (TILE - 2.0))
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, line, 1.0)
