class_name SkillIcon
extends Control
## Picture of a skill: the item that teaches it or the weapon it needs, framed in the colour of its
## element. "shadow" = only a hint of it; an empty id is a free place.

const PLAIN := Color("#b98d4a")

static var _teachers := {}

var id := ""
var shadow := false


static func make(skill_id: String, side: float, only_shadow := false) -> SkillIcon:
	var i := SkillIcon.new()
	i.id = skill_id
	i.shadow = only_shadow
	i.custom_minimum_size = Vector2(side, side)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	i.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return i


## The first item that teaches a skill.
static func teacher(skill_id: String) -> String:
	if _teachers.is_empty():
		for item in DB.get_all("items"):
			for s in item.get("teaches", []):
				if not item.get("sample", false) and not _teachers.has(s):
					_teachers[s] = item.id
	return _teachers.get(skill_id, "")


func _draw() -> void:
	var u := maxf(1.0, roundf(size.x / 18.0))
	var all := Rect2(Vector2.ZERO, size)
	var s := DB.get_entry("skills", id)
	if shadow or id == "":
		draw_rect(all, PaperBox.RIM)
		draw_rect(all.grow(-u), Color("#d9c69c"))
	else:
		InventoryGrid.draw_field(self, all, UnitIcon.ELEMENT_COLORS.get(s.get("element", ""), PLAIN))
	var inner := all.grow(-u * 3.0)
	if id == "":
		_letter("+", PaperBox.SOFT)
		return
	var item := teacher(id)
	var kinds: Array = s.get("requires_weapon", []) + s.get("requires_offhand", [])
	if item != "":
		InventoryGrid.draw_item(self, item, inner, shadow)
	elif not kinds.is_empty():
		InventoryGrid.draw_type(self, kinds[0], inner)
		if shadow:
			draw_rect(all.grow(-u), Color("#d9c69c", 0.6))
	else:
		_letter(Loc.name_of("skills", id).substr(0, 1), PaperBox.SOFT if shadow else PaperBox.CARD)


func _letter(text: String, color: Color) -> void:
	var px := int(size.y * 0.6)
	draw_string(PaperBox.font(), Vector2(0, size.y * 0.5 + px * 0.32), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, color)
