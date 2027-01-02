class_name SettingsView
extends PaperPage
## Behind the gear wheel in the town: language, graphics switches, test items, help, new game.

signal closed

const VOLUMES := {"off": 0.0, "low": 0.35, "middle": 0.7, "high": 1.0}

var _help := false


func _build() -> void:
	var head := row_in(_box, 8)
	button(head, "‹ " + Loc.t("ui.nav.town"), func(): closed.emit(), 21).custom_minimum_size = Vector2(z(120), z(44))
	title(head, Loc.t("ui.tab.help" if _help else "ui.tab.settings"), 27).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tabs := row_in(_box, 6)
	for help in [false, true]:
		var t := button(tabs, Loc.t("ui.tab.help" if help else "ui.tab.settings"), func():
			_help = help
			_queue(), 21, help == _help)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size.y = z(42)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(10))
	scroll.add_child(list)
	list = sheet_in(list, 10)
	if _help:
		_build_help(list)
	else:
		_build_settings(list)


func _build_settings(list: Control) -> void:
	heading(list, Loc.t("ui.settings.language"))
	option(list, Loc.LANGUAGES.map(func(l): return [l.code, l.label]), Loc.language(), GameState.set_language)
	label(list, Loc.t("ui.settings.language_note"), 17, PaperBox.SOFT)
	heading(list, Loc.t("ui.settings.sound"))
	for kind in ["music", "effects"]:
		var line := row_in(list, 6)
		label(line, Loc.t("ui.settings." + kind), 20).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for step in VOLUMES:
			var on: bool = is_equal_approx(Sound.get(kind), VOLUMES[step])
			button(line, Loc.t("ui.settings.volume_" + step), func():
				GameState.set_volume(kind, VOLUMES[step])
				_queue(), 18, on).custom_minimum_size = Vector2(z(76), z(42))
	heading(list, Loc.t("ui.settings.graphics"))
	var switches := {"characters": Appearance.use_ai_sprites, "monsters": CombatantFactory.use_ai_monsters}
	for id in switches:
		var b := button(list, ("✓  " if switches[id] else "–  ") + Loc.t("ui.settings.ai_" + id), func():
			switches[id] = not switches[id]
			GameState.set_ai_sprites(switches.characters, switches.monsters)
			_queue(), 20, switches[id])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = z(42)
	label(list, Loc.t("ui.settings.ai_note"), 17, PaperBox.SOFT)
	heading(list, Loc.t("ui.settings.samples"))
	var row := row_in(list, 8)
	for b in [button(row, Loc.t("ui.settings.sample_add"), func(): GameState.add_sample_items(), 19), button(row, Loc.t("ui.settings.sample_remove"), func(): GameState.remove_sample_items(), 19)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(42)
	label(list, Loc.t("ui.settings.sample_note"), 17, PaperBox.SOFT)
	heading(list, Loc.t("ui.team.new_game"))
	button(list, Loc.t("ui.team.new_game"), _confirm_reset, 20).custom_minimum_size.y = z(42)


func _build_help(list: Control) -> void:
	var help := RichTextLabel.new()
	help.bbcode_enabled = true
	help.fit_content = true
	help.mouse_filter = Control.MOUSE_FILTER_PASS
	help.add_theme_font_override("normal_font", PaperBox.font())
	help.add_theme_font_override("bold_font", PaperBox.font())
	help.add_theme_font_size_override("normal_font_size", z(18))
	help.add_theme_font_size_override("bold_font_size", z(20))
	help.add_theme_color_override("default_color", PaperBox.TEXT)
	var authors := {}
	for entry in DataRegistry.get_all("credits"):
		for a in entry.get("authors", []):
			authors[a] = true
	var names := authors.keys()
	names.sort()
	help.text = Loc.t("help.body", {"authors": ", ".join(names)})
	list.add_child(help)


func _confirm_reset() -> void:
	var list := open_sheet(Loc.t("ui.reset.title"))
	label(list, Loc.t("ui.reset.text"), 21)
	button(list, Loc.t("ui.team.new_game"), func():
		close_sheet()
		GameState.new_game(), 22, true).custom_minimum_size.y = z(48)
