class_name CombatHudViewModel
extends Node

## CombatHudViewModel - Lógica y estado del HUD de combate
##
## Responsabilidades:
##   - Leer el LoadoutState del jugador al iniciar el combate
##   - Exponer los slots como ActionSlotData con estado en tiempo real
##   - Exponer recursos vitales del jugador
##
## IA-0b: el HUD ya NO lleva su propio contador de cooldowns ni lee la estamina de
## CharacterState (que nadie actualiza). Fuente única de verdad:
##   - cooldowns   → Skills.get_cooldown_remaining() (en rondas durante el combate)
##   - disponible  → Skills.can_use() (cooldown + coste, el mismo criterio que usa
##                   PlayerCombatController)
##   - vida/estamina → ResourceSystem (Resources)
##
## Solo lectura — no modifica LoadoutState ni ningún sistema.
##
## Razones de changed():
##   "opened"    → renderizar todo
##   "slots"     → actualizar estado de slots (cooldowns, disponibilidad)
##   "resources" → actualizar barras de vida/stamina

# ============================================
# SEÑAL
# ============================================

signal changed(reason: String)


# ============================================
# CONSTANTES — keybindings por slot
# ============================================

const SLOT_KEYBIND_LABEL: Dictionary = {
	"attack_1":    "1",
	"attack_2":    "2",
	"attack_3":    "3",
	"attack_4":    "4",
	"dodge":       "Q",
	"defense":     "E",
	"escape":      "R",
	"consumable_1": "F",
	"consumable_2": "G",
}


# ============================================
# DATA CLASS
# ============================================

class ActionSlotData:
	var slot_id: String = ""
	var display_name: String = ""
	var stamina_cost: int = 0
	var cooldown_remaining: int = 0   ## rondas restantes, 0 = disponible
	var is_available: bool = true     ## false si cooldown > 0 o stamina insuficiente
	var keybind_label: String = ""
	var is_empty: bool = true
	var slot_type: String = ""        ## "skill" o "consumable"
	# Spike 25c
	var icon: Texture2D = null
	var has_glyph: bool = true        ## false = el icono es arte propio del objeto (no se tiñe)
	var quantity: int = 0             ## solo consumibles
	var is_player_turn: bool = false
	var reason_key: String = ""       ## por qué está apagado ("" = se puede usar)
	var reason_args: Array = []
	var needs_weapon_key: String = "" ## Spike 28d: nombre del arma que falta ("" = sirve)
	var short_key: String = ""        ## motivo abreviado que se pinta en el botón

	## Lo que decide si el botón se puede pulsar: disponible y en el turno del jugador.
	func is_usable_now() -> bool:
		return is_available and not is_empty and is_player_turn


# ============================================
# DATOS PÚBLICOS
# ============================================

var action_slots: Array[ActionSlotData] = []

var health_current: int = 0
var health_max: int = 0
var stamina_current: int = 0
var stamina_max: int = 0


# ============================================
# ESTADO INTERNO
# ============================================

const PLAYER_ID: String = "player"

## Tag de las acciones que no son habilidades aprendidas (Defender, Huir).
const BASIC_ACTION_TAG: String = "basic_action"

## false cuando ya se ha usado el consumible del turno.
var _items_usable: bool = true

## Spike 25c — para apagar los botones fuera del turno y explicar por qué.
var _is_player_turn: bool = false


# ============================================
# CICLO DE VIDA
# ============================================

func _ready() -> void:
	EventBus.combat_started.connect(_on_combat_started)
	EventBus.resource_changed.connect(_on_resource_changed)
	EventBus.combat_item_availability_changed.connect(_on_item_availability_changed)
	Skills.cooldown_started.connect(_on_cooldown_started)
	Skills.combat_cooldowns_ticked.connect(_on_cooldowns_ticked)
	EventBus.player_turn_started.connect(_on_player_turn_started)
	EventBus.enemy_turn_started.connect(_on_other_turn_started)
	EventBus.companion_turn_started.connect(_on_other_turn_started)


