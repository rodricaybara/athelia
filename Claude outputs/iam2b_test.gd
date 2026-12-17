extends Node
## Test M-2B (simulador): políticas de movimiento de SimPlayer (none, advance, hold), argumentos
## de CombatSimRunner y su reflejo en la cabecera de telemetría.
## Ejecutar: abrir test/iam2b_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2b*
## Combate real parado en el turno del protagonista; el controlador es un doble que apunta lo que
## le piden y solo ejecuta el movimiento, así que ninguna acción llega a resolverse.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const E1: String = "iam2b_s_e1"
const E2: String = "iam2b_s_e2"
const DEFEND: String = "skill.combat.defend"
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const HOME: Vector2i = Vector2i(0, 5)
# preload y no el class_name: en headless la caché de clases globales puede no incluirlos
const RunnerScript = preload("res://test/tools/combat_sim_runner.gd")


class StubController extends Node:
	var current: String = ""
	var targets: Array[String] = []
	var skills: Array[String] = []
	var move_requests: Array[Vector2i] = []
	var lock_after_move: bool = false
	var locked: bool = false
	var lock_queries: int = 0

	func is_input_enabled() -> bool:
		return true

	func is_move_locked() -> bool:
		lock_queries += 1
		return locked

	func request_move(cell: Vector2i) -> bool:
		move_requests.append(cell)
		var ok: bool = bool(Combat.request_move("player", cell).get("ok", false))
		if ok and lock_after_move:
			locked = true
		return ok

	func get_available_targets() -> Array[String]:
		return targets.duplicate()

	func get_current_target() -> String:
		return current

	func request_cycle_target() -> void:
		if not targets.is_empty():
			current = targets[(targets.find(current) + 1) % targets.size()]

	func request_target(entity_id: String) -> bool:
		targets = Combat.get_opponent_ids("player")
		if not targets.has(entity_id):
			return false
		current = entity_id
		return true

	func request_skill(skill_id: String) -> void:
		skills.append(skill_id)

	func request_item(_item_id: String) -> bool:
		return false


var _passed: int = 0
var _failed: int = 0
var _stub: StubController = null
var _sim: SimPlayer = null
var _stuck: Array[String] = []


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

	print("=== IA-M2B (simulador) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	_test_args_and_header()
	await _test_none()
	await _test_hold()
	await _test_advance()
	await _test_move_lock()
	await _test_no_rng()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	for entity_id in [PLAYER, E1, E2]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2B (simulador): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _reset() -> void:
	if _sim != null:
		_sim.detach()
		_sim.queue_free()
		_sim = null
	if _stub != null:
		_stub.remove_from_group("player_combat_controller")
		_stub.queue_free()
		_stub = null
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Combate en SELECT con las fichas en `cells`, un doble de controlador y un SimPlayer sin
## conectar a las fases (la prueba llama a _act()).
func _start(policy: String, cells: Dictionary) -> void:
	await _reset()
	_stuck.clear()
	var enemies: Array[String] = []
	for entity_id: String in cells:
		if entity_id != PLAYER:
			_register(entity_id, "telmori_wolf_base")
			enemies.append(entity_id)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	Resources.set_resource(PLAYER, "stamina", Resources.get_resource_state(PLAYER, "stamina").max_effective)
	GameLoop.start_combat(enemies)
	for i in 600:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == SELECT:
			break
		await get_tree().process_frame
	_check(GameLoop.get_current_phase() == SELECT, "[%s] combate en el turno del protagonista" % policy)
	var roles: Array[String] = ["player"]
	Combat.range_enforced_roles = roles
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		board.place(entity_id, cells[entity_id])
	_stub = StubController.new()
	_stub.targets.assign(enemies)
	_stub.current = enemies[0]
	_stub.add_to_group("player_combat_controller")
	add_child(_stub)
	_sim = SimPlayer.new()
	add_child(_sim)
	_sim.setup({"movement_policy": policy, "potion_below_hp": 0})
	_sim.detach()
	_sim.stuck.connect(func(reason: String) -> void: _stuck.append(reason))


func _last_skill() -> String:
	return _stub.skills[-1] if not _stub.skills.is_empty() else ""


func _is_attack(skill_id: String) -> bool:
	return (SimPlayer.load_policy().get("attack_order", []) as Array).has(skill_id)


func _test_args_and_header() -> void:
	print("-- argumentos del ejecutor y cabecera")
	_check(SimPlayer.load_policy().get("movement_policy", "") == "none", "la política por defecto en datos es none")
	var runner: Node = RunnerScript.new()
	_check(runner._parse_movement_args({}), "sin argumentos: válido")
	_check(runner._movement_policy == "" and runner._range_roles == null and runner._ai_movement_roles == null, "sin argumentos no se sobrescribe nada")
	_check(runner._parse_movement_args({"movement-policy": "advance", "enforce-range": "player,enemy,companion", "ai-movement": "enemy,companion"}), "los tres argumentos: válidos")
	_check(runner._movement_policy == "advance", "--movement-policy")
	_check(runner._range_roles == ["player", "enemy", "companion"], "--enforce-range")
	_check(runner._ai_movement_roles == ["enemy", "companion"], "--ai-movement")
	print("   (los tres errores que siguen son esperados)")
	_check(not runner._parse_movement_args({"movement-policy": "correr"}), "una política desconocida se rechaza")
	_check(not runner._parse_movement_args({"enforce-range": "jugador"}), "un rol desconocido en --enforce-range se rechaza")
	_check(not runner._parse_movement_args({"ai-movement": "player"}), "--ai-movement no admite player")
	runner.free()

	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
	var off: String = CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config())
	var ranged: Array[String] = ["player", "enemy"]
	var moving: Array[String] = ["enemy"]
	Combat.range_enforced_roles = ranged
	Combat.ai_movement_roles = moving
	var rules: String = JSON.stringify(CombatTelemetryHeader.build_config().get("rules", {}))
	_check(off != CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()), "con interruptores de ejecución, config cambia")
	_check(rules.contains("\"player\"") and rules.contains("\"enemy\""), "y config.rules refleja los valores efectivos")
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	_check(off == CombatTelemetry.canonical_json(CombatTelemetryHeader.build_config()), "al restaurarlos, config vuelve a ser la misma")


