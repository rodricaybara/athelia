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
##   set_move_overlay(cells, cursor, active) → M-1B: casillas alcanzables y cursor (o nada)
##   animate_move(id, path, seconds)         → M-1B: desliza la ficha por el camino
##   move_presented(id)         → M-2A: la animación de esa ficha ha terminado, se ha cortado o no
##                                ha llegado a empezar. NO sale cuando otro animate_move la sustituye
##   set_range_overlay(cells)   → M-1C: casillas del alcance de referencia (vacío = nada); no recibe ratón
##   cell_clicked(cell) / cell_hovered(cell) → M-1B: clic o ratón sobre una casilla del tablero
##
## La casilla de cada ficha la decide el core (Combat.get_cell) y llega en CombatTokenData.cell;
## esta vista solo la dibuja y no asigna ni guarda posiciones propias. Las dimensiones del
## tablero llegan con configure(); de data/ui/combat_board.json solo se lee el tamaño de casilla.
##
## M-1B — Movimiento. sync() recoloca una ficha cuando cambia su casilla. animate_move() la
## desliza por el camino; mientras dura, sync() solo guarda la casilla nueva y la ficha queda en
## ella al terminar. Si la animación se interrumpe (cambio de tamaño, clear()) la ficha salta a su
## casilla final: nunca queda en una posición intermedia. La capa de casillas solo recibe el ratón
## mientras el modo movimiento está activo; las fichas siguen por encima (clic en ficha = objetivo).

signal combatant_clicked(entity_id: String)
signal combatant_hovered(entity_id: String)
signal cell_clicked(cell: Vector2i)
signal cell_hovered(cell: Vector2i)
signal move_presented(entity_id: String)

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

## M-1B — entity_id → Tween de la animación en curso
var _animations: Dictionary = {}
var _move_cells: Array[Vector2i] = []
var _move_cursor: Vector2i = Vector2i(-1, -1)
var _move_active: bool = false
var _range_cells: Array[Vector2i] = []
var _range_layer: Control = null

var _background: TextureRect = null
var _grid: Control = null
var _move_layer: Control = null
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
	_range_layer = _add_layer(Control.new())
	_range_layer.draw.connect(_draw_range_layer)
	_move_layer = _add_layer(Control.new())
	_move_layer.draw.connect(_draw_move_layer)
	_move_layer.gui_input.connect(_on_move_layer_input)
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
		elif _is_valid_cell(data.cell) and _cells.get(data.entity_id) != data.cell:
			_cells[data.entity_id] = data.cell
			if not _animations.has(data.entity_id):
				_place(data.entity_id)   # M-1B: la ficha sigue a su casilla (H18)
		figure.set_data(data)
		figure.set_click_through(_move_active)


func set_background(texture: Texture2D) -> void:
	_background.texture = texture
	_grid.queue_redraw()


func anchor_for(entity_id: String) -> Vector2:
	var figure: CombatFigure = figures.get(entity_id)
	if figure == null:
		return Vector2.ZERO
	var rect: Rect2 = figure.get_global_rect()
	if _animations.has(entity_id):
		# Durante la animación el ancla sale de la casilla destino, no de la ficha en marcha (H20).
		var cell_px: float = _cell_size * _board_scale()
		var target: Vector2 = global_position + _board_rect().position + Vector2(_cells[entity_id]) * cell_px
		rect = Rect2(target, Vector2(cell_px, cell_px))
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


## M-1B — Casillas alcanzables (resaltadas) y cursor. `active` false quita la capa y deja pasar el ratón.
func set_move_overlay(cells: Array, cursor: Vector2i, active: bool) -> void:
	_move_cells.clear()
	for cell in cells:
		_move_cells.append(cell)
	_move_cursor = cursor
	_move_active = active
	_move_layer.mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	for figure: CombatFigure in figures.values():
		figure.set_click_through(active)   # M-2R: los caídos no tapan su casilla
	_move_layer.queue_redraw()


## M-1C — Casillas del alcance de referencia. Lista vacía = se quita la capa.
func set_range_overlay(cells: Array) -> void:
	_range_cells.clear()
	for cell in cells:
		_range_cells.append(cell)
	_range_layer.queue_redraw()


