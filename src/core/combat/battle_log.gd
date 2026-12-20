class_name BattleLog
extends RefCounted
## Output of the combat simulation. The presentation layer only replays this log,
## offline hunts only read its summary. Keeps simulation and display separate.

var seed_value: int = 0
var events: Array[Dictionary] = []
var winner: String = "" # "team_a", "team_b" or "draw"


func add(turn: int, type: String, data: Dictionary = {}) -> void:
	var event := {"turn": turn, "type": type}
	event.merge(data)
	events.append(event)


func to_dict() -> Dictionary:
	return {"seed": seed_value, "winner": winner, "events": events}
