extends Control
## Startbildschirm-Platzhalter: zeigt, dass Engine, Daten und Simulation laufen.

@onready var _info: Label = %Info


func _ready() -> void:
	var battle_log := CombatSimulator.new().simulate([], [], 1)
	_info.text = "Klassen: %d   Skills: %d   Fusionen: %d\nKampfsimulation: %d Ereignisse\nGodot %s" % [
		DataRegistry.count("classes"),
		DataRegistry.count("skills"),
		DataRegistry.count("fusions"),
		battle_log.events.size(),
		Engine.get_version_info().string,
	]
