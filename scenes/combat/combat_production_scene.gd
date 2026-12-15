extends Node

## CombatProductionScene — pieza mínima de producción, sustituye el rol
## de combat_test_scene.gd como SceneOrchestrator.SCENE_COMBAT.
##
## A diferencia de combat_test_scene.gd (escena de TEST, standalone, que
## registra entidades porque no hay ExplorationController de por medio),
## esta pieza asume que el jugador/enemigos/companions YA están
## registrados en Characters/Resources — eso lo hace
## ExplorationController._on_interaction_requested() (o
## NarrativeSceneViewModel._apply_outcome()) ANTES de llamar a
## GameLoop.start_combat(). Skills NO llega registrado por ese camino
## (confirmado en combate real: NarrativeSceneViewModel pre-registra
## Characters/Resources pero nunca Skills) — _spawn_enemy_ai() lo
## registra aquí mismo, con guard idempotente, para el roster inicial
## y para refuerzos por igual. Esta pieza también instancia
## PlayerCombatController (antes colgado de $Player en combat_test.tscn)
## y la LÓGICA de IA (EnemyAI/CompanionAI) que antes colgaba de nodos
## visuales retirados (UICombatToken cubre su único rol funcional real).
## Sin UI: SceneOrchestrator carga CombatArenaPanel por separado, vía
## OVERLAY_COMBAT_HUD.
##
## Se limpia a sí misma en combat_ended — SceneOrchestrator._handle_combat()
## no guarda referencia a esta instancia ni la libera (hallazgo aparte,
## no arreglado aquí: la fuga ya existía con combat_test_scene.gd).

@onready var game_loop: GameLoopSystem = get_node("/root/GameLoop")

## Ids de todos los enemigos que esta escena ha registrado (roster inicial y
## refuerzos). Se da de baja a todos al acabar el combate: en `combat_ended`
## GameLoop ya ha vaciado `participants`, así que no se pueden leer de allí.
var _enemy_ids: Array[String] = []

## IA-1a — Contexto de IA de este combate: RNG propio y un CombatAIState por actor de IA
## (enemigos, refuerzos y companions; el protagonista no es de IA). Se crea antes de
## instanciar ninguna IA y se suelta en combat_ended. En 1a solo se registra y se loguea.
var _ai_context: CombatAIContext = null
## IA-4a — Anota en los estados enemigos las muertes y golpes que bajan la moral. Vive lo que
## el contexto de IA y se desconecta antes de soltarlo.
var _morale_tracker: MoraleTracker = null

## IA-1b — Registro del combate en disco. Solo observa: null si la telemetría está desactivada,
## no pudo abrirse o ya se cerró. Se crea al final de _ready() (antes de combat_started, que
## emite GameLoop después de que esta escena exista) y se cierra antes del queue_free().
var _telemetry: CombatTelemetry = null
## IA-4c — `combat_end` construido en combat_result_ready; se escribe en el cierre diferido.
var _end_payload: Dictionary = {}
## IA-1c — Oyente de la telemetría: escribe `decision` y `action_result` a partir de las señales
## de EventBus. Vive lo que el logger; se desconecta en el cierre diferido.
var _recorder: CombatTelemetryRecorder = null
## Última ronda vista por round_started: al llegar combat_ended, GameLoop ya la puso a 0.
var _last_round: int = 0
## Combatientes registrados al empezar (aliados y enemigos) más los refuerzos: al llegar
## combat_ended, GameLoop ya vació participants y turn_order.
var _roster_ids: Array[String] = []
## Refuerzos llegados: [{id, definition_id, round}].
var _reinforcements: Array = []
## IA-3a — Companions con IA en este combate (los únicos que admiten orden).
var companion_ids: Array[String] = []
## IA-3a — ¿Se puede cambiar la orden ahora? Sin definir, GameLoop (punto de inyección de pruebas).
var order_phase_check: Callable = Callable()


