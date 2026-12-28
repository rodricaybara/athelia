extends Node
## Test M-2B (combate): condiciones del movimiento de IA (aturdido, moral BROKEN), OUT_OF_RANGE
## en el reintento de la IA y evento `move` en la telemetría. Combates reales sin interfaz; los
## interruptores los fija la prueba y los restaura al acabar.
## Ejecutar: abrir test/iam2b_combat_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2b*
## Los turnos de IA los juega un AIDecisionRunner propio (sin nodos EnemyAI/CompanionAI): la
## prueba llama a decide_and_act() en cada turno, así que nunca queda un turno sin contestar.
## Para colocar fichas se toca el tablero privado de Combat (get("_board")), como en M-2A.

const TMP_DIR: String = "user://logs/iam2b_test_tmp"
const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR_DEFINITION: String = "telmori_warrior_base"
const WOLF_DEFINITION: String = "telmori_wolf_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2b_e1"
const A1: String = "iam2b_a1"
const BASIC: String = "skill.enemy.basic_attack"
const HEAVY: String = "skill.enemy.heavy_attack"
const DEFEND: String = "skill.enemy.defend"
const STAGGERED: String = "staggered"
const FRAME_LIMIT: int = 600
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
const HOME: Vector2i = Vector2i(0, 5)
const FAR: Vector2i = Vector2i(17, 5)

var _passed: int = 0
var _failed: int = 0
var _moves: int = 0
var _requests: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _failures: Array[String] = []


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

	print("=== IA-M2B (combate) TEST ===")
	print("-- datos de producción")
	_check(Combat.ai_movement_roles == ["enemy", "companion"], "producción: ai_movement_for es [enemy, companion] (M-2C A1b)")
	# M-2D.4 — sin lista exacta: vale antes y después de exigir el alcance a la compañera.
	_check(Combat.range_enforced_roles.has("player"), "producción: enforced_for incluye player")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_a_healthy_moves()
	await _test_b_broken()
	await _test_c_staggered_with_reserve()
	await _test_d_staggered_reserve_on_cooldown()
	await _test_e_staggered_without_reserve()
	await _test_f_switch_off()
	await _test_g_companion_staggered()
	await _test_h_no_ranges()
	await _test_i_out_of_range_retry()
	await _test_j_range_without_movement()
	await _test_k_range_and_movement()
	await _test_l_telemetry()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.combat_action_failed.disconnect(_on_failed)
	for entity_id in [PLAYER, E1]:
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
	print("=== IA-M2B (combate): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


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


# ================================================================ A, B — sano y moral rota

func _test_a_healthy_moves() -> void:
	print("-- A: sano")
	await _start()
	_roles(["enemy"], ["enemy"])
	var runner: AIDecisionRunner = _runner(E1)
	var turn: Dictionary = await _enemy_turn(runner, true)
	_check(turn["moved"], "un enemigo sano y lejos se mueve")
	_check(turn["closed"] == 1, "y su turno se cierra una vez")
	runner.shutdown()


func _test_b_broken() -> void:
	print("-- B: moral BROKEN")
	await _start()
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: FAR})
	var runner: AIDecisionRunner = _runner(E1)
	var state: CombatAIState = runner.context().get_state(E1)
	_check(not state.profile.morale.is_empty(), "el guerrero tiene moral")
	state.morale_state = CombatAIState.MORALE_BROKEN
	var consulted: Array = []
	runner.ranges_provider = func(id: String) -> Array:
		consulted.append("ranges")
		return Combat.get_offensive_ranges(id)
	runner.planner = func(board: CombatBoardState, id: String, budget: int, foes: Array, ranges: Array) -> Dictionary:
		consulted.append("planner")
		return CombatMovementPlanner.plan(board, id, budget, foes, ranges)
	var turn: Dictionary = await _act(runner)
	# No se compara la casilla: con la moral rota lo normal es huir, y eso lo saca del tablero.
	_check(_moves == 0, "con la moral rota no se mueve")
	_check(consulted.is_empty(), "se corta antes de get_offensive_ranges y del planificador")
	_check(turn["closed"] == 1, "el turno se cierra igualmente, con la decisión de siempre")
	runner.shutdown()


