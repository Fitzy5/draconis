class_name OverworldHud
extends CanvasLayer
## Overworld heads-up display (M20-T3, layout in ROADMAP 4c.8), small pieces in the corners: the commander's
## portrait with level, HP and stamina (top left), Gold (top right), the Spells, Army and Menu buttons
## (bottom left), End Day with the day number (bottom right), a feedback line above them, and a small tooltip
## over the map object under the mouse. It only shows OverworldState and asks OverworldView to end the day.
## The Spells button (or C) opens and closes the ability cards screen (4f). Panels live in the PanelLayer, which handles Esc.
## The Army button (or T) does the same for the army panel with the champions' card slots (M11-T6).
## The Tactics button (or F) does the same for the tactics panel with the formations.
## The Inventory button (or I, or G) does the same for the inventory screen.
## The Base button (or B) does the same for the base screen (4g), which also opens when the party visits the base. The
## camera shows the base while it is open; walking on closes it.
## The Sneak button (or X) makes the party sneak: walking costs more stamina and enemies notice it less (4j.1). The army's
## stealth stands under the stamina.
## The goal on the road to the city (the red_castle object) stands at the top, and a region's name shows there for a moment when the
## party walks into it (M16-T3). Under the goal stand the current main objective and the days left for it, in the warning color when
## they are few. On its last day End Day asks first, because the game would be lost.

const NO_MOUSE := Vector2(-1.0, -1.0) ## No mouse position seen yet, or the mouse left the window.
const BANNER_SECONDS := 2.0 ## How long a region's name stays before it fades.
const BANNER_FADE := 0.6
const LEADER_WIDTH := 64 ## Characters in one line of the tooltip about an enemy commander.
const TOOLTIP_OFFSET := Vector2(18.0, 18.0) ## From the mouse to the tooltip's corner.
const THREAT_NAMES: Dictionary[StringName, String] = {
	PowerRating.THREAT_WEAK: "Weak", PowerRating.THREAT_EVEN: "Even",
	PowerRating.THREAT_STRONG: "Strong", PowerRating.THREAT_DEADLY: "Deadly",
}

var view: OverworldView
var _mouse := NO_MOUSE
var _warned_day := 0 ## The day on which End Day has warned that it would lose the game.
var _hovered_id := -1 ## Object the tooltip describes, -1 when it is hidden.
var _region_name := "" ## The region last announced.
var _banner_tween: Tween

@onready var goal_panel: PanelContainer = %GoalPanel
@onready var goal_label: Label = %GoalLabel
@onready var deadline_label: Label = %DeadlineLabel
@onready var region_banner: Label = %RegionBanner
@onready var stamina_label: Label = %StaminaLabel
@onready var resources_panel: PanelContainer = %Resources
@onready var gold_label: Label = %GoldLabel
@onready var message_box: PanelContainer = %Message
@onready var message_label: Label = %MessageLabel
@onready var menu_button: Button = %MenuButton
@onready var tooltip: PanelContainer = %Tooltip
@onready var tooltip_name: Label = %TooltipName
@onready var tooltip_threat: Label = %TooltipThreat
@onready var tooltip_leader: Label = %TooltipLeader
@onready var tooltip_march: Label = %TooltipMarch
@onready var tooltip_gives: Label = %TooltipGives
@onready var tooltip_stars: StarRow = %TooltipStars
@onready var end_day_button: Button = %EndDayButton
@onready var cards_button: Button = %CardsButton
@onready var cards_screen: CardsScreen = %CardsScreen
@onready var army_button: Button = %ArmyButton
@onready var army_screen: ArmyScreen = %ArmyScreen
@onready var tactics_button: Button = %TacticsButton
@onready var tactics_screen: TacticsScreen = %TacticsScreen
@onready var base_button: Button = %BaseButton
@onready var base_screen: BaseScreen = %BaseScreen
@onready var sneak_button: Button = %SneakButton
@onready var stealth_label: Label = %StealthLabel
@onready var inventory_button: Button = %InventoryButton
@onready var inventory_screen: InventoryScreen = %InventoryScreen
@onready var commander_panel: PanelContainer = %CommanderPanel
@onready var commander_portrait: TextureRect = %CommanderPortrait
@onready var commander_level_label: Label = %CommanderLevelLabel
@onready var commander_hp_label: Label = %CommanderHpLabel


