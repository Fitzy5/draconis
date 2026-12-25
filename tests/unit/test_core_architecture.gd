extends GutTest
# M1-T1: guards the architecture rules for src/core.
# - Every core script parses, has a class_name, and does not extend Node (logic lives outside scenes).
# - Every class named in ROADMAP section 3 / docs/architecture.md exists.
# - Every remaining "# STUB M1-T1" fails loudly (push_error) if it is ever called, so a later task
#   cannot pass its tests by accident through a stub. GUT counts push_error as a test failure.
# - No TODO / "not implemented" text in src/ (CLAUDE.md "no fake completion" check).
# M9-T1: the same rules for the phase 2 classes and their "# STUB M9-T1 -> <task>" stubs.
# M15-T1: and for the phase 3 classes and their "# STUB M15-T1 -> <task>" stubs.

const CORE_DIR := "res://src/core"
const STUB_MARKER := "# STUB M1-T1"
const STUB_MARKER_V2 := "# STUB M9-T1"
const STUB_MARKER_V3 := "# STUB M15-T1"

const EXPECTED_CLASSES: Array[String] = [
	"Ids", "RulesConfig", "CardData", "DataCatalog", "Content",
	"ActionResult", "CombatAction", "EffectData", "AbilityData", "Rng", "StatusEffects", "Damage",
	"Grid", "Pathfinding", "CardCollection", "Deck",
	"OverworldState", "DungeonState", "GameState", "SaveSystem",
]

## Phase 2 classes (ROADMAP 4b, docs/architecture.md section 6), added in M9-T1.
const EXPECTED_CLASSES_V2: Array[String] = [
	"UnitTypeData", "StackState", "Army", "CommanderState", "Timeline", "PowerRating", "AutoCombat",
	"HeroProgression", "Recruiting", "UpgradePathData", "UpgradeState", "OverworldNav", "BattleState", "BattleCards", "BattleAI",
]

## Phase 3 classes (ROADMAP 4c, docs/architecture.md section 7), added in M15-T1.
const EXPECTED_CLASSES_V3: Array[String] = ["GearData", "GearState", "RoadProgress",
	"EncounterData", "StoryBeatData", "PassiveData", "PassiveState"] # the last four: 4d, added in M22-T1


## Version 1 classes deleted in M14-T1 (docs/architecture.md 6.4): the six-hero battle and its data.
const DELETED_CLASSES: Array[String] = [
	"CombatState", "CardEffects", "EnemyAI", "Initiative", "UnitState", "UnitData", "EnemyData", "Stats",
	"QuickBattle", "BattleRewards", "CombatView", "CombatInput", "CombatSandbox", "GridView", "CombatHud",
	"UnitPanel", "TurnOrderBar", "CardHand", "CombatResult",
]


func _core_script_paths() -> Array[String]:
	var paths: Array[String] = []
	for file_name in DirAccess.get_files_at(CORE_DIR):
		if file_name.ends_with(".gd"):
			paths.append(CORE_DIR.path_join(file_name))
	paths.sort()
	return paths


func _source_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".gd"):
			found.append(dir_path.path_join(file_name))
	for sub_dir in DirAccess.get_directories_at(dir_path):
		found.append_array(_source_files(dir_path.path_join(sub_dir)))
	return found


func test_core_folder_has_scripts():
	assert_gt(_core_script_paths().size(), 0, "src/core should contain the core scripts")


func test_every_core_script_parses_and_is_not_a_node():
	for path in _core_script_paths():
		var script: GDScript = load(path)
		assert_not_null(script, "%s should load" % path)
		if script == null:
			continue
		assert_true(script.can_instantiate(), "%s should compile without errors" % path)
		assert_ne(script.get_global_name(), &"", "%s should declare a class_name" % path)
		var base := String(script.get_instance_base_type())
		assert_false(base == "Node" or ClassDB.is_parent_class(base, "Node"),
			"%s extends %s; core logic must be RefCounted/Resource, never a Node" % [path, base])


func test_every_core_class_can_be_created_headless():
	for path in _core_script_paths():
		var script: GDScript = load(path)
		var instance: Object = script.new()
		assert_not_null(instance, "%s.new() should work with no arguments" % path)
		assert_true(instance is RefCounted, "%s should be reference counted" % path)


