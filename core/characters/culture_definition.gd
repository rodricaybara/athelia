class_name CultureDefinition
extends RefCounted

## CultureDefinition — Spike 30a. Datos de creación de una cultura (orígenes, experiencias
## de infancia y profesiones), leídos de res://data/cultures/<id>.json.
## Solo describe: el cálculo está en CreationCalculator. Añadir una cultura = añadir su JSON
## y sus textos (claves CC_* de localization/character_creation.csv).

const CULTURES_DIR: String = "res://data/cultures/"
const SUPPORTED_SCHEMA: int = 1

var id: String = ""
var name_key: String = ""
## Puntos que suma cada punto de multiplicador de profesión.
var profession_step: int = 0
## Valor mínimo del arma de la iniciación.
var initiation_weapon_floor: int = 0
## {habilidad de arma: item_id} que recibe quien la domina o la elige (Spike 30b).
var weapon_items: Dictionary = {}
## [{id, name_key, primary_bonus, secondary_bonus, by_origin?, weapon?}], en orden.
var stages: Array[Dictionary] = []
## [{id, name_key}]
var origins: Array[Dictionary] = []
## [{id, stage, origin?, name_key, skills: [principal, secundaria]}]
var experiences: Array[Dictionary] = []
## [{id, name_key, wealth, equipment: [item_id], profession_weapon?, multipliers,
##   weapon_choices? (opciones: {id, skill, multiplier, item?}), techniques: {count, options | all_dominated}}]
var professions: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> CultureDefinition:
	var culture := new()
	culture.id = str(data.get("id", ""))
	culture.name_key = str(data.get("name_key", ""))
	culture.profession_step = int(data.get("profession_step", 0))
	culture.initiation_weapon_floor = int(data.get("initiation_weapon_floor", 0))
	culture.weapon_items = data.get("weapon_items", {})
	culture.stages = _dictionaries(data.get("stages", []))
	culture.origins = _dictionaries(data.get("origins", []))
	culture.experiences = _dictionaries(data.get("experiences", []))
	culture.professions = _dictionaries(data.get("professions", []))
	return culture


## Lee una cultura. Devuelve null (con push_error) si no existe o el JSON es inválido.
static func load_culture(culture_id: String) -> CultureDefinition:
	var path: String = "%s%s.json" % [CULTURES_DIR, culture_id]
	if not FileAccess.file_exists(path):
		push_error("[CultureDefinition] No existe %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[CultureDefinition] JSON inválido: %s" % path)
		return null
	var data: Dictionary = parsed
	if int(data.get("schema_version", 0)) != SUPPORTED_SCHEMA:
		push_warning("[CultureDefinition] schema_version inesperada en %s" % path)
	return from_dict(data)


static func list_culture_ids() -> Array[String]:
	var ids: Array[String] = []
	var dir: DirAccess = DirAccess.open(CULTURES_DIR)
	if dir == null:
		return ids
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "json":
			ids.append(file_name.get_basename())
	ids.sort()
	return ids


func get_stage(stage_id: String) -> Dictionary:
	return _find(stages, stage_id)


func get_experience(experience_id: String) -> Dictionary:
	return _find(experiences, experience_id)


func get_profession(profession_id: String) -> Dictionary:
	return _find(professions, profession_id)


func has_origin(origin_id: String) -> bool:
	return not _find(origins, origin_id).is_empty()


## Experiencias de una etapa; en las etapas "by_origin", solo las del origen.
func get_stage_experiences(stage_id: String, origin_id: String = "") -> Array[Dictionary]:
	var by_origin: bool = bool(get_stage(stage_id).get("by_origin", false))
	var result: Array[Dictionary] = []
	for experience: Dictionary in experiences:
		if str(experience.get("stage", "")) != stage_id:
			continue
		if by_origin and str(experience.get("origin", "")) != origin_id:
			continue
		result.append(experience)
	return result


static func _find(list: Array[Dictionary], entry_id: String) -> Dictionary:
	for entry: Dictionary in list:
		if str(entry.get("id", "")) == entry_id:
			return entry
	return {}


static func _dictionaries(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for entry: Variant in value:
			if typeof(entry) == TYPE_DICTIONARY:
				result.append(entry)
	return result
