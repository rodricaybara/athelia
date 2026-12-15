extends Node
## Test M-1A (T1+T2): modelo espacial del tablero, puro (sin autoloads ni escena de combate).
## Límites, ocupación, vecinos, distancia, colocación con zonas, pendientes, reinicio y contratos.
## Ejecutar: abrir test/iam1a_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam1a
## Resultado en Output; sale con código 1 si hay fallos. No provoca advertencias a propósito.

const BoardState = preload("res://core/combat/combat_board_state.gd")
const STATE_PATH: String = "res://core/combat/combat_board_state.gd"
const INVALID: Vector2i = Vector2i(-1, -1)

## Casillas de data/ui/combat_board.json antes de M-1A: la colocación debe reproducirlas.
const EXPECTED_PARTY: Array[Vector2i] = [Vector2i(4, 3), Vector2i(4, 5), Vector2i(3, 2), Vector2i(3, 5)]
const EXPECTED_ENEMY: Array[Vector2i] = [
	Vector2i(11, 4), Vector2i(11, 2), Vector2i(13, 4), Vector2i(13, 2), Vector2i(11, 5),
	Vector2i(11, 1), Vector2i(13, 5), Vector2i(13, 1), Vector2i(12, 3), Vector2i(12, 6),
	Vector2i(10, 3), Vector2i(10, 5), Vector2i(12, 1), Vector2i(10, 1),
]

## 6 × 3: zona de aliados columnas 0-1, de enemigos columnas 4-5, tierra de nadie en medio.
const SMALL: Dictionary = {
	"columns": 6, "rows": 3,
	"party_zone": [0, 0, 1, 2], "enemy_zone": [4, 0, 5, 2],
	"party_cells": [[0, 0]], "enemy_cells": [[5, 1]],
}
## 2 × 2: se llena con cuatro fichas.
const TINY: Dictionary = {
	"columns": 2, "rows": 2,
	"party_zone": [0, 0, 1, 1], "enemy_zone": [0, 0, 1, 1],
	"party_cells": [[0, 0]], "enemy_cells": [[1, 1]],
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-M1A TEST ===")
	_test_a_layout_file()
	_test_b_bounds()
	_test_c_occupancy()
	_test_d_neighbors()
	_test_e_distance()
	_test_f_real_layout_placement()
	_test_g_search_with_zones()
	_test_h_pending()
	_test_i_determinism_and_reset()
	_test_j_configure_errors()
	_test_k_contracts()
	print("=== IA-M1A: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _make(layout: Dictionary) -> BoardState:
	var state := BoardState.new()
	if not state.configure(layout):
		_check(false, "el diseño de prueba se configura")
	return state


## Los dos mapas internos coinciden: cada ficha ocupa su casilla y no hay casillas de más.
func _coherent(state: BoardState) -> bool:
	var ids: Array[String] = state.placed_ids()
	for entity_id in ids:
		if state.occupant_at(state.cell_of(entity_id)) != entity_id:
			return false
	var occupied: int = 0
	for y in range(state.size().y):
		for x in range(state.size().x):
			if state.occupant_at(Vector2i(x, y)) != "":
				occupied += 1
	return occupied == ids.size()


# ================================================================ A — T1: fichero de datos

func _test_a_layout_file() -> void:
	print("-- A: board_layout.json")
	var state := BoardState.new()
	_check(state.load_layout(), "se lee y valida data/combat/board_layout.json")
	_check(state.size() == Vector2i(18, 10), "tablero 18 × 10")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BoardState.LAYOUT_PATH))
	var data: Dictionary = parsed if parsed is Dictionary else {}
	_check(not data.has("cell_size"), "cell_size sigue solo en el JSON de UI")
	var party_zone: Array = data.get("party_zone", [])
	var enemy_zone: Array = data.get("enemy_zone", [])
	var party_rect := Rect2i(int(party_zone[0]), int(party_zone[1]), int(party_zone[2]) - int(party_zone[0]) + 1, int(party_zone[3]) - int(party_zone[1]) + 1)
	var enemy_rect := Rect2i(int(enemy_zone[0]), int(enemy_zone[1]), int(enemy_zone[2]) - int(enemy_zone[0]) + 1, int(enemy_zone[3]) - int(enemy_zone[1]) + 1)
	var party_ok: bool = (data.get("party_cells", []) as Array).size() == EXPECTED_PARTY.size()
	var enemy_ok: bool = (data.get("enemy_cells", []) as Array).size() == EXPECTED_ENEMY.size()
	for index in range(EXPECTED_PARTY.size()):
		var entry: Array = data["party_cells"][index]
		party_ok = party_ok and Vector2i(int(entry[0]), int(entry[1])) == EXPECTED_PARTY[index] and party_rect.has_point(EXPECTED_PARTY[index])
	for index in range(EXPECTED_ENEMY.size()):
		var entry: Array = data["enemy_cells"][index]
		enemy_ok = enemy_ok and Vector2i(int(entry[0]), int(entry[1])) == EXPECTED_ENEMY[index] and enemy_rect.has_point(EXPECTED_ENEMY[index])
	_check(party_ok, "casillas de aliados idénticas a las de antes y dentro de su zona")
	_check(enemy_ok, "casillas de enemigos idénticas a las de antes y dentro de su zona")
	_check(not party_rect.intersects(enemy_rect), "las zonas no se solapan")


