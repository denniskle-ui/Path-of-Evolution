class_name GemWindow
extends ShopWindow
## The bench of the workshop: gems go into the places of an item, later the mechanic drills further
## places. First the list of items, a tap opens one of them.

var _picked := {}


func _init() -> void:
	_keeper = DB.get_entry("interiors", "workshop").keeper


func _title() -> String:
	return Loc.t("ui.gem.title")


func _fill() -> void:
	_clear()
	if _picked.is_empty():
		_show_list()
	else:
		_show_item()


func _show_list() -> void:
	_line(_groups, Loc.t("ui.gem.intro" if GameState.can_set_gems() else "ui.gem.no_cutter"), 17, PaperBox.SOFT)
	if GameState.drill_limit() < 2:
		_line(_groups, Loc.t("ui.gem.drill_more" if GameState.drill_limit() > 0 else "ui.gem.drill_later"), 16, PaperBox.SOFT)
	var drill := GameState.drill_limit() > 0
	var copies := GameState.copies_of(func(id): return ItemForge.places(id) > 0 or drill)
	var groups := []
	var worn := copies.filter(func(c): return c.who != "")
	if not worn.is_empty():
		groups.append({"id": "worn", "title": Loc.t("ui.forge.worn"), "copies": worn})
	for g in ShopModel.groups(copies.filter(func(c): return c.who == "").map(func(c): return c.item)):
		groups.append({"id": g.id, "title": Loc.name_of("item_categories", g.id), "copies": copies.filter(func(c): return c.who == "" and g.items.has(c.item))})
	if groups.is_empty():
		_line(_groups, Loc.t("ui.gem.nothing"), 19, PaperBox.TEXT)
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
	_line(texts, places_text(c.item) if ItemForge.places(c.item) > 0 else Loc.t("ui.gem.no_place"), 16, PaperBox.SOFT)
	h.add_child(_do_button(Loc.t("ui.gem.open"), false, func():
		_picked = c
		_fill()
		_scroll.scroll_vertical = 0))
	return h


func _show_item() -> void:
	var id: String = _picked.item
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_icon(id))
	var texts := _texts(h)
	_line(texts, _name_of(_picked), 21, PaperBox.TEXT)
	_line(texts, TeamView.about_item(id), 16, PaperBox.SOFT)
	h.add_child(_do_button(Loc.t("ui.gem.list"), false, func():
		_picked = {}
		_fill()))
	_groups.add_child(_card(h))
	var work := ItemForge.parse(id)
	for i in work.gems.size():
		_groups.add_child(_gem_row(work.gems[i], Loc.t("ui.gem.set_in", {"gem": Loc.name_of("items", work.gems[i])}), Loc.t("ui.gem.out"), GameState.take_gem.bind(id, _picked.who, i)))
	var empty: int = ItemForge.places(id) - work.gems.size()
	if empty > 0:
		_line(_groups, Loc.t("ui.gem.empty" if empty > 1 else "ui.gem.empty_one", {"n": empty}), 19, PaperBox.ACCENT)
		var gems: Array = GameState.inventory.keys().filter(func(g): return DB.get_entry("items", g).has("gem"))
		if gems.is_empty():
			_line(_groups, Loc.t("ui.gem.none"), 17, PaperBox.SOFT)
		for g in gems:
			_groups.add_child(_gem_row(g, "%s (%d)" % [Loc.name_of("items", g), GameState.free_count(g)], Loc.t("ui.gem.in"), GameState.set_gem.bind(id, _picked.who, g)))
	if work.extra < GameState.drill_limit():
		var price := ItemForge.drill_cost(id)
		var row := HBoxContainer.new()
		var about := _texts(row)
		_line(about, Loc.t("ui.gem.drill"), 20, PaperBox.TEXT)
		about.add_child(_needs(price))
		row.add_child(_do_button(Loc.t("ui.gem.drill_do"), not GameState.can_pay(price), _work.bind(GameState.drill_item.bind(id, _picked.who))))
		_groups.add_child(_card(row))


func _gem_row(gem: String, title: String, what: String, does: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(_icon(gem))
	var texts := _texts(h)
	_line(texts, title, 20, PaperBox.TEXT)
	_line(texts, gem_text(gem, ItemForge.quality(_picked.item)), 16, PaperBox.SOFT)
	h.add_child(_do_button(what, not GameState.can_set_gems(), _work.bind(does)))
	return _card(h)


func _work(does: Callable) -> void:
	var got: String = does.call()
	if got != "":
		_picked = _picked.merged({"item": got}, true)
	_refill()


static func gem_text(gem: String, in_quality: int) -> String:
	var bonus := ItemForge.gem_bonus(gem, in_quality)
	return ", ".join(bonus.keys().map(func(s): return "%+d %s" % [bonus[s], Loc.t("stat." + s)]))


## "Places: ruby, empty", "" without places.
static func places_text(id: String) -> String:
	var n := ItemForge.places(id)
	if n == 0:
		return ""
	var gems: Array = ItemForge.parse(id).gems
	return Loc.t("ui.gem.places", {"list": ", ".join(range(n).map(func(i): return Loc.name_of("items", gems[i]) if i < gems.size() else Loc.t("ui.gem.free")))})
