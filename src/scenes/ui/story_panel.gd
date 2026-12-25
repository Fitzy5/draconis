class_name StoryPanel
extends FloatingPanel
## One story moment (ROADMAP 4d.3): a title and a short text, read once. StoryMenu puts it on screen.

@onready var text_label: Label = %Text
@onready var continue_button: Button = %ContinueButton


func _ready() -> void:
	super()
	continue_button.pressed.connect(close)


func open(beat: StoryBeatData) -> void:
	title = beat.title
	text_label.text = beat.text
	open_panel()
