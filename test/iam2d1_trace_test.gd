extends Node
## Test M-2D.1: la traza pasiva de turnos enemigos (test/tools/combat_turn_trace.gd).
## A-C usan tableros y señales construidos a mano; D juega turnos reales.
## Ejecutar: abrir test/iam2d1_trace_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2d1*
## Para colocar fichas se toca el tablero privado de Combat (get("_board")), como en iam2c_a2_test.

const TraceScript = preload("res://test/tools/combat_turn_trace.gd")
const PLAYER: String = "player"
const E1: String = "iam2d1_e1"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const LIGHT: String = "skill.attack.light"
const DEFEND: String = "skill.combat.defend"
const FRAME_LIMIT: int = 900
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const HOME: Vector2i = Vector2i(5, 5)

var _passed: int = 0
var _failed: int = 0
var _states: Array = []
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

	print("=== IA-M2D1 TRACE TEST ===")
	_test_a_categories()
	_test_b_changes()
	_test_c_association()
	await _test_d_real_turns()

	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	print("=== IA-M2D1 TRACE: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ constructores

## Estado de 18×10 con alcance 1. `opponents` y `others` son {id: Vector2i}.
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
		"offensives": [{"skill_id": LIGHT, "range": 1}], "unavailable": {}}


## Copia del estado con el actor movido.
func _moved(state: Dictionary, to: Vector2i) -> Dictionary:
	var copy: Dictionary = state.duplicate(true)
	copy["actor_cell"] = [to.x, to.y]
	copy["cells"]["e"] = [to.x, to.y]
	return copy


func _record(initial: Dictionary, post: Dictionary, options: Dictionary = {}) -> Dictionary:
	var moves: Array = []
	if not post.is_empty() and post["actor_cell"] != initial["actor_cell"]:
		moves = [{"from": initial["actor_cell"], "to": post["actor_cell"], "cost": 1}]
	var attack: bool = options.get("attack", false)
	var requests: Dictionary = {}
	if attack or options.has("rejected"):
		requests["7"] = {"skill_id": LIGHT, "target": "a", "attack": true, "reserve": false,
			"failed": options.get("rejected", "")}
	var record: Dictionary = {
		"turn": 1, "actor": "e", "initial": initial, "post": post, "moves": moves,
		"decision": {"kind": "evaluator", "morale": options.get("morale", ""), "attack_candidate": true,
			"chosen": "x", "chosen_attack": attack or options.has("rejected")},
		"seq": 1, "requests": requests,
		"close": {"request_id": "7" if attack else "", "skipped": false, "staggered": false,
			"disarmed": false, "fled": options.get("fled", false), "reason": ""},
	}
	for key: String in ["decision", "close"]:
		if options.get("no_" + key, false):
			record[key] = {}
	TraceScript.classify(record)
	return record


func _expect(record: Dictionary, category: String, sub: String, label: String) -> void:
	var found: String = String(record["detail"].get("motivo", record["detail"].get("tipo", "")))
	_check(record["category"] == category and found == sub,
		"%s → %s %s (sale %s %s)" % [label, category, sub, record["category"], found])


# ================================================================ pruebas

