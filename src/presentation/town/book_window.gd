class_name BookWindow
extends ShopWindow
## The library: the monster book, later hints about fusions and about classes nobody has found yet.

## So often a monster must have been beaten before the book knows what it carries.
const KNOWN_WELL := 5


func _init() -> void:
	_keeper = DB.get_entry("interiors", "library").keeper


func _title() -> String:
	return Loc.t("ui.book.title")


func _fill() -> void:
	_clear()
	var stage := GameState.house_stage("library")
	var all := DB.get_all("monsters")
	var known := all.filter(func(m): return GameState.known_monsters.has(m.id))
	_line(_groups, Loc.t("ui.book.count", {"n": known.size(), "all": all.size()}), 18, PaperBox.SOFT)
	_line(_groups, Loc.t("ui.book.scholar_here" if GameState.in_team("scholar") else "ui.book.scholar"), 16, PaperBox.SOFT)
	var chapters := [{"id": "monsters", "title": Loc.t("ui.book.monsters"), "copies": known, "row": _monster}]
	if stage >= 2:
		chapters.append({"id": "fusions", "title": Loc.t("ui.book.fusions"), "copies": _fusions(), "row": _fusion})
	if stage >= 3:
		chapters.append({"id": "classes", "title": Loc.t("ui.book.classes"), "copies": _classes(), "row": _hidden_class})
	for i in chapters.size():
		if not _open.has(chapters[i].id):
			_open[chapters[i].id] = i == 0
		_groups.add_child(_fold(chapters[i], chapters[i].row))
	if stage < 3:
		_line(_groups, Loc.t("ui.book.later"), 16, PaperBox.SOFT)


func _row_with(title: String, about: String) -> Control:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	var texts := _texts(h)
	_line(texts, title, 20, PaperBox.TEXT)
	_line(texts, about, 17, PaperBox.SOFT)
	return h


func _monster(m: Dictionary) -> Control:
	return _row_with.callv(about(m))


## [name with the number beaten, what is known about it], also for the archive.
static func about(m: Dictionary) -> Array:
	var n := int(GameState.known_monsters[m.id])
	var element: String = m.get("element", "neutral")
	var weak := StatCalculator.weak_to(element)
	var lines: PackedStringArray = [Loc.t("ui.book.element", {"element": Loc.name_of("elements", element)})]
	if weak != "" and weak != element:
		lines[0] += ", " + Loc.t("ui.book.weak", {"element": Loc.name_of("elements", weak)})
	if n >= KNOWN_WELL:
		var gear := Loot.gear(m)
		var parts: Array = Loot.stuff(m).map(func(l): return "%s %d %%" % [Loc.name_of("items", l.item), roundi(float(l.chance) * 100)])
		if not gear.is_empty():
			parts.append(Loc.t("ui.book.equipment", {"n": gear.size(), "chance": _percent(Loot.gear_chance(m))}))
		lines.append(Loc.t("ui.book.loot", {"list": ", ".join(parts)}))
	else:
		lines.append(Loc.t("ui.book.loot_later", {"n": KNOWN_WELL - n}))
	return ["%s (%d)" % [Loc.name_of("monsters", m.id), n], "\n".join(lines)]


## 0.045 as "4.5" or "4,5".
static func _percent(share: float) -> String:
	var text := str(snappedf(share * 100, 0.1)).trim_suffix(".0")
	return text.replace(".", ",") if Loc.language() == "de" else text


## Fusions of open classes somebody already knows a part of, without the result.
func _fusions() -> Array:
	return DB.get_all("fusions").filter(func(r): return GameState.roster.any(func(c): return ClassRules.is_unlocked(c, r["class"]) and r.inputs.any(c.knew)) \
			and not GameState.roster.any(func(c): return c.knew(r.result)))


func _fusion(r: Dictionary) -> Control:
	return _row_with(" + ".join(r.inputs.map(func(i): return Loc.name_of("skills", i))), Loc.t("ui.book.fusion", {"class": Archive.title(GameState.roster, r["class"])}))


## Classes that could come next, with the ones they grow out of.
func _classes() -> Array:
	return DB.get_all("classes").filter(func(k): return not k.get("parents", []).is_empty() and [Archive.HINT, Archive.EXACT].has(Archive.class_stage(GameState.roster, k.id)))


func _hidden_class(k: Dictionary) -> Control:
	return _row_with(Archive.title(GameState.roster, k.id), Loc.t("ui.book.class", {"list": ", ".join(k.parents.map(func(p): return Archive.title(GameState.roster, p)))}))
