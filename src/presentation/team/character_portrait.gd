class_name CharacterPortrait
extends Control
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


func _draw() -> void:
	if _tex == null:
		var part := Rect2(12, 8, 40, 56) if _whole else UnitIcon.LPC_HEAD
		var dest := _fit(part.size)
		LayeredSprite.draw_layers(self, _layers, dest, LayeredSprite.DIR_DOWN, 0, part)
		return
	var head := UnitIcon.crop(_sheet, _tex)
	var src := head
	if _whole:
		var cell := Vector2(_sheet.cell[0], _sheet.cell[1])
		src = Rect2(head.get_center().x - cell.x * 0.22, head.position.y - 2, cell.x * 0.44, cell.y - fposmod(head.position.y, cell.y) + 2)
	draw_texture_rect_region(_tex, _fit(src.size), src)


func _fit(part: Vector2) -> Rect2:
	var s := minf(size.x / part.x, size.y / part.y)
	return Rect2(((size - part * s) / 2.0).round(), part * s)