func test_expected_classes_exist_in_src_core():
	var registered := {}
	for entry in ProjectSettings.get_global_class_list():
		registered[String(entry["class"])] = String(entry["path"])
	var expected: Array[String] = EXPECTED_CLASSES.duplicate()
	expected.append_array(EXPECTED_CLASSES_V2)
	expected.append_array(EXPECTED_CLASSES_V3)
	for class_name_ in expected:
		assert_true(registered.has(class_name_), "class %s should exist" % class_name_)
		if registered.has(class_name_):
			assert_string_starts_with(registered[class_name_], CORE_DIR + "/",
				"class %s should live in src/core" % class_name_)


func test_deleted_version_1_classes_stay_deleted():
	var registered: Array[String] = []
	for entry in ProjectSettings.get_global_class_list():
		registered.append(String(entry["class"]))
	for class_name_ in DELETED_CLASSES:
		assert_does_not_have(registered, class_name_, "class %s was deleted in M14-T1" % class_name_)
	for folder in ["res://data/heroes", "res://data/enemies"]:
		assert_false(DirAccess.dir_exists_absolute(folder), "%s was replaced by data/units" % folder)


func test_every_stub_fails_loudly_when_called():
	var stubs := 0
	for path in _core_script_paths():
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			if not lines[i].strip_edges().begins_with(STUB_MARKER):
				continue
			stubs += 1
			var next_line := lines[i + 1].strip_edges() if i + 1 < lines.size() else ""
			assert_string_starts_with(next_line, "push_error(\"STUB M1-T1:",
				"%s:%d: a stub must push_error right after its marker" % [path, i + 1])
	if stubs == 0:
		pass_test("no M1-T1 stub is left in src/core (the last ones were done in M7-T1)")


func test_every_m9_t1_stub_names_its_task_and_fails_loudly():
	var marker := RegEx.create_from_string("^# STUB M9-T1 -> M(9|1[0-4])-T[0-9]+$")
	var stubs := 0
	for path in _core_script_paths():
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line := lines[i].strip_edges()
			if not line.begins_with(STUB_MARKER_V2):
				continue
			stubs += 1
			assert_not_null(marker.search(line),
				"%s:%d: marker must be '# STUB M9-T1 -> M<n>-T<n>' naming a phase 2 task" % [path, i + 1])
			var next_line := lines[i + 1].strip_edges() if i + 1 < lines.size() else ""
			assert_string_starts_with(next_line, "push_error(\"STUB M9-T1:",
				"%s:%d: a stub must push_error right after its marker" % [path, i + 1])
	if stubs == 0:
		pass_test("no M9-T1 stub is left in src/core")


func test_every_m15_t1_stub_names_its_task_and_fails_loudly():
	var marker := RegEx.create_from_string("^# STUB M15-T1 -> M1[5-9]-T[0-9]+$")
	for path in _core_script_paths():
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line := lines[i].strip_edges()
			if not line.begins_with(STUB_MARKER_V3):
				continue
			assert_not_null(marker.search(line),
				"%s:%d: marker must be '# STUB M15-T1 -> M<n>-T<n>' naming a phase 3 task" % [path, i + 1])
			var next_line := lines[i + 1].strip_edges() if i + 1 < lines.size() else ""
			assert_string_starts_with(next_line, "push_error(\"STUB M15-T1:",
				"%s:%d: a stub must push_error right after its marker" % [path, i + 1])
	pass_test("every M15-T1 stub left in src/core was checked")


func test_architecture_doc_lists_every_phase_2_and_3_class():
	var doc := FileAccess.get_file_as_string("res://docs/architecture.md")
	for class_name_ in EXPECTED_CLASSES_V2 + EXPECTED_CLASSES_V3:
		assert_string_contains(doc, "`%s`" % class_name_, "docs/architecture.md should describe %s" % class_name_)


func test_no_todo_or_not_implemented_in_src():
	var regex := RegEx.create_from_string("TODO|not implemented")
	var offenders: Array[String] = []
	for path in _source_files("res://src"):
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			if regex.search(lines[i]) != null:
				offenders.append("%s:%d %s" % [path, i + 1, lines[i].strip_edges()])
	assert_eq(offenders, [] as Array[String], "TODO / not implemented must not remain in src/")
