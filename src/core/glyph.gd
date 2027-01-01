class_name Glyph
extends RefCounted
## The small icons that stand in texts instead of words: "♥ 12" for "HP 12". They are letters of art/fonts/icons.ttf, which the
## theme's fonts fall back to, so any Label, Button, tooltip or Label3D shows them in the color of its text.
## IconLine shows them in their own colors, with a tooltip that says what they mean.

# --- made by tools/make_icon_font.py ---
const HP := "\ue000"
const ATK := "\ue001"
const RESIST := "\ue002"
const INI := "\ue003"
const SPEED := "\ue004"
const POWER := "\ue005"
const MANA := "\ue006"
const RANGE := "\ue007"
const SHOTS := "\ue008"
const BOOK := "\ue009"
const GOLD := "\ue00a"
const STAMINA := "\ue00b"
const STEALTH := "\ue00c"
const EYE := "\ue00d"
const DAYS := "\ue00e"
const GOAL := "\ue00f"
const THREAT := "\ue010"
const HERO := "\ue011"
const STACK := "\ue012"
const ONE := "\ue013"
const ALL := "\ue014"
const AREA := "\ue015"
const CHAIN := "\ue016"
const CARDS := "\ue017"
const SOONER := "\ue018"
const LATER := "\ue019"
const DAMAGE := "\ue01a"
const PIERCING := "\ue01b"
const SLASH := "\ue01c"
const BLUNT := "\ue01d"
const COLD := "\ue01e"
const EARTH := "\ue01f"
const FIRE := "\ue020"
const ENERGY := "\ue021"
const MAP := "\ue022"
const DUNGEON := "\ue023"
const LOCK := "\ue024"
const HOME := "\ue025"
const BAG := "\ue026"
const RETALIATE := "\ue027"
const WIN := "\ue028"
const OK := "\ue029"
const TURN := "\ue02a"
const LOST := "\ue02b"
## What each one means, for tooltips.
const MEANINGS: Dictionary[String, String] = {
	HP: "Hit points",
	ATK: "Attack",
	RESIST: "Physical resistance",
	INI: "Initiative: how often it acts. Twice as much, twice the turns",
	SPEED: "Speed",
	POWER: "Ability Power",
	MANA: "Mana",
	RANGE: "Range",
	SHOTS: "Shots left",
	BOOK: "Knowledge: mana for a battle",
	GOLD: "Gold",
	STAMINA: "Stamina: how far the party can still walk today",
	STEALTH: "Stealth",
	EYE: "Sight",
	DAYS: "Days left",
	GOAL: "Goal",
	THREAT: "Threat",
	HERO: "Heroes",
	STACK: "Soldiers",
	ONE: "One unit",
	ALL: "All of them",
	AREA: "An area, friends too",
	CHAIN: "Jumps to the nearest others",
	CARDS: "Ability cards",
	SOONER: "Acts next",
	LATER: "Loses a turn",
	DAMAGE: "Damage",
	PIERCING: "Piercing",
	SLASH: "Slash",
	BLUNT: "Blunt",
	COLD: "Cold",
	EARTH: "Earth",
	FIRE: "Fire",
	ENERGY: "Energy",
	MAP: "Only on the map",
	DUNGEON: "In dungeons",
	LOCK: "Locked",
	HOME: "Home",
	BAG: "In stock",
	RETALIATE: "Strikes back",
	WIN: "Chance to win",
	OK: "Take it",
	TURN: "Ends the turn",
	LOST: "Creatures lost",
}
const BY_NAME: Dictionary[String, String] = {
	"HP": HP,
	"ATK": ATK,
	"RESIST": RESIST,
	"INI": INI,
	"SPEED": SPEED,
	"POWER": POWER,
	"MANA": MANA,
	"RANGE": RANGE,
	"SHOTS": SHOTS,
	"BOOK": BOOK,
	"GOLD": GOLD,
	"STAMINA": STAMINA,
	"STEALTH": STEALTH,
	"EYE": EYE,
	"DAYS": DAYS,
	"GOAL": GOAL,
	"THREAT": THREAT,
	"HERO": HERO,
	"STACK": STACK,
	"ONE": ONE,
	"ALL": ALL,
	"AREA": AREA,
	"CHAIN": CHAIN,
	"CARDS": CARDS,
	"SOONER": SOONER,
	"LATER": LATER,
	"DAMAGE": DAMAGE,
	"PIERCING": PIERCING,
	"SLASH": SLASH,
	"BLUNT": BLUNT,
	"COLD": COLD,
	"EARTH": EARTH,
	"FIRE": FIRE,
	"ENERGY": ENERGY,
	"MAP": MAP,
	"DUNGEON": DUNGEON,
	"LOCK": LOCK,
	"HOME": HOME,
	"BAG": BAG,
	"RETALIATE": RETALIATE,
	"WIN": WIN,
	"OK": OK,
	"TURN": TURN,
	"LOST": LOST,
}
# --- end ---

