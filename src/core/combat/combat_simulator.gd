class_name CombatSimulator
extends RefCounted
## Combat module: headless autobattler on a tile grid. No nodes, no rendering,
## deterministic for a given seed, so it runs in tests, on the server side of
## offline extrapolation and in the visible battle scene alike.
## Stage 1 placeholder: produces a log skeleton without real combat rules.

const MAX_TURNS := 100


func simulate(team_a: Array[CharacterData], team_b: Array[CharacterData], seed_value: int) -> BattleLog:
	var battle_log := BattleLog.new()
	battle_log.seed_value = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	battle_log.add(0, "battle_start", {"team_a": team_a.size(), "team_b": team_b.size()})
	# TODO: turn order, battle rules, targeting on tiles, damage via StatCalculator.
	battle_log.winner = "draw"
	battle_log.add(0, "battle_end", {"winner": battle_log.winner})
	return battle_log
