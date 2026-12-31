extends Node
## I-3, Fase 1 — reproducciones de continuaciones de la IA y cierres de turno (SOLO PRUEBAS).
## Spec: docs/integridad_i3_fase1_spec.md. No corrige nada: deja registrado qué hace hoy el juego.
## Ejecutar: F6 sobre test/ia_i3_test.tscn, o .\test\run_ia_tests.ps1 -Solo ia_i3
## Perturbación opcional (retardos aleatorios por fotograma): ... ia_i3_test.tscn -- --jitter=0.05,80
##
## Dos tipos de comprobación:
##   [V] validez: el orden que exige el caso se produjo de verdad.
##   [O] observado: caracterización del comportamiento actual.
##
## El orden lo fija la prueba: los nodos de IA llevan un decision_delay grande y todo lo demás se
## hace antes de que venza. Cada espera de IA tiene un temporizador «marcador» de la MISMA duración,
## creado justo antes que el suyo, así que «el marcador no ha vencido» demuestra que la espera sigue
## pendiente sin depender del reloj de pared. presentation_time_scale se deja en 1 durante los casos
## porque GameLoop crea su espera DENTRO de la reanudación de la IA, fuera del control de la prueba.

const EnemyAIScript := preload("res://core/combat/enemy_ai.gd")
const CompanionAIScript := preload("res://core/companions/companion_ai.gd")

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iai3_e1"
const E2: String = "iai3_e2"
const E3: String = "iai3_e3"
const A1: String = "iai3_a1"
const A2: String = "iai3_a2"
const A3: String = "iai3_a3"
const BASIC: String = "skill.enemy.basic_attack"
const HEAVY: String = "skill.enemy.heavy_attack"
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
const FRAME_LIMIT: int = 6000
const AI_DELAY: float = 0.6       # espera de la IA «antigua» / única
const AI_DELAY_2: float = 1.2
const AI_DELAY_3: float = 1.8
const LOOP_DELAY: float = 0.3     # espera de GameLoop cuando la prueba cierra turnos
const LOOP_HOLD: float = 3.0      # espera de GameLoop que debe seguir pendiente mientras actúa otra IA

var _passed: int = 0
var _failed: int = 0
var _v_ok: int = 0
var _v_fail: int = 0
var _o_ok: int = 0
var _o_fail: int = 0

var _combat_number: int = 0
var _turns: Array[String] = []          # actores que reciben turno (combate en curso)
var _calls: Array[Dictionary] = []      # ejecuciones de CombatSystem (combat_action_started)
var _completions: Array[Dictionary] = []
var _requests: Array[Dictionary] = []   # peticiones emitidas (las acepte GameLoop o no)
var _plan: Dictionary = {}              # actor -> [[nombre, segundos], ...] marcadores del próximo turno
var _fired: Array[String] = []          # marcadores vencidos, en orden
var _nodes: Array[Node] = []
var _on_ended_hook: Callable = Callable()

var _jitter_probability: float = 0.0
var _jitter_max_ms: int = 0
var _jitter_rng := RandomNumberGenerator.new()