const THREATS: Array[StringName] = [PowerRating.THREAT_WEAK, PowerRating.THREAT_EVEN, PowerRating.THREAT_STRONG, PowerRating.THREAT_DEADLY]
const STATS: Dictionary[StringName, String] = {
	Ids.STAT_HP: HP, Ids.STAT_ATK: ATK, Ids.STAT_RESIST: RESIST, Ids.STAT_INI: INI, Ids.STAT_MOV: SPEED, Ids.STAT_MAG: POWER,
	Ids.STAT_ATTACK_RANGE: RANGE, Ids.STAT_DAMAGE_PCT: DAMAGE,
}
const DAMAGE_TYPES: Dictionary[StringName, String] = {
	Ids.DAMAGE_PIERCING: PIERCING, Ids.DAMAGE_SLASH: SLASH, Ids.DAMAGE_BLUNT: BLUNT, Ids.DAMAGE_COLD: COLD,
	Ids.DAMAGE_EARTH: EARTH, Ids.DAMAGE_FIRE: FIRE, Ids.DAMAGE_ENERGY: ENERGY, &"physical": RESIST,
}
const TARGETS: Dictionary[StringName, String] = {
	Ids.TARGET_ALLY: ONE, Ids.TARGET_ENEMY: ONE, Ids.TARGET_ALL_ALLIES: ALL, Ids.TARGET_ALL_ENEMIES: ALL,
	Ids.TARGET_AREA: AREA, Ids.TARGET_NONE: "",
}

static var _type_names: RegEx


## What a card or an ability does, without a word: its size and kind, whom it reaches, and for how long. `amount` is X as
## it is now, 0 for the one written in the data. The full text belongs in the tooltip.
static func effect(definition: EffectData, amount := 0) -> String:
	var x := amount if amount != 0 else definition.amount
	var parts: PackedStringArray = []
	match definition.effect:
		Ids.EFFECT_DAMAGE:
			parts.append("%s%d" % [DAMAGE_TYPES[definition.damage_type], absi(x)])
		Ids.EFFECT_HEAL:
			parts.append("%s+%d" % [HP, absi(x)])
		Ids.EFFECT_DRAW:
			parts.append("%s+%d" % [CARDS, x])
		Ids.EFFECT_ACT_NOW:
			parts.append(SOONER)
		Ids.EFFECT_DELAY:
			parts.append(LATER)
		Ids.EFFECT_DAMAGE_PCT:
			parts.append("%s%+d%%" % [DAMAGE, x])
		Ids.EFFECT_MODIFY_INITIATIVE:
			parts.append("%s%+d" % [INI, x])
		Ids.EFFECT_MODIFY_STAT:
			parts.append("%s%+d%s" % [STATS[definition.stat], x, "%" if definition.is_percent else ""])
	if definition.target == Ids.TARGET_AREA:
		parts.append("%s%d" % [AREA, definition.area_size])
	elif TARGETS[definition.target] != "":
		parts.append(TARGETS[definition.target])
	if definition.chain_count > 0:
		parts.append("%s%d" % [CHAIN, definition.chain_count])
	if definition.duration_turns > 0:
		parts.append("%s%d" % [DAYS, definition.duration_turns])
	return " ".join(parts)


## "36 (slash) + 9 (fire) = 45": the damage of each type with its symbol (damage type -> text), and `total` when there is more than one.
## &"" is damage without a type.
static func damage_sum(amounts: Dictionary[StringName, String], total: String) -> String:
	var parts: PackedStringArray = []
	for damage_type in amounts:
		parts.append(amounts[damage_type] if damage_type == &"" else "%s %s" % [amounts[damage_type], DAMAGE_TYPES[damage_type]])
	return " + ".join(parts) + (" = " + total if parts.size() > 1 else "")


## A text with the symbol of each damage type instead of its name: "Deal 14 (fire) damage". Names like "Fire Bolt" stay.
static func with_symbols(text: String) -> String:
	if _type_names == null:
		_type_names = RegEx.create_from_string("\\b(%s)\\b" % "|".join(Ids.DAMAGE_TYPES))
	var result := ""
	var at := 0
	for found in _type_names.search_all(text):
		result += text.substr(at, found.get_start() - at) + DAMAGE_TYPES[StringName(found.get_string())]
		at = found.get_end()
	return result + text.substr(at)


## A skull for every step of a threat, from one to four.
static func threat(level: StringName) -> String:
	return THREAT.repeat(THREATS.find(level) + 1)


## One line for each kind of icon in a text: "♥ Hit points".
static func legend(text: String) -> String:
	var lines: PackedStringArray = []
	for letter in text:
		var line := "%s %s" % [letter, MEANINGS.get(letter, "")]
		if MEANINGS.has(letter) and not lines.has(line):
			lines.append(line)
	return "\n".join(lines)
