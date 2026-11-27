extends Node
#class_name EnemyAI

## EnemyAI — IA de combate de un enemigo.
##
## IA-2b: elige skill y objetivo con CombatAI.decide() sobre las candidatas de Combat y los
## pesos de su perfil. Solo PROPONE: Combat valida y resuelve. Los fallos (STALE → reintento,
## reserva, skipped) los gestiona AIActionRequester, que es el único sitio que cierra el turno
## de esta IA. En un reintento se conserva el objetivo preferido mientras siga siendo válido.
##
## Sin ai_context (escenas de prueba que la instancian sin la escena de producción) usa un
## contexto propio: decide igual, pero su RNG y su numeración de decisiones son locales.

@export var enemy_id: String = "enemy_1"
@export var decision_delay: float = 0.5

## IA-1c — Contexto de IA del combate (RNG de IA y numeración de decisiones). Lo asigna la
## escena ANTES de add_child(); null en las escenas de prueba.
var ai_context: CombatAIContext = null

const PLAYER_ID: String = "player"

var _requester: AIActionRequester = null
var _own_context: CombatAIContext = null
## Preferido de la decisión en curso: los reintentos lo reciben.
var _preferred_id: String = ""


func _ready():
	if EventBus:
		EventBus.enemy_turn_started.connect(_on_enemy_turn_started)
	else:
		push_error("[EnemyAI] EventBus not found!")
	_requester = AIActionRequester.new()
	_requester.setup(enemy_id)
	_requester.redecider = _redecide
	print("[EnemyAI] Initialized - %s" % enemy_id)


func _exit_tree() -> void:
	if _requester != null:
		_requester.shutdown()


func _on_enemy_turn_started(acting_enemy_id: String) -> void:
	if acting_enemy_id != enemy_id:
		return

	print("[EnemyAI] %s deciding..." % enemy_id)
	await get_tree().create_timer(GameLoop.presentation_delay(decision_delay)).timeout
	# El combate pudo acabar durante la espera: tras combat_ended la IA no emite nada.
	if not is_inside_tree() or not GameLoop.is_in_combat():
		return
	_decide_and_act()


func _decide_and_act() -> void:
	var seq: int = _context().next_decision_seq()
	_preferred_id = ""
	var choice: Dictionary = _decide(seq, 1)
	if choice.is_empty():
		# Sin candidatas útiles: reserva o pasa el turno.
		_requester.begin_fallback(seq, "no_candidates")
		return
	_requester.begin(seq, String(choice["skill_id"]), String(choice["target"]))


## Reintento tras un fallo STALE: nueva decisión con el estado actual de Combat (el
## snapshot ya no incluye lo que dejó de ser legal), mismo decision_seq.
func _redecide() -> Dictionary:
	return _decide(_requester.decision_seq(), _requester.attempt() + 1)


## Construye el snapshot, decide con CombatAI, anuncia la decisión completa
## (ai_decision_made → telemetría) y la escribe en el Output.
## Devuelve {"skill_id", "target"} ("" en las skills SELF) o {} si no hay nada que pedir.
func _decide(seq: int, attempt: int) -> Dictionary:
	var context: CombatAIContext = _context()
	var snapshot: Dictionary = CombatSnapshot.build(enemy_id)
	var decision: Dictionary = CombatAI.decide(snapshot, _profile(context), context, _preferred_id)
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
		"kind": "evaluator",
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
		var header: String = "[R%d][%s] decisión #%d.%d" % [GameLoop.round_number, enemy_id, seq, attempt]
		print(CombatAI.format_decision(decision, header))
		return
	print("[EnemyAI] %s decisión #%d.%d: %s → %s" % [
		enemy_id, seq, attempt, _or_dash(skill_id), _or_dash(target),
	])


func _context() -> CombatAIContext:
	if ai_context != null:
		return ai_context
	if _own_context == null:
		_own_context = CombatAIContext.new()
	return _own_context


func _profile(context: CombatAIContext) -> BehaviorProfile:
	var state: CombatAIState = context.get_state(enemy_id)
	if state == null:
		state = context.register_entity(enemy_id, false)
	if state == null:
		return null
	return state.profile


func _or_dash(text: String) -> String:
	return text if not text.is_empty() else "-"
