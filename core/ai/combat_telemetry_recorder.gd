class_name CombatTelemetryRecorder
extends RefCounted

## CombatTelemetryRecorder — Traduce señales de combate a eventos del log (IA-1c).
##
## CombatTelemetry sigue siendo solo escritor; aquí viven los contratos de `decision` y
## `action_result`. Solo OBSERVA: no consume ningún RNG, no usa `await`, no lanza y todo
## funciona igual con la telemetría desactivada (la escena no lo crea).
##
## Fuentes (todas por EventBus):
##   ai_decision_made          → `decision` (lo emite EnemyAI/CompanionAI justo antes de pedir)
##   combat_action_started     → anota la petición y los PV/estamina ANTES (Combat la emite
##                               al empezar a ejecutar, con orden garantizado)
##   combat_action_failed      → `action_result` STALE / ERROR (+ `error` si es ERROR)
##   combat_action_completed   → `action_result` OK, o SKIPPED si la acción se saltó
##   enemy_morale_changed      → `morale_change` (IA-4a, solo transiciones)
##   enemy_fled                → `flee` con causa `morale` (un enemigo solo huye por moral)
##   escape_succeeded          → `flee` con causa `player`
##   combatant_moved           → (M-2A) campo `moves` del primer `action_result` posterior del
##                               actor; el movimiento del protagonista no se registra
##
## `combat_action_requested` NO sirve: GameLoop ejecuta la acción de forma síncrona dentro de esa
## señal, antes de que llegue este oyente. `combat_action_executed` tampoco hace falta: lleva
## el mismo `result` que `completed` y sale después de él.

const ERROR_REASONS: Array[String] = ["SKILL_NOT_FOUND", "NO_DEFINITION", "INTERNAL"]

var _telemetry: CombatTelemetry = null
var _connected: bool = false
## request_id -> {actor, skill_id, target, decision_seq, attempt, reserve, source, before, failed}
var _requests: Dictionary = {}
## M-2A — actor_id -> movimientos aún sin escribir: [{actor_id, from, to, cost}]
var _moves: Dictionary = {}


func setup(telemetry: CombatTelemetry) -> void:
	_telemetry = telemetry
	if _connected:
		return
	EventBus.ai_decision_made.connect(_on_decision)
	EventBus.combat_action_started.connect(_on_started)
	EventBus.combat_action_failed.connect(_on_failed)
	EventBus.combat_action_completed.connect(_on_completed)
	EventBus.enemy_morale_changed.connect(_on_morale_changed)
	EventBus.enemy_fled.connect(_on_enemy_fled)
	EventBus.escape_succeeded.connect(_on_player_escaped)
	EventBus.combatant_moved.connect(_on_combatant_moved)
	_connected = true


## Desconecta. Idempotente.
func detach() -> void:
	if not _connected:
		return
	if EventBus.ai_decision_made.is_connected(_on_decision):
		EventBus.ai_decision_made.disconnect(_on_decision)
	if EventBus.combat_action_started.is_connected(_on_started):
		EventBus.combat_action_started.disconnect(_on_started)
	if EventBus.combat_action_failed.is_connected(_on_failed):
		EventBus.combat_action_failed.disconnect(_on_failed)
	if EventBus.combat_action_completed.is_connected(_on_completed):
		EventBus.combat_action_completed.disconnect(_on_completed)
	if EventBus.enemy_morale_changed.is_connected(_on_morale_changed):
		EventBus.enemy_morale_changed.disconnect(_on_morale_changed)
	if EventBus.enemy_fled.is_connected(_on_enemy_fled):
		EventBus.enemy_fled.disconnect(_on_enemy_fled)
	if EventBus.escape_succeeded.is_connected(_on_player_escaped):
		EventBus.escape_succeeded.disconnect(_on_player_escaped)
	if EventBus.combatant_moved.is_connected(_on_combatant_moved):
		EventBus.combatant_moved.disconnect(_on_combatant_moved)
	_connected = false


## Cierre diferido (llamada estática con `call_deferred`): corre cuando ya han salido el
## `completed` y el `executed` de la acción que terminó el combate. Los argumentos mantienen
## vivos al registrador y al logger hasta aquí.
static func finish(recorder: CombatTelemetryRecorder, telemetry: CombatTelemetry, end_payload: Dictionary) -> void:
	if recorder != null:
		recorder.detach()
	if telemetry != null:
		telemetry.end(end_payload)
		print("[CombatTelemetryRecorder] IA-1c telemetría cerrada: %s" % telemetry.current_path().get_file())


# ---------------------------------------------------------------- señales

func _on_decision(decision: Dictionary) -> void:
	if _telemetry == null:
		return
	_telemetry.log_event("decision", decision)


func _on_started(action_data: Dictionary) -> void:
	var request_id: int = int(action_data.get("request_id", -1))
	var actor: String = String(action_data.get("actor", ""))
	var target: String = String(action_data.get("target", ""))
	var decision_seq: Variant = action_data.get("decision_seq", null)
	_requests[request_id] = {
		"actor": actor,
		"skill_id": String(action_data.get("skill_id", "")),
		"target": target,
		"decision_seq": decision_seq,
		"attempt": action_data.get("attempt", null),
		"reserve": bool(action_data.get("reserve", false)),
		"source": String(action_data.get("source", "player" if actor == "player" else "ai")),
		"before": _resources_of(actor, target),
		"failed": false,
	}


