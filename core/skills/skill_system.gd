class_name SkillSystem
extends Node

## SkillSystem - Gestor central de habilidades del juego (MEJORADO v2)
## Responsabilidades:
## - Cargar SkillDefinitions desde archivos (RECURSIVAMENTE)
## - Validar uso de habilidades
## - Gestionar cooldowns
## - Emitir eventos de habilidades
##
## MEJORA FASE C.1: Carga recursiva de subdirectorios
## Soporta estructura:
##   res://data/skills/
##   ├── combat/
##   │   ├── melee/
##   │   │   ├── attack_light.tres
##   │   │   └── attack_heavy.tres
##   │   └── ranged/
##   │       └── fireball.tres
##   └── exploration/
##       └── search.tres

## Señales
signal skill_used(entity_id: String, skill_id: String)
signal skill_failed(entity_id: String, skill_id: String, reason: String)
signal cooldown_started(entity_id: String, skill_id: String, duration: float)
signal cooldown_finished(entity_id: String, skill_id: String)

## IA-0b — emitida al acabar de descontar los cooldowns de una ronda de combate.
## Sirve para que el HUD se refresque sin depender del orden de conexión a
## EventBus.round_started.
signal combat_cooldowns_ticked

## Catálogo de definiciones: { skill_id: String -> SkillDefinition }
var _skill_definitions: Dictionary = {}

## Habilidades por entidad: { entity_id: String -> { skill_id: String -> SkillInstance } }
var _entity_skills: Dictionary = {}

## Referencia al ResourceSystem
var resource_system: ResourceSystem

## IA-0b — true mientras dura un combate. Dentro: los cooldowns se cuentan en RONDAS
## (se fijan a N al usar la skill y bajan 1 en cada round_started) y _process no
## avanza el reloj. Fuera: segundos reales, como siempre.
var _combat_mode: bool = false


## Inicialización
func _ready():
	# Buscar ResourceSystem
	resource_system = get_node("/root/Resources")
	if not resource_system:
		push_error("[SkillSystem] ResourceSystem not found!")
		return
	
	# Cargar definiciones de habilidades (RECURSIVAMENTE)
	_load_skill_definitions()
	
	# IA-0b — cooldowns en rondas dentro del combate
	if EventBus:
		EventBus.combat_started.connect(_on_combat_started)
		EventBus.combat_ended.connect(_on_combat_ended)
		EventBus.round_started.connect(_on_round_started)
		EventBus.game_state_changed.connect(_on_game_state_changed)
	else:
		push_error("[SkillSystem] EventBus not found!")

	print("[SkillSystem] Initialized with %d skill types" % _skill_definitions.size())


# ============================================
# CARGA DE DEFINICIONES (MEJORADO - RECURSIVO)
# ============================================

## Carga las definiciones de habilidades desde archivos
## NUEVO: Busca recursivamente en subdirectorios
func _load_skill_definitions():
	var skill_dir = "res://data/skills/"
	
	print("[SkillSystem] Loading skills from: %s (recursive)" % skill_dir)
	
	_load_skills_from_directory(skill_dir, true)
	
	print("[SkillSystem] Total skills loaded: %d" % _skill_definitions.size())


## Carga skills de un directorio (con opción recursiva)
## @param path: Directorio a escanear
## @param recursive: Si true, busca en subdirectorios
func _load_skills_from_directory(path: String, recursive: bool = false):
	var dir = DirAccess.open(path)
	
	if not dir:
		push_warning("[SkillSystem] Directory not found: %s" % path)
		return
	
	dir.list_dir_begin()
	var file_name = dir.get_next()
	
	while file_name != "":
		# Ignorar archivos/directorios ocultos
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue
		
		var full_path = path + file_name
		
		# Si es directorio y modo recursivo está activado
		if dir.current_is_dir() and recursive:
			# Añadir "/" al final si no lo tiene
			var subdir_path = full_path + "/" if not full_path.ends_with("/") else full_path
			
			print("[SkillSystem]   Scanning subdirectory: %s" % file_name)
			_load_skills_from_directory(subdir_path, true)
		
		# Si es archivo .tres
		elif file_name.ends_with(".tres"):
			_load_skill_from_resource(full_path)
		
		file_name = dir.get_next()
	
	dir.list_dir_end()


