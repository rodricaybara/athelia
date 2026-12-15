extends Node

## Spike 30 — creación por profesiones. Una sección por «Acepta» de cada fase.
## Ejecutar: godot --headless --path . res://test/test_spike30_creacion.tscn
##
## 30a: datos de la cultura bárbara y calculadora pura.
## 30b: objetos, reparto de equipo, alta, guardado y aventura.

const ONE: String = "skill.weapon.one_handed"
const TWO: String = "skill.weapon.two_handed"
const PRO: String = "skill.weapon.projectile"
const THROW: String = "skill.general.throw"
const ATTRIBUTE_IDS: Array[String] = ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]

## Sumas de multiplicadores del diseño: [generales, armas].
const PLAYER: String = "player"
const SAVE_SLOT: String = "test_spike30"
const SELECTIONS_PATH: String = "res://test/tools/data/creation_selections.json"
## Objetos nuevos aprobados: [daño de arma, armadura, precio].
const NEW_ITEMS: Dictionary = {
	"knife": [3, 0, 33], "hand_axe": [3, 0, 25], "hatchet": [3, 0, 25], "quarterstaff": [3, 0, 20],
	"harpoon": [4, 0, 20], "hammer": [3, 0, 100], "hard_leather_armor": [0, 2, 100],
	"cuirbouilli_armor": [0, 3, 225], "musical_instrument": [0, 0, 30], "craft_tools": [0, 0, 25],
	"snares": [0, 0, 10], "sickle": [0, 0, 5],
}

const SUMS: Dictionary = {
	"hunter": [23, 6], "herder": [23, 5], "fisher": [26, 2], "farmer": [25, 2],
	"warrior": [19, 6], "noble": [19, 6], "maker": [24, 1], "artist": [23, 1],
}

var _passed: int = 0
var _failed: int = 0
var _culture: CultureDefinition = null
var _catalog: Dictionary = {}


