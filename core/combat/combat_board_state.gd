class_name CombatBoardState
extends RefCounted

## CombatBoardState — Modelo espacial del tablero de combate (M-1A)
##
## Responsabilidades:
## - Dimensiones, casillas y ocupación (una ficha por casilla)
## - Vecinos (8) y distancia (Chebyshev: la diagonal cuenta como recta)
## - Movimiento (M-1B): casillas alcanzables, camino de coste mínimo y desplazamiento atómico
## - Colocación determinista de combatientes por bando y zona de aparición
## - Pendientes: entidades que no han encontrado casilla y se reintentan
##
## NO gestiona:
## - Puntos de movimiento (los lleva Combat), alcance, línea de visión ni terreno
## - Qué combatientes hay ni cuándo entran (lo decide CombatSystem)
## - Nada visual: la vista solo copia la casilla que le dan
##
## Puro: sin autoloads ni señales. Lo crea CombatSystem una vez y lo reinicia con reset().
## Celda = Vector2i(x = columna, y = fila); y crece hacia abajo.

const INVALID_CELL: Vector2i = Vector2i(-1, -1)
const LAYOUT_PATH: String = "res://data/combat/board_layout.json"

## N, NE, E, SE, S, SO, O, NO. Orden fijo: de él depende el desempate de futuras rutas.
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]

var _columns: int = 18
var _rows: int = 10
## Casillas preferidas por orden de llegada de cada bando.
var _party_cells: Array[Vector2i] = []
var _enemy_cells: Array[Vector2i] = []
## Zonas de aparición (rectángulos inclusivos ya convertidos).
var _party_zone: Rect2i = Rect2i(0, 0, 18, 10)
var _enemy_zone: Rect2i = Rect2i(0, 0, 18, 10)

## entity_id → Vector2i, y su inverso Vector2i → entity_id. Deben ser siempre coherentes.
var _cell_by_id: Dictionary = {}
var _id_by_cell: Dictionary = {}

## Nº de llamadas a place_next() por bando: decide qué casilla de datos toca.
var _party_count: int = 0
var _enemy_count: int = 0

## Sin casilla: orden de espera, preferida y bando de cada uno.
var _pending: Array[String] = []
var _pending_preferred: Dictionary = {}
var _pending_is_party: Dictionary = {}


# ============================================
# CONFIGURACIÓN
# ============================================

## Aplica un diseño ya parseado (claves de data/combat/board_layout.json). Devuelve false, sin
## cambiar nada, si los datos no son válidos. Reinicia el estado.
func configure(layout: Dictionary) -> bool:
	var columns: int = int(layout.get("columns", 0))
	var rows: int = int(layout.get("rows", 0))
	if columns <= 0 or rows <= 0:
		return false
	var board := Rect2i(0, 0, columns, rows)
	var party_cells: Array[Vector2i] = []
	var enemy_cells: Array[Vector2i] = []
	if not _parse_cells(layout.get("party_cells", []), board, party_cells):
		return false
	if not _parse_cells(layout.get("enemy_cells", []), board, enemy_cells):
		return false
	var party_zone: Rect2i = _parse_zone(layout.get("party_zone", null), board)
	var enemy_zone: Rect2i = _parse_zone(layout.get("enemy_zone", null), board)
	if party_zone.size == Vector2i.ZERO or enemy_zone.size == Vector2i.ZERO:
		return false
	_columns = columns
	_rows = rows
	_party_cells = party_cells
	_enemy_cells = enemy_cells
	_party_zone = party_zone
	_enemy_zone = enemy_zone
	reset()
	return true


