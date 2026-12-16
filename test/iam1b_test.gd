extends Node
## Test M-1B (B1): movimiento del tablero, puro (sin autoloads ni escena de combate).
## Alcanzables, camino de coste mínimo, ocupación (viva o caída), regla de la esquina, bordes,
## determinismo, move() atómico y conversión de movement_points a entero.
## Ejecutar: abrir test/iam1b_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam1b
## Resultado en Output; sale con código 1 si hay fallos. No provoca advertencias a propósito.

const BoardState = preload("res://core/combat/combat_board_state.gd")
const CombatScript = preload("res://core/combat/combat_system.gd")
const STATE_PATH: String = "res://core/combat/combat_board_state.gd"
const FORMULAS_PATH: String = "res://data/formulas/derived_attributes.json"
const CREATION_PATH: String = "res://data/ui/character_creation.json"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-M1B TEST ===")
	_test_a_budget()
	_test_b_blocking()
	_test_c_corner()
	_test_d_edges()
	_test_e_determinism()
	_test_f_move()
	_test_g_conversion()
	_test_h_contracts()
	print("=== IA-M1B: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


## Tablero 18 × 10 vacío con `mover` en `at` y, si se pide, ocupantes en `others`.
func _board(mover_at: Vector2i, others: Array[Vector2i] = []) -> BoardState:
	var board: BoardState = BoardState.new()
	board.load_layout()
	board.place("mover", mover_at)
	for index in range(others.size()):
		board.place("o%d" % index, others[index])
	return board


func _cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value in values:
		cells.append(value)
	return cells


# ================================================================ pruebas

func _test_a_budget() -> void:
	print("-- A: presupuesto")
	var board: BoardState = _board(Vector2i(5, 5))
	_check(board.reachable("mover", 0).is_empty(), "presupuesto 0 → ningún alcanzable")
	_check(board.reachable("mover", -2).is_empty(), "presupuesto negativo → ningún alcanzable")
	_check(board.reachable("nadie", 3).is_empty(), "quien no está en el tablero no alcanza nada")
	_check(board.path_to("mover", Vector2i(6, 5), 0).is_empty(), "path_to con presupuesto 0 → vacío")

	var one: Dictionary = board.reachable("mover", 1)
	_check(one.size() == 8, "presupuesto 1 en tablero vacío: las 8 vecinas (%d)" % one.size())
	var two: Dictionary = board.reachable("mover", 2)
	_check(two.size() == 24, "presupuesto 2: el cuadrado de 5 × 5 menos la propia (%d)" % two.size())
	var exact: bool = true
	for cell in two:
		exact = exact and two[cell]["cost"] == BoardState.distance(Vector2i(5, 5), cell)
	_check(exact, "en tablero vacío el coste de cada casilla es su distancia Chebyshev")
	_check(not two.has(Vector2i(5, 5)), "la casilla propia no es alcanzable")
	_check(not two.has(Vector2i(8, 5)) and board.path_to("mover", Vector2i(8, 5), 2).is_empty(), "un destino de coste 3 no es alcanzable con 2")
	_check(board.path_to("mover", Vector2i(8, 5), 3).size() == 3, "…y sí con 3")
	_check(board.path_to("mover", Vector2i(5, 5), 5).is_empty(), "path_to a la propia casilla → vacío")


func _test_b_blocking() -> void:
	print("-- B: ocupación (viva o caída: el tablero no distingue) y rutas")
	var wall: Array[Vector2i] = []
	for y in range(3, 8):
		wall.append(Vector2i(6, y))
	var board: BoardState = _board(Vector2i(5, 5), wall)
	var reach: Dictionary = board.reachable("mover", 10)
	var none_occupied: bool = true
	for cell in wall:
		none_occupied = none_occupied and not reach.has(cell)
	_check(none_occupied, "una casilla ocupada no es alcanzable")
	var path: Array[Vector2i] = board.path_to("mover", Vector2i(7, 5), 10)
	_check(path.size() == 6 and reach[Vector2i(7, 5)]["cost"] == 6, "detrás del muro el camino rodea: coste 6, no 2 (%d)" % path.size())
	var clean: bool = path.back() == Vector2i(7, 5)
	var previous: Vector2i = Vector2i(5, 5)
	for cell in path:
		clean = clean and not wall.has(cell) and BoardState.distance(previous, cell) == 1
		previous = cell
	_check(clean, "el camino no cruza ninguna ocupada, avanza de casilla en casilla y acaba en el destino")
	_check(board.path_to("mover", Vector2i(7, 5), 5).is_empty(), "con 5 puntos ese destino ya no es alcanzable")

	var full: Array[Vector2i] = []
	for y in range(0, 10):
		full.append(Vector2i(6, y))
	var sealed: BoardState = _board(Vector2i(5, 5), full)
	_check(sealed.reachable("mover", 99).has(Vector2i(7, 5)) == false, "una columna entera ocupada cierra el paso aunque sobren puntos")

	# Todo camino de un tablero con obstáculos: longitud = coste y sin pisar ocupadas.
	var scattered: Array[Vector2i] = _cells([Vector2i(7, 4), Vector2i(7, 5), Vector2i(8, 6), Vector2i(6, 6), Vector2i(9, 3)])
	var mixed: BoardState = _board(Vector2i(5, 5), scattered)
	var all_ok: bool = true
	var mixed_reach: Dictionary = mixed.reachable("mover", 6)
	for cell in mixed_reach:
		var route: Array[Vector2i] = mixed.path_to("mover", cell, 6)
		all_ok = all_ok and route.size() == mixed_reach[cell]["cost"]
		for step in route:
			all_ok = all_ok and not scattered.has(step)
	_check(all_ok and mixed_reach.size() > 0, "longitud del camino = coste y nunca pisa una ocupada (%d casillas)" % mixed_reach.size())


func _test_c_corner() -> void:
	print("-- C: regla de la esquina")
	var both: BoardState = _board(Vector2i(5, 5), _cells([Vector2i(6, 5), Vector2i(5, 6)]))
	_check(not both.reachable("mover", 1).has(Vector2i(6, 6)), "diagonal con las DOS ortogonales ocupadas → rechazada")
	var around: Array[Vector2i] = both.path_to("mover", Vector2i(6, 6), 3)
	_check(around.size() == 3 and around.back() == Vector2i(6, 6), "…pero se llega rodeando: coste 3")
	var one: BoardState = _board(Vector2i(5, 5), _cells([Vector2i(6, 5)]))
	_check(one.reachable("mover", 1).has(Vector2i(6, 6)) and one.path_to("mover", Vector2i(6, 6), 1).size() == 1, "con una ortogonal libre → permitida, coste 1")


func _test_d_edges() -> void:
	print("-- D: bordes y esquinas del 18×10")
	var corner: BoardState = _board(Vector2i(0, 0))
	var near: Dictionary = corner.reachable("mover", 1)
	_check(near.size() == 3 and near.has(Vector2i(1, 0)) and near.has(Vector2i(0, 1)) and near.has(Vector2i(1, 1)), "esquina (0,0): 3 vecinas")
	_check(corner.reachable("mover", 2).size() == 8, "esquina (0,0) con 2 puntos: 8 casillas")
	var far: BoardState = _board(Vector2i(17, 9))
	_check(far.reachable("mover", 1).size() == 3, "esquina (17,9): 3 vecinas")
	var edge: BoardState = _board(Vector2i(0, 5))
	_check(edge.reachable("mover", 1).size() == 5, "borde izquierdo: 5 vecinas")
	var inside: bool = true
	for cell in far.reachable("mover", 30):
		inside = inside and far.is_inside(cell)
	_check(inside and far.reachable("mover", 30).size() == 179, "ninguna casilla fuera del tablero y llega a las 179 libres")
	var corner_blocked: BoardState = _board(Vector2i(0, 0), _cells([Vector2i(1, 0), Vector2i(0, 1)]))
	_check(corner_blocked.reachable("mover", 5).is_empty(), "esquina con las dos ortogonales ocupadas: la diagonal no basta y queda encerrado")


func _test_e_determinism() -> void:
	print("-- E: determinismo")
	var first: Array[Vector2i] = _board(Vector2i(5, 5), _cells([Vector2i(7, 6)])).path_to("mover", Vector2i(9, 8), 6)
	var second: Array[Vector2i] = _board(Vector2i(5, 5), _cells([Vector2i(7, 6)])).path_to("mover", Vector2i(9, 8), 6)
	_check(first == second and not first.is_empty(), "misma entrada → mismo camino en dos ejecuciones")
	var board: BoardState = _board(Vector2i(5, 5))
	_check(board.path_to("mover", Vector2i(7, 5), 2) == _cells([Vector2i(6, 4), Vector2i(7, 5)]), "desempate: orden de neighbors (NE antes que E y SE) → pasa por (6,4)")
	_check(board.path_to("mover", Vector2i(7, 7), 2) == _cells([Vector2i(6, 6), Vector2i(7, 7)]), "diagonal pura: pasa por (6,6)")
	var keys_a: Array = board.reachable("mover", 3).keys()
	var keys_b: Array = board.reachable("mover", 3).keys()
	_check(keys_a == keys_b, "el orden de descubrimiento de reachable() es estable")


func _test_f_move() -> void:
	print("-- F: move()")
	var board: BoardState = _board(Vector2i(5, 5), _cells([Vector2i(8, 8)]))
	var count: int = board.placed_ids().size()
	_check(board.move("mover", Vector2i(6, 5)), "move a una casilla libre → true")
	_check(board.cell_of("mover") == Vector2i(6, 5) and board.occupant_at(Vector2i(6, 5)) == "mover", "la ficha está en el destino en ambos mapas")
	_check(board.occupant_at(Vector2i(5, 5)) == "" and board.is_free(Vector2i(5, 5)), "el origen queda libre")
	_check(board.placed_ids().size() == count, "no se duplica ni se pierde ninguna ficha")

	var before_cell: Vector2i = board.cell_of("mover")
	_check(not board.move("mover", Vector2i(8, 8)), "destino ocupado → false")
	_check(not board.move("mover", Vector2i(18, 5)) and not board.move("mover", Vector2i(-1, 0)), "destino fuera → false")
	_check(not board.move("mover", before_cell), "destino = casilla propia → false")
	_check(not board.move("nadie", Vector2i(1, 1)), "entidad sin casilla → false")
	_check(board.cell_of("mover") == before_cell and board.occupant_at(before_cell) == "mover" and board.occupant_at(Vector2i(8, 8)) == "o0" and board.placed_ids().size() == count, "un move fallido no cambia nada")
	_check(board.cell_of("nadie") == BoardState.INVALID_CELL and board.is_free(Vector2i(1, 1)), "…tampoco crea fichas")

	var pending: BoardState = BoardState.new()
	pending.configure({"columns": 2, "rows": 2, "party_zone": [0, 0, 1, 1], "enemy_zone": [0, 0, 1, 1], "party_cells": [[0, 0]], "enemy_cells": [[1, 1]]})
	for index in range(5):
		pending.place_next("t%d" % index, true)
	_check(pending.is_pending("t4") and not pending.move("t4", Vector2i(0, 0)), "una entidad pendiente no se puede mover")


func _test_g_conversion() -> void:
	print("-- G: conversión de movement_points")
	var expected: Dictionary = {3: 2, 4: 2, 5: 2, 6: 2, 7: 2, 8: 2, 9: 3, 10: 3, 11: 3, 12: 3, 13: 3, 14: 3, 15: 4, 16: 4, 17: 4, 18: 4}
	var table_ok: bool = true
	var detail: String = ""
	for dex in expected:
		var raw: float = AttributeResolver.resolve_from_attributes({"dexterity": dex}, "movement_points")
		var points: int = CombatScript.movement_points_from_value(raw)
		if points != expected[dex]:
			table_ok = false
			detail += " DES %d→%d (raw %s)" % [dex, points, str(raw)]
	_check(table_ok, "DES 3-8 → 2, 9-14 → 3, 15-18 → 4 con la fórmula real%s" % detail)
	var halves: bool = true
	for dex in [3, 9, 15]:
		var raw: float = AttributeResolver.resolve_from_attributes({"dexterity": dex}, "movement_points")
		halves = halves and is_equal_approx(raw, 1.0 + dex / 6.0)
	_check(halves, "las mitades exactas (DES 3, 9 y 15) salen de la fórmula 1 + DES/6")
	_check(CombatScript.movement_points_from_value(1.4999999999999998) == 2, "R1: 1,4999…98 (coma flotante) redondea a 2, no a 1")
	_check(CombatScript.movement_points_from_value(2.4999999999999996) == 3 and CombatScript.movement_points_from_value(3.4999999999999996) == 4, "R1: ídem 2,4999…96 → 3 y 3,4999…96 → 4")
	_check(CombatScript.movement_points_from_value(2.4) == 2 and CombatScript.movement_points_from_value(2.6) == 3, "lejos de la mitad redondea al más próximo")
	_check(CombatScript.movement_points_from_value(-3.0) == 0 and CombatScript.movement_points_from_value(-0.4) == 0 and CombatScript.movement_points_from_value(0.0) == 0, "negativos y 0 → 0")
	_check(CombatScript.movement_points_from_value(0.49) == 0 and CombatScript.movement_points_from_value(0.5) == 1, "0,49 → 0 y 0,5 → 1")


func _test_h_contracts() -> void:
	print("-- H: contratos")
	var code: String = _code_of(STATE_PATH)
	_check(not code.contains("EventBus") and not code.contains("GameLoop") and not code.contains("Characters."), "el tablero sigue puro: sin autoloads")
	_check(code.contains("func reachable(") and code.contains("func path_to(") and code.contains("func move("), "expone reachable, path_to y move")
	var formulas: Variant = JSON.parse_string(_code_of(FORMULAS_PATH))
	var entry: Dictionary = formulas.get("movement_points", {}) if formulas is Dictionary else {}
	_check(entry.get("type", "") == "linear_combination" and is_equal_approx(float(entry.get("base_constant", 0.0)), 1.0), "movement_points: linear_combination con constante 1")
	var terms: Array = entry.get("terms", [])
	_check(terms.size() == 1 and terms[0].get("attribute", "") == "dexterity" and is_equal_approx(float(terms[0].get("coefficient", 0.0)), 1.0 / 6.0), "…y un único término: destreza × 1/6")
	var creation: Variant = JSON.parse_string(_code_of(CREATION_PATH))
	var hidden: Array = creation.get("hidden_derived", []) if creation is Dictionary else []
	_check(hidden.has("movement_points"), "movement_points está oculto en la creación de personaje")
	var preview_ids: Array[String] = AttributeResolver.list_derived_ids()
	_check(preview_ids.has("movement_points"), "AttributeResolver carga la fórmula sin más cambios")
	var combat_code: String = _code_of("res://core/combat/combat_system.gd")
	_check(combat_code.count("0.0001") == 1 and combat_code.contains("const MOVEMENT_ROUND_EPSILON"), "el épsilon se define en un único sitio (constante de Combat)")


func _code_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()