func _test_none() -> void:
	print("-- none")
	await _start("none", {PLAYER: HOME, E1: Vector2i(17, 5)})
	_sim._act()
	_check(_is_attack(_last_skill()), "pide un ataque aunque el enemigo esté lejos")
	_check(_stub.move_requests.is_empty() and _stub.lock_queries == 0, "no pide moverse ni consulta el bloqueo")
	_check(_sim.moves_made == 0 and _sim.waits == 0, "sin contadores de movimiento")


func _test_hold() -> void:
	print("-- hold")
	await _start("hold", {PLAYER: HOME, E1: Vector2i(17, 5)})
	_sim._act()
	_check(_last_skill() == DEFEND, "sin nadie a alcance: Defender")
	_check(_stub.move_requests.is_empty() and Combat.get_cell(PLAYER) == HOME, "no se mueve")
	_check(_sim.waits == 1, "cuenta una espera")

	await _start("hold", {PLAYER: HOME, E1: Vector2i(1, 5)})
	_sim._act()
	_check(_is_attack(_last_skill()) and _stub.current == E1, "con un enemigo adyacente: ataca")
	_check(_sim.waits == 0, "sin esperas")

	await _start("hold", {PLAYER: HOME, E1: Vector2i(17, 5), E2: Vector2i(1, 5)})
	Resources.set_resource(E1, "health", 1.0)
	_sim._act()
	_check(_is_attack(_last_skill()) and _stub.current == E2, "elige entre los que están a alcance, aunque el más herido esté lejos")

	await _start("hold", {PLAYER: HOME, E1: Vector2i(1, 5)})
	_stub.targets.clear()
	_stub.current = ""
	_sim._act()
	_check(_is_attack(_last_skill()) and _stub.current == E1 and _stuck.is_empty(), "apunta también a un refuerzo que el controlador aún no tenía en su lista")


func _test_advance() -> void:
	print("-- advance")
	await _start("advance", {PLAYER: HOME, E1: Vector2i(17, 5)})
	var budget: int = Combat.get_movement_left(PLAYER)
	_check(budget > 0, "el protagonista tiene puntos de movimiento")
	_sim._act()
	_check(_sim.moves_made == 1 and Combat.get_cell(PLAYER) != HOME, "lejos: se acerca")
	_check(_last_skill() == DEFEND and _sim.waits == 1, "y si aun así no llega, Defender")

	await _start("advance", {PLAYER: HOME, E1: Vector2i(HOME.x + budget + 1, 5)})
	_sim._act()
	_check(CombatBoardState.distance(Combat.get_cell(PLAYER), Combat.get_cell(E1)) == 1, "a un paso de llegar: se pone adyacente")
	_check(_is_attack(_last_skill()) and _sim.waits == 0, "y ataca en el mismo turno, con la casilla nueva")

	await _start("advance", {PLAYER: HOME, E1: Vector2i(1, 5)})
	_sim._act()
	_check(_stub.move_requests.is_empty(), "ya a alcance: no se mueve")


func _test_move_lock() -> void:
	print("-- bloqueo de movimiento")
	await _start("advance", {PLAYER: HOME, E1: Vector2i(HOME.x + Combat.get_movement_points(PLAYER) + 1, 5)})
	_stub.lock_after_move = true
	_sim._act()
	_check(_sim.moves_made == 1 and _stub.skills.is_empty(), "mientras dura la animación no pide ninguna acción")
	for i in 3:
		await get_tree().process_frame
	_check(_stub.skills.is_empty() and _sim.retries == 0, "espera sin gastar reintentos")
	_stub.locked = false
	for i in 3:
		await get_tree().process_frame
	_check(_stub.skills.size() == 1 and _is_attack(_last_skill()), "al soltarse el bloqueo, ataca una vez")


func _test_no_rng() -> void:
	print("-- sin RNG")
	seed(77)
	var expected: int = randi()
	await _start("advance", {PLAYER: HOME, E1: Vector2i(HOME.x + Combat.get_movement_points(PLAYER) + 1, 5)})
	seed(77)
	_sim._act()
	_check(randi() == expected, "moverse, elegir ataque y apuntar no consume el RNG global")
