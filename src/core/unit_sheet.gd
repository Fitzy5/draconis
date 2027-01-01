class_name UnitSheet
extends RefCounted
## What the battle shows about one unit: the HP line over it and its stat sheet (stats and active buffs
## and debuffs). It only reads the BattleState; the scenes draw what it returns.

const HP_SHORT := Glyph.HP + "%d/%d"
const STAR := "★ " ## In front of a trait, in texts. Pictures of it, with the color of its rarity: TraitStar.
const TOOLTIP_WIDTH := 44 ## Characters in one line of a tooltip.
## What a piece of equipment adds to one stat (Ids.GEAR_STATS): a percentage of the wearer's own, or points.
const BONUS_TEXTS: Dictionary[StringName, String] = {
	Ids.STAT_ATK: "+%d%% ATK", Ids.STAT_HP: "+%d%% HP", Ids.STAT_MAG: "+%d%% Ability Power", Ids.STAT_INI: "+%d%% INI",
	Ids.STAT_RESIST: "+%d resistance", Ids.STAT_MOV: "+%d Speed"}
## What the perks of equipment do.
const PERK_TEXTS: Dictionary[StringName, String] = {
	SkillData.PERK_VS_HEXED: "+%d%% damage to hexed enemies",
	SkillData.PERK_MANA_PER_KILL: "%d mana for each stack defeated on its turn",
}
const PERK_ICONS: Dictionary[StringName, String] = {
	SkillData.PERK_VS_HEXED: Glyph.DAMAGE + "+%d%% on hexed",
	SkillData.PERK_MANA_PER_KILL: Glyph.MANA + "+%d a kill",
}
const WEARER_ICONS: Dictionary[StringName, String] = {
	Ids.UNIT_KIND_CHAMPION: Glyph.HERO, Ids.UNIT_KIND_CREATURE: Glyph.STACK} ## The commander goes by name.
const WEARER_NAMES: Dictionary[StringName, String] = {
	Ids.UNIT_KIND_CHAMPION: "heroes", Ids.UNIT_KIND_CREATURE: "soldiers"} ## The commander goes by name.
## What the traits every creature of a type has do.
const TRAIT_TEXTS: Dictionary[StringName, String] = {
	Ids.TRAIT_FLYING: "Moves over walls and units, and lands on free tiles.",
	Ids.TRAIT_MULTI_STRIKE: "A melee attack hits every enemy next to it.",
	Ids.TRAIT_SPLIT: "Splits into two stacks the first time it is hit and survives.",
}
## What the attack shape of a hero does.
const SHAPE_TEXTS: Dictionary[StringName, String] = {
	Ids.SHAPE_MASS: "Mass: attacks also hit the other enemies in a cone, for part of the damage.",
	Ids.SHAPE_CONCENTRATED: "Concentrated: attacks hit one target harder and ignore part of its resistance.",
}


## One active buff or debuff.
class EffectLine:
	extends RefCounted
	var text: String ## "ATK +4", "Resistance -15", "Damage -20%", "Defend: Resistance +15".
	var duration: String ## How long it still lasts, in the unit's own turns.
	var turns_left: int ## 0 when it does not count turns.
	var is_buff: bool
	var is_trait: bool ## Given for the battle by a card or an ability.


	## The mark in front of it: the star of a trait, or whether it helps.
	func get_mark() -> String:
		return STAR if is_trait else "▲ " if is_buff else "▼ "


## A trait on a stat card: what is good or bad for the unit now, whether it always has it or a buff or debuff gave it.
class CardTrait:
	extends RefCounted
	var name: String ## "Shield Line", "ATK +4", with the turns left.
	var words: String ## What it does, or how long it lasts.
	var is_good: bool


	static func create(new_name: String, new_words: String, good: bool) -> CardTrait:
		var line := CardTrait.new()
		line.name = new_name
		line.words = new_words
		line.is_good = good
		return line


## One "name: value" line. `base` is the unit type's own value, before items, passives and effects; empty when
## nothing changes the stat.
class Row:
	extends RefCounted
	var label: String
	var value: String
	var base: String
	var words: String ## What the thing named by the label does (an ability).
	var traits: Dictionary[String, StringName] ## Of the row "Traits": each name with its rarity.
	var texts: Dictionary[String, String] ## Of the row "Traits": each name with what it does.
	var change: int ## 1 raised, -1 lowered, 0 as written.


