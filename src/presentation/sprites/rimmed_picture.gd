class_name RimmedPicture
extends Control
## A drawn picture that can have a line of one colour around its whole shape. Subclasses paint in
## _paint_shape on `_on`, moved by `_shift`.

## Colour of the line; transparent = none. It only shows on a darker ground.
var rim := Color.TRANSPARENT:
	set(value):
		rim = value
		if _front == null:
			material = ShaderMaterial.new()
			material.shader = preload("res://src/presentation/sprites/rim.gdshader")
			_front = Control.new()
			_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_front.draw.connect(func():
				_on = _front
				_paint()
				_on = self)
			add_child(_front)
			resized.connect(_repaint)
		material.set_shader_parameter("rim", rim)
var _front: Control  # with a rim: the picture itself, this node then only paints the line behind it
var _on: CanvasItem = self  # what is painted on: this node or _front
var _shift := Vector2.ZERO


## The picture as it is seen.
func _paint() -> void:
	_paint_shape(Color.WHITE)


## Everything that belongs to the shape, in the colours of the picture times `tint`.
func _paint_shape(_tint: Color) -> void:
	pass


## About one pixel of the picture.
func _rim_width() -> float:
	return 1.0


func _repaint() -> void:
	queue_redraw()
	if _front != null:
		_front.queue_redraw()


func _draw() -> void:
	if _front == null:
		_paint()
		return
	var px := maxf(1.0, _rim_width())
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(-0.7, -0.7), Vector2(0.7, -0.7), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]:
		_shift = d * px
		_paint_shape(Color.WHITE)
	_shift = Vector2.ZERO
