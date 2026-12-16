extends Node
## Test M-1C (B1): el alcance dentro de CombatSystem, con combates reales sin interfaz ni IA —
## cálculo, geometría, y los tres puntos de aplicación con el alcance sin exigir y exigido
## (Combat.range_enforced_roles lo fija la prueba y lo restaura al acabar).
## Ejecutar: abrir test/iam1c_combat_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam1c*
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat
## (get("_board")), como en iam1b_combat_test.
## La sección A provoca a propósito dos push_error de «no tiene alcance».

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam1c_e1"
const E2: String = "iam1c_e2"
const E3: String = "iam1c_e3"
const A1: String = "iam1c_a1"
const LIGHT: String = "skill.attack.light"
const SWEEP: String = "skill.attack.sweep"
const ROCK: String = "skill.attack.throw_rock"
const THRUST: String = "skill.attack.precise_thrust"
const AIMED: String = "skill.attack.aimed_shot"
const DODGE: String = "skill.combat.dodge"
const ENEMY_BASIC: String = "skill.enemy.basic_attack"
const FRAME_LIMIT: int = 600
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
## Casilla del protagonista en las pruebas de distancia.
const HOME: Vector2i = Vector2i(5, 5)

## Tablero que cuenta las consultas: sirve para demostrar que no se le pregunta nada.
class SpyBoard extends CombatBoardState:
	var queries: int = 0
	func has(entity_id: String) -> bool:
		queries += 1
		return super(entity_id)
	func cell_of(entity_id: String) -> Vector2i:
		queries += 1
		return super(entity_id)
	func placed_ids() -> Array[String]:
		queries += 1
		return super()
	func occupant_at(cell: Vector2i) -> String:
		queries += 1
		return super(cell)