func _ready() -> void:
	end_day_button.pressed.connect(_on_end_day_pressed)
	cards_button.pressed.connect(toggle_cards)
	menu_button.pressed.connect(PauseMenu.open) # Esc does the same when there is nothing else to close
	base_button.pressed.connect(toggle_base)
	base_screen.bought.connect(_on_bought)
	base_screen.opened.connect(func() -> void: view.show_base(base_screen.get_rect().end.x))
	base_screen.closed.connect(func() -> void: view.camera_rig.leave_place())
	army_button.pressed.connect(toggle_army)
	army_screen.army_changed.connect(_on_army_changed)
	tactics_button.pressed.connect(toggle_tactics)
	inventory_button.pressed.connect(toggle_inventory)
	sneak_button.pressed.connect(toggle_sneaking)
	inventory_screen.inventory_changed.connect(_on_inventory_changed)


## Opens the ability cards screen on the running game (nothing when there is no game).
func open_cards() -> void:
	if GameManager.game == null:
		show_message("No ability cards: no game is running")
		return
	cards_screen.open(GameManager.game, GameManager.get_content())


func toggle_cards() -> void:
	if cards_screen.visible:
		cards_screen.close()
	else:
		open_cards()


## Opens the army panel on the running game (nothing when there is no game).
func open_army() -> void:
	if GameManager.game == null:
		show_message("No army: no game is running")
		return
	army_screen.open(GameManager.game, GameManager.get_content())


func toggle_army() -> void:
	if army_screen.visible:
		army_screen.close()
	else:
		open_army()


## Opens the tactics panel on the running game (nothing when there is no game or in a battle).
func open_tactics() -> void:
	if GameManager.game == null or GameManager.is_fighting():
		show_message("No tactics: no game is running")
		return
	tactics_screen.open(GameManager.game, GameManager.get_content())


func toggle_tactics() -> void:
	if tactics_screen.visible:
		tactics_screen.close()
	else:
		open_tactics()


## Opens the inventory screen on the running game (nothing when there is no game or in a battle).
func open_inventory() -> void:
	if GameManager.game == null or GameManager.is_fighting():
		show_message("No inventory: no game is running")
		return
	inventory_screen.open(GameManager.game, GameManager.get_content())


func toggle_inventory() -> void:
	if inventory_screen.visible:
		inventory_screen.close()
	else:
		open_inventory()


## The path on screen is worked out again: it costs more or less now.
func toggle_sneaking() -> void:
	if view.state == null or view.is_arriving():
		_refresh_sneaking() # the button has switched itself
		return
	view.state.is_sneaking = not view.state.is_sneaking
	_refresh_sneaking()
	if view.mouse_input.preview.is_empty():
		show_message("Sneaking: enemies notice you less, walking costs more" if view.state.is_sneaking else "No longer sneaking")
	else:
		view.mouse_input.refresh_preview()


func _refresh_sneaking() -> void:
	var is_sneaking := view.state != null and view.state.is_sneaking
	sneak_button.set_pressed_no_signal(is_sneaking)
	stealth_label.visible = view.commander != null and view.rules != null
	if not stealth_label.visible:
		return
	stealth_label.text = "Stealth %d%s" % [roundi(view.army.get_stealth(view.commander, Ids.ARENA_OVERWORLD, view.rules)),
		", sneaking" if is_sneaking else ""]


## Gear changed the army's power: the HUD, the open panels and the threat flags follow.
func _on_inventory_changed() -> void:
	view.refresh_objects()
	view.state_changed.emit()


## A stack picked a trait: everything showing the state follows.
func _on_army_changed() -> void:
	view.refresh_objects()
	view.state_changed.emit()


