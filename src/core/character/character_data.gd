class_name CharacterData
extends Resource
## Character module: one playable character. Holds state only, no rules.
## Placeholder fields for Stage 1; extended in later stages (inheritance, mutations).

@export var id: String = ""
@export var display_name: String = ""
@export var level: int = 1
@export var active_class_id: String = ""
## Character affinity per stat, e.g. { "str": 0.82, "int": 1.10 } (replaces old IV model).
@export var affinity: Dictionary = {}
## skill_id -> { "level": int, "xp": int, "learned": bool }
@export var skills: Dictionary = {}
## Equipped skill ids, limited by the active class' slot counts.
@export var active_slots: PackedStringArray = []
@export var passive_slots: PackedStringArray = []
@export var personality_trait_id: String = ""
## Up to 3 inherent effect ids (unlocked via inheritance, mutation, rare events).
@export var inherent_ids: PackedStringArray = []
## Per-skill condition rules for the autobattler (Gambit-like). Format TBD.
@export var battle_rules: Array = []
