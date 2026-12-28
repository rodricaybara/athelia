extends Node
## Test M-1C (B1): datos de alcance y lógica pura — valores iniciales de la spec, copia y
## volcado de range_cells, y lector de range_rules.json. Sin combate.
## Ejecutar: abrir test/iam1c_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam1c*

const RangeRulesScript = preload("res://core/combat/combat_range_rules.gd")

## Valores iniciales de docs/movimiento_m1c_spec.md §2. Si se reajusta un alcance en los
## datos, se cambia aquí también: esta tabla existe para que no cambie por accidente.
const WEAPON_RANGES: Dictionary = {
	"iron_sword": 1, "steel_sword": 1, "harpoon": 1, "hammer": 1, "hand_axe": 1, "hatchet": 1,
	"knife": 1, "quarterstaff": 1, "great_axe": 1, "enchanted_spear": 2, "javelin": 4, "shortbow": 8,
}
const SKILL_RANGES: Dictionary = {
	"skill.attack.throw_rock": 3, "skill.magic.fireball": 6,
	"skill.enemy.basic_attack": 1, "skill.enemy.heavy_attack": 1,
}
## Heredan del arma: no declaran alcance propio.
const INHERITING: Array[String] = [
	"skill.attack.light", "skill.attack.heavy", "skill.attack.sweep", "skill.attack.feint",
	"skill.attack.precise_thrust", "skill.attack.aimed_shot", "skill.attack.rapid_shot",
	"skill.attack.crippling_shot",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-M1C TEST ===")
	_test_a_weapons()
	_test_b_skills()
	_test_c_copy_and_snapshot()
	_test_d_rules_parser()
	_test_e_production()
	print("=== IA-M1C: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _test_a_weapons() -> void:
	print("-- A: weapon_range")
	for item_id: String in WEAPON_RANGES:
		var item: ItemDefinition = Items.get_item(item_id)
		_check(item != null and item.weapon_range == WEAPON_RANGES[item_id], "%s = %d" % [item_id, WEAPON_RANGES[item_id]])
	_check(ItemDefinition.new().weapon_range == 0, "por defecto, sin declarar (0)")


func _test_b_skills() -> void:
	print("-- B: range_cells")
	for skill_id: String in SKILL_RANGES:
		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		_check(def != null and def.range_cells == SKILL_RANGES[skill_id], "%s = %d" % [skill_id, SKILL_RANGES[skill_id]])
	for skill_id: String in INHERITING:
		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		_check(def != null and def.range_cells == 0, "%s hereda del arma (0)" % skill_id)
	_check(SkillDefinition.new().range_cells == 0, "por defecto, sin declarar (0)")


func _test_c_copy_and_snapshot() -> void:
	print("-- C: copia y volcado")
	var def: SkillDefinition = SkillDefinition.new()
	def.range_cells = 5
	_check(def.duplicate_definition().range_cells == 5, "duplicate_definition() copia range_cells")
	var property_names: Array[String] = []
	for property: Dictionary in def.get_property_list():
		property_names.append(String(property["name"]))
	_check(not property_names.has("range_type"), "SkillDefinition ya no tiene range_type")

	var entity: String = "iam1c_dump"
	Skills.register_entity_skills(entity, ["skill.attack.throw_rock"])
	var snapshot: Array = Skills.get_entity_skill_snapshot(entity)
	_check(snapshot.size() == 1 and int(snapshot[0].get("range_cells", -1)) == 3, "el snapshot vuelca range_cells")
	_check(snapshot.size() == 1 and not snapshot[0].has("range_type"), "y ya no vuelca range_type")
	Skills.unregister_entity(entity)


func _test_d_rules_parser() -> void:
	print("-- D: lector de range_rules.json")
	var good: Dictionary = RangeRulesScript.parse({"schema_version": 1.0, "enforced_for": ["player", "companion", "enemy"], "unarmed_range": 2.0})
	_check(good.ok and good.enforced_for == ["player", "companion", "enemy"] and good.unarmed_range == 2, "acepta los tres roles y lee unarmed_range")
	var empty: Dictionary = RangeRulesScript.parse({"schema_version": 1, "enforced_for": [], "unarmed_range": 1})
	_check(empty.ok and empty.enforced_for.is_empty(), "acepta enforced_for vacío")
	var cases: Array = [
		["null", null],
		["una lista", []],
		["sin schema_version", {"enforced_for": [], "unarmed_range": 1}],
		["schema_version 2", {"schema_version": 2, "enforced_for": [], "unarmed_range": 1}],
		["sin enforced_for", {"schema_version": 1, "unarmed_range": 1}],
		["enforced_for no es lista", {"schema_version": 1, "enforced_for": "player", "unarmed_range": 1}],
		["rol desconocido", {"schema_version": 1, "enforced_for": ["jugador"], "unarmed_range": 1}],
		["rol repetido", {"schema_version": 1, "enforced_for": ["player", "player"], "unarmed_range": 1}],
		["rol no texto", {"schema_version": 1, "enforced_for": [3], "unarmed_range": 1}],
		["sin unarmed_range", {"schema_version": 1, "enforced_for": []}],
		["unarmed_range 0", {"schema_version": 1, "enforced_for": [], "unarmed_range": 0}],
		["unarmed_range 1.5", {"schema_version": 1, "enforced_for": [], "unarmed_range": 1.5}],
	]
	for case: Array in cases:
		var result: Dictionary = RangeRulesScript.parse(case[1])
		_check(not result.ok and result.enforced_for.is_empty() and result.error != "", "rechaza: %s (y no exige a nadie)" % case[0])
	var missing: Dictionary = RangeRulesScript.load_file("res://data/combat/no_existe.json")
	_check(not missing.ok and missing.enforced_for.is_empty(), "fichero inexistente: no exige a nadie")


func _test_e_production() -> void:
	print("-- E: datos de producción (M-1C)")
	var rules: Dictionary = RangeRulesScript.load_file()
	_check(rules.ok, "range_rules.json es válido")
	# M-2D.3 — sin lista exacta: vale antes y después de exigir el alcance a los enemigos.
	_check(rules.enforced_for.has("player") and not rules.enforced_for.has("companion"),
			"enforced_for incluye al protagonista y excluye a la compañera")
	_check(rules.unarmed_range == 1, "unarmed_range = 1")
	_check(Combat.range_enforced_roles == rules.enforced_for, "Combat arranca con lo que dice range_rules.json")
