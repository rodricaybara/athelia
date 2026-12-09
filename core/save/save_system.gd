class_name SaveSystem
extends Node

## SaveSystem - Gestor central de guardado/carga
## Responsabilidades:
## - Serializar estado del juego
## - Guardar en disco (JSON)
## - Cargar desde disco
## - Validar integridad
## - Gestionar backups

## Señales
signal save_started(slot_id: String)
signal save_completed(slot_id: String)
signal save_failed(slot_id: String, reason: String)
signal load_started(slot_id: String)
signal load_completed(slot_id: String)
signal load_failed(slot_id: String, reason: String)

## Configuración
const SAVE_DIR: String         = "user://saves/"
const SAVE_EXTENSION: String   = ".save"
const BACKUP_EXTENSION: String = ".backup"

## Referencias a sistemas
var resource_system:   ResourceSystem = null
var skill_system:      SkillSystem    = null
var economy_system:    Node           = null
var equipment_manager: Node           = null  # ⭐ NUEVO v4

## Playtime tracking
var playtime_seconds: float = 0.0

## Mejoras post-Spike 3, Grupo 1 — scene_id de la escena narrativa activa en
## el save cargado más recientemente, o "" si no había ninguna. Rellenado por
## _restore_narrative_state(), consumido por MainMenuViewModel.request_load_game()
## vía get_pending_narrative_scene_id(). SaveSystem no transiciona GameState —
## nunca lo ha hecho (ver punto 9, comentado, en _restore_state()) — solo deja
## el dato disponible para quien orquesta la carga.
var _pending_narrative_scene_id: String = ""

## Spike 7 — true cuando ExplorationController._quickload() ha marcado una
## carga pendiente y ha recargado la escena. Autoload → sobrevive a
## get_tree().reload_current_scene(); MainMenuViewModel lo consume una sola
## vez en su _ready() de la sesión recién arrancada.
var _pending_quickload: bool = false

## Inicialización
func _ready():
	_ensure_save_directory()

	resource_system   = get_node_or_null("/root/Resources")
	skill_system      = get_node_or_null("/root/Skills")
	economy_system    = get_node_or_null("/root/Economy")
	equipment_manager = get_node_or_null("/root/Equipment")  # ⭐ NUEVO v4

	if not resource_system:
		push_error("[SaveSystem] ResourceSystem not found!")
	if not skill_system:
		push_error("[SaveSystem] SkillSystem not found!")
	if not economy_system:
		push_warning("[SaveSystem] EconomySystem not found!")
	if not equipment_manager:
		push_warning("[SaveSystem] EquipmentManager not found — equipment won't be saved/loaded")

	print("[SaveSystem] Initialized")
	print("[SaveSystem] Save directory: %s" % SAVE_DIR)


## Actualiza playtime
func _process(delta: float):
	playtime_seconds += delta


## Asegura que existe el directorio de guardado
func _ensure_save_directory():
	var dir = DirAccess.open("user://")
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")


## Obtiene la ruta completa del archivo de guardado
func _get_save_path(slot_id: String) -> String:
	return SAVE_DIR + slot_id + SAVE_EXTENSION


## Obtiene la ruta del backup
func _get_backup_path(slot_id: String) -> String:
	return SAVE_DIR + slot_id + BACKUP_EXTENSION


# ============================================
# GUARDAR
# ============================================

## Guarda el juego en un slot
func save_game(slot_id: String = "quicksave") -> bool:
	# Spec v1.7.1 (D7): solo se guarda en savepoints, nunca a mitad de combate.
	if GameLoop.is_in_combat():
		push_warning("[SaveSystem] Guardado rechazado: hay un combate en curso (slot '%s')" % slot_id)
		save_failed.emit(slot_id, "IN_COMBAT")
		return false
	save_started.emit(slot_id)
	print("[SaveSystem] Saving game to slot: %s" % slot_id)

	var save_data = SaveData.new()
	save_data.save_id = slot_id

	save_data.metadata["timestamp"]        = Time.get_datetime_string_from_system()
	save_data.metadata["playtime_seconds"] = int(playtime_seconds)
	save_data.metadata["game_build"]       = "0.1.0-spike"
	save_data.metadata["save_id"]          = slot_id

	if not _collect_player_state(save_data):
		save_failed.emit(slot_id, "Failed to collect player state")
		return false

	_collect_world_state(save_data)

	if not _collect_economy_state(save_data):
		push_warning("[SaveSystem] Failed to collect economy state, continuing anyway")

	if not save_data.validate():
		save_failed.emit(slot_id, "Validation failed")
		return false

	var json_string = JSON.stringify(save_data.to_dict(), "\t")

	var save_path = _get_save_path(slot_id)
	if FileAccess.file_exists(save_path):
		_create_backup(slot_id)

	var file = FileAccess.open(save_path, FileAccess.WRITE)
	if not file:
		save_failed.emit(slot_id, "Cannot open file for writing")
		return false

	file.store_string(json_string)
	file.close()

	print("[SaveSystem] Game saved successfully (%d bytes)" % json_string.length())
	save_completed.emit(slot_id)
	return true


