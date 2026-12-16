extends Node

## PlayerCombatController - Gestiona input del jugador en combate
## Debe ser hijo de un nodo Player en la escena
##
## Responsabilidades POST-REFACTOR:
## - Capturar input de los slots del loadout (teclas 1-3, Q, E, R, F, G)
## - M-1B: pedir el movimiento del protagonista (request_move) y bloquear la entrada mientras se
##   anima (temporizador propio: se libera solo y no depende de que la vista avise)
## - Ser la entrada única de las acciones del protagonista (teclas, botones y jugador de pruebas)
## - Aplicar la regla de consumibles: uno por turno, solo en su turno y en pie
## - Gestionar targeting de enemigos (Tab para cambiar)
## - Validar acciones según fase actual
## - Emitir eventos de acción del jugador
## - Habilitar/deshabilitar UI según fase
##
## NO hace:
## - Ejecutar acciones (eso es CombatSystem)
## - Validar costes (eso es SkillSystem)
## - Calcular daño (eso es CombatSystem)
## - Controlar turnos (eso es GameLoopSystem)
##
## Arquitectura:
## - Event-driven: emite combat_action_requested
## - Reactivo: escucha turn_phase_changed para habilitar/deshabilitar UI
##
## InputMap esperado (Project Settings → Input Map). Qué hace cada tecla lo dice el loadout.
##   combat_attack_1..4  → 1, 2, 3, 4
##   combat_dodge        → Q
##   combat_defense      → E
##   combat_scape        → R
##   combat_consumable_1 → F
##   combat_consumable_2 → G
##   cycle_target        → Tab
##   (M-1B, las lee la arena: combat_move_mode → M, combat_move_left/right/up/down → A/D/W/S y
##    flechas, combat_move_confirm → Intro/Espacio; cancelar es ui_cancel)

# ============================================
# CONFIGURACIÓN
# ============================================

## ID de la entidad del jugador (debe coincidir con registro en sistemas)
@export var player_id: String = "player"

## Acción del InputMap → slot del loadout.
const SLOT_ACTIONS: Dictionary = {
	"combat_attack_1":     "attack_1",
	"combat_attack_2":     "attack_2",
	"combat_attack_3":     "attack_3",
	"combat_attack_4":     "attack_4",
	"combat_dodge":        "dodge",
	"combat_defense":      "defense",
	"combat_scape":        "escape",
	"combat_consumable_1": "consumable_1",
	"combat_consumable_2": "consumable_2",
}

## Skills que son acciones especiales: no necesitan target y tienen flujo propio
const SPECIAL_ACTIONS: Array[String] = ["skill.combat.defend", "skill.combat.flee"]

# ============================================
# ESTADO INTERNO - TARGETING
# ============================================

## Target actual seleccionado
var current_target: String = ""

## Índice del target en la lista de enemigos disponibles
var current_target_index: int = 0

## Lista de enemigos disponibles para targetear
var available_targets: Array[String] = []

## Flag: ¿está el input habilitado?
var input_enabled: bool = false

## ¿Ya se ha usado un consumible en este turno?
var _item_used_this_turn: bool = false

## M-1B — true mientras dura la animación de un movimiento. Durante ese tiempo request_move,
## request_skill, request_item, request_slot, request_target y las teclas se ignoran sin avisos.
## El núcleo ya está en su estado final desde que se pidió el movimiento: esto solo evita que la
## vista tenga que pintar dos cosas a la vez.
var _move_locked: bool = false
## Cada bloqueo lleva un número: un temporizador antiguo no libera uno más reciente.
var _lock_serial: int = 0

# ============================================
# REFERENCIAS
# ============================================

@onready var game_loop: GameLoopSystem = get_node_or_null("/root/GameLoop")

# ============================================
# INICIALIZACIÓN
# ============================================

func _ready():
	add_to_group("player_combat_controller")
	if not game_loop:
		push_error("[PlayerCombatController] GameLoopSystem not found at /root/GameLoop!")
		return

	if EventBus:
		EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
		EventBus.combat_started.connect(_on_combat_started)
		EventBus.combat_ended.connect(_on_combat_ended)
		EventBus.character_died.connect(_on_character_died)
		EventBus.enemy_fled.connect(_on_enemy_fled)
	else:
		push_error("[PlayerCombatController] EventBus autoload not found!")

	# Verificar que las actions del InputMap existen
	for action_name in SLOT_ACTIONS.keys():
		if not InputMap.has_action(action_name):
			push_warning("[PlayerCombatController] InputMap action not found: '%s'" % action_name)

	if not InputMap.has_action("cycle_target"):
		push_warning("[PlayerCombatController] InputMap action not found: 'cycle_target'")
		
	print("[PlayerCombatController] Initialized")


# ============================================
# INPUT HANDLING
# ============================================

