class_name GameLoopSystem
extends Node

## GameLoopSystem - Orquestador de estados y flujo de combate
## Singleton: /root/GameLoop
##
## v2: Añadida fase COMPANION_ACTION_RESOLVE para turno de companions.
## Los companions actúan después del jugador, antes de los enemigos.
## v3: Añadido estado CHARACTER_CREATION para flujo de nueva partida.
## Spike 2, punto 6: moral de grupo y refuerzos cronometrados, vía el
## parámetro opcional CombatEncounterDefinition en start_combat(). Sin él,
## un combate se comporta exactamente igual que antes de Spike 2.

# ============================================
# ESTADOS Y FASES
# ============================================

enum GameState {
	MENU,
	CHARACTER_CREATION,
	EXPLORATION,
	DIALOGUE,
	SHOP,
	NARRATIVE_SCENE,
	COMBAT_ACTIVE,
	VICTORY,
	DEFEAT,
	PAUSE,
	SAVE_TRANSITION,
}

const VALID_STATE_TRANSITIONS: Dictionary = {
	# ⭐ Mejoras post-Spike 3, Grupo 1 — NARRATIVE_SCENE añadido aquí: "Cargar
	# Partida" desde el menú puede resumir directamente dentro de una escena
	# narrativa si el save se hizo vía NPC savepoint (MainMenuViewModel.
	# request_load_game() → GameLoop.enter_narrative_scene()). Antes de este
	# grupo, MENU → NARRATIVE_SCENE nunca había sido un camino real: la única
	# entrada a NARRATIVE_SCENE era desde EXPLORATION.
	GameState.MENU:               [GameState.EXPLORATION, GameState.CHARACTER_CREATION, GameState.NARRATIVE_SCENE],
	GameState.CHARACTER_CREATION: [GameState.EXPLORATION, GameState.MENU],
	GameState.EXPLORATION:        [GameState.DIALOGUE, GameState.SHOP, GameState.NARRATIVE_SCENE, GameState.COMBAT_ACTIVE, GameState.PAUSE, GameState.SAVE_TRANSITION],
	GameState.DIALOGUE:           [GameState.EXPLORATION, GameState.COMBAT_ACTIVE],
	GameState.SHOP:               [GameState.EXPLORATION],
	GameState.NARRATIVE_SCENE:    [GameState.EXPLORATION, GameState.COMBAT_ACTIVE],
	GameState.COMBAT_ACTIVE:      [GameState.VICTORY, GameState.DEFEAT, GameState.EXPLORATION],
	GameState.VICTORY:            [GameState.EXPLORATION, GameState.NARRATIVE_SCENE],
	GameState.DEFEAT:             [GameState.MENU, GameState.EXPLORATION],
	GameState.PAUSE:              [GameState.EXPLORATION, GameState.COMBAT_ACTIVE],
	GameState.SAVE_TRANSITION:    [GameState.EXPLORATION],
}

enum TurnPhase {
	ROUND_START,
	PLAYER_TURN_START,
	PLAYER_ACTION_SELECT,
	PLAYER_ACTION_RESOLVE,
	PLAYER_INCAPACITATED,
	COMPANION_ACTION_RESOLVE,   ## ← NUEVO: companions actúan tras el jugador
	ENEMY_TURN_START,
	ENEMY_ACTION_RESOLVE,
	TURN_END,
	ROUND_END
}

# ============================================
# ESTADO INTERNO
# ============================================

var current_game_state: GameState = GameState.MENU
var previous_game_state: GameState = GameState.MENU
var current_phase: TurnPhase = TurnPhase.ROUND_START
var round_number: int = 0
var participants: Array[String] = []
var turn_order: Array[String] = []
var current_turn_index: int = 0

const PLAYER_ID: String = "player"

@export var enemy_turn_delay: float = 0.8
@export var companion_turn_delay: float = 0.5

## IA-0b — Escala de TODAS las esperas de presentación del combate (retardos de
## GameLoop, EnemyAI y CompanionAI). 1.0 = normal; 0.0 = modo sin interfaz (cada
## espera dura un frame, para no romper el orden de señales ni recursar). Solo toca
## la presentación: ninguna regla del combate depende de ella.
@export var presentation_time_scale: float = 1.0

## Pausa de presentación entre el cierre de una ronda y el inicio de la siguiente.
const ROUND_END_PAUSE: float = 0.3

var _is_processing: bool = false

## Índice del companion actual procesando su turno
var _companion_turn_index: int = 0

## Actor cuyo turno se está resolviendo ahora mismo (companion o enemigo).
## Usado por _on_combat_action_completed() para descartar señales tardías/
## huérfanas de un actor que no es el que realmente tiene el turno.
var _current_acting_entity: String = ""

## request_id de la acción en curso (-1 = ninguna). Sirve para descartar respuestas ajenas.
var _pending_request_id: int = -1

## IA-0c — Enemigos que han anunciado su huida (EventBus.enemy_fled) y aún no se han
## retirado: GameLoop los saca de participants/turn_order al cerrar la acción en curso,
## no antes (no se toca turn_order mientras se recorre).
var _pending_fled: Array[String] = []

## El jugador ya se anunció como caído en este combate (guarda de _incapacitate_player).
var _player_downed_announced: bool = false

## Spike 2, punto 6 — moral de grupo y refuerzos cronometrados. Todo nulo/en
## reposo si start_combat() no recibió un CombatEncounterDefinition — cero
## comportamiento nuevo para combates que no lo usan.
var _current_encounter: CombatEncounterDefinition = null

## Spike 3, Grupo A — deja de ser "inicial": se recalcula cada vez que llega
## un refuerzo (ver _group_morale_base_dirty). Renombrada desde
## _group_initial_max_hp porque ese nombre ya no describía el campo.
var _group_morale_base_hp: float = 0.0

## Spike 13 — escena narrativa a abrir tras ganar el combate en curso.
## Vive aquí y no en CombatEncounterDefinition porque ese recurso puede
## ser null y el dato se perdería en silencio.
var _pending_victory_scene_id: String = ""

