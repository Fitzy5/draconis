class_name NoticeBars
extends Control
## The notice meters of the enemies in a dungeon (ROADMAP 4j.1), drawn on the screen over each group that has noticed
## something and is not behind a wall. A mark shows where the group starts to chase.

const SIZE := Vector2(110.0, 12.0)
const BORDER := 2.0
const HEIGHT := 2.75 ## Metres over the floor.

var view: DungeonView


func _init() -> void:
	name = "NoticeBars"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if view == null or view.layout == null:
		return
	var camera := view.player.camera
	var top := (view.get_node("Hud/Panel") as Control).get_rect().end.y + 2.0 * BORDER
	var closed := view.state.get_closed_cells(view.layout)
	var chase_at := GameManager.get_content().rules.notice_chase_at
	for watch: EnemyWatch in view.watches.values():
		var point := watch.pos + Vector3.UP * HEIGHT
		if watch.meter.value <= 0.0 or camera.is_position_behind(point) \
				or not view.layout.is_line_clear(view.player.position, watch.pos, closed):
			continue
		var bar := Rect2(camera.unproject_position(point) - SIZE / 2.0, SIZE)
		bar.position.y = maxf(bar.position.y, top) # right in front of the player it would be over the top
		draw_rect(bar.grow(BORDER), Color(Palette.shared().cloth_dark, 0.85))
		var color := Palette.shared().enemy if watch.meter.value >= chase_at else Palette.shared().gold
		draw_rect(Rect2(bar.position, Vector2(SIZE.x * watch.meter.value, SIZE.y)), color)
		draw_rect(Rect2(bar.position + Vector2(SIZE.x * chase_at, 0.0), Vector2(BORDER, SIZE.y)), Palette.shared().bone)
