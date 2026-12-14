extends Node

## PartyManager - Gestor del grupo activo de companions
## Autoload: /root/Party
##
## IA-3c: cada companion tiene una orden por defecto (ids de CombatOrders). Cada combate
##     empieza con ella; cambiarla durante un combate no la modifica.

# ============================================
# CONSTANTES
# ============================================

const MAX_PARTY_SIZE: int = 3

# ============================================
# ESTADO
# ============================================

var _party_members: Array[String] = []
var _incapacitated: Array[String] = []

## IA-3c — Orden por defecto: { companion_id: StringName }
var _default_orders: Dictionary = {}

# ============================================
# INICIALIZACIÓN
# ============================================

func _ready() -> void:
	EventBus.combat_ended.connect(_on_combat_ended)
	print("[PartyManager] Initialized — max party size: %d" % MAX_PARTY_SIZE)


# ============================================
# API PÚBLICA — GESTIÓN DEL GRUPO
# ============================================

func join_party(companion_id: String, definition_id: String = "") -> bool:
	if _party_members.has(companion_id):
		push_warning("[PartyManager] '%s' already in party" % companion_id)
		return false

	if _party_members.size() >= MAX_PARTY_SIZE:
		push_warning("[PartyManager] Party is full (%d/%d)" % [_party_members.size(), MAX_PARTY_SIZE])
		return false

	var def_id := definition_id if not definition_id.is_empty() else companion_id

	if not _register_in_systems(companion_id, def_id):
		push_error("[PartyManager] Failed to register '%s' in systems" % companion_id)
		return false

	_party_members.append(companion_id)
	# IA-3c: orden inicial declarada en la definición
	_default_orders[companion_id] = _definition_default_order(def_id)

	EventBus.companion_joined.emit(companion_id)
	print("[PartyManager] '%s' joined the party (%d/%d)" % [
		companion_id, _party_members.size(), MAX_PARTY_SIZE
	])
	return true


func leave_party(companion_id: String) -> bool:
	if not _party_members.has(companion_id):
		push_warning("[PartyManager] '%s' is not in party" % companion_id)
		return false

	_party_members.erase(companion_id)
	_incapacitated.erase(companion_id)
	_default_orders.erase(companion_id)
	_unregister_from_systems(companion_id)

	EventBus.companion_left.emit(companion_id)
	print("[PartyManager] '%s' left the party" % companion_id)
	return true


func die_permanently(companion_id: String) -> void:
	if not _party_members.has(companion_id):
		push_warning("[PartyManager] '%s' is not in party, cannot die permanently" % companion_id)
		return

	_party_members.erase(companion_id)
	_incapacitated.erase(companion_id)
	_default_orders.erase(companion_id)
	_unregister_from_systems(companion_id)

	var flag_id := "flag.companion_%s_dead" % companion_id.replace("companion_", "")
	Narrative.set_flag(flag_id)

	EventBus.companion_died_permanently.emit(companion_id)
	EventBus.companion_left.emit(companion_id)

	print("[PartyManager] '%s' died permanently — flag '%s' set" % [companion_id, flag_id])


# ============================================
# API PÚBLICA — ORDEN POR DEFECTO (IA-3c)
# ============================================

## Orden con la que el companion empieza cada combate (free si no está en el grupo).
func get_default_order(companion_id: String) -> StringName:
	return _default_orders.get(companion_id, CombatOrders.FREE)


## false si no está en el grupo o la orden no existe; en ese caso no cambia nada.
func set_default_order(companion_id: String, order_id: StringName) -> bool:
	if not _party_members.has(companion_id):
		push_warning("[PartyManager] set_default_order: '%s' not in party" % companion_id)
		return false
	if not CombatOrders.is_valid(order_id):
		push_warning("[PartyManager] set_default_order: orden no válida '%s'" % String(order_id))
		return false
	_default_orders[companion_id] = order_id
	print("[PartyManager] '%s' orden por defecto → %s" % [companion_id, order_id])
	return true


func _definition_default_order(definition_id: String) -> StringName:
	var definition: CharacterDefinition = Characters.get_definition(definition_id)
	return CombatOrders.normalize(definition.default_order if definition != null else &"")


# ============================================
# API PÚBLICA — INCAPACITACIÓN
# ============================================