## Spike 3, Grupo A — true tras _spawn_reinforcements(), hasta que
## _check_group_morale() recalcula _group_morale_base_hp en su siguiente
## evaluación (que solo ocurre cuando muere alguien — ver _check_combat_conditions()).
var _group_morale_base_dirty: bool = false

var _morale_broken: bool = false
var _reinforcement_countdown_active: bool = false
var _reinforcement_rounds_elapsed: int = 0
var _reinforcement_spawned: bool = false

# ============================================
# REFERENCIAS
# ============================================

@onready var character_system: CharacterSystem = Characters

# ============================================
# INICIALIZACIÓN
# ============================================

func _ready():
	if EventBus:
		EventBus.player_action_completed.connect(_on_player_action_completed)
		EventBus.combat_action_completed.connect(_on_combat_action_completed)
		EventBus.enemy_fled.connect(_on_enemy_fled)
		EventBus.character_died.connect(_on_character_died)
		EventBus.combat_action_requested.connect(_on_combat_action_requested)
		EventBus.combat_action_failed.connect(_on_combat_action_failed)
		EventBus.companion_action_completed.connect(_on_companion_action_completed)
	else:
		push_error("[GameLoopSystem] EventBus not found!")

	print("[GameLoopSystem] Initialized")


# ============================================
# API PÚBLICA — GESTIÓN DE ESTADOS GLOBALES
# ============================================

func request_state_change(new_state: GameState, context: Dictionary = {}) -> bool:
	if not _can_transition_state(current_game_state, new_state):
		push_warning("[GameLoopSystem] Invalid state transition: %s → %s" % [
			GameState.keys()[current_game_state],
			GameState.keys()[new_state]
		])
		return false

	if _is_processing and new_state != GameState.VICTORY and new_state != GameState.DEFEAT:
		push_warning("[GameLoopSystem] State change blocked: combat processing in progress")
		return false

	if not context.is_empty():
		EventBus.emit_signal("game_state_context", new_state, context)

	_transition_game_state(new_state)
	return true


func enter_main_menu() -> void:
	request_state_change(GameState.MENU)

func enter_character_creation() -> void:
	request_state_change(GameState.CHARACTER_CREATION)

func enter_exploration() -> void:
	request_state_change(GameState.EXPLORATION)

func enter_dialogue(dialogue_id: String) -> void:
	if request_state_change(GameState.DIALOGUE, {"dialogue_id": dialogue_id}):
		EventBus.emit_signal("dialogue_state_entered", dialogue_id)

func enter_shop(shop_id: String) -> void:
	if request_state_change(GameState.SHOP, {"shop_id": shop_id}):
		EventBus.emit_signal("shop_open_requested", shop_id, PLAYER_ID)

func enter_narrative_scene(scene_id: String) -> void:
	request_state_change(GameState.NARRATIVE_SCENE, {"scene_id": scene_id})

## Decide el estado de destino tras una carga completada (menú principal o
## quickload en sesión activa), según si el save dejó pendiente una escena
## narrativa. Centraliza la lógica que antes solo vivía en
## MainMenuViewModel.request_load_game() — cualquier llamante nuevo que
## necesite cargar una partida solo tiene que invocar este método, sin
## reimplementar el criterio narrative_scene_id vacío/no vacío en cada sitio.
##
## Precondición: save_manager.load_game() ya se ejecutó y devolvió true.
## GameLoopSystem sigue siendo el único responsable de transicionar
## GameState — SaveSystem nunca lo hace (ver comentario de
## _pending_narrative_scene_id en save_system.gd).
func enter_post_load_state(save_manager: SaveSystem) -> void:
	var narrative_scene_id: String = save_manager.get_pending_narrative_scene_id()
	if not narrative_scene_id.is_empty():
		enter_narrative_scene(narrative_scene_id)
	else:
		enter_exploration()

func is_input_blocked() -> bool:
	return current_game_state in [
		GameState.DIALOGUE,
		GameState.SHOP,
		GameState.NARRATIVE_SCENE,
		GameState.COMBAT_ACTIVE,
		GameState.SAVE_TRANSITION,
		GameState.VICTORY,
		GameState.DEFEAT,
	]

func get_state_name() -> String:
	return GameState.keys()[current_game_state]


# ============================================
# API PÚBLICA — GESTIÓN DE COMBATE
# ============================================

## encounter: opcional (Spike 2, punto 6) — moral de grupo y refuerzos
## cronometrados. Sin él, comportamiento idéntico a antes de Spike 2.
# PATCH — game_loop_system.gd
#El único cambio real es el bloque nuevo "Spike 3, Grupo B — sorpresa" dentro del
# `if _current_encounter:` ya existente — todo lo demás es idéntico al
# original, copiado tal cual para que el reemplazo sea de método completo.
#
# Reutiliza la variable `party` ya declarada más arriba en la misma función
# (para añadir companions a `participants`) — no la vuelvas a declarar con
# `var party :=` una segunda vez o GDScript dará error de redeclaración.