func _test_a_categories() -> void:
	print("-- A: una prueba por categoría y subtipo")
	var near: Dictionary = _state(HOME, {"a": Vector2i(6, 5)})
	var far: Dictionary = _state(HOME, {"a": Vector2i(17, 5)})
	_expect(_record(near, near, {"attack": true}), "A", "", "ataque resuelto")

	var stunned: Dictionary = far.duplicate(true)
	stunned["staggered"] = true
	var record: Dictionary = _record(stunned, stunned)
	_expect(record, "B", "aturdido", "aturdido sin nadie a alcance")
	_check(record["detail"]["g"] == false, "G informativo en B")
	_expect(_record(near, near, {"morale": "BROKEN"}), "B", "moral_rota", "moral rota")
	_expect(_record(near, near, {"fled": true, "morale": "BROKEN"}), "B", "huida", "huida")
	var unarmed: Dictionary = near.duplicate(true)
	unarmed["offensives"] = []
	_expect(_record(unarmed, unarmed), "B", "sin_ofensiva", "sin ofensiva utilizable")

	# L1: el rival tiene sus 8 vecinas ocupadas.
	var ring: Dictionary = {}
	for i in 8:
		var offsets: Array = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
			Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
		ring["o%d" % i] = Vector2i(10, 5) + offsets[i]
	var walled: Dictionary = _state(HOME, {"a": Vector2i(10, 5)}, ring)
	_expect(_record(walled, walled), "L", "L1", "rival rodeado")
	# L2: es el actor el que está encerrado.
	var cage: Dictionary = {}
	for id: String in ring:
		cage[id] = ring[id] - Vector2i(10, 5) + HOME
	var caged: Dictionary = _state(HOME, {"a": Vector2i(17, 5)}, cage)
	_expect(_record(caged, caged), "L", "L2", "actor encerrado")
	_expect(_record(far, _moved(far, Vector2i(8, 5))), "L", "L3", "rival a 12 casillas")

	# Diagonal bloqueada: con las dos ortogonales ocupadas no se puede salir en esa dirección.
	var corner: Dictionary = _state(Vector2i(0, 0), {"a": Vector2i(2, 2)}, {"o1": Vector2i(1, 0), "o2": Vector2i(0, 1)})
	_expect(_record(corner, corner), "L", "L2", "diagonal bloqueada por las dos ortogonales")

	# P de objetivo único: el más cercano (a) está tapado; a b sí se llega.
	var blockers: Dictionary = {}
	var cells: Array = [Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 0), Vector2i(4, 1)]
	for i in cells.size():
		blockers["o%d" % i] = cells[i]
	var single: Dictionary = _state(Vector2i(0, 0), {"a": Vector2i(3, 0), "b": Vector2i(0, 4)}, blockers)
	var plan: Dictionary = TraceScript.analyze(_record(single, single))["plan"]
	var destination: Vector2i = Vector2i(plan["destination"][0], plan["destination"][1])
	record = _record(single, _moved(single, destination))
	_expect(record, "P", "objetivo_unico", "el planificador solo mira al más cercano")
	_check(plan["target"] == "a" and record["detail"]["objetivos_atacables"] == ["b"], "planificaba a «a»; atacable «b»")
	_check(record["detail"]["replica_ok"], "réplica igual al movimiento observado")
	var open_path: Dictionary = _state(HOME, {"a": Vector2i(8, 5)})
	_expect(_record(open_path, open_path), "P", "P_ruta", "control de fidelidad: había ruta y no se movió")
	_expect(_record(open_path, _moved(open_path, Vector2i(5, 6))), "P", "P_casilla", "control de fidelidad: se movió a otra casilla")

	record = _record(near, near)
	_expect(record, "D", "", "podía atacar y eligió otra cosa")
	_check(record["detail"]["ataque_no_seleccionado"] and not record["detail"]["ataque_rechazado"], "no seleccionado")
	record = _record(near, near, {"rejected": "ON_COOLDOWN"})
	_expect(record, "D", "", "ataque rechazado")
	_check(record["detail"]["ataque_rechazado"] and not record["detail"]["ataque_no_seleccionado"], "rechazado, no «no seleccionado»")


