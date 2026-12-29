#class_name CombatSystem
# eliminar la línea (no necesita class_name si es autoload)
extends Node

## CombatSystem - Motor de mecánicas de combate
## Singleton: /root/Combat
##
## Responsabilidades POST-REFACTOR:
## - Ejecutar acciones de combate cuando GameLoop lo ordena
## - Resolver tiradas de habilidad con SkillRoller
## - Calcular daño con AttributeResolver
## - Aplicar daño a recursos (HP/Stamina)
## - Gestionar buffs activos de combate
## - Reproducir animaciones y VFX
## - Emitir resultados de acciones
## - Estimar daño y probabilidades sin efectos laterales (IA-0c)
## - Ofrecer a la IA candidatas, amenaza y condiciones visibles, solo lectura (IA-0c)
## - Resolver skills SELF de datos: BUFF, RESTORE y FLEE (IA-0c)
##
## NO hace (movido a GameLoopSystem):
## - Controlar turnos
## - Decidir orden de acciones
## - Iniciar/terminar combate
## - Detectar victoria/derrota
## - Gestionar targeting
##
## Arquitectura:
## - Event-driven: escucha eventos de GameLoop, emite resultados
## - Sin estado de flujo: solo ejecuta mecánicas
## - Integra con: SkillSystem, ResourceSystem, CharacterSystem, AttributeResolver

# ============================================
# CONSTANTES
# ============================================
## Contexto de la habilidad pendiente
## Se guarda aquí para usarlo en el callback de SkillSystem
var _pending_skill_context: Dictionary = {}

# ============================================
# ESTADO INTERNO
# ============================================

## ID del jugador (hardcoded para MVP)
const PLAYER_ID: String = "player"
## Slot de EquipmentManager donde va el arma (Spike 28b).
const WEAPON_SLOT: String = "weapon"

## IA-0c — Grados con acierto (los que hacen daño), de menor a mayor.
const HIT_GRADES: Array = [
	SkillRoller.RollResult.SUCCESS,
	SkillRoller.RollResult.SPECIAL,
	SkillRoller.RollResult.CRITICAL,
]

## IA-0c — Traza de validación: antes de cada tirada de ataque imprime la estimación
## de esa misma acción (acierto, daño si acierta, daño esperado). Solo lectura: no
## cambia el combate. Cerrada la Tanda 2 queda a false.
const DEBUG_ESTIMATES: bool = false

## Buffs activos por entidad
## Estructura: { entity_id: [{ buff_type, expires_on, turns_left, uses_left }, ...] }
## expires_on: "turn" (expira inicio turno jugador) | "use" (expira al activarse)
var _active_buffs: Dictionary = {}

## Módulo de defensa (absorción stamina)
var _defense_module: DefenseModule = null

## Último atacante que ha hecho daño a cada combatiente: { target_id: attacker_id }.
## Lo consume la IA a través de get_last_attacker() (spec 5.3, 7 y 8).
var _last_attacker: Dictionary = {}

## Módulo de huida (escape determinista)
var _escape_module: EscapeModule = null

## IA-0c — Enemigos que han huido en este combate (efecto FLEE): { enemy_id: true }.
## Combat solo MARCA; quien retira de participants/turn_order es GameLoop al oír
## EventBus.enemy_fled. Se vacía al empezar y al acabar cada combate.
var _fled: Dictionary = {}

## IA-0c — Avisos ya impresos en este combate: { clave: true }. Evita repetir la misma
## línea en cada consulta de candidatas.
var _noted: Dictionary = {}

## M-1A — Modelo espacial del tablero: única fuente de verdad de las posiciones. Solo se
## expone en lectura (get_cell, get_board_size, get_occupant); nadie recibe el módulo.
var _board: CombatBoardState = null

## M-1B — Derivado que da los puntos de movimiento por turno (data/formulas/derived_attributes.json).
const MOVEMENT_DERIVED_ID: String = "movement_points"
## M-1B — Margen del redondeo al entero más próximo (mitades hacia arriba). DES 3, 9 y 15 dan
## exactamente x,5 con la fórmula 1 + DES/6, y el coeficiente 1/6 no es exacto en coma flotante
## (9 × 1/6 puede salir 1,4999…98). Es el ÚNICO sitio donde se define: no se confía en el coeficiente.
const MOVEMENT_ROUND_EPSILON: float = 0.0001

## M-1B — Puntos de movimiento que le quedan a cada entidad en este turno: { entity_id: int }.
## Solo se rellena para el protagonista, en player_turn_started. Se pone a 0 (se vacía) al salir
## de su turno (turn_phase_changed), en combat_preparing y en combat_ended. Una acción fallida
## que devuelve a PLAYER_ACTION_SELECT NO lo toca: el presupuesto solo se fija al empezar el turno.
var _movement_left: Dictionary = {}

## M-1C — Lector de data/combat/range_rules.json.
const RangeRulesScript = preload("res://core/combat/combat_range_rules.gd")

## M-1C — Roles ("player", "companion", "enemy") a los que se EXIGE el alcance. Sale de
## "enforced_for" en los datos y en producción está vacío: el alcance se calcula y se
## consulta, pero no rechaza ni filtra nada. Pública para que las pruebas la fijen.
var range_enforced_roles: Array[String] = []

## M-1C — Alcance del ataque sin arma ("unarmed_range" en los datos).
var _unarmed_range: int = 1

## M-2A — Lector de data/combat/movement_rules.json.
const MovementRulesScript = preload("res://core/combat/combat_movement_rules.gd")

## M-2A — Roles ("companion", "enemy") que pueden moverse por IA. Sale de "ai_movement_for" en
## los datos y en producción está vacío. Pública para que las pruebas la fijen.
var ai_movement_roles: Array[String] = []

## M-2D.2 — Roles de IA que, ante un empate de distancia, prefieren un oponente alcanzable
## (movement_rules.json, `tie_reachable_for`). Vacío en producción.
var tie_reachable_roles: Array[String] = []

## M-2A — Compañero o enemigo cuyo turno está en curso ("" = ninguno). Lo escribe solo Combat,
## a partir de las señales de turno y de cierre de acción.
var _acting_ai: String = ""
## M-2R — Actores que ya han perdido por aturdimiento la oportunidad en curso (una por turno).
## No es una segunda fuente de verdad: estar aturdido lo dicen los buffs; esto solo evita que
## dos peticiones de la misma oportunidad gasten dos aturdimientos. Se borra al empezar el turno.
var _stagger_spent: Dictionary = {}

# ============================================
# REFERENCIAS A SISTEMAS
# ============================================

@onready var skill_roller: SkillRoller = preload("res://core/combat/skill_roller.gd").new()
#@onready var attribute_resolver: AttributeResolver = preload("res://core/characters/attribute_resolver.gd").new()

# ============================================
# INICIALIZACIÓN
# ============================================

func _ready():
	# Instanciar módulos
	_defense_module = DefenseModule.new()
	_escape_module = EscapeModule.new()
	_board = CombatBoardState.new()
	if not _board.load_layout():
		push_error("[CombatSystem] No se puede cargar %s" % CombatBoardState.LAYOUT_PATH)
	var range_rules: Dictionary = RangeRulesScript.load_file()
	if not range_rules.ok:
		push_error("[CombatSystem] %s: %s. El alcance no se exige a nadie." % [RangeRulesScript.PATH, range_rules.error])
	range_enforced_roles = range_rules.enforced_for
	_unarmed_range = range_rules.unarmed_range
	var movement_rules: Dictionary = MovementRulesScript.load_file()
	if not movement_rules.ok:
		push_error("[CombatSystem] %s: %s. Ningún actor de IA se mueve." % [MovementRulesScript.PATH, movement_rules.error])
		ai_movement_roles = MovementRulesScript.defaults().ai_movement_for
	else:
		ai_movement_roles = movement_rules.data.ai_movement_for
		tie_reachable_roles = movement_rules.data.tie_reachable_for

	# Bridge señales de módulos → EventBus
	_defense_module.defense_activated.connect(func(): EventBus.emit_signal("defense_activated", PLAYER_ID))
	_defense_module.defense_expired.connect(func(): EventBus.emit_signal("defense_expired", PLAYER_ID))
	_defense_module.damage_absorbed.connect(func(st, hp, _ov): EventBus.emit_signal("damage_absorbed", PLAYER_ID, st, hp))
	_escape_module.escape_attempted.connect(func(thr): EventBus.emit_signal("escape_attempted", PLAYER_ID, thr))
	_escape_module.escape_success.connect(func(): EventBus.emit_signal("escape_succeeded", PLAYER_ID))
	_escape_module.escape_failed.connect(func(cur, req): EventBus.emit_signal("escape_failed", PLAYER_ID, cur, req))
	
	# Conectar a eventos de GameLoop
	if EventBus:
		EventBus.execute_combat_action.connect(_on_execute_combat_action)
		EventBus.player_turn_started.connect(_on_player_turn_started)
		EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
		EventBus.character_died.connect(_on_character_death)
		EventBus.defend_requested.connect(_on_defend_requested)
		EventBus.flee_requested.connect(_on_flee_requested)
		EventBus.enemy_turn_started.connect(_on_enemy_turn_started)
		EventBus.companion_turn_started.connect(_on_companion_turn_started)
		EventBus.combat_action_completed.connect(_on_ai_turn_closed)
		EventBus.companion_action_completed.connect(_on_companion_turn_closed)
		EventBus.combat_ended.connect(_on_combat_ended)
		EventBus.combat_preparing.connect(_on_combat_preparing)
		EventBus.reinforcement_spawned.connect(_on_reinforcement_spawned)
		EventBus.companion_joined.connect(_on_companion_joined)
		EventBus.round_started.connect(_on_round_started)
		EventBus.combat_started.connect(_on_combat_started)
	else:
		push_error("[CombatSystem] EventBus autoload not found!")
	
	# Conectar a eventos de SkillSystem
	if Skills:
		Skills.skill_used.connect(_on_skill_used)
		Skills.skill_failed.connect(_on_skill_failed)
	else:
		push_error("[CombatSystem] SkillSystem (Skills) autoload not found!")
	
	# M-2R — nadie sube los PV de un caído en combate por otro camino que C4 (veto en Resources).
	Resources.raise_guard = Callable(self, "_raise_allowed")
	print("[CombatSystem] Initialized (Refactored)")


func _process(_delta):
	pass  # Buffs gestionados por turnos, no por tiempo


# ============================================
# CALLBACKS DE GAMELOOP
# ============================================

## Callback: GameLoop ordena ejecutar una acción de combate
## Contador creciente de peticiones de acción (único por sesión).
var _request_counter: int = 0

## request_id de la acción que se está ejecutando (-1 = ninguna).
var _current_request_id: int = -1


## Los productores (jugador, enemigos, Mira) piden aquí el id de cada petición.
func next_request_id() -> int:
	_request_counter += 1
	return _request_counter


## Al acabar el combate no puede quedar estado que pase al siguiente.
func _on_combat_ended(_result: String) -> void:
	_active_buffs.clear()
	_last_attacker.clear()
	_pending_skill_context.clear()
	# IA-1c — _current_request_id ya NO se reinicia aquí: una acción letal termina el combate
	# dentro de _apply_damage y su completed/executed se emiten después con este id.
	# Se reinicia en _on_combat_started().
	_fled.clear()
	_noted.clear()
	_board.reset()
	_movement_left.clear()
	_acting_ai = ""
	_stagger_spent.clear()
	_clear_fall_state()   # Q9
	if _defense_module:
		_defense_module.reset()
	if _escape_module:
		_escape_module.reset()


enum StaggerCheck { FREE, CANCEL, ALREADY_SPENT }


## M-2R — ÚNICO sitio donde se gasta `staggered`. Cada oportunidad de actuar (acción, Defender,
## Huir, turno `skipped`) pasa por aquí: como máximo gasta un aturdimiento.
##   FREE          no está aturdido: la oportunidad sigue su curso.
##   CANCEL        estaba aturdido: gasta uno y la oportunidad se pierde.
##   ALREADY_SPENT esta oportunidad ya perdió su aturdimiento: se descarta sin gastar otro.
func _check_stagger(actor: String) -> int:
	if _stagger_spent.has(actor):
		return StaggerCheck.ALREADY_SPENT
	if not has_buff(actor, "staggered"):
		return StaggerCheck.FREE
	_stagger_spent[actor] = true
	consume_buff(actor, "staggered")
	print("[CombatSystem] 😵 %s is staggered — opportunity lost" % actor)
	EventBus.emit_signal("character_staggered", actor)
	return StaggerCheck.CANCEL