func start_combat(enemy_ids: Array[String], encounter: CombatEncounterDefinition = null, victory_scene_id: String = "") -> void:
	if current_game_state != GameState.EXPLORATION and current_game_state != GameState.DIALOGUE and current_game_state != GameState.MENU and current_game_state != GameState.NARRATIVE_SCENE:
		push_warning("[GameLoopSystem] Cannot start combat: wrong state %s" % GameState.keys()[current_game_state])
		return
 
	if enemy_ids.is_empty():
		push_error("[GameLoopSystem] Cannot start combat with no enemies")
		return
 
	print("[GameLoopSystem] ⚔️ Starting combat with %d enemies" % enemy_ids.size())
	participants.clear()
	participants.append(PLAYER_ID)
 
	# Añadir companions activos como participantes aliados
	var party := get_node_or_null("/root/Party")
	if party:
		for companion_id in party.get_active_members():
			participants.append(companion_id)
			print("[GameLoopSystem]   + companion: %s" % companion_id)
 
	participants.append_array(enemy_ids)
 
	_calculate_initiative()
 
	round_number = 0
	current_turn_index = 0
	_companion_turn_index = 0
 
	# Spike 2, punto 6 — reset de estado de moral/refuerzos por combate
	_current_encounter = encounter
	_group_morale_base_hp = 0.0
	_group_morale_base_dirty = false
	_morale_broken = false
	_reinforcement_rounds_elapsed = 0
	_reinforcement_spawned = false
	_reinforcement_countdown_active = false
	_current_encounter = encounter
	_pending_victory_scene_id = victory_scene_id
	_pending_fled.clear()
	_pending_request_id = -1
	_player_downed_announced = false
 
	if _current_encounter:
		if _current_encounter.morale_threshold_pct > 0.0:
			for enemy_id in enemy_ids:
				var state = Resources.get_resource_state(enemy_id, "health")
				if state:
					_group_morale_base_hp += state.max_effective
			print("[GameLoopSystem] 🏳️ Moral de grupo activa: umbral %.0f%%, HP inicial del grupo %.1f" % [
				_current_encounter.morale_threshold_pct, _group_morale_base_hp
			])
 
		if not _current_encounter.reinforcement_enemy_ids.is_empty():
			if _current_encounter.reinforcement_trigger.is_empty():
				_reinforcement_countdown_active = true
				print("[GameLoopSystem] 🆘 Refuerzos programados: %d asaltos (contador inmediato)" % _current_encounter.reinforcement_delay_rounds)
			else:
				print("[GameLoopSystem] 🆘 Refuerzos programados: esperando evento '%s'" % _current_encounter.reinforcement_trigger)
 
		_apply_surprise(_current_encounter)
 
	_transition_game_state(GameState.COMBAT_ACTIVE)
	EventBus.emit_signal("combat_started", participants.duplicate())
	_start_new_round()

func end_combat(result: String) -> void:
	if current_game_state != GameState.COMBAT_ACTIVE:
		push_warning("[GameLoopSystem] Cannot end combat: not in combat")
		return

	print("[GameLoopSystem] Combat ended: %s" % result)

	match result:
		"victory":
			_transition_game_state(GameState.VICTORY)
		"defeat":
			_transition_game_state(GameState.DEFEAT)
		"escaped":
			_transition_game_state(GameState.EXPLORATION)
		_:
			push_error("[GameLoopSystem] Invalid combat result: %s" % result)
			_transition_game_state(GameState.EXPLORATION)

	participants.clear()
	turn_order.clear()
	current_turn_index = 0
	_companion_turn_index = 0
	round_number = 0
	current_phase = TurnPhase.ROUND_START

	# Spike 2, punto 6 — limpiar estado de moral/refuerzos, no debe fugarse
	# a un combate siguiente
	_current_encounter = null
	_pending_fled.clear()
	_group_morale_base_hp = 0.0
	_group_morale_base_dirty = false
	_morale_broken = false
	_reinforcement_countdown_active = false
	_reinforcement_rounds_elapsed = 0
	_reinforcement_spawned = false

	_pending_request_id = -1
	_player_downed_announced = false

	EventBus.emit_signal("combat_ended", result)
	_pending_victory_scene_id = ""


## IA-0b — Segundos de espera de presentación ya escalados. Todas las esperas del
## combate pasan por aquí: create_timer(GameLoop.presentation_delay(x)).
func presentation_delay(seconds: float) -> float:
	return maxf(0.0, seconds) * maxf(0.0, presentation_time_scale)


func is_in_combat() -> bool:
	return current_game_state == GameState.COMBAT_ACTIVE

## Retorna enemigos vivos (excluye jugador y companions)
func get_active_enemies() -> Array[String]:
	var party := get_node_or_null("/root/Party")
	var party_ids: Array[String] = []
	if party:
		party_ids = party.get_party_members()

	var result: Array[String] = []
	for id in turn_order:
		if id == PLAYER_ID:
			continue
		if party_ids.has(id):
			continue
		result.append(id)
	return result

## Grupo 4 — expone el encuentro activo (o null) para que la arena de
## combate lea background_path. Solo lectura: nadie fuera de GameLoopSystem
## debe modificar el recurso devuelto — moral y refuerzos lo consultan
## durante todo el combate.
func get_current_encounter() -> CombatEncounterDefinition:
	return _current_encounter

## Devuelve y vacía la escena narrativa pendiente tras una victoria.
func consume_pending_victory_scene() -> String:
	var scene_id := _pending_victory_scene_id
	_pending_victory_scene_id = ""
	return scene_id

func get_current_phase() -> TurnPhase:
	return current_phase

func get_state() -> Dictionary:
	return {
		"game_state": GameState.keys()[current_game_state],
		"turn_phase": TurnPhase.keys()[current_phase],
		"round_number": round_number,
		"participants": participants.duplicate(),
		"turn_order": turn_order.duplicate(),
		"current_turn_index": current_turn_index
	}


## Spike 2, punto 6 — activa el contador de refuerzos si coincide con el
## reinforcement_trigger del encuentro activo. Cualquier sistema puede
## llamarlo (una skill, un futuro outcome narrativo, un world object...) —
## este método no sabe nada de quién lo dispara ni por qué.
func trigger_combat_event(event_name: String) -> void:
	if not is_in_combat() or not _current_encounter:
		return
	if _current_encounter.reinforcement_trigger.is_empty():
		return
	if _current_encounter.reinforcement_trigger != event_name:
		return
	if _reinforcement_countdown_active or _reinforcement_spawned:
		return

	_reinforcement_countdown_active = true
	_reinforcement_rounds_elapsed = 0
	print("[GameLoopSystem] 🆘 Evento '%s' disparado — contador de refuerzos activado (%d asaltos)" % [
		event_name, _current_encounter.reinforcement_delay_rounds
	])


