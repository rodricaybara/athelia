extends Node
## Test M-1A (T3): el tablero dentro de CombatSystem — colocación antes de combat_started,
## mismas casillas que antes, lectura por Combat.get_cell() y vaciado al acabar el combate.
## Ejecutar: abrir test/iam1a_combat_test.tscn y pulsar F6, o
##   .\test\run_ia_tests.ps1 -Solo "iam1a*"
## Arranca combates reales sin interfaz ni IA: SceneOrchestrator se desconecta mientras dura la
## prueba. Resultado en Output; sale con código 1 si hay fallos. No provoca advertencias a propósito,
## salvo UNA línea ERROR esperada en la sección G: «Sin casilla libre para iam1a_x5» (tablero de
## 2 × 2 forzado para probar los pendientes).

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const ENEMY_DEFINITION: String = "telmori_warrior_base"
const ALLY_DEFINITION: String = "companion_mira"
const PIKU_DEFINITION: String = "companion_piku"
const E1: String = "iam1a_e1"
const E2: String = "iam1a_e2"
const E3: String = "iam1a_e3"
const A1: String = "iam1a_a1"
const A2: String = "iam1a_a2"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const BOARD_VIEW_PATH: String = "res://ui/combat/combat_board_view.gd"
const BOARD_JSON_PATH: String = "res://data/ui/combat_board.json"
const E4: String = "iam1a_e4"
const TINY: Dictionary = {
	"columns": 2, "rows": 2,
	"party_zone": [0, 0, 1, 1], "enemy_zone": [0, 0, 1, 1],
	"party_cells": [[0, 0]], "enemy_cells": [[1, 1]],
}
const FRAME_LIMIT: int = 600
const INVALID: Vector2i = Vector2i(-1, -1)
## Casillas de data/ui/combat_board.json antes de M-1A.
const EXPECTED_PARTY: Array[Vector2i] = [Vector2i(4, 3), Vector2i(4, 5), Vector2i(3, 2), Vector2i(3, 5)]
const EXPECTED_ENEMY: Array[Vector2i] = [Vector2i(11, 4), Vector2i(11, 2), Vector2i(13, 4), Vector2i(13, 2)]

var _passed: int = 0
var _failed: int = 0
## Orden en que llegan las dos fases y casillas vistas dentro de combat_started.
var _order: Array[String] = []
var _cells_at_started: Dictionary = {}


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
	EventBus.combat_preparing.connect(_on_preparing)
	EventBus.combat_started.connect(_on_started)

	print("=== IA-M1A (combate) TEST ===")
	_register(PLAYER, PLAYER_DEFINITION)
	Party.join_party(A1, ALLY_DEFINITION)
	Party.join_party(A2, ALLY_DEFINITION)

	_test_a_before()
	await _test_b_start()
	await _test_c_end()
	await _test_d_restart()
	await _test_f_arena()
	await _test_g_mid_combat()
	await _test_h_flee()
	_test_i_piku()
	_test_e_contracts()

	await _reset()
	EventBus.combat_preparing.disconnect(_on_preparing)
	EventBus.combat_started.disconnect(_on_started)
	Party.leave_party(A1)
	Party.leave_party(A2)
	for entity_id in [PLAYER, E1, E2, E3, E4]:
		EntityLifecycle.unregister_everywhere(entity_id)
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M1A (combate): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ pruebas

func _test_a_before() -> void:
	print("-- A: sin combate")
	_check(Combat.get_board_size() == Vector2i(18, 10), "el tablero se carga de board_layout.json: 18 × 10")
	_check(Combat.get_cell(PLAYER) == INVALID and Combat.get_occupant(Vector2i(4, 3)) == "", "fuera de combate no hay casillas")