func set_incapacitated(companion_id: String) -> void:
	if not _party_members.has(companion_id):
		return
	if not _incapacitated.has(companion_id):
		_incapacitated.append(companion_id)
	EventBus.companion_incapacitated.emit(companion_id)
	print("[PartyManager] '%s' incapacitated" % companion_id)


func revive(companion_id: String, hp_restored: float = 5.0) -> void:
	if not _incapacitated.has(companion_id):
		push_warning("[PartyManager] '%s' is not incapacitated" % companion_id)
		return

	_incapacitated.erase(companion_id)
	Resources.set_resource(companion_id, "health", hp_restored)
	EventBus.companion_revived.emit(companion_id)
	print("[PartyManager] '%s' revived with %.0f HP" % [companion_id, hp_restored])


func is_incapacitated(companion_id: String) -> bool:
	return _incapacitated.has(companion_id)


func is_active(companion_id: String) -> bool:
	return _party_members.has(companion_id) and not _incapacitated.has(companion_id)


# ============================================
# API PÚBLICA — CONSULTAS
# ============================================

func get_party_members() -> Array[String]:
	return _party_members.duplicate()


func get_active_members() -> Array[String]:
	var result: Array[String] = []
	for id in _party_members:
		if not _incapacitated.has(id):
			result.append(id)
	return result


func has_companions() -> bool:
	return not _party_members.is_empty()


func is_in_party(companion_id: String) -> bool:
	return _party_members.has(companion_id)


func get_formation_index(companion_id: String) -> int:
	return _party_members.find(companion_id)


func all_incapacitated() -> bool:
	if _party_members.is_empty():
		return false
	for id in _party_members:
		if not _incapacitated.has(id):
			return false
	return true

# ============================================
# REGISTRO EN SISTEMAS
# ============================================

func _register_in_systems(companion_id: String, definition_id: String) -> bool:
	if not Characters.has_entity(companion_id):
		if not Characters.has_definition(definition_id):
			push_error("[PartyManager] CharacterDefinition '%s' not found" % definition_id)
			return false
		if not Characters.register_entity(companion_id, definition_id):
			push_error("[PartyManager] Failed to register '%s' in CharacterSystem" % companion_id)
			return false
	else:
		print("[PartyManager] '%s' already in CharacterSystem — skipping" % companion_id)
 
	Resources.register_entity(companion_id)
 
	var skills_node: Node = get_node_or_null("/root/Skills")
	if skills_node:
		if not skills_node.has_entity(companion_id):  # Spike 14: API pública en vez de _entity_skills
			# Kit fijo leído de la propia CharacterDefinition del companion —
			# antes se llamaba sin segundo argumento, que registra TODO el
			# catálogo (19+ skills) en vez de solo las suyas.
			var companion_def := Characters.get_definition(definition_id)
			var companion_skill_ids: Array[String] = companion_def.skills if companion_def else []
			if companion_skill_ids.is_empty():
				push_warning("[PartyManager] '%s' tiene skills vacío en su CharacterDefinition" % definition_id)
			SkillMaterializer.register_kit(companion_id, companion_skill_ids)  # Spike 28d
			for skill_id in skills_node._entity_skills.get(companion_id, {}).keys():
				var instance: SkillInstance = skills_node.get_skill_instance(companion_id, skill_id)
				if instance:
					instance.is_unlocked = true
		else:
			print("[PartyManager] '%s' already in SkillSystem — skipping" % companion_id)
 
	# Spike 27b — habilidades generales (valor base + instancia). Fuera del if de arriba:
	# idempotente, y cubre tanto join_party como la carga de partida.
	if skills_node and skills_node.has_entity(companion_id):
		SkillMaterializer.materialize(companion_id)

	var inventory: Node = get_node_or_null("/root/Inventory")
	if inventory:
		inventory.register_entity(companion_id)
 
	var equipment: Node = get_node_or_null("/root/Equipment")
	if equipment:
		equipment.register_entity(companion_id)
 
	print("[PartyManager] '%s' registered in all systems" % companion_id)
	return true

func _unregister_from_systems(companion_id: String) -> void:
	# Spike 14: la baja completa vive en EntityLifecycle (mismo orden que antes:
	# Characters, Resources, Skills, Equipment, Inventory).
	EntityLifecycle.unregister_everywhere(companion_id)
	print("[PartyManager] '%s' unregistered from all systems" % companion_id)

# ============================================
# CALLBACKS
# ============================================