func _on_execute_combat_action(action_data: Dictionary) -> void:
	_current_request_id = int(action_data.get("request_id", -1))
	# IA-1c — aviso de inicio, con orden garantizado (el registrador de telemetría lo usa).
	EventBus.emit_signal("combat_action_started", action_data)
	var actor: String = action_data.get("actor", "")
	var skill_id: String = action_data.get("skill_id", "")
	var target: String = action_data.get("target", "")

	# Skills SELF (dodge) no necesitan target enemigo
	var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
	var is_self_target: bool = skill_def and skill_def.target_type == "SELF"

	# I-2 — en combate, quien está sin vida, caído o huido no ejecuta nada (tampoco SELF). Va antes
	# del aturdimiento y del desarme: no gasta estados, no cobra y no depende del alcance.
	if GameLoop.is_in_combat() and Resources.has_entity(actor) \
			and Resources.has_resource(actor, "health") and not _can_act_now(actor):
		print("[CombatSystem] ⛔ %s: %s (ACTOR_CANNOT_ACT)" % [actor, skill_id])
		# IA-1c — copia local: Godot pasa el miembro por puntero y un reintento anidado lo cambiaría antes de que lo lean los listeners siguientes.
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, "ACTOR_CANNOT_ACT", failed_request_id)
		return

	# --- STAGGERED: el actor pierde su acción ---
	var stagger: int = _check_stagger(actor)
	if stagger == StaggerCheck.ALREADY_SPENT:
		push_warning("[CombatSystem] %s ya perdió esta oportunidad por aturdimiento; petición descartada" % actor)
		return
	if stagger == StaggerCheck.CANCEL:
		EventBus.emit_signal("combat_action_completed", {
			"request_id": _current_request_id,
			"success": false,
			"staggered": true,
			"actor": actor
		})
		if actor == PLAYER_ID:
			EventBus.emit_signal("player_action_completed", {
				"success": false,
				"staggered": true,
				"actor": actor
			})
		return

	# --- DISARMED: bloquea skills con tags de arma ---
	if _blocked_by_disarm(actor, skill_def):
		print("[CombatSystem] 🚫 %s is disarmed — cannot use %s" % [actor, skill_id])
		EventBus.emit_signal("character_disarmed", actor, skill_id)
		# IA-1c — copia local: Godot pasa el miembro por puntero y un reintento anidado lo cambiaría antes de que lo lean los listeners siguientes.
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, "DISARMED", failed_request_id)
		# IA-1c — solo el jugador recibe el cierre de Combat; la IA gestiona su fallo.
		if actor == PLAYER_ID:
			EventBus.emit_signal("combat_action_completed", {
				"request_id": _current_request_id,
				"success": false,
				"disarmed": true,
				"actor": actor
			})
		if actor == PLAYER_ID:
			EventBus.emit_signal("player_action_completed", {
				"success": false,
				"disarmed": true,
				"actor": actor
			})
		return
	
	if target.is_empty() and not is_self_target:
		push_error("[CombatSystem] No target specified in action_data for skill: %s" % skill_id)
		# IA-1c — copia local: Godot pasa el miembro por puntero y un reintento anidado lo cambiaría antes de que lo lean los listeners siguientes.
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, "NO_TARGET", failed_request_id)
		return

	# IA-0c — INVALID_TARGET (STALE): el objetivo ya no es legal (muerto, huido o fuera del
	# combate). Se valida ANTES de cobrar coste y cooldown. Un actor que no es el jugador
	# cierra su turno sin daño con el mismo patrón que DISARMED (la IA aún no gestiona
	# fallos, IA-1); el jugador recibe solo el fallo y GameLoop le devuelve la selección.
	if not is_self_target and not _is_valid_target(target):
		print("[CombatSystem] ⛔ %s → %s: objetivo no válido (INVALID_TARGET)" % [actor, target])
		# IA-1c — copia local: Godot pasa el miembro por puntero y un reintento anidado lo cambiaría antes de que lo lean los listeners siguientes.
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, "INVALID_TARGET", failed_request_id)
		# IA-1c — ya no se cierra el turno aquí: la IA gestiona el fallo (reintento, reserva o
		# skipped) y es el único sitio que cierra el turno de un actor que no es el jugador.
		return

	# I-1 — salvo en SELF, el objetivo seleccionado debe ser un adversario del actor (ni él mismo
	# ni nadie de su bando). Mismo motivo y mismo trato que arriba, antes de cobrar nada.
	if not is_self_target and not _is_adversary(actor, target):
		print("[CombatSystem] ⛔ %s → %s: objetivo no adversario (INVALID_TARGET)" % [actor, target])
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, "INVALID_TARGET", failed_request_id)
		return
	
	# Spike 28d — técnica sin un arma de su habilidad: se rechaza antes de cobrar.
	var weapon_block: String = get_weapon_block_reason(actor, skill_id)
	if weapon_block != "":
		print("[CombatSystem] ⛔ %s: %s necesita un arma de %s" % [actor, skill_id, skill_def.weapon_skill_id])
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, weapon_block, failed_request_id)
		return

	# M-1C — alcance, también antes de cobrar. Solo actúa sobre actores sometidos.
	var range_block: String = _range_block_reason(actor, skill_def, target)
	if range_block != "":
		print("[CombatSystem] ⛔ %s → %s: %s (%s)" % [actor, target, skill_id, range_block])
		var failed_request_id: int = _current_request_id
		EventBus.emit_signal("combat_action_failed", actor, range_block, failed_request_id)
		return

	print("[CombatSystem] Executing action: %s uses %s on %s" % [actor, skill_id, target if not is_self_target else "SELF"])
	
	_pending_skill_context = {
		"actor": actor,
		"skill_id": skill_id,
		"target": target
	}
	
	var success = Skills.request_use(actor, skill_id)
	
	if not success:
		# El fallo ya lo ha emitido Skills.skill_failed → _on_skill_failed (con su código de motivo).
		_pending_skill_context.clear()

## Callback: Inicio del turno del jugador
func _on_player_turn_started() -> void:
	print("[CombatSystem] Player turn started - processing buffs and modules")

	# 0. M-1B — Presupuesto de movimiento del turno (lo no gastado del anterior se pierde).
	# Va primero: si el combate acaba dentro de este callback, combat_ended lo vacía.
	_movement_left.clear()
	_acting_ai = ""
	_stagger_spent.erase(PLAYER_ID)
	_movement_left[PLAYER_ID] = get_movement_points(PLAYER_ID)

	# 1. Ticks de recursos (bleeding, regen, drain)
	_process_resource_ticks(PLAYER_ID)

	# 2. Expirar buffs de tipo "turn" del jugador
	_expire_turn_buffs(PLAYER_ID)

	# 3. Expirar defensa si estaba activa
	_defense_module.on_player_turn_start()

	# 4. Resolver escape pendiente
	# IA-4c — un protagonista caído (p. ej. por el tick de arriba) no puede huir
	if _escape_module.is_pending() and Resources.get_resource_amount(PLAYER_ID, "health") <= 0.0:
		_escape_module.reset()
		print("[CombatSystem] Huida cancelada: el protagonista está caído")
	if _escape_module.is_pending():
		var threshold = _escape_module.get_current_threshold()
		var success = _escape_module.resolve_escape(PLAYER_ID)
		if success:
			Resources.add_resource(PLAYER_ID, "stamina", -threshold)
			print("[CombatSystem] 🏃 Escape succeeded — consumed %d stamina" % threshold)
			GameLoop.register_player_escape()   # IA-4c: misma evaluación que victoria y derrota

## M-2R — Defender y Huir también son una oportunidad: aturdido, se cancelan y gastan el
## aturdimiento (decisión b de la spec). Devuelve true si la petición queda resuelta aquí
## (cancelada, o descartada por fuera de fase) y el llamador no debe seguir.
func _special_action_staggered() -> bool:
	if GameLoop.get_current_phase() != GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		return has_buff(PLAYER_ID, "staggered") or _stagger_spent.has(PLAYER_ID)
	var stagger: int = _check_stagger(PLAYER_ID)
	if stagger == StaggerCheck.FREE:
		return false
	if stagger == StaggerCheck.CANCEL:
		# Mismo aviso que una acción cancelada (el registro de combate lo lee de aquí); GameLoop
		# lo ignora en PLAYER_ACTION_SELECT, así que el turno lo cierra la llamada siguiente.
		EventBus.emit_signal("combat_action_completed", {
			"request_id": -1,
			"success": false,
			"staggered": true,
			"actor": PLAYER_ID
		})
		GameLoop.end_player_turn_from_special_action()
	return true


## Callback: Jugador solicita defender
func _on_defend_requested(entity_id: String) -> void:
	if entity_id != PLAYER_ID:
		return
	if _special_action_staggered():
		return
	
	var activated = _defense_module.activate_defense()
	if activated:
		print("[CombatSystem] 🛡️ Player defending this turn")
	
	# Ceder turno a los enemigos a través de GameLoop
	GameLoop.end_player_turn_from_special_action()


## Callback: Jugador solicita huir
func _on_flee_requested(entity_id: String) -> void:
	if entity_id != PLAYER_ID:
		return
	if _special_action_staggered():
		return
	
	var enemy_count = GameLoop.get_active_enemies().size()
	
	# Activar escape pendiente (se resolverá al inicio del siguiente turno del jugador)
	_escape_module.attempt_escape(enemy_count)
	
	# Ceder turno a los enemigos — ellos atacan antes de que se evalúe el escape
	GameLoop.end_player_turn_from_special_action()

## Callback: inicio de turno de un enemigo
func _on_enemy_turn_started(enemy_id: String) -> void:
	_begin_ai_turn(enemy_id)            # M-2A: antes de los ticks, que pueden acabar el combate
	_process_resource_ticks(enemy_id)   # 1. aplicar efectos con turns_left actual
	_expire_turn_buffs(enemy_id)        # 2. decrementar y eliminar si llegan a 0

## Callback: inicio de turno de un companion
func _on_companion_turn_started(companion_id: String) -> void:
	_begin_ai_turn(companion_id)           # M-2A: antes de los ticks, que pueden acabar el combate
	_process_resource_ticks(companion_id)  # 1. efectos primero
	_expire_turn_buffs(companion_id)       # 2. decrementar después


## M-2A — Empieza el turno de un compañero o enemigo. Solo recibe presupuesto si su rol está en
## ai_movement_roles.
func _begin_ai_turn(actor_id: String) -> void:
	_end_ai_turn()
	_acting_ai = actor_id
	_stagger_spent.erase(actor_id)
	if is_ai_movement_enabled(actor_id):
		_movement_left[actor_id] = get_movement_points(actor_id)


func _end_ai_turn() -> void:
	if _acting_ai.is_empty():
		return
	_movement_left.erase(_acting_ai)
	_acting_ai = ""


## M-2A — El turno de IA acaba con el cierre de su acción (también `skipped`).
## M-2B — `staggered` se consume al ejecutar una acción, y un turno `skipped` no ejecuta nada.
## Con el movimiento de IA encendido el aturdido no se mueve, así que sin esto un actor fuera
## de alcance y sin reserva no saldría nunca del aturdimiento: el turno perdido también lo gasta.
func _on_ai_turn_closed(result: Dictionary) -> void:
	if not _acting_ai.is_empty() and String(result.get("actor", "")) == _acting_ai:
		# M-2R — un turno perdido gasta el aturdimiento con o sin movimiento de IA. Quien está
		# caído (o ha huido) no ha tenido oportunidad real: no gasta.
		if bool(result.get("skipped", false)) and _can_act_now(_acting_ai):
			_check_stagger(_acting_ai)
		_end_ai_turn()


## I-2 — Única definición de actor apto: con PV, sin caída y sin haber huido. No mira alcance,
## casilla ni turno.
func _can_act_now(actor: String) -> bool:
	return Resources.get_resource_amount(actor, "health") > 0.0 \
			and not _fallen.has(actor) and not _fled.has(actor)


func _on_companion_turn_closed(companion_id: String, _result: Dictionary) -> void:
	if companion_id == _acting_ai:
		_end_ai_turn()

# ============================================
# CALLBACKS DE SKILLSYSTEM
# ============================================

## Callback: SkillSystem ejecutó la habilidad exitosamente
func _on_skill_used(entity_id: String, skill_id: String):
	var target_id = _pending_skill_context.get("target", "")
	
	# Dodge es self-target: no necesita target enemigo
	var skill_def = Skills.get_skill_definition(skill_id)
	if not skill_def:
		push_error("[CombatSystem] Skill definition not found: %s" % skill_id)
		_pending_skill_context.clear()
		return
	
	# --- DODGE: solo aplica buffs, no hace tirada de ataque ---
	if skill_id == "skill.combat.dodge":
		_process_dodge(entity_id, skill_def)
		_pending_skill_context.clear()
		EventBus.emit_signal("combat_action_completed", {"success": true, "action": "dodge", "actor": entity_id, "request_id": _current_request_id})
		EventBus.emit_signal("player_action_completed", {"success": true, "action": "dodge", "actor": entity_id})
		return
	
	# --- SKILLS SELF DE DATOS (IA-0c): sin tirada; efectos BUFF, RESTORE y FLEE ---
	# Solo si la skill viene de una acción de combate en curso (contexto pendiente de esta
	# misma skill): una skill SELF fuera de combate sigue el camino de siempre.
	if skill_def.target_type == "SELF" and _pending_skill_context.get("skill_id", "") == skill_id:
		_resolve_self_skill(entity_id, skill_def)
		return

	# --- HABILIDADES DE ATAQUE: requieren target ---
	if target_id.is_empty():
		push_error("[CombatSystem] No target in pending context for skill: %s" % skill_id)
		_pending_skill_context.clear()
		return
	
	print("[CombatSystem] Resolving skill: %s → %s" % [entity_id, target_id])
	
	# IA-0c — los parámetros de la tirada salen de _get_roll_params(), la MISMA función
	# que usan las estimaciones. Aquí solo se consumen los buffs y se imprime.
	var roll_params: Dictionary = _get_roll_params(entity_id, skill_id)
	var skill_value: int = roll_params.skill_value
	var is_guaranteed: bool = roll_params.guaranteed
	var crit_bonus: int = roll_params.crit_bonus

	if DEBUG_ESTIMATES:
		_print_estimate(entity_id, target_id, skill_id)

	# precision_up: bonus temporal a la tirada (ya sumado en roll_params.skill_value)
	if roll_params.has_precision:
		consume_buff(entity_id, "precision_up")
		print("[CombatSystem] 🎯 precision_up: skill_value → %d" % skill_value)

	# critical_bonus: amplía el umbral de crítico (no se consume, dura X turnos).
	# El umbral lo calcula SkillRoller (skill_value / 20 + bonus); no se duplica aquí.
	if roll_params.has_crit_bonus:
		print("[CombatSystem] 🎯 critical_bonus activo: umbral crítico → %d" % SkillRoller.get_critical_threshold(skill_value, crit_bonus))

	# Los buffs de tirada se consumen una vez y valen para todos los disparos de la acción.
	if is_guaranteed:
		consume_buff(entity_id, "guaranteed_hit")
		print("[CombatSystem] ✨ Guaranteed hit activated!")

	# Spike 28b: el Ataque ligero tira la habilidad del arma equipada.
	var roll_skill_id: String = roll_params.skill_id
	var rolled_label: String = skill_id
	if roll_skill_id != skill_id:
		rolled_label = "%s (%s)" % [skill_id, roll_skill_id]

	# Spike 29c — una tirada por disparo ("hits" en datos; 1 en las demás). El coste y la
	# recarga ya se han cobrado una sola vez y la acción produce un único resultado.
	var shot_count: int = _skill_hit_count(skill_def)
	var shots: Array = []
	for shot_index in shot_count:
		if shot_index > 0 and Resources.get_resource_amount(target_id, "health") <= 0:
			print("[CombatSystem] 🏹 %s ya ha caído: no se tira el disparo %d/%d" % [
				target_id, shot_index + 1, shot_count])
			break
		var shot_label: String = rolled_label
		if shot_count > 1:
			shot_label = "%s [disparo %d/%d]" % [rolled_label, shot_index + 1, shot_count]
		shots.append(_resolve_shot(entity_id, skill_def, target_id, roll_params, shot_label))

	var result: Dictionary = _merge_shots(shots)

	# Notificar progresión a todos los aliados (jugador + companions), disparo a disparo
	var party: Node = get_node_or_null("/root/Party")
	var is_ally: bool = entity_id == PLAYER_ID or (party != null and party.is_in_party(entity_id))
	if is_ally:
		for shot in shots:
			var outcome: String = SkillRoller.to_progression_outcome(shot.roll_result.result)
			SkillProgression.notify_skill_outcome(
				entity_id,
				roll_skill_id,   # mejora lo que se ha tirado
				outcome
			)
			# Spike 28d — un acierto con técnica avisa también a la habilidad de arma.
			if shot.roll_result.success and skill_def.weapon_skill_id != "":
				SkillProgression.notify_skill_outcome(entity_id, skill_def.weapon_skill_id, outcome)

	result["actor"] = entity_id
	_pending_skill_context.clear()
	
	result["request_id"] = _current_request_id
	EventBus.emit_signal("combat_action_completed", result)
	EventBus.emit_signal("combat_action_executed", entity_id, skill_id, target_id, result)
	
	if entity_id == PLAYER_ID:
		EventBus.emit_signal("player_action_completed", result)
	
	if result.get("success", false):
		var crit_text = " (CRITICAL!)" if result.get("critical", false) else ""
		var special_text = " (SPECIAL!)" if result.get("special", false) else ""
		print("[CombatSystem] ✅ %s dealt %.1f damage%s%s" % [skill_id, result.get("damage", 0), crit_text, special_text])
	else:
		var fumble_text = " (FUMBLE!)" if result.get("fumble", false) else ""
		print("[CombatSystem] ❌ Skill missed%s" % fumble_text)

