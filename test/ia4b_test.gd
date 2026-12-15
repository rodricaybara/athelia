extends Node
## Test IA-4b: ficha del huido, líneas de huida, moral, defensa y recuperación en el registro,
## `defended` en el resultado de Combat, localización, panel y contratos.
## Ejecutar: abrir test/ia4b_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
## No provoca advertencias a propósito.

const PLAYER: String = "player"
const E1: String = "ia4b_e1"
const E2: String = "ia4b_e2"
const WARRIOR: String = "ia4b_warrior"
const WOLF: String = "ia4b_wolf"
const ALLY: String = "ia4b_ally"
const DEFEND: String = "skill.enemy.defend"
const RECOVER: String = "skill.enemy.recover"
const PANEL_SCENE: String = "res://ui/combat/combat_arena_panel.tscn"
const VIEWMODEL_PATH: String = "res://ui/combat/combat_arena_viewmodel.gd"
const PANEL_PATH: String = "res://ui/combat/combat_arena_panel.gd"
const TOKEN_DATA_PATH: String = "res://ui/combat/combat_token_data.gd"
const COMBAT_PATH: String = "res://core/combat/combat_system.gd"
## clave → número de marcadores.
const NEW_KEYS: Dictionary = {
	"LOG_ENEMY_FLED": 1,
	"LOG_MORALE_SHAKEN": 1,
	"LOG_MORALE_BROKEN": 1,
	"LOG_MORALE_RECOVERED": 1,
	"LOG_RECOVER_STAMINA": 2,
	"LOG_RECOVER_HEALTH": 2,
}
const NAME_KEYS: Array[String] = [
	"character_telmori_warrior_name",
	"character_telmori_warrior_weak_name",
	"character_telmori_wolf_name",
	"character_telmori_wolf_weak_name",
]

var _passed: int = 0
var _failed: int = 0
var _results: Array = []
## M-1A — las fichas de esta prueba se fabrican a mano, sin Combat: cada una lleva su casilla.
var _next_cell: int = 0


