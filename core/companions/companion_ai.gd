extends Node
## CompanionAI — IA de combate de un companion del grupo.
##
## IA-3a: decide con el MISMO evaluador que los enemigos (CombatAI sobre las candidatas de
## Combat y los pesos de su perfil) a través de AIDecisionRunner. La orden activa del
## companion vive en CombatAIState y solo bonifica candidatas (CombatOrders): nunca las
## elimina. La pone y la cambia la escena de combate; aquí solo se lee.
##
## Sin ai_context (escenas de prueba) el runner usa un contexto propio, sin orden.

@export var companion_id: String = "companion_mira"
@export var decision_delay: float = 0.6

## IA-1c — Contexto de IA del combate. Lo asigna la escena ANTES de add_child().
var ai_context: CombatAIContext = null

var _runner: AIDecisionRunner = null


func _ready() -> void:
	if EventBus:
		EventBus.companion_turn_started.connect(_on_companion_turn_started)
	else:
		push_error("[CompanionAI] EventBus not found!")
	_runner = AIDecisionRunner.new()
	_runner.setup(companion_id, ai_context, "CompanionAI")
	print("[CompanionAI] Initialized — %s" % companion_id)


func _exit_tree() -> void:
	if _runner != null:
		_runner.shutdown()


func _on_companion_turn_started(acting_companion_id: String) -> void:
	if acting_companion_id != companion_id:
		return

	if Party.is_incapacitated(companion_id):
		print("[CompanionAI] %s is incapacitated — skipping turn" % companion_id)
		_runner.skip_turn("incapacitated")
		return

	print("[CompanionAI] %s deciding..." % companion_id)
	await get_tree().create_timer(GameLoop.presentation_delay(decision_delay)).timeout
	# El combate pudo acabar durante la espera: tras combat_ended la IA no emite nada.
	if not is_inside_tree() or not GameLoop.is_in_combat():
		return
	await _runner.decide_and_act()
