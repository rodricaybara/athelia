extends Node
## Test M-2R (aturdimiento): una oportunidad pierde como máximo UN aturdimiento y Defender, Huir y
## el turno `skipped` también la gastan, con o sin movimiento de IA. Combates reales sin interfaz.
## Ejecutar: abrir test/iam2r_stagger_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2r_stagger
## Los turnos de IA los juega un AIDecisionRunner propio, como en iam2b_combat_test.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2r_e1"
const A1: String = "iam2r_a1"
const BASIC: String = "skill.enemy.basic_attack"
const HEAVY: String = "skill.enemy.heavy_attack"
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
var _staggered_events: Array[String] = []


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
	EventBus.character_staggered.connect(_on_staggered)

	print("=== IA-M2R (aturdimiento) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_a_defend()
	await _test_b_flee()
	await _test_c_two_staggers_two_turns()
	await _test_d_double_request()
	await _test_e_skipped_switch_off()
	await _test_f_fallen_skipped()
	await _test_g_marker_per_turn()
	await _test_h_not_staggered()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.character_staggered.disconnect(_on_staggered)
	for entity_id in [PLAYER, E1, A1]:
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
	print("=== IA-M2R (aturdimiento): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_staggered(entity_id: String) -> void:
	_staggered_events.append(entity_id)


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
	_staggered_events.clear()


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


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


## Tras ceder el turno el protagonista, juega el turno de E1 con un runner propio y vuelve a SELECT.
func _enemy_round() -> void:
	if not await _wait_phase(ENEMY_PHASE):
		_check(false, "espera agotada: no se llegó al turno del enemigo")
		return
	var runner: AIDecisionRunner = _runner(E1)
	await _act(runner)
	runner.shutdown()
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: el turno no volvió al protagonista")


func _count(entity_id: String) -> int:
	var n: int = 0
	for buff: Dictionary in Combat.get("_active_buffs").get(entity_id, []):
		if String(buff.get("buff_type", "")) == STAGGERED:
			n += 1
	return n


func _stagger_n(entity_id: String, times: int) -> void:
	for i in times:
		_stagger(entity_id)


# ================================================================ A, B — Defender y Huir

func _test_a_defend() -> void:
	print("-- A: Defender aturdido")
	await _start()
	_stagger(PLAYER)
	EventBus.defend_requested.emit(PLAYER)
	_check(_count(PLAYER) == 0, "Defender gasta el aturdimiento")
	_check(not Combat.get("_defense_module").is_defending, "y la defensa NO se activa")
	_check(_staggered_events == [PLAYER], "se emite character_staggered una vez")
	var logged: bool = false
	for entry in _completed:
		if String(entry.get("actor", "")) == PLAYER and bool(entry.get("staggered", false)):
			logged = true
	_check(logged, "se avisa con combat_action_completed {staggered} para el registro de combate")
	_check(GameLoop.get_current_phase() != SELECT, "el turno se cede igualmente")
	await _enemy_round()


func _test_b_flee() -> void:
	print("-- B: Huir aturdido")
	await _start()
	_stagger(PLAYER)
	EventBus.flee_requested.emit(PLAYER)
	_check(_count(PLAYER) == 0, "Huir gasta el aturdimiento")
	_check(not Combat.get("_escape_module").is_escape_pending, "y la huida NO queda pendiente")
	_check(GameLoop.get_current_phase() != SELECT, "el turno se cede igualmente")
	await _enemy_round()


# ================================================================ C — dos aturdimientos, dos turnos

func _test_c_two_staggers_two_turns() -> void:
	print("-- C: dos aturdimientos = dos oportunidades perdidas, no una")
	await _start()
	_stagger_n(PLAYER, 2)
	EventBus.defend_requested.emit(PLAYER)
	_check(_count(PLAYER) == 1, "turno 1: gasta uno solo")
	# Un segundo Defender en la MISMA oportunidad (ya se cedió el turno) no gasta el otro.
	EventBus.defend_requested.emit(PLAYER)
	_check(_count(PLAYER) == 1, "una petición repetida en la misma oportunidad no gasta el segundo")
	_check(not Combat.get("_defense_module").is_defending, "y tampoco activa la defensa")
	await _enemy_round()
	EventBus.defend_requested.emit(PLAYER)
	_check(_count(PLAYER) == 0, "turno 2: pierde la segunda oportunidad")
	await _enemy_round()
	EventBus.defend_requested.emit(PLAYER)
	_check(Combat.get("_defense_module").is_defending, "turno 3: ya puede defender")
	await _enemy_round()


# ================================================================ D — doble petición de IA

func _test_d_double_request() -> void:
	print("-- D: doble petición del mismo actor de IA en una oportunidad")
	await _start(WARRIOR_DEFINITION, [BASIC, HEAVY])
	_stagger_n(E1, 2)
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: Vector2i(1, 5)})
	_clear_observed()
	for i in 2:
		EventBus.combat_action_requested.emit({"actor": E1, "skill_id": BASIC, "target": PLAYER, "request_id": Combat.next_request_id()})
	_check(_count(E1) == 1, "dos peticiones seguidas gastan un único aturdimiento")
	_check(_staggered_events.size() == 1, "y se emite una sola cancelación")
	await _enemy_round()