func _ready() -> void:
	_read_jitter()
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_enemy_delay: float = GameLoop.enemy_turn_delay
	var saved_companion_delay: float = GameLoop.companion_turn_delay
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
	CombatTelemetry.enabled = false
	# F-H2 y siguientes: sin movimiento ni alcance, en todos los casos.
	var none: Array[String] = []
	Combat.ai_movement_roles = none.duplicate()
	Combat.range_enforced_roles = none.duplicate()

	# Se conectan ANTES de crear ningún nodo de IA: el marcador se crea antes que la espera de la IA.
	EventBus.enemy_turn_started.connect(_on_turn)
	EventBus.companion_turn_started.connect(_on_turn)
	EventBus.combat_action_requested.connect(_on_requested)
	EventBus.combat_action_started.connect(_on_action_started)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.combat_ended.connect(_on_combat_ended)

	print("=== IA-I3 TEST (jitter %.2f, %d ms) ===" % [_jitter_probability, _jitter_max_ms])
	_register(PLAYER, PLAYER_DEFINITION)
	await _case_h1a(false)
	await _case_h1a(true)
	await _case_h1b_freed()
	await _case_h1b_pending("2a: como producción (queue_free en combat_ended, sin combate nuevo)")
	await _case_h1b_pending("2b: combate B arrancado en el mismo fotograma que el fin de A")
	await _case_h1b_pending("2c: FORZADO, no es el orden de producción (B ya en el turno de E1)")
	await _case_h1c()
	await _case_h2()
	await _case_h3a()
	await _case_h3d()
	await _case_h4_enemies()
	await _case_h4_companions()

	await _reset()
	EventBus.enemy_turn_started.disconnect(_on_turn)
	EventBus.companion_turn_started.disconnect(_on_turn)
	EventBus.combat_action_requested.disconnect(_on_requested)
	EventBus.combat_action_started.disconnect(_on_action_started)
	EventBus.combat_action_completed.disconnect(_on_completed)
	EventBus.combat_ended.disconnect(_on_combat_ended)
	_leave_party()
	for entity_id in [PLAYER, E1, E2, E3, A1, A2, A3]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	GameLoop.enemy_turn_delay = saved_enemy_delay
	GameLoop.companion_turn_delay = saved_companion_delay
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("V: %d OK, %d fallos | O: %d OK, %d fallos" % [_v_ok, _v_fail, _o_ok, _o_fail])
	print("=== IA-I3: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _read_jitter() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--jitter="):
			var parts: PackedStringArray = argument.trim_prefix("--jitter=").split(",")
			_jitter_probability = parts[0].to_float()
			_jitter_max_ms = parts[1].to_int()
	_jitter_rng.randomize()   # RNG propio: no consume el de las tiradas


func _process(_delta: float) -> void:
	if _jitter_probability > 0.0 and _jitter_rng.randf() < _jitter_probability:
		OS.delay_msec(_jitter_rng.randi_range(1, _jitter_max_ms))


func _v(cond: bool, label: String) -> void:
	if cond:
		_v_ok += 1
	else:
		_v_fail += 1
	_record(cond, "[V] " + label)


func _o(cond: bool, label: String) -> void:
	if cond:
		_o_ok += 1
	else:
		_o_fail += 1
	_record(cond, "[O] " + label)


