class_name CombatArenaViewModel
extends Node

## CombatArenaViewModel — Estado de la arena de combate de producción
##
## Compone al CombatHudViewModel ya existente (menú de 8 acciones del
## jugador, sin cambios) con el estado nuevo: fichas de party/enemigos
## y log narrado. Mismo contrato MVVM de siempre — hijo de la View,
## signal changed(reason) única, sin lógica de combate propia (todo
## dato ya viene resuelto desde CombatSystem/EventBus).
##
## Razones de changed():
##   "tokens"       → refrescar fichas (HP/EN/turno/objetivo)
##   "log_entry"    → una línea nueva en log_entries (la View hace append)
##   "feedback"     → número o aviso flotante en last_feedback (Spike 25b)
##   "background"   → fondo del encuentro resuelto (Grupo 4)
##   "summary"      → combate terminado: enseñar `summary` (Spike 25d)
##   "combat_ended" → limpiar arena
##   "moved"        → un combatiente se ha desplazado: la View anima last_move (M-1B)
##   "move_mode"    → cambió el modo movimiento: casillas, cursor o disponibilidad (M-1B)
##   "range"        → cambió el alcance de referencia: casillas, texto o marcas en fichas (M-1C)

signal changed(reason: String)

const PLAYER_ID: String = "player"

## Skills que no pasan por SkillRoller — deciden su propia categoría de log.
## Calcado del criterio de SPECIAL_ACTIONS en player_combat_controller.gd,
## no duplicado con nombres propios.
const SPECIAL_SKILL_CATEGORY: Dictionary = {
	"skill.combat.dodge":  "DODGE",
	"skill.combat.defend": "DEFEND",
	"skill.combat.flee":   "FLEE",
}

## IA-4b — línea del registro según el estado de moral al que se entra.
const MORALE_LOG_KEYS: Dictionary = {
	&"SHAKEN": "LOG_MORALE_SHAKEN",
	&"BROKEN": "LOG_MORALE_BROKEN",
	&"STEADY": "LOG_MORALE_RECOVERED",
}

## IA-4b — línea del registro según el recurso recuperado por una skill SELF.
const RECOVER_LOG_KEYS: Dictionary = {
	"stamina": "LOG_RECOVER_STAMINA",
	"health":  "LOG_RECOVER_HEALTH",
}

## M-2B — línea del registro cuando una acción del protagonista falla por el tablero.
const FAILURE_LOG_KEYS: Dictionary = {
	"OUT_OF_RANGE":     "COMBAT_MSG_OUT_OF_RANGE",
	"NO_ATTACKER_CELL": "COMBAT_MSG_NO_ATTACKER_CELL",
}

## Pausa antes de enseñar el resumen (se escala con presentation_delay).
const SUMMARY_REVEAL_DELAY: float = 0.8

## Resumen del combate terminado, o null mientras se combate (Spike 25d).
var summary: CombatSummaryData = null

## true desde combat_result_ready: las fichas quedan como estaban al acabar.
var _ended: bool = false
var _improvements: Array[Dictionary] = []

## Asalto en curso (Spike 25c).
var round_number: int = 1

var _status_refresh_queued: bool = false

var combat_tokens: Array[CombatTokenData] = []
var log_entries: Array[LogEntryData] = []

## Último hecho visible recibido: {kind, entity_id, data}. La View lo lee al oír "feedback".
var last_feedback: Dictionary = {}

## Menú de 8 acciones del jugador — sin cambios respecto a la pantalla actual.
var action_menu: CombatHudViewModel = null

## IA-3b — Selector de orden del companion (señal changed propia, como action_menu).
var order: CombatOrderViewModel = null

## Grupo 4 — fondo ilustrado del encuentro activo, o null si el encuentro no
## define background_path (o no hay encuentro). La View decide qué hacer con
## null (fondo sólido); el ViewModel solo resuelve el dato.
var background_texture: Texture2D = null

## M-1B — Estado de vista del movimiento del protagonista. El núcleo (Combat) decide y ejecuta; esto
## solo dice qué enseñar. move_mode = el tablero resalta las casillas alcanzables y acepta clics
## y cursor; movement_available = hay puntos y es el momento de usarlos (botón activo).
var move_mode: bool = false
var reachable_cells: Array[Vector2i] = []
var movement_left: int = 0
var movement_available: bool = false
## Cursor de casilla (teclado o ratón). INVALID_CELL fuera del modo movimiento.
var cursor_cell: Vector2i = CombatBoardState.INVALID_CELL
## Último movimiento recibido: {entity_id, from, to, path, cost, duration}. La View lo lee al oír "moved".
var last_move: Dictionary = {}
## M-2A — Retenciones de presentación tomadas por animaciones en curso: { clave: true }.
var _move_holds: Dictionary = {}
## Puntos de movimiento del turno en curso (los que había al empezar). -1 hasta el primer turno propio.
var _movement_total: int = -1
## true desde player_turn_started hasta la primera vez que el turno llega a PLAYER_ACTION_SELECT:
## fija el total del turno. Una acción fallida que vuelve a SELECT no lo recalcula.
var _fresh_turn: bool = false

## M-1C — Alcance de referencia. Solo lectura: se calcula con Combat y no cambia ninguna acción
## ni el objetivo. range_skill_id vacío = no se enseña nada.
var range_skill_id: String = ""
var range_value: int = 0
var range_area: Array[Vector2i] = []
var range_enforced: bool = false
## Slot de ataque bajo el ratón ("" = ninguno) y tecla combat_show_range activada.
var _range_hover_slot: String = ""
var _range_pinned: bool = false

## M-1A — Columnas y filas del tablero (las da Combat). La View se configura con este valor:
## no consulta a Combat.
var board_size: Vector2i = Vector2i.ZERO

# ============================================
# CICLO DE VIDA
# ============================================