var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _executed: Array[Dictionary] = []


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

	print("=== IA-M1C (combate) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	for skill_id: String in [SWEEP, ROCK, THRUST, AIMED]:
		Skills.ensure_skill_instance(PLAYER, skill_id)
		Skills.get_skill_instance(PLAYER, skill_id).is_unlocked = true
	Party.join_party(A1, ALLY_DEFINITION)

	await _test_a_attack_range()
	await _test_b_geometry()
	await _test_c_targets_in_range()
	_test_d_roles()
	await _test_e_not_enforced()
	await _test_f_enforced_single()
	await _test_g_enforced_sweep()
	await _test_h_enforced_area()
	await _test_i_candidates()
	await _test_j_other_roles()
	await _test_k_no_combat_or_board()

	Combat.range_enforced_roles = saved_roles
	await _reset()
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
	print("=== IA-M1C (combate): %d OK, %d fallos ===" % [_passed, _failed])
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


func _on_executed(actor: String, skill_id: String, _target: String, result: Dictionary) -> void:
	_executed.append({"actor": actor, "skill_id": skill_id, "result": result})


# ================================================================ pruebas

func _test_a_attack_range() -> void:
	print("-- A: get_attack_range")
	await _start([E1])
	_equip("")
	_check(Combat.get_attack_range(PLAYER, LIGHT) == 1, "Ataque ligero sin arma = unarmed_range (1)")
	_check(Combat.get_attack_range(PLAYER, THRUST) == 0, "una técnica sin arma no tiene fuente: 0 (con push_error)")
	for pair: Array in [["iron_sword", 1], ["enchanted_spear", 2], ["shortbow", 8], ["javelin", 4], ["great_axe", 1]]:
		_equip(pair[0])
		_check(Combat.get_attack_range(PLAYER, LIGHT) == pair[1], "con %s = %d" % pair)
	_equip("enchanted_spear")
	_check(Combat.get_attack_range(PLAYER, THRUST) == 2, "una técnica hereda del arma (Estocada con lanza = 2)")
	_equip("shortbow")
	_check(Combat.get_attack_range(PLAYER, AIMED) == 8, "una técnica de arco hereda 8")
	_check(Combat.get_attack_range(PLAYER, ROCK) == 3, "el alcance propio manda sobre el arma (piedra con arco = 3)")
	_check(Combat.get_attack_range(E1, ENEMY_BASIC) == 1, "habilidad de enemigo = su range_cells")
	_check(Combat.get_attack_range(E1, LIGHT) == 0, "quien no empuña armas no hereda ni usa el puño: 0 (con push_error)")


func _test_b_geometry() -> void:
	print("-- B: is_in_range")
	await _start([E1])
	_equip("enchanted_spear")
	var cases: Array = [
		[Vector2i(7, 5), true, "a la distancia exacta (2, recta)"],
		[Vector2i(6, 5), true, "una menos (1)"],
		[Vector2i(8, 5), false, "una más (3)"],
		[Vector2i(7, 7), true, "diagonal pura a 2: la diagonal cuenta 1"],
		[Vector2i(6, 7), true, "salto de caballo (1,2): Chebyshev 2"],
		[Vector2i(8, 8), false, "diagonal pura a 3"],
		[Vector2i(3, 3), true, "diagonal hacia atrás a 2"],
	]
	for case: Array in cases:
		_place({PLAYER: HOME, E1: case[0]})
		_check(Combat.is_in_range(PLAYER, LIGHT, E1) == case[1], case[2])
	_place({PLAYER: HOME, E1: Vector2i(7, 5), A1: Vector2i(6, 5)})
	_check(Combat.is_in_range(PLAYER, LIGHT, E1), "una ficha en medio no bloquea (sin línea de visión)")
	_place({E1: Vector2i(6, 5)})
	_check(not Combat.is_in_range(PLAYER, LIGHT, E1), "sin casilla del atacante → false")
	_place({PLAYER: HOME})
	_check(not Combat.is_in_range(PLAYER, LIGHT, E1), "sin casilla del objetivo → false")


func _test_c_targets_in_range() -> void:
	print("-- C: get_targets_in_range")
	await _start([E1, E2, E3])
	for weapon: String in ["iron_sword", "enchanted_spear", "javelin", "shortbow"]:
		_equip(weapon)
		_place({PLAYER: HOME, E1: Vector2i(6, 5), E2: Vector2i(9, 7), E3: Vector2i(13, 5)})
		var expected: Array[String] = []
		for enemy_id: String in Combat.call("_get_opponents", PLAYER):
			if Combat.is_in_range(PLAYER, LIGHT, enemy_id):
				expected.append(enemy_id)
		_check(Combat.get_targets_in_range(PLAYER, LIGHT) == expected, "%s: coincide con is_in_range sobre _get_opponents %s" % [weapon, str(expected)])
	_equip("iron_sword")
	_check(Combat.get_targets_in_range(PLAYER, LIGHT) == [E1], "con espada solo el adyacente")
	_equip("shortbow")
	_check(Combat.get_targets_in_range(PLAYER, LIGHT).size() == 3, "con arco (8) los tres")


func _test_d_roles() -> void:
	print("-- D: is_range_enforced")
	var table: Array = [
		[[], false, false, false],
		[["player"], true, false, false],
		[["companion"], false, true, false],
		[["enemy"], false, false, true],
		[["player", "companion", "enemy"], true, true, true],
	]
	for row: Array in table:
		_enforce(row[0])
		_check(Combat.is_range_enforced(PLAYER) == row[1] and Combat.is_range_enforced(A1) == row[2] and Combat.is_range_enforced(E1) == row[3],
			"%s → jugador %s, compañero %s, enemigo %s" % [str(row[0]), row[1], row[2], row[3]])
	_enforce([])


func _test_e_not_enforced() -> void:
	print("-- E: enforced_for vacío (producción)")
	await _start([E1, E2, E3])
	_enforce([])
	_equip("great_axe")
	_place({PLAYER: HOME, E1: Vector2i(6, 5), E2: Vector2i(6, 6), E3: Vector2i(6, 4)})
	var near_candidates: Array = Combat.get_candidates(PLAYER)
	_place({PLAYER: HOME, E1: Vector2i(17, 0), E2: Vector2i(17, 9), E3: Vector2i(16, 5)})
	var far_candidates: Array = Combat.get_candidates(PLAYER)
	_check(not near_candidates.is_empty() and near_candidates == far_candidates, "get_candidates es idéntico con los enemigos pegados o en la otra punta")

	var real: CombatBoardState = Combat.get("_board")
	var spy: SpyBoard = SpyBoard.new()
	spy.load_layout()
	Combat.set("_board", spy)
	Combat.get_candidates(PLAYER)
	_check(spy.queries == 0, "get_candidates del jugador no consulta el tablero")
	Combat.get_candidates(A1)
	Combat.get_candidates(E1)
	_check(spy.queries == 0, "ni el de un compañero ni el de un enemigo")
	var sweep_def: SkillDefinition = Skills.get_skill_definition(SWEEP)
	var rock_def: SkillDefinition = Skills.get_skill_definition(ROCK)
	var multi: Dictionary = Combat.call("_get_hit_targets", PLAYER, E1, sweep_def)
	var area: Dictionary = Combat.call("_get_hit_targets", PLAYER, E1, rock_def)
	_check(spy.queries == 0, "el pool de MULTI_ENEMY y de AREA no consulta el tablero")
	_check(area.targets == GameLoop.get_active_enemies(), "AREA sigue golpeando a todos los enemigos activos")
	_check(multi.pool_size == 3, "MULTI_ENEMY sigue saliendo de los tres")
	Combat.estimate_damage(PLAYER, E1, SWEEP)
	_check(spy.queries == 0, "las estimaciones tampoco")
	var block: String = Combat.call("_range_block_reason", PLAYER, sweep_def, E1)
	_check(block == "" and spy.queries == 0, "la validación de la acción tampoco")
	Combat.set("_board", real)

	_failures.clear()
	_executed.clear()
	var stamina: float = Resources.get_resource_amount(PLAYER, "stamina")
	_request(PLAYER, LIGHT, E1)
	await _wait_frames_until_answer()
	_check(_failures.is_empty(), "un ataque de espada/hacha a 12 casillas no se rechaza")
	_check(_executed.size() >= 1 and _executed[0].actor == PLAYER and _executed[0].skill_id == LIGHT, "se ejecuta")
	_check(Resources.get_resource_amount(PLAYER, "stamina") < stamina, "y cobra su coste, como siempre")


func _test_f_enforced_single() -> void:
	print("-- F: exigido al jugador, un objetivo")
	await _start([E1])
	_enforce(["player"])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: Vector2i(7, 5)})
	_failures.clear()
	_executed.clear()
	var stamina: float = Resources.get_resource_amount(PLAYER, "stamina")
	_request(PLAYER, LIGHT, E1)
	await _wait_frames_until_answer()
	_check(_failures == ["OUT_OF_RANGE"], "a 2 con espada → OUT_OF_RANGE")
	_check(_executed.is_empty(), "no se ejecuta")
	_check(is_equal_approx(Resources.get_resource_amount(PLAYER, "stamina"), stamina), "no cobra coste")
	_check(Skills.get_cooldown_remaining(PLAYER, LIGHT) <= 0.0, "ni deja cooldown")
	_check(await _wait_phase(SELECT), "el jugador vuelve a PLAYER_ACTION_SELECT")

	_place({E1: Vector2i(6, 5)})
	_failures.clear()
	_request(PLAYER, LIGHT, E1)
	await _wait_frames_until_answer()
	_check(_failures == ["NO_ATTACKER_CELL"], "protagonista sin casilla → NO_ATTACKER_CELL")
	_check(is_equal_approx(Resources.get_resource_amount(PLAYER, "stamina"), stamina), "sin cobrar coste")
	_check(await _wait_phase(SELECT), "y vuelve a PLAYER_ACTION_SELECT")

	_place({PLAYER: HOME})
	_failures.clear()
	_request(PLAYER, LIGHT, E1)
	await _wait_frames_until_answer()
	_check(_failures == ["OUT_OF_RANGE"], "objetivo sin casilla → OUT_OF_RANGE")
	_check(await _wait_phase(SELECT), "y vuelve a PLAYER_ACTION_SELECT")

	var dodge_def: SkillDefinition = Skills.get_skill_definition(DODGE)
	_place({E1: Vector2i(17, 9)})
	_check(Combat.call("_range_block_reason", PLAYER, dodge_def, "") == "", "a una skill SELF no se le aplica, ni sin casilla")

	_place({PLAYER: HOME, E1: Vector2i(6, 6)})
	_failures.clear()
	_executed.clear()
	_request(PLAYER, LIGHT, E1)
	await _wait_frames_until_answer()
	_check(_failures.is_empty() and _executed.size() >= 1 and _executed[0].skill_id == LIGHT, "en diagonal a 1 se ejecuta")
	_check(Resources.get_resource_amount(PLAYER, "stamina") < stamina, "y cobra el coste")


