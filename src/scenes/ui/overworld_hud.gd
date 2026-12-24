class_name OverworldHud
extends CanvasLayer
## Overworld heads-up display: stamina, day number, Gold / Food / Wood, each hero's HP, a feedback line
## and the End Day button, plus the commander's portrait with level, HP and stamina (M13-T3). It only shows OverworldState and asks OverworldView to end the day.
## The Cards button (or C) opens and closes the floating cards panel on the party's collection (M8-T1,
## M20-T1). Panels live in the PanelLayer, which handles Esc.
## The Recruit panel opens when the party visits the base (M12-T4) and closes when it leaves.

var view: OverworldView

@onready var stamina_label: Label = %StaminaLabel
@onready var day_label: Label = %DayLabel
@onready var gold_label: Label = %GoldLabel
@onready var food_label: Label = %FoodLabel
@onready var wood_label: Label = %WoodLabel
@onready var message_label: Label = %MessageLabel
@onready var party_label: Label = %PartyLabel
@onready var end_day_button: Button = %EndDayButton
@onready var cards_button: Button = %CardsButton
@onready var cards_screen: CardsScreen = %CardsScreen
@onready var recruit_screen: RecruitScreen = %RecruitScreen
@onready var commander_panel: PanelContainer = %CommanderPanel
@onready var commander_portrait: TextureRect = %CommanderPortrait
@onready var commander_level_label: Label = %CommanderLevelLabel
@onready var commander_hp_label: Label = %CommanderHpLabel
@onready var commander_stamina_label: Label = %CommanderStaminaLabel


func _ready() -> void:
	end_day_button.pressed.connect(_on_end_day_pressed)
	cards_button.pressed.connect(toggle_cards)
	recruit_screen.recruited.connect(_on_recruited)


## Opens the cards screen on the running game's collection (nothing when there is no game).
func open_cards() -> void:
	if GameManager.game == null:
		show_message("No cards: no game is running")
		return
	cards_screen.open(GameManager.game.collection, GameManager.get_content())


func toggle_cards() -> void:
	if cards_screen.visible:
		cards_screen.close()
	else:
		open_cards()


## Opens the Recruit panel on the running game (GameManager.visit_base, M12-T4).
func open_recruit() -> void:
	if GameManager.game != null:
		recruit_screen.open(GameManager.game, GameManager.get_content())


## The gold changed: the view tells everything that shows the state.
func _on_recruited() -> void:
	view.state_changed.emit()


## The Recruit panel only stays while the party is at the base; gold and stock stay current.
func _refresh_recruit() -> void:
	if not recruit_screen.visible:
		return
	if GameManager.game == null or GameManager.game.get_base_at_party() == -1:
		recruit_screen.close()
	else:
		recruit_screen.refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if (event as InputEventKey).keycode == KEY_C:
		toggle_cards()
		get_viewport().set_input_as_handled()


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
	stamina_label.text = "Stamina %s / %d" % [format_stamina(state.stamina), per_day]
	day_label.text = "Day %d" % state.day
	gold_label.text = "Gold %d" % state.get_resource(Ids.RESOURCE_GOLD)
	food_label.text = "Food %d" % state.get_resource(Ids.RESOURCE_FOOD)
	wood_label.text = "Wood %d" % state.get_resource(Ids.RESOURCE_WOOD)
	party_label.text = describe_party(view.party)
	_refresh_commander()
	_refresh_recruit()


## Hidden when no game is running (there is no commander then).
func _refresh_commander() -> void:
	var game := GameManager.game
	commander_panel.visible = game != null and game.commander != null
	if not commander_panel.visible:
		return
	var commander := game.commander
	commander_portrait.texture = Portraits.load_for(commander.type.portrait)
	commander_portrait.tooltip_text = commander.type.display_name
	commander_level_label.text = "Level %d" % commander.level
	commander_hp_label.text = "HP %d / %d" % [commander.current_hp, commander.get_max_hp(GameManager.get_content().rules)]
	commander_stamina_label.text = "Stamina %s" % format_stamina(view.state.stamina)


func show_message(text: String) -> void:
	message_label.text = text


func _on_end_day_pressed() -> void:
	var result := view.end_day()
	if not result.ok:
		show_message("Cannot end the day")
		return
	show_message(describe_day_events(result.events))


## Stamina for display, to one decimal: 17.55 -> "17.6", 4.0 -> "4".
static func format_stamina(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	return "%d" % roundi(rounded) if is_equal_approx(rounded, roundf(rounded)) else "%.1f" % rounded


## One line per hero: "Knight 32 / 40", or "Knight down".
static func describe_party(party: Array[UnitState]) -> String:
	var lines: PackedStringArray = []
	for hero in party:
		if hero.is_down:
			lines.append("%s down" % hero.data.display_name)
		else:
			lines.append("%s %d / %d" % [hero.data.display_name, hero.current_hp, hero.get_max_hp()])
	return "\n".join(lines)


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
