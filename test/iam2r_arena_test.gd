extends Node
## Test M-2R (caídos, arena): qué cadáveres se dibujan (V1-V5) y que el ratón solo llega a quien
## se ve. Arena real (panel, ViewModel y vista del tablero) con un combate real sin IA.
## Ejecutar: abrir test/iam2r_arena_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2r_arena
## Las fichas que "se van" de una casilla se mueven con el tablero de Combat y el aviso
## combatant_moved, porque un compañero no tiene movimiento propio con los interruptores vacíos.

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const E1: String = "iam2r_arena_e1"
const A1: String = "iam2r_arena_a1"
const B1: String = "iam2r_arena_b1"
const C1: String = "iam2r_arena_c1"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const FRAME_LIMIT: int = 600
const INVALID: Vector2i = Vector2i(-1, -1)
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const X: Vector2i = Vector2i(5, 5)

var _passed: int = 0
var _failed: int = 0
var _controller: Node = null
var _panel: CombatArenaPanel = null
var _vm: CombatArenaViewModel = null
var _board_view: CombatBoardView = null


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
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
	Combat.ai_movement_roles = []
	Combat.range_enforced_roles = []

	print("=== IA-M2R (arena) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Characters.set_base_attribute(PLAYER, "dexterity", 12.0)   # 3 puntos de movimiento
	Inventory.unregister_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	_controller = Node.new()
	_controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	add_child(_controller)
	_panel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(_panel)
	_vm = _panel.get("_vm")
	_board_view = _panel.get("_board")

	await _test_a_hidden_under_living()
	await _test_b_three_in_a_cell()
	await _test_c_player_crosses()
	await _test_d_stands_elsewhere()
	await _test_e_starts_down()
	await _test_g_click_on_corpse()
	_test_f_contracts()

	await _reset()
	_panel.queue_free()
	_controller.queue_free()
	for entity_id in [PLAYER, E1]:
		EntityLifecycle.unregister_everywhere(entity_id)
	Combat.ai_movement_roles = saved_movement
	Combat.range_enforced_roles = saved_range
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2R (arena): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ ayudas

func _token(entity_id: String) -> CombatTokenData:
	for token in _vm.combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null


func _shown(entity_id: String) -> bool:
	var figure: CombatFigure = _board_view.figures.get(entity_id)
	return figure != null and figure.is_visible_in_tree()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _board() -> CombatBoardState:
	return Combat.get("_board")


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
	for member in Party.get_party_members():
		Party.leave_party(member)


func _wait_phase(phase: int) -> bool:
	for i in FRAME_LIMIT:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == phase:
			return true
		await get_tree().process_frame
	return false


## Combate real parado en el turno del protagonista: él, los aliados dados y un enemigo lejano.
func _start(allies: Array = []) -> void:
	await _reset()
	for ally: String in allies:
		Party.join_party(ally, ALLY_DEFINITION)
	_register(E1, ENEMY_DEFINITION)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	if not await _wait_phase(SELECT):
		_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)
	await _frames(3)


func _put(cells: Dictionary) -> void:
	_board().reset()
	for entity_id: String in cells:
		if not _board().place(entity_id, cells[entity_id]):
			_check(false, "no se pudo colocar a %s en %s" % [entity_id, str(cells[entity_id])])
	_vm.changed.emit("tokens")


func _fall_at(entity_id: String, cell: Vector2i) -> void:
	_board().place(entity_id, cell)
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


## Mueve a un aliado con el tablero de Combat y avisa como lo haría request_move.
func _walk(entity_id: String, to: Vector2i) -> void:
	var from: Vector2i = _board().cell_of(entity_id)
	_board().move(entity_id, to)
	var path: Array[Vector2i] = [to]
	EventBus.combatant_moved.emit(entity_id, from, to, path, 1, 0)
	await _frames(1)



# ================================================================ A — oculto bajo un vivo

func _test_a_hidden_under_living() -> void:
	print("-- A: un vivo encima oculta el cadáver; al irse reaparece")
	await _start([A1])
	_put({PLAYER: Vector2i(4, 5), A1: X, E1: Vector2i(15, 5)})
	_fall_at_existing(A1)
	await _frames(2)
	_check(_token(A1).is_defeated and _token(A1).cell == X, "el caído conserva en su ficha la casilla donde cayó")
	_check(_shown(A1) and not _token(A1).is_hidden_corpse, "con la casilla vacía se dibuja")
	var moved: Dictionary = Combat.request_move(PLAYER, X)
	await _frames(2)
	_check(moved["ok"] and Combat.get_occupant(X) == PLAYER, "el protagonista pisa la casilla del cadáver")
	_check(_token(A1).is_hidden_corpse and not _shown(A1), "el cadáver no se dibuja (y una ficha oculta no recibe ratón)")
	_check(_shown(PLAYER), "se ve al vivo")
	_check(_board_view.figures[PLAYER].get_global_rect().has_point(_center_of(PLAYER)), "el clic sobre la casilla llega a la ficha viva")
	moved = Combat.request_move(PLAYER, Vector2i(6, 5))
	await _frames(2)
	_check(moved["ok"] and _shown(A1) and not _token(A1).is_hidden_corpse, "al irse el vivo, reaparece el cadáver")


