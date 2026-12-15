class_name CreationCatalog
extends RefCounted

## CreationCatalog — Spike 30a. Reúne lo que CreationCalculator necesita de las habilidades:
## base y característica (skill_areas.json + SkillDefinition) y requisitos de las técnicas.
## Es la única pieza que mira el catálogo de Skills; la calculadora no depende de él.


static func build() -> Dictionary:
	var skills: Dictionary = {}
	for area: Dictionary in SkillMaterializer.load_areas():
		if not bool(area.get("materialize", false)):
			continue
		for entry: Variant in area.get("skills", []):
			var skill_id: String = str((entry as Dictionary).get("skill_id", ""))
			var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
			if definition == null:
				continue
			# La característica es la del área; las armas la declaran por habilidad.
			var attribute_id: String = str((entry as Dictionary).get("attribute", area.get("attribute", "")))
			skills[skill_id] = {"base": definition.base_success_rate, "attribute": attribute_id}

	var ids: Array = Skills.list_skills()
	ids.sort()
	var techniques: Dictionary = {}
	for skill_id: Variant in ids:
		var definition: SkillDefinition = Skills.get_skill_definition(str(skill_id))
		# La magia queda fuera: sin arma (ni Arrojar) no hay técnica.
		if not SkillMaterializer.is_technique(definition):
			continue
		techniques[str(skill_id)] = {
			"weapon_skill_id": definition.weapon_skill_id,
			"requirements": definition.prerequisite_requirements.duplicate(),
			"requires_weapon": definition.requires_weapon,
		}
	return {"skills": skills, "techniques": techniques}


## Spike 30b — lo que CreationOutfitter necesita de los objetos que puede repartir la cultura.
static func build_items(culture: CultureDefinition) -> Dictionary:
	var ids: Array = culture.weapon_items.values()
	for profession: Dictionary in culture.professions:
		ids.append_array(profession.get("equipment", []))
		for choice: Dictionary in profession.get("weapon_choices", []):
			for option: Dictionary in choice.get("options", []):
				ids.append(str(option.get("item", "")))
	var result: Dictionary = {}
	for item_id: Variant in ids:
		if str(item_id) == "" or result.has(str(item_id)) or not Items.has_item(str(item_id)):
			continue
		var definition: ItemDefinition = Items.get_item(str(item_id))
		var slot: String = ""
		if definition.item_type == "EQUIPMENT":
			if not definition.weapon_skill_id.is_empty():
				slot = CreationOutfitter.WEAPON_SLOT
			else:
				for tag: String in [CreationOutfitter.SHIELD_SLOT, "head", "body"]:
					if tag in definition.tags:
						slot = tag
						break
		result[str(item_id)] = {
			"slot": slot,
			"weapon_skill_id": definition.weapon_skill_id,
			"damage": definition.weapon_damage,
			"two_handed": definition.two_handed,
		}
	return result
