extends Node
## Test M-2C A2: el alcance exigido al protagonista.
## La sección A mira los datos de PRODUCCIÓN. De la B en adelante fija range_enforced_roles a
## ["player"] (M-2D.3): prueba la exigencia al protagonista con independencia de a quién más se le
## exija en producción. No fija ai_movement_roles.
## Ejecutar: abrir test/iam2c_a2_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2c_a2*
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat
## (get("_board")), como en iam1c_combat_test. La arena y sus botones los cubren
## iam2b_arena_test e iam1c_arena_test; aquí solo se mira el aviso del alcance.

const RangeRulesScript = preload("res://core/combat/combat_range_rules.gd")
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const PLAYER: String = "player"
const E1: String = "iam2c_e1"
const E2: String = "iam2c_e2"
const E3: String = "iam2c_e3"
const A1: String = "iam2c_a1"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const LIGHT: String = "skill.attack.light"
const SWEEP: String = "skill.attack.sweep"
const ROCK: String = "skill.attack.throw_rock"
const DEFEND: String = "skill.combat.defend"
const FLEE: String = "skill.combat.flee"
const FRAME_LIMIT: int = 900
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const HOME: Vector2i = Vector2i(5, 5)
## A 12 casillas: ni moviéndose (3) queda nadie a alcance cuerpo a cuerpo.
const FAR: Vector2i = Vector2i(17, 5)

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _executed: Array[Dictionary] = []
var _ended: Array[String] = []
var _controller: Node = null
var _panel: CanvasLayer = null
var _vm: CombatArenaViewModel = null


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
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_executed.connect(_on_executed)
	EventBus.combat_ended.connect(_on_combat_ended)

	print("=== IA-M2C A2 TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	for skill_id: String in [SWEEP, ROCK]:
		Skills.ensure_skill_instance(PLAYER, skill_id)
		Skills.get_skill_instance(PLAYER, skill_id).is_unlocked = true
	Party.join_party(A1, ALLY_DEFINITION)
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)

	# Los turnos de IA los juegan los mismos nodos que en la escena de combate, sin demora.
	var context := CombatAIContext.new()
	context.set_seed(1000)
	var ai_nodes: Array[Node] = []
	for entity_id: String in [E1, E2, E3]:
		context.register_entity(entity_id)
		var enemy_ai := Node.new()
		enemy_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
		enemy_ai.set("enemy_id", entity_id)
		enemy_ai.set("ai_context", context)
		enemy_ai.set("decision_delay", 0.0)
		add_child(enemy_ai)
		ai_nodes.append(enemy_ai)
	context.register_entity(A1, false)
	var companion_ai := Node.new()
	companion_ai.set_script(preload("res://core/companions/companion_ai.gd"))
	companion_ai.set("companion_id", A1)
	companion_ai.set("ai_context", context)
	companion_ai.set("decision_delay", 0.0)
	add_child(companion_ai)
	ai_nodes.append(companion_ai)

	_test_a_production()
	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
	var only_player: Array[String] = ["player"]
	Combat.range_enforced_roles = only_player
	await _test_b_roles()
	await _test_c_out_of_range()
	await _test_d_ai_attacks_from_afar()
	await _test_e_defend()
	await _test_f_flee()
	await _test_g_notice()
	await _test_h_throw_rock()
	await _test_i_sweep_diagnostic()

	await _reset()
	Combat.range_enforced_roles = saved_range
	_controller.queue_free()
	for node: Node in ai_nodes:
		node.queue_free()
	EventBus.combat_action_failed.disconnect(_on_failed)
	EventBus.combat_action_executed.disconnect(_on_executed)
	EventBus.combat_ended.disconnect(_on_combat_ended)
	Party.leave_party(A1)
	for entity_id in [PLAYER, E1, E2, E3]:
		EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2C A2: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_failed(_actor: String, reason: String, _request_id: int) -> void:
	_failures.append(reason)


func _on_executed(actor: String, skill_id: String, target: String, result: Dictionary) -> void:
	# La distancia se anota en el momento del golpe.
	var far: bool = not target.is_empty() and CombatBoardState.distance(Combat.get_cell(actor), Combat.get_cell(target)) > 1
	_executed.append({"actor": actor, "skill_id": skill_id, "target": target, "result": result, "far": far})


func _on_combat_ended(result: String) -> void:
	_ended.append(result)


# ================================================================ pruebas

func _test_a_production() -> void:
	print("-- A: configuración de producción")
	var rules: Dictionary = RangeRulesScript.load_file()
	# M-2D.4 — sin lista exacta: vale antes y después de exigir el alcance a la compañera.
	_check(rules.ok and rules.enforced_for.has("player"), "range_rules.json: enforced_for incluye player")
	_check(Combat.range_enforced_roles == rules.enforced_for, "Combat lo tiene cargado")
	_check(Combat.ai_movement_roles == ["enemy", "companion"], "ai_movement_for == [enemy, companion]")


