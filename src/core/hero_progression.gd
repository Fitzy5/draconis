class_name HeroProgression
extends RefCounted
## Commander XP, levels and level-up card offers (ROADMAP 4b.4.11). Stateless: the state is in
## CommanderState (level, xp, SP, KN, pending_offer), which GameState saves.
##   XP from a victory    = power of the enemy creatures killed / xp_power_divisor
##   XP to go from L to L+1 = xp_level_base * L * (L + 1) / 2   (100, 300, 600, 1000, ...)
##   each level: + HP, +1 SP on odd levels, +1 KN on even levels, and an offer of 3 different cards
##   with tier <= 1 + floor(level / offer_tier_step), weighted by rarity, rolled with the game Rng.
## The offer is stored in CommanderState.pending_offer before it is shown, so quitting cannot reroll it.
## New: v1 showed XP but never used it.


## XP for a victory in which creatures worth `killed_power` died.
static func xp_for_victory(killed_power: float, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M12-T1
	push_error("STUB M9-T1: HeroProgression.xp_for_victory (done in M12-T1) %f %s" % [killed_power, rules])
	return 0


## Total XP needed to reach `level` (level 1 needs 0).
static func xp_for_level(level: int, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M12-T1
	push_error("STUB M9-T1: HeroProgression.xp_for_level (done in M12-T1) %d %s" % [level, rules])
	return 0


## Adds XP and applies every level gained (stats, and an offer for the first level with none pending).
## Returns the number of levels gained.
static func add_xp(commander: CommanderState, amount: int, cards: DataCatalog, rng: Rng, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M12-T1
	push_error("STUB M9-T1: HeroProgression.add_xp (done in M12-T1) %s %d %s %s %s" % [commander, amount, cards, rng, rules])
	return 0


## 3 different card ids for a commander at `level`, tier-capped and weighted by rarity.
static func roll_offer(level: int, cards: DataCatalog, rng: Rng, rules: RulesConfig) -> Array[StringName]:
	# STUB M9-T1 -> M12-T1
	push_error("STUB M9-T1: HeroProgression.roll_offer (done in M12-T1) %d %s %s %s" % [level, cards, rng, rules])
	return []


## Picks one card of the pending offer: adds it to the collection, clears the offer.
## False (nothing changes) when the card is not in the offer.
static func choose_offer(commander: CommanderState, card_id: StringName, collection: CardCollection) -> bool:
	# STUB M9-T1 -> M12-T1
	push_error("STUB M9-T1: HeroProgression.choose_offer (done in M12-T1) %s %s %s" % [commander, card_id, collection])
	return false
