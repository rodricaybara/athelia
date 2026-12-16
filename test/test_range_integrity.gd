extends Node

## Prueba de integridad de los datos de alcance — M-1C (docs/movimiento_m1c_spec.md §3.4).
##
## Escanea FICHEROS. Sigue valiendo tras reajustar valores o activar el alcance en M-2: no
## fija ninguna cifra ni exige que enforced_for esté vacío.
## Escena: res://test/test_range_integrity.tscn. Salida ✓/✗; sale con código 1 si hay fallos.

const SKILLS_DIR: String = "res://data/skills/"
const ITEMS_DIR: String = "res://data/items/"
const RangeRulesScript = preload("res://core/combat/combat_range_rules.gd")

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("\n=== Integridad de los datos de alcance (M-1C) ===")
	_check_weapons()
	_check_skills()
	_check_rules()
	print("\n=== Integridad del alcance: %d correctas, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  ✓ %s" % description)
	else:
		_failed += 1
		print("  ✗ %s" % description)
		push_error("[RangeIntegrity] %s" % description)


func _check_weapons() -> void:
	print("\n-- Armas --")
	var weapons: int = 0
	var unloadable: Array[String] = []
	var bad: Array[String] = []
	for path: String in _list_files(ITEMS_DIR):
		var text: String = FileAccess.get_file_as_string(path)
		if not text.contains("script_class=\"ItemDefinition\"") and not text.contains("weapon_skill_id"):
			continue
		var item: ItemDefinition = load(path) as ItemDefinition
		if item == null:
			unloadable.append(path)
			continue
		if item.weapon_skill_id.is_empty():
			continue
		weapons += 1
		if item.weapon_range < 1:
			bad.append("%s (weapon_range = %d)" % [item.id, item.weapon_range])
	_assert(unloadable.is_empty(), "Todos los ItemDefinition se cargan %s" % str(unloadable))
	_assert(weapons > 0, "Se han encontrado armas con weapon_skill_id (%d)" % weapons)
	_assert(bad.is_empty(), "Toda arma con weapon_skill_id tiene weapon_range >= 1 %s" % str(bad))


func _check_skills() -> void:
	print("\n-- Habilidades --")
	var offensive: int = 0
	var unloadable: Array[String] = []
	var bad: Array[String] = []
	var negative: Array[String] = []
	var legacy: Array[String] = []
	for path: String in _list_files(SKILLS_DIR):
		if FileAccess.get_file_as_string(path).contains("range_type"):
			legacy.append(path)
		var def: SkillDefinition = load(path) as SkillDefinition
		if def == null:
			unloadable.append(path)
			continue
		if def.range_cells < 0:
			negative.append(def.id)
		if def.mode != "COMBAT" or def.target_type == "SELF":
			continue
		offensive += 1
		if def.range_cells < 1 and def.weapon_skill_id.is_empty() and def.unarmed_weapon_skill_id.is_empty():
			bad.append(def.id)
	_assert(unloadable.is_empty(), "Todos los SkillDefinition se cargan %s" % str(unloadable))
	_assert(offensive > 0, "Se han encontrado habilidades de combate con objetivo (%d)" % offensive)
	_assert(bad.is_empty(), "Toda habilidad COMBAT no SELF declara range_cells o usa arma %s" % str(bad))
	_assert(negative.is_empty(), "Ningún range_cells es negativo %s" % str(negative))
	_assert(legacy.is_empty(), "Ningún .tres conserva range_type %s" % str(legacy))


func _check_rules() -> void:
	print("\n-- range_rules.json --")
	_assert(FileAccess.file_exists(RangeRulesScript.PATH), "Existe %s" % RangeRulesScript.PATH)
	var rules: Dictionary = RangeRulesScript.load_file()
	_assert(rules.ok, "Es válido %s" % rules.error)


func _list_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				found.append_array(_list_files(full))
			elif entry.ends_with(".tres"):
				found.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found