## The HP of the top creature of a stack, or of the whole unit.
static func hp_line(stack: StackState) -> String:
	return HP_SHORT % [stack.top_hp, stack.type.hp]


## "Your creature stack", "Allied creature stack", "Enemy champion", "Your commander, Knight".
static func subtitle(stack: StackState) -> String:
	var side := "Your" if stack.side == Ids.SIDE_HERO else "Enemy"
	if stack.faction != &"":
		side = "Allied"
	match stack.type.kind:
		Ids.UNIT_KIND_CREATURE:
			return "%s creature stack" % side
		Ids.UNIT_KIND_ENEMY_COMMANDER, Ids.UNIT_KIND_COMMANDER:
			var classes := stack.type.get_class_title()
			return "%s commander%s" % [side, "" if classes.is_empty() else ", " + classes]
	var title := stack.type.get_class_title()
	return "%s %s" % [side, title if not title.is_empty() else String(stack.type.kind)]


## What the active unit can still do in its turn: "2 actions + free attack", "Free attack left", "1 action left".
static func actions_line(battle: BattleState) -> String:
	var stack := battle.get_active_stack()
	if stack == null:
		return ""
	var left := battle.get_actions_left()
	var count := "%d action%s" % [left, "" if left == 1 else "s"]
	if stack.type.is_ranged() or battle.active_uses.has(CombatAction.ATTACK):
		return count + " left"
	return "Free attack left" if left == 0 else count + " + free attack"


## The same without words: a dot for each action, then a sword for the free attack.
static func actions_icons(battle: BattleState) -> String:
	var stack := battle.get_active_stack()
	if stack == null:
		return ""
	var free_attack := not stack.type.is_ranged() and not battle.active_uses.has(CombatAction.ATTACK)
	return "●".repeat(battle.get_actions_left()) + (Glyph.ATK if free_attack else "")


## Why the active unit cannot do this kind of thing any more this turn, in words (empty = it can).
static func use_reason(battle: BattleState, kind: StringName) -> String:
	match battle.check_use_left(kind):
		ActionResult.ERR_NONE:
			return ""
		ActionResult.ERR_NO_ACTIONS:
			return "No actions left"
	return "Already done this turn"


## "★ Shield Line, ★ Pack Hunter": only the names.
static func special_names(type: UnitTypeData) -> String:
	return ", ".join(type.get_specials().map(func(passive: Resource) -> String: return STAR + passive.display_name))


## "8", "any", or "8 (far 16)" with the trait far_shot.
static func range_text(stack: StackState) -> String:
	var reach := stack.get_reach()
	var own := maxi(1, stack.get_stat(Ids.STAT_ATTACK_RANGE))
	if reach == StackState.ANY_RANGE:
		return "any"
	if reach <= own:
		return str(reach)
	return "%d (far %d)" % [own, reach]


## The passives of an enemy commander, one text each: "Drilled Ranks: The whole army gets +5 physical resistance while it lives."
static func passive_lines(type: UnitTypeData) -> PackedStringArray:
	var lines: PackedStringArray = []
	for passive in type.get_specials():
		lines.append("%s: %s" % [passive.display_name, passive.get_text()])
	return lines


## The spells of an enemy commander with what they do at its MAG, one text each:
## "Fire Bolt (2 uses): Deal 26 fire damage to one of your units." In battle, "(1 of 2 uses left)".
static func spell_lines(commander: StackState, rules: RulesConfig, in_battle: bool) -> PackedStringArray:
	var lines: PackedStringArray = []
	for spell: AbilityData in commander.type.abilities:
		var casts := "%d use%s" % [spell.uses_per_battle, "" if spell.uses_per_battle == 1 else "s"]
		if in_battle:
			casts = "%d of %s left" % [commander.get_uses_left(spell.id), casts]
		var amount := absi(BattleCards.ability_amount(spell, commander, rules))
		lines.append("%s (%s): %s" % [spell.display_name, casts, _ability_text(spell, amount)])
	return lines


## What a hero can do, with its numbers and its price: "Arcane Bolt (3 mana): Deal 80 energy damage to one foe." The attack
## shape it has learned comes last.
static func hero_ability_lines(type: UnitTypeData, rules: RulesConfig) -> PackedStringArray:
	var lines: PackedStringArray = []
	var stack := StackState.from_type(-1, type, Ids.SIDE_HERO, 1)
	for ability in type.abilities:
		lines.append("%s (%d mana): %s" % [ability.display_name, ability.mana_cost,
			_ability_text(ability, absi(BattleCards.ability_amount(ability, stack, rules)))])
	if type.shape != &"":
		lines.append(SHAPE_TEXTS[type.shape])
	return lines


