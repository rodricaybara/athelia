extends Node

## Spike 30c — pantallas de creación por profesiones.
## Ejecutar: godot --headless --path . res://test/test_spike30c_pantallas.tscn
##
## ViewModel: orden de pasos, avance y retroceso, saneado de lo que depende de un cambio,
## cifras de las opciones frente a la calculadora, vista previa y resumen.
## Pantalla: las cuatro etapas de la cabecera, el paso de elecciones a 1152×648 y 1680×1050,
## teclado (Enter sobre una tarjeta) y textos es/en.

const CreationDriver = preload("res://test/tools/creation_driver.gd")
const STATE = CharacterCreationViewModel.CreationState
const SCREEN_SCENE: String = "res://ui/character_creation/character_creation_screen.tscn"

const UI_KEYS: Array[String] = [
	"CC_STAGE_HISTORY", "CC_STAGE_3", "CC_STEPS_TITLE", "CC_STEP_ORIGIN", "CC_STEP_PROFESSION",
	"CC_STEP_TECHNIQUES", "CC_PROMPT_ORIGIN", "CC_PROMPT_CHILDHOOD", "CC_PROMPT_APPRENTICESHIP",
	"CC_PROMPT_INITIATION", "CC_PROMPT_PROFESSION", "CC_PROMPT_TECHNIQUES", "CC_TECH_COUNT",
	"CC_TECH_NOTE", "CC_SHEET_TITLE", "CC_SHEET_SUBTITLE", "CC_SHEET_PREVIEW", "CC_PERCENT",
	"CC_CHOICE_MORE", "CC_CHOICE_WEALTH", "CC_BTN_NEXT", "CC_BTN_TO_SUMMARY",
	"CC_ERROR_STEP_INCOMPLETE", "CC_ERROR_TECHNIQUES_FULL", "CC_SUMMARY_HISTORY_TITLE",
	"CC_SUMMARY_SKILL_VALUES_TITLE",
]

var _passed: int = 0
var _failed: int = 0
var _culture: CultureDefinition = null
var _catalog: Dictionary = {}


