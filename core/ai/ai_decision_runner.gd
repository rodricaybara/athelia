class_name AIDecisionRunner
extends RefCounted

## AIDecisionRunner — Decidir y pedir (IA-3a): la parte común de EnemyAI y CompanionAI.
##
## Construye el snapshot, decide con CombatAI (con la orden activa del actor, si la tiene),
## anuncia el evento `decision` y pide la acción por AIActionRequester, que gestiona los fallos
## (STALE → reintento con una decisión nueva, reserva, skipped). Quien lo usa solo escucha su
## señal de turno, espera la presentación y llama a decide_and_act().
##
## Sin contexto (escenas de prueba sin la escena de producción) usa uno propio.

var actor_id: String = ""

var _log_tag: String = "AI"
var _context_ref: CombatAIContext = null
var _requester: AIActionRequester = null
## Preferido de la decisión en curso: los reintentos lo reciben.
var _preferred_id: String = ""


func setup(p_actor_id: String, p_context: CombatAIContext, p_log_tag: String) -> void:
	actor_id = p_actor_id
	_context_ref = p_context
	_log_tag = p_log_tag
	_requester = AIActionRequester.new()
	_requester.setup(actor_id)
	_requester.redecider = _redecide


func shutdown() -> void:
	if _requester != null:
		_requester.shutdown()


## Una decisión nueva y su petición.
func decide_and_act() -> void:
	var seq: int = context().next_decision_seq()
	_preferred_id = ""
	var choice: Dictionary = _decide(seq, 1)
	if choice.is_empty():
		# Sin candidatas útiles: reserva o pasa el turno.
		_requester.begin_fallback(seq, "no_candidates")
		return
	_requester.begin(seq, String(choice["skill_id"]), String(choice["target"]))


## Turno sin acción (p. ej. incapacitado): evento `decision` mínimo y cierre `skipped`.
func skip_turn(reason: String) -> void:
	var seq: int = context().next_decision_seq()
	EventBus.emit_signal("ai_decision_made", {
		"decision_seq": seq,
		"actor_id": actor_id,
		"kind": "skip",
		"attempt": 1,
		"reason": reason,
		"order_id": String(_active_order()),
	})
	_requester.skip(reason, seq)


func context() -> CombatAIContext:
	if _context_ref == null:
		_context_ref = CombatAIContext.new()
	return _context_ref


# ================================================================ internos

## Reintento tras un fallo STALE: nueva decisión con el estado actual de Combat (el
## snapshot ya no incluye lo que dejó de ser legal), mismo decision_seq.
func _redecide() -> Dictionary:
	return _decide(_requester.decision_seq(), _requester.attempt() + 1)


## Devuelve {"skill_id", "target"} ("" en las skills SELF) o {} si no hay nada que pedir.
func _decide(seq: int, attempt: int) -> Dictionary:
	var snapshot: Dictionary = CombatSnapshot.build(actor_id)
	var decision: Dictionary = CombatAI.decide(snapshot, _profile(), context(), _preferred_id, _active_order(), _morale_state())
	_preferred_id = String(decision["preferred_id"])

	var skill_id: String = ""
	var target: String = ""
	var chosen: Dictionary = decision["chosen"]
	if not chosen.is_empty():
		skill_id = String(chosen["action_id"])
		var targets: Array = chosen["target_ids"]
		if not targets.is_empty():
			target = String(targets[0])

	_print_decision(decision, seq, attempt, skill_id, target)

	# El evento `decision` completo (spec 11.3) más las claves que ya tenía en IA-1c.
	var event: Dictionary = decision.duplicate()
	event.merge({
		"decision_seq": seq,
		"kind": String(decision.get("kind", "evaluator")),
		"attempt": attempt,
		"profile": decision["profile_id"],
		"chosen_id": target,
		"skill_id": skill_id,
		"tie": decision["preferred_tie"],
	}, true)
	EventBus.emit_signal("ai_decision_made", event)

	if skill_id.is_empty():
		return {}
	return {"skill_id": skill_id, "target": target}


func _print_decision(decision: Dictionary, seq: int, attempt: int, skill_id: String, target: String) -> void:
	if CombatAI.verbose:
		var header: String = "[R%d][%s] decisión #%d.%d" % [GameLoop.round_number, actor_id, seq, attempt]
		print(CombatAI.format_decision(decision, header))
		return
	print("[%s] %s decisión #%d.%d: %s → %s" % [
		_log_tag, actor_id, seq, attempt, _or_dash(skill_id), _or_dash(target),
	])


func _state() -> CombatAIState:
	var ai: CombatAIContext = context()
	var state: CombatAIState = ai.get_state(actor_id)
	if state == null:
		state = ai.register_entity(actor_id, false)
	return state


func _profile() -> BehaviorProfile:
	var state: CombatAIState = _state()
	if state == null:
		return null
	return state.profile


## IA-4a — &"" = actor sin moral (companions y perfiles sin bloque `morale`).
func _morale_state() -> StringName:
	var state: CombatAIState = _state()
	if state == null or state.profile.morale.is_empty():
		return &""
	return state.morale_state


## &"" = sin orden (enemigos).
func _active_order() -> StringName:
	var state: CombatAIState = _state()
	if state == null:
		return &""
	return state.active_order


func _or_dash(text: String) -> String:
	return text if not text.is_empty() else "-"
