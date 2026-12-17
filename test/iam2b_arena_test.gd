extends Node
## Test M-2B (arena): línea «Movimiento» clicable, botones de ataque fuera de alcance, mensajes
## de fallo y aviso de alcance no exigido. Combates reales con la ventana de arena y un
## PlayerCombatController de verdad; no hay nodos de IA (ningún turno de IA se juega).
## Ejecutar: abrir test/iam2b_arena_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2b*
## Para colocar fichas a distancias concretas se toca el tablero privado de Combat.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const E1: String = "iam2b_ar_e1"
const E2: String = "iam2b_ar_e2"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const FRAME_LIMIT: int = 600
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const LIGHT: String = "skill.attack.light"
const HOME: Vector2i = Vector2i(5, 5)
const NEAR: Vector2i = Vector2i(6, 5)
const FAR: Vector2i = Vector2i(16, 2)

var _passed: int = 0
var _failed: int = 0
var _controller: Node = null
var _panel: CombatArenaPanel = null
var _vm: CombatArenaViewModel = null
var _range_texts: Array[String] = []
var _move_events: Array[Dictionary] = []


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
	EventBus.combatant_moved.connect(_on_moved)

	print("=== IA-M2B (arena) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Characters.set_base_attribute(PLAYER, "dexterity", 12.0)   # 3 puntos
	Equipment.register_entity(PLAYER)
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)
	_panel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(_panel)
	_vm = _panel.get("_vm")

	_test_a_texts()
	await _test_b_click_toggles()
	await _test_c_mouse_equals_keyboard()
	await _test_d_disabled_line()
	await _test_e_move_lock()
	await _test_f_not_enforced()
	await _test_g_enforced_buttons()
	await _test_h_selected_target()
	await _test_i_move_enables()
	await _test_j_messages()
	_test_k_contracts()

	await _reset()
	_panel.queue_free()
	_controller.queue_free()
	EventBus.combatant_moved.disconnect(_on_moved)
	for entity_id in [PLAYER, E1, E2]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2B (arena): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _on_moved(id: String, from: Vector2i, to: Vector2i, _path: Array[Vector2i], cost: int, left: int) -> void:
	_move_events.append({"id": id, "from": from, "to": to, "cost": cost, "left": left})


# ================================================================ ayudas

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _enforce(on: bool) -> void:
	var roles: Array[String] = []
	if on:
		roles.append("player")
	Combat.range_enforced_roles = roles


func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Combate nuevo en el turno del protagonista, con las fichas en `cells`.
func _start(cells: Dictionary) -> void:
	await _reset()
	GameLoop.presentation_time_scale = 0.0
	_enforce(false)
	var enemies: Array[String] = []
	for entity_id: String in cells:
		if entity_id != PLAYER:
			_register(entity_id, ENEMY_DEFINITION)
			enemies.append(entity_id)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	Resources.set_resource(PLAYER, "stamina", Resources.get_resource_state(PLAYER, "stamina").max_effective)
	var loadout: LoadoutState = Characters.get_character_state(PLAYER).loadout
	loadout.skill_slots["attack_1"] = LIGHT
	loadout.skill_slots["defense"] = "skill.combat.defend"
	loadout.skill_slots["escape"] = "skill.combat.flee"
	GameLoop.start_combat(enemies)
	for i in FRAME_LIMIT:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == SELECT:
			break
		await get_tree().process_frame
	_check(GameLoop.get_current_phase() == SELECT, "combate en el turno del protagonista")
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		if not board.place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s" % entity_id)
	for token in _vm.combat_tokens:
		token.cell = Combat.get_cell(token.entity_id)
	_vm.changed.emit("tokens")
	await _frames(3)
	# En el juego el resumen del combate anterior se cierra con «Continuar»; con él delante,
	# la ventana ignora el teclado.
	(_panel.get("_summary") as Control).visible = false
	_move_events.clear()


func _token(entity_id: String) -> CombatTokenData:
	for token in _vm.combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null


func _slot(slot_id: String) -> CombatHudViewModel.ActionSlotData:
	for data in _vm.action_menu.action_slots:
		if data.slot_id == slot_id:
			return data
	return null


func _row() -> Control:
	return (_panel.get("_player_card") as CombatUnitCard).get("_movement_row")


func _click_line() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	_row().gui_input.emit(event)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_panel.call("_unhandled_input", event)


func _code_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null else ""


func _last_log_key() -> String:
	return _vm.log_entries[-1].text_key if not _vm.log_entries.is_empty() else ""


func _wait_log(key: String) -> bool:
	for i in 120:
		for entry in _vm.log_entries:
			if entry.text_key == key:
				return true
		await get_tree().process_frame
	return false


# ================================================================ pruebas