func _ready() -> void:
	print("\n=== Spike 30c: pantallas de creación ===")
	await get_tree().process_frame
	_culture = CultureDefinition.load_culture("barbarian")
	_catalog = CreationCatalog.build()
	_test_flow_and_order()
	_test_cannot_skip()
	_test_back_keeps_choices()
	_test_only_dependents_change()
	_test_techniques()
	_test_chips_and_preview()
	_test_origin_and_weapon_info()
	_test_revisiting()
	_test_summary()
	_test_initial_value_text()
	_test_provisional_retired()
	_test_texts()
	await _test_screen(Vector2i(1152, 648))
	await _test_screen(Vector2i(1680, 1050))
	print("\n=== Spike 30c: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ ViewModel

func _new_vm(value: int = 10) -> CharacterCreationViewModel:
	var vm: CharacterCreationViewModel = CharacterCreationViewModel.new()
	add_child(vm)
	vm.open()
	vm.request_roll_attributes()
	vm.physical_pool = [value, value, value]
	vm.resilient_pool = [value, value, value]
	for attr_id: String in CharacterCreationViewModel.PHYSICAL_ATTRIBUTES:
		vm.request_assign_value(value, attr_id)
	for attr_id: String in CharacterCreationViewModel.RESILIENT_ATTRIBUTES:
		vm.request_assign_value(value, attr_id)
	vm.request_continue_to_naming()
	vm.set_character_name("Aldric")
	return vm


func _record(vm: CharacterCreationViewModel) -> Array[String]:
	var reasons: Array[String] = []
	vm.changed.connect(func(reason: String) -> void: reasons.append(reason))
	return reasons


func _test_flow_and_order() -> void:
	print("\n-- Flujo y orden")
	var vm: CharacterCreationViewModel = _new_vm()
	_check(vm.state == STATE.NAMING, "tras los atributos viene el nombre")
	vm.request_continue_to_choices()
	_check(vm.state == STATE.CHOOSING and vm.current_step == "origin", "después del nombre, las elecciones por el origen")
	_check(vm.get_step_ids() == ["origin", "childhood", "apprenticeship", "initiation", "profession", "techniques"],
			"pasos: origen, 3 etapas de la vida, profesión y armas, técnicas")
	CreationDriver.complete(vm, "hunter")
	_check(vm.state == STATE.SUMMARY, "completas las elecciones se llega al resumen")
	_check(vm.get_selection_errors().is_empty(), "la selección es un personaje completo")
	vm.request_back_to_choosing()
	_check(vm.state == STATE.CHOOSING and vm.current_step == "techniques", "desde el resumen se vuelve a la última elección")
	vm.queue_free()


func _test_cannot_skip() -> void:
	print("\n-- No se saltan pasos")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	var reasons: Array[String] = _record(vm)
	vm.request_next_step()
	_check("error_step_incomplete" in reasons and vm.current_step == "origin", "sin origen no se avanza")
	vm.request_select_step("profession")
	_check(vm.current_step == "origin", "no se salta a un paso posterior sin completar los anteriores")
	_check(not vm.get_choice_view()["can_next"], "can_next es falso con el paso vacío")
	vm.request_select_origin("subsistence")
	_check(vm.get_choice_view()["can_next"], "can_next con el origen elegido")
	vm.request_select_origin("no_existe")
	_check(vm.get_selection()["origin_id"] == "subsistence", "un origen desconocido se rechaza")
	vm.request_next_step()
	vm.request_select_experience("childhood", "init_shield")
	_check(not vm.get_selection().has("childhood_id"), "una experiencia de otra etapa se rechaza")
	vm.request_select_step("origin")
	_check(vm.current_step == "origin", "se puede volver a un paso hecho")
	vm.queue_free()


func _test_back_keeps_choices() -> void:
	print("\n-- Volver atrás conserva lo elegido")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	CreationDriver.complete(vm, "hunter")
	var before: Dictionary = vm.get_selection()
	vm.request_back_to_choosing()
	while vm.state == STATE.CHOOSING and vm.current_step != "origin":
		vm.request_previous_step()
	_check(vm.get_selection() == before, "recorrer los pasos hacia atrás no cambia la selección")
	vm.request_previous_step()
	_check(vm.state == STATE.NAMING and vm.character_name == "Aldric", "desde el origen se vuelve al nombre, que se conserva")
	vm.request_back_to_assigning()
	_check(vm.state == STATE.ASSIGNING and vm.is_fully_assigned(), "y de ahí a los atributos, que se conservan")
	vm.request_continue_to_naming()
	vm.request_continue_to_choices()
	_check(vm.get_selection() == before, "al volver a entrar en las elecciones siguen todas")
	vm.queue_free()


func _test_only_dependents_change() -> void:
	print("\n-- Un cambio solo invalida lo que depende de él")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	CreationDriver.complete(vm, "hunter")
	vm.request_back_to_choosing()
	var before: Dictionary = vm.get_selection()
	vm.request_select_origin("crafts_trade")
	var after: Dictionary = vm.get_selection()
	_check(not after.has("apprenticeship_id"), "otro origen descarta el aprendizaje")
	_check(after.get("childhood_id") == before["childhood_id"] and after.get("initiation_id") == before["initiation_id"]
			and after.get("profession_id") == "hunter", "pero conserva niñez, iniciación y profesión")
	vm.request_select_origin("subsistence")
	_check(not vm.get_selection().has("apprenticeship_id"), "volver al origen anterior no recupera el aprendizaje")

	vm.request_select_profession("hunter")
	var choices: Dictionary = vm.get_selection().get("choices", {})
	vm.request_select_profession("warrior")
	_check(not vm.get_selection().has("choices"), "otra profesión descarta las armas elegidas")
	vm.request_select_profession("hunter")
	_check(not vm.get_selection().has("choices") and choices.has("ranged"), "y no las recupera al volver")
	vm.request_select_weapon_choice("ranged", "throw")
	vm.request_select_weapon_choice("ranged", "no_existe")
	_check(vm.get_selection()["choices"] == {"ranged": "throw"}, "una opción de arma desconocida se rechaza")
	vm.queue_free()


func _test_techniques() -> void:
	print("\n-- Técnicas")
	var vm: CharacterCreationViewModel = _new_vm(18)
	vm.request_continue_to_choices()
	CreationDriver.complete(vm, "hunter")
	vm.request_back_to_choosing()
	var view: Dictionary = vm.get_choice_view()["techniques"]
	_check(int(view["count"]) == 2 and int(view["chosen"]) == 2, "el Cazador elige 2 y las tiene")
	var reasons: Array[String] = _record(vm)
	var extra: String = ""
	for option: Dictionary in view["options"]:
		if not option["selected"]:
			extra = option["id"]
			break
	vm.request_toggle_technique(extra)
	_check("error_techniques_full" in reasons and vm.get_selection()["techniques"].size() == 2, "no se pasa del número permitido")
	var first: String = vm.get_selection()["techniques"][0]
	vm.request_toggle_technique(first)
	_check(vm.get_selection()["techniques"].size() == 1 and not vm.is_step_done("techniques"), "quitar una deja el paso incompleto")
	vm.request_toggle_technique(extra)
	_check(vm.is_step_done("techniques"), "y se puede elegir otra")
	vm.request_toggle_technique("skill.attack.no_existe")
	_check(vm.get_selection()["techniques"].size() == 2, "una técnica que no se ofrece se rechaza")

	# Cambiar de arma retira las técnicas que dejan de estar disponibles, sin dejar nada inválido.
	for choice_option: String in ["projectile", "throw"]:
		vm.request_select_weapon_choice("ranged", choice_option)
		var offered: Array = _technique_ids(vm)
		var valid: bool = true
		for skill_id: Variant in vm.get_selection().get("techniques", []):
			valid = valid and skill_id in offered
		_check(valid and vm.get_selection().get("techniques", []).size() <= 2, "con %s todas las técnicas elegidas se siguen ofreciendo" % choice_option)
	vm.queue_free()


func _technique_ids(vm: CharacterCreationViewModel) -> Array:
	var calculation: Dictionary = CreationCalculator.calculate(_culture, _catalog, vm.assigned_attributes, vm.get_selection())
	return (calculation["technique_options"] as Array).map(func(option: Dictionary) -> String: return option["skill_id"])


func _test_chips_and_preview() -> void:
	print("\n-- Cifras de las opciones y vista previa")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	vm.request_select_origin("subsistence")
	vm.request_next_step()
	var step_id: String = vm.current_step
	var current: Dictionary = CreationCalculator.calculate(_culture, _catalog, vm.assigned_attributes, vm.get_selection())["values"]
	var all_match: bool = true
	var any_chip: bool = false
	for option: Dictionary in vm.get_choice_view()["options"]:
		var selection: Dictionary = vm.get_selection()
		selection["%s_id" % step_id] = option["id"]
		var values: Dictionary = CreationCalculator.calculate(_culture, _catalog, vm.assigned_attributes, selection)["values"]
		for chip: Dictionary in option["chips"]:
			any_chip = true
			all_match = all_match and int(values[chip["skill_id"]]) - int(current[chip["skill_id"]]) == int(chip["delta"])
	_check(any_chip and all_match, "cada +N de una opción es la diferencia real que calcula la calculadora")

	var option: Dictionary = vm.get_choice_view()["options"][0]
	vm.request_preview_option(step_id, option["id"])
	var sheet: Array[Dictionary] = vm.get_skill_sheet()
	var top_chip: Dictionary = option["chips"][0]
	var row: Dictionary = {}
	for candidate: Dictionary in sheet:
		if candidate["skill_id"] == top_chip["skill_id"]:
			row = candidate
	_check(not row.is_empty() and row["delta"] == top_chip["delta"], "la hoja enseña el mismo +N que la tarjeta enfocada")
	_check(row["value"] == int(current[top_chip["skill_id"]]) + int(top_chip["delta"]), "y el valor que tendría con esa opción")
	_check(sheet[0]["delta"] > 0 and sheet.size() <= CharacterCreationViewModel.SHEET_ROWS, "las que mejoran van primero y la hoja es breve")
	var reasons: Array[String] = _record(vm)
	vm.request_preview_option(step_id, option["id"])
	_check(reasons.is_empty(), "enfocar de nuevo lo mismo no repinta")
	vm.request_preview_option(step_id, "")
	_check(vm.get_skill_sheet()[0]["delta"] == 0, "sin enfoque la hoja no marca mejoras")
	vm.request_select_experience(step_id, option["id"])
	_check(vm.get_skill_sheet()[0]["delta"] == 0, "elegir limpia la vista previa")

	vm.request_next_step()
	vm.request_select_experience(vm.current_step, vm.get_choice_view()["options"][0]["id"])
	vm.request_next_step()
	vm.request_select_experience(vm.current_step, vm.get_choice_view()["options"][0]["id"])
	vm.request_next_step()
	var professions: Array = vm.get_choice_view()["options"]
	_check(professions.size() == 8 and professions[0].has("wealth"), "ocho profesiones, cada una con su riqueza")
	vm.queue_free()


func _test_origin_and_weapon_info() -> void:
	print("\n-- Origen y armas explicados")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	var origins: Array = vm.get_choice_view()["options"]
	var described: bool = true
	for origin: Dictionary in origins:
		described = described and tr(str(origin["desc_key"])) != str(origin["desc_key"]) \
				and (origin["leads_to"] as Array).size() == 3 and (origin["chips"] as Array).is_empty()
	_check(origins.size() == 5 and described, "cada origen lleva descripción y los 3 aprendizajes que abre")

	CreationDriver.complete(vm, "hunter")
	vm.request_back_to_choosing()
	vm.request_select_step("profession")
	var view: Dictionary = vm.get_choice_view()
	_check(view["weapons_pending"].size() == 0 and view["weapon_choices"].size() == 1, "el Cazador ya tiene su arma elegida")
	vm.request_select_profession("warrior")
	view = vm.get_choice_view()
	_check(view["weapons_pending"] == ["CC_CHOICE_MELEE", "CC_CHOICE_RANGED"], "el Guerrero tiene dos grupos de arma sin elegir")
	_check(view["weapon_fixed"].is_empty(), "el Guerrero no tiene arma fija")
	var reasons: Array[String] = _record(vm)
	vm.request_next_step()
	_check("error_weapons_pending" in reasons and vm.current_step == "profession", "sin armas elegidas se avisa y no se avanza")
	vm.request_select_weapon_choice("melee", "two_handed")
	_check(vm.get_choice_view()["weapons_pending"] == ["CC_CHOICE_RANGED"], "elegir un grupo lo quita de los pendientes")

	for expected: Array in [["fisher", "ITEM_HARPOON_NAME"], ["artist", ""], ["maker", "ITEM_HAMMER_NAME"], ["herder", "ITEM_QUARTERSTAFF_NAME"]]:
		vm.request_select_profession(expected[0])
		view = vm.get_choice_view()
		var fixed: Array = view["weapon_fixed"]
		_check(fixed.size() == 1 and fixed[0]["name_key"] == "SKILL_WEAPON_ONE_HANDED_NAME" \
				and fixed[0]["item_name_key"] == expected[1] and int(fixed[0]["delta"]) > 0,
				"%s enseña su arma fija (1 mano)" % expected[0])
	vm.request_select_profession("fisher")
	_check(vm.get_choice_view()["weapons_pending"].is_empty() and vm.is_step_done("profession"),
			"el Pescador no tiene nada que elegir y puede continuar")


func _test_revisiting() -> void:
	print("\n-- Volver atrás avisa de lo ya elegido")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	_check(not vm.get_choice_view()["revisiting"], "un paso nuevo no avisa")
	CreationDriver.complete(vm, "hunter")
	vm.request_back_to_choosing()
	_check(vm.get_choice_view()["revisiting"], "las técnicas ya elegidas avisan al volver")
	vm.request_toggle_technique(vm.get_choice_view()["techniques"]["options"][0]["id"])
	_check(not vm.get_choice_view()["revisiting"], "cambiar algo apaga el aviso")
	vm.request_select_step("profession")
	_check(vm.get_choice_view()["revisiting"], "la profesión elegida avisa al entrar")
	vm.request_select_weapon_choice("ranged", "throw")
	_check(not vm.get_choice_view()["revisiting"], "elegir arma apaga el aviso")
	vm.request_select_step("origin")
	_check(vm.get_choice_view()["revisiting"], "el origen elegido avisa al entrar")
	vm.request_select_origin("community_war")
	vm.request_next_step()
	_check(vm.current_step == "childhood" and vm.get_choice_view()["revisiting"], "la niñez conservada avisa")
	vm.request_next_step()
	_check(vm.current_step == "apprenticeship" and not vm.get_choice_view()["revisiting"],
			"el aprendizaje descartado por el nuevo origen no avisa")
	vm.queue_free()


func _test_summary() -> void:
	print("\n-- Resumen con datos reales")
	var vm: CharacterCreationViewModel = _new_vm()
	vm.request_continue_to_choices()
	CreationDriver.complete(vm, "farmer")
	var data: Dictionary = vm.get_summary_data()
	_check(data["history"].size() == 5, "la historia recoge origen, tres etapas y profesión")
	var calculation: Dictionary = CreationCalculator.calculate(_culture, _catalog, vm.assigned_attributes, vm.get_selection())
	var rows_ok: bool = not data["skill_rows"].is_empty()
	var previous: int = 1000
	for row: Dictionary in data["skill_rows"]:
		rows_ok = rows_ok and int(row["value"]) == int(calculation["values"][row["skill_id"]]) and int(row["value"]) <= previous
		previous = int(row["value"])
	_check(rows_ok, "las habilidades del resumen son las de la calculadora, de mayor a menor")
	var skills: Array = data["skill_ids"]
	var chosen: Array = vm.get_selection()["techniques"]
	_check(skills == CharacterBuilder.BASIC_SKILLS + chosen, "acciones básicas y técnicas elegidas")
	var plan: Dictionary = CharacterBuilder.preview(vm.assigned_attributes, vm.get_selection())
	_check(data["gear_item_ids"] == plan["outfit"]["items"] and is_equal_approx(data["gold"], float(plan["outfit"]["wealth"])),
			"equipo y oro de la profesión elegida")
	vm.queue_free()


## «Mejora el valor inicial de» sale de skill_areas.json; la calculadora, del catálogo. Las dos
## fuentes deben decir lo mismo para cada atributo.
func _test_initial_value_text() -> void:
	print("\n-- «Mejora el valor inicial de» coincide con la calculadora")
	var vm: CharacterCreationViewModel = _new_vm()
	var problems: Array[String] = []
	var area_of: Dictionary = {}
	for area: Dictionary in SkillMaterializer.load_areas():
		for entry: Variant in area.get("skills", []):
			area_of[str((entry as Dictionary).get("skill_id", ""))] = str(area.get("id", ""))
	for attr_id: String in CharacterCreationViewModel.ALL_ATTRIBUTES:
		var shown: Array = vm.get_attribute_info(attr_id)["initial_ids"]
		for skill_id: String in _catalog["skills"]:
			if str(_catalog["skills"][skill_id]["attribute"]) != attr_id:
				continue
			if not skill_id in shown and not area_of.get(skill_id, "") in shown:
				problems.append("%s: falta %s" % [attr_id, skill_id])
		for shown_id: String in shown:
			var covered: bool = false
			for skill_id: String in _catalog["skills"]:
				if (skill_id == shown_id or area_of.get(skill_id, "") == shown_id) \
						and str(_catalog["skills"][skill_id]["attribute"]) == attr_id:
					covered = true
			if not covered:
				problems.append("%s: sobra %s" % [attr_id, shown_id])
	_check(problems.is_empty(), "cada característica enseña lo mismo que calcula la calculadora %s" % str(problems))
	# Y el efecto es el que dice: subir una característica 2 puntos sube esas habilidades 2 puntos.
	var base: Dictionary = CreationCalculator.calculate(_culture, _catalog, {"strength": 10}, {})["values"]
	var raised: Dictionary = CreationCalculator.calculate(_culture, _catalog, {"strength": 12}, {})["values"]
	var changed_ids: Array = []
	for skill_id: String in base:
		if raised[skill_id] != base[skill_id]:
			changed_ids.append(skill_id)
	var strength_info: Array = vm.get_attribute_info("strength")["initial_ids"]
	var all_listed: bool = not changed_ids.is_empty()
	for skill_id: String in changed_ids:
		all_listed = all_listed and (skill_id in strength_info or area_of.get(skill_id, "") in strength_info)
	_check(all_listed, "las habilidades que sube Fuerza están todas en su texto")
	vm.queue_free()


func _test_provisional_retired() -> void:
	print("\n-- La selección provisional se ha retirado")
	_check(not FileAccess.file_exists("res://data/creation_provisional.json"), "ya no existe data/creation_provisional.json")
	var vm: CharacterCreationViewModel = CharacterCreationViewModel.new()
	_check(not "provisional_selection_path" in vm, "el ViewModel ya no la lee")
	vm.free()


func _test_texts() -> void:
	print("\n-- Textos es/en")
	var original: String = TranslationServer.get_locale()
	var missing: Array[String] = []
	var keys: Array[String] = UI_KEYS.duplicate()
	for stage: Dictionary in _culture.stages:
		keys.append(str(stage["name_key"]))
		keys.append("CC_PROMPT_%s" % str(stage["id"]).to_upper())
	for locale: String in ["es", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in keys:
			if tr(key) == key or tr(key).strip_edges() == "":
				missing.append("%s/%s" % [locale, key])
	TranslationServer.set_locale(original)
	_check(missing.is_empty(), "todas las claves de la pantalla existen en es y en %s" % str(missing))


# ================================================================ Pantalla

func _test_screen(size: Vector2i) -> void:
	print("\n-- Pantalla a %dx%d" % [size.x, size.y])
	var window: Window = get_window()
	var previous_size: Vector2i = window.size
	window.size = size
	var screen: CanvasLayer = load(SCREEN_SCENE).instantiate()
	add_child(screen)
	screen.open()
	await get_tree().process_frame
	var vm: CharacterCreationViewModel = screen._vm
	vm.physical_pool = [12, 12, 12]
	vm.resilient_pool = [12, 12, 12]
	for attr_id: String in CharacterCreationViewModel.PHYSICAL_ATTRIBUTES:
		vm.request_assign_value(12, attr_id)
	for attr_id: String in CharacterCreationViewModel.RESILIENT_ATTRIBUTES:
		vm.request_assign_value(12, attr_id)
	_check(screen._stage_labels.size() == 4 and screen._stage_separators.size() == 3, "la cabecera tiene cuatro etapas")
	_check(screen.stage1_body.visible and not screen._choice_stage.visible, "empieza en los atributos")
	vm.request_continue_to_naming()
	await get_tree().process_frame
	_check(screen.stage2_body.visible and not screen._choice_stage.visible, "después, el nombre")
	vm.set_character_name("Aldric")
	screen.btn_continue_name.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var stage: CCChoiceStage = screen._choice_stage
	_check(stage.visible and not screen.stage3_body.visible and not screen.stage2_body.visible, "después, las elecciones")
	var cards: Array[CCOptionCard] = stage._all_cards()
	_check(cards.size() == 5, "cinco orígenes, una tarjeta cada uno")
	_check(stage.get_viewport().gui_get_focus_owner() in cards, "el foco está en una opción al entrar")

	# Teclado: Enter sobre una tarjeta elige.
	var enter: InputEventAction = InputEventAction.new()
	enter.action = "ui_accept"
	enter.pressed = true
	cards[1]._gui_input(enter)
	await get_tree().process_frame
	_check(vm.get_selection().get("origin_id", "") == vm.get_choice_view()["options"][1]["id"], "Enter sobre una tarjeta elige esa opción")
	await get_tree().process_frame
	_check(stage._all_cards()[1].is_selected, "la tarjeta elegida se marca")

	# Recorrido completo por la pantalla.
	stage._btn_next.pressed.emit()
	await get_tree().process_frame
	_check(vm.current_step == "childhood", "«Siguiente» avanza")
	CreationDriver.complete(vm, "hunter")
	await get_tree().process_frame
	_check(screen.stage3_body.visible and not stage.visible, "completas las elecciones se ve el resumen")
	_check(screen._summary_history_rows.get_child_count() == 5 and screen._summary_value_rows.get_child_count() > 0,
			"el resumen enseña la historia y los valores de las habilidades")
	_check(screen.summary_gold_value.text == "120", "y el oro de la profesión elegida")
	screen.btn_back_to_naming.pressed.emit()
	await get_tree().process_frame
	_check(stage.visible and vm.current_step == "techniques", "«Volver» del resumen regresa a las elecciones")
	_check(stage._sheet_rows.get_child_count() > 0, "la hoja de habilidades tiene filas")

	# Cambiar de origen desde las etapas siguientes: cada pantalla enseña lo del nuevo origen.
	vm.request_select_step("origin")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not stage._has_weapons_block(), "en el origen no sale el bloque de armas")
	vm.request_select_origin("community_war")
	for step_id: String in ["childhood", "apprenticeship"]:
		vm.request_next_step()
		await get_tree().process_frame
		await get_tree().process_frame
		var expected: Array = vm.get_choice_view()["options"].map(func(o: Dictionary) -> String: return "%s:%s" % [step_id, o["id"]])
		var shown: Array = stage._all_cards().map(func(c: CCOptionCard) -> String: return c.option_key)
		_check(shown == expected and not stage._has_weapons_block(), "tras cambiar de origen, la pantalla de %s enseña sus opciones" % step_id)
	var war_ids: Array = vm.get_choice_view()["options"].map(func(o: Dictionary) -> String: return o["id"])
	_check(not ("night_herd" in war_ids) and "war_horses" in war_ids, "el aprendizaje es el del nuevo origen")
	screen.queue_free()
	window.size = previous_size
	await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  OK    %s" % label)
	else:
		_failed += 1
		print("  FALLO %s" % label)
