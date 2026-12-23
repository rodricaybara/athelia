extends Node
## Test M-2A: movimiento de enemigos y compañeros dentro de CombatSystem, con combates reales
## sin interfaz — request_move por actor y turno, presupuesto, get_offensive_ranges, el paso de
## movimiento del AIDecisionRunner (apagado y encendido), combate completo con EnemyAI y
## telemetría. Los interruptores los fija la prueba y los restaura al acabar.
## Ejecutar: abrir test/iam2a_combat_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2a*
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat
## (get("_board")), como en iam1b_combat_test.

const TMP_DIR: String = "user://logs/iam2a_test_tmp"
const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR_DEFINITION: String = "telmori_warrior_base"
const WOLF_DEFINITION: String = "telmori_wolf_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2a_e1"
const E2: String = "iam2a_e2"
const E3: String = "iam2a_e3"
const E4: String = "iam2a_e4"
const WOLF: String = "iam2a_wolf"
const A1: String = "iam2a_a1"
const LIGHT: String = "skill.attack.light"
const ROCK: String = "skill.attack.throw_rock"
const THRUST: String = "skill.attack.precise_thrust"
const AIMED: String = "skill.attack.aimed_shot"
const DODGE: String = "skill.combat.dodge"
const DEFEND: String = "skill.enemy.defend"
const FRAME_LIMIT: int = 600
const COMBAT_FRAME_LIMIT: int = 40000
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
const HOME: Vector2i = Vector2i(2, 5)