func _test_a_texts() -> void:
	print("-- A: textos")
	var lines: PackedStringArray = _code_of("res://localization/combat.csv").split("\n")
	for key in ["COMBAT_REASON_RANGE", "COMBAT_SHORT_RANGE", "COMBAT_REASON_NO_MOVEMENT", "COMBAT_MSG_OUT_OF_RANGE", "COMBAT_MSG_NO_ATTACKER_CELL"]:
		var rows: int = 0
		var complete: bool = false
		for line in lines:
			if line.begins_with(key + ","):
				rows += 1
				var cols: PackedStringArray = line.split(",")
				complete = cols.size() == 3 and not cols[1].is_empty() and not cols[2].strip_edges().is_empty()
		_check(rows == 1 and complete, "%s está una vez, con en y es" % key)


func _test_b_click_toggles() -> void:
	print("-- B: clic en la línea")
	await _start({PLAYER: HOME, E1: FAR})
	_check(_row().is_visible_in_tree() and _row().mouse_filter == Control.MOUSE_FILTER_STOP, "la línea se ve y recibe el ratón")
	_check(_token(PLAYER).movement_reason_key == "", "con puntos y en su turno no tiene motivo de apagado")
	_click_line()
	_check(_vm.move_mode and not _vm.reachable_cells.is_empty(), "un clic abre el modo movimiento")
	_click_line()
	_check(not _vm.move_mode, "otro clic lo cierra")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	_row().gui_input.emit(right)
	_check(not _vm.move_mode, "el botón derecho no hace nada")
	_click_line()
	_press("combat_move_mode")
	_check(not _vm.move_mode, "lo que abre el ratón lo cierra la tecla M")


func _test_c_mouse_equals_keyboard() -> void:
	print("-- C: ratón = teclado")
	await _start({PLAYER: HOME, E1: FAR})
	_press("combat_move_mode")
	_check(_vm.move_mode, "la tecla M abre el modo")
	_press("combat_move_right")
	_check(_vm.cursor_cell == HOME + Vector2i.RIGHT and _vm.reachable_cells.has(_vm.cursor_cell), "el cursor queda sobre una casilla alcanzable")
	_press("combat_move_confirm")
	await _frames(2)
	var key_cell: Vector2i = Combat.get_cell(PLAYER)
	var key_left: int = Combat.get_movement_left(PLAYER)
	var key_events: Array[Dictionary] = _move_events.duplicate(true)
	_check(key_cell != HOME and key_events.size() == 1, "con el teclado se mueve")

	await _start({PLAYER: HOME, E1: FAR})
	_click_line()
	_vm.request_move_to(key_cell)   # lo que hace el clic sobre la casilla
	_check(Combat.get_cell(PLAYER) == key_cell, "con el ratón acaba en la misma casilla")
	_check(Combat.get_movement_left(PLAYER) == key_left, "con el mismo presupuesto")
	_check(_move_events == key_events, "y con el mismo evento combatant_moved")


func _test_d_disabled_line() -> void:
	print("-- D: línea apagada")
	await _start({PLAYER: HOME, E1: FAR})
	_controller.request_move(HOME + Vector2i(3, 0))
	await _frames(3)
	_check(Combat.get_movement_left(PLAYER) == 0, "(gastados los 3 puntos)")
	_check(_token(PLAYER).movement_reason_key == "COMBAT_REASON_NO_MOVEMENT", "sin puntos: COMBAT_REASON_NO_MOVEMENT")
	_check(_row().tooltip_text == tr("COMBAT_REASON_NO_MOVEMENT"), "el motivo se ve en la línea")
	_click_line()
	_check(not _vm.move_mode, "el clic no abre nada")

	await _start({PLAYER: HOME, E1: FAR})
	GameLoop.end_player_turn_from_special_action()
	for i in FRAME_LIMIT:
		if _token(E1) != null and _token(E1).is_current_turn:
			break
		await get_tree().process_frame
	await _frames(2)
	_check(_token(PLAYER).movement_reason_key == "COMBAT_REASON_NOT_YOUR_TURN", "en el turno de otro: COMBAT_REASON_NOT_YOUR_TURN")
	_click_line()
	_check(not _vm.move_mode, "y el clic tampoco abre nada")


func _test_e_move_lock() -> void:
	print("-- E: bloqueo temporal de M-1B")
	await _start({PLAYER: HOME, E1: FAR})
	GameLoop.presentation_time_scale = 1.0
	_controller.request_move(HOME + Vector2i(1, 0))
	await get_tree().process_frame
	_check(_controller.is_move_locked(), "durante la animación el controlador está bloqueado")
	_click_line()
	_check(not _vm.move_mode, "el clic en la línea respeta el bloqueo")
	for i in FRAME_LIMIT:
		if not _controller.is_move_locked():
			break
		await get_tree().process_frame
	_click_line()
	_check(_vm.move_mode, "al soltarse, el clic vuelve a abrir el modo")
	GameLoop.presentation_time_scale = 0.0


func _test_f_not_enforced() -> void:
	print("-- F: alcance NO exigido")
	await _start({PLAYER: HOME, E1: FAR})
	_controller.request_target(E1)
	var slot: CombatHudViewModel.ActionSlotData = _slot("attack_1")
	_check(slot != null and not slot.is_empty, "hay un ataque en el primer hueco")
	_check(slot.is_usable_now() and not slot.out_of_range and slot.reason_key == "", "con el enemigo lejos el botón sigue activo, como en M-2A")
	_vm.set_range_hover("attack_1")
	_check(_vm.range_value > 0 and not _vm.range_enforced, "se enseña el alcance de referencia, no exigido")
	var bar: Node = _panel.get("_action_bar")
	_check(_tree_has_text(bar, tr("COMBAT_RANGE_NOT_ENFORCED")), "con el aviso «todavía no limita tus ataques»")
	_vm.set_range_hover("")


