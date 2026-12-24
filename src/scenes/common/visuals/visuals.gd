class_name Visuals
extends RefCounted
## Every look in `data/visuals`, by id: which model, clips and effects go with a unit, map object, card or ability.
## Read-only and display only: scenes read it, src/core never does, and it is not saved. The files and who fills them
## in are listed in data/README.md ("Visuals").
## A look that is missing is no error: the lookups return null and the scene falls back to its primitive look.

const DEFAULT_DIR := "res://data/visuals"

var units := DataCatalog.new() ## UnitLook by unit type id.
var objects := DataCatalog.new() ## ObjectLook by object_look_id().
var projectiles := DataCatalog.new() ## ProjectileLook by its own id.
var spells := DataCatalog.new() ## SpellLook by card id, ability id or &"defend".
var encounters := DataCatalog.new() ## EncounterLook by encounter id.
var landmarks := DataCatalog.new() ## EncounterLook by landmark id.
var errors := PackedStringArray() ## Files that did not load or validate.

static var _shared: Visuals


## The game's looks, loaded on first use.
static func shared() -> Visuals:
	if _shared == null:
		_shared = load_from(DEFAULT_DIR)
		if not _shared.errors.is_empty():
			push_error("Visuals: %s" % "; ".join(_shared.errors))
	return _shared


## Loads the folders under `dir`; one that does not exist is empty.
static func load_from(dir: String) -> Visuals:
	var visuals := Visuals.new()
	visuals._load(visuals.units, dir.path_join("units"), UnitLook)
	visuals._load(visuals.objects, dir.path_join("objects"), ObjectLook)
	visuals._load(visuals.projectiles, dir.path_join("projectiles"), ProjectileLook)
	visuals._load(visuals.spells, dir.path_join("spells"), SpellLook)
	visuals._load(visuals.encounters, dir.path_join("encounters"), EncounterLook)
	visuals._load(visuals.landmarks, dir.path_join("landmarks"), EncounterLook)
	return visuals


## The look id of an entry of OverworldState.objects, most specific first: "resource_pile_gold",
## "dungeon_entrance_dungeon_02", else the object type.
static func object_look_id(entry: Dictionary) -> StringName:
	var detail := String(entry.get("resource", entry.get("dungeon_id", "")))
	return StringName(entry["type"] if detail == "" else "%s_%s" % [entry["type"], detail])


## The look of a map object: its own, else the one of its type, else null.
func get_object_look(entry: Dictionary) -> ObjectLook:
	var look := objects.get_by_id(object_look_id(entry)) as ObjectLook
	return look if look != null else objects.get_by_id(entry["type"]) as ObjectLook


## What the screens call a kind of place, from its look: Visuals.place_name(Ids.OBJECT_TOWN). The type itself when the
## look has no name.
static func place_name(object_type: StringName) -> String:
	var look := shared().objects.get_by_id(object_type) as ObjectLook
	return look.display_name if look != null and look.display_name != "" else String(object_type).capitalize()


func _load(catalog: DataCatalog, dir: String, type: Script) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	catalog.load_dir(dir, type)
	errors.append_array(catalog.errors)
