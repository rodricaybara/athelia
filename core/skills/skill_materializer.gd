class_name SkillMaterializer
extends RefCounted

## SkillMaterializer — Spike 27b (decisión D1 de docs/habilidades_ventana_spec.md).
##
## Ruta: res://core/skills/skill_materializer.gd
##
## Da a un personaje (jugador o companion) TODAS las habilidades generales: las del JSON de
## áreas (res://data/ui/skill_areas.json) cuyo bloque tiene "materialize": true. Por cada una:
##   1. si falta el VALOR  → Characters.set_skill_value(base_success_rate de la definición)
##   2. si falta la INSTANCIA → Skills.ensure_skill_instance()
## Valor primero, instancia después. Las dos mitades son independientes.
##
## Garantías:
##   - Idempotente: ejecutarlo N veces equivale a ejecutarlo una.
##   - NUNCA sobrescribe un valor existente (ni toca una instancia existente).
##   - No emite eventos (ni skill_unlocked ni skill_improved).
##   - Solo usa APIs públicas de CharacterSystem y SkillSystem.
##
## NO se invoca desde Skills._ready ni desde Characters.register_entity (los enemigos no se
## materializan). Los tres enganches explícitos son:
##   - CharacterCreationViewModel._create_player_entity (tras register_entity_skills)
##   - SaveSystem._restore_state (tras restaurar skill_values)
##   - PartyManager._register_in_systems
##
## La lista de habilidades «generales» es SOLO la del JSON de áreas. Añadir una habilidad
## general = un .tres en data/skills/ + sus claves NAME/DESC en skills.csv + una línea en el JSON.

const AREAS_PATH: String = "res://data/ui/skill_areas.json"
const SUPPORTED_SCHEMA: int = 1

static var _areas_cache: Array[Dictionary] = []
static var _areas_loaded: bool = false


## Áreas del JSON, tal cual (cada una: id, name_key, order, materialize, skills[]).
## Devuelve [] con push_error si el fichero no existe o es inválido.
static func load_areas(force_reload: bool = false) -> Array[Dictionary]:
	if _areas_loaded and not force_reload:
		return _areas_cache

	_areas_cache = []
	_areas_loaded = true

	if not FileAccess.file_exists(AREAS_PATH):
		push_error("[SkillMaterializer] No existe %s" % AREAS_PATH)
		return _areas_cache

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(AREAS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[SkillMaterializer] JSON inválido: %s" % AREAS_PATH)
		return _areas_cache

	var data: Dictionary = parsed
	if int(data.get("schema_version", 0)) != SUPPORTED_SCHEMA:
		push_warning("[SkillMaterializer] schema_version inesperada en %s" % AREAS_PATH)

	for area_value: Variant in data.get("areas", []):
		if typeof(area_value) == TYPE_DICTIONARY:
			_areas_cache.append(area_value)

	_areas_cache.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0)))
	return _areas_cache


