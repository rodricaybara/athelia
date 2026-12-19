extends RefCounted

## Héroes del banco por profesión (Spike 30d). SOLO PRUEBAS; se usa con preload (sin class_name).
## Crea al personaje con CharacterBuilder, igual que la pantalla de creación, y aplica la
## aventura. Los datos (atributos, elecciones fijas, preferencias de técnicas) están en
## test/tools/data/creation_bank.json.

const DATA_PATH: String = "res://test/tools/data/creation_bank.json"
const LIGHT: String = "skill.attack.light"


static func data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return parsed if parsed is Dictionary else {}


static func hero_ids() -> Array:
	return (data().get("heroes", {}) as Dictionary).keys()


## {attributes, selection, policy, techniques, weapon}. `weapon` (M-2C.1a) es el arma que el héroe
## equipa además del equipo de su profesión ("" = la que le pone CharacterBuilder). serie "a" = solo técnicas anteriores a la 29
## (pesado y golpe de poder); serie "b" = todas las técnicas elegidas.
static func plan(hero_id: String, series: String) -> Dictionary:
	var bank: Dictionary = data()
	var hero: Dictionary = (bank.get("heroes", {}) as Dictionary).get(hero_id, {})
	if hero.is_empty():
		return {}
	var attributes: Dictionary = (bank["attributes"] as Dictionary)[str(hero.get("attributes", "standard"))]
	var selection: Dictionary = (bank["common"] as Dictionary).duplicate(true)
	selection["initiation_id"] = hero["initiation_id"]
	selection["profession_id"] = hero["profession_id"]
	selection["choices"] = (hero["choices"] as Dictionary).duplicate()
	selection["techniques"] = []

	var preferred: Array = bank["techniques_a"] if series == "a" else hero["techniques_b"]
	var preview: Dictionary = CharacterBuilder.preview(attributes, selection)
	var calculation: Dictionary = preview["calculation"]
	var chosen: Array = CreationCalculator.pick_techniques(calculation["technique_options"], preferred,
			int(calculation["technique_count"]))
	selection["techniques"] = chosen

	var order: Array = []
	if series == "a":
		order = (bank["policy_a"] as Array).duplicate()
	else:
		for technique: Variant in chosen:
			order.append(technique)
		order.append(LIGHT)
	return {"attributes": attributes, "selection": selection, "techniques": chosen,
			"policy": {"attack_order": order}, "weapon": str(hero.get("weapon", ""))}


static func create(entity_id: String, hero_plan: Dictionary, adventure_id: String) -> bool:
	if not CharacterBuilder.create(entity_id, "player_new", "Banco", hero_plan["attributes"], hero_plan["selection"]):
		return false
	AdventureStarter.apply(adventure_id)
	return true