## _unhandled_input en lugar de _input para no competir con combat_test_scene._input
## y respetar el comportamiento de Godot 4.7 con escenas aditivas.
func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return

	if not game_loop or not game_loop.is_in_combat():
		return

	if game_loop.get_current_phase() != GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		return

	if _move_locked:
		return

	# Cambiar target con Tab
	if event.is_action_pressed("cycle_target"):
		_cycle_target()
		get_viewport().set_input_as_handled()
		return

	# Usar el contenido de un slot del loadout
	for action_name in SLOT_ACTIONS.keys():
		if InputMap.has_action(action_name) and event.is_action_pressed(action_name):
			request_slot(SLOT_ACTIONS[action_name])
			get_viewport().set_input_as_handled()
			return


# ============================================
# SISTEMA DE TARGETING
# ============================================

## Cambia al siguiente enemigo en la lista
func _cycle_target() -> void:
	if available_targets.is_empty():
		push_warning("[PlayerCombatController] No targets available")
		return

	current_target_index = (current_target_index + 1) % available_targets.size()
	current_target = available_targets[current_target_index]

	print("[PlayerCombatController] Target cycled to [%d]: %s" % [current_target_index, current_target])
	EventBus.emit_signal("target_changed", current_target)


## Actualiza la lista de targets disponibles
func _update_available_targets() -> void:
	if not game_loop:
		return

	available_targets = []
	for enemy_id in game_loop.get_active_enemies():
		if not Combat.is_fled(enemy_id):
			available_targets.append(enemy_id)

	if not current_target in available_targets:
		if not available_targets.is_empty():
			current_target_index = 0
			current_target = available_targets[0]
			EventBus.emit_signal("target_changed", current_target)
		else:
			current_target = ""
			current_target_index = 0


## Retorna el target actual
func get_current_target() -> String:
	return current_target


# ============================================
# SOLICITUD DE ACCIONES
# ============================================

func _request_skill_use(skill_id: String) -> void:
	if game_loop.get_current_phase() != GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		print("[PlayerCombatController] Cannot use skill: wrong phase")
		return

	if skill_id in SPECIAL_ACTIONS:
		_request_special_action(skill_id)
		return

	if not Skills.has_skill(player_id, skill_id) or not Skills.can_use(player_id, skill_id):
		print("[PlayerCombatController] Cannot use skill: %s no está disponible (no registrada, en cooldown o sin recursos)" % skill_id)
		return

	if Combat.get_weapon_block_reason(player_id, skill_id) != "":
		print("[PlayerCombatController] Cannot use skill: %s necesita otra arma" % skill_id)
		return

	var skill_def = Skills.get_skill_definition(skill_id)
	var needs_target: bool = true
	if skill_def and skill_def.target_type in ["AREA", "MULTI_ENEMY"]:
		needs_target = false

	if needs_target and current_target.is_empty():
		print("[PlayerCombatController] Cannot use skill: no target selected")
		return

	print("[PlayerCombatController] Requesting skill: %s on %s" % [skill_id, current_target])

	var action_data: Dictionary = {
		"actor":   player_id,
		"skill_id": skill_id,
		"target":  current_target
	}

	action_data["request_id"] = Combat.next_request_id()
	# El flujo es síncrono: si la acción falla, GameLoop vuelve a PLAYER_ACTION_SELECT y
# reactiva el input DENTRO de esta emisión. Por eso se apaga antes, no después.
	_set_input_enabled(false)
	EventBus.emit_signal("combat_action_requested", action_data)

func _request_special_action(skill_id: String) -> void:
	print("[PlayerCombatController] Requesting special action: %s" % skill_id)
	_set_input_enabled(false)

	match skill_id:
		"skill.combat.defend":
			EventBus.emit_signal("defend_requested", player_id)
		"skill.combat.flee":
			EventBus.emit_signal("flee_requested", player_id)


# ============================================
# CALLBACKS DE EVENTOS
# ============================================

func _on_turn_phase_changed(new_phase) -> void:
	_clear_move_lock()   # cambiar de fase libera el bloqueo del movimiento
	match new_phase:
		GameLoopSystem.TurnPhase.PLAYER_TURN_START:
			_set_input_enabled(false)
			_set_item_used(false)

		GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
			_set_input_enabled(true)
			print("[PlayerCombatController] Input enabled — awaiting player action")

		GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE:
			_set_input_enabled(false)
			print("[PlayerCombatController] Input disabled (resolving action)")

		GameLoopSystem.TurnPhase.ENEMY_TURN_START, \
		GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE:
			_set_input_enabled(false)
			print("[PlayerCombatController] Input disabled (enemy turn)")

		_:
			_set_input_enabled(false)


func _on_combat_started(_participants: Array) -> void:
	print("[PlayerCombatController] Combat started")
	_clear_move_lock()
	_set_item_used(false)
	_update_available_targets()

	if not available_targets.is_empty():
		current_target_index = 0
		current_target = available_targets[0]
		EventBus.emit_signal("target_changed", current_target)
		print("[PlayerCombatController] Auto-targeted: %s" % current_target)


func _on_combat_ended(result: String) -> void:
	print("[PlayerCombatController] Combat ended: %s" % result)
	_clear_move_lock()
	_set_input_enabled(false)
	current_target = ""
	current_target_index = 0
	available_targets.clear()


