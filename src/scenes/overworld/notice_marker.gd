class_name NoticeMarker
extends Node3D
## What an enemy group on the map knows of the party (ROADMAP 4j.1), over its head and over the world filter: a bar with
## its notice meter, and "?" while it only notices something, "!" while it chases, "..." on its way home. Hidden while it
## knows nothing. It only shows what show_notice() is given.

const BAR := Vector2(1.9, 0.36) ## World units.
const SIGNS: Dictionary[EnemyMarch.Mode, String] = {
	EnemyMarch.Mode.AT_HOME: "?", EnemyMarch.Mode.CHASING: "!", EnemyMarch.Mode.GOING_HOME: "...",
}

var _sign := Label3D.new()
var _bar_material := ShaderMaterial.new()


func _init(rules: RulesConfig) -> void:
	name = "Notice"
	visible = false
	_bar_material.shader = preload("res://src/scenes/overworld/notice_marker.gdshader")
	_bar_material.set_shader_parameter(&"size", BAR)
	_bar_material.set_shader_parameter(&"notch", rules.notice_chase_at)
	_bar_material.set_shader_parameter(&"back_color", Palette.shared().menu_back)
	var quad := QuadMesh.new()
	quad.size = BAR
	quad.material = _bar_material
	var bar := MeshInstance3D.new()
	bar.mesh = quad
	bar.layers = WorldFilter.TEXT_LAYER
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.no_depth_test = true
	_sign.font_size = 96
	_sign.pixel_size = 0.014
	_sign.outline_size = 24
	_sign.position.y = 1.0
	add_child(_sign)


func show_notice(meter: float, mode: EnemyMarch.Mode) -> void:
	visible = meter > 0.0 or mode != EnemyMarch.Mode.AT_HOME
	var color := color_of(mode)
	_bar_material.set_shader_parameter(&"fill", meter)
	_bar_material.set_shader_parameter(&"fill_color", color)
	_sign.text = SIGNS[mode]
	_sign.modulate = color


static func color_of(mode: EnemyMarch.Mode) -> Color:
	match mode:
		EnemyMarch.Mode.CHASING:
			return Palette.shared().outline_enemy
		EnemyMarch.Mode.GOING_HOME:
			return Palette.shared().menu_text_muted
	return Palette.shared().menu_accent