func _test_g_enforced_sweep() -> void:
	print("-- G: exigido al jugador, sweep (MULTI_ENEMY)")
	await _start([E1, E2, E3])
	_enforce(["player"])
	_equip("great_axe")
	_place({PLAYER: HOME, E1: Vector2i(9, 5), E2: Vector2i(6, 5), E3: Vector2i(6, 6)})
	_failures.clear()
	_executed.clear()
	var stamina: float = Resources.get_resource_amount(PLAYER, "stamina")
	_request(PLAYER, SWEEP, E1)
	await _wait_frames_until_answer()
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "objetivo elegido fuera de alcance, con otros dentro → OUT_OF_RANGE")
	_check(is_equal_approx(Resources.get_resource_amount(PLAYER, "stamina"), stamina) and Skills.get_cooldown_remaining(PLAYER, SWEEP) <= 0.0, "sin coste ni cooldown")
	_check(await _wait_phase(SELECT), "vuelve a PLAYER_ACTION_SELECT")

	var sweep_def: SkillDefinition = Skills.get_skill_definition(SWEEP)
	var hit: Dictionary = Combat.call("_get_hit_targets", PLAYER, E2, sweep_def)
	var targets: Array = hit.targets
	_check(targets == [E2, E3] and hit.pool_size == 2, "con el elegido dentro, el pool son solo los dos adyacentes")

	# Tres a alcance: manda max_targets del .tres.
	var max_targets: int = 2
	for effect: Dictionary in sweep_def.effects:
		if String(effect.get("type", "")).to_lower() == "damage":
			max_targets = int(effect.get("max_targets", 2))
			break
	_place({PLAYER: HOME, E1: Vector2i(4, 5), E2: Vector2i(6, 5), E3: Vector2i(6, 6)})
	hit = Combat.call("_get_hit_targets", PLAYER, E2, sweep_def)
	_check(hit.pool_size == 3 and hit.targets.size() == mini(3, max_targets) and hit.targets[0] == E2, "con tres a alcance respeta max_targets (%d), el elegido primero" % max_targets)

	# Ejecución real, con acierto garantizado: el que está lejos no recibe nada.
	_place({PLAYER: HOME, E1: Vector2i(9, 5), E2: Vector2i(6, 5), E3: Vector2i(6, 6)})
	var far_health: float = Resources.get_resource_amount(E1, "health")
	Combat.apply_buff(PLAYER, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	_failures.clear()
	_executed.clear()
	_request(PLAYER, SWEEP, E2)
	await _wait_frames_until_answer()
	var hit_ids: Array = []
	if not _executed.is_empty():
		for entry: Dictionary in _executed[0].result.get("hits", []):
			hit_ids.append(entry["target"])
	var far_hit: bool = hit_ids.has(E1)
	_check(_failures.is_empty() and not _executed.is_empty(), "sweep con el elegido dentro se ejecuta")
	_check(not hit_ids.is_empty() and not far_hit and hit_ids.has(E2), "golpea a los de alcance y no al lejano %s" % str(hit_ids))
	_check(is_equal_approx(Resources.get_resource_amount(E1, "health"), far_health), "el lejano conserva sus PV")


func _test_h_enforced_area() -> void:
	print("-- H: exigido al jugador, throw_rock (AREA, alcance 3)")
	await _start([E1, E2, E3])
	_enforce(["player"])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: Vector2i(8, 8), E2: Vector2i(9, 5), E3: Vector2i(5, 2)})
	var rock_def: SkillDefinition = Skills.get_skill_definition(ROCK)
	var hit: Dictionary = Combat.call("_get_hit_targets", PLAYER, E1, rock_def)
	_check(hit.targets == [E1, E3], "AREA golpea a los de distancia ≤ 3 y no al de 4")
	var estimate: Dictionary = Combat.estimate_damage(PLAYER, E1, ROCK)
	_check(estimate.targets == [E1, E3] and not estimate.per_target.has(E2), "la estimación usa el mismo pool")
	_failures.clear()
	_executed.clear()
	_request(PLAYER, ROCK, E2)
	await _wait_frames_until_answer()
	_check(_failures == ["OUT_OF_RANGE"] and _executed.is_empty(), "AREA con el objetivo elegido fuera de alcance → OUT_OF_RANGE")


