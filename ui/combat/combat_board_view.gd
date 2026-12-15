class_name CombatBoardView
extends Control

## CombatBoardView — Vista de arena: tablero cenital de casillas fijas (Spike 25c)
##
## Cumple el contrato de la vista de arena (cualquier sustituta, p. ej. 3D, debe cumplirlo):
##   configure(board_size)      → columnas y filas del tablero (las da el ViewModel)
##   sync(tokens)               → crear y actualizar combatientes
##   set_background(texture)    → ilustración del encuentro, o null
##   anchor_for(id)             → punto de pantalla sobre el combatiente
##   show_event(kind, id, data) → número o aviso flotante
##   clear()                    → vaciar al acabar el combate
##   combatant_clicked(id)      → el jugador ha pulsado una ficha
##   combatant_hovered(id)      → ratón sobre una ficha ("" al salir)
##
## La casilla de cada ficha la decide el core (Combat.get_cell) y llega en CombatTokenData.cell;
## esta vista solo la dibuja y no asigna ni guarda posiciones propias. Las dimensiones del
## tablero llegan con configure(); de data/ui/combat_board.json solo se lee el tamaño de casilla.
## Todavía no hay movimiento.

signal combatant_clicked(entity_id: String)
signal combatant_hovered(entity_id: String)

const LAYOUT_PATH: String = "res://data/ui/combat_board.json"
const DamageNumberScene: PackedScene = preload("res://ui/damage_number.tscn")

## entity_id → CombatFigure
var figures: Dictionary = {}
## entity_id → Control con el tamaño de su casilla. Se conserva aunque el combatiente huya.
var slots: Dictionary = {}

var _columns: int = 18
var _rows: int = 10
var _cell_size: float = 64.0

## entity_id → Vector2i (copia de la casilla que trae la ficha; no se decide aquí)
var _cells: Dictionary = {}

var _background: TextureRect = null
var _grid: Control = null
var _units: Control = null
var _effects: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_layout()
	_background = TextureRect.new()
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_add_layer(_background)
	_grid = _add_layer(Control.new())
	_grid.draw.connect(_draw_grid)
	_units = _add_layer(Control.new())
	_effects = _add_layer(Control.new())
	resized.connect(_layout)
	_layout()


## Columnas y filas del tablero. Valores no positivos se ignoran.
func configure(board_size: Vector2i) -> void:
	if board_size.x <= 0 or board_size.y <= 0:
		return
	if board_size.x == _columns and board_size.y == _rows:
		return
	_columns = board_size.x
	_rows = board_size.y
	if _grid != null:
		_layout()


## Una ficha sin casilla (INVALID_CELL) no se dibuja: se creará cuando llegue con casilla.
func sync(tokens: Array) -> void:
	for data in tokens:
		var figure: CombatFigure = figures.get(data.entity_id)
		if figure == null:
			if not _is_valid_cell(data.cell):
				continue
			figure = _add_combatant(data)
		figure.set_data(data)


func set_background(texture: Texture2D) -> void:
	_background.texture = texture
	_grid.queue_redraw()


func anchor_for(entity_id: String) -> Vector2:
	var figure: CombatFigure = figures.get(entity_id)
	if figure == null:
		return Vector2.ZERO
	var rect: Rect2 = figure.get_global_rect()
	return Vector2(rect.get_center().x, rect.position.y - UITokens.SPACE_SM)


func show_event(kind: StringName, entity_id: String, data: Dictionary) -> void:
	var anchor: Vector2 = anchor_for(entity_id)
	if anchor == Vector2.ZERO:
		return
	var number: DamageNumber = DamageNumberScene.instantiate()
	_effects.add_child(number)
	var spawn_position: Vector2 = anchor - Vector2(number.size.x / 2.0, 0.0)
	match kind:
		&"damage":
			number.setup(float(data.get("amount", 0.0)), spawn_position, bool(data.get("critical", false)))
		&"miss":
			number.setup(0.0, spawn_position, false, false, true)
		&"evaded":
			number.setup(0.0, spawn_position, false, false, true, "COMBAT_FEEDBACK_EVADED")
		_:
			push_warning("[CombatBoardView] Hecho desconocido: %s" % kind)
			number.queue_free()


func clear() -> void:
	for slot in slots.values():
		slot.queue_free()
	slots.clear()
	figures.clear()
	_cells.clear()


# ============================================
# INTERNO
# ============================================

func _add_layer(layer: Control) -> Control:
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	return layer


func _add_combatant(data: CombatTokenData) -> CombatFigure:
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_units.add_child(slot)
	var figure := CombatFigure.new()
	slot.add_child(figure)
	figure.pressed.connect(combatant_clicked.emit.bind(data.entity_id))
	figure.hover_changed.connect(_on_hover_changed.bind(data.entity_id))
	slots[data.entity_id] = slot
	figures[data.entity_id] = figure
	_cells[data.entity_id] = data.cell
	_place(data.entity_id)
	return figure


func _is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _columns and cell.y < _rows


func _on_hover_changed(hovered: bool, entity_id: String) -> void:
	combatant_hovered.emit(entity_id if hovered else "")


func _layout() -> void:
	for entity_id in slots:
		_place(entity_id)
	_grid.queue_redraw()


func _board_scale() -> float:
	return minf(size.x / (_columns * _cell_size), size.y / (_rows * _cell_size))


func _board_rect() -> Rect2:
	var board_size: Vector2 = Vector2(_columns, _rows) * _cell_size * _board_scale()
	return Rect2(((size - board_size) * 0.5).floor(), board_size)


func _place(entity_id: String) -> void:
	var cell_px: float = _cell_size * _board_scale()
	var slot: Control = slots[entity_id]
	slot.position = _board_rect().position + Vector2(_cells[entity_id]) * cell_px
	slot.size = Vector2(cell_px, cell_px)
	(figures[entity_id] as CombatFigure).set_board_scale(cell_px / CombatFigure.CELL)


## Con ilustración, el tablero es una rejilla tenue sobre ella; sin ella, color liso.
func _draw_grid() -> void:
	var board: Rect2 = _board_rect()
	var has_image: bool = _background.texture != null
	if has_image:
		_grid.draw_rect(Rect2(Vector2.ZERO, size), UITokens.COLOR_BOARD_SCRIM)
	else:
		_grid.draw_rect(Rect2(Vector2.ZERO, size), UITokens.BG_RAISED)
		_grid.draw_rect(board, UITokens.COLOR_BOARD_FILL)
	var step: float = _cell_size * _board_scale()
	for column in range(_columns + 1):
		var x: float = board.position.x + column * step
		_grid.draw_line(Vector2(x, board.position.y), Vector2(x, board.end.y), UITokens.COLOR_BOARD_LINE, UITokens.BORDER_WIDTH)
	for row in range(_rows + 1):
		var y: float = board.position.y + row * step
		_grid.draw_line(Vector2(board.position.x, y), Vector2(board.end.x, y), UITokens.COLOR_BOARD_LINE, UITokens.BORDER_WIDTH)


func _load_layout() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if not parsed is Dictionary:
		push_error("[CombatBoardView] No se puede leer %s" % LAYOUT_PATH)
		return
	_cell_size = float(parsed.get("cell_size", _cell_size))
