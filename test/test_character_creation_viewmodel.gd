extends Node

## test_character_creation_viewmodel.gd — Spike 26a
##
## Pruebas de CharacterCreationViewModel y del core mínimo que usa (AttributeResolver,
## AdventureStarter). Se ejecutan por test/ia26a_test.tscn (runner: .\test\run_ia_tests.ps1 -Solo ia26a)
## o por test_character_creation_viewmodel.tscn (F6). Resumen con el formato del runner.
##
## La tirada inicial NO la hace el ViewModel: la View llama a request_roll_attributes()
## justo tras open() (D8). Aquí lo hace _new_vm(roll := true) para simular a la View.
##
## Provoca a propósito 5 advertencias y 1 error en el Output/Depurador:
##   - ViewModel: "Reroll ya utilizado" (2, al intentar un segundo reroll)
##   - AttributeResolver: atributo ausente / derivado sin fórmula (2)
##   - ViewModel: derived_order con un id sin fórmula (1)
##   - AdventureStarter.read_adventure() de una aventura inexistente (1 error)
## Las pruebas de confirmación usan los autoloads reales (player_new, telmori) y limpian después.

const PROBE: String = "ia26a_probe"
const TMP_CONFIG: String = "user://ia26a_ui_config.json"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-26a TEST ===")

	_test_estado_inicial()
	_test_roll_llena_pools()
	_test_asignacion_completa()
	_test_desasignar_devuelve_valor_al_pool()
	_test_continuar_incompleto_falla()
	_test_nombre_vacio_falla()
	_test_nombre_valido_pasa_a_summary()
	_test_nombre_formato()
	_test_reroll_una_sola_vez()
	_test_roll_number_y_can_reroll()
	_test_back_to_assigning()
	_test_resolver_from_attributes()
	_test_resolver_consultas()
	_test_adventure_read()
	_test_derived_preview()
	_test_derived_config()
	_test_attribute_info()
	_test_summary_data()
	_test_derived_groups()
	await _test_confirmar_personaje()

	print("=== IA-26a: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _new_vm(roll: bool = true) -> CharacterCreationViewModel:
	var vm := CharacterCreationViewModel.new()
	add_child(vm)
	vm.open()
	if roll:
		vm.request_roll_attributes()  # lo que hace la View justo tras open() (D8)
	return vm


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  [PASS] %s" % description)
	else:
		_failed += 1
		print("  [FAIL] %s" % description)


func _fill_all_attributes(vm: CharacterCreationViewModel) -> void:
	for attr_id in CharacterCreationViewModel.PHYSICAL_ATTRIBUTES:
		if not vm.assigned_attributes.has(attr_id):
			vm.request_assign_value(vm.physical_pool[0], attr_id)
	for attr_id in CharacterCreationViewModel.RESILIENT_ATTRIBUTES:
		if not vm.assigned_attributes.has(attr_id):
			vm.request_assign_value(vm.resilient_pool[0], attr_id)


func _count_in(ids: Array[String], kit: Array) -> int:
	var count: int = 0
	for skill_id in ids:
		if skill_id in kit:
			count += 1
	return count


func _ids_of(preview: Array[Dictionary]) -> Array:
	var ids: Array = []
	for entry in preview:
		ids.append(entry["id"])
	return ids


func _entry(preview: Array[Dictionary], derived_id: String) -> Dictionary:
	for entry in preview:
		if entry["id"] == derived_id:
			return entry
	return {}


# ============================================
# ESTADO Y TIRADA (existentes, adaptados)
# ============================================

func _test_estado_inicial() -> void:
	print("-- Estado inicial (open() no tira solo) --")
	var vm := _new_vm(false)
	_assert(vm.state == CharacterCreationViewModel.CreationState.ROLLING, "Estado inicial es ROLLING")
	_assert(vm.physical_pool.is_empty(), "physical_pool vacío tras open()")
	_assert(vm.resilient_pool.is_empty(), "resilient_pool vacío tras open()")
	_assert(vm.assigned_attributes.is_empty(), "assigned_attributes vacío tras open()")
	_assert(vm.roll_number == 1, "roll_number = 1 tras open()")
	_assert(not vm.can_reroll(), "can_reroll() false en ROLLING")
	vm.queue_free()


func _test_roll_llena_pools() -> void:
	print("-- request_roll_attributes() --")
	var vm := _new_vm()
	_assert(vm.state == CharacterCreationViewModel.CreationState.ASSIGNING, "Estado pasa a ASSIGNING tras tirar")
	_assert(vm.physical_pool.size() == 3, "physical_pool tiene 3 valores (STR/DEX/CHA)")
	_assert(vm.resilient_pool.size() == 3, "resilient_pool tiene 3 valores (CON/INT/WIS)")

	var physical_ok := true
	for value in vm.physical_pool:
		if value < 3 or value > 18:
			physical_ok = false
	_assert(physical_ok, "Valores 3D6 en rango [3, 18]")

	var resilient_ok := true
	for value in vm.resilient_pool:
		if value < 8 or value > 18:
			resilient_ok = false
	_assert(resilient_ok, "Valores 2D6+6 en rango [8, 18] (suelo garantizado)")
	vm.queue_free()


func _test_asignacion_completa() -> void:
	print("-- Asignación completa de los 6 atributos --")
	var vm := _new_vm()
	_fill_all_attributes(vm)
	_assert(vm.is_fully_assigned(), "is_fully_assigned() true tras asignar los 6")
	_assert(vm.physical_pool.is_empty(), "physical_pool vacío tras asignar")
	_assert(vm.resilient_pool.is_empty(), "resilient_pool vacío tras asignar")
	_assert(vm.assigned_attributes.size() == 6, "assigned_attributes tiene 6 entradas")
	vm.queue_free()


func _test_desasignar_devuelve_valor_al_pool() -> void:
	print("-- request_unassign_attribute() --")
	var vm := _new_vm()
	var value: int = vm.physical_pool[0]
	vm.request_assign_value(value, "strength")
	_assert(vm.assigned_attributes.has("strength"), "strength asignado")
	vm.request_unassign_attribute("strength")
	_assert(not vm.assigned_attributes.has("strength"), "strength desasignado")
	_assert(vm.physical_pool.has(value), "Valor vuelve al pool tras desasignar")
	vm.queue_free()


func _test_continuar_incompleto_falla() -> void:
	print("-- request_continue_to_naming() con asignación incompleta --")
	var vm := _new_vm()
	vm.request_assign_value(vm.physical_pool[0], "strength")  # solo 1 de 6
	var reasons: Array[String] = []
	vm.changed.connect(func(reason): reasons.append(reason))
	vm.request_continue_to_naming()
	_assert("error_incomplete_assignment" in reasons, "Emite error_incomplete_assignment")
	_assert(vm.state == CharacterCreationViewModel.CreationState.ASSIGNING, "Estado se mantiene en ASSIGNING")
	vm.queue_free()


func _test_nombre_vacio_falla() -> void:
	print("-- request_continue_to_summary() con nombre vacío --")
	var vm := _new_vm()
	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	vm.set_character_name("   ")
	var reasons: Array[String] = []
	vm.changed.connect(func(reason): reasons.append(reason))
	vm.request_continue_to_summary()
	_assert("error_empty_name" in reasons, "Emite error_empty_name con nombre en blanco")
	_assert(vm.state == CharacterCreationViewModel.CreationState.NAMING, "Estado se mantiene en NAMING")
	vm.queue_free()


func _test_nombre_valido_pasa_a_summary() -> void:
	print("-- request_continue_to_summary() con nombre válido --")
	var vm := _new_vm()
	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	vm.set_character_name("Aldric")
	vm.request_continue_to_summary()
	_assert(vm.state == CharacterCreationViewModel.CreationState.SUMMARY, "Estado pasa a SUMMARY")
	_assert(vm.character_name == "Aldric", "character_name guardado correctamente")
	vm.queue_free()


# NUEVO 26c — formato del nombre: letras latinas y un solo espacio entre palabras
func _test_nombre_formato() -> void:
	print("-- formato del nombre --")
	var vm := _new_vm()
	for valid_name: String in ["Aldric", "María José", "Íñigo", "Aitor Etxeberria", "Çelik Ünal", "Ñ", "i i"]:
		_assert(vm.is_valid_character_name(valid_name), "válido: '%s'" % valid_name)
	for invalid_name: String in ["i       i", "Ana  Ruiz", "Ana-Ruiz", "Ana2", "D'Arc", "Ana_", "Ana!", "李雷", "Ана", "Ana\tRuiz", "Ana\u00a0Ruiz"]:
		_assert(not vm.is_valid_character_name(invalid_name), "no válido: '%s'" % invalid_name.replace("\t", "<tab>"))
	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	var reasons: Array[String] = []
	vm.changed.connect(func(reason): reasons.append(reason))
	vm.set_character_name("  i       i  ")
	vm.request_continue_to_summary()
	_assert("error_invalid_name" in reasons and vm.state == CharacterCreationViewModel.CreationState.NAMING, "«i       i» → error_invalid_name y sigue en NAMING")
	reasons.clear()
	vm.set_character_name("Ana-2")
	vm.request_continue_to_summary()
	_assert("error_invalid_name" in reasons, "«Ana-2» → error_invalid_name")
	reasons.clear()
	vm.set_character_name("a".repeat(21))
	vm.request_continue_to_summary()
	_assert("error_name_too_long" in reasons and not "error_invalid_name" in reasons, "21 letras → error_name_too_long (no el de formato)")
	vm.set_character_name("  María José  ")
	vm.request_continue_to_summary()
	_assert(vm.state == CharacterCreationViewModel.CreationState.SUMMARY and vm.character_name == "María José", "«  María José  » pasa y se guarda recortado")
	vm.queue_free()


func _test_reroll_una_sola_vez() -> void:
	print("-- request_reroll() límite de 1 uso --")
	var vm := _new_vm()
	vm.request_reroll()
	_assert(vm.reroll_used, "reroll_used pasa a true tras el primer reroll")
	_assert(vm.assigned_attributes.is_empty(), "assigned_attributes se limpia tras reroll")
	var pool_tras_primer_reroll: Array[int] = vm.physical_pool.duplicate()
	vm.request_reroll()
	_assert(vm.physical_pool == pool_tras_primer_reroll, "Segundo reroll no tiene efecto (ya usado)")
	vm.queue_free()


# ============================================
# NUEVO 26a — roll_number, can_reroll, volver a asignación
# ============================================

func _test_roll_number_y_can_reroll() -> void:
	print("-- roll_number y can_reroll() --")
	var vm := _new_vm()
	_assert(vm.roll_number == 1, "roll_number = 1 tras la primera tirada")
	_assert(vm.can_reroll(), "can_reroll() true en ASSIGNING sin reroll usado")
	vm.request_reroll()
	_assert(vm.roll_number == 2, "roll_number = 2 tras repetir")
	_assert(not vm.can_reroll(), "can_reroll() false con el reroll usado")
	vm.request_reroll()
	_assert(vm.roll_number == 2, "roll_number sigue en 2 (no hay tercera tirada)")

	var vm2 := _new_vm()
	_fill_all_attributes(vm2)
	vm2.request_continue_to_naming()
	_assert(not vm2.can_reroll(), "can_reroll() false en NAMING")
	vm2.open()
	_assert(vm2.roll_number == 1 and not vm2.reroll_used, "open() reinicia roll_number y reroll_used")
	vm.queue_free()
	vm2.queue_free()


func _test_back_to_assigning() -> void:
	print("-- request_back_to_assigning() --")
	var vm := _new_vm()
	vm.request_reroll()  # reroll_used = true: debe conservarse
	vm.request_assign_value(vm.physical_pool[0], "strength")
	var strength: int = vm.assigned_attributes["strength"]
	vm.request_assign_value(vm.resilient_pool[0], "constitution")
	_assert(not vm.can_reroll(), "reroll ya usado antes de continuar")

	var reasons: Array[String] = []
	vm.changed.connect(func(reason): reasons.append(reason))
	vm.request_back_to_assigning()
	_assert(vm.state == CharacterCreationViewModel.CreationState.ASSIGNING and reasons.is_empty(),
		"desde ASSIGNING no hace nada ni emite")

	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	vm.set_character_name("Aldric")
	var pools_before: Array = [vm.physical_pool.duplicate(), vm.resilient_pool.duplicate()]
	var assigned_before: Dictionary = vm.assigned_attributes.duplicate()
	reasons.clear()
	vm.request_back_to_assigning()
	_assert(vm.state == CharacterCreationViewModel.CreationState.ASSIGNING, "NAMING → ASSIGNING")
	_assert(reasons == ["assigning"], "emite changed('assigning') una vez")
	_assert(vm.assigned_attributes == assigned_before and vm.assigned_attributes["strength"] == strength,
		"conserva assigned_attributes")
	_assert(vm.physical_pool == pools_before[0] and vm.resilient_pool == pools_before[1], "conserva los pools")
	_assert(vm.reroll_used and vm.roll_number == 2, "conserva reroll_used y roll_number")
	_assert(vm.character_name == "Aldric", "conserva el nombre")
	_assert(not vm.can_reroll(), "can_reroll() sigue false")

	vm.request_unassign_attribute("strength")
	_assert(not vm.assigned_attributes.has("strength"), "se puede liberar tras volver")
	vm.request_assign_value(strength, "strength")
	vm.request_continue_to_naming()
	_assert(vm.state == CharacterCreationViewModel.CreationState.NAMING, "se puede volver a continuar a nombre")

	vm.request_continue_to_summary()
	reasons.clear()
	vm.request_back_to_assigning()
	_assert(vm.state == CharacterCreationViewModel.CreationState.SUMMARY and reasons.is_empty(),
		"desde SUMMARY no hace nada (D10: solo vuelve a nombre)")
	vm.queue_free()


# ============================================
# NUEVO 26a — AttributeResolver
# ============================================

func _test_resolver_from_attributes() -> void:
	print("-- AttributeResolver.resolve_from_attributes() vs resolve() --")
	var attrs: Dictionary = {
		"strength": 14.0, "dexterity": 9.0, "constitution": 12.0,
		"intelligence": 11.0, "wisdom": 15.0, "charisma": 7.0,
	}
	if Characters.has_entity(PROBE):
		EntityLifecycle.unregister_everywhere(PROBE)
	Characters.register_entity(PROBE, "player_new")
	Resources.register_entity(PROBE)  # debe preceder a set_base_attribute (ModifierApplicator)
	for attr_id in attrs.keys():
		Characters.set_base_attribute(PROBE, attr_id, attrs[attr_id])

	var ids: Array[String] = AttributeResolver.list_derived_ids()
	var all_equal := true
	for derived_id in ids:
		var from_dict: float = AttributeResolver.resolve_from_attributes(attrs, derived_id)
		var from_entity: float = AttributeResolver.resolve(PROBE, derived_id)
		if not is_equal_approx(from_dict, from_entity):
			all_equal = false
			print("    discrepancia en %s: %f vs %f" % [derived_id, from_dict, from_entity])
	_assert(not ids.is_empty() and all_equal, "coincide con resolve() para los %d derivados (sin modificadores)" % ids.size())
	# Valores concretos con las fórmulas actuales del JSON (health_max = con×5; base_damage = 5 + str×0,8 + dex×0,2)
	_assert(is_equal_approx(AttributeResolver.resolve_from_attributes(attrs, "health_max"), 60.0), "health_max = 60")
	_assert(is_equal_approx(AttributeResolver.resolve_from_attributes(attrs, "base_damage"), 18.0), "base_damage = 18 (constante entera + términos)")
	_assert(is_equal_approx(AttributeResolver.resolve_from_attributes(attrs, "armor_rating"), 0.0), "armor_rating (sin términos) = 0")
	# Acepta enteros (como assigned_attributes del ViewModel)
	var int_attrs: Dictionary = {"constitution": 12}
	_assert(is_equal_approx(AttributeResolver.resolve_from_attributes(int_attrs, "health_max"), 60.0), "acepta valores int")
	EntityLifecycle.unregister_everywhere(PROBE)

	print("   (advertencias provocadas: 2)")
	_assert(AttributeResolver.resolve_from_attributes({}, "melee_damage") == 0.0, "atributo ausente cuenta 0.0")
	_assert(AttributeResolver.resolve_from_attributes(attrs, "no_existe") == 0.0, "derivado desconocido → 0.0")


func _test_resolver_consultas() -> void:
	print("-- list_derived_ids() y get_formula_attributes() --")
	var ids: Array[String] = AttributeResolver.list_derived_ids()
	for expected in ["health_max", "stamina_max", "melee_damage", "base_damage", "ranged_damage", "initiative", "armor_rating", "armor_class"]:
		_assert(expected in ids, "list_derived_ids() incluye %s" % expected)
	_assert(not ids.has("_comment") and not ids.has("_version"), "no incluye metadatos '_'")
	_assert(AttributeResolver.get_formula_attributes("health_max") == ["constitution"], "health_max → [constitution]")
	_assert(AttributeResolver.get_formula_attributes("stamina_max") == ["constitution", "strength"], "stamina_max → [constitution, strength] (orden de la fórmula)")
	_assert(AttributeResolver.get_formula_attributes("armor_rating").is_empty(), "armor_rating sin términos → []")
	_assert(AttributeResolver.get_formula_attributes("no_existe").is_empty(), "derivado desconocido → []")


# ============================================
# NUEVO 26a — AdventureStarter.read_adventure
# ============================================

func _test_adventure_read() -> void:
	print("-- AdventureStarter.read_adventure() --")
	var data: Dictionary = AdventureStarter.read_adventure(CharacterCreationViewModel.DEFAULT_ADVENTURE_ID)
	_assert(not data.is_empty() and int(data.get("schema_version", 0)) == AdventureStarter.SUPPORTED_SCHEMA, "lee la aventura por defecto")
	var gear: Dictionary = data.get("starting_gear", {})
	var player_gear: Array = gear.get("player", [])
	_assert(player_gear.size() == 5, "starting_gear.player tiene 5 piezas")
	var companions: Array = data.get("companions", [])
	_assert("companion_mira" in companions, "companions incluye companion_mira")
	print("   (error provocado: 1)")
	_assert(AdventureStarter.read_adventure("ia26a_no_existe").is_empty(), "aventura inexistente → {}")


# ============================================
# NUEVO 26a — get_derived_preview
# ============================================

func _test_derived_preview() -> void:
	print("-- get_derived_preview() --")
	var vm := _new_vm()
	var preview: Array[Dictionary] = vm.get_derived_preview()
	_assert(_ids_of(preview) == ["health_max", "stamina_max", "melee_damage", "base_damage", "ranged_damage", "initiative"],
		"orden de derived_order y sin ocultos (armor_*)")
	var all_pending := true
	for entry in preview:
		if not entry["pending"] or entry["missing"].is_empty():
			all_pending = false
	_assert(all_pending, "sin asignar: todos pendientes con missing no vacío")
	_assert(_entry(preview, "initiative")["missing"] == ["dexterity", "wisdom"], "initiative falta [dexterity, wisdom]")

	vm.request_assign_value(vm.physical_pool[0], "strength")
	var strength: int = vm.assigned_attributes["strength"]
	preview = vm.get_derived_preview()
	var melee: Dictionary = _entry(preview, "melee_damage")
	_assert(not melee["pending"] and melee["missing"].is_empty(), "melee_damage (solo strength) deja de estar pendiente")
	_assert(is_equal_approx(melee["value"], strength * 0.5), "melee_damage = strength × 0,5")
	var health: Dictionary = _entry(preview, "health_max")
	_assert(health["pending"] and health["missing"] == ["constitution"] and health["value"] == 0.0,
		"health_max pendiente: falta [constitution], value 0.0")
	_assert(_entry(preview, "stamina_max")["missing"] == ["constitution"], "stamina_max falta solo [constitution]")

	vm.request_assign_value(vm.resilient_pool[0], "constitution")
	var constitution: int = vm.assigned_attributes["constitution"]
	health = _entry(vm.get_derived_preview(), "health_max")
	_assert(not health["pending"] and is_equal_approx(health["value"], constitution * 5.0), "health_max = constitution × 5 al asignarla")

	vm.request_unassign_attribute("constitution")
	_assert(_entry(vm.get_derived_preview(), "health_max")["pending"], "al liberar vuelve a pendiente")

	vm.request_assign_value(vm.resilient_pool[0], "constitution")
	vm.request_assign_value(vm.physical_pool[0], "dexterity")
	vm.request_assign_value(vm.resilient_pool[0], "wisdom")
	preview = vm.get_derived_preview()
	var none_pending := true
	for entry in preview:
		if entry["pending"]:
			none_pending = false
	_assert(none_pending, "con strength, dexterity, constitution y wisdom ningún derivado queda pendiente")
	var expected: float = AttributeResolver.resolve_from_attributes(vm.assigned_attributes, "initiative")
	_assert(is_equal_approx(_entry(preview, "initiative")["value"], expected), "valor = resolve_from_attributes()")
	vm.queue_free()


func _test_derived_config() -> void:
	print("-- data/ui/character_creation.json (orden y ocultos) --")
	var f := FileAccess.open(TMP_CONFIG, FileAccess.WRITE)
	f.store_string('{"schema_version":1,"derived_order":["initiative","ghost_derived","health_max"],"hidden_derived":["stamina_max","armor_rating","armor_class"]}')
	f.close()
	var vm := CharacterCreationViewModel.new()
	vm.ui_config_path = TMP_CONFIG
	add_child(vm)
	vm.open()
	vm.request_roll_attributes()
	print("   (advertencia provocada: 1)")
	_assert(_ids_of(vm.get_derived_preview()) == ["initiative", "health_max", "base_damage", "melee_damage", "ranged_damage"],
		"primero derived_order, el resto al final, sin ocultos ni ids sin fórmula")
	_assert(vm.get_attribute_info("constitution")["derived_ids"] == ["health_max"], "get_attribute_info respeta los ocultos")
	vm.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_CONFIG))