func _test_b_changes() -> void:
	print("-- B: X y los cambios entre estado esperado y posterior")
	var base: Dictionary = _state(HOME, {"a": Vector2i(8, 5)}, {"o1": Vector2i(1, 1)})
	var moved: Dictionary = _moved(base, Vector2i(7, 5))
	_expect(_record(base, moved), "D", "", "el desplazamiento propio no invalida")

	var dead: Dictionary = base.duplicate(true)
	dead["alive"] = false
	_expect(_record(dead, moved), "X", "sin_vida", "actor sin vida en la captura")
	_expect(_record(base, moved, {"no_close": true}), "X", "sin_cierre", "sin cierre")
	_expect(_record(base, {}, {"no_decision": true}), "X", "sin_decision", "sin decisión")

	var post: Dictionary = moved.duplicate(true)
	post["opponents"].erase("a")
	post["cells"].erase("a")
	_expect(_record(base, post), "X", "cambio_conjunto", "un rival sale del conjunto")
	post = moved.duplicate(true)
	post["opponents"]["a"]["cell"] = [9, 5]
	post["cells"]["a"] = [9, 5]
	_expect(_record(base, post), "X", "cambio_posicion", "un rival cambia de casilla")
	var two_moves: Dictionary = _record(base, moved)
	two_moves["moves"].append(two_moves["moves"][0])
	TraceScript.classify(two_moves)
	_expect(two_moves, "X", "cambio_posicion_actor", "más de un movimiento")
	post = moved.duplicate(true)
	post["cells"].erase("o1")
	_expect(_record(base, post), "X", "cambio_ocupacion", "otro ocupante desaparece")
	post = moved.duplicate(true)
	post["offensives"] = []
	_expect(_record(base, post), "X", "cambio_ofensivas", "cambian las ofensivas")
	post = moved.duplicate(true)
	post["opponents"]["a"]["hp"] = 10.0
	var record: Dictionary = _record(base, post)
	_expect(record, "D", "", "un cambio de vida solo se anota")
	_check(record["changes"].has("cambio_vida_estado"), "queda en changes con esperado y observado")


func _test_c_association() -> void:
	print("-- C: asociación de eventos al turno")
	var trace: RefCounted = TraceScript.new()
	trace.enemy_check = func(actor: String) -> bool: return actor == "e"
	trace.state_provider = func(_actor: String) -> Dictionary: return _states.pop_front()
	var near: Dictionary = _state(HOME, {"a": Vector2i(6, 5)})
	var decision: Callable = func(seq: int) -> void:
		trace._on_decision({"actor_id": "e", "decision_seq": seq, "candidates": [], "chosen": {}, "morale_state": null})
	var started: Callable = func(seq: int, request_id: int) -> void:
		trace._on_action_started({"actor": "e", "decision_seq": seq, "request_id": request_id, "skill_id": LIGHT, "target": "a"})

	trace.begin()
	_states = [near, near]
	trace._on_turn_started("e")
	decision.call(1)
	decision.call(1)   # el reintento repite la señal
	started.call(1, 10)
	trace._on_action_completed({"actor": "e", "request_id": 10})
	trace._on_action_completed({"actor": "e", "request_id": 10})   # segundo cierre

	_states = [near, near]
	trace._on_turn_started("e")
	decision.call(1)   # atrasada: su decision_seq no avanza
	trace._on_action_completed({"actor": "e", "request_id": 10})   # tardío del turno anterior
	decision.call(2)
	trace._on_moved("e", HOME, Vector2i(5, 6), [] as Array[Vector2i], 1, 2)   # movimiento tras decidir
	trace._on_action_completed({"actor": "e", "request_id": -1, "skipped": true, "decision_seq": 2})

	_states = [near]
	trace._on_turn_started("e")
	trace._on_action_completed({"actor": "e", "request_id": -1, "skipped": true, "decision_seq": null})
	var result: Dictionary = trace.finish()

	var turns: Array = result["turns"]
	var reasons: Array = result["unassigned"].map(func(u: Dictionary) -> String: return u["signal"] + ":" + u["motivo"])
	_check(turns.size() == 3, "tres turnos, cada uno cerrado una vez (%d)" % turns.size())
	_check(turns[0]["category"] == "A" and turns[0]["requests"].size() == 1, "el primero es A pese al reintento")
	_check(turns[1]["category"] == "D" and turns[1]["moves"].is_empty(), "el segundo cierra con skipped y decision_seq, sin el movimiento ambiguo")
	_check(turns[2]["category"] == "X" and turns[2]["detail"]["motivo"] == "sin_cierre", "sin id ni decision_seq no se asocia → X")
	_check(reasons == ["combat_action_completed:tardio", "ai_decision_made:tardio", "combat_action_completed:ambiguo",
		"combatant_moved:ambiguo", "combat_action_completed:ambiguo"], "eventos sin asociar: %s" % str(reasons))


