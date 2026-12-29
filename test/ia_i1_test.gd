extends Node
## Test I-1: el núcleo exige que el objetivo sea un adversario (docs/integridad_i1_fase1_spec.md §4.1).
## Combate real sin interfaz ni IA, con el alcance exigido a los tres roles y todos a tiro, para
## que ningún rechazo pueda deberse a OUT_OF_RANGE. El protagonista pide por el camino de GameLoop
## (combat_action_requested); la compañera y los enemigos, directamente (execute_combat_action).
## Ejecutar: abrir test/ia_i1_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo ia_i1
## Para colocar fichas se toca el tablero privado de Combat (get("_board")), como en iam1c_combat_test.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const A1: String = "i1_a1"
const E1: String = "i1_e1"
const E2: String = "i1_e2"
const E3: String = "i1_e3"        # registrado, pero fuera del combate
const GHOST: String = "i1_ghost"  # no registrado
const LIGHT: String = "skill.attack.light"
const SWEEP: String = "skill.attack.sweep"
const ROCK: String = "skill.attack.throw_rock"
const DODGE: String = "skill.combat.dodge"
const ENEMY_HEAVY: String = "skill.enemy.heavy_attack"
const FRAME_LIMIT: int = 600
const ANSWER_FRAMES: int = 10
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const CELLS: Dictionary = {
	PLAYER: Vector2i(5, 5), A1: Vector2i(5, 6), E1: Vector2i(6, 5), E2: Vector2i(6, 6),
}
const COMBATANTS: Array[String] = [PLAYER, A1, E1, E2]