func _test_b_start() -> void:
	print("-- B: al empezar")
	await _start([E1, E2, E3])
	var allies: Array[String] = [PLAYER]
	allies.append_array(Party.get_party_members())
	var enemies: Array[String] = GameLoop.get_active_enemies()
	_check(_order == ["preparing", "started"], "combat_preparing llega antes que combat_started %s" % str(_order))
	var all_placed_at_started: bool = _cells_at_started.size() == allies.size() + enemies.size()
	for entity_id in _cells_at_started:
		all_placed_at_started = all_placed_at_started and _cells_at_started[entity_id] != INVALID
	_check(all_placed_at_started, "dentro de combat_started todos tienen ya casilla (%d)" % _cells_at_started.size())

	var allies_ok: bool = true
	for index in range(mini(allies.size(), EXPECTED_PARTY.size())):
		allies_ok = allies_ok and Combat.get_cell(allies[index]) == EXPECTED_PARTY[index]
	_check(allies_ok and allies.size() <= EXPECTED_PARTY.size(), "aliados: protagonista y party en las casillas de siempre, en orden")
	var enemies_ok: bool = enemies.size() == 3
	for index in range(mini(enemies.size(), EXPECTED_ENEMY.size())):
		enemies_ok = enemies_ok and Combat.get_cell(enemies[index]) == EXPECTED_ENEMY[index]
	_check(enemies_ok, "enemigos: las casillas de siempre, en orden de iniciativa %s" % str(enemies))

	var coherent: bool = true
	var seen: Dictionary = {}
	for entity_id in allies + enemies:
		var cell: Vector2i = Combat.get_cell(entity_id)
		coherent = coherent and Combat.get_occupant(cell) == entity_id and not seen.has(cell)
		seen[cell] = true
	_check(coherent, "get_occupant devuelve a cada uno en su casilla, sin repetidas")
	var zones_ok: bool = true
	for entity_id in allies:
		zones_ok = zones_ok and Combat.get_cell(entity_id).x <= 6
	for entity_id in enemies:
		zones_ok = zones_ok and Combat.get_cell(entity_id).x >= 10
	_check(zones_ok, "aliados en su zona (columnas 0-6) y enemigos en la suya (10-17)")
	_check(Combat.get_cell("iam1a_nadie") == INVALID, "quien no combate no tiene casilla")


func _test_c_end() -> void:
	print("-- C: al acabar")
	await _reset()
	var empty: bool = true
	for entity_id in [PLAYER, A1, A2, E1, E2, E3]:
		empty = empty and Combat.get_cell(entity_id) == INVALID
	_check(empty, "tras combat_ended nadie conserva casilla")
	_check(Combat.get_occupant(Vector2i(4, 3)) == "" and Combat.get_occupant(Vector2i(11, 4)) == "", "ni queda ocupante en el tablero")


func _test_d_restart() -> void:
	print("-- D: segundo combate")
	await _start([E3, E2])
	var enemies: Array[String] = GameLoop.get_active_enemies()
	var ok: bool = enemies.size() == 2 and Combat.get_cell(PLAYER) == EXPECTED_PARTY[0]
	for index in range(enemies.size()):
		ok = ok and Combat.get_cell(enemies[index]) == EXPECTED_ENEMY[index]
	_check(ok, "otro combate vuelve a empezar desde la primera casilla de cada bando")
	_check(Combat.get_cell(E1) == INVALID, "quien no está en este combate no tiene casilla")


func _test_f_arena() -> void:
	print("-- F: arena (T4)")
	var panel: CombatArenaPanel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(panel)
	var vm: CombatArenaViewModel = panel.get("_vm")
	var board: CombatBoardView = panel.get("_board")
	_check(vm.board_size == Vector2i(18, 10), "el ViewModel toma el tamaño del tablero de Combat")
	await _start([E1, E2, E3])
	await get_tree().process_frame
	await get_tree().process_frame
	var ids: Array[String] = []
	for token in vm.combat_tokens:
		ids.append(token.entity_id)
	var token_cells_ok: bool = not ids.is_empty()
	var board_cells: Dictionary = board.get("_cells")
	var view_cells_ok: bool = board_cells.size() == ids.size()
	for token in vm.combat_tokens:
		token_cells_ok = token_cells_ok and token.cell == Combat.get_cell(token.entity_id) and token.cell != INVALID
		view_cells_ok = view_cells_ok and board_cells.get(token.entity_id, INVALID) == token.cell
	_check(token_cells_ok, "cada ficha trae la casilla de Combat (%d fichas)" % ids.size())
	_check(view_cells_ok and board.figures.size() == ids.size(), "la vista dibuja cada ficha en esa casilla, sin decidir ninguna")
	var cells: Dictionary = {}
	for entity_id in ids:
		cells[board_cells[entity_id]] = true
	_check(cells.size() == ids.size(), "ninguna casilla repetida")

	var loose := CombatTokenData.new()
	loose.entity_id = "iam1a_suelta"
	loose.is_party = false
	vm.combat_tokens.append(loose)
	vm.changed.emit("tokens")
	_check(not board.figures.has(loose.entity_id), "una ficha sin casilla no se dibuja")
	loose.cell = Vector2i(9, 9)
	vm.changed.emit("tokens")
	_check(board.figures.has(loose.entity_id) and board_cells.get(loose.entity_id) == Vector2i(9, 9), "al recibir casilla, se dibuja en ella")
	board.configure(Vector2i(0, 0))
	board.configure(Vector2i(-3, 5))
	vm.changed.emit("tokens")
	_check(board.figures.has(loose.entity_id), "tamaños no válidos se ignoran")
	panel.free()


