extends Node
## Test IA-3c: orden por defecto en Party, migración del guardado v6 → v7, combate, ViewModel,
## pantalla Party y contratos.
## Ejecutar: abrir test/ia3c_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## NO escribe en user://saves/: todo se prueba en memoria, sin SaveManager.
##
## Salida esperada que NO es un fallo: EXACTAMENTE 4 advertencias en Depurador → Errores,
## provocadas a propósito: tres de «[PartyManager] set_default_order» (una «not in party» y dos
## «orden no válida») y una «[CombatOrders] Orden desconocida 'ia3c_saved'».

const MIRA: String = "companion_mira"
const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_base"
const KIT_SKILL: String = "skill.companion.recover"
const SCENE_SCRIPT: String = "res://scenes/combat/combat_production_scene.gd"
const PARTY_UI: String = "res://ui/party/party_ui.tscn"
const CODE_DIRS: Array[String] = ["res://core", "res://ui", "res://scenes", "res://data", "res://debug"]
const TOUCHED_FILES: Array[String] = [
	"res://core/companions/party_manager.gd",
	"res://core/save/save_data.gd",
	"res://core/ai/combat_orders.gd",
	"res://core/characters/character_definition.gd",
	"res://scenes/combat/combat_production_scene.gd",
	"res://ui/party/party_viewmodel.gd",
	"res://ui/party/party_ui.gd",
]

var _passed: int = 0
var _failed: int = 0
var _reasons: Array[String] = []


