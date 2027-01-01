class_name OverworldHud
extends CanvasLayer
## Overworld heads-up display (M20-T3, layout in ROADMAP 4c.8), small pieces in the corners: the commander's
## portrait with bars for HP and stamina (top left), the minimap with the big End Day button and the day number under it (top
## right), the gold beside them, a row of buttons with only an icon (bottom left), a feedback line at the bottom, and a small tooltip
## over the map object under the mouse. It only shows OverworldState and asks OverworldView to end the day.
## The Character (C), Army (T) and Inventory (I or G) buttons open and close the screens of PartyPanels. Panels live in the PanelLayer, which handles Esc.
## The Tactics button (or F) does the same for the tactics panel with the formations.
## The Base button (or B) does the same for the base screen (4g), which also opens when the party visits the base. The
## camera shows the base while it is open; walking on closes it.
## The Sneak button (or X) makes the party sneak: walking costs more stamina and enemies notice it less (4j.1). The army's
## stealth stands under the stamina. Icons (Glyph) stand for words; tooltips say what they mean.
## F1 opens the box for cheat codes (CheatPanel).
## The current main objective and the days left for it stand at the top, in the warning color when they are few; the goal on the road
## to the city (the red_castle object) is its tooltip. A region's name shows there for a moment when the party walks into it (M16-T3). On its last day End Day asks first, because the game would be lost.

const NO_MOUSE := Vector2(-1.0, -1.0) ## No mouse position seen yet, or the mouse left the window.
const BANNER_SECONDS := 2.0 ## How long a region's name stays before it fades.
const BANNER_FADE := 0.6
const LEADER_WIDTH := 64 ## Characters in one line of the tooltip about an enemy commander.
const CHEATS: PackedScene = preload("res://src/scenes/ui/cheat_panel.tscn")
const TOOLTIP_OFFSET := Vector2(18.0, 18.0) ## From the mouse to the tooltip's corner.

var view: OverworldView
var party: PartyPanels
var character_screen: CharacterScreen ## Of `party`, like the next two.
var army_screen: ArmyScreen
var inventory_screen: InventoryScreen
var cheat_panel: CheatPanel
var _mouse := NO_MOUSE
var _warned_day := 0 ## The day on which End Day has warned that it would lose the game.
var _hovered_id := -1 ## Object the tooltip describes, -1 when it is hidden.
var _region_name := "" ## The region last announced.
var _banner_tween: Tween

@onready var goal_panel: PanelContainer = %GoalPanel
@onready var goal_label: IconLine = %GoalLabel
@onready var region_banner: Label = %RegionBanner
@onready var stamina_bar: StatBar = %Stamina
@onready var resources_panel: PanelContainer = %Resources
@onready var gold_label: IconLine = %GoldLabel
@onready var message_box: PanelContainer = %Message
@onready var message_label: Label = %MessageLabel
@onready var menu_button: Button = %MenuButton
@onready var tooltip: PanelContainer = %Tooltip
@onready var tooltip_name: Label = %TooltipName
@onready var tooltip_portrait: TextureRect = %TooltipPortrait ## Of the leader of an enemy army.
@onready var tooltip_army: HFlowContainer = %TooltipArmy
@onready var tooltip_threat: IconLine = %TooltipThreat
@onready var tooltip_leader: IconLine = %TooltipLeader
@onready var tooltip_march: IconLine = %TooltipMarch
@onready var tooltip_gives: IconLine = %TooltipGives
@onready var tooltip_stars: StarRow = %TooltipStars
@onready var minimap: Minimap = %Minimap
@onready var end_day_button: Button = %EndDayButton
@onready var character_button: Button = %CharacterButton
@onready var army_button: Button = %ArmyButton
@onready var tactics_button: Button = %TacticsButton
@onready var tactics_screen: TacticsScreen = %TacticsScreen
@onready var base_button: Button = %BaseButton
@onready var base_screen: BaseScreen = %BaseScreen
@onready var sneak_button: Button = %SneakButton
@onready var inventory_button: Button = %InventoryButton
@onready var commander_panel: PanelContainer = %CommanderPanel
@onready var commander_portrait: TextureRect = %CommanderPortrait
@onready var commander_stats: IconLine = %CommanderStats
@onready var commander_hp_bar: StatBar = %CommanderHp