# ================================================================ E — skipped sin movimiento

func _test_e_skipped_switch_off() -> void:
	print("-- E: skipped con el movimiento de IA apagado")
	await _start(WARRIOR_DEFINITION, [BASIC, HEAVY])
	_roles([], ["enemy"])
	_stagger(E1)
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: FAR})
	var runner: AIDecisionRunner = _runner(E1)
	var turn: Dictionary = await _act(runner)
	_check(bool(turn["result"].get("skipped", false)), "el turno acaba en skipped")
	_check(_count(E1) == 0, "y gasta el aturdimiento aunque no haya movimiento de IA")
	runner.shutdown()


# ================================================================ F — caído

func _test_f_fallen_skipped() -> void:
	print("-- F: un skipped de alguien caído no gasta")
	await _start(WARRIOR_DEFINITION, [], true)
	_stagger(A1)
	await _pass_to(COMPANION_PHASE)
	Resources.set_resource(A1, "health", 0.0)
	EventBus.combat_action_completed.emit({"actor": A1, "skipped": true, "success": false, "request_id": -1})
	_check(_count(A1) == 1, "con 0 PV el skipped no gasta el aturdimiento (no tuvo oportunidad real)")
	Resources.set_resource(A1, "health", 5.0)
	await _frames(5)


# ================================================================ G — marca por turno

func _test_g_marker_per_turn() -> void:
	print("-- G: la marca se borra al empezar cada turno")
	await _start(WARRIOR_DEFINITION, [BASIC, HEAVY])
	_stagger(E1)
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: Vector2i(1, 5)})
	EventBus.combat_action_requested.emit({"actor": E1, "skill_id": BASIC, "target": PLAYER, "request_id": Combat.next_request_id()})
	_check(_count(E1) == 0, "turno 1: pierde por aturdimiento")
	await _enemy_round()
	_stagger(E1)
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, E1: Vector2i(1, 5)})
	_clear_observed()
	EventBus.combat_action_requested.emit({"actor": E1, "skill_id": BASIC, "target": PLAYER, "request_id": Combat.next_request_id()})
	_check(_count(E1) == 0 and _staggered_events == [E1], "turno 2: un aturdimiento nuevo vuelve a cancelar (la marca no sobrevive al turno)")
	await _enemy_round()


# ================================================================ H — sin aturdimiento

func _test_h_not_staggered() -> void:
	print("-- H: sin aturdimiento todo sigue igual")
	await _start()
	EventBus.defend_requested.emit(PLAYER)
	_check(Combat.get("_defense_module").is_defending, "Defender activa la defensa")
	_check(_staggered_events.is_empty(), "y no hay cancelación")
	await _enemy_round()
	await _start()
	EventBus.flee_requested.emit(PLAYER)
	_check(Combat.get("_escape_module").is_escape_pending, "Huir deja la huida pendiente")