## Spike 2, punto 6 — adjunta (o sustituye) el CombatEncounterDefinition de
## un combate YA EN MARCHA. Pensado para caminos que arrancan combate sin
## pasar por el parámetro de start_combat() — hoy, ExplorationController —
## y para pruebas, sin tener que tocar ese fichero. Recalcula el HP base de
## moral sobre los enemigos activos EN ESTE MOMENTO, no sobre los que había
## al llamar a start_combat().
func configure_active_encounter(encounter: CombatEncounterDefinition) -> void:
	if not is_in_combat():
		push_warning("[GameLoopSystem] configure_active_encounter ignorado: no hay combate activo")
		return
 
	_current_encounter = encounter
	_morale_broken = false
	_group_morale_base_dirty = false
	_reinforcement_rounds_elapsed = 0
	_reinforcement_spawned = false
	_reinforcement_countdown_active = (
		encounter.reinforcement_trigger.is_empty()
		and not encounter.reinforcement_enemy_ids.is_empty()
	)
 
	_group_morale_base_hp = 0.0
	if encounter.morale_threshold_pct > 0.0:
		for enemy_id in get_active_enemies():
			var state = Resources.get_resource_state(enemy_id, "health")
			if state:
				_group_morale_base_hp += state.max_effective
 
	print("[GameLoopSystem] 🧪 Encounter configurado sobre combate en marcha: moral %.0f%%, HP base %.1f, refuerzos %s" % [
		encounter.morale_threshold_pct,
		_group_morale_base_hp,
		"contador inmediato" if _reinforcement_countdown_active else "esperando trigger o sin refuerzos"
	])
 
	# Spike 3, Grupo B — sorpresa. Ver nota en start_combat(): esta es la
	# ruta que ejercita tu prueba con companion (encounter adjuntado tras
	# arrancar combate vía ExplorationController).
	_apply_surprise(encounter)

## Spike 3, Grupo B — sorpresa. Compartido entre start_combat() (encounter
## conocido desde el principio) y configure_active_encounter() (encounter
## adjuntado a un combate ya en marcha — ExplorationController, o pruebas).
## Usa get_active_enemies() en vez de recibir enemy_ids por parámetro para
## que el mismo código sirva desde cualquiera de los dos sitios.
##
## No toca turn_order ni TurnPhase — ver el campo surprise_favors en
## CombatEncounterDefinition para la explicación de por qué reordenar
## iniciativa no serviría de nada aquí. El bando perjudicado pierde su
## primer intento de acción vía el buff "staggered" ya existente en
## CombatSystem, y opcionalmente recibe "vulnerable" si
## surprise_vulnerable_pct > 0.0.
##
## turns_left asimétrico: el buff "turn" expira en el propio turno de quien
## lo lleva, no en el de quien le ataca. Jugador/companions actúan ANTES
## que los enemigos cada ronda → si son ellos los sorprendidos, su propio
## tick llegaría antes de que los enemigos lleguen a golpear, así que
## necesitan sobrevivir un tick extra (2). Los enemigos actúan al final →
## su propio tick ya llega después de haber sido atacados (1 basta).
func _apply_surprise(encounter: CombatEncounterDefinition) -> void:
	if encounter.surprise_favors.is_empty():
		return
 
	var party := get_node_or_null("/root/Party")
	var party_side: Array[String] = [PLAYER_ID]
	if party:
		party_side.append_array(party.get_active_members())
 
	var disadvantaged: Array[String] = (
		get_active_enemies() if encounter.surprise_favors == "party" else party_side
	)
	var vulnerable_turns: int = 2 if encounter.surprise_favors == "enemies" else 1
 
	for id in disadvantaged:
		Combat.apply_buff(id, {"buff_type": "staggered", "expires_on": "use"})
		if encounter.surprise_vulnerable_pct > 0.0:
			Combat.apply_buff(id, {
				"buff_type": "vulnerable",
				"value": encounter.surprise_vulnerable_pct,
				"expires_on": "turn",
				"turns_left": vulnerable_turns
			})
 
	print("[GameLoopSystem] 🫣 Surprise: favors '%s' — staggered %s (vulnerable %.0f%%, %d turns)" % [
		encounter.surprise_favors, str(disadvantaged),
		encounter.surprise_vulnerable_pct, vulnerable_turns
	])

# ============================================
# SISTEMA DE INICIATIVA
# ============================================

func _calculate_initiative() -> void:
	var initiatives: Array[Dictionary] = []

	for participant_id in participants:
		var initiative_value = AttributeResolver.resolve(participant_id, "initiative", {})
		if initiative_value == 0.0:
			push_warning("[GameLoopSystem] Initiative is 0 for %s - using default 10" % participant_id)
			initiative_value = 10.0
		initiatives.append({ "id": participant_id, "initiative": initiative_value })
		print("[GameLoopSystem] %s initiative: %.1f" % [participant_id, initiative_value])

	initiatives.sort_custom(func(a, b): return a.initiative > b.initiative or (a.initiative == b.initiative and a.id < b.id))

	turn_order.clear()
	for entry in initiatives:
		turn_order.append(entry.id)

	print("[GameLoopSystem] 📋 Turn order: %s" % str(turn_order))


# ============================================
# GESTIÓN DE RONDAS Y TURNOS
# ============================================

func _start_new_round() -> void:
	round_number += 1
	current_turn_index = 0
	_companion_turn_index = 0

	print("[GameLoopSystem] 🔄 Round %d started" % round_number)
	_apply_round_regen()
	if current_phase != TurnPhase.ROUND_START:
		_transition_to_phase(TurnPhase.ROUND_START)
	EventBus.emit_signal("round_started", round_number)

	# Spike 2, punto 6 — avanzar el contador de refuerzos una vez por ronda
	_advance_reinforcement_countdown()

	_start_player_turn()


## IA-0b — Recuperación fija por ronda (combat_regen_per_round de cada
## ResourceDefinition) para los participantes en pie. Se aplica al empezar cada
## ronda EXCEPTO la primera, antes de emitir round_started (el HUD ya ve el valor
## final). Los caídos (jugador/companions a 0 PV) no recuperan; un refuerzo aún no
## registrado en ResourceSystem se omite sin ruido.
func _apply_round_regen() -> void:
	if round_number <= 1:
		return
	for participant_id in participants:
		if not Resources.has_entity(participant_id):
			continue
		if Resources.get_resource_amount(participant_id, "health") <= 0.0:
			continue
		var gained: Dictionary = Resources.apply_combat_round_regen(participant_id)
		if not gained.is_empty():
			print("[GameLoopSystem] 🔋 Ronda %d: %s recupera %s" % [round_number, participant_id, str(gained)])