func _record(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _note(text: String) -> void:
	print("  OBS   ", text)


# ================================================================ observación

func _on_turn(actor_id: String) -> void:
	_turns.append(actor_id)
	for entry: Array in _plan.get(actor_id, []):
		_marker(String(entry[0]), float(entry[1]))
	_plan.erase(actor_id)


func _marker(marker_name: String, seconds: float) -> void:
	get_tree().create_timer(GameLoop.presentation_delay(seconds)).timeout.connect(
		func() -> void: _fired.append(marker_name))


func _on_requested(data: Dictionary) -> void:
	_requests.append(data.duplicate())


## Se emite al entrar en CombatSystem, antes de cobrar nada.
func _on_action_started(data: Dictionary) -> void:
	var actor: String = data.get("actor", "")
	var call_record: Dictionary = {
		"combat": _combat_number,
		"actor": actor,
		"skill": data.get("skill_id", ""),
		"request_id": int(data.get("request_id", -1)),
		"seq": int(data.get("decision_seq", -1)),
		"step": GameLoop.get_turn_step_id(),
		"current": String(GameLoop.get("_current_acting_entity")),
		"idx": _idx(),
		"cidx": _cidx(),
		"after_marker": _fired.back() if not _fired.is_empty() else "-",
		"before": _numbers(actor, String(data.get("skill_id", "")), String(data.get("target", ""))),
		"target": data.get("target", ""),
	}
	_close_after()   # dos ejecuciones síncronas seguidas: cierra la anterior antes de la nueva
	_calls.append(call_record)
	_close_after.call_deferred()   # cuando termine la cadena síncrona (coste y cooldown ya aplicados)
	_note("execute #%d combate %d actor %s (turno de %s) skill %s paso %d idx %d/%d marcador «%s» antes: %s" % [
		_calls.size(), _combat_number, actor, call_record["current"], call_record["skill"],
		call_record["step"], call_record["idx"], call_record["cidx"], call_record["after_marker"],
		str(call_record["before"])])


func _on_completed(result: Dictionary) -> void:
	_completions.append(result.duplicate())
	_note("completada combate %d actor %s skipped=%s success=%s" % [
		_combat_number, result.get("actor", ""), str(result.get("skipped", false)), str(result.get("success", false))])


func _on_combat_ended(_result: String) -> void:
	if _on_ended_hook.is_valid():
		_on_ended_hook.call()


func _idx() -> int:
	return GameLoop.current_turn_index


func _cidx() -> int:
	return int(GameLoop.get("_companion_turn_index"))


func _numbers(actor: String, skill_id: String, target: String) -> Dictionary:
	var numbers: Dictionary = {}
	if Resources.has_entity(actor):
		numbers["pv"] = Resources.get_resource_amount(actor, "health")
		numbers["sta"] = Resources.get_resource_amount(actor, "stamina")
		if not skill_id.is_empty():
			numbers["cd"] = Skills.get_cooldown_remaining(actor, skill_id)
	if not target.is_empty() and Resources.has_entity(target):
		numbers["pv_objetivo"] = Resources.get_resource_amount(target, "health")
	return numbers


## Estado justo después de la última ejecución, si aún no se ha anotado.
func _close_after() -> void:
	if _calls.is_empty() or _calls.back().has("after"):
		return
	var call_record: Dictionary = _calls.back()
	call_record["after"] = _numbers(call_record["actor"], call_record["skill"], call_record["target"])


## Estado después, para cada ejecución registrada, y secuencia del caso.
func _print_after() -> void:
	for i in _calls.size():
		_note("execute #%d después: %s" % [i + 1, str(_calls[i].get("after", {}))])
	_note("secuencia de turnos (combate %d): %s | peticiones %d, ejecuciones %d, completadas %d | paso %d, idx %d/%d, turno de %s, fase %s" % [
		_combat_number, str(_turns), _requests.size(), _calls.size(), _completions.size(),
		GameLoop.get_turn_step_id(), _idx(), _cidx(), GameLoop.get("_current_acting_entity"),
		GameLoopSystem.TurnPhase.keys()[GameLoop.get_current_phase()]])


func _clear_log() -> void:
	_turns.clear()
	_calls.clear()
	_completions.clear()
	_requests.clear()
	_fired.clear()


# ================================================================ utilidades

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _join_party(ids: Array) -> void:
	for companion_id in ids:
		Party.join_party(companion_id, ALLY_DEFINITION)


func _leave_party() -> void:
	for member in Party.get_party_members().duplicate():
		Party.leave_party(member)


func _reset() -> void:
	_on_ended_hook = Callable()
	_plan.clear()
	for node in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	Narrative.clear_flag("flag.player_downed")


func _wait_until(condition: Callable, label: String) -> bool:
	for i in FRAME_LIMIT:
		if condition.call():
			return true
		await get_tree().process_frame
	_v(false, "espera agotada: %s" % label)
	return false


func _wait_phase(phase: int, label: String) -> bool:
	return await _wait_until(func() -> bool:
		return GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase, label)


func _wait_marker(marker_name: String) -> void:
	await _wait_until(func() -> bool: return _fired.has(marker_name), "marcador %s" % marker_name)
	for i in 3:
		await get_tree().process_frame


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Arranca un combate (desde fuera de combate) y lo deja en el turno del protagonista.
func _begin_combat(enemies: Array) -> void:
	for entity_id in enemies:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER] + Party.get_party_members():
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	_combat_number += 1
	var typed: Array[String] = []
	typed.assign(enemies)
	GameLoop.start_combat(typed)
	await _wait_phase(SELECT, "turno del protagonista")


