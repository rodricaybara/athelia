extends Node
## Test M-2D.2: desempate del planificador a favor de un oponente alcanzable
## (docs/movimiento_m2d2_spec.md). A: planificador puro. B: reglas, interruptor por rol y cabecera.
## C: registro de la intervención con estados construidos. D: turnos reales.
## Ejecutar: abrir test/iam2d2_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2d2*
## Para colocar fichas se toca el tablero privado de Combat (get("_board")), como en iam2d1.

const RulesScript = preload("res://core/combat/combat_movement_rules.gd")
const TraceScript = preload("res://test/tools/combat_turn_trace.gd")
const PLAYER: String = "player"
const ALLY: String = "companion_mira"
const E1: String = "iam2d2_e1"
const BLOCKERS: Array[String] = ["iam2d2_e2", "iam2d2_e3", "iam2d2_e4"]
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const LIGHT: String = "skill.attack.light"
const DEFEND: String = "skill.combat.defend"
const FRAME_LIMIT: int = 900
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT

var _passed: int = 0
var _failed: int = 0
var _controller: Node = null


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
	var saved_tie: Array[String] = Combat.tie_reachable_roles.duplicate()

	print("=== IA-M2D2 TEST ===")
	_check(saved_tie.is_empty(), "producción: tie_reachable_for está vacío")
	_test_a_planner()
	_test_b_switch()
	_test_c_record()
	await _test_d_real_turns()

	Combat.tie_reachable_roles = saved_tie
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	print("=== IA-M2D2: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ A: planificador

const ME: String = "me"
const ORIGIN: Vector2i = Vector2i(5, 5)


func _board(cells: Dictionary) -> CombatBoardState:
	var board := CombatBoardState.new()
	board.configure({"columns": 18, "rows": 10})
	for id: String in cells:
		board.place(id, cells[id])
	return board


## Tres casillas que impiden llegar en 3 pasos junto a un oponente situado en (9,5).
func _wall() -> Dictionary:
	return {"w1": Vector2i(8, 4), "w2": Vector2i(8, 5), "w3": Vector2i(8, 6)}


func _plan(cells: Dictionary, opponents: Array, prefer: bool, budget: int = 3, ranges: Array = [1],
		override: String = "") -> Dictionary:
	return CombatMovementPlanner.plan(_board(cells), ME, budget, opponents, ranges, override, prefer)


func _test_a_planner() -> void:
	print("-- A: planificador")
	var cells: Dictionary = {ME: ORIGIN, "a": Vector2i(9, 5), "b": Vector2i(5, 9)}
	cells.merge(_wall())
	var off: Dictionary = _plan(cells, ["a", "b"], false)
	var on: Dictionary = _plan(cells, ["a", "b"], true)
	_check(off.target_id == "a" and not off.has("tie"), "apagado: menor id, sin clave tie")
	_check(on.target_id == "b" and on.moves and CombatBoardState.distance(on.destination, cells["b"]) <= 1,
		"encendido: elige al alcanzable y el destino está a alcance de él")
	_check(on.tie == {"tied": ["a", "b"], "reachable": ["b"], "chosen": "b"}, "tie = empatados, alcanzables y elegido")
	_check(_plan(cells, ["b", "a"], true) == on, "el orden de la lista no cambia nada")

	var both: Dictionary = {ME: ORIGIN, "a": Vector2i(9, 5), "b": Vector2i(5, 9)}
	on = _plan(both, ["a", "b"], true)
	_check(on.target_id == "a" and on.tie.reachable == ["a", "b"], "los dos alcanzables → menor id")
	off = _plan(both, ["a", "b"], false)
	_check(on.destination == off.destination and on.cost == off.cost, "y el mismo movimiento que apagado")

	on = _plan(cells, ["a", "b"], true, 1)
	off = _plan(cells, ["a", "b"], false, 1)
	_check(on.target_id == "a" and on.tie.reachable.is_empty() and on.destination == off.destination,
		"ninguno alcanzable → menor id y mismo movimiento")

	var three: Dictionary = {ME: ORIGIN, "a": Vector2i(9, 5), "b": Vector2i(5, 9), "c": Vector2i(1, 5)}
	three.merge(_wall())
	on = _plan(three, ["c", "b", "a"], true)
	_check(on.target_id == "b" and on.tie.tied == ["a", "b", "c"] and on.tie.reachable == ["b", "c"],
		"tres empatados → el primer alcanzable por id")

	var far: Dictionary = {ME: ORIGIN, "a": Vector2i(9, 5), "b": Vector2i(5, 0)}
	far.merge(_wall())
	on = _plan(far, ["a", "b"], true, 4)
	_check(on.target_id == "a" and not on.has("tie"), "un oponente más lejano alcanzable no se elige")

	on = _plan(cells, ["a", "b"], true, 0)
	_check(on == _plan(cells, ["a", "b"], false, 0) and on.reason == "no_budget", "presupuesto 0: igual que apagado")
	on = _plan(cells, ["a", "b"], true, 3, [4])
	_check(on.reason == "in_range" and not on.moves and not on.has("tie"), "distancia igual al alcance: no se mueve")
	on = _plan(cells, ["a", "b"], true, 3, [5])
	_check(on.reason == "in_range" and not on.has("tie"), "distancia menor que el alcance: no se mueve")
	on = _plan(cells, ["a", "b"], true, 3, [1], "a")
	_check(on == _plan(cells, ["a", "b"], false, 3, [1], "a") and on.target_id == "a", "target_override manda")

	var board: CombatBoardState = _board(cells)
	var before: Dictionary = {}
	for id in board.placed_ids():
		before[id] = board.cell_of(id)
	CombatMovementPlanner.plan(board, ME, 3, ["a", "b"], [1], "", true)
	_check(before.keys().all(func(id: String) -> bool: return board.cell_of(id) == before[id]), "el tablero no cambia")


# ================================================================ B: interruptor

func _test_b_switch() -> void:
	print("-- B: reglas, roles y cabecera")
	var base: Dictionary = {"schema_version": 1, "ai_movement_for": ["enemy"], "presentation_hold_max_seconds": 3.0}
	var parsed: Dictionary = RulesScript.parse(base)
	_check(parsed.ok and parsed.data.tie_reachable_for.is_empty(), "clave ausente = []")
	parsed = RulesScript.parse(base.merged({"tie_reachable_for": ["enemy", "companion"]}))
	_check(parsed.ok and parsed.data.tie_reachable_for == ["enemy", "companion"], "dos roles válidos")
	_check(not RulesScript.parse(base.merged({"tie_reachable_for": ["player"]})).ok, "player no es un rol válido")
	_check(not RulesScript.parse(base.merged({"tie_reachable_for": "enemy"})).ok, "debe ser una lista")

	var saved: Array[String] = Combat.tie_reachable_roles.duplicate()
	Combat.tie_reachable_roles.assign([])
	var off_rules: Dictionary = CombatTelemetryHeader.build_rules()
	var off_hash: String = CombatTelemetry.hash_value(CombatTelemetryHeader.build_config())
	_check(not (off_rules["movement"] as Dictionary).has("tie_reachable_for"), "apagado: la cabecera no lleva la clave")
	Combat.tie_reachable_roles.assign(["enemy"])
	_check(CombatTelemetryHeader.build_rules()["movement"]["tie_reachable_for"] == ["enemy"], "encendido: la cabecera registra los roles")
	_check(CombatTelemetry.hash_value(CombatTelemetryHeader.build_config()) != off_hash, "encendido: config_hash distinto")
	_check(Combat.is_tie_reachable_enabled(E1) and not Combat.is_tie_reachable_enabled(PLAYER), "enemy sí; el protagonista nunca")

	# Aislamiento: mismo estado y mismas entradas que recibiría cada uno.
	var cells: Dictionary = {ME: ORIGIN, "a": Vector2i(9, 5), "b": Vector2i(5, 9)}
	cells.merge(_wall())
	Party.join_party(ALLY, ALLY)
	for actor: String in [ALLY, PLAYER]:
		var plan: Dictionary = _plan(cells, ["a", "b"], Combat.is_tie_reachable_enabled(actor))
		_check(plan == _plan(cells, ["a", "b"], false), "con «enemy» activo, %s recibe el plan de siempre" % actor)
	Combat.tie_reachable_roles.assign(["companion"])
	_check(Combat.is_tie_reachable_enabled(ALLY) and not Combat.is_tie_reachable_enabled(E1), "«companion» no toca a los enemigos")
	Party.leave_party(ALLY)
	Combat.tie_reachable_roles = saved
	var sim: String = FileAccess.get_file_as_string("res://test/tools/sim_player.gd")
	_check(not sim.contains("prefer_reachable") and not sim.contains("is_tie_reachable_enabled"),
		"el protagonista simulado no pasa la preferencia al planificador")


# ================================================================ C: registro

func _state(actor: Vector2i, opponents: Dictionary, others: Dictionary = {}) -> Dictionary:
	var cells: Dictionary = {"e": [actor.x, actor.y]}
	var rivals: Dictionary = {}
	for id: String in opponents:
		cells[id] = [opponents[id].x, opponents[id].y]
		rivals[id] = {"cell": cells[id], "hp": 30.0, "buffs": []}
	for id: String in others:
		cells[id] = [others[id].x, others[id].y]
	return {"in_combat": true, "alive": true, "size": [18, 10], "cells": cells, "actor_cell": cells["e"],
		"budget": 3, "staggered": false, "disarmed": false, "opponents": rivals,
		"offensives": [{"skill_id": LIGHT, "range": 1}], "unavailable": {}, "tie_reachable": true}


## Registro de un turno en el que el actor se movió a `to` (null = no se movió).
func _record(initial: Dictionary, to: Variant, has_decision: bool = true) -> Dictionary:
	var post: Dictionary = {}
	var moves: Array = []
	if to != null:
		moves = [{"from": initial["actor_cell"], "to": [to.x, to.y], "cost": 3}]
	if has_decision:
		post = initial.duplicate(true)
		if to != null:
			post["actor_cell"] = [to.x, to.y]
			post["cells"]["e"] = [to.x, to.y]
	var record: Dictionary = {"turn": 1, "actor": "e", "initial": initial, "post": post, "moves": moves,
		"decision": {"kind": "evaluator", "morale": "", "attack_candidate": false, "chosen": "x",
			"chosen_attack": false} if has_decision else {},
		"seq": 1, "requests": {},
		"close": {"request_id": "", "skipped": true, "staggered": false, "disarmed": false, "fled": false, "reason": ""}}
	TraceScript.classify(record)
	return record


func _test_c_record() -> void:
	print("-- C: registro de la intervención")
	var cells: Dictionary = {"a": Vector2i(9, 5), "b": Vector2i(5, 9)}
	var state: Dictionary = _state(ORIGIN, cells, _wall())
	var dest_array: Array = TraceScript.analyze(_record(state, null))["plan"]["destination"]
	var dest := Vector2i(dest_array[0], dest_array[1])

	var found: Dictionary = _record(state, dest)["intervention"]
	_check(found.type == "cambia" and found.can_attack and found.failure == "" and found.chosen == "b",
		"cambia de objetivo y termina pudiendo atacarlo")
	_check(found.destination == found.observed and found.final_distance == 1, "destino, observado y distancia final")
	var open_state: Dictionary = _state(ORIGIN, cells)
	var plain: Array = TraceScript.analyze(_record(open_state, null))["plan"]["destination"]
	found = _record(open_state, Vector2i(plain[0], plain[1]))["intervention"]
	_check(found.type == "mantiene_alcanzable" and found.chosen == "a" and found.can_attack, "mantiene el menor id, alcanzable")
	var short: Dictionary = state.duplicate(true)
	short["budget"] = 1
	var near: Array = TraceScript.analyze(_record(short, null))["plan"]["destination"]
	found = _record(short, Vector2i(near[0], near[1]))["intervention"]
	_check(found.type == "ninguno_alcanzable" and not found.can_attack and found.failure == "", "ninguno alcanzable: no es un fallo")

	_check(_record(state, null)["intervention"].failure == "movimiento_rechazado", "no se movió → movimiento_rechazado")
	_check(_record(state, dest, false)["intervention"].failure == "sin_decision", "cae por el camino → sin_decision")
	var record: Dictionary = _record(state, Vector2i(5, 6))
	_check(record["intervention"].failure == "sin_explicacion", "acaba en otra casilla → sin_explicacion")
	var counts: Dictionary = TraceScript.count([record], [])
	_check(counts.checks.desempate_sin_explicacion == 1 and counts.checks.replica_distinta == 1, "y los controles lo cuentan")
	record = _record(state, null)   # el juego no se movió aunque había un atacable empatado
	_check(TraceScript.count([record], []).checks.p_empate_atacable == 1, "P con un atacable empatado se detecta")

	var stunned: Dictionary = state.duplicate(true)
	stunned["staggered"] = true
	_check(not _record(stunned, null).has("intervention"), "aturdido: el planificador no se llama, no interviene")


# ================================================================ D: turnos reales

func _test_d_real_turns() -> void:
	print("-- D: turnos reales")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	Party.join_party(ALLY, ALLY)
	var trace: RefCounted = TraceScript.new()
	trace.attach()
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)
	var context := CombatAIContext.new()
	context.set_seed(1000)
	var nodes: Array[Node] = []
	for entity_id: String in [E1] + Array(BLOCKERS):
		context.register_entity(entity_id)
		var enemy_ai := Node.new()
		enemy_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
		enemy_ai.set("enemy_id", entity_id)
		enemy_ai.set("ai_context", context)
		enemy_ai.set("decision_delay", 0.0)
		add_child(enemy_ai)
		nodes.append(enemy_ai)
	context.register_entity(ALLY, false)
	var companion_ai := Node.new()
	companion_ai.set_script(preload("res://core/companions/companion_ai.gd"))
	companion_ai.set("companion_id", ALLY)
	companion_ai.set("ai_context", context)
	companion_ai.set("decision_delay", 0.0)
	add_child(companion_ai)
	nodes.append(companion_ai)
	var saved_range: Array = Combat.range_enforced_roles.duplicate()
	var saved_tie: Array = Combat.tie_reachable_roles.duplicate()
	Combat.range_enforced_roles.assign(["player", "enemy"])

	Combat.tie_reachable_roles.assign([])
	var turn: Dictionary = (await _play(trace, false)).get("turn", {})
	_check(turn.get("category", "") == "P" and turn["detail"]["atacable_empatado"] and not turn.has("intervention"),
		"apagado: el enemigo va hacia la compañera y queda en P (sale %s)" % turn.get("category", "?"))

	Combat.tie_reachable_roles.assign(["enemy"])
	turn = (await _play(trace, false)).get("turn", {})
	var found: Dictionary = turn.get("intervention", {})
	_check(found.get("type", "") == "cambia" and found.get("chosen", "") == PLAYER and found.get("can_attack", false),
		"encendido: cambia al protagonista y termina pudiendo atacarlo (%s)" % str(found))
	_check(turn.get("detail", {}).get("replica_ok", false) and turn.get("category", "") != "P", "réplica igual; ya no es P")

	var result: Dictionary = await _play(trace, true)
	var interventions: Array = result.get("all", {}).get("interventions", [])
	var counts: Dictionary = result.get("all", {}).get("counts", {})
	_check(not result["all"].has("turns") and not counts.has("categories"), "modo tie: sin turnos ni categorías")
	_check(interventions.size() >= 1 and interventions[0]["intervention"]["type"] == "cambia"
		and int(counts["checks"]["replica_distinta"]) == 0, "modo tie: guarda la intervención y compara la réplica")

	await _reset()
	trace.detach()
	Combat.range_enforced_roles.assign(saved_range)
	Combat.tie_reachable_roles.assign(saved_tie)
	_controller.queue_free()
	for node: Node in nodes:
		node.queue_free()
	Party.leave_party(ALLY)
	for entity_id in [PLAYER, E1] + Array(BLOCKERS):
		EntityLifecycle.unregister_everywhere(entity_id)


