class_name SimPlayer
extends Node

## SimPlayer — Jugador automático SOLO DE PRUEBAS (IA-5a).
##
## Juega el turno del protagonista por el MISMO camino público que la interfaz: pide la acción
## a PlayerCombatController (request_cycle_target / request_skill / request_item), que valida.
## No lee ni toca recursos de nadie ni crea reglas paralelas: el combate es el motor real.
##
## La política sale de datos (POLICY_PATH o setup()):
##   attack_order          skills de ataque en orden de preferencia; se usa la primera disponible
##   target                "most_hurt" (menor proporción de PV a la vista) o "first"
##   fallback              acciones si ningún ataque está disponible (defensa)
##   max_retries_per_turn  intentos antes de pasar al fallback si la acción no se acepta
##   flee                  si es false, NUNCA pide huir
##   movement_policy       (M-2B) "none": no sabe que hay tablero. "advance": antes de actuar se
##                         acerca con CombatMovementPlanner. "hold": no se mueve nunca. Con
##                         advance y hold solo ataca a quien tiene a alcance y, si no hay nadie,
##                         usa el fallback. Ninguna consume RNG.
##
## NO se carga nunca en producción: vive en test/ y solo lo instancia el ejecutor de pruebas.

const POLICY_PATH: String = "res://test/tools/data/sim_player_policy.json"
const CONTROLLER_GROUP: String = "player_combat_controller"
const FLEE_SKILL: String = "skill.combat.flee"
const MOVE_NONE: String = "none"
const MOVE_ADVANCE: String = "advance"
const MOVE_HOLD: String = "hold"
const MOVEMENT_POLICIES: Array[String] = [MOVE_NONE, MOVE_ADVANCE, MOVE_HOLD]
const ControllerScript: GDScript = preload("res://scenes/player/player_combat_controller.gd")

## Se emite si el turno no se puede resolver ni con el fallback (el ejecutor corta el combate).
signal stuck(reason: String)

var player_id: String = "player"

var _policy: Dictionary = {}
var _attempts: int = 0
var _connected: bool = false

## Métricas del propio jugador (las lee el ejecutor para el resumen de la serie).
var actions_by_skill: Dictionary = {}
var retries: int = 0
var fallbacks_used: int = 0
## IA-5c: pociones bebidas en turno (acción gratuita: no consume el turno).
var potions_drunk: int = 0
## M-2B: movimientos hechos y turnos pasados en el fallback por no tener a nadie a alcance.
var moves_made: int = 0
var waits: int = 0
## Todo lo que pidió, en orden: {skill_id, target, available} (para las pruebas).
var requests: Array = []


## Política de un diccionario (sobrescrituras de escenario) sobre la de datos.
func setup(overrides: Dictionary = {}) -> void:
	_policy = load_policy()
	for key in overrides:
		_policy[key] = overrides[key]
	if not MOVEMENT_POLICIES.has(movement_policy()):
		push_error("[SimPlayer] movement_policy desconocida: %s (se usa none)" % movement_policy())
		_policy["movement_policy"] = MOVE_NONE
	if not _connected:
		EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
		_connected = true


## La política de movimiento en vigor.
func movement_policy() -> String:
	return String(_policy.get("movement_policy", MOVE_NONE))


## ¿Escucha las fases del turno? (para las pruebas)
func is_attached() -> bool:
	return _connected


## La skill que elegiría ahora mismo ("" si ninguna está disponible), sin pedir nada. Para pruebas.
func preview_choice(use_fallback: bool = false) -> String:
	return _choose_skill(use_fallback)


func detach() -> void:
	if _connected and EventBus.turn_phase_changed.is_connected(_on_turn_phase_changed):
		EventBus.turn_phase_changed.disconnect(_on_turn_phase_changed)
	_connected = false


func _exit_tree() -> void:
	detach()