# ================================================================ B — límites

func _test_b_bounds() -> void:
	print("-- B: límites")
	var state: BoardState = _make(SMALL)
	_check(state.size() == Vector2i(6, 3), "size()")
	_check(state.is_inside(Vector2i(0, 0)) and state.is_inside(Vector2i(5, 2)), "las esquinas están dentro")
	_check(not state.is_inside(Vector2i(-1, 0)) and not state.is_inside(Vector2i(0, -1)), "negativas fuera")
	_check(not state.is_inside(Vector2i(6, 0)) and not state.is_inside(Vector2i(0, 3)), "pasadas del borde fuera")
	_check(not state.is_inside(BoardState.INVALID_CELL), "INVALID_CELL está fuera")
	_check(BoardState.INVALID_CELL == INVALID, "INVALID_CELL = (-1, -1)")


# ================================================================ C — ocupación

func _test_c_occupancy() -> void:
	print("-- C: ocupación")
	var state: BoardState = _make(SMALL)
	var cell := Vector2i(2, 1)
	_check(state.cell_of("a") == INVALID and not state.has("a"), "sin casilla: INVALID_CELL")
	_check(state.place("a", cell), "place en casilla libre")
	_check(state.cell_of("a") == cell and state.has("a") and state.occupant_at(cell) == "a", "cell_of, has y occupant_at")
	_check(not state.is_free(cell) and state.is_free(Vector2i(3, 1)), "is_free según ocupación")
	_check(not state.is_free(Vector2i(9, 9)), "is_free: fuera del tablero no es libre")
	_check(not state.place("b", cell) and not state.has("b"), "casilla ocupada: falla sin cambios")
	_check(not state.place("a", Vector2i(3, 1)) and state.cell_of("a") == cell, "id con casilla: falla sin cambios")
	_check(not state.place("c", Vector2i(6, 0)) and not state.has("c"), "fuera del tablero: falla")
	_check(not state.place("", Vector2i(0, 0)), "id vacío: falla")
	_check(state.occupant_at(Vector2i(9, 9)) == "" and state.occupant_at(Vector2i(0, 0)) == "", "occupant_at vacío")
	_check(_coherent(state), "mapas coherentes tras colocar")
	_check(state.remove("a") and state.is_free(cell) and not state.has("a"), "remove libera la casilla")
	_check(not state.remove("a") and not state.remove("nadie"), "remove de quien no está: no hace nada")
	_check(_coherent(state), "mapas coherentes tras quitar")


# ================================================================ D — vecinos

func _test_d_neighbors() -> void:
	print("-- D: vecinos")
	var state: BoardState = _make(SMALL)
	_check(state.neighbors(Vector2i(0, 0)).size() == 3 and state.neighbors(Vector2i(5, 2)).size() == 3, "esquina: 3")
	_check(state.neighbors(Vector2i(2, 0)).size() == 5 and state.neighbors(Vector2i(0, 1)).size() == 5, "borde: 5")
	_check(state.neighbors(Vector2i(2, 1)).size() == 8, "interior: 8")
	var expected: Array[Vector2i] = [
		Vector2i(2, 0), Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2),
		Vector2i(2, 2), Vector2i(1, 2), Vector2i(1, 1), Vector2i(1, 0),
	]
	_check(state.neighbors(Vector2i(2, 1)) == expected, "orden N, NE, E, SE, S, SO, O, NO")
	var corner: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	_check(state.neighbors(Vector2i(0, 0)) == corner, "esquina: solo los de dentro, en orden")
	state.place("x", Vector2i(3, 1))
	_check(state.neighbors(Vector2i(2, 1)).size() == 8, "no mira la ocupación")
	_check(state.neighbors(Vector2i(9, 9)).is_empty(), "desde fuera del tablero: vacío")


# ================================================================ E — distancia