var _passed: int = 0
var _failed: int = 0
## Lo observado en el bus, en orden: "move …", "decision …", "request …".
var _log: Array[String] = []
var _requests: Array[Dictionary] = []
var _decisions: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _overlap: String = ""
var _auto_pass: bool = false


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
	EventBus.ai_decision_made.connect(_on_decision)
	EventBus.combat_action_requested.connect(_on_requested)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.turn_phase_changed.connect(_on_phase)

	print("=== IA-M2A (combate) TEST ===")
	check_production_data()
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	for skill_id: String in [LIGHT, ROCK, THRUST, AIMED, DODGE]:
		Skills.ensure_skill_instance(PLAYER, skill_id)
		Skills.get_skill_instance(PLAYER, skill_id).is_unlocked = true

	await _test_a_request_move_enemy()
	await _test_b_request_move_companion()
	await _test_c_player_unchanged()
	await _test_d_budget()
	await _test_e_offensive_ranges()
	await _test_f_switch_off()
	await _test_g_switch_on()
	await _test_h_separate_switches()
	await _test_i_no_decision_after_wait()
	await _test_j_full_combat()
	await _test_k_telemetry()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.ai_decision_made.disconnect(_on_decision)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.turn_phase_changed.disconnect(_on_phase)
	for entity_id in [PLAYER, E1, E2, E3, E4, WOLF]:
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
	print("=== IA-M2A (combate): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func check_production_data() -> void:
	_check(Combat.ai_movement_roles == ["enemy", "companion"], "producción: ai_movement_for es [enemy, companion] (M-2C A1b)")


# ================================================================ observadores

func _on_moved(entity_id: String, from: Vector2i, to: Vector2i, _path: Array[Vector2i], cost: int, _left: int) -> void:
	_log.append("move %s %s→%s (%d)" % [entity_id, from, to, cost])
	var seen: Dictionary = {}
	var board: CombatBoardState = Combat.get_board_snapshot()
	for id in board.placed_ids():
		var cell: Vector2i = board.cell_of(id)
		if seen.has(cell):
			_overlap = "%s y %s en %s" % [seen[cell], id, cell]
		seen[cell] = id


func _on_decision(event: Dictionary) -> void:
	_decisions.append(event.duplicate(true))
	_log.append("decision #%s %s %s → %s" % [event.get("decision_seq"), event.get("actor_id"), event.get("skill_id", "-"), event.get("chosen_id", "-")])


func _on_requested(data: Dictionary) -> void:
	_requests.append(data.duplicate(true))
	_log.append("request %s %s → %s" % [data.get("actor"), data.get("skill_id"), data.get("target", "")])


func _on_completed(result: Dictionary) -> void:
	_completed.append(result.duplicate(true))


func _on_phase(phase: int) -> void:
	if _auto_pass and phase == SELECT:
		GameLoop.end_player_turn_from_special_action.call_deferred()


func _clear_observed() -> void:
	_log.clear()
	_requests.clear()
	_decisions.clear()
	_completed.clear()
	_overlap = ""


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


## Combate real parado en el turno del protagonista. `enemies`: {id: definición}.
func _start(enemies: Dictionary, with_ally: bool = false) -> void:
	await _reset()
	_roles([], [])
	if with_ally:
		Party.join_party(A1, ALLY_DEFINITION)
	var typed: Array[String] = []
	for entity_id: String in enemies:
		_register(entity_id, enemies[entity_id])
		typed.append(entity_id)
	var allies: Array[String] = [PLAYER]
	if with_ally:
		allies.append(A1)
	for entity_id in allies:
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	_equip("")
	GameLoop.start_combat(typed)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: el protagonista no llegó a poder actuar")
	_clear_observed()


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


## El protagonista pasa: empieza el turno del primer compañero o enemigo. Sin nodos de IA, ese
## turno se queda abierto hasta que la prueba lo resuelva.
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


func _equip(item_id: String) -> void:
	Equipment.unequip_slot(PLAYER, "weapon")
	if item_id.is_empty():
		return
	Inventory.add_item(PLAYER, item_id, 1)
	if not Equipment.equip_item(PLAYER, item_id):
		_check(false, "no se pudo equipar %s" % item_id)


func _close_turn(actor_id: String) -> void:
	EventBus.combat_action_completed.emit({"actor": actor_id, "skipped": true})


func _runner(actor_id: String, seed_value: int = 11) -> AIDecisionRunner:
	var context := CombatAIContext.new()
	context.set_seed(seed_value)
	context.register_entity(actor_id, actor_id != A1)
	var runner := AIDecisionRunner.new()
	runner.setup(actor_id, context, "test")
	return runner


func _reason(entity_id: String, cell: Vector2i) -> String:
	var result: Dictionary = Combat.request_move(entity_id, cell)
	return "OK" if result["ok"] else String(result["reason"])


# ================================================================ A — request_move de un enemigo

func _test_a_request_move_enemy() -> void:
	print("-- A: request_move de un enemigo")
	await _start({E1: WARRIOR_DEFINITION, E2: WARRIOR_DEFINITION})
	var first: String = GameLoop.get_active_enemies()[0]
	var second: String = GameLoop.get_active_enemies()[1]
	_place({PLAYER: HOME, first: Vector2i(12, 5), second: Vector2i(15, 8)})
	_check(_reason(first, Vector2i(11, 5)) == "NOT_ENABLED", "lista vacía → NOT_ENABLED")
	_roles(["companion"], [])
	_check(_reason(first, Vector2i(11, 5)) == "NOT_ENABLED", "solo compañeros habilitados → un enemigo sigue en NOT_ENABLED")
	_roles(["enemy"], [])
	_check(_reason(first, Vector2i(11, 5)) == "NOT_YOUR_TURN", "en el turno del protagonista → NOT_YOUR_TURN")
	# Su turno ha «empezado» pero la fase sigue siendo la del protagonista.
	EventBus.enemy_turn_started.emit(first)
	_check(_reason(first, Vector2i(11, 5)) == "WRONG_PHASE", "es su turno pero la fase no es la suya → WRONG_PHASE")
	EventBus.combat_action_completed.emit({"actor": first, "request_id": -999})
	await _start({E1: WARRIOR_DEFINITION, E2: WARRIOR_DEFINITION})
	first = GameLoop.get_active_enemies()[0]
	second = GameLoop.get_active_enemies()[1]
	_roles(["enemy"], [])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, first: Vector2i(12, 5), second: Vector2i(15, 8)})
	_check(Combat.is_ai_turn_of(first) and not Combat.is_ai_turn_of(second), "Combat sabe quién está actuando")
	_check(_reason(second, Vector2i(14, 8)) == "NOT_YOUR_TURN", "otro enemigo, durante el turno del primero → NOT_YOUR_TURN")
	_check(_reason(first, Vector2i(18, 5)) == "OUT_OF_BOARD", "fuera del tablero → OUT_OF_BOARD")
	_check(_reason(first, HOME) == "OCCUPIED", "casilla del protagonista → OCCUPIED")
	_check(_reason(first, Vector2i(12, 5)) == "UNREACHABLE", "su propia casilla → UNREACHABLE")
	var budget: int = Combat.get_movement_left(first)
	_check(budget > 0 and budget == Combat.get_movement_points(first), "tiene get_movement_points (%d) al empezar su turno" % budget)
	_check(_reason(first, Vector2i(12 - budget - 1, 5)) == "NO_BUDGET", "a un paso más de lo que tiene → NO_BUDGET")
	_check(_log.is_empty(), "ningún rechazo mueve ni emite")
	var result: Dictionary = Combat.request_move(first, Vector2i(11, 5))
	_check(result["ok"], "movimiento válido")
	_check(Combat.get_cell(first) == Vector2i(11, 5) and _log.size() == 1, "cambia de casilla y emite combatant_moved una vez")
	_check(Combat.get_movement_left(first) == budget - 1, "descuenta el coste")
	_check(_reason(first, Vector2i(11 - budget, 5)) == "NO_BUDGET", "un segundo movimiento solo dispone de lo que queda (R11)")
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	board.place(PLAYER, HOME)
	_check(_reason(first, Vector2i(10, 5)) == "NO_CELL", "sin casilla → NO_CELL")
	var index: int = 0
	board.place(first, Vector2i(0, 0))
	for cell in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		board.place("muro%d" % index, cell)
		index += 1
	_check(_reason(first, Vector2i(2, 0)) == "UNREACHABLE", "encerrado → UNREACHABLE")


# ================================================================ B — compañero

func _test_b_request_move_companion() -> void:
	print("-- B: request_move de un compañero")
	await _start({E1: WARRIOR_DEFINITION}, true)
	_roles(["enemy"], [])
	_check(_reason(A1, Vector2i(4, 4)) == "NOT_ENABLED", "solo enemigos habilitados → un compañero da NOT_ENABLED")
	_roles(["companion"], [])
	_check(_reason(A1, Vector2i(4, 4)) == "NOT_YOUR_TURN", "antes de su turno → NOT_YOUR_TURN")
	await _pass_to(COMPANION_PHASE)
	_place({PLAYER: HOME, A1: Vector2i(3, 3), E1: Vector2i(15, 3)})
	var budget: int = Combat.get_movement_left(A1)
	_check(budget > 0 and budget == Combat.get_movement_points(A1), "el compañero recibe presupuesto al empezar su turno (%d)" % budget)
	_check(_reason(A1, HOME) == "OCCUPIED", "casilla ocupada → OCCUPIED")
	_check(_reason(A1, Vector2i(3 + budget + 1, 3)) == "NO_BUDGET", "demasiado lejos → NO_BUDGET")
	_check(Combat.request_move(A1, Vector2i(4, 3))["ok"] and Combat.get_cell(A1) == Vector2i(4, 3), "movimiento válido")
	_check(_reason(E1, Vector2i(14, 3)) == "NOT_ENABLED", "el enemigo sigue sin poder moverse")
	EventBus.companion_action_completed.emit(A1, {})
	_check(Combat.get_movement_left(A1) == 0 and not Combat.is_ai_turn_of(A1), "companion_action_completed cierra su turno y borra su presupuesto")


# ================================================================ C — el protagonista, igual

func _test_c_player_unchanged() -> void:
	print("-- C: el protagonista no cambia")
	for roles: Array in [[], ["enemy", "companion"]]:
		var tag: String = "apagado" if roles.is_empty() else "encendido"
		await _start({E1: WARRIOR_DEFINITION})
		_roles(roles, [])
		_place({PLAYER: HOME, E1: Vector2i(15, 5)})
		var budget: int = Combat.get_movement_left(PLAYER)
		_check(budget == Combat.get_movement_points(PLAYER) and budget > 0, "[%s] tiene sus puntos en su turno" % tag)
		_check(not Combat.is_ai_movement_enabled(PLAYER), "[%s] el protagonista nunca es movimiento de IA" % tag)
		_check(Combat.request_move(PLAYER, Vector2i(3, 5))["ok"], "[%s] se mueve en PLAYER_ACTION_SELECT" % tag)
		await _pass_to(ENEMY_PHASE)
		_check(Combat.get_movement_left(PLAYER) == 0, "[%s] al pasar al turno enemigo pierde sus puntos" % tag)
		_check(_reason(PLAYER, Vector2i(4, 5)) == "WRONG_PHASE", "[%s] fuera de su fase → WRONG_PHASE" % tag)


# ================================================================ D — presupuesto

func _test_d_budget() -> void:
	print("-- D: presupuesto por actor")
	await _start({E1: WARRIOR_DEFINITION})
	await _pass_to(ENEMY_PHASE)
	_check(Combat.get_movement_left(E1) == 0, "sin interruptor no recibe presupuesto")

	await _start({E1: WARRIOR_DEFINITION})
	_roles(["enemy"], [])
	_check(Combat.get_movement_left(E1) == 0, "con interruptor, antes de su turno no tiene presupuesto")
	await _pass_to(ENEMY_PHASE)
	var budget: int = Combat.get_movement_left(E1)
	_check(budget == Combat.get_movement_points(E1) and budget > 0, "se le asigna al empezar su turno")
	EventBus.turn_phase_changed.emit(ENEMY_PHASE)
	EventBus.turn_phase_changed.emit(GameLoopSystem.TurnPhase.ENEMY_TURN_START)
	_check(Combat.get_movement_left(E1) == budget, "un cambio de fase a mitad de su turno no se lo borra")
	EventBus.combat_action_completed.emit({"actor": "otro", "request_id": -999})
	_check(Combat.get_movement_left(E1) == budget and Combat.is_ai_turn_of(E1), "el cierre de otro actor no se lo borra")
	_auto_pass = true
	_close_turn(E1)
	_check(Combat.get_movement_left(E1) == 0 and not Combat.is_ai_turn_of(E1), "se borra al cerrar su turno (también `skipped`)")
	_auto_pass = false

	await _start({E1: WARRIOR_DEFINITION})
	_roles(["enemy"], [])
	await _pass_to(ENEMY_PHASE)
	GameLoop.end_combat("defeat")
	_check(Combat.get_movement_left(E1) == 0 and not Combat.is_ai_turn_of(E1), "se borra todo al acabar el combate")


# ================================================================ E — get_offensive_ranges

func _range_of(entries: Array[Dictionary], skill_id: String) -> int:
	for entry in entries:
		if entry["skill_id"] == skill_id:
			return int(entry["range"])
	return 0


func _state_fingerprint() -> String:
	var parts: Array = [GameLoop.get_state(), (Combat.get("_movement_left") as Dictionary).duplicate()]
	var board: CombatBoardState = Combat.get("_board")
	for id in board.placed_ids():
		parts.append([id, board.cell_of(id)])
	for id in [PLAYER, E1]:
		parts.append([id, Resources.get_resource_amount(id, "health"), Resources.get_resource_amount(id, "stamina")])
		parts.append(Skills.get_entity_skill_snapshot(id))
	return str(parts)


func _test_e_offensive_ranges() -> void:
	print("-- E: get_offensive_ranges")
	await _start({E1: WARRIOR_DEFINITION})
	for pair: Array in [["", 1], ["iron_sword", 1], ["enchanted_spear", 2], ["shortbow", 8]]:
		_equip(pair[0])
		var label: String = "sin arma" if pair[0] == "" else String(pair[0])
		_check(_range_of(Combat.get_offensive_ranges(PLAYER), LIGHT) == pair[1], "Ataque ligero, %s → %d" % [label, pair[1]])
	_equip("shortbow")
	_check(_range_of(Combat.get_offensive_ranges(PLAYER), AIMED) == 8, "técnica de arco con arco → 8")
	_equip("iron_sword")
	var with_sword: Array[Dictionary] = Combat.get_offensive_ranges(PLAYER)
	_check(Combat.get_weapon_block_reason(PLAYER, AIMED) != "" and _range_of(with_sword, AIMED) == 0, "bloqueada por arma → fuera")
	_check(_range_of(with_sword, ROCK) == 3, "habilidad con alcance propio (piedra) → 3")
	_check(_range_of(with_sword, DODGE) == 0, "una defensiva sobre uno mismo no es ofensiva")
	var sorted: bool = true
	for i in range(1, with_sword.size()):
		sorted = sorted and with_sword[i - 1]["skill_id"] < with_sword[i]["skill_id"]
	_check(sorted and with_sword.size() >= 2, "ordenadas por skill_id")

	var rock: SkillInstance = Skills.get_skill_instance(PLAYER, ROCK)
	rock.current_cooldown = 2.0
	_check(_range_of(Combat.get_offensive_ranges(PLAYER), ROCK) == 0, "en cooldown → fuera")
	rock.current_cooldown = 0.0
	Resources.set_resource(PLAYER, "stamina", 0.0)
	var exhausted: Array[Dictionary] = Combat.get_offensive_ranges(PLAYER)
	var all_free: bool = true
	for entry in exhausted:
		all_free = all_free and Skills.get_skill_definition(entry["skill_id"]).costs.get("stamina", 0.0) <= 0.0
	_check(all_free and exhausted.size() < with_sword.size(), "sin aguante → fuera todo lo que lo cuesta")
	Resources.set_resource(PLAYER, "stamina", Resources.get_resource_state(PLAYER, "stamina").max_effective)

	var candidate_attacks: Dictionary = {}
	for candidate: Dictionary in Combat.get_candidates(PLAYER):
		if (candidate["tags"] as Array).has(CombatTags.TAG_ATTACK) and not (candidate["target_ids"] as Array).is_empty():
			candidate_attacks[String(candidate["action_id"])] = true
	var range_ids: Array = Combat.get_offensive_ranges(PLAYER).map(func(entry: Dictionary) -> String: return entry["skill_id"])
	var candidate_ids: Array = candidate_attacks.keys()
	candidate_ids.sort()
	_check(range_ids == candidate_ids, "sin alcance exigido, son exactamente las candidatas de ataque de get_candidates")

	var before: String = _state_fingerprint()
	var copy: Array[Dictionary] = Combat.get_offensive_ranges(PLAYER)
	copy[0]["range"] = 99
	copy.clear()
	_check(_state_fingerprint() == before, "es de solo lectura")
	_check(Combat.get_offensive_ranges(PLAYER)[0]["range"] != 99, "cada llamada devuelve diccionarios nuevos")

	Resources.set_resource(E1, "health", 0.0)
	_check(Combat.get_offensive_ranges(E1).is_empty(), "un actor caído → vacío")
	_check(Combat.get_offensive_ranges("nadie").is_empty(), "un actor desconocido → vacío")