func _ready() -> void:
	print("\n=== Spike 30: creación por profesiones ===")
	await get_tree().process_frame
	_culture = CultureDefinition.load_culture("barbarian")
	_catalog = CreationCatalog.build()
	_check(_culture != null, "la cultura bárbara se carga")
	if _culture != null:
		_test_data()
		_test_texts()
		_test_multiplier_sums()
		_test_formula()
		_test_techniques()
		_test_all_combinations()
		_test_selection_errors()
		_test_items()
		_test_outfit()
		await _test_all_professions_start()
		_test_save_and_load()
	print("\n=== Spike 30: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ================================================================ 30a

func _test_data() -> void:
	print("\n-- Datos")
	_check("barbarian" in CultureDefinition.list_culture_ids(), "la cultura aparece en el catálogo de culturas")
	_check(_culture.origins.size() == 5, "5 orígenes")
	_check(_culture.experiences.size() == 21, "21 experiencias")
	_check(_culture.professions.size() == 8, "8 profesiones")
	_check(_culture.get_stage_experiences("childhood").size() == 3, "3 de niñez")
	_check(_culture.get_stage_experiences("initiation").size() == 3, "3 de iniciación")
	for origin: Dictionary in _culture.origins:
		_check(_culture.get_stage_experiences("apprenticeship", origin["id"]).size() == 3,
				"3 de aprendizaje para %s" % origin["id"])

	var unknown: Array[String] = []
	var skills: Dictionary = _catalog["skills"]
	for experience: Dictionary in _culture.experiences:
		for skill_id: String in experience["skills"]:
			if not skills.has(skill_id):
				unknown.append(skill_id)
	for profession: Dictionary in _culture.professions:
		for skill_id: String in profession["multipliers"]:
			if not skills.has(skill_id):
				unknown.append(skill_id)
		for choice: Dictionary in profession.get("weapon_choices", []):
			for option: Dictionary in choice["options"]:
				if not skills.has(option["skill"]):
					unknown.append(option["skill"])
		for skill_id: String in profession["techniques"].get("options", []):
			if not _catalog["techniques"].has(skill_id):
				unknown.append(skill_id)
	_check(unknown.is_empty(), "toda habilidad citada existe %s" % str(unknown))
	_check(skills.size() == 32, "32 habilidades reciben valor (hay %d)" % skills.size())
	_check(_catalog["techniques"].size() == 12, "12 técnicas (hay %d)" % _catalog["techniques"].size())


func _test_texts() -> void:
	print("\n-- Textos es/en")
	var keys: Array[String] = [_culture.name_key]
	for list: Array[Dictionary] in [_culture.stages, _culture.origins, _culture.experiences, _culture.professions]:
		for entry: Dictionary in list:
			keys.append(str(entry["name_key"]))
	for profession: Dictionary in _culture.professions:
		for choice: Dictionary in profession.get("weapon_choices", []):
			keys.append(str(choice["name_key"]))
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["es", "en"]:
		TranslationServer.set_locale(locale)
		var missing: Array = keys.filter(func(key: String) -> bool: return tr(key) == key)
		_check(missing.is_empty(), "textos en %s %s" % [locale, str(missing)])
	TranslationServer.set_locale(previous)


func _test_multiplier_sums() -> void:
	print("\n-- Sumas de multiplicadores")
	for profession: Dictionary in _culture.professions:
		var expected: Array = SUMS[profession["id"]]
		var ok: bool = true
		for choices: Dictionary in _choice_combinations(profession):
			var multipliers: Dictionary = CreationCalculator.get_multipliers(profession, choices)
			var total: int = 0
			for skill_id: String in multipliers:
				total += int(multipliers[skill_id])
			# Arrojar elegido como arma arrojadiza suma entre los generales, pero es un arma.
			ok = ok and total == int(expected[0]) + int(expected[1])
		var generals: int = 0
		for skill_id: String in profession["multipliers"]:
			if not skill_id.begins_with("skill.weapon."):
				generals += int(profession["multipliers"][skill_id])
		_check(ok and generals == int(expected[0]),
				"%s: %d + %d (generales %d)" % [profession["id"], expected[0], expected[1], generals])


func _test_formula() -> void:
	print("\n-- Cálculo")
	var average: Dictionary = _attributes(10)
	var hunter: Dictionary = {"profession_id": "hunter", "choices": {"ranged": "throw"}}
	_check(_value(average, hunter, THROW) == 61, "Cazador con Arrojar, DES 10 y sin infancia: 61")
	hunter["choices"] = {"ranged": "projectile"}
	_check(_value(average, hunter, PRO) == 34, "Cazador con Proyectil: 34")
	hunter["initiation_id"] = "init_hunt"
	_check(_value(average, hunter, PRO) == 54, "Cazador con Proyectil iniciado en él: 54")

	var infancy: Dictionary = {"childhood_id": "child_tracks", "origin_id": "subsistence",
			"apprenticeship_id": "traps", "initiation_id": "init_hunt"}
	_check(_value(average, infancy, "skill.exploration.track") == _base("skill.exploration.track") + 20,
			"Rastrear acumula niñez +10 y aprendizaje +10")
	_check(_value(average, infancy, "skill.exploration.search") == _base("skill.exploration.search") + 5,
			"la segunda habilidad suma +5")
	_check(_value(average, infancy, "skill.exploration.stealth") == _base("skill.exploration.stealth") + 10,
			"Deslizarse: aprendizaje +5 e iniciación +5")
	_check(_value(average, infancy, PRO) == 30, "el arma de la iniciación suma +20")

	var strong: Dictionary = _attributes(10)
	strong["strength"] = 16
	_check(_value(strong, {}, TWO) == 16, "2 manos usa FUE")
	_check(_value(strong, {}, ONE) == 10, "1 mano usa DES")
	_check(_value(strong, {}, "skill.exploration.lockpick") == _base("skill.exploration.lockpick"),
			"Forzar cerraduras usa DES")

	var weak: Dictionary = _attributes(3)
	var floored: Dictionary = {"initiation_id": "init_shield"}
	_check(_value(weak, floored, ONE) == 30, "el arma de la iniciación sube a 30")
	_check(_value(weak, floored, PRO) == 3, "las demás armas no suben")
	var lowest: Dictionary = _calculate(_attributes(1), {})
	_check(lowest["values"].values().all(func(v: int) -> bool: return v >= 1), "mínimo 1")
	_check(lowest["values"][ONE] == 1, "10 + (1 − 10) = 1")
	var clamped: Dictionary = CreationCalculator.calculate(_culture,
			{"skills": {"x": {"base": 0, "attribute": "dexterity"}}, "techniques": {}}, weak, {})
	_check(clamped["values"]["x"] == 1, "un resultado negativo queda en 1")
	_check(_value(_attributes(18), {"profession_id": "fisher"}, "skill.general.row") > _base("skill.general.row") + 30,
			"sin máximo en el cálculo")

	var parts: Dictionary = _calculate(weak, floored)["breakdown"][ONE]
	_check(parts["base"] == 10 and parts["attribute"] == -7 and parts["initiation"] == 20 and parts["floor"] == 7,
			"el desglose explica el valor %s" % str(parts))


func _test_techniques() -> void:
	print("\n-- Técnicas")
	var average: Dictionary = _attributes(10)
	# Granjero iniciado en Proyectil que elige 2 manos: ninguna de su lista está dominada.
	var farmer: Dictionary = _calculate(average,
			{"profession_id": "farmer", "choices": {"melee": "two_handed"}, "initiation_id": "init_hunt"})
	var ids: Array = farmer["technique_options"].map(func(o: Dictionary) -> String: return o["skill_id"])
	_check(ids.size() == 3 and ids.all(func(id: String) -> bool:
			return _catalog["techniques"][id]["weapon_skill_id"] == PRO),
			"la lista se completa con las del arma de la iniciación %s" % str(ids))

	var hunter: Dictionary = _calculate(average,
			{"profession_id": "hunter", "choices": {"ranged": "projectile"}, "initiation_id": "init_hunt"})
	var by_id: Dictionary = {}
	for option: Dictionary in hunter["technique_options"]:
		by_id[option["skill_id"]] = option["value"]
	_check(by_id.get("skill.attack.aimed_shot", -1) == hunter["values"][PRO] - 10, "empieza con arma − 10")
	_check(not by_id.has("skill.attack.bleeding_strike"), "1 mano a 22 no está dominada")
	_check(by_id.has("skill.attack.throw_rock"), "Lanzar piedra con Arrojar a 30")
	_check(hunter["technique_count"] == 2, "el Cazador elige 2")

	var warrior: Dictionary = _calculate(average, {"profession_id": "warrior",
			"choices": {"melee": "two_handed", "ranged": "throw"}, "initiation_id": "init_shield"})
	var warrior_ids: Array = warrior["technique_options"].map(func(o: Dictionary) -> String: return o["skill_id"])
	_check(warrior["technique_count"] == 3 and warrior_ids.size() == 9,
			"Guerrero con 1 mano, 2 manos y Arrojar: las 9 de sus armas (%d)" % warrior_ids.size())
	_check(warrior["profession_weapons"] == ([TWO, THROW] as Array[String]), "armas elegidas en la profesión")
	_check(_calculate(average, {"profession_id": "fisher"})["profession_weapons"] == ([ONE] as Array[String]),
			"Arrojar fijo no cuenta como arma de profesión")


func _test_all_combinations() -> void:
	print("\n-- Todas las combinaciones")
	var attribute_sets: Array[Dictionary] = [_attributes(3), _attributes(10), _attributes(18)]
	for high: String in ["strength", "dexterity"]:
		var mixed: Dictionary = _attributes(3)
		mixed[high] = 18
		attribute_sets.append(mixed)
	var checked: int = 0
	var short: Array[String] = []
	var not_mastered: Array[String] = []
	for profession: Dictionary in _culture.professions:
		for choices: Dictionary in _choice_combinations(profession):
			for initiation: Dictionary in _culture.get_stage_experiences("initiation"):
				for attributes: Dictionary in attribute_sets:
					var result: Dictionary = _calculate(attributes, {"profession_id": profession["id"],
							"choices": choices, "initiation_id": initiation["id"]})
					var options: Array = result["technique_options"]
					checked += 1
					if options.size() < int(result["technique_count"]):
						short.append("%s %s %s" % [profession["id"], str(choices), initiation["id"]])
					for option: Dictionary in options:
						var weapon: String = _catalog["techniques"][option["skill_id"]]["weapon_skill_id"]
						if int(result["values"][weapon]) < 30:
							not_mastered.append(option["skill_id"])
	_check(short.is_empty(), "siempre hay opciones suficientes (%d combinaciones) %s" % [checked, str(short)])
	_check(not_mastered.is_empty(), "solo se ofrecen técnicas de armas dominadas")


func _test_selection_errors() -> void:
	print("\n-- Selección completa")
	var average: Dictionary = _attributes(10)
	var selection: Dictionary = {"origin_id": "community_war", "childhood_id": "child_elders",
			"apprenticeship_id": "brawls", "initiation_id": "init_shield", "profession_id": "warrior",
			"choices": {"melee": "one_handed", "ranged": "projectile"},
			"techniques": ["skill.attack.feint", "skill.attack.bleeding_strike", "skill.attack.precise_thrust"]}
	var errors: Array[String] = CreationCalculator.get_selection_errors(_culture, _catalog, average, selection)
	_check(errors.is_empty(), "una selección completa no tiene errores %s" % str(errors))
	for case: Array in [
			["apprenticeship_id", "traps", "aprendizaje de otro origen"],
			["choices", {"melee": "one_handed"}, "falta una opción de arma"],
			["techniques", ["skill.attack.feint"], "faltan técnicas"],
			["techniques", ["skill.attack.feint", "skill.attack.feint", "skill.attack.feint"], "técnica repetida"],
			["origin_id", "", "sin origen"]]:
		var wrong: Dictionary = selection.duplicate(true)
		wrong[case[0]] = case[1]
		_check(not CreationCalculator.get_selection_errors(_culture, _catalog, average, wrong).is_empty(),
				"se rechaza: %s" % case[2])


# ================================================================ 30b

func _test_items() -> void:
	print("\n-- 30b: objetos")
	var previous: String = TranslationServer.get_locale()
	for item_id: String in NEW_ITEMS:
		var expected: Array = NEW_ITEMS[item_id]
		if not Items.has_item(item_id):
			_check(false, "%s existe" % item_id)
			continue
		var item: ItemDefinition = Items.get_item(item_id)
		var armor: float = 0.0
		for modifier: ModifierDefinition in item.get_modifiers_for_condition("equipped"):
			armor += modifier.value
		var texts: bool = true
		for locale: String in ["es", "en"]:
			TranslationServer.set_locale(locale)
			texts = texts and tr(item.name_key) != item.name_key and tr(item.description_key) != item.description_key
		_check(int(item.weapon_damage) == expected[0] and int(armor) == expected[1]
				and item.base_value == expected[2] and texts and not item.stackable,
				"%s: daño %d, armadura %d, precio %d, con texto" % [item_id, expected[0], expected[1], expected[2]])
	TranslationServer.set_locale(previous)


func _test_outfit() -> void:
	print("\n-- 30b: reparto de armas")
	var average: Dictionary = _attributes(10)

	var hunter: Dictionary = _selection("hunter")
	hunter["choices"] = {"ranged": "throw"}
	hunter["initiation_id"] = "init_hunt"
	hunter["techniques"] = ["skill.attack.aimed_shot", "skill.attack.throw_rock"]
	var outfit: Dictionary = CharacterBuilder.preview(average, hunter)["outfit"]
	_check("shortbow" in outfit["items"] and "javelin" in outfit["items"], "Cazador: arco (dominado) y jabalina (elegida)")
	_check(outfit["equipped"][0] == "shortbow", "con Tiro certero empuña el arco aunque Arrojar sea más alto")
	hunter["techniques"] = ["skill.attack.throw_rock"]
	_check(CharacterBuilder.preview(average, hunter)["outfit"]["equipped"][0] == "javelin",
			"solo Lanzar piedra no obliga: empuña la de mayor porcentaje")

	var warrior: Dictionary = _selection("warrior")
	warrior["choices"] = {"melee": "two_handed", "ranged": "projectile"}
	warrior["initiation_id"] = "init_split"
	warrior["techniques"] = ["skill.attack.heavy", "skill.attack.power_strike", "skill.attack.sweep"]
	outfit = CharacterBuilder.preview(average, warrior)["outfit"]
	_check(outfit["equipped"][0] == "great_axe", "Guerrero a dos manos empuña el hacha")
	_check("wooden_shield" in outfit["items"] and not "wooden_shield" in outfit["equipped"], "el escudo va a la mochila")
	_check("iron_helmet" in outfit["equipped"] and "hard_leather_armor" in outfit["equipped"], "casco y armadura puestos")
	_check("shortbow" in outfit["items"] and not "iron_sword" in outfit["items"], "arco (elegido); sin espada")

	outfit = CharacterBuilder.preview(average, _selection("fisher"))["outfit"]
	_check("iron_sword" in outfit["items"] and outfit["equipped"][0] == "harpoon", "Pescador: espada y arpón empatan, gana el arpón")

	var maker: Dictionary = _selection("maker")
	maker["initiation_id"] = "init_shield"
	maker["techniques"] = ["skill.attack.reckless_strike"]
	_check(CharacterBuilder.preview(average, maker)["outfit"]["equipped"][0] == "iron_sword",
			"Fabricante: entre dos armas de 1 mano, la de más daño")

	var herder: Dictionary = _selection("herder")
	herder["initiation_id"] = "init_hunt"
	herder["choices"] = {"ranged": "throw"}
	outfit = CharacterBuilder.preview(average, herder)["outfit"]
	_check(not "iron_sword" in outfit["items"] and outfit["equipped"][0] == "javelin", "Pastor sin espada: jabalina (la más alta)")


func _test_all_professions_start() -> void:
	print("\n-- 30b: la aventura empieza con las ocho profesiones")
	for profession: Dictionary in _culture.professions:
		var pid: String = profession["id"]
		var problems: Array[String] = []
		for value: int in [3, 10, 18]:
			var attributes: Dictionary = _attributes(value)
			var selection: Dictionary = _selection(pid)
			var plan: Dictionary = CharacterBuilder.preview(attributes, selection)
			var calculation: Dictionary = plan["calculation"]
			selection["techniques"] = CreationCalculator.pick_techniques(calculation["technique_options"],
					selection["techniques"], calculation["technique_count"])
			plan = CharacterBuilder.preview(attributes, selection)
			_clear_party()
			if not CharacterBuilder.create(PLAYER, "player_new", "Prueba", attributes, selection):
				problems.append("%d: no se crea" % value)
				continue
			AdventureStarter.apply("telmori")
			problems.append_array(_check_created(pid, selection, plan).map(
					func(text: String) -> String: return "%d: %s" % [value, text]))
			# Cada alta imprime ~100 líneas de log; el depurador del editor corta si
			# recibe más de ~32 KB por segundo ("output overflow"). Se espacian.
			await get_tree().create_timer(0.4).timeout
		_check(problems.is_empty(), "%s con características 3, 10 y 18 %s" % [pid, str(problems)])
	_clear_party()


func _check_created(pid: String, selection: Dictionary, plan: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var outfit: Dictionary = plan["outfit"]
	var values: Dictionary = plan["calculation"]["values"]
	for skill_id: String in values:
		if Characters.get_skill_value(PLAYER, skill_id) != mini(values[skill_id], 100):
			problems.append("valor de %s" % skill_id)
	for skill_id: String in _catalog["techniques"]:
		if Skills.has_skill(PLAYER, skill_id) != (skill_id in selection["techniques"]):
			problems.append("técnica %s" % skill_id)
	var loadout: LoadoutState = Characters.get_character_state(PLAYER).loadout
	var slots: Array = [loadout.get_skill("attack_2"), loadout.get_skill("attack_3"), loadout.get_skill("attack_4")]
	if loadout.get_skill("attack_1") != "skill.attack.light" or slots.filter(func(id: String) -> bool: return id != "") != selection["techniques"]:
		problems.append("loadout %s" % str(slots))
	for item_id: String in Inventory.get_inventory(PLAYER):
		if Inventory.get_item_quantity(PLAYER, item_id) != 1 or not item_id in outfit["items"]:
			problems.append("inventario %s" % item_id)
	if Inventory.get_inventory(PLAYER).size() != outfit["items"].size():
		problems.append("faltan objetos")
	if Equipment.get_equipped_item(PLAYER, "weapon") != outfit["equipped"][0]:
		problems.append("arma %s" % Equipment.get_equipped_item(PLAYER, "weapon"))
	var usable: bool = (selection["techniques"] as Array).any(func(id: String) -> bool:
			return Combat.get_weapon_block_reason(PLAYER, id) == "")
	if not usable:
		problems.append("ninguna técnica usable con el arma")
	if int(Resources.get_resource_amount(PLAYER, "gold")) != int(outfit["wealth"]):
		problems.append("riqueza")
	if Characters.get_background(PLAYER).get("profession_id") != pid:
		problems.append("profesión sin guardar")
	if not Party.get_party_members().has("companion_mira") or Equipment.get_equipped_item("companion_mira", "weapon") != "iron_sword":
		problems.append("Mira")
	return problems


func _test_save_and_load() -> void:
	print("\n-- 30b: guardar y cargar")
	_clear_party()
	var selection: Dictionary = _selection("warrior")
	CharacterBuilder.create(PLAYER, "player_new", "Guardado", _attributes(12), selection)
	AdventureStarter.apply("telmori")
	var before: Dictionary = _snapshot()
	_check(SaveManager.save_game(SAVE_SLOT), "se guarda")
	_clear_party()
	_check(SaveManager.load_game(SAVE_SLOT), "se carga")
	var after: Dictionary = _snapshot()
	for key: String in before:
		_check(str(after[key]) == str(before[key]), "se conserva: %s" % key)
		if str(after[key]) != str(before[key]):
			print("    antes   %s\n    después %s" % [str(before[key]), str(after[key])])
	DirAccess.remove_absolute(SaveManager._get_save_path(SAVE_SLOT))
	_clear_party()


func _snapshot() -> Dictionary:
	var values: Dictionary = {}
	var all: Dictionary = Characters.get_all_skill_values(PLAYER)
	var ids: Array = all.keys()
	ids.sort()
	var known: Array = []
	for skill_id: String in ids:
		values[skill_id] = int(all[skill_id])
		if Skills.has_skill(PLAYER, skill_id):
			known.append(skill_id)
	var items: Array = Inventory.get_inventory(PLAYER).keys()
	items.sort()
	var equipped: Array = []
	for slot: String in ["weapon", "shield", "head", "body"]:
		equipped.append(Equipment.get_equipped_item(PLAYER, slot))
	return {
		"valores": values,
		"habilidades conocidas": known,
		"loadout": Characters.get_character_state(PLAYER).loadout.get_combat_snapshot(),
		"objetos": items,
		"equipo puesto": equipped,
		"riqueza": int(Resources.get_resource_amount(PLAYER, "gold")),
		"origen y profesión": Characters.get_background(PLAYER),
	}


func _selection(profession_id: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SELECTIONS_PATH))
	return (data["selections"][profession_id] as Dictionary).duplicate(true)


func _clear_party() -> void:
	if Party.get_party_members().has("companion_mira"):
		Party.leave_party("companion_mira")
	for entity_id: String in [PLAYER, "companion_mira"]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)


# ================================================================ utilidades

func _attributes(value: int) -> Dictionary:
	var result: Dictionary = {}
	for attribute_id: String in ATTRIBUTE_IDS:
		result[attribute_id] = value
	return result


func _calculate(attributes: Dictionary, selection: Dictionary) -> Dictionary:
	return CreationCalculator.calculate(_culture, _catalog, attributes, selection)


func _value(attributes: Dictionary, selection: Dictionary, skill_id: String) -> int:
	return int(_calculate(attributes, selection)["values"][skill_id])


func _base(skill_id: String) -> int:
	return int(_catalog["skills"][skill_id]["base"])


## Todas las formas de elegir las opciones de arma de una profesión.
func _choice_combinations(profession: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = [{}]
	for choice: Dictionary in profession.get("weapon_choices", []):
		var next: Array[Dictionary] = []
		for partial: Dictionary in result:
			for option: Dictionary in choice["options"]:
				var combined: Dictionary = partial.duplicate()
				combined[choice["id"]] = option["id"]
				next.append(combined)
		result = next
	return result


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  OK    %s" % label)
	else:
		_failed += 1
		print("  FAIL  %s" % label)
