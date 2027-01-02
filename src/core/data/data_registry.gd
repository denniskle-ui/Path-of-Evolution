extends Node
## Loads all game content from res://data/<category>/*.json into memory.
## Each JSON file holds an array of entries; every entry needs a unique "id".
## Data module: pure content, no game rules.

const DATA_ROOT := "res://data"
const CATEGORIES: PackedStringArray = [
	"classes", "skills", "fusions", "items", "traits", "inherent",
	"monsters", "areas", "characters", "sprite_layers", "credits", "effects", "i18n",
	"item_categories", "formations", "races", "town", "interiors", "houses", "minions", "quests", "sounds",
]
const BALANCE_PATH := "res://data/balance.json"

## category -> { id -> Dictionary }
var _tables: Dictionary = {}
## Entries of improved items made so far, see ItemForge.
var _made: Dictionary = {}
var errors: PackedStringArray = []
## All tunable numbers from data/balance.json (one JSON object).
var balance: Dictionary = {}


func _ready() -> void:
	reload()
	DB.registry = self


func reload() -> void:
	_tables.clear()
	_made.clear()
	errors.clear()
	for category in CATEGORIES:
		_tables[category] = _load_category(category)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BALANCE_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		balance = parsed
	else:
		errors.append("%s: expected a JSON object" % BALANCE_PATH)
	if not errors.is_empty():
		for e in errors:
			push_error("DataRegistry: " + e)


func get_entry(category: String, id: String) -> Dictionary:
	var table: Dictionary = _tables.get(category, {})
	if category == "items" and id.contains("+") and not table.has(id):  # improved equipment
		if not _made.has(id):
			_made[id] = ItemForge.derive(id)
		return _made[id]
	return table.get(id, {})


func has_entry(category: String, id: String) -> bool:
	return _tables.get(category, {}).has(ItemForge.base_of(id) if category == "items" else id)


## All entries of a category in file order.
func get_all(category: String) -> Array:
	return _tables.get(category, {}).values()


## Reads a value from balance.json by path, e.g. bal("combat/crit_base", 0.05).
func bal(path: String, default: Variant = null) -> Variant:
	var node: Variant = balance
	for key in path.split("/"):
		if typeof(node) != TYPE_DICTIONARY or not node.has(key):
			return default
		node = node[key]
	return node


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
