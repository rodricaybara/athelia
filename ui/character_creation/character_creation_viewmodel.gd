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
##   "summary"                   → panel de resumen final
##   "transitioning"             → deshabilitar botones, arranca la partida o vuelve al menú

signal changed(reason: String)

enum CreationState { ROLLING, ASSIGNING, NAMING, SUMMARY, TRANSITIONING }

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

const STARTING_GOLD: float = 50.0

## Configuración de UI (orden y derivados ocultos). Spike 26a.
const UI_CONFIG_PATH: String = "res://data/ui/character_creation.json"
const SUPPORTED_UI_CONFIG_SCHEMA: int = 1

## Única aventura hoy. Punto de selección futuro si hay más de una.
const DEFAULT_ADVENTURE_ID: String = "telmori"

const STARTING_ITEMS: Dictionary = {}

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


func request_continue_to_summary() -> void:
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
	state = CreationState.SUMMARY
	changed.emit("summary")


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


func request_back_to_naming() -> void:
	if state != CreationState.SUMMARY:
		return
	state = CreationState.NAMING
	changed.emit("naming")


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
	state = CreationState.TRANSITIONING
	changed.emit("transitioning")

	_create_player_entity()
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


## Datos del resumen: { name, attributes, derived, derived_groups, skill_ids, skill_name_keys,
## gear_item_ids, gear_name_keys, gold }.
##   derived_groups → get_derived_groups() (misma información que «derived», agrupada). Spike 26c.
##   skill_name_keys → { skill_id: SkillDefinition.name_key } (la View hace tr()). Spike 26c.
##   gear_name_keys  → { item_id: ItemDefinition.name_key } del registro público Items (la View
##                     hace tr()). Un id sin definición no entra en el diccionario. Spike 26c.
## Los campos anteriores no cambian (cambio aditivo del contrato de §5, aprobado en 26c).
func get_summary_data() -> Dictionary:
	var gear_item_ids: Array[String] = []
	var gear_name_keys: Dictionary = {}
	var adventure: Dictionary = AdventureStarter.read_adventure(DEFAULT_ADVENTURE_ID)
	var starting_gear: Dictionary = adventure.get("starting_gear", {})
	var player_gear: Array = starting_gear.get("player", [])
	for item_id in player_gear:
		var id_text: String = str(item_id)
		gear_item_ids.append(id_text)
		if Items.has_item(id_text):
			var item_def: ItemDefinition = Items.get_item(id_text)
			if item_def != null:
				gear_name_keys[id_text] = item_def.name_key

	var skill_ids: Array[String] = _get_kit_skill_ids()
	var skill_name_keys: Dictionary = {}
	for skill_id in skill_ids:
		var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if skill_def != null:
			skill_name_keys[skill_id] = skill_def.name_key

	return {
		"name": character_name,
		"attributes": assigned_attributes.duplicate(),
		"derived": get_derived_preview(),
		"derived_groups": get_derived_groups(),
		"skill_ids": skill_ids,
		"skill_name_keys": skill_name_keys,
		"gear_item_ids": gear_item_ids,
		"gear_name_keys": gear_name_keys,
		"gold": STARTING_GOLD,
	}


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


## Copia del kit de skills de player_new (nunca la referencia compartida de la definición).
func _get_kit_skill_ids() -> Array[String]:
	var ids: Array[String] = []
	var definition: CharacterDefinition = Characters.get_definition(PLAYER_DEFINITION_ID)
	if definition != null:
		ids.append_array(definition.skills)
	return ids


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

func _create_player_entity() -> void:
	var chars: CharacterSystem = get_node("/root/Characters")
	var skills: Node = get_node_or_null("/root/Skills")
	var resources: ResourceSystem = get_node("/root/Resources")
	var equipment: Node = get_node_or_null("/root/Equipment")
	var inventory: Node = get_node_or_null("/root/Inventory")

	if chars.has_entity("player"):
		push_warning("[CharacterCreationViewModel] 'player' ya registrado — no se recrea")
	else:
		chars.register_entity("player", PLAYER_DEFINITION_ID)

		# IMPORTANTE: ResourceSystem debe registrar la entidad ANTES de tocar
		# atributos. set_base_attribute() dispara ModifierApplicator de forma
		# síncrona (_on_base_attribute_changed → recalculate_all →
		# _recalculate_resource_maxes), que necesita encontrar "player" ya
		# registrado en ResourceSystem para poder actualizar health_max/stamina_max.
		if resources:
			resources.register_entity("player")
		else:
			push_error("[CharacterCreationViewModel] ResourceSystem no encontrado — abortando atributos derivados")

		for attr_id in assigned_attributes.keys():
			var value: int = assigned_attributes[attr_id]
			chars.set_base_attribute("player", attr_id, float(value))

		# Curar a los nuevos máximos derivados — ModifierApplicator ya actualizó
		# max_effective vía set_base_attribute(), pero no toca el valor "current".
		if resources:
			resources.restore_resource("player", "health")
			resources.restore_resource("player", "stamina")

	if skills and not skills.has_entity("player"):
		# Kit fijo leído directo de la CharacterDefinition — nunca una copia
		# hardcodeada aquí. register_entity_skills() con el array vacío por
		# defecto registra TODO el catálogo (17+ skills) — eso rompe la
		# progresión por uso, por eso pasamos la lista explícita de la
		# definición, no un array vacío.
		var definition := chars.get_definition(PLAYER_DEFINITION_ID)
		var skill_ids: Array[String] = definition.skills if definition else []
		if skill_ids.is_empty():
			push_warning("[CharacterCreationViewModel] '%s' tiene skills vacío en su CharacterDefinition" % PLAYER_DEFINITION_ID)
		# Spike 28d — las técnicas del kit solo si domina el arma.
		SkillMaterializer.register_kit("player", skill_ids)
	elif not skills:
		push_warning("[CharacterCreationViewModel] SkillSystem no encontrado")

	# Spike 27b — habilidades generales (valor base + instancia). Fuera del if/elif de
	# arriba a propósito: es idempotente y nunca pisa un valor existente.
	if skills and skills.has_entity("player"):
		SkillMaterializer.materialize("player")

	if resources:
		resources.set_resource("player", "gold", STARTING_GOLD)

	if equipment:
		equipment.register_entity("player")
	else:
		push_warning("[CharacterCreationViewModel] EquipmentManager no encontrado")

	if inventory:
		inventory.register_entity("player")
		for item_id in STARTING_ITEMS.keys():
			var quantity: int = STARTING_ITEMS[item_id]
			inventory.add_item("player", item_id, quantity)
	else:
		push_warning("[CharacterCreationViewModel] InventorySystem no encontrado")

	# TODO resuelto: el nombre ahora vive en CharacterState.character_name,
	# incluido en get_save_state()/load_save_state() — persiste con el resto
	# del personaje.
	chars.set_character_name("player", character_name)
	print("[CharacterCreationViewModel] Player creado: '%s'" % character_name)