## Recopila el estado del jugador
func _collect_player_state(save_data: SaveData) -> bool:
	# Spike 12: la posición solo existe si la escena de exploración tiene un
	# nodo "Player". Las escenas sin jugador físico (mapa de puntos de
	# interés) guardan sin posición. Antes esto abortaba el guardado entero,
	# lo que habría bloqueado cualquier savepoint (triggers_save).
	# La restauración ya tolera un Player ausente, así que es simétrico.
	# SAVE_VERSION no cambia: la clave "position" pasa a ser opcional.
	var player = _find_player()
	if player:
		save_data.player_state["position"] = {
			"x": player.position.x,
			"y": player.position.y
		}
	else:
		print("[SaveSystem] No Player node in exploration scene — position not saved")

	# Recursos (HP, stamina, gold actuales)
	save_data.player_state["resources"] = resource_system.get_save_state("player")

	# Skills: cooldowns, total_uses, is_unlocked (v4 del SkillSystem)
	save_data.player_state["skills"] = skill_system.get_save_state("player")

	# Inventario
	save_data.player_state["inventory"] = Inventory.get_save_state("player")

	# ⭐ NUEVO v5: snapshot de CharacterSystem — definition_id, nombre, atributos base.
	# CharacterSystem.get_save_state()/load_save_state() ya existían, preparados
	# para esto, pero nunca se habían conectado aquí.
	var character_system = get_node_or_null("/root/Characters")
	if character_system:
		save_data.player_state["character"] = character_system.get_save_state("player")
	else:
		push_warning("[SaveSystem] CharacterSystem not found — character snapshot won't be saved")
		save_data.player_state["character"] = {}

	# ⭐ NUEVO v4: Skill values de progresión (viven en CharacterSystem)
	if character_system:
		save_data.player_state["skill_values"] = character_system.get_all_skill_values("player")
		print("[SaveSystem] Skill values collected: %d" % save_data.player_state["skill_values"].size())
	else:
		push_warning("[SaveSystem] CharacterSystem not found — skill_values won't be saved")
		save_data.player_state["skill_values"] = {}

	# ⭐ NUEVO v4: Equipamiento (vive en EquipmentManager)
	if equipment_manager:
		save_data.player_state["equipment"] = equipment_manager.get_save_state("player")
		print("[SaveSystem] Equipment collected: %d slots" % save_data.player_state["equipment"].size())
	else:
		save_data.player_state["equipment"] = {}

	# Estado narrativo (flags, variables, eventos, checkpoints, escena activa)
	_collect_narrative_state(save_data)
	
	# Estado del grupo de compañeros del player
	_collect_party_state(save_data)

	return true


## Recopila el estado del mundo
func _collect_world_state(save_data: SaveData):
	var current_scene = get_tree().current_scene
	if current_scene:
		save_data.world_state["current_scene"] = current_scene.scene_file_path


## Recopila el estado económico
func _collect_economy_state(save_data: SaveData) -> bool:
	if not economy_system:
		return true
	if not economy_system.has_method("get_save_state"):
		push_warning("[SaveSystem] EconomySystem has no get_save_state()")
		return false
	save_data.economy_state = economy_system.get_save_state()
	print("[SaveSystem] Economy collected: %d shops" % save_data.economy_state.get("shops", {}).size())
	return true


