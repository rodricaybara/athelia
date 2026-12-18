extends Node
## Test M-2R (caídos, lógica): un caído libera su casilla y se levanta por C4; solicitud y
## recuperación comprometida; cola FIFO sin reentradas; orden de la caída (Q8); veto de PV;
## compañeros y protagonista que se levantan; rescate al ganar; tableros T1, T2, T3 y T5.
## Combates reales sin interfaz.
## Ejecutar: abrir test/iam2r_fall_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2r_fall
## Para tocar el tablero se usa el privado de Combat (get("_board")), como en M-2A y M-2B.
## Los turnos de compañeros que abre GameLoop se cierran a mano con un combat_action_completed
## `skipped`, igual que lo haría una IA que no tiene nada que hacer.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2r_e1"
const E2: String = "iam2r_e2"
const E3: String = "iam2r_e3"
const A1: String = "iam2r_a1"
const B1: String = "iam2r_b1"
const C1: String = "iam2r_c1"
const INVALID: Vector2i = Vector2i(-1, -1)
const FRAME_LIMIT: int = 600
const STAGGERED: String = "staggered"
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const HOME: Vector2i = Vector2i(0, 5)
const FAR: Vector2i = Vector2i(17, 5)
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE

var _passed: int = 0
var _failed: int = 0
var _moves: int = 0
var _requests: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _failures: Array[String] = []
var _stood: Array[Dictionary] = []
var _fell: Array[String] = []
var _revived: Array[String] = []
var _downed: int = 0
var _turns: Array[String] = []
var _ended: Array[String] = []
var _fillers: int = 0


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
	var saved_verbose: bool = CombatAI.verbose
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
	CombatAI.verbose = false
	EventBus.combatant_moved.connect(_on_moved)
	EventBus.combat_action_requested.connect(_on_requested)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combatant_stood_up.connect(_on_stood_up)
	EventBus.combatant_fell.connect(_on_fell)
	EventBus.companion_revived.connect(_on_revived)
	EventBus.player_incapacitated.connect(_on_downed)
	EventBus.companion_turn_started.connect(_on_turn)
	EventBus.combat_ended.connect(_on_ended)

	print("=== IA-M2R (caídos, lógica) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_a_fall_and_stand()
	await _test_b_cell_taken()
	await _test_c_request_without_cell()
	await _test_d_commit_triggers()
	await _test_e_duplicate_commit()
	await _test_f_fifo()
	await _test_g_no_reentry()
	await _test_h_terminal()
	await _test_i_last_ally(false)
	await _test_i_last_ally(true)
	await _test_j_companion_index()
	await _test_k_player_falls_again()
	await _test_l_victory_rescue()
	await _test_m_boards()
	await _test_n_veto()
	await _test_o_starts_down()
	await _test_p_double_died()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combatant_stood_up.disconnect(_on_stood_up)
	EventBus.combatant_fell.disconnect(_on_fell)
	EventBus.companion_revived.disconnect(_on_revived)
	EventBus.player_incapacitated.disconnect(_on_downed)
	EventBus.companion_turn_started.disconnect(_on_turn)
	EventBus.combat_ended.disconnect(_on_ended)
	for entity_id in [PLAYER, E1, E2, E3]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	CombatAI.verbose = saved_verbose
	print("=== IA-M2R (caídos, lógica): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_stood_up(entity_id: String, cell: Vector2i, hp: float) -> void:
	_stood.append({"id": entity_id, "cell": cell, "hp": hp, "busy": bool(Combat.get("_queue_busy"))})


func _on_fell(entity_id: String, _cell: Vector2i) -> void:
	_fell.append(entity_id)


func _on_revived(companion_id: String) -> void:
	_revived.append(companion_id)


func _on_downed() -> void:
	_downed += 1


func _on_turn(companion_id: String) -> void:
	_turns.append(companion_id)


func _on_ended(result: String) -> void:
	_ended.append(result)


# ================================================================ observadores

func _on_moved(_id: String, _from: Vector2i, _to: Vector2i, _path: Array[Vector2i], _cost: int, _left: int) -> void:
	_moves += 1


func _on_requested(data: Dictionary) -> void:
	_requests.append(data.duplicate(true))


func _on_completed(result: Dictionary) -> void:
	_completed.append(result.duplicate(true))


func _on_failed(_actor: String, reason: String, _request_id: int) -> void:
	_failures.append(reason)


func _clear_observed() -> void:
	_moves = 0
	_requests.clear()
	_completed.clear()
	_failures.clear()
	_stood.clear()
	_fell.clear()
	_downed = 0
	_revived.clear()


# ================================================================ ayudas

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _roles(movement: Array, enforced: Array) -> void:
	var moving: Array[String] = []
	moving.assign(movement)
	Combat.ai_movement_roles = moving
	var ranged: Array[String] = []
	ranged.assign(enforced)
	Combat.range_enforced_roles = ranged


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	for member in Party.get_party_members():
		Party.leave_party(member)


## Combate real parado en el turno del protagonista, contra un solo enemigo E1.
func _start(definition_id: String = WARRIOR_DEFINITION, kit: Array = [], with_ally: bool = false) -> void:
	await _reset()
	_roles([], [])
	if with_ally:
		Party.join_party(A1, ALLY_DEFINITION)
	_register(E1, definition_id)
	if not kit.is_empty():
		var typed_kit: Array[String] = []
		typed_kit.assign(kit)
		Skills.unregister_entity(E1)
		Skills.register_entity_skills(E1, typed_kit)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: el protagonista no llegó a poder actuar")
	_clear_observed()


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _pass_to(phase: int) -> void:
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(phase):
		_check(false, "espera agotada: no se llegó a la fase %d" % phase)


func _place(cells: Dictionary) -> void:
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s en %s" % [entity_id, str(cells[entity_id])])


func _runner(actor_id: String) -> AIDecisionRunner:
	var context := CombatAIContext.new()
	context.set_seed(11)
	context.register_entity(actor_id, actor_id != A1)
	var runner := AIDecisionRunner.new()
	runner.setup(actor_id, context, "test")
	return runner


func _stagger(entity_id: String) -> void:
	Combat.apply_buff(entity_id, {"buff_type": STAGGERED, "expires_on": "use"})


## Juega la IA del turno que ya está abierto y devuelve {moved, closed, result}.
func _act(runner: AIDecisionRunner, actor_id: String = E1) -> Dictionary:
	var before: Vector2i = Combat.get_cell(actor_id)
	_clear_observed()
	await runner.decide_and_act()
	for i in 120:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	var result: Dictionary = {}
	var closed: int = 0
	for entry in _completed:
		if String(entry.get("actor", "")) == actor_id:
			result = entry
			closed += 1
	return {"moved": Combat.get_cell(actor_id) != before, "closed": closed, "result": result}


## Turno completo de E1: pasa el protagonista, actúa la IA y se vuelve a SELECT.
func _enemy_turn(runner: AIDecisionRunner, place: bool = false) -> Dictionary:
	await _pass_to(ENEMY_PHASE)
	if place:
		_place({PLAYER: HOME, E1: FAR})
	var out: Dictionary = await _act(runner)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: el turno no volvió al protagonista")
	return out



# ================================================================ ayudas de esta prueba

func _board() -> CombatBoardState:
	return Combat.get("_board")


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


## Combate real parado en el turno del protagonista. Los enemigos son E1.. según `enemies`.
func _begin(allies: Array = [], enemies: int = 1) -> void:
	await _reset()
	_roles([], [])
	for ally: String in allies:
		Party.join_party(ally, ALLY_DEFINITION)
	var ids: Array[String] = []
	for definition_index in enemies:
		var enemy_id: String = [E1, E2, E3][definition_index]
		_register(enemy_id, WARRIOR_DEFINITION)
		ids.append(enemy_id)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	GameLoop.start_combat(ids)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: el protagonista no llegó a poder actuar")
	_clear_observed()
	_turns.clear()
	_ended.clear()
	_fillers = 0


func _put(cells: Dictionary) -> void:
	var board: CombatBoardState = _board()
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s en %s" % [entity_id, str(cells[entity_id])])


func _fall(entity_id: String) -> void:
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


## Ocupa todas las casillas libres con figurantes. Devuelve {casilla: id}.
func _fill() -> Dictionary:
	var board: CombatBoardState = _board()
	var placed: Dictionary = {}
	var size: Vector2i = board.size()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			if board.is_free(cell):
				_fillers += 1
				var filler: String = "iam2r_fill_%d" % _fillers
				board.place(filler, cell)
				placed[cell] = filler
	return placed


func _free_cells() -> int:
	var board: CombatBoardState = _board()
	var count: int = 0
	var size: Vector2i = board.size()
	for y in size.y:
		for x in size.x:
			if board.is_free(Vector2i(x, y)):
				count += 1
	return count


func _hp(entity_id: String) -> float:
	return Resources.get_resource_amount(entity_id, "health")


func _stood_ids() -> Array:
	var ids: Array = []
	for entry in _stood:
		ids.append(entry["id"])
	return ids


func _close_turn(actor_id: String) -> void:
	EventBus.combat_action_completed.emit({"skipped": true, "success": false, "actor": actor_id, "request_id": -1})


# ================================================================ A, B — caer y levantarse

func _test_a_fall_and_stand() -> void:
	print("-- A: cae y se levanta en su casilla de caída libre")
	await _begin([A1])
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5)})
	_fall(A1)
	_check(Combat.get_cell(A1) == INVALID and Combat.get_occupant(Vector2i(3, 3)) == "", "al caer, libera su casilla")
	_check(Combat.is_fallen(A1) and Combat.get_fall_cell(A1) == Vector2i(3, 3), "Combat recuerda su casilla de caída")
	_check(_fell == [A1], "se emite combatant_fell una vez")
	_check(Party.is_incapacitated(A1) and _hp(A1) == 0.0, "sigue incapacitado y a 0 PV")
	var result: Dictionary = Combat.request_stand_up(A1, 5.0)
	_check(result["ok"] and result["cell"] == Vector2i(3, 3), "la solicitud lo levanta en su casilla de caída")
	_check(_hp(A1) == 5.0 and not Party.is_incapacitated(A1), "con 5 PV y fuera de la lista de incapacitados")
	_check(Combat.get_cell(A1) == Vector2i(3, 3) and not Combat.is_fallen(A1), "y vuelve a ocupar la casilla")
	_check(_stood_ids() == [A1] and _revived == [A1], "una sola señal de cada")


