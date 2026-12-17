class_name AIActionRequester
extends RefCounted

## AIActionRequester — Pide una acción de combate en nombre de una IA y gestiona sus fallos
## (IA-1c, spec §6). Lo usan EnemyAI y CompanionAI por composición.
##
## Reglas:
##   - STALE (ON_COOLDOWN, INSUFFICIENT_RESOURCES, INVALID_TARGET, NO_TARGET, DISARMED,
##     OUT_OF_RANGE):
##     la dueña re-decide con `redecider` y se reintenta con un request_id NUEVO y el MISMO
##     decision_seq. Máximo MAX_RETRIES reintentos (3 intentos en total).
##   - ERROR (SKILL_NOT_FOUND, NO_DEFINITION, INTERNAL, o un motivo desconocido) o reintentos
##     agotados: una acción de reserva (candidata SELF con etiqueta `defense`; si no, `recover`);
##     la reserva no se reintenta. Si no hay reserva o también falla: `skipped`.
##   - INVARIANTE: toda acción termina con `combat_action_completed` (también `skipped`) mientras
##     el combate sigue activo. Tras `combat_ended` la IA no emite nada.
##   - Se ignora toda respuesta cuyo request_id no sea el de la petición en curso.
##
## El flujo es síncrono: `failed` llega DENTRO del emit de la propia petición, así que el
## request_id pendiente se guarda ANTES de emitir y un reintento queda anidado (profundidad ≤ 4).

const MAX_RETRIES: int = 2
const ERROR_REASONS: Array[String] = ["SKILL_NOT_FOUND", "NO_DEFINITION", "INTERNAL"]
const STALE_REASONS: Array[String] = ["ON_COOLDOWN", "INSUFFICIENT_RESOURCES", "INVALID_TARGET", "NO_TARGET", "DISARMED", "OUT_OF_RANGE"]

## Quién emite: `func(signal_name: String, payload: Dictionary)`. Sin definir, EventBus.
## (Punto de inyección de las pruebas.)
var emitter: Callable = Callable()
## Re-decisión ante STALE: `func() -> Dictionary` con {"skill_id", "target"} o {} si no hay nada.
var redecider: Callable = Callable()
## Acción de reserva: `func() -> Dictionary` con {"skill_id", "target"} o {}. Por defecto, la de
## Combat (defense, después recover). (Punto de inyección de las pruebas.)
var reserve_provider: Callable = Callable()
## false en pruebas sin combate activo.
var require_combat: bool = true

var actor_id: String = ""

var _active: bool = false
var _pending_id: int = -1
var _decision_seq: int = -1
var _attempt: int = 0
var _reserve: bool = false
var _connected: bool = false


func setup(p_actor_id: String) -> void:
	actor_id = p_actor_id
	if _connected:
		return
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_completed.connect(_on_completed)
	_connected = true


## Desconecta (la dueña lo llama al salir del árbol). Idempotente.
func shutdown() -> void:
	if _connected:
		if EventBus.combat_action_failed.is_connected(_on_failed):
			EventBus.combat_action_failed.disconnect(_on_failed)
		if EventBus.combat_action_completed.is_connected(_on_completed):
			EventBus.combat_action_completed.disconnect(_on_completed)
		_connected = false
	_active = false
	_pending_id = -1


func is_busy() -> bool:
	return _active


func pending_request_id() -> int:
	return _pending_id


func attempt() -> int:
	return _attempt


func decision_seq() -> int:
	return _decision_seq


## Primer intento de una decisión.
func begin(p_decision_seq: int, skill_id: String, target: String) -> void:
	_decision_seq = p_decision_seq
	_attempt = 0
	_reserve = false
	_active = true
	_send(skill_id, target)


