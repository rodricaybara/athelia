class_name CharacterCreationViewModel
extends Node

## CharacterCreationViewModel — Lógica de creación de personaje.
## Hijo de CharacterCreationScreen (ver contrato MVVM en athelia_ui_architecture.md).
##
## Mecánica de atributos:
##   - 6 atributos reales del proyecto: strength, dexterity, constitution,
##     intelligence, wisdom, charisma (NO son los 7 de RuneQuest — no hay SIZ/POW).
##   - Roll-and-assign en dos pools separados:
##       PHYSICAL_ATTRIBUTES (STR/DEX/CHA) ← 3D6
##       RESILIENT_ATTRIBUTES (CON/INT/WIS) ← 2D6+6
##     La asignación es libre DENTRO de cada pool, no entre pools — así se
##     conserva el suelo alto (mínimo 8) en supervivencia/mente.
##   - 1 reroll permitido, sobre el set completo (ambos pools a la vez).
##   - La tirada inicial NO la hace el ViewModel: la View llama a
##     request_roll_attributes() justo después de open() (Spike 26, D8).
##
## Razones de changed(reason):
##   "opened"                    → estado inicial, pantalla de tirada
##   "rolled"                    → primera tirada realizada, mostrar pools
##   "rerolled"                  → reroll usado, refrescar pools + deshabilitar botón
##   "assigned"                  → un valor fue asignado/desasignado, refrescar slots
##   "assigning"                 → vuelta de NAMING a ASSIGNING (conserva pools y asignaciones)
##   "error_incomplete_assignment" → intentó continuar sin asignar los 6 atributos
##   "naming"                    → panel de nombre
##   "error_empty_name"          → intentó continuar con nombre vacío
##   "error_name_too_long"       → nombre supera MAX_NAME_LENGTH
##   "error_invalid_name"        → caracteres no permitidos o espacios repetidos entre palabras
##   "choosing"                  → entra en las elecciones de la cultura (origen, etapas, profesión, técnicas)
##   "choice_step"               → cambia el paso en curso de las elecciones
##   "choice"                    → una elección cambió (ya saneadas las que dependían de ella)
##   "choice_preview"            → cambió la opción enfocada (vista previa de lo que suma)
##   "error_step_incomplete"     → intentó avanzar con el paso sin completar
##   "error_techniques_full"     → intentó elegir más técnicas de las permitidas
##   "summary"                   → panel de resumen final
##   "transitioning"             → deshabilitar botones, arranca la partida o vuelve al menú

signal changed(reason: String)

enum CreationState { ROLLING, ASSIGNING, NAMING, CHOOSING, SUMMARY, TRANSITIONING }

const PHYSICAL_ATTRIBUTES: Array[String] = ["strength", "dexterity", "charisma"]
const RESILIENT_ATTRIBUTES: Array[String] = ["constitution", "intelligence", "wisdom"]
const ALL_ATTRIBUTES: Array[String] = [
	"strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"
]

const PLAYER_DEFINITION_ID: String = "player_new"
const MAX_NAME_LENGTH: int = 20

## Nombre válido (spike 26c): solo letras del alfabeto latino (incluye tildes, ñ, ç, ü…)
## separadas por UN solo espacio. Sin cifras, signos ni espacios repetidos. Tras strip_edges().
const NAME_PATTERN: String = "^\\p{Latin}+( \\p{Latin}+)*$"

## Configuración de UI (orden y derivados ocultos). Spike 26a.
const UI_CONFIG_PATH: String = "res://data/ui/character_creation.json"
const SUPPORTED_UI_CONFIG_SCHEMA: int = 1

## Única aventura hoy. Punto de selección futuro si hay más de una.
const DEFAULT_ADVENTURE_ID: String = "telmori"

## Spike 30c — Cultura de la creación. Punto de selección futuro si hay más de una.
const CULTURE_ID: String = "barbarian"

## Pasos de las elecciones que no son una etapa de la cultura.
const STEP_ORIGIN: String = "origin"
const STEP_PROFESSION: String = "profession"
const STEP_TECHNIQUES: String = "techniques"

## Cuántas bonificaciones se enseñan en cada opción (el resto va como «y N más»).
const CHIP_LIMIT: int = 4
## Filas de la hoja de habilidades.
const SHEET_ROWS: int = 12

# ============================================
# ESTADO PÚBLICO — leído por la View
# ============================================

var state: CreationState = CreationState.ROLLING

## Valores tirados sin asignar todavía, por pool.
var physical_pool: Array[int] = []
var resilient_pool: Array[int] = []

## Asignaciones confirmadas: { "strength": 14, "constitution": 12, ... }
var assigned_attributes: Dictionary = {}

var reroll_used: bool = false
var character_name: String = ""

## Número de la tirada en curso: 1 o 2 («Tirada X de 2»).
var roll_number: int = 1

## Ruta de la configuración de UI. Inyectable en pruebas (fijar antes de open()).
var ui_config_path: String = UI_CONFIG_PATH

## Paso en curso de las elecciones (STEP_ORIGIN, id de etapa, STEP_PROFESSION o STEP_TECHNIQUES).
var current_step: String = STEP_ORIGIN

var _culture: CultureDefinition = null
var _catalog: Dictionary = {}
## Selección de creación: {culture_id, origin_id, <etapa>_id, profession_id, choices, techniques}.
var _selection: Dictionary = {}
## Opción enfocada: {step_id, option_id}. Vacío = sin vista previa.
var _preview: Dictionary = {}
var _revisiting: bool = false