## Recopila el estado narrativo y checkpoints
func _collect_narrative_state(save_data: SaveData):
	save_data.narrative_state["flags"] = {}
	for flag in Narrative.get_active_flags():
		save_data.narrative_state["flags"][flag] = true

	save_data.narrative_state["variables"]        = Narrative.get_all_variables()
	save_data.narrative_state["completed_events"] = Narrative.get_completed_events()
	save_data.narrative_state["checkpoints"]      = Checkpoints.get_save_state()

	# ⭐ NUEVO v6 (mejoras post-Spike 3, Grupo 1) — escena narrativa activa, si
	# la hay. SceneOrchestrator es la única fuente de verdad de qué overlay
	# está activo (_current_overlay ya apunta al panel narrativo durante todo
	# NARRATIVE_SCENE, incluso con Diálogo abierto encima como sub-overlay).
	# Duck-typing vía has_method(), mismo estilo que usa el propio
	# SceneOrchestrator con sus overlays.
	var current_scene_id := ""
	var orchestrator := get_node_or_null("/root/SceneOrchestrator")
	if orchestrator and orchestrator.has_method("get_current_overlay"):
		var overlay = orchestrator.get_current_overlay()
		if overlay and overlay.has_method("get_current_scene_id"):
			current_scene_id = overlay.get_current_scene_id()
	save_data.narrative_state["current_narrative_scene_id"] = current_scene_id

	print("[SaveSystem] Narrative state collected:")
	print("  Flags: %d"       % save_data.narrative_state["flags"].size())
	print("  Variables: %d"   % save_data.narrative_state["variables"].size())
	print("  Events: %d"      % save_data.narrative_state["completed_events"].size())
	print("  Checkpoints: %d" % save_data.narrative_state["checkpoints"]["reached_checkpoints"].size())
	print("  Narrative scene: %s" % (current_scene_id if not current_scene_id.is_empty() else "(none)"))


# ============================================
# CARGAR
# ============================================

## Carga el juego desde un slot
func load_game(slot_id: String = "quicksave") -> bool:
	load_started.emit(slot_id)
	print("[SaveSystem] Loading game from slot: %s" % slot_id)

	var save_path = _get_save_path(slot_id)
	if not FileAccess.file_exists(save_path):
		load_failed.emit(slot_id, "Save file not found")
		return false

	var file = FileAccess.open(save_path, FileAccess.READ)
	if not file:
		load_failed.emit(slot_id, "Cannot open file for reading")
		return false

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	if json.parse(json_string) != OK:
		push_error("[SaveSystem] JSON parse error: %s (line %d)" % [
			json.get_error_message(), json.get_error_line()
		])
		load_failed.emit(slot_id, "JSON parse error")
		return false

	var save_data = SaveData.from_dict(json.data)
	if not save_data:
		load_failed.emit(slot_id, "Failed to parse save data")
		return false

	if not _restore_state(save_data):
		load_failed.emit(slot_id, "Failed to restore state")
		return false

	playtime_seconds = save_data.metadata.get("playtime_seconds", 0.0)

	print("[SaveSystem] Game loaded successfully")
	load_completed.emit(slot_id)
	return true


