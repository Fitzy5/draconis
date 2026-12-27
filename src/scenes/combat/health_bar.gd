class_name HealthBar
extends Label3D
## The bar over a unit in battle: how much is left of the HP it came with, of a whole stack for creatures (their count is on the
## badge, the number of HP on the unit panel). It is a label without a text, so that it is placed and drawn like the other labels
## over the units (BattleGridView.declutter_labels, WorldFilter); the bar itself is a picture under it.

const SIZE := Vector2(176.0, 40.0) ## In label pixels.
const CELLS := Vector2i(22, 5) ## The same in squares of the picture.
const LOW := 0.35 ## Below this share it changes its color.

var share := 1.0 ## From 0 to 1.
var _full_color: Color
var _filled := -1 ## Squares filled in the picture.
var _bar := Sprite3D.new()


static func create(full_color: Color) -> HealthBar:
	var bar := HealthBar.new()
	bar.name = "HP"
	bar._full_color = full_color
	bar.pixel_size = 0.01
	bar.no_depth_test = true
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return bar


func _init() -> void:
	_bar.name = "Bar"
	_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bar.no_depth_test = true
	_bar.shaded = false
	_bar.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_bar.pixel_size = 0.01 * SIZE.x / CELLS.x
	_bar.render_priority = -2 # under the names and counts
	_bar.layers = WorldFilter.TEXT_LAYER
	add_child(_bar)


func show_hp(hp: int, most: int) -> void:
	share = clampf(float(hp) / maxi(most, 1), 0.0, 1.0)
	var room := CELLS.x - 2
	var filled := 0 if hp <= 0 else clampi(roundi(share * room), 1, room if hp >= most else room - 1)
	if filled == _filled:
		return
	_filled = filled
	var picture := Image.create_empty(CELLS.x, CELLS.y, false, Image.FORMAT_RGBA8)
	picture.fill(Palette.shared().menu_back)
	var color := Palette.shared().straw if share < LOW else _full_color
	picture.fill_rect(Rect2i(1, 1, filled, CELLS.y - 2), color)
	picture.fill_rect(Rect2i(1, CELLS.y - 2, filled, 1), color.darkened(0.3))
	_bar.texture = ImageTexture.create_from_image(picture)


## Moves it up on the screen, in label pixels.
func lift(pixels: float) -> void:
	offset = Vector2(0.0, pixels)
	_bar.offset = Vector2(0.0, pixels * CELLS.x / SIZE.x)