func _ready() -> void:
	board_size = Combat.get_board_size()
	action_menu = CombatHudViewModel.new()
	action_menu.name = "ActionMenu"
	add_child(action_menu)

	order = CombatOrderViewModel.new()
	order.name = "Order"
	add_child(order)

	EventBus.combat_started.connect(_on_combat_started)
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.combat_result_ready.connect(_on_combat_result_ready)
	EventBus.skill_improved.connect(_on_skill_improved)
	Resources.resource_changed.connect(_on_resource_changed)  # NO EventBus.resource_changed — ResourceSystem no lo reenvía (ver nota en _on_resource_changed)
	EventBus.character_died.connect(_on_character_died)
	# M-2R — un caído deja su casilla libre y se levanta en otra: la visibilidad de los cadáveres
	# se deriva aquí (V5) y llega a la vista por changed("tokens").
	EventBus.combatant_fell.connect(_on_combatant_fell)
	EventBus.combatant_stood_up.connect(_on_combatant_stood_up)

	EventBus.player_turn_started.connect(_on_player_turn_started)
	EventBus.enemy_turn_started.connect(_on_enemy_turn_started)
	EventBus.companion_turn_started.connect(_on_companion_turn_started)
	EventBus.target_changed.connect(_on_target_changed)

	# M-1B — movimiento del protagonista
	EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
	EventBus.combatant_moved.connect(_on_combatant_moved)

	# Refuerzos a mitad de combate (enemigos) y rescates narrativos
	# (companions) — la arena no se reconstruye entera, solo añade la
	# ficha nueva a lo que ya hay.
	EventBus.companion_joined.connect(_on_companion_joined)
	EventBus.reinforcement_spawned.connect(_on_reinforcement_spawned)

	# ATTACK — todo lo que pasa por SkillRoller llega aquí ya resuelto
	# (entity_id, skill_id, target_id, result), result siempre trae
	# "roll_result" porque dodge/staggered/disarmed nunca llegan a este
	# punto (early-return en combat_system.gd antes de emitirla).
	EventBus.combat_action_executed.connect(_on_combat_action_executed)

	# STAGGERED / DISARMED / DODGE / skills SELF de IA — casos sin roll, solo por aquí.
	EventBus.combat_action_completed.connect(_on_combat_action_completed)
	EventBus.combat_action_failed.connect(_on_combat_action_failed)

	EventBus.combat_feedback.connect(_on_combat_feedback)

	# DEFEND del jugador — camino propio, nunca pasa por combat_action_*
	EventBus.defense_activated.connect(_on_defense_activated)
	EventBus.defense_expired.connect(_on_defense_expired)

	# FLEE — camino propio, resolución en el turno siguiente del jugador
	EventBus.escape_attempted.connect(_on_escape_attempted)
	EventBus.escape_succeeded.connect(_on_escape_succeeded)
	EventBus.escape_failed.connect(_on_escape_failed)

	# IA-4b — huida y moral de los enemigos
	EventBus.enemy_fled.connect(_on_enemy_fled)
	EventBus.enemy_morale_changed.connect(_on_enemy_morale_changed)

	# Spike 25c — asalto y estados alterados
	EventBus.round_started.connect(_on_round_started)
	EventBus.buff_applied.connect(_on_buff_applied)
	EventBus.buff_expired.connect(_on_buff_expired)

# ============================================
# CONSTRUCCIÓN DE FICHAS
# ============================================

func _on_combat_started(_participants: Array) -> void:
	combat_tokens.clear()
	log_entries.clear()
	round_number = 1
	summary = null
	_ended = false
	_improvements.clear()
	board_size = Combat.get_board_size()
	_reset_movement_state()
	_reset_range_state()

	combat_tokens.append(_build_token(PLAYER_ID, true))

	# get_party_members() y no get_active_members() a propósito: un
	# companion incapacitado sigue en la arena (visible a 0 PV), igual
	# que un enemigo muerto — get_active_members() lo ocultaría del todo.
	var party_node: Node = get_node_or_null("/root/Party")
	if party_node:
		for companion_id in party_node.get_party_members():
			combat_tokens.append(_build_token(companion_id, true))

	for enemy_id in GameLoop.get_active_enemies():
		var enemy_token: CombatTokenData = _build_token(enemy_id, false)
		_assign_label(enemy_token)
		combat_tokens.append(enemy_token)

	# Spike 8, Punto 5 — sincroniza el objetivo actual leyendo el estado
	# ya resuelto de PlayerCombatController, en vez de depender de que su
	# señal target_changed (auto-target al entrar en combate) llegue
	# DESPUÉS de que estas fichas existan. El orden de conexión a
	# combat_started entre nodos distintos no está garantizado — esto no
	# depende de él.
	var controller: Node = get_tree().get_first_node_in_group("player_combat_controller")
	if controller:
		var target_id: String = controller.get_current_target()
		if not target_id.is_empty():
			for token in combat_tokens:
				if not token.is_party:
					token.is_targeted = (token.entity_id == target_id)

	changed.emit("tokens")

	# Grupo 4 — diferido a propósito. combat_started sale de GameLoopSystem.start_combat()
	# (síncrono) con _current_encounter ya asignado, pero leerlo desde un oyente sería
	# depender del orden de conexión; al final del frame no hay duda posible.
	_resolve_background.call_deferred()


func _build_token(entity_id: String, is_party: bool) -> CombatTokenData:
	var data := CombatTokenData.new()
	data.entity_id = entity_id
	data.is_party = is_party
	data.is_current_turn = false
	data.is_targeted = false

	var hp_state: ResourceState = Resources.get_resource_state(entity_id, "health")
	data.hp_current = int(hp_state.current) if hp_state else 0
	data.hp_max = int(AttributeResolver.resolve(entity_id, "health_max"))
	data.is_defeated = hp_state != null and hp_state.current <= 0.0

	if is_party:
		var en_state: ResourceState = Resources.get_resource_state(entity_id, "stamina")
		data.stamina_current = int(en_state.current) if en_state else 0
		data.stamina_max = int(AttributeResolver.resolve(entity_id, "stamina_max"))
		data.display_initials = _initials_for(entity_id)
	else:
		data.type_icon = _resolve_type_icon(entity_id)

	data.full_name = _display_name(entity_id)
	data.hp_state = Combat.get_hp_state(entity_id)

	# M-1A — la casilla la decide Combat (combat_preparing, antes de combat_started); aquí solo
	# se copia. Sin casilla en pleno combate es un error de programación, no un estado normal.
	data.cell = Combat.get_cell(entity_id)
	if data.cell == CombatBoardState.INVALID_CELL and Combat.is_fallen(entity_id):
		data.cell = Combat.get_fall_cell(entity_id)   # M-2R: un caído se dibuja donde cayó
	elif data.cell == CombatBoardState.INVALID_CELL and GameLoop.is_in_combat() and not Combat.is_board_pending(entity_id):
		push_error("[CombatArenaViewModel] %s no tiene casilla en el tablero" % entity_id)

	# Grupo 4 — antes solo se resolvía para party: las fichas enemigas se
	# quedaban con el Color.WHITE por defecto de CombatTokenData, y un icono
	# de tipo claro sobre un círculo blanco no se ve.
	data.fill_color = _resolve_fill_color(entity_id)

	return data


