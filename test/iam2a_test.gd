extends Node
## Test M-2A: lector de reglas de movimiento, CombatMovementPlanner sobre un CombatBoardState
## real y retenciones de presentación de GameLoop. Sin combates.
## Ejecutar: abrir test/iam2a_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2a*
## La sección D provoca a propósito dos push_warning de «retenciones sin soltar».

const RulesScript = preload("res://core/combat/combat_movement_rules.gd")
const A: String = "actor"
const FRAME_LIMIT: int = 600

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_cap: float = GameLoop.presentation_hold_max_seconds
	print("=== IA-M2A TEST ===")
	_test_a_rules()
	_test_b_planner()
	_test_c_planner_purity()
	await _test_d_holds()
	GameLoop.presentation_time_scale = saved_scale
	GameLoop.presentation_hold_max_seconds = saved_cap
	print("=== IA-M2A: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _test_a_rules() -> void:
	print("-- A: CombatMovementRules")
	var good: Dictionary = RulesScript.parse({"schema_version": 1.0, "ai_movement_for": ["enemy", "companion"], "presentation_hold_max_seconds": 2})
	_check(good.ok and good.data.ai_movement_for == ["enemy", "companion"] and is_equal_approx(good.data.presentation_hold_max_seconds, 2.0), "fichero válido con los dos roles")
	var empty: Dictionary = RulesScript.parse({"schema_version": 1, "ai_movement_for": [], "presentation_hold_max_seconds": 3.0})
	_check(empty.ok and empty.data.ai_movement_for.is_empty(), "lista vacía es válida")
	var bad: Array = [
		["no es un objeto", []],
		["sin schema_version", {"ai_movement_for": [], "presentation_hold_max_seconds": 3.0}],
		["schema_version 2", {"schema_version": 2, "ai_movement_for": [], "presentation_hold_max_seconds": 3.0}],
		["schema_version texto", {"schema_version": "1", "ai_movement_for": [], "presentation_hold_max_seconds": 3.0}],
		["sin ai_movement_for", {"schema_version": 1, "presentation_hold_max_seconds": 3.0}],
		["ai_movement_for no es lista", {"schema_version": 1, "ai_movement_for": "enemy", "presentation_hold_max_seconds": 3.0}],
		["rol desconocido", {"schema_version": 1, "ai_movement_for": ["lobo"], "presentation_hold_max_seconds": 3.0}],
		["rol player", {"schema_version": 1, "ai_movement_for": ["player"], "presentation_hold_max_seconds": 3.0}],
		["rol repetido", {"schema_version": 1, "ai_movement_for": ["enemy", "enemy"], "presentation_hold_max_seconds": 3.0}],
		["rol no texto", {"schema_version": 1, "ai_movement_for": [3], "presentation_hold_max_seconds": 3.0}],
		["sin tope", {"schema_version": 1, "ai_movement_for": []}],
		["tope 0", {"schema_version": 1, "ai_movement_for": [], "presentation_hold_max_seconds": 0}],
		["tope negativo", {"schema_version": 1, "ai_movement_for": [], "presentation_hold_max_seconds": -1.0}],
		["tope texto", {"schema_version": 1, "ai_movement_for": [], "presentation_hold_max_seconds": "3"}],
	]
	for case: Array in bad:
		var result: Dictionary = RulesScript.parse(case[1])
		_check(not result.ok and not String(result.error).is_empty(), "%s → rechazado" % case[0])
	_check(not RulesScript.load_file("res://no/existe.json").ok, "fichero inexistente → rechazado")
	var fallback: Dictionary = RulesScript.defaults()
	_check(fallback.ai_movement_for.is_empty() and is_equal_approx(fallback.presentation_hold_max_seconds, 3.0), "valores por defecto: lista vacía y 3 s")


## Tablero de 18×10 con las fichas dadas {id: casilla}.
func _board(cells: Dictionary) -> CombatBoardState:
	var board := CombatBoardState.new()
	board.configure({"columns": 18, "rows": 10})
	for entity_id: String in cells:
		assert(board.place(entity_id, cells[entity_id]))
	return board


func _plan(cells: Dictionary, budget: int, ranges: Array, opponents: Array, override: String = "") -> Dictionary:
	return CombatMovementPlanner.plan(_board(cells), A, budget, opponents, ranges, override)


func _test_b_planner() -> void:
	print("-- B: CombatMovementPlanner")
	var p: Dictionary = _plan({A: Vector2i(5, 5), "x": Vector2i(6, 6)}, 3, [1], ["x"])
	_check(not p.moves and p.reason == "in_range" and p.target_id == "x", "ya adyacente → no se mueve")
	p = _plan({A: Vector2i(5, 5), "x": Vector2i(7, 5)}, 3, [2], ["x"])
	_check(not p.moves and p.reason == "in_range", "a 2 con alcance 2 → no se mueve")
	p = _plan({A: Vector2i(5, 5), "far": Vector2i(15, 5), "near": Vector2i(6, 5)}, 3, [1], ["far", "near"], "far")
	_check(not p.moves and p.reason == "in_range" and p.target_id == "near", "con uno a alcance no se acerca a otro, ni con target_override")

	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, 3, [1], ["x"])
	_check(p.moves and p.reason == "approach" and p.cost == 3 and p.destination.x == 7, "lejos y sin llegar → gasta lo que puede acortando la distancia")
	_check(p.destination == Vector2i(7, 2), "sin llegar, empate en distancia y coste → menor fila y luego menor columna (7,2)")

	p = _plan({A: Vector2i(10, 5), "x": Vector2i(7, 5)}, 3, [1], ["x"])
	_check(p.moves and p.cost == 2 and CombatBoardState.distance(p.destination, Vector2i(7, 5)) == 1, "llega → casilla de menor coste dentro de alcance (2 de 3 puntos)")
	_check(p.destination == Vector2i(8, 4), "dos o más casillas equivalentes → menor fila: (8,4)")

	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, 8, [4], ["x"])
	_check(p.moves and p.cost == 4 and CombatBoardState.distance(p.destination, Vector2i(2, 5)) == 4, "con alcance 4 se para en cuanto entra en alcance")
	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, 8, [1, 4, 2], ["x"])
	_check(p.moves and p.cost == 4, "varios alcances → cuenta el mayor")

	var twins: Dictionary = {A: Vector2i(9, 5), "b_wolf": Vector2i(15, 5), "a_wolf": Vector2i(3, 5)}
	p = _plan(twins, 2, [1], ["b_wolf", "a_wolf"])
	_check(p.moves and p.target_id == "a_wolf" and p.destination.x == 7, "dos objetivos a igual distancia → el de menor id")
	var q: Dictionary = _plan(twins, 2, [1], ["a_wolf", "b_wolf"])
	_check(q == p, "el orden de la lista de oponentes no cambia el resultado")
	var same: bool = true
	for i in 50:
		same = same and _plan(twins, 2, [1], ["b_wolf", "a_wolf"]) == p
	_check(same, "50 repeticiones → siempre el mismo plan")

	p = _plan(twins, 2, [1], ["a_wolf", "b_wolf"], "b_wolf")
	_check(p.moves and p.target_id == "b_wolf" and p.destination.x == 11, "target_override válido manda")
	p = _plan(twins, 2, [1], ["a_wolf", "b_wolf"], "nadie")
	_check(p.moves and p.target_id == "a_wolf", "target_override inválido → el más cercano")

	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, 0, [1], ["x"])
	_check(not p.moves and p.reason == "no_budget", "presupuesto 0 → no_budget")
	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, -2, [1], ["x"])
	_check(not p.moves and p.reason == "no_budget", "presupuesto negativo → no_budget")
	p = _plan({A: Vector2i(10, 5), "x": Vector2i(2, 5)}, 3, [], ["x"])
	_check(not p.moves and p.reason == "no_ranges", "sin alcances → no_ranges")
	p = _plan({A: Vector2i(10, 5)}, 3, [1], [])
	_check(not p.moves and p.reason == "no_target", "sin oponentes → no_target")
	p = _plan({A: Vector2i(10, 5)}, 3, [1], ["sin_casilla"])
	_check(not p.moves and p.reason == "no_target", "oponentes sin casilla → no_target")
	p = _plan({"x": Vector2i(2, 5)}, 3, [1], ["x"])
	_check(not p.moves and p.reason == "no_path", "actor sin casilla → no_path")
	_check(p.destination == CombatBoardState.INVALID_CELL and p.cost == 0, "sin movimiento: destino inválido y coste 0")

	# Actor encerrado en la esquina: el más cercano es inalcanzable; hay otro oponente lejos.
	var walled: Dictionary = {
		A: Vector2i(0, 0), "w1": Vector2i(1, 0), "w2": Vector2i(0, 1), "w3": Vector2i(1, 1),
		"close": Vector2i(3, 0), "other": Vector2i(17, 9),
	}
	p = _plan(walled, 5, [1], ["close", "other"])
	_check(not p.moves and p.reason == "no_path" and p.target_id == "close", "sin camino al más cercano → no_path, sin buscar otro objetivo")

	# Puede moverse, pero ninguna casilla alcanzable acorta la distancia.
	var pocket: Dictionary = {A: Vector2i(5, 5), "x": Vector2i(9, 5)}
	var index: int = 0
	for cell in [Vector2i(6, 4), Vector2i(6, 5), Vector2i(6, 6), Vector2i(5, 4), Vector2i(5, 6)]:
		pocket["wall%d" % index] = cell
		index += 1
	p = _plan(pocket, 1, [1], ["x"])
	_check(not p.moves and p.reason == "no_path", "puede moverse pero ninguna casilla acorta la distancia → no_path")


