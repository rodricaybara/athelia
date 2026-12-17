extends Node
## Test M-2A (arena): sincronización del movimiento de IA con la ventana de combate — la
## retención de presentación se toma dentro de Combat.request_move, se suelta en todos los
## finales de la animación y la acción llega después de que la ficha termine. Cierra con el
## mismo combate jugado sin vista y con arena.
## Ejecutar: abrir test/iam2a_arena_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2a*
## La sección F provoca a propósito un push_warning de «retenciones sin soltar».
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const WARRIOR_DEFINITION: String = "telmori_warrior_base"
const WOLF_DEFINITION: String = "telmori_wolf_base"
const WOLF: String = "iam2a_ar_wolf"
const E1: String = "iam2a_ar_e1"
const E2: String = "iam2a_ar_e2"
const KEY: String = "move:iam2a_ar_wolf"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const FRAME_LIMIT: int = 1200
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const HOME: Vector2i = Vector2i(2, 5)
const FAR: Vector2i = Vector2i(14, 5)

var _passed: int = 0
var _failed: int = 0
var _panel: CombatArenaPanel = null
var _vm: CombatArenaViewModel = null
var _board: CombatBoardView = null
var _presented: Array[String] = []
var _log: Array[String] = []
var _auto_pass: bool = false


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_cap: float = GameLoop.presentation_hold_max_seconds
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
	CombatTelemetry.enabled = false
	CombatAI.verbose = false
	EventBus.turn_phase_changed.connect(_on_phase)

	print("=== IA-M2A (arena) TEST ===")
	_open_panel()
	await _test_a_contract_and_wait()
	await _test_b_action_after_animation()
	await _test_c_cancellations()
	await _test_d_substitution()
	await _test_e_no_animation()
	await _test_f_view_never_answers()
	await _test_g_hidden_and_destroyed()
	await _test_h_same_combat()

	await _reset()
	if is_instance_valid(_panel):
		_panel.free()
	EventBus.turn_phase_changed.disconnect(_on_phase)
	for entity_id in [PLAYER, WOLF, E1, E2]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	GameLoop.presentation_time_scale = saved_scale
	GameLoop.presentation_hold_max_seconds = saved_cap
	CombatTelemetry.enabled = saved_enabled
	CombatAI.verbose = saved_verbose
	print("=== IA-M2A (arena): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_phase(phase: int) -> void:
	if _auto_pass and phase == SELECT:
		GameLoop.end_player_turn_from_special_action.call_deferred()


# ================================================================ ayudas

func _open_panel() -> void:
	_panel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(_panel)
	_vm = _panel.get("_vm")
	_board = _panel.get("_board")
	_board.move_presented.connect(func(entity_id: String) -> void: _presented.append(entity_id))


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


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _place(cells: Dictionary) -> void:
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s" % entity_id)


## Combate real contra un lobo, parado en SU turno (sin nodo de IA), con escala 1.
func _wolf_turn() -> void:
	await _reset()
	GameLoop.presentation_time_scale = 0.0
	_roles([], [])
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	_register(WOLF, WOLF_DEFINITION)
	var enemies: Array[String] = [WOLF]
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada: turno del protagonista")
	_roles(["enemy"], ["enemy"])
	GameLoop.end_player_turn_from_special_action()
	if not await _wait_phase(ENEMY_PHASE):
		_check(false, "espera agotada: turno del lobo")
	_place({PLAYER: HOME, WOLF: FAR})
	for i in 3:
		await get_tree().process_frame
	GameLoop.presentation_time_scale = 1.0
	_presented.clear()


func _move_wolf(cell: Vector2i) -> bool:
	return bool(Combat.request_move(WOLF, cell)["ok"])


func _wait_animation_end() -> void:
	for i in FRAME_LIMIT:
		if not _board.is_animating(WOLF):
			return
		await get_tree().process_frame


func _runner() -> AIDecisionRunner:
	var context := CombatAIContext.new()
	context.set_seed(11)
	context.register_entity(WOLF)
	var runner := AIDecisionRunner.new()
	runner.setup(WOLF, context, "test")
	return runner


# ================================================================ pruebas

func _test_a_contract_and_wait() -> void:
	print("-- A: contrato de sincronía")
	await _wolf_turn()
	_check(_board.slots.has(WOLF), "la arena tiene la ficha del lobo")
	_check(not GameLoop.is_presentation_held(KEY), "antes de moverse no hay retención")
	var frame: int = Engine.get_process_frames()
	_check(_move_wolf(FAR + Vector2i(-2, 0)), "request_move del lobo")
	_check(GameLoop.is_presentation_held(KEY) and Engine.get_process_frames() == frame, "la retención ya existe cuando request_move devuelve el control")
	_check(_board.is_animating(WOLF), "y la ficha se está animando")
	var start: int = Time.get_ticks_msec()
	await GameLoop.wait_presentation()
	var elapsed: int = Time.get_ticks_msec() - start
	_check(not _board.is_animating(WOLF), "wait_presentation vuelve con la animación terminada (%d ms)" % elapsed)
	_check(not GameLoop.is_presentation_held(KEY) and _presented == [WOLF], "move_presented sale una vez y suelta la retención")


func _test_b_action_after_animation() -> void:
	print("-- B: la acción llega después de la animación")
	await _wolf_turn()
	_place({PLAYER: HOME, WOLF: HOME + Vector2i(Combat.get_movement_points(WOLF) + 1, 0)})
	var events: Array = []
	var on_moved := func(id: String, _f: Vector2i, _t: Vector2i, _p: Array[Vector2i], _c: int, _r: int) -> void:
		events.append(["move", id, _board.is_animating(id)])
	var on_requested := func(data: Dictionary) -> void:
		events.append(["request", String(data.get("target", "")), _board.is_animating(WOLF)])
	EventBus.combatant_moved.connect(on_moved)
	EventBus.combat_action_requested.connect(on_requested)
	var runner: AIDecisionRunner = _runner()
	var start: int = Time.get_ticks_msec()
	await runner.decide_and_act()
	var elapsed: int = Time.get_ticks_msec() - start
	EventBus.combatant_moved.disconnect(on_moved)
	EventBus.combat_action_requested.disconnect(on_requested)
	_check(events.size() >= 2 and events[0] == ["move", WOLF, true], "se mueve, y la animación arranca con el movimiento")
	_check(events.size() >= 2 and events[1] == ["request", PLAYER, false], "el ataque se pide cuando la ficha ya ha terminado (%d ms después)" % elapsed)
	runner.shutdown()


func _test_c_cancellations() -> void:
	print("-- C: cancelaciones")
	await _wolf_turn()
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada")
	_board.clear()
	_check(not GameLoop.is_presentation_held(KEY) and _presented == [WOLF], "clear() a mitad de la animación avisa y suelta")

	await _wolf_turn()
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada de nuevo")
	GameLoop.end_combat("defeat")
	for i in 3:
		await get_tree().process_frame
	_check(not GameLoop.is_presentation_held(KEY), "fin de combate a mitad de la animación → sin retención")


func _test_d_substitution() -> void:
	print("-- D: sustitución")
	await _wolf_turn()
	var budget: int = Combat.get_movement_left(WOLF)
	_check(budget >= 2, "el lobo tiene puntos para dos movimientos")
	_move_wolf(FAR + Vector2i(-1, 0))
	_presented.clear()
	_check(_move_wolf(FAR + Vector2i(-2, 0)), "segundo movimiento con la primera animación en curso")
	_check(_presented.is_empty(), "sustituir la animación no emite move_presented")
	_check(GameLoop.is_presentation_held(KEY) and _board.is_animating(WOLF), "la retención sigue tomada por la animación nueva")
	await _wait_animation_end()
	_check(_presented == [WOLF] and not GameLoop.is_presentation_held(KEY), "se suelta una vez, al acabar la nueva")


func _test_e_no_animation() -> void:
	print("-- E: animate_move sin animar")
	await _wolf_turn()
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada")
	_board.animate_move(WOLF, [FAR], 0.0)
	_check(not GameLoop.is_presentation_held(KEY) and not _board.is_animating(WOLF), "duración 0 → suelta de inmediato")

	await _wolf_turn()
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada otra vez")
	var slot: Control = _board.slots[WOLF]
	_board.slots.erase(WOLF)
	_board.animate_move(WOLF, [FAR], 0.3)
	_board.slots[WOLF] = slot
	_check(_presented.has(WOLF) and not GameLoop.is_presentation_held(KEY) and not _board.is_animating(WOLF), "sin ficha en la vista → suelta de inmediato")

	await _wolf_turn()
	GameLoop.presentation_time_scale = 0.0
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(not GameLoop.is_presentation_held(KEY), "con escala 0 no se toma ninguna retención")


func _test_f_view_never_answers() -> void:
	print("-- F: una vista que nunca avisa")
	await _wolf_turn()
	_place({PLAYER: HOME, WOLF: HOME + Vector2i(Combat.get_movement_points(WOLF) + 1, 0)})
	var handler := Callable(_vm, "notify_move_presented")
	_board.move_presented.disconnect(handler)
	GameLoop.presentation_hold_max_seconds = 1.2
	var requests: Array = []
	var on_requested := func(data: Dictionary) -> void:
		requests.append(String(data.get("target", "")))
	EventBus.combat_action_requested.connect(on_requested)
	var runner: AIDecisionRunner = _runner()
	var start: int = Time.get_ticks_msec()
	await runner.decide_and_act()
	var elapsed: int = Time.get_ticks_msec() - start
	EventBus.combat_action_requested.disconnect(on_requested)
	_check(elapsed >= 900, "espera hasta el tope (%d ms, tope 1200)" % elapsed)
	_check(requests == [PLAYER], "y el combate continúa: el lobo pide su ataque")
	_check(not GameLoop.is_presentation_held(KEY), "la retención huérfana queda suelta")
	runner.shutdown()
	_board.move_presented.connect(handler)
	_vm.release_move_holds()
	GameLoop.presentation_hold_max_seconds = 3.0


func _test_g_hidden_and_destroyed() -> void:
	print("-- G: panel oculto o destruido")
	await _wolf_turn()
	_panel.visible = true
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada")
	_panel.visible = false
	_check(not GameLoop.is_presentation_held(KEY), "ocultar el panel la suelta")
	_panel.visible = true

	await _wolf_turn()
	_move_wolf(FAR + Vector2i(-2, 0))
	_check(GameLoop.is_presentation_held(KEY), "retención tomada otra vez")
	_panel.free()
	_check(not GameLoop.is_presentation_held(KEY), "destruir el panel la suelta")
	await _reset()


# ================================================================ H — sin vista y con arena

## Dos guerreros con su EnemyAI se acercan al protagonista, que solo pasa. Devuelve lo ocurrido
## hasta el comienzo de la ronda 6 (o hasta que acabe el combate).
func _play(scale: float) -> Array:
	await _reset()
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	var context := CombatAIContext.new()
	context.set_seed(31)
	var nodes: Array[Node] = []
	for entity_id: String in [E1, E2]:
		_register(entity_id, WARRIOR_DEFINITION)
		context.register_entity(entity_id)
		var ai := Node.new()
		ai.set_script(preload("res://core/combat/enemy_ai.gd"))
		ai.set("enemy_id", entity_id)
		ai.set("ai_context", context)
		ai.set("decision_delay", 0.0)
		add_child(ai)
		nodes.append(ai)
	_roles(["enemy"], ["enemy"])
	_log.clear()
	var on_start := func(_ids: Array) -> void:
		_place({PLAYER: Vector2i(1, 5), E1: Vector2i(15, 2), E2: Vector2i(15, 8)})
	var on_moved := func(id: String, from: Vector2i, to: Vector2i, _p: Array[Vector2i], cost: int, _r: int) -> void:
		_log.append("move %s %s→%s (%d)" % [id, from, to, cost])
	var on_decision := func(event: Dictionary) -> void:
		_log.append("decision #%s %s %s → %s" % [event.get("decision_seq"), event.get("actor_id"), event.get("skill_id", "-"), event.get("chosen_id", "-")])
	var on_requested := func(data: Dictionary) -> void:
		_log.append("request %s %s → %s" % [data.get("actor"), data.get("skill_id"), data.get("target", "")])
	EventBus.combat_started.connect(on_start)
	EventBus.combatant_moved.connect(on_moved)
	EventBus.ai_decision_made.connect(on_decision)
	EventBus.combat_action_requested.connect(on_requested)
	GameLoop.presentation_time_scale = scale
	seed(4242)
	_auto_pass = true
	var enemies: Array[String] = [E1, E2]
	GameLoop.start_combat(enemies)
	var start: int = Time.get_ticks_msec()
	while GameLoop.is_in_combat() and GameLoop.round_number < 6 and Time.get_ticks_msec() - start < 60000:
		await get_tree().process_frame
	var result: Array = _log.duplicate()
	result.append("ronda %d" % GameLoop.round_number)
	var board: CombatBoardState = Combat.get_board_snapshot()
	for entity_id: String in [PLAYER, E1, E2]:
		result.append("%s en %s" % [entity_id, board.cell_of(entity_id)])
	_auto_pass = false
	EventBus.combat_started.disconnect(on_start)
	EventBus.combatant_moved.disconnect(on_moved)
	EventBus.ai_decision_made.disconnect(on_decision)
	EventBus.combat_action_requested.disconnect(on_requested)
	for node in nodes:
		node.free()
	await _reset()
	return result


func _test_h_same_combat() -> void:
	print("-- H: el mismo combate sin vista y con arena")
	var headless: Array = await _play(0.0)
	_open_panel()
	_presented.clear()
	var arena: Array = await _play(0.15)
	var moves: int = headless.filter(func(line: String) -> bool: return line.begins_with("move")).size()
	_check(moves >= 4, "los guerreros se mueven (%d movimientos en 5 rondas)" % moves)
	_check(not _presented.is_empty(), "en la arena los movimientos se han animado")
	if arena != headless:
		for i in maxi(arena.size(), headless.size()):
			var a: String = arena[i] if i < arena.size() else "—"
			var h: String = headless[i] if i < headless.size() else "—"
			if a != h:
				print("    primera diferencia en %d: sin vista «%s» · arena «%s»" % [i, h, a])
				break
	_check(arena == headless, "mismas casillas y mismos eventos, sin vista y con arena (%d líneas)" % headless.size())
