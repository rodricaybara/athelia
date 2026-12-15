class_name CharacterBuilder
extends RefCounted

## CharacterBuilder — Spike 30b. Da de alta un personaje a partir de una selección de
## creación: atributos, habilidades, técnicas, loadout, objetos, equipo y riqueza.
## El cálculo es de CreationCalculator y el reparto de CreationOutfitter; aquí solo se
## aplica con las APIs públicas de cada sistema. La aventura se aplica aparte
## (AdventureStarter).

## Acciones que tiene todo personaje, además de las técnicas elegidas y las generales.
const BASIC_SKILLS: Array[String] = ["skill.attack.light", "skill.combat.dodge"]
const LIGHT_ATTACK: String = "skill.attack.light"
## Huecos de ataque que ocupan las técnicas (el primero es del Ataque ligero).
const TECHNIQUE_SLOTS: Array[String] = ["attack_2", "attack_3", "attack_4"]


## Calcula sin crear nada: {calculation, outfit, culture}. {} si no existe la cultura.
static func preview(attributes: Dictionary, selection: Dictionary) -> Dictionary:
	var culture: CultureDefinition = CultureDefinition.load_culture(str(selection.get("culture_id", "")))
	if culture == null:
		return {}
	var catalog: Dictionary = CreationCatalog.build()
	var calculation: Dictionary = CreationCalculator.calculate(culture, catalog, attributes, selection)
	var outfit: Dictionary = CreationOutfitter.plan(culture, selection, calculation,
			CreationCatalog.build_items(culture), catalog["techniques"])
	return {"calculation": calculation, "outfit": outfit, "culture": culture}


## Crea la entidad. Valida todo antes de tocar nada; devuelve false sin crear si algo falla.
static func create(entity_id: String, definition_id: String, character_name: String,
		attributes: Dictionary, selection: Dictionary) -> bool:
	if Characters.has_entity(entity_id):
		push_warning("[CharacterBuilder] '%s' ya registrado — no se recrea" % entity_id)
		return false
	var plan: Dictionary = preview(attributes, selection)
	if plan.is_empty():
		return false
	var culture: CultureDefinition = plan["culture"]
	var errors: Array[String] = CreationCalculator.get_selection_errors(
			culture, CreationCatalog.build(), attributes, selection)
	if not errors.is_empty():
		push_error("[CharacterBuilder] selección incompleta: %s" % str(errors))
		return false
	var outfit: Dictionary = plan["outfit"]
	for item_id: String in outfit["items"]:
		if not Items.has_item(item_id):
			push_error("[CharacterBuilder] objeto desconocido: %s" % item_id)
			return false
	if not Characters.register_entity(entity_id, definition_id):
		return false

	# Resources antes que los atributos: cambiar un atributo recalcula los máximos.
	Resources.register_entity(entity_id)
	for attribute_id: String in attributes:
		Characters.set_base_attribute(entity_id, attribute_id, float(attributes[attribute_id]))
	Resources.restore_resource(entity_id, "health")
	Resources.restore_resource(entity_id, "stamina")

	_apply_skills(entity_id, selection, plan["calculation"])
	_apply_outfit(entity_id, outfit)

	Characters.set_character_name(entity_id, character_name)
	Characters.set_background(entity_id, culture.id, str(selection.get("origin_id", "")),
			str(selection.get("profession_id", "")))
	return true


static func _apply_skills(entity_id: String, selection: Dictionary, calculation: Dictionary) -> void:
	var values: Dictionary = calculation["values"]
	for skill_id: String in values:
		Characters.set_skill_value(entity_id, skill_id, int(values[skill_id]))
	var light: SkillDefinition = Skills.get_skill_definition(LIGHT_ATTACK)
	if light != null:
		Characters.set_skill_value(entity_id, LIGHT_ATTACK, light.base_success_rate)

	Skills.register_entity_skills(entity_id, BASIC_SKILLS.duplicate())
	SkillMaterializer.materialize(entity_id)

	var technique_values: Dictionary = {}
	for option: Dictionary in calculation["technique_options"]:
		technique_values[option["skill_id"]] = option["value"]
	var state: CharacterState = Characters.get_character_state(entity_id)
	var slot: int = 0
	for technique_id: Variant in selection.get("techniques", []):
		var skill_id: String = str(technique_id)
		if not Skills.ensure_skill_instance(entity_id, skill_id):
			continue
		Characters.set_skill_value(entity_id, skill_id, int(technique_values.get(skill_id, 0)))
		if slot < TECHNIQUE_SLOTS.size():
			state.loadout.assign_skill(TECHNIQUE_SLOTS[slot], skill_id)
			slot += 1


static func _apply_outfit(entity_id: String, outfit: Dictionary) -> void:
	Equipment.register_entity(entity_id)
	Inventory.register_entity(entity_id)
	for item_id: String in outfit["items"]:
		Inventory.add_item(entity_id, item_id, 1)
	for item_id: String in outfit["equipped"]:
		Equipment.equip_item(entity_id, item_id)
	Resources.set_resource(entity_id, "gold", float(outfit["wealth"]))
