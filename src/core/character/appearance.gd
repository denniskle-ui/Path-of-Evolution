class_name Appearance
extends RefCounted
## Sprite "Baukasten": a character's look is stacked from layers.
## body + head (character body type) + hair (character) + outfit (active class, per body type)
## + weapon (equipped item). Layer ids and draw order (z) come from data/sprite_layers/.


static func layers_for(c: CharacterData) -> Array:
	var ids: Array = ["body_" + c.body, "head_" + c.body]
	ids.append_array(c.hair)
	ids.append_array(DB.get_entry("classes", c.active_class_id).get("outfit", {}).get(c.body, []))
	ids.append_array(DB.get_entry("items", c.weapon_id).get("sprite", []))
	ids = ids.filter(func(id): return DB.has_entry("sprite_layers", id))
	ids.sort_custom(func(a, b): return int(DB.get_entry("sprite_layers", a).z) < int(DB.get_entry("sprite_layers", b).z))
	return ids