func _ready() -> void:
	end_day_button.pressed.connect(_on_end_day_pressed)
	party = PartyPanels.add_to(%Panels as PanelLayer)
	character_screen = party.character_screen
	army_screen = party.army_screen
	inventory_screen = party.inventory_screen
	cheat_panel = CHEATS.instantiate()
	%Panels.add_child(cheat_panel)
	cheat_panel.cheated.connect(_on_cheated)
	character_button.pressed.connect(toggle_party.bind(character_screen))
	menu_button.pressed.connect(PauseMenu.open) # Esc does the same when there is nothing else to close
	base_button.pressed.connect(toggle_base)
	base_screen.bought.connect(_on_bought)
	base_screen.opened.connect(func() -> void: view.show_base(base_screen.get_rect().end.x))
	base_screen.closed.connect(func() -> void: view.camera_rig.leave_place())
	army_button.pressed.connect(toggle_party.bind(army_screen))
	party.changed.connect(_on_party_changed)
	tactics_button.pressed.connect(toggle_tactics)
	inventory_button.pressed.connect(toggle_party.bind(inventory_screen))
	sneak_button.pressed.connect(toggle_sneaking)


## Opens or closes the character, army or inventory screen on the running game (nothing when there is no game or in a battle).
func toggle_party(panel: FloatingPanel) -> void:
	if panel.visible:
		panel.close()
	elif GameManager.game == null or GameManager.is_fighting():
		show_message("No %s: no game is running" % panel.title.to_lower())
	else:
		party.open(panel, GameManager.game, GameManager.get_content())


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


## The path on screen is worked out again: it costs more or less now.
func toggle_sneaking() -> void:
	if view.state == null or view.is_arriving():
		_refresh_sneaking() # the button has switched itself
		return
	view.state.is_sneaking = not view.state.is_sneaking
	_refresh_sneaking()
	if view.mouse_input.preview.is_empty():
		show_message("Sneaking" if view.state.is_sneaking else "No longer sneaking")
	else:
		view.mouse_input.refresh_preview()


func _refresh_sneaking() -> void:
	var is_sneaking := view.state != null and view.state.is_sneaking
	sneak_button.set_pressed_no_signal(is_sneaking)
	commander_stats.visible = view.commander != null and view.rules != null
	if commander_stats.visible:
		commander_stats.show_text("Lv %d  %s%d  %s%d" % [view.commander.level, Glyph.SPEED, view.commander.get_speed(),
			Glyph.STEALTH, roundi(view.army.get_stealth(view.commander, Ids.ARENA_OVERWORLD, view.rules))])


## Gear, a stack or a trait changed the army's power: the HUD, the open panels and the threat flags follow.
func _on_party_changed() -> void:
	view.refresh_objects()
	view.state_changed.emit()


func _on_cheated(text: String) -> void:
	_on_party_changed()
	show_message(text)
	Audio.play(&"level_up")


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


## "2" next to the icon while two stacks have a trait to pick.
func _refresh_army_button() -> void:
	var waiting := 0
	if view.army != null and view.rules != null:
		waiting = view.army.stacks.filter(func(stack: StackState) -> bool: return stack.has_open_trait(view.rules)).size()
	army_button.text = "" if waiting == 0 else str(waiting)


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