## Carga una habilidad desde un archivo .tres
func _load_skill_from_resource(file_path: String):
	var skill_def = load(file_path) as SkillDefinition
	
	if not skill_def:
		push_error("[SkillSystem] Failed to load skill: %s" % file_path)
		return
	
	# Validar
	if not skill_def.validate():
		push_error("[SkillSystem] Validation failed for: %s" % file_path)
		return
	
	# Verificar duplicados
	if _skill_definitions.has(skill_def.id):
		push_warning("[SkillSystem] Duplicate skill ID '%s' found in %s (overwriting)" % [
			skill_def.id, file_path
		])
	
	# Registrar
	_skill_definitions[skill_def.id] = skill_def
	
	# Log con path relativo para claridad
	var relative_path = file_path.replace("res://data/skills/", "")
	print("[SkillSystem]     ✓ %s → %s" % [skill_def.id, relative_path])


# ============================================
# API PÚBLICA (Sin cambios)
# ============================================

## Obtiene una definición de habilidad
func get_skill_definition(skill_id: String) -> SkillDefinition:
	if not _skill_definitions.has(skill_id):
		push_warning("[SkillSystem] Skill not found: %s" % skill_id)
		return null
	
	return _skill_definitions[skill_id]


## Lista todas las habilidades disponibles
func list_skills() -> Array:
	return _skill_definitions.keys()

## Registra habilidades para una entidad
func register_entity_skills(entity_id: String, skill_ids: Array = []):
	if _entity_skills.has(entity_id):
		push_warning("[SkillSystem] Entity already registered: %s" % entity_id)
		return

	_entity_skills[entity_id] = {}

	if skill_ids.is_empty():
		skill_ids = _skill_definitions.keys()

	var unlocked_count: int = 0
	var locked_count: int = 0

	for skill_id in skill_ids:
		var definition = get_skill_definition(skill_id)
		if not definition:
			continue

		var instance = SkillInstance.new(definition)

		# Skills con requires_unlock=true empiezan bloqueadas.
		# Se desbloquean más tarde via unlock_skill().
		# Skills sin el campo (requires_unlock=false) se registran disponibles.
		if definition.requires_unlock:
			instance.is_unlocked = false
			locked_count += 1
		else:
			instance.is_unlocked = true
			unlocked_count += 1

		_entity_skills[entity_id][skill_id] = instance

	print("[SkillSystem] Registered '%s': %d unlocked, %d locked" % [
		entity_id, unlocked_count, locked_count
	])

## ¿Está esta entidad registrada en el sistema de skills?
func has_entity(entity_id: String) -> bool:
	return _entity_skills.has(entity_id)

## Desregistra una entidad
func unregister_entity(entity_id: String):
	if _entity_skills.erase(entity_id):
		print("[SkillSystem] Unregistered entity: %s" % entity_id)


## Obtiene la instancia de una habilidad de una entidad
func get_skill_instance(entity_id: String, skill_id: String) -> SkillInstance:
	if not _entity_skills.has(entity_id):
		push_warning("[SkillSystem] Entity not found: %s" % entity_id)
		return null
	
	if not _entity_skills[entity_id].has(skill_id):
		push_warning("[SkillSystem] Skill '%s' not found for entity '%s'" % [skill_id, entity_id])
		return null
	
	return _entity_skills[entity_id][skill_id]


## ¿Puede usar esta habilidad?
func can_use(entity_id: String, skill_id: String) -> bool:
	var instance = get_skill_instance(entity_id, skill_id)
	if not instance:
		return false
	
	# Verificar cooldown
	if instance.is_on_cooldown():
		return false
	
	# Verificar recursos
	var cost_bundle = instance.definition.get_cost_bundle()
	if not cost_bundle.is_empty():
		if not resource_system.can_pay(entity_id, cost_bundle):
			return false
	
	return true


