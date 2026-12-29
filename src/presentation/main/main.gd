extends Control
## Root of the prototype: the pages Town, Hunt, Team, Inventory and Archive with the bar at the bottom,
## quests and settings are opened from the town. UI is built in code, so the scene file stays tiny. All
## texts come from data/i18n via Loc; switching the language rebuilds the whole UI.

var _tabs: TabContainer
var _bar: NavBar
var _tab_index := {}  # "team" -> number of the page


func _ready() -> void:
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = NavBar.EDGE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	GameState.language_changed.connect(_rebuild.call_deferred)
	resized.connect(_layout)
	_build_pages(0)


func _rebuild() -> void:
	var current := _tabs.current_tab
	_tabs.queue_free()
	_bar.queue_free()
	_build_pages(current)


func _build_pages(current: int) -> void:
	_tabs = TabContainer.new()
	_tabs.tabs_visible = false
	_tabs.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_tabs)
	_tab_index.clear()
	var town := TownView.new()
	town.open_requested.connect(open_page)
	_add_page(town, "town")
	var hunt := HuntPanel.new()
	hunt.home_requested.connect(func():
		open_page("town")
		town.show_patients())
	_add_page(hunt, "hunt")
	_add_page(TeamView.new(), "team")
	_add_page(InventoryView.new(), "inventory")
	_add_page(ArchiveView.new(), "archive")
	var quests := QuestView.new()
	quests.closed.connect(open_page.bind("town"))
	_add_page(quests, "quests")
	var settings := SettingsView.new()
	settings.closed.connect(open_page.bind("town"))
	_add_page(settings, "settings")
	_bar = NavBar.new()
	_bar.chosen.connect(open_page)
	add_child(_bar)
	_tabs.current_tab = current
	_layout()
	open_page(_tab_index.keys()[current])


func open_page(page: String) -> void:
	_tabs.current_tab = _tab_index[page]
	_bar.page = page if NavBar.PAGES.has(page) else "town"


func _layout() -> void:
	if _bar == null:
		return
	var h := NavBar.height(size)
	_tabs.offset_bottom = -h
	_bar.position = Vector2(0, size.y - h)
	_bar.size = Vector2(size.x, h)


func _add_page(control: Control, id: String) -> void:
	# Texts are translated by Loc already; Godot must not translate them a second time.
	control.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tabs.add_child(control)
	_tab_index[id] = _tabs.get_tab_count() - 1


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 8
	for type in ["Button", "OptionButton", "CheckBox", "CheckButton"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#2f3f73")
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		if type in ["Button", "OptionButton"]:
			t.set_stylebox("normal", type, sb)
			var hover := sb.duplicate()
			hover.bg_color = Color("#3e528f")
			t.set_stylebox("hover", type, hover)
			var pressed := sb.duplicate()
			pressed.bg_color = Color("#5a6fd6")
			t.set_stylebox("pressed", type, pressed)
	return t