## "Arcane Bolt 80 3": the name of an ability of a hero, then what it does and its mana in icons.
static func ability_brief(ability: AbilityData, type: UnitTypeData, rules: RulesConfig) -> String:
	var amount := BattleCards.ability_amount(ability, StackState.from_type(-1, type, Ids.SIDE_HERO, 1), rules)
	return "%s  %s  %s%d" % [ability.display_name, Glyph.effect(ability, amount), Glyph.MANA, ability.mana_cost]


## What a skill of the commander does, with the tier it opens or the ability it teaches at the commander's Ability Power now:
## "Jan learns an ability for battle. 3 mana: Deal 32 energy damage to one foe."
static func skill_text(skill: SkillData, commander: CommanderState, rules: RulesConfig) -> String:
	if skill.opens_tier > 0:
		return "%s. %s" % [skill.describe_opening(), Glyph.with_symbols(skill.description)]
	if skill.teaches == null:
		return Glyph.with_symbols(skill.description)
	var type := commander.type.duplicate() as UnitTypeData
	type.mag = commander.get_spell_power()
	var amount := BattleCards.ability_amount(skill.teaches, StackState.from_type(-1, type, Ids.SIDE_HERO, 1), rules)
	return "%s %d mana: %s" % [skill.description, skill.teaches.mana_cost, _ability_text(skill.teaches, absi(amount))]


## What an ability does; a star comes first when it gives a trait for the battle.
static func _ability_text(ability: AbilityData, amount: int) -> String:
	return (STAR if ability.is_trait() else "") + effect_text(ability, amount)


## The rules text of a card or an ability with its number as it is now and the symbols of the damage types.
static func effect_text(definition: EffectData, amount: int) -> String:
	return Glyph.with_symbols(definition.description.format({"amount": absi(amount)}))


## The rules text of a card at this Ability Power.
static func card_text(card: CardData, power: int) -> String:
	return effect_text(card, BattleCards.scaled_amount(card, power))


## The names in lines like "Volley (2 mana): Deal 7 damage.", each with its whole line, broken for a tooltip: the `terms` of an IconLine.
static func terms(lines: PackedStringArray) -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	for line in lines:
		result[line.get_slice(":", 0).get_slice(" (", 0)] = break_lines(line)
	return result


## The names of an enemy commander's passives and of its spells with the casts left, for the unit panel.
static func commander_brief(commander: StackState) -> String:
	var passives: PackedStringArray = []
	for passive in commander.type.get_specials():
		passives.append(STAR + passive.display_name)
	var spells: PackedStringArray = []
	for spell: AbilityData in commander.type.abilities:
		spells.append("%s %d" % [spell.display_name, commander.get_uses_left(spell.id)])
	return "%s\n%s" % [", ".join(passives), ", ".join(spells)]


## "Level 5 of 10, 3 more won battles to the next."
static func level_line(stack: StackState, rules: RulesConfig) -> String:
	var level := stack.get_level(rules)
	var line := "Level %d of %d" % [level, rules.unit_max_level]
	if level < rules.unit_max_level:
		var left := ceili(level * rules.unit_battles_per_level - stack.xp - 0.0001)
		line += ", %d more won battle%s to the next" % [left, "" if left == 1 else "s"]
	line += "."
	var asleep := stack.traits.size() - stack.get_active_traits(rules).size()
	if asleep > 0:
		line += "\n%d more once the stack has its levels back." % asleep
	return line


## "+20% ATK, attacks do 25% (cold) damage on top": what a piece of equipment does.
static func item_text(item: GearData, rules: RulesConfig) -> String:
	var parts: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		if item.get_bonus(stat) > 0:
			parts.append(BONUS_TEXTS[stat] % item.get_bonus(stat))
	if item.element != &"":
		parts.append("attacks do %d%% %s damage on top" % [roundi(rules.element_share * 100.0), Glyph.DAMAGE_TYPES[item.element]])
	for perk in item.perks:
		parts.append(PERK_TEXTS[perk] % item.perks[perk])
	if item.class_power_discount > 0:
		parts.append("class powers cost %d less mana" % item.class_power_discount)
	return ("whole army " if item.is_for_army else "") + ", ".join(parts)