# ================================================================ C, D, E — aturdido

func _test_c_staggered_with_reserve() -> void:
	print("-- C: aturdido, con reserva disponible")
	await _start()
	_roles(["enemy"], ["enemy"])
	_stagger(E1)
	var runner: AIDecisionRunner = _runner(E1)
	var first: Dictionary = await _enemy_turn(runner, true)
	_check(not first["moved"], "aturdido no se mueve")
	_check(first["closed"] == 1 and bool(first["result"].get("staggered", false)), "intenta su reserva y Combat la cancela por aturdimiento")
	_check(not Combat.has_buff(E1, STAGGERED), "el aturdimiento queda consumido")
	var second: Dictionary = await _enemy_turn(runner)
	_check(second["moved"], "al turno siguiente se mueve")
	runner.shutdown()


## El caso de los datos de producción: aturdido justo después de gastar `defend`.
func _test_d_staggered_reserve_on_cooldown() -> void:
	print("-- D: aturdido, con la reserva en recarga")
	await _start()
	_roles(["enemy"], ["enemy"])
	var runner: AIDecisionRunner = _runner(E1)
	var first: Dictionary = await _enemy_turn(runner, true)
	_check(first["moved"] and String(first["result"].get("skill_id", "")) == DEFEND, "turno 1: se acerca y gasta defend")
	_stagger(E1)
	var second: Dictionary = await _enemy_turn(runner)
	_check(not second["moved"], "turno 2, aturdido: no se mueve")
	_check(second["closed"] == 1 and bool(second["result"].get("skipped", false)), "sin reserva disponible, el turno acaba en skipped")
	_check(not Combat.has_buff(E1, STAGGERED), "el turno skipped gasta el aturdimiento")
	var third: Dictionary = await _enemy_turn(runner)
	_check(third["moved"], "turno 3: ya se mueve (pierde un turno, no dos)")
	_check(not bool(third["result"].get("staggered", false)), "y su acción no se cancela")
	runner.shutdown()


func _test_e_staggered_without_reserve() -> void:
	print("-- E: aturdido, sin defend ni recover en el kit")
	await _start(WARRIOR_DEFINITION, [BASIC, HEAVY])
	_roles(["enemy"], ["enemy"])
	_stagger(E1)
	var runner: AIDecisionRunner = _runner(E1)
	var first: Dictionary = await _enemy_turn(runner, true)
	_check(not first["moved"] and bool(first["result"].get("skipped", false)), "turno 1: ni se mueve ni tiene qué pedir → skipped")
	_check(not Combat.has_buff(E1, STAGGERED), "y sale del aturdimiento")
	var second: Dictionary = await _enemy_turn(runner)
	_check(second["moved"], "turno 2: se mueve (sin la corrección se quedaba clavado para siempre)")
	runner.shutdown()


# ================================================================ F — interruptor apagado

func _test_f_switch_off() -> void:
	print("-- F: interruptor apagado")
	await _start(WARRIOR_DEFINITION, [BASIC, HEAVY])
	_roles([], ["enemy"])
	_stagger(E1)
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: FAR})
	var runner: AIDecisionRunner = _runner(E1)
	var consulted: Array = []
	runner.ranges_provider = func(_id: String) -> Array:
		consulted.append("ranges")
		return []
	runner.planner = func(_b: CombatBoardState, _id: String, _budget: int, _foes: Array, _r: Array) -> Dictionary:
		consulted.append("planner")
		return {"moves": false}
	var turn: Dictionary = await _act(runner)
	_check(consulted.is_empty() and _moves == 0, "no se consultan alcances ni planificador, ni se mueve")
	_check(bool(turn["result"].get("skipped", false)), "fuera de alcance y sin reserva: skipped")
	_check(not Combat.has_buff(E1, STAGGERED), "sin movimiento de IA, un skipped también gasta el aturdimiento (M-2R)")
	runner.shutdown()


# ================================================================ G — compañero

