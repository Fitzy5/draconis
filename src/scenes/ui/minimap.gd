class_name Minimap
extends Control
## The small map in the corner of the overworld HUD (M31-T5): the land around what the camera looks at, as high as the whole
## map, with the party, the places and the enemies on it, and a frame around what is on the screen. A click or a drag on it
## moves the camera there. It only displays: what stands where comes from the OverworldView.

const TILE := 3 ## Pixels of one tile. The ground is painted once, in whole pixels.
const BRIGHTER := 1.25 ## The palette's grounds are made for the light of the 3D view.
const EDGE := Color(0.03, 0.03, 0.05) ## Around every mark, so that it reads on any ground.

var view: OverworldView:
	set(value):
		view = value
		view.state_changed.connect(func() -> void: _is_old = true)
var _ground: ImageTexture
var _state: OverworldState ## The one _ground was painted for.
var _is_old := true ## Something on it has changed since it was drawn.
var _drawn_for := [] ## Camera, party and window it was drawn for.


func _process(_delta: float) -> void:
	if view == null or view.state == null or not is_visible_in_tree():
		return
	var now := [view.camera_rig.camera.global_transform, view.get_party_spot(), get_viewport_rect().size]
	var walking := view.is_showing_walk()
	if _is_old or walking or now != _drawn_for: # drawing it all is slow for something that mostly rests
		queue_redraw()
	_is_old = walking # once more after the last step
	_drawn_for = now


## The middle of the land shown, in world units. At the ends of the map the land stays and the frame moves.
func _middle() -> Vector2:
	var half := size / TILE * 0.5
	var land := Vector2(_ground.get_size()) / TILE
	var focus := Vector2(view.camera_rig.position.x, view.camera_rig.position.z)
	return Vector2(land.x * 0.5 if land.x <= size.x / TILE else clampf(focus.x, half.x, land.x - half.x),
		land.y * 0.5 if land.y <= size.y / TILE else clampf(focus.y, half.y, land.y - half.y))


func _to_map(point: Vector2) -> Vector2:
	return ((point - _middle()) * TILE + size * 0.5).round()


func _draw() -> void:
	if view == null or view.state == null:
		return
	if _state != view.state:
		_state = view.state
		_ground = ImageTexture.create_from_image(paint_ground(_state))
	draw_rect(Rect2(Vector2.ZERO, size), Palette.shared().fog.darkened(0.5))
	draw_texture(_ground, _to_map(Vector2.ZERO))
	var colors := Palette.shared()
	for object_id: int in _state.objects:
		var at := _to_map(view.get_object_spot(object_id))
		match _state.objects[object_id]["type"]:
			Ids.OBJECT_TOWN:
				_draw_mark(at, 3, colors.outline_player)
			Ids.OBJECT_RED_CASTLE:
				_draw_mark(at, 4, colors.outline_enemy)
			Ids.OBJECT_DUNGEON_ENTRANCE:
				_draw_mark(at, 2, colors.menu_text)
			Ids.OBJECT_ENCOUNTER:
				_draw_diamond(at, 4, colors.menu_accent)
			Ids.OBJECT_LANDMARK:
				if MapEvent.open_kind(_state.objects[object_id]) != &"":
					_draw_diamond(at, 2, colors.menu_accent)
			Ids.OBJECT_ENEMY_GROUP:
				_draw_mark(at, 1, view.get_threat_color(object_id))
	_draw_frame()
	_draw_diamond(_to_map(view.get_party_spot()), 5, colors.outline_active)


## A square of 2 * half + 1 pixels with a dark edge.
func _draw_mark(at: Vector2, half: int, color: Color) -> void:
	var box := Rect2(at - Vector2.ONE * half, Vector2.ONE * (half * 2 + 1))
	draw_rect(box.grow(1.0), EDGE)
	draw_rect(box, color)


func _draw_diamond(at: Vector2, reach: int, color: Color) -> void:
	for row in range(-reach, reach + 1): # in whole pixels
		var half := reach - absi(row)
		draw_rect(Rect2(at + Vector2(-half, row), Vector2(half * 2 + 1, 1)), EDGE)
		if half > 0:
			draw_rect(Rect2(at + Vector2(1 - half, row), Vector2(half * 2 - 1, 1)), color)


## What the camera sees of the ground, as far as it is on the small map.
func _draw_frame() -> void:
	var camera := view.camera_rig.camera
	var window := get_viewport_rect().size
	var corners := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(window.x, 0.0), window, Vector2(0.0, window.y)]:
		var hit: Variant = Plane.PLANE_XZ.intersects_ray(camera.project_ray_origin(corner), camera.project_ray_normal(corner))
		if hit == null:
			return
		corners.append(_to_map(Vector2(hit.x, hit.z)))
	var inside := Rect2(Vector2.ZERO, size).grow(-0.5)
	var land := PackedVector2Array([inside.position, Vector2(inside.end.x, inside.position.y), inside.end, Vector2(inside.position.x, inside.end.y)])
	for piece in Geometry2D.intersect_polygons(corners, land):
		piece.append(piece[0])
		draw_polyline(piece, Color(Palette.shared().menu_text, 0.75), 1.0)


func _gui_input(event: InputEvent) -> void:
	if view == null or _ground == null:
		return
	var press := event as InputEventMouseButton
	var drag := event as InputEventMouseMotion
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT \
			or drag != null and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
		accept_event()
		view.camera_rig.look_at_ground(_middle() + ((event as InputEventMouse).position - size * 0.5) / TILE)


## The land from above: one block of pixels per tile, odd rows half a tile further east.
static func paint_ground(state: OverworldState) -> Image:
	var image := Image.create_empty(state.grid.width * TILE + ceili(TILE * 0.5), state.grid.height * TILE, false, Image.FORMAT_RGB8)
	var colors := {}
	for region: StringName in TerrainView.GROUNDS:
		var grounds := TerrainView.ground_colors(TerrainView.GROUNDS[region])
		colors[region] = {
			Ids.TERRAIN_FOREST: grounds["forest"], Ids.TERRAIN_SWAMP: grounds["swamp"], Ids.TERRAIN_MOUNTAIN: grounds["peak"],
			Ids.TERRAIN_WATER: Palette.shared().water, Ids.TERRAIN_ROAD: Palette.shared().road,
		}
		for terrain: StringName in colors[region]:
			colors[region][terrain] = _brighter(colors[region][terrain])
		colors[region][&""] = _brighter(grounds["grass"])
	for tile: Vector2i in state.terrain:
		var region: Dictionary = colors[state.region_at(tile)]
		var left := tile.x * TILE + (tile.y & 1) * ceili(TILE * 0.5)
		image.fill_rect(Rect2i(left, tile.y * TILE, TILE, TILE), region.get(state.terrain[tile], region[&""]))
		if tile.x == 0 and left > 0: # the half tiles left open at both ends
			image.fill_rect(Rect2i(0, tile.y * TILE, left, TILE), region.get(state.terrain[tile], region[&""]))
		elif tile.x == state.grid.width - 1 and tile.y & 1 == 0:
			image.fill_rect(Rect2i(left + TILE, tile.y * TILE, TILE, TILE), region.get(state.terrain[tile], region[&""]))
	return image


static func _brighter(color: Color) -> Color:
	return Color(color.r * BRIGHTER, color.g * BRIGHTER, color.b * BRIGHTER).clamp()