## Ids de las habilidades de un bloque, en orden. Acepta {"skill_id": ...} o una cadena suelta.
static func get_area_skill_ids(area: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for entry: Variant in area.get("skills", []):
		var skill_id: String = ""
		if typeof(entry) == TYPE_DICTIONARY:
			skill_id = str((entry as Dictionary).get("skill_id", ""))
		else:
			skill_id = str(entry)
		if skill_id != "":
			ids.append(skill_id)
	return ids


## Ids de las habilidades generales: bloques con materialize=true, en orden de área y de lista,
## sin duplicados.
static func get_general_skill_ids() -> Array[String]:
	var ids: Array[String] = []
	for area: Dictionary in load_areas():
		if not bool(area.get("materialize", false)):
			continue
		for skill_id: String in get_area_skill_ids(area):
			if not skill_id in ids:
				ids.append(skill_id)
	return ids


## Materializa las habilidades generales de una entidad. Devuelve
## { "values_added": int, "instances_added": int }.
## Requiere que la entidad esté registrada en CharacterSystem Y en SkillSystem; si falta
## alguna, avisa y no hace nada (nunca deja un valor sin instancia).
static func materialize(entity_id: String) -> Dictionary:
	var result: Dictionary = {"values_added": 0, "instances_added": 0}

	if not Characters.has_entity(entity_id) or not Skills.has_entity(entity_id):
		push_warning("[SkillMaterializer] '%s' no está registrada en Characters y Skills — no se materializa" % entity_id)
		return result

	var known_values: Dictionary = Characters.get_all_skill_values(entity_id)

	for skill_id: String in get_general_skill_ids():
		var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
		if definition == null:
			continue   # get_skill_definition() ya avisa; la prueba de integridad lo detecta

		# 1. VALOR primero
		if not known_values.has(skill_id):
			Characters.set_skill_value(entity_id, skill_id, definition.base_success_rate)
			result["values_added"] += 1

		# 2. INSTANCIA después
		if not Skills.has_skill(entity_id, skill_id):
			if Skills.ensure_skill_instance(entity_id, skill_id):
				result["instances_added"] += 1

	print("[SkillMaterializer] '%s': +%d valores, +%d instancias" % [
		entity_id, result["values_added"], result["instances_added"]])
	return result


# ============================================
# Spike 28d — Técnicas
# ============================================

## Diferencia entre el valor del arma y el valor con el que se aprende una técnica.
const TECHNIQUE_VALUE_PENALTY: int = 10


## Una técnica es una habilidad que depende de una habilidad de arma (o de Arrojar).
static func is_technique(definition: SkillDefinition) -> bool:
	return definition != null and definition.weapon_skill_id != ""


## Valor con el que se aprende: técnicas, el del arma − 10; el resto, su base.
static func initial_value_for(entity_id: String, definition: SkillDefinition) -> int:
	if definition == null:
		return 0
	if not is_technique(definition):
		return definition.base_success_rate
	return maxi(Characters.get_skill_value(entity_id, definition.weapon_skill_id) - TECHNIQUE_VALUE_PENALTY, 0)


## Registra el kit inicial de un aliado: habilidades normales, generales y, por último,
## las técnicas del kit cuyo arma domina. Las demás se quedan sin instancia, sin valor y
## fuera del loadout. Sustituye a register_entity_skills() + materialize().
static func register_kit(entity_id: String, skill_ids: Array) -> void:
	var basic: Array = []
	var techniques: Array[String] = []
	for skill_id: Variant in skill_ids:
		var definition: SkillDefinition = Skills.get_skill_definition(str(skill_id))
		if is_technique(definition):
			techniques.append(str(skill_id))
		else:
			basic.append(str(skill_id))

	# Ojo: register_entity_skills([]) registraría el catálogo entero.
	if basic.is_empty():
		basic = ["skill.attack.light"]
	Skills.register_entity_skills(entity_id, basic)
	materialize(entity_id)

	for skill_id: String in techniques:
		var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
		var missing: Array[String] = Skills.get_missing_prerequisites(entity_id, skill_id)
		if missing.is_empty() and Skills.ensure_skill_instance(entity_id, skill_id):
			if Characters.get_skill_value(entity_id, skill_id) <= 0:
				Characters.set_skill_value(entity_id, skill_id, initial_value_for(entity_id, definition))
		else:
			Characters.remove_skill_value(entity_id, skill_id)
			_clear_from_loadout(entity_id, skill_id)
			print("[SkillMaterializer] '%s' no aprende '%s' — falta %s" % [entity_id, skill_id, str(missing)])


static func _clear_from_loadout(entity_id: String, skill_id: String) -> void:
	var state: CharacterState = Characters.get_character_state(entity_id)
	if state == null:
		return
	for slot_id: String in LoadoutState.SKILL_SLOTS:
		if state.loadout.get_skill(slot_id) == skill_id:
			state.loadout.clear_slot(slot_id)