## Intenta usar una habilidad
func request_use(entity_id: String, skill_id: String) -> bool:
	var instance = get_skill_instance(entity_id, skill_id)
	if not instance:
		skill_failed.emit(entity_id, skill_id, "SKILL_NOT_FOUND")
		return false
	
	# Verificar cooldown
	if instance.is_on_cooldown():
		skill_failed.emit(entity_id, skill_id, "ON_COOLDOWN")
		return false
	
	# Aplicar coste
	var cost_bundle = instance.definition.get_cost_bundle()
	if not cost_bundle.is_empty():
		if not resource_system.apply_cost(entity_id, cost_bundle):
			skill_failed.emit(entity_id, skill_id, "INSUFFICIENT_RESOURCES")
			return false
	
	# Iniciar cooldown
	if _combat_mode:
		instance.start_cooldown_rounds()   # IA-0b: en rondas
	else:
		instance.start_cooldown()          # segundos reales
	
	# Emitir eventos
	skill_used.emit(entity_id, skill_id)
	# IA-0b: 'duration' está en la unidad del modo (segundos fuera de combate,
	# rondas dentro). Fuera de combate vale lo mismo que antes (base_cooldown).
	cooldown_started.emit(entity_id, skill_id, instance.current_cooldown)
	
	print("[SkillSystem] %s used %s (cooldown %s %s)" % [
		entity_id, skill_id, str(instance.current_cooldown),
		"rondas" if _combat_mode else "s"
	])
	
	return true


## Obtiene el cooldown restante de una habilidad.
## Unidad: segundos fuera de combate, RONDAS dentro (valor entero en float).
func get_cooldown_remaining(entity_id: String, skill_id: String) -> float:
	var instance = get_skill_instance(entity_id, skill_id)
	if instance:
		return instance.get_cooldown_remaining()
	return 0.0


## Obtiene el porcentaje de cooldown (0-1)
func get_cooldown_percentage(entity_id: String, skill_id: String) -> float:
	var instance = get_skill_instance(entity_id, skill_id)
	if instance:
		return instance.get_cooldown_percentage()
	return 0.0


# ============================================
# MODO COMBATE — cooldowns en rondas (IA-0b)
# ============================================

func is_combat_mode() -> bool:
	return _combat_mode


func _on_combat_started(_participants: Array) -> void:
	_combat_mode = true
	_reset_all_cooldowns()
	print("[SkillSystem] ⚔️ Modo combate ON — cooldowns en rondas")


func _on_combat_ended(_result: String) -> void:
	_exit_combat_mode()


## Red de seguridad: si se sale de COMBAT_ACTIVE sin pasar por combat_ended
## (cualquier cambio de estado directo), el modo combate no puede quedar activo.
## Con el flujo normal ya se sale aquí al pasar a VICTORY/DEFEAT/EXPLORATION, y
## combat_ended llega después (_exit_combat_mode es idempotente).
func _on_game_state_changed(_new_state) -> void:
	if not _combat_mode:
		return
	var game_loop: Node = get_node_or_null("/root/GameLoop")
	if game_loop and not game_loop.is_in_combat():
		_exit_combat_mode()


func _exit_combat_mode() -> void:
	if not _combat_mode:
		return
	_combat_mode = false
	_reset_all_cooldowns()
	print("[SkillSystem] ⚔️ Modo combate OFF — cooldowns de nuevo en segundos")


## Pone a 0 todos los cooldowns de todas las entidades (al empezar y al acabar el
## combate, para que una cifra en rondas nunca se arrastre como segundos).
func _reset_all_cooldowns() -> void:
	for entity_id in _entity_skills.keys():
		for skill_id in _entity_skills[entity_id].keys():
			var instance: SkillInstance = _entity_skills[entity_id][skill_id]
			var was_on_cooldown: bool = instance.is_on_cooldown()
			instance.reset_cooldown()
			if was_on_cooldown:
				cooldown_finished.emit(entity_id, skill_id)


## Cada round_started baja 1 ronda todos los cooldowns activos.
## Usada en la ronda R con cooldown 2: R+1 -> 1 (no disponible), R+2 -> 0 (disponible).
func _on_round_started(round_number: int) -> void:
	if not _combat_mode:
		return
	for entity_id in _entity_skills.keys():
		for skill_id in _entity_skills[entity_id].keys():
			var instance: SkillInstance = _entity_skills[entity_id][skill_id]
			if instance.tick_round_cooldown():
				print("[SkillSystem] ✓ Ronda %d: %s/%s disponible de nuevo" % [round_number, entity_id, skill_id])
				cooldown_finished.emit(entity_id, skill_id)
	combat_cooldowns_ticked.emit()