func _start(case_name: String, enemies: Array) -> void:
	await _reset()
	_leave_party()
	print("-- %s" % case_name)
	seed(20261231)
	GameLoop.presentation_time_scale = 1.0
	GameLoop.enemy_turn_delay = LOOP_DELAY
	GameLoop.companion_turn_delay = LOOP_DELAY
	_combat_number = 0
	_clear_log()
	await _begin_combat(enemies)


## Nodo de IA real. `seq_base` marca de qué nodo sale cada petición (decision_seq).
func _add_ai(script: GDScript, property: String, actor_id: String, delay: float, seq_base: int) -> Node:
	var context := CombatAIContext.new()
	context.set_seed(seq_base + 7)
	for i in seq_base:
		context.next_decision_seq()
	var node: Node = script.new()
	node.set(property, actor_id)
	node.set("decision_delay", delay)
	node.set("ai_context", context)
	add_child(node)
	_nodes.append(node)
	return node


func _complete(actor: String) -> void:
	EventBus.combat_action_completed.emit({
		"actor": actor, "skipped": true, "success": false, "request_id": -1, "reason": "test",
	})


func _request(actor: String, skill_id: String) -> void:
	EventBus.combat_action_requested.emit({
		"actor": actor, "skill_id": skill_id, "target": PLAYER,
		"request_id": Combat.next_request_id(), "source": "ai",
	})


func _kill(entity_id: String) -> void:
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


# ================================================================ F-H1a / F-H1c

func _case_h1a(connected: bool) -> void:
	var variant: String = "nodo antiguo CONECTADO" if connected else "nodo antiguo desconectado"
	await _start("F-H1a (%s)" % variant, [E1, E2, E3])
	await _h1_body(false, connected)


func _case_h1c() -> void:
	await _reset()
	_leave_party()
	print("-- F-H1c (CompanionAI, nodo antiguo desconectado)")
	seed(20261231)
	GameLoop.presentation_time_scale = 1.0
	GameLoop.enemy_turn_delay = LOOP_DELAY
	GameLoop.companion_turn_delay = LOOP_DELAY
	_combat_number = 0
	_clear_log()
	_join_party([A1, A2, A3])
	await _begin_combat([E1])
	await _h1_body(true, false)