## The line at the top: the main objective with the days left, or else the goal on the road.
func _refresh_goal() -> void:
	var game := GameManager.game
	var road := "" if game == null else describe_goal(game.progress, view.state)
	var objective := {} if game == null or view.rules == null else game.progress.get_objective(view.state, view.rules)
	goal_panel.visible = road != "" or not objective.is_empty()
	if objective.is_empty():
		goal_label.hint = ""
		goal_label.show_text("%s %s" % [Glyph.GOAL, road])
	else:
		var days := game.progress.get_days_left(view.state, view.rules)
		goal_label.hint = "%s\n%s" % [describe_deadline(game, view.rules), road]
		goal_label.show_text("%s %s  %s%d" % [Glyph.GOAL, objective["title"], Glyph.DAYS, maxi(days, 0)],
			Palette.shared().menu_bad if days <= view.rules.deadline_warning_days else Color.TRANSPARENT)
	goal_panel.reset_size()


## Shows the tooltip of the map object under a screen position, or hides it when there is none.
func hover_at(screen_position: Vector2) -> void:
	var object_id := view.object_at_screen(screen_position)
	if object_id == -1 or _is_scenery(view.state.objects[object_id]):
		hide_tooltip()
		return
	view.point_at_group(object_id)
	if object_id != _hovered_id:
		_hovered_id = object_id
		var info := describe_object(view.state.objects[object_id], GameManager.get_content(), GameManager.game)
		tooltip_name.text = info["name"]
		tooltip_threat.show_text(info["threat"])
		tooltip_threat.visible = info["threat"] != ""
		var enemy_ids := enemies_of(view.state.objects[object_id], GameManager.get_content())
		_show_army(enemy_ids, GameManager.get_content())
		tooltip_leader.show_text(describe_leader(enemy_ids, GameManager.get_content()))
		tooltip_leader.visible = tooltip_leader.plain != ""
		tooltip_march.visible = view.state.marches.has(object_id)
		if tooltip_march.visible:
			tooltip_march.show_text(describe_march(view.state.marches[object_id], view.state.objects[object_id],
				GameManager.get_content()))
		tooltip_gives.show_text(info["gives"], Palette.shared().menu_text_muted)
		tooltip_gives.visible = info["gives"] != ""
		tooltip_stars.visible = info["stars"] > 0
		tooltip_stars.show_stars(info["stars"])
		tooltip.show()
	tooltip.reset_size() # every time: the rows of the army know their height only after the first layout
	var window := get_viewport().get_visible_rect().size
	var target := screen_position + TOOLTIP_OFFSET
	# Flip to the other side of the mouse instead of leaving the window.
	if target.x + tooltip.size.x > window.x:
		target.x = screen_position.x - TOOLTIP_OFFSET.x - tooltip.size.x
	if target.y + tooltip.size.y > window.y:
		target.y = screen_position.y - TOOLTIP_OFFSET.y - tooltip.size.y
	tooltip.position = target.max(Vector2.ZERO).round()


## A landmark that has nothing (left) to take.
static func _is_scenery(entry: Dictionary) -> bool:
	return entry["type"] == Ids.OBJECT_LANDMARK and not entry.has("freed_by") and MapEvent.open_kind(entry) == &""


## The army that has to be fought at a map object, one id per creature; empty for a peaceful one and for a place to explore.
static func enemies_of(entry: Dictionary, content: Content) -> Array[StringName]:
	if entry["type"] == Ids.OBJECT_ENCOUNTER:
		return EnemyArmy.ids_from({EnemyArmy.KEY: (content.encounters.get_by_id(StringName(entry["encounter_id"])) as EncounterData).army})
	return EnemyArmy.ids_from(entry)


## Who leads an army: its enemy commander, else its strongest creature, which is also the figure on the map.
static func leader_of(enemy_ids: Array[StringName], content: Content) -> UnitTypeData:
	var leader: UnitTypeData = null
	for stack in GameState.make_enemy_stacks(enemy_ids, content):
		if stack.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
			return stack.type
		if leader == null or PowerRating.creature_power(stack.type, content.rules) > PowerRating.creature_power(leader, content.rules):
			leader = stack.type
	return leader


