class_name ListRow
extends PanelContainer
## One line of a list in a panel: an icon, an underlined name whose text shows under the mouse, and what it does in icons.
## The inventory lists items with it, the character screen skills and passives.

const ICON_SIZE := 16.0 ## Icons are drawn at 16x16: show them at 16 or 32, never between.


## `icon` may be null and `detail` empty. `words` show over the name.
static func create(node_name: String, icon: Texture2D, title_text: String, detail: String, words: String,
		tint := Color.WHITE, icon_size := ICON_SIZE) -> ListRow:
	var panel := ListRow.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	panel.add_child(row)
	if icon != null:
		var picture := make_icon(icon, icon_size)
		picture.modulate = tint
		row.add_child(picture)
	var hint := UnitSheet.break_lines(words)
	var head := TermLabel.create(title_text, hint if words == "" or words.begins_with(title_text) else title_text + "\n" + hint, "Title")
	head.clip_text = true # the whole of it is in the tooltip
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(head)
	if detail != "":
		row.add_child(IconLine.create(detail, "Detail"))
	return panel


static func make_icon(icon: Texture2D, icon_size := ICON_SIZE) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "Icon"
	picture.texture = icon
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2.ONE * icon_size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture
