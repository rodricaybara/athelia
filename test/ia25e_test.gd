extends Node
## Test IA-25e: botín de combate — tirada en core al ganar, solo abatidos, líneas sumadas,
## entrega y estados de la lista del resumen, localización y contratos.
## Ejecutar: abrir test/ia25e_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.

const WOLF_DEF: String = "telmori_wolf_weak"
const WARRIOR_DEF: String = "telmori_warrior_base"
const SPAWNER_PATH: String = "res://core/combat/combat_loot_spawner.gd"
const VIEW_PATH: String = "res://ui/combat/combat_summary_view.gd"
const VIEWMODEL_PATH: String = "res://ui/combat/combat_arena_viewmodel.gd"
const NEW_KEYS: Array[String] = [
	"COMBAT_SUMMARY_LOOT", "COMBAT_SUMMARY_LOOT_GOLD", "COMBAT_SUMMARY_LOOT_LINE",
	"COMBAT_SUMMARY_LOOT_COLLECT", "COMBAT_SUMMARY_LOOT_COLLECT_ALL",
	"COMBAT_SUMMARY_LOOT_COLLECTED", "COMBAT_SUMMARY_LOOT_NO_FIT", "COMBAT_SUMMARY_CONTINUE_PLAIN",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	var saved_locale: String = TranslationServer.get_locale()
	print("=== IA-25e TEST ===")
	_test_a_roll()
	_test_b_outcomes()
	_test_c_deliver()
	_test_d_summary_state()
	_test_e_localization()
	_test_f_contracts()
	CombatLootSpawner.register_combat_enemies({})
	TranslationServer.set_locale(saved_locale)
	print("=== IA-25e: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _result(outcome: String) -> Dictionary:
	return {"outcome": outcome, "rounds": 1, "player_rescued": false, "combatants": []}


func _quantity_of(loot: Array[Dictionary], item_id: String) -> int:
	for entry in loot:
		if entry["item_id"] == item_id:
			return int(entry["quantity"])
	return 0


func _fight(defeated: Array[String], outcome: String) -> Array[Dictionary]:
	CombatLootSpawner.register_combat_enemies({"ia25e_a": WOLF_DEF, "ia25e_b": WARRIOR_DEF, "ia25e_c": WOLF_DEF})
	for enemy_id in defeated:
		EventBus.enemy_defeated.emit(enemy_id)
	EventBus.combat_result_ready.emit(_result(outcome))
	return CombatLootSpawner.take_rolled_loot()


# ================================================================ A — tirada

func _test_a_roll() -> void:
	_check(WorldObjects.has_loot_table("enemy_base_drops"), "la tabla enemy_base_drops existe")
	var loot: Array[Dictionary] = _fight(["ia25e_a", "ia25e_b"], "victory")
	_check(_quantity_of(loot, "gold") == 20, "dos abatidos: el oro de ambos, sumado en una línea")
	var gold_lines: int = 0
	for entry in loot:
		if entry["item_id"] == "gold":
			gold_lines += 1
	_check(gold_lines == 1, "las líneas iguales se suman")
	_check(_quantity_of(loot, "health_potion") <= 2, "la poción no supera una por abatido")
	_check(CombatLootSpawner.take_rolled_loot().is_empty(), "take_rolled_loot vacía lo entregado")
	loot = _fight(["ia25e_a"], "victory")
	_check(_quantity_of(loot, "gold") == 10, "solo cuentan los abatidos: los demás, ni huidos ni en pie, no suman")
	CombatLootSpawner.register_combat_enemies({"ia25e_a": WOLF_DEF})
	EventBus.enemy_defeated.emit("ia25e_desconocido")
	EventBus.combat_result_ready.emit(_result("victory"))
	_check(CombatLootSpawner.take_rolled_loot().is_empty(), "un abatido fuera del encuentro no suelta nada")


# ================================================================ B — desenlaces

func _test_b_outcomes() -> void:
	_check(_fight(["ia25e_a", "ia25e_b"], "escaped").is_empty(), "huida: sin botín")
	_check(_fight(["ia25e_a"], "defeat").is_empty(), "derrota: sin botín")
	var loot: Array[Dictionary] = _fight(["ia25e_a"], "victory")
	_check(not loot.is_empty(), "victoria: con botín")
	CombatLootSpawner.register_combat_enemies({"ia25e_a": WOLF_DEF})
	EventBus.enemy_defeated.emit("ia25e_a")
	EventBus.combat_result_ready.emit(_result("victory"))
	CombatLootSpawner.register_combat_enemies({"ia25e_a": WOLF_DEF})
	_check(CombatLootSpawner.take_rolled_loot().is_empty(), "un encuentro nuevo borra lo que quedó sin tomar")


# ================================================================ C — entrega

func _test_c_deliver() -> void:
	_check(not CombatLootSpawner.deliver("ia25e_objeto_inexistente", 1), "un objeto que no existe no se entrega")
	_check(not CombatLootSpawner.deliver("health_potion", 0), "cantidad cero: no se entrega")


# ================================================================ D — estados de la lista

func _loot_entry(item_id: String, quantity: int) -> Dictionary:
	return {"item_id": item_id, "name": item_id, "quantity": quantity, "state": CombatSummaryData.LOOT_PENDING}


func _test_d_summary_state() -> void:
	var data := CombatSummaryData.new()
	_check(not data.has_pending_loot(), "sin botín no hay nada pendiente")
	data.loot.append(_loot_entry("ia25e_objeto_inexistente", 2))
	data.loot.append(_loot_entry("ia25e_objeto_inexistente", 1))
	_check(data.has_pending_loot(), "con líneas pendientes lo hay")

	var vm := CombatArenaViewModel.new()
	add_child(vm)
	var reasons: Array[String] = []
	vm.changed.connect(func(reason: String) -> void: reasons.append(reason))
	vm.summary = data
	vm.request_collect(5)
	vm.request_collect(-1)
	_check(reasons.is_empty(), "un índice fuera de la lista no hace nada")
	vm.request_collect(0)
	_check(reasons == ["summary_loot"], "recoger una línea avisa con summary_loot %s" % str(reasons))
	_check(data.loot[0]["state"] == CombatSummaryData.LOOT_NO_FIT, "lo que no se puede entregar queda «No cabe»")
	_check(data.loot[1]["state"] == CombatSummaryData.LOOT_PENDING, "las demás líneas no cambian")
	vm.request_collect_all()
	_check(data.loot[1]["state"] == CombatSummaryData.LOOT_NO_FIT and not data.has_pending_loot(), "recoger todo resuelve todas las líneas")
	data.loot[0]["state"] = CombatSummaryData.LOOT_COLLECTED
	vm.request_collect(0)
	_check(data.loot[0]["state"] == CombatSummaryData.LOOT_COLLECTED, "lo recogido no se entrega dos veces")
	vm.free()


# ================================================================ E — localización

func _test_e_localization() -> void:
	for locale in ["es", "en"]:
		TranslationServer.set_locale(locale)
		var missing: Array[String] = []
		for key in NEW_KEYS:
			if tr(key) == key:
				missing.append(key)
		_check(missing.is_empty(), "%s: claves del botín traducidas %s" % [locale, str(missing)])


# ================================================================ F — contratos

func _code_of(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _test_f_contracts() -> void:
	var spawner: String = _code_of(SPAWNER_PATH)
	var view: String = _code_of(VIEW_PATH)
	var viewmodel: String = _code_of(VIEWMODEL_PATH)
	_check(not spawner.contains("register_instance") and not spawner.contains("loot_table_id ="), "el spawner no escribe tablas en definiciones compartidas")
	_check(spawner.contains("randf()") and not view.contains("randf") and not viewmodel.contains("randf"), "la tirada es de core: la vista y el ViewModel no usan RNG")
	var literal_color := RegEx.create_from_string("Color\\(")
	_check(literal_color.search(view) == null, "la vista del resumen sin Color( sueltos")
	_check(not view.contains("CombatLootSpawner") and not view.contains("Inventory"), "la vista no toca core")