## Companion que se une a la party a mitad de combate (ej. rescate
## narrativo). No reconstruye combat_tokens entero — solo añade, si no
## estaba ya (join_party podría dispararse fuera de combate también,
## sin que este listener deba hacer nada raro si _find_token ya lo tiene).
func _on_companion_joined(companion_id: String) -> void:
	if combat_tokens.is_empty():
		return  # sin combate activo, nada que añadir a la arena
	if _find_token(companion_id):
		return  # ya está — evita duplicar si se llama dos veces
	# M-1A — join_party emite en el acto: un frame de margen, como con los refuerzos, para que
	# Combat haya colocado al compañero antes de leer su casilla.
	await get_tree().process_frame
	if combat_tokens.is_empty() or _find_token(companion_id):
		return  # el combate acabó o se coló por otra vía durante ese frame
	combat_tokens.append(_build_token(companion_id, true))
	_refresh_corpses()
	changed.emit("tokens")


## GameLoopSystem emite esta señal en _spawn_reinforcements(), pero el
## propio registro en Characters/Resources lo hace la escena en OTRO
## listener aparte (comentario explícito en game_loop_system.gd: "fuera
## de control de GameLoopSystem") — el orden entre ambos listeners no
## está garantizado. Un frame de margen evita construir la ficha antes
## de que el personaje exista de verdad.
func _on_reinforcement_spawned(enemy_id: String, _definition_id: String) -> void:
	if combat_tokens.is_empty():
		return
	if _find_token(enemy_id):
		return
	await get_tree().process_frame
	if _find_token(enemy_id):
		return  # por si se coló por otra vía durante ese frame
	var token: CombatTokenData = _build_token(enemy_id, false)
	_assign_label(token)
	combat_tokens.append(token)
	_refresh_corpses()
	changed.emit("tokens")


## Inicial del nombre y número entre los enemigos con la misma inicial: G1, G2, L1…
## El nombre completo lleva el mismo rótulo para distinguirlos en la tarjeta y el registro.
func _assign_label(data: CombatTokenData) -> void:
	if data.full_name.is_empty():
		return
	var initial: String = data.full_name.left(1).to_upper()
	var number: int = 1
	for token in combat_tokens:
		if not token.is_party and token.label.left(1) == initial:
			number += 1
	data.label = "%s%d" % [initial, number]
	data.full_name = "%s (%s)" % [data.full_name, data.label]


func _initials_for(entity_id: String) -> String:
	var state: CharacterState = Characters.get_character_state(entity_id)
	if not state:
		return "??"
	var display_name: String = _resolve_name(state)
	if display_name.is_empty():
		return "??"
	var parts: PackedStringArray = display_name.split(" ", false)
	var initials: String = ""
	for part in parts:
		if not part.is_empty():
			initials += part[0]
		if initials.length() >= 3:
			break
	return initials.to_upper()

## Nombre elegido en Character Creation (jugador) si existe; si no,
## el nombre fijo de su CharacterDefinition (enemigos/companions).
func _resolve_name(state: CharacterState) -> String:
	if not state.character_name.is_empty():
		return state.character_name
	if state.definition and not state.definition.name_key.is_empty():
		return tr(state.definition.name_key)
	return ""

## Lee CharacterDefinition.token_color. Color.BLACK es el centinela de
## "sin asignar" (ver character_definition.gd) y cae al color neutro.
## Grupo 4: antes no se comprobaba el centinela — cualquier personaje sin
## token_color asignado salía con ficha negra en vez del color neutro.
func _resolve_fill_color(entity_id: String) -> Color:
	var state: CharacterState = Characters.get_character_state(entity_id)
	if state and state.definition:
		var custom_color = state.definition.get("token_color")
		if custom_color is Color and custom_color != Color.BLACK:
			return custom_color
	return UITokens.COLOR_TOKEN_FILL_DEFAULT


## Lee el icono de tipo desde CharacterDefinition.type_icon (Grupo 5,
## enemigos). null hasta que el .tres del enemigo tenga uno asignado —
## la ficha se queda sin icono en el centro, no un placeholder genérico.
func _resolve_type_icon(entity_id: String) -> Texture2D:
	var state: CharacterState = Characters.get_character_state(entity_id)
	if state and state.definition:
		var icon = state.definition.get("type_icon")
		if icon is Texture2D:
			return icon
	return null

# ============================================
# FONDO DE LA ARENA (Grupo 4)
# ============================================

## Lee background_path del encuentro activo. Solo se resuelve al empezar el
## combate: configure_active_encounter() puede sustituir el encuentro a
## mitad de combate sin emitir ninguna señal, así que un fondo definido por
## esa vía no se mostraría (limitación conocida; ningún contenido lo usa hoy).
func _resolve_background() -> void:
	background_texture = null

	var encounter: CombatEncounterDefinition = GameLoop.get_current_encounter()
	if encounter and not encounter.background_path.is_empty():
		if ResourceLoader.exists(encounter.background_path):
			background_texture = load(encounter.background_path) as Texture2D
		else:
			push_warning("[CombatArenaViewModel] background_path no existe: %s" % encounter.background_path)

	changed.emit("background")

# ============================================
# TURNO Y OBJETIVO
# ============================================

func _on_player_turn_started() -> void:
	_fresh_turn = true
	_set_current_turn(PLAYER_ID)


func _on_enemy_turn_started(enemy_id: String) -> void:
	_set_current_turn(enemy_id)


func _on_companion_turn_started(companion_id: String) -> void:
	_set_current_turn(companion_id)


func _set_current_turn(entity_id: String) -> void:
	for token in combat_tokens:
		token.is_current_turn = not token.has_fled and token.entity_id == entity_id
	var player_token: CombatTokenData = _find_token(PLAYER_ID)
	if player_token != null:   # M-2B: el motivo depende de quién tiene el turno
		player_token.movement_reason_key = _movement_reason(GameLoop.is_in_combat() \
			and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT, player_token)
	changed.emit("tokens")
	_queue_status_refresh()  # las duraciones bajan al empezar un turno


