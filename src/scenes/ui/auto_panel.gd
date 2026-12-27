class_name AutoPanel
extends FloatingPanel
## Auto combat (M11-T5), on the deployment screen and in battle: first the odds with Resolve and Cancel, then
## who won and what each unit of the army lost, with Continue. It only shows what AutoCombat gives it; the
## screen that owns it calls AutoCombat and reacts to the signals.

signal confirmed ## Resolve: fight it out with these odds.
signal continued ## The result has been read.

const WIN_TEXT := "Victory!"
const DEFEAT_TEXT := "Defeat"

var _resolved := false

@onready var headline: IconLine = %Headline
@onready var note_label: Label = %Note
@onready var losses_box: HFlowContainer = %Losses
@onready var cancel_button: Button = %Cancel
@onready var ok_button: Button = %Ok


func _ready() -> void:
	super._ready()
	cancel_button.pressed.connect(close)
	ok_button.pressed.connect(_on_ok)


## Shows the chance to win and waits for Resolve or Cancel.
func ask(p_win: float) -> void:
	_resolved = false
	closable = true
	headline.show_text("%s %s" % [Glyph.WIN, odds_text(p_win)])
	note_label.text = "Losing ends the game"
	note_label.show()
	_clear_losses()
	cancel_button.show()
	ok_button.text = "»"
	ok_button.tooltip_text = "Settle the battle at once"
	open_panel()


## Shows the outcome of AutoCombat.resolve() on `battle`: one portrait per unit of the army that was alive, with what it lost.
func show_result(battle: BattleState, result: AutoCombat.Result) -> void:
	show_outcome(battle, result, "%s %s" % [Glyph.WIN, odds_text(result.p_win)])


## The same screen for any finished battle, with its own line above the losses (BattleView uses it for a
## battle played to the end, M11-T4). Does not open the panel.
func show_outcome(battle: BattleState, result: AutoCombat.Result, note: String) -> void:
	_resolved = true
	closable = false
	close_button.hide()
	headline.show_text(WIN_TEXT if result.player_won else DEFEAT_TEXT)
	Audio.play(&"battle_won" if result.player_won else &"battle_lost")
	note_label.text = note
	note_label.visible = note != ""
	_clear_losses()
	var unit_ids := result.losses.keys()
	unit_ids.sort()
	for unit_id: int in unit_ids:
		var unit := battle.get_whole_stack(unit_id)
		if unit.side == Ids.SIDE_HERO:
			_add_row(battle, unit, _loss_text(unit, result.losses[unit_id], result.champion_hp_lost.get(unit_id, 0)))
	var commander := battle.stacks[battle.commander_unit_id]
	if result.commander_hp_lost > 0 or not commander.is_dead():
		_add_row(battle, commander, _hp_text(commander, result.commander_hp_lost))
	cancel_button.hide()
	ok_button.text = "Continue"
	ok_button.tooltip_text = ""
	reset_size()


## A whole percentage that never says 0% or 100% while the battle can still go either way.
static func odds_text(p_win: float) -> String:
	var percent := roundi(p_win * 100.0)
	if p_win > 0.0 and p_win < 1.0:
		percent = clampi(percent, 1, 99)
	return "%d%%" % percent


func _loss_text(unit: StackState, creatures_lost: int, champion_hp_lost: int) -> String:
	if unit.type.kind == Ids.UNIT_KIND_CHAMPION:
		return _hp_text(unit, champion_hp_lost)
	var before := unit.count + creatures_lost
	if creatures_lost == 0:
		return str(before)
	return "%d −%d" % [unit.count, creatures_lost]


func _hp_text(unit: StackState, hp_lost: int) -> String:
	return "%s%d%s" % [Glyph.HP, unit.get_total_hp(), " −%d" % hp_lost if hp_lost > 0 else ""]


func _add_row(battle: BattleState, unit: StackState, text: String) -> void:
	var row := PanelContainer.new()
	row.name = "Row_%d" % unit.unit_id
	row.theme_type_variation = &"PanelRow"
	var has_losses := text.contains("−")
	row.tooltip_text = "%s: %s" % [FactionAllies.unit_label(unit, battle.rules), "what is left, and what it lost" if has_losses else "no losses"]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	row.add_child(line)
	line.add_child(UnitFace.portrait(unit.type))
	var loss := IconLine.create(text, "Loss")
	loss.show_text(text, Palette.shared().menu_bad if has_losses else Color.TRANSPARENT)
	loss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(loss)
	if unit.is_dead():
		row.modulate = UnitFace.GONE_TINT
	losses_box.add_child(row)


## The line about a unit (battle unit id), or "" when the result shows none.
func get_loss_text(unit_id: int) -> String:
	var row := losses_box.get_node_or_null("Row_%d" % unit_id)
	return "" if row == null else (row.find_child("Loss", true, false) as IconLine).plain


func _clear_losses() -> void:
	for row in losses_box.get_children():
		losses_box.remove_child(row)
		row.queue_free()


func _on_ok() -> void:
	if _resolved:
		close()
		continued.emit()
	else:
		confirmed.emit()
