extends Node
## Test M-2D.3 (A3a): el alcance exigido a los enemigos.
## Fija él mismo range_enforced_roles = ["player","enemy"] y ai_movement_roles, y los restaura:
## no depende de data/combat/range_rules.json.
## Ejecutar: abrir test/iam2d3_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2d3
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat (get("_board")).

const PLAYER: String = "player"
const E1: String = "iam2d3_e1"
const A1: String = "iam2d3_a1"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR: String = "telmori_warrior_base"
const WOLF: String = "telmori_wolf_base"
const ALLY_DEFINITION: String = "companion_mira"
const LIGHT: String = "skill.attack.light"
const ENEMY_DEFEND: String = "skill.enemy.defend"
const ENEMY_FLEE: String = "skill.enemy.flee"
const ENEMY_HEAVY: String = "skill.enemy.heavy_attack"
const ENEMY_RECOVER: String = "skill.enemy.recover"
const FRAME_LIMIT: int = 900
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const HOME: Vector2i = Vector2i(5, 5)
const NEAR: Vector2i = Vector2i(6, 5)
## A 3 casillas: moviéndose 2 queda adyacente.
const REACHABLE: Vector2i = Vector2i(8, 5)
## A 12 casillas: ni moviéndose queda nadie a alcance.
const FAR: Vector2i = Vector2i(17, 5)

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _executed: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _ai_nodes: Array[Node] = []


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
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
	var roles: Array[String] = ["player", "enemy"]
	Combat.range_enforced_roles = roles
	var moving: Array[String] = ["enemy", "companion"]
	Combat.ai_movement_roles = moving
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_executed.connect(_on_executed)
	EventBus.combat_action_completed.connect(_on_completed)

	print("=== IA-M2D3 TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_a_candidates()
	await _test_b_validation()
	await _test_c_defend_and_flee()
	await _test_d_ai_turns()
	await _test_e_wolf_without_target()
	await _test_f_companion_exempt()

	await _reset()
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combat_action_executed.disconnect(_on_executed)
	EventBus.combat_action_completed.disconnect(_on_completed)
	for entity_id in [PLAYER, E1]:
		EntityLifecycle.unregister_everywhere(entity_id)
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2D3: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ pruebas

func _test_a_candidates() -> void:
	print("-- A: candidatas del enemigo")
	await _start(WARRIOR)
	_place({PLAYER: HOME, E1: FAR})
	_check(Combat.is_range_enforced(E1), "al enemigo se le exige alcance")
	_check(_targeted(E1).is_empty(), "sin alcance no tiene candidatas ofensivas")
	_place({PLAYER: HOME, E1: NEAR})
	_check(_targeted(E1).any(func(c: Dictionary) -> bool: return c.target_ids == [PLAYER]), "adyacente sí")


func _test_b_validation() -> void:
	print("-- B: validación de la acción")
	await _start_enemy_turn(WARRIOR)
	_place({PLAYER: HOME, E1: FAR})
	var stamina: float = _amount(E1, "stamina")
	var health: float = _amount(PLAYER, "health")
	_clear()
	_request(E1, ENEMY_HEAVY, PLAYER)
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "fuera de alcance → OUT_OF_RANGE %s" % str(_failures))
	_check(is_equal_approx(_amount(E1, "stamina"), stamina) and is_equal_approx(_amount(PLAYER, "health"), health),
			"sin coste y sin daño")
	_place({PLAYER: HOME, E1: NEAR})
	_clear()
	_request(E1, ENEMY_HEAVY, PLAYER)
	await _wait_answer()
	_check(_failures.is_empty() and _attacked(E1), "adyacente → el ataque se ejecuta")


func _test_c_defend_and_flee() -> void:
	print("-- C: Defender y Huir no dependen del alcance")
	await _start(WARRIOR)
	_place({PLAYER: HOME, E1: FAR})
	var ids: Array = Combat.get_candidates(E1).map(func(c: Dictionary) -> String: return c.action_id)
	_check(ids.has(ENEMY_DEFEND) and ids.has(ENEMY_FLEE), "a distancia siguen siendo candidatas %s" % str(ids))
	for skill_id: String in [ENEMY_DEFEND, ENEMY_FLEE]:
		await _start_enemy_turn(WARRIOR)
		_place({PLAYER: HOME, E1: FAR})
		_clear()
		_request(E1, skill_id, "")
		# Las acciones SELF no emiten combat_action_executed: se mira el cierre de la acción.
		await _frames(3)
		_check(_failures.is_empty() and _completed.any(func(r: Dictionary) -> bool:
				return r.get("actor", "") == E1 and r.get("success", false)), "%s se ejecuta a distancia" % skill_id)