func _on_target_changed(target_id: String) -> void:
	for token in combat_tokens:
		if not token.is_party:
			token.is_targeted = not token.has_fled and token.entity_id == target_id
	changed.emit("tokens")

# ============================================
# HECHOS VISIBLES Y CLIC EN FICHA (Spike 25b)
# ============================================

func _on_combat_feedback(kind: StringName, entity_id: String, data: Dictionary) -> void:
	last_feedback = {"kind": kind, "entity_id": entity_id, "data": data}
	changed.emit("feedback")


## Clic en una ficha. El controlador decide si es un objetivo válido ahora.
func request_target(entity_id: String) -> void:
	var controller: Node = get_tree().get_first_node_in_group("player_combat_controller")
	if controller:
		controller.request_target(entity_id)


# ============================================
# MOVIMIENTO DEL PROTAGONISTA (M-1B)
# ============================================
# Combat valida y ejecuta (request_move); aquí solo se decide qué enseña la vista. La señal
# combatant_moved no pasa por combat_feedback: no es un número flotante.

## Entra o sale del modo movimiento (botón o tecla M). Solo entra si el controlador admite ahora un
## movimiento: su turno, entrada activa, sin animación en curso y con puntos.
func toggle_move_mode() -> void:
	if move_mode:
		cancel_move_mode()
	else:
		_enter_move_mode()


func cancel_move_mode() -> void:
	if not move_mode:
		return
	_set_move_mode(false)


func _enter_move_mode() -> void:
	var controller: Node = get_tree().get_first_node_in_group("player_combat_controller")
	if controller == null or not controller.can_request_move():
		return
	var token: CombatTokenData = _find_token(PLAYER_ID)
	if token == null:
		return
	cursor_cell = token.cell
	_set_move_mode(true)


func _set_move_mode(active: bool) -> void:
	if active:
		clear_range()
	move_mode = active
	if not active:
		cursor_cell = CombatBoardState.INVALID_CELL
	_refresh_reachable()
	changed.emit("move_mode")


## Clic en una casilla del tablero (o confirmar con el teclado). Solo mueve si es alcanzable ahora.
func request_move_to(cell: Vector2i) -> void:
	if not move_mode or not reachable_cells.has(cell):
		return
	var controller: Node = get_tree().get_first_node_in_group("player_combat_controller")
	if controller:
		controller.request_move(cell)


## El ratón o el teclado sitúan el cursor en una casilla del tablero. Fuera del tablero se ignora.
func set_cursor_cell(cell: Vector2i) -> void:
	if not move_mode or cell == cursor_cell:
		return
	if cell.x < 0 or cell.y < 0 or cell.x >= board_size.x or cell.y >= board_size.y:
		return
	cursor_cell = cell
	changed.emit("move_mode")


## Mueve el cursor `delta` casillas sin salirse del tablero.
func move_cursor(delta: Vector2i) -> void:
	if not move_mode:
		return
	set_cursor_cell(Vector2i(
		clampi(cursor_cell.x + delta.x, 0, maxi(board_size.x - 1, 0)),
		clampi(cursor_cell.y + delta.y, 0, maxi(board_size.y - 1, 0))))


## Confirmar con el teclado: mueve a la casilla del cursor si es alcanzable; si no, no hace nada.
func confirm_cursor() -> void:
	request_move_to(cursor_cell)


## Fase del turno: fuera de PLAYER_ACTION_SELECT (acción pedida, turno de otros, fin) se sale del modo.
func _on_turn_phase_changed(phase: int) -> void:
	var is_select: bool = phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
	if not is_select and move_mode:
		move_mode = false
		cursor_cell = CombatBoardState.INVALID_CELL
	if is_select and _fresh_turn:
		_fresh_turn = false
		_movement_total = Combat.get_movement_left(PLAYER_ID)
	if is_select:
		_refresh_range()
	else:
		clear_range()
	_refresh_movement()


func _on_combatant_moved(entity_id: String, from: Vector2i, to: Vector2i, path: Array[Vector2i], cost: int, _remaining: int) -> void:
	var token: CombatTokenData = _find_token(entity_id)
	if token == null:
		return
	token.cell = to
	var corpses_changed: bool = _refresh_corpses()   # M-2R: el que llega tapa el cadáver de su casilla y el que sale destapa el de la suya
	last_move = {
		"entity_id": entity_id, "from": from, "to": to, "path": path, "cost": cost,
		"duration": CombatMovementTiming.scaled_duration(cost),
	}
	# M-2A — la retención se toma ANTES de avisar a la vista: si la vista no llega a animar,
	# su move_presented llega dentro de este mismo emit y la suelta.
	if float(last_move["duration"]) > 0.0:
		_hold_move(entity_id)
	changed.emit("moved")   # primero la animación: así sync() no teletransporta la ficha
	if entity_id == PLAYER_ID:
		if move_mode:
			cursor_cell = to
		clear_range()
		_refresh_movement()
	else:
		changed.emit("tokens")
		_refresh_range()
	if corpses_changed and entity_id == PLAYER_ID:
		changed.emit("tokens")   # M-2R: la rama del protagonista no lo emitía


## M-2A — La vista ha terminado (o cortado) la animación de `entity_id`: se suelta su retención.
func notify_move_presented(entity_id: String) -> void:
	var key: String = _move_hold_key(entity_id)
	if _move_holds.erase(key):
		GameLoop.release_presentation(key)


## M-2A — Suelta todas las retenciones propias (panel oculto o destruido).
func release_move_holds() -> void:
	for key: String in _move_holds.keys():
		GameLoop.release_presentation(key)
	_move_holds.clear()


func _hold_move(entity_id: String) -> void:
	var key: String = _move_hold_key(entity_id)
	_move_holds[key] = true
	GameLoop.hold_presentation(key)


func _move_hold_key(entity_id: String) -> String:
	return "move:%s" % entity_id


func _exit_tree() -> void:
	release_move_holds()


## Puntos, casillas alcanzables y disponibilidad. Sin puntos no hay nada que hacer en el modo: se sale.
func _refresh_movement() -> void:
	var in_select: bool = GameLoop.is_in_combat() and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
	movement_left = Combat.get_movement_left(PLAYER_ID) if in_select else 0
	movement_available = in_select and movement_left > 0
	if move_mode and not movement_available:
		move_mode = false
		cursor_cell = CombatBoardState.INVALID_CELL
	_refresh_reachable()
	var token: CombatTokenData = _find_token(PLAYER_ID)
	if token != null and _movement_total >= 0:
		token.movement_left = movement_left
		token.movement_max = _movement_total
		token.movement_reason_key = _movement_reason(in_select, token)
	changed.emit("tokens")
	changed.emit("move_mode")


