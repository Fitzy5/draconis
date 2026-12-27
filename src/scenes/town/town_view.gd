class_name TownView
extends Node3D
## The player's town, the base, walked in first person (FpController). Every building of the Settlement stands around the
## campfire as TownBuilding, bigger with each level; one that is not built is a staked-out plot with a sign. The heroes sit
## at the fire and the army is drawn up beside the road (TownPerson).
## E on a building opens the base screen on what it is for, on a plot the Town tab, where it can be built; what was bought
## is seen at once. Walking into the gate emits gate_reached, and GameManager goes back to the overworld.
## It holds no rules and is not saved: the game stays on the overworld, on the base's tile. G or I opens the inventory.

signal gate_reached

const HALF_SIZE := 22.0 ## From the middle to the palisade, in metres.
const WALL_PIECE := 4.0 ## Length of one piece of the palisade; the gate takes the place of the middle one.
const WALL_HEIGHT := 3.4
const USE_RANGE := 4.0 ## Metres from the eyes to what E can use.
const START := Vector3(0.0, 0.0, 18.5)
const GATE_DEPTH := 1.3 ## This close to the gate the player leaves.
const FIRE := Vector3(0.0, 0.0, 2.0)
const STEP_SOUND_EVERY := 2.0 ## Metres walked from one step sound to the next.
## Building id -> where it stands. All of them face the fire.
const PLACES: Dictionary[StringName, Vector3] = {
	Ids.BUILDING_TOWN_HALL: Vector3(0.0, 0.0, -15.0),
	Ids.BUILDING_ARCANE_TOWER: Vector3(-14.0, 0.0, -9.5),
	Ids.BUILDING_TEMPLE: Vector3(14.0, 0.0, -10.0),
	Ids.BUILDING_BARRACKS: Vector3(-15.0, 0.0, 4.5),
	Ids.BUILDING_EQUIPMENT_SHOP: Vector3(15.0, 0.0, 4.5),
}
const HERO_CIRCLE := 3.3 ## Metres from the fire.
const LEO_ANGLE := -0.35 ## Leo stands on the near side of the same circle, to the right.
const FIGURES_PER_STACK := 3 ## At most.
const STACK_SPOTS: Array[Vector3] = [ ## Beside the road, in the order the stacks joined.
	Vector3(-4.5, 0.0, 12.0), Vector3(4.5, 0.0, 12.0), Vector3(-8.5, 0.0, 12.0), Vector3(8.5, 0.0, 12.0),
	Vector3(-4.5, 0.0, 16.0), Vector3(4.5, 0.0, 16.0), Vector3(-8.5, 0.0, 16.0), Vector3(8.5, 0.0, 16.0),
]
const SKY := {"top": &"sky_top", "horizon": &"sky_horizon", "fog": &"fog", "sun": &"sun", "energy": 2.4}

var game: GameState
var base_screen: BaseScreen
var inventory_screen: InventoryScreen
var buildings: Dictionary[StringName, TownBuilding] = {}
var looked_at: DungeonUsable ## What the player looks at from close by, or null.

var _people: Node3D
var _people_shown := [] ## What _people was built from.
var _left := false
var _since_step := 0.0
var _stepped_from := START

@onready var player: FpController = $Player
@onready var summary_label: Label = %SummaryLabel
@onready var prompt_label: Label = %PromptLabel


func _ready() -> void:
	($WorldLight as WorldLight).open_sky(SKY)
	_add_panels()
	add_child(TownShapes.surroundings(HALF_SIZE, WALL_PIECE, WALL_HEIGHT))
	add_child(TownShapes.fireplace(FIRE))
	_add_bounds()
	player.place(START, 0.0)
	if game == null:
		GameManager.attach_town(self)
	else:
		show_town(game)


func show_town(new_game_state: GameState) -> void:
	game = new_game_state
	refresh()
	PlaceSound.recruit(game.overworld.region_at(game.overworld.get_party_tile()))


## Builds what has changed: buildings with another level, and the people when the army is another one.
func refresh() -> void:
	var content := GameManager.get_content()
	for building: BuildingData in content.buildings.get_all():
		var level := game.settlement.get_level(building.id)
		if not buildings.has(building.id):
			var node := TownBuilding.new()
			node.name = String(building.id).to_pascal_case()
			node.position = PLACES[building.id]
			node.rotation.y = _yaw_to(node.position, FIRE)
			add_child(node)
			buildings[building.id] = node
		buildings[building.id].show_building(building, level)
	var army := game.army.champions.map(func(hero: StackState) -> StringName: return hero.type.id)
	army.append_array(game.army.stacks.map(func(stack: StackState) -> Array: return [stack.type.id, stack.count]))
	if _people == null or army != _people_shown:
		_people_shown = army
		_place_people()
	summary_label.text = "Town level %d · Gold %d · %s" % [game.settlement.get_town_level(),
		game.overworld.get_resource(Ids.RESOURCE_GOLD), BaseScreen.describe_income(game, content.rules)]


