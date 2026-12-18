class_name CombatOrderViewModel
extends Node

## CombatOrderViewModel — Estado del selector de orden (IA-3b)
##
## Hijo de CombatArenaViewModel. No calcula reglas: la orden y el bloqueo los informa la escena
## de combate (grupo CombatOrders.HOST_GROUP) y el «sin efecto» llega en ai_decision_made.
## Pedir un cambio emite mira_order_requested; el estado solo cambia con mira_order_changed.
## Entrega claves de texto; la View traduce.
##
## Razones de changed():
##   "order" → repintar el selector (o quitarlo si has_selector() es false)

signal changed(reason: String)

## Motivos de order_reason que se avisan al jugador (`free` y `no_order` no avisan).
const NOTICE_REASONS: Array[String] = [
	CombatOrders.REASON_NO_ATTACKER,
	CombatOrders.REASON_ATTACKER_INVALID,
	CombatOrders.REASON_NO_TARGETS,
	CombatOrders.REASON_NO_CANDIDATES,
]

## "" = no hay selector.
var companion_id: String = ""
var order_id: StringName = &""
## CombatOrders.LOCK_* ("" = se puede cambiar).
var lock: StringName = CombatOrders.LOCK_NOT_YOUR_TURN

var _no_effect_reason: String = ""
var _host: Node = null


func _ready() -> void:
	EventBus.combat_started.connect(_on_combat_started)
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
	EventBus.player_incapacitated.connect(_refresh_lock)
	EventBus.companion_incapacitated.connect(_on_companion_state_changed)
	EventBus.companion_revived.connect(_on_companion_state_changed)
	EventBus.combatant_stood_up.connect(_on_combatant_stood_up)   # M-2R: el protagonista también se levanta
	EventBus.mira_order_changed.connect(_on_mira_order_changed)
	EventBus.ai_decision_made.connect(_on_ai_decision_made)


# ============================================
# LECTURA (para la View)
# ============================================

func has_selector() -> bool:
	return not companion_id.is_empty()


func can_change() -> bool:
	return has_selector() and lock == CombatOrders.LOCK_NONE


func order_ids() -> Array[StringName]:
	return CombatOrders.ORDER_IDS


func order_name_key(id: StringName) -> String:
	return CombatOrders.name_key(id)


func order_description_key(id: StringName) -> String:
	return CombatOrders.description_key(id)


## Texto del bloqueo actual, o "" si se puede cambiar.
func lock_key() -> String:
	match lock:
		CombatOrders.LOCK_NOT_YOUR_TURN:
			return "COMBAT_ORDER_LOCKED"
		CombatOrders.LOCK_PLAYER_DOWN:
			return "COMBAT_ORDER_KEPT"
		CombatOrders.LOCK_COMPANION_DOWN:
			return "COMBAT_ORDER_COMPANION_DOWN"
	return ""


## Aviso de orden sin efecto en la última decisión, o "".
func notice_key() -> String:
	if _no_effect_reason.is_empty():
		return ""
	return "COMBAT_ORDER_NO_EFFECT_%s" % _no_effect_reason.to_upper()


# ============================================
# PETICIONES (desde la View)
# ============================================

func request_order(new_order_id: StringName) -> void:
	if not can_change():
		return
	EventBus.mira_order_requested.emit(companion_id, new_order_id)


## Pide la orden siguiente de la lista (atajo).
func request_cycle() -> void:
	if not can_change():
		return
	var ids: Array[StringName] = order_ids()
	request_order(ids[(ids.find(order_id) + 1) % ids.size()])


# ============================================
# CALLBACKS
# ============================================

## La orden inicial no emite señal: se consulta. La escena ya está lista, porque
## SceneOrchestrator la añade antes que el HUD y combat_started sale después de ambos.
func _on_combat_started(_participants: Array) -> void:
	_clear()
	_host = _find_host()
	if _host != null:
		companion_id = String(_host.call("get_order_companion_id"))
	if has_selector():
		order_id = StringName(_host.call("get_active_order", companion_id))
		lock = StringName(_host.call("get_order_lock", companion_id))
	changed.emit("order")


func _on_combat_ended(_result: String) -> void:
	_clear()
	changed.emit("order")


## El argumento no se usa: GameLoop emite a veces una fase que no es la real.
func _on_turn_phase_changed(_new_phase: int) -> void:
	_refresh_lock()


func _on_combatant_stood_up(_entity_id: String, _cell: Vector2i, _hp: float) -> void:
	_refresh_lock()


func _on_companion_state_changed(_companion_id: String) -> void:
	_refresh_lock()


func _on_mira_order_changed(changed_companion_id: String, new_order_id: StringName) -> void:
	if not has_selector() or changed_companion_id != companion_id:
		return
	order_id = new_order_id
	_no_effect_reason = ""
	changed.emit("order")


## Manda la última decisión (un reintento sustituye el aviso). La de kind "skip" no trae
## order_applicable y se ignora.
func _on_ai_decision_made(decision: Dictionary) -> void:
	if not has_selector() or String(decision.get("actor_id", "")) != companion_id:
		return
	if not decision.has("order_applicable"):
		return
	var reason: String = ""
	if not bool(decision["order_applicable"]):
		reason = String(decision.get("order_reason", ""))
	if not NOTICE_REASONS.has(reason):
		reason = ""
	if reason == _no_effect_reason:
		return
	_no_effect_reason = reason
	changed.emit("order")


# ============================================
# INTERNO
# ============================================

func _refresh_lock() -> void:
	if not has_selector() or not is_instance_valid(_host):
		return
	var current: StringName = StringName(_host.call("get_order_lock", companion_id))
	if current == lock:
		return
	lock = current
	changed.emit("order")


## La escena de un combate anterior puede seguir en el árbol hasta el final del frame.
func _find_host() -> Node:
	for node in get_tree().get_nodes_in_group(CombatOrders.HOST_GROUP):
		if not node.is_queued_for_deletion():
			return node
	return null


func _clear() -> void:
	_host = null
	companion_id = ""
	order_id = &""
	lock = CombatOrders.LOCK_NOT_YOUR_TURN
	_no_effect_reason = ""