## Combate A (turno ya en SELECT): IA antigua esperando; combate B con los mismos ids antes de que venza.
func _h1_body(companion: bool, connected: bool) -> void:
	var actor: String = A1 if companion else E1
	var script: GDScript = CompanionAIScript if companion else EnemyAIScript
	var property: String = "companion_id" if companion else "enemy_id"
	var turn_signal: Signal = EventBus.companion_turn_started if companion else EventBus.enemy_turn_started
	var handler: String = "_on_companion_turn_started" if companion else "_on_enemy_turn_started"
	var phase: int = COMPANION_PHASE if companion else ENEMY_PHASE

	var old_node: Node = _add_ai(script, property, actor, AI_DELAY, 100)
	_plan[actor] = [["antigua(i)", AI_DELAY]]
	GameLoop.end_player_turn_from_special_action()
	_v(GameLoop.get_current_phase() == phase and _turns == [actor], "combate A: %s tiene el turno y su IA espera (%s)" % [actor, str(_turns)])
	if not connected:
		turn_signal.disconnect(Callable(old_node, handler))
	GameLoop.end_combat("defeat")
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	_turns.clear()
	_completions.clear()
	await _begin_combat([E1] if companion else [E1, E2, E3])
	if connected:
		old_node.set("decision_delay", AI_DELAY_2)   # solo afecta a la espera que cree en B
		_add_ai(script, property, actor, AI_DELAY_3, 200)
		_plan[actor] = [["antigua(ii)", AI_DELAY_2], ["nueva(iii)", AI_DELAY_3]]
	else:
		_add_ai(script, property, actor, AI_DELAY_2, 200)
		_plan[actor] = [["nueva", AI_DELAY_2]]
	# La espera de GameLoop tras el primer cierre debe seguir pendiente cuando despierten las demás.
	GameLoop.enemy_turn_delay = LOOP_HOLD
	GameLoop.companion_turn_delay = LOOP_HOLD
	GameLoop.end_player_turn_from_special_action()
	_v(GameLoop.get_current_phase() == phase and _turns == [actor], "combate B: llega al turno de %s (%s)" % [actor, str(_turns)])
	_v(not _fired.has("antigua(i)") and _calls.is_empty(), "la espera creada en A sigue pendiente cuando B ya está en el turno de %s" % actor)
	var index_before: int = _cidx() if companion else _idx()
	var step_b: int = GameLoop.get_turn_step_id()

	var last_marker: String = "nueva(iii)" if connected else "nueva"
	await _wait_marker(last_marker)
	var index_after: int = _cidx() if companion else _idx()
	_print_after()
	for i in _calls.size():
		var c: Dictionary = _calls[i]
		_note("atribución #%d: tras el marcador «%s», decision_seq %d (100+ = nodo antiguo, 200+ = nuevo), actor %s, turno de %s" % [
			i + 1, c["after_marker"], c["seq"], c["actor"], c["current"]])
	_note("índice antes %d, después %d; paso al entrar en el turno de B %d" % [index_before, index_after, step_b])

	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	if not connected:
		_o(_calls.size() >= 1 and _calls[0]["after_marker"] == "antigua(i)" and _calls[0]["seq"] < 200 and _calls[0]["combat"] == 2,
			"la continuación creada en A ejecuta en B")
		_o(_calls.size() == 2 and _calls[1]["after_marker"] == "nueva" and _calls[1]["seq"] >= 200, "la del nodo nuevo ejecuta una segunda")
		_o(index_after == index_before + 2, "el índice sube 2 (%d → %d)" % [index_before, index_after])
		var turns_at_close: int = _turns.size()
		await _wait_until(func() -> bool: return _turns.size() > turns_at_close, "siguiente turno")
		for i in 3:
			await get_tree().process_frame
		_note("secuencia tras la espera: %s" % str(_turns))
		_o(_turns == ([actor, A3] if companion else [actor, E3]), "el segundo actor se salta (%s)" % str(_turns))
	else:
		# Sin afirmaciones de resultado: la spec §5.3 pide registrar.
		_note("variante conectada: %d peticiones, %d ejecuciones, índice %d → %d" % [_requests.size(), _calls.size(), index_before, index_after])
		await _wait_seconds(LOOP_HOLD + 0.5)
		_note("tras vencer las esperas de GameLoop: secuencia %s, ronda %d, fase %s" % [str(_turns), GameLoop.round_number,
			GameLoopSystem.TurnPhase.keys()[GameLoop.get_current_phase()]])


# ================================================================ F-H1b

func _case_h1b_freed() -> void:
	await _start("F-H1b (1): el nodo se libera y después vence la espera", [E1])
	var node: Node = _add_ai(EnemyAIScript, "enemy_id", E1, AI_DELAY, 100)
	_plan[E1] = [["antigua", AI_DELAY]]
	GameLoop.end_player_turn_from_special_action()
	_on_ended_hook = func() -> void: node.queue_free()   # como combat_production_scene
	GameLoop.end_combat("defeat")
	_on_ended_hook = Callable()
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	var node_ref: WeakRef = weakref(node)   # una lambda no puede capturar un nodo que se va a liberar
	await _wait_until(func() -> bool: return node_ref.get_ref() == null, "nodo liberado")
	_v(not _fired.has("antigua"), "el nodo ya está liberado y la espera aún no ha vencido")
	_turns.clear()
	await _begin_combat([E1])
	GameLoop.end_player_turn_from_special_action()
	_v(GameLoop.get_current_phase() == ENEMY_PHASE and not _fired.has("antigua"),
		"combate B en el turno de E1 (nada que proteja salvo la liberación) antes del vencimiento")
	var index_before: int = _idx()
	await _wait_marker("antigua")
	_print_after()
	_o(_requests.is_empty() and _calls.is_empty() and _idx() == index_before, "no hay petición")