func _exit_tree() -> void:
	if EventBus.combat_started.is_connected(_on_combat_started):
		EventBus.combat_started.disconnect(_on_combat_started)
	if EventBus.resource_changed.is_connected(_on_resource_changed):
		EventBus.resource_changed.disconnect(_on_resource_changed)
	if EventBus.combat_item_availability_changed.is_connected(_on_item_availability_changed):
		EventBus.combat_item_availability_changed.disconnect(_on_item_availability_changed)
	if Skills.cooldown_started.is_connected(_on_cooldown_started):
		Skills.cooldown_started.disconnect(_on_cooldown_started)
	if Skills.combat_cooldowns_ticked.is_connected(_on_cooldowns_ticked):
		Skills.combat_cooldowns_ticked.disconnect(_on_cooldowns_ticked)
	if EventBus.player_turn_started.is_connected(_on_player_turn_started):
		EventBus.player_turn_started.disconnect(_on_player_turn_started)
	if EventBus.enemy_turn_started.is_connected(_on_other_turn_started):
		EventBus.enemy_turn_started.disconnect(_on_other_turn_started)
	if EventBus.companion_turn_started.is_connected(_on_other_turn_started):
		EventBus.companion_turn_started.disconnect(_on_other_turn_started)


# ============================================
# CALLBACKS
# ============================================

## combat_started: (participants: Array)
## SkillSystem ya puso los cooldowns a 0 (se conectó antes que este nodo).
func _on_combat_started(_participants: Array) -> void:
	_items_usable = true
	_is_player_turn = false
	_refresh_resources()  # antes que los slots: el motivo «falta aguante» lo usa
	_refresh_slots()
	changed.emit("opened")


func _on_player_turn_started() -> void:
	_is_player_turn = true
	_refresh_slots()
	changed.emit("slots")


func _on_other_turn_started(_entity_id: String) -> void:
	_is_player_turn = false
	_refresh_slots()
	changed.emit("slots")


## EventBus.combat_item_availability_changed: (can_use)
func _on_item_availability_changed(can_use: bool) -> void:
	_items_usable = can_use
	_refresh_slots()
	changed.emit("slots")


## Skills.cooldown_started: (entity_id, skill_id, duration)
## Se emite tras iniciar el cooldown, así que el slot ya refleja el valor real.
func _on_cooldown_started(entity_id: String, _skill_id: String, _duration: float) -> void:
	if entity_id != PLAYER_ID:
		return
	_refresh_slots()
	changed.emit("slots")


## Skills.combat_cooldowns_ticked: SkillSystem acaba de descontar una ronda.
## Se escucha esta señal y no round_started para no depender del orden de conexión.
func _on_cooldowns_ticked() -> void:
	_refresh_slots()
	changed.emit("slots")


## EventBus.resource_changed: (entity_id, resource_id, current, max)
## ResourceSystem reenvía aquí cada cambio. Gastar o recuperar estamina cambia la
## disponibilidad de los slots, no solo la barra.
func _on_resource_changed(entity_id: String, resource_id: String, _current: float, _max: float) -> void:
	if entity_id != PLAYER_ID:
		return
	_refresh_resources()
	changed.emit("resources")
	if resource_id == "stamina":
		_refresh_slots()
		changed.emit("slots")


# ============================================
# REFRESCO INTERNO
# ============================================

