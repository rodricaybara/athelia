extends Node
## Test M-1B (B2): movimiento del protagonista en la arena — InputMap, casillas alcanzables,
## clic y teclado, animación, bloqueo temporizado de la entrada, cierre del modo y textos.
## Ejecutar: abrir test/iam1b_arena_test.tscn y pulsar F6, o
##   .\test\run_ia_tests.ps1 -Solo "iam1b*"
## Arranca combates reales con la ventana de arena y un PlayerCombatController de verdad.
## Las pruebas con animación usan presentation_time_scale = 1 (movimientos de 1-2 casillas:
## unas décimas de segundo). Resultado en Output; sale con código 1 si hay fallos.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const E1: String = "iam1b_arena_e1"
const E2: String = "iam1b_arena_e2"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const FRAME_LIMIT: int = 600
const INVALID: Vector2i = Vector2i(-1, -1)
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const NEW_ACTIONS: Array[String] = [
	"combat_move_mode", "combat_move_left", "combat_move_right",
	"combat_move_up", "combat_move_down", "combat_move_confirm",
]

var _passed: int = 0
var _failed: int = 0
var _controller: Node = null
var _panel: CombatArenaPanel = null
var _vm: CombatArenaViewModel = null
var _board: CombatBoardView = null
var _warnings_reasons: Array[String] = []
var _reasons: Array[String] = []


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

	print("=== IA-M1B (arena) TEST ===")
	# M-2C A2 — esta escena prueba el movimiento, no el alcance: el alcance exigido se apaga solo aquí.
	var saved_roles: Array[String] = Combat.range_enforced_roles.duplicate()
	var no_roles: Array[String] = []
	Combat.range_enforced_roles = no_roles
	_register(PLAYER, PLAYER_DEFINITION)
	Characters.set_base_attribute(PLAYER, "dexterity", 12.0)   # 3 puntos
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)
	_panel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(_panel)
	_vm = _panel.get("_vm")
	_board = _panel.get("_board")
	_vm.changed.connect(func(reason: String) -> void: _reasons.append(reason))

	_test_a_input_map()
	_test_b_texts()
	await _test_c_overlay()
	await _test_d_click_and_follow()
	await _test_e_keyboard()
	await _test_f_closing()
	await _test_g_animation_lock()
	await _test_h_resize()
	await _test_i_end()
	_test_j_contracts()

	await _reset()
	_panel.queue_free()
	_controller.queue_free()
	for entity_id in [PLAYER, E1, E2]:
		EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	Combat.range_enforced_roles = saved_roles
	print("=== IA-M1B (arena): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ pruebas

func _test_a_input_map() -> void:
	print("-- A: InputMap")
	var all_exist: bool = true
	for action in NEW_ACTIONS:
		all_exist = all_exist and InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty()
	_check(all_exist, "las 6 acciones nuevas existen y tienen tecla")
	var collisions: Array[String] = []
	for action in InputMap.get_actions():
		var name: String = String(action)
		if name in NEW_ACTIONS or name.begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			if not event is InputEventKey:
				continue
			for mine in NEW_ACTIONS:
				for mine_event in InputMap.action_get_events(mine):
					if mine_event is InputEventKey and mine_event.physical_keycode == event.physical_keycode:
						collisions.append("%s/%s" % [name, mine])
	_check(collisions.is_empty(), "ninguna tecla nueva choca con otra acción de juego %s" % str(collisions))


func _test_b_texts() -> void:
	print("-- B: textos")
	var csv: String = _code_of("res://localization/combat.csv")
	var keys_ok: bool = true
	for key in ["COMBAT_BAR_MOVEMENT"]:
		var found: bool = false
		for line in csv.split("\n"):
			if line.begins_with(key + ","):
				var cols: PackedStringArray = line.split(",")
				found = cols.size() >= 3 and not cols[1].is_empty() and not cols[2].is_empty()
				break
		keys_ok = keys_ok and found
	_check(keys_ok, "las claves de movimiento tienen en y es en combat.csv")
	_check(CombatMovementTiming.base_duration(1) > 0.0 and CombatMovementTiming.base_duration(1000) <= 0.6 + 0.0001,
		"la duración crece con el coste y tiene tope (data/ui/combat_board.json)")
	_check(CombatMovementTiming.scaled_duration(3) == 0.0, "con presentation_time_scale 0 la duración es 0")


func _test_c_overlay() -> void:
	print("-- C: modo movimiento y casillas")
	await _start([E1, E2])
	await _frames(2)
	_check(not _vm.move_mode and _vm.movement_available and _vm.movement_left == 3, "al empezar el turno hay 3 puntos y el modo está cerrado")
	var token: CombatTokenData = _token(PLAYER)
	_check(token.movement_max == 3 and token.movement_left == 3, "la ficha del protagonista trae 3/3")
	_check(_token(E1).movement_max == -1, "la ficha de un enemigo no enseña movimiento")
	_vm.toggle_move_mode()
	_check(_vm.move_mode, "toggle abre el modo")
	var expected: Array[Vector2i] = Combat.get_reachable_cells(PLAYER)
	var same: bool = _vm.reachable_cells.size() == expected.size()
	for cell in expected:
		same = same and _vm.reachable_cells.has(cell)
	_check(same and not expected.is_empty(), "las casillas resaltadas son las de Combat.get_reachable_cells (%d)" % expected.size())
	var overlay: Array = _board.get("_move_cells")
	_check(overlay.size() == expected.size() and _board.get("_move_active"), "la vista recibe esas casillas y activa la capa")
	_check(_vm.cursor_cell == Combat.get_cell(PLAYER), "el cursor empieza en la casilla del protagonista")
	_check((_board.get("_move_layer") as Control).mouse_filter == Control.MOUSE_FILTER_STOP, "con el modo abierto la capa recibe el ratón")
	_vm.toggle_move_mode()
	_check(not _vm.move_mode and not _board.get("_move_active"), "toggle lo cierra y la capa se apaga")
	_check((_board.get("_move_layer") as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "cerrado, la capa deja pasar el ratón")


func _test_d_click_and_follow() -> void:
	print("-- D: clic, ficha y casilla (H18)")
	_vm.toggle_move_mode()
	var origin: Vector2i = Combat.get_cell(PLAYER)
	var target: Vector2i = origin + Vector2i(0, 1)
	_check(_vm.reachable_cells.has(target), "la casilla de al lado es alcanzable")
	_board.cell_clicked.emit(target)
	await _frames(2)
	_check(Combat.get_cell(PLAYER) == target, "el clic mueve al protagonista en Combat")
	_check(_token(PLAYER).cell == target and _board.get("_cells")[PLAYER] == target, "ViewModel y vista guardan la casilla nueva")
	_check(_slot_matches_cell(PLAYER), "la ficha está dibujada en su casilla (sin animación)")
	_check(_vm.movement_left == 2 and _token(PLAYER).movement_left == 2, "quedan 2 puntos y la ficha lo enseña")
	_check(_vm.move_mode and _vm.cursor_cell == target, "el modo sigue abierto con puntos y el cursor se mueve con la ficha")
	var again: bool = false
	for cell in _vm.reachable_cells:
		again = again or cell == origin
	_check(not _vm.reachable_cells.has(target) and again, "las casillas se recalculan desde la nueva posición")
	var before: int = _reasons.size()
	_vm.request_move_to(Vector2i(17, 9))
	_check(Combat.get_cell(PLAYER) == target and _reasons.size() == before, "una casilla no alcanzable se ignora sin cambios")
	_check(not _reasons.has("feedback"), "mover no genera «feedback» (ni números flotantes)")
	# H18: sync() recoloca una ficha cuyo cambio de casilla llega por tokens, sin animación
	var other: CombatTokenData = _token(E1)
	var old_cell: Vector2i = other.cell
	other.cell = old_cell + Vector2i(-1, 0)
	_vm.changed.emit("tokens")
	var moved_slot: Control = _board.slots[E1]
	_check(moved_slot.position.is_equal_approx(_expected_position(other.cell)), "sync() recoloca una ficha cuya casilla cambió")
	other.cell = old_cell
	_vm.changed.emit("tokens")


func _test_e_keyboard() -> void:
	print("-- E: teclado")
	_vm.cancel_move_mode()
	_press("combat_move_mode")
	_check(_vm.move_mode, "M abre el modo")
	var start: Vector2i = _vm.cursor_cell
	_press("combat_move_right")
	_check(_vm.cursor_cell == start + Vector2i.RIGHT, "derecha mueve el cursor")
	_press("combat_move_up")
	_check(_vm.cursor_cell == start + Vector2i.RIGHT + Vector2i.UP, "arriba mueve el cursor")
	_press("combat_move_left")
	_press("combat_move_down")
	_check(_vm.cursor_cell == start, "izquierda y abajo lo devuelven")
	for i in 40:
		_vm.move_cursor(Vector2i.LEFT)
	_check(_vm.cursor_cell.x == 0, "el cursor no sale del tablero")
	var parked: Vector2i = Combat.get_cell(PLAYER)
	_press("combat_move_confirm")
	_check(Combat.get_cell(PLAYER) == parked and _vm.movement_left == 2, "confirmar sobre una casilla no alcanzable no hace nada")
	_vm.set_cursor_cell(start)
	var target: Vector2i = start + Vector2i(1, 0)
	_vm.move_cursor(Vector2i.RIGHT)
	_check(_vm.cursor_cell == target and _vm.reachable_cells.has(target), "el cursor está sobre una casilla alcanzable")
	_press("combat_move_confirm")
	await _frames(2)
	_check(Combat.get_cell(PLAYER) == target, "Intro mueve a la casilla del cursor")
	_press("ui_cancel")
	_check(not _vm.move_mode, "Esc cierra el modo")
	var warned: int = _reasons.size()
	_press("ui_cancel")
	_check(_reasons.size() == warned, "Esc con el modo cerrado no hace nada (queda libre para otros)")
	_press("combat_move_left")
	_check(not _vm.move_mode, "las flechas con el modo cerrado no abren nada")


func _test_f_closing() -> void:
	print("-- F: cierre del modo")
	await _start([E1, E2])
	await _frames(2)
	_vm.toggle_move_mode()
	_check(_vm.move_mode, "(turno nuevo) modo abierto")
	_controller.request_skill("skill.attack.light")
	await _frames(2)
	_check(not _vm.move_mode and not _vm.movement_available, "pedir un ataque cierra el modo y apaga el botón")
	_check(_token(PLAYER).movement_left == 0 or not GameLoop.get_current_phase() == SELECT, "tras atacar no quedan puntos disponibles")
	_vm.toggle_move_mode()
	_check(not _vm.move_mode, "fuera de PLAYER_ACTION_SELECT no se puede abrir el modo")
	await _start([E1, E2])   # (el reparto de puntos por turno ya lo prueba iam1b_combat_test)
	await _frames(2)
	_check(_vm.movement_available and _vm.movement_left == 3 and _token(PLAYER).movement_max == 3, "en el combate nuevo vuelve el presupuesto completo y el modo se puede abrir")
	# gastar todos los puntos cierra el modo solo
	_vm.toggle_move_mode()
	for step in 3:
		if not _vm.move_mode:
			break
		var target: Vector2i = Combat.get_cell(PLAYER) + Vector2i(0, 1 if step % 2 == 0 else -1)
		if not _vm.reachable_cells.has(target):
			target = _vm.reachable_cells[0]
		_vm.request_move_to(target)
		await _frames(2)
	_check(Combat.get_movement_left(PLAYER) == 0 and not _vm.move_mode and not _vm.movement_available,
		"al agotar los puntos el modo se cierra y el botón se apaga")
	_vm.toggle_move_mode()
	_check(not _vm.move_mode, "sin puntos no se puede abrir el modo")
	_check(_token(PLAYER).movement_left == 0 and _token(PLAYER).movement_max == 3, "la ficha enseña 0/3")


func _test_g_animation_lock() -> void:
	print("-- G: animación y bloqueo")
	await _start([E1, E2])
	await _frames(2)
	GameLoop.presentation_time_scale = 1.0
	var origin: Vector2i = Combat.get_cell(PLAYER)
	var target: Vector2i = origin + Vector2i(2, 0)
	_vm.toggle_move_mode()
	_check(_vm.reachable_cells.has(target), "(2 casillas) alcanzable")
	var duration: float = CombatMovementTiming.scaled_duration(2)
	_check(duration > 0.0, "con presentación activa la duración es positiva (%.2f s)" % duration)
	_vm.request_move_to(target)
	await get_tree().process_frame
	_check(Combat.get_cell(PLAYER) == target, "Combat ya está en la casilla final")
	_check(_controller.is_move_locked(), "el controlador queda bloqueado")
	_check(_board.is_animating(PLAYER), "la vista anima la ficha")
	_check(not _controller.can_request_move() and not _controller.can_use_item(), "no admite otro movimiento ni consumible")
	var left: int = Combat.get_movement_left(PLAYER)
	_check(not _controller.request_move(target + Vector2i(0, 1)) and Combat.get_movement_left(PLAYER) == left, "request_move se ignora durante la animación")
	var phase_before: int = GameLoop.get_current_phase()
	_controller.request_skill("skill.attack.light")
	_check(GameLoop.get_current_phase() == phase_before, "request_skill se ignora durante la animación")
	_check(not _controller.request_target(E1), "request_target se ignora durante la animación")
	var anchor: Vector2 = _board.anchor_for(PLAYER)
	var slot: Control = _board.slots[PLAYER]
	var dest_center_x: float = _board.global_position.x + _board.call("_board_rect").position.x \
		+ (target.x + 0.5) * _board.get("_cell_size") * _board.call("_board_scale")
	_check(is_equal_approx(anchor.x, dest_center_x), "el ancla de efectos sale de la casilla destino mientras anima")
	# la entrada se libera sola, con o sin vista
	await get_tree().create_timer(duration + 0.15).timeout
	_check(not _controller.is_move_locked(), "el bloqueo se libera solo al pasar la duración")
	_check(not _board.is_animating(PLAYER) and _slot_matches_cell(PLAYER), "la ficha termina en su casilla final")
	_check(slot.position.is_equal_approx(_expected_position(target)), "posición final exacta")
	_check(_controller.can_request_move(), "tras la animación puede volver a moverse")
	# el bloqueo se libera aunque se cambie de fase
	_check(_vm.move_mode, "(sigue con 1 punto) el modo continúa abierto")
	_vm.request_move_to(Combat.get_cell(PLAYER) + Vector2i(0, 1))
	await get_tree().process_frame
	_check(_controller.is_move_locked(), "(otro movimiento) bloqueado")
	_controller.request_skill("skill.attack.light")   # ignorado: no hay cambio de fase
	GameLoop.end_combat("defeat")
	await _frames(3)
	_check(not _controller.is_move_locked(), "terminar el combate libera el bloqueo")
	GameLoop.presentation_time_scale = 0.0


func _test_h_resize() -> void:
	print("-- H: cambio de tamaño a mitad de animación")
	await _start([E1, E2])
	await _frames(2)
	GameLoop.presentation_time_scale = 1.0
	_vm.toggle_move_mode()
	var target: Vector2i = Combat.get_cell(PLAYER) + Vector2i(2, 0)
	_vm.request_move_to(target)
	await get_tree().process_frame
	_check(_board.is_animating(PLAYER), "la animación está en marcha")
	_board.call("_layout")
	_check(not _board.is_animating(PLAYER) and _slot_matches_cell(PLAYER), "al redimensionar la ficha queda en su casilla final, no a medias")
	await get_tree().create_timer(CombatMovementTiming.scaled_duration(2) + 0.1).timeout
	_check(_slot_matches_cell(PLAYER), "y sigue ahí cuando habría terminado el tween")
	GameLoop.presentation_time_scale = 0.0


func _test_i_end() -> void:
	print("-- I: fin de combate")
	await _start([E1, E2])
	await _frames(2)
	_vm.toggle_move_mode()
	_check(_vm.move_mode, "(combate nuevo) modo abierto")
	GameLoop.end_combat("defeat")
	await _frames(4)
	_check(not _vm.move_mode and _vm.reachable_cells.is_empty() and not _vm.movement_available, "al terminar el combate se cierra el modo")
	_check(not _board.get("_move_active"), "la capa de casillas queda apagada")
	_vm.toggle_move_mode()
	_check(not _vm.move_mode, "fuera de combate no se puede abrir")


func _test_j_contracts() -> void:
	print("-- J: contratos")
	var panel: String = _code_of("res://ui/combat/combat_arena_panel.gd")
	var vm: String = _code_of("res://ui/combat/combat_arena_viewmodel.gd")
	var board_lines: PackedStringArray = []
	for line in _code_of("res://ui/combat/combat_board_view.gd").split("\n"):
		if not line.strip_edges().begins_with("#"):
			board_lines.append(line)
	var board: String = "\n".join(board_lines)   # sin comentarios
	_check(not board.contains("Combat.get") and not board.contains("Combat.request") and not board.contains("EventBus."), "la vista del tablero no toca el núcleo")
	_check(not panel.contains("Combat.request_move") and not vm.contains("Combat.request_move"), "solo el controlador pide el movimiento a Combat")
	_check(not board.contains("Color(\""), "sin colores sueltos en la vista (UITokens)")
	_check(not _code_of("res://ui/combat/combat_unit_card.gd").contains("Color(\""), "sin colores sueltos en la ficha")


# ================================================================ ayudantes

func _token(entity_id: String) -> CombatTokenData:
	for token in _vm.combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null


func _expected_position(cell: Vector2i) -> Vector2:
	return _board.call("_board_rect").position + Vector2(cell) * float(_board.get("_cell_size")) * float(_board.call("_board_scale"))


func _slot_matches_cell(entity_id: String) -> bool:
	var slot: Control = _board.slots.get(entity_id)
	return slot != null and slot.position.is_equal_approx(_expected_position(Combat.get_cell(entity_id)))


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_panel.call("_unhandled_input", event)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


func _start(enemy_ids: Array) -> void:
	await _reset()
	for entity_id in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER]:
		if not Resources.has_entity(entity_id):
			continue
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	var typed: Array[String] = []
	typed.assign(enemy_ids)
	GameLoop.start_combat(typed)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


func _code_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null else ""
