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

@onready var headline_label: Label = %Headline
@onready var note_label: Label = %Note
@onready var losses_box: VBoxContainer = %Losses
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
	headline_label.text = "Chance to win: %s" % odds_text(p_win)
	note_label.text = "The battle is decided at once. Losing it ends the game."
	_clear_losses()
	cancel_button.show()
	ok_button.text = "» Resolve"
	open_panel()


## Shows the outcome of AutoCombat.resolve() on `battle`: one line per unit of the army that was alive.
func show_result(battle: BattleState, result: AutoCombat.Result) -> void:
	show_outcome(battle, result, "Your losses (the chance to win was %s):" % odds_text(result.p_win))


## The same screen for any finished battle, with its own line above the losses (BattleView uses it for a
## battle played to the end, M11-T4). Does not open the panel.
func show_outcome(battle: BattleState, result: AutoCombat.Result, note: String) -> void:
	_resolved = true
	closable = false
	close_button.hide()
	headline_label.text = WIN_TEXT if result.player_won else DEFEAT_TEXT
	Audio.play(&"battle_won" if result.player_won else &"battle_lost")
	note_label.text = note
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
		return "no losses (%d)" % before
	return "lost %d of %d" % [creatures_lost, before]


func _hp_text(unit: StackState, hp_lost: int) -> String:
	if unit.is_dead():
		return "fallen (-%d HP)" % hp_lost
	if hp_lost == 0:
		return "no losses"
	return "-%d HP (%d left)" % [hp_lost, unit.get_total_hp()]


func _add_row(battle: BattleState, unit: StackState, text: String) -> void:
	var row := PanelContainer.new()
	row.name = "Row_%d" % unit.unit_id
	row.theme_type_variation = &"PanelRow"
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = FactionAllies.unit_label(unit, battle.rules)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	var loss_label := Label.new()
	loss_label.name = "Loss"
	loss_label.text = text
	line.add_child(loss_label)
	losses_box.add_child(row)


## The line about a unit (battle unit id), or "" when the result shows none.
func get_loss_text(unit_id: int) -> String:
	var row := losses_box.get_node_or_null("Row_%d" % unit_id)
	return "" if row == null else (row.find_child("Loss", true, false) as Label).text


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