func _test_b_cell_taken() -> void:
	print("-- B: casilla de caída ocupada")
	await _begin([A1])
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5)})
	_fall(A1)
	_board().place("iam2r_fill_x", Vector2i(3, 3))
	var result: Dictionary = Combat.request_stand_up(A1, 4.0)
	_check(result["ok"] and result["cell"] == Vector2i(2, 2), "la libre más cercana: Chebyshev, luego menor y, luego menor x")
	_check(Combat.get_occupant(Vector2i(3, 3)) == "iam2r_fill_x", "y no toca a quien ocupa la de caída")


# ================================================================ C — solicitud sin casilla

func _test_c_request_without_cell() -> void:
	print("-- C: solicitud sin casilla y con coste fallido")
	await _begin([A1], 2)
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5), E2: Vector2i(16, 5)})
	_fall(A1)
	var fillers: Dictionary = _fill()
	var paid: Array = []
	var cost := func() -> bool:
		paid.append(1)
		return true
	var result: Dictionary = Combat.request_stand_up(A1, 5.0, cost)
	_check(not result["ok"] and result["reason"] == "NO_CELL", "sin casilla libre se rechaza")
	_check(paid.is_empty(), "no se gasta nada")
	_check(Combat.get_recovery_queue().is_empty(), "y no se encola nada")
	Combat._apply_flee(E2)
	_check(Party.is_incapacitated(A1) and _hp(A1) == 0.0, "liberar después una casilla no levanta a nadie")
	_check(fillers.size() > 0, "(el tablero estaba lleno)")
	# Coste fallido: la casilla reservada se devuelve y nadie se levanta.
	var failing := func() -> bool:
		return false
	result = Combat.request_stand_up(A1, 5.0, failing)
	_check(not result["ok"] and result["reason"] == "COST_FAILED", "si falla el pago, no se levanta")
	_check(Combat.get_cell(A1) == INVALID and _free_cells() == 1, "y la casilla reservada vuelve a estar libre")
	_check(Combat.get_recovery_queue().is_empty() and _hp(A1) == 0.0, "sin cola ni PV")
	result = Combat.request_stand_up(A1, 5.0, cost)
	_check(result["ok"] and paid.size() == 1, "con casilla y pago correcto se levanta y se paga una vez")


