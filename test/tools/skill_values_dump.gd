extends Node

const CreationDriver = preload("res://test/tools/creation_driver.gd")

## skill_values_dump — Spike 27b. Herramienta de validación (NO es código de juego).
##
## Vuelca los skill_values y las instancias de habilidad del jugador y de Mira a un
## fichero, y compara dos volcados para comprobar que la materialización solo AÑADE.
##
## Uso (Godot 4.7, escena res://test/tools/skill_values_dump.tscn):
##   - Editor: edita las constantes DEFAULT_* de abajo y pulsa «Ejecutar escena actual» (F6).
##   - Consola: godot --path . res://test/tools/skill_values_dump.tscn -- --mode=new --label=before
##
## Modos:
##   new       Reinicia la sesión y crea un personaje nuevo con el MISMO camino que la pantalla
##             de creación (viewmodel real + AdventureStarter, que une a Mira). Vuelca.
##   new_save  Como «new» y además guarda la partida en el slot indicado (--slot=).
##   load      Reinicia la sesión, carga el slot indicado con SaveManager.load_game() y vuelca.
##   compare   Compara dos volcados (--a=<fichero> --b=<fichero>, sin extensión).
##
## Salida: user://dumps/<label>_<mode>.txt (la ruta real se imprime en Output).
##   Líneas «V» = skill_values (entidad, habilidad, valor).
##   Líneas «I» = instancias de SkillSystem (entidad, habilidad, is_unlocked).
##   Líneas «!» = desincronías (valor sin instancia o instancia sin valor).
## «compare» exige que TODA línea V e I del volcado A exista idéntica en B. Las que solo
## estén en B son las habilidades añadidas.

const DEFAULT_MODE: String = "compare"        # new | new_save | load | compare
const DEFAULT_LABEL: String = "after_old"    # before | after
const DEFAULT_SLOT: String = "after_slot"
const DEFAULT_BUMP: String = ""   # solo new_save: "skill_id:delta" para companion_mira antes de guardar (27b-2)
const DEFAULT_A: String = "before_load"              # solo compare: p. ej. "before_new"
const DEFAULT_B: String = "after_old_load"              # solo compare: p. ej. "after_new"

const DUMP_DIR: String = "user://dumps/"
const ENTITIES: Array[String] = ["player", "companion_mira"]


func _ready() -> void:
	var cfg: Dictionary = _read_config()
	var mode: String = cfg["mode"]
	var label: String = cfg["label"]
	var slot: String = cfg["slot"]
	print("[SkillValuesDump] mode=%s label=%s slot=%s" % [mode, label, slot])

	await get_tree().process_frame

	match mode:
		"new":
			if await _create_new_character():
				_write_dump(label, mode)
		"new_save":
			if await _create_new_character():
				_apply_bump(str(cfg["bump"]))
				var saved: bool = SaveManager.save_game(slot)
				print("[SkillValuesDump] save_game('%s') -> %s" % [slot, str(saved)])
				_write_dump(label, mode)
		"load":
			_reset_session()
			var loaded: bool = SaveManager.load_game(slot)
			print("[SkillValuesDump] load_game('%s') -> %s" % [slot, str(loaded)])
			if loaded:
				await get_tree().process_frame
				_write_dump(label, mode)
		"compare":
			_compare(cfg["a"], cfg["b"])
		_:
			push_error("[SkillValuesDump] modo desconocido: %s" % mode)

	get_tree().quit()


func _read_config() -> Dictionary:
	var cfg: Dictionary = {
		"mode": DEFAULT_MODE, "label": DEFAULT_LABEL, "slot": DEFAULT_SLOT, "bump": DEFAULT_BUMP,
		"a": DEFAULT_A, "b": DEFAULT_B,
	}
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--") or not arg.contains("="):
			continue
		var parts: PackedStringArray = arg.substr(2).split("=", true, 1)
		if cfg.has(parts[0]):
			cfg[parts[0]] = parts[1]
	return cfg


# ============================================
# ESCENARIOS
# ============================================

func _reset_session() -> void:
	# Que la escena de exploración no se cargue al cambiar el estado de juego.
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	if EventBus.game_state_changed.is_connected(on_state):
		EventBus.game_state_changed.disconnect(on_state)
	SessionReset.apply()


## 27b-2: sube (o baja) una habilidad de Mira para probar que la mejora sobrevive al guardado.
func _apply_bump(spec: String) -> void:
	if spec.is_empty():
		return
	var parts: PackedStringArray = spec.rsplit(":", true, 1)
	if parts.size() != 2 or not Characters.has_entity("companion_mira"):
		push_error("[SkillValuesDump] --bump inválido o Mira no registrada: '%s'" % spec)
		return
	var before: int = Characters.get_skill_value("companion_mira", parts[0])
	Characters.modify_skill_value("companion_mira", parts[0], int(parts[1]))
	print("[SkillValuesDump] bump companion_mira %s: %d -> %d" % [
		parts[0], before, Characters.get_skill_value("companion_mira", parts[0])])


