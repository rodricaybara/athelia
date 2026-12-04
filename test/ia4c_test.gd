extends Node
## Test IA-4c: contrato de resultados del combate (desenlace, estados, cierre en GameLoop,
## telemetría y turnos cuando alguien cae por un tick).
## Ejecutar: abrir test/ia4c_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
## Arranca combates reales sin interfaz ni IA: SceneOrchestrator se desconecta mientras dura la
## prueba y los turnos de companions y enemigos los cierra la propia prueba.
## No provoca advertencias a propósito.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "ia4c_e1"
const E2: String = "ia4c_e2"
const E3: String = "ia4c_e3"
const A1: String = "ia4c_a1"
const A2: String = "ia4c_a2"
const TMP_DIR: String = "user://ia4c_test_logs"
const FRAME_LIMIT: int = 600
const CONTRACT_FILES: Array[String] = [
	"res://core/combat/combat_result.gd",
	"res://core/game_loop_system.gd",
	"res://core/combat/combat_system.gd",
	"res://core/combat/escape_module.gd",
	"res://core/ai/morale_model.gd",
	"res://core/ai/combat_telemetry_header.gd",
	"res://scenes/combat/combat_production_scene.gd",
]

var _passed: int = 0
var _failed: int = 0
## Orden de las señales de cierre y último resultado recibido.
var _closing: Array = []
var _result: Dictionary = {}
var _payload: Dictionary = {}
var _fled_at_ended: bool = true
var _player_hp_at_ready: float = -1.0
## Turnos observados.
var _companion_turns: Array = []
var _enemy_turns: Array = []
var _drive: bool = false


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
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

	EventBus.combat_result_ready.connect(_on_result_ready)
	EventBus.combat_ended.connect(_on_ended)
	EventBus.companion_turn_started.connect(_on_companion_turn)
	EventBus.enemy_turn_started.connect(_on_enemy_turn)
	EventBus.round_started.connect(_on_round)

	print("=== IA-4c TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Party.join_party(A1, ALLY_DEFINITION)
	Party.join_party(A2, ALLY_DEFINITION)

	_test_a_outcome()
	_test_b_status()
	await _test_c_roster()
	await _test_d_closing()
	await _test_e_telemetry()
	await _test_f_turns()
	_test_g_contracts()

	await _reset()
	EventBus.combat_result_ready.disconnect(_on_result_ready)
	EventBus.combat_ended.disconnect(_on_ended)
	EventBus.companion_turn_started.disconnect(_on_companion_turn)
	EventBus.enemy_turn_started.disconnect(_on_enemy_turn)
	EventBus.round_started.disconnect(_on_round)
	Party.leave_party(A1)
	Party.leave_party(A2)
	for entity_id in [PLAYER, E1, E2, E3]:
		EntityLifecycle.unregister_everywhere(entity_id)
	Narrative.clear_flag("flag.player_downed")
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	print("=== IA-4c: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ A y B: reglas puras

func _test_a_outcome() -> void:
	print("-- A: desenlace")
	# [escaped, enemigos activos, protagonista caído, companion en pie, esperado]
	var table: Array = [
		[false, 2, false, true, ""],
		[false, 2, false, false, ""],
		[false, 2, true, true, ""],
		[false, 2, true, false, "defeat"],
		[false, 0, false, false, "victory"],
		[false, 0, true, true, "victory"],
		[false, 0, true, false, "victory"],
		[true, 2, false, true, "escaped"],
		[true, 0, false, true, "escaped"],
	]
	for row in table:
		var outcome: String = CombatResult.evaluate_outcome(row[0], row[1], row[2], row[3])
		_check(outcome == row[4], "escaped=%s enemigos=%d caído=%s companion=%s → '%s'" % [row[0], row[1], row[2], row[3], outcome])


func _test_b_status() -> void:
	print("-- B: estados")
	_check(CombatResult.status_of("enemy", 0.0, false, false) == CombatResult.CombatantStatus.DEAD, "enemigo a 0 PV: DEAD")
	_check(CombatResult.status_of("enemy", 5.0, true, false) == CombatResult.CombatantStatus.FLED, "enemigo huido: FLED")
	_check(CombatResult.status_of("enemy", 5.0, false, false) == CombatResult.CombatantStatus.ALIVE, "enemigo en pie: ALIVE")
	_check(CombatResult.status_of("player", 0.0, false, false) == CombatResult.CombatantStatus.INCAPACITATED, "aliado a 0 PV: INCAPACITATED")
	_check(CombatResult.status_of("player", 3.0, false, true) == CombatResult.CombatantStatus.INCAPACITATED, "companion marcado: INCAPACITATED")
	_check(CombatResult.status_of("player", 1.0, false, false) == CombatResult.CombatantStatus.ALIVE, "aliado con 1 PV: ALIVE")
	_check(CombatResult.status_name(CombatResult.CombatantStatus.FLED) == "FLED" and CombatResult.status_name(CombatResult.CombatantStatus.DEAD) == "DEAD", "nombres para el registro")


# ================================================================ C: composición

func _test_c_roster() -> void:
	print("-- C: composición del resultado")
	var encounter := CombatEncounterDefinition.new()
	var reinforcements: Array[String] = [E3]
	encounter.reinforcement_enemy_ids = reinforcements
	encounter.reinforcement_delay_rounds = 1
	_register(E3, ENEMY_DEFINITION)
	await _start([E1, E2], encounter)
	_kill(E1)
	_kill(E2)
	_check(GameLoop.is_in_combat(), "con un refuerzo en pie el combate sigue")
	_kill(E3)
	var ids: Array = _result.get("combatants", []).map(func(c: Dictionary) -> String: return c["id"])
	_check(ids == [PLAYER, A1, A2, E1, E2, E3], "cada combatiente una vez, muertos y refuerzo incluidos %s" % str(ids))
	_check(_side(E3) == "enemy" and _side(A1) == "player" and _side(PLAYER) == "player", "bandos player / enemy")
	_check(_result.get("outcome") == "victory" and _result.get("rounds") == 1 and _result.get("player_rescued") == false, "outcome, rounds y sin rescate")
	var combatants: Array = _result.get("combatants", [])
	_check(_result.is_read_only() and combatants.is_read_only() and (combatants[0] as Dictionary).is_read_only(), "resultado de solo lectura")


# ================================================================ D: cierre en GameLoop

func _test_d_closing() -> void:
	print("-- D: cierre")

	await _start([E1, E2])
	_kill(A1)
	_kill(PLAYER)
	_check(GameLoop.is_in_combat() and _closing.is_empty(), "last stand: con un companion en pie sigue")
	_kill(E1)
	_kill(E2)
	_check(_closing == ["ready", "ended"], "combat_result_ready justo antes de combat_ended, una vez %s" % str(_closing))
	_check(_result.get("outcome") == "victory" and _result.get("player_rescued") == true, "victoria con rescate")
	_check(_player_hp_at_ready == 1.0 and _status(PLAYER) == CombatResult.CombatantStatus.ALIVE, "rescate a 1 PV antes de construir el resultado")
	_check(_status(A1) == CombatResult.CombatantStatus.INCAPACITATED and _status(A2) == CombatResult.CombatantStatus.ALIVE, "el companion caído figura INCAPACITATED")
	_check(Resources.get_resource_amount(A1, "health") == 1.0, "Party lo revive después, sin tocar el resultado")
	_check(_status(E1) == CombatResult.CombatantStatus.DEAD and _status(E2) == CombatResult.CombatantStatus.DEAD, "enemigos DEAD")

	await _start([E1, E2])
	Combat._apply_flee(E1)
	_kill(E2)
	_check(_result.get("outcome") == "victory", "huido sin retirar cuenta como inactivo")
	_check(_status(E1) == CombatResult.CombatantStatus.FLED and _status(E2) == CombatResult.CombatantStatus.DEAD, "FLED y DEAD en el mismo combate")
	_check(not _fled_at_ended, "en combat_ended Combat ya ha borrado los huidos")

	await _start([E1, E2])
	_check(GameLoop.register_player_escape(), "escape registrado")
	_check(_result.get("outcome") == "escaped" and _closing == ["ready", "ended"], "escaped por la misma evaluación")
	_check(_status(E1) == CombatResult.CombatantStatus.ALIVE and _status(PLAYER) == CombatResult.CombatantStatus.ALIVE, "todos ALIVE tras huir")
	_check(not GameLoop.register_player_escape(), "fuera de combate no se registra")

	await _start([E1])
	Combat._escape_module.attempt_escape(0)
	Combat._on_player_turn_started()
	_check(_result.get("outcome") == "escaped" and not GameLoop.is_in_combat(), "la huida de Combat termina con escaped")

	await _start([E1])
	_kill(A1)
	_kill(A2)
	_kill(PLAYER)
	_check(_result.get("outcome") == "defeat" and _result.get("player_rescued") == false, "derrota sin nadie en pie")
	_check(_status(PLAYER) == CombatResult.CombatantStatus.INCAPACITATED and _status(A1) == CombatResult.CombatantStatus.INCAPACITATED and _status(E1) == CombatResult.CombatantStatus.ALIVE, "estados de la derrota")


# ================================================================ E: telemetría

func _test_e_telemetry() -> void:
	print("-- E: telemetría")
	await _start([E1, E2])
	Combat._apply_flee(E1)
	_kill(E2)
	var entries: Dictionary = {}
	for entry in _payload.get("statuses", []):
		entries[entry["id"]] = entry
	_check(entries.has(E1) and entries[E1]["status"] == "FLED" and entries[E1]["side"] == "enemy", "statuses: huido")
	_check(entries.has(E1) and (entries[E1]["conditions"] as Array).has(CombatTags.CONDITION_FLED), "conditions conserva fled")
	_check(entries.has(E2) and entries[E2]["status"] == "DEAD", "statuses: muerto")
	_check(_payload.get("player_rescued") == false, "player_rescued en combat_end")

	_clean_tmp()
	CombatTelemetry.log_dir = TMP_DIR
	CombatTelemetry.enabled = true
	var telemetry := CombatTelemetry.new()
	var opened: bool = telemetry.begin({})
	var path: String = telemetry.current_path()
	telemetry.end(_payload)
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n", false)
	var last: Variant = JSON.parse_string(lines[lines.size() - 1]) if not lines.is_empty() else null
	_check(opened and last is Dictionary and last.get("event") == "combat_end" and (last.get("statuses", []) as Array).size() == 5, "combat_end escrito en el .jsonl")
	_clean_tmp()

	var aborted: Dictionary = CombatTelemetryHeader.build_end_payload("aborted", 3, [E1], null, [])
	_check(aborted["player_rescued"] == null and aborted["statuses"][0]["status"] == null and aborted["statuses"][0]["side"] == null, "cierre aborted: sin resultado")
	var scene: String = _code_of("res://scenes/combat/combat_production_scene.gd")
	_check(scene.contains("combat_result_ready.connect(_on_combat_result_ready)"), "la escena construye combat_end en combat_result_ready")


# ================================================================ F: turnos y caídas por tick

func _test_f_turns() -> void:
	print("-- F: caídas por tick")
	await _start([E1, E2, E3])
	var enemies: Array[String] = GameLoop.get_active_enemies()
	_bleed(A1)
	_bleed(enemies[1])
	_drive = true
	GameLoop.end_player_turn_from_special_action()
	await _wait_until(_is_second_round_choice)
	_check(Party.is_incapacitated(A1) and Resources.get_resource_amount(enemies[1], "health") <= 0.0, "los dos han caído por su tick")
	_check(_companion_turns == [A1, A2], "no se salta al siguiente companion %s" % str(_companion_turns))
	_check(_enemy_turns == Array(enemies), "no se salta al siguiente enemigo %s" % str(_enemy_turns))

	# Antes de que empiece el turno del jugador: el tick lo derriba dentro de player_turn_started.
	await _reset()
	_prepare([E1])
	var enemies_f2: Array[String] = [E1]
	GameLoop.start_combat(enemies_f2)
	_bleed(PLAYER)
	Combat._escape_module.attempt_escape(0)
	await _wait_until(func() -> bool: return GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE)
	_check(Resources.get_resource_amount(PLAYER, "health") <= 0.0, "el protagonista cae por su tick")
	_check(GameLoop.is_in_combat() and _closing.is_empty(), "caído no huye")
	_check(not Combat._escape_module.is_pending(), "la huida pendiente se cancela")
	_check(GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE, "caído no actúa: turno de companions")


func _is_second_round_choice() -> bool:
	return GameLoop.round_number == 2 and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT


# ================================================================ G: contratos

func _test_g_contracts() -> void:
	print("-- G: contratos")
	var ended_args: Array = []
	var ready_args: Array = []
	for info in EventBus.get_signal_list():
		if info["name"] == "combat_ended":
			ended_args = info["args"]
		elif info["name"] == "combat_result_ready":
			ready_args = info["args"]
	_check(ended_args.size() == 1 and ended_args[0]["type"] == TYPE_STRING, "combat_ended(String) intacta")
	_check(ready_args.size() == 1 and ready_args[0]["type"] == TYPE_DICTIONARY, "combat_result_ready(Dictionary)")
	_check(CombatTelemetry.AI_VERSION == "0.6.0", "AI_VERSION sin cambios")
	_check(not _code_of("res://core/combat/combat_system.gd").contains("end_combat("), "Combat ya no llama a end_combat")
	var temporal: Array[String] = []
	for path in CONTRACT_FILES:
		if FileAccess.get_file_as_string(path).contains("TEMPORAL IA-4"):
			temporal.append(path.get_file())
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-4 %s" % str(temporal))


# ================================================================ señales

func _on_result_ready(result: Dictionary) -> void:
	_closing.append("ready")
	_result = result
	_player_hp_at_ready = Resources.get_resource_amount(PLAYER, "health")
	var roster: Array = result["combatants"].map(func(c: Dictionary) -> String: return c["id"])
	_payload = CombatTelemetryHeader.build_end_payload(result["outcome"], result["rounds"], roster, null, [], result)


func _on_ended(_outcome: String) -> void:
	_closing.append("ended")
	_fled_at_ended = Combat.is_fled(E1)


func _on_companion_turn(companion_id: String) -> void:
	if not _drive:
		return
	_companion_turns.append(companion_id)
	# Como CompanionAI: un incapacitado cierra el turno en el acto.
	if Party.is_incapacitated(companion_id):
		_complete(companion_id)
	else:
		_complete.call_deferred(companion_id)


func _on_enemy_turn(enemy_id: String) -> void:
	if not _drive:
		return
	_enemy_turns.append(enemy_id)
	_complete.call_deferred(enemy_id)


func _on_round(round_number: int) -> void:
	if round_number >= 2:
		_drive = false


func _complete(actor: String) -> void:
	EventBus.combat_action_completed.emit({
		"actor": actor, "skipped": true, "success": false, "request_id": -1, "reason": "test",
	})


# ================================================================ utilidades

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


## Deja el juego fuera de combate, listo para el siguiente escenario.
func _reset() -> void:
	_drive = false
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	Narrative.clear_flag("flag.player_downed")


## Combatientes sanos y registros de la prueba vacíos.
func _prepare(enemy_ids: Array) -> void:
	for entity_id in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER, A1, A2]:
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	_closing.clear()
	_result = {}
	_payload = {}
	_fled_at_ended = true
	_companion_turns.clear()
	_enemy_turns.clear()


## Arranca un combate real y espera a que el jugador pueda elegir acción.
func _start(enemy_ids: Array, encounter: CombatEncounterDefinition = null) -> void:
	await _reset()
	_prepare(enemy_ids)
	var typed: Array[String] = []
	typed.assign(enemy_ids)
	GameLoop.start_combat(typed, encounter)
	await _wait_until(func() -> bool: return GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT)


func _wait_until(condition: Callable) -> void:
	for i in FRAME_LIMIT:
		if condition.call():
			return
		await get_tree().process_frame
	_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)


## 0 PV y aviso de muerte, como hace Combat al aplicar daño.
func _kill(entity_id: String) -> void:
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


## Sangrado letal que actúa en el próximo turno de su dueño.
func _bleed(entity_id: String) -> void:
	var buff: Dictionary = {"buff_type": "bleeding", "value": 9999.0, "expires_on": "turn", "turns_left": 3}
	Combat.apply_buff(entity_id, buff)
	buff["skip_first_tick"] = false


func _entry(entity_id: String) -> Dictionary:
	for combatant in _result.get("combatants", []):
		if combatant["id"] == entity_id:
			return combatant
	return {}


func _status(entity_id: String) -> int:
	return _entry(entity_id).get("status", -1)


func _side(entity_id: String) -> String:
	return _entry(entity_id).get("side", "")


func _code_of(path: String) -> String:
	var code: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		code += line.split("#")[0] + "\n"
	return code


func _clean_tmp() -> void:
	var dir: DirAccess = DirAccess.open(TMP_DIR)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)