# ================================================================ D — comprometida y cola

func _test_d_commit_triggers() -> void:
	for trigger in ["caída", "huida", "movimiento"]:
		print("-- D: recuperación comprometida sin casilla; se libera por %s" % trigger)
		await _begin([A1], 2)
		_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5), E2: Vector2i(16, 5)})
		_fall(A1)
		var fillers: Dictionary = _fill()
		var result: Dictionary = Combat.commit_stand_up(A1, 3.0)
		_check(result["result"] == "queued", "sin casilla se encola")
		_check(_hp(A1) == 0.0 and Party.is_incapacitated(A1), "sigue a 0 PV")
		_check(Combat.get_recovery_queue().size() == 1, "con una entrada en la cola")
		match trigger:
			"caída":
				_fall(E2)
			"huida":
				Combat._apply_flee(E2)
			"movimiento":
				var move: Dictionary = Combat.request_move(PLAYER, Vector2i(1, 0))
				_check(not move["ok"] and Combat.get_recovery_queue().size() == 1, "con el tablero lleno ningún movimiento prospera y la cola sigue intacta")
				# Hueco inyectado: el tablero no lo procesa porque nadie lo ha liberado por un camino real.
				_board().remove(fillers[Vector2i(1, 0)])
				move = Combat.request_move(PLAYER, Vector2i(1, 0))
				_check(move["ok"], "el protagonista se mueve al hueco")
		_check(_stood_ids() == [A1] and _hp(A1) == 3.0 and not Party.is_incapacitated(A1), "al liberarse la casilla se levanta con los PV pedidos")
		_check(Combat.get_recovery_queue().is_empty(), "y sale de la cola")
		var cell: Vector2i = Combat.get_cell(A1)
		_check(cell != INVALID and Combat.get_occupant(cell) == A1, "con casilla propia")