## Proceso de cooldowns (cada frame)
func _process(delta: float):
	if _combat_mode:
		return   # IA-0b: en combate los cooldowns avanzan por rondas, no por tiempo
	for entity_id in _entity_skills.keys():
		for skill_id in _entity_skills[entity_id].keys():
			var instance = _entity_skills[entity_id][skill_id] as SkillInstance
			
			var was_on_cooldown = instance.is_on_cooldown()
			instance.process_cooldown(delta)
			
			# Emitir evento si el cooldown terminó
			if was_on_cooldown and not instance.is_on_cooldown():
				cooldown_finished.emit(entity_id, skill_id)


## Debug: imprime habilidades de una entidad
func print_entity_skills(entity_id: String):
	if not _entity_skills.has(entity_id):
		print("[SkillSystem] Entity not found: %s" % entity_id)
		return
	
	print("\n[SkillSystem] Entity: %s" % entity_id)
	for skill_id in _entity_skills[entity_id].keys():
		var instance = _entity_skills[entity_id][skill_id]
		print("  - %s" % instance)

## ¿Tiene esta entidad la skill registrada?
func has_skill(entity_id: String, skill_id: String) -> bool:
	if not _entity_skills.has(entity_id):
		return false
	return _entity_skills[entity_id].has(skill_id)

## Desbloquea una skill para una entidad.
## Llamado por SkillEventHandler (vía narrativa) o directamente por código de juego.
##
## Valida prerequisite_requirements antes de desbloquear:
##   - La skill prereq debe estar desbloqueada (is_unlocked).
##   - El valor actual de la skill prereq debe ser >= su umbral.
##   Si alguna condición falla, emite skill_unlock_failed y devuelve false.
func unlock_skill(entity_id: String, skill_id: String) -> bool:
	var instance: SkillInstance = get_skill_instance(entity_id, skill_id)
	if not instance:
		return false
 
	var missing: Array[String] = get_missing_prerequisites(entity_id, skill_id)
	if not missing.is_empty():
		push_warning("[SkillSystem] Cannot unlock '%s' for '%s' — missing prerequisites: %s" % [
			skill_id, entity_id, str(missing)
		])
		EventBus.skill_unlock_failed.emit(entity_id, skill_id, missing)
		return false
 
	instance.unlock()
	print("[SkillSystem] Unlocked '%s' for '%s'" % [skill_id, entity_id])
	EventBus.skill_unlocked.emit(entity_id, skill_id)
	return true

## Spike 28d — Requisitos que la entidad no cumple para aprender `skill_id`, tenga o no
## instancia de ella. Cada requisito debe estar desbloqueado y llegar a su umbral.
func get_missing_prerequisites(entity_id: String, skill_id: String) -> Array[String]:
	var missing: Array[String] = []
	var definition: SkillDefinition = _skill_definitions.get(skill_id) as SkillDefinition
	if definition == null:
		return missing

	var character_system: Node = get_node_or_null("/root/Characters")
	for prereq_id in definition.prerequisite_requirements.keys():
		var threshold: int = definition.prerequisite_requirements[prereq_id]
		if not is_skill_unlocked(entity_id, prereq_id):
			missing.append(prereq_id)
		elif threshold > 0 and character_system \
				and character_system.get_skill_value(entity_id, prereq_id) < threshold:
			missing.append(prereq_id)
	return missing

## Spike 10 — Enseña una skill a una entidad que NO la tiene registrada.
## Caso de uso: libro de aprendizaje de una skill fuera del kit inicial
## (ItemCharacterBridge). register_entity_skills() solo crea instancias para
## las skills del kit, así que sin esto un libro de una skill nueva no tenía
## instancia sobre la que actuar (get_skill_instance() → null).
##
## Reglas:
##   - Solo crea la instancia si falta. Si ya existe, NO se salta el bloqueo:
##     devuelve su is_unlocked tal cual (desbloquear una skill ya registrada
##     sigue siendo asunto de unlock_skill()/narrativa).
##   - requires_unlock NO bloquea aquí — aprenderla es justo lo que la
##     desbloquea —, pero prerequisite_requirements SÍ se comprueban, vía
##     unlock_skill() (mismas señales: skill_unlocked / skill_unlock_failed).
##   - Si falla el desbloqueo, la instancia recién creada se retira: no
##     quedan skills a medias.
## El valor inicial del porcentaje NO se fija aquí (vive en CharacterSystem);
## lo fija quien llama.
## Devuelve true si tras la llamada la entidad tiene la skill desbloqueada.
func learn_skill(entity_id: String, skill_id: String) -> bool:
	if not _entity_skills.has(entity_id):
		push_warning("[SkillSystem] learn_skill: entity not registered: %s" % entity_id)
		return false

	if _entity_skills[entity_id].has(skill_id):
		var existing: SkillInstance = _entity_skills[entity_id][skill_id]
		return existing.is_unlocked

	var definition: SkillDefinition = get_skill_definition(skill_id)
	if not definition:
		return false

	var instance := SkillInstance.new(definition)
	instance.is_unlocked = false
	_entity_skills[entity_id][skill_id] = instance

	if not unlock_skill(entity_id, skill_id):
		_entity_skills[entity_id].erase(skill_id)
		return false

	print("[SkillSystem] Learned '%s' for '%s'" % [skill_id, entity_id])
	return true

