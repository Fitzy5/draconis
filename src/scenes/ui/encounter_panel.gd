class_name EncounterPanel
extends FloatingPanel
## The choice before an encounter (ROADMAP 4d.4): its story, who has to be fought and how dangerous they are, and the stars
## of the reward. Step in fights; Walk on, X and Esc leave it for later. StoryMenu puts it on screen.

var stepped_in := false ## The answer, once the panel has closed.

@onready var text_label: Label = %Text
@onready var enemies: HFlowContainer = %Enemies
@onready var threat_label: Label = %Threat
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
	stepped_in = false
	title = encounter.title
	text_label.text = encounter.text
	for chip in enemies.get_children():
		enemies.remove_child(chip)
		chip.queue_free()
	var enemy_ids := EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army})
	for stack in GameState.make_enemy_stacks(enemy_ids, content):
		enemies.add_child(UnitFace.chip(stack))
	var threat := OverworldView.threat_of(enemy_ids, content, game)
	threat_label.text = "Threat: %s" % OverworldHud.THREAT_NAMES[threat]
	threat_label.add_theme_color_override("font_color", OverworldView.THREAT_COLORS[threat])
	stars.show_stars(encounter.stars)
	open_panel()