func _test_g_companion_staggered() -> void:
	print("-- G: compañero aturdido")
	await _start(WARRIOR_DEFINITION, [], true)
	_roles(["companion"], ["companion"])
	_stagger(A1)
	await _pass_to(COMPANION_PHASE)
	_place({PLAYER: Vector2i(0, 9), A1: Vector2i(2, 2), E1: Vector2i(16, 2)})
	var runner: AIDecisionRunner = _runner(A1)
	var consulted: Array = []
	runner.planner = func(board: CombatBoardState, id: String, budget: int, foes: Array, ranges: Array) -> Dictionary:
		consulted.append("planner")
		return CombatMovementPlanner.plan(board, id, budget, foes, ranges)
	var turn: Dictionary = await _act(runner, A1)
	_check(not turn["moved"] and consulted.is_empty(), "un compañero aturdido no se mueve ni consulta el planificador")
	_check(not Combat.has_buff(A1, STAGGERED), "su turno gasta el aturdimiento")
	runner.shutdown()


# ================================================================ H — sin alcances

## No es incapacitación: llega al planificador, que responde no_ranges.
func _test_h_no_ranges() -> void:
	print("-- H: sin acciones ofensivas utilizables")
	await _start(WARRIOR_DEFINITION, [HEAVY, DEFEND])
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: FAR})
	Resources.set_resource(E1, "stamina", 0.0)
	var runner: AIDecisionRunner = _runner(E1)
	var reasons: Array = []
	runner.planner = func(board: CombatBoardState, id: String, budget: int, foes: Array, ranges: Array) -> Dictionary:
		var plan: Dictionary = CombatMovementPlanner.plan(board, id, budget, foes, ranges)
		reasons.append(plan["reason"])
		return plan
	var turn: Dictionary = await _act(runner)
	_check(reasons == ["no_ranges"], "sin estamina para su único ataque: se consulta el planificador y da no_ranges")
	_check(not turn["moved"] and turn["closed"] == 1, "no se mueve y el turno se cierra")
	runner.shutdown()


# ================================================================ I, J, K — OUT_OF_RANGE

func _test_i_out_of_range_retry() -> void:
	print("-- I: OUT_OF_RANGE en el reintento")
	_check(AIActionRequester.STALE_REASONS.has("OUT_OF_RANGE"), "OUT_OF_RANGE es STALE")
	_check(not AIActionRequester.STALE_REASONS.has("NO_ATTACKER_CELL"), "NO_ATTACKER_CELL no lo es")
	await _start()
	_roles([], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: FAR})
	var requester := AIActionRequester.new()
	requester.setup(E1)
	var redecisions: Array = []
	# Una dueña que insiste en la misma acción imposible: el tope de reintentos la corta.
	requester.redecider = func() -> Dictionary:
		redecisions.append(1)
		return {"skill_id": BASIC, "target": PLAYER}
	_clear_observed()
	requester.begin(0, BASIC, PLAYER)
	for i in 120:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	_check(redecisions.size() == AIActionRequester.MAX_RETRIES, "se re-decide %d veces" % AIActionRequester.MAX_RETRIES)
	_check(_failures == ["OUT_OF_RANGE", "OUT_OF_RANGE", "OUT_OF_RANGE"], "tres intentos, los tres OUT_OF_RANGE: sin bucle")
	# Los reintentos van anidados dentro del emit: el orden en que los ve la prueba es el inverso.
	var reserves: Array = _requests.filter(func(r: Dictionary) -> bool: return bool(r["reserve"]))
	_check(_requests.size() == 4 and reserves.size() == 1 and String(reserves[0]["skill_id"]) == DEFEND, "después, una sola acción de reserva (defend)")
	_check(_completed.size() == 1, "y el turno se cierra una vez")
	requester.shutdown()


func _test_j_range_without_movement() -> void:
	print("-- J: alcance encendido, movimiento apagado")
	await _start(WOLF_DEFINITION, [BASIC])
	_roles([], ["enemy"])
	var runner: AIDecisionRunner = _runner(E1)
	for n in 4:
		var turn: Dictionary = await _enemy_turn(runner, n == 0)
		_check(not turn["moved"] and turn["closed"] == 1 and bool(turn["result"].get("skipped", false)), "turno %d: fuera de alcance, skipped, sin bucle" % (n + 1))
	runner.shutdown()


