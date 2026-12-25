class_name StackState
extends RefCounted
## One stack: a unit type and a count (ROADMAP 4b.4.1), e.g. "24 Swordsmen". Champions and the
## commander are stacks too, with count 1, so the battle, the timeline, damage and the AI handle
## one kind of thing.
##
## HP: `total = (count - 1) * hp + top_hp`. Damage comes off the total; then
## `count = ceil(total / hp)` and `top_hp = total - (count - 1) * hp`. Count 0 = dead.
## Healing restores top_hp first, then brings back creatures lost in this battle only: never above
## start_count, the count when the battle copy was made.
## Between battles (inside Army) a stack has full top_hp and start_count == count.

const ANY_RANGE := 1000 ## get_reach() of a stack that shoots across any battlefield.

var unit_id: int = -1 ## Unique within a battle, given by BattleState. -1 outside a battle.
var type: UnitTypeData ## Read-only definition. In battle a player's unit has its raised stats here (BaseStats).
var unraised_type: UnitTypeData ## The definition before upgrades, banner and passives raised it, null when nothing could.
var side: StringName = Ids.SIDE_HERO ## Ids.SIDE_HERO is the player's side.
var faction: StringName = &"" ## The friendly faction that sent this stack (FactionAllies). Empty = no ally.
var count: int = 0 ## Living creatures, top one included.
var top_hp: int = 0 ## HP of the top creature, 1..type.hp while count > 0.
var start_count: int = 0 ## Count at the start of this battle; healing never goes above it.
var xp: float = 0.0 ## Won battles of a creature stack, the average over its creatures: recruits bring it down (Army).
## The shape the player picked for a piercing stack, one of Ids.SHAPES. Empty until then. get_shape() is what counts.
var shape: StringName = &""
var weapon_element: StringName = &"" ## Element of the magic weapon of its type. Battle only (BaseStats.make_unit).
var weapon_level: int = 0 ## Level of that weapon, 0 without one.
var armor_element: StringName = &"" ## The same for its magic armor.
var armor_level: int = 0
var anchor := Vector2i.ZERO ## The tile its footprint is laid out from (Grid.footprint_tiles). Battle only.
var shots_left: int = 0 ## Ranged shots left this battle (M9-T3). Refilled by copy_for_battle.
var has_retaliated: bool = false ## Struck back since its own last turn (M9-T3).
var ability_uses: Dictionary[StringName, int] = {} ## Ability id -> uses left this battle (M10-T5). Refilled by copy_for_battle.
var has_split: bool = false ## Trait split: this stack is one of the two halves, so it never splits again.
var split_from: int = -1 ## Unit id of the stack this one split off, -1 for any other stack.
var whole_start_count: int = 0 ## Set on the stack that split: its start_count before that.
var turns_taken: int = 0 ## Own turns started in this battle; a turn that goes on after waiting counts once.
var born: int = 0 ## Creatures the special trait `multiply` added. They are in start_count and leave after the battle.
var auras: Dictionary[StringName, TraitData] = {} ## Auras on this stack now, by modifier source (set_auras).
var perks: Dictionary[StringName, int] = {} ## What the commander's skills give this unit in battle (SkillState.apply_to_troop).
var temp_hp: int = 0 ## Lost before real HP, never healed, gone after the battle.
var attacks_made: int = 0 ## Attacks of its own in this battle, retaliations not counted.
var hits_taken: int = 0 ## Attacks and retaliations that hit it in this battle.
var statuses := StatusEffects.new() ## Buffs and debuffs; durations count this stack's own turns.
## Stat modifiers by source id, {"stat": StringName, "add": int, "mult": float}.
var _modifiers: Dictionary[StringName, Array] = {}


