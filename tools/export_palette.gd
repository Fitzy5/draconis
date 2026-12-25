extends SceneTree
## Writes the colors of data/visuals/palette.tres to art/palette.gpl, a palette file Aseprite, GIMP and Krita open.
## Run it after changing a color:  godot --headless --path . -s tools/export_palette.gd

const OUT := "res://art/palette.gpl"


func _init() -> void:
	var palette := load("res://data/visuals/palette.tres") as Palette
	var lines := PackedStringArray(["GIMP Palette", "Name: Game", "Columns: 8", "#"])
	for entry in palette.names():
		var color: Color = palette.get(entry[1])
		lines.append("%3d %3d %3d\t%s" % [color.r8, color.g8, color.b8, entry[1]])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s: %s" % [OUT, error_string(FileAccess.get_open_error())])
		quit(1)
		return
	file.store_string("\n".join(lines) + "\n")
	print("%s: %d colors" % [OUT, palette.names().size()])
	quit()