func _test_b_roles() -> void:
	print("-- B: a quién se le exige")
	await _start([E1])
	_check(Combat.is_range_enforced(PLAYER), "al protagonista sí")
	_check(not Combat.is_range_enforced(A1), "al compañero no")
	_check(not Combat.is_range_enforced(E1), "al enemigo no")


func _test_c_out_of_range() -> void:
	print("-- C: ataque del protagonista fuera de alcance")
	await _start([E1])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	var stamina: float = _stamina()
	_controller.request_target(E1)
	_clear()
	_controller.request_skill(LIGHT)   # lo mismo que pulsar la tecla de un botón apagado
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "rechazado con OUT_OF_RANGE %s" % str(_failures))
	_check(is_equal_approx(_stamina(), stamina), "sin coste")
	_check(await _wait_phase(SELECT), "el turno sigue siendo del jugador")
	_check(Combat.get_candidates(PLAYER).filter(func(c: Dictionary) -> bool: return not c.target_ids.is_empty()).is_empty(),
		"el protagonista no tiene candidatas ofensivas")
	_check(Combat.get_candidates(E1).any(func(c: Dictionary) -> bool: return c.target_ids == [PLAYER]), "el enemigo, a la misma distancia, sí")
	_check(Combat.get_candidates(A1).any(func(c: Dictionary) -> bool: return c.target_ids == [E1]), "el compañero también")


func _test_d_ai_attacks_from_afar() -> void:
	print("-- D: enemigo y compañero atacan de lejos en sus turnos")
	await _start([E1])
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	_clear()
	_controller.request_skill(DEFEND)
	var back: bool = await _wait_executed_then_select([E1, A1])
	_check(back, "las dos fases de IA terminan y vuelve el turno")
	for actor: String in [E1, A1]:
		_check(_executed.any(func(e: Dictionary) -> bool: return e.actor == actor and e.far),
			"%s ejecuta un ataque a más de 1 casilla" % actor)
	_check(not _failures.has("OUT_OF_RANGE"), "sin ningún OUT_OF_RANGE")


func _test_e_defend() -> void:
	print("-- E: Defender")
	await _start([E1])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	_controller.request_target(E1)
	var stamina: float = _stamina()
	var health: float = _health()
	_clear()
	_controller.request_skill(DEFEND)
	_check(Combat.get("_defense_module").is_defending, "se activa con el objetivo lejos")
	_check(_failures.is_empty(), "sin rechazo")
	_check(is_equal_approx(_stamina(), stamina), "activarlo no cuesta nada, como hasta ahora")
	# Un golpe mientras dura: es cuando Defender consume.
	Combat.call("_apply_damage", PLAYER, 20.0, false, E1)
	var spent: float = stamina - _stamina()
	var lost: float = health - _health()
	_check(spent > 0.0 and lost > 0.0 and spent > lost, "al recibir un golpe paga la mayor parte con stamina (%d) y el resto con PV (%d)" % [spent, lost])
	_check(await _wait_phase_left_and_back(), "el turno se cede y vuelve")
	_check(not Combat.get("_defense_module").is_defending, "la defensa expira al volver")


func _test_f_flee() -> void:
	print("-- F: Huir")
	await _start([E1])
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	_controller.request_target(E1)
	var stamina: float = _stamina()
	_clear()
	_controller.request_skill(FLEE)
	var escape: Object = Combat.get("_escape_module")
	_check(escape.is_escape_pending and escape.escape_threshold == 30, "queda pendiente, umbral 20 + 10 por enemigo")
	_check(_failures.is_empty() and is_equal_approx(_stamina(), stamina), "sin rechazo y sin coste al intentarlo")
	for i in FRAME_LIMIT:
		if not _ended.is_empty():
			break
		await get_tree().process_frame
	_check(_ended.size() == 1 and not escape.is_escape_pending, "se resuelve en el turno siguiente y el combate acaba %s" % str(_ended))
	_check(_stamina() < stamina, "y consume stamina (%d → %d)" % [stamina, _stamina()])

	await _start([E1])
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	_clear()
	_controller.request_skill(FLEE)
	Resources.set_resource(PLAYER, "stamina", 0.0)
	_check(await _wait_phase_left_and_back(), "sin stamina suficiente vuelve el turno")
	_check(_ended.is_empty() and GameLoop.is_in_combat() and not escape.is_escape_pending, "la huida falla y el combate sigue")


func _test_g_notice() -> void:
	print("-- G: el aviso «todavía no limita»")
	_panel = (load(PANEL_SCENE) as PackedScene).instantiate() as CanvasLayer
	add_child(_panel)
	_vm = _panel.get("_vm")
	await _start([E1])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: FAR, A1: Vector2i(0, 0)})
	await _frames(2)
	_panel.visible = true
	(_panel.get("_summary") as Control).visible = false
	Characters.get_character_state(PLAYER).loadout.skill_slots["attack_1"] = LIGHT
	_vm.set_range_hover("attack_1")
	_check(_vm.range_value > 0 and _vm.range_enforced, "el alcance de referencia figura como exigido")
	_check(not _tree_has_text(_panel, tr("COMBAT_RANGE_NOT_ENFORCED")), "el aviso no aparece")
	_vm.set_range_hover("")
	_panel.queue_free()
	_panel = null
	_vm = null
	await _frames(2)