func _on_enemy_fled(enemy_id: String) -> void:
	if enemy_id in available_targets:
		print("[PlayerCombatController] Target fled: %s" % enemy_id)
		_update_available_targets()


func _on_character_died(character_id: String) -> void:
	if character_id in available_targets:
		print("[PlayerCombatController] Target died: %s" % character_id)
		_update_available_targets()


# ============================================
# GESTIÓN DE INPUT
# ============================================

func _set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled

func is_input_enabled() -> bool:
	return input_enabled


## M-1B — Bloquea la entrada `seconds` segundos (la duración de la animación). 0 o menos: sin bloqueo.
func _lock_moves(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_move_locked = true
	_lock_serial += 1
	get_tree().create_timer(seconds).timeout.connect(_on_move_lock_timeout.bind(_lock_serial))


func _on_move_lock_timeout(serial: int) -> void:
	if serial == _lock_serial:
		_move_locked = false


func _clear_move_lock() -> void:
	_lock_serial += 1   # invalida los temporizadores pendientes
	_move_locked = false


func is_move_locked() -> bool:
	return _move_locked


func _set_item_used(used: bool) -> void:
	_item_used_this_turn = used
	EventBus.combat_item_availability_changed.emit(not used)


# ============================================
# API PÚBLICA (para UI, pruebas y combat_test_scene)
# ============================================

## Entrada única de teclas y botones: usa lo que haya en el slot del loadout.
func request_slot(slot_id: String) -> void:
	if _move_locked:
		return
	if not input_enabled:
		print("[PlayerCombatController] Input disabled, cannot use slot %s" % slot_id)
		return
	var state: CharacterState = Characters.get_character_state(player_id)
	if state == null:
		return
	var is_consumable: bool = slot_id in LoadoutState.CONSUMABLE_SLOTS
	var content_id: String = state.loadout.get_consumable(slot_id) if is_consumable else state.loadout.get_skill(slot_id)
	if content_id.is_empty():
		print("[PlayerCombatController] Slot vacío: %s" % slot_id)
		return
	if is_consumable:
		request_item(content_id)
	else:
		request_skill(content_id)


## ¿Puede usar ahora un consumible? Su turno, en pie y ninguno usado todavía en el turno.
func can_use_item() -> bool:
	return input_enabled and not _move_locked and not _item_used_this_turn \
		and game_loop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT \
		and Resources.get_resource_amount(player_id, "health") > 0.0


## Usa un consumible sin gastar el turno. Devuelve true si se ha consumido.
func request_item(item_id: String) -> bool:
	if _move_locked:
		return false
	if not can_use_item():
		print("[PlayerCombatController] No puede usar %s ahora (uno por turno, en tu turno y en pie)" % item_id)
		return false
	var definition: ItemDefinition = Items.get_item(item_id)
	if definition == null or definition.item_type != "CONSUMABLE":
		return false
	var before: int = Inventory.get_item_quantity(player_id, item_id)
	if before <= 0:
		print("[PlayerCombatController] No quedan unidades de %s" % item_id)
		return false
	Inventory.request_use_item(player_id, item_id)
	if Inventory.get_item_quantity(player_id, item_id) >= before:
		return false
	_set_item_used(true)
	return true


func request_skill(skill_id: String) -> void:
	if _move_locked:
		return
	if not input_enabled:
		print("[PlayerCombatController] Input disabled, cannot use skill")
		return
	_request_skill_use(skill_id)

func request_cycle_target() -> void:
	if not input_enabled or _move_locked:
		return
	_cycle_target()

## Elige un objetivo concreto (clic en su ficha). Devuelve false si no es válido ahora.
func request_target(entity_id: String) -> bool:
	if not input_enabled or _move_locked:
		return false
	_update_available_targets()   # incluye refuerzos llegados desde el último cambio
	var index: int = available_targets.find(entity_id)
	if index < 0:
		return false
	current_target_index = index
	current_target = entity_id
	print("[PlayerCombatController] Target selected: %s" % current_target)
	EventBus.emit_signal("target_changed", current_target)
	return true

## M-1B — ¿Puede pedir un movimiento ahora? Entrada activa, sin animación en curso, en
## PLAYER_ACTION_SELECT y con puntos. (La validación definitiva es de Combat.request_move.)
func can_request_move() -> bool:
	return input_enabled and not _move_locked and game_loop != null and game_loop.is_in_combat() \
		and game_loop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT \
		and Combat.get_movement_left(player_id) > 0


## M-1B — Pide mover al protagonista a `cell` (clic o teclado). Es una acción libre: no cambia de
## fase ni cierra el turno. Devuelve true si Combat lo ha ejecutado; entonces bloquea la entrada
## lo que dure la animación (CombatMovementTiming, escalado por presentation_delay; 0 = sin bloqueo).
func request_move(cell: Vector2i) -> bool:
	if not input_enabled or _move_locked:
		return false
	var result: Dictionary = Combat.request_move(player_id, cell)
	if not bool(result.get("ok", false)):
		return false
	_lock_moves(CombatMovementTiming.scaled_duration(int(result["cost"])))
	return true


func get_available_targets() -> Array[String]:
	return available_targets.duplicate()