func _on_failed(actor_id: String, reason: String, request_id: int) -> void:
	if _telemetry == null:
		return
	var request: Dictionary = _requests.get(request_id, {})
	var is_error: bool = reason in ERROR_REASONS
	var payload: Dictionary = _base_payload(request_id, request, actor_id)
	payload["status"] = "ERROR" if is_error else "STALE"
	payload["reason_code"] = reason
	_telemetry.log_event("action_result", payload)
	if is_error:
		_telemetry.log_error("action_error", {"request_id": request_id, "actor_id": actor_id, "reason_code": reason})
	if _requests.has(request_id):
		_requests[request_id]["failed"] = true


func _on_completed(result: Dictionary) -> void:
	if _telemetry == null:
		return
	var request_id: int = int(result.get("request_id", -1))
	var request: Dictionary = _requests.get(request_id, {})
	var actor: String = String(result.get("actor", request.get("actor", "")))

	if bool(result.get("skipped", false)):
		var skipped: Dictionary = _base_payload(request_id, request, actor)
		skipped["status"] = "SKIPPED"
		skipped["reason_code"] = result.get("reason", null)
		if skipped["decision_seq"] == null:   # skipped sin petición previa: lo trae el propio cierre
			skipped["decision_seq"] = result.get("decision_seq", null)
		_telemetry.log_event("action_result", skipped)
		return

	# Un cierre de una petición que ya falló (p. ej. DISARMED del jugador) no es otro resultado.
	if bool(request.get("failed", false)):
		return

	var payload: Dictionary = _base_payload(request_id, request, actor)
	payload["status"] = "OK"
	payload["reason_code"] = null
	payload["success"] = result.get("success", null)
	payload["damage"] = result.get("damage", null)
	payload["critical"] = result.get("critical", null)
	payload["special"] = result.get("special", null)
	payload["fumble"] = result.get("fumble", null)
	payload["staggered"] = result.get("staggered", null)
	payload["disarmed"] = result.get("disarmed", null)
	payload["restored"] = result.get("restored", null)
	payload["fled"] = result.get("fled", null)
	payload["roll"] = _roll_of(result.get("roll_result", null))
	var buff_types: Array = []
	for buff in result.get("buffs_applied", []):
		buff_types.append(String((buff as Dictionary).get("buff_type", "")))
	payload["buffs_applied"] = buff_types
	payload["after"] = _resources_of(actor, String(request.get("target", "")))
	_telemetry.log_event("action_result", payload)


func _on_combatant_moved(entity_id: String, from: Vector2i, to: Vector2i, _path: Array[Vector2i], cost: int, _remaining: int) -> void:
	if _telemetry == null or entity_id == Combat.PLAYER_ID:
		return
	if not _moves.has(entity_id):
		_moves[entity_id] = []
	(_moves[entity_id] as Array).append({
		"actor_id": entity_id, "from": [from.x, from.y], "to": [to.x, to.y], "cost": cost,
	})


func _on_morale_changed(enemy_id: String, _state: StringName, details: Dictionary) -> void:
	if _telemetry == null:
		return
	var payload: Dictionary = details.duplicate(true)
	payload["enemy_id"] = enemy_id
	_telemetry.log_event("morale_change", payload)


func _on_enemy_fled(enemy_id: String) -> void:
	_log_flee(enemy_id, "morale")


func _on_player_escaped(entity_id: String) -> void:
	_log_flee(entity_id, "player")


func _log_flee(actor_id: String, cause: String) -> void:
	if _telemetry != null:
		_telemetry.log_event("flee", {"actor_id": actor_id, "cause": cause})


# ---------------------------------------------------------------- ayudas

func _base_payload(request_id: int, request: Dictionary, actor: String) -> Dictionary:
	var target: String = String(request.get("target", ""))
	var skill_id: String = String(request.get("skill_id", ""))
	var target_ids: Array = []
	if not target.is_empty():
		target_ids.append(target)
	var skill_tags: Array = []
	var cost: Dictionary = {}
	if not skill_id.is_empty():
		var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
		if definition != null:
			skill_tags = definition.tags.duplicate()
			cost = definition.costs.duplicate()
	var action_id: Variant = null   # Variant, no ternario tipado (INCOMPATIBLE_TERNARY)
	if not skill_id.is_empty():
		action_id = skill_id
	var payload: Dictionary = {
		"request_id": request_id,
		"decision_seq": request.get("decision_seq", null),
		"attempt": request.get("attempt", null),
		"reserve": request.get("reserve", null),
		"source": request.get("source", null),
		"actor_id": actor,
		"target_ids": target_ids,
		"action_id": action_id,
		"skill_tags": skill_tags,
		"cost": cost,
		"before": request.get("before", null),
	}
	if _moves.has(actor):   # M-2A: la clave solo existe si el actor se ha movido
		payload["moves"] = _moves[actor]
		_moves.erase(actor)
	return payload


## PV del objetivo y estamina del actor (solo API pública de Resources; null si no existen).
func _resources_of(actor: String, target: String) -> Dictionary:
	var result: Dictionary = {}
	if not target.is_empty():
		result["target_health"] = _amount(target, "health")
	result["actor_stamina"] = _amount(actor, "stamina")
	return result


func _amount(entity_id: String, resource_id: String) -> Variant:
	if entity_id.is_empty() or not Resources.has_entity(entity_id) or not Resources.has_resource(entity_id, resource_id):
		return null
	return Resources.get_resource_amount(entity_id, resource_id)


func _roll_of(roll_result: Variant) -> Variant:
	if not (roll_result is Dictionary):
		return null
	var roll: Dictionary = roll_result
	return {
		"roll": roll.get("roll", null),
		"skill_value": roll.get("skill_value", null),
		"grade": roll.get("result_name", null),
	}