## The leader's portrait, and everybody else with their number.
func _show_army(enemy_ids: Array[StringName], content: Content) -> void:
	tooltip_portrait.visible = not enemy_ids.is_empty()
	tooltip_army.visible = not enemy_ids.is_empty()
	for chip in tooltip_army.get_children():
		tooltip_army.remove_child(chip)
		chip.queue_free()
	if enemy_ids.is_empty():
		return
	tooltip_portrait.texture = Portraits.load_for(leader_of(enemy_ids, content).portrait)
	for stack in GameState.make_enemy_stacks(enemy_ids, content):
		if stack.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
			continue
		var chip := UnitFace.chip(stack, content.rules)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var unit_name := Label.new()
		unit_name.name = "Name"
		unit_name.text = stack.type.display_name
		chip.get_child(0).add_child(unit_name)
		tooltip_army.add_child(chip)


func hide_tooltip() -> void:
	_hovered_id = -1
	tooltip.hide()
	if view != null:
		view.point_at_group(-1)


## The tooltip's line about how an enemy group moves and what it has noticed (4j.2), in icons: its speed, how far it can still
## walk today, how far from home it is, and how far it sees with how much of the party it has noticed.
static func describe_march(march: EnemyMarch, entry: Dictionary, content: Content) -> String:
	var parts: PackedStringArray = []
	if march.is_guard:
		parts.append("%s guards" % Glyph.HOME)
	else:
		var mov := EnemyMarch.slowest_mov(EnemyArmy.ids_from(entry), content.units)
		parts.append("%s%d" % [Glyph.SPEED, mov])
		parts.append("%s%s/%s" % [Glyph.STAMINA, format_stamina(march.get_points(mov, content.rules)),
			format_stamina(EnemyMarch.full_points(mov, content.rules))])
		if march.mode in [EnemyMarch.Mode.CHASING, EnemyMarch.Mode.GOING_HOME]:
			parts.append("%s%s" % [Glyph.HOME, format_stamina(march.pos.distance_to(march.home))])
	parts.append("%s%s" % [Glyph.EYE, format_stamina(content.rules.notice_range[EnemyMarch.MAP])])
	if march.mode == EnemyMarch.Mode.CHASING:
		parts.append("chases you")
	elif march.meter.value > 0.0:
		parts.append("%d%%" % roundi(march.meter.value * 100.0))
	return "  ".join(parts)


## The tooltip's lines about the enemy commander of an army, with the names of its passives and of its spells (4k). Empty without one.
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
		for line in UnitSheet.commander_brief(leader).split("\n", false):
			lines.append(UnitSheet.break_lines(line, LEADER_WIDTH))
	return "\n".join(lines)


## The tooltip's text for one map object: {"name", "threat" (enemy groups and encounters in a running game, else ""),
## "gives", "stars" (encounters, else 0)}.
static func describe_object(entry: Dictionary, content: Content, game: GameState) -> Dictionary:
	var info := {"name": "", "threat": "", "gives": "", "stars": 0}
	match entry["type"]:
		Ids.OBJECT_ENEMY_GROUP:
			var enemy_ids := EnemyArmy.ids_from(entry)
			info["name"] = "Enemy army"
			var threat := OverworldView.threat_of(enemy_ids, content, game)
			if threat != &"":
				info["threat"] = Glyph.threat(threat)
		Ids.OBJECT_ENCOUNTER:
			var encounter := content.encounters.get_by_id(StringName(entry["encounter_id"])) as EncounterData
			info["name"] = MapEvent.title_of(encounter, null if game == null else game.army, content)
			info["stars"] = encounter.stars
			var threat := OverworldView.threat_of(EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army}), content, game)
			if threat != &"":
				info["threat"] = Glyph.threat(threat)
		Ids.OBJECT_DUNGEON_ENTRANCE:
			var layout := DungeonData.load_file(DungeonData.path_for(StringName(entry["dungeon_id"])))
			info["name"] = layout.display_name
			info["gives"] = "Explore on foot"
		Ids.OBJECT_TOWN:
			info["name"] = Visuals.place_name(Ids.OBJECT_TOWN)
			info["gives"] = "Recruit, buy, heal"
		Ids.OBJECT_LANDMARK:
			if entry.has("freed_by"):
				info["name"] = "Village"
				info["gives"] = "Held by the enemy"
			elif MapEvent.open_kind(entry) != &"":
				info["name"] = MapEvent.TITLES[MapEvent.open_kind(entry)]
				info["gives"] = describe_event(entry, content)
		Ids.OBJECT_RED_CASTLE:
			info["name"] = Visuals.place_name(Ids.OBJECT_RED_CASTLE)
			var allies: Array[StackState] = []
			if game != null:
				allies = FactionAllies.make_stacks(game.progress.factions, content)
			var threat := OverworldView.threat_of(EnemyArmy.ids_from(entry), content, game, allies)
			if threat != &"":
				info["threat"] = Glyph.threat(threat)
			info["gives"] = "The final battle"
	return info