# ================================================================ F — interruptor apagado

func _test_f_switch_off() -> void:
	print("-- F: interruptor apagado")
	var runs: Array = []
	var calls: Array[int] = [0, 0, 0]
	for instrumented: bool in [false, true]:
		await _start({WOLF: WOLF_DEFINITION})
		await _pass_to(ENEMY_PHASE)
		_place({PLAYER: HOME, WOLF: Vector2i(14, 5)})
		_clear_observed()
		seed(777)
		var runner: AIDecisionRunner = _runner(WOLF)
		if instrumented:
			runner.ranges_provider = func(actor: String) -> Array:
				calls[0] += 1
				return Combat.get_offensive_ranges(actor)
			runner.planner = func(board: CombatBoardState, actor: String, budget: int, opponents: Array, ranges: Array) -> Dictionary:
				calls[1] += 1
				return CombatMovementPlanner.plan(board, actor, budget, opponents, ranges)
			runner.presentation_waiter = func() -> void:
				calls[2] += 1
		var frame: int = Engine.get_process_frames()
		runner.decide_and_act()
		var synchronous: bool = not _decisions.is_empty() and Engine.get_process_frames() == frame
		runs.append({
			"sync": synchronous,
			"seq": _decisions[0].get("decision_seq") if not _decisions.is_empty() else -1,
			"next": runner.context().next_decision_seq(),
			"rng": runner.context().rng_state_string(),
			"skill": _decisions[0].get("skill_id", "") if not _decisions.is_empty() else "",
			"moves": _log.filter(func(line: String) -> bool: return line.begins_with("move")).size(),
			"cell": Combat.get_cell(WOLF),
		})
		runner.shutdown()
	_check(calls == [0, 0, 0], "no llama a get_offensive_ranges, ni al planificador, ni a wait_presentation")
	_check(runs[0]["sync"] and runs[1]["sync"], "no cede el control: la decisión sale en la misma llamada")
	_check(runs[1]["moves"] == 0 and runs[1]["cell"] == Vector2i(14, 5), "el lobo no se mueve")
	_check(runs[1]["seq"] == runs[0]["seq"] and runs[1]["next"] == runs[0]["next"], "misma numeración de decisiones (%s, siguiente %s)" % [runs[1]["seq"], runs[1]["next"]])
	_check(runs[1]["rng"] == runs[0]["rng"] and runs[1]["skill"] == runs[0]["skill"], "mismo estado del RNG de IA y misma acción")


# ================================================================ G — interruptor encendido

