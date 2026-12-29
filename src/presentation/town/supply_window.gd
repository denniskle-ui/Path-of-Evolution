class_name SupplyWindow
extends ShopWindow
## What a house prepares for the next hunts (its "options"): dishes, potions, devices, companions.
## Every one with what it does and needs. Only one per house counts at a time.

var _house := ""


func for_house(house: String) -> SupplyWindow:
	_house = house
	_keeper = DB.get_entry("interiors", house).keeper
	return self


func _title() -> String:
	return Loc.t("ui.talk." + DB.get_entry("interiors", _house).actions[0])


func _fill() -> void:
	_clear()
	var now: Dictionary = GameState.supplies.get(_house, {})
	var text := Loc.t("ui.supply.%s" % _house)
	if not now.is_empty():
		var n := int(now.left)
		text = Loc.t("ui.supply.now" if n > 1 else "ui.supply.now_one", {"what": Loc.t("dish." + now.id), "n": n})
	_line(_groups, text, 18, PaperBox.SOFT if now.is_empty() else PaperBox.ACCENT)
	var cls: String = DB.get_entry("interiors", _house)["class"]
	_line(_groups, Loc.t("ui.supply.helper_here" if GameState.in_team(cls) else "ui.supply.helper", {"class": Loc.name_of("classes", cls)}), 16, PaperBox.SOFT)
	for d in DB.get_entry("interiors", _house).options:
		_groups.add_child(_option(d))


func _option(d: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	var texts := _texts(h)
	texts.add_child(PaperBox.label(Loc.t("dish." + d.id), 22))
	_line(texts, effect(d), 17, PaperBox.SOFT)
	texts.add_child(_needs(d))
	var closed := GameState.house_stage(_house) < int(d.stage)
	h.add_child(_do_button(Loc.t("ui.supply.stage", {"n": int(d.stage)}) if closed else Loc.t("ui.supply.do." + _house), closed or not GameState.can_pay(d), func():
		GameState.prepare(_house, d.id)
		_fill()))
	return _card(h)


## "+15 % HP, 3 hunts", or the text of the option.
static func effect(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	var own := Loc.t("dish.%s.desc" % d.id)
	if own != "dish.%s.desc" % d.id:
		parts.append(own)
	for s in d.get("bonus", {}):
		parts.append("+%d %% %s" % [roundi(float(d.bonus[s]) * 100), Loc.t("ui.meal.hp" if s == "hp" else "stat." + s)])
	if d.get("immune", []) == ["poison"]:
		parts.append(Loc.t("ui.meal.immune"))
	if int(d.hunts) > 1:
		parts.append(Loc.t("ui.meal.hunts", {"n": int(d.hunts)}))
	return ", ".join(parts)