func _refresh_slots() -> void:
	action_slots.clear()

	var state: CharacterState = Characters.get_character_state(PLAYER_ID)
	if state == null:
		return

	var loadout: LoadoutState = state.loadout

	# Slots de skill
	for slot_id in LoadoutState.SKILL_SLOTS:
		var data := ActionSlotData.new()
		data.slot_id      = slot_id
		data.slot_type    = "skill"
		data.keybind_label = SLOT_KEYBIND_LABEL.get(slot_id, "")

		data.is_player_turn = _is_player_turn

		var skill_id: String = loadout.get_skill(slot_id)
		if skill_id == "":
			data.is_empty    = true
			data.is_available = false
			_explain(data)
			action_slots.append(data)
			continue

		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if def == null:
			data.is_empty    = true
			data.is_available = false
			_explain(data)
			action_slots.append(data)
			continue

		data.is_empty    = false
		data.display_name = tr(def.name_key)
		data.stamina_cost = int(def.get_cost("stamina"))
		data.icon = CombatIcons.for_skill(skill_id)

		if BASIC_ACTION_TAG in def.tags:
			data.is_available = true
			_explain(data)
			action_slots.append(data)
			continue

		# Skill en el loadout pero sin instancia para el jugador (p. ej. no
		# registrada): se muestra no disponible, sin avisos en cada refresco.
		if not Skills.has_skill(PLAYER_ID, skill_id):
			data.is_available = false
			_explain(data)
			action_slots.append(data)
			continue

		# En combate el valor está en rondas (entero guardado en float).
		data.cooldown_remaining = ceili(Skills.get_cooldown_remaining(PLAYER_ID, skill_id))
		# Mismo criterio que PlayerCombatController: cooldown y coste, vía Skills.
		# Spike 28d — además, una técnica exige un arma de su habilidad.
		data.needs_weapon_key = ""
		if Combat.get_weapon_block_reason(PLAYER_ID, skill_id) != "":
			var weapon_def: SkillDefinition = Skills.get_skill_definition(def.weapon_skill_id)
			data.needs_weapon_key = weapon_def.name_key if weapon_def else ""
		data.is_available = data.needs_weapon_key == "" and Skills.can_use(PLAYER_ID, skill_id)

		_explain(data)
		action_slots.append(data)

	# Slots de consumible
	for slot_id in LoadoutState.CONSUMABLE_SLOTS:
		var data := ActionSlotData.new()
		data.slot_id       = slot_id
		data.slot_type     = "consumable"
		data.keybind_label  = SLOT_KEYBIND_LABEL.get(slot_id, "")
		data.cooldown_remaining = 0
		data.is_player_turn = _is_player_turn

		var item_id: String = loadout.get_consumable(slot_id)
		if item_id == "":
			data.is_empty    = true
			data.is_available = false
			_explain(data)
			action_slots.append(data)
			continue

		var def: ItemDefinition = Items.get_item(item_id)
		if def == null:
			data.is_empty    = true
			data.is_available = false
			_explain(data)
			action_slots.append(data)
			continue

		var qty: int = Inventory.get_item_quantity(PLAYER_ID, item_id)
		data.is_empty     = false
		data.display_name  = tr(def.name_key)
		data.is_available  = qty > 0 and _items_usable
		data.quantity      = qty
		data.icon          = def.icon if def.icon != null else CombatIcons.default_item()
		data.has_glyph     = def.icon == null

		_explain(data)
		action_slots.append(data)


## Spike 25c — motivo visible de un botón apagado. Solo describe; las reglas las aplica
## PlayerCombatController.
func _explain(data: ActionSlotData) -> void:
	if data.is_empty:
		data.reason_key = "COMBAT_REASON_EMPTY"
	elif data.slot_type == "consumable" and data.quantity == 0:
		data.reason_key = "COMBAT_REASON_NO_UNITS"
		data.short_key = "COMBAT_SHORT_NO_UNITS"
	elif data.needs_weapon_key != "":
		data.reason_key = "COMBAT_REASON_WEAPON"
		data.reason_args = [tr(data.needs_weapon_key)]
		data.short_key = "COMBAT_SHORT_WEAPON"
	elif data.cooldown_remaining > 0:
		data.reason_key = "COMBAT_REASON_COOLDOWN"
		data.reason_args = [data.cooldown_remaining]
	elif not data.is_player_turn:
		data.reason_key = "COMBAT_REASON_NOT_YOUR_TURN"
	elif data.is_available:
		return
	elif data.slot_type == "consumable":
		data.reason_key = "COMBAT_REASON_ITEM_USED"
		data.short_key = "COMBAT_SHORT_USED"
	elif data.stamina_cost > stamina_current:
		data.reason_key = "COMBAT_REASON_STAMINA"
		data.reason_args = [data.stamina_cost]
		data.short_key = "COMBAT_SHORT_STAMINA"
	else:
		data.reason_key = "COMBAT_REASON_UNAVAILABLE"


## Vida y estamina salen de ResourceSystem: el máximo mostrado es el tope real
## (max_effective) con el que se recorta el valor actual.
func _refresh_resources() -> void:
	if not Resources.has_entity(PLAYER_ID):
		return

	var health: ResourceState = Resources.get_resource_state(PLAYER_ID, "health")
	if health:
		health_current = int(health.current)
		health_max     = int(health.max_effective)

	var stamina: ResourceState = Resources.get_resource_state(PLAYER_ID, "stamina")
	if stamina:
		stamina_current = int(stamina.current)
		stamina_max     = int(stamina.max_effective)


# ============================================
# UTILIDADES
# ============================================
# (IA-0b: _find_slot_for_skill() y el contador _cooldowns se eliminaron; ya no
#  hay nada que mapear de skill a slot porque los cooldowns viven en Skills.)