func _test_d_real_turns() -> void:
	print("-- D: turnos reales")
	_register(PLAYER, PLAYER_DEFINITION)
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	var trace: RefCounted = TraceScript.new()
	trace.attach()   # antes que el nodo de IA, como en el runner
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)
	var context := CombatAIContext.new()
	context.set_seed(1000)
	context.register_entity(E1)
	var enemy_ai := Node.new()
	enemy_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
	enemy_ai.set("enemy_id", E1)
	enemy_ai.set("ai_context", context)
	enemy_ai.set("decision_delay", 0.0)
	add_child(enemy_ai)
	var saved_range: Array = Combat.range_enforced_roles.duplicate()
	Combat.range_enforced_roles.assign(["player", "enemy"])

	var turn: Dictionary = await _play(trace, Vector2i(6, 5))
	_check(turn.get("category", "") == "A" or turn.get("category", "") == "D", "adyacente → A o D (sale %s)" % turn.get("category", "?"))
	turn = await _play(trace, Vector2i(17, 5))
	_check(turn.get("category", "") == "L" and turn["detail"]["tipo"] == "L3", "a 12 casillas → L3 (sale %s %s)" % [turn.get("category", "?"), str(turn.get("detail", {}))])
	_check(turn.get("moves", []).size() == 1 and turn["detail"].get("replica_ok", false), "se movió y la réplica coincide")
	turn = await _play(trace, Vector2i(17, 5), func() -> void: Combat.apply_buff(E1, {"buff_type": "staggered", "expires_on": "use"}))
	_check(turn.get("category", "") == "B" and turn["detail"]["motivo"] == "aturdido", "aturdido y lejos → B (sale %s %s)" % [turn.get("category", "?"), str(turn.get("detail", {}))])

	# Cierre que termina el combate: se prueba con varias semillas hasta que el golpe mate.
	var ended: bool = false
	for attempt in 12:
		turn = await _play(trace, Vector2i(6, 5), func() -> void:
			Resources.set_resource(PLAYER, "health", 1.0)
			Combat.apply_buff(E1, {"buff_type": "guaranteed_hit", "expires_on": "use"}))
		if not GameLoop.is_in_combat():
			ended = true
			break
	_check(ended and turn.get("category", "") == "A", "el golpe que termina el combate queda como A (sale %s)" % turn.get("category", "?"))

	await _reset()
	trace.detach()
	Combat.range_enforced_roles.assign(saved_range)
	_controller.queue_free()
	enemy_ai.queue_free()
	for entity_id in [PLAYER, E1]:
		EntityLifecycle.unregister_everywhere(entity_id)


# ================================================================ utilidades

## Juega un turno enemigo con el enemigo en `enemy_cell` y devuelve su registro.
func _play(trace: RefCounted, enemy_cell: Vector2i, prepare: Callable = Callable()) -> Dictionary:
	await _reset()
	_register(E1, ENEMY_DEFINITION)
	Resources.set_resource(PLAYER, "health", 999.0)
	Resources.set_resource(PLAYER, "stamina", 999.0)
	trace.begin()
	GameLoop.start_combat([E1] as Array[String])
	await _wait_phase(SELECT)
	var board: Object = Combat.get("_board")
	board.reset()
	board.place(PLAYER, HOME)
	board.place(E1, enemy_cell)
	if prepare.is_valid():
		prepare.call()
	_controller.request_skill(DEFEND)
	for i in FRAME_LIMIT:
		await get_tree().process_frame
		if not GameLoop.is_in_combat() or (i > 2 and GameLoop.get_current_phase() == SELECT):
			break
	var turns: Array = trace.finish()["turns"]
	return {} if turns.is_empty() else turns[0]


func _register(entity_id: String, definition_id: String) -> void:
	EntityLifecycle.unregister_everywhere(entity_id) if entity_id != PLAYER else null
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