## M-2B — Por qué está apagada la línea «Movimiento» ("" = se puede pulsar).
func _movement_reason(in_select: bool, token: CombatTokenData) -> String:
	if movement_available:
		return ""
	if in_select:
		return "COMBAT_REASON_NO_MOVEMENT"
	return "COMBAT_REASON_UNAVAILABLE" if token.is_current_turn else "COMBAT_REASON_NOT_YOUR_TURN"


func _refresh_reachable() -> void:
	reachable_cells = []
	if move_mode and movement_available:
		reachable_cells = Combat.get_reachable_cells(PLAYER_ID)


func _reset_movement_state() -> void:
	move_mode = false
	reachable_cells = []
	movement_left = 0
	movement_available = false
	cursor_cell = CombatBoardState.INVALID_CELL
	last_move = {}
	_movement_total = -1
	_fresh_turn = false


# ============================================
# ALCANCE DE REFERENCIA (M-1C)
# ============================================
# Informativo: enseña hasta dónde llega una acción y qué enemigos quedan más lejos. No apaga
# botones, no filtra objetivos y no toca la selección.

## El ratón entra en un botón de la barra (o sale: ""). Solo cuentan los slots de ataque.
func set_range_hover(slot_id: String) -> void:
	_range_hover_slot = slot_id if slot_id.begins_with("attack_") else ""
	_refresh_range()


## Tecla combat_show_range: enseña u oculta el alcance del primer slot de ataque que lo tenga.
func toggle_range() -> void:
	if move_mode:
		return
	_range_pinned = not _range_pinned and _can_show_range()
	_refresh_range()


func clear_range() -> void:
	_range_hover_slot = ""
	_range_pinned = false
	_refresh_range()


func _can_show_range() -> bool:
	return not _ended and not move_mode and GameLoop.is_in_combat() \
		and GameLoop.get_current_phase() == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT


## Habilidad de referencia: la del slot bajo el ratón; sin ratón y con la tecla, la del primer
## slot de ataque con alcance. "" = nada que enseñar.
func _range_reference_skill() -> String:
	if not _can_show_range():
		return ""
	var state: CharacterState = Characters.get_character_state(PLAYER_ID)
	if state == null or state.loadout == null:
		return ""
	if not _range_hover_slot.is_empty():
		return _rangeable_skill(state.loadout.get_skill(_range_hover_slot))
	if _range_pinned:
		for slot_id in LoadoutState.SKILL_SLOTS:
			if not slot_id.begins_with("attack_"):
				continue
			var skill_id: String = _rangeable_skill(state.loadout.get_skill(slot_id))
			if not skill_id.is_empty():
				return skill_id
	return ""


## La habilidad si se le puede preguntar el alcance a Combat; "" si no lo tiene (SELF) o si el
## arma equipada no le sirve. Se comprueba antes para no provocar el push_error del núcleo.
func _rangeable_skill(skill_id: String) -> String:
	if skill_id.is_empty():
		return ""
	var def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if def == null or def.target_type == "SELF":
		return ""
	if def.range_cells > 0:
		return skill_id
	if def.weapon_skill_id.is_empty() and def.unarmed_weapon_skill_id.is_empty():
		return ""
	if Combat.get_weapon_block_reason(PLAYER_ID, skill_id) != "":
		return ""
	return skill_id


func _refresh_range() -> void:
	var skill_id: String = _range_reference_skill()
	var value: int = 0
	var area: Array[Vector2i] = []
	var from: Vector2i = Combat.get_cell(PLAYER_ID)
	if not skill_id.is_empty() and from != CombatBoardState.INVALID_CELL:
		value = Combat.get_attack_range(PLAYER_ID, skill_id)
	if value <= 0:
		skill_id = ""
	else:
		for x in range(maxi(from.x - value, 0), mini(from.x + value, board_size.x - 1) + 1):
			for y in range(maxi(from.y - value, 0), mini(from.y + value, board_size.y - 1) + 1):
				if Vector2i(x, y) != from:
					area.append(Vector2i(x, y))

	var did_change: bool = skill_id != range_skill_id or value != range_value or area != range_area
	for token in combat_tokens:
		var out: bool = not skill_id.is_empty() and not token.is_party and not token.has_fled \
			and not token.is_defeated and not Combat.is_in_range(PLAYER_ID, skill_id, token.entity_id)
		if token.out_of_range != out:
			token.out_of_range = out
			did_change = true
	if not did_change:
		return
	range_skill_id = skill_id
	range_value = value
	range_area = area
	range_enforced = Combat.is_range_enforced(PLAYER_ID)
	changed.emit("range")


func _reset_range_state() -> void:
	range_skill_id = ""
	range_value = 0
	range_area = []
	range_enforced = false
	_range_hover_slot = ""
	_range_pinned = false


# ============================================
# ASALTO Y ESTADOS (Spike 25c)
# ============================================

func _on_round_started(number: int) -> void:
	round_number = number
	changed.emit("tokens")
	_resolve_pending_cells.call_deferred()


## M-1A — Una ficha que llegó sin casilla (tablero lleno) la recibe cuando Combat la coloca al
## empezar una ronda. Diferido: no depende del orden de los oyentes de round_started.
func _resolve_pending_cells() -> void:
	var resolved: bool = false
	for token in combat_tokens:
		if token.cell != CombatBoardState.INVALID_CELL:
			continue
		var cell: Vector2i = Combat.get_cell(token.entity_id)
		if cell != CombatBoardState.INVALID_CELL:
			token.cell = cell
			resolved = true
	if _refresh_corpses():
		resolved = true
	if resolved:
		changed.emit("tokens")


func enemies_remaining() -> int:
	var count: int = 0
	for token in combat_tokens:
		if not token.is_party and not token.has_fled and not token.is_defeated:
			count += 1
	return count


func _on_buff_applied(_character_id: String, _buff_type: String, _duration: float) -> void:
	_queue_status_refresh()


func _on_buff_expired(_character_id: String, _buff_type: String) -> void:
	_queue_status_refresh()


