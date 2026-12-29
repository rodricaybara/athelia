extends Node
## Test I-2: un actor sin vida, caído o huido no ejecuta acciones de combate, tampoco SELF
## (docs/integridad_i2_fase1_spec.md §8). Combate real sin interfaz; la IA solo en los casos 8a y 8b.
## Cada rechazo parte de un adversario legal, a tiro y con recursos, para que la causa sea el actor.
## Ejecutar: abrir test/ia_i2_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo ia_i2
## Para colocar fichas se toca el tablero privado de Combat (get("_board")), como en ia_i1_test.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const A1: String = "i2_a1"
const E1: String = "i2_e1"
const E2: String = "i2_e2"
const GHOST: String = "i2_ghost"  # no registrado
const LIGHT: String = "skill.attack.light"
const DODGE: String = "skill.combat.dodge"
const ENEMY_HEAVY: String = "skill.enemy.heavy_attack"
const ENEMY_DEFEND: String = "skill.enemy.defend"
const REASON: String = "ACTOR_CANNOT_ACT"
const STAGGERED: String = "staggered"
const FRAME_LIMIT: int = 600
const ANSWER_FRAMES: int = 10
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const CELLS: Dictionary = {
	PLAYER: Vector2i(5, 5), A1: Vector2i(5, 6), E1: Vector2i(6, 5), E2: Vector2i(6, 6),
}
## [ataque, objetivo del ataque, habilidad SELF] de cada actor.
const ACTIONS: Dictionary = {
	PLAYER: [LIGHT, E2, DODGE],
	A1: [LIGHT, E2, DODGE],
	E1: [ENEMY_HEAVY, A1, ENEMY_DEFEND],
}

