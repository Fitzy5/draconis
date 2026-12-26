class_name CardData
extends EffectData
## Definition of a card type, loaded from data/cards/*.tres. Read-only at runtime:
## the party owns card instances (CardCollection) that point at a CardData by id.
## The effect fields (what it does, target, amount, arenas) come from EffectData;
## a card adds the mana cost, its tier, its rarity and whether it can be found. Which fields an effect uses is in data/README.md.

const MAX_TIER := 3

@export var cost: int = 0 ## Mana needed to play it.
@export var tier: int = 1 ## 1..MAX_TIER: which level-up offers it can be in (4b.4.11) and the army's power (4b.4.8).
@export var tree: StringName = &"" ## Skill tree that opens and strengthens it, one of SkillData.TREES. Empty = always usable. The player sees it as SkillData.KIND_NAMES.
@export var rarity: StringName = Ids.RARITY_COMMON ## One of Ids.RARITIES: how often level-up offers show it (4b.4.11).

## False = never found: no level-up, loot or boss gives it (Content.obtainable_cards). The basic spells every
## new game starts with (4f).
@export var is_obtainable: bool = true


## "Tier 2 attack ability": what a skill must open before the commander can use it. "" for a card that needs none.
func describe_kind() -> String:
	return "Tier %d %s ability" % [tier, SkillData.KIND_NAMES[tree]] if tree != &"" else ""


func _validate_own_fields(problems: PackedStringArray) -> void:
	if cost < 0:
		problems.append("cost must not be negative (got %d)" % cost)
	if tier < 1 or tier > MAX_TIER:
		problems.append("tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
	if tree != &"" and not SkillData.TREES.has(tree):
		problems.append("tree '%s' is not one of %s" % [tree, SkillData.TREES])
	if not Ids.RARITIES.has(rarity):
		problems.append("rarity '%s' is not one of %s" % [rarity, Ids.RARITIES])
