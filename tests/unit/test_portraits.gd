extends GutTest
# M11-T7: every unit, champion, enemy and the commander in data/ has a portrait that loads,
# and a missing one falls back to the generic portrait.

const SIZE := Vector2(256, 256)


func _check_folder(dir: String, script: Script) -> void:
	var catalog := DataCatalog.new()
	catalog.load_dir(dir, script)
	assert_eq(catalog.errors.size(), 0, "%s loads cleanly: %s" % [dir, catalog.errors])
	var files := 0
	for file in ResourceLoader.list_directory(dir):
		if not file.ends_with(".tres"):
			continue
		files += 1
		var definition := ResourceLoader.load(dir.path_join(file))
		var id := file.get_basename()
		var portrait: String = definition.portrait
		assert_eq(portrait, "res://art/portraits/%s.png" % id, "%s/%s names its own portrait" % [dir, id])
		assert_true(ResourceLoader.exists(portrait), "%s exists" % portrait)
		assert_eq(Portraits.path_for(portrait), portrait, "%s is not replaced by the generic one" % id)
		var texture := ResourceLoader.load(portrait) as Texture2D
		assert_not_null(texture, "%s loads" % portrait)
		if texture != null:
			assert_eq(texture.get_size(), SIZE, "%s size" % portrait)
	assert_gt(files, 0, "%s has unit files" % dir)


func test_every_unit_champion_and_the_commander_has_a_portrait() -> void:
	_check_folder("res://data/units", UnitTypeData)


func test_every_hero_has_a_portrait() -> void:
	_check_folder("res://data/heroes", UnitData)


func test_every_enemy_has_a_portrait() -> void:
	_check_folder("res://data/enemies", EnemyData)


func test_generic_portrait_loads() -> void:
	var texture := ResourceLoader.load(Portraits.GENERIC) as Texture2D
	assert_not_null(texture)
	assert_eq(texture.get_size(), SIZE)


func test_missing_portrait_falls_back_to_generic() -> void:
	var generic := ResourceLoader.load(Portraits.GENERIC) as Texture2D
	for portrait: String in ["", "res://art/portraits/no_such_unit.png"]:
		assert_eq(Portraits.path_for(portrait), Portraits.GENERIC, "path for '%s'" % portrait)
		assert_same(Portraits.load_for(portrait), generic, "texture for '%s'" % portrait)


func test_a_path_that_is_not_an_image_falls_back_to_generic() -> void:
	var not_an_image := "res://data/units/wolf.tres"
	assert_same(Portraits.load_for(not_an_image), ResourceLoader.load(Portraits.GENERIC))


func test_a_unit_without_a_portrait_is_still_valid() -> void:
	var definition := (ResourceLoader.load("res://data/units/wolf.tres") as UnitTypeData).duplicate() as UnitTypeData
	definition.portrait = ""
	assert_eq(definition.validate().size(), 0)
	assert_not_null(Portraits.load_for(definition.portrait))