## Spike 29c — resuelve UN disparo: tira, aplica daño y buffs. No emite el resultado de la
## acción ni notifica progresión (lo hace _on_skill_used).
func _resolve_shot(entity_id: String, skill_def: SkillDefinition, target_id: String, roll_params: Dictionary, label: String) -> Dictionary:
	var roll_result = SkillRoller.roll_skill(roll_params.skill_value, false, roll_params.crit_bonus)

	if roll_params.guaranteed:
		roll_result.success = true
		roll_result.result = SkillRoller.RollResult.SUCCESS
		roll_result.result_name = "SUCCESS (guaranteed)"

	print("[CombatSystem] %s rolled %d vs %d%% → %s" % [
		label, roll_result.roll, roll_result.skill_value, roll_result.result_name
	])

	if not roll_result.success:
		_emit_feedback(&"miss", target_id)
		var fumble: bool = roll_result.result == SkillRoller.RollResult.FUMBLE
		if fumble:
			print("[CombatSystem] ⚠️ FUMBLE!")
		return {"success": false, "damage": 0, "roll_result": roll_result, "fumble": fumble}

	var is_critical = (roll_result.result == SkillRoller.RollResult.CRITICAL)
	# Spike 2: grado SPECIAL — cuenta como éxito (ver SkillRoller._is_success())
	# pero con su propio multiplicador de daño, menor que el de crítico.
	var is_special = (roll_result.result == SkillRoller.RollResult.SPECIAL)
	var shot: Dictionary = _process_skill_effects(entity_id, skill_def, is_critical, target_id, is_special)
	shot["roll_result"] = roll_result

	if shot.get("success", false) and shot.get("damage", 0) > 0:
		var damage = shot.get("damage", 0.0)
		var is_crit = shot.get("critical", false)
		# Daño realmente aplicado a cada objetivo (lo lee el registro de la interfaz).
		shot["hits"] = _apply_damage_by_target_type(entity_id, target_id, skill_def, damage, is_crit)

	if not target_id.is_empty():
		var target_hp: float = Resources.get_resource_amount(target_id, "health")
		if target_hp <= 0:
			shot["buffs_applied"] = []

	if shot.has("buffs_applied") and not shot.buffs_applied.is_empty():
		for buff in shot.buffs_applied:
			var recipient: String = buff.get("recipient", entity_id)
			apply_buff(recipient, buff)
	return shot


## Spike 29c — un solo resultado de acción a partir de sus disparos: acierta si acierta
## alguno, el daño es la suma y "roll_result" es la mejor tirada. "shots" guarda el detalle
## (lo lee el registro de la interfaz).
func _merge_shots(shots: Array) -> Dictionary:
	if shots.size() == 1:
		var single: Dictionary = shots[0].duplicate()
		single["shots"] = shots
		return single

	var merged: Dictionary = {"success": false, "damage": 0.0, "shots": shots}
	var best: Dictionary = shots[0].roll_result
	var hits: Array = []
	var fumbled: bool = false
	for shot in shots:
		if shot.roll_result.result > best.result:
			best = shot.roll_result
		fumbled = fumbled or bool(shot.get("fumble", false))
		if not shot.success:
			continue
		merged.success = true
		merged.damage += float(shot.get("damage", 0.0))
		merged["critical"] = bool(merged.get("critical", false)) or bool(shot.get("critical", false))
		merged["special"] = bool(merged.get("special", false)) or bool(shot.get("special", false))
		hits.append_array(shot.get("hits", []))
	merged["roll_result"] = best
	if merged.success:
		merged["hits"] = hits
	else:
		merged["fumble"] = fumbled
	return merged


## Callback: SkillSystem falló al activar la habilidad
func _on_skill_failed(entity_id: String, skill_id: String, reason: String):
	print("[CombatSystem] Skill activation failed: %s (reason: %s)" % [skill_id, reason])
	# skill_failed también salta con las skills de exploración: sin combate no hay petición que responder.
	if not GameLoop.is_in_combat():
		return
	
	# IA-1c — copia local: Godot pasa el miembro por puntero y un reintento anidado lo cambiaría antes de que lo lean los listeners siguientes.
	var failed_request_id: int = _current_request_id
	EventBus.emit_signal("combat_action_failed", entity_id, reason, failed_request_id)


# ============================================
# RESOLUCIÓN DE COMBATE
# ============================================

## Resuelve el resultado de una habilidad de combate
## Calcula daño usando AttributeResolver y procesa efectos
##
## NOTA: esta función no está en el camino real de _on_skill_used() (que
## calcula el daño llamando a _process_skill_effects() directamente) — no se
## ha tocado en Spike 2 por eso; is_special no se propaga aquí y usará el
## default (false) de _process_skill_effects() si algún día se conecta.
func _resolve_combat_skill(
	entity_id: String,
	skill_id: String,
	target_id: String,
	is_critical: bool = false
) -> Dictionary:
	var skill_def = Skills.get_skill_definition(skill_id)
	if not skill_def:
		return {"success": false, "damage": 0}
	
	# FASE C.2: Calcular daño con AttributeResolver
	var effects_result = _process_skill_effects(
		entity_id,
		skill_def,
		is_critical, 
		target_id
	)
	
	return {
		"success": true,
		"damage": effects_result.get("damage", 0.0),
		"critical": is_critical,
		"buffs_applied": effects_result.get("buffs_applied", [])
	}


## Procesa efectos de una habilidad (daño + buffs)
## Procesa efectos de una habilidad (daño + buffs)
func _process_skill_effects(
	entity_id: String,
	skill_def: SkillDefinition,
	is_critical: bool,
	target_id: String = "",    # ← NUEVO: necesario para buffs con target="target"
	is_special: bool = false   # ← Spike 2: grado SPECIAL, multiplicador propio menor que crítico
) -> Dictionary:
	var character_state = Characters.get_character_state(entity_id)
	if not character_state:
		return {"damage": 0, "buffs_applied": []}

	var damage: float = 0.0
	var buffs_applied: Array = []

	for effect in skill_def.effects:
		match effect.get("type", "").to_upper():
			"DAMAGE":
				# IA-0c — fórmula única: _effect_damage() (la usan también las estimaciones)
				var parts: Dictionary = _effect_damage(entity_id, effect, _grade_from_flags(is_critical, is_special))
				damage = parts.damage

				print("[CombatSystem] Damage calculated: %.1f (base: %.1f, modifier: %.2f, crit: %s, special: %s)" % [
					damage, parts.base, parts.modifier, is_critical, is_special
				])

			"BUFF":
				# Determinar a quién se aplica el buff
				var buff_target_field: String = effect.get("target", "self")
				var buff_recipient: String = entity_id
				if buff_target_field == "target" and not target_id.is_empty():
					buff_recipient = target_id

				# IA-0c — _build_buff() es el ÚNICO sitio que construye un buff desde un efecto
				# (lo usan también las skills SELF); copia resource_id si el efecto lo declara.
				var buff_data: Dictionary = _build_buff(effect, buff_recipient)
				buffs_applied.append(buff_data)
				print("[CombatSystem] Buff queued: %s → %s (%d turns)" % [
					buff_data.buff_type, buff_recipient, buff_data.turns_left
				])

			_:
				push_warning("[CombatSystem] Unknown effect type: %s" % effect.get("type"))

	return {
		"success": true,
		"damage": damage,
		"critical": is_critical,
		"special": is_special,
		"buffs_applied": buffs_applied
	}

## Enruta el daño a uno o varios targets según target_type de la habilidad.
##
## - SINGLE_ENEMY → aplica daño al target seleccionado (comportamiento original)
## - MULTI_ENEMY  → aplica daño a max_targets enemigos (definido en el effect del .tres)
## - AREA         → aplica daño a TODOS los enemigos vivos
##
## El parámetro target_id se usa como target principal para SINGLE_ENEMY
## y como primer target para MULTI_ENEMY si la lista está ordenada.
func _apply_damage_by_target_type(
	attacker_id: String,
	target_id: String,
	skill_def: SkillDefinition,
	damage: float,
	is_critical: bool
) -> Array:
	# IA-0c — el conjunto de objetivos alcanzados lo decide _get_hit_targets(), el mismo
	# que usan las estimaciones.
	var hit: Dictionary = _get_hit_targets(attacker_id, target_id, skill_def)
	var hit_targets: Array = hit.targets

	match skill_def.target_type:
		"SINGLE_ENEMY":
			pass

		"AREA":
			print("[CombatSystem] 💥 AREA attack hits %d enemies" % hit_targets.size())

		"MULTI_ENEMY":
			print("[CombatSystem] ⚔️ MULTI_ENEMY attack hits %d/%d enemies" % [hit_targets.size(), hit.pool_size])

		_:
			# Fallback seguro: comportamiento SINGLE
			push_warning("[CombatSystem] Unknown target_type '%s' for skill, falling back to SINGLE" % skill_def.target_type)

	var hits: Array = []
	for hit_id in hit_targets:
		var hit_data: Dictionary = _apply_damage(hit_id, damage, is_critical, attacker_id,
			_skill_armor_ignore(skill_def))
		if not hit_data.is_empty():
			hits.append(hit_data)
	return hits


## Aplica daño a una entidad
## attacker_id: quién está atacando (necesario para evasión)
## Devuelve {target, damage, evaded}, o {} si el objetivo ya estaba a 0 PV.
func _apply_damage(target_id: String, damage: float, is_critical: bool = false, attacker_id: String = "", armor_ignore: float = 0.0) -> Dictionary:
	# No aplicar daño a entidades ya a 0 HP (evita spam de _incapacitate_player)
	if Resources.get_resource_amount(target_id, "health") <= 0:
		print("[CombatSystem] %s already at 0 HP — damage ignored" % target_id)
		return {}
	# --- PRIORIDAD 1: EVASIÓN (solo jugador, solo un uso) ---
	if target_id == PLAYER_ID and has_buff(PLAYER_ID, "evasion"):
		consume_buff(PLAYER_ID, "evasion")
		EventBus.emit_signal("evasion_triggered", PLAYER_ID)
		_emit_feedback(&"evaded", PLAYER_ID)
		print("[CombatSystem] 🤸 Attack EVADED! (attacker: %s)" % attacker_id)
		return {"target": target_id, "damage": 0.0, "evaded": true}
	
	# --- ARMADURA Y BUFFS NUMÉRICOS ---
	# IA-0c — fórmula única: _mitigate_damage() (la usan también las estimaciones).
	# Aquí se imprime cada paso (log_steps = true); las estimaciones no imprimen.
	var damage_after_armor: float = _mitigate_damage(attacker_id, target_id, damage, true, 0.0, armor_ignore)["damage"]
	
	# --- PRIORIDAD 2: DEFENSA (solo jugador, todos los ataques del turno) ---
	var final_damage := int(damage_after_armor)
	if target_id == PLAYER_ID and _defense_module.is_active():
		final_damage = _defense_module.process_incoming_damage(int(damage_after_armor), PLAYER_ID)
		# ResourceSystem ya consumió stamina dentro del módulo
		# Solo aplicamos el HP residual tras absorción de stamina
		Resources.add_resource(target_id, "health", -final_damage)
	else:
		# --- PRIORIDAD 3: DAÑO NORMAL ---
		Resources.add_resource(target_id, "health", -damage_after_armor)
	
	var current_hp = Resources.get_resource_amount(target_id, "health")
	var applied_damage: float = float(final_damage) if (target_id == PLAYER_ID and _defense_module.is_active()) else damage_after_armor
	
	print("[CombatSystem] %s took %.1f damage (HP: %.1f)" % [target_id, applied_damage, current_hp])
	
	_emit_feedback(&"damage", target_id, {"amount": applied_damage, "critical": is_critical})
	
	if not attacker_id.is_empty():
		_last_attacker[target_id] = attacker_id
	EventBus.emit_signal("character_damaged", target_id, applied_damage, current_hp)
	
	if current_hp <= 0:
		EventBus.emit_signal("character_died", target_id)
	return {"target": target_id, "damage": applied_damage, "evaded": false}

# ============================================
# FÓRMULA DE DAÑO Y ESTIMACIONES (IA-0c)
# ============================================
# Una sola fórmula para el daño y para la probabilidad de acierto: el camino real
# (_on_skill_used, _process_skill_effects, _apply_damage) y las estimaciones llaman a
# las MISMAS funciones de este bloque. Las funciones puras (_get_roll_params,
# _grade_multiplier, _effect_damage, _skill_raw_damage, _mitigate_damage con
# log_steps=false, _get_hit_targets, get_grade_probabilities, get_success_chance y
# estimate_damage) no consumen buffs, no emiten señales y no tocan el RNG.

## Spike 28b. Habilidad cuyo valor se tira cuando `entity_id` usa `skill_id`.
## Normalmente es ella misma. Si declara unarmed_weapon_skill_id (Ataque ligero), es la
## del arma equipada, o esa sin arma. Si la entidad no tiene valor en la habilidad del
## arma (enemigos), su propio valor. PURO.
func get_roll_skill_id(entity_id: String, skill_id: String) -> String:
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	if definition == null or definition.unarmed_weapon_skill_id.is_empty():
		return skill_id

	var weapon_skill_id: String = definition.unarmed_weapon_skill_id
	var item: ItemDefinition = _equipped_weapon(entity_id)
	if item != null and not item.weapon_skill_id.is_empty():
		weapon_skill_id = item.weapon_skill_id

	if not Characters.get_all_skill_values(entity_id).has(weapon_skill_id):
		return skill_id
	return weapon_skill_id


## Parámetros de la tirada de un actor. PURO: no consume buffs (los consume quien
## tira de verdad). skill_value NO está recortado a 0..100: roll_skill() lo recorta.
func _get_roll_params(entity_id: String, skill_id: String) -> Dictionary:
	var roll_skill_id: String = get_roll_skill_id(entity_id, skill_id)
	var skill_value: int = Characters.get_skill_value(entity_id, roll_skill_id)
	# Spike 29b — modificador de porcentaje de la habilidad usada (Estocada precisa).
	var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
	if definition != null:
		skill_value = definition.get_roll_value(skill_value)

	var has_precision: bool = has_buff(entity_id, "precision_up")
	if has_precision:
		skill_value += int(_get_buff_value(entity_id, "precision_up"))

	var has_crit_bonus: bool = has_buff(entity_id, "critical_bonus")
	var crit_bonus: int = 0
	if has_crit_bonus:
		crit_bonus = int(_get_buff_value(entity_id, "critical_bonus"))

	return {
		"skill_id": roll_skill_id,
		"skill_value": skill_value,
		"has_precision": has_precision,
		"crit_bonus": crit_bonus,
		"has_crit_bonus": has_crit_bonus,
		"guaranteed": has_buff(entity_id, "guaranteed_hit"),
	}


## Probabilidad de cada grado para `actor_id` usando `skill_id`, con sus buffs actuales.
## guaranteed_hit fuerza SUCCESS después de la tirada (CombatSystem._on_skill_used), así
## que con ese buff el único grado posible es SUCCESS.
func get_grade_probabilities(actor_id: String, skill_id: String) -> Dictionary:
	var params: Dictionary = _get_roll_params(actor_id, skill_id)
	if params.guaranteed:
		return {
			SkillRoller.RollResult.FUMBLE: 0.0,
			SkillRoller.RollResult.FAILURE: 0.0,
			SkillRoller.RollResult.SUCCESS: 1.0,
			SkillRoller.RollResult.SPECIAL: 0.0,
			SkillRoller.RollResult.CRITICAL: 0.0,
		}
	return SkillRoller.get_grade_probabilities(params.skill_value, params.crit_bonus)