func _test_g_switch_on() -> void:
	print("-- G: interruptor encendido")
	# Llega: el lobo está a (presupuesto + 1) casillas.
	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	var budget: int = Combat.get_movement_points(WOLF)
	var origin := Vector2i(HOME.x + budget + 1, 5)
	_check(origin.x < 18, "el lobo cabe en el tablero a %d casillas" % (budget + 1))
	_place({PLAYER: HOME, WOLF: origin})
	_check(Combat.get_candidates(WOLF).filter(func(c: Dictionary) -> bool: return (c["tags"] as Array).has(CombatTags.TAG_ATTACK)).is_empty(), "desde su casilla inicial no tiene ninguna candidata de ataque")
	_clear_observed()
	var runner: AIDecisionRunner = _runner(WOLF)
	await runner.decide_and_act()
	_check(CombatBoardState.distance(Combat.get_cell(WOLF), HOME) == 1, "se acerca hasta quedar adyacente")
	_check(_log.size() >= 2 and _log[0].begins_with("move %s" % WOLF) and _log[1].begins_with("decision"), "primero se mueve y después decide")
	_check(_decisions.size() == 1 and int(_decisions[0]["decision_seq"]) == 0 and runner.context().next_decision_seq() == 1, "el movimiento no gasta decision_seq: su decisión es la #0 y la siguiente la #1")
	_check(_decisions.size() == 1 and _decisions[0]["kind"] == "evaluator", "quien elige la acción es el evaluador, con un snapshot de la casilla nueva")
	_check(_requests.size() == 1 and _requests[0]["target"] == PLAYER, "ataca al protagonista en el mismo turno")
	runner.shutdown()

	# No llega: actúa la reserva o pasa.
	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	budget = Combat.get_movement_points(WOLF)
	origin = Vector2i(17, 5)
	_place({PLAYER: Vector2i(0, 5), WOLF: origin})
	_clear_observed()
	runner = _runner(WOLF)
	await runner.decide_and_act()
	for i in 60:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	var reached: int = CombatBoardState.distance(Combat.get_cell(WOLF), Vector2i(0, 5))
	_check(reached == 17 - budget and reached > 1, "lejos: gasta su presupuesto entero acercándose (queda a %d)" % reached)
	_check(_requests.filter(func(r: Dictionary) -> bool: return r.get("target", "") == PLAYER).is_empty(), "no llega → no ataca")
	_check(_completed.filter(func(r: Dictionary) -> bool: return r.get("actor", "") == WOLF).size() == 1, "y su turno se cierra igualmente (reserva o skipped)")
	runner.shutdown()

	# Un guerrero que no llega conserva su reserva.
	await _start({E1: WARRIOR_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: Vector2i(0, 5), E1: Vector2i(17, 5)})
	_clear_observed()
	runner = _runner(E1)
	await runner.decide_and_act()
	for i in 60:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	_check(Combat.get_cell(E1).x < 17, "el guerrero se acerca")
	_check(not _requests.is_empty() and String(_requests[-1]["skill_id"]) == DEFEND, "sin objetivo a alcance, su acción es la reserva de siempre (defend)")
	runner.shutdown()

	# Un compañero, igual.
	await _start({E1: WARRIOR_DEFINITION}, true)
	_roles(["companion"], ["companion"])
	await _pass_to(COMPANION_PHASE)
	_place({PLAYER: Vector2i(0, 9), A1: Vector2i(2, 2), E1: Vector2i(16, 2)})
	_clear_observed()
	var reach: int = 0
	for entry in Combat.get_offensive_ranges(A1):
		reach = maxi(reach, int(entry["range"]))
	runner = _runner(A1)
	await runner.decide_and_act()
	if reach > 0 and reach < 14:
		_check(Combat.get_cell(A1).x > 2, "Mira se acerca al enemigo (alcance %d)" % reach)
	else:
		_check(Combat.get_cell(A1) == Vector2i(2, 2), "Mira no se mueve: alcance %d" % reach)
	runner.shutdown()

	# Ya a alcance: no se mueve ni pide nada de presentación.
	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, WOLF: HOME + Vector2i(1, 1)})
	_clear_observed()
	var waited: Array[int] = [0]
	runner = _runner(WOLF)
	runner.presentation_waiter = func() -> void: waited[0] += 1
	await runner.decide_and_act()
	_check(Combat.get_cell(WOLF) == HOME + Vector2i(1, 1) and waited[0] == 0, "ya a alcance → ni se mueve ni espera presentación")
	runner.shutdown()


# ================================================================ H — interruptores por separado

func _test_h_separate_switches() -> void:
	print("-- H: movimiento y alcance por separado")
	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], [])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, WOLF: Vector2i(16, 5)})
	_clear_observed()
	var runner: AIDecisionRunner = _runner(WOLF)
	await runner.decide_and_act()
	_check(Combat.get_cell(WOLF).x < 16, "movimiento sí, alcance no: se acerca…")
	_check(not _requests.is_empty() and _requests[0]["target"] == PLAYER, "…y ataca aunque siga lejos (no hay alcance exigido)")
	runner.shutdown()

	await _start({WOLF: WOLF_DEFINITION})
	_roles([], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, WOLF: Vector2i(16, 5)})
	_clear_observed()
	runner = _runner(WOLF)
	await runner.decide_and_act()
	for i in 60:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	_check(Combat.get_cell(WOLF) == Vector2i(16, 5), "alcance sí, movimiento no: se queda quieto…")
	_check(_requests.filter(func(r: Dictionary) -> bool: return r.get("target", "") == PLAYER).is_empty(), "…y no ataca (combinación de M-1C, a evitar)")
	runner.shutdown()