func _test_e_duplicate_commit() -> void:
	print("-- E: dos recuperaciones comprometidas del mismo personaje")
	await _begin([A1, B1], 2)
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), B1: Vector2i(3, 4), E1: Vector2i(15, 5), E2: Vector2i(16, 5)})
	_fall(A1)
	_fall(B1)
	_fill()
	Combat.commit_stand_up(A1, 3.0)
	Combat.commit_stand_up(B1, 2.0)
	var again: Dictionary = Combat.commit_stand_up(A1, 5.0)
	var queue: Array[Dictionary] = Combat.get_recovery_queue()
	_check(again["result"] == "queued" and queue.size() == 2, "una sola entrada por combatiente")
	_check(queue[0]["id"] == A1 and queue[1]["id"] == B1, "conserva la primera posición")
	_check(float(queue[0]["hp"]) == 5.0, "y el mayor de los dos valores de PV")
	Combat.commit_stand_up(A1, 1.0)
	_check(float(Combat.get_recovery_queue()[0]["hp"]) == 5.0, "un valor menor no lo rebaja")
	Combat._apply_flee(E2)
	_check(_stood_ids() == [A1] and _hp(A1) == 5.0, "se levanta una sola vez, con 5 PV")
	_check(_revived == [A1], "y se emite una sola recuperación")
	_check(Combat.get_recovery_queue().size() == 1 and Combat.get_recovery_queue()[0]["id"] == B1, "el otro sigue esperando")


func _test_f_fifo() -> void:
	print("-- F: varios en cola, dos casillas liberadas")
	await _begin([A1, B1, C1], 2)
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), B1: Vector2i(3, 4), C1: Vector2i(3, 5), E1: Vector2i(15, 5), E2: Vector2i(16, 5)})
	_fall(A1)
	_fall(B1)
	_fall(C1)
	var fillers: Dictionary = _fill()
	Combat.commit_stand_up(A1, 2.0)
	Combat.commit_stand_up(B1, 3.0)
	Combat.commit_stand_up(C1, 4.0)
	_board().remove(fillers[Vector2i(2, 0)])   # una casilla libre que nadie ha procesado
	Combat._apply_flee(E2)                      # y otra, ahora por un camino real
	_check(_stood_ids() == [A1, B1], "se levantan los dos primeros, en orden")
	_check(Combat.get_cell(A1) != Combat.get_cell(B1) and Combat.get_cell(A1) != INVALID and Combat.get_cell(B1) != INVALID, "en casillas distintas")
	_check(Combat.get_recovery_queue().size() == 1 and Combat.get_recovery_queue()[0]["id"] == C1 and _hp(C1) == 0.0, "el tercero sigue en cola")


