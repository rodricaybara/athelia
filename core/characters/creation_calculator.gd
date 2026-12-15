class_name CreationCalculator
extends RefCounted

## CreationCalculator — Spike 30a. Habilidades y técnicas de un personaje a partir de una
## selección de creación. PURA: no lee autoloads, ficheros ni interfaz; todo entra por parámetro.
##
##   valor = base + (característica − 10) + infancia + profesión   (una sola vez)
##   mínimo 1, sin máximo; después, el arma de la iniciación sube hasta su mínimo (30).
##
## catalog (ver CreationCatalog.build()):
##   skills     {skill_id: {base: int, attribute: String}}   habilidades que reciben valor
##   techniques {skill_id: {weapon_skill_id: String, requirements: {skill_id: int}}}
##
## selection (todas las claves son opcionales: una selección a medias suma lo que haya):
##   {origin_id, childhood_id, apprenticeship_id, initiation_id, profession_id,
##    choices: {choice_id: option_id}, techniques: [skill_id]}

const ATTRIBUTE_PIVOT: int = 10
const MINIMUM_VALUE: int = 1
const TECHNIQUE_VALUE_PENALTY: int = SkillMaterializer.TECHNIQUE_VALUE_PENALTY

## Clave de la selección que guarda la experiencia de cada etapa.
const STAGE_SELECTION_KEY: String = "%s_id"


## Devuelve:
##   values                  {skill_id: int}
##   breakdown               {skill_id: {base, attribute, <etapa>…, profession, floor}}
##   initiation_weapon       skill_id ("" si aún no hay iniciación)
##   profession_weapons      [skill_id] armas dominables que da la profesión (fijas y elegidas)
##   technique_count         técnicas a elegir
##   technique_options       [{skill_id, value}] solo de armas dominadas, sin repetir
static func calculate(culture: CultureDefinition, catalog: Dictionary,
		attributes: Dictionary, selection: Dictionary) -> Dictionary:
	var skills: Dictionary = catalog.get("skills", {})
	var breakdown: Dictionary = {}
	for skill_id: String in skills:
		var entry: Dictionary = skills[skill_id]
		var attribute_id: String = str(entry.get("attribute", ""))
		var modifier: int = 0
		if attributes.has(attribute_id):
			modifier = roundi(float(attributes[attribute_id])) - ATTRIBUTE_PIVOT
		var parts: Dictionary = {"base": int(entry.get("base", 0)), "attribute": modifier,
				"profession": 0, "floor": 0}
		for stage: Dictionary in culture.stages:
			parts[str(stage.get("id", ""))] = 0
		breakdown[skill_id] = parts

	var initiation_weapon: String = _apply_experiences(culture, selection, breakdown)
	var profession: Dictionary = culture.get_profession(str(selection.get("profession_id", "")))
	var multipliers: Dictionary = get_multipliers(profession, selection.get("choices", {}))
	for skill_id: String in multipliers:
		if breakdown.has(skill_id):
			breakdown[skill_id]["profession"] = int(multipliers[skill_id]) * culture.profession_step

	var values: Dictionary = {}
	for skill_id: String in breakdown:
		var total: int = 0
		for part: int in (breakdown[skill_id] as Dictionary).values():
			total += part
		values[skill_id] = maxi(total, MINIMUM_VALUE)

	if values.has(initiation_weapon) and int(values[initiation_weapon]) < culture.initiation_weapon_floor:
		breakdown[initiation_weapon]["floor"] = culture.initiation_weapon_floor - int(values[initiation_weapon])
		values[initiation_weapon] = culture.initiation_weapon_floor

	var technique_data: Dictionary = profession.get("techniques", {})
	var count: int = int(technique_data.get("count", 0))
	return {
		"values": values,
		"breakdown": breakdown,
		"initiation_weapon": initiation_weapon,
		"profession_weapons": _profession_weapons(profession, selection.get("choices", {})),
		"technique_count": count,
		"technique_options": _technique_options(catalog, technique_data, values, initiation_weapon),
	}