## Probabilidad de acierto de `actor_id` usando `skill_id` (0..1).
func get_success_chance(actor_id: String, skill_id: String) -> float:
	var probabilities: Dictionary = get_grade_probabilities(actor_id, skill_id)
	var chance: float = 0.0
	for grade in HIT_GRADES:
		chance += float(probabilities.get(grade, 0.0))
	return chance


## Grado de la tirada a partir de las banderas que usa _process_skill_effects().
func _grade_from_flags(is_critical: bool, is_special: bool) -> int:
	if is_critical:
		return SkillRoller.RollResult.CRITICAL
	if is_special:
		return SkillRoller.RollResult.SPECIAL
	return SkillRoller.RollResult.SUCCESS


## Multiplicador de daño de un grado para un efecto DAMAGE (única fuente).
func _grade_multiplier(effect: Dictionary, grade: int) -> float:
	match grade:
		SkillRoller.RollResult.CRITICAL:
			return float(effect.get("critical_multiplier", 2.0))
		SkillRoller.RollResult.SPECIAL:
			# Spike 2: bonus del grado SPECIAL, menor que el crítico.
			return float(effect.get("special_multiplier", 1.2))
	return 1.0


## Daño bruto de UN efecto DAMAGE (antes de armadura y buffs) para un grado.
## Spike 28c: (daño del personaje + daño del arma) × técnica × grado.
##   - "base_damage_attribute" del efecto manda si está.
##   - Sin él, quien puede empuñar armas usa el derivado del arma (o melee_damage con
##     el puño); quien no puede (enemigos) sigue con base_damage.
##   - "uses_weapon": false (piedra, magia) no mira el arma.
## Devuelve { damage, base, modifier } (base y modifier solo para el log).
func _effect_damage(entity_id: String, effect: Dictionary, grade: int) -> Dictionary:
	var uses_weapon: bool = effect.get("uses_weapon", true)
	var weapon: ItemDefinition = _equipped_weapon(entity_id) if uses_weapon else null
	var base_damage_attr: String = String(effect.get("base_damage_attribute", ""))
	if base_damage_attr.is_empty():
		if weapon != null:
			base_damage_attr = weapon.damage_attribute
		elif uses_weapon and _can_wield_weapons(entity_id):
			base_damage_attr = "melee_damage"
		else:
			base_damage_attr = "base_damage"
	var damage_modifier: float = effect.get("value", 1.0)

	var resolved_damage: float = AttributeResolver.resolve(entity_id, base_damage_attr, {})
	if weapon != null:
		resolved_damage += weapon.weapon_damage
	var damage: float = resolved_damage * damage_modifier
	damage *= _grade_multiplier(effect, grade)

	return {"damage": damage, "base": resolved_damage, "modifier": damage_modifier}


## Arma equipada, o null (puño, o entidad sin slot de arma).
func _equipped_weapon(entity_id: String) -> ItemDefinition:
	var item_id: String = Equipment.get_equipped_item(entity_id, WEAPON_SLOT)
	return Items.get_item(item_id) if not item_id.is_empty() else null


func _can_wield_weapons(entity_id: String) -> bool:
	var definition: CharacterDefinition = Characters.get_character_definition(entity_id)
	return definition != null and definition.has_equipment_slot(WEAPON_SLOT)


## Daño bruto de una skill para un grado: el del último efecto DAMAGE (igual que
## _process_skill_effects, donde cada DAMAGE sobrescribe al anterior).
func _skill_raw_damage(entity_id: String, skill_def: SkillDefinition, grade: int) -> float:
	var damage: float = 0.0
	for effect in skill_def.effects:
		if effect.get("type", "").to_upper() == "DAMAGE":
			damage = _effect_damage(entity_id, effect, grade)["damage"]
	return damage


## Spike 29b — puntos de armadura que ignora una skill: "ignore_armor" de su último
## efecto DAMAGE (el mismo que fija el daño en _skill_raw_damage).
func _skill_armor_ignore(skill_def: SkillDefinition) -> float:
	var ignored: float = 0.0
	for effect in skill_def.effects:
		if effect.get("type", "").to_upper() == "DAMAGE":
			ignored = float(effect.get("ignore_armor", 0.0))
	return ignored


## Spike 29c — tiradas que hace una skill en una acción: "hits" de su último efecto DAMAGE.
func _skill_hit_count(skill_def: SkillDefinition) -> int:
	var count: int = 1
	for effect in skill_def.effects:
		if effect.get("type", "").to_upper() == "DAMAGE":
			count = int(effect.get("hits", 1))
	return maxi(1, count)


## Daño tras armadura y buffs numéricos. Sin efectos laterales salvo el log opcional.
## Orden: armadura → weakened (atacante) → damage_bonus (atacante) → vulnerable
## (defensor) → damage_reduction (defensor) → mínimo 1.
## extra_reduction_pct (IA-0c): reducción HIPOTÉTICA en % que se apila sobre la que ya tenga
## el defensor; solo la usan las estimaciones de defensa (0 = comportamiento de siempre).
## Devuelve { damage, armor }.
func _mitigate_damage(attacker_id: String, target_id: String, damage: float, log_steps: bool = false, extra_reduction_pct: float = 0.0, armor_ignore: float = 0.0) -> Dictionary:
	# Reducción plana: damage_after_armor = max(1, damage - armor_rating).
	# El mínimo 1 garantiza que ningún ataque haga 0 daño.
	var armor: float = AttributeResolver.resolve(target_id, "armor_rating", {})
	# Spike 29b — la armadura ignorada nunca la deja por debajo de 0.
	if armor_ignore > 0.0 and armor > 0.0:
		var ignored: float = minf(armor, armor_ignore)
		armor -= ignored
		if log_steps:
			print("[CombatSystem] 🗡️ %s: se ignoran %.1f de armadura" % [target_id, ignored])
	var result: float = maxf(1.0, damage - armor)

	if not attacker_id.is_empty():
		# weakened: el atacante hace menos daño
		if has_buff(attacker_id, "weakened"):
			var weakened_val: float = _get_buff_value(attacker_id, "weakened")
			result *= maxf(0.0, 1.0 - weakened_val / 100.0)
			if log_steps:
				print("[CombatSystem] 🔻 weakened: -%.0f%% → %.1f dmg" % [weakened_val, result])

		# damage_bonus: el atacante hace más daño
		if has_buff(attacker_id, "damage_bonus"):
			var bonus_val: float = _get_buff_value(attacker_id, "damage_bonus")
			result *= (1.0 + bonus_val / 100.0)
			if log_steps:
				print("[CombatSystem] 🔺 damage_bonus: +%.0f%% → %.1f dmg" % [bonus_val, result])

	# vulnerable: el defensor recibe más daño
	if has_buff(target_id, "vulnerable"):
		var vulnerable_val: float = _get_buff_value(target_id, "vulnerable")
		result *= (1.0 + vulnerable_val / 100.0)
		if log_steps:
			print("[CombatSystem] 🔺 vulnerable: +%.0f%% → %.1f dmg" % [vulnerable_val, result])

	# damage_reduction: el defensor recibe menos daño (se aplica al final)
	if has_buff(target_id, "damage_reduction"):
		var reduction_val: float = _get_buff_value(target_id, "damage_reduction")
		result *= maxf(0.0, 1.0 - reduction_val / 100.0)
		if log_steps:
			print("[CombatSystem] 🔻 damage_reduction: -%.0f%% → %.1f dmg" % [reduction_val, result])

	if extra_reduction_pct > 0.0:
		result *= maxf(0.0, 1.0 - extra_reduction_pct / 100.0)

	result = maxf(1.0, result)
	if log_steps and armor > 0.0:
		print("[CombatSystem] 🛡️ %s armor_rating=%.1f: %.1f → %.1f dmg" % [
			target_id, armor, damage, result
		])

	return {"damage": result, "armor": armor}


## Objetivos que alcanza una skill ofensiva cuyo objetivo principal es `target_id`.
## Misma regla que aplica el camino real. Devuelve { targets, pool_size }:
## pool_size es el total de candidatos del que sale la selección (solo para el log).
## AREA y MULTI_ENEMY golpean al bando contrario a attacker_id (IA-0d, ver _get_hit_pool).
## Hoy solo las usan el jugador y Mira; el test ia0d cubre el caso de un enemigo.
## IA-0d — Pool de objetivos de una skill de área: el bando contrario a `attacker_id`.
## Un aliado conserva la lista de GameLoop (comportamiento previo); un enemigo golpea al
## jugador y a los compañeros activos (_get_opponents ya filtra objetivos legales).
## M-1C — Si el atacante está sometido al alcance, el pool se queda con los que alcanza
## `skill_id`. Lo comparten el camino real y las estimaciones.
func _get_hit_pool(attacker_id: String, skill_id: String) -> Array[String]:
	var pool: Array[String] = []
	if _is_ally(attacker_id):
		pool = GameLoop.get_active_enemies()
	else:
		pool = _get_opponents(attacker_id)
	if not _range_applies(attacker_id):
		return pool
	return _filter_in_range(attacker_id, skill_id, pool)


func _get_hit_targets(attacker_id: String, target_id: String, skill_def: SkillDefinition) -> Dictionary:
	match skill_def.target_type:
		"AREA":
			# Golpea a todos los enemigos vivos
			var all_enemies: Array[String] = _get_hit_pool(attacker_id, skill_def.id)
			return {"targets": all_enemies, "pool_size": all_enemies.size()}

		"MULTI_ENEMY":
			# Golpea hasta max_targets enemigos — se lee del primer effect con type DAMAGE
			var max_targets = 2  # fallback si no está definido en el .tres
			for effect in skill_def.effects:
				if effect.get("type", "").to_lower() == "damage":
					max_targets = effect.get("max_targets", max_targets)
					break

			var pool: Array[String] = _get_hit_pool(attacker_id, skill_def.id)
			# Priorizar el target seleccionado: colocarlo primero en la lista
			var ordered: Array[String] = []
			if target_id in pool:
				ordered.append(target_id)
			for enemy_id in pool:
				if enemy_id != target_id:
					ordered.append(enemy_id)

			var targets_hit: int = int(min(max_targets, ordered.size()))
			return {"targets": ordered.slice(0, targets_hit), "pool_size": ordered.size()}

	# SINGLE_ENEMY y cualquier otro valor: solo el objetivo principal
	return {"targets": [target_id], "pool_size": 1}


## Estimación de `attacker_id` usando `skill_id` con `target_id` como objetivo principal.
## SOLO LECTURA: no consume buffs, no emite señales, no toca el RNG.
##
## Valor esperado COMPLETO (decisión 3-A): para cada grado con acierto (SUCCESS, SPECIAL,
## CRITICAL) se calcula el daño bruto con su multiplicador, se le aplica la armadura y los
## buffs numéricos (la armadura no es lineal, por eso grado a grado) y se pondera por la
## probabilidad de ese grado. Así expected_damage coincide con la media real.
##
## Devuelve:
##   success_chance   probabilidad de acierto (0..1)
##   damage_if_hit    daño medio condicionado al acierto (suma de todos los objetivos)
##   expected_damage  success_chance × damage_if_hit (ya ponderado; suma de todos)
##   targets          objetivos alcanzados (principal primero en MULTI_ENEMY)
##   max_hit          del objetivo principal (mejor grado posible)
##   kill_possible    max_hit alcanza el tope de PV de su estado APARENTE (D1, IA-5a)
##   per_target       { id: { expected_damage, max_hit, kill_possible } }
##
## NO contempla (limitaciones conocidas, IA-1): evasión y DefenseModule del jugador
## (estado de un solo uso o de absorción por estamina, solo para PLAYER_ID); un objetivo
## con la evasión activa recibirá en realidad 0.
func estimate_damage(attacker_id: String, target_id: String, skill_id: String) -> Dictionary:
	var estimate: Dictionary = {
		"success_chance": 0.0,
		"damage_if_hit": 0.0,
		"expected_damage": 0.0,
		"max_hit": 0.0,
		"kill_possible": false,
		"targets": [],
		"per_target": {},
	}

	var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if skill_def == null or skill_def.target_type == "SELF":
		return estimate

	var probabilities: Dictionary = get_grade_probabilities(attacker_id, skill_id)
	var chance: float = 0.0
	for grade in HIT_GRADES:
		chance += float(probabilities.get(grade, 0.0))
	estimate.success_chance = chance

	var hit: Dictionary = _get_hit_targets(attacker_id, target_id, skill_def)
	estimate.targets = hit.targets

	var total_expected: float = 0.0
	for hit_id in hit.targets:
		var hp: float = Resources.get_resource_amount(hit_id, "health")
		if hp <= 0.0:
			continue   # _apply_damage ignora a quien ya está a 0 PV

		var on_target: Dictionary = _expected_on_target(attacker_id, hit_id, skill_def, probabilities)
		var expected: float = on_target.expected
		var max_hit: float = on_target.max_hit
		var kills: bool = max_hit >= _get_apparent_hp_ceiling(hit_id)

		total_expected += expected
		estimate.per_target[hit_id] = {
			"expected_damage": expected,
			"max_hit": max_hit,
			"kill_possible": kills,
		}
		if hit_id == target_id:
			estimate.max_hit = max_hit
			estimate.kill_possible = kills

	# Spike 29c — con varios disparos, acertar es acertar alguno.
	chance = 1.0 - pow(1.0 - chance, _skill_hit_count(skill_def))
	estimate.success_chance = chance

	estimate.expected_damage = total_expected
	if chance > 0.0:
		estimate.damage_if_hit = total_expected / chance
	return estimate


## Traza de validación (DEBUG_ESTIMATES): imprime la estimación de la acción que se va a tirar.
func _print_estimate(attacker_id: String, target_id: String, skill_id: String) -> void:
	var estimate: Dictionary = estimate_damage(attacker_id, target_id, skill_id)
	print("[CombatSystem] 📐 estimate %s → %s (%s): acierto %.3f · daño si acierta %.2f · esperado %.2f · mata: %s · objetivos %s" % [
		attacker_id, target_id, skill_id,
		estimate.success_chance, estimate.damage_if_hit, estimate.expected_damage,
		estimate.kill_possible, str(estimate.targets)
	])


## Daño esperado de `attacker_id` contra UN objetivo con la skill dada (IA-0c).
## Valor esperado COMPLETO grado a grado (SUCCESS, SPECIAL, CRITICAL): la armadura no es
## lineal, así que el daño de cada grado se mitiga por separado y se pondera por su
## probabilidad. Lo usan estimate_damage() y la estimación de defensa.
## extra_reduction_pct: reducción hipotética (ver _mitigate_damage).
## Devuelve { expected, max_hit } de la acción entera (todos sus disparos).
func _expected_on_target(attacker_id: String, hit_id: String, skill_def: SkillDefinition, probabilities: Dictionary, extra_reduction_pct: float = 0.0) -> Dictionary:
	var expected: float = 0.0
	var max_hit: float = 0.0
	for grade in HIT_GRADES:
		var probability: float = float(probabilities.get(grade, 0.0))
		if probability <= 0.0:
			continue
		var raw: float = _skill_raw_damage(attacker_id, skill_def, grade)
		var dealt: float = 0.0
		if raw > 0.0:   # el camino real solo aplica daño si damage > 0
			dealt = _mitigate_damage(attacker_id, hit_id, raw, false, extra_reduction_pct,
				_skill_armor_ignore(skill_def))["damage"]
		expected += probability * dealt
		max_hit = maxf(max_hit, dealt)
	# Spike 29c — cada disparo se mitiga por separado (la armadura resta en cada uno).
	var count: int = _skill_hit_count(skill_def)
	return {"expected": expected * count, "max_hit": max_hit * count}