## Spike 27b — Garantiza que la entidad tenga instancia de una skill, desbloqueada,
## SIN emitir skill_unlocked ni comprobar prerrequisitos (no es un aprendizaje: lo usa
## SkillMaterializer para las habilidades generales, que no tienen requisitos).
##   - Si la instancia ya existe, no la toca: devuelve su is_unlocked (como learn_skill()).
##   - Si falta, la crea desbloqueada y devuelve true.
##   - Devuelve false si la entidad no está registrada o la skill no existe en el catálogo.
## Idempotente. El valor (%) NO se fija aquí: vive en CharacterSystem.
func ensure_skill_instance(entity_id: String, skill_id: String) -> bool:
	if not _entity_skills.has(entity_id):
		return false

	if _entity_skills[entity_id].has(skill_id):
		var existing: SkillInstance = _entity_skills[entity_id][skill_id]
		return existing.is_unlocked

	var definition: SkillDefinition = _skill_definitions.get(skill_id) as SkillDefinition
	if definition == null:
		push_warning("[SkillSystem] ensure_skill_instance: skill not in catalog: %s" % skill_id)
		return false

	var instance := SkillInstance.new(definition)
	instance.is_unlocked = true
	_entity_skills[entity_id][skill_id] = instance
	return true

## ¿Está desbloqueada esta skill?
func is_skill_unlocked(entity_id: String, skill_id: String) -> bool:
	var instance = get_skill_instance(entity_id, skill_id)
	return instance.is_unlocked if instance else false

## Devuelve un snapshot completo de todas las skills de una entidad,
## listo para ser consumido por SkillTreeViewModel sin lógica adicional.
##
## Cada elemento del Array tiene la forma:
## {
##   "skill_id":          String,
##   "name_key":          String,
##   "description_key":   String,
##   "subcategory":       String,   # "MELEE", "RANGED", "EXPLORATION", etc.
##   "mode":              String,   # "COMBAT", "EXPLORATION", etc.
##   "current_value":     int,      # porcentaje actual (de CharacterSystem)
##   "base_success_rate": int,      # valor base de la definición
##   "is_unlocked":       bool,
##   "requires_unlock":   bool,     # true = necesita evento narrativo además de prereqs
##   "has_progression":   bool,
##   "prerequisite_requirements": Dictionary,  # { "skill_id": umbral_int }
##   "prereqs_met":       bool,     # true si TODOS los prereqs están ok ahora mismo
##   "missing_prereqs":   Array,    # IDs de los prereqs que faltan (vacío si prereqs_met)
##   "training_cost":     Dictionary, # vacío hasta que se implemente el sistema de costes
## }
##
## Devuelve Array vacío si la entidad no está registrada.
func get_entity_skill_snapshot(entity_id: String) -> Array:
	if not _entity_skills.has(entity_id):
		push_warning("[SkillSystem] get_entity_skill_snapshot: entity '%s' not registered" % entity_id)
		return []
 
	var character_system: Node = get_node_or_null("/root/Characters")
	var result: Array = []
 
	for skill_id in _entity_skills[entity_id].keys():
		var instance: SkillInstance = _entity_skills[entity_id][skill_id]
		var definition: SkillDefinition = instance.definition
 
		# Valor actual del porcentaje — vive en CharacterSystem
		var current_value: int = 0
		if character_system:
			current_value = character_system.get_skill_value(entity_id, skill_id)
 
		# Calcular prereqs_met y missing_prereqs
		var prereqs_met: bool = true
		var missing_prereqs: Array = []
 
		for prereq_id in definition.prerequisite_requirements.keys():
			var threshold: int = definition.prerequisite_requirements[prereq_id]
			var prereq_unlocked: bool = is_skill_unlocked(entity_id, prereq_id)
			var prereq_value: int = 0
			if character_system:
				prereq_value = character_system.get_skill_value(entity_id, prereq_id)
 
			var prereq_ok: bool = prereq_unlocked and (threshold == 0 or prereq_value >= threshold)
			if not prereq_ok:
				prereqs_met = false
				missing_prereqs.append(prereq_id)
 
		result.append({
			"skill_id":                   skill_id,
			"name_key":                   definition.name_key,
			"description_key":            definition.description_key,
			"subcategory":                definition.subcategory,
			"mode":                       definition.mode,
			"current_value":              current_value,
			"base_success_rate":          definition.base_success_rate,
			"is_unlocked":                instance.is_unlocked,
			"requires_unlock":            definition.requires_unlock,
			"has_progression":            definition.has_progression(),
			"prerequisite_requirements":  definition.prerequisite_requirements.duplicate(),
			"prereqs_met":                prereqs_met,
			"missing_prereqs":            missing_prereqs,
			"training_cost":              {},
			"effects":                    definition.effects.duplicate(),   # Array de Dicts
			"costs":                      definition.costs.duplicate(),     # { "stamina": 10.0, ... }
			"target_type":                definition.target_type,           # "SELF","SINGLE_ENEMY","MULTI_ENEMY","AREA"
			"range_cells":                definition.range_cells,           # M-1C: casillas; 0 = hereda del arma
			"base_cooldown":              definition.base_cooldown,         # float segundos
			"attribute_weights":          definition.attribute_weights.duplicate(),
			"tags":                       definition.tags.duplicate(),
		})
 
	return result