## Spike 2, punto 6 — avanza el contador de refuerzos (si está activo) y
## los spawnea al cumplirse reinforcement_delay_rounds. Se llama una vez
## por ronda, desde _start_new_round().
func _advance_reinforcement_countdown() -> void:
	if not _current_encounter or not _reinforcement_countdown_active or _reinforcement_spawned:
		return

	_reinforcement_rounds_elapsed += 1
	print("[GameLoopSystem] 🆘 Refuerzos: %d/%d asaltos" % [
		_reinforcement_rounds_elapsed, _current_encounter.reinforcement_delay_rounds
	])

	if _reinforcement_rounds_elapsed >= _current_encounter.reinforcement_delay_rounds:
		_spawn_reinforcements()


## Spike 2, punto 6 — añade los refuerzos definidos por el encuentro activo
## a participants/turn_order (al final: llegan a tiempo para la siguiente
## ronda, nunca a mitad de la actual) y emite reinforcement_spawned por
## cada uno para que la escena de combate instancie el nodo visual.
func _spawn_reinforcements() -> void:
	if not _current_encounter or _reinforcement_spawned:
		return

	_reinforcement_spawned = true
	_reinforcement_countdown_active = false

	for enemy_id in _current_encounter.reinforcement_enemy_ids:
		participants.append(enemy_id)
		turn_order.append(enemy_id)
		EventBus.reinforcement_spawned.emit(enemy_id, _current_encounter.reinforcement_definition_id)

	# Spike 3, Grupo A — moral con base dinámica: no recalculamos aquí mismo
	# (el refuerzo puede no estar registrado todavía en ResourceSystem — su
	# registro lo hace la escena en respuesta a reinforcement_spawned, fuera
	# de nuestro control). Marcamos la base como pendiente; se recalcula en
	# la siguiente llamada a _check_group_morale(), que solo ocurre cuando
	# muere alguien — tiempo de sobra para que el refuerzo ya esté registrado.
	if _current_encounter.morale_threshold_pct > 0.0:
		_group_morale_base_dirty = true

	print("[GameLoopSystem] 🆘 Reinforcements arrived: %s" % str(_current_encounter.reinforcement_enemy_ids))


## Spike 2, punto 6 — si hay moral de grupo activa y el HP total restante
## de los enemigos vivos cae al umbral o menos, los saca a todos de
## participants/turn_order de golpe (mismo mecanismo que una muerte, pero
## sin loot ni animación de muerte) y emite enemy_group_fled. Se llama al
## principio de _check_combat_conditions(), así que si huyen todos, el
## chequeo de victoria que sigue justo después lo detecta gratis.
func _check_group_morale() -> void:
	if not _current_encounter or _current_encounter.morale_threshold_pct <= 0.0:
		return
	if _morale_broken:
		return
	if _group_morale_base_hp <= 0.0 and not _group_morale_base_dirty:
		return  # no se pudo calcular al iniciar combate — no evaluamos

	var active_enemies: Array[String] = get_active_enemies()
	if active_enemies.is_empty():
		return

	var current_total_hp: float = 0.0
	for enemy_id in active_enemies:
		current_total_hp += maxf(0.0, Resources.get_resource_amount(enemy_id, "health"))

	# Spike 3, Grupo A — base dinámica: si ha llegado un refuerzo desde la
	# última evaluación, la base pasa a ser el HP actual total DE ESTE
	# MOMENTO (supervivientes + refuerzo recién llegado). Un refuerzo recién
	# spawneado tiene HP actual == HP máximo, así que esto es exactamente
	# "HP actual de supervivientes + HP máximo del refuerzo" sin tener que
	# resolverlo por separado — reutiliza el mismo current_total_hp de abajo.
	if _group_morale_base_dirty:
		_group_morale_base_hp = current_total_hp
		_group_morale_base_dirty = false
		print("[GameLoopSystem] 🏳️ Base de moral recalculada tras refuerzo: %.1f" % _group_morale_base_hp)

	var current_pct: float = (current_total_hp / _group_morale_base_hp) * 100.0

	if current_pct <= _current_encounter.morale_threshold_pct:
		_morale_broken = true
		var fled: Array[String] = active_enemies.duplicate()

		for enemy_id in fled:
			participants.erase(enemy_id)
			turn_order.erase(enemy_id)

		print("[GameLoopSystem] 🏃 Group morale broken (%.1f%% HP left, threshold %.0f%%) — fleeing: %s" % [
			current_pct, _current_encounter.morale_threshold_pct, str(fled)
		])
		EventBus.enemy_group_fled.emit(fled)


func _start_player_turn() -> void:
	_transition_to_phase(TurnPhase.PLAYER_TURN_START)
	await get_tree().process_frame

	if _is_player_incapacitated():
		print("[GameLoopSystem] Player incapacitated — skipping to PLAYER_INCAPACITATED")
		_transition_to_phase(TurnPhase.PLAYER_INCAPACITATED)
		if not _check_combat_conditions():
			var party: Node = get_node_or_null("/root/Party")
			if party and party.has_companions():
				_start_companion_turns()
			else:
				_start_enemy_turns()
		return

	EventBus.emit_signal("player_turn_started")
	# El combate puede terminar DENTRO de la señal (p. ej. huida resuelta al inicio
	# del turno): no seguir con el turno ni transicionar de fase.
	if current_game_state != GameState.COMBAT_ACTIVE:
		return
	print("[GameLoopSystem] 👤 Player turn started")
	_transition_to_phase(TurnPhase.PLAYER_ACTION_SELECT)

func _end_player_turn() -> void:
	print("[GameLoopSystem] Player turn ended")

	if _check_combat_conditions():
		return

	# Iniciar turno de companions si los hay
	var party := get_node_or_null("/root/Party")
	if party and party.has_companions():
		_start_companion_turns()
	else:
		_start_enemy_turns()


## Inicia la secuencia de turnos de companions
func _start_companion_turns() -> void:
	_companion_turn_index = 0
	_transition_to_phase(TurnPhase.COMPANION_ACTION_RESOLVE)
	print("[GameLoopSystem] 🤝 Companion turns started")
	_process_next_companion()