## Lee y aplica un fichero de diseño. false si no existe, no es JSON o no es válido.
func load_layout(path: String = LAYOUT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return false
	return configure(parsed)


## Vacía ocupación, contadores y pendientes. Conserva el diseño.
func reset() -> void:
	_cell_by_id.clear()
	_id_by_cell.clear()
	_party_count = 0
	_enemy_count = 0
	_pending.clear()
	_pending_preferred.clear()
	_pending_is_party.clear()


# ============================================
# CONSULTA
# ============================================

func size() -> Vector2i:
	return Vector2i(_columns, _rows)


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _columns and cell.y < _rows


func has(entity_id: String) -> bool:
	return _cell_by_id.has(entity_id)


func cell_of(entity_id: String) -> Vector2i:
	return _cell_by_id.get(entity_id, INVALID_CELL)


## "" si la casilla está libre o fuera del tablero.
func occupant_at(cell: Vector2i) -> String:
	return _id_by_cell.get(cell, "")


## Dentro del tablero y sin ocupante.
func is_free(cell: Vector2i) -> bool:
	return is_inside(cell) and not _id_by_cell.has(cell)


func placed_ids() -> Array[String]:
	var ids: Array[String] = []
	for entity_id in _cell_by_id:
		ids.append(entity_id)
	return ids


## Adyacentes dentro del tablero, sin mirar ocupación, en el orden de NEIGHBOR_OFFSETS.
## Vacío si `cell` está fuera.
func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_inside(cell):
		return result
	for offset in NEIGHBOR_OFFSETS:
		var next: Vector2i = cell + offset
		if is_inside(next):
			result.append(next)
	return result


## Chebyshev. Es geometría, no camino: no dice que exista una ruta transitable.
static func distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


# ============================================
# OCUPACIÓN
# ============================================

## Falla sin cambios si el id está vacío o ya tiene casilla, o la celda está fuera u ocupada.
func place(entity_id: String, cell: Vector2i) -> bool:
	if entity_id.is_empty() or _cell_by_id.has(entity_id) or not is_free(cell):
		return false
	_cell_by_id[entity_id] = cell
	_id_by_cell[cell] = entity_id
	return true


## Libera la casilla (y la espera, si estaba pendiente). false si no estaba en el tablero.
func remove(entity_id: String) -> bool:
	_forget_pending(entity_id)
	if not _cell_by_id.has(entity_id):
		return false
	_id_by_cell.erase(_cell_by_id[entity_id])
	_cell_by_id.erase(entity_id)
	return true


# ============================================
# MOVIMIENTO (M-1B)
# ============================================

## Casillas a las que puede llegar `entity_id` con `budget` puntos: { casilla: {cost, prev} }, en
## el orden en que se descubren. `prev` es la casilla anterior del camino (la propia casilla de
## origen para los pasos de coste 1). Excluye la casilla propia y las ocupadas.
## Búsqueda en anchura sobre las 8 vecinas (1 punto por casilla). Las reglas se aplican en cada
## paso, no solo al destino: una casilla ocupada (viva o caída, aliada o enemiga) ni se pisa ni
## se atraviesa, y una diagonal solo se prohíbe si LAS DOS casillas ortogonales adyacentes están
## ocupadas. El que se mueve no cuenta como ocupante de su propia casilla de origen (la deja
## libre al moverse). Desempate determinista: orden de neighbors() y primero en llegar.
## Vacío si budget <= 0 o la entidad no tiene casilla.
func reachable(entity_id: String, budget: int) -> Dictionary:
	var result: Dictionary = {}
	if budget <= 0 or not _cell_by_id.has(entity_id):
		return result
	var origin: Vector2i = _cell_by_id[entity_id]
	var seen: Dictionary = {origin: true}
	var frontier: Array[Vector2i] = [origin]
	var cost: int = 0
	while not frontier.is_empty() and cost < budget:
		cost += 1
		var next_frontier: Array[Vector2i] = []
		for cell in frontier:
			for next in neighbors(cell):
				if seen.has(next) or _blocked_for(next, entity_id):
					continue
				if not _diagonal_allowed(cell, next, entity_id):
					continue
				seen[next] = true
				result[next] = {"cost": cost, "prev": cell}
				next_frontier.append(next)
		frontier = next_frontier
	return result


## Camino de coste mínimo hasta `cell` SIN el origen (el último elemento es `cell`). Vacío si no
## es alcanzable con `budget`. Su longitud es el coste.
func path_to(entity_id: String, cell: Vector2i, budget: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var reach: Dictionary = reachable(entity_id, budget)
	if not reach.has(cell):
		return path
	var origin: Vector2i = _cell_by_id[entity_id]
	var current: Vector2i = cell
	while current != origin:
		path.push_front(current)
		current = reach[current]["prev"]
	return path


## Mueve la ficha a `cell` de forma atómica. false, sin cambios, si no está en el tablero, el
## destino está fuera u ocupado (incluida su propia casilla). No valida presupuesto ni camino:
## eso es de Combat.
func move(entity_id: String, cell: Vector2i) -> bool:
	if not _cell_by_id.has(entity_id) or not is_free(cell):
		return false
	_id_by_cell.erase(_cell_by_id[entity_id])
	_cell_by_id[entity_id] = cell
	_id_by_cell[cell] = entity_id
	return true


## ¿La casilla está ocupada por alguien que no es `mover`?
func _blocked_for(cell: Vector2i, mover: String) -> bool:
	var occupant: String = _id_by_cell.get(cell, "")
	return not occupant.is_empty() and occupant != mover


## Regla de la esquina: un paso diagonal se rechaza solo si las dos ortogonales están ocupadas.
## Con origen y destino dentro del tablero, las dos ortogonales también lo están.
func _diagonal_allowed(from: Vector2i, to: Vector2i, mover: String) -> bool:
	var step: Vector2i = to - from
	if step.x == 0 or step.y == 0:
		return true
	return not (_blocked_for(Vector2i(from.x + step.x, from.y), mover) and _blocked_for(Vector2i(from.x, from.y + step.y), mover))


# ============================================
# COLOCACIÓN
# ============================================

## Coloca al combatiente en la casilla que le toca a su bando. Devuelve la casilla, o
## INVALID_CELL si no cabe (queda pendiente) o si ya estaba pendiente.
## Si ya tiene casilla, la devuelve sin tocar nada.
##
## Preferida: la casilla n de datos del bando (n = llamadas previas del bando); agotada la
## lista, la primera. Final: la preferida si está libre y en la zona; si no, la libre más
## cercana de la zona; si no, la libre más cercana del tablero. Empate de distancia: menor y,
## luego menor x. Determinista.
func place_next(entity_id: String, is_party: bool) -> Vector2i:
	if _cell_by_id.has(entity_id):
		return _cell_by_id[entity_id]
	if _pending.has(entity_id) or entity_id.is_empty():
		return INVALID_CELL
	var preferred: Vector2i = _next_preferred(is_party)
	var cell: Vector2i = _find_cell(preferred, is_party)
	if cell == INVALID_CELL:
		_pending.append(entity_id)
		_pending_preferred[entity_id] = preferred
		_pending_is_party[entity_id] = is_party
		return INVALID_CELL
	place(entity_id, cell)
	return cell


func pending_ids() -> Array[String]:
	return _pending.duplicate()


func is_pending(entity_id: String) -> bool:
	return _pending.has(entity_id)


## Reintenta los pendientes por orden de espera. Devuelve los que han entrado.
func retry_pending() -> Array[String]:
	var placed: Array[String] = []
	for entity_id in _pending.duplicate():
		var cell: Vector2i = _find_cell(_pending_preferred[entity_id], _pending_is_party[entity_id])
		if cell == INVALID_CELL:
			continue
		place(entity_id, cell)
		_forget_pending(entity_id)
		placed.append(entity_id)
	return placed


# ============================================
# INTERNO
# ============================================

func _next_preferred(is_party: bool) -> Vector2i:
	var cells: Array[Vector2i] = _party_cells if is_party else _enemy_cells
	var zone: Rect2i = _party_zone if is_party else _enemy_zone
	var index: int
	if is_party:
		index = _party_count
		_party_count += 1
	else:
		index = _enemy_count
		_enemy_count += 1
	if cells.is_empty():
		return zone.position
	return cells[index] if index < cells.size() else cells[0]


func _find_cell(preferred: Vector2i, is_party: bool) -> Vector2i:
	var zone: Rect2i = _party_zone if is_party else _enemy_zone
	if zone.has_point(preferred) and is_free(preferred):
		return preferred
	var in_zone: Vector2i = _nearest_free(preferred, zone)
	if in_zone != INVALID_CELL:
		return in_zone
	return _nearest_free(preferred, Rect2i(0, 0, _columns, _rows))


## Recorre por filas y columnas con `<` estricto: ante empate gana la menor y, luego, la menor x.
func _nearest_free(preferred: Vector2i, area: Rect2i) -> Vector2i:
	var clipped: Rect2i = area.intersection(Rect2i(0, 0, _columns, _rows))
	var best: Vector2i = INVALID_CELL
	var best_distance: int = 0
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			var cell := Vector2i(x, y)
			if _id_by_cell.has(cell):
				continue
			var d: int = distance(preferred, cell)
			if best == INVALID_CELL or d < best_distance:
				best = cell
				best_distance = d
	return best


func _forget_pending(entity_id: String) -> void:
	_pending.erase(entity_id)
	_pending_preferred.erase(entity_id)
	_pending_is_party.erase(entity_id)


static func _parse_cells(raw: Variant, board: Rect2i, out: Array[Vector2i]) -> bool:
	if not raw is Array:
		return false
	for entry in raw:
		if not entry is Array or entry.size() != 2:
			return false
		var cell := Vector2i(int(entry[0]), int(entry[1]))
		if not board.has_point(cell):
			return false
		out.append(cell)
	return true


## [x0, y0, x1, y1] inclusivo. Sin la clave (null) vale todo el tablero. Rect2i() = no válido.
static func _parse_zone(raw: Variant, board: Rect2i) -> Rect2i:
	if raw == null:
		return board
	if not raw is Array or raw.size() != 4:
		return Rect2i()
	var x0: int = int(raw[0])
	var y0: int = int(raw[1])
	var x1: int = int(raw[2])
	var y1: int = int(raw[3])
	if x1 < x0 or y1 < y0:
		return Rect2i()
	var zone := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
	return zone if board.encloses(zone) else Rect2i()
