extends Node
## Test M-2D.4 (A3b): el alcance exigido a la compañera.
## Fija él mismo range_enforced_roles = ["player","enemy","companion"] y ai_movement_roles, y los
## restaura: no depende de data/combat/range_rules.json.
## Ejecutar: abrir test/iam2d4_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2d4
## Protege lo observado en la Fase 0; no diseña comportamiento. Para colocar fichas y fijar el
## último atacante se tocan datos privados de Combat (get("_board"), get("_last_attacker")).

const PLAYER: String = "player"
const E1: String = "iam2d4_e1"
const E2: String = "iam2d4_e2"
const A1: String = "iam2d4_a1"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const LIGHT: String = "skill.attack.light"
const DEFEND: String = "skill.companion.defend"
const RECOVER: String = "skill.companion.recover"
const BOW: String = "shortbow"
const FRAME_LIMIT: int = 900
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const CORNER: Vector2i = Vector2i(0, 0)
const HOME: Vector2i = Vector2i(3, 5)
const NEAR: Vector2i = Vector2i(4, 5)
## A 3 casillas: moviéndose 2 queda adyacente.
const REACHABLE: Vector2i = Vector2i(6, 5)
## A 14 casillas: ni moviéndose queda nadie a alcance.
const FAR: Vector2i = Vector2i(17, 5)
const FAR_2: Vector2i = Vector2i(17, 8)
## Distancias 8 y 9 desde HOME (alcance del arco corto: 8).
const BOW_IN: Vector2i = Vector2i(11, 5)
const BOW_OUT: Vector2i = Vector2i(12, 5)

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _executed: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _decisions: Array[Dictionary] = []
var _ai_nodes: Array[Node] = []
var _context: CombatAIContext = null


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
	var roles: Array[String] = ["player", "enemy", "companion"]
	Combat.range_enforced_roles = roles
	var moving: Array[String] = ["enemy", "companion"]
	Combat.ai_movement_roles = moving
	var saved_verbose: bool = CombatAI.verbose
	CombatAI.verbose = false
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_executed.connect(_on_executed)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.ai_decision_made.connect(_on_decision)

	print("=== IA-M2D4 TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	Party.join_party(A1, ALLY_DEFINITION)

	await _test_a_candidates()
	await _test_b_validation()
	await _test_c_ai_turns()
	await _test_d_nobody_in_reach()
	await _test_e_orders()
	await _test_f_ranged_weapon()

	await _reset()
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combat_action_executed.disconnect(_on_executed)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.ai_decision_made.disconnect(_on_decision)
	Party.leave_party(A1)
	for entity_id in [PLAYER, E1, E2]:
		EntityLifecycle.unregister_everywhere(entity_id)
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	CombatAI.verbose = saved_verbose
	print("=== IA-M2D4: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ pruebas

func _test_a_candidates() -> void:
	print("-- A: candidatas de la compañera")
	await _start([E1])
	_place({PLAYER: CORNER, A1: HOME, E1: FAR})
	_check(Combat.is_range_enforced(A1), "a la compañera se le exige alcance")
	_check(Combat.get_attack_range(A1, LIGHT) == 1, "sin arma, alcance 1")
	_check(_targeted(A1).is_empty(), "sin alcance no tiene candidatas ofensivas")
	var ids: Array = Combat.get_candidates(A1).map(func(c: Dictionary) -> String: return c.action_id)
	_check(ids.has(DEFEND) and ids.has(RECOVER), "Defender y Recuperar siguen siendo candidatas %s" % str(ids))
	_place({PLAYER: CORNER, A1: HOME, E1: NEAR})
	_check(_targets_of(A1) == [E1], "adyacente sí")


func _test_b_validation() -> void:
	print("-- B: validación de la acción")
	await _start_companion_turn()
	_place({PLAYER: CORNER, A1: HOME, E1: FAR})
	var stamina: float = _amount(A1, "stamina")
	var health: float = _amount(E1, "health")
	_clear()
	_request(A1, LIGHT, E1)
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "fuera de alcance → OUT_OF_RANGE %s" % str(_failures))
	_check(is_equal_approx(_amount(A1, "stamina"), stamina) and is_equal_approx(_amount(E1, "health"), health),
			"sin coste y sin daño")
	_place({PLAYER: CORNER, A1: HOME, E1: NEAR})
	_clear()
	_request(A1, LIGHT, E1)
	await _wait_answer()
	_check(_failures.is_empty() and _attacked(A1, E1), "adyacente → el ataque se ejecuta")
	for skill_id: String in [DEFEND, RECOVER]:
		await _start_companion_turn()
		_place({PLAYER: CORNER, A1: HOME, E1: FAR})
		_clear()
		_request(A1, skill_id, "")
		await _frames(3)
		_check(_failures.is_empty() and _completed.any(func(r: Dictionary) -> bool:
				return r.get("actor", "") == A1 and r.get("success", false)), "%s se ejecuta a distancia" % skill_id)


## Condiciones aisladas: en pie, recursos llenos, sin cooldowns y sin orden (free).
func _test_c_ai_turns() -> void:
	print("-- C: turnos de la IA de la compañera")
	await _start([E1], true)
	_place({PLAYER: CORNER, A1: HOME, E1: NEAR})
	await _play_round()
	_check(_attacked(A1, E1), "objetivo a alcance: ataca")
	_check(Combat.get_cell(A1) == HOME, "sin moverse")

	await _start([E1], true)
	_place({PLAYER: CORNER, A1: HOME, E1: REACHABLE})
	await _play_round()
	_check(_attacked(A1, E1), "a una distancia que cubre: se mueve y ataca")

	await _start([E1], true)
	_place({PLAYER: CORNER, A1: HOME, E1: FAR})
	await _play_round()
	_check(not _attacked(A1, E1), "lejos: no ataca")
	_check(not _failures.has("OUT_OF_RANGE"), "sin pedir nada fuera de alcance")


func _test_d_nobody_in_reach() -> void:
	print("-- D: turnos sin nadie a alcance")
	await _start([E1], true)
	for turn: int in 4:
		_place({PLAYER: CORNER, A1: HOME, E1: FAR})
		await _play_round()
		var mine: Array = _completed.filter(func(r: Dictionary) -> bool: return r.get("actor", "") == A1)
		_check(mine.size() == 1, "turno %d: un solo cierre, sin bucle (%d)" % [turn + 1, mine.size()])
		_check(not _attacked(A1, E1) and GameLoop.get_current_phase() == SELECT,
				"turno %d: no ataca y vuelve el turno" % (turn + 1))
	_check(not _failures.has("OUT_OF_RANGE"), "sin OUT_OF_RANGE")


## E1 adyacente y E2 lejos; E2 es además el agresor del protagonista y el más débil.
func _test_e_orders() -> void:
	print("-- E: órdenes con el objetivo preferido fuera de alcance")
	for order_id: StringName in CombatOrders.ORDER_IDS:
		await _start([E1, E2], true)
		_context.set_order(A1, order_id)
		_place({PLAYER: CORNER, A1: HOME, E1: NEAR, E2: FAR})
		Resources.set_resource(E2, "health", 1.0)
		(Combat.get("_last_attacker") as Dictionary)[PLAYER] = E2
		await _play_round()
		var decision: Dictionary = _decision_of(A1)
		_check(_closed_once(A1) and _failures.is_empty(), "%s: un cierre, sin fallos" % order_id)
		_check(not _completed.any(func(r: Dictionary) -> bool:
				return r.get("actor", "") == A1 and r.get("skipped", false)), "%s: no se queda sin acción" % order_id)
		_check(not decision.is_empty() and not (decision.get("valid_targets", []) as Array).has(E2),
				"%s: el que está lejos no es objetivo válido" % order_id)
		_check(not _attacked(A1, E2), "%s: no ataca al que está lejos" % order_id)
		if order_id == CombatOrders.PROTECT:
			_check(not decision.get("order_applicable", true)
					and decision.get("order_reason", "") == CombatOrders.REASON_ATTACKER_INVALID,
					"protect: con el agresor lejos la orden no se aplica (%s)" % decision.get("order_reason", ""))
		if order_id == CombatOrders.ATTACK_WEAKEST:
			_check(decision.get("order_applicable", false) and _attacked(A1, E1),
					"attack_weakest: se aplica al más débil de los alcanzables")

		await _start([E1, E2], true)
		_context.set_order(A1, order_id)
		_place({PLAYER: CORNER, A1: HOME, E1: FAR, E2: FAR_2})
		(Combat.get("_last_attacker") as Dictionary)[PLAYER] = E2
		await _play_round()
		_check(_closed_once(A1) and _failures.is_empty() and not _attacked(A1, E1) and not _attacked(A1, E2),
				"%s sin nadie a alcance: un cierre, sin atacar ni fallos" % order_id)


func _test_f_ranged_weapon() -> void:
	print("-- F: arma a distancia equipada")
	await _start_companion_turn()
	_check(Equipment.equip_item(A1, BOW), "se equipa el arco corto")
	_check(Combat.get_attack_range(A1, LIGHT) == 8, "el alcance sale del arma: 8 (%d)" % Combat.get_attack_range(A1, LIGHT))
	_place({PLAYER: CORNER, A1: HOME, E1: BOW_OUT})
	_check(_targeted(A1).is_empty(), "a 9 casillas no es candidato")
	_clear()
	_request(A1, LIGHT, E1)
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"], "a 9 → OUT_OF_RANGE %s" % str(_failures))
	_place({PLAYER: CORNER, A1: HOME, E1: BOW_IN})
	_check(_targets_of(A1) == [E1], "a 8 casillas sí")
	_clear()
	_request(A1, LIGHT, E1)
	await _wait_answer()
	_check(_failures.is_empty() and _attacked(A1, E1), "a 8 → el ataque se ejecuta")

	await _start([E1], true)
	_place({PLAYER: CORNER, A1: HOME, E1: BOW_IN})
	await _play_round()
	_check(_attacked(A1, E1) and Combat.get_cell(A1) == HOME, "con el arco, a 8: la IA ataca sin moverse")

	_check(Equipment.unequip_item(A1, BOW), "se quita el arco")
	_check(Combat.get_attack_range(A1, LIGHT) == 1, "vuelve a alcance 1")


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
	_decisions.clear()


func _on_decision(decision: Dictionary) -> void:
	_decisions.append(decision)


func _decision_of(actor: String) -> Dictionary:
	for decision in _decisions:
		if decision.get("actor_id", "") == actor:
			return decision
	return {}


func _closed_once(actor: String) -> bool:
	return _completed.filter(func(r: Dictionary) -> bool: return r.get("actor", "") == actor).size() == 1


func _attacked(actor: String, target: String) -> bool:
	return _executed.any(func(e: Dictionary) -> bool: return e.actor == actor and e.target == target)


func _targeted(actor: String) -> Array:
	return Combat.get_candidates(actor).filter(func(c: Dictionary) -> bool: return not c.target_ids.is_empty())


func _targets_of(actor: String) -> Array:
	var result: Array = []
	for candidate: Dictionary in _targeted(actor):
		for target_id in candidate.target_ids:
			if not result.has(target_id):
				result.append(target_id)
	return result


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


## Combate real parado en el turno del protagonista. `with_ai`: compañera y enemigos juegan.
## Cada combate empieza con la compañera en pie, con los recursos llenos y sin arma.
func _start(enemy_ids: Array, with_ai: bool = false) -> void:
	await _reset()
	for entity_id: String in enemy_ids:
		_register(entity_id, WARRIOR)
	for entity_id: String in [PLAYER, A1]:
		for resource_id: String in ["health", "stamina"]:
			Resources.set_resource(entity_id, resource_id, Resources.get_resource_state(entity_id, resource_id).max_effective)
	_context = null
	if with_ai:
		_context = CombatAIContext.new()
		_context.set_seed(1000)
		_context.register_entity(A1)
		_context.set_order(A1, CombatOrders.FREE)
		var companion_ai := Node.new()
		companion_ai.set_script(preload("res://core/companions/companion_ai.gd"))
		companion_ai.set("companion_id", A1)
		_add_ai(companion_ai)
		for entity_id: String in enemy_ids:
			_context.register_entity(entity_id)
			var enemy_ai := Node.new()
			enemy_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
			enemy_ai.set("enemy_id", entity_id)
			_add_ai(enemy_ai)
	_clear()
	var enemies: Array[String] = []
	enemies.assign(enemy_ids)
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: turno del protagonista")


func _add_ai(node: Node) -> void:
	node.set("ai_context", _context)
	node.set("decision_delay", 0.0)
	add_child(node)
	_ai_nodes.append(node)


## Combate parado en el turno de la compañera, sin nodos de IA: la prueba pide la acción.
func _start_companion_turn() -> void:
	await _start([E1])
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(COMPANION_PHASE):
		_check(false, "espera agotada: turno de la compañera")


## Juega compañera y enemigos hasta que vuelve el turno del protagonista.
func _play_round() -> void:
	_clear()
	GameLoop.end_player_turn_from_special_action()
	for i in FRAME_LIMIT:
		if not _completed.is_empty() and GameLoop.get_current_phase() == SELECT:
			return
		await get_tree().process_frame
	_check(false, "espera agotada: la ronda no se cierra")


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