func _test_d_ai_turns() -> void:
	print("-- D: turnos de la IA del enemigo")
	await _start(WARRIOR, true)
	_place({PLAYER: HOME, E1: FAR})
	await _play_enemy_turn()
	_check(not _attacked(E1), "lejos: no ataca")
	_check(not _failures.has("OUT_OF_RANGE"), "sin pedir nada fuera de alcance")
	_check(Combat.get_cell(E1).x < FAR.x, "pero se acerca (%s)" % str(Combat.get_cell(E1)))

	await _start(WARRIOR, true)
	_place({PLAYER: HOME, E1: REACHABLE})
	await _play_enemy_turn()
	_check(CombatBoardState.distance(Combat.get_cell(E1), Combat.get_cell(PLAYER)) == 1 and _attacked(E1),
			"a una distancia que cubre: se mueve y ataca")


func _test_e_wolf_without_target() -> void:
	print("-- E: lobo sin objetivo (sin Defender)")
	await _start(WOLF, true)
	for turn: int in 3:
		_place({PLAYER: HOME, E1: FAR})
		await _play_enemy_turn()
		_check(not _attacked(E1) and GameLoop.get_current_phase() == SELECT,
				"turno %d: se cierra sin atacar y vuelve el turno" % (turn + 1))
		var mine: Array = _completed.filter(func(r: Dictionary) -> bool: return r.get("actor", "") == E1)
		_check(mine.size() == 1, "turno %d: un solo cierre, sin reintentos en bucle (%d)" % [turn + 1, mine.size()])
	_check(not _failures.has("OUT_OF_RANGE"), "sin OUT_OF_RANGE")


func _test_f_companion_exempt() -> void:
	print("-- F: la compañera sigue sin exigirlo")
	Party.join_party(A1, ALLY_DEFINITION)
	await _start(WARRIOR)
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	_check(not Combat.is_range_enforced(A1), "a la compañera no se le exige")
	_check(_targeted(A1).any(func(c: Dictionary) -> bool: return c.target_ids == [E1]), "y puede atacar de lejos")
	await _reset()
	Party.leave_party(A1)


# ================================================================ utilidades

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_failed(_actor: String, reason: String, _request_id: int) -> void:
	_failures.append(reason)


func _on_executed(actor: String, skill_id: String, target: String, _result: Dictionary) -> void:
	_executed.append({"actor": actor, "skill_id": skill_id, "target": target})


func _on_completed(result: Dictionary) -> void:
	_completed.append(result)


func _clear() -> void:
	_failures.clear()
	_executed.clear()
	_completed.clear()


func _attacked(actor: String) -> bool:
	return _executed.any(func(e: Dictionary) -> bool: return e.actor == actor and e.target == PLAYER)


func _targeted(actor: String) -> Array:
	return Combat.get_candidates(actor).filter(func(c: Dictionary) -> bool: return not c.target_ids.is_empty())


func _request(actor: String, skill_id: String, target: String) -> void:
	EventBus.combat_action_requested.emit({"actor": actor, "skill_id": skill_id, "target": target,
			"request_id": Combat.next_request_id()})


func _amount(entity_id: String, resource_id: String) -> float:
	return Resources.get_resource_amount(entity_id, resource_id)


func _place(cells: Dictionary) -> void:
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		board.place(entity_id, cells[entity_id])


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for node: Node in _ai_nodes:
		node.queue_free()
	_ai_nodes.clear()
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Combate real parado en el turno del protagonista. `with_ai`: el enemigo juega sus turnos.
func _start(definition_id: String, with_ai: bool = false) -> void:
	await _reset()
	_register(E1, definition_id)
	for resource_id: String in ["health", "stamina"]:
		Resources.set_resource(PLAYER, resource_id, Resources.get_resource_state(PLAYER, resource_id).max_effective)
	if with_ai:
		var context := CombatAIContext.new()
		context.set_seed(1000)
		context.register_entity(E1)
		var enemy_ai := Node.new()
		enemy_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
		enemy_ai.set("enemy_id", E1)
		enemy_ai.set("ai_context", context)
		enemy_ai.set("decision_delay", 0.0)
		add_child(enemy_ai)
		_ai_nodes.append(enemy_ai)
	_clear()
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: turno del protagonista")


## Combate parado en el turno del enemigo, sin nodo de IA: la prueba pide la acción.
func _start_enemy_turn(definition_id: String) -> void:
	await _start(definition_id)
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(ENEMY_PHASE):
		_check(false, "espera agotada: turno del enemigo")


func _play_enemy_turn() -> void:
	_clear()
	GameLoop.end_player_turn_from_special_action()
	for i in FRAME_LIMIT:
		if not _completed.is_empty() and GameLoop.get_current_phase() == SELECT:
			return
		await get_tree().process_frame
	_check(false, "espera agotada: el turno del enemigo no se cierra")


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _wait_answer() -> void:
	for i in FRAME_LIMIT:
		if not _failures.is_empty() or not _executed.is_empty():
			return
		await get_tree().process_frame


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
