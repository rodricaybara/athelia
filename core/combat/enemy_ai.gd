extends Node
#class_name EnemyAI

## EnemyAI — IA de combate de un enemigo.
##
## IA-2b: elige skill y objetivo con CombatAI sobre las candidatas de Combat y los pesos de su
## perfil. Solo PROPONE: Combat valida y resuelve.
## IA-3a: decidir, anunciar y pedir (con reintentos) vive en AIDecisionRunner, común con
## CompanionAI. Los enemigos no tienen orden.
## IA-4a: al empezar su turno evalúa su moral UNA vez (MoraleModel) y la guarda en su
## CombatAIState; el runner la lee al decidir, también en los reintentos.
##
## Sin ai_context (escenas de prueba que la instancian sin la escena de producción) el runner
## usa un contexto propio: decide igual, pero su RNG y su numeración son locales.

@export var enemy_id: String = "enemy_1"
@export var decision_delay: float = 0.5

## IA-1c — Contexto de IA del combate (RNG de IA y numeración de decisiones). Lo asigna la
## escena ANTES de add_child(); null en las escenas de prueba.
var ai_context: CombatAIContext = null

var _runner: AIDecisionRunner = null


func _ready():
	if EventBus:
		EventBus.enemy_turn_started.connect(_on_enemy_turn_started)
	else:
		push_error("[EnemyAI] EventBus not found!")
	_runner = AIDecisionRunner.new()
	_runner.setup(enemy_id, ai_context, "EnemyAI")
	print("[EnemyAI] Initialized - %s" % enemy_id)


func _exit_tree() -> void:
	if _runner != null:
		_runner.shutdown()


func _on_enemy_turn_started(acting_enemy_id: String) -> void:
	if acting_enemy_id != enemy_id:
		return

	print("[EnemyAI] %s deciding..." % enemy_id)
	await get_tree().create_timer(GameLoop.presentation_delay(decision_delay)).timeout
	# El combate pudo acabar durante la espera: tras combat_ended la IA no emite nada.
	if not is_inside_tree() or not GameLoop.is_in_combat():
		return
	update_morale()
	await _runner.decide_and_act()


## IA-4a — Evalúa la moral con los datos actuales. Sin moral en el perfil (lobos) o con el
## actor caído o huido no hace nada. Solo emite `enemy_morale_changed` en las transiciones.
func update_morale() -> void:
	var state: CombatAIState = _runner.context().get_state(enemy_id)
	if state == null or state.profile.morale.is_empty():
		return
	if not _is_standing(enemy_id) or Combat.is_fled(enemy_id):
		return

	var hp_ratio: float = Combat.get_hp_ratio(enemy_id)
	var conditions: Array[String] = []
	if MoraleModel.is_outnumbered(_count_standing(CombatTags.SIDE_ENEMY), _count_standing(CombatTags.SIDE_ALLY)):
		conditions.append(MoraleModel.CONDITION_OUTNUMBERED)

	var value_before: float = state.morale_value
	var state_before: StringName = state.morale_state
	var result: Dictionary = MoraleModel.evaluate(state.profile.morale, {
		"events": state.processed_morale_events.keys(),
		"hp_ratio": hp_ratio,
		"conditions": conditions,
	}, state_before)
	state.morale_value = result["value"]
	state.morale_state = result["state"]

	if result["transition"] == null and is_equal_approx(value_before, state.morale_value):
		return
	print("[EnemyAI] %s moral %.0f → %.0f (%s → %s) | eventos %s, salud −%.0f, condiciones %s" % [
		enemy_id, value_before, state.morale_value, state_before, state.morale_state,
		str(result["events"]), float(result["penalties"]["health"]), str(result["conditions"]),
	])
	if result["transition"] == null:
		return
	EventBus.enemy_morale_changed.emit(enemy_id, state.morale_state, {
		"value_before": value_before,
		"value_after": state.morale_value,
		"state_before": String(state_before),
		"state_after": String(state.morale_state),
		"penalties": result["penalties"],
		"events": result["events"],
		"conditions": result["conditions"],
		"hp_ratio": hp_ratio,
	})


func _count_standing(side: StringName) -> int:
	var count: int = 0
	for entity_id in Combat.get_combatant_ids(side):
		if _is_standing(entity_id):
			count += 1
	return count


func _is_standing(entity_id: String) -> bool:
	return Resources.has_entity(entity_id) and Resources.get_resource_amount(entity_id, "health") > 0.0