## Aplazado: Combat avisa a mitad de una resolución y varios avisos se juntan en uno.
func _queue_status_refresh() -> void:
	if _status_refresh_queued:
		return
	_status_refresh_queued = true
	_refresh_statuses.call_deferred()


func _refresh_statuses() -> void:
	_status_refresh_queued = false
	if _ended:
		return  # los enemigos pueden estar ya dados de baja
	var did_change: bool = false
	for token in combat_tokens:
		var statuses: Array = _statuses_for(token)
		if _status_signature(statuses) != _status_signature(token.statuses):
			token.statuses = statuses
			did_change = true
	if did_change:
		changed.emit("tokens")


## De un enemigo solo se enseña lo que se ve (condiciones visibles) y su moral.
func _statuses_for(token: CombatTokenData) -> Array:
	var result: Array = []
	if token.is_defeated or token.has_fled:
		return result
	var visible: Array[StringName] = Combat.get_visible_conditions(token.entity_id)
	for state in Combat.get_status_list(token.entity_id):
		var buff_type: String = state["buff_type"]
		if not token.is_party and not visible.has(StringName(buff_type)):
			continue
		var status: Dictionary = CombatIcons.for_status(buff_type)
		status["turns"] = state["turns_left"]
		result.append(status)
	if not token.morale.is_empty():
		var morale: Dictionary = CombatIcons.for_status(token.morale)
		morale["turns"] = 0
		result.append(morale)
	return result


func _status_signature(statuses: Array) -> String:
	var signature: String = ""
	for status in statuses:
		signature += "%s:%d;" % [status["id"], int(status.get("turns", 0))]
	return signature


# ============================================
# HUIDA Y MORAL (IA-4b)
# ============================================

## La ficha no se borra de combat_tokens: queda marcada y la View la oculta conservando el
## hueco. enemy_fled sale antes que el combat_action_completed de la misma acción.
func _on_enemy_fled(enemy_id: String) -> void:
	var token: CombatTokenData = _find_token(enemy_id)
	if token == null or token.is_party or token.has_fled:
		return
	token.has_fled = true
	token.is_targeted = false
	token.is_current_turn = false
	_append_log("LOG_ENEMY_FLED", [_display_name(enemy_id)], -1)
	_refresh_corpses()   # el huido deja su casilla: puede destapar un cadáver
	changed.emit("tokens")


## Solo llega en transiciones de estado.
func _on_enemy_morale_changed(enemy_id: String, state: StringName, _details: Dictionary) -> void:
	var token: CombatTokenData = _find_token(enemy_id)
	if token == null or token.is_party or not MORALE_LOG_KEYS.has(state):
		return
	_append_log(MORALE_LOG_KEYS[state], [_display_name(enemy_id)], -1)
	token.morale = "" if state == &"STEADY" else String(state).to_lower()
	token.statuses = _statuses_for(token)
	changed.emit("tokens")

# ============================================
# RECURSOS Y MUERTE
# ============================================

## Solo actualizamos current, no max: max_value viene de
## ResourceState.max_effective, que es el máximo base genérico de la
## definición de recurso (ej. 100 de health.tres), no el máximo derivado
## real del personaje — eso solo lo calcula AttributeResolver, fijado
## una vez en _build_token() y no reflejado de vuelta en ResourceState
## para estas entidades. Confirmado en pruebas reales: usar max_value
## aquí mostraba /100 para todo el mundo en vez de /55 y /40.
##
## Solo emitimos si el entero mostrado cambia de verdad — la
## regeneración de estamina dispara esta señal cada frame con
## variaciones de menos de 1 punto; sin este guard, changed("tokens")
## se dispara constantemente sin que se vea ningún cambio real.
func _on_resource_changed(entity_id: String, resource_id: String, current: float, _max_value: float) -> void:
	if _ended or (resource_id != "health" and resource_id != "stamina"):
		return

	var token: CombatTokenData = _find_token(entity_id)
	if not token:
		return

	var new_value: int = int(current)
	var did_change: bool = false

	if resource_id == "health" and token.is_defeated and current > 0.0:
		token.is_defeated = false
		did_change = true

	match resource_id:
		"health":
			if token.hp_current != new_value:
				token.hp_current = new_value
				did_change = true
		"stamina":
			if token.is_party and token.stamina_current != new_value:
				token.stamina_current = new_value
				did_change = true

	if resource_id == "health":
		var state: StringName = Combat.get_hp_state(entity_id)
		if token.hp_state != state:
			token.hp_state = state
			did_change = true

	if did_change:
		changed.emit("tokens")


## Decisión pendiente de UX, no de arquitectura: hoy la ficha se queda
## visible a 0 PV en vez de retirarse del array — evita reindexar la
## disposición de la arena a mitad de combate. Si prefieres que
## desaparezca, es un one-liner (combat_tokens.erase(token)) aquí mismo.
func _on_character_died(character_id: String) -> void:
	var token: CombatTokenData = _find_token(character_id)
	if token:
		token.hp_current = 0
		token.is_defeated = true
		token.is_targeted = false
		token.statuses = []
		changed.emit("tokens")


## M-2R — Cae un aliado o un enemigo: la ficha se queda en su casilla de caída, atenuada.
func _on_combatant_fell(entity_id: String, cell: Vector2i) -> void:
	var token: CombatTokenData = _find_token(entity_id)
	if token == null:
		return
	token.is_defeated = true
	token.is_targeted = false
	token.hp_current = 0
	if cell != CombatBoardState.INVALID_CELL:
		token.cell = cell
	_refresh_corpses()
	changed.emit("tokens")


## M-2R (V4) — Se levanta en la casilla que le ha asignado Combat (C3), no en la de su caída.
func _on_combatant_stood_up(entity_id: String, cell: Vector2i, hp: float) -> void:
	var token: CombatTokenData = _find_token(entity_id)
	if token == null:
		return
	token.is_defeated = false
	token.is_hidden_corpse = false
	token.hp_current = int(hp)
	token.cell = cell
	_refresh_corpses()   # destapa al caído anterior de la casilla que deja, si lo había
	if entity_id == PLAYER_ID:
		_refresh_range()
	changed.emit("tokens")


