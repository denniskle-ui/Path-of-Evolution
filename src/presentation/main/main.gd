extends Control
## Root of the prototype: tabs "Team", "Jagd" and "Hilfe". UI is built in code
## (placeholder look), so the scene file stays tiny.

const HELP := """[b]So testest du den Prototyp[/b]

1. Tab [b]Jagd[/b]: „Kampf starten“. Dein Team (Aron, Edrin, Fenn) kämpft automatisch auf dem Feld.
   „Auto“ startet den nächsten Kampf von selbst, „10 Kämpfe sofort“ überspringt die Animation (zum Grinden).
2. Waffen lehren Skills: Mit [b]Altem Schwert[/b] lernt man Hieb, mit [b]Verbranntem Zauberstab[/b] Feuerball,
   mit [b]Normalem Bogen[/b] Starken Schuss (je 10 Einsätze), mit [b]Krummem Bogen[/b] die Passive Präzision (8 Krits mit Bogen).
   Vor dem Lernen ist der Skill nur nutzbar, solange die Waffe ausgerüstet ist.
3. Gelernte Skills steigen durch Einsatz im Level: höherer Prozentwert auf den Stat.
4. [b]Fusion[/b]: Lerne mit einer Figur Feuerball (als Magier mit Zauberstab) und Hieb (als Krieger mit Schwert).
   Dann als Krieger im Tab Team „Fusionieren“ → [b]Feuerhieb[/b]. Bogenschütze: Starker Schuss + Feuerball → Feuerschuss.
   Die Grund-Skills werden verbraucht, merken sich aber ihre Stufe, wenn du sie neu lernst.
5. Klassenwechsel ist jederzeit frei. Jede Klasse hat eigene Slot-Einstellungen und steigt mit Klassen-EP.
6. Slots: oben = höchste Priorität. Jeder Slot hat eine Bedingung (z. B. „Gegner im Bereich ≥ 2“) und ein Ziel.
7. Neue Waffen-Exemplare droppen Monster (Schleim, Wolf, Goblin-Schütze). „Steinhügel“ ist das schwerere Gebiet.

[b]Zahlen ändern ohne Code[/b]: alles liegt im Repo unter [b]data/[/b]
• data/balance.json: Stat-Zuwachs pro Stufe, EP-Kurven, Trefferchance, Krit, Elemente, Start-Inventar
• data/skills/: Skill-%, Reichweite, Fläche, Abklingzeit, Anzahl Einsätze zum Lernen
• data/classes/: Klassen-Skalierung, erlaubte Waffen, Start-Slots
• data/items/, data/monsters/, data/areas/, data/characters/, data/fusions/

Der Spielstand wird automatisch im Browser gespeichert. „Neues Spiel“ im Tab Team setzt ihn zurück.

[b]Grafiken[/b]: Figuren aus dem Liberated Pixel Cup (LPC) Character Generator, Lizenzen CC-BY-SA 3.0 / OGA-BY 3.0 / GPL 3.0.
Autoren: {AUTHORS}
Details pro Datei: data/credits/lpc.json"""


func _ready() -> void:
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#1d2b53")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var tabs := TabContainer.new()
	tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tabs.offset_left = 4
	tabs.offset_top = 2
	tabs.offset_right = -4
	tabs.offset_bottom = -4
	add_child(tabs)
	var team: Control = preload("res://src/presentation/ui/team_panel.gd").new()
	team.name = "Team"
	tabs.add_child(team)
	var hunt: Control = preload("res://src/presentation/battle/hunt_panel.gd").new()
	hunt.name = "Jagd"
	tabs.add_child(hunt)
	var help := RichTextLabel.new()
	help.name = "Hilfe"
	help.bbcode_enabled = true
	help.add_theme_font_size_override("normal_font_size", 7)
	help.add_theme_font_size_override("bold_font_size", 7)
	var authors := {}
	for entry in DataRegistry.get_all("credits"):
		for a in entry.get("authors", []):
			authors[a] = true
	var names := authors.keys()
	names.sort()
	help.text = HELP.replace("{AUTHORS}", ", ".join(names))
	tabs.add_child(help)
	tabs.add_child(_make_settings())
	tabs.current_tab = 1


## Graphics switches for testing: AI sprites are the default, off shows the classic figures.
func _make_settings() -> Control:
	var box := VBoxContainer.new()
	box.name = "Einstellungen"
	box.add_theme_constant_override("separation", 4)
	var chars := CheckBox.new()
	chars.text = "KI-Figuren für Charaktere"
	chars.button_pressed = Appearance.use_ai_sprites
	box.add_child(chars)
	var mons := CheckBox.new()
	mons.text = "KI-Figuren für Monster"
	mons.button_pressed = CombatantFactory.use_ai_monsters
	box.add_child(mons)
	var apply := func(_on): GameState.set_ai_sprites(chars.button_pressed, mons.button_pressed)
	chars.toggled.connect(apply)
	mons.toggled.connect(apply)
	var note := Label.new()
	note.text = "Aus: klassische Figuren (LPC / OpenGameArt) zum Vergleichen. Monster ohne klassische Figur erscheinen als Farbfeld. Gilt ab dem nächsten Kampf."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 7)
	box.add_child(note)
	return box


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