var _passed: int = 0
var _failed: int = 0
var _failures: Array[Array] = []   # [actor, motivo, request_id]
var _executed: Array[String] = []  # actores de combat_action_executed


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_roles: Array[String] = Combat.range_enforced_roles.duplicate()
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
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_executed.connect(_on_executed)

	print("=== IA-I1 TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	Inventory.add_item(PLAYER, "great_axe", 1)
	_check(Equipment.equip_item(PLAYER, "great_axe"), "preparación: el protagonista empuña la gran hacha")
	Party.join_party(A1, ALLY_DEFINITION)

	await _test_1_control()
	await _test_2_to_7_single()
	await _test_8_9_multi_with_ally()
	await _test_10_multi_with_enemy()
	await _test_11_self_with_ally()
	await _test_12_helper()

	await _reset()
	Combat.range_enforced_roles = saved_roles
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combat_action_executed.disconnect(_on_executed)
	Party.leave_party(A1)
	for entity_id in [PLAYER, E1, E2, E3]:
		EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-I1: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ pruebas

func _test_1_control() -> void:
	print("-- 1: control, protagonista contra un enemigo")
	await _start()
	_prepare(PLAYER)
	var health: float = _health(E1)
	await _request(PLAYER, LIGHT, E1)
	_check(_failures.is_empty() and _executed == [PLAYER], "1: se ejecuta %s" % str(_failures))
	_check(_health(E1) < health, "1: el enemigo recibe daño")


func _test_2_to_7_single() -> void:
	print("-- 2 a 7: un solo objetivo del propio bando")
	await _expect_rejected("2: protagonista → compañera", PLAYER, LIGHT, A1)
	await _expect_rejected("3: protagonista → sí mismo", PLAYER, LIGHT, PLAYER)
	await _expect_rejected("4: compañera → protagonista", A1, LIGHT, PLAYER)
	await _expect_rejected("5: compañera → sí misma", A1, LIGHT, A1)
	await _expect_rejected("6: enemigo → otro enemigo", E1, ENEMY_HEAVY, E2)
	await _expect_rejected("7: enemigo → sí mismo", E1, ENEMY_HEAVY, E1)


func _test_8_9_multi_with_ally() -> void:
	print("-- 8 y 9: área y varios objetivos con la compañera seleccionada")
	await _expect_rejected("8: Barrido con la compañera seleccionada", PLAYER, SWEEP, A1)
	await _expect_rejected("9: Lanzar piedra con la compañera seleccionada", PLAYER, ROCK, A1)


func _test_10_multi_with_enemy() -> void:
	print("-- 10: área y varios objetivos con un enemigo seleccionado")
	for skill_id: String in [SWEEP, ROCK]:
		await _start()
		_prepare(PLAYER)
		var before: Dictionary = _healths()
		await _request(PLAYER, skill_id, E1)
		_check(_failures.is_empty() and _executed.has(PLAYER), "10: %s se ejecuta %s" % [skill_id, str(_failures)])
		_check(_health(E1) < before[E1], "10: %s daña al enemigo seleccionado" % skill_id)
		_check(_health(PLAYER) == before[PLAYER] and _health(A1) == before[A1], "10: %s no daña a ningún aliado" % skill_id)


func _test_11_self_with_ally() -> void:
	print("-- 11: habilidad SELF con un aliado como objetivo")
	await _start()
	await _request(PLAYER, DODGE, A1)
	_check(_failures.is_empty(), "11: no se rechaza %s" % str(_failures))
	_check(Combat.has_buff(PLAYER, "evasion"), "11: se aplica al actor")
	_check(not Combat.has_buff(A1, "evasion"), "11: no se aplica al aliado recibido")


func _test_12_helper() -> void:
	print("-- 12: _is_adversary con identificadores sin bando")
	await _start()
	_register(E3, ENEMY_DEFINITION)
	if not Combat.has_method("_is_adversary"):
		for case_id: String in ["12a", "12b", "12c", "12d"]:
			_check(false, "%s: Combat no tiene _is_adversary()" % case_id)
		return
	_check(GameLoop.is_in_combat() and GameLoop.participants.has(E1), "12: en combate, con E1 participante")
	_check(not _adversary("", PLAYER) and not _adversary(PLAYER, ""), "12a: identificador vacío → false")
	_check(not _adversary(GHOST, PLAYER) and not _adversary(PLAYER, GHOST), "12b: no registrado → false")
	_check(not GameLoop.participants.has(E3), "12c: E3 está fuera de participants")
	_check(not _adversary(E3, PLAYER) and not _adversary(PLAYER, E3), "12c: enemigo fuera del combate → false")
	GameLoop.participants.erase(A1)
	_check(_adversary(A1, E1) and _adversary(E1, A1), "12d: miembro del grupo fuera de participants → true")
	GameLoop.participants.append(A1)


# ================================================================ ayudas

## Pide una acción que debe rechazarse por el bando y comprueba que no ha pasado nada más.
func _expect_rejected(label: String, actor: String, skill_id: String, target: String) -> void:
	await _start()
	_prepare(actor)
	# El rechazo solo puede deberse al bando: alcance y arma están bien.
	_check(Combat.is_range_enforced(actor) and Combat.is_in_range(actor, skill_id, target), "%s: objetivo a tiro" % label)
	_check(Combat.get_weapon_block_reason(actor, skill_id) == "", "%s: arma válida" % label)

	var healths: Dictionary = _healths()
	var conditions: Dictionary = _conditions()
	var stamina: float = Resources.get_resource_amount(actor, "stamina")
	var has_focus: bool = Resources.has_resource(actor, "focus")
	var focus: float = Resources.get_resource_amount(actor, "focus") if has_focus else 0.0

	var request_id: int = await _request(actor, skill_id, target)

	_check(_failures == [[actor, "INVALID_TARGET", request_id]],
		"%s: un solo combat_action_failed INVALID_TARGET con su request_id %s" % [label, str(_failures)])
	_check(_executed.is_empty(), "%s: sin combat_action_executed" % label)
	_check(_healths() == healths, "%s: nadie pierde salud %s → %s" % [label, str(healths), str(_healths())])
	_check(_conditions() == conditions, "%s: ningún estado cambia" % label)
	_check(is_equal_approx(Resources.get_resource_amount(actor, "stamina"), stamina), "%s: no cobra estamina" % label)
	if has_focus:
		_check(is_equal_approx(Resources.get_resource_amount(actor, "focus"), focus), "%s: no cobra foco" % label)
	_check(Skills.get_cooldown_remaining(actor, skill_id) <= 0.0, "%s: sin cooldown" % label)
	_check(Combat.has_buff(actor, "precision_up") and Combat.has_buff(actor, "guaranteed_hit"),
		"%s: precision_up y guaranteed_hit sin consumir" % label)


## Buffs de tirada: si la acción se ejecutara, acertaría seguro y se consumirían.
func _prepare(actor: String) -> void:
	Combat.apply_buff(actor, {"buff_type": "precision_up", "value": 10.0, "expires_on": "use"})
	Combat.apply_buff(actor, {"buff_type": "guaranteed_hit", "expires_on": "use"})


func _request(actor: String, skill_id: String, target: String) -> int:
	_failures.clear()
	_executed.clear()
	var request_id: int = Combat.next_request_id()
	var data: Dictionary = {"actor": actor, "skill_id": skill_id, "target": target, "request_id": request_id}
	if actor == PLAYER:
		EventBus.combat_action_requested.emit(data)
	else:
		EventBus.execute_combat_action.emit(data)
	# Se espera siempre lo mismo: así se vería un segundo aviso.
	for i in ANSWER_FRAMES:
		await get_tree().process_frame
	return request_id


func _adversary(actor: String, target: String) -> bool:
	return Combat.call("_is_adversary", actor, target)


func _health(entity_id: String) -> float:
	return Resources.get_resource_amount(entity_id, "health")


func _healths() -> Dictionary:
	var result: Dictionary = {}
	for entity_id: String in COMBATANTS:
		result[entity_id] = _health(entity_id)
	return result


func _conditions() -> Dictionary:
	var result: Dictionary = {}
	for entity_id: String in COMBATANTS:
		result[entity_id] = Combat.get_visible_conditions(entity_id).duplicate()
	return result


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_failed(actor: String, reason: String, request_id: int) -> void:
	_failures.append([actor, reason, request_id])


func _on_executed(actor: String, _skill_id: String, _target: String, _result: Dictionary) -> void:
	_executed.append(actor)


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


## Arranca un combate nuevo (E1 y E2 contra el protagonista y la compañera), todos adyacentes.
func _start() -> void:
	await _reset()
	for entity_id: String in [E1, E2]:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id: String in [PLAYER, A1]:
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	var skills: Dictionary = {PLAYER: [LIGHT, SWEEP, ROCK, DODGE], A1: [LIGHT], E1: [ENEMY_HEAVY]}
	for entity_id: String in skills:
		for skill_id: String in skills[entity_id]:
			Skills.ensure_skill_instance(entity_id, skill_id)
			Skills.get_skill_instance(entity_id, skill_id).is_unlocked = true
			Skills.get_skill_instance(entity_id, skill_id).reset_cooldown()
	Combat.range_enforced_roles = ["player", "enemy", "companion"] as Array[String]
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
