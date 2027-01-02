class_name ShopModel
extends RefCounted
## Prices and stock of the shop (numbers in data/balance.json "economy").

## The groups of the shop window in data order (subgroups of the inventory filter).
static func groups(item_ids: Array) -> Array:
	var by_group := {}
	for id in item_ids:
		var path := InventoryModel.path_of(id)
		var group: String = path[1] if path.size() > 1 else (path[0] if path.size() == 1 else "")
		by_group.get_or_add(group, []).append(id)
	var result := []
	for c in DB.get_all("item_categories"):
		if by_group.has(c.id):
			var ids: Array = by_group[c.id]
			ids.sort_custom(func(a, b): return price(a) < price(b))
			result.append({"id": c.id, "items": ids})
	return result


static func price(item_id: String) -> int:
	var item := DB.get_entry("items", item_id)
	if item.has("price"):
		return int(item.price)
	var sum := 0.0
	for v in item.get("stat_bonus", {}).values():
		sum += maxf(float(v), 0.0) + minf(float(v), 0.0) / 2.0
	var p := float(DB.bal("economy/price_start", 76)) + float(DB.bal("economy/price_base", 24)) * pow(maxf(sum, 1.0), float(DB.bal("economy/price_exponent", 1.5)))
	if not item.has("weapon_type"):
		p *= float(DB.bal("economy/gear_share", 0.75))
		if not item.get("teaches", []).is_empty():
			p += float(DB.bal("economy/teach_bonus", 0))
	return maxi(5, int(roundf(p / 5.0)) * 5)


static func sell_price(item_id: String) -> int:
	return maxi(1, int(price(item_id) * float(DB.bal("economy/sell", 0.4))))


## What the shop offers at a stage of its extension. Whatever the price limit, there is always at least
## one weapon for each base class, so that changing the class is only a matter of gold.
static func stock(stage: int) -> Array:
	var limits: Array = DB.bal("economy/shop_limit", [0])
	var limit := int(limits[clampi(stage, 0, limits.size() - 1)])
	var result := []
	var always := _first_weapons() if stage > 0 else []
	for item in DB.get_all("items"):
		if _for_sale(item) and (price(item.id) <= limit or always.has(item.id)):
			result.append(item.id)
	return result


static func _for_sale(item: Dictionary) -> bool:
	return not item.get("sample", false) and not item.get("found_only", false)


## The cheapest weapon of each base class.
static func _first_weapons() -> Array:
	var weapons := DB.get_all("items").filter(func(i): return i.has("weapon_type") and _for_sale(i))
	weapons.sort_custom(func(a, b): return price(a.id) < price(b.id))
	var out := []
	for c in DB.get_all("classes"):
		if not c.get("parents", []).is_empty():
			continue
		var fit := weapons.find_custom(func(w): return c.weapon_types.has(w.weapon_type))
		if fit >= 0 and not out.has(weapons[fit].id):
			out.append(weapons[fit].id)
	return out