func _ready() -> void:
	print("=== IA-3c TEST ===")
	CombatOrders.reset_warnings()
	if Party.get_party_members().has(MIRA):
		Party.leave_party(MIRA)
	_test_a_table()
	_test_b_save_migration()
	_test_c_party()
	_test_d_save_roundtrip()
	_test_e_combat()
	_register_player()
	_test_f_viewmodel()
	_test_g_view()
	_test_h_contracts()
	print("=== IA-3c: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ A — tabla de migración

func _test_a_table() -> void:
	print("-- A: tabla de migración")
	_check(CombatOrders.from_legacy_strategy(0) == CombatOrders.ATTACK_WEAKEST, "0 → attack_weakest")
	_check(CombatOrders.from_legacy_strategy(1) == CombatOrders.ATTACK_DANGEROUS, "1 → attack_dangerous")
	_check(CombatOrders.from_legacy_strategy(2) == CombatOrders.FREE, "2 → free")
	_check(CombatOrders.from_legacy_strategy(3) == CombatOrders.FREE, "3 → free")
	_check(CombatOrders.from_legacy_strategy(99) == CombatOrders.FREE and CombatOrders.from_legacy_strategy(-1) == CombatOrders.FREE, "fuera de rango → free")


# ================================================================ B — SaveData v6 → v7

func _members(save: SaveData) -> Array:
	return save.player_state.get("party", {}).get("party_members", [])


func _test_b_save_migration() -> void:
	print("-- B: migración del guardado")
	# Como llega de JSON: los números son float
	var old_members: Array = [
		{"companion_id": "a", "strategy": 0.0},
		{"companion_id": "b", "strategy": 1.0},
		{"companion_id": "c", "strategy": 2.0},
		{"companion_id": "d", "strategy": 3.0},
		{"companion_id": "e"},
	]
	var save: SaveData = SaveData.from_dict({"version": 6.0, "player_state": {"party": {"party_members": old_members}}})
	var expected: Array[String] = ["attack_weakest", "attack_dangerous", "free", "free", "attack_weakest"]
	var got: Array[String] = []
	var leftover: bool = false
	for member: Dictionary in _members(save):
		got.append(str(member.get("default_order", "")))
		leftover = leftover or member.has("strategy")
	_check(got == expected, "v6: cuatro estrategias y ausente %s" % str(got))
	_check(not leftover, "v6: no queda 'strategy'")

	var current: SaveData = SaveData.from_dict({"version": 7.0, "player_state": {"party": {"party_members": [{"companion_id": "a", "default_order": "protect"}]}}})
	_check(str(_members(current)[0]["default_order"]) == "protect", "v7: no se toca")

	var no_party: SaveData = SaveData.from_dict({"version": 6.0, "player_state": {}})
	_check(no_party != null and _members(no_party).is_empty(), "v6 sin grupo: sin error")


# ================================================================ C — Party

func _test_c_party() -> void:
	print("-- C: Party")
	_check(Party.get_default_order(MIRA) == CombatOrders.FREE, "fuera del grupo: free")
	_check(not Party.set_default_order(MIRA, CombatOrders.PROTECT), "fuera del grupo: rechazada")
	_check(Party.join_party(MIRA), "Mira se une")
	_check(Party.get_default_order(MIRA) == CombatOrders.ATTACK_WEAKEST, "orden inicial de la definición")
	_check(Party.set_default_order(MIRA, CombatOrders.DEFENSIVE) and Party.get_default_order(MIRA) == CombatOrders.DEFENSIVE, "cambio válido")
	_check(not Party.set_default_order(MIRA, &"ia3c_unknown") and Party.get_default_order(MIRA) == CombatOrders.DEFENSIVE, "orden desconocida: rechazada sin cambios")
	Party.leave_party(MIRA)
	_check(Party.get_default_order(MIRA) == CombatOrders.FREE, "al salir se olvida")
	Party.join_party(MIRA)
	_check(Party.get_default_order(MIRA) == CombatOrders.ATTACK_WEAKEST, "al volver, la de la definición")


# ================================================================ D — guardado y carga

## Simula el paso por disco sin escribir: JSON → SaveData → Party.
func _through_json(party_state: Dictionary, version: int) -> Dictionary:
	var text: String = JSON.stringify({"version": version, "player_state": {"party": party_state}})
	var save: SaveData = SaveData.from_dict(JSON.parse_string(text))
	return save.player_state["party"]


func _test_d_save_roundtrip() -> void:
	print("-- D: guardado y carga")
	Party.set_default_order(MIRA, CombatOrders.CONSERVE)
	var state: Dictionary = Party.get_save_state()
	var member: Dictionary = state["party_members"][0]
	_check(typeof(member["default_order"]) == TYPE_STRING and member["default_order"] == "conserve", "se escribe como texto")
	_check(not member.has("strategy"), "ya no se escribe 'strategy'")

	Party.set_default_order(MIRA, CombatOrders.PROTECT)
	Party.load_save_state(_through_json(state, SaveData.SAVE_VERSION))
	_check(Party.get_default_order(MIRA) == CombatOrders.CONSERVE, "ida y vuelta conserva la orden")

	var legacy: Dictionary = state.duplicate(true)
	legacy["party_members"][0].erase("default_order")
	legacy["party_members"][0]["strategy"] = 1
	var legacy_skills: Dictionary = legacy["party_members"][0]["skills"]
	legacy_skills.erase(KIT_SKILL)
	Party.load_save_state(_through_json(legacy, 6))
	_check(Party.get_default_order(MIRA) == CombatOrders.ATTACK_DANGEROUS, "partida v6 DEFENSIVE → attack_dangerous")
	var kit_skill: SkillInstance = Skills.get_skill_instance(MIRA, KIT_SKILL)
	_check(kit_skill != null and kit_skill.is_unlocked, "partida sin una habilidad del kit: queda desbloqueada")

	var unknown: Dictionary = state.duplicate(true)
	unknown["party_members"][0]["default_order"] = "ia3c_saved"
	Party.load_save_state(_through_json(unknown, SaveData.SAVE_VERSION))
	_check(Party.get_default_order(MIRA) == CombatOrders.FREE, "valor desconocido al cargar: free")

	var missing: Dictionary = state.duplicate(true)
	missing["party_members"][0].erase("default_order")
	Party.load_save_state(_through_json(missing, SaveData.SAVE_VERSION))
	_check(Party.get_default_order(MIRA) == CombatOrders.ATTACK_WEAKEST, "clave ausente: la de la definición")


# ================================================================ E — combate

## El script se asigna con el nodo ya en el árbol para que no se ejecute su _ready().
func _make_scene(context: CombatAIContext) -> Node:
	var scene: Node = Node.new()
	add_child(scene)
	scene.set_script(load(SCENE_SCRIPT))
	scene.set("_ai_context", context)
	scene.set("order_phase_check", func() -> bool: return true)
	return scene


func _start_combat() -> Dictionary:
	var context := CombatAIContext.new()
	context.set_seed(7)
	context.register(MIRA, &"companion")
	var scene: Node = _make_scene(context)
	scene.call("_set_initial_order", MIRA)
	return {"context": context, "scene": scene}


func _test_e_combat() -> void:
	print("-- E: combate")
	Party.set_default_order(MIRA, CombatOrders.DEFENSIVE)
	var first: Dictionary = _start_combat()
	var state: CombatAIState = first["context"].get_state(MIRA)
	_check(state.active_order == CombatOrders.DEFENSIVE, "el combate empieza con la orden de Party")
	first["scene"].call("_on_mira_order_requested", MIRA, CombatOrders.PROTECT)
	_check(state.active_order == CombatOrders.PROTECT, "cambio en combate aplicado")
	_check(Party.get_default_order(MIRA) == CombatOrders.DEFENSIVE, "Party no cambia")
	first["scene"].free()

	var second: Dictionary = _start_combat()
	_check(second["context"].get_state(MIRA).active_order == CombatOrders.DEFENSIVE, "el siguiente combate vuelve a la de Party")
	second["scene"].free()


# ================================================================ F — ViewModel

## Mismo registro que la creación de personaje, para que la pantalla tenga protagonista.
func _register_player() -> void:
	if not Characters.has_entity(PLAYER):
		Characters.register_entity(PLAYER, PLAYER_DEFINITION)
		Resources.register_entity(PLAYER)
	if not Skills.has_entity(PLAYER):
		var skill_ids: Array[String] = Characters.get_definition(PLAYER_DEFINITION).skills
		Skills.register_entity_skills(PLAYER, skill_ids)
	Equipment.register_entity(PLAYER)
	Inventory.register_entity(PLAYER)


func _on_changed(reason: String) -> void:
	_reasons.append(reason)


func _test_f_viewmodel() -> void:
	print("-- F: ViewModel")
	Party.set_default_order(MIRA, CombatOrders.ATTACK_WEAKEST)
	var vm := PartyViewModel.new()
	add_child(vm)
	vm.changed.connect(_on_changed)
	vm.open()
	var ids: Array[StringName] = []
	var translated: bool = true
	for option in vm.order_options:
		ids.append(option.id)
		translated = translated and not option.name.begins_with("COMBAT_ORDER_") and not option.description.begins_with("COMBAT_ORDER_")
	_check(ids == CombatOrders.ORDER_IDS, "seis opciones en el orden de CombatOrders")
	_check(translated, "nombres y descripciones traducidos")
	_check(vm.companion_column.default_order == CombatOrders.ATTACK_WEAKEST, "la columna trae la orden de Party")
	_check(vm.player_column.default_order == &"", "el protagonista no tiene orden")

	_reasons.clear()
	vm.request_set_default_order(CombatOrders.CONSERVE)
	_check(Party.get_default_order(MIRA) == CombatOrders.CONSERVE and vm.companion_column.default_order == CombatOrders.CONSERVE, "la petición llega a Party")
	_check(_reasons == ["default_order"], "una sola razón: default_order %s" % str(_reasons))

	_reasons.clear()
	vm.request_set_default_order(&"ia3c_unknown")
	_check(vm.companion_column.default_order == CombatOrders.CONSERVE and _reasons == ["default_order"], "rechazada: la columna mantiene la anterior")

	vm.request_close()
	vm.request_set_default_order(CombatOrders.PROTECT)
	_check(Party.get_default_order(MIRA) == CombatOrders.CONSERVE, "pantalla cerrada: no hace nada")
	vm.queue_free()


# ================================================================ G — pantalla Party

func _test_g_view() -> void:
	print("-- G: pantalla Party")
	Party.set_default_order(MIRA, CombatOrders.DEFENSIVE)
	var view: Node = (load(PARTY_UI) as PackedScene).instantiate()
	add_child(view)
	view.call("open")
	var selector: OptionButton = view.get_node("%OrderOption")
	_check(selector.item_count == CombatOrders.ORDER_IDS.size(), "seis entradas")
	var index: int = CombatOrders.ORDER_IDS.find(CombatOrders.DEFENSIVE)
	_check(selector.selected == index, "seleccionada la orden de Party")
	_check(selector.text == tr("COMBAT_ORDER_LABEL") % tr(CombatOrders.name_key(CombatOrders.DEFENSIVE)), "botón «Orden: X»")
	_check(selector.tooltip_text.begins_with(tr("PARTY_ORDER_TOOLTIP")), "tooltip del botón")
	_check(selector.get_item_tooltip(index) == tr(CombatOrders.description_key(CombatOrders.DEFENSIVE)), "tooltip de cada entrada")

	var other: int = CombatOrders.ORDER_IDS.find(CombatOrders.PROTECT)
	selector.select(other)
	view.call("_on_order_selected", other)
	_check(Party.get_default_order(MIRA) == CombatOrders.PROTECT, "elegir en pantalla cambia Party")
	_check(selector.text == tr("COMBAT_ORDER_LABEL") % tr(CombatOrders.name_key(CombatOrders.PROTECT)), "el botón se repinta")
	view.queue_free()


# ================================================================ H — contratos

func _gd_files(path: String, result: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		if file_name.ends_with(".gd"):
			result.append(path.path_join(file_name))
	for sub in dir.get_directories():
		_gd_files(path.path_join(sub), result)


func _test_h_contracts() -> void:
	print("-- H: contratos")
	var files: Array[String] = []
	for path in CODE_DIRS:
		_gd_files(path, files)
	var removed: RegEx = RegEx.create_from_string("CompanionStrategy|\\bget_strategy\\b|\\bset_strategy\\b|PARTY_STRATEGY")
	var offenders: Array[String] = []
	for path in files:
		if removed.search(FileAccess.get_file_as_string(path)) != null:
			offenders.append(path)
	_check(not files.is_empty() and offenders.is_empty(), "sin restos de CompanionStrategy en %d ficheros %s" % [files.size(), str(offenders)])

	_check(SaveData.SAVE_VERSION == 7, "SAVE_VERSION es 7")
	_check(CombatTelemetry.AI_VERSION == "0.6.0", "AI_VERSION es 0.6.0")
	var definition: CharacterDefinition = Characters.get_definition(MIRA)
	_check(definition.default_order == CombatOrders.ATTACK_WEAKEST, "Mira declara default_order")

	var keys: Array[String] = ["PARTY_ORDER_TOOLTIP", "COMBAT_ORDER_LABEL"]
	for order_id in CombatOrders.ORDER_IDS:
		keys.append(CombatOrders.name_key(order_id))
		keys.append(CombatOrders.description_key(order_id))
	var missing: Array[String] = []
	var previous_locale: String = TranslationServer.get_locale()
	for locale in ["en", "es"]:
		TranslationServer.set_locale(locale)
		for key in keys:
			if String(TranslationServer.translate(key)) == key:
				missing.append("%s:%s" % [locale, key])
	TranslationServer.set_locale(previous_locale)
	_check(missing.is_empty(), "claves traducidas %s" % str(missing))
	var csv: String = FileAccess.get_file_as_string("res://localization/party.csv")
	_check(csv.contains("PARTY_ORDER_TOOLTIP,Order at the start of each combat,Orden al empezar cada combate") and not csv.contains("PARTY_STRATEGY"), "party.csv en en y es, sin claves de estrategia")

	var view_code: String = FileAccess.get_file_as_string("res://ui/party/party_ui.gd")
	var core_access: RegEx = RegEx.create_from_string("\\bParty\\.|\\bCombatOrders\\.")
	_check(core_access.search(view_code) == null, "la View no accede a core")

	var temporal: Array[String] = []
	for path in TOUCHED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty() or text.contains("TEMPORAL IA-3"):
			temporal.append(path.get_file())
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-3 %s" % str(temporal))
