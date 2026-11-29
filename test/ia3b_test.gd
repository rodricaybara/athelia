extends Node
## Test IA-3b: CombatOrderViewModel con una escena de combate simulada, CombatOrderSelector,
## claves de combat.csv, API de la escena de combate y contratos.
## Ejecutar: abrir test/ia3b_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## No se espera ninguna advertencia en Depurador → Errores.
##
## combat_started, combat_ended, turn_phase_changed, player_incapacitated y companion_* tienen
## otros oyentes en los autoloads: aquí se llama al callback del ViewModel y se comprueba aparte
## que la señal está conectada.

const SCENE_SCRIPT: String = "res://scenes/combat/combat_production_scene.gd"
const CSV_PATH: String = "res://localization/combat.csv"
const VIEWMODEL_PATH: String = "res://ui/combat/combat_order_viewmodel.gd"
const SELECTOR_PATH: String = "res://ui/combat/combat_order_selector.gd"
const PANEL_PATH: String = "res://ui/combat/combat_arena_panel.gd"
const MIRA: String = "companion_mira"


## Escena de combate simulada: lo que el ViewModel consulta en el grupo HOST_GROUP.
class FakeHost extends Node:
	var companion: String = MIRA
	var order: StringName = CombatOrders.ATTACK_WEAKEST
	var lock: StringName = CombatOrders.LOCK_NOT_YOUR_TURN

	func get_order_companion_id() -> String:
		return companion

	func get_active_order(_companion_id: String) -> StringName:
		return order

	func get_order_lock(_companion_id: String) -> StringName:
		return lock


var _passed: int = 0
var _failed: int = 0
var _reasons: Array = []
var _requests: Array = []


