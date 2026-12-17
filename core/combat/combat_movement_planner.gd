class_name CombatMovementPlanner
extends RefCounted

## CombatMovementPlanner — Decide a qué casilla se mueve un actor de IA antes de actuar (M-2A)
##
## Puro y determinista: recibe el tablero y los datos, no accede a autoloads, no usa RNG, no
## emite eventos y no cambia nada (tampoco el tablero recibido). No elige acción ni objetivo de
## ataque: eso lo decide después el evaluador, con un snapshot nuevo.
##
## Reglas (docs/movimiento_m2_spec.md §4.3):
##   1. Con algún oponente ya a distancia <= max(ranges), no se mueve.
##   2. Si no, va hacia `target_override` o hacia el oponente más cercano (empate: menor id), a
##      la casilla de menos coste que lo deja a alcance; si ninguna llega, a la que más acorta
##      la distancia. Si ninguna la acorta, no se mueve ni prueba con otro objetivo (v1).

const REASON_IN_RANGE: String = "in_range"
const REASON_APPROACH: String = "approach"
const REASON_NO_RANGES: String = "no_ranges"
const REASON_NO_TARGET: String = "no_target"
const REASON_NO_BUDGET: String = "no_budget"
const REASON_NO_PATH: String = "no_path"


## {moves: bool, destination: Vector2i, target_id: String, cost: int, reason: String}.
## `ranges` son alcances en casillas (enteros). Sin movimiento, destination = INVALID_CELL y cost = 0.
static func plan(board: CombatBoardState, actor_id: String, budget: int,
		opponent_ids: Array, ranges: Array, target_override: String = "") -> Dictionary:
	if ranges.is_empty():
		return _stay(REASON_NO_RANGES)

	var opponents: Array[String] = []
	for raw: Variant in opponent_ids:
		var opponent_id: String = String(raw)
		if opponent_id != actor_id and board.has(opponent_id) and not opponents.has(opponent_id):
			opponents.append(opponent_id)
	if opponents.is_empty():
		return _stay(REASON_NO_TARGET)
	if not board.has(actor_id):
		return _stay(REASON_NO_PATH)
	opponents.sort()

	var origin: Vector2i = board.cell_of(actor_id)
	var nearest: String = ""
	var nearest_distance: int = 0
	for opponent_id in opponents:   # en orden de id y con `<` estricto: el empate es del menor id
		var d: int = CombatBoardState.distance(origin, board.cell_of(opponent_id))
		if nearest.is_empty() or d < nearest_distance:
			nearest = opponent_id
			nearest_distance = d

	var max_range: int = int(ranges[0])
	for value: Variant in ranges:
		max_range = maxi(max_range, int(value))
	if nearest_distance <= max_range:
		return _stay(REASON_IN_RANGE, nearest)

	var target: String = target_override if opponents.has(target_override) else nearest
	var goal: Vector2i = board.cell_of(target)
	var current_distance: int = CombatBoardState.distance(origin, goal)
	if current_distance <= max_range:
		return _stay(REASON_IN_RANGE, target)
	if budget <= 0:
		return _stay(REASON_NO_BUDGET, target)

	var reach: Dictionary = board.reachable(actor_id, budget)   # no incluye la casilla propia
	var best_in: Vector2i = CombatBoardState.INVALID_CELL
	var key_in: Array[int] = []
	var best_near: Vector2i = CombatBoardState.INVALID_CELL
	var key_near: Array[int] = []
	for cell: Vector2i in reach:
		var cost: int = int(reach[cell]["cost"])
		var d: int = CombatBoardState.distance(cell, goal)
		if d <= max_range:
			var key: Array[int] = [cost, d, cell.y, cell.x]
			if key_in.is_empty() or _less(key, key_in):
				key_in = key
				best_in = cell
		elif d < current_distance:
			var key: Array[int] = [d, cost, cell.y, cell.x]
			if key_near.is_empty() or _less(key, key_near):
				key_near = key
				best_near = cell

	var destination: Vector2i = best_in if best_in != CombatBoardState.INVALID_CELL else best_near
	if destination == CombatBoardState.INVALID_CELL:
		return _stay(REASON_NO_PATH, target)
	return {
		"moves": true, "destination": destination, "target_id": target,
		"cost": int(reach[destination]["cost"]), "reason": REASON_APPROACH,
	}


static func _less(a: Array[int], b: Array[int]) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


static func _stay(reason: String, target_id: String = "") -> Dictionary:
	return {
		"moves": false, "destination": CombatBoardState.INVALID_CELL, "target_id": target_id,
		"cost": 0, "reason": reason,
	}