## Multiplicadores de la profesión con las opciones de arma ya sumadas.
static func get_multipliers(profession: Dictionary, choices: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var fixed: Dictionary = profession.get("multipliers", {})
	for skill_id: String in fixed:
		result[skill_id] = int(fixed[skill_id])
	for option: Dictionary in get_chosen_options(profession, choices):
		var skill_id: String = str(option.get("skill", ""))
		result[skill_id] = int(result.get(skill_id, 0)) + int(option.get("multiplier", 0))
	return result


## Lo que falta o sobra para que la selección sea un personaje completo. [] = válida.
static func get_selection_errors(culture: CultureDefinition, catalog: Dictionary,
		attributes: Dictionary, selection: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var origin_id: String = str(selection.get("origin_id", ""))
	if not culture.has_origin(origin_id):
		errors.append("origin_id")
	for stage: Dictionary in culture.stages:
		var key: String = STAGE_SELECTION_KEY % str(stage.get("id", ""))
		var chosen: String = str(selection.get(key, ""))
		var allowed: Array = culture.get_stage_experiences(str(stage.get("id", "")), origin_id).map(
				func(experience: Dictionary) -> String: return str(experience.get("id", "")))
		if not chosen in allowed:
			errors.append(key)
	var profession: Dictionary = culture.get_profession(str(selection.get("profession_id", "")))
	if profession.is_empty():
		errors.append("profession_id")
		return errors
	var choices: Dictionary = selection.get("choices", {})
	if get_chosen_options(profession, choices).size() != (profession.get("weapon_choices", []) as Array).size():
		errors.append("choices")

	var result: Dictionary = calculate(culture, catalog, attributes, selection)
	var options: Array = (result["technique_options"] as Array).map(
			func(option: Dictionary) -> String: return str(option["skill_id"]))
	var seen: Array = []
	for skill_id: Variant in selection.get("techniques", []):
		if str(skill_id) in options and not str(skill_id) in seen:
			seen.append(str(skill_id))
	var chosen_count: int = (selection.get("techniques", []) as Array).size()
	if seen.size() != chosen_count or chosen_count != int(result["technique_count"]):
		errors.append("techniques")
	return errors


## Hasta `count` técnicas: primero las preferidas que estén disponibles y, si faltan, las
## demás en el orden de las opciones.
static func pick_techniques(options: Array, preferred: Array, count: int) -> Array[String]:
	var available: Array[String] = []
	for option: Dictionary in options:
		available.append(str(option.get("skill_id", "")))
	var picked: Array[String] = []
	for skill_id: Variant in preferred + available:
		if picked.size() >= count:
			break
		if str(skill_id) in available and not str(skill_id) in picked:
			picked.append(str(skill_id))
	return picked


## Suma las bonificaciones de infancia. Devuelve el arma de la iniciación.
static func _apply_experiences(culture: CultureDefinition, selection: Dictionary, breakdown: Dictionary) -> String:
	var initiation_weapon: String = ""
	for stage: Dictionary in culture.stages:
		var stage_id: String = str(stage.get("id", ""))
		var experience: Dictionary = culture.get_experience(str(selection.get(STAGE_SELECTION_KEY % stage_id, "")))
		if experience.is_empty() or str(experience.get("stage", "")) != stage_id:
			continue
		var skill_ids: Array = experience.get("skills", [])
		var bonuses: Array = [int(stage.get("primary_bonus", 0)), int(stage.get("secondary_bonus", 0))]
		for i: int in mini(skill_ids.size(), bonuses.size()):
			var skill_id: String = str(skill_ids[i])
			if breakdown.has(skill_id):
				breakdown[skill_id][stage_id] = int(breakdown[skill_id][stage_id]) + int(bonuses[i])
		if bool(stage.get("weapon", false)) and not skill_ids.is_empty():
			initiation_weapon = str(skill_ids[0])
	return initiation_weapon


static func get_chosen_options(profession: Dictionary, choices: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for choice: Dictionary in profession.get("weapon_choices", []):
		var wanted: String = str(choices.get(str(choice.get("id", "")), ""))
		for option: Dictionary in choice.get("options", []):
			if str(option.get("id", "")) == wanted:
				result.append(option)
				break
	return result


## Armas que la profesión enseña: las habilidades de arma fijas y las elegidas en sus
## opciones (Arrojar solo cuenta si se eligió en una opción).
static func _profession_weapons(profession: Dictionary, choices: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for skill_id: String in profession.get("multipliers", {}):
		if skill_id.begins_with("skill.weapon."):
			result.append(skill_id)
	for option: Dictionary in get_chosen_options(profession, choices):
		var skill_id: String = str(option.get("skill", ""))
		if not skill_id in result:
			result.append(skill_id)
	return result


static func _technique_options(catalog: Dictionary, technique_data: Dictionary,
		values: Dictionary, initiation_weapon: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if technique_data.is_empty():
		return result
	var techniques: Dictionary = catalog.get("techniques", {})
	var wanted: Array = technique_data.get("options", [])
	if bool(technique_data.get("all_dominated", false)):
		wanted = techniques.keys()
	var added: Array[String] = []
	for skill_id: Variant in wanted:
		_add_technique(result, added, str(skill_id), techniques, values)
	# Si no llegan, se completa con las del arma de la iniciación.
	if result.size() < int(technique_data.get("count", 0)):
		for skill_id: String in techniques:
			if str(techniques[skill_id].get("weapon_skill_id", "")) == initiation_weapon:
				_add_technique(result, added, skill_id, techniques, values)
	return result


static func _add_technique(result: Array[Dictionary], added: Array[String], skill_id: String,
		techniques: Dictionary, values: Dictionary) -> void:
	if skill_id in added or not techniques.has(skill_id):
		return
	var technique: Dictionary = techniques[skill_id]
	var requirements: Dictionary = technique.get("requirements", {})
	for required_id: String in requirements:
		if int(values.get(required_id, 0)) < int(requirements[required_id]):
			return
	var weapon_value: int = int(values.get(str(technique.get("weapon_skill_id", "")), 0))
	added.append(skill_id)
	result.append({"skill_id": skill_id, "value": maxi(weapon_value - TECHNIQUE_VALUE_PENALTY, 0)})
