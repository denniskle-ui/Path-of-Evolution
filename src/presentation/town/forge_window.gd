class_name ForgeWindow
extends ShopWindow
## Improving equipment in the smithy, the tannery or the tailor's shop: worn pieces first, then the
## inventory in groups. Each piece shows what it gains, the price and the chance.

var _house := ""
var _result := ""
var _good := true


func for_house(house: String) -> ForgeWindow:
	_house = house
	_keeper = DB.get_entry("interiors", house).keeper
	return self


func _title() -> String:
	return Loc.t("ui.forge.title")


func _fill() -> void:
	_clear()
	var top := GameState.house_stage(_house)
	if _result != "":
		_line(_groups, _result, 20, Color("#4c7a34") if _good else PaperBox.ACCENT)
	var cls: String = DB.get_entry("interiors", _house)["class"]
	_line(_groups, Loc.t("ui.forge.intro", {"quality": Loc.t("quality.%d" % top), "class": Loc.name_of("classes", cls), "level": GameState.craft_level(_house)}), 17, PaperBox.SOFT)
	var copies := GameState.copies_of(func(id): return ItemForge.fits(_house, id) and ItemForge.quality(id) < top)
	var worn := copies.filter(func(c): return c.who != "")
	var groups := []
	if not worn.is_empty():
		groups.append({"id": "worn", "title": Loc.t("ui.forge.worn"), "copies": worn})
	for g in ShopModel.groups(copies.filter(func(c): return c.who == "").map(func(c): return c.item)):
		groups.append({"id": g.id, "title": Loc.name_of("item_categories", g.id), "copies": copies.filter(func(c): return c.who == "" and g.items.has(c.item))})
	if groups.is_empty():
		_line(_groups, Loc.t("ui.forge.nothing"), 19, PaperBox.TEXT)
	for i in groups.size():
		if not _open.has(groups[i].id):
			_open[groups[i].id] = i == 0
		_groups.add_child(_fold(groups[i], _copy))


func _copy(c: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(_icon(c.item))
	var texts := _texts(h)
	_line(texts, _name_of(c), 20, PaperBox.TEXT)
	var better := ItemForge.with(c.item, {"quality": ItemForge.quality(c.item) + 1})
	_line(texts, Loc.t("ui.forge.gain", {"quality": Loc.t("quality.%d" % ItemForge.quality(better)), "gain": gain(c.item, better)}), 16, PaperBox.SOFT)
	var price := ItemForge.cost(_house, c.item)
	texts.add_child(_needs(price))
	h.add_child(_do_button(Loc.t("ui.forge.do", {"chance": roundi(GameState.upgrade_chance(_house, c.item) * 100)}), not GameState.can_pay(price), func():
		var got: String = GameState.upgrade_item(_house, c.item, c.who)
		_good = got != "fail"
		_result = Loc.t("ui.forge.done", {"item": Loc.name_of("items", got)}) if _good else Loc.t("ui.forge.failed", {"item": Loc.name_of("items", c.item)})
		_refill()))
	return h


## "+1 STR, 1 place more"
static func gain(from: String, to: String) -> String:
	var a := DB.get_entry("items", from)
	var b := DB.get_entry("items", to)
	var parts: PackedStringArray = []
	for s in b.get("stat_bonus", {}):
		var more := int(b.stat_bonus[s]) - int(a.get("stat_bonus", {}).get(s, 0))
		if more != 0:
			parts.append("%+d %s" % [more, Loc.t("stat." + s)])
	if b.has("block"):
		parts.append(Loc.t("ui.forge.block", {"n": roundi((float(b.block) - float(a.block)) * 100)}))
	if ItemForge.places(to) > ItemForge.places(from):
		parts.append(Loc.t("ui.forge.place"))
	if ItemForge.quality(to) == 2:
		parts.append(Loc.t("ui.forge.gems_stronger"))
	return ", ".join(parts)