# ============================================
# NUEVO 26a — get_attribute_info
# ============================================

func _test_attribute_info() -> void:
	print("-- get_attribute_info() --")
	var vm := _new_vm(false)
	# Con los datos actuales: fórmulas de derived_attributes.json y attribute_weights del kit de player_new.
	var info: Dictionary = vm.get_attribute_info("strength")
	_assert(info["derived_ids"] == ["stamina_max", "melee_damage", "base_damage", "ranged_damage"], "strength → stamina, melee, base, ranged")
	_assert(info["skill_ids"] == ["skill.attack.light", "skill.attack.heavy", "skill.attack.power_strike"], "strength → ataques ligero, pesado y golpe de poder")
	info = vm.get_attribute_info("constitution")
	_assert(info["derived_ids"] == ["health_max", "stamina_max"] and info["skill_ids"].is_empty(), "constitution → health, stamina; sin skills")
	info = vm.get_attribute_info("dexterity")
	_assert(info["derived_ids"] == ["base_damage", "ranged_damage", "initiative"], "dexterity → derivados visibles (sin armor_class oculto)")
	_assert("skill.exploration.stealth" in info["skill_ids"], "dexterity → sigilo")
	info = vm.get_attribute_info("intelligence")
	_assert(info["derived_ids"].is_empty(), "intelligence: sin derivados")
	_assert(info["skill_ids"] == ["skill.exploration.perception", "skill.exploration.track", "skill.exploration.search"],
		"intelligence: SÍ tiene skills (percepción, rastrear, buscar); no es «sin efecto»")
	info = vm.get_attribute_info("charisma")
	_assert(info["derived_ids"].is_empty() and info["skill_ids"].is_empty(), "charisma: sin efecto mecánico (ambas listas vacías)")
	info = vm.get_attribute_info("wisdom")
	_assert(info["derived_ids"] == ["initiative"] and info["skill_ids"].size() == 3, "wisdom → initiative y 3 skills")

	var no_dodge := true
	for attr_id in CharacterCreationViewModel.ALL_ATTRIBUTES:
		if "skill.combat.dodge" in vm.get_attribute_info(attr_id)["skill_ids"]:
			no_dodge = false
	_assert(no_dodge, "dodge (sin attribute_weights) no aparece en ningún atributo")

	# NUEVO 26d — skill_name_keys de get_attribute_info() (la View hace tr(name_key); las claves de
	# skills.csv no siguen una regla única respecto al id). Antes solo lo cubría get_summary_data().
	var keys_ok: bool = true
	var keys_translate: bool = true
	var total_skill_refs: int = 0
	for attr_id: String in CharacterCreationViewModel.ALL_ATTRIBUTES:
		var attr_info: Dictionary = vm.get_attribute_info(attr_id)
		var attr_skill_ids: Array = attr_info["skill_ids"]
		var attr_name_keys: Dictionary = attr_info["skill_name_keys"]
		if attr_name_keys.size() != attr_skill_ids.size():
			keys_ok = false
		for skill_id: String in attr_skill_ids:
			total_skill_refs += 1
			var skill_key: String = str(attr_name_keys.get(skill_id, ""))
			if skill_key == "" or Skills.get_skill_definition(skill_id).name_key != skill_key:
				keys_ok = false
			elif tr(skill_key) == skill_key:
				keys_translate = false
	_assert(keys_ok and total_skill_refs > 0, "skill_name_keys: una clave = SkillDefinition.name_key por cada skill de cada atributo")
	_assert(keys_translate, "skill_name_keys: todas las claves tienen traducción (ninguna sale cruda)")
	var charisma_info: Dictionary = vm.get_attribute_info("charisma")
	_assert(charisma_info["skill_name_keys"].is_empty(), "charisma: skill_name_keys vacío")
	vm.queue_free()