func _test_e_distance() -> void:
	print("-- E: distancia")
	_check(BoardState.distance(Vector2i(3, 3), Vector2i(6, 5)) == 3, "(3,3)→(6,5) = 3")
	_check(BoardState.distance(Vector2i(6, 5), Vector2i(3, 3)) == 3, "simétrica")
	_check(BoardState.distance(Vector2i(2, 2), Vector2i(2, 2)) == 0, "consigo misma = 0")
	_check(BoardState.distance(Vector2i(0, 0), Vector2i(4, 4)) == BoardState.distance(Vector2i(0, 0), Vector2i(4, 0)), "diagonal = recto")
	_check(BoardState.distance(Vector2i(1, 7), Vector2i(2, 2)) == 5, "domina el eje mayor")


# ================================================================ F — colocación con el diseño real

func _test_f_real_layout_placement() -> void:
	print("-- F: colocación con el diseño real")
	var state := BoardState.new()
	state.load_layout()
	var party_ok: bool = true
	for index in range(EXPECTED_PARTY.size()):
		party_ok = party_ok and state.place_next("p%d" % index, true) == EXPECTED_PARTY[index]
	var enemy_ok: bool = true
	for index in range(EXPECTED_ENEMY.size()):
		enemy_ok = enemy_ok and state.place_next("e%d" % index, false) == EXPECTED_ENEMY[index]
	_check(party_ok, "4 aliados: las mismas casillas que hoy, en orden")
	_check(enemy_ok, "14 enemigos: las mismas casillas que hoy, en orden")
	_check(state.place_next("e14", false) == Vector2i(11, 3), "enemigo 15: la libre más cercana a la primera, dentro de la zona")
	_check(state.place_next("e15", false) == Vector2i(10, 4) and state.place_next("e16", false) == Vector2i(12, 4), "enemigos 16 y 17 siguen el mismo criterio")
	_check(state.pending_ids().is_empty() and _coherent(state), "sin pendientes y mapas coherentes")
	var again := BoardState.new()
	again.load_layout()
	again.place_next("a", true)
	_check(again.place_next("a", true) == EXPECTED_PARTY[0], "ya colocado: devuelve su casilla")
	_check(again.place_next("b", true) == EXPECTED_PARTY[1], "y no consume una casilla de datos")


# ================================================================ G — búsqueda con zonas

func _test_g_search_with_zones() -> void:
	print("-- G: búsqueda con zonas")
	var state: BoardState = _make(SMALL)
	var party: Array[Vector2i] = []
	for index in range(8):
		party.append(state.place_next("p%d" % index, true))
	var expected_party: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 0), Vector2i(2, 1),
	]
	_check(party == expected_party, "aliados: la zona primero (desempate y, luego x) %s" % str(party))
	_check(party.slice(6).all(func(cell: Vector2i) -> bool: return cell.x == 2), "zona llena: desborda al resto del tablero, cerca de la preferida")
	var enemy: Array[Vector2i] = []
	for index in range(8):
		enemy.append(state.place_next("e%d" % index, false))
	var expected_enemy: Array[Vector2i] = [
		Vector2i(5, 1), Vector2i(4, 0), Vector2i(5, 0), Vector2i(4, 1),
		Vector2i(4, 2), Vector2i(5, 2), Vector2i(3, 0), Vector2i(3, 1),
	]
	_check(enemy == expected_enemy, "enemigos: igual criterio con su zona %s" % str(enemy))
	_check(state.pending_ids().is_empty() and _coherent(state), "sin pendientes y mapas coherentes")
	# Una casilla preferida libre pero fuera de la zona no se respeta.
	var outside: BoardState = _make({
		"columns": 6, "rows": 3, "party_zone": [0, 0, 1, 2], "enemy_zone": [4, 0, 5, 2],
		"party_cells": [[3, 1]], "enemy_cells": [[5, 1]],
	})
	var landed: Vector2i = outside.place_next("p", true)
	_check(landed == Vector2i(1, 0), "preferida fuera de su zona: la libre más cercana de la zona %s" % str(landed))


# ================================================================ H — pendientes