## The same without words, as far as it goes: an icon and a number for each thing it does.
static func item_icons(item: GearData, rules: RulesConfig) -> String:
	var parts: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		if item.get_bonus(stat) > 0:
			var is_share := BONUS_TEXTS[stat].contains("%%")
			parts.append("%s+%d%s" % [Glyph.STATS[stat], item.get_bonus(stat), "%" if is_share else ""])
	if item.element != &"":
		parts.append("%s+%d%%" % [Glyph.DAMAGE_TYPES[item.element], roundi(rules.element_share * 100.0)])
	for perk in item.perks:
		parts.append(PERK_ICONS[perk] % item.perks[perk])
	if item.class_power_discount > 0:
		parts.append("%s−%d" % [Glyph.MANA, item.class_power_discount])
	return ("%s " % Glyph.ALL if item.is_for_army else "") + " ".join(parts)


## Who alone can wear it: "" for anyone, else icons and the commander's name.
static func wearer_icons(item: GearData, commander: CommanderState) -> String:
	return "".join(item.worn_by.map(func(kind: StringName) -> String:
		return WEARER_ICONS.get(kind, commander.type.display_name)))


## "For anyone", "Only for Jan and heroes".
static func wearer_text(item: GearData, commander: CommanderState) -> String:
	if item.worn_by.is_empty():
		return "For anyone"
	return "Only for %s" % " and ".join(item.worn_by.map(func(kind: StringName) -> String:
		return WEARER_NAMES.get(kind, commander.type.display_name)))


## "Equipment, 1 of 2 slots: Honed Weapons (+20% ATK)."
static func gear_line(stack: StackState, rules: RulesConfig) -> String:
	var worn := stack.get_active_gear(rules)
	var places := stack.get_gear_places(rules)
	var names: PackedStringArray = []
	for item in worn:
		names.append("%s (%s)" % [item.display_name, item_text(item, rules)])
	return "Equipment, %d of %d slot%s%s" % [worn.size(), places, "" if places == 1 else "s",
		"" if names.is_empty() else ": " + ", ".join(names)]


## The working traits of a stack, one text each: "Hard Strikes II: +20% damage with every attack."
static func trait_lines(stack: StackState, rules: RulesConfig) -> PackedStringArray:
	var lines: PackedStringArray = []
	var tiers := UnitTraits.tiers(stack, rules)
	for unit_trait in tiers:
		lines.append("%s: %s" % [unit_trait.get_tier_name(tiers[unit_trait]), unit_trait.get_text(tiers[unit_trait])])
	return lines


## Tooltips do not wrap by themselves.
static func break_lines(text: String, width := TOOLTIP_WIDTH) -> String:
	var lines: PackedStringArray = [""]
	for word in text.split(" "):
		if not lines[-1].is_empty() and lines[-1].length() + word.length() >= width:
			lines.append("")
		lines[-1] += word if lines[-1].is_empty() else " " + word
	return "\n".join(lines)