## Procesa el siguiente companion activo en el grupo
func _process_next_companion() -> void:
	var party := get_node_or_null("/root/Party")
	if not party:
		_start_enemy_turns()
		return
 
	var active_companions: Array[String] = party.get_active_members()
 
	if _companion_turn_index >= active_companions.size():
		# Todos los companions actuaron → turno enemigos
		_start_enemy_turns()
		return
 
	var companion_id: String = active_companions[_companion_turn_index]
	print("[GameLoopSystem] 🤝 Companion turn [%d/%d]: %s" % [
		_companion_turn_index + 1, active_companions.size(), companion_id
	])
 
	_current_acting_entity = companion_id
	EventBus.companion_turn_started.emit(companion_id)
	# CompanionAI escucha y emitirá player_action_requested o companion_action_completed

func _start_enemy_turns() -> void:
	_transition_to_phase(TurnPhase.ENEMY_TURN_START)
	print("[GameLoopSystem] 👹 Enemy turns started")
	current_turn_index = 0
	_process_next_enemy()

func _process_next_enemy() -> void:
	var enemies := get_active_enemies()
 
	if current_turn_index >= enemies.size():
		_end_turn()
		return
 
	var enemy_id := enemies[current_turn_index]
	print("[GameLoopSystem] Processing enemy [%d/%d]: %s" % [
		current_turn_index + 1, enemies.size(), enemy_id
	])
 
	_current_acting_entity = enemy_id
	_transition_to_phase(TurnPhase.ENEMY_ACTION_RESOLVE)
	EventBus.emit_signal("enemy_turn_started", enemy_id)

func _end_turn() -> void:
	if not _transition_to_phase(TurnPhase.TURN_END):
		# Llamada duplicada/tardía mientras el cierre de ronda anterior aún
		# está en curso (current_phase ya en ROUND_END) — no reemitir
		# turn_ended, no volver a llamar a _end_round().
		push_warning("[GameLoopSystem] _end_turn() ignorado: transición a TURN_END rechazada (fase actual: %s)" % TurnPhase.keys()[current_phase])
		return
	EventBus.emit_signal("turn_ended")
	print("[GameLoopSystem] Turn ended")
	_end_round()

func _end_round() -> void:
	if not _transition_to_phase(TurnPhase.ROUND_END):
		push_warning("[GameLoopSystem] _end_round() ignorado: transición a ROUND_END rechazada (fase actual: %s)" % TurnPhase.keys()[current_phase])
		return
	EventBus.emit_signal("round_ended", round_number)
	print("[GameLoopSystem] Round %d ended" % round_number)
 
	await get_tree().create_timer(presentation_delay(ROUND_END_PAUSE)).timeout
	_start_new_round()

# ============================================
# CALLBACKS DE EVENTOS
# ============================================

func end_player_turn_from_special_action() -> void:
	if current_phase != TurnPhase.PLAYER_ACTION_SELECT:
		push_warning("[GameLoopSystem] end_player_turn_from_special_action: wrong phase (%s)" % TurnPhase.keys()[current_phase])
		return

	print("[GameLoopSystem] Special action consumed player turn")
	_transition_to_phase(TurnPhase.PLAYER_ACTION_RESOLVE)

	if not _check_combat_conditions():
		_end_player_turn()


## ¿La respuesta corresponde a la petición en curso? Una respuesta sin request_id
## (acciones especiales, saltos de turno) se acepta; una con un id ajeno se descarta.
func _is_current_request(result: Dictionary) -> bool:
	var rid: int = int(result.get("request_id", -1))
	if rid == -1 or _pending_request_id == -1 or rid == _pending_request_id:
		return true
	push_warning("[GameLoopSystem] Respuesta ignorada: request_id %d no coincide con %d" % [rid, _pending_request_id])
	return false


func _on_combat_action_requested(action_data: Dictionary) -> void:
	var actor: String = action_data.get("actor", "")

	# Companions usan la misma señal — rutar a la fase correcta
	var party: Node = get_node_or_null("/root/Party")
	var is_companion: bool = party != null and party.is_in_party(actor)

	if actor == PLAYER_ID:
		if current_phase != TurnPhase.PLAYER_ACTION_SELECT:
			push_warning("[GameLoopSystem] Player action ignored: wrong phase (%s)" % TurnPhase.keys()[current_phase])
			return
		print("[GameLoopSystem] Player action received: %s" % action_data.get("skill_id", "unknown"))
		_transition_to_phase(TurnPhase.PLAYER_ACTION_RESOLVE)

	elif is_companion:
		if current_phase != TurnPhase.COMPANION_ACTION_RESOLVE:
			push_warning("[GameLoopSystem] Companion action ignored: wrong phase (%s)" % TurnPhase.keys()[current_phase])
			return
		print("[GameLoopSystem] Companion action received: %s from %s" % [action_data.get("skill_id", "unknown"), actor])

	else:
		# Enemigo
		if current_phase != TurnPhase.ENEMY_ACTION_RESOLVE:
			push_warning("[GameLoopSystem] Enemy action ignored: wrong phase (%s)" % TurnPhase.keys()[current_phase])
			return
		print("[GameLoopSystem] Enemy action received: %s from %s" % [action_data.get("skill_id", "unknown"), actor])

	_pending_request_id = int(action_data.get("request_id", -1))
	EventBus.emit_signal("execute_combat_action", action_data)


func _on_player_action_completed(result: Dictionary) -> void:
	if current_phase != TurnPhase.PLAYER_ACTION_RESOLVE:
		return
	if not _is_current_request(result):
		return

	print("[GameLoopSystem] Player action completed")

	if not _check_combat_conditions():
		_end_player_turn()