func _test_g_mid_combat() -> void:
	print("-- G: refuerzos, compañeros y pendientes (T5)")
	Party.leave_party(A2)
	var panel: CombatArenaPanel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(panel)
	var vm: CombatArenaViewModel = panel.get("_vm")
	var board: CombatBoardView = panel.get("_board")
	await _start([E1, E2])

	# Un compañero se une en pleno combate: Combat lo coloca y la arena lo dibuja.
	Party.join_party(A2, PIKU_DEFINITION)
	await get_tree().process_frame
	await get_tree().process_frame
	var order_index: int = 1 + Party.get_party_members().find(A2)
	var ally_cell: Vector2i = Combat.get_cell(A2)
	_check(ally_cell == EXPECTED_PARTY[order_index], "compañero en combate: la siguiente casilla de su bando %s" % str(ally_cell))
	var ally_token: CombatTokenData = _token_of(vm, A2)
	_check(ally_token != null and ally_token.cell == ally_cell and board.figures.has(A2), "su ficha llega con casilla y se dibuja")

	# Un refuerzo enemigo: se coloca en su zona, sin repetir casilla.
	_register(E4, ENEMY_DEFINITION)
	EventBus.reinforcement_spawned.emit(E4, ENEMY_DEFINITION)
	await get_tree().process_frame
	await get_tree().process_frame
	var reinforcement_cell: Vector2i = Combat.get_cell(E4)
	var others_differ: bool = true
	for token in vm.combat_tokens:
		if token.entity_id != E4 and token.cell == reinforcement_cell:
			others_differ = false
	_check(reinforcement_cell != INVALID and reinforcement_cell.x >= 10 and others_differ, "refuerzo: casilla libre dentro de la zona enemiga %s" % str(reinforcement_cell))
	var reinforcement_token: CombatTokenData = _token_of(vm, E4)
	_check(reinforcement_token != null and reinforcement_token.cell == reinforcement_cell and board.figures.has(E4), "su ficha llega con casilla y se dibuja")

	# Tablero lleno: el que no cabe queda pendiente y entra al liberarse una casilla.
	var module: CombatBoardState = Combat.get("_board")
	module.configure(TINY)
	for index in range(1, 5):
		Combat.call("_on_reinforcement_spawned", "iam1a_x%d" % index, "")
	_check(Combat.get_cell("iam1a_x4") != INVALID and not Combat.is_board_pending("iam1a_x4"), "el tablero de 2 × 2 se llena con cuatro")
	Combat.call("_on_reinforcement_spawned", "iam1a_x5", "")
	_check(Combat.get_cell("iam1a_x5") == INVALID and Combat.is_board_pending("iam1a_x5"), "el quinto queda pendiente, sin casilla")
	var waiting := CombatTokenData.new()
	waiting.entity_id = "iam1a_x5"
	waiting.is_party = false
	vm.combat_tokens.append(waiting)
	vm.changed.emit("tokens")
	_check(not board.figures.has("iam1a_x5"), "mientras espera, la arena no lo dibuja")
	var freed: Vector2i = Combat.get_cell("iam1a_x1")
	module.remove("iam1a_x1")
	Combat.call("_on_round_started", 2)
	vm.call("_on_round_started", 2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(Combat.get_cell("iam1a_x5") == freed and not Combat.is_board_pending("iam1a_x5"), "al empezar la ronda entra en la casilla liberada %s" % str(freed))
	_check(waiting.cell == freed and board.figures.has("iam1a_x5"), "la arena le da su casilla y lo dibuja")
	module.load_layout()
	panel.free()

	# Fuera de combate, join_party no coloca a nadie: se hará al empezar el siguiente.
	await _reset()
	Party.leave_party(A2)
	Party.join_party(A2, ALLY_DEFINITION)
	_check(Combat.get_cell(A2) == INVALID, "compañero que se une fuera de combate: sin casilla hasta el próximo combate")


func _test_h_flee() -> void:
	print("-- H: huida y caídos (T6)")
	var panel: CombatArenaPanel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(panel)
	var vm: CombatArenaViewModel = panel.get("_vm")
	var board: CombatBoardView = panel.get("_board")
	await _start([E1, E2, E3])
	await get_tree().process_frame
	var enemies: Array[String] = GameLoop.get_active_enemies()
	var runner: String = enemies[0]
	var fallen: String = enemies[1]
	var stayer: String = enemies[2]
	var runner_cell: Vector2i = Combat.get_cell(runner)
	var fallen_cell: Vector2i = Combat.get_cell(fallen)
	var stayer_cell: Vector2i = Combat.get_cell(stayer)
	var slot_before: Rect2 = (board.slots[runner] as Control).get_global_rect()
	_seen_at_flee.clear()
	_flee_probe_cell = runner_cell
	EventBus.enemy_fled.connect(_on_flee_seen)

	_check(Combat._apply_flee(runner), "FLEE aplicado")
	EventBus.enemy_fled.disconnect(_on_flee_seen)
	_check(Combat.get_cell(runner) == INVALID and Combat.get_occupant(runner_cell) == "", "el huido libera su casilla")
	_check(_seen_at_flee.get(runner, {}).get("cell", Vector2i(9, 9)) == INVALID and _seen_at_flee.get(runner, {}).get("occupant", "x") == "", "ya estaba libre cuando se emitió enemy_fled")
	_check(Combat.get_cell(stayer) == stayer_cell and Combat.get_cell(fallen) == fallen_cell, "los demás no se mueven")
	var token: CombatTokenData = _token_of(vm, runner)
	_check(token != null and token.has_fled and token.cell == runner_cell, "su ficha sigue marcada como huida y conserva su copia de la casilla")
	_check(not (board.figures[runner] as Control).visible and (board.slots[runner] as Control).get_global_rect() == slot_before, "la arena lo oculta sin mover su hueco")
	_check(not Combat._apply_flee(runner), "huir dos veces no hace nada")
	_check(not Combat._apply_flee(A1) and Combat.get_cell(A1) != INVALID, "un aliado no huye: conserva su casilla")

	# M-2R: un caído libera su casilla y Combat recuerda la de caída hasta el final del combate.
	Resources.set_resource(fallen, "health", 0.0)
	EventBus.character_died.emit(fallen)
	await get_tree().process_frame
	_check(GameLoop.is_in_combat(), "el combate sigue (queda un enemigo en pie)")
	_check(Combat.get_cell(fallen) == INVALID and Combat.get_occupant(fallen_cell) == "", "el caído libera su casilla (M-2R)")
	_check(Combat.get_fall_cell(fallen) == fallen_cell and Combat.get_fallen_in_cell(fallen_cell) == [fallen], "y Combat recuerda su casilla de caída")
	_check(_token_of(vm, fallen).cell == fallen_cell and (board.figures[fallen] as Control).visible, "y su ficha sigue dibujada, atenuada")

	# La casilla del huido vuelve a estar disponible para quien llegue.
	_register(E4, ENEMY_DEFINITION)
	EventBus.reinforcement_spawned.emit(E4, ENEMY_DEFINITION)
	await get_tree().process_frame
	_check(Combat.get_cell(E4) != INVALID and Combat.get_occupant(Combat.get_cell(E4)) == E4, "un refuerzo posterior se coloca con normalidad")
	panel.free()


var _seen_at_flee: Dictionary = {}
var _flee_probe_cell: Vector2i = INVALID


func _on_flee_seen(entity_id: String) -> void:
	_seen_at_flee[entity_id] = {"cell": Combat.get_cell(entity_id), "occupant": Combat.get_occupant(_flee_probe_cell)}


func _test_i_piku() -> void:
	print("-- I: companion_piku")
	var piku: CharacterDefinition = Characters.get_definition(PIKU_DEFINITION)
	var mira: CharacterDefinition = Characters.get_definition(ALLY_DEFINITION)
	_check(piku != null and piku.id == PIKU_DEFINITION, "la definición de Piku existe")
	_check(piku != null and mira != null and piku.base_attributes == mira.base_attributes and piku.starting_resources == mira.starting_resources, "mismos atributos y recursos que Mira")
	_check(piku != null and mira != null and piku.skills == mira.skills and piku.starting_skill_values == mira.starting_skill_values, "mismas habilidades y valores")
	_check(piku != null and mira != null and piku.behavior_profile_id == mira.behavior_profile_id and piku.default_order == mira.default_order, "mismo perfil de IA y orden por defecto")
	_check(piku != null and TranslationServer.translate(piku.name_key) == "Piku", "su nombre está localizado")


func _token_of(vm: CombatArenaViewModel, entity_id: String) -> CombatTokenData:
	for token in vm.combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null


func _test_e_contracts() -> void:
	print("-- E: contratos")
	var loop: String = _code_of("res://core/game_loop_system.gd")
	var preparing: int = loop.find("emit_signal(\"combat_preparing\"")
	var started: int = loop.find("emit_signal(\"combat_started\"")
	_check(preparing != -1 and started != -1 and preparing < started, "GameLoop emite combat_preparing justo antes de combat_started")
	_check(loop.count("emit_signal(\"combat_preparing\"") == 1, "y solo en start_combat()")
	var combat: String = _code_of("res://core/combat/combat_system.gd")
	_check(combat.contains("EventBus.combat_preparing.connect(_on_combat_preparing)"), "Combat escucha combat_preparing")
	_check(combat.contains("EventBus.reinforcement_spawned.connect(_on_reinforcement_spawned)") and combat.contains("EventBus.companion_joined.connect(_on_companion_joined)") and combat.contains("EventBus.round_started.connect(_on_round_started)"), "y refuerzos, compañeros y rondas")
	_check(not combat.contains("func get_board(") and not combat.contains("return _board\n"), "Combat no expone el módulo mutable")
	_check(not combat.contains("end_combat("), "Combat sigue sin llamar a end_combat")
	_check(_code_of("res://core/event_bus.gd").contains("signal combat_preparing(participants: Array)"), "la señal existe en EventBus")
	var scene: String = _code_of("res://scenes/combat/combat_production_scene.gd")
	_check(scene.contains("OS.is_debug_build()") and scene.contains("KEY_F3") and scene.contains("Party.join_party(DEBUG_JOIN_COMPANION_ID)"), "el atajo F3 de Piku solo existe en build de depuración")
	var view: String = _code_of(BOARD_VIEW_PATH)
	_check(not view.contains("party_cells") and not view.contains("enemy_cells") and not view.contains("_cell_at("), "la vista ya no reparte casillas")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOARD_JSON_PATH))
	# M-1B añade al JSON el ritmo de la animación de movimiento (move_*); las casillas siguen sin estar aquí.
	var board_keys_ok: bool = parsed is Dictionary and (parsed as Dictionary).has("cell_size")
	if parsed is Dictionary:
		for key in (parsed as Dictionary).keys():
			board_keys_ok = board_keys_ok and (key == "cell_size" or String(key).begins_with("move_"))
	_check(board_keys_ok, "combat_board.json solo conserva cell_size (y los move_* de M-1B)")