## Restaura el estado completo desde un SaveData
func _restore_state(save_data: SaveData) -> bool:
	print("[SaveSystem] Restoring state...")

	# 0. ⭐ NUEVO v5: CharacterSystem PRIMERO — si "player" no existe todavía
	# (arranque en frío), load_save_state() lo registra vía definition_id
	# guardado antes de tocar atributos. Los pasos siguientes (resources,
	# skills) asumen que la entidad ya existe en SUS PROPIOS registros —
	# eso sigue pendiente (ver nota de scope: escena de exploración de
	# producción), pero al menos CharacterSystem ya no se queda sin
	# atributos/nombre tras cargar.
	var character_data: Dictionary = save_data.player_state.get("character", {})
	if not character_data.is_empty():
		var character_system = get_node_or_null("/root/Characters")
		if character_system:
			character_system.load_save_state("player", character_data)
			print("[SaveSystem] Character restored: '%s' (%s)" % [
				character_system.get_character_name("player"),
				character_data.get("definition_id", "?")
			])
		else:
			push_warning("[SaveSystem] CharacterSystem not found — character snapshot not restored")

	# 1. Recursos (fundamentales — van primero)
	# Arranque en frío: si "player" no existe en ResourceSystem (ej. Cargar
	# Partida desde el menú sin pasar por Character Creation), load_save_state()
	# no hace NADA silenciosamente — hay que registrar la entidad primero.
	var resources_data = save_data.player_state.get("resources", {})
	if not resources_data.is_empty():
		if not resource_system.has_entity("player"):
			resource_system.register_entity("player")
			print("[SaveSystem] 'player' not in ResourceSystem — cold-start bootstrap")
		resource_system.load_save_state("player", resources_data)
		print("[SaveSystem] Resources restored")

	# 2. Skills: cooldowns, total_uses, is_unlocked
	# Mismo caso que Resources. El universo de skills a registrar sale del
	# propio snapshot (sus keys) — NO de un kit fijo hardcodeado — así el
	# bootstrap sigue funcionando aunque el kit inicial cambie en el futuro.
	var skills_data = save_data.player_state.get("skills", {})
	if not skills_data.is_empty():
		if not skill_system.has_entity("player"):
			skill_system.register_entity_skills("player", skills_data.keys())
			print("[SaveSystem] 'player' not in SkillSystem — cold-start bootstrap (%d skills)" % skills_data.size())
		skill_system.load_save_state("player", skills_data)
		print("[SaveSystem] Skills restored (cooldowns reset)")

	# 3. ⭐ NUEVO v4: Skill values de progresión (CharacterSystem)
	var skill_values_data = save_data.player_state.get("skill_values", {})
	if not skill_values_data.is_empty():
		var character_system = get_node_or_null("/root/Characters")
		if character_system:
			for skill_id in skill_values_data.keys():
				character_system.set_skill_value("player", skill_id, skill_values_data[skill_id])
			print("[SaveSystem] Skill values restored: %d" % skill_values_data.size())
		else:
			push_warning("[SaveSystem] CharacterSystem not found — skill_values not restored")

	# 3.5 Spike 27b: habilidades generales. load_save_state() REEMPLAZA skill_values, así
	# que se completa aquí, después de restaurarlos (cubre partidas anteriores a la 27b).
	# Fuera de los if anteriores; idempotente; nunca pisa un valor restaurado.
	if skill_system and skill_system.has_entity("player"):
		SkillMaterializer.materialize("player")

	# 4. Estado narrativo
	_restore_narrative_state(save_data)

	# 5. Posición del jugador
	var player = _find_player()
	if player:
		var pos_data = save_data.player_state.get("position", {})
		player.position = Vector2(
			pos_data.get("x", 0.0),
			pos_data.get("y", 0.0)
		)
		print("[SaveSystem] Player position restored: %s" % player.position)

	# 6. Inventario
	var inventory_data = save_data.player_state.get("inventory", {})
	if not inventory_data.is_empty():
		Inventory.load_save_state("player", inventory_data)
		print("[SaveSystem] Inventory restored")

	# 7. ⭐ NUEVO v4: Equipamiento (EquipmentManager)
	var equipment_data = save_data.player_state.get("equipment", {})
	if not equipment_data.is_empty() and equipment_manager:
		equipment_manager.load_save_state("player", equipment_data)
		print("[SaveSystem] Equipment restored: %d slots" % equipment_data.size())

	# 8. Economía (tiendas)
	if economy_system and economy_system.has_method("load_save_state"):
		var economy_data = save_data.economy_state
		if not economy_data.is_empty():
			if economy_system.load_save_state(economy_data):
				print("[SaveSystem] Economy restored")
			else:
				push_warning("[SaveSystem] Economy restoration had errors")

	# 8.5 Grupo de compañeros del player
	_restore_party_state(save_data)
	# 9. Cambio de escena: no se hace aquí — SaveSystem nunca ha transicionado
	# GameState (ver comentario en _pending_narrative_scene_id, arriba).
	# get_pending_narrative_scene_id() deja el dato listo para que
	# MainMenuViewModel.request_load_game() decida entre
	# enter_narrative_scene()/enter_exploration() tras esta llamada.

	return true


## Restaura el estado narrativo y checkpoints
func _restore_narrative_state(save_data: SaveData):
	print("[SaveSystem] Restoring narrative state...")

	var narrative_data = save_data.narrative_state

	Narrative.clear_all()

	var flags_data = narrative_data.get("flags", {})
	for flag in flags_data.keys():
		if flags_data[flag]:
			Narrative.set_flag(flag)
	print("  Flags restored: %d" % flags_data.size())

	var vars_data = narrative_data.get("variables", {})
	for var_name in vars_data.keys():
		Narrative.set_variable(var_name, vars_data[var_name])
	print("  Variables restored: %d" % vars_data.size())

	var events_data = narrative_data.get("completed_events", [])
	for event_id in events_data:
		Narrative.register_event(event_id)
	print("  Events restored: %d" % events_data.size())

	var checkpoints_data = narrative_data.get("checkpoints", {})
	if not checkpoints_data.is_empty():
		Checkpoints.load_save_state(checkpoints_data)

	# ⭐ NUEVO v6 (mejoras post-Spike 3, Grupo 1) — no transiciona GameState
	# aquí, solo deja el dato disponible (ver get_pending_narrative_scene_id()).
	_pending_narrative_scene_id = narrative_data.get("current_narrative_scene_id", "")
	print("  Pending narrative scene: %s" % (_pending_narrative_scene_id if not _pending_narrative_scene_id.is_empty() else "(none)"))

	print("[SaveSystem] Narrative state restored successfully")