func _test_k_range_and_movement() -> void:
	print("-- K: alcance y movimiento encendidos")
	await _start(WOLF_DEFINITION, [BASIC])
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	var budget: int = Combat.get_movement_points(E1)
	_place({PLAYER: HOME, E1: Vector2i(HOME.x + budget + 1, 5)})
	var runner: AIDecisionRunner = _runner(E1)
	var turn: Dictionary = await _act(runner)
	_check(turn["moved"] and CombatBoardState.distance(Combat.get_cell(E1), HOME) == 1, "se acerca hasta quedar adyacente")
	_check(_requests.size() == 1 and String(_requests[0]["skill_id"]) == BASIC and _requests[0]["target"] == PLAYER, "y ataca en el mismo turno")
	_check(not _failures.has("OUT_OF_RANGE"), "sin ningún OUT_OF_RANGE: decide con la casilla nueva")
	runner.shutdown()


# ================================================================ L — telemetría

func _test_l_telemetry() -> void:
	print("-- L: telemetría")
	_check(CombatTelemetry.SCHEMA_VERSION == 3, "SCHEMA_VERSION = 3")
	var version: Dictionary = CombatTelemetryHeader.build_version("c", "s")
	_check(version.get("movement_policy", "") == "none", "version.movement_policy vale \"none\" por defecto")
	var config_none: String = CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config())
	CombatRunOverrides.movement_policy = "advance"
	_check(CombatTelemetryHeader.build_version("c", "s")["movement_policy"] == "advance", "refleja la política de la ejecución")
	_check(config_none == CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()), "la política no entra en config ni, por tanto, en config_hash")
	CombatRunOverrides.clear()
	_check(CombatRunOverrides.movement_policy == "none", "clear() la devuelve a \"none\"")

	await _start(WOLF_DEFINITION, [BASIC])
	_roles(["enemy"], ["enemy"])
	CombatTelemetry.log_dir = TMP_DIR
	CombatTelemetry.enabled = true
	var telemetry := CombatTelemetry.new()
	_check(telemetry.begin({}), "se abre el registro")
	var recorder := CombatTelemetryRecorder.new()
	recorder.setup(telemetry)
	_place({PLAYER: HOME, E1: FAR})
	_check(Combat.request_move(PLAYER, Vector2i(1, 5))["ok"], "el protagonista se mueve")
	# El turno acaba en Defender, que no genera action_result.
	EventBus.defend_requested.emit(PLAYER)
	_check(await _wait_phase(ENEMY_PHASE), "Defender cierra su turno")
	var runner: AIDecisionRunner = _runner(E1)
	await _act(runner)
	for i in 10:
		await get_tree().process_frame
	recorder.detach()
	var path: String = telemetry.current_path()
	CombatRunOverrides.max_files = -1
	telemetry.end({})
	CombatRunOverrides.max_files = 0
	runner.shutdown()

	var events: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if record is Dictionary:
			events.append(record)
	var moves: Array = events.filter(func(r: Dictionary) -> bool: return r["event"] == "move")
	_check(moves.size() == 2, "dos eventos `move`")
	if moves.size() == 2:
		_check(moves[0]["actor_id"] == PLAYER and int(moves[0]["cost"]) == 1, "el del protagonista, aunque su turno acabó en Defender")
		_check(moves[0]["from"].map(func(v: float) -> int: return int(v)) == [0, 5] and moves[0]["to"].map(func(v: float) -> int: return int(v)) == [1, 5], "con from y to")
		_check(moves[1]["actor_id"] == E1 and int(moves[1]["cost"]) > 0, "y el del enemigo")
	_check(events.filter(func(r: Dictionary) -> bool: return r["event"] == "action_result" and r.get("actor_id", "") == PLAYER).is_empty(), "Defender del jugador sigue sin generar action_result")
	_check(events.filter(func(r: Dictionary) -> bool: return r.has("moves")).is_empty(), "ningún evento lleva el campo `moves`")
	DirAccess.remove_absolute(path)