func _ready() -> void:
	_ai_context = CombatAIContext.new()
	if CombatRunOverrides.ai_seed != null:   # IA-5a — solo el banco de pruebas lo fija
		_ai_context.set_seed(int(CombatRunOverrides.ai_seed))
	print("[CombatProductionScene] IA-1a contexto de IA creado (seed=%s)" % _ai_context.rng_seed_string())
	_morale_tracker = MoraleTracker.new()
	_morale_tracker.setup(_ai_context)

	_spawn_player_combat_controller()

	for enemy_id in game_loop.get_active_enemies():
		_spawn_enemy_ai(enemy_id)

	var party: Node = get_node_or_null("/root/Party")
	if party:
		for companion_id in party.get_party_members():
			_spawn_companion_ai(companion_id)

	EventBus.reinforcement_spawned.connect(_on_reinforcement_spawned)
	EventBus.companion_joined.connect(_on_companion_joined)
	EventBus.combat_result_ready.connect(_on_combat_result_ready)
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.round_started.connect(_on_round_started)
	EventBus.mira_order_requested.connect(_on_mira_order_requested)
	add_to_group(CombatOrders.HOST_GROUP)   # IA-3b

	# IA-1b — el último paso: ya está registrado todo el roster inicial.
	_open_telemetry()


## M-1A — Atajo de desarrollo (solo build de depuración, tecla cruda como el F2 de exploración):
## F3 une a Piku a la party en pleno combate, para ver cómo Combat lo coloca y la arena lo dibuja.
## Piku entra en el turno de companions como cualquiera que llega a mitad de combate; su IA
## la crea _on_companion_joined. Retirar o ampliar cuando haya movimiento (M-1B).
const DEBUG_JOIN_COMPANION_ID: String = "companion_piku"


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey:
		return
	var key: InputEventKey = event
	if not key.pressed or key.echo or key.keycode != KEY_F3 or not game_loop.is_in_combat():
		return
	get_viewport().set_input_as_handled()
	if Party.is_in_party(DEBUG_JOIN_COMPANION_ID):
		print("[CombatProductionScene] F3: %s ya está en la party" % DEBUG_JOIN_COMPANION_ID)
		return
	Party.join_party(DEBUG_JOIN_COMPANION_ID)


## Seguridad: si la escena sale del árbol sin pasar por combat_ended (otra ruta de fin),
## el fichero se cierra igualmente. Tras un cierre normal no hace nada.
func _exit_tree() -> void:
	_detach_morale_tracker()
	_close_telemetry("aborted")
	if _recorder != null:   # tras un cierre normal ya lo desconectó el cierre diferido
		_recorder.detach()
		_recorder = null


## IA-1b — Abre el logger y escribe `combat_start`. Si la telemetría está desactivada o algo
## falla, el combate sigue exactamente igual.
func _open_telemetry() -> void:
	if not CombatTelemetry.enabled:
		return
	var started_usec: int = Time.get_ticks_usec()
	var roster: Dictionary = CombatTelemetryHeader.collect_sides()
	_roster_ids = CombatTelemetryHeader.flatten_ids(roster)
	var payload: Dictionary = CombatTelemetryHeader.build_start_payload(_ai_context, roster)
	var telemetry: CombatTelemetry = CombatTelemetry.new()
	if not telemetry.begin(payload):
		print("[CombatProductionScene] IA-1b telemetría no iniciada (ver Depurador → Errores)")
		return
	_telemetry = telemetry
	_recorder = CombatTelemetryRecorder.new()   # IA-1c
	_recorder.setup(_telemetry)
	for entity_id in _ai_context.get_state_ids():
		var state: CombatAIState = _ai_context.get_state(entity_id)
		if state != null and state.used_fallback:
			_telemetry.log_error("profile_fallback", CombatTelemetryHeader.profile_fallback_details(state))
	var git: Dictionary = CombatTelemetry.get_git_info()
	if not git["available"]:
		_telemetry.log_error("git_unavailable", {"reason": git["error"]})
	print("[CombatProductionScene] IA-1b telemetría abierta (%s) preparada en %.1f ms (git: %.1f ms, %s)" % [
		_telemetry.current_path().get_file(),
		(Time.get_ticks_usec() - started_usec) / 1000.0,
		float(git["query_ms"]),
		"disponible" if git["available"] else "no disponible",
	])