## Opens the base screen on the running game: the Base button, or a visit (GameManager.visit_base).
func open_base() -> void:
	if GameManager.game == null or GameManager.is_fighting() or GameManager.game.find_base() == -1:
		show_message("No base to show")
		return
	base_screen.open(GameManager.game, GameManager.get_content())


func toggle_base() -> void:
	if base_screen.visible:
		base_screen.close()
	elif not view.is_arriving():
		open_base()


## Gold and army changed: the view tells everything that shows the state.
func _on_bought() -> void:
	view.state_changed.emit()


## "Army (2)" while two stacks have a trait to pick.
func _refresh_army_button() -> void:
	var waiting := 0
	if view.army != null and view.rules != null:
		waiting = view.army.stacks.filter(func(stack: StackState) -> bool: return stack.has_open_trait(view.rules)).size()
	army_button.text = "Army" if waiting == 0 else "Army (%d)" % waiting


## The base screen only stays while the party stands still; gold and stock stay current.
func _refresh_base() -> void:
	if not base_screen.visible:
		return
	if GameManager.game == null or GameManager.game.overworld.party_pos != base_screen.party_pos:
		base_screen.close()
	else:
		base_screen.refresh()


## Remembers where the mouse is, for the tooltip. The event is not used up.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse = NO_MOUSE
		NOTIFICATION_PAUSED:
			if is_node_ready():
				hide_tooltip()


## Looks under the mouse every frame, so the tooltip follows the camera and the walking party too.
func _process(_delta: float) -> void:
	_announce_region()
	if view == null or view.state == null or _mouse == NO_MOUSE or get_viewport().gui_get_hovered_control() != null:
		hide_tooltip()
		return
	hover_at(_mouse)


## Shows the region's name when the party walks into another region.
func _announce_region() -> void:
	if view == null:
		return
	var region := view.get_marker_region_name()
	if region == _region_name:
		return
	if region != "" and _region_name != "":
		Audio.play(&"region_enter")
	_region_name = region
	if _banner_tween != null:
		_banner_tween.kill()
	region_banner.text = region
	region_banner.visible = region != ""
	region_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(BANNER_SECONDS)
	_banner_tween.tween_property(region_banner, "modulate:a", 0.0, BANNER_FADE)
	_banner_tween.tween_callback(region_banner.hide)


## The HUD's line for the road to the city; "" on a map that has no red_castle.
static func describe_goal(progress: RoadProgress, state: OverworldState) -> String:
	var has_castle := state.objects.values().any(
		func(entry: Dictionary) -> bool: return entry["type"] == Ids.OBJECT_RED_CASTLE)
	if not has_castle:
		return ""
	var goal := progress.get_goal(state)
	var city := Visuals.place_name(Ids.OBJECT_RED_CASTLE)
	match goal["goal"]:
		RoadProgress.GOAL_LAST_STRETCH:
			return "The road to %s %d / %d" % [city, goal["step"], goal["total"]]
		RoadProgress.GOAL_FOLLOW_ROAD:
			return "Earn your pay: follow the road east"
		RoadProgress.GOAL_WON:
			return "%s is taken" % city
	var held := state.count_held_settlements()
	return "Take back %s" % city if held == 0 else "Take back %s\nVillages still held: %d" % [city, held]


## "Beat General Varga: 5 days left (until day 48)"; "" without a main objective.
static func describe_deadline(game: GameState, rules: RulesConfig) -> String:
	var objective := game.progress.get_objective(game.overworld, rules)
	if objective.is_empty():
		return ""
	var days := game.progress.get_days_left(game.overworld, rules)
	if days <= 0:
		return "%s: LAST DAY" % objective["title"]
	return "%s: %d %s left (until day %d)" % [objective["title"], days, "day" if days == 1 else "days", game.overworld.day + days]


