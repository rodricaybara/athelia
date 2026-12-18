extends Node
## Test M-2R (continuaciones de turno): una espera de turno solo puede actuar si el combate y el
## paso de turno que la crearon siguen siendo los vigentes (GameLoop._turn_step_id).
## Ejecutar: abrir test/iam2r_continuations_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2r*
## Arranca combates reales sin interfaz ni IA: SceneOrchestrator se desconecta mientras dura la
## prueba y los turnos de companions y enemigos los cierra la propia prueba.
## Usa tiempo real (SceneTreeTimer) a propósito: lo que se prueba es qué hace una espera REAL que
## vence en otro combate. No provoca advertencias a propósito (salvo, sin la guarda, el aviso de
## «_end_turn() ignorado» de la sección C, que es justo el síntoma).
##
## Secciones:  A avance normal · B T1/T5 espera del combate anterior en un combate nuevo ·
## C T2 espera tras end_combat · D T3 compañeros (dos rutas) · E T6/T8 ajustes legítimos de índice ·
## F continuación duplicada · G T9 retenciones de presentación.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2r_e1"
const E2: String = "iam2r_e2"
const E3: String = "iam2r_e3"
const A1: String = "iam2r_a1"
const A2: String = "iam2r_a2"
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ENEMY_PHASE: int = GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE
const COMPANION_PHASE: int = GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
const FRAME_LIMIT: int = 900
const STALE_DELAY: float = 0.5     # espera que se deja pendiente a propósito (escala 1)
const HOME: Vector2i = Vector2i(2, 5)
const FAR: Vector2i = Vector2i(14, 5)

var _passed: int = 0
var _failed: int = 0
var _drive: bool = false
var _enemy_starts: Array[String] = []
var _companion_starts: Array[String] = []
var _rounds: Array[int] = []