func _test_i_candidates() -> void:
	print("-- I: get_candidates")
	await _start([E1, E2, E3])
	_equip("iron_sword")
	_place({PLAYER: HOME, E1: Vector2i(6, 5), E2: Vector2i(8, 5), E3: Vector2i(15, 5), A1: Vector2i(3, 3)})
	_enforce([])
	var free_player: Array = Combat.get_candidates(PLAYER)
	var free_ally: Array = Combat.get_candidates(A1)
	var free_enemy: Array = Combat.get_candidates(E3)
	_enforce(["player"])
	var bound_player: Array = Combat.get_candidates(PLAYER)
	_check(_targets_of(free_player, LIGHT) == [E1, E2, E3], "sin exigir: Ataque ligero contra los tres")
	_check(_targets_of(bound_player, LIGHT) == [E1], "exigido: Ataque ligero solo contra el adyacente")
	_check(_targets_of(bound_player, ROCK) == [E1, E2], "exigido: la piedra, contra los dos a ≤ 3")
	var all_ok: bool = true
	for candidate: Dictionary in bound_player:
		if not candidate.target_ids.is_empty():
			all_ok = all_ok and Combat.is_in_range(PLAYER, candidate.action_id, candidate.target_ids[0])
	_check(all_ok, "ninguna candidata con objetivo está fuera de alcance")
	_check(_self_ids(bound_player) == _self_ids(free_player), "las candidatas SELF no cambian")
	_check(Combat.get_candidates(A1) == free_ally, "las del compañero son idénticas")
	_check(Combat.get_candidates(E3) == free_enemy, "las del enemigo son idénticas")