## IA-1b — Escribe `combat_end` y cierra el fichero. Idempotente: tras el primer cierre no hace nada.
## Debe llamarse ANTES de _release_ai_context() (el estado final del RNG de IA sale del contexto).
func _close_telemetry(outcome: String) -> void:
	if _telemetry == null:
		return
	var telemetry: CombatTelemetry = _telemetry
	_telemetry = null
	if _recorder != null:
		_recorder.detach()
		_recorder = null
	telemetry.end(_build_end_payload(telemetry, outcome))
	print("[CombatProductionScene] IA-1b telemetría cerrada (%s, %d rondas): %s" % [outcome, _last_round, telemetry.current_path().get_file()])


## IA-4c — Llega justo antes de combat_ended, con Combat aún sin limpiar (huidos, buffs) y los
## companions sin revivir: es el único momento en que `statuses` es fiel.
func _on_combat_result_ready(result: Dictionary) -> void:
	if _telemetry != null:
		_end_payload = _build_end_payload(_telemetry, String(result["outcome"]), result)


## IA-1c — Cierre normal (combat_ended). `combat_ended` puede salir A MITAD de una acción letal
## y su `combat_action_completed` se emite después: el payload final se construye ya (el
## contexto de IA se libera a continuación) pero el fichero se cierra en diferido, cuando esa
## acción ha terminado, para no perder su `action_result`. Decisión 11.
func _close_telemetry_deferred(outcome: String) -> void:
	if _telemetry == null:
		return
	var telemetry: CombatTelemetry = _telemetry
	var recorder: CombatTelemetryRecorder = _recorder
	_telemetry = null   # _exit_tree() ya no lo cerrará como "aborted"
	_recorder = null
	var payload: Dictionary = _end_payload
	if payload.is_empty():
		payload = _build_end_payload(telemetry, outcome)
	CombatTelemetryRecorder.finish.call_deferred(recorder, telemetry, payload)


func _build_end_payload(telemetry: CombatTelemetry, outcome: String, result: Dictionary = {}) -> Dictionary:
	if not telemetry.is_active():
		return {}
	return CombatTelemetryHeader.build_end_payload(outcome, _last_round, _roster_ids, _ai_context, _reinforcements, result)


func _on_round_started(round_number: int) -> void:
	_last_round = round_number
	if _telemetry != null:
		_telemetry.set_round(round_number)


## IA-1a — Alta idempotente del estado de IA de un combatiente, con una línea de log:
## id, perfil aplicado y estado de salud aparente.
func _register_ai_state(entity_id: String) -> void:
	if _ai_context == null or _ai_context.has_state(entity_id):
		return
	var state: CombatAIState = _ai_context.register_entity(entity_id)
	print("[CombatProductionScene] IA-1a estado de IA: %s (hp_state=%s)" % [state.describe(), Combat.get_hp_state(entity_id)])
	# IA-1b — un refuerzo se registra con el logger ya abierto; el roster inicial se anota en _open_telemetry().
	if _telemetry != null and state.used_fallback:
		_telemetry.log_error("profile_fallback", CombatTelemetryHeader.profile_fallback_details(state))


func _detach_morale_tracker() -> void:
	if _morale_tracker != null:
		_morale_tracker.detach()
		_morale_tracker = null


func _release_ai_context() -> void:
	_detach_morale_tracker()
	if _ai_context == null:
		return
	print("[CombatProductionScene] IA-1a contexto de IA liberado (%d estados)" % _ai_context.size())
	_ai_context.release()
	_ai_context = null


func _spawn_player_combat_controller() -> void:
	var controller := Node.new()
	controller.set_script(preload("res://scenes/player/player_combat_controller.gd"))
	controller.name = "PlayerCombatController"
	add_child(controller)


func _spawn_companion_ai(companion_id: String) -> void:
	_register_ai_state(companion_id)
	_set_initial_order(companion_id)
	var ai := Node.new()
	ai.set_script(preload("res://core/companions/companion_ai.gd"))
	ai.name = "CompanionAI_%s" % companion_id
	ai.set("companion_id", companion_id)
	ai.set("ai_context", _ai_context)   # IA-1c
	add_child(ai)