func _fall_at_existing(entity_id: String) -> void:
	Resources.set_resource(entity_id, "health", 0.0)
	EventBus.character_died.emit(entity_id)


func _center_of(entity_id: String) -> Vector2:
	return (_board_view.figures[entity_id] as Control).get_global_rect().get_center()


# ================================================================ B — tres caídos en la misma casilla

func _test_b_three_in_a_cell() -> void:
	print("-- B: tres caídos en la misma casilla")
	await _start([A1, B1, C1])
	_put({PLAYER: Vector2i(4, 5), E1: Vector2i(15, 5), A1: Vector2i(1, 1), B1: Vector2i(1, 2), C1: Vector2i(1, 3)})
	# Cada uno cae en X: se libera X tras cada caída para que el siguiente la ocupe antes de caer.
	for fallen: String in [A1, B1, C1]:
		_board().move(fallen, X)
		_fall_at_existing(fallen)
	await _frames(2)
	_check(Combat.get_fallen_in_cell(X) == [A1, B1, C1], "Combat los guarda en orden de caída")
	_check(not _shown(A1) and not _shown(B1) and _shown(C1), "vacía, solo se ve el último: C")
	var moved: Dictionary = Combat.request_move(PLAYER, X)
	await _frames(2)
	_check(moved["ok"] and not _shown(A1) and not _shown(B1) and not _shown(C1), "con un vivo encima no se ve ninguno")
	Combat.request_move(PLAYER, Vector2i(6, 5))
	await _frames(2)
	_check(not _shown(A1) and not _shown(B1) and _shown(C1), "el vivo se va: otra vez solo C")
	# C se levanta (en X, que está libre) y se va.
	_check(Combat.request_stand_up(C1, 5.0)["ok"], "C se levanta")
	await _frames(2)
	_check(_token(C1).cell == X and _shown(C1) and not _token(C1).is_defeated, "en X, dibujado vivo")
	_check(not _shown(A1) and not _shown(B1), "y A y B siguen ocultos bajo él")
	await _walk(C1, Vector2i(7, 7))
	_check(_shown(B1) and not _shown(A1), "C se va: se ve B, y A sigue oculto")
	_check(Combat.request_stand_up(B1, 5.0)["ok"], "B se levanta")
	await _walk(B1, Vector2i(7, 8))
	_check(_shown(A1), "B se va: se ve A")


# ================================================================ C — el protagonista cruza y pisa

func _test_c_player_crosses() -> void:
	print("-- C: el protagonista cruza un caído, acaba sobre uno y sale")
	await _start([A1, B1])
	_put({PLAYER: Vector2i(2, 5), E1: Vector2i(15, 5), A1: Vector2i(1, 1), B1: Vector2i(1, 2)})
	_board().move(A1, Vector2i(3, 5))
	_board().move(B1, Vector2i(4, 5))
	_fall_at_existing(A1)
	_fall_at_existing(B1)
	await _frames(2)
	_check(Combat.get_occupant(Vector2i(3, 5)) == "" and Combat.get_occupant(Vector2i(4, 5)) == "", "los caídos no ocupan casilla")
	var moved: Dictionary = Combat.request_move(PLAYER, Vector2i(4, 5))   # cruza (3,5) y acaba sobre B
	await _frames(2)
	_check(moved["ok"] and moved["cost"] == 2, "cruza el primero y acaba sobre el segundo (2 puntos)")
	_check(_shown(A1) and not _shown(B1), "se ve el cadáver que dejó atrás y no el que pisa")
	moved = Combat.request_move(PLAYER, Vector2i(5, 5))
	await _frames(2)
	_check(moved["ok"] and _shown(B1), "al salir, reaparece el que pisaba")
	var alive_cells: Dictionary = {}
	var unique: bool = true
	for token in _vm.combat_tokens:
		if not token.is_defeated and token.cell != INVALID:
			unique = unique and not alive_cells.has(token.cell)
			alive_cells[token.cell] = true
	_check(unique, "una sola ficha viva por casilla")
	_check(_controller.request_target(E1) and _controller.get_current_target() == E1, "la selección de objetivo sigue funcionando")