## Callback: una acción pedida no pudo ejecutarse (código de motivo, spec 6).
## Solo gestiona al jugador: devuelve la fase a PLAYER_ACTION_SELECT para que pueda
## elegir otra acción. Los fallos de enemigos y companions los gestionará la IA
## (reintento con candidatas nuevas, IA-1 en adelante).
func _on_combat_action_failed(actor_id: String, reason: String, request_id: int) -> void:
	if not is_in_combat():
		return
	if not _is_current_request({"request_id": request_id}):
		return
	# DISARMED consume el turno: lo cierra combat_action_completed.
	# IA-0c: INVALID_TARGET de un actor que no es el jugador también lo cierra
	# combat_action_completed (skipped), igual que DISARMED.
	if reason == "INVALID_TARGET" and actor_id != PLAYER_ID:
		return
	if reason == "DISARMED":
		return
	if actor_id != PLAYER_ID:
		# IA-1c — el fallo de un actor de IA lo gestiona AIActionRequester (reintento, reserva o
		# skipped); GameLoop avanza con el combat_action_completed que acabe emitiéndose.
		return
	if current_phase != TurnPhase.PLAYER_ACTION_RESOLVE:
		return
	print("[GameLoopSystem] Player action failed (%s) — back to PLAYER_ACTION_SELECT" % reason)
	_pending_request_id = -1
	_transition_to_phase(TurnPhase.PLAYER_ACTION_SELECT)


## Callback: acción de combate completada (jugador, companion o enemigo)
func _on_combat_action_completed(result: Dictionary) -> void:
	var actor: String = result.get("actor", "")
	if not _is_current_request(result):
		return
 
	if current_phase == TurnPhase.COMPANION_ACTION_RESOLVE:
		if actor != _current_acting_entity:
			push_warning("[GameLoopSystem] combat_action_completed ignorado: actor '%s' no coincide con el companion en turno ('%s')" % [actor, _current_acting_entity])
			return
		# Acción de companion completada — continuar con el siguiente
		print("[GameLoopSystem] Companion action completed via combat_action_completed")
		if _check_combat_conditions():
			return
		_companion_turn_index += 1
		await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
		_process_next_companion()
 
	elif current_phase == TurnPhase.ENEMY_ACTION_RESOLVE:
		if actor != _current_acting_entity:
			push_warning("[GameLoopSystem] combat_action_completed ignorado: actor '%s' no coincide con el enemigo en turno ('%s')" % [actor, _current_acting_entity])
			return
		print("[GameLoopSystem] Enemy action completed")
		_retire_fled()
		if _check_combat_conditions():
			return
		current_turn_index += 1
		await get_tree().create_timer(presentation_delay(enemy_turn_delay)).timeout
		_process_next_enemy()

## Callback específico de companions (cuando skipean su turno)
func _on_companion_action_completed(companion_id: String, _result: Dictionary) -> void:
	if current_phase != TurnPhase.COMPANION_ACTION_RESOLVE:
		return

	print("[GameLoopSystem] Companion '%s' action completed (direct)" % companion_id)

	if _check_combat_conditions():
		return

	_companion_turn_index += 1
	await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
	_process_next_companion()


## IA-0c — Un enemigo huye por su cuenta (efecto FLEE). Solo anota: la retirada se aplaza
## hasta cerrar la acción en curso (_retire_fled).
func _on_enemy_fled(enemy_id: String) -> void:
	if not is_in_combat():
		return
	if not _pending_fled.has(enemy_id):
		_pending_fled.append(enemy_id)


## IA-0c — Retira de participants/turn_order a los enemigos que han huido, al cerrar la
## acción en curso. Corrige current_turn_index: si el que huye está en la posición actual
## o antes, el siguiente enemigo ocupa su sitio y el `+= 1` posterior se lo saltaría.
## No emite señal propia (enemy_fled ya la emitió Combat) y la victoria se reevalúa en
## el _check_combat_conditions() que sigue: sin ese enemigo en turn_order, cuenta como inactivo.
func _retire_fled() -> void:
	if _pending_fled.is_empty():
		return
	var enemies_before: Array[String] = get_active_enemies()
	for enemy_id in _pending_fled:
		var position: int = enemies_before.find(enemy_id)
		participants.erase(enemy_id)
		turn_order.erase(enemy_id)
		if position != -1 and position <= current_turn_index:
			current_turn_index -= 1
		print("[GameLoopSystem] 🏃 %s retirado del combate (huida)" % enemy_id)
	_pending_fled.clear()


func _on_character_died(character_id: String) -> void:
	print("[GameLoopSystem] 💀 Character died: %s" % character_id)

	var party: Node = get_node_or_null("/root/Party")

	# Companion incapacitado
	if party and party.is_in_party(character_id):
		party.set_incapacitated(character_id)
		_check_combat_conditions()
		return

	# Jugador incapacitado
	if character_id == PLAYER_ID:
		_incapacitate_player()
		# NO borrar de turn_order — _start_player_turn lo saltará
		if _check_combat_conditions():
			return
		# Last stand activo — deshabilitar input del jugador
		EventBus.emit_signal("turn_phase_changed", TurnPhase.ENEMY_TURN_START)
		return

	# Enemigo muerto
	participants.erase(character_id)
	turn_order.erase(character_id)
	_check_combat_conditions()

# ============================================
# DETECCIÓN DE CONDICIONES DE COMBATE
# ============================================

## PATCH game_loop_system.gd — Last Stand
##
## Reemplaza SOLO la función _check_combat_conditions().
## El resto del archivo no cambia.

func _check_combat_conditions() -> bool:
	# Spike 2, punto 6 — moral de grupo: puede vaciar active_enemies antes
	# de que se evalúe la victoria, de forma que una huida masiva del
	# último grupo de enemigos se detecta como victoria sin lógica extra.
	_check_group_morale()

	# ── Victoria: todos los enemigos muertos ──────────────────────────────────
	var active_enemies: Array[String] = get_active_enemies()
	if active_enemies.is_empty():
		if current_game_state == GameState.COMBAT_ACTIVE:
			print("[GameLoopSystem] All enemies defeated!")
			_resolve_last_stand_victory()
		return true

	# ── Jugador a 0 HP ────────────────────────────────────────────────────────
	var player_hp: float = Resources.get_resource_amount(PLAYER_ID, "health")
	if player_hp <= 0 and not _player_downed_announced:
		_incapacitate_player()
		# Si hay companions activos → last stand, el combate continúa
		var party: Node = get_node_or_null("/root/Party")
		if party and not party.all_incapacitated() and party.has_companions():
			print("[GameLoopSystem] ⚔️ LAST STAND — companions fight on!")
			return false  # combate continúa
		# Sin companions activos → derrota
		if current_game_state == GameState.COMBAT_ACTIVE:
			print("[GameLoopSystem] Player defeated with no active companions!")
			end_combat("defeat")
		return true

	# ── Todos los aliados caídos (jugador + companions) ───────────────────────
	var all_party: Node = get_node_or_null("/root/Party")
	if _is_player_incapacitated():
		var all_companions_down: bool = not all_party or not all_party.has_companions() or all_party.all_incapacitated()
		if all_companions_down:
			if current_game_state == GameState.COMBAT_ACTIVE:
				print("[GameLoopSystem] All allies defeated — permanent defeat!")
				end_combat("defeat")
			return true

	return false