func _test_j_other_roles() -> void:
	print("-- J: con solo el jugador sometido, compañeros y enemigos siguen igual")
	await _start([E1])
	_enforce(["player"])
	_place({PLAYER: HOME, E1: Vector2i(17, 9), A1: Vector2i(0, 0)})
	var light_def: SkillDefinition = Skills.get_skill_definition(LIGHT)
	var basic_def: SkillDefinition = Skills.get_skill_definition(ENEMY_BASIC)
	_check(Combat.call("_range_block_reason", A1, light_def, E1) == "", "el compañero puede atacar de lejos")
	_check(Combat.call("_range_block_reason", E1, basic_def, PLAYER) == "", "el enemigo puede atacar de lejos")
	_enforce(["companion"])
	_check(Combat.call("_range_block_reason", A1, light_def, E1) == "OUT_OF_RANGE", "activando 'companion', el compañero sí queda sometido")
	_enforce(["enemy"])
	_check(Combat.call("_range_block_reason", E1, basic_def, PLAYER) == "OUT_OF_RANGE", "activando 'enemy', el enemigo sí")
	var pool: Array = Combat.call("_get_hit_pool", E1, ENEMY_BASIC)
	_check(pool.is_empty(), "y su pool se filtra igual")


func _test_k_no_combat_or_board() -> void:
	print("-- K: fuera de combate o sin tablero")
	await _start([E1, E2])
	_enforce(["player"])
	_equip("iron_sword")
	var light_def: SkillDefinition = Skills.get_skill_definition(LIGHT)
	var sweep_def: SkillDefinition = Skills.get_skill_definition(SWEEP)
	_place({})
	_check(Combat.call("_range_block_reason", PLAYER, light_def, E1) == "", "en combate pero con el tablero vacío: no se rechaza")
	var hit: Dictionary = Combat.call("_get_hit_targets", PLAYER, E1, sweep_def)
	_check(hit.pool_size == 2, "…ni se filtra el pool")
	_check(_targets_of(Combat.get_candidates(PLAYER), LIGHT) == [E1, E2], "…ni las candidatas")
	await _reset()
	_place({PLAYER: HOME, E1: Vector2i(17, 9)})
	_check(Combat.is_range_enforced(PLAYER) and not GameLoop.is_in_combat(), "rol activado, sin combate")
	_check(Combat.call("_range_block_reason", PLAYER, light_def, E1) == "", "sin combate no se rechaza aunque haya casillas lejanas")
	(Combat.get("_board") as CombatBoardState).reset()
	_enforce([])


# ================================================================ ayudas

func _enforce(roles: Array) -> void:
	var typed: Array[String] = []
	typed.assign(roles)
	Combat.range_enforced_roles = typed


## Deja en el tablero exactamente estas fichas, en estas casillas.
func _place(cells: Dictionary) -> void:
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s en %s" % [entity_id, str(cells[entity_id])])


func _equip(item_id: String) -> void:
	Equipment.unequip_slot(PLAYER, "weapon")
	if item_id.is_empty():
		return
	Inventory.add_item(PLAYER, item_id, 1)
	if not Equipment.equip_item(PLAYER, item_id):
		_check(false, "no se pudo equipar %s" % item_id)


func _request(actor: String, skill_id: String, target: String) -> void:
	EventBus.combat_action_requested.emit({"actor": actor, "skill_id": skill_id, "target": target, "request_id": Combat.next_request_id()})


func _wait_frames_until_answer() -> void:
	for i in FRAME_LIMIT:
		if not _failures.is_empty() or not _executed.is_empty():
			return
		await get_tree().process_frame


func _targets_of(candidates: Array, skill_id: String) -> Array:
	var targets: Array = []
	for candidate: Dictionary in candidates:
		if candidate.action_id == skill_id and not candidate.target_ids.is_empty():
			targets.append(candidate.target_ids[0])
	return targets


func _self_ids(candidates: Array) -> Array:
	var ids: Array = []
	for candidate: Dictionary in candidates:
		if candidate.target_ids.is_empty():
			ids.append(candidate.action_id)
	return ids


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


## Arranca un combate real, sin alcance exigido, y espera a que el jugador pueda actuar.
func _start(enemy_ids: Array) -> void:
	await _reset()
	_enforce([])
	for entity_id: String in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id: String in [PLAYER, A1]:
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