## (2) La espera vence con queue_free() solicitado y el nodo aún sin liberar. SOLO REGISTRA.
## El marcador previo y el de B/posterior duran lo mismo que la espera de la IA y la encierran.
func _case_h1b_pending(label: String) -> void:
	var variant: String = label.substr(0, 2)
	await _start("F-H1b (%s)" % label, [E1])
	var node: Node = _add_ai(EnemyAIScript, "enemy_id", E1, AI_DELAY, 100)
	var probe: Dictionary = {}
	var on_ended := func() -> void: node.queue_free()

	var before_resume := func() -> void:
		probe["frame_pre"] = Engine.get_process_frames()
		if variant == "2c":
			node.queue_free()
		else:
			_on_ended_hook = on_ended
			GameLoop.end_combat("defeat")
			_on_ended_hook = Callable()
		if variant == "2b":
			GameLoop.current_game_state = GameLoopSystem.GameState.MENU
			_combat_number += 1
			var typed: Array[String] = [E1]
			GameLoop.start_combat(typed)
		probe["pre_valid"] = is_instance_valid(node)
		probe["pre_queued"] = is_instance_valid(node) and node.is_queued_for_deletion()
		probe["in_combat"] = GameLoop.is_in_combat()
		probe["phase"] = GameLoopSystem.TurnPhase.keys()[GameLoop.get_current_phase()]

	# Orden de creación de los temporizadores: marcador previo → espera de la IA → marcador posterior.
	var on_first_turn := func(_id: String) -> void:
		get_tree().create_timer(GameLoop.presentation_delay(AI_DELAY)).timeout.connect(before_resume)
	# `_on_turn` y la IA ya están conectados; para quedar ANTES de la IA se la reconecta detrás.
	var ai_callback := Callable(node, "_on_enemy_turn_started")
	EventBus.enemy_turn_started.disconnect(ai_callback)
	EventBus.enemy_turn_started.connect(on_first_turn, CONNECT_ONE_SHOT)
	EventBus.enemy_turn_started.connect(ai_callback)
	var on_after := func(_id: String) -> void:
		get_tree().create_timer(GameLoop.presentation_delay(AI_DELAY)).timeout.connect(func() -> void:
			probe["frame_post"] = Engine.get_process_frames()
			probe["post_valid"] = is_instance_valid(node)
			probe["post_queued"] = is_instance_valid(node) and node.is_queued_for_deletion()
			probe["done"] = true)
	EventBus.enemy_turn_started.connect(on_after, CONNECT_ONE_SHOT)

	GameLoop.end_player_turn_from_special_action()
	if variant == "2c":
		EventBus.enemy_turn_started.disconnect(ai_callback)
		GameLoop.end_combat("defeat")
		GameLoop.current_game_state = GameLoopSystem.GameState.MENU
		_turns.clear()
		await _begin_combat([E1])
		GameLoop.enemy_turn_delay = LOOP_HOLD
		GameLoop.end_player_turn_from_special_action()
		_v(probe.is_empty() and GameLoop.get_current_phase() == ENEMY_PHASE, "B está en el turno de E1 antes de que venza la espera de A")
	var index_before: int = _idx()
	await _wait_until(func() -> bool: return probe.get("done", false), "sondas de la liberación pendiente")
	for i in 3:
		await get_tree().process_frame
	_v(probe.get("pre_valid", false) and probe.get("pre_queued", false),
		"justo antes de reanudarse: queue_free solicitado y nodo sin liberar")
	_v(probe.get("post_valid", false) and probe.get("post_queued", false),
		"justo después de reanudarse: el nodo seguía sin liberar (luego estaba vivo al reanudarse)")
	_v(probe.get("frame_pre", -1) == probe.get("frame_post", -2),
		"las dos sondas y el vencimiento caen en el mismo fotograma (%s / %s)" % [str(probe.get("frame_pre")), str(probe.get("frame_post"))])
	_v(not is_instance_valid(node), "el nodo se libera al acabar ese fotograma")
	_print_after()
	_note("al reanudarse: en combate=%s, fase=%s" % [str(probe.get("in_combat")), str(probe.get("phase"))])
	_note("RESULTADO (%s): peticiones %d, ejecuciones %d, índice %d → %d" % [variant, _requests.size(), _calls.size(), index_before, _idx()])


