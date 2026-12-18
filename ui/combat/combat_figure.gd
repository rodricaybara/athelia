class_name CombatFigure
extends Control

## CombatFigure — Ficha de un combatiente sobre el tablero (Spike 25c)
##
## Solo dibuja un CombatTokenData. Las medidas están en unidades de una casilla de 64 y se
## multiplican por la escala del tablero.

signal pressed
signal hover_changed(hovered: bool)

const CELL: float = 64.0
const CENTER: Vector2 = Vector2(32, 30)
const RADIUS: float = 21.0
const HP_RECT: Rect2 = Rect2(8, 53, 48, 5)
const STATUS_SIZE: float = 16.0
const MAX_STATUSES: int = 2
const BADGE_RADIUS: float = 7.0

var _data: CombatTokenData = null
var _scale: float = 1.0
var _hovered: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))


func set_data(data: CombatTokenData) -> void:
	_data = data
	visible = not data.has_fled and not data.is_hidden_corpse   # M-2R V1: oculta no recibe ratón
	modulate = UITokens.COLOR_TOKEN_DEFEATED if data.is_defeated else Color.WHITE
	if mouse_filter == Control.MOUSE_FILTER_IGNORE and not data.is_defeated:
		mouse_filter = Control.MOUSE_FILTER_STOP   # se levantó: vuelve a recibir ratón
	queue_redraw()


## M-2R — Un caído se pisa: con el modo movimiento activo su ficha deja pasar el ratón, para que el
## clic llegue a la casilla (si no, abre su panel y el movimiento no puede acabar encima).
func set_click_through(value: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if (value and _data != null and _data.is_defeated) else Control.MOUSE_FILTER_STOP


func set_board_scale(value: float) -> void:
	_scale = value
	size = Vector2(CELL, CELL) * value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


func _set_hovered(value: bool) -> void:
	_hovered = value
	hover_changed.emit(value)
	queue_redraw()


# ============================================
# DIBUJO
# ============================================

func _draw() -> void:
	if _data == null:
		return
	if _data.is_targeted:
		_draw_target_frame()
	elif _hovered:
		draw_rect(_scaled(Rect2(3, 3, 58, 58)), UITokens.BORDER_PANEL, false, UITokens.BORDER_WIDTH)
	_draw_body()
	if _data.out_of_range:
		_draw_out_of_range()
	_draw_hp_bar()
	if _data.is_current_turn:
		_draw_turn_triangle()
	_draw_statuses()


func _draw_body() -> void:
	var fill: Color = UITokens.COLOR_FIGURE_PARTY if _data.is_party else UITokens.COLOR_FIGURE_ENEMY
	# token_color de la definición, si el personaje tiene uno propio.
	if _data.fill_color != Color.WHITE and _data.fill_color != UITokens.COLOR_TOKEN_FILL_DEFAULT:
		fill = _data.fill_color
	var border: Color = UITokens.COLOR_ACCENT if _data.is_party else UITokens.ACCENT_DANGER_B
	var width: float = UITokens.BORDER_WIDTH_FOCUS
	if _data.is_current_turn:
		border = UITokens.COLOR_TURN_INDICATOR
		width += 1.0
	draw_circle(CENTER * _scale, RADIUS * _scale, fill)
	draw_arc(CENTER * _scale, RADIUS * _scale, 0.0, TAU, 48, border, width * _scale, true)
	var text: String = _data.label if not _data.label.is_empty() else _data.display_initials
	_draw_centered_text(text, CENTER, UITokens.FONT_SIZE_MD, UITokens.COLOR_TEXT)


func _draw_hp_bar() -> void:
	var ratio: float = clampf(float(_data.hp_current) / float(maxi(_data.hp_max, 1)), 0.0, 1.0)
	var color: Color = UITokens.COLOR_GAUGE_HP_PARTY if _data.is_party else UITokens.COLOR_FIGURE_HP_ENEMY
	draw_rect(_scaled(HP_RECT), UITokens.COLOR_BG)
	draw_rect(_scaled(Rect2(HP_RECT.position, Vector2(HP_RECT.size.x * ratio, HP_RECT.size.y))), color)


func _draw_target_frame() -> void:
	var rect: Rect2 = _scaled(Rect2(3, 3, 58, 58))
	var corners: Array[Vector2] = [
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	]
	for i in range(corners.size()):
		draw_dashed_line(corners[i], corners[(i + 1) % corners.size()],
			UITokens.COLOR_TURN_INDICATOR, UITokens.BORDER_WIDTH_FOCUS * _scale, 6.0 * _scale)


## M-1C — Velo y anillo discontinuo: «queda lejos». A propósito sin rojo ni aspa: se puede atacar.
func _draw_out_of_range() -> void:
	var center: Vector2 = CENTER * _scale
	draw_circle(center, RADIUS * _scale, UITokens.COLOR_RANGE_OUT_VEIL)
	var segments: int = 12
	var arc: float = TAU / segments
	for i in segments:
		draw_arc(center, (RADIUS + 4.0) * _scale, i * arc, (i + 0.55) * arc, 6,
			UITokens.COLOR_RANGE_OUT_RING, UITokens.BORDER_WIDTH_FOCUS * _scale, true)


## Apunta hacia abajo; sube si la ficha tiene estados para no taparlos.
func _draw_turn_triangle() -> void:
	var top: float = -15.0 if not _data.statuses.is_empty() else -4.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(25, top) * _scale, Vector2(39, top) * _scale, Vector2(32, top + 9.0) * _scale,
	]), UITokens.COLOR_TURN_INDICATOR)


