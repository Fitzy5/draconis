class_name DataCatalog
extends RefCounted
## Loads every definition resource in one folder (for example res://data/cards) and indexes it by id.
## Works for UnitTypeData and CardData: anything with an `id` and a `validate()` method.
## A broken file does not crash the game: it is skipped and described in `errors`.

var errors := PackedStringArray() ## One line per file that failed to load or validate.
var _by_id: Dictionary[StringName, Resource] = {}


## Loads every .tres/.res file directly inside dir_path. Each must be an instance of `expected`
## (for example CardData) and pass its validate(). Returns true when there were no errors.
## Calling it again adds to what is already loaded.
func load_dir(dir_path: String, expected: Script) -> bool:
	var error_count_before := errors.size()
	if not DirAccess.dir_exists_absolute(dir_path):
		errors.append("%s: folder not found" % dir_path)
		return false
	# list_directory also lists exported (remapped) resources, unlike DirAccess.
	var file_names := Array(ResourceLoader.list_directory(dir_path))
	file_names.sort()
	for file_name: String in file_names:
		if file_name.ends_with("/"):
			continue # sub-folder
		if not (file_name.ends_with(".tres") or file_name.ends_with(".res")):
			continue
		add_resource_from_path(dir_path.path_join(file_name), expected)
	return errors.size() == error_count_before


## Loads one resource file and adds it. Returns true when it was added.
func add_resource_from_path(path: String, expected: Script) -> bool:
	var resource := ResourceLoader.load(path)
	if resource == null:
		errors.append("%s: could not be loaded" % path)
		return false
	return add_resource(resource, expected, path)


## Adds a resource already in memory. `origin` names it in error messages.
## Returns true when it was added.
func add_resource(resource: Resource, expected: Script, origin: String = "") -> bool:
	var label := origin if not origin.is_empty() else str(resource)
	if not is_instance_of(resource, expected):
		errors.append("%s: is not a %s" % [label, expected.get_global_name()])
		return false
	var problems: PackedStringArray = resource.call("validate")
	if not problems.is_empty():
		errors.append("%s: %s" % [label, "; ".join(problems)])
		return false
	var resource_id: StringName = resource.get("id")
	if _by_id.has(resource_id):
		errors.append("%s: id '%s' is already used" % [label, resource_id])
		return false
	_by_id[resource_id] = resource
	return true


## Puts another definition in the place of the one with its id.
func replace(resource: Resource) -> void:
	_by_id[resource.get("id")] = resource


func has_id(resource_id: StringName) -> bool:
	return _by_id.has(resource_id)


## The definition with this id, or null.
func get_by_id(resource_id: StringName) -> Resource:
	return _by_id.get(resource_id, null)


## All ids, sorted, so iteration order never depends on the file system.
func get_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_by_id.keys())
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


## All definitions in id order.
func get_all() -> Array[Resource]:
	var all: Array[Resource] = []
	for resource_id in get_ids():
		all.append(_by_id[resource_id])
	return all


func size() -> int:
	return _by_id.size()
