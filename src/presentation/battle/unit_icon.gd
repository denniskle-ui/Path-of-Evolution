class_name UnitIcon
extends RefCounted
## Small portraits of battle units for the unit columns and the order bar: the head of upright
## figures, the whole body of flat monsters, cut from the unit's standing frame.

const ELEMENT_COLORS := {"fire": Color("#ff6a3a"), "water": Color("#4aa8ff"), "wind": Color("#8fe6b0"),
	"earth": Color("#c89050"), "light": Color("#ffe88a"), "dark": Color("#9a6ad8"),
	"lightning": Color("#ffe040"), "arcane": Color("#b090ff")}
## Head part of the 64x64 LPC frame.
const LPC_HEAD := Rect2(20, 12, 24, 24)

static var _crops := {}


## Both translations of unit.monster append the level. It remains in the tap details.
static func short_name(u: Dictionary) -> String:
	var level: int = u.name.rfind(" Lv")
	if level > 0 and u.name.substr(level + 3).is_valid_int():
		return u.name.left(level)
	return u.name


## Number lookalikes in side-column order, including fallen units so the numbers stay stable.
static func numbers(view: BattleView, uids: Array) -> Dictionary:
	var groups := {}
	for uid in uids:
		var unit_name := short_name(view.units[uid])
		if not groups.has(unit_name):
			groups[unit_name] = []
		groups[unit_name].append(uid)
	var result := {}
	for group in groups.values():
		if group.size() > 1:
			for i in group.size():
				result[group[i]] = i + 1
	return result


static func badge(ci: CanvasItem, rect: Rect2, number: int) -> void:
	var pos := (rect.end - Vector2(8, 9)).round()
	ci.draw_rect(Rect2(pos, Vector2(9, 10)), Color("#101526"))
	ci.draw_string(PaperBox.font(), pos + Vector2(0, 9), str(number), HORIZONTAL_ALIGNMENT_CENTER, 9, 13)


## Draws unit `u` (BattleView.units) into the square `rect`; `frame` is the colour of the border.
static func draw(ci: CanvasItem, view: BattleView, u: Dictionary, rect: Rect2, frame: Color, width := 1.0) -> void:
	var tint := Color.WHITE if u.alive else Color(0.35, 0.35, 0.4)
	ci.draw_rect(rect, Color("#12182c"))
	ci.draw_rect(rect, Color(BattleView.TEAM_COLORS[u.team], 0.25 if u.alive else 0.05))
	var inner := rect.grow(-1)
	if not u.msprite.is_empty():
		var tex := view.sheet_texture(u.msprite)
		if tex != null:
			var src := crop(u.msprite, tex)
			var s := minf(inner.size.x / src.size.x, inner.size.y / src.size.y)
			var dest := Rect2(inner.get_center() - src.size * s / 2.0, src.size * s)
			if u.team == "b":
				dest.size.x = -dest.size.x  # negative width mirrors: enemies look left
			ci.draw_texture_rect_region(tex, dest, src, tint)
	elif not u.sprite.is_empty():
		LayeredSprite.draw_layers(ci, u.sprite, inner, LayeredSprite.DIR_DOWN, 0, LPC_HEAD, tint)
	else:
		ci.draw_rect(inner.grow(-2), u.color * tint)
		ci.draw_string(ci.get_theme_default_font(), Vector2(rect.position.x, rect.end.y - 7), u.label,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, tint)
	ci.draw_rect(rect, frame, false, width)


## Part of the sheet to show, measured once per sheet from the drawn pixels.
static func crop(ms: Dictionary, tex: Texture2D) -> Rect2:
	var key: String = ms.get("file", ms.get("sheet", ""))
	if _crops.has(key):
		return _crops[key]
	var rows: Array = ms.get("rows", ["idle", "walk", "attack", "death"])
	var row := maxi(0, rows.find("idle_front") if rows.has("idle_front") else rows.find("idle"))
	var cell := Vector2i(int(ms.cell[0]), int(ms.cell[1]))
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var origin := Vector2i(0, row * cell.y)
	img = img.get_region(Rect2i(origin, cell))
	var used := img.get_used_rect()
	if used.size.x == 0:
		used = Rect2i(Vector2i.ZERO, cell)
	var out := Rect2(used)
	if used.size.y > used.size.x * 1.15:
		var side := mini(used.size.x, roundi(used.size.y * 0.55))
		var head := img.get_region(Rect2i(used.position, Vector2i(used.size.x, roundi(side * 0.7)))).get_used_rect()
		var mid := used.position.x + head.get_center().x
		out = Rect2(mid - side / 2, used.position.y - 1, side, side)
	out.position += Vector2(origin)
	_crops[key] = out
	return out
