class_name CCDie
extends Button

## CCDie — dado de la tirada (componente local de ui/character_creation/, Spike 26b)
##
## Contrato:
##   - Nunca accede a sistemas core ni a autoloads de juego: solo recibe datos por setters.
##   - Estados: AVAILABLE (borde del grupo), SELECTED (relleno COLOR_PRIMARY, borde de
##     texto, mayor grosor) y ASSIGNED (hueco punteado con «→ atributo»; deshabilitado).
##   - `pressed` es el del Button: Enter/Espacio y clic equivalen.
##   - Estados por stylebox con tokens; nada de modulate ni Color(...) sueltos.

enum DieState { AVAILABLE, SELECTED, ASSIGNED }

var group_color: Color = UITokens.COLOR_ACCENT
var die_state: DieState = DieState.AVAILABLE
var value: int = 0

var _caption: Label = null
var _number_font_size: int = UITokens.FONT_SIZE_HEADLINE


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_XS)
	_caption.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_caption.anchor_left = 0.0
	_caption.anchor_right = 1.0
	_caption.anchor_top = 1.0
	_caption.anchor_bottom = 1.0
	_caption.offset_left = 0.0
	_caption.offset_right = 0.0
	_caption.offset_top = 0.0
	_caption.offset_bottom = -float(UITokens.SPACE_XS)
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_caption)


func _ready() -> void:
	_apply_style()


# ============================================================
# API PÚBLICA (datos por setters)
# ============================================================

## Valor del dado y color del grupo (COLOR_ACCENT / COLOR_INFO, lo decide la View).
func setup(p_value: int, p_group_color: Color) -> void:
	value = p_value
	group_color = p_group_color
	text = str(p_value)
	_apply_style()


## `caption_text` solo se muestra en ASSIGNED (p. ej. «→ FUE», ya traducido).
func set_die_state(new_state: DieState, caption_text: String = "") -> void:
	die_state = new_state
	disabled = new_state == DieState.ASSIGNED
	_caption.text = caption_text if new_state == DieState.ASSIGNED else ""
	_apply_style()


## Lado del dado en px y tamaño de fuente del número (token de UITokens).
func set_die_size(side: int, number_font_size: int) -> void:
	custom_minimum_size = Vector2(side, side)
	_number_font_size = number_font_size
	_apply_style()


# ============================================================
# ESTILO
# ============================================================

func _apply_style() -> void:
	var bg: Color = UITokens.BG_SURFACE
	var hover_bg: Color = UITokens.BG_RAISED
	var border: Color = group_color
	var width: int = UITokens.BORDER_WIDTH_FOCUS
	var number_color: Color = UITokens.TEXT_PRIMARY

	match die_state:
		DieState.SELECTED:
			bg = UITokens.COLOR_PRIMARY
			hover_bg = UITokens.COLOR_PRIMARY_HOVER
			border = UITokens.TEXT_PRIMARY
			width = UITokens.BORDER_WIDTH_FOCUS + 1
			number_color = UITokens.COLOR_TEXT_ON_PRIMARY
		DieState.ASSIGNED:
			bg = Color.TRANSPARENT
			hover_bg = Color.TRANSPARENT
			border = Color.TRANSPARENT
			width = 0
			number_color = UITokens.TEXT_MUTED

	var radius: int = UITokens.BORDER_RADIUS_MD
	add_theme_stylebox_override("normal", UITokens.make_stylebox(bg, border, width, radius, 0))
	add_theme_stylebox_override("hover", UITokens.make_stylebox(hover_bg, border, width, radius, 0))
	add_theme_stylebox_override("pressed", UITokens.make_stylebox(hover_bg, border, width, radius, 0))
	add_theme_stylebox_override("disabled", UITokens.make_stylebox(bg, border, width, radius, 0))
	add_theme_stylebox_override("focus", UITokens.make_stylebox_outline(
		UITokens.COLOR_ACCENT, UITokens.BORDER_WIDTH_FOCUS, radius))

	add_theme_color_override("font_color", number_color)
	add_theme_color_override("font_hover_color", number_color)
	add_theme_color_override("font_pressed_color", number_color)
	add_theme_color_override("font_focus_color", number_color)
	add_theme_color_override("font_disabled_color", number_color)
	add_theme_font_size_override("font_size", _number_font_size)
	queue_redraw()


## Hueco punteado del dado ya asignado (un StyleBoxFlat no admite borde discontinuo).
func _draw() -> void:
	if die_state != DieState.ASSIGNED:
		return
	var rect: Rect2 = Rect2(Vector2.ZERO, size).grow(-1.0)
	var line_color: Color = group_color.darkened(0.2)
	var line_width: float = float(UITokens.BORDER_WIDTH_FOCUS)
	var corner_a: Vector2 = rect.position
	var corner_b: Vector2 = Vector2(rect.end.x, rect.position.y)
	var corner_c: Vector2 = rect.end
	var corner_d: Vector2 = Vector2(rect.position.x, rect.end.y)
	draw_dashed_line(corner_a, corner_b, line_color, line_width, 4.0)
	draw_dashed_line(corner_b, corner_c, line_color, line_width, 4.0)
	draw_dashed_line(corner_c, corner_d, line_color, line_width, 4.0)
	draw_dashed_line(corner_d, corner_a, line_color, line_width, 4.0)