func _on_combat_ended(result: String) -> void:
	if result == "victory" or result == "escaped":
		var to_revive := _incapacitated.duplicate()
		for companion_id in to_revive:
			revive(companion_id, 1.0)
			print("[PartyManager] '%s' survived combat (incapacitated) — revived with 1 HP" % companion_id)

	_incapacitated.clear()


# ============================================
# SAVE / LOAD
# ============================================

func get_save_state() -> Dictionary:
	var members_data: Array = []
	for companion_id in _party_members:
		members_data.append({
			"companion_id":  companion_id,
			"definition_id": companion_id,
			"default_order": String(get_default_order(companion_id)),
			"resources":     Resources.get_save_state(companion_id),
			"skills":        Skills.get_save_state(companion_id) if get_node_or_null("/root/Skills") else {},
			"skill_values":  Characters.get_all_skill_values(companion_id),   # 27b-2 (clave opcional)
			"inventory":     Inventory.get_save_state(companion_id) if get_node_or_null("/root/Inventory") else {},
			"equipment":     Equipment.get_save_state(companion_id) if get_node_or_null("/root/Equipment") else {},
		})
	return { "party_members": members_data }


func load_save_state(save_data: Dictionary) -> void:
	for companion_id in _party_members.duplicate():
		_unregister_from_systems(companion_id)
	_party_members.clear()
	_incapacitated.clear()
	_default_orders.clear()

	var members_data: Array = save_data.get("party_members", [])
	for member_data in members_data:
		var companion_id: String  = member_data.get("companion_id", "")
		var definition_id: String = member_data.get("definition_id", companion_id)

		if companion_id.is_empty():
			continue

		if not _register_in_systems(companion_id, definition_id):
			push_error("[PartyManager] Failed to restore companion: %s" % companion_id)
			continue

		_party_members.append(companion_id)

		# IA-3c: las partidas antiguas ya llegan migradas desde SaveData
		if member_data.has("default_order"):
			_default_orders[companion_id] = CombatOrders.normalize(StringName(str(member_data["default_order"])))
		else:
			_default_orders[companion_id] = _definition_default_order(definition_id)

		# Restaurar estado de sistemas
		var resources_data: Dictionary = member_data.get("resources", {})
		if not resources_data.is_empty():
			Resources.load_save_state(companion_id, resources_data)

		var skills_data: Dictionary = member_data.get("skills", {})
		var skills_node: Node = get_node_or_null("/root/Skills")
		if skills_node and not skills_data.is_empty():
			skills_node.load_save_state(companion_id, skills_data)

		# Spike 27b-2 — valores de habilidad guardados (clave opcional). Fusionan sobre lo que
		# ya dejó _register_in_systems (definición + generales); los guardados ganan.
		# Sin la clave (partidas anteriores) no se ejecuta nada: carga como antes.
		var skill_values_data: Dictionary = member_data.get("skill_values", {})
		if not skill_values_data.is_empty():
			var restored_count: int = Characters.restore_skill_values(companion_id, skill_values_data)
			print("[PartyManager] '%s': %d skill_values restaurados" % [companion_id, restored_count])
			if skills_node and skills_node.has_entity(companion_id):
				SkillMaterializer.materialize(companion_id)   # solo rellena lo que falte (+0 esperado)

		var inventory_data: Dictionary = member_data.get("inventory", {})
		var inventory: Node = get_node_or_null("/root/Inventory")
		if inventory and not inventory_data.is_empty():
			inventory.load_save_state(companion_id, inventory_data)

		var equipment_data: Dictionary = member_data.get("equipment", {})
		var equipment: Node = get_node_or_null("/root/Equipment")
		if equipment and not equipment_data.is_empty():
			equipment.load_save_state(companion_id, equipment_data)

		print("[PartyManager] Restored companion: %s (default_order: %s)" % [
			companion_id, _default_orders[companion_id]
		])

	print("[PartyManager] Loaded party: %d members" % _party_members.size())


# ============================================
# DEBUG
# ============================================

func print_party_state() -> void:
	print("\n[PartyManager] === PARTY STATE ===")
	if _party_members.is_empty():
		print("  (empty)")
		return
	for companion_id in _party_members:
		var hp: float = Resources.get_resource_amount(companion_id, "health")
		var status: String = "INCAPACITATED" if _incapacitated.has(companion_id) else "active"
		print("  - %s  HP:%.0f  [%s]  default_order:%s" % [companion_id, hp, status, get_default_order(companion_id)])
	print("")