## Marca al jugador como incapacitado sin usar PartyManager
## (el jugador no es un companion, tiene su propio estado).
func _incapacitate_player() -> void:
	if _player_downed_announced:
		return  # Ya anunciado en este combate
	_player_downed_announced = true
	print("[GameLoopSystem] 💀 Player incapacitated — last stand begins")
	Narrative.set_flag("flag.player_downed")
	EventBus.player_incapacitated.emit()

## ¿Está el jugador incapacitado en este combate?
func _is_player_incapacitated() -> bool:
	return Resources.get_resource_amount(PLAYER_ID, "health") <= 0.0


## Resuelve el final de un last stand victorioso.
## Si el jugador estaba incapacitado, lo recupera con 1 HP.
func _resolve_last_stand_victory() -> void:
	if _is_player_incapacitated():
		# Recuperar jugador con 1 HP — los companions le salvaron
		Resources.set_resource(PLAYER_ID, "health", 1.0)
		# Limpiar flag de incapacitación
		Narrative.clear_flag("flag.player_downed")
		print("[GameLoopSystem] ✨ Player rescued by companions — revived with 1 HP")
		EventBus.emit_signal("player_rescued_by_companions")
	end_combat("victory")

func _all_enemies_dead() -> bool:
	return get_active_enemies().is_empty()

func _check_victory_condition() -> void:
	if _all_enemies_dead():
		end_combat("victory")


# ============================================
# SISTEMA DE TRANSICIONES
# ============================================

func _transition_game_state(new_state: GameState) -> void:
	if current_game_state == new_state:
		return
	var old_state := current_game_state
	previous_game_state = old_state
	current_game_state = new_state
	# IA-0b — la regeneración continua se suspende mientras dura COMBAT_ACTIVE y se
	# reanuda al salir por CUALQUIER camino (victoria, derrota, huida, cambio directo).
	# Va ANTES de emitir game_state_changed para que los oyentes ya la vean en su sitio.
	if new_state == GameState.COMBAT_ACTIVE:
		Resources.set_regen_suspended(true)
	elif old_state == GameState.COMBAT_ACTIVE:
		Resources.set_regen_suspended(false)

	EventBus.emit_signal("game_state_changed", new_state)
	print("[GameLoopSystem] State: %s → %s" % [
		GameState.keys()[old_state],
		GameState.keys()[new_state]
	])


func _can_transition_state(from: GameState, to: GameState) -> bool:
	if not from in VALID_STATE_TRANSITIONS:
		return false
	return to in VALID_STATE_TRANSITIONS[from]

func _transition_to_phase(new_phase: TurnPhase) -> bool:
	if _is_processing:
		push_warning("[GameLoopSystem] Transition blocked: already processing")
		return false
 
	if not _can_transition(current_phase, new_phase):
		push_error("[GameLoopSystem] Invalid transition: %s → %s" % [
			TurnPhase.keys()[current_phase],
			TurnPhase.keys()[new_phase]
		])
		return false
 
	var old_phase := current_phase
	current_phase = new_phase
	EventBus.emit_signal("turn_phase_changed", new_phase)
	print("[GameLoopSystem] Phase: %s → %s" % [
		TurnPhase.keys()[old_phase],
		TurnPhase.keys()[new_phase]
	])
	return true

func _can_transition(from: TurnPhase, to: TurnPhase) -> bool:
	var valid_transitions := {
		TurnPhase.ROUND_START:              [TurnPhase.PLAYER_TURN_START],
		TurnPhase.PLAYER_TURN_START:        [TurnPhase.PLAYER_ACTION_SELECT, TurnPhase.PLAYER_INCAPACITATED],
		TurnPhase.PLAYER_ACTION_SELECT:     [TurnPhase.PLAYER_ACTION_RESOLVE],
		TurnPhase.PLAYER_ACTION_RESOLVE:    [TurnPhase.PLAYER_ACTION_SELECT, TurnPhase.COMPANION_ACTION_RESOLVE, TurnPhase.ENEMY_TURN_START],
		TurnPhase.PLAYER_INCAPACITATED:     [TurnPhase.COMPANION_ACTION_RESOLVE, TurnPhase.ENEMY_TURN_START],
		TurnPhase.COMPANION_ACTION_RESOLVE: [TurnPhase.COMPANION_ACTION_RESOLVE, TurnPhase.ENEMY_TURN_START],
		TurnPhase.ENEMY_TURN_START:         [TurnPhase.ENEMY_ACTION_RESOLVE],
		TurnPhase.ENEMY_ACTION_RESOLVE:     [TurnPhase.ENEMY_ACTION_RESOLVE, TurnPhase.TURN_END],
		TurnPhase.TURN_END:                 [TurnPhase.ROUND_END],
		TurnPhase.ROUND_END:                [TurnPhase.ROUND_START]
	}
	if not from in valid_transitions:
		return false
	return to in valid_transitions[from]

# ============================================
# DEBUG
# ============================================

func debug_print_state() -> void:
	print("=".repeat(60))
	print("[GameLoopSystem] Current State:")
	print("  Game State: %s" % GameState.keys()[current_game_state])
	print("  Turn Phase: %s" % TurnPhase.keys()[current_phase])
	print("  Round: %d" % round_number)
	print("  Participants: %s" % str(participants))
	print("  Turn Order: %s" % str(turn_order))
	print("  Current Index: %d" % current_turn_index)
	var party := get_node_or_null("/root/Party")
	if party:
		print("  Party: %s" % str(party.get_party_members()))
	print("=".repeat(60))