func _create_new_character() -> bool:
	_reset_session()

	var vm := CharacterCreationViewModel.new()
	add_child(vm)
	vm.open()
	vm.request_roll_attributes()
	for attr_id: String in CharacterCreationViewModel.PHYSICAL_ATTRIBUTES:
		if not vm.assigned_attributes.has(attr_id):
			vm.request_assign_value(vm.physical_pool[0], attr_id)
	for attr_id: String in CharacterCreationViewModel.RESILIENT_ATTRIBUTES:
		if not vm.assigned_attributes.has(attr_id):
			vm.request_assign_value(vm.resilient_pool[0], attr_id)
	vm.request_continue_to_naming()
	vm.set_character_name("DumpHero")
	vm.request_continue_to_choices()
	CreationDriver.complete(vm)
	vm.request_confirm_character()
	await get_tree().create_timer(0.3).timeout

	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	vm.queue_free()

	if not Characters.has_entity("player"):
		push_error("[SkillValuesDump] el personaje no se creó")
		return false
	return true


# ============================================
# VOLCADO
# ============================================

func _collect() -> Array[String]:
	var lines: Array[String] = []
	for entity_id: String in ENTITIES:
		if not Characters.has_entity(entity_id):
			lines.append("# %s: no registrada en Characters" % entity_id)
			continue

		var values: Dictionary = Characters.get_all_skill_values(entity_id)
		var value_ids: Array = values.keys()
		value_ids.sort()
		for skill_id: String in value_ids:
			lines.append("V\t%s\t%s\t%d" % [entity_id, skill_id, int(values[skill_id])])

		var instance_ids: Array = []
		if Skills.has_entity(entity_id):
			var instances: Dictionary = Skills.get_save_state(entity_id)
			instance_ids = instances.keys()
			instance_ids.sort()
			for skill_id: String in instance_ids:
				lines.append("I\t%s\t%s\t%s" % [entity_id, skill_id, str(instances[skill_id].get("is_unlocked", true))])
			for skill_id: String in value_ids:
				if not instance_ids.has(skill_id):
					lines.append("!\t%s\tvalor sin instancia\t%s" % [entity_id, skill_id])
			for skill_id: String in instance_ids:
				if not value_ids.has(skill_id):
					lines.append("!\t%s\tinstancia sin valor\t%s" % [entity_id, skill_id])
		else:
			lines.append("# %s: no registrada en SkillSystem" % entity_id)
	return lines


func _write_dump(label: String, mode: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DUMP_DIR))
	var file_name: String = "%s_%s" % [label, mode]
	var path: String = "%s%s.txt" % [DUMP_DIR, file_name]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[SkillValuesDump] no se pudo escribir %s" % path)
		return
	var lines: Array[String] = _collect()
	for line: String in lines:
		file.store_line(line)
	file.close()

	var counts: Dictionary = {"V": 0, "I": 0, "!": 0}
	for line: String in lines:
		var kind: String = line.get_slice("\t", 0)
		if counts.has(kind):
			counts[kind] += 1
	print("[SkillValuesDump] %s -> %d valores, %d instancias, %d desincronías" % [
		ProjectSettings.globalize_path(path), counts["V"], counts["I"], counts["!"]])


# ============================================
# COMPARACIÓN
# ============================================

func _read_lines(file_name: String) -> Dictionary:
	# { "V\tentidad\thabilidad": "valor", "I\t...": "is_unlocked" }
	var result: Dictionary = {}
	var file: FileAccess = FileAccess.open("%s%s.txt" % [DUMP_DIR, file_name], FileAccess.READ)
	if file == null:
		push_error("[SkillValuesDump] no existe el volcado '%s'" % file_name)
		return result
	while not file.eof_reached():
		var line: String = file.get_line()
		var parts: PackedStringArray = line.split("\t")
		if parts.size() == 4 and (parts[0] == "V" or parts[0] == "I"):
			result["%s\t%s\t%s" % [parts[0], parts[1], parts[2]]] = parts[3]
	return result


func _compare(a_name: String, b_name: String) -> void:
	var a: Dictionary = _read_lines(a_name)
	var b: Dictionary = _read_lines(b_name)
	if a.is_empty() or b.is_empty():
		push_error("[SkillValuesDump] compare: falta algún volcado (a='%s', b='%s')" % [a_name, b_name])
		return

	var changed: Array[String] = []
	var missing: Array[String] = []
	for key: String in a.keys():
		if not b.has(key):
			missing.append(key)
		elif b[key] != a[key]:
			changed.append("%s: %s -> %s" % [key.replace("\t", " | "), a[key], b[key]])

	var added_values: int = 0
	var added_instances: int = 0
	for key: String in b.keys():
		if not a.has(key):
			if key.begins_with("V"):
				added_values += 1
			else:
				added_instances += 1

	print("[SkillValuesDump] compare %s -> %s" % [a_name, b_name])
	print("  añadidos: %d valores, %d instancias" % [added_values, added_instances])
	for line: String in changed:
		print("  CAMBIADO: %s" % line)
	for key: String in missing:
		print("  FALTA EN B: %s" % key.replace("\t", " | "))
	if changed.is_empty() and missing.is_empty():
		print("  RESULTADO: OK — todo lo existente es idéntico; solo hay añadidos")
	else:
		print("  RESULTADO: FALLO — %d cambiados, %d desaparecidos" % [changed.size(), missing.size()])