func _ready() -> void:
	print("=== IA-3b TEST ===")
	_test_a_texts()
	_test_b_viewmodel()
	_test_c_view()
	_test_d_scene_api()
	_test_e_contracts()
	print("=== IA-3b: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ apoyo

func _make_host() -> FakeHost:
	var host := FakeHost.new()
	add_child(host)
	host.add_to_group(CombatOrders.HOST_GROUP)
	return host


func _drop_host(host: FakeHost) -> void:
	host.remove_from_group(CombatOrders.HOST_GROUP)
	host.free()


func _make_vm() -> CombatOrderViewModel:
	var vm := CombatOrderViewModel.new()
	add_child(vm)
	vm.changed.connect(func(reason: String) -> void: _reasons.append(reason))
	return vm


func _start(vm: CombatOrderViewModel) -> void:
	vm.call("_on_combat_started", [])


func _set_lock(vm: CombatOrderViewModel, host: FakeHost, lock: StringName) -> void:
	host.lock = lock
	vm.call("_on_turn_phase_changed", 0)


func _decision(actor: String, applicable: bool, reason: String) -> void:
	EventBus.ai_decision_made.emit({
		"actor_id": actor, "order_id": "protect",
		"order_applicable": applicable, "order_reason": reason,
	})


func _on_requested(companion_id: String, order_id: StringName) -> void:
	_requests.append([companion_id, order_id])


# ================================================================ A — textos

func _test_a_texts() -> void:
	print("-- A: textos")
	var keys: Array[String] = [
		"COMBAT_ORDER_LABEL", "COMBAT_ORDER_SHORTCUT", "COMBAT_ORDER_LOCKED",
		"COMBAT_ORDER_KEPT", "COMBAT_ORDER_COMPANION_DOWN",
	]
	for order_id in CombatOrders.ORDER_IDS:
		keys.append("COMBAT_ORDER_%s" % String(order_id).to_upper())
		keys.append("COMBAT_ORDER_%s_DESC" % String(order_id).to_upper())
	for reason in CombatOrderViewModel.NOTICE_REASONS:
		keys.append("COMBAT_ORDER_NO_EFFECT_%s" % reason.to_upper())

	var rows: Dictionary = {}
	var file: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	if file != null:
		while not file.eof_reached():
			var row: PackedStringArray = file.get_csv_line()
			if row.size() >= 3:
				rows[row[0]] = row
	var missing: Array[String] = []
	var untranslated: Array[String] = []
	for key in keys:
		if not rows.has(key) or String(rows[key][1]).is_empty() or String(rows[key][2]).is_empty():
			missing.append(key)
		if tr(key) == key:
			untranslated.append(key)
	_check(missing.is_empty(), "%d claves en combat.csv con en y es %s" % [keys.size(), str(missing)])
	_check(untranslated.is_empty(), "todas importadas y registradas %s" % str(untranslated))
	_check(tr("COMBAT_ORDER_LABEL").contains("%s") and tr("COMBAT_ORDER_SHORTCUT").contains("%s"), "LABEL y SHORTCUT llevan %s")


# ================================================================ B — ViewModel

func _test_b_viewmodel() -> void:
	print("-- B: ViewModel")
	var vm: CombatOrderViewModel = _make_vm()
	_check(EventBus.combat_started.is_connected(Callable(vm, "_on_combat_started"))
		and EventBus.combat_ended.is_connected(Callable(vm, "_on_combat_ended"))
		and EventBus.turn_phase_changed.is_connected(Callable(vm, "_on_turn_phase_changed")), "conectado a inicio, fin y fase")
	_check(EventBus.player_incapacitated.is_connected(Callable(vm, "_refresh_lock"))
		and EventBus.companion_incapacitated.is_connected(Callable(vm, "_on_companion_state_changed"))
		and EventBus.companion_revived.is_connected(Callable(vm, "_on_companion_state_changed")), "conectado a caídas y reanimación")

	_start(vm)
	_check(not vm.has_selector() and _reasons == ["order"], "sin escena de combate: sin selector")
	var empty: FakeHost = _make_host()
	empty.companion = ""
	_start(vm)
	_check(not vm.has_selector() and not vm.can_change(), "combate sin companion: sin selector")
	_drop_host(empty)

	var stale: FakeHost = _make_host()
	stale.order = CombatOrders.CONSERVE
	stale.queue_free()
	var host: FakeHost = _make_host()
	_start(vm)
	_check(vm.has_selector() and vm.order_id == CombatOrders.ATTACK_WEAKEST, "orden inicial consultada, ignorando la escena anterior")
	_check(not vm.can_change() and vm.lock_key() == "COMBAT_ORDER_LOCKED", "empieza bloqueado")

	EventBus.mira_order_requested.connect(_on_requested)
	_requests.clear()
	vm.request_order(CombatOrders.PROTECT)
	vm.request_cycle()
	_check(_requests.is_empty(), "bloqueado: no pide nada")

	_reasons.clear()
	_set_lock(vm, host, CombatOrders.LOCK_NONE)
	vm.call("_on_turn_phase_changed", 0)
	_check(vm.can_change() and _reasons == ["order"], "en tu turno: se puede cambiar y avisa una sola vez")

	vm.request_order(CombatOrders.PROTECT)
	_check(_requests == [[MIRA, CombatOrders.PROTECT]], "pide el cambio por EventBus")
	_check(vm.order_id == CombatOrders.ATTACK_WEAKEST, "sin confirmación no cambia nada")
	EventBus.mira_order_changed.emit("otro", CombatOrders.PROTECT)
	_check(vm.order_id == CombatOrders.ATTACK_WEAKEST, "ignora a otro companion")
	EventBus.mira_order_changed.emit(MIRA, CombatOrders.PROTECT)
	_check(vm.order_id == CombatOrders.PROTECT, "cambia con mira_order_changed")

	_requests.clear()
	vm.request_cycle()
	_check(_requests == [[MIRA, CombatOrders.ATTACK_WEAKEST]], "ciclo: la siguiente de la lista")
	EventBus.mira_order_changed.emit(MIRA, CombatOrders.CONSERVE)
	_requests.clear()
	vm.request_cycle()
	_check(_requests == [[MIRA, CombatOrders.FREE]], "ciclo: de la última vuelve a la primera")
	EventBus.mira_order_requested.disconnect(_on_requested)

	_decision(MIRA, false, CombatOrders.REASON_NO_ATTACKER)
	_check(vm.notice_key() == "COMBAT_ORDER_NO_EFFECT_NO_ATTACKER", "aviso de orden sin efecto")
	_decision("e1", true, "")
	EventBus.ai_decision_made.emit({"actor_id": MIRA, "kind": "skip", "order_id": "protect"})
	_check(vm.notice_key() == "COMBAT_ORDER_NO_EFFECT_NO_ATTACKER", "ni otro actor ni un skip lo quitan")
	_decision(MIRA, true, "")
	_check(vm.notice_key().is_empty(), "una decisión con efecto lo quita")
	_decision(MIRA, false, CombatOrders.REASON_FREE)
	_check(vm.notice_key().is_empty(), "free no avisa")
	_decision(MIRA, false, CombatOrders.REASON_NO_TARGETS)
	EventBus.mira_order_changed.emit(MIRA, CombatOrders.DEFENSIVE)
	_check(vm.notice_key().is_empty(), "cambiar la orden quita el aviso")

	_set_lock(vm, host, CombatOrders.LOCK_PLAYER_DOWN)
	_check(not vm.can_change() and vm.lock_key() == "COMBAT_ORDER_KEPT", "protagonista caído: se mantiene")
	host.lock = CombatOrders.LOCK_COMPANION_DOWN
	vm.call("_on_companion_state_changed", MIRA)
	_check(not vm.can_change() and vm.lock_key() == "COMBAT_ORDER_COMPANION_DOWN", "companion caído: fuera de combate")

	_decision(MIRA, false, CombatOrders.REASON_NO_TARGETS)
	vm.call("_on_combat_ended", "victory")
	_check(not vm.has_selector() and vm.notice_key().is_empty(), "fin de combate: estado limpio")
	_drop_host(host)
	var second: FakeHost = _make_host()
	second.order = CombatOrders.FREE
	_start(vm)
	_check(vm.order_id == CombatOrders.FREE and vm.notice_key().is_empty() and not vm.can_change(), "segundo combate: sin estado heredado")
	_drop_host(second)
	vm.free()


# ================================================================ C — View

func _test_c_view() -> void:
	print("-- C: selector")
	var host: FakeHost = _make_host()
	var vm: CombatOrderViewModel = _make_vm()
	var selector := CombatOrderSelector.new()
	add_child(selector)
	selector.setup(vm)
	vm.changed.connect(func(_reason: String) -> void: selector.render())
	var button: UIButton = selector.get("_button")
	var status: Label = selector.get("_status")
	var list: PanelContainer = selector.get("_list")
	var entries: Dictionary = selector.get("_list_buttons")

	_check(not selector.visible, "sin combate: oculto")
	_start(vm)
	_check(selector.visible and button.disabled and button.text == tr("COMBAT_ORDER_LABEL") % tr("COMBAT_ORDER_ATTACK_WEAKEST"), "muestra la orden activa, desactivado")
	_check(status.text.is_empty() and button.tooltip_text.contains(tr("COMBAT_ORDER_LOCKED")), "«solo en tu turno» solo en el tooltip")

	_set_lock(vm, host, CombatOrders.LOCK_NONE)
	_check(not button.disabled and button.tooltip_text.contains(tr("COMBAT_ORDER_SHORTCUT") % "T"), "activo, con el atajo en el tooltip")
	var all_buttons: Array = [button]
	all_buttons.append_array(entries.values())
	var no_focus: bool = true
	for entry in all_buttons:
		no_focus = no_focus and (entry as Button).focus_mode == Control.FOCUS_NONE
	_check(entries.size() == CombatOrders.ORDER_IDS.size() and no_focus, "una entrada por orden y ningún botón toma el foco")
	_check((entries[CombatOrders.ATTACK_WEAKEST] as UIButton).variant == UIButton.Variant.PRIMARY
		and (entries[CombatOrders.PROTECT] as UIButton).variant == UIButton.Variant.SECONDARY, "la orden activa va destacada")

	EventBus.mira_order_requested.connect(_on_requested)
	_requests.clear()
	button.pressed.emit()
	_check(list.visible, "el botón abre la lista")
	(entries[CombatOrders.PROTECT] as UIButton).pressed.emit()
	_check(not list.visible and _requests == [[MIRA, CombatOrders.PROTECT]], "elegir pide el cambio y cierra")

	var shortcut := InputEventAction.new()
	shortcut.action = CombatOrderSelector.SHORTCUT_ACTION
	shortcut.pressed = true
	_requests.clear()
	selector.call("_unhandled_input", shortcut)
	_check(_requests == [[MIRA, CombatOrders.ATTACK_DANGEROUS]], "atajo: pide la siguiente")

	_decision(MIRA, false, CombatOrders.REASON_NO_TARGETS)
	_check(status.text == tr("COMBAT_ORDER_NO_EFFECT_NO_TARGETS"), "pinta el aviso de sin efecto")

	button.pressed.emit()
	_requests.clear()
	_set_lock(vm, host, CombatOrders.LOCK_NOT_YOUR_TURN)
	selector.call("_unhandled_input", shortcut)
	_check(button.disabled and not list.visible and _requests.is_empty(), "turno ajeno: cierra la lista y el atajo no hace nada")
	_set_lock(vm, host, CombatOrders.LOCK_PLAYER_DOWN)
	_check(status.text == tr("COMBAT_ORDER_KEPT"), "protagonista caído: se dice en pantalla")
	vm.call("_on_combat_ended", "defeat")
	_check(not selector.visible, "fin de combate: oculto")

	EventBus.mira_order_requested.disconnect(_on_requested)
	selector.free()
	vm.free()
	_drop_host(host)


# ================================================================ D — API de la escena

func _test_d_scene_api() -> void:
	print("-- D: API de la escena de combate")
	var context := CombatAIContext.new()
	context.register(MIRA, &"companion")
	context.set_order(MIRA, CombatOrders.PROTECT)
	var in_phase: Array = [false]
	var scene: Node = (load(SCENE_SCRIPT) as GDScript).new()
	_check(scene.call("get_order_companion_id") == "", "sin companions: id vacío")
	scene.set("_ai_context", context)
	var ids: Array[String] = [MIRA]
	scene.set("companion_ids", ids)
	scene.set("order_phase_check", func() -> bool: return in_phase[0])
	_check(scene.call("get_order_companion_id") == MIRA, "get_order_companion_id")
	_check(scene.call("get_active_order", MIRA) == CombatOrders.PROTECT and scene.call("get_active_order", "nadie") == &"", "get_active_order")
	_check(scene.call("get_order_lock", MIRA) == CombatOrders.LOCK_NOT_YOUR_TURN, "fuera de la selección: bloqueado")
	in_phase[0] = true
	_check(scene.call("get_order_lock", MIRA) == CombatOrders.LOCK_NONE, "en la selección: libre")
	_check(scene.call("get_order_lock", "nadie") == CombatOrders.LOCK_NOT_YOUR_TURN, "quien no es companion: bloqueado")
	scene.free()


# ================================================================ E — contratos

func _code_of(path: String) -> String:
	var code: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		code += line.split("#")[0] + "\n"
	return code


func _test_e_contracts() -> void:
	print("-- E: contratos")
	var selector: String = _code_of(SELECTOR_PATH)
	var viewmodel: String = _code_of(VIEWMODEL_PATH)
	var core_in_view: RegEx = RegEx.create_from_string("\\b(EventBus|Combat|Characters|Resources|Party|GameLoop|Skills|Inventory)\\.|/root/")
	var core_in_vm: RegEx = RegEx.create_from_string("\\b(Combat|Characters|Resources|Party|GameLoop|Skills|Inventory)\\.|/root/")
	_check(not selector.strip_edges().is_empty() and core_in_view.search(selector) == null, "la View no accede a core")
	_check(not viewmodel.strip_edges().is_empty() and core_in_vm.search(viewmodel) == null, "el ViewModel solo usa EventBus y el grupo")
	_check(not viewmodel.contains("mira_order_changed.emit"), "la interfaz no da por hecho el cambio")
	_check(not selector.contains("Color(") and RegEx.create_from_string("font_size\",\\s*\\d").search(selector) == null, "sin colores ni tamaños sueltos")
	var private_access: RegEx = RegEx.create_from_string("[A-Za-z0-9_\\)\\]]\\._[A-Za-z]")
	_check(private_access.search(selector) == null and private_access.search(viewmodel) == null, "sin acceso a miembros privados")

	var scene: String = _code_of(SCENE_SCRIPT)
	_check(scene.contains("add_to_group(CombatOrders.HOST_GROUP)") and scene.contains("remove_from_group(CombatOrders.HOST_GROUP)"), "la escena entra y sale del grupo")
	var panel: String = _code_of(PANEL_PATH)
	_check(panel.contains("CombatOrderSelector.new()") and panel.contains("\"order\":"), "el panel crea el selector y atiende la razón order")

	var physical_t: bool = false
	if InputMap.has_action(CombatOrderSelector.SHORTCUT_ACTION):
		for event in InputMap.action_get_events(CombatOrderSelector.SHORTCUT_ACTION):
			var key := event as InputEventKey
			physical_t = physical_t or (key != null and key.physical_keycode == KEY_T)
	_check(physical_t, "combat_cycle_order en la tecla física T")

	var temporal: Array[String] = []
	for path in [SELECTOR_PATH, VIEWMODEL_PATH, PANEL_PATH, SCENE_SCRIPT, "res://ui/combat/combat_arena_viewmodel.gd"]:
		if FileAccess.get_file_as_string(path).contains("TEMPORAL IA-3"):
			temporal.append(String(path).get_file())
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-3 %s" % str(temporal))