## Un companion que se une con el combate en curso entra en el turno de companions de GameLoop
## (recorre get_active_members() en vivo). Sin su CompanionAI nadie contestaba a
## companion_turn_started y el turno se colgaba. Los del roster inicial ya están en
## companion_ids (los crea _ready), así que no se duplican.
func _on_companion_joined(companion_id: String) -> void:
	if _ai_context == null or not game_loop.is_in_combat() or companion_ids.has(companion_id):
		return
	_spawn_companion_ai(companion_id)


## IA-3c — Cada combate empieza con la orden por defecto elegida en Party.
func _set_initial_order(companion_id: String) -> void:
	if not companion_ids.has(companion_id):
		companion_ids.append(companion_id)
	var party: Node = get_node_or_null("/root/Party")
	var order: StringName = CombatOrders.FREE
	if party:
		order = party.get_default_order(companion_id)
	_ai_context.set_order(companion_id, order)
	print("[CombatProductionScene] IA-3a orden inicial: %s → %s" % [companion_id, order])


func _is_order_phase() -> bool:
	if order_phase_check.is_valid():
		return bool(order_phase_check.call())
	return GameLoop.is_in_combat() and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT


## IA-3b — API de solo lectura para la interfaz (grupo CombatOrders.HOST_GROUP).
func get_order_companion_id() -> String:
	return companion_ids[0] if not companion_ids.is_empty() else ""


func get_active_order(companion_id: String) -> StringName:
	if _ai_context == null or not _ai_context.has_state(companion_id):
		return &""
	return _ai_context.get_state(companion_id).active_order


## CombatOrders.LOCK_*: por qué no se puede cambiar ahora, o LOCK_NONE.
func get_order_lock(companion_id: String) -> StringName:
	if not companion_ids.has(companion_id):
		return CombatOrders.LOCK_NOT_YOUR_TURN
	if Party.is_incapacitated(companion_id):
		return CombatOrders.LOCK_COMPANION_DOWN
	if Resources.has_entity("player") and Resources.get_resource_amount("player", "health") <= 0.0:
		return CombatOrders.LOCK_PLAYER_DOWN
	if not _is_order_phase():
		return CombatOrders.LOCK_NOT_YOUR_TURN
	return CombatOrders.LOCK_NONE

## IA-3a — Único punto que cambia una orden en combate. Los rechazos solo se anotan en el Output.
func _on_mira_order_requested(companion_id: String, order_id: StringName) -> void:
	if _ai_context == null or not companion_ids.has(companion_id) or not _ai_context.has_state(companion_id):
		print("[CombatProductionScene] IA-3a orden rechazada: '%s' no es un companion de este combate" % companion_id)
		return
	if not _is_order_phase():
		print("[CombatProductionScene] IA-3a orden rechazada: solo se cambia en la selección del jugador")
		return
	if Party.is_incapacitated(companion_id):   # IA-3b
		print("[CombatProductionScene] IA-3b orden rechazada: '%s' está incapacitado" % companion_id)
		return
	var previous: StringName = _ai_context.get_state(companion_id).active_order
	var applied: StringName = CombatOrders.normalize(order_id)
	if not CombatOrders.is_valid(order_id) and _telemetry != null:
		_telemetry.log_error("unknown_order", {"companion_id": companion_id, "order_id": String(order_id), "applied_order_id": String(applied)})
	if applied == previous:
		print("[CombatProductionScene] IA-3a orden sin cambios: %s sigue en %s" % [companion_id, previous])
		return
	_ai_context.set_order(companion_id, applied)
	if _telemetry != null:
		_telemetry.log_event("order_changed", {
			"companion_id": companion_id,
			"order_id": String(applied),
			"previous_order_id": String(previous),
		})
	print("[CombatProductionScene] IA-3a orden cambiada: %s %s → %s" % [companion_id, previous, applied])
	EventBus.mira_order_changed.emit(companion_id, applied)


## IA-0d — Kit de un enemigo: sale de CharacterDefinition.skills, no de una constante de
## la escena. Sin definición o con la lista vacía cae al ataque básico, como hasta ahora.
func _get_enemy_kit(enemy_id: String) -> Array:
	var definition: CharacterDefinition = Characters.get_character_definition(enemy_id)
	if definition == null or definition.skills.is_empty():
		push_warning("[CombatProductionScene] %s sin skills en su definición: kit mínimo (basic_attack)" % enemy_id)
		return ["skill.enemy.basic_attack"]
	return definition.skills.duplicate()