## Alcance y área son cosas distintas: el alcance decide si la acción puede empezar (se mide
## contra el objetivo seleccionado); el área, quién la recibe (rivales a alcance del atacante).
func _test_h_throw_rock() -> void:
	print("-- H: throw_rock (AREA, alcance 3)")
	await _start([E1, E2, E3])
	_equip("iron_sword")
	# E1 a 3 (límite), E2 a 4 y pegado a E1, E3 a 2.
	_place({PLAYER: HOME, E1: Vector2i(8, 5), E2: Vector2i(9, 5), E3: Vector2i(5, 3), A1: Vector2i(0, 0)})
	var before: Array[float] = [_hp(E1), _hp(E2), _hp(E3)]
	var stamina: float = _stamina()
	_clear()
	_request(ROCK, E2)
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "objetivo a 4 → OUT_OF_RANGE, aunque haya otros a tiro")
	_check(_hp(E1) == before[0] and _hp(E2) == before[1] and _hp(E3) == before[2], "sin impactos")
	_check(is_equal_approx(_stamina(), stamina), "sin coste")
	_check(await _wait_phase(SELECT), "vuelve a la selección")
	Combat.apply_buff(PLAYER, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	_clear()
	_request(ROCK, E1)
	await _wait_answer()
	var hits: Array = _hit_ids()
	_check(_failures.is_empty() and hits.has(E1), "objetivo a 3 (el límite) → se ejecuta y le alcanza")
	_check(hits.has(E3), "el secundario a alcance resulta afectado")
	_check(not hits.has(E2) and _hp(E2) == before[1], "el área no amplía el alcance: el de 4 queda fuera %s" % str(hits))


func _test_i_sweep_diagnostic() -> void:
	print("-- I: Barrido (diagnóstico)")
	await _start([E1, E2, E3])
	_equip("great_axe")
	_place({PLAYER: HOME, E1: Vector2i(9, 5), E2: Vector2i(6, 5), E3: Vector2i(6, 6), A1: Vector2i(0, 0)})
	var before: float = _hp(E1)
	_clear()
	_request(SWEEP, E1)
	await _frames(3)
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "objetivo lejano → OUT_OF_RANGE")
	_check(await _wait_phase(SELECT), "vuelve a la selección")
	Combat.apply_buff(PLAYER, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	_clear()
	_request(SWEEP, E2)
	await _wait_answer()
	var hits: Array = _hit_ids()
	print("  INFO  Barrido con alcance %d golpea a %s" % [Combat.get_attack_range(PLAYER, SWEEP), str(hits)])
	_check(hits.has(E2) and hits.has(E3) and not hits.has(E1) and _hp(E1) == before, "solo a los que están a alcance del arma")


# ================================================================ utilidades

func _request(skill_id: String, target: String) -> void:
	EventBus.combat_action_requested.emit({"actor": PLAYER, "skill_id": skill_id, "target": target, "request_id": Combat.next_request_id()})


func _clear() -> void:
	_failures.clear()
	_executed.clear()
	_ended.clear()


func _hit_ids() -> Array:
	var ids: Array = []
	for entry: Dictionary in _executed:
		if entry.actor == PLAYER:
			for hit: Dictionary in entry.result.get("hits", []):
				ids.append(hit["target"])
	return ids


func _hp(entity_id: String) -> float:
	return Resources.get_resource_amount(entity_id, "health")


func _health() -> float:
	return _hp(PLAYER)


func _stamina() -> float:
	return Resources.get_resource_amount(PLAYER, "stamina")


func _equip(item_id: String) -> void:
	if not Inventory.has_item(PLAYER, item_id):
		Inventory.add_item(PLAYER, item_id, 1)
	if not Equipment.equip_item(PLAYER, item_id):
		_check(false, "no se pudo equipar %s" % item_id)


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
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Combate real, con los datos de producción, en el turno del protagonista.
func _start(enemy_ids: Array) -> void:
	await _reset()
	for entity_id: String in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id: String in [PLAYER, A1]:
		if not Resources.has_entity(entity_id):
			continue
		for resource_id: String in ["health", "stamina"]:
			Resources.set_resource(entity_id, resource_id, Resources.get_resource_state(entity_id, resource_id).max_effective)
	var typed: Array[String] = []
	typed.assign(enemy_ids)
	_clear()
	GameLoop.start_combat(typed)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _wait_phase_left_and_back() -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() != SELECT:
			break
		await get_tree().process_frame
	return await _wait_phase(SELECT)


func _wait_executed_then_select(actors: Array) -> bool:
	for i in FRAME_LIMIT:
		var done: bool = actors.all(func(a: String) -> bool: return _executed.any(func(e: Dictionary) -> bool: return e.actor == a))
		if done and GameLoop.get_current_phase() == SELECT:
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


func _tree_has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).is_visible_in_tree() and (node as Label).text.contains(text):
		return true
	for child in node.get_children():
		if _tree_has_text(child, text):
			return true
	return false