func _ready() -> void:
	var saved_order: Array[String] = GameLoop.turn_order.duplicate()
	var saved_participants: Array[String] = GameLoop.participants.duplicate()
	var saved_locale: String = TranslationServer.get_locale()
	print("=== IA-4b TEST ===")
	# Registradas para que el registro resuelva sus nombres sin advertencias.
	_register(PLAYER, "companion_mira")
	for entity_id in [ALLY, E1, E2]:
		_register(entity_id, "telmori_warrior_base")
	_test_a_flee()
	_test_b_morale()
	_test_c_self()
	_test_d_combat_result()
	_test_e_localization()
	await _test_f_panel()
	_test_g_contracts()
	for entity_id in [PLAYER, ALLY, E1, E2]:
		EntityLifecycle.unregister_everywhere(entity_id)
	TranslationServer.set_locale(saved_locale)
	GameLoop.turn_order = saved_order
	GameLoop.participants = saved_participants
	print("=== IA-4b: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ datos de prueba

func _token(entity_id: String, is_party: bool) -> CombatTokenData:
	var data := CombatTokenData.new()
	data.entity_id = entity_id
	data.is_party = is_party
	data.hp_current = 30
	data.hp_max = 60
	data.cell = Vector2i(_next_cell % 18, _next_cell / 18)
	_next_cell += 1
	return data


func _make_vm() -> CombatArenaViewModel:
	var vm := CombatArenaViewModel.new()
	add_child(vm)
	vm.combat_tokens.append(_token(PLAYER, true))
	vm.combat_tokens.append(_token(ALLY, true))
	vm.combat_tokens.append(_token(E1, false))
	vm.combat_tokens.append(_token(E2, false))
	return vm


func _by_id(vm: CombatArenaViewModel, entity_id: String) -> CombatTokenData:
	for token in vm.combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null


func _keys(vm: CombatArenaViewModel) -> Array:
	return vm.log_entries.map(func(entry: LogEntryData) -> String: return entry.text_key)


# ================================================================ A — huida

func _test_a_flee() -> void:
	print("-- A: huida")
	var vm: CombatArenaViewModel = _make_vm()
	var reasons: Array = []
	vm.changed.connect(func(reason: String) -> void: reasons.append(reason))
	_check(EventBus.enemy_fled.is_connected(Callable(vm, "_on_enemy_fled")), "el ViewModel escucha enemy_fled")

	_by_id(vm, E1).is_targeted = true
	_by_id(vm, E1).is_current_turn = true
	EventBus.enemy_fled.emit(E1)
	var fled: CombatTokenData = _by_id(vm, E1)
	_check(fled != null and fled.has_fled, "la ficha queda marcada y no se borra")
	_check(not fled.is_targeted and not fled.is_current_turn, "sin objetivo ni turno")
	_check(_keys(vm) == ["LOG_ENEMY_FLED"] and reasons == ["log_entry", "tokens"], "una línea y refresco de fichas %s" % str(reasons))
	_check(not _by_id(vm, E2).has_fled, "el otro enemigo no cambia")

	EventBus.enemy_fled.emit(E1)
	EventBus.enemy_fled.emit(ALLY)
	EventBus.enemy_fled.emit("ia4b_nadie")
	_check(vm.log_entries.size() == 1 and not _by_id(vm, ALLY).has_fled, "repetido, aliado o desconocido: nada")

	vm.call("_on_target_changed", E1)
	vm.call("_set_current_turn", E1)
	_check(not fled.is_targeted and not fled.is_current_turn, "un huido no recupera objetivo ni turno")

	vm.call("_on_combat_action_completed", {"action": "self", "actor": E1, "fled": true, "restored": {}, "defended": false})
	_check(vm.log_entries.size() == 1, "el cierre de la acción de huir no escribe otra línea")
	vm.free()


# ================================================================ B — moral

func _test_b_morale() -> void:
	print("-- B: moral")
	var vm: CombatArenaViewModel = _make_vm()
	_check(EventBus.enemy_morale_changed.is_connected(Callable(vm, "_on_enemy_morale_changed")), "el ViewModel escucha enemy_morale_changed")
	vm.call("_on_enemy_morale_changed", E1, &"SHAKEN", {})
	vm.call("_on_enemy_morale_changed", E1, &"STEADY", {})
	vm.call("_on_enemy_morale_changed", E1, &"BROKEN", {})
	_check(_keys(vm) == ["LOG_MORALE_SHAKEN", "LOG_MORALE_RECOVERED", "LOG_MORALE_BROKEN"], "las tres líneas de moral %s" % str(_keys(vm)))
	vm.call("_on_enemy_morale_changed", ALLY, &"BROKEN", {})
	vm.call("_on_enemy_morale_changed", "ia4b_nadie", &"BROKEN", {})
	_check(vm.log_entries.size() == 3, "aliado o desconocido: nada")
	vm.free()


# ================================================================ C — defender y recuperar

func _self_lines(result: Dictionary) -> Array[LogEntryData]:
	var vm: CombatArenaViewModel = _make_vm()
	vm.call("_on_combat_action_completed", result)
	var lines: Array[LogEntryData] = vm.log_entries.duplicate()
	vm.free()
	return lines


func _test_c_self() -> void:
	print("-- C: resultado self")
	var lines: Array[LogEntryData] = _self_lines({"action": "self", "actor": E1, "defended": true, "restored": {}})
	_check(lines.size() == 1 and lines[0].text_key == "LOG_DEFEND_ACTIVATED", "defensa: una línea")
	lines = _self_lines({"action": "self", "actor": E1, "defended": false, "restored": {"stamina": 20.0}})
	_check(lines.size() == 1 and lines[0].text_key == "LOG_RECOVER_STAMINA" and lines[0].format_args[1] == 20, "recuperar estamina, con la cantidad")
	lines = _self_lines({"action": "self", "actor": E1, "restored": {"health": 7.6}})
	_check(lines.size() == 1 and lines[0].text_key == "LOG_RECOVER_HEALTH" and lines[0].format_args[1] == 8, "recuperar salud, redondeada")
	_check(_self_lines({"action": "self", "actor": E1, "restored": {"stamina": 0.0}}).is_empty(), "recuperado 0: sin línea")
	_check(_self_lines({"action": "self", "actor": E1, "restored": {"stamina": 0.4}}).is_empty(), "recuperado que redondea a 0: sin línea")
	lines = _self_lines({"action": "self", "actor": ALLY, "defended": true, "restored": {}})
	_check(lines.size() == 1, "un companion va por el mismo camino")

	var vm: CombatArenaViewModel = _make_vm()
	EventBus.defense_activated.emit(PLAYER)
	_check(_keys(vm) == ["LOG_DEFEND_ACTIVATED"], "la guardia del jugador sale una sola vez")
	vm.free()


# ================================================================ D — Combat

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


func _fire(actor: String, skill_id: String) -> Dictionary:
	_results.clear()
	EventBus.execute_combat_action.emit({
		"actor": actor,
		"skill_id": skill_id,
		"target": "",
		"request_id": Combat.next_request_id(),
	})
	return _results[0] if not _results.is_empty() else {}


func _on_completed(result: Dictionary) -> void:
	_results.append(result)


func _test_d_combat_result() -> void:
	print("-- D: Combat incluye defended")
	_register(WARRIOR, "telmori_warrior_base")
	_register(WOLF, "telmori_wolf_base")
	var order: Array[String] = [WARRIOR, WOLF]
	var members: Array[String] = [PLAYER, WARRIOR, WOLF]
	GameLoop.turn_order = order
	GameLoop.participants = members
	EventBus.combat_action_completed.connect(_on_completed)

	var defence: Dictionary = _fire(WARRIOR, DEFEND)
	_check(defence.get("action", "") == "self" and defence.get("defended", false) == true, "defender: defended = true")
	Resources.set_resource(WOLF, "stamina", 5.0)
	var recovery: Dictionary = _fire(WOLF, RECOVER)
	_check(recovery.has("defended") and recovery["defended"] == false, "recuperar: defended = false")
	_check(float(recovery.get("restored", {}).get("stamina", 0.0)) > 0.0, "recuperar: trae lo recuperado")

	EventBus.combat_action_completed.disconnect(_on_completed)
	for entity_id in [WARRIOR, WOLF]:
		Combat.clear_buffs(entity_id)
		EntityLifecycle.unregister_everywhere(entity_id)


# ================================================================ E — localización

func _test_e_localization() -> void:
	print("-- E: localización")
	for locale in ["es", "en"]:
		TranslationServer.set_locale(locale)
		var wrong: Array[String] = []
		for key in NEW_KEYS:
			var text: String = tr(key)
			var markers: int = text.count("%s") + text.count("%d")
			if text == key or markers != int(NEW_KEYS[key]):
				wrong.append(String(key))
		_check(wrong.is_empty(), "%s: claves nuevas traducidas y con sus marcadores %s" % [locale, str(wrong)])
		var raw: Array[String] = []
		for key in NAME_KEYS:
			if tr(key) == key:
				raw.append(key)
		_check(raw.is_empty(), "%s: nombres Telmori traducidos %s" % [locale, str(raw)])


# ================================================================ F — panel

func _test_f_panel() -> void:
	print("-- F: panel")
	var panel: CombatArenaPanel = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(panel)
	var vm: CombatArenaViewModel = panel.get("_vm")
	vm.combat_tokens.append(_token(PLAYER, true))
	for entity_id in [E1, E2, WARRIOR, WOLF]:
		vm.combat_tokens.append(_token(entity_id, false))
	vm.changed.emit("tokens")
	await get_tree().process_frame
	await get_tree().process_frame

	var board: CombatBoardView = panel.get("_board")
	var tokens: Dictionary = board.figures
	var slots: Dictionary = board.slots
	var before: Dictionary = {}
	for entity_id in slots:
		before[entity_id] = (slots[entity_id] as Control).get_global_rect()

	EventBus.enemy_fled.emit(E1)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(not (tokens[E1] as Control).visible, "la ficha del huido se oculta")
	_check((tokens[E2] as Control).visible and (tokens[PLAYER] as Control).visible, "las demás siguen visibles")
	var moved: Array = []
	for entity_id in slots:
		if (slots[entity_id] as Control).get_global_rect() != before[entity_id]:
			moved.append(entity_id)
	_check(moved.is_empty() and (slots[E1] as Control).visible, "se conserva el hueco y nada se mueve %s" % str(moved))
	vm.changed.emit("tokens")
	_check(not (tokens[E1] as Control).visible, "un refresco posterior no la hace visible")

	panel.free()


# ================================================================ G — contratos

func _code_of(path: String) -> String:
	var code: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		code += line.split("#")[0] + "\n"
	return code


func _test_g_contracts() -> void:
	print("-- G: contratos")
	var literal_color: RegEx = RegEx.create_from_string("\\bColor\\(")
	var panel: String = _code_of(PANEL_PATH)
	var viewmodel: String = _code_of(VIEWMODEL_PATH)
	_check(literal_color.search(panel) == null and literal_color.search(viewmodel) == null, "sin Color( sueltos")
	var new_core: RegEx = RegEx.create_from_string("\\b(EventBus|Combat|Resources|Party|GameLoop|Skills)\\.")
	_check(not panel.strip_edges().is_empty() and new_core.search(panel) == null, "la View sin acceso nuevo a core")
	_check(_code_of(COMBAT_PATH).contains("\"defended\": defended"), "Combat añade defended al resultado")
	var temporal: Array[String] = []
	for path in [VIEWMODEL_PATH, PANEL_PATH, TOKEN_DATA_PATH, COMBAT_PATH, "res://core/combat/enemy_ai.gd"]:
		if FileAccess.get_file_as_string(path).contains("TEMPORAL IA-4"):
			temporal.append(String(path).get_file())
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-4 %s" % str(temporal))