func _spawn_enemy_ai(enemy_id: String) -> void:
	# NarrativeSceneViewModel (y probablemente ExplorationController)
	# pre-registran Characters/Resources para el roster inicial, pero
	# NUNCA Skills — falso supuesto mío al asumir "ya está todo
	# registrado". Mismo guard que ya uso para refuerzos, aplicado aquí
	# también.
	if not _enemy_ids.has(enemy_id):
		_enemy_ids.append(enemy_id)
	if not Skills.has_entity(enemy_id):
		Skills.register_entity_skills(enemy_id, _get_enemy_kit(enemy_id))
	_register_ai_state(enemy_id)

	var ai := Node.new()
	ai.set_script(preload("res://core/combat/enemy_ai.gd"))
	ai.name = "EnemyAI_%s" % enemy_id
	# set() ANTES de add_child(): mismo criterio que en
	# el fix ya aplicado en combat_arena_test_scene.gd — evita que
	# EnemyAI._ready() vea el valor por defecto del script.
	ai.set("enemy_id", enemy_id)
	ai.set("ai_context", _ai_context)   # IA-1c
	add_child(ai)


## El registro en Characters/Resources de un refuerzo SÍ es
## responsabilidad de esta escena (a diferencia del roster inicial) —
## GameLoopSystem emite reinforcement_spawned pero no registra nada él
## mismo (comentario explícito en game_loop_system.gd: "fuera de
## control de GameLoopSystem"). Réplica de la lógica de registro de
## _initialize_enemy() en combat_test_scene.gd, sin la parte visual.
## Skills lo cubre _spawn_enemy_ai() para los dos casos (roster inicial
## y refuerzo), no lo dupliques aquí.
func _on_reinforcement_spawned(enemy_id: String, definition_id: String) -> void:
	# IA-1b — para `reinforcements` y `statuses` de combat_end (sin evento nuevo, decisión 4-A).
	_reinforcements.append({"id": enemy_id, "definition_id": definition_id, "round": _last_round})
	if not _roster_ids.has(enemy_id):
		_roster_ids.append(enemy_id)
	if not Characters.has_entity(enemy_id):
		if Characters.has_definition(definition_id):
			Characters.register_entity(enemy_id, definition_id)
		else:
			push_warning("[CombatProductionScene] Definición no encontrada: %s" % definition_id)
		# Resources SIEMPRE después de Characters — Spike 6, Punto 1:
		# ResourceSystem.register_entity() necesita la entidad ya en
		# CharacterSystem para poder sincronizar max_effective.
		Resources.register_entity(enemy_id)
 
	_spawn_enemy_ai(enemy_id)


## Los demás oyentes de combat_ended (victoria, loot, narrativa) se ejecutan
## dentro de esta misma emisión y leen los datos de los enemigos: la baja se
## se difiere hasta que termine la acción en curso: end_combat() puede dispararse a
## mitad de una acción (character_died) y Combat sigue leyendo al objetivo y al atacante.
func _on_combat_ended(result: String) -> void:
	# IA-1b/1c — el payload final del log se construye ya (necesita el contexto de IA); el
	# fichero se cierra en diferido. Después se libera todo.
	if is_in_group(CombatOrders.HOST_GROUP):   # IA-3b: un combate nuevo no debe encontrar esta escena
		remove_from_group(CombatOrders.HOST_GROUP)
	_close_telemetry_deferred(result)
	_release_ai_context()
	print("[CombatProductionScene] Baja de %d enemigos al acabar el combate" % _enemy_ids.size())
	for enemy_id in _enemy_ids:
		# Si un combate nuevo ya reutiliza este id, no se le quita el registro.
		if game_loop.is_in_combat() and game_loop.participants.has(enemy_id):
			continue
		EntityLifecycle.unregister_everywhere.call_deferred(enemy_id)
	_enemy_ids.clear()
	queue_free()