## M-2R (V1-V3, V5) — Qué cadáveres se dibujan. Un cadáver se oculta si hay un vivo en su casilla
## o si en ella hay otro caído posterior que sigue caído (solo se ve el último). Devuelve true si
## alguna ficha cambió; quien llama emite changed("tokens").
func _refresh_corpses() -> bool:
	var did_change: bool = false
	for token in combat_tokens:
		var hidden: bool = false
		if token.is_defeated and not token.has_fled and token.cell != CombatBoardState.INVALID_CELL \
				and Combat.is_fallen(token.entity_id):
			if not Combat.get_occupant(token.cell).is_empty():
				hidden = true
			else:
				var stack: Array[String] = Combat.get_fallen_in_cell(token.cell)
				hidden = not stack.is_empty() and stack[stack.size() - 1] != token.entity_id
		if token.is_hidden_corpse != hidden:
			token.is_hidden_corpse = hidden
			did_change = true
	return did_change


func _find_token(entity_id: String) -> CombatTokenData:
	for token in combat_tokens:
		if token.entity_id == entity_id:
			return token
	return null

# ============================================
# LOG — ATTACK (graduado por SkillRoller)
# ============================================

func _on_combat_action_executed(entity_id: String, _skill_id: String, target_id: String, result: Dictionary) -> void:
	if not result.has("roll_result"):
		return  # no debería pasar — combat_action_executed solo se emite tras un roll

	# Spike 29c — Tiro rápido trae un disparo por tirada en "shots": una línea por disparo.
	for shot in result.get("shots", [result]):
		_log_shot(entity_id, target_id, shot)


func _log_shot(entity_id: String, target_id: String, shot: Dictionary) -> void:
	var grade: int = shot.roll_result.result
	var text_key: String = "LOG_ATTACK_%s" % _grade_key(grade)
	var actor_name: String = _display_name(entity_id)

	# FUMBLE/FAILURE no muestran daño (no hay golpe) — sus plantillas del
	# .csv solo llevan 2 marcadores %s, no 3. Pasar un array de 3 contra
	# una plantilla de 2 hace que GDScript no sustituya nada y deje el
	# %s literal — confirmado en pruebas reales.
	if grade == SkillRoller.RollResult.FUMBLE or grade == SkillRoller.RollResult.FAILURE:
		_append_log(text_key, [actor_name, _display_name(target_id)], grade)
		return

	# Spike 25b — una línea por objetivo alcanzado, con el daño aplicado (tras armadura,
	# defensa y evasión), el mismo que muestra el número flotante.
	var hits: Array = shot.get("hits", [])
	if hits.is_empty():
		_append_log(text_key, [actor_name, _display_name(target_id), int(shot.get("damage", 0))], grade)
		return
	for hit in hits:
		var hit_name: String = _display_name(hit["target"])
		if hit["evaded"]:
			_append_log("LOG_ATTACK_EVADED", [actor_name, hit_name], -1)
		else:
			_append_log(text_key, [actor_name, hit_name, roundi(float(hit["damage"]))], grade)

## M-2B — Un fallo por alcance o por falta de casilla no puede ser un silencio. Los fallos de
## la IA los resuelve ella y no se escriben.
func _on_combat_action_failed(actor_id: String, reason: String, _request_id: int) -> void:
	if actor_id == PLAYER_ID and FAILURE_LOG_KEYS.has(reason):
		_append_log(FAILURE_LOG_KEYS[reason], [], -1)

# ============================================
# LOG — STAGGERED / DISARMED / DODGE / SELF (sin roll)
# ============================================

func _on_combat_action_completed(result: Dictionary) -> void:
	if result.get("staggered", false):
		_append_log("LOG_STAGGERED", [_display_name(result.get("actor", ""))], -1)
		return

	if result.get("disarmed", false):
		_append_log("LOG_DISARMED", [_display_name(result.get("actor", ""))], -1)
		return

	if result.get("action", "") == "dodge":
		# result["actor"] requiere el parche de combat_system.gd
		# (combat_system_dodge_patch.gd) aplicado. Fallback a PLAYER_ID
		# solo como red de seguridad si el parche no está aplicado todavía.
		var actor_id: String = result.get("actor", PLAYER_ID)
		_append_log("LOG_DODGE_ACTIVATED", [_display_name(actor_id)], -1)
		return

	if result.get("action", "") == "self":
		_log_self_skill(result)


## IA-4b — Defender y recuperar de enemigos y companions. La huida no se escribe aquí
## (lo hace _on_enemy_fled). El jugador defiende por defense_activated, no por este camino.
func _log_self_skill(result: Dictionary) -> void:
	var actor_id: String = result.get("actor", "")
	if actor_id.is_empty():
		return
	if result.get("defended", false):
		_append_log("LOG_DEFEND_ACTIVATED", [_display_name(actor_id)], -1)

	var restored: Dictionary = result.get("restored", {})
	for resource_id in restored:
		var amount: int = roundi(float(restored[resource_id]))
		if amount <= 0 or not RECOVER_LOG_KEYS.has(resource_id):
			continue
		_append_log(RECOVER_LOG_KEYS[resource_id], [_display_name(actor_id), amount], -1)

# ============================================
# LOG — DEFEND (activación/expiración, sin roll)
# ============================================

func _on_defense_activated(entity_id: String) -> void:
	_queue_status_refresh()
	_append_log("LOG_DEFEND_ACTIVATED", [_display_name(entity_id)], -1)


func _on_defense_expired(entity_id: String) -> void:
	_queue_status_refresh()
	_append_log("LOG_DEFEND_EXPIRED", [_display_name(entity_id)], -1)

# ============================================
# LOG — FLEE (intento en un turno, resolución en el siguiente)
# ============================================

func _on_escape_attempted(entity_id: String, threshold: int) -> void:
	_queue_status_refresh()
	_append_log("LOG_FLEE_ATTEMPTED", [_display_name(entity_id), threshold], -1)


func _on_escape_succeeded(entity_id: String) -> void:
	_queue_status_refresh()
	_append_log("LOG_FLEE_SUCCEEDED", [_display_name(entity_id)], -1)


func _on_escape_failed(entity_id: String, current: int, required: int) -> void:
	_queue_status_refresh()
	_append_log("LOG_FLEE_FAILED", [_display_name(entity_id), current, required], -1)

# ============================================
# INTERNO
# ============================================

func _append_log(text_key: String, format_args: Array, grade: int) -> void:
	var entry := LogEntryData.new()
	entry.text_key = text_key
	entry.format_args = format_args
	entry.grade = grade
	log_entries.append(entry)
	changed.emit("log_entry")


