class_name ItemForge
extends RefCounted
## Improved equipment. A copy that has been worked on has its own item id that says what was done:
## "old_sword+2x1:ruby,amber" = quality 2 (0 to 3), one extra place, two gems set. DataRegistry
## makes the entry for such an id from the plain item (derive), so everything else treats it as an
## item like any other. Numbers: data/balance.json "forge", who works on what: data/interiors "forge".

const MAX_QUALITY := 3


static func base_of(id: String) -> String:
	return id.get_slice("+", 0)


## { "base", "quality", "extra" (places drilled in the workshop), "gems" }
static func parse(id: String) -> Dictionary:
	var out := {"base": base_of(id), "quality": 0, "extra": 0, "gems": []}
	if id.contains("+"):
		var work := id.get_slice("+", 1)
		var numbers := work.get_slice(":", 0)
		out.quality = clampi(int(numbers.get_slice("x", 0)), 0, MAX_QUALITY)
		out.extra = int(numbers.get_slice("x", 1)) if numbers.contains("x") else 0
		if work.contains(":"):
			out.gems = Array(work.get_slice(":", 1).split(",", false))
	return out


static func make_id(work: Dictionary) -> String:
	if int(work.quality) == 0 and int(work.extra) == 0:
		return work.base
	var id := "%s+%d" % [work.base, work.quality]
	if int(work.extra) > 0:
		id += "x%d" % work.extra
	return id if work.gems.is_empty() else id + ":" + ",".join(work.gems)


static func with(id: String, change: Dictionary) -> String:
	return make_id(parse(id).merged(change, true))


static func quality(id: String) -> int:
	return parse(id).quality


## Places for gems: from the quality, and the ones drilled.
static func places(id: String) -> int:
	var work := parse(id)
	return int(DB.bal("forge/places", [0, 1, 1, 2])[work.quality]) + int(work.extra)


static func is_equipment(id: String) -> bool:
	return InventoryModel.path_of(id).has("equipment")


## What a gem gives in this item: { stat: value }.
static func gem_bonus(gem: String, in_quality: int) -> Dictionary:
	var out := {}
	var bonus: Dictionary = DB.get_entry("items", gem).get("gem", {})
	for s in bonus:
		out[s] = roundi(float(bonus[s]) * float(DB.bal("forge/gem_power", [1, 1, 1.5, 1.5])[in_quality]))
	return out


## The entry of an improved item, {} if there is no such plain item.
static func derive(id: String) -> Dictionary:
	var work := parse(id)
	var item := DB.get_entry("items", work.base).duplicate()
	if item.is_empty():
		return {}
	var q: int = work.quality
	var bonus: Dictionary = item.get("stat_bonus", {}).duplicate()
	var best := 0.0
	for s in bonus:
		best = maxf(best, float(bonus[s]))
	for s in bonus:
		var v := float(bonus[s])
		if v > 0.0:
			# The main value grows with every step, small ones only when it is worth a point.
			var more := roundi(v * float(DB.bal("forge/stats", [0, 0, 0, 0])[q]))
			bonus[s] = v + (maxi(q, more) if v == best else more)
	for gem in work.gems:
		var g := gem_bonus(gem, q)
		for s in g:
			bonus[s] = float(bonus.get(s, 0)) + g[s]
	if not bonus.is_empty():
		item["stat_bonus"] = bonus
	if item.has("block"):
		item["block"] = float(item.block) + q * float(DB.bal("forge/block", 0.01))
	# Armor and tools have an own picture for every quality.
	var icons: Array = item.get("art", {}).get("icons", [])
	if icons.size() > q:
		item["art"] = item.art.merged({"icon": icons[q]}, true)
	item["id"] = id
	return item


# --- Who works on it -----------------------------------------------------------------

## True if the craft of this house works on the item.
static func fits(house: String, id: String) -> bool:
	var kinds: Array = DB.get_entry("interiors", house).get("forge", {}).get("kinds", [])
	return InventoryModel.path_of(id).any(func(k): return kinds.has(k))


## Price of the next quality in this house: { "gold", "items" }.
static func cost(house: String, id: String) -> Dictionary:
	var q := quality(id)
	if q >= MAX_QUALITY:
		return {}
	return {"gold": _gold("gold", q, id), "items": DB.get_entry("interiors", house).forge.items[q]}


## Price of a drilled place: { "gold", "items" }.
static func drill_cost(id: String) -> Dictionary:
	var n: int = parse(id).extra
	return {"gold": _gold("drill_gold", n, id), "items": DB.bal("forge/drill_items", [{}])[mini(n, 1)]}


static func _gold(key: String, step: int, id: String) -> int:
	var fixed: Array = DB.bal("forge/" + key, [100])
	return int(roundf((float(fixed[mini(step, fixed.size() - 1)]) + ShopModel.price(base_of(id)) * float(DB.bal("forge/gold_share", 0.3))) / 5.0)) * 5


## Chance of the next quality, 0 to 1: the class level of the best craftsman and failed tries help.
static func chance(id: String, level: int, fails: int) -> float:
	var base: Array = DB.bal("forge/chance", [1, 1, 1])
	return clampf(float(base[mini(quality(id), base.size() - 1)]) + maxi(level - 1, 0) * float(DB.bal("forge/per_level", 0.02)) + fails * float(DB.bal("forge/per_fail", 0.1)), 0.0, float(DB.bal("forge/chance_max", 0.98)))