func _test_h_pending() -> void:
	print("-- H: pendientes")
	var state: BoardState = _make(TINY)
	var first: Array[Vector2i] = [
		state.place_next("a1", true), state.place_next("a2", true),
		state.place_next("e1", false), state.place_next("e2", false),
	]
	var expected: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	_check(first == expected, "el tablero se llena %s" % str(first))
	_check(state.place_next("e3", false) == INVALID, "tablero lleno: INVALID_CELL")
	_check(state.is_pending("e3") and state.pending_ids() == ["e3"] and not state.has("e3"), "queda pendiente, no colocado")
	_check(state.place_next("e3", false) == INVALID and state.pending_ids().size() == 1, "repetir no duplica la espera")
	_check(state.retry_pending().is_empty() and state.is_pending("e3"), "sin casilla libre sigue pendiente")
	state.remove("a2")
	var entered: Array[String] = state.retry_pending()
	_check(entered == ["e3"] and state.cell_of("e3") == Vector2i(1, 0), "al liberarse una casilla entra el pendiente")
	_check(state.pending_ids().is_empty() and _coherent(state), "ya no hay pendientes y mapas coherentes")
	state.place_next("e4", false)
	_check(state.is_pending("e4"), "otro pendiente")
	state.remove("e4")
	_check(not state.is_pending("e4") and state.pending_ids().is_empty(), "remove también saca de la espera")
	state.place_next("e5", false)
	state.place_next("e6", true)
	state.remove("e1")
	state.remove("a1")
	_check(state.retry_pending() == ["e5", "e6"], "los pendientes entran por orden de espera")


# ================================================================ I — determinismo y reinicio

func _test_i_determinism_and_reset() -> void:
	print("-- I: determinismo y reinicio")
	var run_a: Array[Vector2i] = _run_sequence(_make(SMALL))
	var run_b: Array[Vector2i] = _run_sequence(_make(SMALL))
	_check(run_a == run_b and run_a.size() == 12, "la misma secuencia da las mismas casillas")
	var state: BoardState = _make(TINY)
	for index in range(5):
		state.place_next("x%d" % index, index % 2 == 0)
	_check(not state.pending_ids().is_empty(), "preparado: hay ocupación y un pendiente")
	state.reset()
	_check(state.placed_ids().is_empty() and state.pending_ids().is_empty(), "reset vacía ocupación y pendientes")
	_check(state.size() == Vector2i(2, 2) and state.is_free(Vector2i(0, 0)), "reset conserva el diseño")
	_check(state.place_next("n", true) == Vector2i(0, 0), "reset reinicia los contadores del bando")


func _run_sequence(state: BoardState) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for index in range(6):
		cells.append(state.place_next("p%d" % index, true))
		cells.append(state.place_next("e%d" % index, false))
	return cells


# ================================================================ J — datos no válidos

func _test_j_configure_errors() -> void:
	print("-- J: datos no válidos")
	var state: BoardState = _make(SMALL)
	state.place("a", Vector2i(0, 0))
	_check(not state.configure({"columns": 0, "rows": 3}), "columnas 0: rechazado")
	_check(not state.configure({"columns": 4, "rows": 4, "party_cells": [[9, 9]]}), "casilla fuera del tablero: rechazado")
	_check(not state.configure({"columns": 4, "rows": 4, "party_cells": [[1]]}), "casilla mal formada: rechazado")
	_check(not state.configure({"columns": 4, "rows": 4, "party_zone": [3, 0, 1, 2]}), "zona al revés: rechazada")
	_check(not state.configure({"columns": 4, "rows": 4, "enemy_zone": [0, 0, 9, 2]}), "zona fuera del tablero: rechazada")
	_check(not state.configure({"columns": 4, "rows": 4, "enemy_zone": [0, 0]}), "zona mal formada: rechazada")
	_check(state.size() == Vector2i(6, 3) and state.has("a"), "un rechazo no cambia nada")
	var sparse := BoardState.new()
	_check(sparse.configure({"columns": 3, "rows": 2}), "sin zonas ni casillas: válido")
	_check(sparse.place_next("p", true) == Vector2i(0, 0), "sin casillas de datos: empieza en la esquina de su zona")
	_check(not BoardState.new().load_layout("res://data/combat/no_existe.json"), "fichero inexistente: false")


# ================================================================ K — contratos

func _test_k_contracts() -> void:
	print("-- K: contratos")
	var code: String = ""
	for line in FileAccess.get_file_as_string(STATE_PATH).split("\n"):
		code += line.split("#")[0] + "\n"
	var autoload_use: RegEx = RegEx.create_from_string("\\b(EventBus|Combat|Resources|Party|GameLoop|Skills|Characters|Equipment|Inventory)\\b\\s*\\.")
	_check(autoload_use.search(code) == null, "el módulo no usa autoloads")
	_check(RegEx.create_from_string("\\bColor\\(").search(code) == null, "sin Color( sueltos")
	_check(not code.contains("await ") and not code.contains("signal "), "sin await ni señales")
	_check(BoardState.new() is RefCounted, "es RefCounted, no un nodo")