# ================================================================ F-H2 y F-H3

func _case_h2() -> void:
	await _start("F-H2: petición de IA tras cerrarse su turno, con E2 de turno", [E1, E2])
	_add_ai(EnemyAIScript, "enemy_id", E1, AI_DELAY, 100)
	_plan[E1] = [["E1", AI_DELAY]]
	GameLoop.end_player_turn_from_special_action()
	Combat.apply_buff(E1, {"buff_type": "guaranteed_hit", "uses_left": 1, "turns_left": 3})
	_complete(E1)
	await _wait_until(func() -> bool: return _turns.has(E2), "turno de E2")
	_v(not _fired.has("E1") and _calls.is_empty(), "E2 tiene el turno antes de que venza la espera de E1")
	_v(not Combat.is_ai_movement_enabled(E1) and Combat.get_movement_left(E1) == 0, "sin movimiento para E1 (política desactivada)")
	var cell: Vector2i = Combat.get_board_snapshot().cell_of(E1)
	var index_before: int = _idx()
	var step_before: int = GameLoop.get_turn_step_id()
	_completions.clear()
	await _wait_marker("E1")
	_print_after()
	_v(Combat.get_board_snapshot().cell_of(E1) == cell, "no hubo recorrido de movimiento (casilla %s)" % str(cell))
	_note("camino de decisión: decide_and_act sin _movement_step → _decide → AIActionRequester.begin")
	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	var one: bool = _calls.size() == 1
	_o(one and _calls[0]["actor"] == E1 and _calls[0]["current"] == E2, "E1 ejecuta en el turno de E2")
	var paid: bool = false
	var damaged: bool = false
	if one:
		var before: Dictionary = _calls[0]["before"]
		var after: Dictionary = _numbers(E1, _calls[0]["skill"], _calls[0]["target"])
		paid = after["sta"] < before["sta"] or after["cd"] > before["cd"]
		damaged = after.get("pv_objetivo", 0.0) < before.get("pv_objetivo", 0.0)
		_note("coste: estamina %s → %s, cooldown %s → %s; PV del objetivo %s → %s" % [str(before["sta"]), str(after["sta"]),
			str(before["cd"]), str(after["cd"]), str(before.get("pv_objetivo")), str(after.get("pv_objetivo"))])
	_o(paid, "paga (estamina o cooldown)")
	_o(damaged, "daña")
	_o(_idx() == index_before and GameLoop.get_turn_step_id() == step_before and String(GameLoop.get("_current_acting_entity")) == E2,
		"índice y paso sin cambios; sigue el turno de E2")


func _case_h3a() -> void:
	await _start("F-H3a: dos cierres del mismo actor en el mismo paso", [E1, E2, E3])
	GameLoop.end_player_turn_from_special_action()
	var step: int = GameLoop.get_turn_step_id()
	var index_start: int = _idx()
	_v(_turns == [E1] and GameLoop.get("_current_acting_entity") == E1, "E1 tiene el turno")
	_complete(E1)
	var index_one: int = _idx()
	_v(index_one == index_start + 1 and GameLoop.get("_current_acting_entity") == E1, "tras el primer cierre el índice avanza y E1 sigue siendo el actor")
	_v(_turns == [E1] and GameLoop.get_turn_step_id() == step, "segundo cierre antes de que se active E2 (mismo paso)")
	_complete(E1)
	var index_two: int = _idx()
	_note("índice %d → %d → %d" % [index_start, index_one, index_two])
	await _wait_seconds(LOOP_DELAY + 0.4)
	_print_after()
	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	_o(index_two == index_start + 2, "el índice sube 2")
	_o(_turns == [E1, E3], "sigue E3 y no E2 (%s)" % str(_turns))