## A full stack of `new_count` creatures (count 1 for champions and the commander).
## Returns null (and reports an error) for a missing or invalid-HP type, an unknown side, a count
## below 1, or a champion or commander with a count other than 1.
static func from_type(new_unit_id: int, definition: UnitTypeData, new_side: StringName, new_count: int) -> StackState:
	if definition == null or definition.hp < 1:
		push_error("StackState.from_type: stack %d needs a unit type with hp of at least 1" % new_unit_id)
		return null
	if not Ids.SIDES.has(new_side):
		push_error("StackState.from_type: unknown side '%s' for stack %d" % [new_side, new_unit_id])
		return null
	if new_count < 1:
		push_error("StackState.from_type: count must be at least 1 (got %d for %s)" % [new_count, definition.id])
		return null
	if definition.kind != Ids.UNIT_KIND_CREATURE and new_count != 1:
		push_error("StackState.from_type: a %s always has count 1 (got %d for %s)"
			% [definition.kind, new_count, definition.id])
		return null
	var stack := StackState.new()
	stack.unit_id = new_unit_id
	stack.type = definition
	stack.side = new_side
	stack.count = new_count
	stack.top_hp = definition.hp
	stack.start_count = new_count
	stack.shots_left = definition.shots
	stack._refill_abilities()
	return stack


## A battle copy: same type, side, count and top_hp; start_count = count, shots and ability uses full,
## no statuses, not split.
## Changing the copy never changes this stack.
func copy_for_battle() -> StackState:
	var copy := StackState.new()
	copy.unit_id = unit_id
	copy.type = type
	copy.unraised_type = unraised_type
	copy.side = side
	copy.faction = faction
	copy.count = count
	copy.top_hp = top_hp
	copy.start_count = count
	copy.xp = xp
	copy.shape = shape
	copy.weapon_element = weapon_element
	copy.weapon_level = weapon_level
	copy.armor_element = armor_element
	copy.armor_level = armor_level
	copy.anchor = anchor
	copy.shots_left = type.shots if type != null else 0
	copy.perks = perks.duplicate()
	copy._refill_abilities()
	return copy


## Splits this stack in two (trait split) and returns the new half, still without a unit id or a place. Both get
## round(share * count) creatures, at least 1, and the same share of start_count as the most healing can bring back.
## The wounded top creature stays here; the new half's is at full HP. Shots, ability uses, a retaliation already
## made and every status are the same on both.
func split_off(share: float) -> StackState:
	whole_start_count = start_count - born
	born = 0
	count = maxi(1, roundi(share * count))
	start_count = maxi(count, roundi(share * start_count))
	has_split = true
	var half := copy_for_battle()
	half.unit_id = -1
	half.top_hp = type.hp
	half.start_count = start_count
	half.has_split = true
	half.split_from = unit_id
	half.shots_left = shots_left
	half.ability_uses = ability_uses.duplicate()
	half.has_retaliated = has_retaliated
	half.turns_taken = turns_taken
	half.auras = auras.duplicate()
	temp_hp = roundi(share * temp_hp)
	half.temp_hp = temp_hp
	half.attacks_made = attacks_made
	half.hits_taken = hits_taken
	half.statuses = statuses.duplicate_effects()
	half._modifiers = _modifiers.duplicate(true)
	return half


## What tells the player's units apart when a battle is laid out: the type id, or for an ally its faction, so that an
## ally and an army stack of the same type are two units.
func get_deploy_id() -> StringName:
	return type.id if faction == &"" else faction


## (count - 1) * hp + top_hp; 0 when dead.
func get_total_hp() -> int:
	if count <= 0:
		return 0
	return (count - 1) * type.hp + top_hp


func is_dead() -> bool:
	return count <= 0


## The number of a perk (SkillData.PERKS), 0 without it.
func get_perk(perk: StringName) -> int:
	return perks.get(perk, 0)


## Takes `amount` off the temporary HP, then off the total HP (never below 0). Returns the creatures killed.
## Zero or negative amounts and hits on a dead stack change nothing and return 0.
func take_damage(amount: int) -> int:
	if amount <= 0 or is_dead():
		return 0
	var before := count
	var absorbed := mini(temp_hp, amount)
	temp_hp -= absorbed
	_set_total_hp(maxi(0, get_total_hp() - amount + absorbed))
	return before - count


## Restores top_hp first, then revives creatures up to start_count. Does nothing when dead.
## Returns the HP actually restored. Zero or negative amounts change nothing and return 0.
func heal(amount: int) -> int:
	if amount <= 0 or is_dead():
		return 0
	var total := get_total_hp()
	var max_total := start_count * type.hp
	var restored := clampi(max_total - total, 0, amount)
	if restored > 0:
		_set_total_hp(total + restored)
	return restored


