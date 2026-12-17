class_name CombatResultPanel
extends Control
## The screen shown when a battle ends: a dimmed backdrop (it catches clicks, so the battlefield behind
## takes no orders) and a centred panel.
## Victory: "Victory!", enemies defeated, gold and XP won ([PLACEHOLDER] numbers from the enemy data),
## heroes standing and rounds. Defeat: "Defeat", "Your party has fallen." and rounds.
## Continue closes the panel and emits continue_pressed. "Fight again" (only when show_retry is on, as in
## the combat sandbox) emits retry_pressed. What happens next is up to whoever opened the battle.

signal continue_pressed
signal retry_pressed

const VICTORY_COLOR := Color(1.0, 0.85, 0.3)
const DEFEAT_COLOR := Color(0.9, 0.3, 0.3)

var rewards: BattleRewards
var show_retry := false:
	set(value):
		show_retry = value
		if is_node_ready():
			retry_button.visible = value

@onready var title_label: Label = %TitleLabel
@onready var summary_label: Label = %SummaryLabel
@onready var gold_label: Label = %GoldLabel
@onready var xp_label: Label = %XpLabel
@onready var details_label: Label = %DetailsLabel
@onready var continue_button: Button = %ContinueButton
@onready var retry_button: Button = %RetryButton


func _ready() -> void:
	hide()
	retry_button.visible = show_retry
	continue_button.pressed.connect(_on_continue)
	retry_button.pressed.connect(func() -> void: retry_pressed.emit())


## Fills the panel from a finished battle and shows it.
func show_rewards(new_rewards: BattleRewards) -> void:
	rewards = new_rewards
	var won := rewards.won
	title_label.text = "Victory!" if won else "Defeat"
	title_label.add_theme_color_override("font_color", VICTORY_COLOR if won else DEFEAT_COLOR)
	if won:
		summary_label.text = "%d %s defeated" % [rewards.enemies_defeated,
			"enemy" if rewards.enemies_defeated == 1 else "enemies"]
		gold_label.text = "Gold +%d" % rewards.gold
		xp_label.text = "XP +%d" % rewards.xp
		details_label.text = "%d of %d heroes standing, %d %s" % [rewards.heroes_standing,
			rewards.heroes_total, rewards.rounds, _rounds_word()]
	else:
		summary_label.text = "Your party has fallen."
		details_label.text = "Lasted %d %s" % [rewards.rounds, _rounds_word()]
	gold_label.visible = won
	xp_label.visible = won
	show()
	continue_button.grab_focus.call_deferred()


func _rounds_word() -> String:
	return "round" if rewards.rounds == 1 else "rounds"


func _on_continue() -> void:
	hide()
	continue_pressed.emit()