func _case_h3d() -> void:
	await _start("F-H3d: segunda petición del mismo actor tras su cierre", [E1, E2, E3])
	GameLoop.end_player_turn_from_special_action()
	var step: int = GameLoop.get_turn_step_id()
	var index_start: int = _idx()
	_request(E1, BASIC)
	var index_one: int = _idx()
	_v(_calls.size() == 1 and index_one == index_start + 1, "E1 cierra con un ataque")
	_v(GameLoop.get("_current_acting_entity") == E1 and _turns == [E1] and GameLoop.get_turn_step_id() == step,
		"la segunda petición llega durante la espera (mismo paso, E2 sin turno)")
	_request(E1, HEAVY)
	var index_two: int = _idx()
	await _wait_seconds(LOOP_DELAY + 0.4)
	_print_after()
	_note("índice %d → %d → %d" % [index_start, index_one, index_two])
	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	_o(_calls.size() == 2 and _calls[1]["actor"] == E1 and _calls[1]["current"] == E1, "segunda ejecución")
	_o(index_two == index_start + 2 and _turns == [E1, E3], "E2 se salta (%s)" % str(_turns))


# ================================================================ F-H4

func _case_h4_enemies() -> void:
	await _start("F-H4 (enemigos): cierra E1 y muere E2 antes de recibir turno", [E1, E2, E3])
	GameLoop.end_player_turn_from_special_action()
	var step: int = GameLoop.get_turn_step_id()
	var index_start: int = _idx()
	_v(_turns == [E1], "E1 tiene el turno; E2 no lo ha tenido")
	_v(Resources.get_resource_amount(E2, "health") > 0.0, "E2 vivo antes del cierre de E1")
	_complete(E1)
	var index_closed: int = _idx()
	_v(index_closed == index_start + 1 and GameLoop.get_active_enemies().find(E2) == index_closed, "tras cerrar E1 el índice apunta a E2")
	_v(_turns == [E1] and GameLoop.get_turn_step_id() == step, "E2 muere antes de que se procese su turno y el de E3")
	_kill(E2)
	var index_dead: int = _idx()
	_note("índice %d → %d (cierre) → %d (muerte de E2); activos %s" % [index_start, index_closed, index_dead, str(GameLoop.get_active_enemies())])
	_v(_turns == [E1] and GameLoop.get_turn_step_id() == step, "la muerte no abrió ningún turno")
	await _wait_seconds(LOOP_DELAY + 0.4)
	_print_after()
	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	_o(_turns == [E1, E1], "vuelve a actuar E1 y no E3 (%s)" % str(_turns))


func _case_h4_companions() -> void:
	await _reset()
	_leave_party()
	print("-- F-H4 (compañeros): cierra A1 y muere A2 antes de recibir turno")
	seed(20261231)
	GameLoop.presentation_time_scale = 1.0
	GameLoop.enemy_turn_delay = LOOP_DELAY
	GameLoop.companion_turn_delay = LOOP_DELAY
	_combat_number = 0
	_clear_log()
	_join_party([A1, A2, A3])
	await _begin_combat([E1])
	GameLoop.end_player_turn_from_special_action()
	var step: int = GameLoop.get_turn_step_id()
	var index_start: int = _cidx()
	_v(_turns == [A1], "A1 tiene el turno; A2 no lo ha tenido")
	_v(Resources.get_resource_amount(A2, "health") > 0.0, "A2 vivo antes del cierre de A1")
	_complete(A1)
	var index_closed: int = _cidx()
	_v(index_closed == index_start + 1 and Party.get_active_members().find(A2) == index_closed, "tras cerrar A1 el índice apunta a A2")
	_v(_turns == [A1] and GameLoop.get_turn_step_id() == step, "A2 muere antes de que se procese su turno y el de A3")
	_kill(A2)
	var index_dead: int = _cidx()
	_note("índice de compañeros %d → %d (cierre) → %d (muerte de A2); activos %s" % [index_start, index_closed, index_dead, str(Party.get_active_members())])
	_v(_turns == [A1] and GameLoop.get_turn_step_id() == step, "la muerte no abrió ningún turno")
	await _wait_seconds(LOOP_DELAY + 0.4)
	_print_after()
	# CARACTERIZACIÓN: describe el comportamiento actual; la corrección de I-3 la invertirá.
	_o(_turns == [A1, A1], "vuelve a actuar A1 y no A3 (%s)" % str(_turns))