## The line about the main objective and its color.
func _refresh_deadline() -> void:
	var game := GameManager.game
	deadline_label.text = "" if game == null or view.rules == null else describe_deadline(game, view.rules)
	deadline_label.visible = deadline_label.text != ""
	if not deadline_label.visible:
		return
	var is_close := game.progress.get_days_left(game.overworld, view.rules) <= view.rules.deadline_warning_days
	deadline_label.theme_type_variation = &"WarningLabel" if is_close else &""


## Shows the tooltip of the map object under a screen position, or hides it when there is none.
func hover_at(screen_position: Vector2) -> void:
	var object_id := view.object_at_screen(screen_position)
	if object_id == -1:
		hide_tooltip()
		return
	view.point_at_group(object_id)
	if object_id != _hovered_id:
		_hovered_id = object_id
		var info := describe_object(view.state.objects[object_id], GameManager.get_content(), GameManager.game)
		tooltip_name.text = info["name"]
		tooltip_threat.text = info["threat"]
		tooltip_threat.visible = info["threat"] != ""
		tooltip_leader.text = describe_leader(EnemyArmy.ids_from(view.state.objects[object_id]), GameManager.get_content())
		tooltip_leader.visible = tooltip_leader.text != ""
		tooltip_march.text = ""
		if view.state.marches.has(object_id):
			tooltip_march.text = describe_march(view.state.marches[object_id], view.state.objects[object_id], GameManager.get_content())
		tooltip_march.visible = tooltip_march.text != ""
		tooltip_gives.text = info["gives"]
		tooltip_gives.visible = info["gives"] != ""
		tooltip_stars.visible = info["stars"] > 0
		tooltip_stars.show_stars(info["stars"])
		tooltip.show()
		tooltip.reset_size()
	var window := get_viewport().get_visible_rect().size
	var target := screen_position + TOOLTIP_OFFSET
	# Flip to the other side of the mouse instead of leaving the window.
	if target.x + tooltip.size.x > window.x:
		target.x = screen_position.x - TOOLTIP_OFFSET.x - tooltip.size.x
	if target.y + tooltip.size.y > window.y:
		target.y = screen_position.y - TOOLTIP_OFFSET.y - tooltip.size.y
	tooltip.position = target.max(Vector2.ZERO).round()


func hide_tooltip() -> void:
	_hovered_id = -1
	tooltip.hide()
	if view != null:
		view.point_at_group(-1)


## The tooltip's lines about how an enemy group moves and what it has noticed (4j.2).
static func describe_march(march: EnemyMarch, entry: Dictionary, content: Content) -> String:
	var lines: PackedStringArray = []
	if march.is_guard:
		lines.append("Guards this place and does not chase")
	else:
		var mov := EnemyMarch.slowest_mov(EnemyArmy.ids_from(entry), content.units)
		lines.append("Speed %d, can walk %s / %s today" % [mov, format_stamina(march.get_points(mov, content.rules)),
			format_stamina(EnemyMarch.full_points(mov, content.rules))])
		match march.mode:
			EnemyMarch.Mode.CHASING:
				lines.append("Chasing you, %s from home" % format_stamina(march.pos.distance_to(march.home)))
			EnemyMarch.Mode.GOING_HOME:
				lines.append("Going home, %s away" % format_stamina(march.pos.distance_to(march.home)))
			_:
				lines.append("Home: here")
	lines.append("Notices you within %s" % format_stamina(content.rules.notice_range[EnemyMarch.MAP]))
	if march.meter.value > 0.0:
		lines.append("Has noticed you: %d%%" % roundi(march.meter.value * 100.0))
	return "\n".join(lines)


