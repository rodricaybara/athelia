extends Node
## Test M-1C (B2): alcance de referencia en la arena — InputMap, botones y tecla, casillas, marcas
## en las fichas, textos, cierre, y que un ataque fuera de alcance se ejecuta igual.
## Ejecutar: abrir test/iam1c_arena_test.tscn y pulsar F6, o
##   .\test\run_ia_tests.ps1 -Solo "iam1c*"
## Arranca combates reales con la ventana de arena y un PlayerCombatController de verdad.
## Resultado en Output; sale con código 1 si hay fallos.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const E1: String = "iam1c_arena_e1"
const E2: String = "iam1c_arena_e2"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const FRAME_LIMIT: int = 600
const INVALID: Vector2i = Vector2i(-1, -1)
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const ACTION: String = "combat_show_range"
const LIGHT: String = "skill.attack.light"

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

	print("=== IA-M1C (arena) TEST ===")
	# M-2C A2 — esta escena prueba la conducta sin exigencia: el alcance exigido se apaga solo aquí.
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
	await _test_c_hover()
	await _test_d_values()
	await _test_e_keyboard()
	await _test_f_closing()
	await _test_g_not_enforced()
	await _test_h_end()
	_test_i_contracts()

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
	print("=== IA-M1C (arena): %d OK, %d fallos ===" % [_passed, _failed])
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
	_check(InputMap.has_action(ACTION) and not InputMap.action_get_events(ACTION).is_empty(), "combat_show_range existe y tiene tecla")
	var collisions: Array[String] = []
	for action in InputMap.get_actions():
		var name: String = String(action)
		if name == ACTION or name.begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			if not event is InputEventKey:
				continue
			for mine_event in InputMap.action_get_events(ACTION):
				if mine_event is InputEventKey and mine_event.physical_keycode == event.physical_keycode:
					collisions.append(name)
	_check(collisions.is_empty(), "su tecla no choca con otra acción de juego %s" % str(collisions))


func _test_b_texts() -> void:
	print("-- B: textos")
	var locale: String = TranslationServer.get_locale()
	for lang in ["es", "en"]:
		TranslationServer.set_locale(lang)
		var ok: bool = true
		for key in ["COMBAT_RANGE_REFERENCE", "COMBAT_RANGE_REFERENCE_ONE", "COMBAT_RANGE_NOT_ENFORCED"]:
			ok = ok and tr(key) != key
		_check(ok, "las tres claves están traducidas en %s" % lang)
	TranslationServer.set_locale(locale)


func _test_c_hover() -> void:
	print("-- C: ratón sobre un botón de ataque")
	await _start([E1, E2])
	await _frames(2)
	_loadout(LIGHT)
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty() and not _label().visible, "sin ratón ni tecla no se enseña nada")
	_bar().slot_hovered.emit("attack_1")
	_check(_vm.range_skill_id == LIGHT, "la habilidad de referencia es la del botón")
	_check(_vm.range_value == Combat.get_attack_range(PLAYER, LIGHT) and _vm.range_value > 0, "el alcance es el de Combat (%d)" % _vm.range_value)
	_check(_same_area(), "las casillas son las de distancia 1..alcance dentro del tablero (%d)" % _vm.range_area.size())
	_check(_cells().size() == _vm.range_area.size() and not _cells().is_empty(), "la vista recibe esas casillas")
	_check(_token(E1).out_of_range == (not Combat.is_in_range(PLAYER, LIGHT, E1)) and _token(E1).out_of_range, "un enemigo lejano sale marcado")
	_check(not _token(PLAYER).out_of_range, "el protagonista nunca sale marcado")
	_check(_label().visible and _label().text.contains(tr("COMBAT_RANGE_NOT_ENFORCED")), "el texto dice que todavía no se aplica: %s" % _label().text)
	_bar().slot_hovered.emit("")
	_check(_cells().is_empty() and not _label().visible and not _token(E1).out_of_range and not _token(E2).out_of_range, "al quitar el ratón desaparece todo")
	_bar().slot_hovered.emit("dodge")
	_check(_vm.range_skill_id.is_empty(), "un botón que no es de ataque no enseña alcance")