func _ready() -> void:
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
	GameLoop.presentation_time_scale = 0.0

	EventBus.enemy_turn_started.connect(_on_enemy_turn)
	EventBus.companion_turn_started.connect(_on_companion_turn)
	EventBus.round_started.connect(_on_round)
	EventBus.turn_phase_changed.connect(_on_phase)

	print("=== IA-M2R (continuaciones) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	await _test_a_normal_flow()
	await _test_b_new_combat()
	await _test_c_after_end()
	await _test_d_companions()
	await _test_e_legitimate_adjustments()
	await _test_f_duplicate()
	await _test_g_holds()

	await _reset()
	EventBus.enemy_turn_started.disconnect(_on_enemy_turn)
	EventBus.companion_turn_started.disconnect(_on_companion_turn)
	EventBus.round_started.disconnect(_on_round)
	EventBus.turn_phase_changed.disconnect(_on_phase)
	_leave_party()
	for entity_id in [PLAYER, E1, E2, E3, A1, A2]:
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
	print("=== IA-M2R (continuaciones): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ observación

func _on_enemy_turn(enemy_id: String) -> void:
	_enemy_starts.append(enemy_id)
	if _drive:
		_complete.call_deferred(enemy_id)


func _on_companion_turn(companion_id: String) -> void:
	_companion_starts.append(companion_id)
	if _drive:
		_complete.call_deferred(companion_id)


func _on_round(round_number: int) -> void:
	_rounds.append(round_number)


func _on_phase(phase: int) -> void:
	if _drive and phase == SELECT:
		GameLoop.end_player_turn_from_special_action.call_deferred()


## Cierra el turno de `actor` como lo haría su IA (acción saltada, sin request_id).
func _complete(actor: String) -> void:
	EventBus.combat_action_completed.emit({
		"actor": actor, "skipped": true, "success": false, "request_id": -1, "reason": "test",
	})


func _discards() -> int:
	var value: Variant = GameLoop.get("stale_continuations_discarded")
	return int(value) if value != null else 0


func _clear_log() -> void:
	_enemy_starts.clear()
	_companion_starts.clear()
	_rounds.clear()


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


func _roles(movement: Array, enforced: Array) -> void:
	var moving: Array[String] = []
	moving.assign(movement)
	Combat.ai_movement_roles = moving
	var ranged: Array[String] = []
	ranged.assign(enforced)
	Combat.range_enforced_roles = ranged


func _reset() -> void:
	_drive = false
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
	_check(false, "espera agotada: %s" % label)
	return false


func _wait_phase(phase: int, label: String) -> bool:
	return await _wait_until(func() -> bool:
		return GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase, label)


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Combate real con `enemies` (y la party actual) parado en SELECT, con escala 0.
func _start(enemies: Array) -> void:
	await _reset()
	for entity_id in enemies:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER] + Party.get_party_members():
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	GameLoop.presentation_time_scale = 0.0
	_clear_log()
	var typed: Array[String] = []
	typed.assign(enemies)
	GameLoop.start_combat(typed)
	await _wait_phase(SELECT, "turno del protagonista")


## Combate parado en el turno del primer enemigo (sin compañeros) o del primer compañero.
func _start_at(enemies: Array, phase: int) -> void:
	await _start(enemies)
	GameLoop.end_player_turn_from_special_action()
	await _wait_phase(phase, "fase %d" % phase)


func _place(cells: Dictionary) -> void:
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s" % entity_id)


# ================================================================ pruebas

## A (T4, T7) — el avance normal no descarta nada y no duplica turnos.
func _test_a_normal_flow() -> void:
	print("-- A: avance normal (T4, T7)")
	_join_party([A1, A2])
	var before: int = _discards()
	await _start([E1, E2, E3])
	GameLoop.presentation_time_scale = 0.05   # esperas reales, pero cortas
	_drive = true
	GameLoop.end_player_turn_from_special_action()
	await _wait_until(func() -> bool: return _rounds.size() >= 3, "tres rondas")
	_drive = false
	var enemies: Array[String] = [E1, E2, E3]
	_check(_rounds == [1, 2, 3], "las rondas avanzan: %s" % str(_rounds))
	_check(_enemy_starts == enemies + enemies, "cada enemigo actúa una vez por ronda: %s" % str(_enemy_starts))
	_check(_companion_starts == [A1, A2, A1, A2], "cada compañero actúa una vez por ronda: %s" % str(_companion_starts))
	_check(_discards() == before, "avance normal: cero descartes (%d)" % (_discards() - before))
	_leave_party()


## B (T1, T5) — la espera de un combate anterior vence durante el turno de un enemigo del nuevo.
func _test_b_new_combat() -> void:
	print("-- B: espera de un combate anterior en un combate nuevo (T1, T5)")
	_roles(["enemy"], ["enemy"])
	await _start_at([E1], ENEMY_PHASE)
	GameLoop.enemy_turn_delay = STALE_DELAY
	GameLoop.presentation_time_scale = 1.0
	var t0: int = Time.get_ticks_msec()
	_complete(E1)                              # el turno de E1 se cierra: queda una espera de 0,5 s
	GameLoop.presentation_time_scale = 0.0     # el temporizador ya tiene su duración
	var before: int = _discards()
	GameLoop.end_combat("defeat")              # el combate A termina con la espera pendiente
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	await _start_at([E1], ENEMY_PHASE)         # combate B, de inmediato, parado en el turno de E1
	var reached: int = Time.get_ticks_msec() - t0
	_check(reached < int(STALE_DELAY * 1000.0) - 100, "validez: el combate B llega a su turno antes de que venza la espera (%d ms)" % reached)
	_place({PLAYER: HOME, E1: FAR})
	_clear_log()
	_enemy_starts.append(E1)                   # el turno de E1 en B ya había empezado antes de limpiar
	var moved: Dictionary = Combat.request_move(E1, FAR + Vector2i(-1, 0))
	var left: int = Combat.get_movement_left(E1)
	_check(bool(moved.get("ok", false)), "E1 gasta movimiento en B (le quedan %d)" % left)
	await _wait_seconds(STALE_DELAY + 0.3)     # vence la espera del combate A
	_check(_enemy_starts == [E1], "T1: no se duplica enemy_turn_started (%s)" % str(_enemy_starts))
	_check(Combat.get_movement_left(E1) == left, "T5: el presupuesto de movimiento no se reasigna (%d → %d)" % [left, Combat.get_movement_left(E1)])
	_check(GameLoop.get_current_phase() == ENEMY_PHASE and GameLoop.is_in_combat(), "el turno de E1 en B sigue abierto")
	_check(_discards() == before + 1, "la espera obsoleta se descarta y se anota (%d)" % (_discards() - before))
	GameLoop.enemy_turn_delay = 0.8
	_roles([], [])


## C (T2) — una espera pendiente no actúa tras end_combat.
func _test_c_after_end() -> void:
	print("-- C: espera tras end_combat (T2)")
	await _start_at([E1], ENEMY_PHASE)
	GameLoop.enemy_turn_delay = 0.3
	GameLoop.presentation_time_scale = 1.0
	_complete(E1)
	GameLoop.presentation_time_scale = 0.0
	var before: int = _discards()
	GameLoop.end_combat("defeat")
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	_clear_log()
	await _wait_seconds(0.6)
	_check(_enemy_starts.is_empty() and _rounds.is_empty(), "no se emite ningún turno ni ronda (%s, %s)" % [str(_enemy_starts), str(_rounds)])
	_check(not GameLoop.is_in_combat() and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.ROUND_START, "el estado queda como lo dejó end_combat")
	_check(_discards() == before + 1, "la espera obsoleta se descarta y se anota (%d)" % (_discards() - before))
	GameLoop.enemy_turn_delay = 0.8


## D (T3) — compañeros: las dos rutas de continuación.
func _test_d_companions() -> void:
	print("-- D: compañeros, dos rutas (T3)")
	_join_party([A1])
	for route in 2:
		await _start_at([E1], COMPANION_PHASE)
		GameLoop.companion_turn_delay = STALE_DELAY
		GameLoop.presentation_time_scale = 1.0
		var t0: int = Time.get_ticks_msec()
		if route == 0:
			_complete(A1)                                      # vía combat_action_completed
		else:
			EventBus.companion_action_completed.emit(A1, {})   # vía companion_action_completed
		GameLoop.presentation_time_scale = 0.0
		var before: int = _discards()
		GameLoop.end_combat("defeat")
		GameLoop.current_game_state = GameLoopSystem.GameState.MENU
		await _start_at([E1], COMPANION_PHASE)
		var reached: int = Time.get_ticks_msec() - t0
		_check(reached < int(STALE_DELAY * 1000.0) - 100, "ruta %d, validez: el combate B llega a su turno antes de que venza la espera (%d ms)" % [route, reached])
		_clear_log()
		_companion_starts.append(A1)
		await _wait_seconds(STALE_DELAY + 0.3)
		_check(_companion_starts == [A1], "ruta %d: no se duplica companion_turn_started (%s)" % [route, str(_companion_starts)])
		_check(GameLoop.get_current_phase() == COMPANION_PHASE, "ruta %d: el turno de A1 en B sigue abierto" % route)
		_check(_discards() == before + 1, "ruta %d: la espera obsoleta se descarta y se anota (%d)" % [route, _discards() - before])
	GameLoop.companion_turn_delay = 0.5
	_leave_party()


## E (T6, T8) — los ajustes legítimos de índice durante la espera no la descartan.
func _test_e_legitimate_adjustments() -> void:
	print("-- E: ajustes legítimos de índice (T6, T8)")
	# T6a: un enemigo huye y se retira al cerrar su acción (el índice se corrige antes de la espera).
	await _start_at([E1, E2, E3], ENEMY_PHASE)
	GameLoop.enemy_turn_delay = 0.2
	GameLoop.presentation_time_scale = 1.0
	var before: int = _discards()
	_clear_log()
	_enemy_starts.append(E1)
	EventBus.enemy_fled.emit(E1)
	_complete(E1)
	GameLoop.presentation_time_scale = 0.0
	await _wait_seconds(0.5)
	_check(_enemy_starts == [E1, E2], "T6a: tras la huida de E1 sigue E2, sin saltarse a nadie (%s)" % str(_enemy_starts))
	_check(_discards() == before, "T6a: la huida no descarta la espera (%d)" % (_discards() - before))

	# T6b: el enemigo que acaba de actuar muere DURANTE la espera (p. ej. por un contragolpe): el
	# índice se corrige mientras la espera pende y el siguiente ocupa su sitio.
	await _start_at([E1, E2, E3], ENEMY_PHASE)
	GameLoop.enemy_turn_delay = 0.2
	GameLoop.presentation_time_scale = 1.0
	before = _discards()
	_clear_log()
	_enemy_starts.append(E1)
	_complete(E1)
	GameLoop.presentation_time_scale = 0.0
	Resources.set_resource(E1, "health", 0.0)
	EventBus.character_died.emit(E1)
	await _wait_seconds(0.5)
	_check(_enemy_starts == [E1, E2], "T6b: tras morir E1 durante la espera sigue E2, sin saltarse a nadie (%s)" % str(_enemy_starts))
	_check(_discards() == before, "T6b: la muerte durante la espera no la descarta (%d)" % (_discards() - before))

	# T8: un compañero se levanta durante la espera (M-2R ajusta _companion_turn_index).
	_join_party([A1, A2])
	await _start_at([E1], COMPANION_PHASE)
	GameLoop.companion_turn_delay = 0.2
	GameLoop.presentation_time_scale = 1.0
	before = _discards()
	_complete(A1)
	GameLoop.presentation_time_scale = 0.0
	GameLoop.notify_combatant_stood_up(A1)
	var advanced: bool = await _wait_until(func() -> bool:
		return GameLoop.get_current_phase() != COMPANION_PHASE or _companion_starts.size() >= 2, "el turno avanza tras levantarse el compañero")
	_check(advanced, "T8: el turno avanza (no se congela)")
	_check(_discards() == before, "T8: levantarse durante la espera no la descarta (%d)" % (_discards() - before))
	GameLoop.enemy_turn_delay = 0.8
	GameLoop.companion_turn_delay = 0.5
	_leave_party()


## F — continuación duplicada: la segunda no avanza el flujo otra vez.
func _test_f_duplicate() -> void:
	print("-- F: continuación duplicada")
	await _start_at([E1, E2, E3], ENEMY_PHASE)
	GameLoop.enemy_turn_delay = 0.2
	GameLoop.presentation_time_scale = 1.0
	var before: int = _discards()
	_clear_log()
	_complete(E1)
	_complete(E1)      # el mismo cierre, repetido mientras la primera espera aún pende
	GameLoop.presentation_time_scale = 0.0
	await _wait_seconds(0.5)
	_check(_enemy_starts.size() == 1, "solo un enemy_turn_started tras dos cierres del mismo turno (%s)" % str(_enemy_starts))
	_check(_discards() == before + 1, "la segunda espera se descarta (%d)" % (_discards() - before))
	GameLoop.enemy_turn_delay = 0.8


## G (T9) — las retenciones de presentación siguen liberándose.
func _test_g_holds() -> void:
	print("-- G: retenciones de presentación (T9)")
	await _reset()
	GameLoop.hold_presentation("iam2r:a")
	_register(E1, ENEMY_DEFINITION)
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	_check(not GameLoop.is_presentation_held("iam2r:a"), "start_combat limpia las retenciones del combate anterior")
	await _wait_phase(SELECT, "turno del protagonista")
	GameLoop.hold_presentation("iam2r:b")
	GameLoop.end_combat("defeat")
	_check(not GameLoop.is_presentation_held("iam2r:b"), "end_combat limpia las retenciones")
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	GameLoop.presentation_time_scale = 1.0     # con escala 0 el tope de espera es 0 y no hay nada que medir
	GameLoop.hold_presentation("iam2r:c")
	get_tree().create_timer(0.1).timeout.connect(func() -> void: GameLoop.release_presentation("iam2r:c"))
	var start: int = Time.get_ticks_msec()
	await GameLoop.wait_presentation()
	var elapsed: int = Time.get_ticks_msec() - start
	_check(elapsed >= 80 and not GameLoop.is_presentation_held("iam2r:c"), "wait_presentation vuelve al soltar la retención (%d ms)" % elapsed)
	GameLoop.presentation_time_scale = 0.0