func _test_g_no_reentry() -> void:
	print("-- G: sin reentradas")
	await _begin([A1, B1], 2)
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), B1: Vector2i(3, 4), E1: Vector2i(15, 5), E2: Vector2i(16, 5)})
	_fall(A1)
	_fall(B1)
	var fillers: Dictionary = _fill()
	Combat.commit_stand_up(A1, 2.0)
	Combat.commit_stand_up(B1, 3.0)
	var extra: String = fillers[Vector2i(5, 5)]
	var nested: Array = []
	var listener := func(entity_id: String, _cell: Vector2i, _hp_value: float) -> void:
		if entity_id == A1:
			Combat._apply_flee(extra)   # libera otra casilla en mitad del procesamiento
			nested.append(Combat.get_recovery_queue().size())
	EventBus.combatant_stood_up.connect(listener)
	Combat._apply_flee(E2)
	EventBus.combatant_stood_up.disconnect(listener)
	_check(_stood_ids() == [A1, B1], "cada uno se levanta una vez y en orden")
	_check(_stood[0]["busy"] and _stood[1]["busy"], "las dos ocurren dentro del mismo bucle de procesamiento")
	_check(nested == [1], "el listener ve la cola ya sin el primero (Q6) y no la procesa él")
	_check(_revived == [A1, B1], "sin recuperaciones dobles")
	_check(Combat.get_cell(A1) != Combat.get_cell(B1), "ni casillas repetidas")
	_check(Combat.get_recovery_queue().is_empty(), "la cola queda vacía")


# ================================================================ H — terminales

func _test_h_terminal() -> void:
	print("-- H: enemigo abatido y huido son terminales")
	await _begin([A1], 3)
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5), E2: Vector2i(16, 5), E3: Vector2i(16, 6)})
	_fall(E2)
	_check(Combat.is_fallen(E2) and Combat.get_cell(E2) == INVALID, "el enemigo abatido libera su casilla")
	var result: Dictionary = Combat.request_stand_up(E2, 5.0)
	_check(not result["ok"] and result["reason"] == "NOT_RECOVERABLE", "no se le puede levantar")
	_check(Combat.commit_stand_up(E2, 5.0)["result"] == "discarded", "una recuperación comprometida se descarta")
	Combat._apply_flee(E3)
	_check(not Combat.request_stand_up(E3, 5.0)["ok"] and Combat.commit_stand_up(E3, 5.0)["result"] == "discarded", "lo mismo para un huido")
	_check(Combat.get_recovery_queue().is_empty() and _hp(E2) == 0.0, "nadie entra en la cola ni recibe PV")
	_check(Resources.add_resource(E2, "health", 10.0) == 0.0 and _hp(E2) == 0.0, "y el veto de PV lo mantiene a 0")


# ================================================================ I — el último aliado cae con alguien en cola

func _reverse_died_listeners() -> void:
	var connections: Array = EventBus.character_died.get_connections()
	for connection: Dictionary in connections:
		EventBus.character_died.disconnect(connection["callable"])
	connections.reverse()
	for connection: Dictionary in connections:
		EventBus.character_died.connect(connection["callable"], int(connection.get("flags", 0)))


func _test_i_last_ally(reversed: bool) -> void:
	print("-- I: cae el último aliado en pie con un compañero en cola%s" % (" (listeners en orden inverso)" if reversed else ""))
	await _begin([A1, B1])
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), B1: Vector2i(3, 4), E1: Vector2i(15, 5)})
	_fall(PLAYER)
	_fall(B1)
	_fill()
	_check(Combat.commit_stand_up(B1, 3.0)["result"] == "queued", "B1 espera en la cola")
	if reversed:
		_reverse_died_listeners()
	_fall(A1)
	if reversed:
		_reverse_died_listeners()
	_check(GameLoop.is_in_combat() and _ended.is_empty(), "no hay derrota")
	_check(_hp(B1) == 3.0 and not Party.is_incapacitated(B1) and Party.is_incapacitated(A1), "el compañero en cola se ha levantado y cae el otro")
	_check(Combat.get_recovery_queue().is_empty(), "y la cola queda vacía")


# ================================================================ J — índice de compañeros

func _to_companion_phase() -> void:
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(COMPANION_PHASE):
		_check(false, "espera agotada: no se llegó a la fase de compañeros")
	await _frames(3)