# ================================================================ I — lo que pasa durante la espera

func _test_i_no_decision_after_wait() -> void:
	print("-- I: cambios durante la espera de presentación")
	await _start({WOLF: WOLF_DEFINITION, E2: WARRIOR_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	var acting: String = GameLoop.get_active_enemies()[0]
	var other: String = GameLoop.get_active_enemies()[1]
	_place({PLAYER: HOME, acting: Vector2i(16, 2), other: Vector2i(16, 8)})
	_clear_observed()
	var runner: AIDecisionRunner = _runner(acting)
	runner.presentation_waiter = func() -> void:
		Resources.set_resource(acting, "health", 0.0)
	await runner.decide_and_act()
	_check(_decisions.is_empty() and _requests.is_empty(), "cae mientras se mueve → no decide ni pide nada")
	_check(_completed.filter(func(r: Dictionary) -> bool: return r.get("actor", "") == acting).size() == 1, "pero su turno se cierra (GameLoop no se queda esperando)")
	runner.shutdown()

	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], ["enemy"])
	await _pass_to(ENEMY_PHASE)
	_place({PLAYER: HOME, WOLF: Vector2i(16, 2)})
	_clear_observed()
	runner = _runner(WOLF)
	runner.presentation_waiter = func() -> void:
		GameLoop.end_combat("defeat")
	await runner.decide_and_act()
	_check(_decisions.is_empty() and _requests.is_empty() and _completed.is_empty(), "el combate acaba mientras se mueve → no decide, no pide y no cierra nada")
	runner.shutdown()


# ================================================================ J — combate completo

## Cuatro guerreros con su EnemyAI contra el protagonista en un rincón, que solo pasa turno.
func _play_full() -> Dictionary:
	var enemies: Dictionary = {E1: WARRIOR_DEFINITION, E2: WARRIOR_DEFINITION, E3: WARRIOR_DEFINITION, E4: WARRIOR_DEFINITION}
	await _reset()
	for entity_id: String in enemies:
		_register(entity_id, enemies[entity_id])
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	var context := CombatAIContext.new()
	context.set_seed(31)
	var nodes: Array[Node] = []
	for entity_id: String in enemies:
		context.register_entity(entity_id)
		var ai := Node.new()
		ai.set_script(preload("res://core/combat/enemy_ai.gd"))
		ai.set("enemy_id", entity_id)
		ai.set("ai_context", context)
		ai.set("decision_delay", 0.0)
		add_child(ai)
		nodes.append(ai)
	_roles(["enemy"], ["enemy"])
	var place_them := func(_ids: Array) -> void:
		_place({PLAYER: Vector2i(0, 0), E1: Vector2i(12, 1), E2: Vector2i(12, 3), E3: Vector2i(12, 6), E4: Vector2i(12, 8)})
	EventBus.combat_started.connect(place_them)
	_clear_observed()
	seed(4242)
	_auto_pass = true
	var typed: Array[String] = [E1, E2, E3, E4]
	GameLoop.start_combat(typed)
	var frames: int = 0
	while GameLoop.is_in_combat() and frames < COMBAT_FRAME_LIMIT and GameLoop.round_number < 400:
		frames += 1
		await get_tree().process_frame
	var out: Dictionary = {
		"finished": not GameLoop.is_in_combat(),
		"log": _log.duplicate(),
		"overlap": _overlap,
		"moves": _log.filter(func(line: String) -> bool: return line.begins_with("move")).size(),
	}
	_auto_pass = false
	EventBus.combat_started.disconnect(place_them)
	for node in nodes:
		node.free()
	await _reset()
	return out


func _test_j_full_combat() -> void:
	print("-- J: combate completo con EnemyAI")
	var first: Dictionary = await _play_full()
	_check(first["moves"] >= 4, "los enemigos se mueven (%d movimientos)" % first["moves"])
	_check(first["overlap"] == "", "nadie comparte casilla en ningún momento %s" % first["overlap"])
	_check(first["finished"], "nadie se bloquea: el combate termina")
	var second: Dictionary = await _play_full()
	_check(second["log"] == first["log"], "misma semilla → mismas casillas, decisiones y peticiones (%d eventos)" % (first["log"] as Array).size())


