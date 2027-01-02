class_name Loot
extends RefCounted
## What monsters leave behind ("loot" in data/monsters, numbers in data/balance.json "loot").
##
## Materials, herbs and gems roll one by one with their chance. Equipment rolls once per monster with
## gear_chance, whatever the length of the list; the chances in the list are weights among each other.
## Bosses roll for each piece of equipment on its own.


static func gear(m: Dictionary) -> Array:
	return m.get("loot", []).filter(func(l): return ItemForge.is_equipment(l.item))


static func stuff(m: Dictionary) -> Array:
	return m.get("loot", []).filter(func(l): return not ItemForge.is_equipment(l.item))


## Chance that a beaten monster leaves a piece of equipment (bosses: at least one).
static func gear_chance(m: Dictionary) -> float:
	var list := gear(m)
	if m.has("boss"):
		return 1.0 - list.reduce(func(none, l): return none * (1.0 - float(l.chance)), 1.0)
	return 0.0 if list.is_empty() else float(DB.bal("loot/gear_chance", 0.045))


## Items of one beaten monster.
static func roll(m: Dictionary, rng: RandomNumberGenerator) -> Array:
	var singly: Array = m.get("loot", []) if m.has("boss") else stuff(m)
	var out := singly.filter(func(l): return rng.randf() < float(l.chance)).map(func(l): return l.item)
	if not m.has("boss") and rng.randf() < gear_chance(m):
		out.append(pick(gear(m), rng))
	return out


## A theft always yields something, equipment as rarely as a victory does.
static func steal(m: Dictionary, rng: RandomNumberGenerator) -> String:
	var simple := stuff(m)
	return pick(gear(m) if simple.is_empty() or rng.randf() < gear_chance(m) else simple, rng)


## One entry of a list, weighted by chance; "" = the list is empty.
static func pick(list: Array, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for drop in list:
		total += float(drop.get("chance", 0))
	var left := rng.randf() * total
	for drop in list:
		left -= float(drop.get("chance", 0))
		if left <= 0.0:
			return drop.item
	return ""