func _test_j_companion_index() -> void:
	print("-- J: compañero que cae y se levanta durante la fase de compañeros")
	await _begin([A1, B1, C1])
	await _to_companion_phase()
	_close_turn(A1)
	await _frames(15)
	_check(_turns == [A1, B1], "turno abierto de B1 tras cerrar el de A1")
	_fall(B1)
	var result: Dictionary = Combat.request_stand_up(B1, 5.0)
	_check(result["ok"], "B1 cae y se levanta con su turno abierto")
	_close_turn(B1)
	await _frames(15)
	_check(_turns == [A1, B1, C1], "nadie actúa dos veces ni se pierde el turno")
	_close_turn(C1)
	await _frames(15)

	await _begin([A1, B1, C1])
	await _to_companion_phase()
	_close_turn(A1)
	await _frames(15)
	_fall(A1)
	Combat.request_stand_up(A1, 5.0)
	_close_turn(B1)
	await _frames(15)
	_check(_turns == [A1, B1, C1], "un compañero que ya había actuado cae y se levanta: no repite ni descoloca al resto")
	_close_turn(C1)
	await _frames(15)


# ================================================================ K — protagonista

func _test_k_player_falls_again() -> void:
	print("-- K: el protagonista cae, se levanta y vuelve a caer")
	await _begin([A1])
	_put({PLAYER: Vector2i(2, 2), A1: Vector2i(3, 3), E1: Vector2i(15, 5)})
	_fall(PLAYER)
	_check(_downed == 1 and Narrative.get_flag("flag.player_downed"), "primer último esfuerzo anunciado")
	_check(Combat.get_cell(PLAYER) == INVALID and Combat.get_fall_cell(PLAYER) == Vector2i(2, 2), "libera su casilla")
	var result: Dictionary = Combat.request_stand_up(PLAYER, 6.0)
	_check(result["ok"] and _hp(PLAYER) == 6.0 and Combat.get_cell(PLAYER) == Vector2i(2, 2), "se levanta en su casilla con 6 PV")
	_check(not Narrative.get_flag("flag.player_downed"), "y se limpia la marca de caído")
	_fall(PLAYER)
	_check(_downed == 2, "el segundo último esfuerzo también se anuncia")


# ================================================================ L — rescate al ganar

func _test_l_victory_rescue() -> void:
	print("-- L: rescate del protagonista al ganar con su casilla de caída ocupada")
	await _begin([A1])
	_put({PLAYER: Vector2i(2, 2), A1: Vector2i(3, 3), E1: Vector2i(15, 5)})
	_fall(PLAYER)
	_fill()
	_check(_free_cells() == 0, "tablero lleno")
	_fall(E1)
	_check(_ended == ["victory"], "el combate acaba en victoria")
	_check(_hp(PLAYER) == 1.0, "con el protagonista rescatado a 1 PV")


# ================================================================ M — tableros de la auditoría

## Juega hasta 20 turnos de `mover` sobre una copia del tablero real y dice si llega a alcance.
func _reaches(mover: String, foe: String, budget: int, attack_range: int) -> bool:
	var board: CombatBoardState = Combat.get_board_snapshot()
	for turn in 20:
		var plan: Dictionary = CombatMovementPlanner.plan(board, mover, budget, [foe], [attack_range])
		if plan["reason"] == CombatMovementPlanner.REASON_IN_RANGE:
			return true
		if not plan["moves"]:
			return false
		board.move(mover, plan["destination"])
	return false


func _fallen_ring(center: Vector2i) -> Dictionary:
	var cells: Dictionary = {}
	var n: int = 0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			n += 1
			cells["iam2r_dead_%d_%d" % [center.x, n]] = center + Vector2i(dx, dy)
	return cells


func _drop_dead(cells: Dictionary) -> void:
	for dead: String in cells:
		_board().place(dead, cells[dead])
		Combat.resolve_fall(dead)