func _test_d_values() -> void:
	print("-- D: valores")
	await _start([E1, E2])
	await _frames(2)
	_loadout("skill.attack.throw_rock")
	var rock: SkillDefinition = Skills.get_skill_definition("skill.attack.throw_rock")
	_check(rock != null, "(throw_rock existe)")
	_bar().slot_hovered.emit("attack_1")
	_check(_vm.range_value == rock.range_cells and _vm.range_value == 3, "throw_rock enseña su propio alcance, 3")
	var me: Vector2i = Combat.get_cell(PLAYER)
	var inside: bool = true
	for cell in _vm.range_area:
		inside = inside and CombatBoardState.distance(me, cell) <= 3 and cell != me
	_check(inside, "ninguna casilla queda fuera de esa distancia ni incluye la propia")
	_loadout("skill.combat.defend")
	_bar().slot_hovered.emit("attack_1")
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty(), "una habilidad sin alcance (Defender) no enseña nada")
	_loadout("")
	_bar().slot_hovered.emit("attack_1")
	_check(_vm.range_skill_id.is_empty(), "un slot vacío no enseña nada")


func _test_e_keyboard() -> void:
	print("-- E: tecla")
	await _start([E1, E2])
	await _frames(2)
	_loadout(LIGHT)
	var target: String = _controller.get_current_target()
	_press(ACTION)
	_check(_vm.range_skill_id == LIGHT and not _cells().is_empty(), "la tecla enseña el alcance del primer slot de ataque")
	_check(_controller.get_current_target() == target, "no cambia la selección")
	_controller.call("_cycle_target")
	var first: String = _controller.get_current_target()
	_controller.call("_cycle_target")
	_check(first != _controller.get_current_target() and (_controller.get("available_targets") as Array).size() == 2, "Tab sigue recorriendo también a los de fuera de alcance")
	_press(ACTION)
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty() and not _label().visible, "la misma tecla lo oculta")


func _test_f_closing() -> void:
	print("-- F: cuándo desaparece")
	await _start([E1, E2])
	await _frames(2)
	_loadout(LIGHT)
	_press(ACTION)
	_vm.toggle_move_mode()
	_check(_vm.move_mode and _vm.range_skill_id.is_empty() and _cells().is_empty(), "abrir el modo movimiento lo quita")
	_press(ACTION)
	_bar().slot_hovered.emit("attack_1")
	_check(_vm.range_skill_id.is_empty(), "con el modo movimiento abierto no se enseña, ni con tecla ni con ratón")
	_vm.cancel_move_mode()
	_bar().slot_hovered.emit("")
	_press(ACTION)
	_check(not _vm.range_skill_id.is_empty(), "(cerrado el modo, vuelve a funcionar)")
	_controller.request_move(Combat.get_cell(PLAYER) + Vector2i(0, 1))
	await _frames(2)
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty(), "moverse lo quita")
	_press(ACTION)
	# M-2C A2 — se comprueba además que el ataque se acepta y gasta el turno: un rechazo no vale.
	var executed: Array[String] = []
	var failed: Array[String] = []
	var phases: Array[int] = []
	var on_exec := func(entity_id: String, skill_id: String, _target: String, _result: Dictionary) -> void:
		if entity_id == PLAYER:
			executed.append(skill_id)
	var on_fail := func(_actor: String, reason: String, _request_id: int) -> void:
		failed.append(reason)
	var on_phase := func(phase: int) -> void:
		phases.append(phase)
	EventBus.combat_action_executed.connect(on_exec)
	EventBus.combat_action_failed.connect(on_fail)
	EventBus.turn_phase_changed.connect(on_phase)
	_controller.request_skill(LIGHT)
	await _frames(2)
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty() and not _label().visible, "atacar lo quita")
	var resolve: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE
	for i in FRAME_LIMIT:
		if phases.find(resolve) >= 0 and phases.size() > phases.find(resolve) + 1:
			break
		await get_tree().process_frame
	EventBus.combat_action_executed.disconnect(on_exec)
	EventBus.combat_action_failed.disconnect(on_fail)
	EventBus.turn_phase_changed.disconnect(on_phase)
	_check(executed == [LIGHT] and failed.is_empty(), "(el ataque se aceptó) %s %s" % [str(executed), str(failed)])
	var at: int = phases.find(resolve)
	_check(at >= 0 and phases.size() > at + 1 and phases[at + 1] != SELECT, "y consume el turno: tras resolverse no vuelve a la selección")


