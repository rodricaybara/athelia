extends Node
## Test M-2C.1a (simulador, parte 1): contador de intentos de SimPlayer (arreglo del bucle de `none`),
## tope de seguridad de rechazos, política `kite` y comportamiento intacto sin exigir alcance.
## Ejecutar: abrir test/iam2c1a_sim_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2c1a_sim
## Mismo montaje que iam2b_test: combate real parado en el turno del protagonista y un doble de
## controlador que solo apunta lo que le piden y ejecuta el movimiento. Un RECHAZO se simula llamando
## otra vez a _act() sin que el paso de GameLoop cambie (así lo reemite GameLoop al volver a SELECT).

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const E1: String = "iam2c1a_s_e1"
const E2: String = "iam2c1a_s_e2"
const DEFEND: String = "skill.combat.defend"
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const RESOLVE: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE
const START: Vector2i = Vector2i(5, 5)
const RunnerScript = preload("res://test/tools/combat_sim_runner.gd")


class StubController extends Node:
	var current: String = ""
	var targets: Array[String] = []
	var skills: Array[String] = []
	var move_requests: Array[Vector2i] = []

	func is_input_enabled() -> bool:
		return true

	func is_move_locked() -> bool:
		return false

	func request_move(cell: Vector2i) -> bool:
		move_requests.append(cell)
		return bool(Combat.request_move("player", cell).get("ok", false))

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

	print("=== IA-M2C1A (simulador, parte 1) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)

	await _test_counter()
	await _test_none_unchanged()
	await _test_rejection_cap()
	await _test_kite()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _reset()
	_test_runner_cut_reason()
	for entity_id in [PLAYER, E1, E2]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2C1A (simulador, parte 1): %d OK, %d fallos ===" % [_passed, _failed])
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


## Combate real en SELECT con las fichas en `cells`, un doble de controlador y un SimPlayer sin
## conectar a las fases (la prueba llama a _act()). `enforce`: se exige el alcance al protagonista.
func _start(policy: String, cells: Dictionary, overrides: Dictionary = {}, enforce: bool = true) -> void:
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
	var roles: Array[String] = []
	if enforce:
		roles.append("player")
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
	var setup: Dictionary = {"movement_policy": policy, "potion_below_hp": 0}
	setup.merge(overrides, true)
	_sim.setup(setup)
	_sim.detach()
	_sim.stuck.connect(func(reason: String) -> void: _stuck.append(reason))


func _is_attack(skill_id: String) -> bool:
	return (SimPlayer.load_policy().get("attack_order", []) as Array).has(skill_id)


func _last_skill() -> String:
	return _stub.skills[-1] if not _stub.skills.is_empty() else ""


## Alcance máximo de las acciones ofensivas utilizables del protagonista que están en su orden de ataque.
func _max_range() -> int:
	var order: Array = SimPlayer.load_policy().get("attack_order", [])
	var best: int = 0
	for entry in Combat.get_offensive_ranges(PLAYER):
		if order.has(String(entry["skill_id"])):
			best = maxi(best, int(entry["range"]))
	return best


## Pasa a un paso nuevo de GameLoop (lo que ocurre al empezar el siguiente turno real).
func _next_opportunity() -> void:
	GameLoop.call("_begin_turn_step")


# ================================================================ contador (tareas 1.1 a 1.5)

func _test_counter() -> void:
	print("-- contador de intentos: none + alcance exigido, enemigo lejos (todo rechazo es OUT_OF_RANGE)")
	await _start("none", {PLAYER: START, E1: Vector2i(17, 5)}, {"max_retries_per_turn": 3})
	_sim._act()
	_check(_sim._attempts == 1 and _sim.retries == 0 and _sim.rejections == 0, "primera petición: 1 intento, ningún reintento")
	var step: int = GameLoop.get_turn_step_id()
	_sim._act()   # GameLoop vuelve a SELECT sin abrir un paso nuevo
	_check(GameLoop.get_turn_step_id() == step, "un rechazo no cambia la identidad de la oportunidad (get_turn_step_id)")
	_check(_sim._attempts == 2 and _sim.retries == 1 and _sim.rejections == 1, "OUT_OF_RANGE incrementa el contador de la oportunidad")

	# Pasar por PLAYER_ACTION_RESOLVE (lo que hace un rechazo real) ya no reinicia nada
	var before: int = _sim._attempts
	_sim._on_turn_phase_changed(RESOLVE)
	_check(_sim._attempts == before, "el cambio de fase a RESOLVE no reinicia el contador")
	_sim._act()
	_check(_sim._attempts == before + 1, "y el siguiente intento sigue contando")

	# Peticiones 1 a 4 (la primera y max_retries = 3 reintentos): ataques; la 5.ª es el fallback
	_sim._act()
	_check(_stub.skills.size() == 4 and _sim.fallbacks_used == 0 and _is_attack(_last_skill()), "con max_retries = 3: cuatro peticiones de ataque")
	_sim._act()
	_check(_stub.skills.size() == 5 and _sim.fallbacks_used == 1, "al superar max_retries, la petición siguiente es el fallback")
	_check(_last_skill() == DEFEND, "el fallback es Defender")
	_check(_sim.retries == 4 and _sim.rejections == 4, "retries y rechazos reflejan los rechazos reales")

	# El fallback no genera otro ciclo sin fin: si tampoco se acepta, se acaba por la guarda de la oportunidad
	for i in 20:
		_sim._act()
	_check(not _stuck.is_empty() and _stuck[0] == "la acción no se acepta", "si ni el fallback se acepta: stuck, sin ciclo infinito")
	_check(_stub.skills.size() <= 8, "con un número finito de peticiones (%d)" % _stub.skills.size())

	# La siguiente oportunidad real reinicia el contador
	_stuck.clear()
	var requests: int = _stub.skills.size()
	var retries_before: int = _sim.retries
	_next_opportunity()
	_sim._act()
	_check(_sim._attempts == 1 and _stub.skills.size() == requests + 1, "una oportunidad nueva reinicia el contador")
	_check(_is_attack(_last_skill()) and _sim.retries == retries_before, "y pide de nuevo un ataque (sin reintento ni fallback)")


# ================================================================ none sin exigir alcance (6)

func _test_none_unchanged() -> void:
	print("-- none sin exigir alcance: comportamiento idéntico")
	await _start("none", {PLAYER: START, E1: Vector2i(17, 5)}, {}, false)
	var expected: String = _sim.preview_choice()
	_sim._act()
	_check(_stub.skills == [expected] and _stub.move_requests.is_empty(), "una petición: la que ya elegía, sin moverse")
	_check(_sim.retries == 0 and _sim.rejections == 0 and _sim.fallbacks_used == 0 and _sim.waits == 0 and _sim.moves_made == 0, "contadores a cero")
	_next_opportunity()
	_sim._act()
	_next_opportunity()
	_sim._act()
	_check(_stub.skills == [expected, expected, expected] and _sim._attempts == 1, "turnos sucesivos: misma acción y el contador siempre parte de 0")
	_check(_sim.retries == 0 and _sim.rejections == 0 and _stuck.is_empty(), "sin reintentos ni atascos")
	var kept: Dictionary = _sim.actions_by_skill.duplicate()
	_check(kept.size() == 1 and int(kept[expected]) == 3, "actions_by_skill como siempre")
	# la rama sin movimiento no pregunta por el bloqueo ni toca el tablero
	_check(Combat.get_cell(PLAYER) == START, "no se ha movido")


# ================================================================ tope de seguridad (7)

func _test_rejection_cap() -> void:
	print("-- tope de seguridad de rechazos por combate")
	await _start("none", {PLAYER: START, E1: Vector2i(17, 5)}, {"max_retries_per_turn": 50, "max_rejections_per_combat": 4})
	_check(_sim.max_rejections() == 4, "el tope sale de los datos del simulador")
	for i in 6:
		_sim._act()
	_check(_sim.rejections == 5, "se cuentan los rechazos hasta superar el tope (5 > 4)")
	_check(_stuck.size() >= 1 and _stuck[0] == "tope de 4 rechazos por combate", "al superarlo emite stuck con el motivo")
	_check(_stub.skills.size() == 5, "y deja de pedir acciones (5 peticiones: 1 + 4 reintentos aceptados)")
	_check(SimPlayer.load_policy().has("max_rejections_per_combat") and int(SimPlayer.load_policy()["max_rejections_per_combat"]) > 180,
			"el valor por defecto en datos (%s) supera los rechazos de un combate largo legítimo (3 por ronda × 60)" % str(SimPlayer.load_policy().get("max_rejections_per_combat")))


## Debe llamarse con la sesión fuera de combate: _cut_combat no hace nada.
func _test_runner_cut_reason() -> void:
	var runner: Node = RunnerScript.new()
	runner._on_player_stuck("tope de 4 rechazos por combate")
	_check(runner._cut_reason == "player_stuck: tope de 4 rechazos por combate", "el ejecutor registra cut_reason = «player_stuck: …»")
	runner.free()


# ================================================================ kite (8)

func _test_kite() -> void:
	print("-- kite")
	await _start("kite", {PLAYER: START, E1: Vector2i(6, 5)})
	var reach: int = _max_range()
	var budget: int = Combat.get_movement_left(PLAYER)
	_check(SimPlayer.MOVEMENT_POLICIES.has("kite") and reach >= 1 and budget >= 1, "kite está registrada y el héroe tiene alcance %d y %d puntos" % [reach, budget])
	var e1_cell: Vector2i = Combat.get_cell(E1)

	# Caso conocido: enemigo adyacente, espacio libre detrás. Se aleja hasta min(alcance, 1 + puntos) y sigue a alcance.
	var expected_distance: int = mini(mini(reach, 1 + budget), START.x + 1)   # el borde izquierdo del tablero limita el retroceso
	_sim._act()
	var distance: int = CombatBoardState.distance(Combat.get_cell(PLAYER), e1_cell)
	_check(distance == expected_distance, "se aleja a la distancia máxima que mantiene al objetivo a alcance (%d)" % expected_distance)
	_check(distance <= reach, "el objetivo sigue a alcance de alguna acción ofensiva")
	_check(_is_attack(_last_skill()) and _stub.current == E1, "y ataca a ese objetivo en el mismo turno")
	if expected_distance > 1:
		_check(_sim.kite_retreat_attack == 1 and _sim.kite_retreat_no_attack == 0, "cuenta «se aleja y ataca»")
	else:
		_check(_sim.kite_retreat_attack == 0, "con alcance 1 no hay alejamiento posible: no cuenta nada")
	var first_cell: Vector2i = Combat.get_cell(PLAYER)
	var first_skills: Array[String] = _stub.skills.duplicate()

	# Ya en la distancia máxima: se queda (no hay casilla mejor que mantenga el alcance)
	await _start("kite", {PLAYER: START, E1: START + Vector2i(reach, 0)})
	_sim._act()
	_check(Combat.get_cell(PLAYER) == START and _stub.move_requests.is_empty(), "a la distancia máxima de alcance: se queda y no pide moverse")
	_check(_is_attack(_last_skill()), "y ataca")

	# Determinismo: misma situación, mismo resultado, sin consumir RNG
	seed(91)
	var expected_random: int = randi()
	await _start("kite", {PLAYER: START, E1: Vector2i(6, 5)})
	seed(91)
	_sim._act()
	_check(randi() == expected_random, "kite no consume el RNG global")
	_check(Combat.get_cell(PLAYER) == first_cell and _stub.skills == first_skills, "determinista: misma casilla y mismas peticiones en una segunda ejecución")

	# Conserva el objetivo que ya elegía el simulador (el más herido de los que tiene a alcance)
	await _start("kite", {PLAYER: START, E1: Vector2i(6, 5), E2: Vector2i(5, 6)})
	var max_health: float = Resources.get_resource_state(E1, "health").max_effective
	Resources.set_resource(E1, "health", max_health * 0.3)
	_sim._act()
	_check(_is_attack(_last_skill()) and _stub.current == E1, "mantiene como objetivo al más herido que ya tenía a alcance")
	_check(CombatBoardState.distance(Combat.get_cell(PLAYER), Combat.get_cell(E1)) <= reach, "y lo deja a alcance tras moverse")

	# Si ningún objetivo está a alcance, se comporta como advance (misma casilla de destino)
	var far: Vector2i = Vector2i(mini(17, START.x + reach + budget + 3), 5)
	await _start("kite", {PLAYER: START, E1: far})
	_sim._act()
	var kite_cell: Vector2i = Combat.get_cell(PLAYER)
	var kite_moves: int = _sim.moves_made
	await _start("advance", {PLAYER: START, E1: far})
	_sim._act()
	_check(kite_moves == 1 and kite_cell == Combat.get_cell(PLAYER) and kite_cell != START, "sin objetivo a alcance: cae a advance (misma casilla)")
	_check(_sim.kite_retreat_attack == 0 and _sim.kite_retreat_no_attack == 0, "y no cuenta ningún alejamiento")
