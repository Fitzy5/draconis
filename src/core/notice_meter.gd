class_name NoticeMeter
extends RefCounted
## How much one enemy group has noticed the party (ROADMAP 4j.1): 0 = nothing, 1 = it has seen you and the battle starts.
##   fill = base fill * closeness * (1 - stealth / 100) * (sneaking factor, if sneaking)
## It fills while the party is within the group's notice range and seen, and falls otherwise. The amounts are per unit
## the party walks on the map and per second in a dungeon, so standing still on the map changes nothing. Numbers come
## from RulesConfig, by arena. Stealth is Army.get_stealth. The caller works out distance and line of sight.

const FULL := 1.0

var value: float = 0.0: ## 0 to FULL.
	set(new_value):
		value = clampf(new_value, 0.0, FULL)


## How much faster or slower the meter fills at this distance: notice_closeness_near right at the group, evenly down to
## notice_closeness_far at the edge of the range. 0 outside the range.
static func closeness(distance: float, arena: StringName, rules: RulesConfig) -> float:
	var notice_range: float = rules.notice_range[arena]
	if distance > notice_range:
		return 0.0
	return lerpf(rules.notice_closeness_near, rules.notice_closeness_far, maxf(0.0, distance) / notice_range)


## What the meter gains per unit walked (map) or second (dungeon) with the party this far away and seen.
static func fill_rate(distance: float, stealth: float, is_sneaking: bool, arena: StringName, rules: RulesConfig) -> float:
	var rate := rules.notice_fill[arena] * closeness(distance, arena, rules) * (1.0 - clampf(stealth, 0.0, 100.0) / 100.0)
	return rate * rules.sneak_notice_factor[arena] if is_sneaking else rate


## Moves the meter on by `amount`: units the party walked on the map, seconds in a dungeon. `distance` holds for all of
## it, so a long walk goes in small steps. `is_seen` false = a wall is in the way or the enemy looks elsewhere.
func advance(amount: float, distance: float, stealth: float, is_sneaking: bool, arena: StringName, rules: RulesConfig,
		is_seen := true) -> void:
	if amount < 0.0:
		push_error("NoticeMeter.advance: amount must not be negative (got %s)" % amount)
		return
	if is_seen and distance <= rules.notice_range[arena]:
		value += amount * fill_rate(distance, stealth, is_sneaking, arena, rules)
	else:
		value -= amount * rules.notice_fall[arena]


## A hit of the sword in a dungeon is heard: it fills a part of the meter whatever the stealth.
func add_hit(rules: RulesConfig) -> void:
	value += rules.strike_notice_fill


## High enough for the group to start chasing the party.
func is_alarmed(rules: RulesConfig) -> bool:
	return value >= rules.notice_chase_at


## The group has seen the party: the battle starts.
func is_full() -> bool:
	return value >= FULL