## `amount` new creatures at full HP join the stack for this battle (special trait `multiply`).
func add_newborn(amount: int) -> void:
	if amount <= 0 or is_dead():
		return
	count += amount
	start_count += amount
	born += amount


## Puts exactly these auras on the stack (TraitRules.auras_on), as modifiers that go when the aura no longer reaches it.
func set_auras(by_trait: Dictionary[StringName, TraitData]) -> void:
	for source: StringName in auras:
		remove_modifier(source)
	auras.clear()
	for trait_id: StringName in by_trait:
		var source := StringName("aura_%s" % trait_id)
		auras[source] = by_trait[trait_id]
		set_modifier(source, by_trait[trait_id].stat, by_trait[trait_id].amount)


## True when this stack's attack now is a shot: a ranged type with shots left (4b.4.2). With 0 shots
## a ranged stack can only fight in melee.
func can_shoot() -> bool:
	return type != null and type.is_ranged() and shots_left > 0


## 1 to unit_max_level: one level for every unit_battles_per_level won battles.
func get_level(rules: RulesConfig) -> int:
	if xp <= 0.0:
		return 1
	# The small part keeps an average like 35.9999999 from missing its level.
	return mini(rules.unit_max_level, 1 + floori(xp / rules.unit_battles_per_level + 0.0001))


## True when the stack has a magic weapon and the level to use it.
func has_magic_weapon(rules: RulesConfig) -> bool:
	return weapon_level > 0 and get_level(rules) >= rules.unit_weapon_level


## The element its attack carries now, one of Ids.ELEMENTS, or empty. A magic weapon replaces the element of its nature.
func get_element(rules: RulesConfig) -> StringName:
	return weapon_element if has_magic_weapon(rules) else type.element


## What that element adds to a hit, as a share of it.
func get_element_share(rules: RulesConfig) -> float:
	if has_magic_weapon(rules):
		return rules.magic_weapon_shares[weapon_level - 1]
	return rules.element_share if type.element != &"" else 0.0


## Resistance to one damage type now, in percent: its own (with upgrades and gear), what modifiers change for the physical
## types, and its magic armor. 100 or more = immune.
func get_resistance(damage_type: StringName, rules: RulesConfig) -> int:
	var total := type.get_resistance(damage_type)
	if Ids.PHYSICAL_TYPES.has(damage_type):
		total += get_stat(Ids.STAT_RESIST)
	if armor_level > 0 and damage_type == armor_element and get_level(rules) >= rules.unit_weapon_level:
		total += rules.magic_armor_resists[armor_level - 1]
	return total


## The shape of its attacks now, one of Ids.SHAPES, or empty: below unit_shape_level, and for a stack that still has to pick.
func get_shape(rules: RulesConfig) -> StringName:
	if get_level(rules) < rules.unit_shape_level:
		return &""
	var choices := AttackShape.choices(type)
	return choices[0] if choices.size() == 1 else shape


## True when the stack has the level for a shape and the player has yet to pick it.
func can_pick_shape(rules: RulesConfig) -> bool:
	return shape == &"" and get_level(rules) >= rules.unit_shape_level and AttackShape.choices(type).size() > 1


## How many tiles away this stack can attack now: its range stat, or 1 for a shooter without shots left. ANY_RANGE with
## the special trait long_shot.
func get_reach() -> int:
	if type.is_ranged() and not can_shoot():
		return 1
	if TraitRules.has(self, Ids.SPECIAL_LONG_SHOT):
		return ANY_RANGE
	return maxi(1, get_stat(Ids.STAT_ATTACK_RANGE))


## Times this stack can still use the ability in this battle; 0 for one it does not know.
func get_uses_left(ability_id: StringName) -> int:
	return int(ability_uses.get(ability_id, 0))


## Called at the start of this stack's own turn: it may strike back again (4b.4.2).
func clear_retaliation() -> void:
	has_retaliated = false