func _draw_statuses() -> void:
	var count: int = _data.statuses.size()
	if count == 0:
		return
	var shown: int = mini(count, MAX_STATUSES)
	var total: float = shown * (STATUS_SIZE + 2.0) + (STATUS_SIZE if count > shown else 0.0)
	var x: float = (CELL - total) * 0.5
	# Las duraciones se pintan al final para que la caja siguiente no las tape.
	var badges: Array[Dictionary] = []
	for i in range(shown):
		var status: Dictionary = _data.statuses[i]
		var rect: Rect2 = _scaled(Rect2(x, -4, STATUS_SIZE, STATUS_SIZE))
		var tone: Color = UITokens.status_color(status["tone"])
		draw_rect(rect, UITokens.COLOR_BG)
		draw_rect(rect, tone, false, UITokens.BORDER_WIDTH)
		if status["icon"] != null:
			draw_texture_rect(status["icon"], rect.grow(-2.0 * _scale), false, tone)
		if int(status.get("turns", 0)) > 0:
			badges.append({"at": Vector2(x + STATUS_SIZE, 11), "turns": status["turns"], "tone": tone})
		x += STATUS_SIZE + 2.0
	for badge in badges:
		var at: Vector2 = badge["at"]
		draw_circle(at * _scale, BADGE_RADIUS * _scale, UITokens.COLOR_BG)
		draw_arc(at * _scale, BADGE_RADIUS * _scale, 0.0, TAU, 24, badge["tone"], UITokens.BORDER_WIDTH * _scale, true)
		_draw_centered_text(str(badge["turns"]), at, UITokens.FONT_SIZE_XS, UITokens.COLOR_TEXT)
	if count > shown:
		_draw_centered_text("+%d" % (count - shown), Vector2(x + 7.0, 4), UITokens.FONT_SIZE_XS, UITokens.COLOR_TEXT)


func _draw_centered_text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var px: int = maxi(roundi(font_size * _scale), 1)
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var origin := Vector2(at.x * _scale - text_size.x * 0.5,
		at.y * _scale + (font.get_ascent(px) - font.get_descent(px)) * 0.5)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UITokens.TEXT_OUTLINE_SIZE, UITokens.COLOR_TEXT_OUTLINE)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _scaled(rect: Rect2) -> Rect2:
	return Rect2(rect.position * _scale, rect.size * _scale)
