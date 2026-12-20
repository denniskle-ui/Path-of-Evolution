extends Node
## Loads all game content from res://data/<category>/*.json into memory.
## Each JSON file holds an array of entries; every entry needs a unique "id".
## Data module: pure content, no game rules.

const DATA_ROOT := "res://data"
const CATEGORIES: PackedStringArray = [
	"classes", "skills", "fusions", "items", "traits", "inherent",
]

## category -> { id -> Dictionary }
var _tables: Dictionary = {}
var errors: PackedStringArray = []


func _ready() -> void:
	reload()


func reload() -> void:
	_tables.clear()
	errors.clear()
	for category in CATEGORIES:
		_tables[category] = _load_category(category)
	if not errors.is_empty():
		for e in errors:
			push_error("DataRegistry: " + e)


func get_entry(category: String, id: String) -> Dictionary:
	return _tables.get(category, {}).get(id, {})


func has_entry(category: String, id: String) -> bool:
	return _tables.get(category, {}).has(id)


func get_all(category: String) -> Array:
	return _tables.get(category, {}).values()


func count(category: String) -> int:
	return _tables.get(category, {}).size()


func _load_category(category: String) -> Dictionary:
	var table := {}
	var dir_path := DATA_ROOT.path_join(category)
	var files := DirAccess.get_files_at(dir_path)
	files.sort()
	for file_name in files:
		if not file_name.ends_with(".json"):
			continue
		var path := dir_path.path_join(file_name)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_ARRAY:
			errors.append("%s: expected a JSON array" % path)
			continue
		for entry in parsed:
			if typeof(entry) != TYPE_DICTIONARY or not entry.has("id"):
				errors.append("%s: entry without id" % path)
				continue
			if table.has(entry.id):
				errors.append("%s: duplicate id '%s'" % [path, entry.id])
				continue
			table[entry.id] = entry
	return table