func _test_c_planner_purity() -> void:
	print("-- C: pureza del planificador")
	var cells: Dictionary = {A: Vector2i(10, 5), "x": Vector2i(2, 5), "y": Vector2i(16, 1)}
	var board: CombatBoardState = _board(cells)
	seed(424242)
	var expected: Array[int] = [randi(), randi(), randi()]
	var context := CombatAIContext.new()
	context.set_seed(99)
	var ai_state: String = context.rng_state_string()
	seed(424242)
	var p: Dictionary = CombatMovementPlanner.plan(board, A, 3, ["x", "y"], [1])
	var after: Array[int] = [randi(), randi(), randi()]
	_check(p.moves, "el plan de referencia mueve")
	_check(after == expected, "no consume el RNG global")
	_check(context.rng_state_string() == ai_state, "no consume el RNG de IA")
	var untouched: bool = board.placed_ids().size() == 3
	for entity_id: String in cells:
		untouched = untouched and board.cell_of(entity_id) == cells[entity_id]
	_check(untouched, "no cambia el tablero que recibe")
	var code: String = FileAccess.get_file_as_string("res://core/combat/combat_movement_planner.gd")
	var impure: RegEx = RegEx.create_from_string("\\bCombat\\.|\\bGameLoop\\.|\\bResources\\.|\\bSkills\\.|\\bEventBus\\b|\\bTargetPicker\\.|\\bCombatAI\\.|\\brand(f|i|f_range|i_range|omize)\\(|\\.rng\\b")
	var body: String = ""
	for line in code.split("\n"):
		if not line.strip_edges().begins_with("#"):
			body += line + "\n"
	_check(impure.search(body) == null, "no referencia autoloads, TargetPicker, CombatAI ni funciones de azar")