static func rows(battle: BattleState, stack: StackState) -> Array[Row]:
	var result: Array[Row] = []
	var type := stack.type
	if type.kind == Ids.UNIT_KIND_CREATURE:
		result.append(_row("Creatures", "%d of %d" % [stack.count, stack.start_count]))
		result.append(_row("Top creature HP", "%d/%d" % [stack.top_hp, type.hp]))
		result.append(_row("Total HP", "%d/%d" % [stack.get_total_hp(), stack.start_count * type.hp]))
	else:
		result.append(_row("HP", "%d/%d" % [stack.top_hp, type.hp]))
	if stack.temp_hp > 0:
		result.append(_row("Temporary HP", str(stack.temp_hp)))
	result.append_array(_attack_rows(battle, stack))
	if type.kind == Ids.UNIT_KIND_CREATURE and stack.side == Ids.SIDE_HERO and stack.faction == &"":
		result.append(_row("Unit level", str(stack.get_level(battle.rules))))
		var worn: PackedStringArray = []
		for item in stack.get_active_gear(battle.rules):
			worn.append(item.display_name)
		if not worn.is_empty():
			result.append(_row("Equipment", ", ".join(worn)))
	result.append(_stat_row("Initiative", stack, Ids.STAT_INI))
	result.append(_stat_row("Speed", stack, Ids.STAT_MOV))
	result.append(_row("Range", "any") if stack.get_reach() == StackState.ANY_RANGE
		else _stat_row("Range", stack, Ids.STAT_ATTACK_RANGE))
	var reach := stack.get_reach()
	if reach != StackState.ANY_RANGE and TraitRules.far_shot_multiplier(stack, reach) < 1.0:
		result.append(_row("Far range", "%d, %d%% damage" % [reach, roundi(100.0 * TraitRules.far_shot_multiplier(stack, reach))]))
	if type.kind == Ids.UNIT_KIND_CHAMPION:
		result.append(_row("Magic", str(type.mag)))
	if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
		result.append(_row("Ability power", str(type.mag)))
	if type.kind == Ids.UNIT_KIND_COMMANDER and battle.commander != null:
		result.append(_row("Level", str(battle.commander.level)))
		result.append(_row("Ability power", str(battle.commander.get_spell_power())))
		result.append(_row("Knowledge", str(battle.commander.get_knowledge())))
	result.append(_row("Size", "1 tile" if type.size == 1 else "%d tiles" % Grid.tile_count(type.size)))
	if stack.get_perk(SkillData.PERK_STRIKE_BACK) > 0:
		result.append(_row("Strikes back", "used" if stack.has_retaliated else "ready"))
	var names: Dictionary[String, StringName] = {}
	var texts := terms(trait_lines(stack, battle.rules))
	for trait_id: StringName in type.traits:
		names[String(trait_id).capitalize()] = Ids.RARITY_COMMON
		texts[String(trait_id).capitalize()] = break_lines(TRAIT_TEXTS[trait_id])
	var tiers := UnitTraits.tiers(stack, battle.rules)
	for unit_trait in tiers:
		names[unit_trait.get_tier_name(tiers[unit_trait])] = unit_trait.rarity
	if not names.is_empty():
		result.append(_row("Traits", ", ".join(names.keys())))
		result[-1].traits = names
		result[-1].texts = texts
	if type.has_trait(Ids.TRAIT_SPLIT):
		result.append(_row("Split", "done" if stack.has_split
			else "when hit, 2 stacks of %d%%" % roundi(battle.rules.split_share * 100.0)))
	for weak: bool in [true, false]:
		var types := resistance_text(stack, weak)
		if not types.is_empty():
			result.append(_row("Weak to" if weak else "Resists", types))
	if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
		return result # its spells have their own part of the sheet
	for ability: AbilityData in type.abilities:
		result.append(_row(ability.display_name, "%d mana" % ability.mana_cost if battle.pays_mana(stack)
			else "%d of %d uses" % [stack.get_uses_left(ability.id), ability.uses_per_battle]))
		result[-1].words = break_lines(_ability_text(ability, absi(BattleCards.ability_amount(ability, stack, battle.rules))))
	return result


## Its attack stat, damage and attack shape.
static func _attack_rows(battle: BattleState, stack: StackState) -> Array[Row]:
	var result: Array[Row] = []
	var type := stack.type
	var own := stack.unraised_type.atk if stack.unraised_type != null else type.atk
	var attack := _row("Attack", number(stack.get_attack()))
	if not is_equal_approx(stack.get_attack(), own):
		attack.base = number(own)
		attack.change = 1 if stack.get_attack() > own else -1
	result.append(attack)
	result.append(_row("Total damage", typed_damage(stack, total_damage(stack), battle.rules)))
	if stack.get_shape(battle.rules) != &"":
		result.append(_row("Attack shape", stack.get_shape(battle.rules)))
	return result


## The damage types a unit is weak to, or those it resists, with their percentages now: "(slash) 55, (piercing) 15" with their symbols. Three equal
## physical types are "physical 15"; 100 or more is "immune to (cold)".
static func resistance_text(stack: StackState, weak: bool) -> String:
	var values := _resistances(stack, weak)
	var parts: PackedStringArray = []
	for damage_type in values:
		parts.append("immune to %s" % Glyph.DAMAGE_TYPES[damage_type] if values[damage_type] >= UnitTypeData.IMMUNE
			else "%s %d" % [Glyph.DAMAGE_TYPES[damage_type], absi(values[damage_type])])
	return ", ".join(parts)


