extends Node
## Test M-1B (B1): el movimiento del protagonista dentro de CombatSystem, con combates reales
## sin interfaz ni IA — presupuesto por turno, request_move y sus motivos de rechazo, señal
## combatant_moved, consumible como acción libre y vaciado al acabar.
## Ejecutar: abrir test/iam1b_combat_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam1b*
## SceneOrchestrator se desconecta mientras dura la prueba. Resultado en Output; sale con código
## 1 si hay fallos. Para probar NO_CELL y UNREACHABLE se toca el tablero privado de Combat
## (get("_board")): es el único modo de fabricar esas situaciones sin cambiar los datos.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam1b_e1"
const E2: String = "iam1b_e2"
const A1: String = "iam1b_a1"
const A2: String = "iam1b_a2"
const POTION: String = "stamina_potion_small"
const ATTACK: String = "skill.attack.light"
const FRAME_LIMIT: int = 600
const INVALID: Vector2i = Vector2i(-1, -1)
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT

var _passed: int = 0
var _failed: int = 0
var _moves: Array[Dictionary] = []
var _controller: Node = null
## Veces que la fase pasó a PLAYER_ACTION_RESOLVE (la ida y vuelta de una acción fallida es síncrona).
var _resolve_seen: int = 0


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	var on_ended := Callable(SceneOrchestrator, "_on_combat_ended")
	var state_was_connected: bool = EventBus.game_state_changed.is_connected(on_state)
	var ended_was_connected: bool = EventBus.combat_ended.is_connected(on_ended)
	if state_was_connected:
		EventBus.game_state_changed.disconnect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.disconnect(on_ended)
	GameLoop.presentation_time_scale = 0.0
	CombatTelemetry.enabled = false
	EventBus.combatant_moved.connect(_on_moved)
	EventBus.turn_phase_changed.connect(_on_phase)

	print("=== IA-M1B (combate) TEST ===")
	# M-2C A2 — esta escena prueba el movimiento, no el alcance: el alcance exigido se apaga solo aquí.
	var saved_roles: Array[String] = Combat.range_enforced_roles.duplicate()
	var no_roles: Array[String] = []
	Combat.range_enforced_roles = no_roles
	_register(PLAYER, PLAYER_DEFINITION)
	Characters.set_base_attribute(PLAYER, "dexterity", 12.0)   # 1 + 12/6 = 3 puntos
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	Party.join_party(A1, ALLY_DEFINITION)
	Party.join_party(A2, ALLY_DEFINITION)
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)

	_test_a_before()
	await _test_b_budget()
	await _test_c_moves()
	await _test_d_rejections()
	await _test_e_free_actions()
	await _test_f_failed_action()
	await _test_g_main_action()
	await _test_h_new_turn()
	await _test_i_end()
	_test_j_contracts()

	await _reset()
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.turn_phase_changed.disconnect(_on_phase)
	_controller.queue_free()
	Party.leave_party(A1)
	Party.leave_party(A2)
	for entity_id in [PLAYER, E1, E2]:
		EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	Combat.range_enforced_roles = saved_roles
	print("=== IA-M1B (combate): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_phase(new_phase: int) -> void:
	if new_phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE:
		_resolve_seen += 1


func _on_moved(entity_id: String, from: Vector2i, to: Vector2i, path: Array[Vector2i], cost: int, remaining: int) -> void:
	_moves.append({
		"id": entity_id, "from": from, "to": to, "path": path, "cost": cost, "remaining": remaining,
		"cell_then": Combat.get_cell(entity_id), "left_then": Combat.get_movement_left(entity_id),
		"occupant_from_then": Combat.get_occupant(from),
	})


# ================================================================ pruebas

func _test_a_before() -> void:
	print("-- A: sin combate")
	_check(Combat.get_movement_left(PLAYER) == 0, "fuera de combate no hay presupuesto")
	_check(Combat.get_reachable_cells(PLAYER).is_empty(), "ni casillas alcanzables")
	var result: Dictionary = Combat.request_move(PLAYER, Vector2i(5, 3))
	_check(not result["ok"] and result["reason"] == "WRONG_PHASE", "request_move fuera de combate → WRONG_PHASE")
	_check(Combat.get_movement_points(PLAYER) == 3, "DES 12 → 3 puntos")
	_check(Combat.get_movement_points("iam1b_nadie") == 0, "una entidad no registrada tiene 0 y no da error")


func _test_b_budget() -> void:
	print("-- B: presupuesto al empezar el turno")
	await _start([E1, E2])
	_check(GameLoop.get_current_phase() == SELECT, "el jugador puede elegir acción")
	_check(Combat.get_movement_left(PLAYER) == 3, "el presupuesto del protagonista es 3")
	var others_zero: bool = true
	for entity_id in [A1, A2, E1, E2]:
		others_zero = others_zero and Combat.get_movement_left(entity_id) == 0
	_check(others_zero, "compañeros y enemigos no tienen presupuesto activo")
	_check(Combat.get_movement_points(A1) == 3 and Combat.get_movement_points(E1) == 3, "pero su movement_points se resuelve (Mira 3, guerrero 3)")
	var reachable: Array[Vector2i] = Combat.get_reachable_cells(PLAYER)
	var ok: bool = not reachable.is_empty() and not reachable.has(Combat.get_cell(PLAYER))
	for cell in reachable:
		ok = ok and Combat.get_occupant(cell) == "" and CombatBoardState.distance(cell, Combat.get_cell(PLAYER)) <= 3
	_check(ok, "get_reachable_cells: libres, a ≤ 3 casillas y sin la propia (%d)" % reachable.size())
	_check(Combat.get_reachable_cells(A1).is_empty(), "un compañero no tiene casillas alcanzables")


func _test_c_moves() -> void:
	print("-- C: mover")
	_moves.clear()
	var origin: Vector2i = Combat.get_cell(PLAYER)
	_check(origin == Vector2i(4, 3), "el protagonista empieza en (4,3)")
	var first: Dictionary = Combat.request_move(PLAYER, Vector2i(5, 3))
	_check(first["ok"] and first["cost"] == 1 and first["remaining"] == 2 and first["path"] == [Vector2i(5, 3)], "primer movimiento: ok, coste 1, quedan 2")
	_check(Combat.get_cell(PLAYER) == Vector2i(5, 3) and Combat.get_occupant(Vector2i(5, 3)) == PLAYER, "Combat.get_cell y get_occupant ya reflejan el destino")
	_check(Combat.get_occupant(origin) == "" and Combat.get_movement_left(PLAYER) == 2, "el origen queda libre y el presupuesto baja")
	var second: Dictionary = Combat.request_move(PLAYER, Vector2i(7, 3))
	_check(second["ok"] and second["cost"] == 2 and second["remaining"] == 0 and second["path"].size() == 2, "segundo movimiento: coste 2, quedan 0")
	_check(Combat.get_movement_left(PLAYER) == 0 and Combat.get_cell(PLAYER) == Vector2i(7, 3), "dos movimientos descuentan la suma (3 de 3)")
	_check(Combat.get_reachable_cells(PLAYER).is_empty(), "sin puntos no hay alcanzables")
	var third: Dictionary = Combat.request_move(PLAYER, Vector2i(8, 3))
	_check(not third["ok"] and third["reason"] == "NO_BUDGET" and third["cost"] == 0 and third["remaining"] == 0, "con 0 puntos y camino libre → NO_BUDGET")
	_check(Combat.get_cell(PLAYER) == Vector2i(7, 3), "el rechazo no mueve")

	_check(_moves.size() == 2, "combatant_moved se emite una vez por movimiento válido (%d)" % _moves.size())
	if _moves.size() == 2:
		var a: Dictionary = _moves[0]
		_check(a["id"] == PLAYER and a["from"] == origin and a["to"] == Vector2i(5, 3) and a["path"] == [Vector2i(5, 3)] and a["cost"] == 1 and a["remaining"] == 2, "primera señal: entidad, origen, destino, camino, coste y restante")
		var b: Dictionary = _moves[1]
		_check(b["from"] == Vector2i(5, 3) and b["to"] == Vector2i(7, 3) and b["path"].size() == 2 and b["path"].back() == Vector2i(7, 3) and b["cost"] == 2 and b["remaining"] == 0, "segunda señal coherente")
		_check(a["cell_then"] == a["to"] and a["left_then"] == a["remaining"] and a["occupant_from_then"] == "", "al recibirla, get_cell, get_movement_left y el origen libre ya están actualizados")
		_check(b["cell_then"] == b["to"] and b["left_then"] == 0, "…también en la segunda")


func _test_d_rejections() -> void:
	print("-- D: motivos de rechazo")
	await _start([E1, E2])
	_moves.clear()
	var board: CombatBoardState = Combat.get("_board")
	var here: Vector2i = Combat.get_cell(PLAYER)
	# Estas dos comprobaciones apagan el interruptor ellas mismas: no dependen de movement_rules.json.
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
	var no_roles: Array[String] = []
	Combat.ai_movement_roles = no_roles
	var r: Dictionary = Combat.request_move(A1, Vector2i(5, 3))
	_check(not r["ok"] and r["reason"] == "NOT_ENABLED", "otro actor (compañero) con el movimiento de IA apagado → NOT_ENABLED")
	r = Combat.request_move(E1, Vector2i(10, 3))
	_check(not r["ok"] and r["reason"] == "NOT_ENABLED", "un enemigo con el movimiento de IA apagado → NOT_ENABLED")
	Combat.ai_movement_roles = saved_movement
	r = Combat.request_move(PLAYER, Vector2i(18, 3))
	_check(not r["ok"] and r["reason"] == "OUT_OF_BOARD", "columna fuera del tablero → OUT_OF_BOARD")
	r = Combat.request_move(PLAYER, Vector2i(3, -1))
	_check(not r["ok"] and r["reason"] == "OUT_OF_BOARD", "fila negativa → OUT_OF_BOARD")
	r = Combat.request_move(PLAYER, Combat.get_cell(A1))
	_check(not r["ok"] and r["reason"] == "OCCUPIED", "casilla de un aliado → OCCUPIED")
	r = Combat.request_move(PLAYER, Combat.get_cell(E1))
	_check(not r["ok"] and r["reason"] == "OCCUPIED", "casilla de un enemigo → OCCUPIED")
	r = Combat.request_move(PLAYER, here)
	_check(not r["ok"] and r["reason"] == "UNREACHABLE", "la casilla propia → UNREACHABLE")

	# Una casilla libre rodeada de ocupadas: hay sitio pero ningún camino, aunque sobren puntos.
	var target: Vector2i = Vector2i(8, 8)
	var walls: Array[String] = []
	for neighbor in board.neighbors(target):
		var wall_id: String = "iam1b_wall_%d_%d" % [neighbor.x, neighbor.y]
		board.place(wall_id, neighbor)
		walls.append(wall_id)
	r = Combat.request_move(PLAYER, target)
	_check(not r["ok"] and r["reason"] == "UNREACHABLE", "destino libre pero rodeado → UNREACHABLE (no NO_BUDGET)")
	for wall_id in walls:
		board.remove(wall_id)

	# Sin casilla (entidad pendiente por tablero lleno): se quita al protagonista del tablero.
	board.remove(PLAYER)
	r = Combat.request_move(PLAYER, Vector2i(5, 3))
	_check(not r["ok"] and r["reason"] == "NO_CELL", "protagonista sin casilla → NO_CELL")
	board.place(PLAYER, here)

	_check(Combat.get_cell(PLAYER) == here and Combat.get_movement_left(PLAYER) == 3 and _moves.is_empty(), "ningún rechazo mueve, gasta puntos ni emite señal")
	_check(r["path"] == [] and r["cost"] == 0 and r["remaining"] == 3, "el rechazo devuelve camino vacío, coste 0 y los puntos que quedan")


func _test_e_free_actions() -> void:
	print("-- E: consumible y movimiento, acciones libres en cualquier orden")
	await _start([E1, E2])
	Inventory.add_item(PLAYER, POTION, 3)
	_check(_controller.input_enabled and _controller.can_use_item(), "el controlador permite el consumible al empezar el turno")
	var r1: Dictionary = Combat.request_move(PLAYER, Vector2i(5, 3))
	_check(r1["ok"], "mover antes del consumible")
	_check(_controller.can_use_item(), "mover no gasta el consumible")
	var used_first: bool = _controller.request_item(POTION)
	_check(used_first, "el consumible funciona después de mover")
	_check(GameLoop.get_current_phase() == SELECT, "y no cambia de fase")
	var r2: Dictionary = Combat.request_move(PLAYER, Vector2i(6, 3))
	_check(r2["ok"] and r2["remaining"] == 1, "mover después del consumible funciona (quedan 1)")
	_check(not _controller.request_item(POTION), "el segundo consumible del turno se sigue rechazando")
	_check(Combat.request_move(PLAYER, Vector2i(7, 3))["ok"] and Combat.get_movement_left(PLAYER) == 0, "y el movimiento sigue disponible hasta gastar los puntos")


func _test_f_failed_action() -> void:
	print("-- F: una acción fallida no repone ni pierde presupuesto")
	await _start([E1, E2])
	Resources.set_resource(PLAYER, "stamina", 0.0)   # el ataque no se puede pagar → falla y devuelve a SELECT
	_check(Combat.request_move(PLAYER, Vector2i(5, 3))["ok"], "se mueve 1 casilla (quedan 2)")
	var cell: Vector2i = Combat.get_cell(PLAYER)
	var resolves_before: int = _resolve_seen
	var reasons: Array[String] = []
	var on_fail := func(_actor: String, reason: String, _request_id: int) -> void:
		reasons.append(reason)
	EventBus.combat_action_failed.connect(on_fail)
	EventBus.combat_action_requested.emit({"actor": PLAYER, "skill_id": ATTACK, "target": E1, "request_id": Combat.next_request_id()})
	var went_out: bool = _resolve_seen == resolves_before + 1
	var back: bool = await _wait_phase(SELECT)
	_check(went_out and back, "la acción pasó a RESOLVE y, al fallar, volvió a PLAYER_ACTION_SELECT")
	EventBus.combat_action_failed.disconnect(on_fail)
	_check(reasons == ["INSUFFICIENT_RESOURCES"], "y falló por falta de stamina (INSUFFICIENT_RESOURCES) %s" % str(reasons))
	_check(Combat.get_movement_left(PLAYER) == 2 and Combat.get_cell(PLAYER) == cell, "conserva presupuesto (2) y posición")
	_check(Combat.request_move(PLAYER, Vector2i(7, 3))["ok"] and Combat.get_movement_left(PLAYER) == 0, "y puede seguir moviendo con lo que le quedaba")


func _test_g_main_action() -> void:
	print("-- G: tras la acción principal")
	await _start([E1, E2])
	_check(Combat.request_move(PLAYER, Vector2i(5, 3))["ok"], "mueve antes de actuar")
	GameLoop.end_player_turn_from_special_action()   # la vía de Defender/Huir: gasta la acción principal
	var r: Dictionary = Combat.request_move(PLAYER, Vector2i(6, 3))
	_check(not r["ok"] and r["reason"] == "WRONG_PHASE", "con la acción pedida, request_move → WRONG_PHASE")
	_check(Combat.get_cell(PLAYER) == Vector2i(5, 3), "el rechazo no mueve")
	var left_turn: bool = await _wait_phase_not([GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE])
	_check(left_turn and Combat.get_movement_left(PLAYER) == 0, "al salir del turno del jugador el presupuesto vale 0 (lo no gastado se pierde)")
	r = Combat.request_move(PLAYER, Vector2i(6, 3))
	_check(not r["ok"] and r["reason"] == "WRONG_PHASE" and Combat.get_reachable_cells(PLAYER).is_empty(), "y sigue rechazado en turnos de otros")


func _test_h_new_turn() -> void:
	print("-- H: cada player_turn_started repone")
	await _start([E1, E2])
	Combat.request_move(PLAYER, Vector2i(5, 3))
	_check(Combat.get_movement_left(PLAYER) == 2, "gastado 1, quedan 2")
	EventBus.player_turn_started.emit()
	_check(Combat.get_movement_left(PLAYER) == 3, "el siguiente turno vuelve a 3, no se acumula (5)")
	Characters.set_base_attribute(PLAYER, "dexterity", 3.0)   # 1,5 → 2 (mitad exacta hacia arriba)
	EventBus.player_turn_started.emit()
	_check(Combat.get_movement_points(PLAYER) == 2 and Combat.get_movement_left(PLAYER) == 2, "DES 3 → 2 puntos")
	Characters.set_base_attribute(PLAYER, "dexterity", 9.0)   # 2,5 → 3
	_check(Combat.get_movement_points(PLAYER) == 3, "DES 9 → 3 puntos")
	Characters.set_base_attribute(PLAYER, "dexterity", 15.0)   # 3,5 → 4
	EventBus.player_turn_started.emit()
	_check(Combat.get_movement_left(PLAYER) == 4, "DES 15 → 4 puntos al empezar el turno")
	Characters.set_base_attribute(PLAYER, "dexterity", 1.0)   # el atributo base no baja de 1 → 1,17 → 1
	EventBus.player_turn_started.emit()
	_check(Combat.get_movement_left(PLAYER) == 1, "DES 1 (mínimo del juego) → 1 punto")
	Characters.set_base_attribute(PLAYER, "dexterity", 12.0)
	# Un modificador que deje el derivado por debajo de 0 → 0 puntos (el redondeo no lo lleva a negativo).
	var penalty: ModifierDefinition = ModifierDefinition.new()
	penalty.target = "attribute.movement_points"
	penalty.operation = "add"
	penalty.value = -5.0
	penalty.condition = "equipped"
	Characters.add_equipped_modifier(PLAYER, penalty)
	EventBus.player_turn_started.emit()
	_check(Combat.get_movement_points(PLAYER) == 0 and Combat.get_movement_left(PLAYER) == 0, "un modificador que lo deja en −2 → 0 puntos")
	var r: Dictionary = Combat.request_move(PLAYER, Vector2i(5, 4))
	_check(not r["ok"] and r["reason"] == "NO_BUDGET", "…y mover → NO_BUDGET")
	var bonus: ModifierDefinition = ModifierDefinition.new()
	bonus.target = "attribute.movement_points"
	bonus.operation = "add"
	bonus.value = 5.0
	bonus.condition = "equipped"
	Characters.add_equipped_modifier(PLAYER, bonus)
	_check(Combat.get_movement_points(PLAYER) == 3, "con un +5 que lo compensa vuelve a 3 (los modificadores entran antes del redondeo)")
	Characters.remove_equipped_modifier(PLAYER, penalty)
	Characters.remove_equipped_modifier(PLAYER, bonus)


func _test_i_end() -> void:
	print("-- I: al acabar el combate")
	await _start([E1, E2])
	_check(Combat.get_movement_left(PLAYER) == 3 and Combat.get_cell(PLAYER) != INVALID, "con el combate en curso hay presupuesto y casilla")
	await _reset()
	_check(Combat.get_movement_left(PLAYER) == 0 and Combat.get_reachable_cells(PLAYER).is_empty(), "combat_ended deja el presupuesto vacío")
	var empty: bool = true
	for entity_id in [PLAYER, A1, A2, E1, E2]:
		empty = empty and Combat.get_cell(entity_id) == INVALID
	_check(empty, "…y el tablero vacío")
	_check(Combat.request_move(PLAYER, Vector2i(5, 3))["reason"] == "WRONG_PHASE", "request_move tras el combate → WRONG_PHASE")
	await _start([E1])
	_check(Combat.get_movement_left(PLAYER) == 3, "un combate nuevo parte con su propio presupuesto")


func _test_j_contracts() -> void:
	print("-- J: contratos")
	var combat: String = _code_of("res://core/combat/combat_system.gd")
	var moved: int = combat.find("_board.move(entity_id, cell)")
	var emitted: int = combat.find("EventBus.combatant_moved.emit(")
	_check(moved != -1 and emitted != -1 and moved < emitted, "Combat mueve y descuenta ANTES de emitir combatant_moved")
	_check(combat.count("combatant_moved.emit(") == 1, "solo hay una emisión de combatant_moved")
	var request_block: String = combat.substr(combat.find("func request_move("), 2400)
	_check(not request_block.contains("await") and not request_block.contains("Tween") and not request_block.contains("create_timer"), "request_move no espera a ninguna animación")
	_check(combat.contains("EventBus.combat_preparing.connect") and combat.contains("_movement_left.clear()"), "el presupuesto se vacía en preparing y ended")
	_check(not combat.contains("combat_feedback\", &\"moved") and not _code_of("res://core/event_bus.gd").contains("&\"moved\""), "no se añade ningún tipo a combat_feedback")
	_check(_code_of("res://core/event_bus.gd").contains("signal combatant_moved(entity_id: String, from: Vector2i, to: Vector2i, path: Array[Vector2i], cost: int, remaining: int)"), "la señal existe en EventBus con su firma")
	# Desde M-2B el jugador simulado sí puede moverse (movement_policy, por defecto "none"):
	# lo cubre iam2b_test. El snapshot de la IA sigue sin saber nada del movimiento.
	var snapshot_path: String = "res://core/ai/combat_snapshot.gd"
	_check(not _code_of(snapshot_path).contains("request_move") and not _code_of(snapshot_path).contains("movement_"), "%s no usa el movimiento" % snapshot_path.get_file())


# ================================================================ ayudas

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Arranca un combate real y espera a que el jugador pueda elegir acción.
func _start(enemy_ids: Array) -> void:
	await _reset()
	for entity_id in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER, A1, A2]:
		if not Resources.has_entity(entity_id):
			continue
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	var typed: Array[String] = []
	typed.assign(enemy_ids)
	GameLoop.start_combat(typed)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _wait_phase_not(phases: Array) -> bool:
	for i in FRAME_LIMIT:
		if not GameLoop.get_current_phase() in phases:
			return true
		await get_tree().process_frame
	return false


func _code_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null else ""