func _test_g_not_enforced() -> void:
	print("-- G: fuera de alcance se ataca igual")
	await _start([E1, E2])
	await _frames(2)
	_loadout(LIGHT)
	var target: String = _controller.get_current_target()
	_bar().slot_hovered.emit("attack_1")
	_check(_token(target).out_of_range, "(el objetivo está marcado fuera de alcance)")
	var executed: Array[String] = []
	var failed: Array = []
	var on_exec := func(entity_id: String, _s: String, _t: String, _r: Dictionary) -> void:
		if entity_id == PLAYER:
			executed.append(entity_id)
	var on_fail := func(a = null, b = null, c = null) -> void:
		failed.append([a, b, c])
	EventBus.combat_action_executed.connect(on_exec)
	EventBus.combat_action_failed.connect(on_fail)
	_controller.request_skill(LIGHT)
	await _frames(4)
	EventBus.combat_action_executed.disconnect(on_exec)
	EventBus.combat_action_failed.disconnect(on_fail)
	_check(not executed.is_empty() and failed.is_empty(), "el ataque se ejecuta, sin combat_action_failed")


func _test_h_end() -> void:
	print("-- H: fin de combate")
	await _start([E1, E2])
	await _frames(2)
	_loadout(LIGHT)
	_press(ACTION)
	GameLoop.end_combat("defeat")
	await _frames(4)
	_check(_vm.range_skill_id.is_empty() and _cells().is_empty() and not _label().visible, "al terminar el combate no queda nada")
	_press(ACTION)
	_check(_vm.range_skill_id.is_empty(), "fuera de combate la tecla no hace nada")


func _test_i_contracts() -> void:
	print("-- I: contratos")
	for path in ["res://ui/combat/combat_board_view.gd", "res://ui/combat/combat_figure.gd", "res://ui/combat/combat_action_bar.gd"]:
		var code: String = _code_of(path)
		_check(not code.contains("Combat.get_attack_range") and not code.contains("Combat.is_in_range"), "%s no consulta el alcance al núcleo" % path.get_file())
		_check(not code.contains("Color(\"#"), "%s sin colores sueltos" % path.get_file())


## En producción la ventana es nueva en cada combate; aquí se reutiliza, así que se vuelve a abrir.
func _loadout(skill_id: String) -> void:
	_panel.visible = true
	(_panel.get("_summary") as Control).visible = false
	var state: CharacterState = Characters.get_character_state(PLAYER)
	state.loadout.skill_slots["attack_1"] = skill_id


func _bar() -> CombatActionBar:
	return _panel.get("_action_bar")


func _label() -> Label:
	return _bar().get("_range_label")


func _cells() -> Array:
	return _board.get("_range_cells")


func _same_area() -> bool:
	var me: Vector2i = Combat.get_cell(PLAYER)
	var expected: int = 0
	for x in _vm.board_size.x:
		for y in _vm.board_size.y:
			var d: int = CombatBoardState.distance(me, Vector2i(x, y))
			if d >= 1 and d <= _vm.range_value:
				expected += 1
				if not _vm.range_area.has(Vector2i(x, y)):
					return false
	return expected == _vm.range_area.size()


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
