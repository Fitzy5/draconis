class_name PartyPanels
extends Node
## The three screens about the player's side, wherever the party is (map, dungeon, town): the inventory (I or G), the army (T) and
## the character screen of the commander (C). It makes them in a PanelLayer and keeps them up to date with each other. The inventory
## and the army can be open side by side.

signal changed ## Equipment moved, a stack was split or joined, or a trait was picked.
signal all_closed ## The last open panel of the layer was closed.

const INVENTORY: PackedScene = preload("res://src/scenes/ui/inventory_screen.tscn")
const ARMY: PackedScene = preload("res://src/scenes/ui/army_screen.tscn")
const CHARACTER: PackedScene = preload("res://src/scenes/ui/character_screen.tscn")

var inventory_screen: InventoryScreen
var army_screen: ArmyScreen
var character_screen: CharacterScreen
var _layer: PanelLayer


static func add_to(layer: PanelLayer) -> PartyPanels:
	var party := PartyPanels.new()
	party.name = "PartyPanels"
	party._layer = layer
	party.inventory_screen = INVENTORY.instantiate()
	party.army_screen = ARMY.instantiate()
	party.character_screen = CHARACTER.instantiate()
	for panel: FloatingPanel in [party.inventory_screen, party.army_screen, party.character_screen]:
		layer.add_child(panel)
		panel.closed.connect(party._on_closed)
	party.inventory_screen.inventory_changed.connect(party._on_changed)
	party.army_screen.army_changed.connect(party._on_changed)
	layer.add_child(party)
	return party


## The screen a key opens, or null.
func panel_for(key: Key) -> FloatingPanel:
	match key:
		KEY_I, KEY_G:
			return inventory_screen
		KEY_T:
			return army_screen
		KEY_C:
			return character_screen
	return null


func open(panel: FloatingPanel, game: GameState, content: Content) -> void:
	if panel == inventory_screen:
		inventory_screen.open(game, content)
	elif panel == army_screen:
		army_screen.open(game, content)
	else:
		character_screen.open(game, content)


## The screens that are open show the game as it is now.
func refresh() -> void:
	if inventory_screen.visible:
		inventory_screen.refresh()
	if army_screen.visible:
		army_screen.refresh()
	if character_screen.visible:
		character_screen.refresh()


func _on_changed() -> void:
	refresh()
	changed.emit()


func _on_closed() -> void:
	if _layer.get_open_panels().is_empty():
		all_closed.emit()