var _passed: int = 0
var _failed: int = 0
var _started: int = 0
var _requests: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _failures: Array[Array] = []   # [actor, motivo, request_id]
var _executed: Array[String] = []  # actores de combat_action_executed
var _disarmed: int = 0


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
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
	EventBus.combat_action_started.connect(_on_started)
	EventBus.combat_action_requested.connect(_on_requested)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_executed.connect(_on_executed)
	EventBus.character_disarmed.connect(_on_disarmed)

	print("=== IA-I2 TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_1_able()
	for enforced: bool in [true, false]:
		var suffix: String = "" if enforced else " (caso 5: sin alcance)"
		await _test_2_fallen(enforced, suffix)
		await _test_3_no_health(enforced, suffix)
		await _test_4_fled(enforced, suffix)
	await _test_6_states()
	await _test_8a_ai_turn()
	await _test_8b_forced_request()
	await _test_9_recovered()
	await _test_10_unchanged()

	await _reset()
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	EventBus.combat_action_started.disconnect(_on_started)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combat_action_executed.disconnect(_on_executed)
	EventBus.character_disarmed.disconnect(_on_disarmed)
	for entity_id in [PLAYER, E1, E2]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	CombatAI.verbose = saved_verbose
	print("=== IA-I2: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ pruebas

func _test_1_able() -> void:
	print("-- 1: actor apto")
	for actor: String in ACTIONS:
		await _start()
		await _expect_executed("1: %s ataca" % actor, actor, ACTIONS[actor][0], ACTIONS[actor][1])
		await _expect_executed("1: %s usa SELF" % actor, actor, ACTIONS[actor][2], "")


func _test_2_fallen(enforced: bool, suffix: String) -> void:
	print("-- 2: caído por character_died%s" % suffix)
	for actor: String in ACTIONS:
		await _start(enforced)
		_fall(actor)
		_check(GameLoop.is_in_combat() and Combat.is_fallen(actor), "2: %s caído con el combate en curso%s" % [actor, suffix])
		await _expect_rejected("2: %s ataca%s" % [actor, suffix], actor, ACTIONS[actor][0], ACTIONS[actor][1])
		await _expect_rejected("2: %s usa SELF%s" % [actor, suffix], actor, ACTIONS[actor][2], "")


func _test_3_no_health(enforced: bool, suffix: String) -> void:
	print("-- 3: 0 PV sin caída%s" % suffix)
	for actor: String in ACTIONS:
		await _start(enforced)
		Resources.set_resource(actor, "health", 0.0)
		_check(not Combat.is_fallen(actor) and Combat.get_cell(actor) != CombatBoardState.INVALID_CELL,
			"3: %s conserva la casilla%s" % [actor, suffix])
		await _expect_rejected("3: %s ataca%s" % [actor, suffix], actor, ACTIONS[actor][0], ACTIONS[actor][1])
		await _expect_rejected("3: %s usa SELF%s" % [actor, suffix], actor, ACTIONS[actor][2], "")


func _test_4_fled(enforced: bool, suffix: String) -> void:
	print("-- 4: huido%s" % suffix)
	await _start(enforced)
	Combat._apply_flee(E1)
	_check(Combat.is_fled(E1) and GameLoop.participants.has(E1), "4: huido y aún en participants%s" % suffix)
	await _expect_rejected("4: huido ataca%s" % suffix, E1, ENEMY_HEAVY, A1)
	await _expect_rejected("4: huido usa SELF%s" % suffix, E1, ENEMY_DEFEND, "")
	GameLoop.participants.erase(E1)
	await _expect_rejected("4: retirado ataca%s" % suffix, E1, ENEMY_HEAVY, A1)
	await _expect_rejected("4: retirado usa SELF%s" % suffix, E1, ENEMY_DEFEND, "")


func _test_6_states() -> void:
	print("-- 6: no apto aturdido y desarmado")
	await _start()
	_fall(A1)
	Combat.apply_buff(A1, {"buff_type": STAGGERED, "expires_on": "use"})
	Combat.apply_buff(A1, {"buff_type": "disarmed", "expires_on": "turn"})
	_disarmed = 0
	await _expect_rejected("6: ataque", A1, LIGHT, E2)
	_check(Combat.has_buff(A1, STAGGERED) and Combat.has_buff(A1, "disarmed"), "6: conserva los dos estados")
	_check(_disarmed == 0, "6: sin character_disarmed")


func _test_8a_ai_turn() -> void:
	print("-- 8a: turno de IA no apta")
	await _start()
	var actor: String = await _open_enemy_turn()
	Combat.apply_buff(actor, {"buff_type": STAGGERED, "expires_on": "use"})
	# El aturdimiento se aplica antes de que caiga, para ver que su skipped no lo gasta.
	Resources.set_resource(actor, "health", 0.0)
	var runner: AIDecisionRunner = _runner(actor)
	_clear_observed()
	await runner.decide_and_act()
	await _frames(ANSWER_FRAMES)
	_check(_requests.is_empty() and _failures.is_empty(), "8a: no pide nada %s" % str(_requests))
	_check(_closes(actor) == 1, "8a: un solo cierre skipped (%d)" % _closes(actor))
	_check(Combat.has_buff(actor, STAGGERED), "8a: no gasta el aturdimiento")
	runner.shutdown()


func _test_8b_forced_request() -> void:
	print("-- 8b: IA no apta con una petición ya formada")
	await _start()
	var actor: String = await _open_enemy_turn()
	Resources.set_resource(actor, "health", 0.0)
	var requester := AIActionRequester.new()
	requester.setup(actor)
	_clear_observed()
	requester.begin(1, ENEMY_HEAVY, A1)
	await _frames(ANSWER_FRAMES)
	_check(_failures.size() == 1 and _failures[0][1] == REASON, "8b: un solo %s %s" % [REASON, str(_failures)])
	_check(_requests.size() == 1, "8b: sin reintentos ni reserva (%d peticiones)" % _requests.size())
	_check(_closes(actor) == 1, "8b: un solo cierre skipped (%d)" % _closes(actor))
	requester.shutdown()


func _test_9_recovered() -> void:
	print("-- 9: recuperación")
	await _start()
	_fall(A1)
	var stood: Dictionary = Combat.request_stand_up(A1, 5.0)
	_check(bool(stood["ok"]) and _health(A1) == 5.0 and not Combat.is_fallen(A1), "9a: request_stand_up lo levanta")
	await _expect_executed("9a: ejecuta", A1, DODGE, "")

	await _start()
	_fall(A1)
	var committed: Dictionary = Combat.commit_stand_up(A1, 5.0)
	_check(committed["result"] == "stood_up" and _health(A1) == 5.0 and not Combat.is_fallen(A1), "9b: commit_stand_up lo levanta")
	await _expect_executed("9b: ejecuta", A1, DODGE, "")

	await _start()
	_fall(A1)
	_fill()
	committed = Combat.commit_stand_up(A1, 5.0)
	_check(committed["result"] == "queued" and Combat.is_fallen(A1), "9c: queda en cola y sigue caído")
	await _expect_rejected("9c: en cola", A1, DODGE, "")


func _test_10_unchanged() -> void:
	print("-- 10: lo que no cambia")
	await _reset()
	_skill(PLAYER, DODGE)
	Resources.set_resource(PLAYER, "health", 0.0)
	Resources.set_resource(PLAYER, "stamina", Resources.get_resource_state(PLAYER, "stamina").max_effective)
	_check(not GameLoop.is_in_combat(), "10a: fuera de combate")
	await _request(PLAYER, DODGE, "")
	_check(not _has_reason(REASON), "10a: la comprobación no interviene %s" % str(_failures))

	await _start()
	await _request(GHOST, LIGHT, E1)
	_check(_failures.size() == 1 and _failures[0][1] == "INVALID_TARGET", "10b: sin registrar, ataque %s" % str(_failures))
	await _request("", LIGHT, E1)
	_check(_failures.size() == 1 and _failures[0][1] == "INVALID_TARGET", "10b: id vacío, ataque %s" % str(_failures))
	await _request(GHOST, DODGE, "")
	_check(_failures.size() == 1 and _failures[0][1] == "SKILL_NOT_FOUND", "10b: sin registrar, SELF %s" % str(_failures))


# ================================================================ ayudas

## Casos 2 a 6 y 9c, con las comprobaciones del caso 7.
func _expect_rejected(label: String, actor: String, skill_id: String, target: String) -> void:
	Resources.set_resource(actor, "stamina", Resources.get_resource_state(actor, "stamina").max_effective)
	Skills.get_skill_instance(actor, skill_id).reset_cooldown()
	Combat.apply_buff(actor, {"buff_type": "precision_up", "value": 10.0, "expires_on": "use"})
	Combat.apply_buff(actor, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	var stamina: float = Resources.get_resource_amount(actor, "stamina")
	var conditions: Array = Combat.get_visible_conditions(actor).duplicate()
	var healths: Dictionary = _healths()
	seed(4321)
	var expected_random: int = randi()
	seed(4321)

	var request_id: int = await _request(actor, skill_id, target)

	_check(randi() == expected_random, "%s: no consume RNG" % label)
	_check(_started == 1 and _failures == [[actor, REASON, request_id]] and _completed.is_empty(),
		"%s: un started, un %s con su request_id y ningún completed %s" % [label, REASON, str(_failures)])
	_check(_executed.is_empty() and _healths() == healths, "%s: sin efectos" % label)
	_check(is_equal_approx(Resources.get_resource_amount(actor, "stamina"), stamina), "%s: no cobra estamina" % label)
	_check(Skills.get_cooldown_remaining(actor, skill_id) <= 0.0, "%s: sin cooldown" % label)
	_check(Combat.has_buff(actor, "precision_up") and Combat.has_buff(actor, "guaranteed_hit")
		and Combat.get_visible_conditions(actor) == conditions, "%s: buffs intactos" % label)


func _expect_executed(label: String, actor: String, skill_id: String, target: String) -> void:
	Resources.set_resource(actor, "stamina", Resources.get_resource_state(actor, "stamina").max_effective)
	Skills.get_skill_instance(actor, skill_id).reset_cooldown()
	await _request(actor, skill_id, target)
	_check(_failures.is_empty() and _completed.size() >= 1 and bool(_completed[0].get("success", false))
		or _failures.is_empty() and _executed.has(actor), "%s: se ejecuta %s" % [label, str(_failures)])


## Siempre por execute_combat_action: GameLoop ignora las respuestas de un request_id que no pidió.
func _request(actor: String, skill_id: String, target: String) -> int:
	_clear_observed()
	var request_id: int = Combat.next_request_id()
	EventBus.execute_combat_action.emit(
		{"actor": actor, "skill_id": skill_id, "target": target, "request_id": request_id})
	await _frames(ANSWER_FRAMES)
	return request_id


func _fall(entity_id: String) -> void:
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


## Ocupa todas las casillas libres con figurantes.
func _fill() -> void:
	var board: CombatBoardState = Combat.get("_board")
	var size: Vector2i = board.size()
	var fillers: int = 0
	for y in size.y:
		for x in size.x:
			if board.is_free(Vector2i(x, y)):
				fillers += 1
				board.place("i2_fill_%d" % fillers, Vector2i(x, y))


## Pasa el turno del protagonista y el de la compañera; devuelve el enemigo en turno.
func _open_enemy_turn() -> String:
	var acting: Array[String] = []
	var on_turn := func(enemy_id: String) -> void:
		acting.append(enemy_id)
	var on_companion := func(companion_id: String) -> void:
		EventBus.combat_action_completed.emit.call_deferred(
			{"skipped": true, "success": false, "actor": companion_id, "request_id": -1})
	EventBus.enemy_turn_started.connect(on_turn)
	EventBus.companion_turn_started.connect(on_companion)
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(ENEMY_PHASE) or acting.is_empty():
		_check(false, "espera agotada: no empezó el turno enemigo")
	EventBus.enemy_turn_started.disconnect(on_turn)
	EventBus.companion_turn_started.disconnect(on_companion)
	return acting[0] if not acting.is_empty() else E1


func _runner(actor_id: String) -> AIDecisionRunner:
	var context := CombatAIContext.new()
	context.set_seed(11)
	context.register_entity(actor_id, true)
	var runner := AIDecisionRunner.new()
	runner.setup(actor_id, context, "test")
	return runner


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _skill(entity_id: String, skill_id: String) -> void:
	Skills.ensure_skill_instance(entity_id, skill_id)
	Skills.get_skill_instance(entity_id, skill_id).is_unlocked = true
	Skills.get_skill_instance(entity_id, skill_id).reset_cooldown()


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	await _frames(5)
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	for member in Party.get_party_members():
		Party.leave_party(member)


## Combate nuevo: E1 y E2 contra el protagonista y la compañera, todos adyacentes.
func _start(enforced: bool = true) -> void:
	await _reset()
	Party.join_party(A1, ALLY_DEFINITION)
	for entity_id: String in [E1, E2]:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id: String in [PLAYER, A1]:
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
	for actor: String in ACTIONS:
		_skill(actor, ACTIONS[actor][0])
		_skill(actor, ACTIONS[actor][2])
	var roles: Array[String] = []
	if enforced:
		roles.assign(["player", "enemy", "companion"])
	Combat.range_enforced_roles = roles
	Combat.ai_movement_roles = [] as Array[String]
	var enemies: Array[String] = [E1, E2]
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in CELLS:
		if not board.place(entity_id, CELLS[entity_id]):
			_check(false, "no se pudo colocar a %s" % entity_id)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _health(entity_id: String) -> float:
	return Resources.get_resource_amount(entity_id, "health")


func _healths() -> Dictionary:
	var result: Dictionary = {}
	for entity_id: String in [PLAYER, A1, E1, E2]:
		result[entity_id] = _health(entity_id)
	return result


func _closes(actor: String) -> int:
	var count: int = 0
	for result: Dictionary in _completed:
		if String(result.get("actor", "")) == actor and bool(result.get("skipped", false)):
			count += 1
	return count


func _has_reason(reason: String) -> bool:
	for failure: Array in _failures:
		if failure[1] == reason:
			return true
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _clear_observed() -> void:
	_started = 0
	_requests.clear()
	_completed.clear()
	_failures.clear()
	_executed.clear()


func _on_started(_data: Dictionary) -> void:
	_started += 1


func _on_requested(data: Dictionary) -> void:
	_requests.append(data.duplicate(true))


func _on_completed(result: Dictionary) -> void:
	_completed.append(result.duplicate(true))


func _on_failed(actor: String, reason: String, request_id: int) -> void:
	_failures.append([actor, reason, request_id])


func _on_executed(actor: String, _skill_id: String, _target: String, _result: Dictionary) -> void:
	_executed.append(actor)


func _on_disarmed(_actor: String, _skill_id: String) -> void:
	_disarmed += 1
