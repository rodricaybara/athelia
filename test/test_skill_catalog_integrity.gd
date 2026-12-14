extends Node

## Prueba de integridad del catálogo de habilidades — Spike 27b (docs/habilidades_ventana_spec.md §5).
##
## Escanea FICHEROS (no Skills.list_skills(): el registro oculta duplicados y .tres que fallan).
## Escena: res://test/test_skill_catalog_integrity.tscn. Salida ✓/✗; sale con código 1 si hay fallos.
## Los datos heredados conocidos (player_base.tres) salen como INFO, no como fallo.

const SKILLS_DIR: String = "res://data/skills/"
const CHARACTERS_DIR: String = "res://data/characters/"
const NARRATIVE_DIR: String = "res://data/narrative_scenes/"
const WORLD_OBJECTS_DIR: String = "res://data/world_objects/"
const ITEMS_DIR: String = "res://data/items/"
const SKILLS_CSV: String = "res://localization/skills.csv"
const VALID_ATTRIBUTES: Array[String] = ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
## Definiciones heredadas: sus problemas se informan pero no fallan la prueba.
const LEGACY_CHARACTERS: Array[String] = ["player_base", "wolf_gray"]
## Referencias a habilidades que son comodines o datos heredados sin uso (informativo).
const LEGACY_SKILL_REFS: Array[String] = ["skill.any"]

var _passed: int = 0
var _failed: int = 0
var _info: int = 0

var _defs: Dictionary = {}          # skill_id -> SkillDefinition (primera vista)
var _csv_keys: Dictionary = {}      # clave -> true


func _ready() -> void:
	print("\n=== Integridad del catálogo de habilidades (27b) ===")
	_load_csv_keys()
	_check_catalog_files()
	_check_texts()
	_check_areas_and_generals()
	_check_characters()
	_check_cross_references()
	print("\n=== %d correctas, %d fallos, %d informativos ===" % [_passed, _failed, _info])
	get_tree().quit(1 if _failed > 0 else 0)


# ============================================
# UTILIDADES
# ============================================

func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  ✓ %s" % description)
	else:
		_failed += 1
		print("  ✗ %s" % description)
		push_error("[SkillCatalogIntegrity] %s" % description)


func _note(description: String) -> void:
	_info += 1
	print("  ℹ %s" % description)


func _list_files(dir_path: String, extension: String) -> Array[String]:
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
				found.append_array(_list_files(full, extension))
			elif entry.ends_with(extension):
				found.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found


func _load_csv_keys() -> void:
	var file: FileAccess = FileAccess.open(SKILLS_CSV, FileAccess.READ)
	if file == null:
		push_error("[SkillCatalogIntegrity] No se pudo abrir %s" % SKILLS_CSV)
		return
	file.get_line()   # cabecera id,en,es
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line != "":
			_csv_keys[line.get_slice(",", 0)] = true


func _has_text(key: String) -> bool:
	return _csv_keys.has(key) or tr(key) != key


# ============================================
# 1-2. FICHEROS DEL CATÁLOGO
# ============================================

func _check_catalog_files() -> void:
	print("\n-- Ficheros .tres de data/skills/ --")
	var files: Array[String] = _list_files(SKILLS_DIR, ".tres")
	var first_path: Dictionary = {}
	var duplicates: Array[String] = []
	var unloadable: Array[String] = []
	for path: String in files:
		var def: SkillDefinition = load(path) as SkillDefinition
		if def == null or not def.validate():
			unloadable.append(path)
			continue
		if _defs.has(def.id):
			duplicates.append("%s (%s y %s)" % [def.id, first_path[def.id], path])
		else:
			_defs[def.id] = def
			first_path[def.id] = path
	_assert(unloadable.is_empty(), "Todos los .tres se cargan como SkillDefinition válida %s" % str(unloadable))
	_assert(duplicates.is_empty(), "Sin ids duplicados %s" % str(duplicates))
	_assert(files.size() == Skills.list_skills().size(),
		"Nº de .tres (%d) = habilidades cargadas por SkillSystem (%d)" % [files.size(), Skills.list_skills().size()])