## The tooltip's lines about the enemy commander of an army, its passives and its spells (4k). Empty without one.
static func describe_leader(enemy_ids: Array[StringName], content: Content) -> String:
	var lines: PackedStringArray = []
	var seen: Dictionary[StringName, bool] = {}
	for enemy_id in enemy_ids:
		if seen.has(enemy_id):
			continue
		seen[enemy_id] = true
		var type := content.units.get_by_id(enemy_id) as UnitTypeData
		if type == null or type.kind != Ids.UNIT_KIND_ENEMY_COMMANDER:
			continue
		lines.append("Led by: %s" % type.display_name)
		if not type.hero_classes.is_empty():
			lines.append(type.get_class_title())
		var leader := StackState.from_type(-1, type, Ids.SIDE_ENEMY, 1)
		var passives: PackedStringArray = []
		for line in UnitSheet.passive_lines(type):
			passives.append(UnitSheet.STAR + line)
		for line in passives + UnitSheet.spell_lines(leader, content.rules, false):
			lines.append(UnitSheet.break_lines(line, LEADER_WIDTH))
	return "\n".join(lines)


## The tooltip's text for one map object: {"name", "threat" (enemy groups and encounters in a running game, else ""),
## "gives", "stars" (encounters, else 0)}.
static func describe_object(entry: Dictionary, content: Content, game: GameState) -> Dictionary:
	var info := {"name": "", "threat": "", "gives": "", "stars": 0}
	match entry["type"]:
		Ids.OBJECT_ENEMY_GROUP:
			var names: PackedStringArray = []
			var enemy_ids := EnemyArmy.ids_from(entry)
			for enemy_id in enemy_ids:
				var definition := content.units.get_by_id(enemy_id) as UnitTypeData
				if not names.has(definition.display_name):
					names.append(definition.display_name)
			info["name"] = ", ".join(names)
			var threat := OverworldView.threat_of(enemy_ids, content, game)
			if threat != &"":
				info["threat"] = "Threat: %s" % THREAT_NAMES[threat]
			info["gives"] = "Victory gives loot or gold"
		Ids.OBJECT_ENCOUNTER:
			var encounter := content.encounters.get_by_id(StringName(entry["encounter_id"])) as EncounterData
			info["name"] = encounter.title
			info["stars"] = encounter.stars
			var threat := OverworldView.threat_of(EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army}), content, game)
			if threat != &"":
				info["threat"] = "Threat: %s" % THREAT_NAMES[threat]
		Ids.OBJECT_DUNGEON_ENTRANCE:
			var layout := DungeonData.load_file(DungeonData.path_for(StringName(entry["dungeon_id"])))
			info["name"] = layout.display_name
			info["gives"] = "A place to explore on foot, with treasure at the end"
		Ids.OBJECT_TOWN:
			info["name"] = Visuals.place_name(Ids.OBJECT_TOWN)
			info["gives"] = "Recruit, buy abilities and heal"
		Ids.OBJECT_LANDMARK:
			info["name"] = entry["name"]
			info["gives"] = entry["text"]
		Ids.OBJECT_RED_CASTLE:
			info["name"] = Visuals.place_name(Ids.OBJECT_RED_CASTLE)
			var allies: Array[StackState] = []
			if game != null:
				allies = FactionAllies.make_stacks(game.progress.factions, content)
			var threat := OverworldView.threat_of(EnemyArmy.ids_from(entry), content, game, allies)
			if threat != &"":
				info["threat"] = "Threat: %s" % THREAT_NAMES[threat]
			info["gives"] = "The final battle"
	return info


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_C:
			toggle_cards()
			get_viewport().set_input_as_handled()
		KEY_I, KEY_G:
			toggle_inventory()
			get_viewport().set_input_as_handled()
		KEY_B:
			toggle_base()
			get_viewport().set_input_as_handled()
		KEY_X:
			toggle_sneaking()
			get_viewport().set_input_as_handled()
		KEY_T:
			toggle_army()
			get_viewport().set_input_as_handled()
		KEY_F:
			toggle_tactics()
			get_viewport().set_input_as_handled()


## Connects to a view: refreshes when its state changes and shows the input's feedback lines.
func bind(new_view: OverworldView) -> void:
	view = new_view
	view.state_changed.connect(refresh)
	view.state_changed.connect(hide_tooltip) # the object or its threat may have changed
	view.mouse_input.message.connect(show_message)
	view.said.connect(show_message)
	refresh()