static func load_policy() -> Dictionary:
	var text: String = FileAccess.get_file_as_string(POLICY_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[SimPlayer] Política ilegible: %s" % POLICY_PATH)
		return {}
	return parsed


func _on_turn_phase_changed(new_phase: int) -> void:
	if new_phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		# turn_phase_changed se emite de forma síncrona dentro de GameLoop: se actúa fuera.
		call_deferred("_act")
	elif new_phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE:
		_attempts = 0


func _find_controller() -> Node:
	var nodes: Array[Node] = get_tree().get_nodes_in_group(CONTROLLER_GROUP)
	if nodes.is_empty():
		return null
	return nodes[0]


func _act() -> void:
	if not GameLoop.is_in_combat() or GameLoop.get_current_phase() != GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
		return
	var controller: Node = _find_controller()
	if controller == null or not controller.is_input_enabled():
		return
	var spatial: bool = movement_policy() != MOVE_NONE
	if spatial and controller.is_move_locked():
		_act_next_frame()
		return

	var max_retries: int = int(_policy.get("max_retries_per_turn", 3))
	if _attempts > max_retries + 3:
		stuck.emit("la acción no se acepta")
		return
	var use_fallback: bool = _attempts > max_retries
	if _attempts > 0:
		retries += 1
	_attempts += 1

	_drink_potion_if_needed(controller)
	if movement_policy() == MOVE_ADVANCE and _advance(controller) and controller.is_move_locked():
		# Se actúa cuando acabe la animación; esta pasada no cuenta como intento.
		_attempts -= 1
		_act_next_frame()
		return
	# Después de moverse: acciones y objetivos se consultan con la casilla nueva.
	var skill_id: String = _choose_in_range_skill(use_fallback) if spatial else _choose_skill(use_fallback)
	if skill_id.is_empty():
		stuck.emit("sin acción disponible")
		return
	if skill_id == FLEE_SKILL and not bool(_policy.get("flee", false)):
		stuck.emit("la política no permite huir")
		return

	var target_id: String = ""
	if not (skill_id in ControllerScript.SPECIAL_ACTIONS):
		var in_range: Array[String] = []
		if spatial:
			in_range = Combat.get_targets_in_range(player_id, skill_id)
		target_id = _aim(controller, in_range)
		if target_id.is_empty():
			stuck.emit("sin objetivo")
			return

	requests.append({"skill_id": skill_id, "target": target_id, "available": _is_available(skill_id)})
	actions_by_skill[skill_id] = int(actions_by_skill.get(skill_id, 0)) + 1
	if use_fallback:
		fallbacks_used += 1
	# Si la acción no se acepta, GameLoop vuelve a PLAYER_ACTION_SELECT y reemite la fase:
	# se reintenta desde allí (con tope: ver _attempts).
	controller.request_skill(skill_id)


func _act_next_frame() -> void:
	if not get_tree().process_frame.is_connected(_act):
		get_tree().process_frame.connect(_act, CONNECT_ONE_SHOT)


## M-2B: se acerca si ninguna de sus acciones de `attack_order` llega. true si se ha movido.
func _advance(controller: Node) -> bool:
	var order: Array = _policy.get("attack_order", [])
	var ranges: Array[int] = []
	for entry in Combat.get_offensive_ranges(player_id):
		if order.has(String(entry["skill_id"])):
			ranges.append(int(entry["range"]))
	var plan: Dictionary = CombatMovementPlanner.plan(Combat.get_board_snapshot(), player_id,
			Combat.get_movement_left(player_id), Combat.get_opponent_ids(player_id), ranges)
	if not bool(plan["moves"]) or not controller.request_move(plan["destination"]):
		return false
	moves_made += 1
	return true


## M-2B: como _choose_skill, pero un ataque solo vale si tiene a alguien a alcance.
func _choose_in_range_skill(use_fallback: bool) -> String:
	if not use_fallback:
		var offensive: Array[String] = []
		for entry in Combat.get_offensive_ranges(player_id):
			offensive.append(String(entry["skill_id"]))
		for raw in _policy.get("attack_order", []):
			var skill_id: String = String(raw)
			if _is_available(skill_id) and offensive.has(skill_id) \
					and not Combat.get_targets_in_range(player_id, skill_id).is_empty():
				return skill_id
		waits += 1
	return _choose_skill(true)


## IA-5c: bebe `potion_item` si los PV bajan de `potion_below_hp` (absolutos; 0 = nunca).
## Con 75 PV máximos y la poción de 50, por debajo de 25 no se desperdicia nada.
func _drink_potion_if_needed(controller: Node) -> void:
	var item_id: String = String(_policy.get("potion_item", ""))
	var below: float = float(_policy.get("potion_below_hp", 0.0))
	if item_id.is_empty() or below <= 0.0 or not Inventory.has_item(player_id, item_id):
		return
	var health: float = Resources.get_resource_amount(player_id, "health")
	if health <= 0.0 or health >= below:
		return
	if controller.request_item(item_id):
		potions_drunk += 1


func _is_available(skill_id: String) -> bool:
	if skill_id in ControllerScript.SPECIAL_ACTIONS:
		return true
	return Skills.has_skill(player_id, skill_id) and Skills.can_use(player_id, skill_id) \
			and Combat.get_weapon_block_reason(player_id, skill_id) == ""


func _choose_skill(use_fallback: bool) -> String:
	if not use_fallback:
		for skill_id in _policy.get("attack_order", []):
			if _is_available(String(skill_id)):
				return String(skill_id)
	for skill_id in _policy.get("fallback", []):
		if _is_available(String(skill_id)):
			return String(skill_id)
	return ""


## Deja `controller` apuntando al objetivo que pide la política y lo devuelve ("" si no hay).
## `only`: si no está vacío, se elige solo entre esos (M-2B: los que están a alcance).
func _aim(controller: Node, only: Array[String] = []) -> String:
	if not only.is_empty():
		# request_target refresca la lista del controlador (puede haber refuerzos recién llegados).
		var pick: String = _most_hurt(only) if String(_policy.get("target", "first")) == "most_hurt" else only[0]
		return pick if controller.request_target(pick) else ""
	var targets: Array[String] = controller.get_available_targets()
	if targets.is_empty():
		return ""
	var wanted: String = targets[0]
	if String(_policy.get("target", "first")) == "most_hurt":
		wanted = _most_hurt(targets)
	for i in targets.size():
		if controller.get_current_target() == wanted:
			break
		controller.request_cycle_target()
	return wanted if controller.get_current_target() == wanted else ""


func _most_hurt(ids: Array[String]) -> String:
	var wanted: String = ids[0]
	var lowest: float = INF
	for target_id in ids:
		var ratio: float = Combat.get_hp_ratio(target_id)
		if ratio < lowest:
			lowest = ratio
			wanted = target_id
	return wanted