## Snapshot para SaveSystem
## ⭐ v4: incluye is_unlocked además de current_cooldown y total_uses
func get_save_state(entity_id: String) -> Dictionary:
	if not _entity_skills.has(entity_id):
		return {}

	var save_data = {}
	for skill_id in _entity_skills[entity_id].keys():
		var instance = _entity_skills[entity_id][skill_id] as SkillInstance
		save_data[skill_id] = {
			"current_cooldown": instance.current_cooldown,
			"total_uses":       instance.total_uses,
			"is_unlocked":      instance.is_unlocked,  # ⭐ NUEVO v4
		}

	return save_data

## Carga snapshot desde SaveSystem
## ⭐ v4: restaura is_unlocked con default true (backward-compatible)
func load_save_state(entity_id: String, save_data: Dictionary):
	if not _entity_skills.has(entity_id):
		return

	for skill_id in save_data.keys():
		# Spike 10 — skills aprendidas en runtime (learn_skill) no están en el
		# kit con el que se registra la entidad al cargar: se recrean aquí a
		# partir de su definición, o se perderían al cargar la partida.
		if not _entity_skills[entity_id].has(skill_id):
			var learned_definition: SkillDefinition = get_skill_definition(skill_id)
			if learned_definition:
				_entity_skills[entity_id][skill_id] = SkillInstance.new(learned_definition)
		var instance = get_skill_instance(entity_id, skill_id)
		if instance:
			instance.current_cooldown = save_data[skill_id].get("current_cooldown", 0.0)
			instance.total_uses       = save_data[skill_id].get("total_uses",       0)
			instance.is_unlocked      = save_data[skill_id].get("is_unlocked",      true)  # ⭐ NUEVO v4

# ============================================
# UTILIDADES DE DEBUG (NUEVAS)
# ============================================

## Lista todas las skills cargadas por categoría
func print_all_skills_by_category():
	print("\n[SkillSystem] ========== ALL LOADED SKILLS ==========")
	
	# Agrupar por mode
	var by_mode: Dictionary = {}
	
	for skill_id in _skill_definitions.keys():
		var skill_def = _skill_definitions[skill_id]
		var mode = skill_def.mode
		
		if not by_mode.has(mode):
			by_mode[mode] = []
		
		by_mode[mode].append(skill_def)
	
	# Imprimir por categoría
	for mode in by_mode.keys():
		print("\n  [%s] (%d skills)" % [mode, by_mode[mode].size()])
		for skill_def in by_mode[mode]:
			var cost_text = ""
			if skill_def.has_cost():
				cost_text = " | Cost: %s" % skill_def.costs
			
			print("    - %s%s" % [skill_def.id, cost_text])
	
	print("\n[SkillSystem] =============================================\n")
