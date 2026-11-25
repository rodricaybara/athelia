extends Node
#class_name EnemyAI

## EnemyAI — IA de combate de un enemigo.
##
## IA-1c: ya no ataca siempre al jugador. Decide a quién con TargetPicker según el
## `target_preference` de su perfil de comportamiento (beast=random, bandit=weakest,
## soldier=most_dangerous…). Solo PROPONE: Combat valida y resuelve. Los fallos
## (STALE → reintento, reserva, skipped) los gestiona AIActionRequester, que es el único
## sitio que cierra el turno de esta IA.
##
## Sin ai_context (escenas de prueba que la instancian sin la escena de producción) usa un
## contexto propio: decide igual, pero su RNG y su numeración de decisiones son locales.

@export var enemy_id: String = "enemy_1"
@export var attack_skill_id: String = "skill.enemy.basic_attack"
@export var decision_delay: float = 0.5

## IA-1c — Contexto de IA del combate (RNG de IA y numeración de decisiones). Lo asigna la
## escena ANTES de add_child(); null en las escenas de prueba.
var ai_context: CombatAIContext = null

const PLAYER_ID: String = "player"

var _requester: AIActionRequester = null
var _own_context: CombatAIContext = null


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
	var decision: Dictionary = _decide(seq, 1)
	var chosen: String = String(decision["chosen_id"])
	if chosen.is_empty():
		# Ningún objetivo ofensivo (sin estamina, todos caídos…): reserva o pasa el turno.
		_requester.begin_fallback(seq, "no_offensive_candidates")
		return
	print("[EnemyAI] %s attacks %s" % [enemy_id, chosen])
	_requester.begin(seq, attack_skill_id, chosen)


## Reintento tras un fallo STALE: nueva decisión con el estado actual de Combat (el
## snapshot ya no incluye al objetivo que falló si dejó de ser válido), mismo decision_seq.
func _redecide() -> Dictionary:
	var decision: Dictionary = _decide(_requester.decision_seq(), _requester.attempt() + 1)
	var chosen: String = String(decision["chosen_id"])
	if chosen.is_empty():
		return {}
	return {"skill_id": attack_skill_id, "target": chosen}


## Construye el snapshot, elige objetivo con TargetPicker, anuncia la decisión
## (ai_decision_made → telemetría) y escribe UNA línea en el Output.
func _decide(seq: int, attempt: int) -> Dictionary:
	var context: CombatAIContext = _context()
	var snapshot: Dictionary = CombatSnapshot.build(enemy_id)
	var profile: BehaviorProfile = _profile(context)
	var decision: Dictionary = TargetPicker.pick(snapshot, profile, context, attack_skill_id)

	var profile_id: String = String(profile.id) if profile != null else ""
	print("[EnemyAI] %s decisión #%d.%d: perfil=%s preferencia=%s preferred=%s chosen=%s tie=%s" % [
		enemy_id, seq, attempt, profile_id, decision["preference"],
		_or_dash(String(decision["preferred_id"])), _or_dash(String(decision["chosen_id"])),
		str(decision["tie"]),
	])

	EventBus.emit_signal("ai_decision_made", {
		"decision_seq": seq,
		"actor_id": enemy_id,
		"kind": "target_picker",
		"attempt": attempt,
		"profile": profile_id,
		"preference": decision["preference"],
		"preferred_id": decision["preferred_id"],
		"chosen_id": decision["chosen_id"],
		"valid_targets": decision["valid_targets"],
		"tie": decision["tie"],
		"skill_id": attack_skill_id,
		"rng_state_before": decision["rng_state_before"],
		"rng_state_after": decision["rng_state_after"],
	})
	return decision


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