var _derived_order: Array[String] = []
var _hidden_derived: Array[String] = []
var _derived_groups: Array[Dictionary] = []  # [{ id: String, derived: Array[String] }]
var _ui_config_loaded: bool = false
var _warned_derived: Dictionary = {}

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _name_regex: RegEx = null


func _ready() -> void:
	_rng.randomize()


# ============================================
# CICLO DE VIDA
# ============================================

func open() -> void:
	state = CreationState.ROLLING
	physical_pool = []
	resilient_pool = []
	assigned_attributes = {}
	reroll_used = false
	roll_number = 1
	character_name = ""
	_selection = {"culture_id": CULTURE_ID}
	_preview = {}
	_load_culture()
	current_step = STEP_ORIGIN
	_load_ui_config()
	changed.emit("opened")


# ============================================
# INTENCIONES — TIRADA Y ASIGNACIÓN
# ============================================

func request_roll_attributes() -> void:
	if state != CreationState.ROLLING:
		push_warning("[CharacterCreationViewModel] request_roll_attributes() fuera de ROLLING")
		return
	_roll_pools()
	roll_number = 1
	state = CreationState.ASSIGNING
	changed.emit("rolled")


func request_reroll() -> void:
	if state != CreationState.ASSIGNING:
		push_warning("[CharacterCreationViewModel] request_reroll() fuera de ASSIGNING")
		return
	if reroll_used:
		push_warning("[CharacterCreationViewModel] Reroll ya utilizado")
		return
	reroll_used = true
	roll_number = 2
	assigned_attributes = {}
	_roll_pools()
	changed.emit("rerolled")


func request_assign_value(value: int, attribute_id: String) -> void:
	if state != CreationState.ASSIGNING:
		return
	if assigned_attributes.has(attribute_id):
		push_warning("[CharacterCreationViewModel] Atributo ya asignado: %s" % attribute_id)
		return
	if not attribute_id in ALL_ATTRIBUTES:
		push_warning("[CharacterCreationViewModel] Atributo desconocido: %s" % attribute_id)
		return

	var pool: Array = physical_pool if attribute_id in PHYSICAL_ATTRIBUTES else resilient_pool
	var idx: int = pool.find(value)
	if idx == -1:
		push_warning("[CharacterCreationViewModel] Valor %d no disponible para %s" % [value, attribute_id])
		return

	pool.remove_at(idx)
	assigned_attributes[attribute_id] = value
	changed.emit("assigned")


func request_unassign_attribute(attribute_id: String) -> void:
	if state != CreationState.ASSIGNING:
		return
	if not assigned_attributes.has(attribute_id):
		return

	var value: int = assigned_attributes[attribute_id]
	assigned_attributes.erase(attribute_id)

	var pool: Array = physical_pool if attribute_id in PHYSICAL_ATTRIBUTES else resilient_pool
	pool.append(value)
	changed.emit("assigned")


func is_fully_assigned() -> bool:
	return assigned_attributes.size() == ALL_ATTRIBUTES.size()


## ¿Se puede repetir la tirada? (la View habilita «Repetir tirada» con esto).
func can_reroll() -> bool:
	return state == CreationState.ASSIGNING and not reroll_used


func request_continue_to_naming() -> void:
	if state != CreationState.ASSIGNING:
		return
	if not is_fully_assigned():
		changed.emit("error_incomplete_assignment")
		return
	state = CreationState.NAMING
	changed.emit("naming")


# ============================================
# INTENCIONES — NOMBRE
# ============================================

func set_character_name(new_name: String) -> void:
	character_name = new_name.strip_edges()


func request_continue_to_choices() -> void:
	if state != CreationState.NAMING:
		return
	if character_name.is_empty():
		changed.emit("error_empty_name")
		return
	if character_name.length() > MAX_NAME_LENGTH:
		changed.emit("error_name_too_long")
		return
	if not is_valid_character_name(character_name):
		changed.emit("error_invalid_name")
		return
	if _culture == null:
		push_error("[CharacterCreationViewModel] Sin cultura cargada: no se puede continuar")
		return
	state = CreationState.CHOOSING
	_sanitize_selection()
	if not get_step_ids().has(current_step):
		current_step = STEP_ORIGIN
	_mark_revisit()
	changed.emit("choosing")


## ¿Solo letras latinas separadas por un único espacio? (el texto ya viene sin espacios en los extremos)
func is_valid_character_name(text: String) -> bool:
	if _name_regex == null:
		_name_regex = RegEx.new()
		var compile_result: int = _name_regex.compile(NAME_PATTERN)
		if compile_result != OK:
			push_error("[CharacterCreationViewModel] No compila NAME_PATTERN")
			_name_regex = null
			return false
	return _name_regex.search(text) != null


## NAMING → ASSIGNING. Conserva pools, assigned_attributes, reroll_used y el nombre.
func request_back_to_assigning() -> void:
	if state != CreationState.NAMING:
		return
	state = CreationState.ASSIGNING
	changed.emit("assigning")


## SUMMARY → última elección. Conserva todo lo elegido.
func request_back_to_choosing() -> void:
	if state != CreationState.SUMMARY:
		return
	state = CreationState.CHOOSING
	current_step = get_step_ids().back()
	_mark_revisit()
	changed.emit("choosing")


# ============================================
# INTENCIONES — ELECCIONES DE LA CULTURA (Spike 30c)
# ============================================

