class_name InventoryModel
extends RefCounted
## Inventory rules: which category an item belongs to, how owned items fill the grid slots,
## and filtering. The category tree comes from data/item_categories (group -> subgroup -> type);
## an item names its type with "weapon_type" or "item_type".
## Pure logic on plain data (GameState keeps the item_id -> count dictionary).


## Type id of an item, e.g. "one_hand_sword" or "potion". "" if unknown.
static func type_of(item_id: String) -> String:
	var item := DB.get_entry("items", item_id)
	return String(item.get("item_type", item.get("weapon_type", "")))


## Category chain from the top group down, e.g. ["equipment", "weapon", "one_hand_sword"].
static func path_of_type(type_id: String) -> Array:
	var path := []
	var id := type_id
	while id != "" and DB.has_entry("item_categories", id) and not path.has(id):
		path.push_front(id)
		id = String(DB.get_entry("item_categories", id).get("parent", ""))
	return path


static func path_of(item_id: String) -> Array:
	return path_of_type(type_of(item_id))


## Child categories of a category in data order; parent "" gives the top groups.
static func children(parent_id: String) -> Array:
	var result := []
	for c in DB.get_all("item_categories"):
		if String(c.get("parent", "")) == parent_id:
			result.append(c.id)
	return result


## First value of key found on the item's category chain, from the type upwards.
static func category_value(item_id: String, key: String, default: Variant = null) -> Variant:
	var path := path_of(item_id)
	for i in range(path.size() - 1, -1, -1):
		var c := DB.get_entry("item_categories", path[i])
		if c.has(key):
			return c[key]
	return default


static func stackable(item_id: String) -> bool:
	return bool(category_value(item_id, "stack", false))


static func capacity() -> int:
	return int(DB.bal("inventory/slots", 9999))


static func stack_max() -> int:
	return maxi(1, int(DB.bal("inventory/stack_max", 99)))


## Grid slots needed for count copies of an item.
static func slots_for(item_id: String, count: int) -> int:
	if count <= 0:
		return 0
	return ceili(float(count) / stack_max()) if stackable(item_id) else count


static func slots_used(inventory: Dictionary) -> int:
	var n := 0
	for item_id in inventory:
		n += slots_for(item_id, int(inventory[item_id]))
	return n


## Sort key: position of each category level in data order, then the item's position.
static func _sort_key(item_id: String, item_order: Dictionary, cat_order: Dictionary) -> Array:
	var key := []
	for id in path_of(item_id):
		key.append(int(cat_order.get(id, 9999)))
	while key.size() < 3:
		key.append(9999)
	key.append(int(item_order.get(ItemForge.base_of(item_id), 9999)))
	key.append(ItemForge.quality(item_id))
	return key


static func _key_less(a: Array, b: Array) -> bool:
	for k in mini(a.size(), b.size()):
		if a[k] != b[k]:
			return a[k] < b[k]
	return a.size() < b.size()


## Owned items as grid slots, sorted by category: one slot per equipment piece,
## stacks of up to stack_max for stackable items.
## equipped: item_id -> Array of { "name", "active", "sets" }, one per copy in use (GameState.equipped_map).
## Each slot: { "item": id, "count": n, "equipped_by": name or "", "active": worn right now, "sets": numbers }.
static func build_slots(inventory: Dictionary, equipped: Dictionary = {}) -> Array:
	var item_order := {}
	var i := 0
	for item in DB.get_all("items"):
		item_order[item.id] = i
		i += 1
	var cat_order := {}
	i = 0
	for c in DB.get_all("item_categories"):
		cat_order[c.id] = i
		i += 1
	var ids := inventory.keys().filter(func(id): return int(inventory[id]) > 0)
	var keys := {}
	for id in ids:
		keys[id] = _sort_key(id, item_order, cat_order)
	ids.sort_custom(func(a, b): return _key_less(keys[a], keys[b]))
	var slots := []
	for item_id in ids:
		var count := int(inventory[item_id])
		if stackable(item_id):
			while count > 0:
				var n := mini(count, stack_max())
				slots.append({"item": item_id, "count": n, "equipped_by": ""})
				count -= n
		else:
			var wearers: Array = equipped.get(item_id, [])
			for k in count:
				var by: Dictionary = wearers[k] if k < wearers.size() else {}
				slots.append({"item": item_id, "count": 1, "equipped_by": by.get("name", ""), "active": by.get("active", false), "sets": by.get("sets", [])})
	return slots


## Slots whose item lies under the given category ("" = all).
static func filter_slots(slots: Array, category_id: String) -> Array:
	if category_id == "":
		return slots
	return slots.filter(func(s): return path_of(s.item).has(category_id))


## How many slots fall under each category: category_id -> slot count.
static func count_by_category(slots: Array) -> Dictionary:
	var counts := {}
	for s in slots:
		for id in path_of(s.item):
			counts[id] = int(counts.get(id, 0)) + 1
	return counts
