class_name CreationOutfitter
extends RefCounted

## CreationOutfitter — Spike 30b. Qué objetos lleva un personaje recién creado, cuáles
## salen puestos y con cuánto dinero. PURO, como CreationCalculator: todo entra por parámetro.
##
## Armas (diseño §5):
##   - una por cada habilidad de arma dominada o elegida en la profesión;
##   - el arma propia de una opción (jabalina) solo si se eligió esa opción;
##   - las que traiga el equipo de la profesión (cayado, arpón, martillo…).
## Se equipa la de mayor porcentaje entre las que dejan usar alguna técnica elegida.
##
## items       {item_id: {slot: String, weapon_skill_id: String, damage: float, two_handed: bool}}
##             slot: "weapon", "shield", "head", "body" o "" (no se equipa)
## techniques  catalog["techniques"] más requires_weapon
## result      lo que devuelve CreationCalculator.calculate()

const WEAPON_SLOT: String = "weapon"
const SHIELD_SLOT: String = "shield"


## Devuelve {items: [item_id], equipped: [item_id], wealth: int}. El arma equipada va la
## primera de «equipped»; «items» no repite.
static func plan(culture: CultureDefinition, selection: Dictionary, result: Dictionary,
		items: Dictionary, techniques: Dictionary) -> Dictionary:
	var profession: Dictionary = culture.get_profession(str(selection.get("profession_id", "")))
	var carried: Array[String] = []
	var values: Dictionary = result.get("values", {})
	var chosen: Array[Dictionary] = CreationCalculator.get_chosen_options(profession, selection.get("choices", {}))

	for skill_id: String in culture.weapon_items:
		var dominated: bool = int(values.get(skill_id, 0)) >= culture.initiation_weapon_floor
		var taught: bool = chosen.any(func(option: Dictionary) -> bool: return str(option.get("skill", "")) == skill_id)
		if dominated or taught:
			_add(carried, str(culture.weapon_items[skill_id]))
	for option: Dictionary in chosen:
		_add(carried, str(option.get("item", "")))
	for item_id: Variant in profession.get("equipment", []):
		_add(carried, str(item_id))

	var equipped: Array[String] = []
	var weapon_id: String = _pick_weapon(carried, result, selection, profession, items, techniques)
	_add(equipped, weapon_id)
	var two_handed: bool = bool(items.get(weapon_id, {}).get("two_handed", false))
	for item_id: String in carried:
		var slot: String = str(items.get(item_id, {}).get("slot", ""))
		if slot == "" or slot == WEAPON_SLOT or (slot == SHIELD_SLOT and two_handed):
			continue
		equipped.append(item_id)

	return {"items": carried, "equipped": equipped, "wealth": int(profession.get("wealth", 0))}


static func _pick_weapon(carried: Array[String], result: Dictionary, selection: Dictionary,
		profession: Dictionary, items: Dictionary, techniques: Dictionary) -> String:
	var weapons: Array[String] = []
	for item_id: String in carried:
		if str(items.get(item_id, {}).get("slot", "")) == WEAPON_SLOT:
			weapons.append(item_id)

	# Las técnicas sin requisito de arma (Lanzar piedra) no obligan a nada.
	var needed: Array[String] = []
	for technique_id: Variant in selection.get("techniques", []):
		var technique: Dictionary = techniques.get(str(technique_id), {})
		if bool(technique.get("requires_weapon", true)):
			needed.append(str(technique.get("weapon_skill_id", "")))
	var usable: Array[String] = []
	for item_id: String in weapons:
		if needed.is_empty() or str(items[item_id].get("weapon_skill_id", "")) in needed:
			usable.append(item_id)
	if usable.is_empty():
		usable = weapons

	var best: String = ""
	var best_score: Array = []
	for item_id: String in usable:
		var skill_id: String = str(items[item_id].get("weapon_skill_id", ""))
		# Orden: porcentaje, arma de la iniciación, daño, arma propia de la profesión.
		var score: Array = [
			int(result.get("values", {}).get(skill_id, 0)),
			1 if skill_id == str(result.get("initiation_weapon", "")) else 0,
			float(items[item_id].get("damage", 0.0)),
			1 if item_id == str(profession.get("profession_weapon", "")) else 0,
		]
		if best.is_empty() or score > best_score:
			best = item_id
			best_score = score
	return best


static func _add(list: Array[String], item_id: String) -> void:
	if item_id != "" and not item_id in list:
		list.append(item_id)