func _test_m_boards() -> void:
	print("-- M: tableros T1, T2, T3 y T5 de la auditoría")
	var pocket: Dictionary = {
		"iam2r_dead_a": Vector2i(6, 0), "iam2r_dead_b": Vector2i(8, 0), "iam2r_dead_c": Vector2i(6, 1),
		"iam2r_dead_d": Vector2i(8, 1), "iam2r_dead_e": Vector2i(6, 2), "iam2r_dead_f": Vector2i(7, 2),
		"iam2r_dead_g": Vector2i(8, 2)}
	for budget in [1, 2, 4]:
		await _begin([], 1)
		_put({PLAYER: Vector2i(7, 1), E1: Vector2i(5, 3)})
		_drop_dead(pocket)
		_check(_reaches(E1, PLAYER, budget, 1), "T1 (se mueve el enemigo, %d puntos): llega a alcance" % budget)
		_check(_reaches(PLAYER, E1, budget, 1), "T2 (se mueve el protagonista, %d puntos): llega a alcance" % budget)
	for budget in [1, 2, 4]:
		await _begin([], 1)
		var ring: Dictionary = _fallen_ring(Vector2i(8, 5))
		_put({PLAYER: Vector2i(8, 5), E1: Vector2i(14, 5)})
		_drop_dead(ring)
		_check(_reaches(E1, PLAYER, budget, 1), "T3 (objetivo quieto con 8 caídos, alcance 1, %d puntos): llega a alcance" % budget)
	for budget in [1, 2, 4]:
		await _begin([], 1)
		var ring5: Dictionary = _fallen_ring(Vector2i(8, 5))
		_put({E1: Vector2i(8, 5), PLAYER: Vector2i(14, 5)})
		_drop_dead(ring5)
		_check(_reaches(E1, PLAYER, budget, 1), "T5 (actor dentro del anillo de 8 caídos, %d puntos): llega a alcance" % budget)


# ================================================================ N — veto de PV

func _test_n_veto() -> void:
	print("-- N: nadie da PV a un caído por otro camino")
	await _begin([A1, B1])
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), B1: Vector2i(3, 4), E1: Vector2i(15, 5)})
	_fall(A1)
	_check(Resources.add_resource(A1, "health", 10.0) == 0.0 and _hp(A1) == 0.0, "add_resource no sube sus PV")
	Resources.set_resource(A1, "health", 7.0)
	_check(_hp(A1) == 0.0, "set_resource tampoco")
	Resources.restore_resource(A1, "health")
	_check(_hp(A1) == 0.0, "ni restore_resource")
	_check(Party.is_incapacitated(A1) and Combat.get_cell(A1) == INVALID, "sigue caído y sin casilla")
	_fall(PLAYER)
	Inventory.add_item(PLAYER, "health_potion", 1)
	Inventory.request_use_item(PLAYER, "health_potion")
	_check(Inventory.get_item_quantity(PLAYER, "health_potion") == 1 and _hp(PLAYER) == 0.0, "una poción sobre un caído no se gasta ni cura")
	Inventory.remove_item(PLAYER, "health_potion", 1)
	Resources.set_resource(E1, "health", 20.0)
	_check(_hp(E1) == 20.0, "a un vivo se le sigue pudiendo cambiar la vida")
	Resources.set_resource(E1, "stamina", 0.0)
	Resources.set_resource(E1, "stamina", 5.0)
	_check(Resources.get_resource_amount(E1, "stamina") == 5.0, "y otros recursos no se ven afectados")
	await _reset()
	Resources.set_resource(PLAYER, "health", 0.0)
	Resources.set_resource(PLAYER, "health", 30.0)
	_check(_hp(PLAYER) == 30.0, "fuera del combate no hay veto")


# ================================================================ O, P — empezar caído y doble aviso

func _test_o_starts_down() -> void:
	print("-- O: un compañero que empieza el combate incapacitado")
	await _reset()
	_roles([], [])
	Party.join_party(A1, ALLY_DEFINITION)
	Resources.set_resource(A1, "health", 0.0)
	Party.set_incapacitated(A1)
	_register(E1, WARRIOR_DEFINITION)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	await _wait_phase(SELECT)
	_check(Combat.is_fallen(A1) and Combat.get_cell(A1) == INVALID, "nace caído y sin casilla")
	_check(Combat.get_fall_cell(A1) != INVALID, "con casilla de caída conocida")
	_check(Combat.request_stand_up(A1, 5.0)["ok"] and Combat.get_cell(A1) != INVALID, "y se le puede levantar")


func _test_p_double_died() -> void:
	print("-- P: dos character_died del mismo combatiente (dos sangrados)")
	await _begin([A1])
	_put({PLAYER: Vector2i(0, 0), A1: Vector2i(3, 3), E1: Vector2i(15, 5)})
	Resources.set_resource(A1, "health", 0.0)
	EventBus.character_died.emit(A1)
	EventBus.character_died.emit(A1)
	_check(_fell == [A1], "se registra una sola caída")
	_check(Combat.get_fallen_in_cell(Vector2i(3, 3)) == [A1], "y una sola entrada en su casilla")
	_check(Combat.request_stand_up(A1, 5.0)["ok"], "se levanta normalmente")