func request_select_origin(origin_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	if _culture == null or not _culture.has_origin(origin_id):
		push_warning("[CharacterCreationViewModel] Origen desconocido: %s" % origin_id)
		return
	if str(_selection.get("origin_id", "")) == origin_id:
		return
	_selection["origin_id"] = origin_id
	_after_choice()


func request_select_experience(stage_id: String, experience_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	if not _is_stage_option(stage_id, experience_id):
		push_warning("[CharacterCreationViewModel] Experiencia no disponible: %s / %s" % [stage_id, experience_id])
		return
	var key: String = CreationCalculator.STAGE_SELECTION_KEY % stage_id
	if str(_selection.get(key, "")) == experience_id:
		return
	_selection[key] = experience_id
	_after_choice()


## Cambiar de profesión descarta las opciones de arma de la anterior (y, por saneado, las
## técnicas que dejen de estar disponibles).
func request_select_profession(profession_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	if _culture == null or _culture.get_profession(profession_id).is_empty():
		push_warning("[CharacterCreationViewModel] Profesión desconocida: %s" % profession_id)
		return
	if str(_selection.get("profession_id", "")) == profession_id:
		return
	_selection["profession_id"] = profession_id
	_selection.erase("choices")
	_after_choice()


func request_select_weapon_choice(choice_id: String, option_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
	var valid: bool = false
	for choice: Dictionary in profession.get("weapon_choices", []):
		if str(choice.get("id", "")) != choice_id:
			continue
		for option: Dictionary in choice.get("options", []):
			valid = valid or str(option.get("id", "")) == option_id
	if not valid:
		push_warning("[CharacterCreationViewModel] Opción de arma no disponible: %s / %s" % [choice_id, option_id])
		return
	var choices: Dictionary = (_selection.get("choices", {}) as Dictionary).duplicate()
	if str(choices.get(choice_id, "")) == option_id:
		return
	choices[choice_id] = option_id
	_selection["choices"] = choices
	_after_choice()


## Marca o desmarca una técnica. No deja pasar del número que da la profesión.
func request_toggle_technique(skill_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	var result: Dictionary = _calculate(_selection)
	var available: Array = (result["technique_options"] as Array).map(
			func(option: Dictionary) -> String: return str(option["skill_id"]))
	if not skill_id in available:
		push_warning("[CharacterCreationViewModel] Técnica no disponible: %s" % skill_id)
		return
	var chosen: Array = (_selection.get("techniques", []) as Array).duplicate()
	if skill_id in chosen:
		chosen.erase(skill_id)
	elif chosen.size() >= int(result["technique_count"]):
		changed.emit("error_techniques_full")
		return
	else:
		chosen.append(skill_id)
	_selection["techniques"] = chosen
	_after_choice()


## Vista previa: la hoja enseña lo que sumaría la opción enfocada. option_id "" la quita.
func request_preview_option(step_id: String, option_id: String) -> void:
	if state != CreationState.CHOOSING:
		return
	var next_preview: Dictionary = {}
	if option_id != "":
		next_preview = {"step_id": step_id, "option_id": option_id}
	if next_preview == _preview:
		return
	_preview = next_preview
	changed.emit("choice_preview")


## Salta a un paso ya hecho, o al primero pendiente (no se pueden saltar pasos sin completar).
func request_select_step(step_id: String) -> void:
	if state != CreationState.CHOOSING or step_id == current_step:
		return
	if not is_step_enabled(step_id):
		return
	current_step = step_id
	_preview = {}
	_mark_revisit()
	changed.emit("choice_step")


func request_next_step() -> void:
	if state != CreationState.CHOOSING:
		return
	if not is_step_done(current_step):
		changed.emit("error_weapons_pending" if current_step == STEP_PROFESSION
				and str(_selection.get("profession_id", "")) != "" else "error_step_incomplete")
		return
	var ids: Array[String] = get_step_ids()
	var index: int = ids.find(current_step)
	_preview = {}
	if index >= ids.size() - 1:
		if not get_selection_errors().is_empty():
			changed.emit("error_step_incomplete")
			return
		state = CreationState.SUMMARY
		changed.emit("summary")
		return
	current_step = ids[index + 1]
	_mark_revisit()
	changed.emit("choice_step")


func request_previous_step() -> void:
	if state != CreationState.CHOOSING:
		return
	var ids: Array[String] = get_step_ids()
	var index: int = ids.find(current_step)
	_preview = {}
	if index <= 0:
		state = CreationState.NAMING
		changed.emit("naming")
		return
	current_step = ids[index - 1]
	_mark_revisit()
	changed.emit("choice_step")


# ============================================
# INTENCIONES — CONFIRMACIÓN / SALIDA
# ============================================

func request_back_to_menu() -> void:
	state = CreationState.TRANSITIONING
	changed.emit("transitioning")
	await get_tree().process_frame
	GameLoop.enter_main_menu()


func request_confirm_character() -> void:
	if state != CreationState.SUMMARY:
		return
	if not get_selection_errors().is_empty():
		push_error("[CharacterCreationViewModel] Selección incompleta: %s" % str(get_selection_errors()))
		state = CreationState.CHOOSING
		changed.emit("choosing")
		return
	state = CreationState.TRANSITIONING
	changed.emit("transitioning")

	if not _create_player_entity():
		push_error("[CharacterCreationViewModel] No se pudo crear el personaje")
		request_back_to_menu()
		return
	AdventureStarter.apply(DEFAULT_ADVENTURE_ID)
	await get_tree().process_frame
	GameLoop.enter_exploration()


# ============================================
# CONSULTAS DE SOLO LECTURA (Spike 26a) — las consume la View
# ============================================

## Vista previa de los derivados visibles, en orden de data/ui/character_creation.json.
## Una entrada por derivado: { id, value: float, pending: bool, missing: Array[String] }.
## «pending» si falta algún atributo de su fórmula (value = 0.0, no es un valor real).
## Valores BASE, sin equipo (D3). El cálculo es de AttributeResolver; aquí no hay fórmulas.
func get_derived_preview() -> Array[Dictionary]:
	var preview: Array[Dictionary] = []
	for derived_id in _get_visible_derived_ids():
		var missing: Array[String] = []
		for attr_id in AttributeResolver.get_formula_attributes(derived_id):
			if not assigned_attributes.has(attr_id):
				missing.append(attr_id)
		var pending: bool = not missing.is_empty()
		var value: float = 0.0
		if not pending:
			value = AttributeResolver.resolve_from_attributes(assigned_attributes, derived_id)
		preview.append({"id": derived_id, "value": value, "pending": pending, "missing": missing})
	return preview


## Qué depende de un atributo: { derived_ids, initial_ids, initial_name_keys }.
##   derived_ids       → derivados visibles cuya fórmula contiene el atributo.
##   initial_ids       → áreas (y habilidades de arma) cuyo valor inicial mejora, según el campo
##                       «attribute» de data/ui/skill_areas.json (Spike 28e).
##   initial_name_keys → { id: clave de texto } de esas áreas y armas (la View hace tr()).
## Ambas listas vacías = «Sin efecto mecánico por ahora» (D5).
func get_attribute_info(attr_id: String) -> Dictionary:
	var derived_ids: Array[String] = []
	var initial_ids: Array[String] = []
	var initial_name_keys: Dictionary = {}
	var info: Dictionary = {
		"derived_ids": derived_ids, "initial_ids": initial_ids, "initial_name_keys": initial_name_keys}
	if not attr_id in ALL_ATTRIBUTES:
		push_warning("[CharacterCreationViewModel] get_attribute_info(): atributo desconocido: %s" % attr_id)
		return info

	for derived_id in _get_visible_derived_ids():
		if attr_id in AttributeResolver.get_formula_attributes(derived_id):
			derived_ids.append(derived_id)

	for area: Dictionary in SkillMaterializer.load_areas():
		# Áreas con un atributo común: se nombra el área.
		if str(area.get("attribute", "")) == attr_id:
			var area_id: String = str(area.get("id", ""))
			initial_ids.append(area_id)
			initial_name_keys[area_id] = str(area.get("name_key", ""))
			continue
		# Áreas en las que cada habilidad tiene el suyo (armas).
		for entry: Variant in area.get("skills", []):
			if typeof(entry) != TYPE_DICTIONARY or str((entry as Dictionary).get("attribute", "")) != attr_id:
				continue
			var skill_id: String = str((entry as Dictionary).get("skill_id", ""))
			var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
			if skill_def != null:
				initial_ids.append(skill_id)
				initial_name_keys[skill_id] = skill_def.name_key
	return info


## Derivados visibles agrupados según «derived_groups» de data/ui/character_creation.json:
## Array de { id: String, derived: Array[Dictionary] } (cada entrada, como en get_derived_preview()).
## Respeta el orden del JSON; un derivado visible que ningún grupo cita va a un último grupo
## con id "" (sin título), de modo que añadir un derivado nunca lo oculta. Grupos vacíos se omiten.
## Spike 26c: cambio aditivo del contrato de §5.
func get_derived_groups() -> Array[Dictionary]:
	var by_id: Dictionary = {}
	for entry: Dictionary in get_derived_preview():
		by_id[entry["id"]] = entry
	var groups: Array[Dictionary] = []
	var placed: Dictionary = {}
	for group: Dictionary in _derived_groups:
		var entries: Array[Dictionary] = []
		for derived_id: String in group["derived"]:
			if by_id.has(derived_id) and not placed.has(derived_id):
				entries.append(by_id[derived_id])
				placed[derived_id] = true
		if not entries.is_empty():
			groups.append({"id": group["id"], "derived": entries})
	var rest: Array[Dictionary] = []
	for derived_id: String in by_id:
		if not placed.has(derived_id):
			rest.append(by_id[derived_id])
	if not rest.is_empty():
		groups.append({"id": "", "derived": rest})
	return groups


## Datos del resumen: { name, history, skill_rows, attributes, derived, derived_groups, skill_ids,
## skill_name_keys, gear_item_ids, gear_name_keys, gold }.
##   history    → [{label_key, value_key}] origen, etapas y profesión elegidos. Spike 30c.
##   skill_rows → hoja de habilidades con sus valores reales: [{skill_id, name_key, value, delta}].
##   derived_groups → get_derived_groups() (misma información que «derived», agrupada). Spike 26c.
##   skill_name_keys → { skill_id: SkillDefinition.name_key } (la View hace tr()). Spike 26c.
##   gear_name_keys  → { item_id: ItemDefinition.name_key } del registro público Items (la View
##                     hace tr()). Un id sin definición no entra en el diccionario. Spike 26c.
## Spike 30b — habilidades (acciones básicas y técnicas), objetos y dinero salen de la
## selección de creación (Spike 30c: la que ha elegido el jugador).
func get_summary_data() -> Dictionary:
	var selection: Dictionary = get_selection()
	var plan: Dictionary = CharacterBuilder.preview(assigned_attributes, selection)

	var gear_item_ids: Array[String] = []
	var gear_name_keys: Dictionary = {}
	for item_id: Variant in plan.get("outfit", {}).get("items", []):
		var id_text: String = str(item_id)
		gear_item_ids.append(id_text)
		if Items.has_item(id_text):
			var item_def: ItemDefinition = Items.get_item(id_text)
			if item_def != null:
				gear_name_keys[id_text] = item_def.name_key

	var skill_ids: Array[String] = []
	skill_ids.append_array(CharacterBuilder.BASIC_SKILLS)
	for skill_id: Variant in selection.get("techniques", []):
		skill_ids.append(str(skill_id))
	var skill_name_keys: Dictionary = {}
	for skill_id in skill_ids:
		var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if skill_def != null:
			skill_name_keys[skill_id] = skill_def.name_key

	return {
		"name": character_name,
		"history": _get_history(),
		"skill_rows": get_skill_sheet(),
		"attributes": assigned_attributes.duplicate(),
		"derived": get_derived_preview(),
		"derived_groups": get_derived_groups(),
		"skill_ids": skill_ids,
		"skill_name_keys": skill_name_keys,
		"gear_item_ids": gear_item_ids,
		"gear_name_keys": gear_name_keys,
		"gold": float(plan.get("outfit", {}).get("wealth", 0)),
	}


## Selección de creación elegida por el jugador (copia).
func get_selection() -> Dictionary:
	return _selection.duplicate(true)


## Lo que falta o sobra para que la selección sea un personaje completo ([] = lista).
func get_selection_errors() -> Array[String]:
	if _culture == null:
		var missing: Array[String] = ["culture"]
		return missing
	return CreationCalculator.get_selection_errors(_culture, _catalog, assigned_attributes, _selection)


# ============================================
# CONSULTAS DE LAS ELECCIONES (Spike 30c) — las consume la View
# ============================================

## Pasos en orden: origen, cada etapa de la cultura, profesión (con sus armas) y técnicas.
func get_step_ids() -> Array[String]:
	var ids: Array[String] = [STEP_ORIGIN]
	if _culture == null:
		return ids
	for stage: Dictionary in _culture.stages:
		ids.append(str(stage.get("id", "")))
	ids.append(STEP_PROFESSION)
	ids.append(STEP_TECHNIQUES)
	return ids


func is_step_done(step_id: String) -> bool:
	if _culture == null:
		return false
	match step_id:
		STEP_ORIGIN:
			return _culture.has_origin(str(_selection.get("origin_id", "")))
		STEP_PROFESSION:
			var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
			if profession.is_empty():
				return false
			return CreationCalculator.get_chosen_options(profession, _selection.get("choices", {})).size() \
					== (profession.get("weapon_choices", []) as Array).size()
		STEP_TECHNIQUES:
			var count: int = int(_calculate(_selection)["technique_count"])
			return (_selection.get("techniques", []) as Array).size() == count
	return _is_stage_option(step_id, str(_selection.get(CreationCalculator.STAGE_SELECTION_KEY % step_id, "")))


## ¿El paso actual ya tenía algo elegido al entrar? (la View avisa «lo elegiste antes»).
## Se apaga en cuanto el jugador cambia algo en él.
func _mark_revisit() -> void:
	match current_step:
		STEP_PROFESSION:
			_revisiting = str(_selection.get("profession_id", "")) != ""
		STEP_TECHNIQUES:
			_revisiting = not (_selection.get("techniques", []) as Array).is_empty()
		_:
			_revisiting = str(_selection.get(CreationCalculator.STAGE_SELECTION_KEY % current_step, "")) != ""


## Un paso se puede abrir si todos los anteriores están completos.
func is_step_enabled(step_id: String) -> bool:
	for id: String in get_step_ids():
		if id == step_id:
			return true
		if not is_step_done(id):
			return false
	return false


## Todo lo que la View pinta en las elecciones:
## { step_id, is_last, can_next, steps, options, weapon_choices, techniques, sheet, preview }.
##   revisiting     el paso ya tenía algo elegido al entrar (se apaga al cambiar algo)
##   steps          [{id, name_key, done, current, enabled, picked_key, progress}]
##   options        [{id, name_key, selected, chips: [{skill_id, name_key, delta}], more, wealth}]
##                  (origen: sin chips; lleva desc_key y leads_to, los aprendizajes que abre)
##   weapon_choices [{id, name_key, options: [{id, name_key, delta, selected}]}] (profesión elegida)
##   weapon_fixed   [{name_key, item_name_key, delta}] armas que la profesión da sin elegir
##   weapons_pending [name_key] grupos de arma de la profesión elegida sin decidir
##   techniques     {count, chosen, options: [{id, name_key, value, selected}]} (paso de técnicas)
##   sheet          get_skill_sheet(): la hoja con la vista previa de la opción enfocada
func get_choice_view() -> Dictionary:
	var ids: Array[String] = get_step_ids()
	var steps: Array[Dictionary] = []
	for id: String in ids:
		steps.append(_describe_step(id))
	return {
		"step_id": current_step,
		"is_last": current_step == ids.back(),
		"can_next": is_step_done(current_step),
		"revisiting": _revisiting,
		"steps": steps,
		"options": _get_step_options(current_step),
		"weapon_choices": _get_weapon_choices() if current_step == STEP_PROFESSION else [],
		"weapon_fixed": _get_fixed_weapons() if current_step == STEP_PROFESSION else [],
		"weapons_pending": _get_weapons_pending() if current_step == STEP_PROFESSION else [],
		"techniques": _get_technique_view() if current_step == STEP_TECHNIQUES else {},
		"sheet": get_skill_sheet(),
		"preview": _preview.duplicate(),
	}


## Hoja de habilidades: las que cambian con la opción enfocada primero (con su +N), luego las
## de mayor valor. Con vista previa, el valor es el que tendría con esa opción.
## [{skill_id, name_key, value, delta}], como mucho `limit` filas.
func get_skill_sheet(limit: int = SHEET_ROWS) -> Array[Dictionary]:
	var values: Dictionary = _calculate(_selection).get("values", {})
	var deltas: Dictionary = {}
	if not _preview.is_empty():
		var step_id: String = str(_preview.get("step_id", ""))
		var option_id: String = str(_preview.get("option_id", ""))
		if step_id != STEP_TECHNIQUES:
			var with_values: Dictionary = _calculate(_apply_option(_selection, step_id, option_id)).get("values", {})
			var without_values: Dictionary = _calculate(_apply_option(_selection, step_id, "")).get("values", {})
			values = with_values
			for skill_id: String in with_values:
				var gain: int = int(with_values[skill_id]) - int(without_values.get(skill_id, 0))
				if gain > 0:
					deltas[skill_id] = gain
	var ids: Array = values.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var da: int = int(deltas.get(a, 0))
		var db: int = int(deltas.get(b, 0))
		if da != db:
			return da > db
		if int(values[a]) != int(values[b]):
			return int(values[a]) > int(values[b])
		return a < b)
	var rows: Array[Dictionary] = []
	for skill_id: String in ids:
		if rows.size() >= limit:
			break
		rows.append({"skill_id": skill_id, "name_key": _skill_name_key(skill_id),
				"value": int(values[skill_id]), "delta": int(deltas.get(skill_id, 0))})
	return rows


func _describe_step(step_id: String) -> Dictionary:
	var name_key: String = ""
	var picked_key: String = ""
	var progress: String = ""
	match step_id:
		STEP_ORIGIN:
			name_key = "CC_STEP_ORIGIN"
			picked_key = str(_find_by_id(_culture.origins, str(_selection.get("origin_id", ""))).get("name_key", ""))
		STEP_PROFESSION:
			name_key = "CC_STEP_PROFESSION"
			picked_key = str(_culture.get_profession(str(_selection.get("profession_id", ""))).get("name_key", ""))
		STEP_TECHNIQUES:
			name_key = "CC_STEP_TECHNIQUES"
			var count: int = int(_calculate(_selection)["technique_count"])
			if count > 0:
				progress = "%d/%d" % [(_selection.get("techniques", []) as Array).size(), count]
		_:
			name_key = str(_culture.get_stage(step_id).get("name_key", ""))
			picked_key = str(_culture.get_experience(
					str(_selection.get(CreationCalculator.STAGE_SELECTION_KEY % step_id, ""))).get("name_key", ""))
	return {"id": step_id, "name_key": name_key, "done": is_step_done(step_id),
			"current": step_id == current_step, "enabled": is_step_enabled(step_id),
			"picked_key": picked_key, "progress": progress}


func _get_step_options(step_id: String) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	match step_id:
		STEP_ORIGIN:
			for origin: Dictionary in _culture.origins:
				var origin_id: String = str(origin.get("id", ""))
				var leads_to: Array[String] = []
				for experience: Dictionary in _culture.get_stage_experiences("apprenticeship", origin_id):
					leads_to.append(str(experience.get("name_key", "")))
				var origin_option: Dictionary = _make_option(origin_id, str(origin.get("name_key", "")),
						str(_selection.get("origin_id", "")) == origin_id, [])
				origin_option["desc_key"] = str(origin.get("desc_key", ""))
				origin_option["leads_to"] = leads_to
				options.append(origin_option)
		STEP_PROFESSION:
			for profession: Dictionary in _culture.professions:
				var profession_id: String = str(profession.get("id", ""))
				var option: Dictionary = _make_option(profession_id, str(profession.get("name_key", "")),
						str(_selection.get("profession_id", "")) == profession_id,
						_delta_chips(_apply_option(_selection, step_id, profession_id), _apply_option(_selection, step_id, "")))
				option["wealth"] = int(profession.get("wealth", 0))
				options.append(option)
		STEP_TECHNIQUES:
			pass
		_:
			var key: String = CreationCalculator.STAGE_SELECTION_KEY % step_id
			for experience: Dictionary in _culture.get_stage_experiences(step_id, str(_selection.get("origin_id", ""))):
				var experience_id: String = str(experience.get("id", ""))
				options.append(_make_option(experience_id, str(experience.get("name_key", "")),
						str(_selection.get(key, "")) == experience_id,
						_delta_chips(_apply_option(_selection, step_id, experience_id), _apply_option(_selection, step_id, ""))))
	return options


func _make_option(id: String, name_key: String, selected: bool, chips: Array[Dictionary]) -> Dictionary:
	var shown: Array[Dictionary] = []
	for i in range(mini(chips.size(), CHIP_LIMIT)):
		shown.append(chips[i])
	return {"id": id, "name_key": name_key, "selected": selected, "chips": shown,
			"more": maxi(chips.size() - CHIP_LIMIT, 0)}


## Habilidades que mejoran al aplicar una selección frente a la otra, de mayor a menor mejora.
func _delta_chips(with_selection: Dictionary, without_selection: Dictionary) -> Array[Dictionary]:
	var with_values: Dictionary = _calculate(with_selection).get("values", {})
	var without_values: Dictionary = _calculate(without_selection).get("values", {})
	var chips: Array[Dictionary] = []
	for skill_id: String in with_values:
		var gain: int = int(with_values[skill_id]) - int(without_values.get(skill_id, 0))
		if gain > 0:
			chips.append({"skill_id": skill_id, "name_key": _skill_name_key(skill_id), "delta": gain})
	chips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["delta"] != b["delta"]:
			return a["delta"] > b["delta"]
		return str(a["skill_id"]) < str(b["skill_id"]))
	return chips


func _get_weapon_choices() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
	var picked: Dictionary = _selection.get("choices", {})
	for choice: Dictionary in profession.get("weapon_choices", []):
		var choice_id: String = str(choice.get("id", ""))
		var options: Array[Dictionary] = []
		for option: Dictionary in choice.get("options", []):
			var option_id: String = str(option.get("id", ""))
			options.append({"id": option_id, "name_key": _skill_name_key(str(option.get("skill", ""))),
					"delta": int(option.get("multiplier", 0)) * _culture.profession_step,
					"selected": str(picked.get(choice_id, "")) == option_id})
		result.append({"id": choice_id, "name_key": str(choice.get("name_key", "")), "options": options})
	return result


## Armas que la profesión elegida da sin elegir (sus multiplicadores de habilidad de arma).
## El objeto solo se nombra para el arma propia del oficio (cayado, arpón, martillo).
func _get_fixed_weapons() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
	var item_id: String = str(profession.get("profession_weapon", ""))
	for skill_id: Variant in (profession.get("multipliers", {}) as Dictionary):
		if not str(skill_id).begins_with("skill.weapon."):
			continue
		result.append({"name_key": _skill_name_key(str(skill_id)),
				"item_name_key": "ITEM_%s_NAME" % item_id.to_upper() if item_id != "" else "",
				"delta": int(profession["multipliers"][skill_id]) * _culture.profession_step})
		item_id = ""
	return result


## Nombres de los grupos de arma de la profesión elegida que aún no tienen opción.
func _get_weapons_pending() -> Array[String]:
	var pending: Array[String] = []
	var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
	var picked: Dictionary = _selection.get("choices", {})
	for choice: Dictionary in profession.get("weapon_choices", []):
		if str(picked.get(str(choice.get("id", "")), "")) == "":
			pending.append(str(choice.get("name_key", "")))
	return pending


func _get_technique_view() -> Dictionary:
	var result: Dictionary = _calculate(_selection)
	var chosen: Array = _selection.get("techniques", [])
	var options: Array[Dictionary] = []
	for option: Dictionary in result["technique_options"]:
		var skill_id: String = str(option["skill_id"])
		options.append({"id": skill_id, "name_key": _skill_name_key(skill_id),
				"value": int(option["value"]), "selected": skill_id in chosen})
	return {"count": int(result["technique_count"]), "chosen": chosen.size(), "options": options}


func _get_history() -> Array[Dictionary]:
	var history: Array[Dictionary] = []
	for step: Dictionary in get_choice_view()["steps"]:
		if str(step["picked_key"]) != "":
			history.append({"label_key": step["name_key"], "value_key": step["picked_key"]})
	return history


# ============================================
# INTERNOS — CULTURA Y SANEADO DE LA SELECCIÓN (Spike 30c)
# ============================================

func _load_culture() -> void:
	_culture = CultureDefinition.load_culture(CULTURE_ID)
	_catalog = CreationCatalog.build() if _culture != null else {}


func _calculate(selection: Dictionary) -> Dictionary:
	return CreationCalculator.calculate(_culture, _catalog, assigned_attributes, selection)


func _after_choice() -> void:
	_revisiting = false
	_sanitize_selection()
	changed.emit("choice")


## Quita de la selección lo que ya no es válido tras un cambio, y solo eso: una etapa por
## origen que cambió, las armas de otra profesión, las técnicas que dejan de estar disponibles
## o que sobran. Volver atrás y cambiar algo conserva el resto de lo elegido.
func _sanitize_selection() -> void:
	if _culture == null:
		return
	var origin_id: String = str(_selection.get("origin_id", ""))
	if not _culture.has_origin(origin_id):
		_selection.erase("origin_id")
	for stage: Dictionary in _culture.stages:
		var stage_id: String = str(stage.get("id", ""))
		var key: String = CreationCalculator.STAGE_SELECTION_KEY % stage_id
		if _selection.has(key) and not _is_stage_option(stage_id, str(_selection[key])):
			_selection.erase(key)

	var profession: Dictionary = _culture.get_profession(str(_selection.get("profession_id", "")))
	if profession.is_empty():
		_selection.erase("profession_id")
		_selection.erase("choices")
	else:
		var valid_choices: Dictionary = {}
		var picked: Dictionary = _selection.get("choices", {})
		for choice: Dictionary in profession.get("weapon_choices", []):
			var choice_id: String = str(choice.get("id", ""))
			for option: Dictionary in choice.get("options", []):
				if str(option.get("id", "")) == str(picked.get(choice_id, "")):
					valid_choices[choice_id] = str(option.get("id", ""))
		if valid_choices.is_empty():
			_selection.erase("choices")
		else:
			_selection["choices"] = valid_choices

	var result: Dictionary = _calculate(_selection)
	var available: Array = (result["technique_options"] as Array).map(
			func(option: Dictionary) -> String: return str(option["skill_id"]))
	var kept: Array = []
	for skill_id: Variant in _selection.get("techniques", []):
		if str(skill_id) in available and not str(skill_id) in kept and kept.size() < int(result["technique_count"]):
			kept.append(str(skill_id))
	if kept.is_empty():
		_selection.erase("techniques")
	else:
		_selection["techniques"] = kept
	_preview = {}


func _is_stage_option(stage_id: String, experience_id: String) -> bool:
	if _culture == null or experience_id == "" or _culture.get_stage(stage_id).is_empty():
		return false
	for experience: Dictionary in _culture.get_stage_experiences(stage_id, str(_selection.get("origin_id", ""))):
		if str(experience.get("id", "")) == experience_id:
			return true
	return false


## Copia de la selección con la opción aplicada (option_id "" = el paso sin elegir).
func _apply_option(selection: Dictionary, step_id: String, option_id: String) -> Dictionary:
	var result: Dictionary = selection.duplicate(true)
	match step_id:
		STEP_ORIGIN:
			_set_or_erase(result, "origin_id", option_id)
		STEP_PROFESSION:
			if str(result.get("profession_id", "")) != option_id:
				result.erase("choices")
			_set_or_erase(result, "profession_id", option_id)
		STEP_TECHNIQUES:
			pass
		_:
			_set_or_erase(result, CreationCalculator.STAGE_SELECTION_KEY % step_id, option_id)
	return result


func _set_or_erase(selection: Dictionary, key: String, value: String) -> void:
	if value == "":
		selection.erase(key)
	else:
		selection[key] = value


func _skill_name_key(skill_id: String) -> String:
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	return definition.name_key if definition != null else ""


func _find_by_id(list: Array[Dictionary], id: String) -> Dictionary:
	for entry: Dictionary in list:
		if str(entry.get("id", "")) == id:
			return entry
	return {}


# ============================================
# INTERNOS — CONFIGURACIÓN Y DATOS DE SOLO LECTURA
# ============================================

func _load_ui_config() -> void:
	_derived_order = []
	_hidden_derived = []
	_derived_groups = []
	_warned_derived = {}
	_ui_config_loaded = true
	if not FileAccess.file_exists(ui_config_path):
		push_error("[CharacterCreationViewModel] No existe %s" % ui_config_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ui_config_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[CharacterCreationViewModel] JSON inválido: %s" % ui_config_path)
		return
	var data: Dictionary = parsed
	if int(data.get("schema_version", 0)) != SUPPORTED_UI_CONFIG_SCHEMA:
		push_warning("[CharacterCreationViewModel] schema_version inesperada en %s" % ui_config_path)
	var order: Variant = data.get("derived_order", [])
	if order is Array:
		for derived_id in order:
			_derived_order.append(str(derived_id))
	var groups: Variant = data.get("derived_groups", [])
	if groups is Array:
		for group in groups:
			if typeof(group) != TYPE_DICTIONARY:
				continue
			var ids: Array[String] = []
			var raw_ids: Variant = group.get("derived", [])
			if raw_ids is Array:
				for derived_id in raw_ids:
					ids.append(str(derived_id))
			_derived_groups.append({"id": str(group.get("id", "")), "derived": ids})
	var hidden: Variant = data.get("hidden_derived", [])
	if hidden is Array:
		for derived_id in hidden:
			_hidden_derived.append(str(derived_id))


## Derivados visibles y en orden: primero los de derived_order, luego el resto con
## fórmula, nunca los ocultos. Un id de derived_order sin fórmula se ignora con aviso.
func _get_visible_derived_ids() -> Array[String]:
	if not _ui_config_loaded:
		_load_ui_config()
	var available: Array[String] = AttributeResolver.list_derived_ids()
	var result: Array[String] = []
	for derived_id in _derived_order:
		if derived_id in _hidden_derived or derived_id in result:
			continue
		if not derived_id in available:
			if not _warned_derived.has(derived_id):
				_warned_derived[derived_id] = true
				push_warning("[CharacterCreationViewModel] derived_order cita un derivado sin fórmula: %s" % derived_id)
			continue
		result.append(derived_id)
	for derived_id in available:
		if derived_id in _hidden_derived or derived_id in result:
			continue
		result.append(derived_id)
	return result


# ============================================
# INTERNOS — TIRADA DE DADOS
# ============================================

func _roll_pools() -> void:
	physical_pool = []
	for i in range(PHYSICAL_ATTRIBUTES.size()):
		physical_pool.append(_roll_3d6())

	resilient_pool = []
	for i in range(RESILIENT_ATTRIBUTES.size()):
		resilient_pool.append(_roll_2d6_plus_6())


func _roll_3d6() -> int:
	return _rng.randi_range(1, 6) + _rng.randi_range(1, 6) + _rng.randi_range(1, 6)


func _roll_2d6_plus_6() -> int:
	return _rng.randi_range(1, 6) + _rng.randi_range(1, 6) + 6


# ============================================
# INTERNOS — CREACIÓN DE LA ENTIDAD
# ============================================

func _create_player_entity() -> bool:
	if not CharacterBuilder.create("player", PLAYER_DEFINITION_ID, character_name,
			assigned_attributes, get_selection()):
		return false
	print("[CharacterCreationViewModel] Player creado: '%s'" % character_name)
	return true
