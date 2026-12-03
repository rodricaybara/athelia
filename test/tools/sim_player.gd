class_name SimPlayer
extends Node

## SimPlayer — Jugador automático SOLO DE PRUEBAS (IA-5a).
##
## Juega el turno del protagonista por el MISMO camino público que la interfaz: pide la acción
## a PlayerCombatController (request_cycle_target / request_skill), que valida y la emite.
## No lee ni toca recursos de nadie ni crea reglas paralelas: el combate es el motor real.
##
## La política sale de datos (POLICY_PATH o setup()):
##   attack_order          skills de ataque en orden de preferencia; se usa la primera disponible
##   target                "most_hurt" (menor proporción de PV a la vista) o "first"
##   fallback              acciones si ningún ataque está disponible (defensa)
##   max_retries_per_turn  intentos antes de pasar al fallback si la acción no se acepta
##   flee                  si es false, NUNCA pide huir
##
## NO se carga nunca en producción: vive en test/ y solo lo instancia el ejecutor de pruebas.

const POLICY_PATH: String = "res://test/tools/data/sim_player_policy.json"
const CONTROLLER_GROUP: String = "player_combat_controller"
const FLEE_SKILL: String = "skill.combat.flee"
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
## Todo lo que pidió, en orden: {skill_id, target, available} (para las pruebas).
var requests: Array = []


## Política de un diccionario (sobrescrituras de escenario) sobre la de datos.
func setup(overrides: Dictionary = {}) -> void:
	_policy = load_policy()
	for key in overrides:
		_policy[key] = overrides[key]
	if not _connected:
		EventBus.turn_phase_changed.connect(_on_turn_phase_changed)
		_connected = true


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

	var max_retries: int = int(_policy.get("max_retries_per_turn", 3))
	if _attempts > max_retries + 3:
		stuck.emit("la acción no se acepta")
		return
	var use_fallback: bool = _attempts > max_retries
	if _attempts > 0:
		retries += 1
	_attempts += 1

	_drink_potion_if_needed()
	var skill_id: String = _choose_skill(use_fallback)
	if skill_id.is_empty():
		stuck.emit("sin acción disponible")
		return
	if skill_id == FLEE_SKILL and not bool(_policy.get("flee", false)):
		stuck.emit("la política no permite huir")
		return

	var target_id: String = ""
	if not (skill_id in ControllerScript.SPECIAL_ACTIONS):
		target_id = _aim(controller)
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


## IA-5c: bebe `potion_item` si los PV bajan de `potion_below_hp` (absolutos; 0 = nunca).
## Con 75 PV máximos y la poción de 50, por debajo de 25 no se desperdicia nada.
func _drink_potion_if_needed() -> void:
	var item_id: String = String(_policy.get("potion_item", ""))
	var below: float = float(_policy.get("potion_below_hp", 0.0))
	if item_id.is_empty() or below <= 0.0 or not Inventory.has_item(player_id, item_id):
		return
	var health: float = Resources.get_resource_amount(player_id, "health")
	if health <= 0.0 or health >= below:
		return
	var before: int = Inventory.get_item_quantity(player_id, item_id)
	Inventory.request_use_item(player_id, item_id)
	if Inventory.get_item_quantity(player_id, item_id) < before:
		potions_drunk += 1


func _is_available(skill_id: String) -> bool:
	if skill_id in ControllerScript.SPECIAL_ACTIONS:
		return true
	return Skills.has_skill(player_id, skill_id) and Skills.can_use(player_id, skill_id)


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
func _aim(controller: Node) -> String:
	var targets: Array[String] = controller.get_available_targets()
	if targets.is_empty():
		return ""
	var wanted: String = targets[0]
	if String(_policy.get("target", "first")) == "most_hurt":
		var lowest: float = INF
		for target_id in targets:
			var ratio: float = Combat.get_hp_ratio(target_id)
			if ratio < lowest:
				lowest = ratio
				wanted = target_id
	for i in targets.size():
		if controller.get_current_target() == wanted:
			break
		controller.request_cycle_target()
	return wanted if controller.get_current_target() == wanted else ""