# ================================================================ apoyo

func _on_preparing(_participants: Array) -> void:
	_order.append("preparing")


func _on_started(_participants: Array) -> void:
	_order.append("started")
	_cells_at_started.clear()
	var ids: Array[String] = [PLAYER]
	ids.append_array(Party.get_party_members())
	ids.append_array(GameLoop.get_active_enemies())
	for entity_id in ids:
		_cells_at_started[entity_id] = Combat.get_cell(entity_id)


func _code_of(path: String) -> String:
	var code: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		code += line.split("#")[0] + "\n"
	return code


func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


## Deja el juego fuera de combate, listo para el siguiente escenario.
func _reset() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


## Arranca un combate real y espera a que el jugador pueda elegir acción.
func _start(enemy_ids: Array) -> void:
	await _reset()
	for entity_id in enemy_ids:
		_register(entity_id, ENEMY_DEFINITION)
	for entity_id in [PLAYER, A1, A2]:
		if not Resources.has_entity(entity_id):
			continue
		Resources.set_resource(entity_id, "health", Resources.get_resource_state(entity_id, "health").max_effective)
		Resources.set_resource(entity_id, "stamina", Resources.get_resource_state(entity_id, "stamina").max_effective)
	_order.clear()
	_cells_at_started.clear()
	var typed: Array[String] = []
	typed.assign(enemy_ids)
	GameLoop.start_combat(typed)
	for i in FRAME_LIMIT:
		if GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
			return
		await get_tree().process_frame
	_check(false, "espera agotada (%d frames)" % FRAME_LIMIT)