## Decisión sin nada que pedir: prueba la reserva (defense, después recover) y, si no hay,
## cierra el turno con `skipped`. Siempre acaba en `combat_action_completed`.
func begin_fallback(p_decision_seq: int, reason: String) -> void:
	_decision_seq = p_decision_seq
	_attempt = 0
	_reserve = false
	_active = true
	_fallback(reason)


## Cierra el turno sin acción (nada que pedir). Siempre acaba en `combat_action_completed`.
## `p_decision_seq` correlaciona el cierre con su decisión en el log.
func skip(reason: String, p_decision_seq: int = -1) -> void:
	if p_decision_seq >= 0:
		_decision_seq = p_decision_seq
	_skip(reason)


# ------------------------------------------------------------------- envío

func _send(skill_id: String, target: String) -> void:
	_attempt += 1
	_pending_id = Combat.next_request_id()   # ANTES de emitir: la respuesta llega dentro del emit
	var data: Dictionary = {
		"actor": actor_id,
		"skill_id": skill_id,
		"target": target,
		"request_id": _pending_id,
		"source": "ai",
		"decision_seq": _decision_seq,
		"attempt": _attempt,
		"reserve": _reserve,
	}
	_emit("combat_action_requested", data)


func _emit(signal_name: String, payload: Dictionary) -> void:
	if emitter.is_valid():
		emitter.call(signal_name, payload)
	else:
		EventBus.emit_signal(signal_name, payload)


func _combat_over() -> bool:
	return require_combat and not GameLoop.is_in_combat()


# --------------------------------------------------------------- respuestas

func _on_failed(failed_actor: String, reason: String, request_id: int) -> void:
	if not _active or request_id != _pending_id or failed_actor != actor_id:
		return
	if _combat_over():
		_active = false
		return

	if _reserve:
		_skip("reserve_failed:%s" % reason)
		return
	if reason in ERROR_REASONS or not (reason in STALE_REASONS):
		_fallback(reason)
		return

	# STALE: reintento con candidatas nuevas (la dueña re-decide), mismo decision_seq.
	if _attempt <= MAX_RETRIES and redecider.is_valid():
		var choice: Dictionary = redecider.call()
		if not choice.is_empty():
			_send(String(choice.get("skill_id", "")), String(choice.get("target", "")))
			return
	_fallback(reason)


func _on_completed(result: Dictionary) -> void:
	if not _active:
		return
	if int(result.get("request_id", -2)) != _pending_id:
		return
	_active = false
	_pending_id = -1


## Reserva (una sola, sin reintento) o skipped.
func _fallback(reason: String) -> void:
	if not _reserve and not _combat_over():
		var choice: Dictionary = _find_reserve()
		if not choice.is_empty():
			_reserve = true
			_send(String(choice.get("skill_id", "")), String(choice.get("target", "")))
			return
	_skip(reason)


func _find_reserve() -> Dictionary:
	if reserve_provider.is_valid():
		return reserve_provider.call()
	var candidates: Array = Combat.get_candidates(actor_id)
	for tag in [CombatTags.TAG_DEFENSE, CombatTags.TAG_RECOVER]:
		for candidate in candidates:
			if (candidate.get("tags", []) as Array).has(tag) and (candidate.get("target_ids", []) as Array).is_empty():
				return {"skill_id": String(candidate.get("action_id", "")), "target": ""}
	return {}


func _skip(reason: String) -> void:
	var request_id: int = _pending_id
	var was_active: bool = _active
	_active = false
	_pending_id = -1
	if _combat_over():
		return
	print("[AIActionRequester] %s: pasa el turno (%s)%s" % [actor_id, reason, "" if was_active else " [sin petición]"])
	var seq: Variant = null   # Variant, no ternario tipado (INCOMPATIBLE_TERNARY)
	if _decision_seq >= 0:
		seq = _decision_seq
	_emit("combat_action_completed", {
		"skipped": true,
		"success": false,
		"actor": actor_id,
		"request_id": request_id,
		"reason": reason,
		"decision_seq": seq,
	})
