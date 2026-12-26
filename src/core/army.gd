class_name Army
extends RefCounted
## The player's army between battles (ROADMAP 4b.2): up to `army_max_stacks` creature stacks
## (7 [PLACEHOLDER]) plus the champions, kept apart (4b.4.13). Owned by GameState from M10-T3 and
## saved. Battles never change it directly: BattleState copies the deployed stacks and
## GameState.apply_battle_result writes the counts back.
## Same-type creatures always merge into one stack, so a type id identifies a stack.

var stacks: Array[StackState] = [] ## Creature stacks in the order they joined, each full (top_hp = hp).
var champions: Array[StackState] = [] ## One per champion type, count 1. A champion is never removed for good.
var gear_bag: Dictionary[ArmyGearData, int] = {} ## Equipment for stacks that none of them wears -> how many.


## Adds `amount` creatures of `definition` (a creature type): merges into the stack of that type, or
## starts a new stack. The stack's XP becomes the average of old and new creatures, so it can lose levels. Refuses (false, nothing changes) a new stack past the cap, a champion or
## commander type, or amount below 1.
func add_creatures(definition: UnitTypeData, amount: int, rules: RulesConfig) -> bool:
	if definition == null or definition.kind != Ids.UNIT_KIND_CREATURE or amount < 1:
		return false
	var existing := find_stack(definition.id)
	if existing != null:
		existing.xp *= existing.count / float(existing.count + amount) # recruits have none
		existing.count += amount
		existing.start_count = existing.count
		existing.top_hp = definition.hp
		return true
	if rules == null:
		push_error("Army.add_creatures: rules are needed to check army_max_stacks")
		return false
	if stacks.size() >= rules.army_max_stacks:
		return false
	var stack := StackState.from_type(-1, definition, Ids.SIDE_HERO, amount)
	if stack == null:
		return false
	stacks.append(stack)
	return true


## Sets the count of the stack of that type after a battle (its top creature is healed). 0 removes the
## stack. Returns false, changing nothing, for a type not in the army or a negative count.
func set_creature_count(type_id: StringName, new_count: int) -> bool:
	var stack := find_stack(type_id)
	if stack == null or new_count < 0:
		return false
	if new_count == 0:
		return remove_stack(type_id)
	stack.count = new_count
	stack.start_count = new_count
	stack.top_hp = stack.type.hp
	return true


## Removes the stack of that type; its equipment goes to the bag. False when there is none.
func remove_stack(type_id: StringName) -> bool:
	for i in stacks.size():
		if stacks[i].type.id == type_id:
			for item in stacks[i].gear:
				add_gear(item)
			stacks.remove_at(i)
			return true
	return false


## The stack of that type, or null. (Not `get_stack`: that name is a built-in GDScript function.)
func find_stack(type_id: StringName) -> StackState:
	for stack in stacks:
		if stack.type.id == type_id:
			return stack
	return null


## Puts one more of an item in the bag.
func add_gear(item: ArmyGearData) -> void:
	gear_bag[item] = gear_bag.get(item, 0) + 1


## True when the stack could put this item on now: in the place of one of the same kind, or in a free place.
func can_wear(stack: StackState, item: ArmyGearData, rules: RulesConfig) -> bool:
	if stack == null or item == null or stack.gear.has(item):
		return false
	var worn := stack.get_gear_of_kind(item.slot)
	var places := stack.get_gear_places(rules)
	return stack.gear.find(worn) < places if worn != null else stack.gear.size() < places


## A stack puts on an item from the bag; one of the same kind goes back there. False (nothing changes) when the bag has none
## or can_wear() says no.
func equip_gear(type_id: StringName, item: ArmyGearData, rules: RulesConfig) -> bool:
	var stack := find_stack(type_id)
	if not gear_bag.has(item) or not can_wear(stack, item, rules):
		return false
	gear_bag[item] -= 1
	if gear_bag[item] == 0:
		gear_bag.erase(item)
	var worn := stack.get_gear_of_kind(item.slot)
	if worn == null:
		stack.gear.append(item)
	else:
		stack.gear[stack.gear.find(worn)] = item
		add_gear(worn)
	return true


## A stack takes an item off, into the bag. False when it does not wear it.
func unequip_gear(type_id: StringName, item: ArmyGearData) -> bool:
	var stack := find_stack(type_id)
	if stack == null or not stack.gear.has(item):
		return false
	stack.gear.erase(item)
	add_gear(item)
	return true


## Adds a champion (count 1). Refuses a non-champion type or one already in the army.
func add_champion(definition: UnitTypeData) -> bool:
	if definition == null or definition.kind != Ids.UNIT_KIND_CHAMPION:
		return false
	if get_champion(definition.id) != null:
		return false
	var champion := StackState.from_type(-1, definition, Ids.SIDE_HERO, 1)
	if champion == null:
		return false
	champions.append(champion)
	return true


func get_champion(type_id: StringName) -> StackState:
	for champion in champions:
		if champion.type.id == type_id:
			return champion
	return null


## The stack or champion of that type, or null.
func find_unit(type_id: StringName) -> StackState:
	var stack := find_stack(type_id)
	return stack if stack != null else get_champion(type_id)


## Average stealth of the army (4j.1): every creature counts once, the commander and each champion as
## rules.stealth_hero_weight creatures.
func get_average_stealth(commander: CommanderState, rules: RulesConfig) -> float:
	var total := float(commander.type.stealth * rules.stealth_hero_weight)
	var weight := rules.stealth_hero_weight
	for champion in champions:
		total += champion.type.stealth * rules.stealth_hero_weight
		weight += rules.stealth_hero_weight
	for stack in stacks:
		total += stack.type.stealth * stack.count
		weight += stack.count
	return total / weight


## How well the whole army hides in an arena (one of Ids.ARENAS), 0 to 100 (4j.1): the average, less for every creature
## and hero in it. A dungeon forgives a big army far more than the map, because only a few go ahead there.
func get_stealth(commander: CommanderState, arena: StringName, rules: RulesConfig) -> float:
	var bodies := 1 + champions.size() # the commander and the champions
	for stack in stacks:
		bodies += stack.count
	var size_allowed: float = rules.stealth_army_size[arena]
	return get_average_stealth(commander, rules) * size_allowed / (size_allowed + bodies)