# ============================================
# 3. TEXTOS
# ============================================

func _check_texts() -> void:
	print("\n-- Claves de texto --")
	var missing: Array[String] = []
	for skill_id: String in _defs.keys():
		var def: SkillDefinition = _defs[skill_id]
		if def.name_key == "" or not _has_text(def.name_key):
			missing.append("%s: name_key '%s'" % [skill_id, def.name_key])
		if def.description_key == "" or not _has_text(def.description_key):
			missing.append("%s: description_key '%s'" % [skill_id, def.description_key])
	_assert(missing.is_empty(), "Toda habilidad tiene name_key y description_key existentes %s" % str(missing))


# ============================================
# 4-5. ÁREAS Y GENERALES
# ============================================

func _check_areas_and_generals() -> void:
	print("\n-- JSON de áreas y habilidades generales --")
	var areas: Array[Dictionary] = SkillMaterializer.load_areas(true)
	_assert(not areas.is_empty(), "skill_areas.json carga con al menos un área")

	var area_ids: Dictionary = {}
	var cited: Dictionary = {}          # skill_id -> area_id
	var bad_areas: Array[String] = []
	var unknown: Array[String] = []
	var twice: Array[String] = []
	for area: Dictionary in areas:
		var area_id: String = str(area.get("id", ""))
		if area_id == "" or area_ids.has(area_id):
			bad_areas.append("id vacío o repetido: '%s'" % area_id)
		area_ids[area_id] = true
		if not _has_text(str(area.get("name_key", ""))):
			bad_areas.append("%s: name_key '%s' sin texto" % [area_id, area.get("name_key", "")])
		if typeof(area.get("materialize", null)) != TYPE_BOOL:
			bad_areas.append("%s: 'materialize' debe ser booleano" % area_id)
		for skill_id: String in SkillMaterializer.get_area_skill_ids(area):
			if not _defs.has(skill_id):
				unknown.append("%s → %s" % [area_id, skill_id])
			if cited.has(skill_id):
				twice.append("%s (en %s y %s)" % [skill_id, cited[skill_id], area_id])
			cited[skill_id] = area_id
	_assert(bad_areas.is_empty(), "Áreas bien formadas (id único, name_key con texto, materialize booleano) %s" % str(bad_areas))
	_assert(unknown.is_empty(), "Toda habilidad citada en el JSON existe %s" % str(unknown))
	_assert(twice.is_empty(), "Ninguna habilidad aparece en dos áreas %s" % str(twice))

	# 27c: `known_filter` (opcional) define qué skills de combate de la entidad entran en «Armas y magia».
	var bad_filters: Array[String] = []
	for area: Dictionary in areas:
		if not area.has("known_filter"):
			continue
		var area_name: String = str(area.get("id", ""))
		var filter_value: Variant = area["known_filter"]
		if typeof(filter_value) != TYPE_DICTIONARY:
			bad_filters.append("%s: known_filter debe ser un objeto" % area_name)
			continue
		var filter: Dictionary = filter_value
		if not str(filter.get("mode", "")) in ["COMBAT", "EXPLORATION", "DIALOGUE", "NARRATIVE"]:
			bad_filters.append("%s: known_filter.mode '%s' no válido" % [area_name, filter.get("mode", "")])
		if typeof(filter.get("hide_subcategories", [])) != TYPE_ARRAY:
			bad_filters.append("%s: known_filter.hide_subcategories debe ser una lista" % area_name)
	_assert(bad_filters.is_empty(), "known_filter bien formado %s" % str(bad_filters))

	var generals: Array[String] = SkillMaterializer.get_general_skill_ids()
	var bad_general: Array[String] = []
	for skill_id: String in generals:
		if not _defs.has(skill_id):
			continue
		var def: SkillDefinition = _defs[skill_id]
		if def.base_success_rate < 1 or def.base_success_rate > 100:
			bad_general.append("%s: base_success_rate=%d (debe ser 1-100)" % [skill_id, def.base_success_rate])
		if def.attribute_weights.is_empty():
			bad_general.append("%s: sin attribute_weights" % skill_id)
		var total: float = 0.0
		for attr: String in def.attribute_weights.keys():
			if not attr in VALID_ATTRIBUTES:
				bad_general.append("%s: atributo desconocido '%s'" % [skill_id, attr])
			total += float(def.attribute_weights[attr])
		if not def.attribute_weights.is_empty() and total <= 0.0:
			bad_general.append("%s: pesos suman %f" % [skill_id, total])
		if def.subcategory != "NONE":
			_note("%s: subcategory=%s (las generales usan NONE hasta la 27c)" % [skill_id, def.subcategory])
	_assert(bad_general.is_empty(), "Generales: base_success_rate ≥ 1, pesos de atributo válidos %s" % str(bad_general))
	_assert(generals.size() == 32, "El JSON define 32 habilidades generales (hay %d)" % generals.size())

	# Una general "sin área": cualquier skill.general.* que ningún bloque cite.
	var orphan: Array[String] = []
	for skill_id: String in _defs.keys():
		if skill_id.begins_with("skill.general.") and not cited.has(skill_id):
			orphan.append(skill_id)
	_assert(orphan.is_empty(), "Toda skill.general.* tiene área en el JSON (si no, iría al último grupo) %s" % str(orphan))


