class_name OverworldHud
extends CanvasLayer
## Overworld heads-up display: stamina, day number, Gold / Food / Wood, a feedback line and the
## End Day button. It only shows OverworldState and asks OverworldView to end the day.

var view: OverworldView

@onready var stamina_label: Label = %StaminaLabel
@onready var day_label: Label = %DayLabel
@onready var gold_label: Label = %GoldLabel
@onready var food_label: Label = %FoodLabel
@onready var wood_label: Label = %WoodLabel
@onready var message_label: Label = %MessageLabel
@onready var end_day_button: Button = %EndDayButton


func _ready() -> void:
	end_day_button.pressed.connect(_on_end_day_pressed)


## Connects to a view: refreshes when its state changes and shows the input's feedback lines.
func bind(new_view: OverworldView) -> void:
	view = new_view
	view.state_changed.connect(refresh)
	view.mouse_input.message.connect(show_message)
	refresh()


## Redraws every number from the state.
func refresh() -> void:
	if view == null or view.state == null:
		return
	var state := view.state
	var per_day: int = view.rules.stamina_per_day if view.rules != null else state.stamina
	stamina_label.text = "Stamina %d / %d" % [state.stamina, per_day]
	day_label.text = "Day %d" % state.day
	gold_label.text = "Gold %d" % state.get_resource(Ids.RESOURCE_GOLD)
	food_label.text = "Food %d" % state.get_resource(Ids.RESOURCE_FOOD)
	wood_label.text = "Wood %d" % state.get_resource(Ids.RESOURCE_WOOD)


func show_message(text: String) -> void:
	message_label.text = text


func _on_end_day_pressed() -> void:
	var result := view.end_day()
	if not result.ok:
		show_message("Cannot end the day")
		return
	show_message(describe_day_events(result.events))


## One line about an End Day: the new day, food eaten and who went hungry.
static func describe_day_events(events: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for event in events:
		match event["type"]:
			OverworldState.EVENT_DAY_STARTED:
				parts.append("Day %d begins" % event["day"])
			OverworldState.EVENT_FOOD_EATEN:
				parts.append("ate %d food" % event["eaten"])
				var hungry: Array = event["hungry_heroes"]
				if not hungry.is_empty():
					parts.append("%d heroes went hungry" % hungry.size())
	return ", ".join(parts)