## M-1B — Desliza la ficha por `path` (casillas recorridas, sin el origen) en `seconds`. Sin ficha,
## sin camino o con duración 0, no anima: sync() la coloca directamente en su casilla.
func animate_move(entity_id: String, path: Array, seconds: float) -> void:
	var slot: Control = slots.get(entity_id)
	if slot == null or path.is_empty() or seconds <= 0.0:
		_cut_animation(entity_id)
		move_presented.emit(entity_id)
		return
	# M-2A — sustituir no avisa: la animación nueva hereda la retención y la suelta al acabar.
	_cut_animation(entity_id)
	var cell_px: float = _cell_size * _board_scale()
	var origin: Vector2 = _board_rect().position
	var step: float = seconds / path.size()
	var tween: Tween = create_tween()
	for cell in path:
		tween.tween_property(slot, "position", origin + Vector2(cell) * cell_px, step)
	tween.finished.connect(_on_animation_finished.bind(entity_id))
	_animations[entity_id] = tween


func is_animating(entity_id: String) -> bool:
	return _animations.has(entity_id)


func clear() -> void:
	_finish_all_animations(false)
	set_move_overlay([], Vector2i(-1, -1), false)
	set_range_overlay([])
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
	_finish_all_animations(true)   # una animación a medias no sobrevive a un cambio de tamaño
	for entity_id in slots:
		_place(entity_id)
	_grid.queue_redraw()
	_range_layer.queue_redraw()
	_move_layer.queue_redraw()


func _on_animation_finished(entity_id: String) -> void:
	_animations.erase(entity_id)
	if slots.has(entity_id):
		_place(entity_id)
	move_presented.emit(entity_id)


## Corta la animación de una ficha, la deja en su casilla final y avisa.
func _finish_animation(entity_id: String) -> void:
	if _cut_animation(entity_id):
		move_presented.emit(entity_id)


## Corta sin avisar. false si la ficha no se estaba animando.
func _cut_animation(entity_id: String) -> bool:
	var tween: Tween = _animations.get(entity_id)
	if tween == null:
		return false
	tween.kill()
	_animations.erase(entity_id)
	if slots.has(entity_id):
		_place(entity_id)
	return true


func _finish_all_animations(place: bool) -> void:
	var cut: Array = _animations.keys()
	for entity_id in cut:
		(_animations[entity_id] as Tween).kill()
	_animations.clear()
	if place:
		for entity_id in slots:
			_place(entity_id)
	for entity_id: String in cut:
		move_presented.emit(entity_id)


## Casilla del tablero bajo un punto local de esta vista; INVALID si queda fuera.
func _cell_under_point(point: Vector2) -> Vector2i:
	var board: Rect2 = _board_rect()
	if not board.has_point(point):
		return Vector2i(-1, -1)
	var cell_px: float = _cell_size * _board_scale()
	return Vector2i(int((point.x - board.position.x) / cell_px), int((point.y - board.position.y) / cell_px))


func _on_move_layer_input(event: InputEvent) -> void:
	if not _move_active:
		return
	if event is InputEventMouseMotion:
		var cell: Vector2i = _cell_under_point(event.position)
		if _is_valid_cell(cell):
			cell_hovered.emit(cell)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell: Vector2i = _cell_under_point(event.position)
		if _is_valid_cell(cell):
			cell_clicked.emit(cell)
			accept_event()


func _draw_move_layer() -> void:
	if not _move_active:
		return
	var step: float = _cell_size * _board_scale()
	var origin: Vector2 = _board_rect().position
	for cell in _move_cells:
		var rect := Rect2(origin + Vector2(cell) * step, Vector2(step, step))
		_move_layer.draw_rect(rect, UITokens.COLOR_MOVE_REACHABLE)
		_move_layer.draw_rect(rect, UITokens.COLOR_MOVE_REACHABLE_EDGE, false, UITokens.BORDER_WIDTH)
	if _is_valid_cell(_move_cursor):
		var color: Color = UITokens.COLOR_MOVE_CURSOR if _move_cells.has(_move_cursor) else UITokens.COLOR_MOVE_CURSOR_BLOCKED
		var cursor_rect := Rect2(origin + Vector2(_move_cursor) * step, Vector2(step, step))
		_move_layer.draw_rect(cursor_rect, color, false, UITokens.BORDER_WIDTH_FOCUS)


func _draw_range_layer() -> void:
	var step: float = _cell_size * _board_scale()
	var origin: Vector2 = _board_rect().position
	for cell in _range_cells:
		var rect := Rect2(origin + Vector2(cell) * step, Vector2(step, step))
		_range_layer.draw_rect(rect, UITokens.COLOR_RANGE_AREA)
		_range_layer.draw_rect(rect, UITokens.COLOR_RANGE_AREA_EDGE, false, UITokens.BORDER_WIDTH)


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