func _test_d_holds() -> void:
	print("-- D: retenciones de presentación")
	GameLoop.presentation_time_scale = 1.0
	GameLoop.hold_presentation("move:a")
	GameLoop.hold_presentation("move:a")
	_check(GameLoop.is_presentation_held("move:a"), "hold toma la clave")
	GameLoop.release_presentation("move:a")
	_check(not GameLoop.is_presentation_held("move:a"), "hold es idempotente: un solo release la suelta")
	GameLoop.release_presentation("move:a")
	GameLoop.release_presentation("nunca")
	_check(not GameLoop.is_presentation_held("move:a"), "release doble y de clave inexistente son inocuos")

	var emitted: Array[int] = [0]
	var counter := func() -> void: emitted[0] += 1
	GameLoop.presentation_holds_released.connect(counter)
	GameLoop.hold_presentation("k1")
	GameLoop.hold_presentation("k2")
	GameLoop.release_presentation("k1")
	_check(emitted[0] == 0, "la señal no sale mientras quede alguna clave")
	GameLoop.release_presentation("k2")
	_check(emitted[0] == 1, "la señal sale al quedar vacío el conjunto")
	GameLoop.presentation_holds_released.disconnect(counter)

	var frame: int = Engine.get_process_frames()
	await GameLoop.wait_presentation()
	_check(Engine.get_process_frames() == frame, "wait_presentation sin retenciones vuelve en el mismo frame")

	# Espera hasta que otro suelta la clave.
	GameLoop.presentation_hold_max_seconds = 30.0
	GameLoop.hold_presentation("k3")
	var done: Array[bool] = [false]
	var waiter := func() -> void:
		await GameLoop.wait_presentation()
		done[0] = true
	waiter.call()
	for i in 5:
		await get_tree().process_frame
	_check(not done[0], "con una retención tomada, wait_presentation sigue esperando")
	GameLoop.release_presentation("k3")
	_check(not done[0], "soltar no reanuda dentro de la propia llamada a release")
	for i in 3:
		await get_tree().process_frame
	_check(done[0], "vuelve al frame siguiente de soltarse")

	# Tope con escala pequeña.
	GameLoop.presentation_time_scale = 0.1
	GameLoop.presentation_hold_max_seconds = 2.0
	GameLoop.hold_presentation("huerfana")
	var start: int = Time.get_ticks_msec()
	await GameLoop.wait_presentation()
	var elapsed: int = Time.get_ticks_msec() - start
	_check(elapsed >= 120 and elapsed < 3000, "con una retención que nunca se suelta sale por el tope escalado (%d ms, tope 200)" % elapsed)
	_check(not GameLoop.is_presentation_held("huerfana"), "al agotarse el tope la suelta")

	# Escala 0: tope 0.
	GameLoop.presentation_time_scale = 0.0
	GameLoop.hold_presentation("sin_tiempo")
	frame = Engine.get_process_frames()
	await GameLoop.wait_presentation()
	_check(Engine.get_process_frames() == frame and not GameLoop.is_presentation_held("sin_tiempo"), "con escala 0 vuelve de inmediato y suelta la clave")

	# Se vacían al empezar y al acabar un combate.
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	var on_ended := Callable(SceneOrchestrator, "_on_combat_ended")
	var state_was: bool = EventBus.game_state_changed.is_connected(on_state)
	var ended_was: bool = EventBus.combat_ended.is_connected(on_ended)
	if state_was:
		EventBus.game_state_changed.disconnect(on_state)
	if ended_was:
		EventBus.combat_ended.disconnect(on_ended)
	var saved_enabled: bool = CombatTelemetry.enabled
	CombatTelemetry.enabled = false
	for pair: Array in [["player", "player_new"], ["iam2a_e1", "telmori_warrior_base"]]:
		if Characters.has_entity(pair[0]):
			EntityLifecycle.unregister_everywhere(pair[0])
		Characters.register_entity(pair[0], pair[1])
		Resources.register_entity(pair[0])
		Resources.restore_resource(pair[0], "health")
	GameLoop.current_game_state = GameLoopSystem.GameState.EXPLORATION
	GameLoop.hold_presentation("de_antes")
	var enemies: Array[String] = ["iam2a_e1"]
	GameLoop.start_combat(enemies)
	_check(not GameLoop.is_presentation_held("de_antes"), "start_combat vacía las retenciones")
	GameLoop.hold_presentation("de_durante")
	GameLoop.end_combat("defeat")
	_check(not GameLoop.is_presentation_held("de_durante"), "end_combat vacía las retenciones")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	for entity_id in ["player", "iam2a_e1"]:
		EntityLifecycle.unregister_everywhere(entity_id)
	CombatTelemetry.enabled = saved_enabled
	if state_was:
		EventBus.game_state_changed.connect(on_state)
	if ended_was:
		EventBus.combat_ended.connect(on_ended)