func _tree_has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text.contains(text):
		return true
	for child in node.get_children():
		if _tree_has_text(child, text):
			return true
	return false


func _test_g_enforced_buttons() -> void:
	print("-- G: alcance exigido, nadie a tiro")
	await _start({PLAYER: HOME, E1: FAR})
	_enforce(true)
	_controller.request_target(E1)
	var slot: CombatHudViewModel.ActionSlotData = _slot("attack_1")
	_check(not slot.is_usable_now() and slot.out_of_range, "el ataque queda apagado")
	_check(slot.reason_key == "COMBAT_REASON_RANGE" and slot.short_key == "COMBAT_SHORT_RANGE", "con COMBAT_REASON_RANGE y su etiqueta corta")
	_check(_slot("defense").is_usable_now(), "Defender sigue activo")
	_check(_slot("escape").is_usable_now(), "Huir sigue activo")
	_vm.set_range_hover("attack_1")
	var bar: Node = _panel.get("_action_bar")
	_check(_vm.range_enforced, "el alcance de referencia figura como exigido")
	_check(not _tree_has_text(bar, tr("COMBAT_RANGE_NOT_ENFORCED")), "y el aviso «todavía no limita» no aparece")
	_vm.set_range_hover("")


func _test_h_selected_target() -> void:
	print("-- H: alcance exigido, manda el objetivo seleccionado")
	await _start({PLAYER: HOME, E1: NEAR, E2: FAR})
	_enforce(true)
	_controller.request_target(E1)
	_check(_slot("attack_1").is_usable_now(), "objetivo adyacente: el ataque está activo")
	_controller.request_target(E2)
	_check(not _slot("attack_1").is_usable_now() and _slot("attack_1").reason_key == "COMBAT_REASON_RANGE", "objetivo lejano: apagado, aunque haya otro a tiro")
	_check(_controller.get_current_target() == E2, "la selección no se cambia sola")
	_controller.request_target(E1)
	_check(_slot("attack_1").is_usable_now(), "al volver al cercano, se enciende")


func _test_i_move_enables() -> void:
	print("-- I: moverse enciende el ataque")
	await _start({PLAYER: HOME, E1: HOME + Vector2i(3, 0)})
	_enforce(true)
	_controller.request_target(E1)
	_check(not _slot("attack_1").is_usable_now(), "a tres casillas: apagado")
	_controller.request_move(HOME + Vector2i(2, 0))
	_check(Combat.get_cell(PLAYER) == HOME + Vector2i(2, 0), "se acerca hasta quedar adyacente")
	_check(_slot("attack_1").is_usable_now(), "y el botón se enciende sin hacer nada más")


func _test_j_messages() -> void:
	print("-- J: mensajes de fallo")
	await _start({PLAYER: HOME, E1: FAR})
	_enforce(true)
	_controller.request_target(E1)
	_check(_last_log_key() != "COMBAT_MSG_OUT_OF_RANGE", "(sin mensaje todavía)")
	_controller.request_skill(LIGHT)   # la ruta del teclado: no pasa por el botón apagado
	_check(await _wait_log("COMBAT_MSG_OUT_OF_RANGE"), "fallo por OUT_OF_RANGE: mensaje en el registro")
	await _frames(3)
	_check(GameLoop.get_current_phase() == SELECT and _controller.is_input_enabled(), "el turno sigue siendo suyo y la entrada está activa")

	await _start({PLAYER: HOME, E1: NEAR})
	_enforce(true)
	_controller.request_target(E1)
	(Combat.get("_board") as CombatBoardState).remove(PLAYER)
	_controller.request_skill(LIGHT)
	_check(await _wait_log("COMBAT_MSG_NO_ATTACKER_CELL"), "fallo por NO_ATTACKER_CELL: mensaje en el registro")

	var count: int = _vm.log_entries.size()
	EventBus.combat_action_failed.emit(E1, "OUT_OF_RANGE", -999)
	EventBus.combat_action_failed.emit(PLAYER, "ON_COOLDOWN", -999)
	_check(_vm.log_entries.size() == count, "ni los fallos de la IA ni otros motivos escriben nada")


func _test_k_contracts() -> void:
	print("-- K: contratos")
	for path in ["res://ui/combat/combat_arena_panel.gd", "res://ui/combat/combat_unit_card.gd"]:
		var code: String = _code_of(path)
		_check(not code.contains("is_in_range(") and not code.contains("get_targets_in_range(") and not code.contains("is_range_enforced("), "%s no consulta el alcance a Combat" % path.get_file())
	_check(_code_of("res://ui/combat/combat_arena_panel.gd").contains("movement_pressed.connect(_vm.toggle_move_mode)"), "el clic y la tecla M llaman a la misma función")
