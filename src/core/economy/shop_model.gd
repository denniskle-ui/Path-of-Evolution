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
	var p := float(DB.bal("economy/price_base", 20)) * pow(maxf(sum, 1.0), float(DB.bal("economy/price_exponent", 1.5)))
	if not item.get("teaches", []).is_empty():
		p += float(DB.bal("economy/teach_bonus", 0))
	return maxi(5, int(roundf(p / 5.0)) * 5)


static func sell_price(item_id: String) -> int:
	return maxi(1, int(price(item_id) * float(DB.bal("economy/sell", 0.4))))


## What the shop offers at a stage of its extension.
static func stock(stage: int) -> Array:
	var limits: Array = DB.bal("economy/shop_limit", [0])
	var limit := int(limits[clampi(stage, 0, limits.size() - 1)])
	var result := []
	for item in DB.get_all("items"):
		if not item.get("sample", false) and not item.get("found_only", false) and price(item.id) <= limit:
			result.append(item.id)
	return result