# ============================================
# NUEVO 26a — get_summary_data
# ============================================

func _test_summary_data() -> void:
	print("-- get_summary_data() --")
	var vm := _new_vm()
	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	vm.set_character_name("Aldric")
	vm.request_continue_to_summary()
	var data: Dictionary = vm.get_summary_data()
	var definition: CharacterDefinition = Characters.get_definition(CharacterCreationViewModel.PLAYER_DEFINITION_ID)
	_assert(data["name"] == "Aldric", "name")
	_assert(data["attributes"].size() == 6 and data["attributes"] == vm.assigned_attributes, "attributes (6)")
	_assert(_ids_of(data["derived"]) == _ids_of(vm.get_derived_preview()), "derived igual que get_derived_preview()")
	_assert(data["skill_ids"] == definition.skills and data["skill_ids"].size() == 8, "skill_ids = kit de la definición (8)")
	var adventure: Dictionary = AdventureStarter.read_adventure(CharacterCreationViewModel.DEFAULT_ADVENTURE_ID)
	var gear: Dictionary = adventure["starting_gear"]
	_assert(data["gear_item_ids"] == gear["player"] and data["gear_item_ids"].size() == 5, "gear_item_ids = starting_gear.player (5)")
	_assert(is_equal_approx(data["gold"], CharacterCreationViewModel.STARTING_GOLD) and is_equal_approx(data["gold"], 50.0), "gold = 50")

	# NUEVO 26c — claves de nombre para el resumen (la View hace tr(); aquí solo se comprueban las claves)
	var skill_keys_ok: bool = data["skill_name_keys"].size() == 8
	for skill_id: String in data["skill_ids"]:
		var skill_key: String = str(data["skill_name_keys"].get(skill_id, ""))
		if skill_key == "" or Skills.get_skill_definition(skill_id).name_key != skill_key:
			skill_keys_ok = false
	_assert(skill_keys_ok, "skill_name_keys: 8 claves = SkillDefinition.name_key de cada skill del kit")
	var gear_keys_ok: bool = data["gear_name_keys"].size() == 5
	for item_id: String in data["gear_item_ids"]:
		var item_key: String = str(data["gear_name_keys"].get(item_id, ""))
		if item_key == "" or Items.get_item(item_id).name_key != item_key:
			gear_keys_ok = false
	_assert(gear_keys_ok, "gear_name_keys: 5 claves = ItemDefinition.name_key de cada pieza del equipo inicial")
	_assert(data["gear_name_keys"].get("iron_helmet", "") == "ITEM_IRON_HELMET_NAME" and data["gear_name_keys"].get("iron_sword", "") == "ITEM_IRON_SWORD_NAME", "gear_name_keys: yelmo y espada de hierro con sus claves reales")

	var skill_count: int = definition.skills.size()
	data["skill_ids"].append("skill.ia26a.fake")
	data["attributes"]["strength"] = 99
	_assert(definition.skills.size() == skill_count, "modificar skill_ids devuelto no toca la definición compartida")
	_assert(vm.assigned_attributes["strength"] != 99, "attributes devuelto es una copia")
	vm.queue_free()


