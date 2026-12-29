class_name CharacterPortrait
extends RimmedPicture
## Picture of a character in the clothes of the active class: the head, or the whole figure.

var _sheet := {}
var _tex: Texture2D
var _layers: Array = []
var _whole := false


func setup(c: CharacterData, whole := false) -> void:
	_whole = whole
	_sheet = Appearance.battle_sheet(c)
	if _sheet.is_empty():
		_layers = Appearance.layers_for(c)
	else:
		_sheet = CombatantFactory.from_character(c).msprite
		_tex = load(_sheet.file)
		if _sheet.has("recolor"):
			_tex = SpriteRecolor.texture(_sheet.file, _tex, _sheet.get("color_groups", {}), _sheet.recolor)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _rim_width() -> float:
	return _fit(_part().size).size.y / maxf(1.0, _part().size.y)


func _paint_shape(tint: Color) -> void:
	var dest := _fit(_part().size)
	dest.position += _shift
	if _tex == null:
		LayeredSprite.draw_layers(_on, _layers, dest, LayeredSprite.DIR_DOWN, 0, _part(), tint)
	else:
		_on.draw_texture_rect_region(_tex, dest, _part(), tint)


## What is shown of the sheet.
func _part() -> Rect2:
	if _tex == null:
		return Rect2(12, 8, 40, 56) if _whole else UnitIcon.LPC_HEAD
	var head := UnitIcon.crop(_sheet, _tex)
	if not _whole:
		return head
	var cell := Vector2(_sheet.cell[0], _sheet.cell[1])
	return Rect2(head.get_center().x - cell.x * 0.22, head.position.y - 2, cell.x * 0.44, cell.y - fposmod(head.position.y, cell.y) + 2)


func _fit(part: Vector2) -> Rect2:
	var s := minf(size.x / part.x, size.y / part.y)
	return Rect2(((size - part * s) / 2.0).round(), part * s)