## All of them for a tooltip, a line each, with the name beside the symbol: "(slash) Slash 70", "(energy) Energy -50".
static func resistance_list(stack: StackState) -> String:
	var lines: PackedStringArray = []
	for weak: bool in [false, true]:
		var values := _resistances(stack, weak)
		for damage_type in values:
			lines.append("%s %s %s" % [Glyph.DAMAGE_TYPES[damage_type], String(damage_type).capitalize(),
				"immune" if values[damage_type] >= UnitTypeData.IMMUNE else str(values[damage_type])])
	return "No resistances" if lines.is_empty() else "\n".join(lines)


## "5 (slash) + 1.3 (fire)" after the icon of attack: what one creature does of each damage type. The sum is in attack_text.
static func attack_brief(stack: StackState, rules: RulesConfig) -> String:
	return "%s %s" % [Glyph.ATK, typed_damage(stack, stack.get_attack(), rules).get_slice(" =", 0)]


## "36 (slash) + 9 (fire) = 45": a hit of this size by damage type, before the resistance of the target.
static func typed_damage(stack: StackState, hit: float, rules: RulesConfig) -> String:
	var shares := Damage.type_shares(stack, rules)
	var amounts: Dictionary[StringName, String] = {}
	var total := 0.0
	for damage_type in shares:
		amounts[damage_type] = number(hit * shares[damage_type])
		total += snappedf(hit * shares[damage_type], 0.1) # so that the numbers shown add up
	return Glyph.damage_sum(amounts, number(total))


## "3", or "3.6": with one decimal only when it is not whole.
static func number(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")


## What the whole stack does with one attack, buffs included, before the resistance of the target.
static func total_damage(stack: StackState) -> float:
	return stack.count * stack.get_attack() * stack.get_damage_multiplier()


## "Total damage 10 × 3 +20%", then "36 (slash) + 9 (fire) = 45": the count, the attack of one creature and the buffs, without the
## parts that change nothing, and what that makes of each damage type.
static func damage_text(stack: StackState, rules: RulesConfig) -> String:
	var steps := number(stack.get_attack())
	if stack.type.kind == Ids.UNIT_KIND_CREATURE:
		steps = "%d × %s" % [stack.count, steps]
	var own_share := Damage.type_shares(stack, rules)[stack.type.damage_type]
	var buffs := roundi((stack.get_damage_multiplier() * own_share - 1.0) * 100.0)
	if buffs != 0:
		steps += " %+d%%" % buffs
	var damage := typed_damage(stack, total_damage(stack), rules)
	return "Total damage %s" % (damage if steps == number(total_damage(stack)) else steps + "\n" + damage)


## What the attack line has no room for: the total damage of the stack, then range, initiative and speed.
static func attack_text(stack: StackState, rules: RulesConfig) -> String:
	var lines: PackedStringArray = [damage_text(stack, rules)]
	if stack.get_shape(rules) != &"":
		lines.append("Attack shape: %s" % stack.get_shape(rules))
	lines.append("Range %s" % range_text(stack))
	lines.append("Initiative %d, speed %d" % [stack.get_stat(Ids.STAT_INI), stack.get_stat(Ids.STAT_MOV)])
	return "\n".join(lines)


## "12" after the heart, "6/12" for a hurt one: the first creature of a stack, or the whole unit.
static func hp_brief(stack: StackState) -> String:
	var left := "" if stack.top_hp >= stack.type.hp else "%d/" % stack.top_hp
	return "%s %s%d%s" % [Glyph.HP, left, stack.type.hp, "" if stack.temp_hp <= 0 else " +%d" % stack.temp_hp]


## The abilities and spells it can use, by name, each with its text for a tooltip.
static func skills(stack: StackState, rules: RulesConfig, in_battle: bool) -> Dictionary[String, String]:
	var type := stack.type
	var is_hero := stack.side == Ids.SIDE_HERO and (type.kind == Ids.UNIT_KIND_CHAMPION or type.kind == Ids.UNIT_KIND_COMMANDER)
	return terms(hero_ability_lines(type, rules) if is_hero else spell_lines(stack, rules, in_battle))


## Everything else its stat card names: what it always has and what it learned, which are good, then the buffs and debuffs on it.
## `is_delayed`: its next turn was pushed back.
static func card_traits(stack: StackState, rules: RulesConfig, is_delayed := false) -> Array[CardTrait]:
	var always := terms(passive_lines(stack.type))
	for trait_id: StringName in stack.type.traits:
		always[String(trait_id).capitalize()] = break_lines(TRAIT_TEXTS[trait_id])
	always.merge(terms(trait_lines(stack, rules)))
	var result: Array[CardTrait] = []
	for trait_name in always:
		result.append(CardTrait.create(trait_name, always[trait_name], true))
	for line in effects(stack):
		var turns := "" if line.turns_left == 0 else " %s%d" % [Glyph.DAYS, line.turns_left]
		result.append(CardTrait.create(line.text + turns, "%s (%s)" % [line.text, line.duration], line.is_buff))
	if is_delayed:
		result.append(CardTrait.create("Turn pushed back", "Its next turn comes later", false))
	return result


## The highest first; &"physical" stands for three equal physical types.
static func _resistances(stack: StackState, weak: bool) -> Dictionary[StringName, int]:
	var values: Dictionary[StringName, int] = {}
	for damage_type in Ids.DAMAGE_TYPES:
		values[damage_type] = stack.get_resistance(damage_type)
	var first := values[Ids.PHYSICAL_TYPES[0]]
	if Ids.PHYSICAL_TYPES.all(func(physical: StringName) -> bool: return values[physical] == first):
		for physical in Ids.PHYSICAL_TYPES:
			values.erase(physical)
		values[&"physical"] = first
	var names: Array[StringName] = values.keys()
	names = names.filter(func(damage_type: StringName) -> bool:
		return values[damage_type] < 0 if weak else values[damage_type] > 0)
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return absi(values[a]) > absi(values[b]))
	var result: Dictionary[StringName, int] = {}
	for damage_type in names:
		result[damage_type] = values[damage_type]
	return result