# ============================================
# Confirmación (usa autoloads reales; limpia después)
# ============================================

func _test_confirmar_personaje() -> void:
	print("-- request_confirm_character() [autoloads reales] --")
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	var state_was_connected: bool = EventBus.game_state_changed.is_connected(on_state)
	if state_was_connected:
		EventBus.game_state_changed.disconnect(on_state)  # sin cargar escenas de exploración
	if Characters.has_entity("player"):
		EntityLifecycle.unregister_everywhere("player")

	var vm := _new_vm()
	_fill_all_attributes(vm)
	vm.request_continue_to_naming()
	vm.set_character_name("TestHero")
	vm.request_continue_to_summary()
	vm.request_confirm_character()
	await get_tree().create_timer(0.2).timeout

	_assert(Characters.has_entity("player"), "Entidad 'player' registrada en CharacterSystem")
	var health: float = Resources.get_resource_amount("player", "health")
	var health_max: float = Resources.get_resource_state("player", "health").max_effective
	_assert(is_equal_approx(health, health_max), "health curada a su máximo")
	var stamina: float = Resources.get_resource_amount("player", "stamina")
	var stamina_max: float = Resources.get_resource_state("player", "stamina").max_effective
	_assert(is_equal_approx(stamina, stamina_max), "stamina curada a su máximo")
	_assert(is_equal_approx(Resources.get_resource_amount("player", "gold"), 50.0), "Oro inicial = 50")

	var definition: CharacterDefinition = Characters.get_definition(CharacterCreationViewModel.PLAYER_DEFINITION_ID)
	var kit_ok := true
	for skill_id in definition.skills:
		if not Skills.has_skill("player", skill_id):
			kit_ok = false
	_assert(definition.skills.size() == 8 and kit_ok, "Las 8 skills del kit de la definición están registradas")
	# Spike 27b: fuera del kit solo puede haber las habilidades generales materializadas
	# (las del JSON de áreas con materialize=true), y deben estar todas.
	var generals: Array[String] = SkillMaterializer.get_general_skill_ids()
	var extra: int = 0
	var generals_ok := true
	for skill_id in Skills.list_skills():
		if not skill_id in definition.skills and Skills.has_skill("player", skill_id):
			extra += 1
			if not skill_id in generals:
				generals_ok = false
	for skill_id in generals:
		if not skill_id in definition.skills and not Skills.has_skill("player", skill_id):
			generals_ok = false
	_assert(generals_ok, "Fuera del kit solo están registradas las generales del JSON de áreas (y todas)")
	_assert(extra == generals.size() - _count_in(generals, definition.skills), "Nº de skills fuera del kit = generales no incluidas en el kit")

	var adventure: Dictionary = AdventureStarter.read_adventure(CharacterCreationViewModel.DEFAULT_ADVENTURE_ID)
	var gear: Dictionary = adventure["starting_gear"]
	var gear_ok := true
	for item_id in gear["player"]:
		if not Inventory.has_item("player", item_id):
			gear_ok = false
	_assert(gear_ok, "El equipo inicial de la aventura está en el inventario (apply() sin cambios)")

	# Limpieza
	vm.queue_free()
	Party.leave_party("companion_mira")
	for entity_id in ["player", "companion_mira"]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)


func _test_derived_groups() -> void:
	print("-- get_derived_groups() (26c) --")
	var vm := _new_vm()
	_fill_all_attributes(vm)
	var groups: Array[Dictionary] = vm.get_derived_groups()
	_assert(groups.size() == 2, "dos grupos: supervivencia y combate")
	_assert(groups[0]["id"] == "survival" and _ids_of(groups[0]["derived"]) == ["health_max", "stamina_max"], "supervivencia = vida y estamina máximas")
	_assert(groups[1]["id"] == "combat" and _ids_of(groups[1]["derived"]) == ["melee_damage", "base_damage", "ranged_damage", "initiative"], "combate = 4 derivados en orden del JSON")
	var flat: Array = []
	for group: Dictionary in groups:
		flat.append_array(_ids_of(group["derived"]))
	_assert(flat == _ids_of(vm.get_derived_preview()), "los grupos contienen exactamente los derivados visibles, sin duplicados")
	vm.request_continue_to_naming()
	vm.set_character_name("Aldric")
	vm.request_continue_to_summary()
	_assert(vm.get_summary_data()["derived_groups"].size() == 2, "get_summary_data() incluye derived_groups")
