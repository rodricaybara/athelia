class_name CCPipGlyph
extends Control

## CCPipGlyph — pictograma de dado con N puntos (componente local, Spike 26b).
## Arte provisional de la columna de instrucciones: contorno + puntos (1 a 4).
## Sin acceso a sistemas ni autoloads de juego; el color lo decide la View.

const PIP_LAYOUTS: Dictionary = {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.3, 0.3), Vector2(0.7, 0.7)],
	3: [Vector2(0.3, 0.3), Vector2(0.5, 0.5), Vector2(0.7, 0.7)],
	4: [Vector2(0.3, 0.3), Vector2(0.7, 0.3), Vector2(0.3, 0.7), Vector2(0.7, 0.7)],
}

var _pips: int = 1
var _color: Color = UITokens.COLOR_ACCENT


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(UITokens.SPACE_XL + UITokens.SPACE_XS, UITokens.SPACE_XL + UITokens.SPACE_XS)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func setup(pips: int, color: Color) -> void:
	_pips = clampi(pips, 1, 4)
	_color = color
	queue_redraw()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size).grow(-1.0)
	var style: StyleBoxFlat = UITokens.make_stylebox_outline(
		_color, UITokens.BORDER_WIDTH_FOCUS, UITokens.BORDER_RADIUS_MD)
	draw_style_box(style, rect)
	var layout: Array = PIP_LAYOUTS[_pips]
	var radius: float = maxf(1.5, rect.size.x * 0.07)
	for point: Vector2 in layout:
		draw_circle(rect.position + point * rect.size, radius, _color)
