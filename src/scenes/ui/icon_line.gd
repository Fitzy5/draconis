class_name IconLine
extends RichTextLabel
## A line of icons and numbers ("♥ 12  ⚔ 7"): every icon of Glyph in its own color, the rest in the color of the line. The
## tooltip says what the icons mean, under `hint` if there is one. Give it the text with show_text() and read it back from `plain`.

const COLORS: Dictionary[String, StringName] = {
	Glyph.HP: &"enemy_light", Glyph.ATK: &"steel", Glyph.RESIST: &"player_light", Glyph.INI: &"active", Glyph.SPEED: &"straw",
	Glyph.POWER: &"rarity_rare", Glyph.MANA: &"magic_frost", Glyph.RANGE: &"steel", Glyph.SHOTS: &"steel", Glyph.BOOK: &"magic_frost",
	Glyph.GOLD: &"gold", Glyph.STAMINA: &"menu_good", Glyph.STEALTH: &"menu_text_muted", Glyph.EYE: &"menu_bad",
	Glyph.DAYS: &"menu_accent", Glyph.GOAL: &"menu_accent", Glyph.THREAT: &"enemy_light", Glyph.HERO: &"steel",
	Glyph.STACK: &"steel", Glyph.ONE: &"menu_text_muted", Glyph.ALL: &"menu_text_muted", Glyph.AREA: &"menu_text_muted",
	Glyph.CHAIN: &"menu_text_muted", Glyph.CARDS: &"menu_text_muted", Glyph.DAMAGE: &"fire", Glyph.PIERCING: &"steel",
	Glyph.SLASH: &"steel", Glyph.BLUNT: &"steel", Glyph.COLD: &"magic_frost", Glyph.EARTH: &"straw", Glyph.FIRE: &"fire",
	Glyph.ENERGY: &"magic_lightning", Glyph.MAP: &"active", Glyph.DUNGEON: &"menu_text_muted", Glyph.LOCK: &"menu_text_muted",
	Glyph.SOONER: &"menu_good", Glyph.LATER: &"menu_bad", Glyph.HOME: &"menu_accent", Glyph.BAG: &"menu_text_muted",
	Glyph.WIN: &"gold",
}

var plain := "" ## The text without its colors.
@export_multiline var hint := "": ## First lines of the tooltip, over the meaning of the icons.
	set(value):
		hint = value
		_refresh_tooltip()
var _color := Color.TRANSPARENT


func _init() -> void:
	bbcode_enabled = true
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_OFF
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func create(text: String, node_name := "Line", new_hint := "") -> IconLine:
	var line := IconLine.new()
	line.name = node_name
	line.hint = new_hint
	line.show_text(text)
	return line


## `color`: of everything that is not an icon.
func show_text(new_text: String, color := Color.TRANSPARENT) -> void:
	if new_text == plain and color == _color:
		return
	_color = color
	plain = new_text
	var colored := ""
	for letter in new_text:
		if COLORS.has(letter):
			colored += "[color=#%s]%s[/color]" % [Palette.color(COLORS[letter]).to_html(false), letter]
		else:
			colored += "[lb]" if letter == "[" else letter
	text = colored if color == Color.TRANSPARENT else "[color=#%s]%s[/color]" % [color.to_html(false), colored]
	_refresh_tooltip()


## Wraps at this width instead of growing.
func wrap_at(width: float) -> IconLine:
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	custom_minimum_size.x = width
	return self


func _refresh_tooltip() -> void:
	tooltip_text = (hint + "\n" + Glyph.legend(plain)).strip_edges()