# ================================================================ K — telemetría

func _test_k_telemetry() -> void:
	print("-- K: telemetría y config_hash")
	_check(CombatTelemetry.SCHEMA_VERSION == 3, "SCHEMA_VERSION = 3 (desde M-2B)")
	_roles([], [])
	var off: Dictionary = CombatTelemetryHeader.build_config()
	_check(off.has("rules") and (off["rules"] as Dictionary).keys().size() == 3, "config incluye rules: range, movement, weapon_ranges")
	var rules: Dictionary = off["rules"]
	_check(rules["range"]["enforced_for"] == [] and int(rules["range"]["unarmed_range"]) == 1, "rules.range efectivo")
	_check(rules["movement"]["ai_movement_for"] == [] and not (rules["movement"]["budget"]["coefficients"] as Dictionary).is_empty(), "rules.movement: interruptor y coeficientes del presupuesto")
	_check(int(rules["weapon_ranges"].get("shortbow", 0)) == 8, "rules.weapon_ranges incluye el alcance de cada arma")
	_check(not JSON.stringify(rules).contains("presentation"), "sin valores de presentación")
	var hash_off: String = CombatTelemetry.sha256_hex(CombatTelemetry.canonical_json(off))
	_roles(["enemy"], [])
	var hash_moving: String = CombatTelemetry.sha256_hex(CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()))
	_roles([], ["player"])
	var hash_range: String = CombatTelemetry.sha256_hex(CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()))
	_check(hash_off != hash_moving, "config_hash cambia al activar el movimiento")
	_check(hash_off != hash_range and hash_range != hash_moving, "config_hash cambia al activar el alcance")
	_roles(["enemy", "companion"], [])
	var a: String = CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config())
	_roles(["companion", "enemy"], [])
	_check(a == CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()), "el orden en que se escriben los roles no cambia el hash")
	var saved_cap: float = GameLoop.presentation_hold_max_seconds
	GameLoop.presentation_hold_max_seconds = 9.0
	_check(a == CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()), "el tope de presentación no entra en el hash")
	GameLoop.presentation_hold_max_seconds = saved_cap

	await _start({WOLF: WOLF_DEFINITION})
	_roles(["enemy"], ["enemy"])
	CombatTelemetry.log_dir = TMP_DIR
	CombatTelemetry.enabled = true
	var telemetry := CombatTelemetry.new()
	_check(telemetry.begin({}), "se abre el registro")
	var recorder := CombatTelemetryRecorder.new()
	recorder.setup(telemetry)
	var player_budget: int = Combat.get_movement_left(PLAYER)
	_place({PLAYER: HOME, WOLF: Vector2i(16, 9)})
	_check(player_budget > 0 and Combat.request_move(PLAYER, Vector2i(3, 5))["ok"], "el protagonista se mueve con el registro abierto")
	await _pass_to(ENEMY_PHASE)
	var origin := Vector2i(3 + Combat.get_movement_points(WOLF) + 1, 5)
	_place({PLAYER: Vector2i(3, 5), WOLF: origin})
	var runner: AIDecisionRunner = _runner(WOLF)
	await runner.decide_and_act()
	for i in 120:
		if not _completed.is_empty():
			break
		await get_tree().process_frame
	var destination: Vector2i = Combat.get_cell(WOLF)
	for i in 10:
		await get_tree().process_frame
	recorder.detach()
	var path: String = telemetry.current_path()
	CombatRunOverrides.max_files = -1
	telemetry.end({})
	CombatRunOverrides.max_files = 0
	runner.shutdown()

	var moves: Array = []
	var with_moves: int = 0
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var record: Variant = JSON.parse_string(line)
		if not record is Dictionary:
			continue
		if (record as Dictionary).has("moves"):
			with_moves += 1
		if String((record as Dictionary).get("event", "")) == "move":
			moves.append(record)
	_check(with_moves == 0, "ningún evento lleva ya el campo `moves`")
	_check(moves.size() == 2, "dos eventos `move`: protagonista y lobo")
	if moves.size() == 2:
		_check(moves[0]["actor_id"] == PLAYER and moves[1]["actor_id"] == WOLF, "en el orden en que ocurrieron")
		_check(Vector2i(int(moves[1]["from"][0]), int(moves[1]["from"][1])) == origin and Vector2i(int(moves[1]["to"][0]), int(moves[1]["to"][1])) == destination, "origen y destino")
		_check(int(moves[1]["cost"]) == Combat.get_movement_points(WOLF), "coste")
	DirAccess.remove_absolute(path)
