extends MenuOverlay
## Autoload "StoryMenu" (M22-T7): the encounter, reward and story panels, one at a time over the overworld or a dungeon.
## GameManager decides which one and when (show_next_panel); this shows it and says when it is closed.

## The player took the find or the gold of a battle: whatever shows the gold or the army's power must follow.
signal loot_chosen(loot: GameState.Loot)

@onready var encounter_panel: EncounterPanel = %EncounterPanel
@onready var reward_panel: RewardPanel = %RewardPanel
@onready var story_panel: StoryPanel = %StoryPanel

var _when_closed := Callable() ## Called once the panel shown has closed.


func _ready() -> void:
	super()
	for panel: FloatingPanel in [encounter_panel, reward_panel, story_panel]:
		panel.closed.connect(_on_closed)
	reward_panel.loot_chosen.connect(loot_chosen.emit)


## The choice before an encounter's fight. `when_chosen` gets true for Step in and false for Walk on.
func open_encounter(encounter: EncounterData, game: GameState, content: Content, when_chosen: Callable) -> void:
	_show(func() -> void: when_chosen.call(encounter_panel.stepped_in))
	encounter_panel.open(encounter, game, content)
	_fit(encounter_panel)


## The choice before a dungeon, town or other place, answered like open_encounter.
func open_place(layout: DungeonData, game: GameState, content: Content, when_chosen: Callable) -> void:
	_show(func() -> void: when_chosen.call(encounter_panel.stepped_in))
	encounter_panel.open_place(layout, game, content)
	_fit(encounter_panel)


## What a won battle gave, and the choice between its find and gold.
func open_reward(loot: GameState.Loot, game: GameState, content: Content, when_closed: Callable) -> void:
	_show(when_closed)
	reward_panel.open(loot, game, content)
	_fit(reward_panel)


func open_story(beat: StoryBeatData, when_closed: Callable) -> void:
	_show(when_closed)
	story_panel.open(beat)
	_fit(story_panel)


## Takes everything down without a word to anybody (the game was dropped or replaced).
func dismiss() -> void:
	if not is_open():
		return
	_when_closed = Callable()
	for panel: FloatingPanel in [encounter_panel, reward_panel, story_panel]:
		panel.hide()
	_lower()


func _show(when_closed: Callable) -> void:
	dismiss()
	_when_closed = when_closed
	_raise()


## Wrapped text knows its height only after its first layout; without this the panel keeps empty room at the bottom.
func _fit(panel: FloatingPanel) -> void:
	if not get_tree().process_frame.is_connected(panel.reset_size): # two story moments can follow each other in one frame
		get_tree().process_frame.connect(panel.reset_size, CONNECT_ONE_SHOT)


func _on_closed() -> void:
	var when_closed := _when_closed
	_when_closed = Callable()
	_lower()
	if when_closed.is_valid():
		when_closed.call()