func use_looked_at() -> void:
	if player.frozen or _left or not looked_at is TownBuilding:
		return
	_free_mouse()
	base_screen.open(game, GameManager.get_content())
	base_screen.show_building((looked_at as TownBuilding).building_id)


func toggle_inventory() -> void:
	if inventory_screen.visible:
		inventory_screen.close()
	elif not player.frozen and not _left:
		_free_mouse()
		inventory_screen.open(game, GameManager.get_content())


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_E:
			use_looked_at()
		KEY_I, KEY_G:
			toggle_inventory()
		_:
			return
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if game == null or _left:
		return
	looked_at = null if player.frozen else player.find_usable(USE_RANGE)
	prompt_label.text = looked_at.get_prompt() if looked_at != null else ""
	_since_step += Vector2(player.position.x - _stepped_from.x, player.position.z - _stepped_from.z).length()
	_stepped_from = player.position
	if _since_step >= STEP_SOUND_EVERY:
		_since_step = 0.0
		Audio.play(&"step_road")
	if absf(player.position.x) < WALL_PIECE / 2.0 and player.position.z > HALF_SIZE - GATE_DEPTH:
		_left = true
		Audio.play(&"door_exit")
		gate_reached.emit()


func _add_panels() -> void:
	var panels := PanelLayer.new()
	panels.name = "Panels"
	$Hud.add_child(panels)
	base_screen = (load("res://src/scenes/ui/base_screen.tscn") as PackedScene).instantiate()
	base_screen.can_walk_in = false
	panels.add_child(base_screen)
	base_screen.bought.connect(refresh)
	base_screen.closed.connect(_on_panel_closed)
	inventory_screen = (load("res://src/scenes/ui/inventory_screen.tscn") as PackedScene).instantiate()
	panels.add_child(inventory_screen)
	inventory_screen.closed.connect(_on_panel_closed)


## The player stands still while a panel is open.
func _free_mouse() -> void:
	player.frozen = true
	player.velocity = Vector3.ZERO
	if player.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_panel_closed() -> void:
	player.frozen = false
	if player.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The ground, the four walls and the fire the player cannot walk through.
func _add_bounds() -> void:
	var length := HALF_SIZE * 2.0
	_add_solid(Vector3(length, 1.0, length), Vector3(0.0, -0.5, 0.0))
	for side: float in [-1.0, 1.0]:
		_add_solid(Vector3(1.0, WALL_HEIGHT, length), Vector3(side * (HALF_SIZE + 0.5), WALL_HEIGHT / 2.0, 0.0))
		_add_solid(Vector3(length, WALL_HEIGHT, 1.0), Vector3(0.0, WALL_HEIGHT / 2.0, side * (HALF_SIZE + 0.5)))
	_add_solid(Vector3(1.6, 1.0, 1.6), FIRE + Vector3(0.0, 0.5, 0.0))


func _add_solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)


func _place_people() -> void:
	if _people != null:
		_people.queue_free()
	_people = Node3D.new()
	_people.name = "People"
	add_child(_people)
	var heroes := game.army.champions
	for i in heroes.size():
		# Around the far side of the fire, so that they look at whoever comes in through the gate.
		var angle := PI * (i + 0.5) / heroes.size()
		var spot := FIRE + Vector3(cos(angle), 0.0, -sin(angle)) * HERO_CIRCLE
		_add_person(heroes[i].type.id, heroes[i].type.display_name, spot, _yaw_to(spot, FIRE), heroes[i].type.size)
	var leo_spot := FIRE + Vector3(cos(LEO_ANGLE), 0.0, -sin(LEO_ANGLE)) * HERO_CIRCLE
	_add_person(&"leo", "Leo", leo_spot, _yaw_to(leo_spot, FIRE)) # he has no unit type: the story only
	for i in mini(game.army.stacks.size(), STACK_SPOTS.size()):
		var stack := game.army.stacks[i]
		var out := signf(STACK_SPOTS[i].x)
		for row in mini(stack.count, FIGURES_PER_STACK):
			var spot := STACK_SPOTS[i] + Vector3(out * 0.9 * (row % 2), 0.0, 1.1 * (row - 1))
			_add_person(stack.type.id, "%s × %d" % [stack.type.display_name, stack.count], spot, -out * PI / 2.0,
				stack.type.size)


func _add_person(look_id: StringName, line: String, at: Vector3, yaw: float, size := 1) -> void:
	var person := TownPerson.new()
	person.setup(look_id, line, size)
	person.position = at
	person.rotation.y = yaw
	_people.add_child(person, true)


## The turn of a model that faces +z so that it looks from one spot to another.
static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)