# ============================================
# SKILLS SELF DE DATOS (IA-0c)
# ============================================
# Una skill SELF no tira dado de ataque. Sus efectos son datos:
#   BUFF     buff sobre el propio actor (misma construcción que los buffs de ataque)
#   RESTORE  recupera `value` de `resource_id` de golpe, sin pasar del máximo
#   FLEE     el actor abandona el combate (solo enemigos; marca FLED y emite enemy_fled)
# `dodge` pasa por _build_buff() (IA-0d): sus efectos declaran `expires_on: "use"`,
# y _process_dodge() solo añade la animación.

## ÚNICO constructor de buffs a partir de un efecto BUFF.
## `duration` son TURNOS DEL DUEÑO del buff (0 = se consume al primer uso). En un efecto
## DAMAGE, en cambio, `duration` es tiempo de animación en segundos.
func _build_buff(effect: Dictionary, recipient: String) -> Dictionary:
	var duration: int = effect.get("duration", 1)
	# IA-0d — un efecto puede declarar `expires_on` ("use" / "turn"); sin él se deriva de duration
	var expires_on: String = String(effect.get("expires_on", "use" if duration == 0 else "turn"))
	var by_use: bool = (expires_on == "use")
	var buff_data: Dictionary = {
		"buff_type":  effect.get("buff_type", "unknown"),
		"value":      effect.get("value", 0.0),
		"expires_on": expires_on,
		"turns_left": duration if (duration > 0 and not by_use) else 0,
		"uses_left":  1 if by_use else 0,
		"recipient":  recipient
	}
	if effect.has("resource_id"):
		buff_data["resource_id"] = effect.get("resource_id", "")
	return buff_data


## Resuelve una skill SELF de datos y cierra la acción.
func _resolve_self_skill(entity_id: String, skill_def: SkillDefinition) -> void:
	print("[CombatSystem] 🧪 SELF skill: %s uses %s" % [entity_id, skill_def.id])

	var restored: Dictionary = {}
	var fled: bool = false
	var defended: bool = false
	var buffs_applied: Array = []

	for effect in skill_def.effects:
		match String(effect.get("type", "")).to_upper():
			"BUFF":
				var buff_data: Dictionary = _build_buff(effect, entity_id)
				apply_buff(entity_id, buff_data)
				buffs_applied.append(buff_data.duplicate())
				if String(effect.get("buff_type", "")) in AIScales.get_value("effect_value.defense_buffs", []):
					defended = true

			"RESTORE":
				var resource_id: String = String(effect.get("resource_id", ""))
				var added: float = _apply_restore(entity_id, resource_id, float(effect.get("value", 0.0)))
				restored[resource_id] = float(restored.get(resource_id, 0.0)) + added

			"FLEE":
				if _apply_flee(entity_id):
					fled = true

			_:
				push_warning("[CombatSystem] Efecto '%s' no soportado en una skill SELF (%s)" % [effect.get("type"), skill_def.id])

	_pending_skill_context.clear()
	var result: Dictionary = {
		"success": true,
		"action": "self",
		"skill_id": skill_def.id,
		"actor": entity_id,
		"request_id": _current_request_id,
		"restored": restored,
		"fled": fled,
		"defended": defended,
		"buffs_applied": buffs_applied,
	}
	EventBus.emit_signal("combat_action_completed", result)
	if entity_id == PLAYER_ID:
		EventBus.emit_signal("player_action_completed", result)


## Efecto RESTORE. Devuelve lo realmente añadido (nunca pasa del máximo ni resta).
func _apply_restore(entity_id: String, resource_id: String, amount: float) -> float:
	if resource_id.is_empty() or not Resources.has_resource(entity_id, resource_id):
		push_warning("[CombatSystem] RESTORE sin recurso válido ('%s') para %s" % [resource_id, entity_id])
		return 0.0
	if amount < 0.0:
		push_warning("[CombatSystem] RESTORE con valor negativo (%.1f) ignorado" % amount)
		return 0.0

	var state: ResourceState = Resources.get_resource_state(entity_id, resource_id)
	var room: float = maxf(0.0, state.max_effective - state.current)
	var to_add: float = minf(amount, room)
	if to_add > 0.0:
		Resources.add_resource(entity_id, resource_id, to_add)
	print("[CombatSystem] 💚 RESTORE: %s +%.1f %s (pedido %.1f, hueco %.1f)" % [entity_id, to_add, resource_id, amount, room])
	return to_add


## Efecto FLEE. Solo enemigos: la huida del jugador sigue siendo EscapeModule y Mira no
## tiene huida en el MVP. Combat marca FLED y emite la señal; GameLoop retira al
## combatiente al cerrar la acción en curso y reevalúa la victoria.
func _apply_flee(entity_id: String) -> bool:
	if _is_ally(entity_id):
		push_warning("[CombatSystem] FLEE solo es para enemigos: ignorado para %s" % entity_id)
		return false
	if is_fled(entity_id):
		return false
	_fled[entity_id] = true
	# M-1A — el huido libera su casilla antes de avisar: quien oiga enemy_fled ya la ve libre.
	# M-2R — los caídos también la liberan (resolve_fall).
	_board.remove(entity_id)
	print("[CombatSystem] 🏃 %s huye del combate (FLED)" % entity_id)
	EventBus.emit_signal("enemy_fled", entity_id)
	_process_recovery_queue()   # Q3: la casilla liberada puede levantar a alguien
	return true


## IA-1a — Bando del combatiente: &"ally" (protagonista y party) o &"enemy". Envuelve _is_ally().
func get_side(entity_id: String) -> StringName:
	return CombatTags.SIDE_ALLY if _is_ally(entity_id) else CombatTags.SIDE_ENEMY


## IA-1a — Combatientes de un bando que siguen en el combate (no huidos), con los caídos (0 PV)
## incluidos: el snapshot los necesita (p. ej. `protect` con el protagonista caído). Quien
## elija objetivos filtra con `targetable`. SOLO LECTURA. Reutiliza la misma lógica de bandos
## que _get_opponents(); unificarlas queda como pendiente de limpieza.
func get_combatant_ids(side: StringName) -> Array[String]:
	var pool: Array[String] = []
	if side == CombatTags.SIDE_ALLY:
		pool.append(PLAYER_ID)
		var party: Node = get_node_or_null("/root/Party")
		if party:
			for companion_id in party.get_active_members():
				pool.append(companion_id)
	else:
		pool = GameLoop.get_active_enemies()
	var result: Array[String] = []
	for entity_id in pool:
		if not is_fled(entity_id) and Resources.has_entity(entity_id):
			result.append(entity_id)
	return result


## ¿Ha huido este combatiente en el combate en curso?
func is_fled(entity_id: String) -> bool:
	return _fled.has(entity_id)


# ============================================
# TABLERO (M-1A) — SOLO LECTURA
# ============================================

## Casilla del combatiente en el combate en curso; CombatBoardState.INVALID_CELL si no tiene.
func get_cell(entity_id: String) -> Vector2i:
	return _board.cell_of(entity_id)


## Columnas y filas del tablero.
func get_board_size() -> Vector2i:
	return _board.size()


## Quién ocupa la casilla ("" si está libre o fuera del tablero).
func get_occupant(cell: Vector2i) -> String:
	return _board.occupant_at(cell)


## ¿Está en el combate pero aún sin casilla (tablero lleno)? Se reintenta cada ronda.
func is_board_pending(entity_id: String) -> bool:
	return _board.is_pending(entity_id)


# ============================================
# MOVIMIENTO (M-1B)
# ============================================
# Combat valida y ejecuta; la vista solo recibe EventBus.combatant_moved y la anima. El estado
# (casillas y presupuesto) ya es coherente cuando se emite: Combat no espera a ninguna animación.

## Entero de puntos que da un valor resuelto de `movement_points`: redondeo al más próximo
## (mitades hacia arriba, con MOVEMENT_ROUND_EPSILON) y mínimo 0.
static func movement_points_from_value(value: float) -> int:
	return maxi(0, floori(value + 0.5 + MOVEMENT_ROUND_EPSILON))


## Puntos de movimiento por turno de la entidad (con modificadores). Existe para todas; en M-1B
## solo se usa el del protagonista. 0 si no está registrada.
func get_movement_points(entity_id: String) -> int:
	if not Characters.has_entity(entity_id):
		return 0
	return movement_points_from_value(AttributeResolver.resolve(entity_id, MOVEMENT_DERIVED_ID, {}))


## Puntos que le quedan en el turno en curso; 0 fuera de su turno y para quien no tiene presupuesto.
func get_movement_left(entity_id: String) -> int:
	return int(_movement_left.get(entity_id, 0))