## Value of a stack stat in the unit's own definition, before items and passives, for the stat sheet.
func get_unraised_stat(stat: StringName) -> int:
	return _stat_of(unraised_type if unraised_type != null else type, stat)


## Base value of a stack stat from the type, without modifiers. `stat` is one of Ids.STACK_STATS.
func get_base_stat(stat: StringName) -> int:
	return _stat_of(type, stat)


func _stat_of(definition: UnitTypeData, stat: StringName) -> int:
	match stat:
		Ids.STAT_ATK:
			return definition.atk
		Ids.STAT_RESIST:
			return 0 # a unit has one number for each damage type instead (get_resistance)
		Ids.STAT_INI:
			return definition.ini
		Ids.STAT_MOV:
			return definition.mov
		Ids.STAT_ATTACK_RANGE:
			return definition.attack_range
	push_error("StackState.get_base_stat: unknown stack stat '%s'" % stat)
	return 0


## Stat with modifiers: (base + adds) * mults, rounded, min 0. STAT_RESIST is only what the modifiers add, and may be negative.
## `stat` is one of Ids.STACK_STATS.
func get_stat(stat: StringName) -> int:
	return _total(stat, &"", 0, 1.0)


## get_stat() as it would be with `source` adding `add` and multiplying by `mult` (in place of what that source does
## now), for card previews. Changes nothing.
func get_stat_with(stat: StringName, source: StringName, add: int, mult: float = 1.0) -> int:
	return _total(stat, source, add, mult)


## Product of the active "+/- % damage" effects (pct_mods in 4b.4.2): 1.0 without any, 1.2 for +20%.
func get_damage_multiplier() -> float:
	var product := 1.0
	for source: StringName in _modifiers:
		for entry: Dictionary in _modifiers[source]:
			if entry["stat"] == Ids.STAT_DAMAGE_PCT:
				product *= float(entry["mult"])
	return product


## Adds or replaces the modifier of one source on one stat: `add` is added to the stat, `mult` multiplies it. One
## modifier per source and stat, so re-applying a buff never stacks.
## `stat` is one of Ids.STACK_MODIFIERS.
func set_modifier(source: StringName, stat: StringName, add: int, mult: float = 1.0) -> void:
	if not Ids.STACK_MODIFIERS.has(stat):
		push_error("StackState.set_modifier: unknown stack stat '%s' from source '%s'" % [stat, source])
		return
	if mult < 0.0:
		push_error("StackState.set_modifier: mult must not be negative (got %s from '%s')" % [mult, source])
		return
	var entries: Array = _modifiers.get(source, [])
	var replaced := false
	for entry: Dictionary in entries:
		if entry["stat"] == stat:
			entry["add"] = add
			entry["mult"] = mult
			replaced = true
	if not replaced:
		entries.append({"stat": stat, "add": add, "mult": mult})
	_modifiers[source] = entries


func remove_modifier(source: StringName) -> void:
	_modifiers.erase(source)


func has_modifier(source: StringName) -> bool:
	return _modifiers.has(source)


## (base + adds) * mults without the modifiers of `replaced_source`, whose part is the two replacements.
func _total(stat: StringName, replaced_source: StringName, replacement_add: int, replacement_mult: float) -> int:
	var total_add := replacement_add
	var total_mult := replacement_mult
	for source: StringName in _modifiers:
		if source == replaced_source:
			continue
		for entry: Dictionary in _modifiers[source]:
			if entry["stat"] == stat:
				total_add += int(entry["add"])
				total_mult *= float(entry["mult"])
	var total := roundi((get_base_stat(stat) + total_add) * total_mult)
	return total if stat == Ids.STAT_RESIST else maxi(0, total)


func _refill_abilities() -> void:
	ability_uses.clear()
	if type != null:
		for ability: AbilityData in type.abilities:
			ability_uses[ability.id] = ability.uses_per_battle


## Sets count and top_hp from a total (4b.4.1): count = ceil(total / hp), top_hp = the rest.
func _set_total_hp(total: int) -> void:
	if total <= 0:
		count = 0
		top_hp = 0
		return
	count = ceili(float(total) / float(type.hp))
	top_hp = total - (count - 1) * type.hp
