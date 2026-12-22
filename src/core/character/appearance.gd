class_name Appearance
extends RefCounted
## Sprite "Baukasten": a character's look is stacked from layers.
## body + head (character body type) + hair (character) + outfit (active class, per body type)
## + weapon (equipped item). Layer ids and draw order (z) come from data/sprite_layers/.

## AI figures (alt_sprites) are the default look; GameState turns this off from the
## Settings tab to compare with the classic LPC layers.
static var use_ai_sprites := true


static func layers_for(c: CharacterData) -> Array:
	var alt := alt_sprite(c)
	if use_ai_sprites and alt != "":
		return [alt]
	var ids: Array = ["body_" + c.body, "head_" + c.body]
	ids.append_array(c.hair)
	ids.append_array(DB.get_entry("classes", c.active_class_id).get("outfit", {}).get(c.body, []))
	ids.append_array(DB.get_entry("items", c.weapon_id).get("sprite", []))
	return sort_layers(ids)


## Drops unknown layer ids and sorts by draw order (z).
static func sort_layers(ids: Array) -> Array:
	ids = ids.filter(func(id): return DB.has_entry("sprite_layers", id))
	ids.sort_custom(func(a, b): return int(DB.get_entry("sprite_layers", a).z) < int(DB.get_entry("sprite_layers", b).z))
	return ids


## Single-sheet battle animations of the full-figure sprite (if its layer entry has "battle_sheet").
## Same format as data/monsters "sprite"; empty when the character is drawn from layers.
static func battle_sheet(c: CharacterData) -> Dictionary:
	var alt := alt_sprite(c)
	if not use_ai_sprites or alt == "":
		return {}
	return resolved_sheet(alt)


## A layer's battle sheet. "grips_from": another layer whose grip points it shares (a female /
## male pair drawn pose for pose), so they are set only once.
static func resolved_sheet(layer_id: String) -> Dictionary:
	var sheet: Dictionary = DB.get_entry("sprite_layers", layer_id).get("battle_sheet", {})
	if sheet.has("grips_from"):
		var src: Dictionary = DB.get_entry("sprite_layers", sheet.grips_from).get("battle_sheet", {})
		sheet = sheet.duplicate()
		for key in ["grips", "offgrips", "headgrips"]:
			if src.has(key) and not sheet.has(key):
				sheet[key] = src[key]
	return sheet


## Optional full-figure sprite for the active class (e.g. a hand-made/AI figure to compare styles).
## Set per character in data/characters: "alt_sprites": { class_id: sprite_layer_id }; otherwise the
## figure of the race (data/races "figures" per class, else "figure"), otherwise the class's own
## "figure" (data/classes), used by everyone who has no personal sprite for that class.
static func alt_sprite(c: CharacterData) -> String:
	var id: String = DB.get_entry("characters", c.id).get("alt_sprites", {}).get(c.active_class_id, "")
	if id == "":
		var race := DB.get_entry("races", c.race_id)
		id = race.get("figures", {}).get(c.active_class_id, race.get("figure", ""))
	if id == "":
		id = DB.get_entry("classes", c.active_class_id).get("figure", "")
	return id if DB.has_entry("sprite_layers", id) else ""