## Casillas a las que llega con los puntos que le quedan, en el orden de descubrimiento de la
## búsqueda. Solo mira el presupuesto: no comprueba la fase (request_move sí).
func get_reachable_cells(entity_id: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _board.reachable(entity_id, get_movement_left(entity_id)):
		cells.append(cell)
	return cells


## Pide mover a `entity_id` hasta `cell`. Devuelve {ok, reason, path, cost, remaining}.
## Motivos, en este orden: NOT_ENABLED y NOT_YOUR_TURN (solo quien no es el protagonista: su rol
## no está en ai_movement_roles / no es su turno), WRONG_PHASE, NO_CELL, OUT_OF_BOARD, OCCUPIED,
## UNREACHABLE (no hay camino libre aunque sobrasen puntos; también la casilla propia), NO_BUDGET
## (hay camino pero cuesta más de lo que queda). Si es válida: mueve, descuenta y DESPUÉS emite
## combatant_moved. Esa emisión síncrona al final es contrato (M-2A): la arena toma dentro de ella
## la retención de presentación que el AIDecisionRunner espera justo después.
func request_move(entity_id: String, cell: Vector2i) -> Dictionary:
	if entity_id != PLAYER_ID:
		if not is_ai_movement_enabled(entity_id):
			return _move_result(false, "NOT_ENABLED", entity_id)
		if entity_id != _acting_ai:
			return _move_result(false, "NOT_YOUR_TURN", entity_id)
	if not GameLoop.is_in_combat() or GameLoop.get_current_phase() != _move_phase_of(entity_id):
		return _move_result(false, "WRONG_PHASE", entity_id)
	if not _board.has(entity_id):
		return _move_result(false, "NO_CELL", entity_id)
	if not _board.is_inside(cell):
		return _move_result(false, "OUT_OF_BOARD", entity_id)
	var occupant: String = _board.occupant_at(cell)
	if not occupant.is_empty() and occupant != entity_id:
		return _move_result(false, "OCCUPIED", entity_id)
	var board_size: Vector2i = _board.size()
	var path: Array[Vector2i] = _board.path_to(entity_id, cell, board_size.x * board_size.y)
	if path.is_empty():
		return _move_result(false, "UNREACHABLE", entity_id)
	var cost: int = path.size()
	if cost > get_movement_left(entity_id):
		return _move_result(false, "NO_BUDGET", entity_id)
	var origin: Vector2i = _board.cell_of(entity_id)
	if not _board.move(entity_id, cell):
		return _move_result(false, "UNREACHABLE", entity_id)
	_movement_left[entity_id] = get_movement_left(entity_id) - cost
	var remaining: int = get_movement_left(entity_id)
	EventBus.combatant_moved.emit(entity_id, origin, cell, path, cost, remaining)
	_process_recovery_queue()   # Q3/Q4: la casilla de origen ya está libre y el tablero coherente
	return {"ok": true, "reason": "", "path": path, "cost": cost, "remaining": remaining}


# ============================================
# CAÍDOS (M-2R, R-1)
# ============================================
# Un caído no ocupa casilla. Combat recuerda la casilla de caída; levantarse (C4) es una única
# operación: casilla, PV y salida del estado de caído, todo o nada. La cola de recuperación
# (FIFO) guarda las recuperaciones comprometidas que no encontraron casilla. Solo son
# recuperables el protagonista y los compañeros del grupo, mientras dure el combate.

## id -> {"cell": Vector2i, "seq": int, "recoverable": bool}. `seq` ordena las caídas (V2, V3).
var _fallen: Dictionary = {}
var _fall_seq: int = 0
## Entradas {"id": String, "hp": float} en orden de llegada.
var _recovery_queue: Array[Dictionary] = []
var _queue_busy: bool = false
var _queue_again: bool = false
## Combatientes cuyo salto de PV desde 0 está autorizado en este momento (C4 y rescate).
var _hp_authorized: Dictionary = {}


func _clear_fall_state() -> void:
	_fallen.clear()
	_fall_seq = 0
	_recovery_queue.clear()
	_queue_busy = false
	_queue_again = false
	_hp_authorized.clear()


## Veto de Resources: un recurso `health` no sube desde 0 durante el combate salvo C4/rescate.
func _raise_allowed(entity_id: String, resource_id: String) -> bool:
	if resource_id != "health" or not GameLoop.is_in_combat():
		return true
	return _hp_authorized.has(entity_id)


## ¿Ha caído y sigue sin levantarse? (también los terminales: abatidos)
func is_fallen(entity_id: String) -> bool:
	return _fallen.has(entity_id)


## ¿Debe el puente de objetos rechazar un consumible para este combatiente?
func blocks_item_use(entity_id: String) -> bool:
	return GameLoop.is_in_combat() and _fallen.has(entity_id)


## Casilla de caída de `entity_id` (INVALID_CELL si no ha caído o no tenía).
func get_fall_cell(entity_id: String) -> Vector2i:
	if not _fallen.has(entity_id):
		return CombatBoardState.INVALID_CELL
	return _fallen[entity_id]["cell"]


## Caídos cuya casilla de caída es `cell`, del más antiguo al más reciente (V2, V3). Solo lectura.
func get_fallen_in_cell(cell: Vector2i) -> Array[String]:
	var found: Array[Dictionary] = []
	for entity_id: String in _fallen:
		if _fallen[entity_id]["cell"] == cell:
			found.append({"id": entity_id, "seq": _fallen[entity_id]["seq"]})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seq"]) < int(b["seq"]))
	var ids: Array[String] = []
	for entry in found:
		ids.append(String(entry["id"]))
	return ids


## Copia de la cola, en orden. Solo lectura.
func get_recovery_queue() -> Array[Dictionary]:
	return _recovery_queue.duplicate(true)


## Q8, pasos 2 y 4-5. GameLoop la llama tras actualizar el estado del que cae (paso 3) y antes de
## evaluar el resultado (paso 6). Idempotente: un segundo character_died del mismo combatiente
## (dos sangrados en el mismo tick) no hace nada.
func resolve_fall(entity_id: String) -> void:
	if not GameLoop.is_in_combat() or _fallen.has(entity_id):
		return
	_register_fall(entity_id)
	_process_recovery_queue()


## Pasos 2 y 4: anota la casilla de caída y libera la casilla. Sin comprobar el estado del combate.
func _register_fall(entity_id: String) -> void:
	if _fallen.has(entity_id):
		return
	var cell: Vector2i = _board.cell_of(entity_id)
	_fall_seq += 1
	_fallen[entity_id] = {"cell": cell, "seq": _fall_seq, "recoverable": _is_recoverable_role(entity_id)}
	_board.remove(entity_id)
	EventBus.combatant_fell.emit(entity_id, cell)


## Lista blanca: solo el protagonista y los compañeros del grupo se levantan. Los enemigos
## abatidos y los huidos son terminales, y cualquier estado nuevo lo será mientras no se añada aquí.
func _is_recoverable_role(entity_id: String) -> bool:
	if is_fled(entity_id):
		return false
	if entity_id == PLAYER_ID:
		return true
	var party: Node = get_node_or_null("/root/Party")
	return party != null and party.is_in_party(entity_id)


## Paso 1 de una solicitud: ¿se puede levantar a `entity_id` ahora mismo?
func _can_recover(entity_id: String) -> bool:
	if not GameLoop.is_in_combat() or not _fallen.has(entity_id):
		return false
	return bool(_fallen[entity_id]["recoverable"]) and _is_recoverable_role(entity_id)


## C3: la casilla de caída si está libre; si no, la libre más cercana de todo el tablero
## (Chebyshev; después menor y, después menor x). INVALID_CELL si no queda ninguna.
func _pick_stand_cell(entity_id: String) -> Vector2i:
	var preferred: Vector2i = _fallen[entity_id]["cell"]
	if preferred == CombatBoardState.INVALID_CELL:
		preferred = Vector2i.ZERO
	if _board.is_free(preferred):
		return preferred
	var best: Vector2i = CombatBoardState.INVALID_CELL
	var best_distance: int = 0
	var board_size: Vector2i = _board.size()
	for y in board_size.y:
		for x in board_size.x:
			var candidate := Vector2i(x, y)
			if not _board.is_free(candidate):
				continue
			var d: int = CombatBoardState.distance(preferred, candidate)
			if best == CombatBoardState.INVALID_CELL or d < best_distance:
				best = candidate
				best_distance = d
	return best


## Solicitud de recuperación (§2.3): un objeto o habilidad intenta levantar a `entity_id`.
## `cost` es un Callable() -> bool que gasta el recurso (paso 4); false = no se pudo pagar.
## Rechazada (sin gastar nada ni encolar nada) si no es recuperable o no hay casilla.
## Devuelve {"ok": bool, "reason": String, "cell": Vector2i}.
func request_stand_up(entity_id: String, hp: float, cost: Callable = Callable()) -> Dictionary:
	if hp <= 0.0:
		return _stand_result(false, "INVALID_HP")
	if not _can_recover(entity_id):                       # 1
		return _stand_result(false, "NOT_RECOVERABLE")
	var cell: Vector2i = _pick_stand_cell(entity_id)      # 2
	if cell == CombatBoardState.INVALID_CELL:
		return _stand_result(false, "NO_CELL")
	if not _board.place(entity_id, cell):                 # 3: se reserva la casilla
		return _stand_result(false, "NO_CELL")
	if cost.is_valid() and not bool(cost.call()):         # 4
		_release_reservation(entity_id)
		return _stand_result(false, "COST_FAILED")
	if not _can_recover(entity_id):                       # el coste pudo cambiar el combate
		_release_reservation(entity_id)
		return _stand_result(false, "NOT_RECOVERABLE")
	_finish_stand_up(entity_id, hp)                       # 5
	return _stand_result(true, "", cell)


## Recuperación comprometida (§2.3): el coste ya está resuelto. Con casilla, se levanta; sin ella,
## se encola (Q2: una sola entrada por combatiente, posición conservada, mayor PV).
## Devuelve {"result": "stood_up" | "queued" | "discarded"}.
func commit_stand_up(entity_id: String, hp: float) -> Dictionary:
	if hp <= 0.0 or not _can_recover(entity_id):
		return {"result": "discarded"}
	for entry in _recovery_queue:
		if entry["id"] == entity_id:
			entry["hp"] = maxf(float(entry["hp"]), hp)
			return {"result": "queued"}
	_recovery_queue.append({"id": entity_id, "hp": hp})
	_process_recovery_queue()
	for entry in _recovery_queue:
		if entry["id"] == entity_id:
			return {"result": "queued"}
	return {"result": "stood_up"}


## Q3-Q7. Sin reentradas: si algo vuelve a pedirlo mientras corre, se anota y lo atiende el mismo bucle.
func _process_recovery_queue() -> void:
	if _queue_busy:
		_queue_again = true
		return
	_queue_busy = true
	while true:
		_queue_again = false
		while not _recovery_queue.is_empty():
			var entry: Dictionary = _recovery_queue[0]
			var entity_id: String = entry["id"]
			if not _can_recover(entity_id):               # Q7
				_recovery_queue.pop_front()
				continue
			var cell: Vector2i = _pick_stand_cell(entity_id)
			if cell == CombatBoardState.INVALID_CELL:     # Q5: sin casillas, se para
				break
			_recovery_queue.pop_front()                   # Q6: fuera de la cola antes de emitir nada
			_board.place(entity_id, cell)
			_finish_stand_up(entity_id, float(entry["hp"]))
		if not _queue_again:
			break
	_queue_busy = false


## C4, con la casilla ya ocupada por `entity_id`: PV y salida del estado de caído.
func _finish_stand_up(entity_id: String, hp: float) -> void:
	var cell: Vector2i = _board.cell_of(entity_id)
	_fallen.erase(entity_id)
	_hp_authorized[entity_id] = true
	if entity_id == PLAYER_ID:
		Resources.set_resource(entity_id, "health", hp)
	else:
		Party.revive(entity_id, hp)
	_hp_authorized.erase(entity_id)
	GameLoop.notify_combatant_stood_up(entity_id)
	print("[CombatSystem] ✨ %s se levanta en %s con %.0f PV" % [entity_id, str(cell), hp])
	EventBus.combatant_stood_up.emit(entity_id, cell, hp)


func _release_reservation(entity_id: String) -> void:
	if _board.has(entity_id):
		_board.remove(entity_id)


func _stand_result(ok: bool, reason: String, cell: Vector2i = CombatBoardState.INVALID_CELL) -> Dictionary:
	return {"ok": ok, "reason": reason, "cell": cell}


## Excepción de §2.4: tras ganar, GameLoop levanta al protagonista con `hp` justo antes de acabar el
## combate. No pasa por casilla ni por cola: el combate ya está decidido.
func rescue_after_victory(entity_id: String, hp: float) -> void:
	_hp_authorized[entity_id] = true
	Resources.set_resource(entity_id, "health", hp)
	_hp_authorized.erase(entity_id)
	_fallen.erase(entity_id)


## M-2A — Fase en la que puede moverse cada actor.
func _move_phase_of(entity_id: String) -> GameLoopSystem.TurnPhase:
	if entity_id == PLAYER_ID:
		return GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
	if _is_ally(entity_id):
		return GameLoopSystem.TurnPhase.COMPANION_ACTION_RESOLVE
	return GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE


## M-2A — ¿Puede moverse `entity_id` por IA? (su rol está en ai_movement_roles).
func is_ai_movement_enabled(entity_id: String) -> bool:
	if ai_movement_roles.is_empty() or entity_id == PLAYER_ID:
		return false
	return ai_movement_roles.has("companion" if _is_ally(entity_id) else "enemy")


## M-2D.2 — ¿Desempata `entity_id` a favor de un oponente alcanzable? (tie_reachable_roles).
func is_tie_reachable_enabled(entity_id: String) -> bool:
	if tie_reachable_roles.is_empty() or entity_id == PLAYER_ID:
		return false
	return tie_reachable_roles.has("companion" if _is_ally(entity_id) else "enemy")


## M-2A — ¿Es `entity_id` el compañero o enemigo cuyo turno está en curso?
func is_ai_turn_of(entity_id: String) -> bool:
	return not _acting_ai.is_empty() and entity_id == _acting_ai


## M-2A — Oponentes legales de `actor_id` (vivos, no huidos, en el combate), ordenados por id.
func get_opponent_ids(actor_id: String) -> Array[String]:
	var result: Array[String] = _get_opponents(actor_id)
	result.sort()
	return result


## M-2A — COPIA del tablero (dimensiones y ocupación) para el planificador de movimiento.
## Cambiarla no afecta al combate: el módulo propio de Combat no sale de aquí.
func get_board_snapshot() -> CombatBoardState:
	var copy := CombatBoardState.new()
	var board_size: Vector2i = _board.size()
	copy.configure({"columns": board_size.x, "rows": board_size.y})
	for entity_id in _board.placed_ids():
		copy.place(entity_id, _board.cell_of(entity_id))
	return copy


func _move_result(ok: bool, reason: String, entity_id: String) -> Dictionary:
	var path: Array[Vector2i] = []
	return {"ok": ok, "reason": reason, "path": path, "cost": 0, "remaining": get_movement_left(entity_id)}


## Fuera de la acción del protagonista el presupuesto vale 0 (turnos de compañeros y enemigos,
## fin de ronda, incapacitado). PLAYER_ACTION_SELECT y PLAYER_ACTION_RESOLVE lo conservan.
func _on_turn_phase_changed(new_phase: int) -> void:
	if new_phase != GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT and new_phase != GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE:
		# M-2A — solo el del protagonista: el de un actor de IA dura hasta que acaba su turno.
		_movement_left.erase(PLAYER_ID)


# ============================================
# ALCANCE (M-1C)
# ============================================
# get_attack_range, is_in_range y get_targets_in_range responden siempre, se exija o no
# (los usa la interfaz). Exigirlo es otra cosa: todo rechazo o filtrado pasa antes por
# is_range_enforced(), que con range_enforced_roles vacío sale sin mirar el tablero.

## Alcance en casillas de `actor_id` usando `skill_id`: el propio de la habilidad y, si no
## lo declara, el del arma equipada (o unarmed_range sin arma, si la habilidad lo admite).
## 0 con push_error si no hay ninguna fuente.
func get_attack_range(actor_id: String, skill_id: String) -> int:
	var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if skill_def == null:
		push_error("[CombatSystem] Alcance de una skill desconocida: %s" % skill_id)
		return 0
	var reach: int = _resolve_attack_range(actor_id, skill_def)
	if reach <= 0:
		push_error("[CombatSystem] %s no tiene alcance para %s: ni range_cells ni un arma con weapon_range" % [skill_id, actor_id])
	return reach


## M-2A — Alcance de `actor_id` con la skill, o 0 si no hay ninguna fuente. Sin avisos.
func _resolve_attack_range(actor_id: String, skill_def: SkillDefinition) -> int:
	if skill_def.range_cells > 0:
		return skill_def.range_cells
	var uses_weapon: bool = skill_def.weapon_skill_id != "" or skill_def.unarmed_weapon_skill_id != ""
	if uses_weapon and _can_wield_weapons(actor_id):
		var weapon: ItemDefinition = _equipped_weapon(actor_id)
		if weapon != null:
			if weapon.weapon_range > 0:
				return weapon.weapon_range
		elif skill_def.unarmed_weapon_skill_id != "":
			return _unarmed_range
	return 0


## M-2A — Alcance del ataque sin arma ("unarmed_range" en los datos).
func get_unarmed_range() -> int:
	return _unarmed_range


## M-2A — Acciones ofensivas que `actor_id` puede ejecutar AHORA, con su alcance:
## [{ "skill_id": String, "range": int }], ordenadas por skill_id. SOLO LECTURA; cada llamada
## devuelve diccionarios nuevos. Ofensiva = etiqueta de ataque y objetivo distinto de SELF;
## utilizable = el mismo criterio que get_candidates (_is_usable_now). Sin anticipar
## recuperaciones. Vacío si el actor está caído, ha huido, está fuera del combate o no tiene ninguna.
func get_offensive_ranges(actor_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not Skills.has_entity(actor_id) or not _is_valid_target(actor_id):
		return result
	for entry in Skills.get_entity_skill_snapshot(actor_id):
		if entry.mode != "COMBAT" or not entry.is_unlocked:
			continue
		var skill_id: String = entry.skill_id
		var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if not _is_usable_now(actor_id, skill_id, skill_def):
			continue
		if skill_def.target_type == "SELF" or not _derive_tags(actor_id, skill_def).has(CombatTags.TAG_ATTACK):
			continue
		var reach: int = _resolve_attack_range(actor_id, skill_def)
		if reach > 0:
			result.append({"skill_id": skill_id, "range": reach})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.skill_id < b.skill_id)
	return result


## Solo geometría: ¿está `target_id` a alcance de `actor_id` con `skill_id`? No mira si el
## alcance se exige. false si alguno de los dos no tiene casilla.
func is_in_range(actor_id: String, skill_id: String, target_id: String) -> bool:
	var from: Vector2i = _board.cell_of(actor_id)
	var to: Vector2i = _board.cell_of(target_id)
	if from == CombatBoardState.INVALID_CELL or to == CombatBoardState.INVALID_CELL:
		return false
	var reach: int = get_attack_range(actor_id, skill_id)
	return reach > 0 and CombatBoardState.distance(from, to) <= reach


## Oponentes legales de `actor_id` que están a alcance de `skill_id`.
func get_targets_in_range(actor_id: String, skill_id: String) -> Array[String]:
	return _filter_in_range(actor_id, skill_id, _get_opponents(actor_id))


## ¿Se le exige el alcance a `actor_id`?
func is_range_enforced(actor_id: String) -> bool:
	if range_enforced_roles.is_empty():
		return false
	var role: String = "enemy"
	if actor_id == PLAYER_ID:
		role = "player"
	elif _is_ally(actor_id):
		role = "companion"
	return range_enforced_roles.has(role)


## Condición común de los tres puntos de aplicación: rol sometido, combate de GameLoop y
## un tablero en uso. is_range_enforced va primero para no consultar nada más en producción.
func _range_applies(actor_id: String) -> bool:
	return is_range_enforced(actor_id) and GameLoop.is_in_combat() \
		and not _board.placed_ids().is_empty()


func _filter_in_range(actor_id: String, skill_id: String, ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for entity_id in ids:
		if is_in_range(actor_id, skill_id, entity_id):
			result.append(entity_id)
	return result


## "" si la acción puede seguir; NO_ATTACKER_CELL u OUT_OF_RANGE si el alcance la impide.
func _range_block_reason(actor_id: String, skill_def: SkillDefinition, target_id: String) -> String:
	if skill_def == null or skill_def.target_type == "SELF" or not _range_applies(actor_id):
		return ""
	if not _board.has(actor_id):
		return "NO_ATTACKER_CELL"
	if not is_in_range(actor_id, skill_def.id, target_id):
		return "OUT_OF_RANGE"
	return ""


# ============================================
# CANDIDATAS, AMENAZA Y CONDICIONES VISIBLES (IA-0c) — SOLO LECTURA
# ============================================
# Nada de este bloque consume buffs, emite señales ni toca el RNG. Nadie lo llama aún en
# producción: lo usará la IA (IA-1). Las escalas y tablas salen de data/ai/ai_scales.json.

## ¿Es aliado del protagonista (él mismo o un miembro de la party)?
func _is_ally(entity_id: String) -> bool:
	if entity_id == PLAYER_ID:
		return true
	var party: Node = get_node_or_null("/root/Party")
	return party != null and party.is_in_party(entity_id)


## I-1 — ¿Puede clasificarse en un bando para esta acción? No basta con que la entidad exista:
## en combate debe estar en participants o ser del grupo. No mira vida ni huida.
func _has_side(entity_id: String) -> bool:
	if entity_id.is_empty() or not Resources.has_entity(entity_id):
		return false
	return not GameLoop.is_in_combat() or GameLoop.participants.has(entity_id) or _is_ally(entity_id)


## I-1 — Actor y objetivo con bando válido, y bandos distintos.
func _is_adversary(actor_id: String, target_id: String) -> bool:
	if not _has_side(actor_id) or not _has_side(target_id):
		return false
	return get_side(actor_id) != get_side(target_id)


## ¿Es un objetivo legal? Vivo, no huido y dentro del combate. Fuera de combate
## (pruebas) no se exige estar en participants.
func _is_valid_target(target_id: String) -> bool:
	if target_id.is_empty() or is_fled(target_id):
		return false
	if not Resources.has_entity(target_id) or not Resources.has_resource(target_id, "health"):
		return false
	if Resources.get_resource_amount(target_id, "health") <= 0.0:
		return false
	if GameLoop.is_in_combat() and not GameLoop.participants.has(target_id) and not _is_ally(target_id):
		return false
	return true


## Combatientes del bando contrario a `actor_id` que son objetivos legales.
func _get_opponents(actor_id: String) -> Array[String]:
	var result: Array[String] = []
	if _is_ally(actor_id):
		for enemy_id in GameLoop.get_active_enemies():
			if _is_valid_target(enemy_id):
				result.append(enemy_id)
		return result

	var allies: Array[String] = [PLAYER_ID]
	var party: Node = get_node_or_null("/root/Party")
	if party:
		for companion_id in party.get_active_members():
			allies.append(companion_id)
	for ally_id in allies:
		if _is_valid_target(ally_id):
			result.append(ally_id)
	return result


## Spike 28d — "" si el arma equipada permite usar la skill; "WRONG_WEAPON" si no.
## Solo afecta a técnicas que exigen arma y a quien puede empuñarlas (con slot de arma).
## Spike 29a — sin arma ninguna técnica vale: el puño es solo para el ataque básico.
func get_weapon_block_reason(entity_id: String, skill_id: String) -> String:
	var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if skill_def == null or skill_def.weapon_skill_id == "" or not skill_def.requires_weapon:
		return ""
	if not _can_wield_weapons(entity_id):
		return ""
	var weapon: ItemDefinition = _equipped_weapon(entity_id)
	if weapon == null:
		return "WRONG_WEAPON"
	return "" if weapon.weapon_skill_id == skill_def.weapon_skill_id else "WRONG_WEAPON"


## ¿Bloquea DISARMED esta skill? (mismo criterio para ejecutar y para listar candidatas).
func _blocked_by_disarm(actor_id: String, skill_def: SkillDefinition) -> bool:
	if skill_def == null or not has_buff(actor_id, "disarmed"):
		return false
	var weapon_tags: Array[String] = ["attack", "melee", "ranged"]
	for tag in skill_def.tags:
		if tag in weapon_tags:
			return true
	return false


## M-2A — ¿Puede `actor_id` ejecutar esta skill ahora? Desarme, bloqueo por arma, recursos y
## cooldown. Criterio común de get_candidates y get_offensive_ranges.
func _is_usable_now(actor_id: String, skill_id: String, skill_def: SkillDefinition) -> bool:
	if skill_def == null or _blocked_by_disarm(actor_id, skill_def) \
			or get_weapon_block_reason(actor_id, skill_id) != "":
		return false
	return _can_afford_silent(actor_id, skill_def) and Skills.can_use(actor_id, skill_id)


## ¿Puede pagar el actor el coste de la skill? Sin errores si le falta algún recurso
## (un enemigo registrado solo con salud no tiene estamina).
func _can_afford_silent(actor_id: String, skill_def: SkillDefinition) -> bool:
	if not Resources.has_entity(actor_id):
		return false
	for resource_id in skill_def.costs.keys():
		if not Resources.has_resource(actor_id, resource_id):
			return false
	var bundle: ResourceBundle = skill_def.get_cost_bundle()
	if bundle == null or bundle.is_empty():
		return true
	return Resources.can_pay(actor_id, bundle)


## Aviso o nota que se imprime una sola vez por combate.
func _note_once(key: String, message: String) -> void:
	if _noted.has(key):
		return
	_noted[key] = true
	print(message)


## Proporción de salud actual (0..1) respecto del máximo derivado. 1.0 si no se puede calcular.
func get_hp_ratio(entity_id: String) -> float:
	if not Resources.has_entity(entity_id) or not Resources.has_resource(entity_id, "health"):
		return 1.0
	var hp_max: float = AttributeResolver.resolve(entity_id, "health_max", {})
	if hp_max <= 0.0:
		return 1.0
	return clampf(Resources.get_resource_amount(entity_id, "health") / hp_max, 0.0, 1.0)


## PV que como mucho puede tener `entity_id` según lo que se VE (D1): tope superior de su
## tramo de hp_state por health_max. Si no se puede calcular, INF (nunca se da por rematable).
func _get_apparent_hp_ceiling(entity_id: String) -> float:
	var hp_max: float = AttributeResolver.resolve(entity_id, "health_max", {})
	if hp_max <= 0.0:
		return INF
	var state: StringName = get_hp_state(entity_id)
	if state == CombatTags.HP_BADLY_HURT:
		return hp_max * float(AIScales.get_value("hp_state_thresholds.badly_hurt", 0.3))
	if state == CombatTags.HP_HURT:
		return hp_max * float(AIScales.get_value("hp_state_thresholds.hurt", 0.7))
	return hp_max


## Estado aparente de salud: healthy / hurt / badly_hurt, con umbrales de ai_scales.
func get_hp_state(entity_id: String) -> StringName:
	var ratio: float = get_hp_ratio(entity_id)
	var hurt_below: float = float(AIScales.get_value("hp_state_thresholds.hurt", 0.7))
	var badly_below: float = float(AIScales.get_value("hp_state_thresholds.badly_hurt", 0.3))
	if ratio < badly_below:
		return CombatTags.HP_BADLY_HURT
	if ratio < hurt_below:
		return CombatTags.HP_HURT
	return CombatTags.HP_HEALTHY


## Condiciones que un observador puede ver en `entity_id`: los buffs de la lista
## `visible_conditions` de ai_scales más `incapacitated` (0 PV) y `fled`. Ordenadas.
func get_visible_conditions(entity_id: String) -> Array[StringName]:
	var result: Array[StringName] = []
	var visible: Array = AIScales.get_value("visible_conditions", [])
	if _active_buffs.has(entity_id):
		for buff in _active_buffs[entity_id]:
			var buff_type: String = String(buff.get("buff_type", ""))
			if buff_type in visible and not result.has(StringName(buff_type)):
				result.append(StringName(buff_type))
	if is_fled(entity_id):
		result.append(CombatTags.CONDITION_FLED)
	elif Resources.has_entity(entity_id) and Resources.has_resource(entity_id, "health") \
			and Resources.get_resource_amount(entity_id, "health") <= 0.0:
		result.append(CombatTags.CONDITION_INCAPACITATED)
	result.sort()
	return result


## Amenaza aparente de `target_id` (low / medium / high) con información observable:
## `threat_hint` de su definición si existe (IA-0d); si no, el daño base derivado de su
## arma y atributos (_effect_damage) clasificado con los umbrales de
## ai_scales. Un `disarmed` visible baja un nivel. `observer_side` queda reservado: hoy
## ambos bandos ven lo mismo.
func estimate_threat(_observer_side: StringName, target_id: String) -> StringName:
	if not Characters.has_entity(target_id):
		return CombatTags.THREAT_LOW

	var level: StringName = _threat_from_hint(target_id)
	if level == &"":
		# Spike 28c: el daño de un ataque básico sin multiplicadores (arma incluida)
		var power: float = _effect_damage(target_id, {}, SkillRoller.RollResult.SUCCESS)["base"]
		if power >= float(AIScales.get_value("threat_thresholds.high", 15.0)):
			level = CombatTags.THREAT_HIGH
		elif power >= float(AIScales.get_value("threat_thresholds.medium", 8.0)):
			level = CombatTags.THREAT_MEDIUM
		else:
			level = CombatTags.THREAT_LOW

	if has_buff(target_id, "disarmed"):
		if level == CombatTags.THREAT_HIGH:
			level = CombatTags.THREAT_MEDIUM
		elif level == CombatTags.THREAT_MEDIUM:
			level = CombatTags.THREAT_LOW
	return level


## threat_hint de la definición (campo opcional de IA-0d): "" si no existe o no es válido.
func _threat_from_hint(entity_id: String) -> StringName:
	var state: CharacterState = Characters.get_character_state(entity_id)
	if state == null or state.definition == null:
		return &""
	var hint: Variant = state.definition.get("threat_hint")
	if hint is String or hint is StringName:
		var key: StringName = StringName(String(hint))
		if key == CombatTags.THREAT_LOW or key == CombatTags.THREAT_MEDIUM or key == CombatTags.THREAT_HIGH:
			return key
	return &""


## Etiquetas de una skill, DERIVADAS de sus efectos (decisión 4-A) y del coste.
func _derive_tags(actor_id: String, skill_def: SkillDefinition) -> Array[StringName]:
	var tags: Array[StringName] = []
	var defense_buffs: Array = AIScales.get_value("effect_value.defense_buffs", [])
	for effect in skill_def.effects:
		var tag: StringName = &""
		match String(effect.get("type", "")).to_upper():
			"DAMAGE":
				tag = CombatTags.TAG_ATTACK
			"BUFF":
				if String(effect.get("buff_type", "")) in defense_buffs:
					tag = CombatTags.TAG_DEFENSE
			"RESTORE":
				tag = CombatTags.TAG_RECOVER
			"FLEE":
				tag = CombatTags.TAG_FLEE
		if tag != &"" and not tags.has(tag):
			tags.append(tag)
	if _is_costly(actor_id, skill_def):
		tags.append(CombatTags.TAG_COSTLY)
	return tags


## costly: algún coste supera la fracción configurada del máximo de ese recurso del actor.
func _is_costly(actor_id: String, skill_def: SkillDefinition) -> bool:
	var fraction: float = float(AIScales.get_value("tag_rules.costly_cost_fraction", 1.0))
	for resource_id in skill_def.costs.keys():
		if not Resources.has_resource(actor_id, resource_id):
			continue
		var state: ResourceState = Resources.get_resource_state(actor_id, resource_id)
		if state.max_effective > 0.0 and float(skill_def.costs[resource_id]) > fraction * state.max_effective:
			return true
	return false


## Valor de una skill SELF en PV equivalentes (spec 5.2). Devuelve { ok, value, reason }.
## ok = false si algún efecto no tiene conversión declarada en ai_scales: esa skill no
## puede ser candidata. Un total negativo se corta a 0 con aviso.
func _estimate_self_effects(actor_id: String, skill_def: SkillDefinition) -> Dictionary:
	var total: float = 0.0
	var defense_buffs: Array = AIScales.get_value("effect_value.defense_buffs", [])

	for effect in skill_def.effects:
		match String(effect.get("type", "")).to_upper():
			"BUFF":
				var buff_type: String = String(effect.get("buff_type", ""))
				if not buff_type in defense_buffs:
					return {"ok": false, "value": 0.0, "reason": "buff '%s' sin conversión en effect_value" % buff_type}
				total += _estimate_reduction_value(actor_id, effect)

			"RESTORE":
				var resource_id: String = String(effect.get("resource_id", ""))
				var unit: Variant = AIScales.get_value("effect_value.restore.%s" % resource_id, null)
				if unit == null:
					return {"ok": false, "value": 0.0, "reason": "RESTORE de '%s' sin conversión en effect_value" % resource_id}
				if not Resources.has_resource(actor_id, resource_id):
					return {"ok": false, "value": 0.0, "reason": "el actor no tiene el recurso '%s'" % resource_id}
				var state: ResourceState = Resources.get_resource_state(actor_id, resource_id)
				var room: float = maxf(0.0, state.max_effective - state.current)
				total += minf(maxf(0.0, float(effect.get("value", 0.0))), room) * float(unit)

			"FLEE":
				var flee_value: Variant = AIScales.get_value("effect_value.flee", null)
				if flee_value == null:
					return {"ok": false, "value": 0.0, "reason": "FLEE sin conversión en effect_value"}
				total += float(flee_value)

			_:
				return {"ok": false, "value": 0.0, "reason": "efecto '%s' sin conversión" % effect.get("type")}

	if total < 0.0:
		push_warning("[CombatSystem] effect_estimate negativo (%.2f) en %s: cortado a 0" % [total, skill_def.id])
		total = 0.0
	return {"ok": true, "value": total, "reason": ""}


## Daño esperado que evita un buff de reducción de daño del propio actor: para cada
## amenaza visible (bando contrario), su mejor skill pagable, con y sin la reducción,
## con las MISMAS funciones de daño. Se multiplica por las ventanas del buff (turnos del
## dueño). Con armadura alta el mínimo de 1 deja la reducción en 0: es la regla real.
func _estimate_reduction_value(actor_id: String, effect: Dictionary) -> float:
	var pct: float = float(effect.get("value", 0.0))
	if pct <= 0.0:
		return 0.0
	var windows: int = maxi(1, int(effect.get("duration", 1)))

	var avoided: float = 0.0
	for threat_id in _get_opponents(actor_id):
		if not Skills.has_entity(threat_id):
			continue
		var best_without: float = -1.0
		var best_with: float = 0.0
		for entry in Skills.get_entity_skill_snapshot(threat_id):
			if entry.mode != "COMBAT" or not entry.is_unlocked:
				continue
			var threat_skill: SkillDefinition = Skills.get_skill_definition(entry.skill_id)
			if threat_skill == null or threat_skill.target_type == "SELF" or not _can_afford_silent(threat_id, threat_skill):
				continue
			var probabilities: Dictionary = get_grade_probabilities(threat_id, entry.skill_id)
			var without: float = _expected_on_target(threat_id, actor_id, threat_skill, probabilities)["expected"]
			if without > best_without:
				best_without = without
				best_with = _expected_on_target(threat_id, actor_id, threat_skill, probabilities, pct)["expected"]
		if best_without > 0.0:
			avoided += maxf(0.0, best_without - best_with)
	return avoided * float(windows)


## Candidatas del actor: una por (skill utilizable × objetivo válido); las skills SELF
## generan una sola candidata sin objetivo. SOLO LECTURA.
##
## No lista: skills que no son de combate o están bloqueadas, las que el actor no puede
## pagar (o cuyo recurso no tiene), las que están en cooldown, las bloqueadas por
## DISARMED, las SELF con un efecto sin conversión en `effect_value`, ni objetivos a 0 PV,
## huidos o fuera del combate. Orden canónico: action_id y después target_ids[0].
##
## Cada candidata: { action_id, actor_id, target_ids, tags, resource_cost (suma de costes),
## costs (por recurso), success_chance, expected_damage (ya ponderado por success_chance),
## kill_possible, effect_estimate (PV equivalentes), action_data (listo para
## combat_action_requested; falta el request_id) }.
func get_candidates(actor_id: String) -> Array:
	var candidates: Array = []
	if not Skills.has_entity(actor_id) or not Resources.has_entity(actor_id):
		return candidates
	if is_fled(actor_id) or not Resources.has_resource(actor_id, "health") \
			or Resources.get_resource_amount(actor_id, "health") <= 0.0:
		return candidates

	var opponents: Array[String] = _get_opponents(actor_id)

	for entry in Skills.get_entity_skill_snapshot(actor_id):
		if entry.mode != "COMBAT" or not entry.is_unlocked:
			continue
		var skill_id: String = entry.skill_id
		var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if not _is_usable_now(actor_id, skill_id, skill_def):
			continue

		var tags: Array[StringName] = _derive_tags(actor_id, skill_def)

		if skill_def.target_type == "SELF":
			var utility: Dictionary = _estimate_self_effects(actor_id, skill_def)
			if not utility.ok:
				_note_once("nocand:" + skill_id, "[CombatSystem] ℹ️ %s no es candidata de %s: %s" % [skill_id, actor_id, utility.reason])
				continue
			candidates.append(_make_candidate(actor_id, skill_def, tags, "", {}, float(utility.value)))
		else:
			var targets: Array[String] = opponents
			if _range_applies(actor_id):
				targets = _filter_in_range(actor_id, skill_id, opponents)
			for target_id in targets:
				var estimate: Dictionary = estimate_damage(actor_id, target_id, skill_id)
				candidates.append(_make_candidate(actor_id, skill_def, tags, target_id, estimate, 0.0))

	candidates.sort_custom(_candidate_before)
	return candidates


## Construye el diccionario de una candidata. `estimate` vacío = skill SELF (sin tirada:
## acierto 1.0 y sin daño).
func _make_candidate(actor_id: String, skill_def: SkillDefinition, tags: Array[StringName], target_id: String, estimate: Dictionary, effect_estimate: float) -> Dictionary:
	var total_cost: float = 0.0
	for resource_id in skill_def.costs.keys():
		total_cost += float(skill_def.costs[resource_id])

	var target_ids: Array[String] = []
	if not target_id.is_empty():
		target_ids.append(target_id)

	return {
		"action_id": skill_def.id,
		"actor_id": actor_id,
		"target_ids": target_ids,
		"tags": tags,
		"resource_cost": total_cost,
		"costs": skill_def.costs.duplicate(),
		"success_chance": float(estimate.get("success_chance", 1.0)),
		"expected_damage": float(estimate.get("expected_damage", 0.0)),
		"kill_possible": bool(estimate.get("kill_possible", false)),
		"effect_estimate": effect_estimate,
		"action_data": {"actor": actor_id, "skill_id": skill_def.id, "target": target_id},
	}


## Orden canónico (clave de desempate explícita: sort_custom no es estable).
func _candidate_before(a: Dictionary, b: Dictionary) -> bool:
	if a.action_id != b.action_id:
		return a.action_id < b.action_id
	var target_a: String = a.target_ids[0] if not a.target_ids.is_empty() else ""
	var target_b: String = b.target_ids[0] if not b.target_ids.is_empty() else ""
	return target_a < target_b


## Callback: Personaje murió
func _on_character_death(character_id: String) -> void:
	print("[CombatSystem] 💀 Character died callback: %s" % character_id)
	
	# Evento legacy para compatibilidad (UI, logros, etc.)
	if character_id != PLAYER_ID:
		EventBus.emit_signal("enemy_defeated", character_id)


# ============================================
# GESTIÓN DE BUFFS
# ============================================

## Procesa la habilidad dodge: aplica buffs de evasión y golpe garantizado
func _process_dodge(entity_id: String, skill_def: SkillDefinition) -> void:
	print("[CombatSystem] 🤸 Processing dodge for %s" % entity_id)
	for effect in skill_def.effects:
		if effect.get("type") == "BUFF":
			var buff_type = effect.get("buff_type", "")
			apply_buff(entity_id, _build_buff(effect, entity_id))
			print("[CombatSystem] 🤸 Buff applied: %s" % buff_type)


# ============================================
# GESTIÓN DE BUFFS (turn-based)
# ============================================

## Aplica un buff a una entidad
## expires_on: "turn" (expira inicio turno jugador) | "use" (expira al activarse)
func apply_buff(entity_id: String, buff_data: Dictionary) -> void:
	if not _active_buffs.has(entity_id):
		_active_buffs[entity_id] = []

	if not buff_data.has("expires_on"):
		buff_data["expires_on"] = "turn"
	if not buff_data.has("uses_left"):
		buff_data["uses_left"] = 0
	if not buff_data.has("turns_left"):
		buff_data["turns_left"] = 1

	# Buffs aplicados en este turno no hacen tick hasta el siguiente
	buff_data["skip_first_tick"] = true

	_active_buffs[entity_id].append(buff_data)

	print("[CombatSystem] 🟢 Buff applied to %s: %s (%d turns, expires_on: %s)" % [
		entity_id,
		buff_data.get("buff_type", "unknown"),
		buff_data.get("turns_left", 1),
		buff_data.get("expires_on", "turn")
	])

	EventBus.emit_signal("buff_applied", entity_id, buff_data.get("buff_type", ""), 0.0)
	
## Estados activos de `entity_id` para la interfaz (Spike 25c). Solo lectura; la IA no la usa.
## [{buff_type, turns_left}], uno por tipo; turns_left 0 = sin duración en turnos.
func get_status_list(entity_id: String) -> Array[Dictionary]:
	var turns_by_type: Dictionary = {}
	# Huida pendiente: se resuelve al empezar su siguiente turno. Va la primera para que se vea.
	if entity_id == PLAYER_ID and _escape_module != null and _escape_module.is_pending():
		turns_by_type["fleeing"] = 0
	for buff in _active_buffs.get(entity_id, []):
		var buff_type: String = String(buff.get("buff_type", ""))
		if buff_type.is_empty():
			continue
		var turns: int = int(buff.get("turns_left", 0)) if buff.get("expires_on", "turn") == "turn" else 0
		turns_by_type[buff_type] = maxi(turns, int(turns_by_type.get(buff_type, 0)))
	if entity_id == PLAYER_ID and _defense_module != null and _defense_module.is_active():
		turns_by_type["defending"] = 1
	var result: Array[Dictionary] = []
	for buff_type in turns_by_type:
		result.append({"buff_type": buff_type, "turns_left": turns_by_type[buff_type]})
	return result


## Verifica si una entidad tiene un buff activo
func has_buff(entity_id: String, buff_type: String) -> bool:
	if not _active_buffs.has(entity_id):
		return false
	for buff in _active_buffs[entity_id]:
		if buff.get("buff_type") == buff_type:
			return true
	return false


## Consume un buff de tipo "use" (lo elimina inmediatamente)
func consume_buff(entity_id: String, buff_type: String) -> void:
	if not _active_buffs.has(entity_id):
		return
	for i in range(_active_buffs[entity_id].size() - 1, -1, -1):
		var buff = _active_buffs[entity_id][i]
		if buff.get("buff_type") == buff_type:
			_active_buffs[entity_id].remove_at(i)
			print("[CombatSystem] 🔴 Buff consumed: %s from %s" % [buff_type, entity_id])
			EventBus.emit_signal("buff_expired", entity_id, buff_type)
			return

## Expira todos los buffs de tipo "turn" de una entidad al inicio de su turno
## Decrementa turns_left de buffs "turn" de una entidad.
## Solo elimina el buff cuando turns_left llega a 0.
func _expire_turn_buffs(entity_id: String) -> void:
	if not _active_buffs.has(entity_id):
		return
	for i in range(_active_buffs[entity_id].size() - 1, -1, -1):
		var buff: Dictionary = _active_buffs[entity_id][i]
		if buff.get("expires_on") != "turn":
			continue
		var turns_left: int = buff.get("turns_left", 1)
		turns_left -= 1
		if turns_left <= 0:
			var buff_type: String = buff.get("buff_type", "unknown")
			_active_buffs[entity_id].remove_at(i)
			print("[CombatSystem] 🔴 Buff expired: %s from %s" % [buff_type, entity_id])
			EventBus.emit_signal("buff_expired", entity_id, buff_type)
		else:
			buff["turns_left"] = turns_left
			print("[CombatSystem] ⏳ Buff tick: %s on %s (%d turns left)" % [
				buff.get("buff_type"), entity_id, turns_left
			])

## Limpia todos los buffs de una entidad (fin de combate)
## Último combatiente que ha hecho daño a `target_id` en este combate ("" si ninguno).
## La validez del atacante (¿sigue en pie?) la decide quien consulta, no Combat.
func get_last_attacker(target_id: String) -> String:
	return _last_attacker.get(target_id, "")


## M-1A — Coloca a todos antes de que nadie reciba combat_started. Orden = el de las fichas de
## la arena: protagonista, toda la party (también incapacitados; participants solo trae a los
## activos) y los enemigos en orden de iniciativa. Con los datos actuales cada ficha cae en
## la casilla de siempre. Reinicia primero: un combate anterior mal cerrado no deja restos.
func _on_combat_preparing(_participants: Array) -> void:
	_board.reset()
	_movement_left.clear()
	_acting_ai = ""
	_stagger_spent.clear()
	_clear_fall_state()
	_place_on_board(PLAYER_ID, true)
	var party: Node = get_node_or_null("/root/Party")
	if party:
		for companion_id in party.get_party_members():
			_place_on_board(companion_id, true)
	for enemy_id in GameLoop.get_active_enemies():
		_place_on_board(enemy_id, false)
	# M-2R — un aliado que empieza el combate incapacitado nace caído: sin casilla, como si
	# hubiera caído en la que le tocaba. Lo recuperable lo decide la misma lista blanca.
	if party:
		for companion_id in party.get_party_members():
			if party.is_incapacitated(companion_id):
				_register_fall(companion_id)


## M-1A — Refuerzo enemigo: se coloca en el acto, en orden de emisión. Para colocarlo no hace
## falta que la escena lo haya registrado ya (otro oyente de esta misma señal): solo el id.
func _on_reinforcement_spawned(enemy_id: String, _definition_id: String) -> void:
	_place_on_board(enemy_id, false)


## M-1A — Compañero que se une a mitad de combate. join_party también se llama fuera de
## combate: esos se colocan al empezar el siguiente.
func _on_companion_joined(companion_id: String) -> void:
	if GameLoop.is_in_combat():
		_place_on_board(companion_id, true)


## M-1A — Los pendientes (tablero lleno) lo reintentan al empezar cada ronda.
func _on_round_started(_round_number: int) -> void:
	# M-2R — la cola de recuperación va antes que los pendientes de M-1A: lleva más tiempo esperando.
	_process_recovery_queue()
	_board.retry_pending()


func _place_on_board(entity_id: String, is_party: bool) -> void:
	if _board.place_next(entity_id, is_party) == CombatBoardState.INVALID_CELL and not _board.has(entity_id):
		push_error("[CombatSystem] Sin casilla libre para %s: queda pendiente" % entity_id)


## Al empezar un combate no puede quedar un atacante del anterior.
func _on_combat_started(_participants: Array) -> void:
	_current_request_id = -1   # IA-1c (antes en _on_combat_ended)
	_last_attacker.clear()
	_fled.clear()
	_noted.clear()


func clear_buffs(entity_id: String) -> void:
	if _active_buffs.has(entity_id):
		_active_buffs[entity_id].clear()

## Obtiene el valor numérico del primer buff activo del tipo indicado.
## Retorna 0.0 si no existe.
func _get_buff_value(entity_id: String, buff_type: String) -> float:
	if not _active_buffs.has(entity_id):
		return 0.0
	for buff in _active_buffs[entity_id]:
		if buff.get("buff_type") == buff_type:
			return buff.get("value", 0.0)
	return 0.0

## Procesa ticks de recursos al inicio del turno de una entidad.
## Evalúa: bleeding, resource_regen, resource_drain.
## Se llama DESPUÉS de _expire_turn_buffs para no procesar buffs
## que acaban de expirar en este mismo turno.
func _process_resource_ticks(entity_id: String) -> void:
	if not _active_buffs.has(entity_id):
		return

	for buff in _active_buffs[entity_id]:
		# Si es el primer turno desde que se aplicó, saltar y limpiar la marca
		if buff.get("skip_first_tick", false):
			buff["skip_first_tick"] = false
			continue

		var buff_type: String = buff.get("buff_type", "")

		match buff_type:
			"bleeding":
				var value: float = buff.get("value", 0.0)
				Resources.add_resource(entity_id, "health", -value)
				print("[CombatSystem] 🩸 bleeding tick: %s −%.1f HP" % [entity_id, value])
				EventBus.emit_signal("character_damaged", entity_id, value,
					Resources.get_resource_amount(entity_id, "health"))
				_emit_feedback(&"damage", entity_id, {"amount": value, "critical": false})
				_check_death_after_tick(entity_id)

			"resource_regen":
				var value: float = buff.get("value", 0.0)
				var resource_id: String = buff.get("resource_id", "")
				if resource_id.is_empty():
					push_warning("[CombatSystem] resource_regen sin resource_id en %s" % entity_id)
					continue
				Resources.add_resource(entity_id, resource_id, value)
				print("[CombatSystem] 💚 resource_regen tick: %s +%.1f %s" % [entity_id, value, resource_id])

			"resource_drain":
				var value: float = buff.get("value", 0.0)
				var resource_id: String = buff.get("resource_id", "")
				if resource_id.is_empty():
					push_warning("[CombatSystem] resource_drain sin resource_id en %s" % entity_id)
					continue
				Resources.add_resource(entity_id, resource_id, -value)
				print("[CombatSystem] 🔻 resource_drain tick: %s −%.1f %s" % [entity_id, value, resource_id])
				if resource_id == "health":
					EventBus.emit_signal("character_damaged", entity_id, value,
						Resources.get_resource_amount(entity_id, "health"))
					_check_death_after_tick(entity_id)

# ============================================
# HECHOS PARA LA PRESENTACIÓN
# ============================================

## Combat no sabe dónde ni cómo se dibuja un combatiente: emite el hecho y la vista de arena,
## si la hay, decide qué mostrar. kind: &"damage" {amount, critical}, &"miss", &"evaded".
func _emit_feedback(kind: StringName, entity_id: String, data: Dictionary = {}) -> void:
	EventBus.combat_feedback.emit(kind, entity_id, data)


# ============================================
# UTILIDADES
# ============================================

## Obtiene el primer enemigo vivo (para MVP 1v1)
func _get_first_enemy() -> String:
	# Temporal: hardcoded para MVP
	# En producción: GameLoop proporcionaría lista de enemigos
	return "enemy_1"

## Comprueba si una entidad llegó a 0 HP tras un tick de recurso.
## Evita duplicar la lógica de muerte que ya existe en _apply_damage.
func _check_death_after_tick(entity_id: String) -> void:
	var hp: float = Resources.get_resource_amount(entity_id, "health")
	if hp <= 0:
		print("[CombatSystem] 💀 %s died from resource tick" % entity_id)
		EventBus.emit_signal("character_died", entity_id)
