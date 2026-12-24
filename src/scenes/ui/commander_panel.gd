class_name CommanderPanel
extends PanelContainer
## The commander at a glance in battle (M11-T4): portrait, HP, Spell Power, Knowledge, energy, and how long
## until the next hand. It only reads BattleState.

const HP_COLOR := Color(0.25, 0.55, 1.0)

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %Name
@onready var hp_bar: ProgressBar = %HpBar
@onready var hp_label: Label = %Hp
@onready var skills_label: Label = %Skills
@onready var energy_label: Label = %Energy
@onready var cycle_label: Label = %Cycle


func _ready() -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = HP_COLOR
	hp_bar.add_theme_stylebox_override("fill", fill)


func show_state(state: BattleState) -> void:
	var stack: StackState = state.stacks.get(state.commander_unit_id)
	visible = stack != null and state.commander != null
	if not visible:
		return
	portrait.texture = Portraits.load_for(stack.type.portrait)
	name_label.text = "%s  Lv %d" % [stack.type.display_name, state.commander.level]
	hp_bar.max_value = stack.type.hp
	hp_bar.value = stack.get_total_hp()
	hp_label.text = "HP %d / %d" % [stack.get_total_hp(), stack.type.hp] if not stack.is_dead() else "Fallen"
	skills_label.text = "SP %d    KN %d" % [state.commander.spell_power, state.commander.knowledge]
	var energy := state.deck.energy if state.deck != null else 0
	energy_label.text = "Energy %d / %d" % [energy, state.commander.get_max_energy(state.rules)]
	var waiting := state.get_cycle_waiting().size()
	cycle_label.text = "New hand in %d %s" % [waiting, "turn" if waiting == 1 else "turns"]
	cycle_label.visible = state.deck != null and not stack.is_dead() and not state.is_battle_over
