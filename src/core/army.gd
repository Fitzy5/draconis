class_name Army
extends RefCounted
## The player's army between battles (ROADMAP 4b.2): up to `army_max_stacks` creature stacks
## (7 [PLACEHOLDER]) plus the champions, kept apart (4b.4.13). Owned by GameState from M10-T3 and
## saved. Battles never change it directly: BattleState copies the deployed stacks and
## GameState.apply_battle_result writes the counts back.
## New creatures always join a stack of their type, but the player can split a stack (split_stack), so one type may have
## several. StackState.get_deploy_id() identifies a stack: the type id, or the type id with a number for a split one.

const SPLIT_MARK := "#" ## Between the type id and the number in the id of a stack that was split off.

var stacks: Array[StackState] = [] ## Creature stacks in the order they joined, each full (top_hp = hp).
var champions: Array[StackState] = [] ## One per champion type, count 1. A champion is never removed for good.
var gear_bag: Dictionary[GearData, int] = {} ## All equipment of the player that nobody wears -> how many.


## Adds `amount` creatures of `definition` (a creature type): merges into a stack of that type (find_of_type), or
## starts a new stack. The stack's XP becomes the average of old and new creatures, so it can lose levels. Refuses (false, nothing changes) a new stack past the cap, a champion or
## commander type, or amount below 1.
func add_creatures(definition: UnitTypeData, amount: int, rules: RulesConfig) -> bool:
	if definition == null or definition.kind != Ids.UNIT_KIND_CREATURE or amount < 1:
		return false
	var existing := find_of_type(definition.id)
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


## Sets the count of a stack after a battle (its top creature is healed). 0 removes the
## stack. Returns false, changing nothing, for a stack not in the army or a negative count.
func set_creature_count(stack_id: StringName, new_count: int) -> bool:
	var stack := find_stack(stack_id)
	if stack == null or new_count < 0:
		return false
	if new_count == 0:
		return remove_stack(stack_id)
	stack.count = new_count
	stack.start_count = new_count
	stack.top_hp = stack.type.hp
	return true


## Removes a stack; its equipment goes to the bag. False when there is none.
func remove_stack(stack_id: StringName) -> bool:
	for i in stacks.size():
		if stacks[i].get_deploy_id() == stack_id:
			for item in stacks[i].gear:
				add_gear(item)
			stacks.remove_at(i)
			return true
	return false


## The stack with that id (get_deploy_id), or null. (Not `get_stack`: that name is a built-in GDScript function.)
func find_stack(stack_id: StringName) -> StackState:
	for stack in stacks:
		if stack.get_deploy_id() == stack_id:
			return stack
	return null


## The stack that new creatures of a type join: the first one of that type that was not split off, else any. Null without one.
func find_of_type(type_id: StringName) -> StackState:
	var whole := find_stack(type_id)
	if whole != null:
		return whole
	for stack in stacks:
		if stack.type.id == type_id:
			return stack
	return null


## Moves `amount` creatures of a stack to a new stack at the end, with the same XP, tier, traits and traits on offer. The
## equipment stays where it is. Null (nothing changes) when the army is full or when either part would be empty.
func split_stack(stack_id: StringName, amount: int, rules: RulesConfig) -> StackState:
	var stack := find_stack(stack_id)
	if stack == null or amount < 1 or amount >= stack.count or stacks.size() >= rules.army_max_stacks:
		return null
	var part := StackState.from_type(-1, stack.type, stack.side, amount)
	part.army_id = _free_id(stack.type.id)
	part.xp = stack.xp
	part.barracks_tier = stack.barracks_tier
	part.traits = stack.traits.duplicate()
	part.trait_offer = stack.trait_offer.duplicate()
	stacks.append(part)
	set_creature_count(stack_id, stack.count - amount)
	return part


## Puts all creatures of one stack into another of the same type, which keeps its own traits and equipment and gets the
## average of the XP. The equipment of the stack that goes away returns to the bag. False when can_merge() says no.
func merge_stacks(from_id: StringName, into_id: StringName) -> bool:
	if not can_merge(from_id, into_id):
		return false
	var from := find_stack(from_id)
	var into := find_stack(into_id)
	into.xp = (into.xp * into.count + from.xp * from.count) / (into.count + from.count)
	set_creature_count(into_id, into.count + from.count)
	return remove_stack(from_id)


## True for two stacks of one type and of the same tier, which was paid for each creature.
func can_merge(from_id: StringName, into_id: StringName) -> bool:
	var from := find_stack(from_id)
	var into := find_stack(into_id)
	return from != null and into != null and from != into and from.type.id == into.type.id and from.barracks_tier == into.barracks_tier


func _free_id(type_id: StringName) -> StringName:
	var number := 2
	while find_stack(StringName("%s%s%d" % [type_id, SPLIT_MARK, number])) != null:
		number += 1
	return StringName("%s%s%d" % [type_id, SPLIT_MARK, number])


## The unit type in the id of a stack.
static func type_of_id(stack_id: StringName) -> StringName:
	return StringName(String(stack_id).get_slice(SPLIT_MARK, 0))


## True for an id that a stack of this type can have.
static func is_stack_id(stack_id: StringName, type_id: StringName) -> bool:
	if stack_id == type_id:
		return true
	var number := String(stack_id).trim_prefix(type_id + SPLIT_MARK)
	return number.is_valid_int() and int(number) >= 2 and stack_id == StringName("%s%s%d" % [type_id, SPLIT_MARK, int(number)])


## Puts one more of an item in the bag.
func add_gear(item: GearData) -> void:
	gear_bag[item] = gear_bag.get(item, 0) + 1


## Takes one of an item out of the bag. False when there is none.
func take_gear(item: GearData) -> bool:
	if not gear_bag.has(item):
		return false
	gear_bag[item] -= 1
	if gear_bag[item] == 0:
		gear_bag.erase(item)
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


## The stack with that id or the champion of that type, or null.
func find_unit(unit_id: StringName) -> StackState:
	var stack := find_stack(unit_id)
	return stack if stack != null else get_champion(unit_id)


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
