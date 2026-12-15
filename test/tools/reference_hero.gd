extends RefCounted

## Protagonista fijo para el banco y las pruebas (Spike 30b): el «héroe de pruebas» anterior a
## la creación por profesiones. Sus datos están en el bloque reference_player de
## test/tools/data/combat_scenarios.json. Se usa con preload (sin class_name).

const DATA_PATH: String = "res://test/tools/data/combat_scenarios.json"


static func data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return (parsed as Dictionary).get("reference_player", {})


static func skills() -> Array:
	return data().get("skills", [])


## Solo valores y loadout, sobre una entidad ya registrada en Characters.
static func apply_values(entity_id: String, reference: Dictionary = {}) -> void:
	var hero: Dictionary = reference if not reference.is_empty() else data()
	var values: Dictionary = hero.get("skill_values", {})
	for skill_id: String in values:
		Characters.set_skill_value(entity_id, skill_id, int(values[skill_id]))
	Characters.get_character_state(entity_id).loadout.apply_defaults(hero.get("loadout", {}))


## Valores, loadout y kit registrado.
static func apply_skills(entity_id: String, reference: Dictionary = {}) -> void:
	var hero: Dictionary = reference if not reference.is_empty() else data()
	apply_values(entity_id, hero)
	# Como en la creación: generales, armas y las técnicas cuyo arma domina (Spike 28d).
	SkillMaterializer.register_kit(entity_id, hero.get("skills", []))


## El personaje completo, con la aventura aplicada entre los atributos y su equipo.
static func create(entity_id: String, reference: Dictionary, adventure_id: String) -> void:
	Characters.register_entity(entity_id, str(reference.get("definition", "player_new")))
	Resources.register_entity(entity_id)   # antes de tocar atributos
	var attributes: Dictionary = reference.get("attributes", {})
	for attribute_id: String in attributes:
		Characters.set_base_attribute(entity_id, attribute_id, float(attributes[attribute_id]))
	Resources.restore_resource(entity_id, "health")
	Resources.restore_resource(entity_id, "stamina")
	apply_skills(entity_id, reference)
	Resources.set_resource(entity_id, "gold", float(reference.get("gold", 0)))
	Equipment.register_entity(entity_id)
	Inventory.register_entity(entity_id)
	AdventureStarter.apply(adventure_id)
	for item_id: Variant in reference.get("items", []):
		Inventory.add_item(entity_id, str(item_id), 1)
	for item_id: Variant in reference.get("gear", []):
		Inventory.add_item(entity_id, str(item_id), 1)
		Equipment.equip_item(entity_id, str(item_id))