func _display_name(entity_id: String) -> String:
	if entity_id.is_empty():
		return "?"
	var token: CombatTokenData = _find_token(entity_id)
	if token != null and not token.full_name.is_empty():
		return token.full_name
	var state: CharacterState = Characters.get_character_state(entity_id)
	if not state:
		return entity_id
	var resolved: String = _resolve_name(state)
	return resolved if not resolved.is_empty() else entity_id


func _grade_key(grade: int) -> String:
	match grade:
		SkillRoller.RollResult.FUMBLE:
			return "FUMBLE"
		SkillRoller.RollResult.FAILURE:
			return "FAILURE"
		SkillRoller.RollResult.SUCCESS:
			return "SUCCESS"
		SkillRoller.RollResult.SPECIAL:
			return "SPECIAL"
		SkillRoller.RollResult.CRITICAL:
			return "CRITICAL"
		_:
			push_warning("[CombatArenaViewModel] Grado de roll desconocido: %d" % grade)
			return "FAILURE"

# ============================================
# CIERRE
# ============================================

## Llega antes de combat_ended, con los participantes aún sin limpiar: nombres y cifras se
## copian ya, porque después los enemigos se dan de baja y los compañeros caídos reviven.
func _on_combat_result_ready(result: Dictionary) -> void:
	if combat_tokens.is_empty():
		return
	_ended = true
	clear_range()
	summary = _build_summary(result)


func _on_skill_improved(entity_id: String, skill_id: String, old_value: int, new_value: int) -> void:
	if _find_token(entity_id) == null:
		return
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	_improvements.append({
		"name": _display_name(entity_id),
		"skill_name": tr(definition.name_key) if definition else skill_id,
		"old_value": old_value,
		"new_value": new_value,
	})


## El golpe final se anota y las mejoras de habilidad se tiran dentro de esta misma emisión:
## el resumen se publica al final del frame.
func _on_combat_ended(_result: String) -> void:
	var had_overlay: bool = move_mode
	clear_range()
	_reset_movement_state()
	if had_overlay:
		changed.emit("move_mode")   # la vista apaga la capa de casillas
	if summary == null:
		_close()
		return
	_publish_summary.call_deferred()


func _publish_summary() -> void:
	if summary == null:
		return
	summary.improvements = _improvements.duplicate()
	summary.loot = _take_loot()
	summary.reveal_delay = GameLoop.presentation_delay(SUMMARY_REVEAL_DELAY)
	changed.emit("summary")


## Botín tirado por CombatLootSpawner en la victoria (la tirada es de core, no de la vista).
func _take_loot() -> Array[Dictionary]:
	var loot: Array[Dictionary] = []
	var spawner: Node = get_node_or_null("/root/CombatLootSpawner")
	if spawner == null:
		return loot
	for entry in spawner.take_rolled_loot():
		var item_id: String = entry["item_id"]
		var item_name: String = tr("COMBAT_SUMMARY_LOOT_GOLD")
		if item_id != "gold":
			var definition: ItemDefinition = Items.get_item(item_id)
			item_name = tr(definition.name_key) if definition else item_id
		loot.append({
			"item_id": item_id,
			"name": item_name,
			"quantity": int(entry["quantity"]),
			"state": CombatSummaryData.LOOT_PENDING,
		})
	return loot


## «Recoger» de una línea del botín.
func request_collect(index: int) -> void:
	if summary == null or index < 0 or index >= summary.loot.size():
		return
	_collect(index)
	changed.emit("summary_loot")


## «Recoger todo»: lo que no quepa se queda en la lista como «No cabe».
func request_collect_all() -> void:
	if summary == null:
		return
	for index in summary.loot.size():
		_collect(index)
	changed.emit("summary_loot")


func _collect(index: int) -> void:
	var entry: Dictionary = summary.loot[index]
	if entry["state"] == CombatSummaryData.LOOT_COLLECTED:
		return
	var spawner: Node = get_node_or_null("/root/CombatLootSpawner")
	var delivered: bool = spawner != null and spawner.deliver(entry["item_id"], entry["quantity"])
	entry["state"] = CombatSummaryData.LOOT_COLLECTED if delivered else CombatSummaryData.LOOT_NO_FIT


## «Continuar». El orquestador libera la pantalla; si no había nada pendiente (escenas de
## prueba sin orquestador), se limpia aquí.
func request_continue() -> void:
	if not SceneOrchestrator.continue_after_combat():
		_close()


func _close() -> void:
	combat_tokens.clear()
	log_entries.clear()
	background_texture = null
	round_number = 1
	summary = null
	_improvements.clear()
	changed.emit("combat_ended")


func _build_summary(result: Dictionary) -> CombatSummaryData:
	var data := CombatSummaryData.new()
	data.outcome = String(result["outcome"])
	data.rounds = int(result["rounds"])

	var statuses: Dictionary = {}
	for entry in result["combatants"]:
		statuses[entry["id"]] = int(entry["status"])

	for token in combat_tokens:
		var status: int = statuses.get(token.entity_id, CombatResult.CombatantStatus.ALIVE)
		if token.is_party:
			data.party.append(_summary_member(token, status, data.outcome, bool(result["player_rescued"])))
			continue
		match status:
			CombatResult.CombatantStatus.DEAD:
				data.defeated.append(_display_name(token.entity_id))
			CombatResult.CombatantStatus.FLED:
				data.fled.append(_display_name(token.entity_id))
			_:
				data.standing.append(_display_name(token.entity_id))
	return data


func _summary_member(token: CombatTokenData, status: int, outcome: String, player_rescued: bool) -> Dictionary:
	var detail: String = ""
	var warning: bool = true
	if status == CombatResult.CombatantStatus.INCAPACITATED:
		# Tras victoria o huida los caídos se levantan (PartyManager); tras derrota, no.
		var key: String = "COMBAT_SUMMARY_DOWN" if outcome == CombatResult.OUTCOME_DEFEAT else "COMBAT_SUMMARY_REVIVED"
		detail = tr(key)
	elif token.entity_id == PLAYER_ID and player_rescued:
		detail = tr("COMBAT_SUMMARY_RESCUED")
	else:
		warning = false
		detail = tr("COMBAT_SUMMARY_VITALS") % [
			int(Resources.get_resource_amount(token.entity_id, "health")), token.hp_max,
			int(Resources.get_resource_amount(token.entity_id, "stamina")), token.stamina_max,
		]
	return {"name": _display_name(token.entity_id), "detail": detail, "warning": warning}