## What a landmark holds: "200 gold", "Equipment", "8 × Swordsman", "+100 XP".
static func describe_event(entry: Dictionary, content: Content) -> String:
	var key := MapEvent.key_of(entry)
	match key:
		"gold":
			return "%d gold" % entry[key]
		"item":
			return "Equipment, tier %d" % entry[key]
		"xp":
			return "+%d XP" % entry[key]
	var units: PackedStringArray = []
	for type_id: Variant in entry[key]:
		units.append("%d × %s" % [entry[key][type_id], (content.units.get_by_id(StringName(str(type_id))) as UnitTypeData).display_name])
	return ", ".join(units)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var panel := party.panel_for((event as InputEventKey).keycode)
	if panel != null:
		toggle_party(panel)
		get_viewport().set_input_as_handled()
		return
	match (event as InputEventKey).keycode:
		KEY_B:
			toggle_base()
			get_viewport().set_input_as_handled()
		KEY_X:
			toggle_sneaking()
			get_viewport().set_input_as_handled()
		KEY_F:
			toggle_tactics()
			get_viewport().set_input_as_handled()
		KEY_F1:
			if GameManager.game != null and not view.is_arriving():
				cheat_panel.open()
			get_viewport().set_input_as_handled()


## Connects to a view: refreshes when its state changes and shows the input's feedback lines.
func bind(new_view: OverworldView) -> void:
	view = new_view
	minimap.view = view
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
	stamina_bar.show_amount(state.stamina, per_day, format_stamina(state.stamina))
	end_day_button.text = "%d %s" % [state.day, Glyph.TURN]
	gold_label.show_text("%s %d" % [Glyph.GOLD, state.get_resource(Ids.RESOURCE_GOLD)])
	resources_panel.reset_size()
	resources_panel.tooltip_text = "" if GameManager.game == null or view.rules == null \
		else "Gold: %s" % BaseScreen.describe_income(GameManager.game, view.rules)
	_refresh_goal()
	_refresh_commander()
	_refresh_sneaking()
	_refresh_base()
	_refresh_army_button()
	party.refresh()
	if tactics_screen.visible:
		tactics_screen.refresh()


## Without a running game there is no commander: only the stamina shows.
func _refresh_commander() -> void:
	var game := GameManager.game
	var has_commander := game != null and game.commander != null
	commander_portrait.visible = has_commander
	commander_hp_bar.visible = has_commander
	if not has_commander:
		return
	var commander := game.commander
	commander_portrait.texture = Portraits.load_for(commander.type.portrait)
	commander_portrait.tooltip_text = "%s, %s" % [commander.type.display_name, commander.type.get_class_title()]
	commander_hp_bar.show_amount(commander.current_hp, commander.get_max_hp(GameManager.get_content().rules))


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
		show_message("Last day for: %s. Again to give up: the game is then lost."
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
	var text := "%s  %s+%d" % [describe_day_events(result.events), Glyph.GOLD, view.state.get_resource(Ids.RESOURCE_GOLD) - gold]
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
				parts.append("Day %d" % event["day"])
	if events.any(func(event: Dictionary) -> bool: return event["type"] == OverworldState.EVENT_CHASE_ENDED):
		parts.append("the enemies after you gave up")
	return ", ".join(parts)
