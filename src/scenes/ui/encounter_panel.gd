class_name EncounterPanel
extends FloatingPanel
## The choice before an encounter (ROADMAP 4d.4) or a place to explore: its story, who has to be fought and how dangerous
## they are, and the stars of an encounter's reward. Step in fights, or goes into the place; Walk on, X and Esc leave it for
## later. StoryMenu puts it on screen.

var stepped_in := false ## The answer, once the panel has closed.

@onready var text_label: Label = %Text
@onready var enemies: HFlowContainer = %Enemies
@onready var threat_label: Label = %Threat
@onready var reward: Control = %Reward
@onready var stars: StarRow = %Stars
@onready var walk_on_button: Button = %WalkOnButton
@onready var step_in_button: Button = %StepInButton


func _ready() -> void:
	super()
	walk_on_button.pressed.connect(close)
	step_in_button.pressed.connect(func() -> void:
		stepped_in = true
		close())


func open(encounter: EncounterData, game: GameState, content: Content) -> void:
	stars.show_stars(encounter.stars)
	reward.show()
	var armies: Array[Array] = [EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army})]
	_open(encounter.title, encounter.text, armies, game, content)


## A dungeon, town or other place: everybody inside, and the threat of its hardest fight.
func open_place(layout: DungeonData, game: GameState, content: Content) -> void:
	reward.hide()
	var armies: Array[Array] = []
	for fight in layout.encounters:
		armies.append(EnemyArmy.ids_from(fight))
	_open(layout.display_name, layout.text, armies, game, content)


## `armies`: the unit ids of each fight, one per creature.
func _open(new_title: String, text: String, armies: Array[Array], game: GameState, content: Content) -> void:
	stepped_in = false
	title = new_title
	text_label.text = text
	for chip in enemies.get_children():
		enemies.remove_child(chip)
		chip.queue_free()
	var everybody: Array[StringName] = []
	var hardest: Array[StringName] = []
	var most := -1.0
	for army: Array[StringName] in armies:
		everybody.append_array(army)
		var power := PowerRating.stacks_power(GameState.make_enemy_stacks(army, content), content.rules)
		if power > most:
			most = power
			hardest = army
	for stack in GameState.make_enemy_stacks(everybody, content):
		enemies.add_child(UnitFace.chip(stack))
	var threat := OverworldView.threat_of(hardest, content, game)
	threat_label.text = "Threat: %s" % OverworldHud.THREAT_NAMES[threat]
	threat_label.add_theme_color_override("font_color", OverworldView.THREAT_COLORS[threat])
	open_panel()