## Redraws every number from the state.
func refresh() -> void:
	if view == null or view.state == null:
		return
	var state := view.state
	var per_day: int = OverworldNav.daily_stamina(view.rules, view.commander) if view.rules != null else int(state.stamina)
	stamina_label.text = "Stamina %s / %d" % [format_stamina(state.stamina), per_day]
	end_day_button.text = "Day %d: End Day" % state.day
	gold_label.text = "Gold %d" % state.get_resource(Ids.RESOURCE_GOLD)
	resources_panel.tooltip_text = "" if GameManager.game == null or view.rules == null \
		else "Gold: %s" % BaseScreen.describe_income(GameManager.game, view.rules)
	var goal := "" if GameManager.game == null else describe_goal(GameManager.game.progress, state)
	goal_label.text = goal
	_refresh_deadline()
	goal_panel.visible = goal != "" or deadline_label.visible
	goal_panel.reset_size()
	_refresh_commander()
	_refresh_sneaking()
	_refresh_base()
	_refresh_army_button()
	if army_screen.visible:
		army_screen.refresh()
	if tactics_screen.visible:
		tactics_screen.refresh()
	if inventory_screen.visible:
		inventory_screen.refresh()


## Without a running game there is no commander: only the stamina line shows.
func _refresh_commander() -> void:
	var game := GameManager.game
	var has_commander := game != null and game.commander != null
	for node: Control in [commander_portrait, commander_level_label, commander_hp_label]:
		node.visible = has_commander
	if not has_commander:
		return
	var commander := game.commander
	commander_portrait.texture = Portraits.load_for(commander.type.portrait)
	commander_portrait.tooltip_text = "%s, %s" % [commander.type.display_name, commander.type.get_class_title()]
	commander_level_label.text = "Level %d   Speed %d" % [commander.level, commander.get_speed()]
	commander_hp_label.text = "HP %d / %d" % [commander.current_hp, commander.get_max_hp(GameManager.get_content().rules)]


## The feedback line; an empty text hides it.
func show_message(text: String) -> void:
	message_label.text = text
	message_box.visible = text != ""
	message_box.reset_size()
	message_box.position.x = (get_viewport().get_visible_rect().size.x - message_box.size.x) / 2.0


func _on_end_day_pressed() -> void:
	var game := GameManager.game
	if game != null and view.rules != null and not view.is_arriving() and _warned_day != view.state.day \
			and game.progress.get_days_left(view.state, view.rules) == 0:
		_warned_day = view.state.day
		show_message("This is the last day for: %s. Press End Day again to give up, the game is then lost."
			% game.progress.get_objective(view.state, view.rules)["title"])
		Audio.play(&"error")
		return
	var gold := view.state.get_resource(Ids.RESOURCE_GOLD)
	var result := view.end_day()
	if not result.ok:
		show_message("Cannot end the day")
		Audio.play(&"error")
		return
	if game != null and view.rules != null and game.is_out_of_time(view.rules):
		return # the game over screen has taken over
	Audio.play(&"end_day")
	var text := "%s, +%d gold" % [describe_day_events(result.events), view.state.get_resource(Ids.RESOURCE_GOLD) - gold]
	if game != null and view.rules != null and game.progress.get_days_left(view.state, view.rules) <= view.rules.deadline_warning_days:
		text += ". %s" % describe_deadline(game, view.rules)
	show_message(text)


## Stamina for display, to one decimal: 17.55 -> "17.6", 4.0 -> "4".
static func format_stamina(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	return "%d" % roundi(rounded) if is_equal_approx(rounded, roundf(rounded)) else "%.1f" % rounded


## One line about an End Day: the new day, and the chases that ended in the night.
static func describe_day_events(events: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for event in events:
		match event["type"]:
			OverworldState.EVENT_DAY_STARTED:
				parts.append("Day %d begins" % event["day"])
	if events.any(func(event: Dictionary) -> bool: return event["type"] == OverworldState.EVENT_CHASE_ENDED):
		parts.append("the enemies after you went home")
	return ", ".join(parts)