## Statuses, then the auras that reach the unit.
static func effects(stack: StackState) -> Array[EffectLine]:
	var result: Array[EffectLine] = []
	for effect: StatusEffects.Effect in stack.statuses.get_effects():
		var line := EffectLine.new()
		var parts: PackedStringArray = []
		for stat: StringName in effect.stats:
			if stat == Ids.STAT_DAMAGE_PCT:
				parts.append("Damage %+d%%" % roundi((effect.mult - 1.0) * 100.0))
			elif effect.kind != StatusEffects.DEFEND and effect.mult != 1.0:
				parts.append("%s %+d%%" % [_short(stat), roundi((effect.mult - 1.0) * 100.0)])
			elif effect.add != 0:
				parts.append("%s %+d" % [_short(stat), effect.add])
			else:
				parts.append("%s x%s" % [_short(stat), String.num(effect.mult, 2)])
		line.text = ", ".join(parts)
		if effect.kind == StatusEffects.DEFEND:
			line.text = "Defend: " + line.text
		line.is_trait = effect.kind != StatusEffects.DEFEND
		line.is_buff = effect.add > 0 or effect.mult > 1.0
		if effect.turns_left <= 0:
			line.duration = "until its next turn"
		elif effect.turns_left >= StatusEffects.WHOLE_BATTLE:
			line.duration = "this battle"
		else:
			line.duration = "%d more turn%s" % [effect.turns_left, "" if effect.turns_left == 1 else "s"]
			line.turns_left = effect.turns_left
		result.append(line)
	for source: StringName in stack.auras:
		var special := stack.auras[source]
		var line := EffectLine.new()
		var unit := "%" if special.stat == Ids.STAT_DAMAGE_PCT else ""
		line.text = "%s %+d%s" % [_short(special.stat), special.amount, unit]
		line.is_buff = special.amount > 0
		line.duration = "%s, while close" % special.display_name
		result.append(line)
	return result


static func _short(stat: StringName) -> String:
	match stat:
		Ids.STAT_DAMAGE_PCT:
			return "Damage"
		Ids.STAT_ATTACK_RANGE:
			return "Range"
		Ids.STAT_MOV:
			return "Speed"
		Ids.STAT_RESIST:
			return "Resistance"
	return String(stat).to_upper()


static func _row(label: String, value: String) -> Row:
	var row := Row.new()
	row.label = label
	row.value = value
	return row


static func _stat_row(label: String, stack: StackState, stat: StringName) -> Row:
	var value := stack.get_stat(stat)
	var base := stack.get_unraised_stat(stat)
	var row := _row(label, str(value))
	if value != base:
		row.base = str(base)
		row.change = 1 if value > base else -1
	return row