# ================================================================ D — se levanta en otra casilla

func _test_d_stands_elsewhere() -> void:
	print("-- D: se levanta en la casilla que le asigna Combat (V4)")
	await _start([A1])
	_put({PLAYER: Vector2i(4, 5), E1: Vector2i(15, 5), A1: X})
	_fall_at_existing(A1)
	_board().place("iam2r_arena_x", X)
	await _frames(2)
	_check(_token(A1).cell == X and _token(A1).is_defeated, "su ficha caída conserva X mientras un figurante ocupa esa casilla")
	var result: Dictionary = Combat.request_stand_up(A1, 6.0)
	await _frames(2)
	var cell: Vector2i = result["cell"]
	_check(result["ok"] and cell != X and cell != INVALID, "Combat le da otra casilla")
	_check(_token(A1).cell == cell and not _token(A1).is_defeated and _token(A1).hp_current == 6, "su ficha la copia y deja de estar caída")
	var slot: Control = _board_view.slots[A1]
	var expected: Vector2 = _board_view.call("_board_rect").position + Vector2(cell) * float(_board_view.get("_cell_size")) * float(_board_view.call("_board_scale"))
	_check(slot.position.is_equal_approx(expected) and _shown(A1) and _board_view.figures[A1].modulate == Color.WHITE, "y se dibuja viva en ella, no en la copia antigua")


# ================================================================ E — empieza caído

func _test_e_starts_down() -> void:
	print("-- E: un compañero que empieza el combate incapacitado")
	await _reset()
	Party.join_party(A1, ALLY_DEFINITION)
	Resources.set_resource(A1, "health", 0.0)
	Party.set_incapacitated(A1)
	_register(E1, ENEMY_DEFINITION)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	var enemies: Array[String] = [E1]
	GameLoop.start_combat(enemies)
	await _wait_phase(SELECT)
	await _frames(3)
	var token: CombatTokenData = _token(A1)
	_check(token != null and token.is_defeated and token.cell != INVALID and token.cell == Combat.get_fall_cell(A1), "su ficha nace caída, en su casilla de caída")
	_check(_shown(A1), "se dibuja atenuada")


# ================================================================ G — el clic llega a la casilla del caído

func _test_g_click_on_corpse() -> void:
	print("-- G: en modo movimiento el ratón atraviesa al caído y se puede acabar encima")
	await _start([A1])
	_put({PLAYER: Vector2i(2, 5), E1: Vector2i(15, 5), A1: Vector2i(1, 1)})
	_board().move(A1, Vector2i(3, 5))
	_fall_at_existing(A1)
	await _frames(2)
	var fig: CombatFigure = _board_view.figures[A1]
	_check(fig.mouse_filter == Control.MOUSE_FILTER_STOP, "sin modo movimiento, el caído recibe ratón")
	_vm.toggle_move_mode()
	await _frames(2)
	_check(_vm.move_mode and _vm.reachable_cells.has(Vector2i(3, 5)), "la casilla del caído es alcanzable")
	_check(fig.mouse_filter == Control.MOUSE_FILTER_IGNORE, "en modo movimiento su ficha deja pasar el ratón")
	_check(_board_view.figures[PLAYER].mouse_filter == Control.MOUSE_FILTER_STOP, "la ficha de un vivo no cambia")
	_vm.request_move_to(Vector2i(3, 5))
	await _frames(3)
	_check(Combat.get_occupant(Vector2i(3, 5)) == PLAYER and _token(PLAYER).cell == Vector2i(3, 5), "el movimiento acaba sobre el caído")
	_check(not _shown(A1), "y el cadáver queda oculto bajo el protagonista")
	_vm.cancel_move_mode()
	await _frames(2)
	_check(fig.mouse_filter == Control.MOUSE_FILTER_STOP, "al salir del modo, el caído vuelve a recibir ratón")


# ================================================================ F — contratos

func _test_f_contracts() -> void:
	print("-- F: contratos")
	var board_lines: PackedStringArray = []
	for line in _code_of("res://ui/combat/combat_board_view.gd").split("\n"):
		if not line.strip_edges().begins_with("#"):
			board_lines.append(line)
	var board: String = "\n".join(board_lines)
	_check(not board.contains("Combat.") and not board.contains("EventBus."), "la vista del tablero sigue sin consultar a Combat (V5)")
	var figure: String = _code_of("res://ui/combat/combat_figure.gd")
	_check(not figure.contains("Combat."), "ni la ficha")
	_check(_code_of("res://ui/combat/combat_arena_viewmodel.gd").contains("get_fallen_in_cell"), "la visibilidad se deriva en el ViewModel")


func _code_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null else ""