# ============================================
# 6. KITS Y VALORES INICIALES
# ============================================

func _check_characters() -> void:
	print("\n-- CharacterDefinition: kits, starting_skill_values y starting_loadout --")
	for path: String in _list_files(CHARACTERS_DIR, ".tres"):
		var def: CharacterDefinition = load(path) as CharacterDefinition
		if def == null:
			continue
		var legacy: bool = def.id in LEGACY_CHARACTERS
		var problems: Array[String] = []
		for skill_id: String in def.skills:
			if not _defs.has(skill_id):
				problems.append("kit: '%s' no existe" % skill_id)
		for skill_id: String in def.starting_skill_values.keys():
			if not _defs.has(skill_id):
				problems.append("starting_skill_values: '%s' no existe" % skill_id)
		for slot: String in def.starting_loadout.keys():
			var loadout_skill: String = str(def.starting_loadout[slot])
			if loadout_skill != "" and not _defs.has(loadout_skill):
				problems.append("starting_loadout[%s]: '%s' no existe" % [slot, loadout_skill])
		var no_value: Array[String] = []
		for skill_id: String in def.skills:
			if not def.starting_skill_values.has(skill_id):
				no_value.append(skill_id)
		if legacy:
			if not problems.is_empty():
				_note("[heredado] %s: %s" % [def.id, str(problems)])
		else:
			_assert(problems.is_empty(), "%s: kit, valores y loadout apuntan al catálogo %s" % [def.id, str(problems)])
		if not no_value.is_empty():
			_note("%s: kit sin valor inicial (normal en técnicas de companion/enemigo): %s" % [def.id, str(no_value)])


# ============================================
# 7. REFERENCIAS CRUZADAS
# ============================================

func _check_cross_references() -> void:
	print("\n-- Referencias cruzadas --")
	var regex := RegEx.new()
	regex.compile("\"?(?:required_skill|optional_item_skill_target|skill_id)\"?\\s*[=:]\\s*\"([^\"]+)\"")

	var missing: Array[String] = []
	var scanned: int = 0
	for dir_path: String in [NARRATIVE_DIR, WORLD_OBJECTS_DIR, ITEMS_DIR]:
		for extension: String in [".json", ".tres"]:
			for path: String in _list_files(dir_path, extension):
				scanned += 1
				var text: String = FileAccess.get_file_as_string(path)
				for hit: RegExMatch in regex.search_all(text):
					var skill_id: String = hit.get_string(1)
					if skill_id in LEGACY_SKILL_REFS:
						_note("[heredado] %s → %s" % [path.get_file(), skill_id])
					elif skill_id != "" and not _defs.has(skill_id):
						missing.append("%s → %s" % [path.get_file(), skill_id])
	_assert(missing.is_empty(), "skill_id / required_skill / learning_data de %d ficheros existen en el catálogo %s" % [scanned, str(missing)])