func _collect_party_state(save_data: SaveData) -> void:
	var party := get_node_or_null("/root/Party")
	if not party:
		return
	save_data.player_state["party"] = party.get_save_state()
	print("[SaveSystem] Party collected: %d companions" % party.get_party_members().size())
 
func _restore_party_state(save_data: SaveData) -> void:
	var party := get_node_or_null("/root/Party")
	if not party:
		return
	var party_data: Dictionary = save_data.player_state.get("party", {})
	if not party_data.is_empty():
		party.load_save_state(party_data)
		print("[SaveSystem] Party restored: %d companions" % party.get_party_members().size())
		
## Llamado por ExplorationController._quickload() justo antes de recargar
## la escena. No carga nada todavía — solo dispara la intención para que la
## nueva sesión, ya limpia, la resuelva por el camino que sabemos que
## funciona (MainMenuViewModel.request_load_game()).
func request_pending_quickload() -> void:
	_pending_quickload = true
 
 
## Consumido una única vez por MainMenuViewModel al arrancar. Devuelve true
## solo la primera vez tras marcarse — una recarga posterior por cualquier
## otro motivo (F5 normal, etc.) no debe volver a disparar una carga sola.
func consume_pending_quickload() -> bool:
	var was_pending := _pending_quickload
	_pending_quickload = false
	return was_pending
 

# ============================================
# UTILIDADES
# ============================================

## Crea un backup del save actual
func _create_backup(slot_id: String):
	var save_path   = _get_save_path(slot_id)
	var backup_path = _get_backup_path(slot_id)
	var dir = DirAccess.open(SAVE_DIR)
	if dir.file_exists(slot_id + SAVE_EXTENSION):
		dir.copy(save_path, backup_path)
		print("[SaveSystem] Backup created: %s" % backup_path)


## Busca el nodo Player en la escena de exploración
## IMPORTANTE: SceneOrchestrator instancia la exploración de forma aditiva
## (get_tree().root.add_child(), nombrada "ExplorationScene") en vez de con
## change_scene_to_file(). Por eso get_tree().current_scene NUNCA apunta a
## ella mientras MainMenuScreen siga siendo la Main Scene del proyecto —
## hay que buscar explícitamente bajo el nodo que SceneOrchestrator creó.
func _find_player() -> Node:
	var exploration_scene := get_tree().root.get_node_or_null("ExplorationScene")
	if exploration_scene:
		var player := exploration_scene.get_node_or_null("Player")
		if player:
			return player
		player = _find_node_by_name(exploration_scene, "Player")
		if player:
			return player

	# Fallback — por si en el futuro se pasa a change_scene_to_file()
	var current_scene = get_tree().current_scene
	if not current_scene:
		return null
	var player = current_scene.get_node_or_null("Player")
	if player:
		return player
	return _find_node_by_name(current_scene, "Player")


## Busca un nodo por nombre recursivamente
func _find_node_by_name(node: Node, node_name: String) -> Node:
	if node.name == node_name:
		return node
	for child in node.get_children():
		var found = _find_node_by_name(child, node_name)
		if found:
			return found
	return null


## Verifica si existe un save en un slot
func has_save(slot_id: String = "quicksave") -> bool:
	return FileAccess.file_exists(_get_save_path(slot_id))


## Obtiene información de un save sin cargarlo completo
func get_save_info(slot_id: String = "quicksave") -> Dictionary:
	if not has_save(slot_id):
		return {}
	var file = FileAccess.open(_get_save_path(slot_id), FileAccess.READ)
	if not file:
		return {}
	var json = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		file.close()
		return {}
	file.close()
	return json.data.get("metadata", {})


## Mejoras post-Spike 3, Grupo 1 — devuelve el scene_id de la escena narrativa
## activa en el save cargado más recientemente, o "" si no había ninguna.
## Solo válido leerlo justo después de un load_game() que devolvió true.
## Lo consume MainMenuViewModel.request_load_game() para decidir entre
## enter_narrative_scene()/enter_exploration().
func get_pending_narrative_scene_id() -> String:
	return _pending_narrative_scene_id


## Debug: imprime información del save
func print_save_info(slot_id: String = "quicksave"):
	var info = get_save_info(slot_id)
	if info.is_empty():
		print("[SaveSystem] No save found in slot: %s" % slot_id)
		return
	print("\n[SaveSystem] Save info for '%s':" % slot_id)
	print("  Timestamp: %s"    % info.get("timestamp",        "N/A"))
	print("  Playtime:  %d s"  % info.get("playtime_seconds", 0))
	print("  Build:     %s"    % info.get("game_build",       "N/A"))
