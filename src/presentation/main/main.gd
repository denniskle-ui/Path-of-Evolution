extends Control
## Root of the prototype: tabs Town, Team, Inventory, Archive, Quests, Hunt, Help and Settings. UI is built in code
## (placeholder look), so the scene file stays tiny. All texts come from data/i18n via Loc;
## switching the language rebuilds the whole UI.

var _tabs: TabContainer
var _tab_index := {}  # "team" -> number of the tab


func _ready() -> void:
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#1d2b53")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	GameState.language_changed.connect(_rebuild.call_deferred)
	_build_tabs(0)


func _rebuild() -> void:
	var current := _tabs.current_tab
	_tabs.queue_free()
	_build_tabs(current)


func _build_tabs(current: int) -> void:
	_tabs = TabContainer.new()
	_tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tabs.offset_left = 4
	_tabs.offset_top = 2
	_tabs.offset_right = -4
	_tabs.offset_bottom = -4
	add_child(_tabs)
	_tab_index.clear()
	var town := TownView.new()
	town.open_requested.connect(func(tab: String): _tabs.current_tab = _tab_index[tab])
	_add_tab(town, "ui.tab.town")
	_add_tab(TeamView.new(), "ui.tab.team")
	_add_tab(InventoryView.new(), "ui.tab.inventory")
	_add_tab(ArchiveView.new(), "ui.tab.archive")
	_add_tab(QuestView.new(), "ui.tab.quests")
	var hunt := preload("res://src/presentation/battle/hunt_panel.gd").new()
	hunt.home_requested.connect(func():
		_tabs.current_tab = _tab_index["town"]
		town.show_patients())
	_add_tab(hunt, "ui.tab.hunt")
	_add_tab(_make_help(), "ui.tab.help")
	_add_tab(_make_settings(), "ui.tab.settings")
	_tabs.current_tab = current


func _add_tab(control: Control, title_key: String) -> void:
	# Texts are translated by Loc already; Godot must not translate them a second time.
	control.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tabs.add_child(control)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, Loc.t(title_key))
	_tab_index[title_key.get_slice(".", 2)] = _tabs.get_tab_count() - 1


func _make_help() -> Control:
	var help := RichTextLabel.new()
	help.bbcode_enabled = true
	help.add_theme_font_size_override("normal_font_size", 7)
	help.add_theme_font_size_override("bold_font_size", 7)
	var authors := {}
	for entry in DataRegistry.get_all("credits"):
		for a in entry.get("authors", []):
			authors[a] = true
	var names := authors.keys()
	names.sort()
	help.text = Loc.t("help.body", {"authors": ", ".join(names)})
	return help


func _make_settings() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = Loc.t("ui.settings.language")
	row.add_child(label)
	var opt := OptionButton.new()
	for lang in Loc.LANGUAGES:
		opt.add_item(lang.label)
		opt.set_item_metadata(opt.item_count - 1, lang.code)
		if lang.code == Loc.language():
			opt.select(opt.item_count - 1)
	opt.item_selected.connect(func(i): GameState.set_language(opt.get_item_metadata(i)))
	row.add_child(opt)
	var note := Label.new()
	note.text = Loc.t("ui.settings.language_note")
	note.add_theme_font_size_override("font_size", 7)
	note.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	box.add_child(note)
	# Graphics switches for testing: AI sprites are the default, off shows the classic figures.
	var chars := CheckBox.new()
	chars.text = Loc.t("ui.settings.ai_characters")
	chars.button_pressed = Appearance.use_ai_sprites
	box.add_child(chars)
	var mons := CheckBox.new()
	mons.text = Loc.t("ui.settings.ai_monsters")
	mons.button_pressed = CombatantFactory.use_ai_monsters
	box.add_child(mons)
	var apply := func(_on): GameState.set_ai_sprites(chars.button_pressed, mons.button_pressed)
	chars.toggled.connect(apply)
	mons.toggled.connect(apply)
	var gfx_note := Label.new()
	gfx_note.text = Loc.t("ui.settings.ai_note")
	gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gfx_note.add_theme_font_size_override("font_size", 7)
	gfx_note.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	box.add_child(gfx_note)
	# Test items for the inventory grid (data/items/samples.json).
	var samples := HBoxContainer.new()
	box.add_child(samples)
	var add_btn := Button.new()
	add_btn.text = Loc.t("ui.settings.sample_add")
	add_btn.pressed.connect(func(): GameState.add_sample_items())
	samples.add_child(add_btn)
	var remove_btn := Button.new()
	remove_btn.text = Loc.t("ui.settings.sample_remove")
	remove_btn.pressed.connect(func(): GameState.remove_sample_items())
	samples.add_child(remove_btn)
	var sample_note := Label.new()
	sample_note.text = Loc.t("ui.settings.sample_note")
	sample_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sample_note.add_theme_font_size_override("font_size", 7)
	sample_note.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	box.add_child(sample_note)
	var reset := Button.new()
	reset.text = Loc.t("ui.team.new_game")
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(_confirm_reset)
	box.add_child(reset)
	return box


func _confirm_reset() -> void:
	var d := ConfirmationDialog.new()
	d.title = Loc.t("ui.reset.title")
	d.dialog_text = Loc.t("ui.reset.text")
	add_child(d)
	d.popup_centered()
	d.confirmed.connect(func(): GameState.new_game())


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