## Combate con E1 a 4 casillas de la compañera y del protagonista; los otros tres enemigos tapan
## a la compañera. Devuelve {turn: primer registro de E1, all: salida completa de la traza}.
func _play(trace: RefCounted, tie_only: bool) -> Dictionary:
	await _reset()
	var ids: Array[String] = [E1]
	ids.append_array(BLOCKERS)
	for entity_id: String in ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id: String in [PLAYER, ALLY]:
		if Resources.has_entity(entity_id):
			Resources.set_resource(entity_id, "health", 999.0)
			Resources.set_resource(entity_id, "stamina", 999.0)
	trace.begin(tie_only)
	GameLoop.start_combat(ids)
	await _wait_phase(SELECT)
	var board: Object = Combat.get("_board")
	board.reset()
	var wall: Array = _wall().values()
	board.place(E1, ORIGIN)
	board.place(ALLY, Vector2i(9, 5))
	board.place(PLAYER, Vector2i(5, 9))
	for i in BLOCKERS.size():
		board.place(BLOCKERS[i], wall[i])
	_controller.request_skill(DEFEND)
	for i in FRAME_LIMIT:
		await get_tree().process_frame
		if not GameLoop.is_in_combat() or (i > 2 and GameLoop.get_current_phase() == SELECT):
			break
	var all: Dictionary = trace.finish()
	for turn: Dictionary in all.get("turns", []):
		if turn["actor"] == E1:
			return {"turn": turn, "all": all}
	return {"all": all}


func _register(entity_id: String, definition_id: String) -> void:
	if entity_id != PLAYER:
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("escaped")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
