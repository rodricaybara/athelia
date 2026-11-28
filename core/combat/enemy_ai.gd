extends Node
#class_name EnemyAI

## EnemyAI — IA de combate de un enemigo.
##
## IA-2b: elige skill y objetivo con CombatAI sobre las candidatas de Combat y los pesos de su
## perfil. Solo PROPONE: Combat valida y resuelve.
## IA-3a: decidir, anunciar y pedir (con reintentos) vive en AIDecisionRunner, común con
## CompanionAI. Los enemigos no tienen orden.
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
	_runner.decide_and_act()
